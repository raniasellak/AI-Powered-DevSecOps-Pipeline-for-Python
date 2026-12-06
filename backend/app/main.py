import os

from fastapi import FastAPI

from .auth import models as auth_models  # noqa: F401
from .auth.router import router as auth_router
from .database import Base, engine
from .invoices import models as invoice_models  # noqa: F401
from .invoices.router import router as invoices_router

Base.metadata.create_all(bind=engine)

app = FastAPI(title="InvoicePay API")


@app.middleware("http")
async def security_headers(request, call_next):
    """En-têtes de sécurité ajoutés à toutes les réponses (alertes ZAP 10021 et 90004)."""
    response = await call_next(request)
    response.headers.setdefault("X-Content-Type-Options", "nosniff")
    response.headers.setdefault("Cross-Origin-Resource-Policy", "same-origin")
    return response


app.include_router(auth_router)
app.include_router(invoices_router)


@app.get("/health")
def health():
    # RENDER_GIT_COMMIT est fourni par Render : la CI s'en sert pour vérifier
    # que le staging sert bien le commit qui a passé tous les contrôles.
    return {"status": "ok", "version": os.getenv("RENDER_GIT_COMMIT", "dev")[:7]}