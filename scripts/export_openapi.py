"""
Regenere openapi.json a la racine du projet depuis l application FastAPI.

Usage :
    python scripts/export_openapi.py

La CI l execute et compare le resultat au fichier versionne.
Si les deux different, le contrat est desynchronise et la CI echoue.
"""

import json
import sys
from pathlib import Path

# Racine du projet
ROOT = Path(__file__).parent.parent

# Ajouter la racine au path pour importer backend/
sys.path.insert(0, str(ROOT))

import os
os.environ.setdefault("JWT_SECRET_KEY", "export-script-key-not-for-production")
os.environ.setdefault("DATABASE_URL", "sqlite:///./export_tmp.db")

from backend.app.main import app  # noqa: E402


def export(output: Path = ROOT / "openapi.json") -> None:
    schema = app.openapi()
    output.write_text(
        json.dumps(schema, indent=2, ensure_ascii=False) + "\n",
        encoding="utf-8",
    )
    print(f"[export_openapi] Contrat ecrit : {output} ({len(schema['paths'])} routes)")


if __name__ == "__main__":
    export()
