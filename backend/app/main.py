from fastapi import FastAPI

from .auth import models  # noqa: F401  (enregistre la table users)
from .auth.router import router as auth_router
from .database import Base, engine
from .missions import models as mission_models  # noqa: F401
from .missions.router import router as missions_router
from .organizations import models as organization_models  # noqa: F401
from .organizations.router import router as organizations_router

Base.metadata.create_all(bind=engine)

app = FastAPI(title="InvoicePay API")
app.include_router(auth_router)
app.include_router(organizations_router)
app.include_router(missions_router)


@app.get("/health")
def health():
    return {"status": "ok"}
