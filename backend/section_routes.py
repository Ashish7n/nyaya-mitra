import json
import re
from fastapi import APIRouter, HTTPException, Query
from database import get_connection

router = APIRouter(prefix="/sections", tags=["Sections"])

_RAW_SECTION_DB_COLUMNS = (
    "keywords_json",
    "keywords_raw",
    "related_ipc_json",
    "translation_provenance",
)


def _get_section_columns(connection) -> set[str]:
    return {row[1] for row in connection.execute("PRAGMA table_info(sections)").fetchall()}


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


def _normalize_section_payload(item: dict) -> dict:
    if str(item.get("section_number", "")).isdigit():
        item["section_number"] = int(item["section_number"])

    item["keywords"] = _parse_json_list(item.get("keywords_json"))
    item["related_ipc_sections"] = _parse_json_list(item.get("related_ipc_json"))
    item["chapter_name_te"] = item.get("chapter_name_te") or ""
    item["ipc_original"] = item.get("ipc_original")
    item["is_new_provision"] = bool(item.get("is_new_provision", 0))

    for raw_col in _RAW_SECTION_DB_COLUMNS:
        item.pop(raw_col, None)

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
def list_sections(
    page: int = Query(default=1, ge=1),
    page_size: int = Query(default=20, ge=1, le=100),
    search: str | None = Query(default=None, max_length=200),
    act: str = Query(default="bns"),
    include_suffix: bool = Query(default=False),
):
    offset = (page - 1) * page_size

    with get_connection() as connection:
        act_code = _validate_act(act, connection)
        section_cols = _get_section_columns(connection)

        select_cols = [
            "s.act_code",
            "s.section_number",
            "s.heading_en",
            "s.text_en",
            "s.heading_te",
            "s.text_te",
            "s.translation_status",
            "s.chapter_number",
            "c.heading_en AS chapter_heading_en",
            "c.heading_te AS chapter_heading_te",
        ]
        for optional_col in (
            "chapter_name_te",
            "keywords_json",
            "related_ipc_json",
            "ipc_original",
            "is_new_provision",
        ):
            if optional_col in section_cols:
                select_cols.append(f"s.{optional_col}")
        select_clause = ", ".join(select_cols)

        from_clause = (
            "FROM sections s "
            "LEFT JOIN chapters c ON s.act_code = c.act_code AND s.chapter_number = c.chapter_number"
        )
        order_clause = "ORDER BY CAST(s.section_number AS INTEGER) ASC, s.section_number ASC"
        order_params: list = []

        if search and search.strip():
            term = search.strip()
            search_fields = [
                "s.heading_en",
                "s.heading_te",
                "s.text_en",
                "s.text_te",
                "c.heading_en",
                "c.heading_te",
            ]
            if "chapter_name_te" in section_cols:
                search_fields.append("s.chapter_name_te")
            if "keywords_raw" in section_cols:
                search_fields.append("s.keywords_raw")

            is_exact_match = False
            exact_number_val = None

            if term.isdigit():
                is_exact_match = True
                exact_number_val = str(int(term))
            elif re.match(r"^\d+[a-zA-Z]+$", term):
                is_exact_match = True
                exact_number_val = term
            else:
                check_row = connection.execute(
                    "SELECT section_number FROM sections WHERE act_code = ? AND (section_number = ? OR UPPER(section_number) = UPPER(?))",
                    (act_code, term, term),
                ).fetchone()
                if check_row:
                    is_exact_match = True
                    exact_number_val = check_row["section_number"]

            like_val = f"%{term}%"
            like_clause = " OR ".join(f"{col} LIKE ?" for col in search_fields)

            if is_exact_match and not include_suffix:
                condition = "s.act_code = ? AND (s.section_number = ? OR UPPER(s.section_number) = UPPER(?))"
                params = [act_code, exact_number_val, exact_number_val]
                count_params = list(params)
            elif is_exact_match and include_suffix:
                suffix_val = f"%{exact_number_val}"
                condition = (
                    f"s.act_code = ? AND ("
                    f"UPPER(s.section_number) = UPPER(?) "
                    f"OR UPPER(s.section_number) LIKE UPPER(?) "
                    f"OR {like_clause})"
                )
                params = [act_code, exact_number_val, suffix_val] + [like_val] * len(search_fields)
                count_params = list(params)
                order_clause = (
                    "ORDER BY "
                    "CASE "
                    "WHEN UPPER(s.section_number) = UPPER(?) THEN 1 "
                    "WHEN UPPER(s.section_number) LIKE UPPER(?) THEN 2 "
                    "ELSE 3 "
                    "END ASC, "
                    "CAST(s.section_number AS INTEGER) ASC, "
                    "s.section_number ASC"
                )
                order_params = [exact_number_val, suffix_val]
            else:
                condition = f"s.act_code = ? AND ({like_clause})"
                params = [act_code] + [like_val] * len(search_fields)
                count_params = list(params)
                order_clause = (
                    "ORDER BY "
                    "CASE "
                    "WHEN s.heading_en LIKE ? OR s.heading_te LIKE ? THEN 1 "
                    "WHEN c.heading_en LIKE ? OR c.heading_te LIKE ? THEN 2 "
                    "ELSE 3 "
                    "END ASC, "
                    "CAST(s.section_number AS INTEGER) ASC, "
                    "s.section_number ASC"
                )
                order_params = [like_val, like_val, like_val, like_val]

            sql = f"""
                SELECT {select_clause}
                {from_clause}
                WHERE {condition}
            """
            count_sql = f"SELECT COUNT(*) {from_clause} WHERE {condition}"
        else:
            sql = f"""
                SELECT {select_clause}
                {from_clause}
                WHERE s.act_code = ?
            """
            count_sql = f"SELECT COUNT(*) {from_clause} WHERE s.act_code = ?"
            params = [act_code]
            count_params = [act_code]

        sql += f" {order_clause} LIMIT ? OFFSET ?"
        params.extend(order_params)
        params.extend([page_size, offset])

        total = connection.execute(count_sql, count_params).fetchone()[0]
        rows = connection.execute(sql, params).fetchall()

    sections_list = [_normalize_section_payload(dict(row)) for row in rows]

    return {
        "total": total,
        "page": page,
        "page_size": page_size,
        "total_pages": (total + page_size - 1) // page_size,
        "sections": sections_list,
    }


@router.get("/translation/progress")
def translation_progress(act: str = Query(default="bns")):
    from database import get_translation_progress

    with get_connection() as connection:
        act_code = _validate_act(act, connection)
        return get_translation_progress(act=act_code, connection=connection)


@router.get("/{section_number}")
def get_section(
    section_number: str,
    act: str = Query(default="bns"),
):
    sec_term = section_number.strip()
    with get_connection() as connection:
        act_code = _validate_act(act, connection)
        row = connection.execute("""
            SELECT s.*, c.heading_en AS chapter_heading_en, c.heading_te AS chapter_heading_te
            FROM sections s
            LEFT JOIN chapters c ON s.act_code = c.act_code AND s.chapter_number = c.chapter_number
            WHERE s.act_code = ? AND (s.section_number = ? OR UPPER(s.section_number) = UPPER(?))
        """, (act_code, sec_term, sec_term)).fetchone()

        if row is None:
            detail_msg = "BNS section not found" if act_code == "bns" else f"Section '{section_number}' not found for act '{act_code}'"
            raise HTTPException(
                status_code=404,
                detail=detail_msg
            )

        data = _normalize_section_payload(dict(row))

        curr_int = int(row['section_number']) if str(row['section_number']).isdigit() else 0
        curr_str = str(row['section_number'])

        prev_row = connection.execute('''
            SELECT section_number FROM sections
            WHERE act_code = ? AND (
                CAST(section_number AS INTEGER) < ? OR
                (CAST(section_number AS INTEGER) = ? AND section_number < ?)
            )
            ORDER BY CAST(section_number AS INTEGER) DESC, section_number DESC LIMIT 1
        ''', (act_code, curr_int, curr_int, curr_str)).fetchone()

        next_row = connection.execute('''
            SELECT section_number FROM sections
            WHERE act_code = ? AND (
                CAST(section_number AS INTEGER) > ? OR
                (CAST(section_number AS INTEGER) = ? AND section_number > ?)
            )
            ORDER BY CAST(section_number AS INTEGER) ASC, section_number ASC LIMIT 1
        ''', (act_code, curr_int, curr_int, curr_str)).fetchone()

        data["previous_section_number"] = int(prev_row["section_number"]) if (prev_row and str(prev_row["section_number"]).isdigit()) else (prev_row["section_number"] if prev_row else None)
        data["next_section_number"] = int(next_row["section_number"]) if (next_row and str(next_row["section_number"]).isdigit()) else (next_row["section_number"] if next_row else None)

    return data


@router.get("/{section_number}/language/{language}")
def get_section_by_language(
    section_number: str,
    language: str,
    act: str = Query(default="bns"),
):
    language = language.lower()

    if language not in ["en", "te"]:
        raise HTTPException(
            status_code=400,
            detail="Unsupported language. Use 'en' for English or 'te' for Telugu."
        )

    sec_term = section_number.strip()
    with get_connection() as connection:
        act_code = _validate_act(act, connection)
        row = connection.execute(
            """
            SELECT section_number, heading_en, text_en,
                   heading_te, text_te, translation_status
            FROM sections
            WHERE act_code = ? AND (section_number = ? OR UPPER(section_number) = UPPER(?))
            """,
            (act_code, sec_term, sec_term),
        ).fetchone()

    if row is None:
        detail_msg = "BNS section not found" if act_code == "bns" else f"Section '{section_number}' not found for act '{act_code}'"
        raise HTTPException(
            status_code=404,
            detail=detail_msg
        )

    data = dict(row)
    num = int(data["section_number"]) if str(data["section_number"]).isdigit() else data["section_number"]

    if language == "en":
        return {
            "section_number": num,
            "language": "en",
            "heading": data["heading_en"],
            "text": data["text_en"],
        }

    return {
        "section_number": num,
        "language": "te",
        "heading": data["heading_te"],
        "text": data["text_te"],
        "translation_status": data["translation_status"],
    }
