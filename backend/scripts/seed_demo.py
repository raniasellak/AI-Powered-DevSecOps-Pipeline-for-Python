"""
Remplit une base avec des données de démonstration réalistes, en passant par
les vrais services (factures, preuves, journal d'audit chaîné, paiement).

Usage (depuis backend/) : DATABASE_URL=... python -m scripts.seed_demo
Utilisé par le test de restauration : on sauvegarde cette base, on la
restaure ailleurs, puis scripts.verify_restore compare les deux.
"""
import os

os.environ.setdefault("JWT_SECRET_KEY", "seed-only-not-a-real-secret-0123456789")

from app.auth.models import User
from app.auth.security import hash_password
from app.database import Base, SessionLocal, engine
from app.invoices.service import (
    anchor_to_blockchain,
    create_invoice_for_mission,
    generate_pay_link,
    log_action,
    mark_invoice_paid,
)
from app.missions import models as _mission_models  # noqa: F401 (tables de P2)
from app.missions.models import Mission


def main() -> None:
    Base.metadata.create_all(bind=engine)
    db = SessionLocal()
    try:
        freelance = User(email="freelance.demo@example.com", role="freelance",
                         password_hash=hash_password("demo-password-123"), is_email_verified=True)
        client = User(email="client.demo@example.com", role="freelance",
                      password_hash=hash_password("demo-password-123"), is_email_verified=True)
        finance = User(email="finance.demo@example.com", role="freelance",
                       password_hash=hash_password("demo-password-123"), is_email_verified=True)
        db.add_all([freelance, client, finance])
        db.commit()

        for i, amount in enumerate([1500.00, 2000.00, 750.50]):
            mission = Mission(title=f"Mission démo {i + 1}", description="Données de test",
                              amount=amount, freelance_id=freelance.id,
                              client_id=client.id, status="confirmed",
                              payment_approved_by_id=finance.id)  # approbation finance (M12)
            db.add(mission)
            db.commit()
            log_action(freelance.id, "mission.created", "mission", str(mission.id), db)

            invoice = create_invoice_for_mission(mission.id, db)
            anchor_to_blockchain(invoice, db)
            log_action(freelance.id, "invoice.created", "invoice", str(invoice.id), db)
            generate_pay_link(invoice.id, "http://localhost:8000/v1", db)
            if i < 2:  # deux missions payées, une en attente
                mark_invoice_paid(invoice.id, db)

        print("Données de démonstration créées")
    finally:
        db.close()


if __name__ == "__main__":
    main()
