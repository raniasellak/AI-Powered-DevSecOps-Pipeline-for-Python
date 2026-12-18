# Fiches de preuve P2 — la pipeline bloque une faille

Format : fiche de preuve du cahier des charges (§14), une par pratique.

**Démonstration** : PR #23 (brouillon, jamais fusionnée), branche `demo/pipeline-bloque-faille`, 18/12/2026.
Quatre failles réalistes y ont été poussées, une par commit. Ruff sert de témoin : il reste vert, donc le rouge vient uniquement des contrôles de sécurité.

| Étape | Commit | Exécution | Résultat | Preuve |
|---|---|---|---|---|
| Failles poussées | `51bcc47` | « InvoicePay DevSecOps Pipeline » #33 | 5 contrôles en échec, fusion bloquée | `07`, `08`, `09`, `10` |
| Corrections poussées | `e65b9ac` | exécution suivante | 6 contrôles sur 6 au vert | `11` |

---

## Fiche 1 — SAST (pratique Tier 1 n°1)

| Rubrique | Contenu |
|---|---|
| Pratique de sécurité | Static Application Security Testing |
| Outil | Bandit 1.9.4 ; Semgrep 1.188.0 (`p/python`, `p/owasp-top-ten`) |
| Intégration dans la pipeline | `.github/workflows/security-pipeline.yml`, job *Code Quality and Security*, à chaque PR et push sur `main`. Bandit échoue sur toute alerte ; Semgrep avec `--error`. Rapports JSON publiés en artefact `invoicepay-security-reports`. |
| Détection | Faille volontaire : recherche d'offres par une requête SQL construite avec une f-string (`text(f"... LIKE '%{q}%'")`), injection via le paramètre `q`. Bandit : **B608** (MEDIUM), `router.py:114`. Semgrep : **1 finding bloquant** sur 157 règles. |
| Résultat | Étapes Bandit et Semgrep en échec (exit code 1) — `09-demo-ci-rouge-etapes.jpg`, `10-demo-detections.log` |
| Action corrective | Filtre paramétré par l'ORM : `models.Offer.title.contains(q, autoescape=True)` ; `q` n'est plus jamais concaténé au SQL. Nouveau scan : 0 alerte. |
| Impact sur la durée | Bandit 1 s ; Semgrep 8 s (installation comprise) |

## Fiche 2 — Tests de sécurité automatisés (pratique Tier 1 n°3, volet P2)

| Rubrique | Contenu |
|---|---|
| Pratique de sécurité | Automated Security Testing — test exigé du module P2 : « IDOR entre organisations refusé » |
| Outil | pytest 9.2.0, `tests/test_missions_security.py` (31 tests) |
| Intégration dans la pipeline | Étape *Pytest* du job *Code Quality and Security*, et workflow `tests.yml`, à chaque PR et push |
| Détection | Faille volontaire : `_load_mission` ne vérifie plus l'appartenance à l'organisation (IDOR, R09). **3 tests en échec** : `test_b_ne_voit_pas_la_mission_de_a` et `test_un_autre_freelance_ne_voit_pas_la_mission` (200 au lieu de 404), `test_identifiant_inexistant_et_identifiant_d_autrui_meme_reponse` (réponses différentes). 109 autres tests verts. |
| Résultat | `3 failed, 109 passed` — `10-demo-detections.log` |
| Action corrective | Contrôle d'appartenance rétabli : la mission n'est renvoyée qu'à son freelance ou à un membre de l'organisation, sinon 404. Suite complète verte. |
| Impact sur la durée | 39 s (étape la plus longue de la pipeline) |

## Fiche 3 — Détection de secrets (pratique Tier 1 n°4, volet secrets)

| Rubrique | Contenu |
|---|---|
| Pratique de sécurité | Vulnerability scanning — secrets |
| Outil | Gitleaks 8.24.3 (`gitleaks-action`, épinglée par SHA) |
| Intégration dans la pipeline | Job *Gitleaks - Secret Scanning*, historique complet (`fetch-depth: 0`), commits de la PR scannés, bloquant |
| Détection | Faille volontaire : clé de signature des webhooks écrite en dur dans `backend/app/missions/webhooks.py`. Règle **`generic-api-key`**, entropie 4,91, ligne 7, commit `1339601`. Bandit la signale aussi (**B105**). La clé était une valeur aléatoire générée pour la démo. |
| Résultat | `leaks found: 1`, job en échec — `08-demo-gitleaks-bloque.jpg` |
| Action corrective | 1) Le commit fautif est **retiré de l'historique** de la branche (supprimer le fichier dans un nouveau commit ne suffit pas : le secret resterait dans l'historique et Gitleaks continuerait de bloquer). 2) La clé est lue depuis la configuration (`MISSIONS_WEBHOOK_SECRET`, documentée dans `.env.example`). 3) Dans un cas réel, la clé exposée serait révoquée : un secret poussé est considéré comme compromis. |
| Impact sur la durée | Étape Gitleaks 2 s (job 5 à 7 s) |

## Fiche 4 — Analyse des dépendances, SCA (pratique Tier 1 n°4, volet dépendances)

| Rubrique | Contenu |
|---|---|
| Pratique de sécurité | Vulnerability scanning — dépendances (R13) |
| Outil | pip-audit 2.10.1 (base PyPI / OSV) |
| Intégration dans la pipeline | Étape *pip-audit* du job *Code Quality and Security*, sur `requirements-dev.txt` (qui inclut `requirements.txt`), bloquante |
| Détection | Faille volontaire : ajout de `Jinja2==3.1.2`. **10 vulnérabilités connues** dans 1 paquet (PYSEC-2026-1471 à 1475, corrigées entre 3.1.3 et 3.1.6). |
| Résultat | `Found 10 known vulnerabilities in 1 package`, exit code 1 — `09-demo-ci-rouge-etapes.jpg` |
| Action corrective | Dépendance retirée (inutile). Si elle était nécessaire : passer à une version corrigée et relancer pip-audit. |
| Impact sur la durée | 9 s |

## Fiches 5 et 6 — Intégration continue et Shift Left (pratiques n°6 et n°8)

| Rubrique | Contenu |
|---|---|
| Pratique de sécurité | Continuous Integration ; Shift Left Security |
| Outil | GitHub Actions (3 workflows, actions épinglées par SHA) ; `pre-commit` (Gitleaks, Ruff, Bandit) |
| Intégration dans la pipeline | Chaque PR vers `main` déclenche tous les contrôles ; une PR ne peut pas être fusionnée tant qu'un contrôle est rouge. Les mêmes outils tournent avant chaque commit via `.pre-commit-config.yaml`. |
| Détection | Les 4 failles ci-dessus, détectées **avant la fusion**, dès l'ouverture de la PR |
| Résultat | « 5 failing, 1 skipped checks », bouton de fusion désactivé — `07-demo-pr-checks-rouges.jpg` |
| Action corrective | Corrections poussées sur la même branche → « All checks have passed », 6/6 — `11-demo-ci-verte-apres-correction.jpg` |
| Impact sur la durée | Voir ci-dessous |

Limite : la démonstration montre le blocage côté CI. Le hook `pre-commit` aurait arrêté la clé et l'injection SQL dès le poste du développeur, mais il peut être contourné (`--no-verify`) : c'est pour cela que la CI refait les mêmes contrôles.

---

## Impact sur la durée de la pipeline

Durées relevées sur l'exécution rouge (#33) du job *Code Quality and Security* (1 min 14 s au total) et du job Gitleaks.

| Étape | Durée | Part du job |
|---|---|---|
| Installation des dépendances (cache pip) | 11 s | 15 % |
| Ruff | < 1 s | — |
| Pytest (112 tests) | 39 s | 53 % |
| Bandit | 1 s | 1 % |
| Semgrep (installation + 157 règles) | 8 s | 11 % |
| pip-audit | 9 s | 12 % |
| Gitleaks (job séparé, en parallèle) | 2 s (job 7 s) | — |

Les contrôles de sécurité proprement dits (Gitleaks, Bandit, Semgrep, pip-audit) coûtent environ **20 s**, en partie en parallèle des tests. L'étape la plus longue est la suite de tests, dont les tests de sécurité. Après correction, le job complet dure environ 1 min et les workflows de tests environ 1 min : un retour en moins de 2 minutes sur chaque PR.
