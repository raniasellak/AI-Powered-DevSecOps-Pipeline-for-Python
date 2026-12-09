# Déploiement du staging (P3)

Le staging d'InvoicePay tourne sur **Render** (offre gratuite) : l'API dans un
conteneur Docker et une base PostgreSQL privée. Tout est décrit dans
`render.yaml` à la racine du dépôt.

## Comment ça marche

```
push sur main (ou feature/p3-devsecops-pipeline)
  → tests + Bandit → Checkov → build Docker → scan ZAP
  → job deploy-staging : appelle le Deploy Hook de Render
  → attend que /health renvoie la version du commit testé
```

- Render ne déploie **jamais tout seul** (`autoDeploy: false`) : seul le job
  `deploy-staging` déclenche un déploiement, et seulement si toutes les étapes
  de sécurité sont passées.
- `JWT_SECRET_KEY` est générée par Render et n'apparaît nulle part dans le dépôt.
- La base n'accepte aucune connexion depuis Internet (`ipAllowList: []`).
- `/health` renvoie `{"status": "ok", "version": "<7 premiers caractères du commit>"}` :
  la CI vérifie ainsi que le staging sert bien le code testé.

## Mise en place (à faire une seule fois)

1. Créer un compte sur <https://render.com> et le relier au compte GitHub qui a
   accès au dépôt.
2. Dans Render : **New → Blueprint**, choisir le dépôt
   `AI-Powered-DevSecOps-Pipeline-for-Python` et la branche à déployer
   (`feature/p3-devsecops-pipeline` pour l'instant, `main` après la fusion).
   Render lit `render.yaml` et crée le service `invoicepay-api-staging` et la
   base `invoicepay-db-staging`.
3. Ouvrir le service `invoicepay-api-staging` → **Settings → Deploy Hook** et
   copier l'URL.
4. Dans GitHub, sur le dépôt : **Settings → Secrets and variables → Actions**
   - onglet *Secrets* : créer `RENDER_DEPLOY_HOOK_URL` avec l'URL du hook ;
   - onglet *Variables* : créer `STAGING_URL` avec l'adresse du service,
     par exemple `https://invoicepay-api-staging.onrender.com`.
5. Pousser un commit : le job **Deploy to Staging** doit finir au vert avec
   le lien du staging dans le résumé du run.

Tant que le secret n'existe pas, le job affiche une note et se termine sans
déployer : la pipeline reste verte.

## Vérifier à la main

```powershell
curl https://invoicepay-api-staging.onrender.com/health
```

## Limites de l'offre gratuite

- Le service s'endort après 15 minutes sans trafic : la première requête peut
  prendre environ une minute (la CI attend jusqu'à 15 minutes).
- La base gratuite expire au bout de 30 jours : la recréer depuis le Blueprint
  si besoin, puis restaurer la dernière sauvegarde (voir ci-dessous).

## Production (Docker Compose) — choix retenu

La production retenue tourne avec **Docker Compose** (`docker-compose.prod.yml`),
sans service payant. Elle reprend les mêmes contrôles que la pipeline.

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

## Production sur Render (option payante, non retenue)

```
push sur main → … → staging déployé et vérifié
  → job deploy-production (environnement GitHub « production »)
  → validation par une personne (si « Required reviewers » est activé)
  → Deploy Hook de la prod → attente de /health avec la bonne version
```

- Décrite dans `render.production.yaml` (offres payantes : service toujours
  actif, sauvegardes quotidiennes de la base par Render).
- Ne part **que de `main`** et **que si le même commit est déjà validé sur le
  staging**.

Mise en place :

1. Dans Render : **New → Blueprint**, même dépôt, branche `main`,
   *Blueprint Path* = `render.production.yaml`.
2. Copier le Deploy Hook du service `invoicepay-api-prod`.
3. Dans GitHub : **Settings → Environments → production** :
   - cocher **Required reviewers** et s'ajouter (validation manuelle) ;
   - secret `RENDER_PROD_DEPLOY_HOOK_URL` = l'URL du hook ;
   - variable `PRODUCTION_URL` = l'adresse du service.

## Contrôles bloquants

Toute alerte arrête la pipeline **avant** le déploiement :

| Étape | Bloque si |
|---|---|
| Tests (pytest) | un test échoue |
| Bandit | une faille de sévérité moyenne ou haute |
| Checkov | un contrôle échoue sur le Dockerfile, docker-compose, les Blueprints Render ou les workflows |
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

La base de staging n'est pas joignable depuis Internet : la sauvegarde se lance
depuis Render (onglet **Shell** du service, ou un *Cron Job* Render qui
exécute ce script), puis le fichier est copié vers un stockage séparé.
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
