# InvoicePay

> Plateforme web et mobile de facturation et de paiement entre entreprises et freelances, livrée par une pipeline DevSecOps augmentée par IA (écosystème Python / FastAPI).

Projet 5, modules « Sécurité des applications et des services » et « Sécurité des systèmes de paiement », SIT 3, FST Marrakech, 2026-2027. Équipe 6 : Chaima Charif (P1), Hiba El Hjouji (P2), Ikram Ezziouani (P3), Rania Sellak (P4).

**Projet pédagogique** : le paiement passe uniquement par PayPal **sandbox**. N'utiliser aucune donnée bancaire ou personnelle réelle.

## Sommaire

1. [Présentation](#présentation)
2. [Organisation du dépôt](#organisation-du-dépôt)
3. [Installation](#installation)
4. [Utilisation](#utilisation)
5. [Tests](#tests)
6. [Pipeline DevSecOps](#pipeline-devsecops)
7. [Déploiement](#déploiement)
8. [Sécurité](#sécurité)
9. [Limites connues](#limites-connues)
10. [Documentation](#documentation)

## Présentation

InvoicePay relie l'offre, la mission, la facture, le paiement et la preuve dans un seul flux :

1. L'entreprise publie une offre, les freelances postulent.
2. L'entreprise retient une candidature : une mission est créée, avec un montant figé.
3. Le freelance livre, l'entreprise confirme la livraison.
4. Le freelance génère la facture (PDF et empreinte SHA-256).
5. Un membre finance approuve, puis paie avec PayPal sandbox. À partir de 10 000 MAD, un deuxième membre finance doit aussi approuver.
6. Le webhook signé de PayPal confirme l'encaissement : la mission passe à « payée », un reçu est envoyé et l'historique est mis à jour.

| Acteur | Ce qu'il fait |
|---|---|
| Freelance | Postule, livre, facture, suit ses paiements et son compte de versement |
| Entreprise : propriétaire ou manager | Invite des membres (propriétaire), publie des offres, choisit un freelance, confirme la livraison |
| Entreprise : finance | Approuve et lance les paiements, sans avoir recruté ni confirmé la mission |
| Administrateur | Consulte comptes, transactions, alertes de fraude et journal d'audit ; suspend un compte |

**Technologies** : Python 3.12, FastAPI, SQLAlchemy, PostgreSQL 16 (SQLite en développement), Flutter 3.50 (web et Android), Docker, GitHub Actions, AWS (EC2, ECR, SSM, CloudFormation), Prometheus et Grafana.

## Organisation du dépôt

| Dossier | Contenu |
|---|---|
| `backend/app/` | API : `auth`, `organisations`, `missions`, `invoices`, `payments`, `payouts`, `admin` |
| `frontend/` | Application web Flutter |
| `mobile/` | Application Android Flutter |
| `tests/` | Tests pytest du back-end |
| `.github/workflows/` | Pipeline CI/CD |
| `deploy/aws/` | CloudFormation et scripts de déploiement |
| `devsecops/` | Analyse des rapports par IA, supervision, modèle de menaces |
| `docs/` | Déploiement, contrat d'équipe, checklist de revue, preuves |

## Installation

### Prérequis

- Git et Python 3.12
- Flutter 3.50 et Chrome pour le web ; Android Studio et un émulateur pour le mobile
- Docker, seulement pour PostgreSQL, la version conteneurisée ou la supervision

### 1. API

```bash
git clone https://github.com/raniasellak/AI-Powered-DevSecOps-Pipeline-for-Python.git
cd AI-Powered-DevSecOps-Pipeline-for-Python
python -m venv .venv
```

Activer l'environnement :

```bash
source .venv/bin/activate        # Linux, macOS
.venv\Scripts\Activate.ps1       # Windows (PowerShell)
```

Installer les dépendances et créer la configuration :

```bash
pip install -r requirements-dev.txt
cp .env.example .env
python -c "import secrets; print(secrets.token_urlsafe(48))"
```

Dans `.env` (ignoré par Git, à ne jamais publier) :

- `JWT_SECRET_KEY` : coller la valeur affichée par la dernière commande ;
- `SMTP_USER` : **laisser vide** en développement. Les liens de vérification et de réinitialisation s'affichent alors dans la console de l'API ;
- `PAYPAL_*` : voir [Paiement PayPal sandbox](#paiement-paypal-sandbox).

Lancer l'API **depuis la racine du dépôt** :

```bash
python -m uvicorn backend.app.main:app --reload --port 8000
```

- Vérification : <http://localhost:8000/health>
- Documentation interactive : <http://localhost:8000/docs>

La base SQLite `dev.db` est créée au premier démarrage. L'API ajoute les tables manquantes, mais ne modifie pas une table existante : après une mise à jour du code, supprimer `dev.db` (données de test perdues) si une colonne manque.

### 2. Application web

Dans un deuxième terminal :

```bash
cd frontend
flutter pub get
flutter run -d chrome --web-port 3000
```

Garder le port **3000** (ou 8080) : l'API refuse les autres origines (CORS). Pour viser une autre API, ajouter `--dart-define=API_BASE_URL=https://...`.

### 3. Application mobile

Avec un émulateur Android démarré :

```bash
cd mobile
flutter pub get
flutter run
```

Par défaut, l'application appelle `http://10.0.2.2:8000`, c'est-à-dire l'API du PC vue depuis l'émulateur. Pour utiliser le staging :

```bash
flutter run --dart-define=API_BASE_URL=https://staging.13-62-88-54.sslip.io
```

### Avec Docker

`docker-compose.yml` lance l'API et PostgreSQL. Il lit seulement `JWT_SECRET_KEY` dans `.env` : PayPal et l'envoi d'e-mails n'y sont pas configurés.

```bash
docker compose up --build
```

Supervision (Prometheus sur le port 9090, Grafana sur le port 3000), après avoir défini `GRAFANA_ADMIN_PASSWORD` dans `.env` :

```bash
docker compose --env-file .env -f devsecops/monitoring/docker-compose.monitoring.yml up -d
```

Pour superviser l'API lancée en local, remplacer d'abord la cible `api:8000` par `host.docker.internal:8000` dans `devsecops/monitoring/prometheus.yml` (Docker Desktop), sans commiter ce changement.

Grafana et l'application web utilisent tous les deux le port 3000 : lancer alors le web avec `--web-port 8080`.

### Paiement PayPal sandbox

1. Sur [developer.paypal.com](https://developer.paypal.com/), créer une application **Sandbox** et reporter `PAYPAL_CLIENT_ID` et `PAYPAL_CLIENT_SECRET` dans `.env`. Ne jamais utiliser les clés *Live*.
2. Créer un webhook vers `https://<adresse publique de l'API>/payments/paypal/webhook` avec les événements `CHECKOUT.ORDER.APPROVED`, `PAYMENT.CAPTURE.COMPLETED`, `PAYMENT.CAPTURE.DENIED` et `PAYMENT.CAPTURE.DECLINED`, puis reporter son identifiant dans `PAYPAL_WEBHOOK_ID`.
3. Redémarrer l'API.

PayPal ne peut pas joindre `localhost` : en local, la commande est créée, mais la mission ne passe à « payée » que si l'API a une adresse publique en HTTPS. Sur AWS, ces valeurs se règlent dans SSM (voir [docs/deploiement.md](docs/deploiement.md)).

## Utilisation

Un parcours complet demande quatre comptes, à créer depuis l'écran d'inscription :

| Compte | Rôle à l'inscription | Rôle dans l'organisation |
|---|---|---|
| A | entreprise | propriétaire (crée l'organisation) |
| B | entreprise | finance (invité par A) |
| C | entreprise | finance, seulement à partir de 10 000 MAD |
| D | freelance | aucun |

1. **A** crée son entreprise, invite **B** (et **C**) comme membres finance, puis publie une offre.
2. **D** cherche l'offre et postule avec un montant et un délai.
3. **A** accepte la candidature : la mission est créée.
4. **D** marque la mission « livrée », **A** confirme.
5. **D** génère la facture.
6. **B** approuve le paiement ; **C** donne le deuxième accord si nécessaire.
7. **B** paie avec PayPal et valide avec un compte acheteur sandbox.
8. Après le webhook, **D** retrouve la mission dans son historique et **A** peut laisser un avis.

Pour enregistrer un compte de versement, **D** doit d'abord activer la MFA.

**Administrateur** : ce rôle ne peut pas être choisi à l'inscription. En développement, l'attribuer directement en base, puis se reconnecter :

```sql
UPDATE users SET role = 'admin' WHERE email = 'admin@example.com';
```

## Tests

```bash
python -m pytest -q                          # back-end, depuis la racine
cd mobile && flutter test && flutter analyze # mobile
cd frontend && flutter test                  # web
```

Les tests du back-end utilisent une base SQLite temporaire et un faux PayPal : ni `.env` ni accès à Internet. Ils couvrent notamment l'authentification, l'isolation entre organisations (IDOR), les factures, le paiement, le webhook, la fraude et l'administration. Les tests Flutter se lancent en local, pas dans la CI.

Pour exécuter Gitleaks, Ruff et Bandit avant chaque commit :

```bash
pre-commit install
```

## Pipeline DevSecOps

| Workflow | Contrôles |
|---|---|
| `security-pipeline.yml` | Gitleaks, Ruff, pytest, Bandit, Semgrep, pip-audit |
| `p3-devsecops.yml` | pytest, pip-audit, Bandit, Checkov, build Docker, OWASP ZAP, puis déploiement AWS |
| `mobile-security.yml` | Build des APK et analyse MobSF, si le code Flutter change |
| `devsecops-pipeline.yml` | Synthèse des rapports par un LLM, publiée en commentaire de la pull request |
| `p3-backup-restore.yml` | Sauvegarde, restauration et vérification de la base |
| `tests.yml` | pytest |

**Rôle de l'IA.** Le LLM (Groq, sinon OpenAI, sinon une analyse locale sans réseau) reçoit les résultats des scanners, les classe et rédige une synthèse. Son contrôle passe au rouge si le risque est jugé élevé ou critique, mais il ne modifie pas le code et ne pilote pas le déploiement : celui-ci dépend des contrôles de `p3-devsecops.yml`. Le score de fraude, lui, repose sur des règles explicables, sans modèle d'IA, et ne bloque jamais un paiement.

**Trivy** (image et Dockerfile) est lancé à la main :

```bash
docker build -f backend/Dockerfile -t invoicepay-api .
docker run --rm -v /var/run/docker.sock:/var/run/docker.sock aquasec/trivy:0.58.1 image --severity HIGH,CRITICAL invoicepay-api
```

## Déploiement

Chaque push sur `main` déploie l'API sur AWS, sur le staging puis en production, si tous les contrôles de `p3-devsecops.yml` sont verts. GitHub s'authentifie par OIDC : aucune clé AWS n'est stockée dans le dépôt.

- Staging : <https://staging.13-62-88-54.sslip.io/health>
- Production : <https://api.13-62-88-54.sslip.io/health>

Seule l'API est en ligne ; les applications web et mobile se lancent en local. Installation, réglages, sauvegardes et retour arrière : [docs/deploiement.md](docs/deploiement.md).

## Sécurité

| Risque | Protection |
|---|---|
| Compromission de compte | Argon2, MFA TOTP, message de connexion identique dans tous les cas |
| Vol de session | JWT de 15 minutes, jeton de renouvellement à usage unique et révocable |
| Accès aux données d'une autre entreprise | Isolation par organisation, tests IDOR |
| Montant ou bénéficiaire modifié | Montant figé et lu côté serveur, compte de versement protégé par MFA et délai de 48 h |
| Fraude interne | Séparation recruteur / finance, double validation, score de fraude |
| Rejeu et double paiement | Webhook signé et daté, identifiant d'événement unique, clé d'idempotence, verrou en base |
| Falsification de l'historique | Journal d'audit chaîné, empreinte des factures |
| Fuite de secrets | `.env` hors Git, Gitleaks, paramètres SSM chiffrés sur AWS |

Aucune donnée de carte ne passe par l'API : la saisie se fait chez PayPal.

## Limites connues

- Pas de limitation de débit sur la connexion ni sur les codes MFA ; MFA facultative.
- Connexion possible sans avoir vérifié son e-mail.
- `/metrics` accessible sans authentification.
- Taux MAD vers EUR fixe, pour la démonstration.
- Ancrage blockchain **simulé** : l'empreinte est réelle, mais reste dans la même base.
- Trivy et les tests Flutter ne sont pas dans la CI.
- Non réalisés : paiement groupé, jalons, offres privées, attestation PDF avec QR code, export comptable.

## Documentation

- [Déploiement AWS et production locale](docs/deploiement.md)
- [Contrat entre les modules](docs/contrat.md) et [contrat OpenAPI](openapi.json)
- [Checklist de revue OWASP](docs/checklist-revue-owasp.md)
- [Modèle de menaces](devsecops/threat-model/README.md)
- [Preuves d'implémentation](docs/evidence/README.md)
