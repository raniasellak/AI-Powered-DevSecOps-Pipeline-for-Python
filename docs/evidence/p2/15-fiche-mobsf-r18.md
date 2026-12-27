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

## Alerte CBC et exception documentée

Le contrôle a bloqué pour la première fois à l'exécution **#16** (PR #30, ajout de `flutter_secure_storage` 9.x pour stocker les jetons). La même alerte high est apparue sur `mobile/` quand la dépendance y a été ajoutée (commit `1254bf6`). Les exécutions #12 à #15 n'avaient aucune alerte high.

| | |
|---|---|
| Alerte | *The App uses the encryption mode CBC with PKCS5/PKCS7 padding* (règle `cbc_padding_oracle`, niveau high) |
| Origine | `flutter_secure_storage` 9.x chiffre les valeurs en AES-CBC/PKCS7 sur Android |
| Correctif | passage à `flutter_secure_storage` 10 dans les deux apps : chiffrement par défaut en **AES-GCM**, clé protégée par RSA-OAEP dans l'Android Keystore, migration automatique des données écrites par la version 9 |
| Alerte restante | toujours signalée après la mise à jour (exécution #26) : la version 10 garde l'ancien chiffrement CBC comme option et pour la migration. MobSF analyse le code de l'APK et ne voit pas quel chiffrement est réellement utilisé |
| Décision | exception limitée à cette seule alerte : variable `MOBSF_ACCEPTED_HIGH` dans `mobile-security.yml` (début exact du titre). L'app n'appelle que le constructeur par défaut `FlutterSecureStorage()`, donc AES-GCM |
| Garde-fous | l'alerte acceptée reste affichée à chaque exécution (annotation « MobSF high (acceptée) » et résumé du job) ; toute autre alerte high bloque ; une valeur vide supprime l'exception |
| Vérification | étape du contrôle rejouée sur 4 rapports de test : CBC seule → passe ; CBC + autre alerte high → bloque ; aucune alerte → passe ; exception vide + CBC → bloque |
| À revoir | si `flutter_secure_storage` retire le chiffrement CBC, ou si l'app configure un autre chiffrement que celui par défaut |

## Limites

- Le blocage repose sur `exit 1` dans l'étape *MobSF - Quality gate*, le même mécanisme que les autres contrôles déjà démontrés (`07` à `11`). Il a mis la PR #30 en échec (exécution #16) ; la PR a été fusionnée malgré ce contrôle rouge, ce qui a rendu `main` rouge jusqu'à ce correctif (voir la section précédente). La protection de branche qui imposerait les contrôles verts avant fusion relève des réglages du dépôt.
- Seules les alertes **high** bloquent. Les alertes de niveau warning restent visibles dans le rapport JSON et sont à traiter au cas par cas.
- L'analyse est **statique** : pas d'analyse dynamique (application exécutée sur un émulateur), hors du périmètre du projet.
