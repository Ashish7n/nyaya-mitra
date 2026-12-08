"""
Proposed minimal additive schema migration for workbook-sourced Telugu & metadata fields.

Adds nullable/defaulted columns to existing `chapters` and `sections` tables without
creating separate translation tables or modifying BNSS/BSA data.

NOTE: Intended to be run ONLY after explicit approval. Never import or execute this
automatically during read-only or preview workflows.
"""

from __future__ import annotations

import argparse
import sqlite3
import sys
from pathlib import Path

BACKEND_DIR = Path(__file__).resolve().parent.parent.parent
if str(BACKEND_DIR) not in sys.path:
    sys.path.insert(0, str(BACKEND_DIR))

from database import DATABASE_PATH

CHAPTER_ADDITIVE_COLUMNS: list[tuple[str, str]] = [
    ("chapter_number_supplied", "TEXT NOT NULL DEFAULT ''"),
    ("heading_te_aliases", "TEXT NOT NULL DEFAULT '[]'"),
    ("all_supplied_chapter_names", "TEXT NOT NULL DEFAULT '[]'"),
]

SECTION_ADDITIVE_COLUMNS: list[tuple[str, str]] = [
    ("chapter_name_te", "TEXT NOT NULL DEFAULT ''"),
    ("keywords_json", "TEXT NOT NULL DEFAULT '[]'"),
    ("keywords_raw", "TEXT NOT NULL DEFAULT ''"),
    ("related_ipc_json", "TEXT NOT NULL DEFAULT '[]'"),
    ("ipc_original", "TEXT"),
    ("is_new_provision", "INTEGER NOT NULL DEFAULT 0"),
    ("translation_provenance", "TEXT NOT NULL DEFAULT ''"),
]


def get_table_columns(conn: sqlite3.Connection, table_name: str) -> set[str]:
    """Return the set of column names currently defined on `table_name`."""
    rows = conn.execute(f"PRAGMA table_info({table_name})").fetchall()
    return {row[1] for row in rows}


def plan_workbook_schema_migration(conn: sqlite3.Connection) -> dict[str, list[str]]:
    """Inspect `chapters` and `sections` and return the additive SQL statements needed."""
    existing_chapter_cols = get_table_columns(conn, "chapters")
    existing_section_cols = get_table_columns(conn, "sections")

    chapter_alters = [
        f"ALTER TABLE chapters ADD COLUMN {col} {ddl}"
        for col, ddl in CHAPTER_ADDITIVE_COLUMNS
        if col not in existing_chapter_cols
    ]
    section_alters = [
        f"ALTER TABLE sections ADD COLUMN {col} {ddl}"
        for col, ddl in SECTION_ADDITIVE_COLUMNS
        if col not in existing_section_cols
    ]
    return {
        "chapters": chapter_alters,
        "sections": section_alters,
    }


def apply_workbook_schema_migration(
    conn: sqlite3.Connection,
    approved: bool = False,
) -> dict[str, int]:
    """
    Apply additive columns to `chapters` and `sections` idempotently.

    Requires `approved=True` to prevent accidental schema mutation.
    """
    if not approved:
        raise PermissionError(
            "Schema migration requires explicit approval (approved=True)."
        )

    plan = plan_workbook_schema_migration(conn)
    applied_chapters = 0
    applied_sections = 0

    with conn:
        for stmt in plan["chapters"]:
            conn.execute(stmt)
            applied_chapters += 1
        for stmt in plan["sections"]:
            conn.execute(stmt)
            applied_sections += 1

        integrity = conn.execute("PRAGMA integrity_check").fetchone()[0]
        if integrity != "ok":
            raise sqlite3.DatabaseError(f"Integrity check failed: {integrity}")
        fk_violations = conn.execute("PRAGMA foreign_key_check").fetchall()
        if fk_violations:
            raise sqlite3.IntegrityError(f"Foreign key violations: {fk_violations}")

    return {
        "chapters_columns_added": applied_chapters,
        "sections_columns_added": applied_sections,
    }


def main() -> None:
    parser = argparse.ArgumentParser(
        description="Proposed minimal additive schema migration for workbook metadata."
    )
    parser.add_argument(
        "--db-path",
        type=Path,
        default=DATABASE_PATH,
        help="Path to SQLite database.",
    )
    parser.add_argument(
        "--apply",
        action="store_true",
        help="Execute the migration (default is dry-run preview).",
    )
    parser.add_argument(
        "--confirm",
        action="store_true",
        help="Explicit confirmation required alongside --apply.",
    )
    args = parser.parse_args()

    if not args.apply:
        conn = sqlite3.connect(f"file:{args.db_path.resolve()}?mode=ro", uri=True)
        try:
            plan = plan_workbook_schema_migration(conn)
            print("DRY-RUN SCHEMA MIGRATION PLAN:")
            for tbl, stmts in plan.items():
                print(f"  Table '{tbl}': {len(stmts)} statement(s)")
                for s in stmts:
                    print(f"    {s};")
        finally:
            conn.close()
        return

    if not args.confirm:
        raise SystemExit("Refusing to migrate without both --apply and --confirm.")

    conn = sqlite3.connect(args.db_path)
    conn.execute("PRAGMA foreign_keys = ON")
    try:
        result = apply_workbook_schema_migration(conn, approved=True)
        print("Migration applied:", result)
    finally:
        conn.close()


if __name__ == "__main__":
    main()
