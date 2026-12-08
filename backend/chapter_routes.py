import json
from fastapi import APIRouter, HTTPException, Query
from database import get_connection

router = APIRouter(prefix="/chapters", tags=["Chapters"])


def _get_table_columns(connection, table_name: str) -> set[str]:
    if table_name not in {"chapters", "sections"}:
        raise ValueError(f"Unexpected table name: {table_name}")
    return {row[1] for row in connection.execute(f"PRAGMA table_info({table_name})").fetchall()}


def _parse_json_list(raw_value) -> list[str]:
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


def _chapter_select_clause(chapter_cols: set[str]) -> str:
    cols = ["act_code", "chapter_number", "heading_en", "heading_te", "chapter_order", "source"]
    for optional_col in ("chapter_number_supplied", "heading_te_aliases", "all_supplied_chapter_names"):
        if optional_col in chapter_cols:
            cols.append(optional_col)
    return ", ".join(cols)


def _format_section_number(raw_value) -> int | str:
    raw_str = str(raw_value).strip()
    return int(raw_str) if raw_str.isdigit() else raw_str


def _format_section_range(section_rows) -> str | None:
    if not section_rows:
        return None
    first = _format_section_number(section_rows[0]["section_number"])
    last = _format_section_number(section_rows[-1]["section_number"])
    if str(first) == str(last):
        return f"Section {first}"
    return f"Sections {first}–{last}"


def _build_heading_groups(
    section_rows,
    all_supplied_names: list[str],
    main_heading_te: str,
) -> list[dict]:
    grouped: dict[str, list[int | str]] = {}
    for sec in section_rows:
        ch_name = sec["chapter_name_te"] if "chapter_name_te" in sec.keys() else None
        if not ch_name or not str(ch_name).strip():
            continue
        ch_name_str = str(ch_name)
        grouped.setdefault(ch_name_str, []).append(
            _format_section_number(sec["section_number"])
        )

    ordered_names = list(
        dict.fromkeys(
            [name for name in all_supplied_names if name and name.strip()]
            + list(grouped.keys())
        )
    )
    return [
        {
            "heading_te": heading,
            "is_primary": idx == 0 and (not main_heading_te or heading == main_heading_te),
            "section_numbers": grouped.get(heading, []),
        }
        for idx, heading in enumerate(ordered_names)
    ]


def _normalize_chapter_payload(item: dict, heading_groups: list[dict] | None = None) -> dict:
    if str(item.get("chapter_number", "")).isdigit():
        item["chapter_number"] = int(item["chapter_number"])

    item["chapter_number_supplied"] = item.get("chapter_number_supplied") or ""
    item["chapter_name_aliases"] = _parse_json_list(item.pop("heading_te_aliases", None))
    item["all_supplied_chapter_names"] = _parse_json_list(item.get("all_supplied_chapter_names"))
    item["heading_groups"] = heading_groups if heading_groups is not None else []
    return item


def _validate_act(act: str, connection) -> str:
    code = (act or "").strip().lower()
    if not code:
        raise HTTPException(
            status_code=400,
            detail="Act code cannot be empty."
        )
    row = connection.execute(
        "SELECT is_active FROM acts WHERE act_code = ?",
        (code,)
    ).fetchone()
    if not row:
        raise HTTPException(
            status_code=400,
            detail=f"Unsupported act: '{act}'"
        )
    if not row["is_active"]:
        raise HTTPException(
            status_code=400,
            detail=f"Act '{act}' is currently inactive."
        )
    return code


@router.get("/")
def list_chapters(act: str = Query(default="bns")):
    """Lists all chapters for the specified law."""
    with get_connection() as connection:
        act_code = _validate_act(act, connection)
        select_clause = _chapter_select_clause(_get_table_columns(connection, "chapters"))
        section_cols = _get_table_columns(connection, "sections")
        rows = connection.execute(f"""
            SELECT {select_clause}
            FROM chapters
            WHERE act_code = ?
            ORDER BY chapter_order ASC, CAST(chapter_number AS INTEGER)
        """, (act_code,)).fetchall()

        secs_by_chapter: dict[str, list] = {}
        sec_select_cols = ["chapter_number", "section_number"]
        if "chapter_name_te" in section_cols:
            sec_select_cols.append("chapter_name_te")
        sec_rows = connection.execute(f"""
            SELECT {", ".join(sec_select_cols)}
            FROM sections
            WHERE act_code = ?
            ORDER BY CAST(section_number AS INTEGER), section_number ASC
        """, (act_code,)).fetchall()
        for sec in sec_rows:
            ch_key = str(sec["chapter_number"] or "").strip()
            if ch_key:
                secs_by_chapter.setdefault(ch_key, []).append(sec)

    chapters_list = []
    for r in rows:
        raw_ch_num = str(r["chapter_number"] or "").strip()
        sec_list = secs_by_chapter.get(raw_ch_num, [])
        chapter_data = _normalize_chapter_payload(dict(r))
        chapter_data["total_sections"] = len(sec_list)
        section_range = _format_section_range(sec_list)
        if section_range is not None:
            chapter_data["section_range"] = section_range
        chapter_data["heading_groups"] = _build_heading_groups(
            sec_list,
            chapter_data["all_supplied_chapter_names"],
            chapter_data.get("heading_te") or "",
        )
        chapters_list.append(chapter_data)

    return {
        "act": act_code,
        "total": len(chapters_list),
        "chapters": chapters_list,
    }


@router.get("/{chapter_number}")
def get_chapter(chapter_number: str, act: str = Query(default="bns")):
    """Retrieves metadata and contained sections for a specific chapter."""
    c_term = chapter_number.strip()
    with get_connection() as connection:
        act_code = _validate_act(act, connection)
        chapter_select = _chapter_select_clause(_get_table_columns(connection, "chapters"))
        section_cols = _get_table_columns(connection, "sections")

        row = connection.execute(f"""
            SELECT {chapter_select}
            FROM chapters
            WHERE act_code = ? AND (chapter_number = ? OR UPPER(chapter_number) = UPPER(?))
        """, (act_code, c_term, c_term)).fetchone()

        if not row:
            raise HTTPException(
                status_code=404,
                detail=f"Chapter '{chapter_number}' not found for act '{act_code}'"
            )

        chapter_data = _normalize_chapter_payload(dict(row))

        # Fetch sections in this chapter
        sec_select_cols = ["section_number", "heading_en", "heading_te", "translation_status"]
        if "chapter_name_te" in section_cols:
            sec_select_cols.append("chapter_name_te")
        sec_rows = connection.execute(f"""
            SELECT {", ".join(sec_select_cols)}
            FROM sections
            WHERE act_code = ? AND (chapter_number = ? OR UPPER(chapter_number) = UPPER(?))
            ORDER BY CAST(section_number AS INTEGER), section_number ASC
        """, (act_code, c_term, c_term)).fetchall()

        sections_list = []
        for s in sec_rows:
            s_item = dict(s)
            s_item["section_number"] = _format_section_number(s_item["section_number"])
            if "chapter_name_te" in s_item:
                s_item["chapter_name_te"] = s_item["chapter_name_te"] or ""
            else:
                s_item["chapter_name_te"] = ""
            sections_list.append(s_item)

        chapter_data["heading_groups"] = _build_heading_groups(
            sec_rows,
            chapter_data["all_supplied_chapter_names"],
            chapter_data.get("heading_te") or "",
        )
        chapter_data["sections"] = sections_list
        chapter_data["total_sections"] = len(sections_list)
        section_range = _format_section_range(sec_rows)
        if section_range is not None:
            chapter_data["section_range"] = section_range

        return chapter_data

