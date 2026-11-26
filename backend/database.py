# pyrefly: ignore[missing-import]

import json
import sqlite3
from pathlib import Path

BASE_DIR = Path(__file__).resolve().parent
DATA_DIR = BASE_DIR / "data"
LAWS_DIR = DATA_DIR / "laws"

# Canonical path to original translated BNS dataset
BNS_LEGACY_JSON_PATH = LAWS_DIR / "bns" / "sections_legacy_translations.json"
JSON_PATH = BNS_LEGACY_JSON_PATH
DATABASE_PATH = DATA_DIR / "lexindia.db"


def get_connection():
    DATA_DIR.mkdir(parents=True, exist_ok=True)

    connection = sqlite3.connect(DATABASE_PATH)
    connection.row_factory = sqlite3.Row
    connection.execute("PRAGMA foreign_keys = ON")

    return connection


def create_tables(connection=None):
    def _create(conn):
        conn.execute("""
            CREATE TABLE IF NOT EXISTS bns_sections (
                section_number INTEGER PRIMARY KEY,
                heading_en TEXT NOT NULL DEFAULT '',
                text_en TEXT NOT NULL DEFAULT '',
                heading_te TEXT NOT NULL DEFAULT '',
                text_te TEXT NOT NULL DEFAULT '',
                translation_status TEXT NOT NULL DEFAULT 'not_translated',
                source TEXT NOT NULL DEFAULT '',
                updated_at TEXT NOT NULL DEFAULT CURRENT_TIMESTAMP
            )
        """)

        conn.execute("""
            CREATE INDEX IF NOT EXISTS idx_bns_translation_status
            ON bns_sections(translation_status)
        """)

        conn.execute("""
            CREATE TABLE IF NOT EXISTS acts (
                act_code TEXT PRIMARY KEY,
                official_title TEXT NOT NULL,
                short_name TEXT NOT NULL,
                enactment_year INTEGER,
                source TEXT,
                is_active INTEGER NOT NULL DEFAULT 1
            )
        """)

        conn.execute("""
            CREATE TABLE IF NOT EXISTS chapters (
                act_code TEXT NOT NULL,
                chapter_number TEXT NOT NULL,
                heading_en TEXT NOT NULL DEFAULT '',
                heading_te TEXT NOT NULL DEFAULT '',
                chapter_order INTEGER,
                source TEXT NOT NULL DEFAULT '',

                PRIMARY KEY (act_code, chapter_number),

                FOREIGN KEY (act_code)
                REFERENCES acts(act_code)
            )
        """)

        conn.execute("""
            CREATE TABLE IF NOT EXISTS sections (
                act_code TEXT NOT NULL,
                section_number TEXT NOT NULL,

                heading_en TEXT NOT NULL DEFAULT '',
                text_en TEXT NOT NULL DEFAULT '',

                heading_te TEXT NOT NULL DEFAULT '',
                text_te TEXT NOT NULL DEFAULT '',

                translation_status TEXT NOT NULL DEFAULT 'not_translated',

                chapter_number TEXT,

                source TEXT NOT NULL DEFAULT '',
                updated_at TEXT NOT NULL DEFAULT CURRENT_TIMESTAMP,

                PRIMARY KEY (act_code, section_number),

                FOREIGN KEY (act_code)
                    REFERENCES acts(act_code),

                FOREIGN KEY (act_code, chapter_number)
                    REFERENCES chapters(act_code, chapter_number)
            )
        """)

        conn.execute("""
            CREATE INDEX IF NOT EXISTS idx_sections_translation_status
            ON sections(act_code, translation_status)
        """)

        conn.execute("""
            CREATE INDEX IF NOT EXISTS idx_sections_chapter
            ON sections(act_code, chapter_number)
        """)

    if connection is not None:
        _create(connection)
    else:
        with get_connection() as connection:
            _create(connection)

    print(f"Database ready: {DATABASE_PATH}")


def register_acts(connection=None):
    def _register(conn):
        conn.execute("""
            INSERT OR IGNORE INTO acts (
                act_code,
                official_title,
                short_name,
                enactment_year
            )
            VALUES (?, ?, ?, ?)
        """, (
            "bns",
            "Bharatiya Nyaya Sanhita, 2023",
            "BNS",
            2023
        ))

        conn.execute("""
            INSERT OR IGNORE INTO acts (
                act_code,
                official_title,
                short_name,
                enactment_year
            )
            VALUES (?, ?, ?, ?)
        """, (
            "bnss",
            "Bharatiya Nagarik Suraksha Sanhita, 2023",
            "BNSS",
            2023
        ))

        conn.execute("""
            INSERT OR IGNORE INTO acts (
                act_code,
                official_title,
                short_name,
                enactment_year
            )
            VALUES (?, ?, ?, ?)
        """, (
            "bsa",
            "Bharatiya Sakshya Adhiniyam, 2023",
            "BSA",
            2023
        ))

    if connection is not None:
        _register(connection)
    else:
        with get_connection() as connection:
            _register(connection)

    print("Law registration completed.")


def get_acts(connection=None):
    def _get(conn):
        cursor = conn.execute("""
            SELECT *
            FROM acts
            ORDER BY act_code
        """)
        cols = [col[0] for col in cursor.description]
        return [dict(zip(cols, row)) for row in cursor.fetchall()]

    if connection is not None:
        return _get(connection)
    with get_connection() as connection:
        return _get(connection)


def update_section_translation(section_number, act="bns", heading_te="", text_te="", status="translated", connection=None):
    """
    Safely updates Telugu translation for a section in the authoritative unified 'sections' table.
    Preserves all English text, chapter associations, and metadata.
    If act is 'bns' and numeric, also updates legacy bns_sections table if it exists.
    """
    if hasattr(act, "execute"):
        connection = act
        act = "bns"

    def _update(conn):
        act_code = (act or "bns").strip().lower()
        sec_num_str = str(section_number).strip()

        row = conn.execute("""
            SELECT section_number, section_number_int, translation_status
            FROM sections
            WHERE act_code = ? AND (section_number = ? OR UPPER(section_number) = UPPER(?))
        """, (act_code, sec_num_str, sec_num_str)).fetchone()

        if not row:
            raise ValueError(f"Section {sec_num_str} not found for act '{act_code}'.")

        exact_num_str = row["section_number"]
        sec_num_int = row["section_number_int"]

        conn.execute("""
            UPDATE sections
            SET heading_te = ?,
                text_te = ?,
                translation_status = ?,
                updated_at = CURRENT_TIMESTAMP
            WHERE act_code = ? AND section_number = ?
        """, (heading_te, text_te, status, act_code, exact_num_str))

        legacy_exists = conn.execute(
            "SELECT name FROM sqlite_master WHERE type = 'table' AND name = 'bns_sections'"
        ).fetchone() is not None

        if legacy_exists and act_code == "bns" and sec_num_int is not None:
            conn.execute("""
                UPDATE bns_sections
                SET heading_te = ?,
                    text_te = ?,
                    translation_status = ?,
                    updated_at = CURRENT_TIMESTAMP
                WHERE section_number = ?
            """, (heading_te, text_te, status, sec_num_int))

        return True

    if connection is not None:
        return _update(connection)
    with get_connection() as connection:
        res = _update(connection)
        connection.commit()
        return res


def validate_act(act_code, connection=None):
    """
    Validates that act_code is registered and active in the 'acts' table.
    Returns the normalized act_code if valid.
    Raises ValueError if invalid, missing, or inactive.
    """
    code = (act_code or "").strip().lower()
    if not code:
        raise ValueError("Act code cannot be empty.")

    def _validate(conn):
        row = conn.execute(
            "SELECT is_active FROM acts WHERE act_code = ?",
            (code,),
        ).fetchone()
        if not row:
            raise ValueError(f"Unsupported act: '{act_code}'")
        if not row["is_active"]:
            raise ValueError(f"Act '{act_code}' is currently inactive.")
        return code

    if connection is not None:
        return _validate(connection)
    with get_connection() as connection:
        return _validate(connection)


def migrate_bns_to_sections(connection=None):
    """
    Safely migrates BNS sections from legacy 'bns_sections' table to unified 'sections' table.

    Enforces:
    1. Verifies that the legacy 'bns_sections' table exists.
    2. Verifies that the 'bns' act record exists in 'acts'.
    3. Checks source and destination record counts and prevents duplicate records.
    4. Never uses INSERT OR REPLACE to avoid overwriting existing translations.
    5. Uses an appropriate transaction that rolls back on any error.
    6. Preserves all source fields (section_number as TEXT, heading_en, text_en,
       heading_te, text_te, translation_status, source, updated_at).
    7. Sets chapter_number to NULL.
    8. Inspects and compares existing destination records on re-runs instead of silently overwriting.
    9. Verifies foreign key integrity (PRAGMA foreign_key_check).
    10. Safe and idempotent for repeated execution without deleting legacy records.
    """
    should_close = False
    if connection is None:
        conn = get_connection()
        should_close = True
    else:
        conn = connection

    try:
        # 1. Verify legacy table exists
        legacy_table = conn.execute(
            "SELECT name FROM sqlite_master WHERE type='table' AND name='bns_sections'"
        ).fetchone()
        if not legacy_table:
            raise RuntimeError("Legacy table 'bns_sections' does not exist.")

        # 2. Verify acts and destination sections table exist
        acts_table = conn.execute(
            "SELECT name FROM sqlite_master WHERE type='table' AND name='acts'"
        ).fetchone()
        if not acts_table:
            raise RuntimeError("Table 'acts' does not exist. Call create_tables() first.")

        sections_table = conn.execute(
            "SELECT name FROM sqlite_master WHERE type='table' AND name='sections'"
        ).fetchone()
        if not sections_table:
            raise RuntimeError("Destination table 'sections' does not exist. Call create_tables() first.")

        # 3. Verify BNS act record exists in acts
        bns_act = conn.execute(
            "SELECT act_code FROM acts WHERE act_code = 'bns'"
        ).fetchone()
        if not bns_act:
            raise RuntimeError(
                "BNS act record not found in 'acts' table. Run register_acts() first."
            )

        # 4. Check source and destination record counts
        source_count = conn.execute("SELECT COUNT(*) FROM bns_sections").fetchone()[0]
        dest_before_count = conn.execute(
            "SELECT COUNT(*) FROM sections WHERE act_code = 'bns'"
        ).fetchone()[0]

        if source_count == 0:
            print("No source records found in 'bns_sections' to migrate.")
            return {
                "status": "skipped",
                "source_count": 0,
                "destination_count_before": dest_before_count,
                "destination_count_after": dest_before_count,
                "inserted": 0,
                "already_present": 0,
                "discrepancies": [],
            }

        # 5. Inspect existing destination records if any
        discrepancies = []
        if dest_before_count > 0:
            cursor = conn.execute("""
                SELECT
                    b.section_number,
                    b.heading_en AS src_heading_en, s.heading_en AS dst_heading_en,
                    b.text_en AS src_text_en, s.text_en AS dst_text_en,
                    b.heading_te AS src_heading_te, s.heading_te AS dst_heading_te,
                    b.text_te AS src_text_te, s.text_te AS dst_text_te,
                    b.translation_status AS src_status, s.translation_status AS dst_status,
                    b.source AS src_source, s.source AS dst_source
                FROM bns_sections b
                JOIN sections s
                  ON s.act_code = 'bns' AND s.section_number = CAST(b.section_number AS TEXT)
                WHERE b.heading_en != s.heading_en
                   OR b.text_en != s.text_en
                   OR b.heading_te != s.heading_te
                   OR b.text_te != s.text_te
                   OR b.translation_status != s.translation_status
                   OR b.source != s.source
            """)
            cols = [col[0] for col in cursor.description]
            diff_rows = [dict(zip(cols, row)) for row in cursor.fetchall()]

            for diff in diff_rows:
                discrepancies.append(diff)

            if discrepancies:
                print(
                    f"WARNING: Found {len(discrepancies)} discrepancy(ies) between "
                    f"'bns_sections' and 'sections' for BNS records already present."
                )

        # 6. Identify missing sections to insert
        missing_count = conn.execute("""
            SELECT COUNT(*)
            FROM bns_sections
            WHERE CAST(section_number AS TEXT) NOT IN (
                SELECT section_number FROM sections WHERE act_code = 'bns'
            )
        """).fetchone()[0]

        # 7. Execute migration in transaction
        inserted_count = 0
        with conn:
            if missing_count > 0:
                cursor = conn.execute("""
                    INSERT INTO sections (
                        act_code,
                        section_number,
                        heading_en,
                        text_en,
                        heading_te,
                        text_te,
                        translation_status,
                        chapter_number,
                        source,
                        updated_at
                    )
                    SELECT
                        'bns',
                        CAST(section_number AS TEXT),
                        heading_en,
                        text_en,
                        heading_te,
                        text_te,
                        translation_status,
                        NULL,
                        source,
                        updated_at
                    FROM bns_sections
                    WHERE CAST(section_number AS TEXT) NOT IN (
                        SELECT section_number FROM sections WHERE act_code = 'bns'
                    )
                    ORDER BY section_number ASC
                """)
                inserted_count = cursor.rowcount

            # Verify foreign key integrity
            fk_violations = conn.execute("PRAGMA foreign_key_check").fetchall()
            if fk_violations:
                raise sqlite3.IntegrityError(
                    f"Foreign key check failed after migration: {fk_violations}"
                )

        dest_after_count = conn.execute(
            "SELECT COUNT(*) FROM sections WHERE act_code = 'bns'"
        ).fetchone()[0]

        status = "success" if inserted_count > 0 else "already_migrated"

        print("BNS migration completed successfully.")
        print(f"  Source records: {source_count}")
        print(f"  Destination records before: {dest_before_count}")
        print(f"  Newly inserted records: {inserted_count}")
        print(f"  Already present records: {dest_before_count}")
        print(f"  Destination records after: {dest_after_count}")
        if discrepancies:
            print(f"  Discrepancies noted: {len(discrepancies)}")

        return {
            "status": status,
            "source_count": source_count,
            "destination_count_before": dest_before_count,
            "destination_count_after": dest_after_count,
            "inserted": inserted_count,
            "already_present": dest_before_count,
            "discrepancies": discrepancies,
        }
    finally:
        if should_close:
            conn.close()


migrate_bns_sections = migrate_bns_to_sections


def verify_bns_migration(connection=None):
    """
    Validates data integrity between legacy 'bns_sections' and unified 'sections' table.

    Checks:
    1. Source count vs destination BNS count.
    2. Identical section_number mappings (as TEXT).
    3. Exact character preservation for English heading and text.
    4. Exact character preservation for Telugu heading and text.
    5. Exact preservation of translation_status.
    6. Exact preservation of source and updated_at timestamps.
    7. All BNS records in 'sections' have chapter_number IS NULL.
    8. Foreign key integrity via PRAGMA foreign_key_check.
    """
    should_close = False
    if connection is None:
        conn = get_connection()
        should_close = True
    else:
        conn = connection

    try:
        source_count = conn.execute("SELECT COUNT(*) FROM bns_sections").fetchone()[0]
        dest_count = conn.execute(
            "SELECT COUNT(*) FROM sections WHERE act_code = 'bns'"
        ).fetchone()[0]

        if source_count != dest_count:
            return {
                "valid": False,
                "error": f"Count mismatch: source has {source_count}, destination has {dest_count}",
                "source_count": source_count,
                "destination_count": dest_count,
                "mismatches": [],
            }

        # Check non-null chapter_numbers
        non_null_chapters = conn.execute("""
            SELECT COUNT(*) FROM sections
            WHERE act_code = 'bns' AND chapter_number IS NOT NULL
        """).fetchone()[0]
        if non_null_chapters > 0:
            return {
                "valid": False,
                "error": f"{non_null_chapters} BNS sections have non-NULL chapter_number.",
                "source_count": source_count,
                "destination_count": dest_count,
                "mismatches": [],
            }

        # Check differences across all fields
        cursor = conn.execute("""
            SELECT
                b.section_number,
                b.heading_en AS src_h_en, s.heading_en AS dst_h_en,
                b.text_en AS src_t_en, s.text_en AS dst_t_en,
                b.heading_te AS src_h_te, s.heading_te AS dst_h_te,
                b.text_te AS src_t_te, s.text_te AS dst_t_te,
                b.translation_status AS src_stat, s.translation_status AS dst_stat,
                b.source AS src_src, s.source AS dst_src,
                b.updated_at AS src_upd, s.updated_at AS dst_upd
            FROM bns_sections b
            JOIN sections s
              ON s.act_code = 'bns' AND s.section_number = CAST(b.section_number AS TEXT)
            WHERE b.heading_en != s.heading_en
               OR b.text_en != s.text_en
               OR b.heading_te != s.heading_te
               OR b.text_te != s.text_te
               OR b.translation_status != s.translation_status
               OR b.source != s.source
               OR b.updated_at != s.updated_at
        """)
        cols = [col[0] for col in cursor.description]
        diffs = [dict(zip(cols, row)) for row in cursor.fetchall()]

        if diffs:
            return {
                "valid": False,
                "error": f"Found {len(diffs)} field mismatch(es) between source and destination.",
                "mismatches": diffs,
                "source_count": source_count,
                "destination_count": dest_count,
            }

        # Check foreign keys
        fk_violations = conn.execute("PRAGMA foreign_key_check").fetchall()
        if fk_violations:
            return {
                "valid": False,
                "error": f"Foreign key check violations found: {fk_violations}",
                "source_count": source_count,
                "destination_count": dest_count,
                "mismatches": [],
            }

        return {
            "valid": True,
            "source_count": source_count,
            "destination_count": dest_count,
            "mismatches": [],
        }
    finally:
        if should_close:
            conn.close()


def has_telugu(text):
    return any("\u0C00" <= char <= "\u0C7F" for char in (text or ""))


def import_chapters(connection=None, json_path=None, act_code="bns"):
    """
    Imports and synchronizes chapter records into the unified 'chapters' table
    for the specified act_code.
    """
    normalized_act = (act_code or "bns").strip().lower()
    if json_path is None:
        path = LAWS_DIR / normalized_act / "chapters.json"
    else:
        path = Path(json_path)

    if not path.exists():
        raise FileNotFoundError(f"Chapters JSON not found: {path}")

    with path.open("r", encoding="utf-8") as f:
        data = json.load(f)

    if isinstance(data, dict):
        data = data.get("chapters", [])

    if not isinstance(data, list):
        raise ValueError("Expected a list of chapter records.")

    should_close = False
    if connection is None:
        conn = get_connection()
        should_close = True
    else:
        conn = connection

    try:
        inserted = 0
        updated = 0
        with conn:
            for item in data:
                c_num = str(item.get("chapter_number", "")).strip()
                if not c_num:
                    continue
                h_en = item.get("chapter_title", "") or item.get("heading_en", "")
                h_te = item.get("heading_te", "") or ""
                c_order = int(c_num) if c_num.isdigit() else item.get("chapter_order", 0)
                src = item.get("source", "") or (
                    "Bharatiya Nyaya Sanhita, 2023" if normalized_act == "bns"
                    else "Bharatiya Nagarik Suraksha Sanhita, 2023" if normalized_act == "bnss"
                    else "Bharatiya Sakshya Adhiniyam, 2023"
                )

                existing = conn.execute(
                    "SELECT 1 FROM chapters WHERE act_code = ? AND chapter_number = ?",
                    (normalized_act, c_num),
                ).fetchone()

                if existing is None:
                    conn.execute("""
                        INSERT INTO chapters (act_code, chapter_number, heading_en, heading_te, chapter_order, source)
                        VALUES (?, ?, ?, ?, ?, ?)
                    """, (normalized_act, c_num, h_en, h_te, c_order, src))
                    inserted += 1
                else:
                    conn.execute("""
                        UPDATE chapters
                        SET heading_en = ?, heading_te = ?, chapter_order = ?, source = ?
                        WHERE act_code = ? AND chapter_number = ?
                    """, (h_en, h_te, c_order, src, normalized_act, c_num))
                    updated += 1

        return {
            "act_code": normalized_act,
            "inserted": inserted,
            "updated": updated,
            "total": len(data),
        }
    finally:
        if should_close:
            conn.close()


def link_sections_to_chapters(connection=None, json_path=None, act_code="bns"):
    """
    Synchronizes section-to-chapter relationships by populating 'chapter_number'
    in the unified 'sections' table from the canonical sections JSON.
    Preserves all existing English and Telugu legal text and translation status.
    """
    normalized_act = (act_code or "bns").strip().lower()
    if json_path is None:
        path = LAWS_DIR / normalized_act / "sections.json"
    else:
        path = Path(json_path)

    if not path.exists():
        raise FileNotFoundError(f"Sections JSON not found: {path}")

    with path.open("r", encoding="utf-8") as f:
        data = json.load(f)

    if isinstance(data, dict):
        data = data.get("sections", [])

    if not isinstance(data, list):
        raise ValueError("Expected a list of section records.")

    should_close = False
    if connection is None:
        conn = get_connection()
        should_close = True
    else:
        conn = connection

    try:
        updated = 0
        with conn:
            for section in data:
                sec_num = str(section.get("section_number", "")).strip()
                if not sec_num:
                    continue
                ch_num = section.get("chapter_number")
                if ch_num is None:
                    continue
                ch_num_str = str(ch_num).strip()

                # Verify chapter exists in chapters table to prevent FK errors
                ch_exists = conn.execute(
                    "SELECT 1 FROM chapters WHERE act_code = ? AND chapter_number = ?",
                    (normalized_act, ch_num_str)
                ).fetchone()
                if not ch_exists:
                    raise ValueError(
                        f"Cannot link section {sec_num}: Chapter '{ch_num_str}' does not exist for act '{normalized_act}'"
                    )

                cursor = conn.execute("""
                    UPDATE sections
                    SET chapter_number = ?,
                        updated_at = CURRENT_TIMESTAMP
                    WHERE act_code = ? AND section_number = ?
                """, (ch_num_str, normalized_act, sec_num))

                if cursor.rowcount == 0:
                    raise ValueError(
                        f"Section '{sec_num}' for act '{normalized_act}' not found in sections table."
                    )
                updated += cursor.rowcount

        return {
            "act_code": normalized_act,
            "linked": updated,
            "total": len(data),
        }
    finally:
        if should_close:
            conn.close()


def synchronize_bns_chapters(connection=None):
    """
    Imports BNS chapters from canonical chapters.json and links all existing BNS
    sections to their respective chapters without altering any English or Telugu content.
    """
    should_close = False
    if connection is None:
        conn = get_connection()
        should_close = True
    else:
        conn = connection

    try:
        with conn:
            ch_res = import_chapters(connection=conn, act_code="bns")
            sec_res = link_sections_to_chapters(connection=conn, act_code="bns")
            return {
                "chapters": ch_res,
                "sections": sec_res,
            }
    finally:
        if should_close:
            conn.close()


def import_sections(connection=None, json_path=None, act_code="bns"):
    """
    Imports and synchronizes section provisions into the authoritative unified 'sections' table
    for the specified act_code while preserving translation protection and maintaining legacy table compatibility.
    """
    normalized_act = (act_code or "bns").strip().lower()

    if json_path is None:
        if normalized_act == "bns":
            path = JSON_PATH
        else:
            path = LAWS_DIR / normalized_act / "sections.json"
    else:
        path = Path(json_path)

    if not path.exists():
        raise FileNotFoundError(
            f"Sections JSON not found: {path}"
        )

    with path.open("r", encoding="utf-8") as file:
        data = json.load(file)

    if isinstance(data, dict):
        data = data.get("sections", [])

    if not isinstance(data, list):
        raise ValueError("Expected a list of section records.")

    should_close = False
    if connection is None:
        conn = get_connection()
        should_close = True
    else:
        conn = connection

    try:
        # Ensure acts table has the act registered
        act_check = conn.execute(
            "SELECT 1 FROM acts WHERE act_code = ?",
            (normalized_act,)
        ).fetchone()
        if not act_check:
            if normalized_act == "bns":
                register_acts(conn)
            else:
                raise ValueError(f"Act '{normalized_act}' is not registered in the 'acts' table.")

        legacy_exists = conn.execute(
            "SELECT 1 FROM sqlite_master WHERE type='table' AND name='bns_sections'"
        ).fetchone()

        inserted = 0
        updated = 0
        skipped = 0

        with conn:
            for section in data:
                if not isinstance(section, dict):
                    skipped += 1
                    continue

                number = section.get("section_number")
                if number is None:
                    skipped += 1
                    continue

                number_str = str(number).strip()
                if not number_str:
                    skipped += 1
                    continue

                is_numeric = number_str.isdigit()
                number_int = int(number_str) if is_numeric else None

                incoming_heading_en = section.get("heading_en") or ""
                incoming_text_en = section.get("text_en") or ""
                incoming_heading_te = section.get("heading_te") or ""
                incoming_text_te = section.get("text_te") or ""
                incoming_status = section.get(
                    "translation_status", "not_translated"
                )
                incoming_source = section.get("source") or ""
                incoming_chapter = (
                    str(section["chapter_number"]).strip()
                    if section.get("chapter_number") is not None and str(section["chapter_number"]).strip()
                    else None
                )

                existing = conn.execute(
                    """
                    SELECT *
                    FROM sections
                    WHERE act_code = ? AND section_number = ?
                    """,
                    (normalized_act, number_str),
                ).fetchone()

                if existing is None:
                    # Never mark a record translated unless both fields contain Telugu
                    if not (
                        has_telugu(incoming_heading_te)
                        and has_telugu(incoming_text_te)
                    ):
                        incoming_status = (
                            "failed"
                            if incoming_status == "failed"
                            else "not_translated"
                        )

                    conn.execute(
                        """
                        INSERT INTO sections (
                            act_code, section_number, heading_en, text_en,
                            heading_te, text_te, translation_status,
                            chapter_number, source, updated_at
                        )
                        VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, CURRENT_TIMESTAMP)
                        """,
                        (
                            normalized_act,
                            number_str,
                            incoming_heading_en,
                            incoming_text_en,
                            incoming_heading_te,
                            incoming_text_te,
                            incoming_status,
                            incoming_chapter,
                            incoming_source,
                        ),
                    )

                    # Maintain legacy table if present, but ONLY for numeric BNS sections
                    if legacy_exists and normalized_act == "bns" and is_numeric and number_int is not None:
                        conn.execute(
                            """
                            INSERT OR IGNORE INTO bns_sections (
                                section_number, heading_en, text_en,
                                heading_te, text_te, translation_status,
                                source, updated_at
                            )
                            VALUES (?, ?, ?, ?, ?, ?, ?, CURRENT_TIMESTAMP)
                            """,
                            (
                                number_int,
                                incoming_heading_en,
                                incoming_text_en,
                                incoming_heading_te,
                                incoming_text_te,
                                incoming_status,
                                incoming_source,
                            ),
                        )

                    inserted += 1
                    continue

                old = dict(existing)

                # Preserve existing English fields if incoming values are empty
                heading_en = incoming_heading_en or old["heading_en"]
                text_en = incoming_text_en or old["text_en"]

                # Accept incoming Telugu only when it contains Telugu characters
                heading_te = (
                    incoming_heading_te
                    if has_telugu(incoming_heading_te)
                    else old["heading_te"]
                )
                text_te = (
                    incoming_text_te
                    if has_telugu(incoming_text_te)
                    else old["text_te"]
                )

                valid_telugu = (
                    has_telugu(heading_te) and has_telugu(text_te)
                )

                # Preserve valid existing translation; never downgrade to not_translated
                if old["translation_status"] == "translated" and valid_telugu:
                    status = "translated"
                elif incoming_status == "translated" and valid_telugu:
                    status = "translated"
                elif incoming_status == "failed" and not valid_telugu:
                    status = "failed"
                elif valid_telugu and incoming_status == "translated":
                    status = "translated"
                else:
                    status = (
                        old["translation_status"]
                        if old["translation_status"] == "translated"
                        else incoming_status
                    )

                chapter_num = incoming_chapter or old["chapter_number"]

                new_values = (
                    heading_en,
                    text_en,
                    heading_te,
                    text_te,
                    status,
                    chapter_num,
                    incoming_source or old["source"],
                )
                old_values = (
                    old["heading_en"],
                    old["text_en"],
                    old["heading_te"],
                    old["text_te"],
                    old["translation_status"],
                    old["chapter_number"],
                    old["source"],
                )

                if new_values == old_values:
                    skipped += 1
                    continue

                conn.execute(
                    """
                    UPDATE sections
                    SET heading_en = ?,
                        text_en = ?,
                        heading_te = ?,
                        text_te = ?,
                        translation_status = ?,
                        chapter_number = ?,
                        source = ?,
                        updated_at = CURRENT_TIMESTAMP
                    WHERE act_code = ? AND section_number = ?
                    """,
                    (*new_values, normalized_act, number_str),
                )

                # Maintain legacy table if present, but ONLY for numeric BNS sections
                if legacy_exists and normalized_act == "bns" and is_numeric and number_int is not None:
                    conn.execute(
                        """
                        UPDATE bns_sections
                        SET heading_en = ?,
                            text_en = ?,
                            heading_te = ?,
                            text_te = ?,
                            translation_status = ?,
                            source = ?,
                            updated_at = CURRENT_TIMESTAMP
                        WHERE section_number = ?
                        """,
                        (heading_en, text_en, heading_te, text_te, status, incoming_source or old["source"], number_int),
                    )

                updated += 1

        print("Database synchronization complete.")
        print(f"New sections inserted: {inserted}")
        print(f"Existing sections updated: {updated}")
        print(f"Unchanged or invalid records skipped: {skipped}")

        return {
            "inserted": inserted,
            "updated": updated,
            "skipped": skipped,
        }
    finally:
        if should_close:
            conn.close()


def get_section(section_number, act="bns", connection=None):
    """Retrieves a section for the specified act from the authoritative unified 'sections' table."""
    if hasattr(act, "execute"):
        connection = act
        act = "bns"

    def _get(conn):
        act_code = (act or "bns").strip().lower()
        sec_num_str = str(section_number).strip()
        row = conn.execute("""
            SELECT *
            FROM sections
            WHERE act_code = ? AND (section_number = ? OR UPPER(section_number) = UPPER(?))
        """, (act_code, sec_num_str, sec_num_str)).fetchone()

        if not row:
            return None

        data = dict(row)
        if str(data["section_number"]).isdigit():
            data["section_number"] = int(data["section_number"])
        return data

    if connection is not None:
        return _get(connection)
    with get_connection() as connection:
        return _get(connection)


def update_section_translation(section_number, act="bns", heading_te="", text_te="", status="translated", connection=None):
    """
    Safely updates Telugu translation for a section in the authoritative unified 'sections' table.
    Preserves all English text, chapter associations, and metadata.
    If act is 'bns' and numeric, also updates legacy bns_sections table if it exists.
    """
    if hasattr(act, "execute"):
        connection = act
        act = "bns"

    def _update(conn):
        act_code = (act or "bns").strip().lower()
        sec_num_str = str(section_number).strip()

        row = conn.execute("""
            SELECT section_number, section_number_int, translation_status
            FROM sections
            WHERE act_code = ? AND (section_number = ? OR UPPER(section_number) = UPPER(?))
        """, (act_code, sec_num_str, sec_num_str)).fetchone()

        if not row:
            raise ValueError(f"Section {sec_num_str} not found for act '{act_code}'.")

        exact_num_str = row["section_number"]
        sec_num_int = row["section_number_int"]

        conn.execute("""
            UPDATE sections
            SET heading_te = ?,
                text_te = ?,
                translation_status = ?,
                updated_at = CURRENT_TIMESTAMP
            WHERE act_code = ? AND section_number = ?
        """, (heading_te, text_te, status, act_code, exact_num_str))

        legacy_exists = conn.execute(
            "SELECT name FROM sqlite_master WHERE type = 'table' AND name = 'bns_sections'"
        ).fetchone() is not None

        if legacy_exists and act_code == "bns" and sec_num_int is not None:
            conn.execute("""
                UPDATE bns_sections
                SET heading_te = ?,
                    text_te = ?,
                    translation_status = ?,
                    updated_at = CURRENT_TIMESTAMP
                WHERE section_number = ?
            """, (heading_te, text_te, status, sec_num_int))

        return True

    if connection is not None:
        return _update(connection)
    with get_connection() as connection:
        res = _update(connection)
        connection.commit()
        return res


def get_translation_progress(act="bns", connection=None):
    """Computes translation progress for the specified act from the authoritative unified 'sections' table."""
    if hasattr(act, "execute"):
        connection = act
        act = "bns"

    def _get(conn):
        act_code = (act or "bns").strip().lower()
        total = conn.execute("""
            SELECT COUNT(*) FROM sections
            WHERE act_code = ?
        """, (act_code,)).fetchone()[0]

        translated = conn.execute("""
            SELECT COUNT(*)
            FROM sections
            WHERE act_code = ? AND translation_status = 'translated'
        """, (act_code,)).fetchone()[0]

        return {
            "total_sections": total,
            "translated_sections": translated,
            "remaining_sections": total - translated
        }

    if connection is not None:
        return _get(connection)
    with get_connection() as connection:
        return _get(connection)


def update_section_translation(section_number, act="bns", heading_te="", text_te="", status="translated", connection=None):
    """
    Safely updates Telugu translation for a section in the authoritative unified 'sections' table.
    Preserves all English text, chapter associations, and metadata.
    If act is 'bns' and numeric, also updates legacy bns_sections table if it exists.
    """
    if hasattr(act, "execute"):
        connection = act
        act = "bns"

    def _update(conn):
        act_code = (act or "bns").strip().lower()
        sec_num_str = str(section_number).strip()

        row = conn.execute("""
            SELECT section_number, section_number_int, translation_status
            FROM sections
            WHERE act_code = ? AND (section_number = ? OR UPPER(section_number) = UPPER(?))
        """, (act_code, sec_num_str, sec_num_str)).fetchone()

        if not row:
            raise ValueError(f"Section {sec_num_str} not found for act '{act_code}'.")

        exact_num_str = row["section_number"]
        sec_num_int = row["section_number_int"]

        conn.execute("""
            UPDATE sections
            SET heading_te = ?,
                text_te = ?,
                translation_status = ?,
                updated_at = CURRENT_TIMESTAMP
            WHERE act_code = ? AND section_number = ?
        """, (heading_te, text_te, status, act_code, exact_num_str))

        legacy_exists = conn.execute(
            "SELECT name FROM sqlite_master WHERE type = 'table' AND name = 'bns_sections'"
        ).fetchone() is not None

        if legacy_exists and act_code == "bns" and sec_num_int is not None:
            conn.execute("""
                UPDATE bns_sections
                SET heading_te = ?,
                    text_te = ?,
                    translation_status = ?,
                    updated_at = CURRENT_TIMESTAMP
                WHERE section_number = ?
            """, (heading_te, text_te, status, sec_num_int))

        return True

    if connection is not None:
        return _update(connection)
    with get_connection() as connection:
        res = _update(connection)
        connection.commit()
        return res


def initialize_database(connection=None):
    """
    Idempotent initialization sequence for fresh and existing databases:
    1. Creates all tables and indexes (acts, chapters, sections, bns_sections).
    2. Registers supported legislation acts (bns, bnss).
    3. Populates unified sections from sections_legacy_translations.json if sections is empty.
    4. Migrates any missing records from legacy bns_sections if present.
    """
    create_tables(connection)
    register_acts(connection)
    import_sections(connection)
    migrate_bns_to_sections(connection)


if __name__ == "__main__":
    initialize_database()

    print("\nTranslation progress:")
    print(get_translation_progress())
