# Dossier de preuves

Responsable : P2. Chacun dépose ici les captures et les logs qui prouvent que sa pratique fonctionne.

## Organisation

Un dossier par personne :

| Dossier | Personne | Pratiques et briques |
|---|---|---|
| `p1/` | P1 | Auth & comptes, Docker, scan de conteneur (#4), #3 |
| `p2/` | P2 | Missions, CI : SAST (#1), secrets et SCA (#4), CI (#6), Shift Left (#8) |
| `p3/` | P3 | Factures, déploiement : DAST (#2), CD (#10) |
| `p4/` | P4 | Paiement, IA & monitoring : Monitoring (#5), #3 |

## Règles

- **Nommage** : `NN-description-courte.ext`, numéroté dans l'ordre où la preuve est citée dans le rapport (`01-…`, `02-…`).
- **Formats** : `.log` ou `.txt` pour les sorties d'outils, `.png` / `.jpg` pour les captures.
- **Chaque dossier a un `README.md`** : pour chaque fichier, ce qu'il prouve, la pratique ou le risque couvert, la date et la branche ou le commit.
- **Jamais de secret ni de donnée personnelle** : pas de jeton, de mot de passe, de clé, d'adresse e-mail réelle, ni de chemin local (`C:\Users\…`). Vérifier avant de committer ; Gitleaks bloque les secrets dans la CI.
- **Preuve d'échec aussi** : une capture du pipeline qui bloque une faille vaut autant qu'un pipeline vert.
