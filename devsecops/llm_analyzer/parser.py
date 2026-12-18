"""
Parseurs de rapports des outils de sécurité.
Chaque parseur lit un fichier de sortie brut et retourne une liste normalisée
de findings : {tool, severity, title, detail, file, line}.
"""

from __future__ import annotations

import json
import re
from pathlib import Path
from typing import Any


Findings = list[dict[str, Any]]


def _read_json(path: str | Path) -> Any:
    """Lit un fichier JSON en gérant UTF-8 avec ou sans BOM."""
    text = Path(path).read_bytes()
    decoded = text.decode("utf-8-sig")  # accepte utf-8 et utf-8-bom
    return json.loads(decoded)


def parse_bandit(path: str | Path) -> Findings:
    data = _read_json(path)
    results = []
    for issue in data.get("results", []):
        sev = issue.get("issue_severity", "LOW")
        if sev not in ("HIGH", "MEDIUM"):
            continue
        results.append({
            "tool": "bandit",
            "severity": sev,
            "title": issue.get("test_name", "unknown"),
            "detail": issue.get("issue_text", ""),
            "file": issue.get("filename", ""),
            "line": issue.get("line_number", 0),
            "cwe": issue.get("issue_cwe", {}).get("id", ""),
        })
    return results


def parse_semgrep(path: str | Path) -> Findings:
    data = _read_json(path)
    results = []
    for r in data.get("results", []):
        sev = r.get("extra", {}).get("severity", "INFO").upper()
        if sev not in ("ERROR", "WARNING"):
            continue
        results.append({
            "tool": "semgrep",
            "severity": "HIGH" if sev == "ERROR" else "MEDIUM",
            "title": r.get("check_id", "unknown"),
            "detail": r.get("extra", {}).get("message", ""),
            "file": r.get("path", ""),
            "line": r.get("start", {}).get("line", 0),
            "cwe": "",
        })
    return results


def parse_pip_audit(path: str | Path) -> Findings:
    data = _read_json(path)
    results = []
    # pip-audit JSON peut être une liste ou un dict {"dependencies": [...]}
    if isinstance(data, dict):
        packages = data.get("dependencies", [])
    elif isinstance(data, list):
        packages = data
    else:
        return results

    for pkg in packages:
        if not isinstance(pkg, dict):
            continue
        for vuln in pkg.get("vulns", []):
            if not isinstance(vuln, dict):
                continue
            results.append({
                "tool": "pip-audit",
                "severity": "HIGH",
                "title": vuln.get("id", "CVE-unknown"),
                "detail": vuln.get("description", ""),
                "file": f"{pkg.get('name', '?')}=={pkg.get('version', '?')}",
                "line": 0,
                "cwe": "",
            })
    return results


def parse_gitleaks(path: str | Path) -> Findings:
    text = Path(path).read_bytes().decode("utf-8-sig").strip()
    if not text or text == "null":
        return []
    data = json.loads(text)
    results = []
    for leak in data:
        results.append({
            "tool": "gitleaks",
            "severity": "HIGH",
            "title": f"Secret détecté : {leak.get('RuleID', 'unknown')}",
            "detail": leak.get("Description", ""),
            "file": leak.get("File", ""),
            "line": leak.get("StartLine", 0),
            "cwe": "CWE-798",
        })
    return results


def parse_zap(path: str | Path) -> Findings:
    data = _read_json(path)
    results = []
    risk_map = {"3": "HIGH", "2": "MEDIUM"}
    for site in data.get("site", []):
        for alert in site.get("alerts", []):
            risk = str(alert.get("riskcode", "0"))
            if risk not in risk_map:
                continue
            results.append({
                "tool": "owasp-zap",
                "severity": risk_map[risk],
                "title": alert.get("alert", "unknown"),
                "detail": alert.get("desc", ""),
                "file": alert.get("uri", ""),
                "line": 0,
                "cwe": alert.get("cweid", ""),
            })
    return results


def load_all_reports(reports_dir: str | Path) -> Findings:
    """
    Parcourt un dossier de rapports et agrège tous les findings.
    Convention de nommage : bandit.json, semgrep.json, pip-audit.json,
                             gitleaks.json, zap.json
    """
    d = Path(reports_dir)
    all_findings: Findings = []

    parsers = {
        "bandit.json": parse_bandit,
        "semgrep.json": parse_semgrep,
        "pip-audit.json": parse_pip_audit,
        "gitleaks.json": parse_gitleaks,
        "zap.json": parse_zap,
    }

    for filename, parser_fn in parsers.items():
        fp = d / filename
        if fp.exists():
            try:
                all_findings.extend(parser_fn(fp))
            except Exception as exc:
                all_findings.append({
                    "tool": filename.replace(".json", ""),
                    "severity": "ERROR",
                    "title": f"Erreur de parsing : {exc}",
                    "detail": str(exc),
                    "file": str(fp),
                    "line": 0,
                    "cwe": "",
                })

    return all_findings
