"""Mise à niveau du schéma d'une base existante, sans perte de données (P3).

Le projet n'a pas de migrations (Alembic) : ``Base.metadata.create_all``
crée les tables manquantes au démarrage, mais ne modifie jamais une table
qui existe déjà. Une base créée avec une ancienne version (staging,
production) gardait donc l'ancien schéma : /health répondait, mais
l'inscription renvoyait une erreur 500 (colonne inconnue).

Ce module, lancé par deploy/aws/deploy.sh juste APRÈS la sauvegarde et
AVANT le démarrage de la nouvelle version, fait seulement des changements
qui ne suppriment rien :

- crée les tables et index manquants ;
- ajoute les colonnes manquantes (avec leur valeur par défaut serveur) ;
- rend facultatives (DROP NOT NULL) les anciennes colonnes obligatoires
  que le code n'utilise plus, sinon chaque INSERT échouerait.

Il ne supprime ni ne renomme aucune table ou colonne. S'il reste un écart
qu'il ne sait pas corriger sans risque (colonne obligatoire à ajouter dans
une table qui contient déjà des lignes), il s'arrête avec le code 1 : le
déploiement s'arrête et l'ancienne version continue de tourner.

    python -m app.db_migrate            # applique
    python -m app.db_migrate --dry-run  # affiche seulement
"""

import sys

from sqlalchemy import inspect, literal, text

# Tous les modèles (sans importer app.main, qui crée des tables au chargement)
from .auth import models as _auth  # noqa: F401
from .database import Base, engine
from .invoices import models as _invoices  # noqa: F401
from .missions import models as _missions  # noqa: F401
from .payments import models as _payments  # noqa: F401
from .payouts import models as _payouts  # noqa: F401


def _quote(name: str) -> str:
    return engine.dialect.identifier_preparer.quote(name)


def plan() -> tuple[list[str], list[str]]:
    """Renvoie (instructions SQL sûres, problèmes bloquants)."""
    insp = inspect(engine)
    existing = set(insp.get_table_names())
    statements: list[str] = []
    problems: list[str] = []

    with engine.connect() as conn:
        for table in Base.metadata.sorted_tables:
            if table.name not in existing:
                continue  # créée plus bas par create_all, avec ses index
            db_cols = {c["name"]: c for c in insp.get_columns(table.name)}
            model_cols = {c.name for c in table.columns}
            rows = conn.execute(
                text(f"SELECT COUNT(*) FROM {_quote(table.name)}")
            ).scalar()

            for col in table.columns:
                if col.name in db_cols:
                    continue
                coltype = col.type.compile(dialect=engine.dialect)
                sql = (
                    f"ALTER TABLE {_quote(table.name)} "
                    f"ADD COLUMN {_quote(col.name)} {coltype}"
                )
                default = None
                server = col.server_default
                if server is not None and hasattr(server, "arg"):
                    arg = server.arg
                    default = arg.text if hasattr(arg, "text") else f"'{arg}'"
                elif col.default is not None and col.default.is_scalar:
                    # valeur par défaut Python (ex. False) : sert à remplir
                    # les lignes existantes
                    default = str(
                        literal(col.default.arg, col.type).compile(
                            dialect=engine.dialect,
                            compile_kwargs={"literal_binds": True},
                        )
                    )
                if default is not None:
                    sql += f" DEFAULT {default}"
                if not col.nullable:
                    if default is None and rows:
                        problems.append(
                            f"{table.name}.{col.name} : colonne obligatoire sans "
                            f"valeur par défaut, et la table a {rows} ligne(s)"
                        )
                        continue
                    sql += " NOT NULL"
                statements.append(sql)

            for name, info in db_cols.items():
                if name in model_cols or info["nullable"]:
                    continue
                if info.get("default") is not None:
                    continue  # la base sait remplir la colonne seule
                statements.append(
                    f"ALTER TABLE {_quote(table.name)} "
                    f"ALTER COLUMN {_quote(name)} DROP NOT NULL"
                )

    return statements, problems


def main(argv: list[str]) -> int:
    dry_run = "--dry-run" in argv
    statements, problems = plan()

    for sql in statements:
        print(("[dry-run] " if dry_run else "") + sql)
    for problem in problems:
        print(f"BLOQUANT : {problem}", file=sys.stderr)
    if problems:
        print("Schéma non modifié : corriger à la main (voir docs/deploiement.md).",
              file=sys.stderr)
        return 1
    if dry_run:
        return 0

    with engine.begin() as conn:  # tout ou rien
        for sql in statements:
            conn.execute(text(sql))
    # tables et index manquants (checkfirst : ne touche pas l'existant)
    Base.metadata.create_all(bind=engine)
    for table in Base.metadata.sorted_tables:
        for index in table.indexes:
            index.create(bind=engine, checkfirst=True)

    print(f"Schéma à jour ({len(statements)} modification(s)).")
    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
