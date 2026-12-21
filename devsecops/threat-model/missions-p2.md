# Threat Model — Module missions (P2)

**Méthode** : STRIDE  
**Responsable** : P2 — Offres, candidatures, missions  
**Code** : `backend/app/missions/` — **Tests** : `tests/test_missions_security.py` (52 cas de test)  
**Diagramme** : process « Module missions (P2) » dans `invoicepay-threat-model.json`

Complète le modèle de P1 (`README.md`, menaces T01 à T14) pour le parcours métier : une entreprise publie une offre, un freelance postule, l'entreprise accepte, la mission est livrée, confirmée, puis le paiement est approuvé.

---

## Périmètre

| Élément | Description |
|---|---|
| Acteurs | Freelance ; membres d'une organisation : `owner`, `manager` (recruteurs), `finance` |
| Données sensibles | Montants (budget, montant proposé, montant de la mission), offres en brouillon, candidatures, statut des missions, identité de qui confirme et de qui approuve |
| Routes | 18 routes : `/offers`, `/offers/{id}/applications`, `/applications/*`, `/missions/*`, `/organisations/{id}/offers` |
| Frontière de confiance | Client (Flutter) ↔ API FastAPI : tout ce qui vient du client est non fiable ; l'identité vient uniquement du JWT, le rôle uniquement de la base (`organisation_members.org_role`) |
| Hors périmètre | Factures, liens de paiement et paiement (P3 / P4) ; authentification et MFA (P1, T01–T14) |

### Cycle de vie contrôlé

```
Offre      : draft ──publish──▶ published ──accept──▶ assigned        (cancel possible avant attribution)
Candidature: pending ──accept──▶ accepted   (les autres candidatures ──▶ rejected)
Mission    : pending ──deliver──▶ delivered ──confirm──▶ confirmed ──▶ invoiced ──▶ paid
                       freelance             owner/manager       approve-payment : finance
```

Chaque transition est vérifiée côté serveur : une transition hors ordre renvoie **409**.

---

## Menaces (12)

| ID | Menace | STRIDE | Sévérité | Statut |
|----|--------|--------|----------|--------|
| M01 | Agir au nom d'un autre freelance (postuler, livrer) | Spoofing | High | ✅ Mitigé |
| M02 | Modifier le montant d'une mission après acceptation | Tampering | Critical | ✅ Mitigé |
| M03 | Mass assignment : injecter `status`, `organization_id`, `freelance_id`… | Tampering | High | ✅ Mitigé |
| M04 | Sauter une étape du cycle de vie (confirmer avant livraison, avis avant paiement…) | Tampering | High | ✅ Mitigé |
| M05 | Requêtes concurrentes : deux missions pour une offre, candidatures en double | Tampering | Medium | ✅ Mitigé |
| M06 | Nier avoir confirmé une mission ou approuvé un paiement | Repudiation | Medium | ✅ Mitigé |
| M07 | IDOR entre organisations : lire ou modifier les données d'une autre entreprise | Information disclosure | Critical | ✅ Mitigé |
| M08 | Fuite intra-plateforme : brouillons, candidatures ou missions d'autrui | Information disclosure | High | ✅ Mitigé |
| M09 | Un recruteur approuve lui-même le paiement (séparation des rôles) | Elevation of privilege | Critical | ✅ Mitigé |
| M10 | S'attribuer un rôle : devenir `owner`, entreprise qui postule | Elevation of privilege | High | ✅ Mitigé |
| M11 | Listes sans pagination (`/offers`, `/missions`, `/applications/me`…) | Denial of service | Medium | ✅ Mitigé |
| M12 | Mission passée à `paid` sans approbation finance, via le module factures | Elevation of privilege | High | ✅ Mitigé (P3) |

---

## Détail : contrôle et preuve

Chaque menace mitigée est couverte par un test qui échoue si le contrôle disparaît. Ces tests tournent à chaque PR (job pytest) : c'est la preuve que le modèle de menaces reste vrai.

### M01 — Usurpation d'un freelance (Spoofing)
- **Scénario** : un freelance envoie `freelance_id` d'un autre dans le corps de la requête pour postuler ou livrer à sa place.
- **Contrôle** : l'identité vient uniquement du JWT (`get_current_user`). `freelance_id` n'existe dans aucun schéma d'entrée. `deliver` vérifie `mission.freelance_id == user.id`.
- **Tests** : `test_seul_le_freelance_de_la_mission_la_livre`, `test_champs_non_prevus_refuses`

### M02 — Montant modifié après acceptation (Tampering)
- **Scénario** : après l'accord, l'entreprise baisse le montant, ou le freelance l'augmente, avant facturation.
- **Contrôle** : le montant de la mission est **copié** de la candidature acceptée au moment de `accept` ; aucune route ne le modifie (`MissionRead` en sortie seulement). Contraintes base : `Numeric(10, 2)`, `CHECK amount > 0`.
- **Tests** : `test_montant_de_la_mission_fige`, `test_montant_invalide_refuse`

### M03 — Mass assignment (Tampering)
- **Scénario** : `POST /offers` avec `"status": "published"` ou `PATCH /offers/{id}` avec `"organization_id"` d'une autre entreprise.
- **Contrôle** : tous les schémas d'entrée ont `extra="forbid"` → **422** sur tout champ non prévu. Le statut ne change que par les routes de transition.
- **Test** : `test_champs_non_prevus_refuses`

### M04 — Cycle de vie contourné (Tampering)
- **Scénario** : confirmer une mission non livrée, approuver un paiement non confirmé, publier une offre déjà attribuée, laisser un avis avant paiement.
- **Contrôle** : chaque transition vérifie le statut courant → **409**.
- **Tests** : `test_approbation_impossible_avant_confirmation`, `test_avis_refuse_avant_paiement`, `test_pas_de_candidature_sur_un_brouillon`, `test_avis_accepte_apres_paiement_une_seule_fois`

### M05 — Concurrence et doublons (Tampering)
- **Scénario** : deux recruteurs acceptent deux candidatures de la même offre au même instant ; un freelance postule deux fois.
- **Contrôle** : contraintes d'unicité en base, qui tiennent même sous concurrence : `missions.offer_id UNIQUE`, `missions.application_id UNIQUE`, `applications (offer_id, freelance_id) UNIQUE`. L'`IntegrityError` est convertie en **409**. L'acceptation rejette les autres candidatures.
- **Tests** : `test_une_seule_mission_par_offre`, `test_candidature_en_double_refusee`, `test_accepter_rejette_les_autres_candidatures`

### M06 — Répudiation (Repudiation) — ✅ mitigé
- **Scénario** : en cas de litige, un recruteur nie avoir confirmé la livraison, ou un membre finance nie avoir approuvé le paiement.
- **Contrôle** : la mission enregistre `created_by_id` (offre), `delivered_at`, `confirmed_by_id` + `confirmed_at`, `payment_approved_by_id` + `payment_approved_at`. En plus, chaque transition engageante est écrite dans le **journal d'audit chaîné** de P3 (`append_audit_entry`) : `mission.created` (avec la candidature et le montant), `application.rejected`, `mission.delivered`, `mission.confirmed`, `mission.payment_approved` (avec le montant). L'auteur vient du JWT. La trace est écrite dans la même transaction que la transition : pas de transition sans trace, pas de trace sans transition. Le journal est en ajout seul ; une ligne modifiée, supprimée ou insérée en base casse la chaîne de hash (`verify_audit_chain`).
- **Tests** : `test_cycle_de_vie_trace_dans_le_journal_d_audit` (4 lignes, bon auteur pour chacune, chaîne valide), `test_refus_de_candidature_trace`, `test_action_refusee_ne_laisse_aucune_trace` (403, 404 et 409 n'écrivent rien), `test_finance_approuve_le_paiement`. La détection d'une falsification est testée côté P3 (`test_audit_sql_tampering_is_detected`).
- **Reste** : le journal est dans la même base que les données. Un administrateur de la base peut réécrire toute la chaîne ; l'ancrage externe des hash (preuve blockchain de P3) ne couvre que les factures.

### M07 — IDOR entre organisations (Information disclosure) — R09
- **Scénario** : l'entreprise B appelle `GET /missions/{id}` ou `POST /applications/{id}/accept` avec l'identifiant d'une ressource de A.
- **Contrôle** : chaque route charge la ressource puis vérifie l'appartenance à l'organisation (`get_membership`, `require_org_role`). Une ressource d'une autre organisation renvoie **404**, pas 403, et la même réponse qu'un identifiant inexistant : impossible de savoir si une ressource existe. Identifiants UUID v4, non devinables.
- **Tests** : `test_b_ne_voit_pas_la_mission_de_a`, `test_b_ne_peut_pas_modifier_l_offre_de_a`, `test_b_ne_peut_pas_publier_pour_a`, `test_b_ne_voit_pas_les_offres_internes_de_a`, `test_b_ne_voit_pas_les_candidatures_de_a`, `test_b_ne_peut_pas_accepter_une_candidature_de_a`, `test_b_ne_peut_pas_confirmer_la_mission_de_a`, `test_b_ne_peut_pas_ajouter_de_membre_chez_a`, `test_identifiant_inexistant_et_identifiant_d_autrui_meme_reponse`

### M08 — Fuite intra-plateforme (Information disclosure)
- **Scénario** : un freelance lit les brouillons d'une entreprise, les candidatures (et montants proposés) des concurrents, ou la mission d'un autre freelance.
- **Contrôle** : un brouillon n'est visible que des membres de l'organisation. Les candidatures d'une offre ne sont visibles que des recruteurs de l'organisation ; un freelance ne voit que les siennes (`/applications/me`). Une mission n'est visible que de son freelance et de l'organisation. Les réponses n'exposent ni e-mail ni identifiant de l'auteur de l'offre.
- **Tests** : `test_brouillon_d_une_autre_organisation_introuvable`, `test_un_autre_freelance_ne_voit_pas_la_mission`, `test_b_ne_voit_pas_les_candidatures_de_a`

### M09 — Séparation des rôles sur le paiement (Elevation of privilege)
- **Scénario** : le recruteur qui a recruté et confirmé approuve aussi le paiement, ou un compte `finance` recrute.
- **Contrôle** : `approve-payment` est réservé au rôle `finance`. Il refuse le client de la mission et la personne qui a confirmé (`confirmed_by_id`), même si elle a aussi le rôle `finance`. Le rôle `finance` ne peut ni créer d'offre, ni accepter, ni confirmer.
- **Tests** : `test_recruteur_ne_peut_pas_approuver_le_paiement`, `test_finance_ne_peut_ni_recruter_ni_confirmer`, `test_finance_approuve_le_paiement`

### M10 — Attribution de rôle (Elevation of privilege)
- **Scénario** : un owner invite un complice avec le rôle `owner` ; un compte entreprise postule à une offre (conflit d'intérêts).
- **Contrôle** : l'invitation n'accepte que `manager` ou `finance` (`Literal`) ; `owner` est donné uniquement au créateur de l'organisation. Postuler exige le rôle global `freelance` (`require_roles("freelance")`).
- **Tests** : `test_owner_non_attribuable`, `test_une_entreprise_ne_peut_pas_postuler`

### M11 — Listes sans pagination (Denial of service) — ✅ mitigé
- **Scénario** : avec beaucoup d'offres publiées, `GET /offers` renvoie toute la table à chaque appel : charge base et réponse lourde, amplifiable par un client authentifié qui boucle.
- **Contrôle** : les 5 routes de liste (`/offers`, `/organisations/{id}/offers`, `/offers/{id}/applications`, `/applications/me`, `/missions`) sont paginées par `limit` / `offset`, bornées côté serveur : `limit` entre 1 et 100 (50 par défaut), `offset` ≤ 10 000, sinon **422**. Tri stable (date puis identifiant) pour qu'une page ne répète ni ne saute d'élément. Les filtres de `/offers` (`q`, `category`, `budget_min`, `budget_max`) passent par l'ORM, jamais par du SQL concaténé.
- **Tests** : `test_pagination_hors_bornes_refusee`, `test_pagination_plafonnee_sur_les_listes_d_organisation`, `test_pagination_decoupe_la_liste_sans_doublon`, `test_recherche_ne_fait_pas_d_injection`
- **Reste** : le rate limiting global (T07, P1) limite le nombre d'appels ; la pagination limite le coût de chacun.

### M12 — Paiement sans approbation finance (Elevation of privilege) — ✅ mitigé (P3)
- **Scénario** : la mission passe à `paid` par le module factures (`mark_invoice_paid`, appelé par le webhook de paiement de P4) sans qu'un membre `finance` ait approuvé. Cela contourne M09.
- **Statut** : relevé en review de la PR #17 (P3), corrigé dans la PR #29.
- **Contrôle** : `mark_invoice_paid` lève `PaymentNotApprovedError` si `payment_approved_by_id` est vide ; `app/main.py` la convertit en **403**. Le passage à `paid` est écrit dans le journal d'audit chaîné (`invoice.paid`).
- **Tests** : `test_mark_invoice_paid_requires_finance_approval`, `test_payment_not_approved_maps_to_403` (`tests/test_invoices_security.py`).

---

## Correspondance avec le registre des risques

Référence : *Rapport de gestion des risques* v1.0, §5.

| Risque du registre | Niveau brut | Menace(s) | Effet sur le risque |
|---|---|---|---|
| R02 — Modification du montant ou du bénéficiaire | Élevé (12) | M02, M03 | Montant figé à l'acceptation, non modifiable par l'API |
| R07 — Exposition de données sensibles | Élevé (12) | M08 | Schémas de réponse explicites, pas d'e-mail exposé |
| R09 — Fuite entre organisations (IDOR/BOLA) | Élevé (12) | M07, M08 | 404 uniforme, 11 tests d'isolation en CI (9 pour M07, 2 de plus pour M08) |
| R10 — Paiement frauduleux par un seul employé | Moyen (8) | M09, M12 | Séparation recruteur / finance, y compris par le module factures (M12) |
| R11 — Falsification de l'historique ou de la preuve | Moyen (6) | M06 | Transitions dans le journal d'audit chaîné, falsification détectée |
| R12 — Faux profils, offres et avis | Moyen (6) | M04, M10 | Avis seulement après paiement, une fois ; une entreprise ne postule pas |
| R15 — Abus et déni de service de l'API | Élevé (9) | M11 | Pagination plafonnée sur les 5 listes (422 au-delà) |

Les autres risques portés par P2 (R08 secrets, R13 dépendances, R16 code généré par IA, R18 application mobile) ne relèvent pas du module missions mais de la brique CI : Gitleaks, pip-audit, Bandit + Semgrep + revue de PR, et MobSF. Leurs preuves sont dans `docs/evidence/p2/`.

---

## Actions ouvertes

Aucune sur les 12 menaces du module. Limite restante : voir « Reste » de M06.
