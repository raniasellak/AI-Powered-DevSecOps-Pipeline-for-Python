import sqlite3, sys
con = sqlite3.connect("dev.db")
tables = [r[0] for r in con.execute("SELECT name FROM sqlite_master WHERE type='table'").fetchall()]
print("Tables dans dev.db :", tables)
users = con.execute("SELECT email, role, created_at FROM users ORDER BY created_at DESC LIMIT 10").fetchall()
print(f"\nUtilisateurs ({len(users)}) :")
for u in users:
    print(f"  {u[0]}  |  {u[1]}  |  {u[2]}")
con.close()
