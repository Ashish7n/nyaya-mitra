import re
from fastapi import APIRouter, HTTPException, Query
from database import get_connection

router = APIRouter(prefix="/sections", tags=["Sections"])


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
):
    offset = (page - 1) * page_size

    with get_connection() as connection:
        act_code = _validate_act(act, connection)

        if search and search.strip():
            term = search.strip()

            # Check if search term is an exact section identifier:
            # 1. Pure digits (e.g. "42", "107")
            # 2. Alphanumeric section pattern (e.g. "107A", "144A", "376AB")
            # 3. Matches an existing section_number in this act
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
                    (act_code, term, term)
                ).fetchone()
                if check_row:
                    is_exact_match = True
                    exact_number_val = check_row["section_number"]

            if is_exact_match:
                condition = "act_code = ? AND (section_number = ? OR UPPER(section_number) = UPPER(?))"
                params = [act_code, exact_number_val, exact_number_val]
                count_params = [act_code, exact_number_val, exact_number_val]
            else:
                condition = """
                    act_code = ? AND (
                        heading_en LIKE ? OR
                        heading_te LIKE ? OR
                        text_en LIKE ? OR
                        text_te LIKE ?
                    )
                """
                like_val = f"%{term}%"
                params = [act_code, like_val, like_val, like_val, like_val]
                count_params = [act_code, like_val, like_val, like_val, like_val]

            sql = f"""
                SELECT section_number, heading_en, text_en,
                       heading_te, text_te, translation_status
                FROM sections
                WHERE {condition}
            """
            count_sql = f"SELECT COUNT(*) FROM sections WHERE {condition}"
        else:
            sql = """
                SELECT section_number, heading_en, text_en,
                       heading_te, text_te, translation_status
                FROM sections
                WHERE act_code = ?
            """
            count_sql = "SELECT COUNT(*) FROM sections WHERE act_code = ?"
            params = [act_code]
            count_params = [act_code]

        sql += " ORDER BY CAST(section_number AS INTEGER), section_number LIMIT ? OFFSET ?"
        params.extend([page_size, offset])

        total = connection.execute(count_sql, count_params).fetchone()[0]
        rows = connection.execute(sql, params).fetchall()

    sections_list = []
    for row in rows:
        item = dict(row)
        if str(item["section_number"]).isdigit():
            item["section_number"] = int(item["section_number"])
        sections_list.append(item)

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

        data = dict(row)
        if str(data["section_number"]).isdigit():
            data["section_number"] = int(data["section_number"])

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
