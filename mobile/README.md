# InvoicePay : application mobile

Application Android (Flutter) d'InvoicePay. Elle utilise la même API que le site web : toutes les règles et tous les droits sont vérifiés par le serveur.

## Lancer l'application

Prérequis : Flutter 3.50, un émulateur Android démarré et l'API lancée sur le port 8000 (voir le [README principal](../README.md#installation)).

```bash
flutter pub get
flutter run
```

Par défaut, l'application appelle `http://10.0.2.2:8000`, l'API du PC vue depuis l'émulateur. Pour une autre API, toujours en HTTPS :

```bash
flutter run --dart-define=API_BASE_URL=https://staging.13-62-88-54.sslip.io
```

## Vérifier le code

```bash
flutter test
flutter analyze
```

## Organisation

| Dossier | Contenu |
|---|---|
| `lib/screens/` | Un fichier par écran |
| `lib/services/` | Appels à l'API, connexion et jetons |
| `lib/models/` | Factures et statistiques |
| `lib/widgets/`, `lib/theme/` | Éléments réutilisés, couleurs et police |
| `test/` | Tests automatiques |

Les jetons sont gardés dans le stockage chiffré du téléphone (`flutter_secure_storage`).
