"""
BNS Chapter Synchronization and Section-to-Chapter Linking Migration Script.

This script synchronizes BNS chapters into SQLite and links all 358 existing BNS
sections to their respective chapters with strict transactional safety and
preservation of all English and Telugu legal text.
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
LAWS_DIR = DATA_DIR / "laws"
BNS_CHAPTERS_JSON = LAWS_DIR / "bns" / "chapters.json"
BNS_SECTIONS_JSON = LAWS_DIR / "bns" / "sections.json"
BNS_LEGACY_JSON = LAWS_DIR / "bns" / "sections_legacy_translations.json"

# Import helper functions
sys.path.insert(0, str(BACKEND_DIR))
from database import import_chapters, link_sections_to_chapters


def hash_file(path: Path) -> str:
    h = hashlib.sha256()
    with open(path, "rb") as f:
        while chunk := f.read(65536):
            h.update(chunk)
    return h.hexdigest()


def run_migration():
    print(f"Authoritative Database: {DB_PATH}")
    db_sha_before = hash_file(DB_PATH)
    print(f"Pre-migration DB SHA-256: {db_sha_before}")

    conn = sqlite3.connect(DB_PATH)
    conn.row_factory = sqlite3.Row
    conn.execute("PRAGMA foreign_keys = ON")

    # 1. Capture Pre-Migration Snapshots
    pre_bns_ch_cnt = conn.execute("SELECT COUNT(*) FROM chapters WHERE act_code = 'bns'").fetchone()[0]
    pre_bnss_ch_cnt = conn.execute("SELECT COUNT(*) FROM chapters WHERE act_code = 'bnss'").fetchone()[0]
    pre_bns_sec_cnt = conn.execute("SELECT COUNT(*) FROM sections WHERE act_code = 'bns'").fetchone()[0]
    pre_bnss_sec_cnt = conn.execute("SELECT COUNT(*) FROM sections WHERE act_code = 'bnss'").fetchone()[0]

    pre_bns_sections = {
        r["section_number"]: dict(r)
        for r in conn.execute("SELECT * FROM sections WHERE act_code = 'bns'").fetchall()
    }
    pre_bnss_sections = {
        r["section_number"]: dict(r)
        for r in conn.execute("SELECT * FROM sections WHERE act_code = 'bnss'").fetchall()
    }
    pre_bnss_chapters = {
        r["chapter_number"]: dict(r)
        for r in conn.execute("SELECT * FROM chapters WHERE act_code = 'bnss'").fetchall()
    }

    print("\n--- PRE-MIGRATION STATE ---")
    print(f"BNS Chapters: {pre_bns_ch_cnt} (Expected: 0)")
    print(f"BNSS Chapters: {pre_bnss_ch_cnt} (Expected: 39)")
    print(f"BNS Sections: {pre_bns_sec_cnt} (Expected: 358)")
    print(f"BNSS Sections: {pre_bnss_sec_cnt} (Expected: 531)")

    assert pre_bns_ch_cnt == 0, f"BNS chapters already exist: {pre_bns_ch_cnt}"
    assert pre_bnss_ch_cnt == 39, f"Unexpected BNSS chapter count: {pre_bnss_ch_cnt}"
    assert pre_bns_sec_cnt == 358, f"Unexpected BNS section count: {pre_bns_sec_cnt}"
    assert pre_bnss_sec_cnt == 531, f"Unexpected BNSS section count: {pre_bnss_sec_cnt}"

    # 2. Transactional Migration
    try:
        with conn:
            print("\nExecuting Phase 3: Inserting BNS chapters...")
            ch_res = import_chapters(connection=conn, act_code="bns")
            print(f"  Inserted: {ch_res['inserted']}, Updated: {ch_res['updated']}, Total: {ch_res['total']}")
            assert ch_res["inserted"] == 20, f"Expected 20 chapters inserted, got {ch_res['inserted']}"

            print("\nExecuting Phase 4: Linking all BNS sections...")
            sec_res = link_sections_to_chapters(connection=conn, act_code="bns")
            print(f"  Linked: {sec_res['linked']}, Total: {sec_res['total']}")
            assert sec_res["linked"] == 358, f"Expected 358 sections linked, got {sec_res['linked']}"

            print("\nExecuting Phase 6: Post-Migration Validations...")
            # SQLite integrity check
            integrity = conn.execute("PRAGMA integrity_check").fetchone()[0]
            assert integrity == "ok", f"Integrity check failed: {integrity}"
            print("  ✓ PRAGMA integrity_check: ok")

            # Foreign key check
            fk_violations = conn.execute("PRAGMA foreign_key_check").fetchall()
            assert len(fk_violations) == 0, f"Foreign key check failed: {fk_violations}"
            print("  ✓ PRAGMA foreign_key_check: 0 violations")

            # Post-migration chapter and section counts
            post_bns_ch_cnt = conn.execute("SELECT COUNT(*) FROM chapters WHERE act_code = 'bns'").fetchone()[0]
            post_bnss_ch_cnt = conn.execute("SELECT COUNT(*) FROM chapters WHERE act_code = 'bnss'").fetchone()[0]
            post_bns_sec_cnt = conn.execute("SELECT COUNT(*) FROM sections WHERE act_code = 'bns'").fetchone()[0]
            post_bnss_sec_cnt = conn.execute("SELECT COUNT(*) FROM sections WHERE act_code = 'bnss'").fetchone()[0]

            assert post_bns_ch_cnt == 20, f"Expected 20 BNS chapters, got {post_bns_ch_cnt}"
            assert post_bnss_ch_cnt == 39, f"Expected 39 BNSS chapters, got {post_bnss_ch_cnt}"
            assert post_bns_sec_cnt == 358, f"Expected 358 BNS sections, got {post_bns_sec_cnt}"
            assert post_bnss_sec_cnt == 531, f"Expected 531 BNSS sections, got {post_bnss_sec_cnt}"
            print(f"  ✓ Post-migration Chapter Counts: BNS = {post_bns_ch_cnt}, BNSS = {post_bnss_ch_cnt}")
            print(f"  ✓ Post-migration Section Counts: BNS = {post_bns_sec_cnt}, BNSS = {post_bnss_sec_cnt}")

            # Relationship completeness
            unlinked_bns = conn.execute(
                "SELECT COUNT(*) FROM sections WHERE act_code = 'bns' AND (chapter_number IS NULL OR chapter_number = '')"
            ).fetchone()[0]
            assert unlinked_bns == 0, f"Found {unlinked_bns} unlinked BNS sections"
            print("  ✓ All 358 BNS sections have valid chapter assignments")

            # Match chapter numbers against canonical sections.json
            with open(BNS_SECTIONS_JSON, "r", encoding="utf-8") as f:
                canonical_sections = json.load(f)
            expected_sec_ch = {
                str(s["section_number"]).strip(): str(s["chapter_number"]).strip()
                for s in canonical_sections
            }
            db_sec_ch = {
                r["section_number"]: r["chapter_number"]
                for r in conn.execute(
                    "SELECT section_number, chapter_number FROM sections WHERE act_code = 'bns'"
                ).fetchall()
            }
            assert expected_sec_ch == db_sec_ch, "Chapter assignments do not match canonical sections.json exactly!"
            print("  ✓ All 358 BNS chapter assignments match canonical sections.json exactly")

            # Verify no cross-act linkage
            cross_links = conn.execute("""
                SELECT s.section_number, s.chapter_number, c.act_code
                FROM sections s
                JOIN chapters c ON s.act_code = c.act_code AND s.chapter_number = c.chapter_number
                WHERE s.act_code = 'bns' AND c.act_code != 'bns'
            """).fetchall()
            assert len(cross_links) == 0, f"Found cross-act links: {cross_links}"
            print("  ✓ No BNS section linked to a BNSS chapter")

            # No duplicate chapters or sections
            dup_chapters = conn.execute(
                "SELECT act_code, chapter_number, COUNT(*) FROM chapters GROUP BY act_code, chapter_number HAVING COUNT(*) > 1"
            ).fetchall()
            assert len(dup_chapters) == 0, f"Duplicate chapters: {dup_chapters}"
            dup_sections = conn.execute(
                "SELECT act_code, section_number, COUNT(*) FROM sections GROUP BY act_code, section_number HAVING COUNT(*) > 1"
            ).fetchall()
            assert len(dup_sections) == 0, f"Duplicate sections: {dup_sections}"
            print("  ✓ No duplicate chapters or sections")

            # Character-for-character comparison against sections_legacy_translations.json
            with open(BNS_LEGACY_JSON, "r", encoding="utf-8") as f:
                legacy_translations = json.load(f)
            legacy_by_num = {str(r["section_number"]).strip(): r for r in legacy_translations}

            for sec_num, leg in legacy_by_num.items():
                curr = conn.execute(
                    "SELECT * FROM sections WHERE act_code = 'bns' AND section_number = ?",
                    (sec_num,)
                ).fetchone()
                assert curr["heading_te"] == leg["heading_te"], f"heading_te mismatch at sec {sec_num}"
                assert curr["text_te"] == leg["text_te"], f"text_te mismatch at sec {sec_num}"
                assert curr["translation_status"] == leg["translation_status"], f"status mismatch at sec {sec_num}"
            print("  ✓ Character-for-character Telugu match verified across all 358 BNS sections against legacy JSON")

            # English text preservation check
            for sec_num, pre in pre_bns_sections.items():
                curr = conn.execute(
                    "SELECT * FROM sections WHERE act_code = 'bns' AND section_number = ?",
                    (sec_num,)
                ).fetchone()
                assert curr["heading_en"] == pre["heading_en"], f"heading_en changed at sec {sec_num}"
                assert curr["text_en"] == pre["text_en"], f"text_en changed at sec {sec_num}"
                assert curr["heading_te"] == pre["heading_te"], f"heading_te changed at sec {sec_num}"
                assert curr["text_te"] == pre["text_te"], f"text_te changed at sec {sec_num}"
                assert curr["translation_status"] == pre["translation_status"], f"status changed at sec {sec_num}"
            print("  ✓ English & Telugu text preservation verified across all 358 BNS sections before vs after")

            # BNSS preservation check
            post_bnss_sections = {
                r["section_number"]: dict(r)
                for r in conn.execute("SELECT * FROM sections WHERE act_code = 'bnss'").fetchall()
            }
            post_bnss_chapters = {
                r["chapter_number"]: dict(r)
                for r in conn.execute("SELECT * FROM chapters WHERE act_code = 'bnss'").fetchall()
            }
            assert pre_bnss_sections == post_bnss_sections, "BNSS sections modified during BNS sync!"
            assert pre_bnss_chapters == post_bnss_chapters, "BNSS chapters modified during BNS sync!"
            print("  ✓ BNSS chapters and sections 100% identical before vs after")

            # Specific preservation check on Sections 62 and 358
            for num in ["62", "358"]:
                row = conn.execute(
                    "SELECT * FROM sections WHERE act_code = 'bns' AND section_number = ?",
                    (num,)
                ).fetchone()
                leg = legacy_by_num[num]
                assert row["heading_te"] == leg["heading_te"]
                assert row["text_te"] == leg["text_te"]
                assert row["translation_status"] == "translated"
                print(f"  ✓ Section {num} Telugu verified with exact fidelity (len={len(row['text_te'])})")

            # Legacy table bns_sections preservation check
            post_legacy_cnt = conn.execute("SELECT COUNT(*) FROM bns_sections").fetchone()[0]
            assert post_legacy_cnt == 358, f"Legacy table count changed: {post_legacy_cnt}"
            print(f"  ✓ Legacy bns_sections table intact ({post_legacy_cnt} rows)")

        print("\nTRANSACTION COMMITTED SUCCESSFULLY.")

    except Exception as e:
        print(f"\nERROR OCCURRED: {e}. Transaction rolled back.")
        conn.close()
        raise

    conn.close()
    db_sha_after = hash_file(DB_PATH)
    print(f"\nPost-migration DB SHA-256: {db_sha_after}")
    print("Migration and Verification COMPLETE.")


if __name__ == "__main__":
    run_migration()

