# Fiche de preuve P2 — sécurité de l'application mobile (R18)

Format : fiche de preuve du cahier des charges (§14). Complète `12-fiches-de-preuve.md`.

| Étape | Exécution « Mobile Security (APK + MobSF) » | Commit sur `main` | Résultat | Preuve |
|---|---|---|---|---|
| Avant (mode rapport) | #7, fusion de la PR #15 | `b3bfe0a` | 64/100, **2 alertes high** | `13-mobsf-avant-64-deux-alertes-high.jpg` |
| Après (bloquant) | #12, fusion de la PR #20 | `4436b5a` | 81/100, **0 alerte high** | `14-mobsf-apres-81-zero-alerte-high.jpg` |

| Rubrique | Contenu |
|---|---|
| Pratique de sécurité | Analyse statique de l'application mobile (SAST appliqué à l'APK, pratique Tier 1 n°1) dans la CI (n°6) ; risque **R18** — application mobile vulnérable |
| Outil | Flutter 3.50.3 (build de l'APK de release) ; MobSF v4.7.1 (image Docker épinglée par empreinte SHA-256), API REST `scan` + `scorecard` |
| Intégration dans la pipeline | `.github/workflows/mobile-security.yml`, à chaque PR et push sur `main` qui touche `frontend/**` ou le workflow. MobSF tourne dans un conteneur éphémère sur le runner (clé d'API aléatoire, masquée dans les journaux, écoute sur 127.0.0.1 seulement). Le résumé du job affiche le score et chaque alerte high ; l'APK et les rapports JSON sont publiés en artefact `invoicepay-mobile-security`. **Quality gate** : `MOBSF_BLOCKING: "true"`, le job échoue (exit 1) dès qu'une alerte high est trouvée. |
| Détection | Premier scan de l'APK des écrans P2 (offres, candidatures, missions) : score **64/100** et **2 alertes high** réelles. 1) *Application signed with debug certificate* : Flutter signe l'APK de release avec la clé de debug Android, publique et identique sur toutes les machines. 2) *App can be installed on a vulnerable unpatched Android version 7.0 [minSdk=24]* : l'app accepte des versions d'Android qui ne reçoivent plus de correctifs de sécurité. |
| Résultat | Jobs encore en mode rapport : alertes visibles en annotation (« MobSF : 2 alerte(s) high (mode rapport) ») sans bloquer — `13-mobsf-avant-64-deux-alertes-high.jpg` |
| Action corrective | PR #20 (reprise de #16) : 1) l'APK analysé est re-signé avec une **clé jetable** générée pour chaque exécution (RSA 3072, mot de passe aléatoire masqué, jamais versionnée) ; la future clé de publication viendra d'un secret GitHub. 2) `minSdk` relevé à **29** (Android 10) ; le build échoue si la valeur n'a pas pu être appliquée. 3) Passage en **mode bloquant**. Nouveau scan : **81/100, 0 alerte high** (+17 points) — `14-mobsf-apres-81-zero-alerte-high.jpg`. |
| Impact sur la durée | 6 min 2 s au total, dans un workflow séparé qui ne ralentit pas les autres contrôles ; ne se déclenche que si le code mobile change. Détail ci-dessous. |

## Durée du job (exécution #12)

| Étape | Durée |
|---|---|
| Installation de Flutter (cache) | 19 s |
| Build de l'APK de release | 4 min 14 s |
| Signature avec la clé jetable | 3 s |
| Démarrage de MobSF + analyse statique | 1 min 10 s |
| Quality gate | < 1 s |
| Publication des rapports | 3 s |

Le contrôle de sécurité proprement dit (MobSF) coûte environ 1 min 10 s ; l'essentiel du temps est le build de l'APK, qui serait de toute façon nécessaire pour livrer l'application.

## Limites

- Le mode bloquant n'a pas encore arrêté de PR : les deux alertes ont été corrigées dans la PR même qui l'active. Le blocage repose sur `exit 1` dans l'étape *MobSF - Quality gate*, le même mécanisme que les autres contrôles déjà démontrés (`07` à `11`).
- Seules les alertes **high** bloquent. Les alertes de niveau warning restent visibles dans le rapport JSON et sont à traiter au cas par cas.
- L'analyse est **statique** : pas d'analyse dynamique (application exécutée sur un émulateur), hors du périmètre du projet.
