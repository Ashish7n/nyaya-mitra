# pyrefly: ignore[missing-import]

import json
import sqlite3
from pathlib import Path

BASE_DIR = Path(__file__).resolve().parents[2]
DATA_DIR = BASE_DIR / "data"
LAWS_DIR = DATA_DIR / "laws"

DATABASE_PATH = DATA_DIR / "nyaya_mitra.db"


def get_connection():
    DATA_DIR.mkdir(parents=True, exist_ok=True)

    connection = sqlite3.connect(DATABASE_PATH)
    connection.row_factory = sqlite3.Row
    connection.execute("PRAGMA foreign_keys = ON")

    return connection


def get_table_columns(connection, table_name: str) -> set[str]:
    if table_name not in {"chapters", "sections"}:
        raise ValueError(f"Unexpected table name: {table_name}")
    return {row[1] for row in connection.execute(f"PRAGMA table_info({table_name})").fetchall()}


def parse_json_list(raw_value) -> list[str]:
    if not raw_value:
        return []
    if isinstance(raw_value, list):
        return [str(v) for v in raw_value]
    try:
        parsed = json.loads(raw_value)
        if isinstance(parsed, list):
            return [str(v) for v in parsed]
    except (TypeError, ValueError):
        pass
    return []


def validate_active_act(act: str, connection) -> str:
    code = (act or "").strip().lower()
    if not code:
        raise ValueError("Act code cannot be empty.")
    row = connection.execute(
        "SELECT is_active FROM acts WHERE act_code = ?",
        (code,),
    ).fetchone()
    if not row:
        raise ValueError(f"Unsupported act: '{act}'")
    if not row["is_active"]:
        raise ValueError(f"Act '{act}' is currently inactive.")
    return code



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

