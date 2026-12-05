"""Cross-platform TLS + JWT RS256 keypair + strong local `.env` generator for SANAD."""

from __future__ import annotations

import base64
import datetime
import ipaddress
import os
import secrets
from pathlib import Path

from cryptography import x509
from cryptography.hazmat.primitives import hashes, serialization
from cryptography.hazmat.primitives.asymmetric import rsa
from cryptography.x509.oid import NameOID


def ensure_dev_certs_and_env(repo_root: Path | None = None) -> tuple[Path, Path]:
    root = repo_root or Path(__file__).resolve().parents[2]
    cert_dir = root / "infra" / "certs"
    cert_dir.mkdir(parents=True, exist_ok=True)

    privkey_path = cert_dir / "privkey.pem"
    fullchain_path = cert_dir / "fullchain.pem"
    if not privkey_path.exists() or not fullchain_path.exists():
        tls_key = rsa.generate_private_key(public_exponent=65537, key_size=2048)
        subject = issuer = x509.Name(
            [
                x509.NameAttribute(NameOID.COUNTRY_NAME, "EG"),
                x509.NameAttribute(NameOID.ORGANIZATION_NAME, "SANAD Healthcare"),
                x509.NameAttribute(NameOID.COMMON_NAME, "api.sanad.health"),
            ]
        )
        now = datetime.datetime.now(datetime.timezone.utc)
        san = x509.SubjectAlternativeName(
            [
                x509.DNSName("api.sanad.health"),
                x509.DNSName("portal.sanad.health"),
                x509.DNSName("rtc.sanad.health"),
                x509.DNSName("turn.sanad.health"),
                x509.DNSName("localhost"),
                x509.IPAddress(ipaddress.ip_address("127.0.0.1")),
            ]
        )
        cert = (
            x509.CertificateBuilder()
            .subject_name(subject)
            .issuer_name(issuer)
            .public_key(tls_key.public_key())
            .serial_number(x509.random_serial_number())
            .not_valid_before(now - datetime.timedelta(minutes=5))
            .not_valid_after(now + datetime.timedelta(days=365))
            .add_extension(san, critical=False)
            .sign(tls_key, hashes.SHA256())
        )
        privkey_path.write_bytes(
            tls_key.private_bytes(
                encoding=serialization.Encoding.PEM,
                format=serialization.PrivateFormat.PKCS8,
                encryption_algorithm=serialization.NoEncryption(),
            )
        )
        fullchain_path.write_bytes(cert.public_bytes(serialization.Encoding.PEM))

    jwt_priv_path = cert_dir / "jwt_rs256_private.pem"
    jwt_pub_path = cert_dir / "jwt_rs256_public.pem"
    if not jwt_priv_path.exists() or not jwt_pub_path.exists():
        jwt_key = rsa.generate_private_key(public_exponent=65537, key_size=2048)
        jwt_priv_path.write_bytes(
            jwt_key.private_bytes(
                encoding=serialization.Encoding.PEM,
                format=serialization.PrivateFormat.PKCS8,
                encryption_algorithm=serialization.NoEncryption(),
            )
        )
        jwt_pub_path.write_bytes(
            jwt_key.public_key().public_bytes(
                encoding=serialization.Encoding.PEM,
                format=serialization.PublicFormat.SubjectPublicKeyInfo,
            )
        )

    for p in (privkey_path, fullchain_path, jwt_priv_path, jwt_pub_path):
        try:
            os.chmod(p, 0o644)
        except OSError:
            pass

    env_path = root / ".env"
    if not env_path.exists():
        db_pw = secrets.token_urlsafe(24)
        redis_pw = secrets.token_urlsafe(24)
        minio_pw = secrets.token_urlsafe(24)
        lk_secret = secrets.token_urlsafe(32)
        aes_key = base64.b64encode(secrets.token_bytes(32)).decode("ascii")
        ai_key = secrets.token_urlsafe(24)
        env_path.write_text(
            "\n".join(
                [
                    "# Auto-generated local SANAD environment (excluded via .gitignore)",
                    "SANAD_ENV=development",
                    "SANAD_USE_LIVE_DB=1",
                    "SANAD_USE_LIVE_REDIS=1",
                    "SANAD_USE_LIVE_S3=1",
                    "SANAD_USE_LIVE_LIVEKIT=1",
                    "POSTGRES_DB=sanad_prod",
                    "POSTGRES_USER=sanad_app",
                    f"POSTGRES_PASSWORD={db_pw}",
                    f"DATABASE_URL=postgresql+asyncpg://sanad_app:{db_pw}@sanad-postgres:5432/sanad_prod",
                    f"REDIS_PASSWORD={redis_pw}",
                    f"REDIS_URL=redis://:{redis_pw}@sanad-redis:6379/0",
                    "JWT_PRIVATE_KEY_PATH=/app/certs/jwt_rs256_private.pem",
                    "JWT_PUBLIC_KEY_PATH=/app/certs/jwt_rs256_public.pem",
                    f"PHI_AES256_MASTER_KEY_BASE64={aes_key}",
                    "MINIO_ENDPOINT_URL=http://sanad-minio:9000",
                    "MINIO_PUBLIC_ENDPOINT_URL=http://localhost:9000",
                    "MINIO_ROOT_USER=sanad_minio_admin",
                    f"MINIO_ROOT_PASSWORD={minio_pw}",
                    "MINIO_BUCKET_CLINICAL=sanad-clinical-uploads",
                    "MINIO_BUCKET_PRESCRIPTIONS=sanad-prescriptions",
                    "MINIO_BUCKET_CERTIFICATES=sanad-doctor-certificates",
                    "MINIO_BUCKET_SOS=sanad-sos-recordings",
                    "LIVEKIT_API_KEY=APISanadLiveKitProdKey",
                    f"LIVEKIT_API_SECRET={lk_secret}",
                    "LIVEKIT_URL=http://sanad-livekit:7880",
                    "LIVEKIT_WS_URL=ws://localhost:7880",
                    "FIREBASE_PROJECT_ID=sanad-29ff5",
                    "FIREBASE_CREDENTIALS_PATH=/app/certs/firebase-service-account.json",
                    "# Point this to your Google Colab cloudflared/ngrok HTTPS tunnel URL",
                    "AI_ENGINE_BASE_URL=http://sanad-ai-engine:8082",
                    "VLLM_OCR_BASE_URL=http://sanad-vllm-ocr:8081/v1",
                    f"AI_ENGINE_API_KEY={ai_key}",
                    "SANAD_DRUG_CATALOG_DB=/app/assets/data/egyptian_drugs_atc_fts.db",
                    "",
                ]
            ),
            encoding="utf-8",
        )
    return cert_dir, env_path


if __name__ == "__main__":
    cdir, epath = ensure_dev_certs_and_env()
    print(f"READY certs={cdir} env={epath}")
