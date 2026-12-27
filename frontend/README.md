# InvoicePay : application web

Application web (Flutter) d'InvoicePay. Prérequis : Flutter 3.50, Chrome et l'API lancée sur le port 8000 (voir le [README principal](../README.md#installation)).

```bash
flutter pub get
flutter run -d chrome --web-port 3000
```

Garder le port 3000 ou 8080 : l'API refuse les autres origines (CORS). Pour une autre API, ajouter `--dart-define=API_BASE_URL=https://...`.

```bash
flutter test
```
