"""
Migration SQLite → PostgreSQL pour InvoicePay.
Transfère tous les utilisateurs et données existantes depuis dev.db.

Usage (depuis la racine du dépôt) :
    python scripts/migrate_sqlite_to_postgres.py

Prérequis :
    - PostgreSQL conteneur démarré : docker compose -f docker-compose.dev.yml up -d
    - Backend lancé une fois pour créer les tables : uvicorn backend.app.main:app
    - psycopg2-binary installé
"""
import os, sys, sqlite3, uuid as _uuid

try:
    import psycopg2
except ImportError:
    sys.exit("psycopg2-binary manquant : pip install psycopg2-binary")

SQLITE_DB = os.path.join(os.path.dirname(__file__), "..", "dev.db")

# psycopg2 veut postgresql:// sans dialecte SQLAlchemy
PG_DSN = os.getenv(
    "DATABASE_URL",
    "postgresql+psycopg2://invoicepay:invoicepay2026@localhost:5433/invoicepay"
).replace("+psycopg2", "")

# Colonnes booléennes par table (SQLite stocke 0/1, PG veut True/False)
BOOL_COLS = {
    "users": ["is_active", "is_email_verified", "totp_enabled"],
    "organisations": ["is_active"],
    "login_events": ["success"],
}

# Colonnes UUID par table (SQLite les stocke en texte, PG attend uuid)
UUID_COLS = {
    "users": ["id"],
    "organisations": ["id", "owner_id"],
    "organisation_members": ["id", "organisation_id", "user_id"],
    "refresh_tokens": ["id", "user_id", "family_id"],
    "login_events": ["id", "user_id"],
    "offers": ["id", "organization_id", "created_by_id"],
    "applications": ["id", "offer_id", "freelance_id"],
    "missions": ["id", "freelance_id", "client_id", "organization_id",
                 "offer_id", "application_id", "confirmed_by_id", "payment_approved_by_id"],
    "reviews": ["id", "mission_id", "author_id"],
}

def coerce(table, col_names, row):
    """Convertit les valeurs SQLite (0/1 et strings UUID) en types PG."""
    result = []
    bools = BOOL_COLS.get(table, [])
    uuids = UUID_COLS.get(table, [])
    for name, val in zip(col_names, row):
        if name in bools:
            result.append(bool(val) if val is not None else None)
        elif name in uuids and val is not None:
            try:
                result.append(str(_uuid.UUID(str(val))))
            except Exception:
                result.append(val)
        else:
            result.append(val)
    return tuple(result)

# Ordre d'insertion qui respecte les FK
TABLE_ORDER = [
    "users",
    "organisations",
    "organisation_members",
    "refresh_tokens",
    "login_events",
    "offers",
    "applications",
    "missions",
    "reviews",
    # tables du module P2 avec schéma différent
    "organizations",
    "memberships",
]

def migrate():
    if not os.path.exists(SQLITE_DB):
        print(f"dev.db introuvable ({SQLITE_DB}) — rien à migrer.")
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

    # Tables réellement présentes dans SQLite
    all_tables = [r[0] for r in sqlite_con.execute(
        "SELECT name FROM sqlite_master WHERE type='table' AND name NOT LIKE 'sqlite_%'"
    ).fetchall()]

    # Respecter l'ordre FK
    ordered = [t for t in TABLE_ORDER if t in all_tables]
    ordered += [t for t in all_tables if t not in ordered]

    print(f"Tables à migrer (dans l'ordre) : {ordered}\n")
    total = 0

    for table in ordered:
        rows = sqlite_con.execute(f'SELECT * FROM "{table}"').fetchall()
        if not rows:
            print(f"  {table} : vide")
            continue

        col_names = [d[0] for d in sqlite_con.execute(
            f'SELECT * FROM "{table}" LIMIT 0').description]

        values = [coerce(table, col_names, row) for row in rows]
        col_sql = ", ".join(f'"{c}"' for c in col_names)
        placeholders = ", ".join(["%s"] * len(col_names))

        try:
            pg_cur.executemany(
                f'INSERT INTO "{table}" ({col_sql}) VALUES ({placeholders}) ON CONFLICT DO NOTHING',
                values
            )
            pg_con.commit()
            print(f"  ✓ {table} : {len(values)} ligne(s) copiée(s)")
            total += len(values)
        except Exception as e:
            pg_con.rollback()
            print(f"  ✗ {table} : {e}")

    pg_cur.close()
    pg_con.close()
    sqlite_con.close()
    print(f"\n✅ Migration terminée — {total} lignes au total.")

if __name__ == "__main__":
    migrate()
