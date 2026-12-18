import os

from fastapi import FastAPI
from fastapi.middleware.cors import CORSMiddleware

from .auth import models as auth_models  # noqa: F401
from .auth.router import router as auth_router
from .database import Base, engine
from .invoices import models as invoice_models  # noqa: F401  (P3)
from .invoices.router import router as invoices_router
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


@app.middleware("http")
async def security_headers(request, call_next):
    """En-têtes de sécurité ajoutés à toutes les réponses (alertes ZAP 10021 et 90004)."""
    response = await call_next(request)
    response.headers.setdefault("X-Content-Type-Options", "nosniff")
    response.headers.setdefault("Cross-Origin-Resource-Policy", "same-origin")
    return response


# Prometheus — expose /metrics
instrumentator.instrument(app).expose(app, include_in_schema=False)

app.include_router(auth_router)
app.include_router(org_router)
# Requis par missions/ ; doublon avec organisations/ a fusionner (P1 + P2)
app.include_router(organizations_router)
app.include_router(missions_router)
app.include_router(invoices_router)
app.include_router(metrics_router)


@app.get("/health", tags=["ops"])
def health():
    # Version déployée : APP_VERSION, posée par deploy/aws/deploy.sh (AWS) ou
    # scripts/deploy_prod.ps1 (local). Sert à vérifier que l'environnement
    # sert bien le commit qui a passé tous les contrôles de la pipeline.
    version = os.getenv("APP_VERSION", "dev")
    return {"status": "ok", "version": version[:7]}
