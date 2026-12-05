"""Firebase Admin SDK & Public JWKS Integration (`sanad-29ff5`: Phone/Email Auth + FCM Push)."""

from __future__ import annotations

import asyncio
import json
import os
import threading
import time
from pathlib import Path
from typing import Any

from app.core.config import settings

_fb_init_lock = threading.Lock()
_fb_app: Any = None
_fb_has_admin_creds: bool = False
_certs_cache: tuple[float, dict[str, str]] = (0.0, {})


def _ensure_firebase_app() -> tuple[Any, bool]:
    global _fb_app, _fb_has_admin_creds
    if _fb_app is not None:
        return _fb_app, _fb_has_admin_creds
    with _fb_init_lock:
        if _fb_app is not None:
            return _fb_app, _fb_has_admin_creds
        try:
            import firebase_admin  # type: ignore[import-not-found]
            from firebase_admin import credentials  # type: ignore[import-not-found]

            if firebase_admin._apps:
                _fb_app = firebase_admin.get_app()
                cred_path = Path(settings.firebase_credentials_path)
                _fb_has_admin_creds = cred_path.is_file() or bool(os.getenv("GOOGLE_APPLICATION_CREDENTIALS"))
                return _fb_app, _fb_has_admin_creds

            cred_path = Path(settings.firebase_credentials_path)
            if cred_path.is_file():
                cred = credentials.Certificate(str(cred_path))
                _fb_app = firebase_admin.initialize_app(cred, {"projectId": settings.firebase_project_id})
                _fb_has_admin_creds = True
            elif os.getenv("GOOGLE_APPLICATION_CREDENTIALS") and Path(os.environ["GOOGLE_APPLICATION_CREDENTIALS"]).is_file():
                _fb_app = firebase_admin.initialize_app(options={"projectId": settings.firebase_project_id})
                _fb_has_admin_creds = True
            else:
                _fb_app = firebase_admin.initialize_app(options={"projectId": settings.firebase_project_id})
                _fb_has_admin_creds = False
            return _fb_app, _fb_has_admin_creds
        except Exception:
            return None, False


async def _fetch_firebase_public_certs() -> dict[str, str]:
    global _certs_cache
    now = time.time()
    if _certs_cache[1] and now < _certs_cache[0]:
        return _certs_cache[1]
    import httpx

    url = "https://www.googleapis.com/robot/v1/metadata/x509/securetoken@system.gserviceaccount.com"
    async with httpx.AsyncClient(timeout=8.0) as client:
        resp = await client.get(url)
        resp.raise_for_status()
        certs = dict(resp.json())
    max_age = 3600
    cc = resp.headers.get("cache-control", "")
    for part in cc.split(","):
        part = part.strip()
        if part.startswith("max-age="):
            try:
                max_age = max(60, int(part.split("=", 1)[1]))
            except ValueError:
                pass
    _certs_cache = (now + max_age, certs)
    return certs


async def verify_firebase_id_token_async(id_token: str) -> dict[str, Any]:
    """
    Verifies a Firebase Authentication ID token for project `sanad-29ff5`.
    Uses `firebase_admin.auth.verify_id_token` when initialized cleanly, with
    cryptographic RS256 Google X.509 cert fallback so Phone Auth works even before
    mounting a Service Account JSON key.
    """
    token = (id_token or "").strip()
    if not token:
        raise ValueError("MISSING_FIREBASE_ID_TOKEN")

    app, has_creds = _ensure_firebase_app()
    if app is not None and has_creds:
        from firebase_admin import auth as fb_auth  # type: ignore[import-not-found]

        decoded = await asyncio.to_thread(fb_auth.verify_id_token, token, app=app, check_revoked=False)
        return dict(decoded)

    import jwt
    from cryptography.x509 import load_pem_x509_certificate

    header = jwt.get_unverified_header(token)
    kid = header.get("kid")
    certs = await _fetch_firebase_public_certs()
    if not kid or kid not in certs:
        raise ValueError("UNKNOWN_FIREBASE_TOKEN_KID")
    cert = load_pem_x509_certificate(certs[kid].encode("utf-8"))
    decoded = jwt.decode(
        token,
        cert.public_key(),
        algorithms=["RS256"],
        audience=settings.firebase_project_id,
        issuer=f"https://securetoken.google.com/{settings.firebase_project_id}",
    )
    if not decoded.get("sub"):
        raise ValueError("INVALID_FIREBASE_SUB")
    return dict(decoded)


async def send_fcm_push_to_tokens(
    *,
    tokens: list[str],
    title_ar: str,
    body_ar: str,
    data: dict[str, str] | None = None,
    high_priority: bool = True,
) -> dict[str, Any]:
    """Sends FCM multicast notifications via Firebase Admin SDK when credentials are configured."""
    clean_tokens = [t.strip() for t in tokens if t and t.strip()]
    if not clean_tokens:
        return {"sent_count": 0, "dry_run": True, "reason": "NO_DEVICE_TOKENS"}

    app, has_creds = _ensure_firebase_app()
    if app is None or not has_creds:
        return {
            "sent_count": 0,
            "target_count": len(clean_tokens),
            "dry_run": True,
            "reason": "FIREBASE_SERVICE_ACCOUNT_NOT_MOUNTED",
        }

    try:
        from firebase_admin import messaging  # type: ignore[import-not-found]

        str_data = {str(k): (v if isinstance(v, str) else json.dumps(v)) for k, v in (data or {}).items()}
        msg = messaging.MulticastMessage(
            tokens=clean_tokens,
            notification=messaging.Notification(title=title_ar, body=body_ar),
            data=str_data,
            android=messaging.AndroidConfig(
                priority="high" if high_priority else "normal",
                notification=messaging.AndroidNotification(
                    channel_id="sanad_sos_urgent" if high_priority else "sanad_med_alarms",
                    sound="default",
                ),
            ),
            apns=messaging.APNSConfig(
                headers={"apns-priority": "10" if high_priority else "5"},
                payload=messaging.APNSPayload(aps=messaging.Aps(sound="default", content_available=True)),
            ),
        )
        batch_resp = await asyncio.to_thread(messaging.send_each_for_multicast, msg, app=app)
        return {
            "sent_count": batch_resp.success_count,
            "failure_count": batch_resp.failure_count,
            "dry_run": False,
        }
    except Exception as exc:
        return {"sent_count": 0, "dry_run": False, "error": str(exc)}
