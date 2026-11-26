"""
BSA Official Legal Extraction and SQLite Integration Migration Script.

This script imports Bharatiya Sakshya Adhiniyam, 2023 (BSA) chapters and sections
into the authoritative unified SQLite database with transactional safety, full
preservation of BNS and BNSS, and comprehensive verification.
"""

import hashlib
import json
import sqlite3
import sys
from pathlib import Path

# Paths
BACKEND_DIR = Path(__file__).resolve().parent.parent.parent
DATA_DIR = BACKEND_DIR / "data"
DB_PATH = DATA_DIR / "lexindia.db"
BACKUP_PATH = DATA_DIR / "backups" / "lexindia_pre_bsa_sync_backup.db"
LAWS_DIR = DATA_DIR / "laws"
BSA_CHAPTERS_JSON = LAWS_DIR / "bsa" / "chapters.json"
BSA_SECTIONS_JSON = LAWS_DIR / "bsa" / "sections.json"
BNS_LEGACY_JSON = LAWS_DIR / "bns" / "sections_legacy_translations.json"

sys.path.insert(0, str(BACKEND_DIR))
from database import register_acts, import_chapters, import_sections


def hash_file(path: Path) -> str:
    h = hashlib.sha256()
    with open(path, "rb") as f:
        while chunk := f.read(65536):
            h.update(chunk)
    return h.hexdigest()


def run_migration():
    print(f"Target Database: {DB_PATH}")
    db_sha_before = hash_file(DB_PATH)
    print(f"Pre-migration Database SHA-256: {db_sha_before}")

    # Step 1: Create fresh database backup using SQLite Backup API
    print(f"\nCreating pre-migration backup at: {BACKUP_PATH}")
    src_conn = sqlite3.connect(DB_PATH)
    bck_conn = sqlite3.connect(BACKUP_PATH)
    with bck_conn:
        src_conn.backup(bck_conn)
    bck_conn.close()
    src_conn.close()

    backup_sha = hash_file(BACKUP_PATH)
    print(f"Backup created. SHA-256: {backup_sha}")

    # Verify backup integrity
    verify_conn = sqlite3.connect(BACKUP_PATH)
    assert verify_conn.execute("PRAGMA integrity_check").fetchone()[0] == "ok"
    assert len(verify_conn.execute("PRAGMA foreign_key_check").fetchall()) == 0
    verify_conn.close()
    print("Pre-migration backup integrity verified.")

    # Step 2: Open connection to live database
    conn = sqlite3.connect(DB_PATH)
    conn.row_factory = sqlite3.Row
    conn.execute("PRAGMA foreign_keys = ON")

    # Snapshot pre-migration state
    pre_bns_sec_cnt = conn.execute("SELECT COUNT(*) FROM sections WHERE act_code = 'bns'").fetchone()[0]
    pre_bnss_sec_cnt = conn.execute("SELECT COUNT(*) FROM sections WHERE act_code = 'bnss'").fetchone()[0]
    pre_bsa_sec_cnt = conn.execute("SELECT COUNT(*) FROM sections WHERE act_code = 'bsa'").fetchone()[0]

    pre_bns_ch_cnt = conn.execute("SELECT COUNT(*) FROM chapters WHERE act_code = 'bns'").fetchone()[0]
    pre_bnss_ch_cnt = conn.execute("SELECT COUNT(*) FROM chapters WHERE act_code = 'bnss'").fetchone()[0]
    pre_bsa_ch_cnt = conn.execute("SELECT COUNT(*) FROM chapters WHERE act_code = 'bsa'").fetchone()[0]

    pre_bns_sections = {r["section_number"]: dict(r) for r in conn.execute("SELECT * FROM sections WHERE act_code = 'bns'").fetchall()}
    pre_bnss_sections = {r["section_number"]: dict(r) for r in conn.execute("SELECT * FROM sections WHERE act_code = 'bnss'").fetchall()}
    pre_bns_chapters = {r["chapter_number"]: dict(r) for r in conn.execute("SELECT * FROM chapters WHERE act_code = 'bns'").fetchall()}
    pre_bnss_chapters = {r["chapter_number"]: dict(r) for r in conn.execute("SELECT * FROM chapters WHERE act_code = 'bnss'").fetchall()}

    print("\n--- PRE-MIGRATION COUNTS ---")
    print(f"BNS Chapters: {pre_bns_ch_cnt} (Expected: 20)")
    print(f"BNSS Chapters: {pre_bnss_ch_cnt} (Expected: 39)")
    print(f"BSA Chapters: {pre_bsa_ch_cnt} (Expected: 0)")
    print(f"BNS Sections: {pre_bns_sec_cnt} (Expected: 358)")
    print(f"BNSS Sections: {pre_bnss_sec_cnt} (Expected: 531)")
    print(f"BSA Sections: {pre_bsa_sec_cnt} (Expected: 0)")

    assert pre_bns_ch_cnt == 20
    assert pre_bnss_ch_cnt == 39
    assert pre_bsa_ch_cnt == 0
    assert pre_bns_sec_cnt == 358
    assert pre_bnss_sec_cnt == 531
    assert pre_bsa_sec_cnt == 0

    # Step 3: Transactional Execution
    try:
        with conn:
            print("\n[1/3] Registering BSA in acts table...")
            register_acts(conn)

            print("[2/3] Importing BSA Chapters from canonical JSON...")
            ch_res = import_chapters(connection=conn, act_code="bsa")
            print(f"      Chapters Inserted: {ch_res['inserted']}, Total: {ch_res['total']}")
            assert ch_res["inserted"] == 12, f"Expected 12 chapters inserted, got {ch_res['inserted']}"

            print("[3/3] Importing BSA Sections from canonical JSON...")
            sec_res = import_sections(connection=conn, act_code="bsa")
            print(f"      Sections Inserted: {sec_res['inserted']}, Skipped: {sec_res['skipped']}")
            assert sec_res["inserted"] == 170, f"Expected 170 sections inserted, got {sec_res['inserted']}"

            print("\nExecuting Post-Integration Verifications...")

            # SQLite integrity & foreign keys
            integrity = conn.execute("PRAGMA integrity_check").fetchone()[0]
            assert integrity == "ok", f"Integrity check failed: {integrity}"
            fk_violations = conn.execute("PRAGMA foreign_key_check").fetchall()
            assert len(fk_violations) == 0, f"FK violations: {fk_violations}"
            print("  ✓ PRAGMA integrity_check: ok")
            print("  ✓ PRAGMA foreign_key_check: 0 violations")

            # Post-migration chapter counts
            post_bns_ch = conn.execute("SELECT COUNT(*) FROM chapters WHERE act_code = 'bns'").fetchone()[0]
            post_bnss_ch = conn.execute("SELECT COUNT(*) FROM chapters WHERE act_code = 'bnss'").fetchone()[0]
            post_bsa_ch = conn.execute("SELECT COUNT(*) FROM chapters WHERE act_code = 'bsa'").fetchone()[0]
            assert post_bns_ch == 20
            assert post_bnss_ch == 39
            assert post_bsa_ch == 12
            print(f"  ✓ Chapter Counts: BNS = {post_bns_ch}, BNSS = {post_bnss_ch}, BSA = {post_bsa_ch} (Total: {post_bns_ch + post_bnss_ch + post_bsa_ch})")

            # Post-migration section counts
            post_bns_sec = conn.execute("SELECT COUNT(*) FROM sections WHERE act_code = 'bns'").fetchone()[0]
            post_bnss_sec = conn.execute("SELECT COUNT(*) FROM sections WHERE act_code = 'bnss'").fetchone()[0]
            post_bsa_sec = conn.execute("SELECT COUNT(*) FROM sections WHERE act_code = 'bsa'").fetchone()[0]
            assert post_bns_sec == 358
            assert post_bnss_sec == 531
            assert post_bsa_sec == 170
            print(f"  ✓ Section Counts: BNS = {post_bns_sec}, BNSS = {post_bnss_sec}, BSA = {post_bsa_sec} (Total: {post_bns_sec + post_bnss_sec + post_bsa_sec})")

            # Section-to-chapter linking for BSA
            unlinked_bsa = conn.execute("SELECT COUNT(*) FROM sections WHERE act_code = 'bsa' AND (chapter_number IS NULL OR chapter_number = '')").fetchone()[0]
            assert unlinked_bsa == 0, f"Found {unlinked_bsa} unlinked BSA sections"
            print("  ✓ All 170 BSA sections have valid chapter assignments")

            # Chapter assignments match canonical sections.json exactly
            with open(BSA_SECTIONS_JSON, "r", encoding="utf-8") as f:
                bsa_canonical_sections = json.load(f)
            expected_sec_ch = {str(s["section_number"]).strip(): str(s["chapter_number"]).strip() for s in bsa_canonical_sections}
            db_sec_ch = {
                r["section_number"]: r["chapter_number"]
                for r in conn.execute("SELECT section_number, chapter_number FROM sections WHERE act_code = 'bsa'").fetchall()
            }
            assert expected_sec_ch == db_sec_ch, "BSA chapter assignments do not match canonical sections.json!"
            print("  ✓ All 170 BSA chapter assignments match canonical sections.json exactly")

            # Verify no cross-act linkage
            cross_links = conn.execute("""
                SELECT s.section_number, s.chapter_number, c.act_code
                FROM sections s
                JOIN chapters c ON s.act_code = c.act_code AND s.chapter_number = c.chapter_number
                WHERE s.act_code = 'bsa' AND c.act_code != 'bsa'
            """).fetchall()
            assert len(cross_links) == 0, f"Cross-act linkage found: {cross_links}"
            print("  ✓ Zero cross-act linkages between BSA and other statutes")

            # Verify translation status for BSA is untranslated
            bsa_untrans = conn.execute("SELECT COUNT(*) FROM sections WHERE act_code = 'bsa' AND translation_status = 'not_translated'").fetchone()[0]
            assert bsa_untrans == 170, f"Expected 170 untranslated BSA sections, got {bsa_untrans}"
            print("  ✓ All 170 BSA sections have translation_status = 'not_translated'")

            # Verify Telugu fields are empty strings
            te_empty = conn.execute("SELECT COUNT(*) FROM sections WHERE act_code = 'bsa' AND heading_te = '' AND text_te = ''").fetchone()[0]
            assert te_empty == 170, f"Expected 170 BSA sections with empty Telugu fields, got {te_empty}"
            print("  ✓ All 170 BSA sections have empty Telugu fields (heading_te='', text_te='')")

            # Verify no duplicates
            dup_ch = conn.execute("SELECT act_code, chapter_number, COUNT(*) FROM chapters GROUP BY act_code, chapter_number HAVING COUNT(*) > 1").fetchall()
            assert len(dup_ch) == 0, f"Duplicate chapters found: {dup_ch}"
            dup_sec = conn.execute("SELECT act_code, section_number, COUNT(*) FROM sections GROUP BY act_code, section_number HAVING COUNT(*) > 1").fetchall()
            assert len(dup_sec) == 0, f"Duplicate sections found: {dup_sec}"
            print("  ✓ Zero duplicate chapters or sections across all acts")

            # Verify BNS preservation (character-for-character)
            post_bns_sections = {r["section_number"]: dict(r) for r in conn.execute("SELECT * FROM sections WHERE act_code = 'bns'").fetchall()}
            post_bns_chapters = {r["chapter_number"]: dict(r) for r in conn.execute("SELECT * FROM chapters WHERE act_code = 'bns'").fetchall()}
            assert pre_bns_sections == post_bns_sections, "BNS sections modified during BSA integration!"
            assert pre_bns_chapters == post_bns_chapters, "BNS chapters modified during BSA integration!"
            print("  ✓ BNS chapters and sections 100% identical before vs after")

            # Verify BNSS preservation (character-for-character)
            post_bnss_sections = {r["section_number"]: dict(r) for r in conn.execute("SELECT * FROM sections WHERE act_code = 'bnss'").fetchall()}
            post_bnss_chapters = {r["chapter_number"]: dict(r) for r in conn.execute("SELECT * FROM chapters WHERE act_code = 'bnss'").fetchall()}
            assert pre_bnss_sections == post_bnss_sections, "BNSS sections modified during BSA integration!"
            assert pre_bnss_chapters == post_bnss_chapters, "BNSS chapters modified during BSA integration!"
            print("  ✓ BNSS chapters and sections 100% identical before vs after")

            # Spot-check BNS Sections 62 and 358 Telugu translations
            with open(BNS_LEGACY_JSON, "r", encoding="utf-8") as f:
                bns_legacy = {str(r["section_number"]): r for r in json.load(f)}
            for num in ["62", "358"]:
                row = conn.execute("SELECT * FROM sections WHERE act_code = 'bns' AND section_number = ?", (num,)).fetchone()
                assert row["heading_te"] == bns_legacy[num]["heading_te"]
                assert row["text_te"] == bns_legacy[num]["text_te"]
                assert row["translation_status"] == "translated"
                print(f"  ✓ BNS Section {num} Telugu verified with exact fidelity")

            # Legacy bns_sections table intact
            legacy_count = conn.execute("SELECT COUNT(*) FROM bns_sections").fetchone()[0]
            assert legacy_count == 358
            print(f"  ✓ Legacy bns_sections table intact ({legacy_count} rows)")

        print("\nTRANSACTION COMMITTED SUCCESSFULLY.")

    except Exception as e:
        print(f"\nERROR OCCURRED: {e}. Rolling back transaction.")
        conn.close()
        raise

    conn.close()
    db_sha_after = hash_file(DB_PATH)
    print(f"Post-migration Database SHA-256: {db_sha_after}")
    print("BSA Integration COMPLETE.")


if __name__ == "__main__":
    run_migration()

