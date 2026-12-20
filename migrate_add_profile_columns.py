"""
Migration manuelle : ajout des colonnes de profil à la table users.
SQLite supporte ALTER TABLE ADD COLUMN.
Idempotent : si la colonne existe déjà, on l'ignore.
Exécuter UNE SEULE FOIS : python migrate_add_profile_columns.py
"""
import sqlite3, os, sys

DB = os.getenv("DATABASE_URL", "sqlite:///./dev.db").replace("sqlite:///", "")
if not os.path.exists(DB):
    print(f"Base introuvable : {DB}")
    sys.exit(1)

NEW_COLS = [
    ("display_name",  "VARCHAR(120)"),
    ("bio",           "VARCHAR(500)"),
    ("avatar_url",    "VARCHAR(512)"),
    ("location",      "VARCHAR(120)"),
    ("skills",        "VARCHAR(500)"),
    ("hourly_rate",   "VARCHAR(20)"),
]

con = sqlite3.connect(DB)
existing = {row[1] for row in con.execute("PRAGMA table_info(users)").fetchall()}
print("Colonnes existantes dans users :", sorted(existing))

added = []
for col_name, col_type in NEW_COLS:
    if col_name not in existing:
        con.execute(f"ALTER TABLE users ADD COLUMN {col_name} {col_type}")
        added.append(col_name)
        print(f"  + ajouté : {col_name}")
    else:
        print(f"  = déjà là : {col_name}")

con.commit()
con.close()
if added:
    print(f"\n✅ Migration OK : {len(added)} colonne(s) ajoutée(s) → {added}")
else:
    print("\n✅ Aucune migration nécessaire, tout était déjà en place.")
