"""
Brique DevSecOps P1 — Continuous Monitoring (Pratique Tier 1 n°5)
Prometheus + métriques de sécurité applicatives.

Métriques exposées :
  invoicepay_login_total{result}        — tentatives de connexion (success/failure/mfa_pending)
  invoicepay_login_failures_total{reason} — échecs détaillés (bad_credentials/bad_totp/...)
  invoicepay_mfa_events_total{event}    — setup/confirm/disable/validated
  invoicepay_token_issues_total         — access tokens émis
  invoicepay_suspicious_logins_total    — connexions suspectes (même IP > seuil)

Toutes ces métriques alimentent Grafana via le endpoint /metrics (scrape Prometheus).
"""

from prometheus_client import Counter, Histogram
from prometheus_fastapi_instrumentator import Instrumentator
from fastapi import APIRouter

# ---------------------------------------------------------------------------
# Instrumentateur HTTP automatique (latence, codes HTTP par route)
# ---------------------------------------------------------------------------
instrumentator = Instrumentator(
    should_group_status_codes=False,
    should_ignore_untemplated=True,
    should_respect_env_var=False,
    should_instrument_requests_inprogress=True,
    excluded_handlers=["/metrics", "/health"],
    inprogress_name="invoicepay_http_requests_inprogress",
    inprogress_labels=True,
)

# ---------------------------------------------------------------------------
# Compteurs de sécurité
# ---------------------------------------------------------------------------

LOGIN_COUNTER = Counter(
    "invoicepay_login_total",
    "Tentatives de connexion",
    ["result"],          # success | failure | mfa_pending
)

LOGIN_FAILURE_COUNTER = Counter(
    "invoicepay_login_failures_total",
    "Échecs de connexion par raison",
    ["reason"],          # bad_credentials | unknown_email | bad_totp | mfa_pending
)

MFA_EVENTS = Counter(
    "invoicepay_mfa_events_total",
    "Événements MFA",
    ["event"],           # setup | confirm | disable | validated
)

TOKEN_ISSUES = Counter(
    "invoicepay_token_issues_total",
    "Access tokens émis avec succès",
)

SUSPICIOUS_LOGINS = Counter(
    "invoicepay_suspicious_logins_total",
    "Connexions signalées suspectes (force brute détectée)",
)

REQUEST_LATENCY = Histogram(
    "invoicepay_request_duration_seconds",
    "Durée des requêtes HTTP",
    ["method", "endpoint"],
    buckets=[0.05, 0.1, 0.25, 0.5, 1.0, 2.5, 5.0],
)

# ---------------------------------------------------------------------------
# Router — endpoint de statut des métriques de sécurité (interne)
# ---------------------------------------------------------------------------

metrics_router = APIRouter(prefix="/internal", tags=["ops"])


@metrics_router.get("/security-summary", include_in_schema=False)
def security_summary():
    """
    Résumé lisible des compteurs de sécurité.
    Usage interne — ne pas exposer publiquement en production.
    """
    return {
        "note": "Consultez /metrics pour les données Prometheus complètes.",
        "counters": {
            "login_success": LOGIN_COUNTER.labels(result="success")._value.get(),
            "login_failure": LOGIN_COUNTER.labels(result="failure")._value.get(),
            "login_mfa_pending": LOGIN_COUNTER.labels(result="mfa_pending")._value.get(),
            "mfa_validated": MFA_EVENTS.labels(event="validated")._value.get(),
            "suspicious_logins": SUSPICIOUS_LOGINS._value.get(),
            "tokens_issued": TOKEN_ISSUES._value.get(),
        },
    }
