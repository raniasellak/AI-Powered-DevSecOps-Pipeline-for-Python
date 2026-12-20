"""
Migration SQLite → PostgreSQL pour InvoicePay.
Transfère tous les utilisateurs et données existantes depuis dev.db.

Usage (depuis la racine du dépôt) :
    python scripts/migrate_sqlite_to_postgres.py

Prérequis :
    - PostgreSQL conteneur démarré : docker compose -f docker-compose.dev.yml up -d
    - psycopg2-binary installé    : pip install psycopg2-binary
"""
import os, sys, sqlite3

try:
    import psycopg2
except ImportError:
    sys.exit("psycopg2-binary manquant : pip install psycopg2-binary")

SQLITE_DB = os.path.join(os.path.dirname(__file__), "..", "dev.db")
PG_DSN    = os.getenv(
    "DATABASE_URL",
    "postgresql://invoicepay:invoicepay2026@localhost:5433/invoicepay"
)

def migrate():
    if not os.path.exists(SQLITE_DB):
        print(f"dev.db introuvable ({SQLITE_DB}) — rien à migrer, OK.")
        return

    sqlite_con = sqlite3.connect(SQLITE_DB)
    sqlite_con.row_factory = sqlite3.Row

    try:
        pg_con = psycopg2.connect(PG_DSN)
    except Exception as e:
        sys.exit(
            f"\nConnexion PostgreSQL impossible : {e}\n"
            "Vérifiez que le conteneur tourne :\n"
            "  docker compose -f docker-compose.dev.yml up -d\n"
        )

    pg_cur = pg_con.cursor()

    # Toutes les tables SQLite existantes
    tables = [r[0] for r in sqlite_con.execute(
        "SELECT name FROM sqlite_master WHERE type='table' AND name NOT LIKE 'sqlite_%'"
    ).fetchall()]
    print(f"Tables SQLite : {tables}\n")

    migrated_total = 0
    for table in tables:
        rows = sqlite_con.execute(f'SELECT * FROM "{table}"').fetchall()
        if not rows:
            print(f"  {table} : vide")
            continue
        cols = [d[0] for d in sqlite_con.execute(f'SELECT * FROM "{table}" LIMIT 0').description]
        col_sql = ", ".join(f'"{c}"' for c in cols)
        placeholders = ", ".join(["%s"] * len(cols))
        values = [tuple(row) for row in rows]
        try:
            pg_cur.executemany(
                f'INSERT INTO "{table}" ({col_sql}) VALUES ({placeholders}) ON CONFLICT DO NOTHING',
                values
            )
            pg_con.commit()
            print(f"  ✓ {table} : {len(values)} ligne(s) copiée(s)")
            migrated_total += len(values)
        except Exception as e:
            pg_con.rollback()
            print(f"  ✗ {table} : {e}")

    pg_cur.close()
    pg_con.close()
    sqlite_con.close()
    print(f"\n✅ Migration terminée — {migrated_total} lignes au total.")

if __name__ == "__main__":
    migrate()
