"""
Génération du PDF de facture avec ReportLab.

Le PDF est DÉTERMINISTE : mêmes données => mêmes octets. C'est indispensable
car le hash de la facture est le SHA-256 de ce PDF (voir service.py) :
  - invariant=1 fige les métadonnées internes (date de création, identifiant) ;
  - aucune date « maintenant » n'est imprimée, seulement la date de la facture ;
  - le hash n'est pas imprimé dans le PDF (il dépendrait de lui-même).
"""
import io

from reportlab.lib.pagesizes import A4
from reportlab.lib.units import cm
from reportlab.pdfgen import canvas

from .models import Invoice, Mission


def generate_invoice_pdf(invoice: Invoice, mission: Mission) -> bytes:
    """
    Génère le PDF d'une facture et retourne les bytes.
    """
    buffer = io.BytesIO()
    c = canvas.Canvas(buffer, pagesize=A4, invariant=1)
    width, height = A4

    # En-tête
    c.setFont("Helvetica-Bold", 18)
    c.drawString(2 * cm, height - 2 * cm, "InvoicePay")

    c.setFont("Helvetica", 10)
    c.drawString(2 * cm, height - 2.7 * cm, "Plateforme de facturation sécurisée")

    # Numéro et date
    c.setFont("Helvetica-Bold", 13)
    c.drawString(2 * cm, height - 4 * cm, f"Facture  {invoice.number}")

    c.setFont("Helvetica", 10)
    c.drawString(2 * cm, height - 4.8 * cm,
                 f"Date : {invoice.created_at.strftime('%d/%m/%Y')}")

    # Mission
    c.setFont("Helvetica-Bold", 11)
    c.drawString(2 * cm, height - 6.5 * cm, "Mission")
    c.setFont("Helvetica", 10)
    c.drawString(2 * cm, height - 7.2 * cm, f"Titre    : {mission.title}")
    if mission.description:
        c.drawString(2 * cm, height - 7.8 * cm, f"Détail   : {mission.description}")

    # Montants
    ht = float(invoice.amount)
    tax = float(invoice.tax_rate)
    tva = round(ht * tax, 2)
    ttc = round(ht + tva, 2)

    y = height - 10 * cm
    c.setFont("Helvetica-Bold", 11)
    c.drawString(2 * cm, y, "Détail financier")
    c.setFont("Helvetica", 10)
    c.drawString(2 * cm, y - 0.8 * cm, f"Montant HT  :  {ht:.2f} MAD")
    c.drawString(2 * cm, y - 1.5 * cm, f"TVA ({int(tax*100)} %)  :  {tva:.2f} MAD")
    c.setFont("Helvetica-Bold", 11)
    c.drawString(2 * cm, y - 2.3 * cm, f"Total TTC   :  {ttc:.2f} MAD")

    # Vérification d'intégrité : le SHA-256 de ce fichier est ancré (preuve blockchain)
    c.setFont("Helvetica", 8)
    c.drawString(2 * cm, 3 * cm, "Intégrité : le SHA-256 de ce PDF est ancré sur la blockchain.")
    c.drawString(2 * cm, 2.4 * cm, f"Vérification : GET /v1/invoices/{invoice.id}/verify")

    c.save()
    buffer.seek(0)
    return buffer.read()
