import json
import sqlite3
from pathlib import Path

root = Path("C:/Users/ashis/Desktop/nyaya-mitra")
db = root / "backend/data/lexindia.db"
backup = root / "backend/data/lexindia.before_bns_english_20261210_152339.db"
source = root / "backend/data/laws/bns/bns_sections_translation_backup.json"

data = json.loads(source.read_text(encoding="utf-8"))

current = sqlite3.connect(db)
old = sqlite3.connect(backup)

def rows(conn, query):
    return conn.execute(query).fetchall()

print("=== FINAL DATABASE VERIFICATION ===")

# Verify English content against source
errors = []
for item in data:
    row = current.execute("""
        SELECT heading_en, text_en, chapter_number
        FROM sections
        WHERE act_code='bns' AND section_number=?
    """, (str(item["section_number"]),)).fetchone()

    expected = (
        item["heading_en"].strip(),
        item["text_en"].strip(),
        str(item["chapter_number"])
    )

    if row != expected:
        errors.append(item["section_number"])

print("English records matching source:", 358 - len(errors), "/ 358")
print("English mismatches:", errors)

# Verify Telugu fields against backup
telugu_query = """
    SELECT section_number, heading_te, text_te,
           chapter_name_te, translation_status,
           translation_provenance
    FROM sections WHERE act_code='bns'
    ORDER BY section_number
"""

telugu_unchanged = (
    rows(current, telugu_query) == rows(old, telugu_query)
)
print("BNS Telugu data unchanged:", telugu_unchanged)

# Verify BNSS and BSA completely
other_query = """
    SELECT * FROM sections
    WHERE act_code IN ('bnss', 'bsa')
    ORDER BY act_code, section_number
"""

other_unchanged = (
    rows(current, other_query) == rows(old, other_query)
)
print("BNSS/BSA unchanged:", other_unchanged)

# Verify legacy BNS table
legacy_unchanged = (
    rows(current, "SELECT * FROM bns_sections ORDER BY section_number")
    == rows(old, "SELECT * FROM bns_sections ORDER BY section_number")
)
print("Legacy BNS table unchanged:", legacy_unchanged)

# Verify chapter Telugu fields
chapter_query = """
    SELECT chapter_number, heading_te,
           heading_te_aliases, all_supplied_chapter_names
    FROM chapters WHERE act_code='bns'
    ORDER BY chapter_number
"""

chapters_unchanged = (
    rows(current, chapter_query) == rows(old, chapter_query)
)
print("BNS chapter Telugu metadata unchanged:", chapters_unchanged)

print("\n=== SECTION 1 SAMPLE ===")
sample = current.execute("""
    SELECT heading_en, heading_te, translation_status
    FROM sections
    WHERE act_code='bns' AND section_number='1'
""").fetchone()

print("English heading:", sample[0])
print("Telugu heading:", sample[1])
print("Translation status:", sample[2])

success = (
    not errors
    and telugu_unchanged
    and other_unchanged
    and legacy_unchanged
    and chapters_unchanged
)

print("\nFINAL RESULT:", "ALL CHECKS PASSED" if success else "CHECKS FAILED")

current.close()
old.close()

if not success:
    raise SystemExit(1)
