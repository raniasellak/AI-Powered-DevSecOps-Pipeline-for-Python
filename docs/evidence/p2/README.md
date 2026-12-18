# Preuves P2 — Missions & Automatisation CI

Pratiques Tier 1 : **#1 SAST**, **#4 secrets et dépendances (SCA)**, **#6 CI**, **#8 Shift Left**.

| Fichier | Ce qu'il prouve | Pratique / risque | Source |
|---|---|---|---|
| `01-tests-securite-missions.log` | Les 31 tests de sécurité du module missions passent : IDOR entre organisations (404, même réponse qu'un identifiant inexistant), un recruteur ne peut pas approuver un paiement, montant de mission figé, champs injectés refusés, avis seulement après paiement. | R09 (IDOR), #6 | `pytest`, branche `feature/missions-flutter`, 18/12/2026 |
| `02-tests-suite-complete.log` | Toute la suite backend passe (111 tests). | #6 | `pytest`, même branche |
| `03-bandit.log` | Analyse statique du backend : 0 alerte, toutes sévérités. | #1 SAST | `bandit -r backend` |
| `04-pip-audit.log` | Aucune dépendance avec une CVE connue. | #4 SCA | `pip-audit -r requirements-dev.txt` |
| `05-ci-security-pipeline.jpg` | Le pipeline `security-pipeline.yml` passe sur la PR #13 : Gitleaks (bloquant) puis Ruff, Pytest, Bandit, Semgrep (bloquant), pip-audit. | #1, #4, #6, R21 | GitHub Actions, PR #13 |
| `06-ci-apk-mobsf.jpg` | Le build APK Android et l'analyse statique MobSF tournent dans la CI. | #6, #8 | GitHub Actions, PR #13 |

## Ce que fait le pipeline (`.github/workflows/security-pipeline.yml`)

1. **Gitleaks** — scan des secrets sur tout l'historique git. Bloquant.
2. **Ruff** — qualité du code Python.
3. **Pytest** — tests unitaires et tests de sécurité (IDOR, rôles, montants).
4. **Bandit** et **Semgrep** (`p/python`, `p/owasp-top-ten`) — SAST. Bloquants.
5. **pip-audit** — dépendances vulnérables.
6. **Rapports** — publiés en artefact `invoicepay-security-reports` à chaque exécution.

Toutes les actions GitHub tierces sont épinglées par SHA de commit (R21).

## Shift Left (#8)

`.pre-commit-config.yaml` lance Gitleaks, Ruff et Bandit avant chaque commit, sur le poste du développeur, avant même la CI. Installation : `pip install pre-commit && pre-commit install`.
