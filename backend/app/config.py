from decimal import Decimal

from pydantic_settings import BaseSettings, SettingsConfigDict


class Settings(BaseSettings):
    jwt_secret_key: str
    database_url: str = "sqlite:///./dev.db"
    access_token_expire_minutes: int = 15
    jwt_algorithm: str = "HS256"
    refresh_token_expire_days: int = 7

    # Brute-force
    login_max_attempts: int = 5

    # Email SMTP (Gmail)
    smtp_host: str = "smtp.gmail.com"
    smtp_port: int = 587
    smtp_user: str = ""  # ex: tonmail@gmail.com
    smtp_password: str = ""  # App Password Gmail (16 chars)
    email_from: str = ""  # identique à smtp_user
    frontend_url: str = "http://localhost:8000"  # base URL pour le lien de vérification

    # Durée de validité du token email (minutes)
    email_verify_token_expire_minutes: int = 60

    # LLM analyse pipeline (brique DevSecOps P1)
    # Fournisseur Groq (API compatible OpenAI) par défaut si une clé Groq est
    # presente ; sinon OpenAI ; sinon repli local sans aucun appel reseau.
    llm_provider: str = "groq"
    llm_model: str = "llama-3.1-8b-instant"
    llm_base_url: str = "https://api.groq.com/openai/v1"
    groq_api_key: str = ""
    openai_api_key: str = ""

    # Profil utilisateur
    max_avatar_size_bytes: int = 5_242_880  # 5 Mo

    # Paiement PayPal sandbox (P4) : identifiants uniquement dans .env
    paypal_client_id: str = ""
    paypal_client_secret: str = ""
    paypal_base_url: str = "https://api-m.sandbox.paypal.com"
    # Developer Dashboard > app > Webhooks : sert a verifier les signatures
    paypal_webhook_id: str = ""
    payment_currency: str = "EUR"  # PayPal ne prend pas le MAD
    # Devise des factures (P3) et taux fixe vers payment_currency : PayPal
    # sandbox ne gere pas le MAD. Taux de demonstration, a remplacer par un
    # taux du jour en production.
    invoice_currency: str = "MAD"
    payment_exchange_rate: Decimal = Decimal("0.0926")  # 1 MAD = 0,0926 EUR
    payment_return_url: str = "http://localhost:3000/?paiement=ok"
    payment_cancel_url: str = "http://localhost:3000/?paiement=annule"
    # A partir de ce montant, un 2e membre finance doit approuver (4 yeux)
    payment_double_validation_threshold: Decimal = Decimal(10000)
    # Score de fraude (0-100) a partir duquel une alerte est levee
    fraud_alert_threshold: int = 50
    # Au-dela, un paiement en attente est considere comme abandonne (PayPal
    # garde une commande non validee environ 3 h)
    payment_pending_ttl_minutes: int = 180
    # Delai avant qu'un nouveau compte de versement prenne effet (EF-31)
    payout_change_delay_hours: int = 48

    model_config = SettingsConfigDict(env_file=".env", extra="ignore")


settings = Settings()
