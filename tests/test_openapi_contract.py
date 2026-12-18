"""
Test CI : verifie que openapi.json est synchronise avec le code.

Si une route change sans que openapi.json soit regenere, ce test echoue.
Pour mettre a jour le contrat : python scripts/export_openapi.py
"""

import json
from pathlib import Path

ROOT = Path(__file__).parent.parent


def test_openapi_contract_up_to_date(monkeypatch):
    """Le fichier openapi.json versionne doit correspondre au schema genere."""
    import os

    monkeypatch.setenv("JWT_SECRET_KEY", "test-contract-key")
    monkeypatch.setenv("DATABASE_URL", "sqlite:///./test_contract.db")

    from backend.app.main import app

    generated = app.openapi()
    versioned_path = ROOT / "openapi.json"

    assert versioned_path.exists(), (
        "openapi.json introuvable. Lancez : python scripts/export_openapi.py"
    )

    versioned = json.loads(versioned_path.read_text(encoding="utf-8"))

    # Comparer les routes et methodes uniquement (pas les descriptions qui changent souvent)
    gen_routes = {
        (path, method)
        for path, methods in generated.get("paths", {}).items()
        for method in methods
    }
    ver_routes = {
        (path, method)
        for path, methods in versioned.get("paths", {}).items()
        for method in methods
    }

    added = gen_routes - ver_routes
    removed = ver_routes - gen_routes

    messages = []
    if added:
        messages.append(
            "Routes presentes dans le code mais absentes de openapi.json :\n"
            + "\n".join(f"  {m.upper()} {p}" for p, m in sorted(added))
        )
    if removed:
        messages.append(
            "Routes dans openapi.json mais absentes du code :\n"
            + "\n".join(f"  {m.upper()} {p}" for p, m in sorted(removed))
        )

    if messages:
        raise AssertionError(
            "openapi.json desynchronise. Lancez : python scripts/export_openapi.py\n\n"
            + "\n\n".join(messages)
        )
