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
  si besoin. Les sauvegardes et le test de restauration sont prévus à part.
