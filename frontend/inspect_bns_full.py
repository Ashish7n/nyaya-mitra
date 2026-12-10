import json
import sqlite3

source = r"C:\Users\ashis\Desktop\nyaya-mitra\backend\data\laws\bns\bns_sections_translation_backup.json"
db = r"C:\Users\ashis\Desktop\nyaya-mitra\backend\data\lexindia.db"

with open(source, encoding="utf-8") as f:
    data = json.load(f)

print("=== SOURCE JSON ===")
print("Record count:", len(data))
print("First record:")
print(json.dumps(data[0], ensure_ascii=False, indent=2))

print("\n=== DATABASE SCHEMAS AND COUNTS ===")
con = sqlite3.connect(db)
con.row_factory = sqlite3.Row

for table in ("sections", "bns_sections", "chapters"):
    exists = con.execute(
        "SELECT name FROM sqlite_master WHERE type='table' AND name=?",
        (table,)
    ).fetchone()

    if not exists:
        print(f"\n{table}: TABLE NOT FOUND")
        continue

    print(f"\n--- {table} columns ---")
    for col in con.execute(f"PRAGMA table_info({table})"):
        print(dict(col))

    if table == "sections":
        count = con.execute(
            "SELECT COUNT(*) FROM sections WHERE act_code='bns'"
        ).fetchone()[0]
    elif table == "bns_sections":
        count = con.execute(
            "SELECT COUNT(*) FROM bns_sections"
        ).fetchone()[0]
    else:
        count = con.execute(
            "SELECT COUNT(*) FROM chapters WHERE act_code='bns'"
        ).fetchone()[0]

    print("BNS record count:", count)

con.close()
