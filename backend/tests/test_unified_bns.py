import json
import shutil
import sqlite3
import tempfile
from pathlib import Path
import pytest
from fastapi.testclient import TestClient

from database import (
    DATABASE_PATH,
    JSON_PATH,
    create_tables,
    register_acts,
    import_sections,
    get_section,
    get_translation_progress,
    initialize_database,
)
from main import app


@pytest.fixture
def fresh_temp_db():
    """Provides a connection to a completely new, empty SQLite database."""
    temp_dir = tempfile.mkdtemp()
    db_path = Path(temp_dir) / "fresh_lexindia.db"

    connection = sqlite3.connect(db_path)
    connection.row_factory = sqlite3.Row
    connection.execute("PRAGMA foreign_keys = ON")

    yield connection

    connection.close()
    shutil.rmtree(temp_dir, ignore_errors=True)


@pytest.fixture
def isolated_db_copy():
    """Provides an isolated copy of the real database for non-destructive testing."""
    temp_dir = tempfile.mkdtemp()
    copy_path = Path(temp_dir) / "isolated_lexindia.db"
    shutil.copy2(DATABASE_PATH, copy_path)

    connection = sqlite3.connect(copy_path)
    connection.row_factory = sqlite3.Row
    connection.execute("PRAGMA foreign_keys = ON")

    yield connection

    connection.close()
    shutil.rmtree(temp_dir, ignore_errors=True)


def test_fresh_database_initialization(fresh_temp_db):
    """
    Requirements 9 & 10:
    Verifies that running initialize_database on a brand-new installation
    populates the unified 'sections' table and does not leave it empty.
    """
    initialize_database(fresh_temp_db)

    # 1. Acts table has registered acts
    acts = fresh_temp_db.execute("SELECT act_code FROM acts ORDER BY act_code").fetchall()
    act_codes = [r["act_code"] for r in acts]
    assert "bns" in act_codes
    assert "bnss" in act_codes

    # 2. Unified sections table has all 358 BNS records
    bns_count = fresh_temp_db.execute(
        "SELECT COUNT(*) FROM sections WHERE act_code = 'bns'"
    ).fetchone()[0]
    assert bns_count == 358

    # 3. Chapter numbers are all NULL
    non_null_chapters = fresh_temp_db.execute(
        "SELECT COUNT(*) FROM sections WHERE act_code = 'bns' AND chapter_number IS NOT NULL"
    ).fetchone()[0]
    assert non_null_chapters == 0

    # 4. Foreign key integrity verified
    fk_violations = fresh_temp_db.execute("PRAGMA foreign_key_check").fetchall()
    assert fk_violations == []


def test_bns_import_into_unified_table(fresh_temp_db):
    """
    Requirement 3:
    Verifies that import_sections imports JSON records directly into the unified 'sections' table.
    """
    create_tables(fresh_temp_db)
    register_acts(fresh_temp_db)

    result = import_sections(fresh_temp_db)
    assert result["inserted"] == 358
    assert result["updated"] == 0

    count = fresh_temp_db.execute(
        "SELECT COUNT(*) FROM sections WHERE act_code = 'bns'"
    ).fetchone()[0]
    assert count == 358

    # Verify field integrity on imported record
    sec1 = fresh_temp_db.execute(
        "SELECT * FROM sections WHERE act_code = 'bns' AND section_number = '1'"
    ).fetchone()
    assert sec1 is not None
    assert sec1["translation_status"] == "translated"
    assert len(sec1["heading_en"]) > 0
    assert len(sec1["heading_te"]) > 0


def test_repeated_import_idempotence(fresh_temp_db):
    """
    Requirement 10:
    Verifies that repeated import execution skips unchanged records and prevents duplicates.
    """
    create_tables(fresh_temp_db)
    register_acts(fresh_temp_db)
    first = import_sections(fresh_temp_db)
    assert first["inserted"] == 358

    result = import_sections(fresh_temp_db)
    assert result["inserted"] == 0
    assert result["updated"] == 0
    assert result["skipped"] == 358

    total = fresh_temp_db.execute(
        "SELECT COUNT(*) FROM sections WHERE act_code = 'bns'"
    ).fetchone()[0]
    assert total == 358


def test_translation_protection_on_import(isolated_db_copy):
    """
    Requirements 4 & 5:
    Verifies translation protection: incoming corrupted/empty Telugu data does not
    overwrite valid existing translations, and translation_status is never downgraded.
    """
    temp_dir = tempfile.mkdtemp()
    corrupted_json = Path(temp_dir) / "corrupted_bns.json"

    # Create test JSON with section 1 stripped of Telugu content
    with JSON_PATH.open("r", encoding="utf-8") as f:
        data = json.load(f)

    # Corrupt section 1 in the incoming JSON
    data[0]["heading_te"] = ""
    data[0]["text_te"] = ""
    data[0]["translation_status"] = "not_translated"

    corrupted_json.write_text(json.dumps(data, ensure_ascii=False), encoding="utf-8")

    try:
        # Before import, get current valid Telugu content
        before = isolated_db_copy.execute(
            "SELECT heading_te, text_te, translation_status FROM sections WHERE act_code = 'bns' AND section_number = '1'"
        ).fetchone()
        assert before["translation_status"] == "translated"
        assert len(before["heading_te"]) > 0

        # Import the corrupted file
        import_sections(isolated_db_copy, json_path=corrupted_json)

        # After import, verify that existing valid translation was preserved!
        after = isolated_db_copy.execute(
            "SELECT heading_te, text_te, translation_status FROM sections WHERE act_code = 'bns' AND section_number = '1'"
        ).fetchone()
        assert after["translation_status"] == "translated"
        assert after["heading_te"] == before["heading_te"]
        assert after["text_te"] == before["text_te"]
    finally:
        shutil.rmtree(temp_dir, ignore_errors=True)


def test_get_section_reads_unified_table(isolated_db_copy):
    """
    Requirement 6:
    Verifies get_section retrieves BNS records from the unified 'sections' table using act_code = 'bns'.
    """
    # Fetch section 1
    sec1 = get_section(1, isolated_db_copy)
    assert sec1 is not None
    assert sec1["act_code"] == "bns"
    assert sec1["section_number"] == 1
    assert "Short title" in sec1["heading_en"]

    # Fetch section 358
    sec358 = get_section(358, isolated_db_copy)
    assert sec358 is not None
    assert sec358["act_code"] == "bns"
    assert sec358["section_number"] == 358
    assert "Repeal" in sec358["heading_en"]

    # Non-existent section returns None
    assert get_section(999999, isolated_db_copy) is None


def test_get_translation_progress_reads_unified_table(isolated_db_copy):
    """
    Requirement 7:
    Verifies get_translation_progress computes metrics from unified 'sections' table.
    """
    progress = get_translation_progress(isolated_db_copy)
    assert progress["total_sections"] == 358
    assert progress["translated_sections"] == 358
    assert progress["remaining_sections"] == 0

    # Test dynamic response when unified table changes
    isolated_db_copy.execute(
        "UPDATE sections SET translation_status = 'not_translated' WHERE act_code = 'bns' AND section_number = '1'"
    )
    new_progress = get_translation_progress(isolated_db_copy)
    assert new_progress["total_sections"] == 358
    assert new_progress["translated_sections"] == 357
    assert new_progress["remaining_sections"] == 1


def test_unified_table_authoritative_for_api_routes():
    """
    Requirement 8:
    Verifies that the live FastAPI API routes read authoritatively from the unified 'sections' table.
    """
    client = TestClient(app)

    # 1. Test listing
    res = client.get("/sections/?page=1&page_size=5")
    assert res.status_code == 200
    data = res.json()
    assert data["total"] == 358
    assert len(data["sections"]) == 5
    assert data["sections"][0]["section_number"] == 1

    # 2. Test exact numeric search
    search_res = client.get("/sections/?search=42")
    assert search_res.status_code == 200
    search_data = search_res.json()
    assert search_data["total"] == 1
    assert search_data["sections"][0]["section_number"] == 42

    # 3. Test text search
    text_search_res = client.get("/sections/?search=repeal")
    assert text_search_res.status_code == 200
    text_search_data = text_search_res.json()
    assert any(s["section_number"] == 358 for s in text_search_data["sections"])

    # 4. Test section detail
    detail_res = client.get("/sections/1")
    assert detail_res.status_code == 200
    detail = detail_res.json()
    assert detail["section_number"] == 1
    assert "Short title" in detail["heading_en"]

    # 5. Test section language endpoint
    lang_res = client.get("/sections/1/language/en")
    assert lang_res.status_code == 200
    assert lang_res.json()["language"] == "en"

    lang_te_res = client.get("/sections/1/language/te")
    assert lang_te_res.status_code == 200
    assert lang_te_res.json()["language"] == "te"

    # 6. Test translation progress endpoint
    prog_res = client.get("/sections/translation/progress")
    assert prog_res.status_code == 200
    assert prog_res.json()["total_sections"] == 358

