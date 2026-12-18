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
| `07-demo-pr-checks-rouges.jpg` | Démonstration de blocage : 4 failles volontaires poussées sur la PR #23 (brouillon, jamais fusionnée) → 5 contrôles en échec, fusion bloquée. | #6, #8 | GitHub, PR #23, commit `51bcc47`, 18/12/2026 |
| `08-demo-gitleaks-bloque.jpg` | Gitleaks détecte la clé de webhook écrite en dur (`generic-api-key`, `webhooks.py:7`). Adresse e-mail de l'auteur masquée. | #4 secrets, R08 | Run #33, job Gitleaks |
| `09-demo-ci-rouge-etapes.jpg` | Pytest, Bandit, Semgrep et pip-audit en échec, Ruff vert (témoin) ; durée de chaque étape. | #1, #3, #4, R09, R13 | Run #33, job Code Quality and Security |
| `10-demo-detections.log` | Extraits des journaux : 3 tests IDOR en échec, B608 / B105, 1 finding Semgrep bloquant, 10 CVE dans Jinja2 3.1.2. | #1, #3, #4 | Run #33 |
| `11-demo-ci-verte-apres-correction.jpg` | Après correction (commit du secret retiré de l'historique, requête paramétrée, contrôle d'appartenance rétabli, dépendance retirée) : 6 contrôles sur 6 au vert. | #6, action corrective | PR #23, commit `e65b9ac` |
| `12-fiches-de-preuve.md` | Fiches de preuve par pratique (pratique → outil → intégration → détection → résultat → correction → durée) et analyse de l'impact sur la durée de la pipeline. | #1, #3, #4, #6, #8 | — |
| `13-mobsf-avant-64-deux-alertes-high.jpg` | Premier scan MobSF de l'APK (mode rapport) : 64/100, 2 alertes high (APK signé avec le certificat de debug, Android 7.0 accepté). | #1, #6, R18 | Mobile Security #7, `main` `b3bfe0a` |
| `14-mobsf-apres-81-zero-alerte-high.jpg` | Après correction (clé de signature jetable, minSdk 29) et passage en mode bloquant : 81/100, 0 alerte high. | #1, #6, R18 | Mobile Security #12, `main` `4436b5a` (PR #20) |
| `15-fiche-mobsf-r18.md` | Fiche de preuve MobSF (pratique → outil → intégration → détection → résultat → correction → durée) et limites. | #1, #6, R18 | — |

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
