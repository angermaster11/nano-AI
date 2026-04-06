from functools import lru_cache
from pathlib import Path
from pydantic_settings import BaseSettings, SettingsConfigDict

_ENV_FILE = Path(__file__).resolve().parent.parent / ".env"


class Settings(BaseSettings):
    # Supabase
    project_url: str
    anon_public: str
    service_role: str

    # App
    app_name: str = "nano-ai"
    debug: bool = False

    jwt_algorithm: str = "HS256"

    # OpenAI LLM
    openai_api_key: str = ""

    # Groq LLM (legacy / fallback)
    groq_api_key: str = ""

    # Sarvam AI (STT + TTS)
    sarvam_api_key: str = ""

    # Email accounts: semicolon-separated list of "name,email,app_password"
    # Example: anger,user@gmail.com,apppassword1;work,work@gmail.com,apppassword2
    email_accounts: str = ""

    # Google OAuth — set these in .env when ready
    google_client_id: str = ""
    google_client_secret: str = ""
    google_redirect_uri: str = "http://localhost:8000/auth/google/callback"

    model_config = SettingsConfigDict(
        env_file=str(_ENV_FILE),
        env_file_encoding="utf-8",
        case_sensitive=False,
        extra="ignore",
    )


@lru_cache
def get_settings() -> Settings:
    return Settings()
