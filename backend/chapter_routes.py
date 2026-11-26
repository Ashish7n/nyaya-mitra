from fastapi import APIRouter, HTTPException, Query
from database import get_connection

router = APIRouter(prefix="/chapters", tags=["Chapters"])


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
        rows = connection.execute("""
            SELECT act_code, chapter_number, heading_en, heading_te, chapter_order, source
            FROM chapters
            WHERE act_code = ?
            ORDER BY chapter_order ASC, CAST(chapter_number AS INTEGER)
        """, (act_code,)).fetchall()

    chapters_list = []
    for r in rows:
        item = dict(r)
        if str(item["chapter_number"]).isdigit():
            item["chapter_number"] = int(item["chapter_number"])
        chapters_list.append(item)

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
        row = connection.execute("""
            SELECT act_code, chapter_number, heading_en, heading_te, chapter_order, source
            FROM chapters
            WHERE act_code = ? AND (chapter_number = ? OR UPPER(chapter_number) = UPPER(?))
        """, (act_code, c_term, c_term)).fetchone()

        if not row:
            raise HTTPException(
                status_code=404,
                detail=f"Chapter '{chapter_number}' not found for act '{act_code}'"
            )

        chapter_data = dict(row)
        if str(chapter_data["chapter_number"]).isdigit():
            chapter_data["chapter_number"] = int(chapter_data["chapter_number"])

        # Fetch sections in this chapter
        sec_rows = connection.execute("""
            SELECT section_number, heading_en, heading_te, translation_status
            FROM sections
            WHERE act_code = ? AND (chapter_number = ? OR UPPER(chapter_number) = UPPER(?))
            ORDER BY CAST(section_number AS INTEGER), section_number ASC
        """, (act_code, c_term, c_term)).fetchall()

        sections_list = []
        for s in sec_rows:
            s_item = dict(s)
            if str(s_item["section_number"]).isdigit():
                s_item["section_number"] = int(s_item["section_number"])
            sections_list.append(s_item)

        chapter_data["sections"] = sections_list
        chapter_data["total_sections"] = len(sections_list)

        return chapter_data

