 # Contrat Facture ↔ Paiement

- Table `payments` : colonnes `id`, `invoice_id`, `status` (pending / succeeded / failed)
- Le webhook de P4 appelle `mark_invoice_paid(invoice_id, db)` (code de P3, `app/invoices/service.py`), uniquement après avoir vérifié la signature du webhook
  - idempotent : un webhook rejoué ne fait rien de plus
  - lève `ValueError` si la facture est introuvable ou si la mission n'est pas au statut `invoiced`
  - passe la mission à `paid`, ancre le hash de la facture et écrit `invoice.paid` dans le journal d'audit
- P3 est seul à écrire dans `invoices` et `invoice_history`
- Le montant de la facture est égal au montant de la mission