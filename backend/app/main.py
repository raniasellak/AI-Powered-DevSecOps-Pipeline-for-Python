from fastapi import FastAPI
from fastapi.middleware.cors import CORSMiddleware

from .auth import models as auth_models  # noqa: F401
from .auth.router import router as auth_router
from .database import Base, engine
from .metrics import instrumentator, metrics_router
from .missions import models as mission_models  # noqa: F401  (P2)
from .missions.router import router as missions_router
from .organisations.router import router as org_router
from .organizations.router import router as organizations_router

# Crée toutes les tables au démarrage
Base.metadata.create_all(bind=engine)

app = FastAPI(
    title="InvoicePay API",
    version="1.0.0",
    description="Pipeline DevSecOps augmentée par IA — Projet 5 SIT3",
)

# CORS restreint (pas de wildcard en production)
app.add_middleware(
    CORSMiddleware,
    allow_origins=["http://localhost:3000", "http://localhost:8080"],
    allow_credentials=True,
    allow_methods=["*"],
    allow_headers=["*"],
)

# Prometheus — expose /metrics
instrumentator.instrument(app).expose(app, include_in_schema=False)

app.include_router(auth_router)
app.include_router(org_router)
# Requis par missions/ ; doublon avec organisations/ a fusionner (P1 + P2)
app.include_router(organizations_router)
app.include_router(missions_router)
app.include_router(metrics_router)


@app.get("/health", tags=["ops"])
def health():
    return {"status": "ok"}
