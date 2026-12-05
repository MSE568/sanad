"""Security, Argon2id/scrypt Passwords, AES-256-GCM PHI Encryption, RS256/HS256 JWT Claims,
ECDSA SECP256R1 Biometrics, Redis GETDEL Nonces, TOTP 2FA (Redis Replay-Protected),
Signed Single-Use QR Tokens & Fail-Closed ABAC (`SANAD_13`)."""

from __future__ import annotations

import base64
import hashlib
import hmac
import json
import os
import secrets
import struct
import threading
import time
import uuid
from dataclasses import dataclass, field
from pathlib import Path
from typing import Any

from app.core.config import settings


class SecurityViolationError(PermissionError):
    """Raised when ABAC, TOTP 2FA, ECDSA biometric, or single-use nonce invariants fail."""


ABAC_FLAG_ALIASES: dict[str, str] = {
    "can_receive_med_alerts": "can_receive_med_alerts",
    "receive_missed_dose_alerts": "can_receive_med_alerts",
    "can_view_daily_vitals": "can_view_daily_vitals",
    "can_view_vitals": "can_view_daily_vitals",
    "can_receive_sos_alerts": "can_receive_sos_alerts",
    "can_view_location": "can_receive_sos_alerts",
    "can_edit_med_schedule": "can_edit_med_schedule",
    "can_edit_meds": "can_edit_med_schedule",
}


def sanitize_uuid(value: Any, *, field_name: str = "id") -> uuid.UUID:
    try:
        return value if isinstance(value, uuid.UUID) else uuid.UUID(str(value).strip())
    except Exception as exc:
        from app.api.v1._fastapi_compat import HTTPException, status

        raise HTTPException(
            status_code=status.HTTP_400_BAD_REQUEST,
            detail=f"INVALID_UUID:{field_name}",
        ) from exc


# ---------------------------------------------------------------------------
# AES-256-GCM Field-Level Encryption for TOTP Secrets & Sensitive PHI
# ---------------------------------------------------------------------------
def _resolve_aes256_key() -> bytes:
    b64_key = settings.phi_aes256_master_key_base64.strip()
    if b64_key:
        padded = b64_key + "=" * ((4 - len(b64_key) % 4) % 4)
        raw = base64.b64decode(padded)
        if len(raw) == 32:
            return raw
        return hashlib.sha256(raw).digest()
    if settings.is_production:
        raise RuntimeError("PHI_AES256_MASTER_KEY_BASE64 required in production")
    return hashlib.sha256(settings.jwt_secret_fallback.encode("utf-8")).digest()


def encrypt_phi_aes256_gcm(plaintext: str) -> str:
    from cryptography.hazmat.primitives.ciphers.aead import AESGCM

    key = _resolve_aes256_key()
    nonce = secrets.token_bytes(12)
    ct = AESGCM(key).encrypt(nonce, plaintext.encode("utf-8"), b"sanad-phi-v1")
    return "encv1:" + base64.urlsafe_b64encode(nonce + ct).decode("ascii")


def decrypt_phi_aes256_gcm(stored_value: str | None) -> str | None:
    if not stored_value:
        return None
    if not stored_value.startswith("encv1:"):
        # Legacy unencrypted secret (migration compatibility)
        return stored_value
    from cryptography.hazmat.primitives.ciphers.aead import AESGCM

    key = _resolve_aes256_key()
    blob = base64.urlsafe_b64decode(stored_value[len("encv1:") :].encode("ascii"))
    nonce, ct = blob[:12], blob[12:]
    return AESGCM(key).decrypt(nonce, ct, b"sanad-phi-v1").decode("utf-8")


# ---------------------------------------------------------------------------
# Password Hashing (Argon2id primary, stdlib scrypt fallback)
# ---------------------------------------------------------------------------
def hash_password(plain_password: str) -> str:
    if not plain_password or len(plain_password) < 6:
        raise ValueError("PASSWORD_TOO_SHORT")
    try:
        from argon2 import PasswordHasher

        return PasswordHasher().hash(plain_password)
    except ImportError:
        salt = secrets.token_bytes(16)
        dk = hashlib.scrypt(plain_password.encode("utf-8"), salt=salt, n=2**14, r=8, p=1, dklen=32)
        return f"scrypt${base64.urlsafe_b64encode(salt).decode('ascii')}${base64.urlsafe_b64encode(dk).decode('ascii')}"


def verify_password(plain_password: str, stored_hash: str | None) -> bool:
    if not plain_password or not stored_hash:
        return False
    if stored_hash.startswith("$argon2"):
        try:
            from argon2 import PasswordHasher

            return bool(PasswordHasher().verify(stored_hash, plain_password))
        except Exception:
            return False
    if stored_hash.startswith("scrypt$"):
        parts = stored_hash.split("$")
        if len(parts) != 3:
            return False
        try:
            salt = base64.urlsafe_b64decode(parts[1].encode("ascii"))
            expected_dk = base64.urlsafe_b64decode(parts[2].encode("ascii"))
            actual_dk = hashlib.scrypt(
                plain_password.encode("utf-8"), salt=salt, n=2**14, r=8, p=1, dklen=len(expected_dk)
            )
            return hmac.compare_digest(actual_dk, expected_dk)
        except Exception:
            return False
    return False


# ---------------------------------------------------------------------------
# Hardware-Backed ECDSA SECP256R1 Biometric Signature Verification
# ---------------------------------------------------------------------------
def verify_ecdsa_p256_signature(
    *,
    public_key_pem_or_b64: str,
    challenge_nonce: str,
    signature_b64: str,
) -> bool:
    """Verifies an Android Keystore / iOS Secure Enclave ECDSA P-256 (SECP256R1) SHA-256 signature."""
    if not public_key_pem_or_b64 or not challenge_nonce or not signature_b64:
        return False
    try:
        from cryptography.hazmat.primitives import hashes, serialization
        from cryptography.hazmat.primitives.asymmetric import ec, utils

        raw_key = public_key_pem_or_b64.strip()
        if raw_key.startswith("-----BEGIN"):
            pub_key = serialization.load_pem_public_key(raw_key.encode("utf-8"))
        else:
            padded_k = raw_key + "=" * ((4 - len(raw_key) % 4) % 4)
            der_bytes = base64.b64decode(padded_k)
            pub_key = serialization.load_der_public_key(der_bytes)

        if not isinstance(pub_key, ec.EllipticCurvePublicKey) or not isinstance(pub_key.curve, ec.SECP256R1):
            return False

        padded_s = signature_b64.strip() + "=" * ((4 - len(signature_b64.strip()) % 4) % 4)
        sig_bytes = base64.b64decode(padded_s)
        if len(sig_bytes) == 64:
            r = int.from_bytes(sig_bytes[:32], "big")
            s = int.from_bytes(sig_bytes[32:], "big")
            sig_bytes = utils.encode_dss_signature(r, s)

        pub_key.verify(sig_bytes, challenge_nonce.encode("utf-8"), ec.ECDSA(hashes.SHA256()))
        return True
    except Exception:
        return False


# ---------------------------------------------------------------------------
# Single-Use Biometric Nonce Store (Redis GETDEL scoped to user_id + device_id)
# ---------------------------------------------------------------------------
@dataclass
class BiometricNonceStore:
    """Atomic single-use challenge nonce store (Redis GETDEL + bounded in-memory fallback)."""

    _nonces: dict[str, tuple[str, str, float]] = field(default_factory=dict)
    _lock: threading.Lock = field(default_factory=threading.Lock)
    max_entries: int = 10_000

    def _prune_expired_locked(self, now: float) -> None:
        expired = [k for k, (_, _, exp) in self._nonces.items() if exp < now]
        for k in expired:
            self._nonces.pop(k, None)
        while len(self._nonces) >= self.max_entries:
            oldest_key = next(iter(self._nonces))
            self._nonces.pop(oldest_key, None)

    def issue_nonce(self, user_id: str, ttl_seconds: int = 60, device_id: str = "primary-device") -> str:
        nonce = secrets.token_urlsafe(32)
        now = time.time()
        with self._lock:
            self._prune_expired_locked(now)
            self._nonces[nonce] = (user_id, device_id, now + ttl_seconds)
        return nonce

    def consume_once(self, nonce: str, expected_user_id: str, expected_device_id: str | None = None) -> bool:
        if not nonce:
            raise SecurityViolationError("BIOMETRIC_NONCE_MISSING_OR_REPLAYED")
        with self._lock:
            record = self._nonces.pop(nonce, None)
        if record is None:
            raise SecurityViolationError("BIOMETRIC_NONCE_MISSING_OR_REPLAYED")
        user_id, dev_id, expires_at = record
        if user_id != expected_user_id or time.time() > expires_at:
            raise SecurityViolationError("BIOMETRIC_NONCE_EXPIRED_OR_USER_MISMATCH")
        if expected_device_id is not None and dev_id != expected_device_id:
            raise SecurityViolationError("BIOMETRIC_NONCE_DEVICE_MISMATCH")
        return True

    async def issue_nonce_redis(
        self,
        redis_client: Any | None,
        device_id: str,
        user_id: str,
        ttl_seconds: int = 60,
    ) -> str:
        nonce = secrets.token_urlsafe(32)
        if redis_client is not None:
            try:
                payload = json.dumps({"user_id": user_id, "device_id": device_id, "nonce": nonce})
                await redis_client.setex(f"bio_challenge:{user_id}:{device_id}", ttl_seconds, payload)
                return nonce
            except Exception as exc:
                if settings.is_production or os.getenv("SANAD_USE_LIVE_REDIS", "0") == "1":
                    raise SecurityViolationError("SECURITY_CACHE_UNAVAILABLE") from exc
        now = time.time()
        with self._lock:
            self._prune_expired_locked(now)
            self._nonces[nonce] = (user_id, device_id, now + ttl_seconds)
        return nonce

    async def consume_once_redis(
        self,
        redis_client: Any | None,
        device_id: str,
        nonce: str,
        expected_user_id: str,
    ) -> bool:
        """Atomic single-use Redis `GETDEL bio_challenge:{user_id}:{device_id}` consumption (fail-closed)."""
        if not nonce:
            raise SecurityViolationError("BIOMETRIC_NONCE_MISSING_OR_REPLAYED")
        if redis_client is not None:
            try:
                raw = await redis_client.getdel(f"bio_challenge:{expected_user_id}:{device_id}")
            except Exception as exc:
                raise SecurityViolationError("SECURITY_CACHE_UNAVAILABLE") from exc
            if raw is None:
                raise SecurityViolationError("BIOMETRIC_NONCE_MISSING_OR_REPLAYED")
            parsed = json.loads(raw)
            if (
                parsed.get("user_id") != expected_user_id
                or parsed.get("device_id", device_id) != device_id
                or parsed.get("nonce") != nonce
            ):
                raise SecurityViolationError("BIOMETRIC_NONCE_EXPIRED_OR_USER_MISMATCH")
            return True
        return self.consume_once(nonce=nonce, expected_user_id=expected_user_id, expected_device_id=device_id)


biometric_nonce_store = BiometricNonceStore()


# ---------------------------------------------------------------------------
# RFC 6238 TOTP 2FA with Redis Multi-Worker Step Replay Protection
# ---------------------------------------------------------------------------
_totp_replay_lock = threading.Lock()
_totp_last_used_step: dict[str, int] = {}

_TOTP_STEP_LUA = """
local key = KEYS[1]
local step = tonumber(ARGV[1])
local ttl = tonumber(ARGV[2])
local prev = tonumber(redis.call('GET', key) or '-1')
if step <= prev then
    return 0
end
redis.call('SET', key, tostring(step), 'EX', ttl)
return 1
"""


def compute_totp_6digit(base32_secret: str, timestamp: float | None = None) -> str:
    """RFC 6238 30-second TOTP generator/verifier for Admin & Doctor 2FA."""
    ts = int(time.time() if timestamp is None else timestamp)
    counter = ts // 30
    cleaned = base32_secret.strip().replace(" ", "").upper()
    padded = cleaned + "=" * ((8 - len(cleaned) % 8) % 8)
    key = base64.b32decode(padded, casefold=True)
    msg = struct.pack(">Q", counter)
    digest = hmac.new(key, msg, hashlib.sha1).digest()
    offset = digest[-1] & 0x0F
    code_int = (struct.unpack(">I", digest[offset : offset + 4])[0] & 0x7FFFFFFF) % 1_000_000
    return f"{code_int:06d}"


def verify_totp_6digit(
    base32_secret: str,
    provided_code: str,
    *,
    user_id: str | None = None,
    timestamp: float | None = None,
    window: int = 1,
) -> bool:
    code = str(provided_code or "").strip()
    if len(code) != 6 or not code.isdigit():
        return False
    now_ts = int(time.time() if timestamp is None else timestamp)
    current_step = now_ts // 30
    for delta in range(-window, window + 1):
        step_ts = (current_step + delta) * 30
        expected = compute_totp_6digit(base32_secret, timestamp=float(step_ts))
        if hmac.compare_digest(code, expected):
            matched_step = current_step + delta
            if user_id is not None:
                with _totp_replay_lock:
                    prev_step = _totp_last_used_step.get(user_id)
                    if prev_step is not None and matched_step <= prev_step:
                        return False
                    _totp_last_used_step[user_id] = matched_step
            return True
    return False


async def verify_totp_6digit_async(
    base32_secret: str,
    provided_code: str,
    *,
    user_id: str | None = None,
    redis_client: Any | None = None,
    window: int = 1,
) -> bool:
    code = str(provided_code or "").strip()
    if len(code) != 6 or not code.isdigit():
        return False
    now_ts = int(time.time())
    current_step = now_ts // 30
    for delta in range(-window, window + 1):
        step_ts = (current_step + delta) * 30
        expected = compute_totp_6digit(base32_secret, timestamp=float(step_ts))
        if hmac.compare_digest(code, expected):
            matched_step = current_step + delta
            if user_id is not None and redis_client is not None:
                try:
                    ok = await redis_client.eval(
                        _TOTP_STEP_LUA,
                        1,
                        f"totp_step:{user_id}",
                        str(matched_step),
                        "180",
                    )
                    return int(ok) == 1
                except Exception as exc:
                    raise SecurityViolationError("SECURITY_CACHE_UNAVAILABLE") from exc
            if user_id is not None:
                with _totp_replay_lock:
                    prev_step = _totp_last_used_step.get(user_id)
                    if prev_step is not None and matched_step <= prev_step:
                        return False
                    _totp_last_used_step[user_id] = matched_step
            return True
    return False


def require_admin_totp_amr(jwt_claims: dict[str, Any]) -> None:
    """Enforces `role == ADMIN` AND `amr` containing both `pwd` and `totp`."""
    if jwt_claims.get("role") != "ADMIN":
        raise SecurityViolationError("ADMIN_ROLE_REQUIRED")
    amr = set(jwt_claims.get("amr") or [])
    if not {"pwd", "totp"}.issubset(amr):
        raise SecurityViolationError("ADMIN_TOTP_2FA_AMR_REQUIRED")


def enforce_care_circle_abac(
    *,
    actor_user_id: str,
    actor_role: str,
    target_patient_id: str,
    required_scope: str,
    active_links: dict[tuple[str, str], set[str]],
) -> None:
    canonical_scope = ABAC_FLAG_ALIASES.get(required_scope, required_scope)
    if actor_role == "PATIENT" and actor_user_id == target_patient_id:
        return
    scopes = active_links.get((actor_user_id, target_patient_id))
    if scopes is None:
        raise SecurityViolationError("CARE_CIRCLE_LINK_REVOKED_OR_ABSENT")
    normalized_scopes = {ABAC_FLAG_ALIASES.get(s, s) for s in scopes} | set(scopes)
    if canonical_scope not in normalized_scopes:
        raise SecurityViolationError(f"ABAC_SCOPE_DENIED:{canonical_scope}")


# ---------------------------------------------------------------------------
# RS256 / HS256 JWT Issuance, Verification & Redis Revocation
# ---------------------------------------------------------------------------
def _get_redis_client_if_live() -> Any | None:
    try:
        from app.sockets.realtime_hub import redis_client

        return redis_client
    except Exception:
        return None


_pem_cache_lock = threading.Lock()
_pem_cache: dict[tuple[str, float], str] = {}


def _load_pem_cached(path_str: str | None) -> str | None:
    if not path_str:
        return None
    p = Path(path_str)
    if not p.is_file():
        return None
    mtime = p.stat().st_mtime
    cache_key = (str(p), mtime)
    with _pem_cache_lock:
        cached = _pem_cache.get(cache_key)
        if cached is not None:
            return cached
        content = p.read_text(encoding="utf-8")
        _pem_cache.clear()
        _pem_cache[cache_key] = content
        return content


async def revoke_jwt_jti_async(jti: str | None, ttl_seconds: int = 3600) -> None:
    if not jti:
        return
    r = _get_redis_client_if_live()
    if r is not None:
        try:
            await r.setex(f"revoked_jti:{jti}", max(60, ttl_seconds), "1")
        except Exception:
            pass
    from app.services.runtime_ledger import ledger

    ledger.revoked_access_jtis.add(str(jti))


def issue_dev_or_rs256_jwt(
    *,
    user_id: str,
    role: str,
    amr: list[str] | None = None,
    ttl_seconds: int = 900,
    extra_claims: dict[str, Any] | None = None,
) -> str:
    now = int(time.time())
    claims: dict[str, Any] = {
        "sub": user_id,
        "role": role,
        "amr": amr or ["pwd"],
        "jti": uuid.uuid4().hex,
        "iat": now,
        "exp": now + ttl_seconds,
    }
    if extra_claims:
        claims.update(extra_claims)
    priv_pem = _load_pem_cached(settings.jwt_private_key_path)
    if settings.is_production and priv_pem is None:
        raise SecurityViolationError("RS256_PRIVATE_KEY_REQUIRED_IN_PRODUCTION")
    try:
        import jwt  # PyJWT

        if priv_pem is not None:
            return str(jwt.encode(claims, priv_pem, algorithm="RS256"))
        return str(jwt.encode(claims, settings.jwt_secret_fallback, algorithm="HS256"))
    except ImportError:
        if settings.is_production:
            raise SecurityViolationError("PYJWT_RS256_REQUIRED_IN_PRODUCTION")
        header_b64 = base64.urlsafe_b64encode(b'{"alg":"HS256","typ":"JWT"}').rstrip(b"=").decode()
        payload_b64 = (
            base64.urlsafe_b64encode(json.dumps(claims).encode("utf-8")).rstrip(b"=").decode()
        )
        sig = hmac.new(
            settings.jwt_secret_fallback.encode("utf-8"),
            f"{header_b64}.{payload_b64}".encode("utf-8"),
            hashlib.sha256,
        ).digest()
        sig_b64 = base64.urlsafe_b64encode(sig).rstrip(b"=").decode()
        return f"{header_b64}.{payload_b64}.{sig_b64}"


def verify_jwt_sync(token: str, *, allow_special_purpose: bool = False) -> dict[str, Any]:
    raw = token.removeprefix("Bearer ").strip()
    if not raw:
        raise SecurityViolationError("MISSING_JWT_TOKEN")
    pub_pem = _load_pem_cached(settings.jwt_public_key_path)
    if settings.is_production and pub_pem is None:
        raise SecurityViolationError("RS256_PUBLIC_KEY_REQUIRED_IN_PRODUCTION")
    try:
        import jwt  # PyJWT

        if pub_pem is not None:
            claims = dict(
                jwt.decode(raw, pub_pem, algorithms=["RS256"])
            )
        else:
            claims = dict(jwt.decode(raw, settings.jwt_secret_fallback, algorithms=["HS256"]))
    except ImportError:
        if settings.is_production:
            raise SecurityViolationError("PYJWT_RS256_REQUIRED_IN_PRODUCTION")
        parts = raw.split(".")
        if len(parts) != 3:
            raise SecurityViolationError("MALFORMED_JWT_TOKEN")
        expected_sig = hmac.new(
            settings.jwt_secret_fallback.encode("utf-8"),
            f"{parts[0]}.{parts[1]}".encode("utf-8"),
            hashlib.sha256,
        ).digest()
        expected_b64 = base64.urlsafe_b64encode(expected_sig).rstrip(b"=").decode()
        if not hmac.compare_digest(parts[2], expected_b64):
            raise SecurityViolationError("INVALID_JWT_SIGNATURE")
        padded = parts[1] + "=" * ((4 - len(parts[1]) % 4) % 4)
        claims = json.loads(base64.urlsafe_b64decode(padded).decode("utf-8"))
        if int(claims.get("exp", 0)) < int(time.time()):
            raise SecurityViolationError("EXPIRED_JWT_TOKEN")
    except Exception as exc:
        raise SecurityViolationError(f"JWT_VERIFICATION_FAILED:{exc}") from exc

    if not allow_special_purpose:
        purpose = claims.get("purpose")
        if purpose in ("care_circle_qr", "totp_challenge", "doctor_doc_upload") or "qr" in set(claims.get("amr") or []):
            raise SecurityViolationError("SPECIAL_PURPOSE_TOKEN_NOT_ALLOWED_FOR_BEARER_AUTH")

    from app.services.runtime_ledger import ledger

    jti = claims.get("jti")
    if jti and jti in ledger.revoked_access_jtis:
        raise SecurityViolationError("JWT_TOKEN_REVOKED")
    return dict(claims)


async def decode_and_verify_jwt(
    token: str,
    *,
    allow_totp_challenge: bool = False,
    allow_doctor_doc_upload: bool = False,
) -> dict[str, Any]:
    raw = token.removeprefix("Bearer ").strip()
    claims = verify_jwt_sync(raw, allow_special_purpose=True)
    purpose = claims.get("purpose")
    if purpose == "care_circle_qr" or "qr" in set(claims.get("amr") or []):
        raise SecurityViolationError("QR_TOKEN_CANNOT_AUTHENTICATE_API")
    if purpose == "totp_challenge" and not allow_totp_challenge:
        raise SecurityViolationError("TOTP_2FA_CHALLENGE_COMPLETION_REQUIRED")
    if purpose == "doctor_doc_upload" and not allow_doctor_doc_upload:
        raise SecurityViolationError("DOCTOR_UPLOAD_TOKEN_RESTRICTED_TO_VERIFICATION_UPLOAD")

    jti = claims.get("jti")
    r = _get_redis_client_if_live()
    if jti and r is not None:
        try:
            if await r.exists(f"revoked_jti:{jti}"):
                raise SecurityViolationError("JWT_TOKEN_REVOKED")
        except SecurityViolationError:
            raise
        except Exception as exc:
            raise SecurityViolationError("SECURITY_CACHE_UNAVAILABLE") from exc
    return claims


def issue_care_circle_qr_token(patient_id: str, ttl_seconds: int = 300) -> str:
    return issue_dev_or_rs256_jwt(
        user_id=patient_id,
        role="PATIENT",
        amr=["qr"],
        ttl_seconds=min(ttl_seconds, 300),
        extra_claims={"purpose": "care_circle_qr"},
    )


def verify_and_consume_care_circle_qr_token(qr_token: str) -> str:
    claims = verify_jwt_sync(qr_token, allow_special_purpose=True)
    if claims.get("purpose") != "care_circle_qr":
        raise SecurityViolationError("INVALID_QR_TOKEN_PURPOSE")
    jti = str(claims.get("jti") or "")
    from app.services.runtime_ledger import ledger

    if not jti or jti in ledger.used_qr_jtis:
        raise SecurityViolationError("QR_TOKEN_ALREADY_CONSUMED")
    ledger.used_qr_jtis.add(jti)
    return str(claims["sub"])


async def verify_and_consume_care_circle_qr_token_async(qr_token: str) -> str:
    claims = verify_jwt_sync(qr_token, allow_special_purpose=True)
    if claims.get("purpose") != "care_circle_qr":
        raise SecurityViolationError("INVALID_QR_TOKEN_PURPOSE")
    jti = str(claims.get("jti") or "")
    if not jti:
        raise SecurityViolationError("QR_TOKEN_ALREADY_CONSUMED")

    r = _get_redis_client_if_live()
    if r is not None:
        try:
            was_set = await r.set(f"used_qr_jti:{jti}", "1", ex=360, nx=True)
            if not was_set:
                raise SecurityViolationError("QR_TOKEN_ALREADY_CONSUMED")
            return str(claims["sub"])
        except SecurityViolationError:
            raise
        except Exception as exc:
            raise SecurityViolationError("SECURITY_CACHE_UNAVAILABLE") from exc

    return verify_and_consume_care_circle_qr_token(qr_token)


async def check_active_care_circle_link(
    actor_user_id: str,
    actor_role: str,
    patient_id: str,
    db: Any | None = None,
    required_flag: str | None = None,
) -> bool:
    if actor_role == "PATIENT":
        return actor_user_id == patient_id

    canonical_flag = ABAC_FLAG_ALIASES.get(required_flag, required_flag) if required_flag else None

    if db is not None:
        from sqlalchemy import select
        from app.models.orm_models import CareCircleLink, DoctorProfile

        try:
            p_uuid = uuid.UUID(str(patient_id))
            m_uuid = uuid.UUID(str(actor_user_id))
        except Exception:
            return False

        if actor_role == "DOCTOR":
            doc = (
                await db.execute(select(DoctorProfile).where(DoctorProfile.user_id == m_uuid))
            ).scalar_one_or_none()
            if doc is None or doc.verification_status != "APPROVED":
                return False

        stmt = select(CareCircleLink).where(
            CareCircleLink.patient_id == p_uuid,
            CareCircleLink.member_id == m_uuid,
            CareCircleLink.connection_status == "ACTIVE",
        )
        link = (await db.execute(stmt)).scalar_one_or_none()
        if link is None:
            return False
        if canonical_flag and not bool(getattr(link, canonical_flag, False)):
            return False
        return True

    from app.services.runtime_ledger import ledger

    for link in ledger.care_circle_links.values():
        if (
            str(link.get("patient_id")) == patient_id
            and str(link.get("member_id")) == actor_user_id
            and str(link.get("connection_status")) == "ACTIVE"
        ):
            if canonical_flag and not bool(link.get(canonical_flag, False)):
                return False
            return True
    return False


@dataclass
class AuthenticatedContext:
    user: Any
    token_claims: dict[str, Any]


def _build_ledger_user_adapter(user_dict: dict[str, Any]) -> Any:
    return type(
        "LedgerUser",
        (),
        {
            "id": str(user_dict["id"]),
            "role": str(user_dict.get("role", "PATIENT")),
            "is_active": bool(user_dict.get("is_active", True)),
            "deleted_at": user_dict.get("deleted_at"),
            "admin_totp_secret_enc": user_dict.get("admin_totp_secret"),
            "doctor_profile": type(
                "DocProf",
                (),
                {"verification_status": str(user_dict.get("verification_status", "PENDING_AUDIT"))},
            )()
            if user_dict.get("role") == "DOCTOR"
            else None,
            "caregiver_profile": type("CareProf", (), {})()
            if user_dict.get("role") == "CAREGIVER"
            else None,
            "pharmacy_profile": type(
                "PharmProf",
                (),
                {"verification_status": str(user_dict.get("verification_status", "PENDING_AUDIT"))},
            )()
            if user_dict.get("role") == "PHARMACY"
            else None,
        },
    )()


def _verify_authorization_header(authorization: str | None, *, allow_totp_challenge: bool = False) -> dict[str, Any]:
    from app.api.v1._fastapi_compat import HTTPException, status

    if not authorization or not authorization.startswith("Bearer "):
        raise HTTPException(
            status_code=status.HTTP_401_UNAUTHORIZED,
            detail="MISSING_BEARER_TOKEN",
        )
    try:
        claims = verify_jwt_sync(authorization, allow_special_purpose=True)
        purpose = claims.get("purpose")
        if purpose == "care_circle_qr" or "qr" in set(claims.get("amr") or []):
            raise SecurityViolationError("QR_TOKEN_CANNOT_AUTHENTICATE_API")
        if purpose == "totp_challenge" and not allow_totp_challenge:
            raise SecurityViolationError("TOTP_2FA_CHALLENGE_COMPLETION_REQUIRED")
        return claims
    except SecurityViolationError as exc:
        raise HTTPException(
            status_code=status.HTTP_401_UNAUTHORIZED,
            detail=str(exc),
        ) from exc


try:
    from fastapi import Depends, Header, HTTPException, status
    from sqlalchemy import select
    from sqlalchemy.ext.asyncio import AsyncSession
    from sqlalchemy.orm import selectinload

    from app.database import get_async_db

    async def verify_jwt_access_token_claims(
        authorization: str | None = Header(default=None),
    ) -> dict[str, Any]:
        if not authorization or not authorization.startswith("Bearer "):
            raise HTTPException(status_code=status.HTTP_401_UNAUTHORIZED, detail="MISSING_BEARER_TOKEN")
        try:
            return await decode_and_verify_jwt(authorization, allow_totp_challenge=False)
        except SecurityViolationError as exc:
            raise HTTPException(status_code=status.HTTP_401_UNAUTHORIZED, detail=str(exc)) from exc

    async def verify_jwt_totp_stage_claims(
        authorization: str | None = Header(default=None),
    ) -> dict[str, Any]:
        if not authorization or not authorization.startswith("Bearer "):
            raise HTTPException(status_code=status.HTTP_401_UNAUTHORIZED, detail="MISSING_BEARER_TOKEN")
        try:
            return await decode_and_verify_jwt(authorization, allow_totp_challenge=True)
        except SecurityViolationError as exc:
            raise HTTPException(status_code=status.HTTP_401_UNAUTHORIZED, detail=str(exc)) from exc

    async def _load_auth_ctx(token_claims: dict[str, Any], db: AsyncSession | None) -> AuthenticatedContext:
        if db is None:
            if os.getenv("SANAD_USE_LIVE_DB", "1") != "0":
                raise HTTPException(
                    status_code=status.HTTP_503_SERVICE_UNAVAILABLE,
                    detail="DATABASE_SESSION_REQUIRED",
                )
            from app.services.runtime_ledger import ledger

            user_dict = ledger.users.get(str(token_claims["sub"]))
            if (
                user_dict is None
                or not bool(user_dict.get("is_active", True))
                or user_dict.get("deleted_at") is not None
            ):
                raise HTTPException(status_code=status.HTTP_401_UNAUTHORIZED, detail="UNAUTHORIZED_USER")
            return AuthenticatedContext(user=_build_ledger_user_adapter(user_dict), token_claims=token_claims)

        from app.models.orm_models import User

        uid = sanitize_uuid(token_claims["sub"], field_name="sub")
        stmt = (
            select(User)
            .options(
                selectinload(User.doctor_profile),
                selectinload(User.caregiver_profile),
                selectinload(User.pharmacy_profile),
                selectinload(User.patient_profile),
            )
            .where(User.id == uid, User.deleted_at.is_(None), User.is_active.is_(True))
        )
        user = (await db.execute(stmt)).scalar_one_or_none()
        if not user:
            raise HTTPException(status_code=status.HTTP_401_UNAUTHORIZED, detail="UNAUTHORIZED_USER")
        return AuthenticatedContext(user=user, token_claims=token_claims)

    async def get_authenticated_context(
        token_claims: dict[str, Any] = Depends(verify_jwt_access_token_claims),
        db: AsyncSession | None = Depends(get_async_db),
    ) -> AuthenticatedContext:
        return await _load_auth_ctx(token_claims, db)

    async def get_totp_stage_context(
        token_claims: dict[str, Any] = Depends(verify_jwt_totp_stage_claims),
        db: AsyncSession | None = Depends(get_async_db),
    ) -> AuthenticatedContext:
        return await _load_auth_ctx(token_claims, db)

    async def verify_jwt_doctor_upload_claims(
        authorization: str | None = Header(default=None),
    ) -> dict[str, Any]:
        if not authorization or not authorization.startswith("Bearer "):
            raise HTTPException(status_code=status.HTTP_401_UNAUTHORIZED, detail="MISSING_BEARER_TOKEN")
        try:
            return await decode_and_verify_jwt(authorization, allow_doctor_doc_upload=True)
        except SecurityViolationError as exc:
            raise HTTPException(status_code=status.HTTP_401_UNAUTHORIZED, detail=str(exc)) from exc

    async def get_doctor_doc_upload_context(
        token_claims: dict[str, Any] = Depends(verify_jwt_doctor_upload_claims),
        db: AsyncSession | None = Depends(get_async_db),
    ) -> AuthenticatedContext:
        return await _load_auth_ctx(token_claims, db)

    class RequireCareCirclePermission:
        """Fail-Closed FastAPI ABAC + TOTP 2FA Guard."""

        def __init__(
            self,
            required_flag: str | None = None,
            allow_admin: bool = False,
            allow_pharmacy: bool = False,
            require_totp_2fa: bool = False,
        ) -> None:
            self.required_flag = (
                ABAC_FLAG_ALIASES.get(required_flag, required_flag) if required_flag else None
            )
            self.allow_admin = allow_admin
            self.allow_pharmacy = allow_pharmacy
            self.require_totp_2fa = require_totp_2fa

        async def __call__(
            self,
            x_active_patient_id: str | None = Header(default=None),
            ctx: AuthenticatedContext = Depends(get_authenticated_context),
            db: AsyncSession | None = Depends(get_async_db),
        ) -> str:
            current_user = ctx.user
            claims = ctx.token_claims

            if current_user.role == "ADMIN":
                if not self.allow_admin:
                    raise HTTPException(
                        status_code=status.HTTP_403_FORBIDDEN,
                        detail="ADMIN_NOT_PERMITTED_ON_CLINICAL_ROUTE",
                    )
                if not current_user.admin_totp_secret_enc or "totp" not in claims.get("amr", []):
                    raise HTTPException(status_code=status.HTTP_403_FORBIDDEN, detail="ADMIN_TOTP_2FA_REQUIRED")
                return str(sanitize_uuid(x_active_patient_id, field_name="x_active_patient_id")) if x_active_patient_id else str(current_user.id)

            if current_user.role == "PHARMACY":
                if (
                    not self.allow_pharmacy
                    or not current_user.pharmacy_profile
                    or current_user.pharmacy_profile.verification_status != "APPROVED"
                ):
                    raise HTTPException(status_code=status.HTTP_403_FORBIDDEN, detail="PHARMACY_NOT_AUTHORIZED")
                if x_active_patient_id:
                    return str(sanitize_uuid(x_active_patient_id, field_name="x_active_patient_id"))
                return str(current_user.id)

            if current_user.role == "PATIENT":
                if x_active_patient_id and str(x_active_patient_id) != str(current_user.id):
                    raise HTTPException(
                        status_code=status.HTTP_403_FORBIDDEN,
                        detail="PATIENT_CANNOT_ACCESS_OTHER_PATIENT",
                    )
                return str(current_user.id)

            if current_user.role == "DOCTOR":
                if (
                    current_user.doctor_profile is None
                    or current_user.doctor_profile.verification_status != "APPROVED"
                ):
                    raise HTTPException(
                        status_code=status.HTTP_403_FORBIDDEN,
                        detail="DOCTOR_PENDING_SYNDICATE_AUDIT: حسابك قيد مراجعة وتدقيق المؤهل العلمي",
                    )
                if self.require_totp_2fa and (
                    not current_user.admin_totp_secret_enc or "totp" not in claims.get("amr", [])
                ):
                    raise HTTPException(status_code=status.HTTP_403_FORBIDDEN, detail="DOCTOR_TOTP_2FA_REQUIRED")

            if not x_active_patient_id:
                raise HTTPException(status_code=status.HTTP_400_BAD_REQUEST, detail="MISSING_ACTIVE_PATIENT_ID_HEADER")
            pid = str(sanitize_uuid(x_active_patient_id, field_name="x_active_patient_id"))

            allowed = await check_active_care_circle_link(
                actor_user_id=str(current_user.id),
                actor_role=str(current_user.role),
                patient_id=pid,
                db=db,
                required_flag=self.required_flag,
            )
            if not allowed:
                raise HTTPException(
                    status_code=status.HTTP_403_FORBIDDEN,
                    detail=(
                        f"FORBIDDEN_ABAC_PERMISSION: تفتقر لصلاحية ({self.required_flag})"
                        if self.required_flag
                        else "FORBIDDEN_ABAC_NO_ACTIVE_LINK"
                    ),
                )
            return pid

    class RequireRole:
        """Role + optional TOTP 2FA guard for Admin, Pharmacy, Doctor, or Patient-only endpoints."""

        def __init__(self, allowed_roles: tuple[str, ...], require_totp_2fa: bool = False) -> None:
            self.allowed_roles = set(allowed_roles)
            self.require_totp_2fa = require_totp_2fa

        async def __call__(self, ctx: AuthenticatedContext = Depends(get_authenticated_context)) -> AuthenticatedContext:
            user = ctx.user
            claims = ctx.token_claims
            if user.role not in self.allowed_roles:
                raise HTTPException(status_code=status.HTTP_403_FORBIDDEN, detail=f"ROLE_NOT_ALLOWED:{user.role}")
            if user.role == "ADMIN":
                try:
                    require_admin_totp_amr(claims)
                except SecurityViolationError as exc:
                    raise HTTPException(status_code=status.HTTP_403_FORBIDDEN, detail=str(exc)) from exc
                if not user.admin_totp_secret_enc:
                    raise HTTPException(status_code=status.HTTP_403_FORBIDDEN, detail="ADMIN_TOTP_NOT_ENROLLED")
            elif self.require_totp_2fa and "totp" not in set(claims.get("amr") or []):
                raise HTTPException(status_code=status.HTTP_403_FORBIDDEN, detail="TOTP_2FA_REQUIRED")
            return ctx

except ImportError:  # pragma: no cover

    async def verify_jwt_access_token_claims(authorization: str | None = None) -> dict[str, Any]:
        return _verify_authorization_header(authorization, allow_totp_challenge=False)

    async def verify_jwt_totp_stage_claims(authorization: str | None = None) -> dict[str, Any]:
        return _verify_authorization_header(authorization, allow_totp_challenge=True)

    async def get_authenticated_context(
        token_claims: dict[str, Any] | None = None,
        db: Any = None,
    ) -> AuthenticatedContext:
        from app.api.v1._fastapi_compat import HTTPException, status
        from app.services.runtime_ledger import ledger

        if not token_claims or "sub" not in token_claims:
            raise HTTPException(status_code=status.HTTP_401_UNAUTHORIZED, detail="MISSING_BEARER_TOKEN")
        user_dict = ledger.users.get(str(token_claims["sub"]))
        if not user_dict or not user_dict.get("is_active", True) or user_dict.get("deleted_at"):
            raise HTTPException(status_code=status.HTTP_401_UNAUTHORIZED, detail="UNAUTHORIZED_USER")
        return AuthenticatedContext(user=_build_ledger_user_adapter(user_dict), token_claims=token_claims)

    async def get_totp_stage_context(
        token_claims: dict[str, Any] | None = None,
        db: Any = None,
    ) -> AuthenticatedContext:
        return await get_authenticated_context(token_claims=token_claims, db=db)

    async def get_doctor_doc_upload_context(
        token_claims: dict[str, Any] | None = None,
        db: Any = None,
    ) -> AuthenticatedContext:
        return await get_authenticated_context(token_claims=token_claims, db=db)

    class RequireCareCirclePermission:  # type: ignore[no-redef]
        def __init__(
            self,
            required_flag: str | None = None,
            allow_admin: bool = False,
            allow_pharmacy: bool = False,
            require_totp_2fa: bool = False,
        ) -> None:
            self.required_flag = (
                ABAC_FLAG_ALIASES.get(required_flag, required_flag) if required_flag else None
            )
            self.allow_admin = allow_admin
            self.allow_pharmacy = allow_pharmacy
            self.require_totp_2fa = require_totp_2fa

        async def __call__(
            self,
            x_active_patient_id: str | None = None,
            ctx: AuthenticatedContext | None = None,
            db: Any = None,
        ) -> str:
            from app.api.v1._fastapi_compat import HTTPException, status

            if ctx is None:
                raise HTTPException(status_code=status.HTTP_401_UNAUTHORIZED, detail="MISSING_BEARER_TOKEN")
            u = ctx.user
            if u.role == "PATIENT":
                if x_active_patient_id and x_active_patient_id != u.id:
                    raise HTTPException(status_code=status.HTTP_403_FORBIDDEN, detail="PATIENT_CANNOT_ACCESS_OTHER_PATIENT")
                return u.id
            if not x_active_patient_id:
                raise HTTPException(status_code=status.HTTP_400_BAD_REQUEST, detail="MISSING_ACTIVE_PATIENT_ID_HEADER")
            allowed = await check_active_care_circle_link(
                actor_user_id=u.id,
                actor_role=u.role,
                patient_id=x_active_patient_id,
                db=db,
                required_flag=self.required_flag,
            )
            if not allowed:
                raise HTTPException(status_code=status.HTTP_403_FORBIDDEN, detail="FORBIDDEN_ABAC_NO_ACTIVE_LINK")
            return x_active_patient_id

    class RequireRole:  # type: ignore[no-redef]
        def __init__(self, allowed_roles: tuple[str, ...], require_totp_2fa: bool = False) -> None:
            self.allowed_roles = set(allowed_roles)
            self.require_totp_2fa = require_totp_2fa

        async def __call__(self, ctx: AuthenticatedContext | None = None) -> AuthenticatedContext:
            from app.api.v1._fastapi_compat import HTTPException, status

            if ctx is None:
                raise HTTPException(status_code=status.HTTP_401_UNAUTHORIZED, detail="MISSING_BEARER_TOKEN")
            if ctx.user.role not in self.allowed_roles:
                raise HTTPException(status_code=status.HTTP_403_FORBIDDEN, detail=f"ROLE_NOT_ALLOWED:{ctx.user.role}")
            if ctx.user.role == "ADMIN":
                try:
                    require_admin_totp_amr(ctx.token_claims)
                except SecurityViolationError as exc:
                    raise HTTPException(status_code=status.HTTP_403_FORBIDDEN, detail=str(exc)) from exc
            return ctx
