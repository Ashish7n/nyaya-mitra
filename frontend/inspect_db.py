import sqlite3

db = r"C:\Users\ashis\Desktop\nyaya-mitra\backend\data\lexindia.db"
con = sqlite3.connect(db)

for (table,) in con.execute("SELECT name FROM sqlite_master WHERE type='table' ORDER BY name"):
    print("\nTABLE:", table)
    columns = con.execute(f'PRAGMA table_info("{table}")').fetchall()
    print("COLUMNS:", [(c[1], c[2]) for c in columns])

    if any(c[1] == "act_code" for c in columns):
        count = con.execute(
            f'SELECT COUNT(*) FROM "{table}" WHERE act_code = ?', ("bns",)
        ).fetchone()[0]
        print("BNS RECORDS:", count)

con.close()
