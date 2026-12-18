# Threat Model — InvoicePay

**Outil** : [OWASP Threat Dragon](https://owasp.org/www-project-threat-dragon/)  
**Méthode** : STRIDE  
**Responsable** : P1 — Auth & DevSecOps  
**Version** : 1.0.0

---

## Comment ouvrir le diagramme

1. Aller sur [https://www.threatdragon.com](https://www.threatdragon.com) (version en ligne, sans installation)
2. Cliquer **Open an existing model**
3. Choisir le fichier `invoicepay-threat-model.json`
4. Le diagramme s'affiche avec tous les acteurs, flux et menaces

---

## Périmètre du modèle

| Composant | Inclus |
|-----------|--------|
| FastAPI Backend (Auth, MFA, Organisations) | ✅ |
| Base de données SQLite | ✅ |
| Serveur SMTP Gmail | ✅ |
| Prometheus + Grafana | ✅ |
| Flutter Frontend | ❌ (hors périmètre P1) |
| Module missions : offres, candidatures, missions (P2) | ✅ — [missions-p2.md](missions-p2.md), menaces M01 à M12 |

---

## Menaces identifiées (14 au total)

| ID | Menace | Catégorie STRIDE | Sévérité | Statut |
|----|--------|-----------------|----------|--------|
| T01 | Injection SQL | Tampering | High | ✅ Mitigé |
| T02 | Brute force `/auth/login` | Denial of service | High | ✅ Mitigé |
| T03 | Rejeu token TOTP | Spoofing | High | ✅ Mitigé |
| T04 | IDOR organisations | Elevation of privilege | High | ✅ Mitigé |
| T05 | JWT forgé / expiré réutilisé | Spoofing | High | ✅ Mitigé |
| T06 | Élévation de rôle freelance → admin | Elevation of privilege | Critical | ✅ Mitigé |
| T07 | Déni de service (DoS) API | Denial of service | Medium | ⚠️ Partiel |
| T08 | Fuite secrets dans les logs | Information disclosure | Medium | ✅ Mitigé |
| T09 | Usurpation d'identité | Spoofing | High | ✅ Mitigé |
| T10 | Accès direct fichier dev.db | Information disclosure | Medium | 🔴 Ouvert (prod) |
| T11 | Mots de passe en clair | Information disclosure | Critical | ✅ Mitigé |
| T12 | Interception lien vérification email | Information disclosure | Medium | ✅ Mitigé |
| T13 | Endpoint `/metrics` sans auth | Information disclosure | Low | 🔴 Ouvert (prod) |
| T14 | Man-in-the-Middle (HTTP en dev) | Information disclosure | High | 🔴 Ouvert (prod) |

---

## Risques ouverts (à traiter en production)

| Menace | Action requise |
|--------|---------------|
| T10 — dev.db exposé | Migrer vers PostgreSQL avec auth en prod |
| T13 — /metrics sans auth | Restreindre via nginx ou Bearer token |
| T14 — HTTP en dev | HTTPS obligatoire derrière nginx en prod |
| T07 — Pas de rate limiting | Implémenter slowapi ou nginx limit_req |

---

## Correspondance avec le Registre des Risques

| Risque projet | Menace(s) |
|--------------|-----------|
| R04 — Accès non autorisé | T04 (IDOR), T06 (élévation rôle) |
| R06 — Brute force | T02, T09 |
| R15 — DoS | T07, T14 |
| R19 — Fuite données | T08, T10, T11, T12 |
| R09 — IDOR entre organisations | T04, M07, M08 (module missions) |
| R02, R07, R10, R11, R12, R15 (module missions) | M01 à M12 — voir [missions-p2.md](missions-p2.md) |
