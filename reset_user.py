import sqlite3, os

db_path = os.path.join(os.path.dirname(__file__), "dev.db")
print(f"Base : {db_path}")

conn = sqlite3.connect(db_path)
conn.execute("DELETE FROM users WHERE email='chaimacharif37@gmail.com'")
conn.execute("DELETE FROM refresh_tokens")
conn.execute("DELETE FROM login_events")
conn.commit()
count = conn.execute("SELECT COUNT(*) FROM users").fetchone()[0]
conn.close()
print(f"Compte supprime. Users restants: {count}")
