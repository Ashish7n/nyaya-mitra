import shutil
import sqlite3
import tempfile
from pathlib import Path
import pytest

from database import (
    DATABASE_PATH,
    create_tables,
    register_acts,
    migrate_bns_to_sections,
    verify_bns_migration,
)


@pytest.fixture
def unmigrated_db_copy():
    """
    Creates an isolated copy of the database with an empty 'sections' table
    for testing fresh migration execution without touching the real database.
    """
    temp_dir = tempfile.mkdtemp()
    copy_path = Path(temp_dir) / "test_lexindia_unmigrated.db"
    shutil.copy2(DATABASE_PATH, copy_path)

    connection = sqlite3.connect(copy_path)
    connection.row_factory = sqlite3.Row
    connection.execute("PRAGMA foreign_keys = ON")

    create_tables(connection)
    register_acts(connection)

    # Reset sections and chapters tables on the copy to test from pre-migration state
    connection.execute("DELETE FROM sections WHERE act_code = 'bns'")
    connection.execute("DELETE FROM chapters WHERE act_code = 'bns'")
    connection.commit()

    yield connection

    connection.close()
    shutil.rmtree(temp_dir, ignore_errors=True)


@pytest.fixture
def migrated_db_copy(unmigrated_db_copy):
    """Provides a database copy that has already undergone migration."""
    migrate_bns_to_sections(unmigrated_db_copy)
    return unmigrated_db_copy


def test_source_record_count_before_migration(unmigrated_db_copy):
    """Verify source table bns_sections has exactly 358 records and destination starts empty."""
    source_count = unmigrated_db_copy.execute("SELECT COUNT(*) FROM bns_sections").fetchone()[0]
    assert source_count == 358

    dest_count = unmigrated_db_copy.execute("SELECT COUNT(*) FROM sections WHERE act_code = 'bns'").fetchone()[0]
    assert dest_count == 0


def test_migration_execution_and_field_preservation(unmigrated_db_copy):
    """
    Validates complete migration:
    - Exactly 358 sections migrated
    - Exact preservation of heading_en, text_en, heading_te, text_te,
      translation_status, source, and updated_at
    - act_code set to 'bns'
    - section_number converted to TEXT
    - chapter_number set to NULL
    """
    result = migrate_bns_to_sections(unmigrated_db_copy)

    assert result["status"] == "success"
    assert result["source_count"] == 358
    assert result["destination_count_before"] == 0
    assert result["destination_count_after"] == 358
    assert result["inserted"] == 358
    assert result["already_present"] == 0
    assert result["discrepancies"] == []

    # Run full verification suite
    verification = verify_bns_migration(unmigrated_db_copy)
    assert verification["valid"] is True, f"Verification failed: {verification.get('error')}"
    assert verification["source_count"] == 358
    assert verification["destination_count"] == 358
    assert verification["mismatches"] == []


def test_section_identifiers_as_text_and_alphanumeric_support(migrated_db_copy):
    """Verify section numbers are stored as TEXT and can support alphanumeric sections."""
    rows = migrated_db_copy.execute("""
        SELECT section_number
        FROM sections
        WHERE act_code = 'bns'
        ORDER BY CAST(section_number AS INTEGER)
    """).fetchall()

    assert len(rows) == 358
    for idx, row in enumerate(rows, start=1):
        sec_num = row["section_number"]
        assert isinstance(sec_num, str)
        assert sec_num == str(idx)

    # Verify that alphanumeric section numbers (e.g. '107A') can be inserted into the unified table
    migrated_db_copy.execute("""
        INSERT INTO sections (
            act_code, section_number, heading_en, text_en, translation_status
        ) VALUES (?, ?, ?, ?, ?)
    """, ("bns", "107A", "Special Provision", "Alphanumeric section body", "not_translated"))

    inserted_alpha = migrated_db_copy.execute("""
        SELECT * FROM sections WHERE act_code = 'bns' AND section_number = '107A'
    """).fetchone()
    assert inserted_alpha is not None
    assert inserted_alpha["section_number"] == "107A"


def test_all_bns_chapter_numbers_are_null(migrated_db_copy):
    """Verify chapter_number is strictly NULL for all migrated BNS records."""
    non_null_count = migrated_db_copy.execute("""
        SELECT COUNT(*)
        FROM sections
        WHERE act_code = 'bns' AND chapter_number IS NOT NULL
    """).fetchone()[0]

    assert non_null_count == 0


def test_foreign_key_integrity(migrated_db_copy):
    """Verify foreign key checks pass and foreign key constraints are enforced."""
    # PRAGMA foreign_key_check returns empty list when all FKs are valid
    violations = migrated_db_copy.execute("PRAGMA foreign_key_check").fetchall()
    assert violations == []

    # Attempting to insert a section with an unregistered act must fail
    with pytest.raises(sqlite3.IntegrityError):
        migrated_db_copy.execute("""
            INSERT INTO sections (act_code, section_number, heading_en)
            VALUES ('unregistered_act', '1', 'Invalid Act Section')
        """)


def test_duplicate_migration_idempotence(unmigrated_db_copy):
    """
    Verify re-running migration is completely safe:
    - Does not duplicate records
    - Does not overwrite or re-insert
    - Returns 'already_migrated' status
    """
    first_run = migrate_bns_to_sections(unmigrated_db_copy)
    assert first_run["inserted"] == 358
    assert first_run["destination_count_after"] == 358

    # Second run on same copy
    second_run = migrate_bns_to_sections(unmigrated_db_copy)
    assert second_run["status"] == "already_migrated"
    assert second_run["inserted"] == 0
    assert second_run["already_present"] == 358
    assert second_run["destination_count_after"] == 358

    # Third run
    third_run = migrate_bns_to_sections(unmigrated_db_copy)
    assert third_run["status"] == "already_migrated"
    assert third_run["inserted"] == 0
    assert third_run["already_present"] == 358
    assert third_run["destination_count_after"] == 358


def test_inspection_of_existing_destination_discrepancies(migrated_db_copy):
    """
    Verify that if destination records differ, migration inspects and flags discrepancies
    instead of silently overwriting them with INSERT OR REPLACE.
    """
    # Intentionally modify section 1 in destination to simulate an existing conflict
    migrated_db_copy.execute("""
        UPDATE sections
        SET heading_en = 'Modified Different Heading'
        WHERE act_code = 'bns' AND section_number = '1'
    """)

    result = migrate_bns_to_sections(migrated_db_copy)
    assert result["inserted"] == 0
    assert len(result["discrepancies"]) == 1
    assert result["discrepancies"][0]["section_number"] == 1
    assert result["discrepancies"][0]["dst_heading_en"] == "Modified Different Heading"


def test_transaction_rollback_behavior(unmigrated_db_copy):
    """
    Verify that if an error occurs during migration, the transaction rolls back cleanly,
    leaving no partially migrated records in destination.
    """
    # Delete 'bns' from acts on this copy to trigger pre-flight check failure
    unmigrated_db_copy.execute("DELETE FROM acts WHERE act_code = 'bns'")
    unmigrated_db_copy.commit()

    with pytest.raises(RuntimeError) as exc_info:
        migrate_bns_to_sections(unmigrated_db_copy)

    assert "BNS act record not found" in str(exc_info.value)

    # Destination table should remain completely empty (no partial migration)
    dest_count = unmigrated_db_copy.execute("SELECT COUNT(*) FROM sections WHERE act_code = 'bns'").fetchone()[0]
    assert dest_count == 0


def test_legacy_table_untouched(unmigrated_db_copy):
    """Verify legacy table bns_sections is NOT modified, deleted, or truncated."""
    # Capture snapshot of legacy rows before
    rows_before = unmigrated_db_copy.execute("SELECT * FROM bns_sections ORDER BY section_number").fetchall()
    data_before = [tuple(row) for row in rows_before]

    migrate_bns_to_sections(unmigrated_db_copy)

    # Capture snapshot after
    rows_after = unmigrated_db_copy.execute("SELECT * FROM bns_sections ORDER BY section_number").fetchall()
    data_after = [tuple(row) for row in rows_after]

    assert len(data_after) == 358
    assert data_before == data_after
