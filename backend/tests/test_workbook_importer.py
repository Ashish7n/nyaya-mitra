import json
import shutil
import sqlite3
from pathlib import Path

import openpyxl
import pytest

from database import DATABASE_PATH, get_translation_progress, update_section_translation
from scripts.database.import_telugu_workbook import (
    WorkbookMappingError,
    apply_workbook_import,
    format_preview_markdown,
    preview_workbook_import,
)
from scripts.database.migrate_workbook_schema import (
    apply_workbook_schema_migration,
    get_table_columns,
    plan_workbook_schema_migration,
)
from scripts.database.workbook_profiles import (
    BNS_WORKBOOK_PROFILE,
    WorkbookMappingConfig,
    build_generic_act_profile,
    load_profile_from_json,
)


@pytest.fixture
def isolated_db_conn(tmp_path: Path):
    """Create an isolated copy of lexindia.db for completely non-destructive testing."""
    copy_path = tmp_path / "isolated_lexindia.db"
    shutil.copy2(DATABASE_PATH, copy_path)
    conn = sqlite3.connect(copy_path)
    conn.row_factory = sqlite3.Row
    conn.execute("PRAGMA foreign_keys = ON")
    yield conn, copy_path
    conn.close()


def _create_excel(path: Path, sheet_name: str, rows: list[list[object]], header_row: int = 1) -> Path:
    wb = openpyxl.Workbook()
    ws = wb.active
    ws.title = sheet_name
    for _ in range(header_row - 1):
        ws.append([])
    for row in rows:
        ws.append(row)
    wb.save(path)
    wb.close()
    return path


# ---------------------------------------------------------------------------
# A. Focused tests for database.update_section_translation() defect fix
# ---------------------------------------------------------------------------


def test_update_section_translation_numeric_bns_and_legacy_sync(isolated_db_conn):
    conn, _ = isolated_db_conn
    res = update_section_translation(
        1,
        act="bns",
        heading_te="కొత్త తెలుగు శీర్షిక",
        text_te="కొత్త తెలుగు వచనం",
        status="translated",
        connection=conn,
    )
    assert res is True

    sec_row = conn.execute(
        "SELECT heading_te, text_te, translation_status FROM sections WHERE act_code='bns' AND section_number='1'"
    ).fetchone()
    leg_row = conn.execute(
        "SELECT heading_te, text_te, translation_status FROM bns_sections WHERE section_number=1"
    ).fetchone()
    assert sec_row["heading_te"] == "కొత్త తెలుగు శీర్షిక"
    assert sec_row["text_te"] == "కొత్త తెలుగు వచనం"
    assert leg_row["heading_te"] == "కొత్త తెలుగు శీర్షిక"
    assert leg_row["text_te"] == "కొత్త తెలుగు వచనం"


def test_update_section_translation_alphanumeric_bns_no_section_number_int_error(isolated_db_conn):
    conn, _ = isolated_db_conn
    conn.execute(
        """
        INSERT INTO sections (
            act_code, section_number, heading_en, text_en, translation_status, source
        ) VALUES ('bns', '107A', 'Alpha Head', 'Alpha Body', 'not_translated', 'Test')
        """
    )
    legacy_before = conn.execute("SELECT COUNT(*) FROM bns_sections").fetchone()[0]

    # Case-insensitive lookup for alphanumeric section must succeed without section_number_int
    assert update_section_translation(
        "107a",
        act="bns",
        heading_te="అల్ఫా శీర్షిక",
        text_te="అల్ఫా వచనం",
        status="translated",
        connection=conn,
    )

    row = conn.execute(
        "SELECT heading_te, text_te FROM sections WHERE act_code='bns' AND section_number='107A'"
    ).fetchone()
    assert row["heading_te"] == "అల్ఫా శీర్షిక"
    assert conn.execute("SELECT COUNT(*) FROM bns_sections").fetchone()[0] == legacy_before


def test_update_section_translation_bnss_does_not_touch_legacy_and_missing_raises(isolated_db_conn):
    conn, _ = isolated_db_conn
    leg_sec1_before = conn.execute("SELECT heading_te FROM bns_sections WHERE section_number=1").fetchone()[0]

    assert update_section_translation(
        "1",
        act="bnss",
        heading_te="బిఎన్ఎస్ఎస్ శీర్షిక",
        text_te="బిఎన్ఎస్ఎస్ వచనం",
        connection=conn,
    )
    bnss_row = conn.execute(
        "SELECT heading_te, translation_status FROM sections WHERE act_code='bnss' AND section_number='1'"
    ).fetchone()
    assert bnss_row["heading_te"] == "బిఎన్ఎస్ఎస్ శీర్షిక"
    assert bnss_row["translation_status"] == "translated"
    assert conn.execute("SELECT heading_te FROM bns_sections WHERE section_number=1").fetchone()[0] == leg_sec1_before

    with pytest.raises(ValueError, match="not found"):
        update_section_translation("9999", act="bsa", heading_te="శీర్షిక", text_te="వచనం", connection=conn)


# ---------------------------------------------------------------------------
# B. Header mapping, configuration, ambiguity & missing required columns
# ---------------------------------------------------------------------------


def test_custom_headers_and_json_profile_for_bnss_and_bsa(isolated_db_conn, tmp_path: Path):
    conn, _ = isolated_db_conn
    wb_path = _create_excel(
        tmp_path / "bnss_batch.xlsx",
        "BNSS_Telugu",
        [
            ["Section No", "Telugu Heading", "Section Text (Telugu)"],
            # Intentionally reversed row order (2 before 1), no BNS IPC/keyword columns
            ["2", "నిర్వచనాలు", "ఈ సంహితలో సందర్భం ప్రకారం..."],
            ["1", "సంక్షిప్త పేరు", "ఈ చట్టాన్ని భారతీయ నాగరిక్ సురక్షా సంహిత అంటారు."],
        ],
    )

    cfg_path = tmp_path / "bnss_profile.json"
    cfg_path.write_text(
        json.dumps(
            {
                "act_code": "bnss",
                "workbook_path": str(wb_path),
                "sheet_name": "BNSS_Telugu",
                "required_fields": ["section_number", "heading_te", "text_te"],
                "optional_fields": [],
            }
        ),
        encoding="utf-8",
    )
    cfg = load_profile_from_json(cfg_path)

    preview = preview_workbook_import(conn, cfg)
    assert not preview.has_errors
    assert [s.section_number for s in preview.parsed_sections] == ["1", "2"]
    assert preview.summary_counts()["update"] == 2
    assert preview.summary_counts()["missing_in_workbook"] == 529
    assert "BNSS" in format_preview_markdown(preview)

    # Requires approval
    with pytest.raises(PermissionError):
        apply_workbook_import(conn, cfg, preview=preview, approved=False)

    pre_en = conn.execute(
        "SELECT heading_en, text_en FROM sections WHERE act_code='bnss' AND section_number='1'"
    ).fetchone()
    bns_before = conn.execute("SELECT COUNT(*) FROM sections WHERE act_code='bns'").fetchone()[0]

    res = apply_workbook_import(conn, cfg, preview=preview, approved=True)
    assert res["updated_sections"] == 2
    assert res["translation_progress"]["translated_sections"] == 2

    post_en = conn.execute(
        "SELECT heading_en, text_en FROM sections WHERE act_code='bnss' AND section_number='1'"
    ).fetchone()
    assert tuple(pre_en) == tuple(post_en)
    assert conn.execute("SELECT COUNT(*) FROM sections WHERE act_code='bns'").fetchone()[0] == bns_before


def test_missing_required_columns_raises(isolated_db_conn, tmp_path: Path):
    conn, _ = isolated_db_conn
    wb_path = _create_excel(
        tmp_path / "missing_col.xlsx",
        "Sheet1",
        [
            ["Section No", "Telugu Heading"],  # missing text_te
            ["1", "శీర్షిక"],
        ],
    )
    cfg = build_generic_act_profile("bsa", wb_path, sheet_name="Sheet1")
    with pytest.raises(WorkbookMappingError, match="required columns"):
        preview_workbook_import(conn, cfg)


def test_ambiguous_and_duplicate_headers_raise(isolated_db_conn, tmp_path: Path):
    conn, _ = isolated_db_conn

    # 1. Duplicate columns matching same logical field
    wb_dup = _create_excel(
        tmp_path / "dup_headers.xlsx",
        "Sheet1",
        [
            ["Section No", "Section Number", "Telugu Heading", "Telugu Text"],
            ["1", "1", "శీర్షిక", "వచనం"],
        ],
    )
    cfg_dup = build_generic_act_profile("bsa", wb_dup, sheet_name="Sheet1")
    with pytest.raises(WorkbookMappingError, match="multiple columns"):
        preview_workbook_import(conn, cfg_dup)

    # 2. Ambiguous single header matching two logical fields
    wb_ambig = _create_excel(
        tmp_path / "ambig_header.xlsx",
        "Sheet1",
        [
            ["Title", "Section No", "Telugu Text"],
            ["శీర్షిక", "1", "వచనం"],
        ],
    )
    cfg_ambig = WorkbookMappingConfig(
        act_code="bsa",
        workbook_path=wb_ambig,
        sheet_name="Sheet1",
        required_fields={"section_number", "heading_te", "text_te"},
        optional_fields={"chapter_name"},
        column_aliases={
            "section_number": ["Section No"],
            "heading_te": ["Title"],
            "chapter_name": ["Title"],
            "text_te": ["Telugu Text"],
        },
    )
    with pytest.raises(WorkbookMappingError, match="matches multiple fields"):
        preview_workbook_import(conn, cfg_ambig)


# ---------------------------------------------------------------------------
# C. Validation: Telugu Unicode, duplicates, missing/unmatched, whitespace
# ---------------------------------------------------------------------------


def test_telugu_unicode_validation_and_duplicate_and_unmatched(isolated_db_conn, tmp_path: Path):
    conn, _ = isolated_db_conn
    # Insert alphanumeric section 107A into BSA to test alphanumeric matching
    conn.execute(
        """
        INSERT INTO sections (act_code, section_number, heading_en, text_en, chapter_number, translation_status, source)
        VALUES ('bsa', '107A', 'Alpha BSA', 'Alpha BSA text', '1', 'not_translated', 'Test')
        """
    )

    wb_path = _create_excel(
        tmp_path / "validation_cases.xlsx",
        "Data",
        [
            ["Section No", "Telugu Heading", "Telugu Text"],
            [" 107a ", "  అల్ఫా శీర్షిక  ", "  అల్ఫా  వచనం \n"],  # valid alphanumeric + whitespace
            ["107A", "డూప్లికేట్", "డూప్లికేట్ వచనం"],          # duplicate section
            ["1", "English Only Heading", "Valid తెలుగు text"],    # non-Telugu heading
            ["2", "తెలుగు శీర్షిక", "English only body"],          # non-Telugu text
            ["999", "తెలియని సెక్షన్", "తెలియని వచనం"],           # unknown section
        ],
    )
    cfg = build_generic_act_profile("bsa", wb_path, sheet_name="Data")
    preview = preview_workbook_import(conn, cfg)

    codes = {i.code for i in preview.issues}
    assert "DUPLICATE_SECTION_NUMBER" in codes
    assert "NON_TELUGU_HEADING_TE" in codes
    assert "NON_TELUGU_TEXT_TE" in codes
    assert "UNKNOWN_SECTION_NUMBER" in codes
    assert preview.unmatched_workbook_sections == ["999"]
    assert preview.has_errors

    # Exact whitespace preserved on first parsed 107A record
    first_107a = next(s for s in preview.parsed_sections if s.section_number == "107A")
    assert first_107a.heading_te == "  అల్ఫా శీర్షిక  "
    assert first_107a.text_te == "  అల్ఫా  వచనం \n"
    assert first_107a.original_values["section_number"] == " 107a "

    with pytest.raises(ValueError, match="validation error"):
        apply_workbook_import(conn, cfg, preview=preview, approved=True)


# ---------------------------------------------------------------------------
# D. Real BNS Workbook Preview + Isolated Migrated Apply (all 20 chapters,
#    Sec 325/358 IPC, exact whitespace, English immutability, cross-act isolation)
# ---------------------------------------------------------------------------


def test_real_bns_workbook_preview_and_isolated_apply(isolated_db_conn):
    conn, _ = isolated_db_conn

    # Snapshot BNSS & BSA before BNS migration/import
    pre_bnss = [
        dict(r)
        for r in conn.execute("SELECT * FROM sections WHERE act_code='bnss' ORDER BY section_number").fetchall()
    ]
    pre_bsa = [
        dict(r)
        for r in conn.execute("SELECT * FROM sections WHERE act_code='bsa' ORDER BY section_number").fetchall()
    ]
    pre_bns_english = {
        r["section_number"]: (r["heading_en"], r["text_en"])
        for r in conn.execute("SELECT section_number, heading_en, text_en FROM sections WHERE act_code='bns'").fetchall()
    }

    # 1. Plan and apply proposed additive schema migration on ISOLATED test DB (idempotent if already migrated)
    plan = plan_workbook_schema_migration(conn)
    assert len(plan["chapters"]) in (0, 3)
    assert len(plan["sections"]) in (0, 7)
    mig_res = apply_workbook_schema_migration(conn, approved=True)
    if plan["chapters"] or plan["sections"]:
        assert mig_res == {"chapters_columns_added": 3, "sections_columns_added": 7}
    else:
        assert mig_res == {"chapters_columns_added": 0, "sections_columns_added": 0}
    assert "ipc_original" in get_table_columns(conn, "sections")
    assert "heading_te_aliases" in get_table_columns(conn, "chapters")

    # 2. Preview real BNS workbook
    preview = preview_workbook_import(conn, BNS_WORKBOOK_PROFILE)
    assert not preview.has_errors, f"Unexpected errors: {preview.errors}"
    counts = preview.summary_counts()
    assert counts["total_workbook_rows"] == 358
    assert counts["update"] == 358
    assert counts["unmatched"] == 0
    assert counts["missing_in_workbook"] == 0
    assert counts["chapters_in_workbook"] == 20
    assert [c.chapter_number for c in preview.parsed_chapters] == [
        str(i) for i in range(1, 21)
    ]

    # 3. Apply BNS workbook on ISOLATED test DB
    res = apply_workbook_import(conn, BNS_WORKBOOK_PROFILE, preview=preview, approved=True)
    assert res["updated_sections"] == 358
    assert res["integrity_check"] == "ok"
    assert res["translation_progress"]["translated_sections"] == 358

    # All 20 BNS chapters present including Chapter 16; Secs 298-302 under Ch 16
    ch_nums = [
        r[0]
        for r in conn.execute(
            "SELECT chapter_number FROM chapters WHERE act_code='bns' ORDER BY CAST(chapter_number AS INTEGER)"
        ).fetchall()
    ]
    assert ch_nums == [str(i) for i in range(1, 21)]
    assert "16" in ch_nums

    ch16 = conn.execute(
        "SELECT heading_te FROM chapters WHERE act_code='bns' AND chapter_number='16'"
    ).fetchone()
    assert ch16["heading_te"] == "మతపరమైన నేరాలు"

    for sn in ["298", "299", "300", "301", "302"]:
        row = conn.execute(
            "SELECT chapter_number, chapter_name_te FROM sections WHERE act_code='bns' AND section_number=?",
            (sn,),
        ).fetchone()
        assert row["chapter_number"] == "16"
        assert row["chapter_name_te"] == "మతపరమైన నేరాలు"

    # Exact whitespace preservation checks
    sec4 = conn.execute(
        "SELECT chapter_name_te FROM sections WHERE act_code='bns' AND section_number='4'"
    ).fetchone()
    assert sec4["chapter_name_te"] == "నేరాలు శిక్షలు "

    sec48 = conn.execute(
        "SELECT ipc_original, is_new_provision, translation_status, translation_provenance FROM sections WHERE act_code='bns' AND section_number='48'"
    ).fetchone()
    assert sec48["ipc_original"] == "క్రొత్తగా చేర్చబడింది "
    assert sec48["is_new_provision"] == 1
    assert sec48["translation_status"] == "translated"
    assert json.loads(sec48["translation_provenance"])["source_type"] == "excel_workbook_supplied"

    sec29 = conn.execute(
        "SELECT heading_te FROM sections WHERE act_code='bns' AND section_number='29'"
    ).fetchone()
    assert sec29["heading_te"].endswith(" ")

    # Section 325 & Section 358 IPC interpretation preserved
    sec325 = conn.execute(
        "SELECT ipc_original, related_ipc_json FROM sections WHERE act_code='bns' AND section_number='325'"
    ).fetchone()
    assert sec325["ipc_original"] == "428429"
    assert json.loads(sec325["related_ipc_json"]) == ["428", "429"]

    sec358 = conn.execute(
        "SELECT ipc_original, related_ipc_json, is_new_provision FROM sections WHERE act_code='bns' AND section_number='358'"
    ).fetchone()
    assert sec358["ipc_original"] == "వర్తించదు "
    assert json.loads(sec358["related_ipc_json"]) == []
    assert sec358["is_new_provision"] == 0

    # English statutory content immutability
    post_bns_english = {
        r["section_number"]: (r["heading_en"], r["text_en"])
        for r in conn.execute("SELECT section_number, heading_en, text_en FROM sections WHERE act_code='bns'").fetchall()
    }
    assert pre_bns_english == post_bns_english

    # Legacy bns_sections mirrored cleanly
    leg_sec1 = conn.execute("SELECT text_te, source FROM bns_sections WHERE section_number=1").fetchone()
    assert leg_sec1["source"] == "DATA for BNS APP mainworkbook 05.12.2026.xlsx"
    assert "భారతీయ న్యాయ సంహిత" in leg_sec1["text_te"]

    # Cross-Act isolation: BNSS and BSA 100% untouched (ignoring NULL/default new columns)
    post_bnss = [
        dict(r)
        for r in conn.execute("SELECT * FROM sections WHERE act_code='bnss' ORDER BY section_number").fetchall()
    ]
    post_bsa = [
        dict(r)
        for r in conn.execute("SELECT * FROM sections WHERE act_code='bsa' ORDER BY section_number").fetchall()
    ]
    for pre, post in zip(pre_bnss, post_bnss):
        for k, v in pre.items():
            assert post[k] == v
    for pre, post in zip(pre_bsa, post_bsa):
        for k, v in pre.items():
            assert post[k] == v


def test_transaction_rollback_on_failure(isolated_db_conn, tmp_path: Path, monkeypatch):
    conn, _ = isolated_db_conn
    wb_path = _create_excel(
        tmp_path / "bsa_rollback.xlsx",
        "Sheet1",
        [
            ["Section No", "Telugu Heading", "Telugu Text"],
            ["1", "బిఎస్ఎ శీర్షిక 1", "బిఎస్ఎ వచనం 1"],
            ["2", "బిఎస్ఎ శీర్షిక 2", "బిఎస్ఎ వచనం 2"],
        ],
    )
    cfg = build_generic_act_profile("bsa", wb_path, sheet_name="Sheet1")
    preview = preview_workbook_import(conn, cfg)
    assert not preview.has_errors

    pre_bsa = conn.execute(
        "SELECT section_number, heading_te, text_te, translation_status FROM sections WHERE act_code='bsa' AND section_number IN ('1', '2') ORDER BY section_number"
    ).fetchall()

    # Force a failure after updates inside transaction (e.g., simulate FK violation)
    def _boom(*args, **kwargs):
        return [("sections", 1, "chapters", 0)]

    # Monkeypatch conn check isn't allowed on sqlite3.Connection, so corrupt section_number in second parsed item
    preview.parsed_sections[1].section_number = "NON_EXISTENT_FORCE_ROLLBACK"

    with pytest.raises(ValueError, match="vanished"):
        apply_workbook_import(conn, cfg, preview=preview, approved=True)

    post_bsa = conn.execute(
        "SELECT section_number, heading_te, text_te, translation_status FROM sections WHERE act_code='bsa' AND section_number IN ('1', '2') ORDER BY section_number"
    ).fetchall()
    assert [tuple(r) for r in pre_bsa] == [tuple(r) for r in post_bsa]
