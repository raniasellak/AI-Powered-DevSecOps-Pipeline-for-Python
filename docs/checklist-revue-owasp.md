# Checklist de revue OWASP — InvoicePay

Responsable : P3. Utilisée par **tous** les relecteurs, à chaque pull request
(revues croisées P1 → P2 → P3 → P4 → P1).

Référence : [OWASP Top 10:2025](https://owasp.org/Top10/2025/), complétée par les
points propres à une API FastAPI + application Flutter.

## Comment l'utiliser

1. Copier la section « À coller dans la PR » ci-dessous dans le commentaire de revue.
2. Cocher chaque point vérifié, écrire `N/A` si la PR ne touche pas le sujet.
3. Un point non respecté = commentaire bloquant, avec le fichier et la ligne.
4. Le relecteur ne valide la PR que si **la pipeline est verte** (Gitleaks, Ruff,
   Pytest, Bandit, Semgrep, pip-audit, Checkov, ZAP) **et** si la checklist est complète.

Les outils automatiques ne voient pas tout : le contrôle d'accès (A01) et la logique
métier (A06) se vérifient surtout à la main, en lisant chaque route ajoutée ou modifiée.

---

## A01 — Contrôle d'accès défaillant

- [ ] Chaque route ajoutée ou modifiée exige un utilisateur connecté (`Depends(get_current_user)`), sauf si elle est publique par conception (ex. `POST /v1/pay/{token}`, protégée par un token signé) et que la PR le dit.
- [ ] La route vérifie que l'utilisateur a le droit sur **cette** ressource (propriétaire, membre de l'organisation, rôle), pas seulement qu'il est connecté (IDOR).
- [ ] Un test prouve qu'un autre utilisateur reçoit 403 ou 404 (ex. `test_proof_is_restricted_to_mission_parties`, tests IDOR de P2).
- [ ] Pas de route en double qui contourne les règles d'un autre module (une ressource = un module propriétaire).
- [ ] Une action qui change un état (paiement, consommation d'un lien, suppression) n'est jamais en `GET`.
- [ ] Séparation des rôles respectée (ex. celui qui confirme une mission n'approuve pas son paiement).

## A02 — Mauvaise configuration de sécurité

- [ ] Aucune valeur par défaut dangereuse ajoutée (mode debug, CORS `*`, compte admin par défaut).
- [ ] En-têtes de sécurité conservés (`X-Content-Type-Options`, `Cross-Origin-Resource-Policy`).
- [ ] Dockerfile : image non-root, pas de secret, `.dockerignore` à jour (Checkov passe).
- [ ] La base de données n'est jamais exposée publiquement (pas de `ports:` sur le service `db` en staging/prod).
- [ ] Infrastructure (CloudFormation, compose) : Checkov passe, toute exception est justifiée dans le fichier.

## A03 — Chaîne d'approvisionnement logicielle

- [ ] Nouvelle dépendance ajoutée dans **le seul** `requirements.txt` (racine), avec une version figée (`==`).
- [ ] pip-audit ne signale aucune vulnérabilité.
- [ ] Actions GitHub tierces épinglées par SHA de commit, avec la version en commentaire (R21).
- [ ] Workflow avec `permissions:` minimales (`contents: read` par défaut).
- [ ] Image de base Docker avec une version précise (jamais `latest`).

## A04 — Défaillances cryptographiques

- [ ] Mots de passe hachés avec Argon2 (jamais en clair, jamais de MD5/SHA-1 seul).
- [ ] Jetons et liens stockés hachés en base (ex. lien de paiement : seul le SHA-256 est stocké).
- [ ] Signatures vérifiées avec `hmac.compare_digest` (temps constant).
- [ ] Aléa de sécurité avec `secrets`, jamais `random`.
- [ ] Aucun secret dans le code, les logs, les tests ou les preuves ; tout passe par les variables d'environnement (Gitleaks passe).

## A05 — Injection

- [ ] Requêtes SQL via l'ORM SQLAlchemy ou `text()` avec paramètres liés, jamais de f-string dans une requête.
- [ ] Entrées validées par des schémas Pydantic (types, longueurs, valeurs positives) ; champs non prévus refusés.
- [ ] Pas d'`eval`, `exec`, `pickle`, `subprocess(shell=True)` sur des données utilisateur (Bandit, Semgrep).

## A06 — Conception non sécurisée

- [ ] Les règles métier sont vérifiées côté serveur : montant de facture = montant de la mission (R02), historique alimenté seulement par les paiements confirmés (R11), avis seulement après paiement.
- [ ] Les transitions d'état suivent le cycle prévu (`pending → delivered → confirmed → invoiced → paid`) ; aucune route ne saute une étape.
- [ ] Opérations sensibles idempotentes (webhook rejoué, double clic = un seul effet).
- [ ] Liens et jetons à durée limitée et à usage unique quand c'est le cas d'usage.

## A07 — Défaillances d'authentification

- [ ] JWT court + refresh avec rotation ; un refresh réutilisé révoque la famille.
- [ ] Limitation des tentatives de connexion conservée (force brute).
- [ ] MFA non contournable sur les routes qui l'exigent.
- [ ] Mobile : token dans `flutter_secure_storage` ; web : cookie `HttpOnly`.

## A08 — Intégrité des logiciels et des données

- [ ] Données sensibles protégées contre la modification silencieuse : hash SHA-256 du PDF de facture ancré, journal d'audit en ajout seul et chaîné.
- [ ] Webhook de paiement : signature vérifiée avant tout traitement.
- [ ] Le déploiement utilise l'image construite depuis le commit qui a passé la pipeline (tag = SHA), jamais une image reconstruite à la main.

## A09 — Journalisation et alertes

- [ ] Les actions sensibles (facture, lien de paiement, paiement, changement de rôle, connexion) écrivent une ligne d'audit.
- [ ] Aucune donnée sensible dans les logs (mot de passe, token, numéro de carte, secret).
- [ ] Les nouveaux événements à surveiller ont une métrique ou une alerte (Prometheus / Grafana, P4).

## A10 — Mauvaise gestion des conditions exceptionnelles

- [ ] Les erreurs renvoient un message générique au client, sans trace ni détail interne.
- [ ] En cas d'erreur, l'application refuse (fail closed) : un token mal formé, une signature fausse ou une ressource absente donnent 400/403/404, jamais un accès.
- [ ] Les `except` sont précis (pas de `except Exception: pass`) ; une transaction échouée est annulée (`rollback`).
- [ ] Cas limites testés : ressource inexistante, valeurs vides ou énormes, double appel.

## Tests et preuves

- [ ] Chaque correction de sécurité a son test, placé dans `tests/` (un seul dossier de tests).
- [ ] La PR indique si du code a été généré ou assisté par IA (règle 6 du §9.2 du rapport).
- [ ] Les preuves utiles (logs, captures) sont ajoutées dans `docs/evidence/pN/`, sans secret ni chemin local.

---

## À coller dans la PR

```markdown
### Revue OWASP (docs/checklist-revue-owasp.md)
Relecteur : @… — Pipeline verte : oui / non

- [ ] A01 Contrôle d'accès : authentification, droit sur la ressource, test 403/404, pas de GET qui modifie
- [ ] A02 Configuration : pas de debug/CORS *, en-têtes, Dockerfile non-root, base non exposée
- [ ] A03 Dépendances : requirements.txt unique et figé, pip-audit OK, actions épinglées par SHA, permissions minimales
- [ ] A04 Crypto : Argon2, jetons hachés, compare_digest, secrets, aucun secret commité
- [ ] A05 Injection : ORM / paramètres liés, Pydantic strict
- [ ] A06 Conception : règles métier côté serveur, cycle d'états, idempotence
- [ ] A07 Authentification : JWT court + rotation, anti force brute, MFA
- [ ] A08 Intégrité : hash/chaîne d'audit, webhook signé, image = commit testé
- [ ] A09 Journalisation : audit des actions sensibles, rien de sensible dans les logs
- [ ] A10 Erreurs : messages génériques, fail closed, except précis
- [ ] Tests dans tests/, mention IA, preuves dans docs/evidence/

Remarques bloquantes :
-
```

## Points relevés lors de la revue de la branche P3 (18/12/2026)

Exemple d'utilisation de la checklist sur la branche `feature/p3-devsecops-pipeline` :

| Point | Constat | Correction |
|---|---|---|
| A06 | Deux classes `Mission` sur la même table : l'application ne démarrait pas. | `Mission` importée depuis `app/missions/models.py`. |
| A01 | `POST /v1/missions` et `deliver`/`confirm` en double contournaient les règles d'organisation de P2. | Routes supprimées ; les missions passent par le module de P2. |
| A01 | Génération de facture ouverte à tout utilisateur connecté. | Réservée au freelance de la mission et aux admins (test). |
| A01 | `/proof` sans contrôle d'accès (IDOR). | Réservé aux parties de la mission et aux admins (test). |
| A01 | Lien de paiement à usage unique consommé par un `GET`. | `POST /v1/pay/{token}` ; un `GET` renvoie 405 sans consommer (test). |
| A03 | Deux fichiers `requirements.txt`. | Un seul, à la racine ; l'image se construit depuis la racine. |
| A03 | `tests.yml` sans `permissions:` et actions non épinglées (Checkov CKV2_GHA_1 en échec). | `permissions: contents: read`, actions épinglées par SHA. |
| A03 | `devsecops-pipeline.yml` utilise encore des actions par tag (`@v4`, `@v5`, `@v7`). | À corriger par son propriétaire (P1). |
