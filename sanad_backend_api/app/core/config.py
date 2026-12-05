"""SANAD Backend Configuration (`v2.5.0-Audited` — AWS RDS + AWS S3 + Local Redis + Colab AI)."""

from __future__ import annotations

import base64
import os
from pathlib import Path
from typing import Optional
from urllib.parse import quote_plus

from pydantic import AliasChoices, Field, field_validator
from pydantic_settings import BaseSettings, SettingsConfigDict

_BACKEND_DIR = Path(__file__).resolve().parents[2]
_REPO_ROOT = _BACKEND_DIR.parent

_DEFAULT_CORS_ORIGINS: tuple[str, ...] = (
    "https://portal.sanad.health",
    "https://api.sanad.health",
    "http://localhost",
    "https://localhost",
    "http://localhost:8080",
    "http://localhost:3000",
    "http://127.0.0.1:8080",
)


def _resolve_project_file(raw_path: str) -> str:
    """Resolves native repo-relative paths as well as Docker `/app/certs/...` bind-mount paths."""
    cleaned = (raw_path or "").strip()
    if not cleaned:
        return ""
    direct = Path(cleaned)
    if direct.is_file():
        return str(direct)
    if cleaned.startswith("/app/"):
        rel = cleaned.removeprefix("/app/")
        for base in (_BACKEND_DIR, _REPO_ROOT, _REPO_ROOT / "infra"):
            probe = base / rel
            if probe.is_file():
                return str(probe)
    for base in (_REPO_ROOT, _BACKEND_DIR):
        probe = base / cleaned.lstrip("/\\")
        if probe.is_file():
            return str(probe)
    return cleaned


def _parse_origins_value(raw: str) -> tuple[str, ...]:
    cleaned = (raw or "").strip()
    if not cleaned:
        return _DEFAULT_CORS_ORIGINS
    if cleaned == "*":
        return ("*",)
    if cleaned.startswith("[") and cleaned.endswith("]"):
        cleaned = cleaned[1:-1]
    parts = [item.strip().strip('"').strip("'") for item in cleaned.split(",") if item.strip()]
    return tuple(parts) if parts else _DEFAULT_CORS_ORIGINS


class SanadSettings(BaseSettings):
    model_config = SettingsConfigDict(
        env_file=(
            ".env",
            str(_BACKEND_DIR / ".env"),
            str(_REPO_ROOT / ".env"),
        ),
        env_file_encoding="utf-8",
        extra="ignore",
        case_sensitive=False,
    )

    # 1. General Application Settings
    PROJECT_NAME: str = "SANAD Healthcare & Emergency API"
    VERSION: str = "2.5.0-Audited"
    API_V1_PREFIX: str = "/api/v1"
    SANAD_ENV: str = "development"  # development | staging | production
    TZ: str = "Africa/Cairo"
    SANAD_USE_LIVE_DB: str = "1"
    SANAD_USE_LIVE_REDIS: str = "1"
    SANAD_USE_LIVE_AI: str = "1"
    SANAD_USE_LIVE_S3: str = "1"
    SANAD_USE_LIVE_LIVEKIT: str = "1"
    CORS_ALLOWED_ORIGINS_RAW: str = Field(
        default="",
        validation_alias=AliasChoices("CORS_ALLOWED_ORIGINS", "CORS_ORIGINS"),
    )

    # 2. PostgreSQL 16 Database (AWS RDS eu-north-1)
    POSTGRES_HOST: str = "sanad-postgres"
    POSTGRES_PORT: int = 5432
    POSTGRES_DB: str = "sanad_prod"
    POSTGRES_USER: str = "sanad_app"
    POSTGRES_PASSWORD: str = "changeme"
    POSTGRES_SSL_MODE: str = "prefer"
    DATABASE_URL_OVERRIDE: str = Field(default="", validation_alias="DATABASE_URL")

    # 3. Redis 7.4 (Cloud / Docker)
    REDIS_HOST: str = "localhost"
    REDIS_PORT: int = 6379
    REDIS_PASSWORD: str = ""
    REDIS_SSL: bool = False
    REDIS_URL_ENV: str = Field(default="", validation_alias="REDIS_URL")
    CELERY_BROKER_URL: Optional[str] = None
    CELERY_RESULT_BACKEND: Optional[str] = None

    # 4. Field Encryption (AES-256-GCM), JWT (RS256) & Hardware Auth
    PHI_AES256_MASTER_KEY_BASE64: str = ""
    JWT_DEV_SECRET: str = "sanad-v25-audited-dev-hmac-secret-32b"
    JWT_PRIVATE_KEY_PATH: str = "infra/certs/jwt_rs256_private.pem"
    JWT_PUBLIC_KEY_PATH: str = "infra/certs/jwt_rs256_public.pem"
    JWT_ALGORITHM: str = "RS256"
    ACCESS_TOKEN_EXPIRE_MINUTES: int = 15
    REFRESH_TOKEN_EXPIRE_DAYS: int = 30

    # 5. Amazon S3 Storage (eu-north-1) with optional MinIO fallback
    AWS_PROFILE: str = "sanad-prod"
    AWS_REGION: str = "eu-north-1"
    AWS_ACCESS_KEY_ID: str = ""
    AWS_SECRET_ACCESS_KEY: str = ""
    S3_ENDPOINT_URL: Optional[str] = None
    S3_ACCESS_KEY: str = ""
    S3_SECRET_KEY: str = ""
    S3_USE_SSL: bool = True

    S3_BUCKET_PRESCRIPTIONS: str = "sanad-prescriptions-2026"
    S3_BUCKET_SOS_RECORDINGS: str = "sanad-voice-notes-2026"
    S3_BUCKET_VOICE_NOTES: str = "sanad-voice-notes-2026"
    S3_BUCKET_CLINICAL_UPLOADS: str = "sanad-medical-reports-2026"
    S3_BUCKET_CERTIFICATES: str = "sanad-medical-reports-2026"
    S3_BUCKET_DOCTOR_CERTS: str = "sanad-medical-reports-2026"
    S3_BUCKET_AVATARS: str = "sanad-avatars-2026"
    S3_BUCKET_BACKUPS: str = "sanad-backups-2026"

    MINIO_ENDPOINT: str = Field(
        default="http://sanad-minio:9000",
        validation_alias=AliasChoices("MINIO_ENDPOINT", "MINIO_ENDPOINT_URL"),
    )
    MINIO_PUBLIC_ENDPOINT_URL: str = "http://localhost:9000"
    MINIO_ROOT_USER: str = ""
    MINIO_ROOT_PASSWORD: str = ""
    MINIO_BUCKET_CLINICAL: str = ""
    MINIO_BUCKET_PRESCRIPTIONS: str = ""
    MINIO_BUCKET_CERTIFICATES: str = ""
    MINIO_BUCKET_SOS: str = ""

    # 6. External AI Engine (Google Colab Tunnel or Local GPU)
    AI_ENGINE_URL: str = Field(
        default="http://localhost:8082",
        validation_alias=AliasChoices("AI_ENGINE_URL", "AI_ENGINE_BASE_URL", "AI_ENGINE_INTERNAL_URL"),
    )
    AI_ENGINE_API_KEY: str = ""
    VLLM_OCR_URL: str = Field(
        default="http://localhost:8081/v1",
        validation_alias=AliasChoices("VLLM_OCR_URL", "VLLM_OCR_BASE_URL"),
    )

    # 7. LiveKit WebRTC, Firebase & SMS Gateways
    LIVEKIT_URL: str = "ws://sanad-livekit:7880"
    LIVEKIT_WS_URL: str = Field(
        default="ws://localhost:7880",
        validation_alias=AliasChoices("LIVEKIT_WS_URL", "LIVEKIT_PUBLIC_WS_URL"),
    )
    LIVEKIT_API_KEY: str = "APISanadLiveKitProdKey"
    LIVEKIT_API_SECRET: str = "CHANGE_ME_LIVEKIT_32_CHAR_SECRET"

    FIREBASE_PROJECT_ID: str = "sanad-29ff5"
    FIREBASE_CREDENTIALS_PATH: str = "infra/certs/sanad-29ff5-firebase-adminsdk-fbsvc-c7609693c3.json"

    VICTORYLINK_USERNAME: str = ""
    VICTORYLINK_PASSWORD: str = ""
    VICTORYLINK_SENDER_ID: str = "SANAD-EG"
    TWILIO_ACCOUNT_SID: str = ""
    TWILIO_AUTH_TOKEN: str = ""
    TWILIO_FROM_NUMBER: str = ""
    OTP_ENABLED: bool = True

    # 8. Strict Security TTL Constants
    s3_presign_ttl_seconds: int = 300
    qr_token_ttl_seconds: int = 300
    biometric_nonce_ttl_seconds: int = 60
    sms_primary_timeout_seconds: float = 8.0

    @field_validator("S3_ENDPOINT_URL", mode="before")
    @classmethod
    def _empty_str_to_none(cls, v: object) -> object:
        if isinstance(v, str) and not v.strip():
            return None
        return v

    # ---- Database URLs ----
    @property
    def ASYNC_DATABASE_URL(self) -> str:
        if self.POSTGRES_HOST and self.POSTGRES_HOST != "sanad-postgres":
            encoded_pwd = quote_plus(self.POSTGRES_PASSWORD or "")
            return (
                f"postgresql+asyncpg://{self.POSTGRES_USER}:{encoded_pwd}"
                f"@{self.POSTGRES_HOST}:{self.POSTGRES_PORT}/{self.POSTGRES_DB}"
            )
        if self.DATABASE_URL_OVERRIDE:
            return self.DATABASE_URL_OVERRIDE
        encoded_pwd = quote_plus(self.POSTGRES_PASSWORD or "")
        return (
            f"postgresql+asyncpg://{self.POSTGRES_USER}:{encoded_pwd}"
            f"@{self.POSTGRES_HOST}:{self.POSTGRES_PORT}/{self.POSTGRES_DB}"
        )

    @property
    def SYNC_DATABASE_URL(self) -> str:
        async_url = self.ASYNC_DATABASE_URL
        if "+asyncpg://" in async_url:
            return async_url.replace("+asyncpg://", "+psycopg2://", 1)
        return async_url

    @property
    def DATABASE_URL(self) -> str:
        return self.ASYNC_DATABASE_URL

    @property
    def database_url(self) -> str:
        return self.ASYNC_DATABASE_URL

    # ---- Redis & Celery URLs ----
    @property
    def effective_redis_url(self) -> str:
        if self.REDIS_URL_ENV:
            return self.REDIS_URL_ENV
        scheme = "rediss" if self.REDIS_SSL else "redis"
        pwd_part = f":{quote_plus(self.REDIS_PASSWORD)}@" if self.REDIS_PASSWORD else ""
        return f"{scheme}://{pwd_part}{self.REDIS_HOST}:{self.REDIS_PORT}/0"

    @property
    def REDIS_URL(self) -> str:
        return self.effective_redis_url

    @property
    def redis_url(self) -> str:
        return self.effective_redis_url

    # ---- Backwards-Compatible Snake-Case Accessors for Existing Routers & Services ----
    @property
    def app_name(self) -> str:
        return self.PROJECT_NAME

    @property
    def version(self) -> str:
        return self.VERSION

    @property
    def timezone_iana(self) -> str:
        return self.TZ

    @property
    def sanad_env(self) -> str:
        return self.SANAD_ENV

    @property
    def is_production(self) -> bool:
        return self.SANAD_ENV.strip().lower() == "production"

    @property
    def cors_allowed_origins(self) -> tuple[str, ...]:
        return _parse_origins_value(self.CORS_ALLOWED_ORIGINS_RAW)

    @property
    def CORS_ALLOWED_ORIGINS(self) -> list[str]:
        return list(self.cors_allowed_origins)

    @property
    def CORS_ORIGINS(self) -> list[str]:
        return list(self.cors_allowed_origins)

    @property
    def ai_engine_url(self) -> str:
        return self.AI_ENGINE_URL

    @property
    def AI_ENGINE_INTERNAL_URL(self) -> str:
        return self.AI_ENGINE_URL

    @property
    def ai_engine_api_key(self) -> str:
        return self.AI_ENGINE_API_KEY

    @property
    def vllm_ocr_url(self) -> str:
        return self.VLLM_OCR_URL

    @property
    def livekit_url(self) -> str:
        return self.LIVEKIT_URL

    @property
    def livekit_ws_url(self) -> str:
        return self.LIVEKIT_WS_URL

    @property
    def LIVEKIT_PUBLIC_WS_URL(self) -> str:
        return self.LIVEKIT_WS_URL

    @property
    def livekit_api_key(self) -> str:
        return self.LIVEKIT_API_KEY

    @property
    def livekit_api_secret(self) -> str:
        return self.LIVEKIT_API_SECRET

    @property
    def firebase_project_id(self) -> str:
        return self.FIREBASE_PROJECT_ID

    @property
    def firebase_credentials_path(self) -> str:
        return _resolve_project_file(self.FIREBASE_CREDENTIALS_PATH)

    @property
    def phi_aes256_master_key_base64(self) -> str:
        return self.PHI_AES256_MASTER_KEY_BASE64

    @property
    def jwt_secret_fallback(self) -> str:
        return self.JWT_DEV_SECRET

    @property
    def jwt_private_key_path(self) -> str:
        return _resolve_project_file(self.JWT_PRIVATE_KEY_PATH)

    @property
    def jwt_public_key_path(self) -> str:
        return _resolve_project_file(self.JWT_PUBLIC_KEY_PATH)

    # ---- S3 / MinIO Unified Accessors ----
    @property
    def aws_region(self) -> str:
        return self.AWS_REGION

    @property
    def effective_s3_access_key(self) -> str:
        return self.AWS_ACCESS_KEY_ID or self.S3_ACCESS_KEY or self.MINIO_ROOT_USER

    @property
    def effective_s3_secret_key(self) -> str:
        return self.AWS_SECRET_ACCESS_KEY or self.S3_SECRET_KEY or self.MINIO_ROOT_PASSWORD

    @property
    def effective_s3_endpoint_url(self) -> str | None:
        if self.S3_ENDPOINT_URL:
            return self.S3_ENDPOINT_URL
        if self.AWS_ACCESS_KEY_ID or self.S3_ACCESS_KEY:
            return None  # Native Amazon S3 (virtual-hosted addressing in AWS_REGION)
        return self.MINIO_ENDPOINT or None

    @property
    def minio_endpoint(self) -> str:
        return self.effective_s3_endpoint_url or f"https://s3.{self.AWS_REGION}.amazonaws.com"

    @property
    def minio_public_endpoint(self) -> str:
        if self.effective_s3_endpoint_url is None:
            return f"https://s3.{self.AWS_REGION}.amazonaws.com"
        return self.MINIO_PUBLIC_ENDPOINT_URL

    @property
    def minio_root_user(self) -> str:
        return self.effective_s3_access_key

    @property
    def minio_root_password(self) -> str:
        return self.effective_s3_secret_key

    @property
    def minio_bucket_clinical(self) -> str:
        return self.MINIO_BUCKET_CLINICAL or self.S3_BUCKET_CLINICAL_UPLOADS

    @property
    def minio_bucket_prescriptions(self) -> str:
        return self.MINIO_BUCKET_PRESCRIPTIONS or self.S3_BUCKET_PRESCRIPTIONS

    @property
    def minio_bucket_certificates(self) -> str:
        return self.MINIO_BUCKET_CERTIFICATES or self.S3_BUCKET_CERTIFICATES

    @property
    def minio_bucket_sos(self) -> str:
        return self.MINIO_BUCKET_SOS or self.S3_BUCKET_SOS_RECORDINGS

    def validate_production_secrets(self) -> None:
        """Fail-closed cryptographic & production readiness gate executed at startup."""
        if not self.is_production:
            return
        missing: list[str] = []

        raw_b64 = (self.PHI_AES256_MASTER_KEY_BASE64 or "").strip()
        if not raw_b64 or raw_b64.startswith("CHANGE_ME"):
            missing.append("PHI_AES256_MASTER_KEY_BASE64")
        else:
            try:
                if len(base64.b64decode(raw_b64)) != 32:
                    missing.append("PHI_AES256_MASTER_KEY_BASE64 (must decode to 32 bytes)")
            except Exception:
                missing.append("PHI_AES256_MASTER_KEY_BASE64 (invalid base64)")

        if not self.LIVEKIT_API_SECRET.strip() or self.LIVEKIT_API_SECRET.startswith("CHANGE_ME"):
            missing.append("LIVEKIT_API_SECRET")

        priv_path = self.jwt_private_key_path
        pub_path = self.jwt_public_key_path
        if not priv_path or not os.path.isfile(priv_path):
            missing.append("JWT_PRIVATE_KEY_PATH (existing RS256 PEM file)")
        if not pub_path or not os.path.isfile(pub_path):
            missing.append("JWT_PUBLIC_KEY_PATH (existing RS256 PEM file)")

        if not self.AI_ENGINE_API_KEY.strip() or self.AI_ENGINE_API_KEY.startswith("CHANGE_ME"):
            missing.append("AI_ENGINE_API_KEY")

        if missing:
            raise RuntimeError(f"PRODUCTION_CONFIGURATION_INCOMPLETE: {', '.join(missing)}")


Settings = SanadSettings
settings = SanadSettings()
