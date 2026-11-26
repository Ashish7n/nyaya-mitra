"""
LexIndia-AI Database Integrity Verification Utility.

Performs PRAGMA integrity checks, foreign key validation, schema checks,
and verifies chapter and section counts across all three statutes.
"""

import sqlite3
import sys
from pathlib import Path

BACKEND_DIR = Path(__file__).resolve().parent.parent.parent
DB_PATH = BACKEND_DIR / "data" / "lexindia.db"


def verify_database():
    if not DB_PATH.exists():
        print(f"ERROR: Database file not found at {DB_PATH}")
        sys.exit(1)

    print(f"Connecting to authoritative database: {DB_PATH}")
    conn = sqlite3.connect(DB_PATH)
    conn.row_factory = sqlite3.Row
    cursor = conn.cursor()

    # 1. PRAGMA integrity_check
    cursor.execute("PRAGMA integrity_check")
    integrity_rows = cursor.fetchall()
    integrity_ok = len(integrity_rows) == 1 and integrity_rows[0][0] == "ok"
    print(f"PRAGMA integrity_check: {'PASSED (ok)' if integrity_ok else 'FAILED: ' + str(integrity_rows)}")

    # 2. PRAGMA foreign_key_check
    cursor.execute("PRAGMA foreign_key_check")
    fk_errors = cursor.fetchall()
    fk_ok = len(fk_errors) == 0
    print(f"PRAGMA foreign_key_check: {'PASSED (0 violations)' if fk_ok else f'FAILED ({len(fk_errors)} violations)'}")

    # 3. Acts
    cursor.execute("SELECT act_code, official_title, short_name, enactment_year FROM acts ORDER BY act_code")
    acts = cursor.fetchall()
    print(f"\nRegistered Acts ({len(acts)}):")
    for a in acts:
        print(f"  [{a['act_code'].upper()}] {a['official_title']} ({a['enactment_year']})")

    # 4. Chapters
    cursor.execute("SELECT act_code, COUNT(*) as cnt FROM chapters GROUP BY act_code ORDER BY act_code")
    chapter_counts = {r["act_code"]: r["cnt"] for r in cursor.fetchall()}
    print(f"\nChapters by Act:")
    for act, expected in [("bns", 20), ("bnss", 39), ("bsa", 12)]:
        cnt = chapter_counts.get(act, 0)
        status = "OK" if cnt == expected else f"MISMATCH (Expected {expected})"
        print(f"  {act.upper():<6}: {cnt:>2} chapters [{status}]")

    # 5. Sections
    cursor.execute("""
        SELECT
            act_code,
            COUNT(*) as total,
            SUM(CASE WHEN translation_status = 'translated' THEN 1 ELSE 0 END) as translated,
            SUM(CASE WHEN translation_status = 'not_translated' THEN 1 ELSE 0 END) as not_translated,
            SUM(CASE WHEN translation_status = 'failed' THEN 1 ELSE 0 END) as failed
        FROM sections
        GROUP BY act_code
        ORDER BY act_code
    """)
    section_rows = cursor.fetchall()
    print(f"\nSections by Act:")
    expected_sections = {"bns": 358, "bnss": 531, "bsa": 170}
    for r in section_rows:
        act = r["act_code"]
        exp = expected_sections.get(act, 0)
        status = "OK" if r["total"] == exp else f"MISMATCH (Expected {exp})"
        print(
            f"  {act.upper():<6}: {r['total']:>4} total [{status}] | "
            f"Translated: {r['translated']:>4} | "
            f"Not Translated: {r['not_translated']:>4} | "
            f"Failed: {r['failed']:>4}"
        )

    # 6. Legacy bns_sections table check
    legacy_exists = cursor.execute(
        "SELECT name FROM sqlite_master WHERE type='table' AND name='bns_sections'"
    ).fetchone() is not None
    if legacy_exists:
        legacy_count = cursor.execute("SELECT COUNT(*) FROM bns_sections").fetchone()[0]
        print(f"\nLegacy bns_sections table: PRESENT ({legacy_count} records)")

    conn.close()
    return integrity_ok and fk_ok


if __name__ == "__main__":
    success = verify_database()
    if not success:
        sys.exit(1)

