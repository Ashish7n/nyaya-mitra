import json
import shutil
import sqlite3
import tempfile
from pathlib import Path
import pytest
from fastapi.testclient import TestClient

from database import (
    DATABASE_PATH,
    create_tables,
    register_acts,
    import_sections,
    get_section,
    get_translation_progress,
    validate_act,
)
from main import app


@pytest.fixture
def isolated_db():
    """Provides an isolated copy of the real database for non-destructive testing."""
    temp_dir = tempfile.mkdtemp()
    copy_path = Path(temp_dir) / "isolated_lexindia.db"
    shutil.copy2(DATABASE_PATH, copy_path)

    connection = sqlite3.connect(copy_path)
    connection.row_factory = sqlite3.Row
    connection.execute("PRAGMA foreign_keys = ON")

    # Ensure isolated copy starts with clean secondary acts for testing
    connection.execute("DELETE FROM sections WHERE act_code IN ('bnss', 'bsa')")
    connection.execute("DELETE FROM chapters WHERE act_code IN ('bnss', 'bsa')")
    connection.commit()

    yield connection, copy_path

    connection.close()
    shutil.rmtree(temp_dir, ignore_errors=True)


def test_validate_act(isolated_db):
    conn, _ = isolated_db

    # bns, bnss, and bsa are active
    assert validate_act("bns", conn) == "bns"
    assert validate_act("BNS", conn) == "bns"
    assert validate_act("  bnss  ", conn) == "bnss"
    assert validate_act("bsa", conn) == "bsa"
    assert validate_act("  BSA  ", conn) == "bsa"

    # Unsupported act raises ValueError
    with pytest.raises(ValueError, match="Unsupported act"):
        validate_act("ipc", conn)

    # Empty act raises ValueError
    with pytest.raises(ValueError, match="Act code cannot be empty"):
        validate_act("", conn)

    # Inactive act raises ValueError
    conn.execute("UPDATE acts SET is_active = 0 WHERE act_code = 'bnss'")
    with pytest.raises(ValueError, match="currently inactive"):
        validate_act("bnss", conn)


def test_alphanumeric_and_multilaw_database_operations(isolated_db):
    conn, _ = isolated_db

    # Insert an alphanumeric section into BNS
    conn.execute("""
        INSERT INTO sections (
            act_code, section_number, heading_en, text_en,
            heading_te, text_te, translation_status, source
        )
        VALUES (
            'bns', '107A', 'Special provision on theft', 'Whoever commits...',
            'ప్రత్యేక నిబంధన', 'ఎవరైనా...', 'translated', 'Test Source'
        )
    """)

    # Insert a section into BNSS with the same section number
    conn.execute("""
        INSERT INTO sections (
            act_code, section_number, heading_en, text_en,
            heading_te, text_te, translation_status, source
        )
        VALUES (
            'bnss', '107A', 'BNSS procedure provision', 'Procedure follows...',
            'విధానం', 'విధానం అనుసరిస్తుంది...', 'translated', 'BNSS Source'
        )
    """)

    # Verify get_section for BNS alphanumeric
    bns_sec = get_section("107A", act="bns", connection=conn)
    assert bns_sec is not None
    assert bns_sec["section_number"] == "107A"
    assert bns_sec["heading_en"] == "Special provision on theft"

    # Case-insensitive lookup
    bns_sec_lower = get_section("107a", act="bns", connection=conn)
    assert bns_sec_lower is not None
    assert bns_sec_lower["section_number"] == "107A"

    # Verify get_section for BNSS (same section identifier, distinct act)
    bnss_sec = get_section("107A", act="bnss", connection=conn)
    assert bnss_sec is not None
    assert bnss_sec["section_number"] == "107A"
    assert bnss_sec["heading_en"] == "BNSS procedure provision"

    # Ensure cross-act isolation: query for BNS should not return BNSS content
    assert bns_sec["heading_en"] != bnss_sec["heading_en"]


def test_import_sections_alphanumeric_and_act_scoping(isolated_db):
    conn, _ = isolated_db

    # Create temporary JSON with alphanumeric sections and BNSS sections
    temp_dir = tempfile.mkdtemp()
    json_path = Path(temp_dir) / "test_sections.json"

    test_data = [
        {
            "section_number": "107A",
            "heading_en": "BNS Alphanumeric Provision",
            "text_en": "BNS provision text",
            "heading_te": "బిఎన్ఎస్ నిబంధన",
            "text_te": "వచనం",
            "translation_status": "translated",
            "source": "Custom BNS"
        },
        {
            "section_number": 42,
            "heading_en": "BNS Section 42 Updated",
            "text_en": "Updated text",
            "heading_te": "ఆత్మరక్షణ",
            "text_te": "చట్టం",
            "translation_status": "translated",
            "source": "Custom BNS"
        }
    ]

    with open(json_path, "w", encoding="utf-8") as f:
        json.dump(test_data, f)

    # Count bns_sections legacy before import
    legacy_count_before = conn.execute("SELECT COUNT(*) FROM bns_sections").fetchone()[0]

    result = import_sections(conn, json_path=json_path, act_code="bns")
    assert result["inserted"] == 1  # 107A inserted
    assert result["updated"] == 1   # 42 updated

    # Verify 107A was added to sections
    row = conn.execute(
        "SELECT * FROM sections WHERE act_code = 'bns' AND section_number = '107A'"
    ).fetchone()
    assert row is not None
    assert row["heading_en"] == "BNS Alphanumeric Provision"

    # Verify legacy bns_sections was NOT corrupted (107A skipped because alphanumeric)
    legacy_count_after = conn.execute("SELECT COUNT(*) FROM bns_sections").fetchone()[0]
    assert legacy_count_after == legacy_count_before

    # Now import for BNSS
    bnss_data = [
        {
            "section_number": "1",
            "heading_en": "BNSS Section 1 Title",
            "text_en": "BNSS provision text",
            "heading_te": "బిఎన్ఎస్ఎస్ శీర్షిక",
            "text_te": "వచనం",
            "translation_status": "translated",
            "source": "Official BNSS"
        }
    ]
    with open(json_path, "w", encoding="utf-8") as f:
        json.dump(bnss_data, f)

    result_bnss = import_sections(conn, json_path=json_path, act_code="bnss")
    assert result_bnss["inserted"] == 1

    # Verify legacy bns_sections untouched by BNSS import
    assert conn.execute("SELECT COUNT(*) FROM bns_sections").fetchone()[0] == legacy_count_before

    # Verify BNSS progress
    bnss_progress = get_translation_progress(act="bnss", connection=conn)
    assert bnss_progress["total_sections"] == 1
    assert bnss_progress["translated_sections"] == 1

    shutil.rmtree(temp_dir, ignore_errors=True)


def test_api_act_scoping_and_validation(monkeypatch, isolated_db):
    conn, copy_path = isolated_db

    # Point backend to isolated database copy
    import database
    monkeypatch.setattr(database, "DATABASE_PATH", copy_path)

    client = TestClient(app)

    # 1. Valid act default is BNS
    res = client.get("/sections/")
    assert res.status_code == 200
    assert res.json()["total"] == 358

    # 2. Explicit act=bns
    res_bns = client.get("/sections/?act=bns")
    assert res_bns.status_code == 200
    assert res_bns.json()["total"] == 358

    # 3. Explicit act=bnss (starts empty in this DB)
    res_bnss = client.get("/sections/?act=bnss")
    assert res_bnss.status_code == 200
    assert res_bnss.json()["total"] == 0

    # 4. Invalid act code returns HTTP 400
    res_invalid = client.get("/sections/?act=invalid_act")
    assert res_invalid.status_code == 400
    assert "Unsupported act" in res_invalid.json()["detail"]

    # 5. Inactive act returns HTTP 400
    conn.execute("UPDATE acts SET is_active = 0 WHERE act_code = 'bnss'")
    conn.commit()
    res_inactive = client.get("/sections/?act=bnss")
    assert res_inactive.status_code == 400
    assert "inactive" in res_inactive.json()["detail"]


def test_api_alphanumeric_section_endpoints(monkeypatch, isolated_db):
    conn, copy_path = isolated_db

    # Point backend to isolated database copy
    import database
    monkeypatch.setattr(database, "DATABASE_PATH", copy_path)

    # Insert alphanumeric BNS section
    conn.execute("""
        INSERT INTO sections (
            act_code, section_number, heading_en, text_en,
            heading_te, text_te, translation_status, source
        )
        VALUES (
            'bns', '107A', 'Alphanumeric Theft Header', 'Text of section 107A...',
            'దొంగతనం శీర్షిక', '107A వచనం...', 'translated', 'Official Gazette'
        )
    """)
    conn.commit()

    client = TestClient(app)

    # 1. GET /sections/107A returns alphanumeric section
    res = client.get("/sections/107A")
    assert res.status_code == 200
    data = res.json()
    assert data["section_number"] == "107A"
    assert data["heading_en"] == "Alphanumeric Theft Header"

    # Case-insensitive path param
    res_lower = client.get("/sections/107a")
    assert res_lower.status_code == 200
    assert res_lower.json()["section_number"] == "107A"

    # 2. GET /sections/107A/language/en
    res_en = client.get("/sections/107A/language/en")
    assert res_en.status_code == 200
    assert res_en.json()["section_number"] == "107A"
    assert res_en.json()["heading"] == "Alphanumeric Theft Header"

    # 3. GET /sections/107A/language/te
    res_te = client.get("/sections/107A/language/te")
    assert res_te.status_code == 200
    assert res_te.json()["section_number"] == "107A"
    assert res_te.json()["heading"] == "దొంగతనం శీర్షిక"

    # 4. Search exact alphanumeric
    res_search = client.get("/sections/?search=107A")
    assert res_search.status_code == 200
    search_data = res_search.json()
    assert search_data["total"] == 1
    assert search_data["sections"][0]["section_number"] == "107A"

    # Search exact alphanumeric lowercase
    res_search_lower = client.get("/sections/?search=107a")
    assert res_search_lower.status_code == 200
    assert res_search_lower.json()["total"] == 1
    assert res_search_lower.json()["sections"][0]["section_number"] == "107A"

    # 5. Non-existent alphanumeric section returns 404
    res_missing = client.get("/sections/999A")
    assert res_missing.status_code == 404

    res_missing_lang = client.get("/sections/999A/language/en")
    assert res_missing_lang.status_code == 404


def test_api_translation_progress_act_scoping(monkeypatch, isolated_db):
    conn, copy_path = isolated_db
    import database
    monkeypatch.setattr(database, "DATABASE_PATH", copy_path)

    client = TestClient(app)

    # BNS progress
    res_bns = client.get("/sections/translation/progress?act=bns")
    assert res_bns.status_code == 200
    assert res_bns.json()["total_sections"] == 358

    # BNSS progress (empty initially)
    res_bnss = client.get("/sections/translation/progress?act=bnss")
    assert res_bnss.status_code == 200
    assert res_bnss.json()["total_sections"] == 0

    # Invalid act returns 400
    res_err = client.get("/sections/translation/progress?act=invalid_code")
    assert res_err.status_code == 400

