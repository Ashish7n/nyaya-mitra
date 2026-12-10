import sqlite3

db = r"C:\Users\ashis\Desktop\nyaya-mitra\backend\data\lexindia.db"
con = sqlite3.connect(db)
con.row_factory = sqlite3.Row

for table in ("sections", "bns_sections", "chapters"):
    print("\n---", table, "---")
    if table == "sections":
        rows = con.execute("""
            SELECT section_number, heading_en, text_en,
                   heading_te, text_te, translation_status,
                   chapter_number, source
            FROM sections
            WHERE act_code = 'bns'
            ORDER BY CAST(section_number AS INTEGER)
            LIMIT 5
        """).fetchall()
    elif table == "bns_sections":
        rows = con.execute("""
            SELECT section_number, heading_en, text_en,
                   heading_te, text_te, translation_status, source
            FROM bns_sections
            ORDER BY section_number
            LIMIT 5
        """).fetchall()
    else:
        rows = con.execute("""
            SELECT chapter_number, heading_en, heading_te, source
            FROM chapters
            WHERE act_code = 'bns'
            ORDER BY CAST(chapter_number AS INTEGER)
        """).fetchall()

    for row in rows:
        print(dict(row))

con.close()
