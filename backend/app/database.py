from sqlalchemy import create_engine
from sqlalchemy.orm import DeclarativeBase, sessionmaker

from .config import settings


def normalize_database_url(url: str) -> str:
    """Choisit explicitement le pilote PostgreSQL installé (psycopg2).

    Depuis SQLAlchemy 2.1, « postgresql:// » utilise par défaut psycopg 3,
    qui n'est pas dans requirements.txt : la connexion échouait (staging,
    production, test de sauvegarde). Les autres URL ne changent pas.
    """
    if url.startswith("postgresql://"):
        return "postgresql+psycopg2://" + url.removeprefix("postgresql://")
    return url


database_url = normalize_database_url(settings.database_url)

# check_same_thread n'existe que pour SQLite
connect_args = (
    {"check_same_thread": False}
    if database_url.startswith("sqlite")
    else {}
)

engine = create_engine(database_url, connect_args=connect_args)
SessionLocal = sessionmaker(bind=engine, autoflush=False, autocommit=False)


class Base(DeclarativeBase):
    """Classe de base de tous les modeles (tables)."""


def get_db():
    """Ouvre une session par requete et la ferme toujours a la fin."""
    db = SessionLocal()
    try:
        yield db
    finally:
        db.close()