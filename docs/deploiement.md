# Déploiement d'InvoicePay sur AWS (P3)

Le staging et la production tournent sur **AWS**, sur une seule petite
instance **EC2** (offre gratuite) : chaque environnement a son API, sa base
PostgreSQL, ses secrets et ses sauvegardes, et **Caddy** les sert en HTTPS.
Toute l'infrastructure est décrite dans un seul fichier,
`deploy/aws/cloudformation.yaml`, scanné par Checkov à chaque push.

## Comment ça marche

```
push sur main (ou feature/p3-devsecops-pipeline)
  → tests + pip-audit + Bandit → Checkov → build Docker → scan ZAP
  → deploy-staging : connexion à AWS par OIDC (sans clé)
      → image construite et poussée dans ECR (tag = commit, scan ECR)
      → SSM Run Command sur l'EC2 : deploy/aws/deploy.sh staging
      → attente que https://staging.…/health renvoie la version du commit
  → deploy-production (main uniquement, validation manuelle possible)
      → même image, deploy/aws/deploy.sh production → vérification HTTPS
```

| Fichier | Rôle |
|---|---|
| `deploy/aws/cloudformation.yaml` | dépôt ECR, EC2, IP fixe, pare-feu, rôles IAM, connexion GitHub OIDC |
| `deploy/aws/bootstrap.sh` | préparation de l'EC2 au premier démarrage (Docker, mises à jour de sécurité, swap) |
| `deploy/aws/docker-compose.aws.yml` | un environnement : `api` + `db` + `backup` |
| `deploy/aws/docker-compose.proxy.yml`, `Caddyfile` | HTTPS (Let's Encrypt) devant les deux environnements |
| `deploy/aws/deploy.sh` | exécuté sur l'EC2 : secrets, sauvegarde, mise à jour, vérification |
| `deploy/aws/ssm_deploy.sh`, `wait_version.sh` | exécutés par la CI : lancent `deploy.sh` via SSM, vérifient l'URL publique |

### Sécurité

- **Aucune clé AWS dans GitHub** : la CI reçoit des identifiants temporaires
  (1 h max) par OIDC, et seulement depuis les environnements GitHub
  `staging` et `production` de ce dépôt.
- **Moindre privilège** : la CI ne peut que pousser dans le dépôt ECR
  `invoicepay-api` et lancer des commandes sur **cette** instance ; l'EC2 ne
  peut que lire ce dépôt ECR.
- **Pas de SSH** : aucun port 22 ouvert. Déploiement par SSM Run Command,
  administration par SSM Session Manager (console AWS).
- Seuls les ports **80 et 443** sont ouverts ; Caddy redirige HTTP vers HTTPS.
  Les API n'écoutent que sur `127.0.0.1`, les bases n'ont aucun port publié.
- Secrets (mot de passe PostgreSQL, clé JWT) **générés sur l'instance** au
  premier déploiement (`/opt/invoicepay/env/*.env`, lisibles par root seul) :
  ils ne passent jamais par Git ni GitHub.
- IMDSv2 obligatoire, disque chiffré, tags d'image immuables, scan ECR à
  chaque push, mises à jour de sécurité du système automatiques.
- Sauvegarde de la base **avant chaque déploiement**, puis toutes les 24 h.

## Mise en place (une seule fois, ~20 minutes)

Rien à copier-coller comme mot de passe ou clé : tout se fait dans la console
AWS et les réglages GitHub.

1. **Compte AWS** : créer un compte sur <https://aws.amazon.com/free>
   (plan gratuit), activer la MFA sur le compte root, puis créer une
   **alerte de budget** à 1 $ (*Billing → Budgets → Create budget → Zero
   spend budget*) pour être prévenu au moindre coût.
2. **Région** : en haut à droite de la console, choisir
   la région du projet AWS (pour InvoicePay : **Europe (Stockholm)
   eu-north-1**, imposée par la « nouvelle expérience » AWS).
3. **Créer l'infrastructure** : *CloudFormation → Create stack → With new
   resources* → *Upload a template file* → `deploy/aws/cloudformation.yaml`.
   - Stack name : `invoicepay`
   - `CreateGitHubOidcProvider` : `true` (mettre `false` seulement si le
     compte a déjà un fournisseur `token.actions.githubusercontent.com`)
   - `VpcId` : choisir le VPC proposé (le VPC par défaut du compte)
   - laisser le reste par défaut, cocher *I acknowledge that AWS
     CloudFormation might create IAM resources with custom names*, créer.
   - Attendre `CREATE_COMPLETE` (~3 min), puis ouvrir l'onglet **Outputs**.
4. **Valeurs pour GitHub** : celles de l'onglet **Outputs** sont déjà
   écrites comme valeurs par défaut dans `.github/workflows/p3-devsecops.yml`
   (ce ne sont pas des secrets). Pour une autre stack, créer des variables
   GitHub du même nom (*Settings → Secrets and variables → Actions →
   Variables*) : `AWS_REGION`, `AWS_ROLE_ARN`, `ECR_REPOSITORY`,
   `EC2_INSTANCE_ID`, `STAGING_URL`, `PRODUCTION_URL`. Elles remplacent les
   valeurs par défaut sans modifier le workflow.
5. (Conseillé, admin du dépôt) **Settings → Environments → production** :
   cocher **Required reviewers** pour valider chaque mise en production.
6. **Pousser sur `main`** : les jobs **Deploy to Staging (AWS)** puis
   **Deploy to Production (AWS)** doivent finir au vert, avec les liens HTTPS
   dans le résumé du run.

### Mettre à jour la stack sans remplacer la machine

`LatestAmiId` suit la dernière Amazon Linux : si une nouvelle image est sortie
depuis la création, une mise à jour de la stack **remplace l'instance EC2**
(nouvel identifiant, bases et sauvegardes locales perdues ; l'adresse IP
fixe est conservée). Pour une mise à jour qui garde la machine, repasser
l'image actuelle :

```powershell
aws cloudformation deploy --profile invoicepay --region eu-north-1 --stack-name invoicepay `
  --template-file deploy/aws/cloudformation.yaml --capabilities CAPABILITY_NAMED_IAM `
  --parameter-overrides VpcId=<vpc> LatestAmiId=<ImageId de l'instance actuelle>
```

Après un remplacement, mettre à jour `EC2_INSTANCE_ID` (Output
`Ec2InstanceId`) dans le workflow ou dans une variable GitHub.

## Réglages de l'application (PayPal sandbox, SMTP…)

Ils ne sont ni dans Git ni dans GitHub : ce sont des paramètres
**SecureString** de AWS Systems Manager, nommés
`/invoicepay/<staging|production>/<NOM>`, avec `<NOM>` le nom de la variable
d'environnement lue par `backend/app/config.py`. `deploy.sh` les relit à
chaque déploiement ; un paramètre absent garde la valeur par défaut.

```powershell
aws ssm put-parameter --profile invoicepay --region eu-north-1 --type SecureString `
  --name /invoicepay/staging/PAYPAL_CLIENT_ID --value "<valeur>"
```

À créer pour PayPal : `PAYPAL_CLIENT_ID`, `PAYPAL_CLIENT_SECRET`,
`PAYPAL_WEBHOOK_ID` (identifiants **sandbox**), et éventuellement
`PAYMENT_RETURN_URL` / `PAYMENT_CANCEL_URL`. `FRONTEND_URL` est posée
automatiquement avec l'adresse HTTPS de l'environnement. Puis relancer le
déploiement (re-run du job).

## Mise à niveau de la base

Le projet n'a pas de migrations : au démarrage, l'API crée les tables qui
manquent, mais ne modifie pas une table existante. Avant chaque déploiement,
`deploy.sh` sauvegarde la base puis lance `python -m app.db_migrate` avec la
nouvelle image : il ajoute les tables, index et colonnes manquants et rend
facultatives les anciennes colonnes obligatoires devenues inutiles, **sans
rien supprimer**. S'il trouve un écart qu'il ne sait pas corriger sans
risque, il s'arrête et l'ancienne version reste en ligne.

Testé sur une base créée par l'ancienne version (avec un compte) : 16
modifications appliquées, le compte existant est conservé, l'inscription
répond 201, un second passage ne change plus rien.

## Vérifier à la main

```powershell
curl https://staging.<ip-avec-tirets>.sslip.io/health
```

Pour regarder l'instance : *EC2 → Instances → invoicepay-api → Connect →
Session Manager → Connect*, puis par exemple :

```bash
sudo docker ps
sudo docker compose -p invoicepay-staging logs --tail 50 api
sudo ls -l /opt/invoicepay/backups/staging
```

## Coûts et limites

- Offre gratuite : l'instance `t3.micro` (1 Go de RAM, 1 Go de swap ajouté),
  20 Go de disque, l'IP publique et ECR (15 images gardées) restent dans
  les crédits / limites gratuites des nouveaux comptes. Vérifier dans
  *Billing* et garder l'alerte de budget.
- Les noms `*.sslip.io` évitent d'acheter un domaine : ils pointent
  automatiquement vers l'IP de l'instance. Pour un vrai domaine, changer
  `/opt/invoicepay/env/proxy.env` sur l'instance.
- Pour **tout supprimer** après la soutenance : *ECR → invoicepay-api →*
  supprimer les images, puis *CloudFormation → invoicepay → Delete*.

## Production locale (Docker Compose)

Pour tester la production sur son propre PC, sans AWS : **Docker Compose**
(`docker-compose.prod.yml`). Elle reprend les mêmes contrôles que la pipeline.

| Service | Rôle | Sécurité |
|---|---|---|
| `api` | l'API InvoicePay | écoute seulement sur `127.0.0.1`, conteneur en lecture seule, utilisateur non-root, aucune capacité Linux, `no-new-privileges` |
| `db` | PostgreSQL 16 | **aucun port publié** : joignable uniquement par l'API et la sauvegarde sur un réseau interne |
| `backup` | sauvegarde au démarrage puis toutes les 24 h (`backup_db.sh`) | garde les 7 dernières dans `./backups` (hors Git), empreinte SHA-256 |

Les secrets sont dans `.env.prod` (ignoré par Git), créé à partir de
`.env.prod.example`.

### Déployer

```powershell
Copy-Item .env.prod.example .env.prod   # une seule fois, puis remplir les secrets
powershell -ExecutionPolicy Bypass -File scripts\deploy_prod.ps1
```

`scripts/deploy_prod.ps1` applique la règle « seul du code validé part en
production » :

1. refuse s'il y a des modifications non commitées ;
2. vérifie sur GitHub que la pipeline est **verte** pour ce commit ;
3. sauvegarde la base avant la mise à jour ;
4. reconstruit et redémarre les conteneurs ;
5. attend que `/health` renvoie la version du commit
   (`http://127.0.0.1:8080/health`).

### Commandes utiles

```powershell
docker compose -f docker-compose.prod.yml --env-file .env.prod ps
docker compose -f docker-compose.prod.yml --env-file .env.prod logs -f api
docker compose -f docker-compose.prod.yml --env-file .env.prod down   # garde les données
```

Restaurer une sauvegarde de prod :

```powershell
docker compose -f docker-compose.prod.yml --env-file .env.prod run --rm --entrypoint sh `
  -e TARGET_DATABASE_URL=postgresql://invoicepay:<mot de passe>@db:5432/invoicepay `
  backup /scripts/restore_db.sh /backups/<fichier>.dump
```

Essai local réalisé : les 3 conteneurs démarrent, `/health` renvoie la
version, la première sauvegarde est créée, la base n'est pas joignable depuis
l'hôte et le système de fichiers de l'API refuse l'écriture.

## Contrôles bloquants

Toute alerte arrête la pipeline **avant** le déploiement :

| Étape | Bloque si |
|---|---|
| Tests (pytest) | un test échoue |
| Bandit | une faille de sévérité moyenne ou haute |
| Checkov | un contrôle échoue sur le Dockerfile, docker-compose, l'infrastructure AWS (CloudFormation) ou les workflows |
| OWASP ZAP | une alerte FAIL ou WARN non justifiée dans `.github/zap-rules.tsv` |

Une exception doit être écrite et justifiée dans le fichier de règles de
l'outil, jamais en désactivant le contrôle dans le workflow.

## Sauvegardes et restauration

Scripts dans `backend/scripts/` :

| Script | Rôle |
|---|---|
| `backup_db.sh` | `pg_dump` au format custom, fichier daté en UTC, empreinte SHA-256 à côté, garde les 7 dernières sauvegardes (`BACKUP_KEEP`) |
| `restore_db.sh` | refuse une sauvegarde dont l'empreinte ne correspond pas, puis `pg_restore` (arrêt à la première erreur) |
| `verify_restore.py` | compare la base restaurée à la source : nombre de lignes et contenu de chaque table, chaîne du journal d'audit, intégrité de chaque facture |
| `seed_demo.py` | données de démonstration utilisées par le test automatique |

### Sauvegarder

```bash
DATABASE_URL=postgresql://... BACKUP_DIR=./backups sh backend/scripts/backup_db.sh
```

Sur AWS, le service `backup` de chaque environnement le lance tout seul
(au démarrage, avant chaque déploiement, puis toutes les 24 h) dans
`/opt/invoicepay/backups/<environnement>` sur l'instance.
Les sauvegardes contiennent des données personnelles : dossier en `chmod 700`,
jamais dans le dépôt Git.

### Restaurer

```bash
TARGET_DATABASE_URL=postgresql://... sh backend/scripts/restore_db.sh backups/invoicepay_<date>.dump
cd backend && python -m scripts.verify_restore <URL source> <URL restaurée>
```

### Test de restauration automatique

Le workflow `.github/workflows/p3-backup-restore.yml` fait un vrai cycle
complet à chaque modification du backend et chaque lundi : base remplie →
sauvegarde → restauration dans une autre base → vérification. Le rapport
apparaît dans le résumé du run.

Essai local (PostgreSQL 16 dans Docker) :

- restauration complète : 6 tables identiques, chaîne d'audit valide,
  3 factures intègres ;
- sauvegarde modifiée d'un seul octet : restauration refusée (empreinte) ;
- montant d'une facture modifié après restauration : détecté (`KO`).
