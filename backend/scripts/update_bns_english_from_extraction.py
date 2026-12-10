import argparse
import json
import sqlite3
import shutil
from pathlib import Path
from datetime import datetime

ROOT = Path(__file__).resolve().parents[2]
SOURCE = ROOT / "backend/data/laws/bns/bns_sections_translation_backup.json"
DB = ROOT / "backend/data/lexindia.db"


def load_source():
    data = json.loads(SOURCE.read_text(encoding="utf-8"))

    records = {}
    chapter_names = {}

    for item in data:
        if str(item.get("act_code", "")).lower() != "bns":
            raise ValueError("Source contains a non-BNS record.")

        number = str(item["section_number"])
        key = ("bns", number)

        if key in records:
            raise ValueError(f"Duplicate source section: {number}")

        heading = item.get("heading_en", "").strip()
        text = item.get("text_en", "").strip()
        chapter = str(item["chapter_number"])
        chapter_title = item.get("chapter_title", "").strip()

        if not heading or not text or not chapter_title:
            raise ValueError(f"Incomplete English data: section {number}")

        if item.get("act_code") != "bns":
            raise ValueError(f"Unexpected act code in section {number}")

        if chapter in chapter_names and chapter_names[chapter] != chapter_title:
            raise ValueError(f"Conflicting chapter titles: {chapter}")

        chapter_names[chapter] = chapter_title

        records[key] = {
            "heading_en": heading,
            "text_en": text,
            "chapter_number": chapter,
        }

    if len(records) != 358:
        raise ValueError(f"Expected 358 sections, found {len(records)}")

    if len(chapter_names) != 20:
        raise ValueError(f"Expected 20 chapters, found {len(chapter_names)}")

    return records, chapter_names


def snapshot(conn):
    return {
        "bns_telugu": conn.execute("""
            SELECT section_number, heading_te, text_te,
                   chapter_name_te, translation_status,
                   translation_provenance
            FROM sections
            WHERE act_code='bns'
            ORDER BY section_number
        """).fetchall(),

        "other_laws": conn.execute("""
            SELECT * FROM sections
            WHERE act_code IN ('bnss', 'bsa')
            ORDER BY act_code, section_number
        """).fetchall(),

        "legacy_bns": conn.execute("""
            SELECT * FROM bns_sections ORDER BY section_number
        """).fetchall(),

        "chapter_telugu": conn.execute("""
            SELECT chapter_number, heading_te,
                   heading_te_aliases, all_supplied_chapter_names
            FROM chapters
            WHERE act_code='bns'
            ORDER BY chapter_number
        """).fetchall(),
    }


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument(
        "--apply",
        action="store_true",
        help="Apply the migration. Without this flag, only preview."
    )
    args = parser.parse_args()

    if not SOURCE.exists() or not DB.exists():
        raise FileNotFoundError("Source JSON or database not found.")

    records, chapter_names = load_source()

    conn = sqlite3.connect(DB)
    conn.row_factory = sqlite3.Row

    try:
        existing = {
            ("bns", str(row["section_number"]))
            for row in conn.execute("""
                SELECT section_number FROM sections
                WHERE act_code='bns'
            """)
        }

        if existing != set(records):
            raise ValueError(
                f"Database/source mismatch. "
                f"Missing: {set(records) - existing}; "
                f"Extra: {existing - set(records)}"
            )

        existing_chapters = {
            str(row["chapter_number"])
            for row in conn.execute("""
                SELECT chapter_number FROM chapters
                WHERE act_code='bns'
            """)
        }

        if existing_chapters != set(chapter_names):
            raise ValueError(
                f"Chapter mismatch. "
                f"Missing: {set(chapter_names) - existing_chapters}; "
                f"Extra: {existing_chapters - set(chapter_names)}"
            )

        changes = []

        for key, item in records.items():
            old = conn.execute("""
                SELECT heading_en, text_en, chapter_number
                FROM sections
                WHERE act_code=? AND section_number=?
            """, key).fetchone()

            if tuple(old) != (
                item["heading_en"],
                item["text_en"],
                item["chapter_number"],
            ):
                changes.append(key[1])

        chapter_changes = []

        for number, heading in chapter_names.items():
            old = conn.execute("""
                SELECT heading_en FROM chapters
                WHERE act_code='bns' AND chapter_number=?
            """, (number,)).fetchone()

            if old[0] != heading:
                chapter_changes.append(number)

        print("\n=== BNS ENGLISH MIGRATION PREVIEW ===")
        print("Source sections:", len(records))
        print("Sections requiring updates:", len(changes))
        print("Chapter headings requiring updates:", len(chapter_changes))
        print("Section numbers:", ", ".join(changes[:30]))
        print("Chapter numbers:", ", ".join(chapter_changes))

        if not args.apply:
            print("\nDRY RUN ONLY. Database was not modified.")
            print("Review the preview, then use --apply.")
            return

        timestamp = datetime.now().strftime("%Y%m%d_%H%M%S")
        backup = DB.with_name(
            f"{DB.stem}.before_bns_english_{timestamp}{DB.suffix}"
        )

        backup_conn = sqlite3.connect(backup)
        try:
            conn.backup(backup_conn)
        finally:
            backup_conn.close()

        print("\nBackup created:", backup)

        before = snapshot(conn)

        try:
            conn.execute("BEGIN IMMEDIATE")

            for (act_code, number), item in records.items():
                conn.execute("""
                    UPDATE sections
                    SET heading_en=?, text_en=?, chapter_number=?
                    WHERE act_code=? AND section_number=?
                """, (
                    item["heading_en"],
                    item["text_en"],
                    item["chapter_number"],
                    act_code,
                    number,
                ))

            for number, heading in chapter_names.items():
                conn.execute("""
                    UPDATE chapters
                    SET heading_en=?
                    WHERE act_code='bns' AND chapter_number=?
                """, (heading, number))

            after = snapshot(conn)

            if before != after:
                raise RuntimeError(
                    "Protected data changed. Rolling back."
                )

            conn.commit()

        except Exception:
            conn.rollback()
            raise

        print("\n=== MIGRATION SUCCESS ===")
        print("BNS sections processed:", len(records))
        print("BNS chapter headings processed:", len(chapter_names))
        print("Telugu data: unchanged")
        print("BNSS/BSA data: unchanged")
        print("Legacy bns_sections: unchanged")
        print("Backup:", backup)

    finally:
        conn.close()


if __name__ == "__main__":
    main()
