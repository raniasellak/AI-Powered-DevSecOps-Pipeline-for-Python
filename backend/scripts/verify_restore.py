"""
Vérifie qu'une base restaurée est une copie fidèle et intègre de la source.

Usage (depuis backend/) :
    python -m scripts.verify_restore <URL base source> <URL base restaurée>

Contrôles :
  1. chaque table a le même nombre de lignes ;
  2. chaque table a exactement le même contenu (empreinte de toutes les lignes) ;
  3. la chaîne du journal d'audit est valide dans la base restaurée ;
  4. chaque facture restaurée correspond toujours à sa preuve ancrée.
Code retour 1 au premier écart : le test de restauration échoue en CI.
"""
import hashlib
import os
import sys

os.environ.setdefault("JWT_SECRET_KEY", "verify-only-not-a-real-secret-0123456789")

from app.auth import models as _auth_models  # noqa: F401
from app.database import Base, normalize_database_url
from app.invoices.models import Invoice
from app.invoices.service import verify_audit_chain, verify_invoice_integrity
from app.missions import models as _mission_models  # noqa: F401 (tables de P2)
from sqlalchemy import create_engine, select
from sqlalchemy.orm import sessionmaker


def table_fingerprints(engine) -> dict[str, tuple[int, str]]:
    """(nombre de lignes, SHA-256 des lignes triées) pour chaque table."""
    result = {}
    with engine.connect() as conn:
        for table in Base.metadata.sorted_tables:
            rows = sorted(repr(tuple(row)) for row in conn.execute(select(table)))
            digest = hashlib.sha256("\n".join(rows).encode()).hexdigest()
            result[table.name] = (len(rows), digest)
    return result


def main(source_url: str, restored_url: str) -> int:
    source = create_engine(normalize_database_url(source_url))
    restored = create_engine(normalize_database_url(restored_url))
    ok = True

    src, dst = table_fingerprints(source), table_fingerprints(restored)
    for name, (count, digest) in src.items():
        r_count, r_digest = dst.get(name, (None, None))
        same = r_count == count and r_digest == digest
        ok &= same
        print(f"{'OK ' if same else 'KO '} {name:<20} source={count:<4} restaurée={r_count}")

    db = sessionmaker(bind=restored)()
    try:
        chain = verify_audit_chain(db)
        ok &= chain["valid"] and chain["entries"] > 0
        print(f"{'OK ' if chain['valid'] else 'KO '} chaîne d'audit       {chain['entries']} lignes")

        for invoice in db.query(Invoice).all():
            valid = verify_invoice_integrity(invoice, db)["valid"]
            ok &= valid
            print(f"{'OK ' if valid else 'KO '} facture {invoice.number}")
    finally:
        db.close()

    print("Restauration vérifiée" if ok else "ÉCHEC : la base restaurée diffère")
    return 0 if ok else 1


if __name__ == "__main__":
    if len(sys.argv) != 3:
        print(__doc__)
        sys.exit(2)
    sys.exit(main(sys.argv[1], sys.argv[2]))
