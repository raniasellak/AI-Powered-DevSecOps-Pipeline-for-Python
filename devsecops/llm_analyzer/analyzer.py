"""
Brique DevSecOps P1 — Script LLM d'analyse des rapports de sécurité.

Fonctionnement :
  1. Charge tous les rapports JSON produits par les outils (Bandit, Semgrep,
     pip-audit, Gitleaks, ZAP) via parser.py.
  2. Construit un prompt structuré avec les findings.
  3. Envoie au LLM : Groq (llama-3.x, API compatible OpenAI) si GROQ_API_KEY
     est presente, sinon OpenAI (gpt-4o-mini), sinon mode local sans cle.
  4. Retourne un rapport priorisé JSON + résumé texte.
  5. En mode CI : écrit le rapport dans reports/llm_analysis.json et
     sort avec code 1 si des findings CRITIQUES/HIGH non traités existent.

Usage CLI :
  python -m devsecops.llm_analyzer.analyzer --reports-dir reports/ --output reports/llm_analysis.json

Usage dans la pipeline GitHub Actions :
  - step: Analyse LLM
    run: python -m devsecops.llm_analyzer.analyzer --reports-dir reports/
"""

from __future__ import annotations

import argparse
import json
import os
import sys
from datetime import datetime, timezone
from pathlib import Path
from typing import Any

from .parser import Findings, load_all_reports


# ---------------------------------------------------------------------------
# Prompt engineering
# ---------------------------------------------------------------------------

SYSTEM_PROMPT = """Tu es un expert en sécurité applicative DevSecOps.
Tu analyses les résultats de scans de sécurité d'une application FastAPI (InvoicePay).
Ton rôle : prioriser les vulnérabilités, expliquer leur impact concret, et proposer
des corrections précises et actionnables.

Réponds UNIQUEMENT en JSON valide avec la structure suivante :
{
  "global_risk": "CRITICAL|HIGH|MEDIUM|LOW",
  "summary": "résumé en 2-3 phrases",
  "block_deployment": true|false,
  "findings": [
    {
      "rank": 1,
      "tool": "...",
      "severity": "HIGH|MEDIUM",
      "title": "...",
      "impact": "impact concret sur InvoicePay",
      "owasp": "A01:2025 - ...",
      "fix": "correction précise à appliquer",
      "file": "...",
      "line": 0
    }
  ],
  "pr_comment": "commentaire markdown à poster sur la Pull Request"
}

Règle de blocage : block_deployment = true si global_risk est CRITICAL ou HIGH."""


def _build_user_prompt(findings: Findings) -> str:
    if not findings:
        return "Aucun finding détecté. Confirme que les scans ont bien été exécutés."

    lines = [f"Findings agrégés ({len(findings)} au total) :\n"]
    for i, f in enumerate(findings, 1):
        lines.append(
            f"{i}. [{f['severity']}] {f['tool']} — {f['title']}\n"
            f"   Fichier: {f['file']}:{f['line']}\n"
            f"   Détail: {f['detail'][:300]}\n"
            f"   CWE: {f.get('cwe', 'N/A')}\n"
        )
    return "\n".join(lines)


# ---------------------------------------------------------------------------
# Appel LLM
# ---------------------------------------------------------------------------

def _call_openai(findings: Findings, model: str, api_key: str, base_url: str | None = None) -> dict[str, Any]:
    """Appelle l'API LLM : OpenAI, ou Groq via son endpoint compatible OpenAI."""
    try:
        from openai import OpenAI
    except ImportError:
        raise RuntimeError("openai non installé : pip install openai")

    client = OpenAI(api_key=api_key, base_url=base_url)
    response = client.chat.completions.create(
        model=model,
        messages=[
            {"role": "system", "content": SYSTEM_PROMPT},
            {"role": "user", "content": _build_user_prompt(findings)},
        ],
        response_format={"type": "json_object"},
        temperature=0.1,
    )
    raw = response.choices[0].message.content
    return json.loads(raw)


def _call_local_fallback(findings: Findings) -> dict[str, Any]:
    """
    Mode degrade sans cle API (GROQ_API_KEY / OPENAI_API_KEY absentes) :
    genere un rapport local determine a partir des findings.
    """
    if not findings:
        return {
            "global_risk": "LOW",
            "summary": "Aucun finding détecté par les outils de sécurité.",
            "block_deployment": False,
            "findings": [],
            "pr_comment": "[OK] Aucun finding de securite detecte.",
        }

    high = [f for f in findings if f["severity"] == "HIGH"]
    medium = [f for f in findings if f["severity"] == "MEDIUM"]

    global_risk = "HIGH" if high else ("MEDIUM" if medium else "LOW")
    block = global_risk == "HIGH"

    ranked = []
    for i, f in enumerate(sorted(findings, key=lambda x: 0 if x["severity"] == "HIGH" else 1), 1):
        ranked.append({
            "rank": i,
            "tool": f["tool"],
            "severity": f["severity"],
            "title": f["title"],
            "impact": f["detail"][:200],
            "owasp": "À déterminer",
            "fix": "Voir la documentation de l'outil pour les corrections.",
            "file": f["file"],
            "line": f["line"],
        })

    summary = (
        f"{len(findings)} finding(s) détecté(s) : "
        f"{len(high)} HIGH, {len(medium)} MEDIUM. "
        f"Déploiement {'bloqué' if block else 'autorisé'}."
    )

    pr_lines = [f"## Rapport de securite LLM (mode local)\n", f"**Risque global : {global_risk}**\n"]
    if block:
        pr_lines.append("**[X] Deploiement bloque** - des vulnerabilites HIGH ont ete detectees.\n")
    for f in ranked[:5]:
        pr_lines.append(f"- [{f['severity']}] **{f['tool']}** — {f['title']} (`{f['file']}:{f['line']}`)")

    return {
        "global_risk": global_risk,
        "summary": summary,
        "block_deployment": block,
        "findings": ranked,
        "pr_comment": "\n".join(pr_lines),
    }


# ---------------------------------------------------------------------------
# Fonction principale
# ---------------------------------------------------------------------------

def analyze(
    reports_dir: str | Path,
    output_path: str | Path | None = None,
    model: str | None = None,
    api_key: str | None = None,
) -> dict[str, Any]:
    """
    Charge les rapports, appelle le LLM (Groq puis OpenAI, sinon fallback
    local), ecrit le resultat. Retourne le dict resultat.
    """
    findings = load_all_reports(reports_dir)

    groq_key = os.environ.get("GROQ_API_KEY", "")
    openai_key = api_key or os.environ.get("OPENAI_API_KEY", "")
    # Modele : --model, sinon LLM_MODEL (variable du depot), sinon le defaut
    # du fournisseur. Permet de changer de modele sans toucher au code.
    model = model or os.environ.get("LLM_MODEL") or None
    resolved_model = "local-fallback"
    provider = "local-fallback"
    result: dict[str, Any] | None = None
    llm_error: str | None = None

    if groq_key:
        # Groq : API compatible OpenAI, endpoint et modele llama-3.x dedies.
        provider = "groq"
        base_url = os.environ.get("LLM_BASE_URL", "https://api.groq.com/openai/v1")
        resolved_model = model or "llama-3.1-8b-instant"
        api_key_used = groq_key
    elif openai_key:
        provider = "openai"
        base_url = os.environ.get("LLM_BASE_URL") or None
        resolved_model = model or "gpt-4o-mini"
        api_key_used = openai_key

    if provider != "local-fallback":
        print(f"[LLM Analyzer] {provider} - modele {resolved_model}.", file=sys.stderr)
        try:
            result = _call_openai(
                findings, model=resolved_model, api_key=api_key_used, base_url=base_url
            )
        except Exception as exc:  # noqa: BLE001 - le LLM conseille, il ne bloque jamais
            # Modele retire, cle invalide, quota, reseau, reponse non JSON...
            # La pipeline continue avec l'analyse locale ; le seuil de
            # deploiement reste applique sur les findings des scanners.
            llm_error = f"{type(exc).__name__}: {str(exc)[:300]}"
            print(
                f"::warning title=LLM Analyzer::{provider} indisponible ({llm_error}) - "
                "analyse locale utilisee.",
                file=sys.stderr,
            )
    else:
        print("[LLM Analyzer] Aucune cle GROQ_API_KEY / OPENAI_API_KEY - mode analyse locale.", file=sys.stderr)

    if result is None:
        result = _call_local_fallback(findings)
        provider, resolved_model = "local-fallback", "local-fallback"

    # Métadonnées
    result["meta"] = {
        "analyzed_at": datetime.now(timezone.utc).isoformat(),
        "reports_dir": str(reports_dir),
        "total_findings": len(findings),
        "model": resolved_model if provider != "local-fallback" else "local-fallback",
        "provider": provider,
    }
    if llm_error:
        result["meta"]["llm_error"] = llm_error

    if output_path:
        Path(output_path).parent.mkdir(parents=True, exist_ok=True)
        Path(output_path).write_text(json.dumps(result, indent=2, ensure_ascii=False), encoding="utf-8")
        print(f"[LLM Analyzer] Rapport écrit : {output_path}")

    return result


# ---------------------------------------------------------------------------
# Entrée CLI (utilisée dans la pipeline GitHub Actions)
# ---------------------------------------------------------------------------

def _ascii(text: str) -> str:
    """Console Windows (cp1252) : neutralise les caracteres non encodables."""
    return text.encode("ascii", "replace").decode("ascii")


def main() -> None:
    parser = argparse.ArgumentParser(description="Analyse LLM des rapports de sécurité InvoicePay")
    parser.add_argument("--reports-dir", required=True, help="Dossier contenant les rapports JSON")
    parser.add_argument("--output", default="reports/llm_analysis.json", help="Fichier de sortie JSON")
    parser.add_argument("--model", default=None, help="Modele LLM (defaut : llama-3.1-8b-instant pour Groq, gpt-4o-mini pour OpenAI)")
    parser.add_argument("--fail-on-high", action="store_true", help="Exit 1 si global_risk HIGH ou CRITICAL")
    args = parser.parse_args()

    result = analyze(
        reports_dir=args.reports_dir,
        output_path=args.output,
        model=args.model,
    )

    # Affiche le résumé et le commentaire PR
    print("\n" + "=" * 60)
    print(f"RISQUE GLOBAL    : {result['global_risk']}")
    print(f"RESUME           : {_ascii(result['summary'])}")
    print(f"BLOQUER DÉPLOIT. : {result['block_deployment']}")
    print("=" * 60)
    print("\n--- Commentaire PR ---")
    print(_ascii(result.get("pr_comment", "")))

    if args.fail_on_high and result.get("block_deployment"):
        print("\n[LLM Analyzer] [X] Deploiement bloque par le LLM.", file=sys.stderr)
        sys.exit(1)

    print("\n[LLM Analyzer] [OK] Analyse terminee.")


if __name__ == "__main__":
    main()
