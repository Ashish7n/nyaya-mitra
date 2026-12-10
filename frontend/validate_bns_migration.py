import json
import sqlite3
from pathlib import Path
from collections import Counter

root = Path("C:/Users/ashis/Desktop/nyaya-mitra")
source = root / "backend/data/laws/bns/bns_sections_translation_backup.json"
db = root / "backend/data/lexindia.db"

data = json.loads(source.read_text(encoding="utf-8"))
keys = [(str(x["act_code"]).lower(), str(x["section_number"])) for x in data]

print("=== SOURCE VALIDATION ===")
print("Records:", len(data))
print("Duplicate keys:", [k for k, n in Counter(keys).items() if n > 1])
print("Act codes:", dict(Counter(x["act_code"] for x in data)))
print("Missing English headings:", sum(not x.get("heading_en", "").strip() for x in data))
print("Missing English texts:", sum(not x.get("text_en", "").strip() for x in data))
print("Chapter numbers:", sorted({str(x["chapter_number"]) for x in data}, key=lambda x: int(x)))

con = sqlite3.connect(db)

for table, query in [
    ("sections", "SELECT section_number FROM sections WHERE act_code='bns'"),
    ("bns_sections", "SELECT section_number FROM bns_sections"),
]:
    existing = {str(r[0]) for r in con.execute(query)}
    incoming = {str(x["section_number"]) for x in data}

    print(f"\n=== {table.upper()} ===")
    print("Existing rows:", len(existing))
    print("Missing from database:", sorted(incoming - existing, key=lambda x: int(x)))
    print("Not in source:", sorted(existing - incoming, key=lambda x: int(x)))

print("\n=== BACKEND TABLE REFERENCES ===")
for folder in (root / "backend", root / "frontend"):
    for path in folder.rglob("*"):
        if path.suffix not in (".py", ".dart"):
            continue
        if any(part in {".venv", "venv", "build", ".dart_tool", "__pycache__"} for part in path.parts):
            continue
        try:
            lines = path.read_text(encoding="utf-8").splitlines()
        except Exception:
            continue
        for i, line in enumerate(lines, 1):
            if "bns_sections" in line or "FROM sections" in line or "JOIN sections" in line:
                print(f"{path.relative_to(root)}:{i}: {line.strip()}")

con.close()
