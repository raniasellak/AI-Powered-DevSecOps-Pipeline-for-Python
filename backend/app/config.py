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
    smtp_user: str = ""          # ex: tonmail@gmail.com
    smtp_password: str = ""      # App Password Gmail (16 chars)
    email_from: str = ""         # identique à smtp_user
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

    model_config = SettingsConfigDict(env_file=".env", extra="ignore")


settings = Settings()