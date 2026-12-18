# Preuves P3 — Factures & historique, Déploiement

Pratiques Tier 1 : **#2 DAST** (OWASP ZAP), **#10 CD** (déploiement staging puis production).
Risques du registre portés par P3 : R02 (intégrité des montants), R11 (intégrité de
l'historique), R14, R21 (actions GitHub tierces épinglées), R22.

Toutes les sorties ci-dessous ont été produites le 18/12/2026 sur la branche
`feature/p3-devsecops-pipeline` après fusion de `main` et correction des retours de
revue, avec Python 3.12 (même version que la CI). Les chemins locaux ont été retirés.

| Fichier | Ce qu'il prouve | Pratique / risque | Commande |
|---|---|---|---|
| `01-tests-securite-factures.log` | Les 48 tests du module factures passent : facture au montant de la mission (pas plus), lien de paiement expiré, déjà utilisé, falsifié ou signé avec une autre clé refusé, historique sans paiement impossible, journal d'audit infalsifiable (modification ou suppression détectée), PDF modifié détecté, facture et preuve réservées aux parties de la mission (403), lien non consommé par un `GET` (405). | R02, R11, A01 | `pytest tests/test_invoices_security.py tests/test_invoice_utils.py -v` |
| `02-tests-suite-complete.log` | Toute la suite du dépôt passe après la fusion avec `main` (159 tests, tous modules). | #6 | `pytest -q` |
| `03-pip-audit.log` | Aucune dépendance de `requirements.txt` (fichier unique, à la racine) n'a de vulnérabilité connue. | A03 | `pip-audit -r requirements.txt` |
| `04-bandit-factures.log` | Analyse statique du module factures : 0 alerte, toutes sévérités. Le seul signalement (B105 sur `_TOKEN_PURPOSE = "invoice-pay-link"`) est un faux positif, marqué `# nosec B105` avec sa justification : c'est un libellé de signature HMAC, pas un mot de passe. | #1 SAST | `bandit -r backend/app/invoices` |
| `05-verification-restauration.log` | Le script `verify_restore` compare deux bases table par table, recalcule la chaîne d'audit et le hash de chaque facture. Ici exécuté en local sur une copie SQLite ; la vraie sauvegarde `pg_dump` + restauration PostgreSQL tourne dans le workflow `p3-backup-restore.yml`. | Sauvegardes, R11 | `python -m scripts.seed_demo` puis `python -m scripts.verify_restore <source> <copie>` |
| `06-checkov.log` | Checkov (bloquant dans la CI) : 0 échec sur le Dockerfile, le CloudFormation AWS et les workflows GitHub. | A02, A03, R21 | voir le job `checkov` de `p3-devsecops.yml` |
| `07-zap-api-scan.log` | Scan DAST OWASP ZAP de l'API (61 URL importées de la description OpenAPI), lancée depuis l'image construite à la racine du dépôt : 0 FAIL, 0 WARN, 119 règles passées. Une alerte nouvelle, 10106 « HTTP Only Site », est ignorée dans `.github/zap-rules.tsv` : le scan vise l'API en HTTP sur localhost, alors qu'en staging et en production elle n'est servie qu'en HTTPS (Caddy). | #2 DAST | voir le job `zap` de `p3-devsecops.yml` |

## Captures à ajouter (CI GitHub)

À faire par P3 une fois la PR ouverte (captures de l'onglet Actions) :

- `08-ci-p3-devsecops.png` : le workflow `P3 – DevSecOps Pipeline` vert (tests, Checkov, build, ZAP).
- `09-ci-backup-restore.png` : le workflow `P3 – Test sauvegarde et restauration` vert, avec le résumé « Test de restauration ».
- `10-staging-health.png` : `https://<staging>/health` qui renvoie la version du commit déployé (après création de la stack AWS).

## Ce que fait la brique Déploiement

1. **Tests + SAST + SCA** (pytest, Bandit, pip-audit), bloquants.
2. **Checkov** sur le Dockerfile, les fichiers compose, le CloudFormation et les workflows, bloquant.
3. **Build** de l'image depuis la racine du dépôt (`docker build -f backend/Dockerfile .`).
4. **OWASP ZAP** : scan de l'API lancée depuis cette image ; une alerte FAIL ou WARN bloque le déploiement (exceptions justifiées dans `.github/zap-rules.tsv`).
5. **Staging puis production** sur AWS : même image (tag = SHA du commit), vérification que `/health` sert bien ce commit. Voir `docs/deploiement.md`.
6. **Sauvegardes** quotidiennes et test de restauration réel chaque semaine.

## Checklist de revue OWASP

Responsabilité partagée portée par P3 : [`docs/checklist-revue-owasp.md`](../../checklist-revue-owasp.md),
à utiliser par chaque relecteur de PR.
