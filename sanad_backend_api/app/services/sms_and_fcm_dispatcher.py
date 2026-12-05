"""Async Dual-Gateway Emergency SMS & Firebase FCM Dispatcher (`VictoryLink EG -> Twilio Failover` + `FCM`)."""

from __future__ import annotations

import asyncio
import os
import time
from dataclasses import dataclass
from typing import Any, Callable

from app.core.config import settings
from app.services.firebase_service import send_fcm_push_to_tokens


def _cfg(env_key: str, setting_attr: str, default: str = "") -> str:
    val = os.getenv(env_key)
    if val is not None and val.strip():
        return val.strip()
    return str(getattr(settings, setting_attr, default) or default).strip()


@dataclass(frozen=True)
class SmsDispatchResult:
    delivered: bool
    provider_used: str  # VICTORYLINK_EG | TWILIO_FAILOVER | DRY_RUN_SANDBOX
    latency_seconds: float
    recipient_e164: str
    dry_run: bool = False


def _send_via_victorylink_http(recipient_e164: str, message_ar: str, timeout_s: float) -> tuple[bool, float]:
    user = _cfg("VICTORYLINK_USERNAME", "VICTORYLINK_USERNAME")
    pwd = _cfg("VICTORYLINK_PASSWORD", "VICTORYLINK_PASSWORD")
    sender = _cfg("VICTORYLINK_SENDER_ID", "VICTORYLINK_SENDER_ID", "SANAD")
    if not user or not pwd:
        return (False, 0.0)
    started = time.monotonic()
    try:
        import httpx

        resp = httpx.post(
            os.getenv(
                "VICTORYLINK_API_URL",
                "https://smsvas.vlserv.com/VLSMSPlatformResellerAPI/NewSendingAPI/api/SMSSender/SendSMS",
            ),
            json={
                "UserName": user,
                "Password": pwd,
                "SMSText": message_ar,
                "SMSLang": "A",
                "SMSSender": sender,
                "SMSReceiver": recipient_e164.lstrip("+"),
            },
            timeout=timeout_s,
        )
        return (200 <= resp.status_code < 300, round(time.monotonic() - started, 3))
    except Exception:
        return (False, round(time.monotonic() - started, 3))


def _send_via_twilio_http(recipient_e164: str, message_ar: str, timeout_s: float) -> tuple[bool, float]:
    sid = _cfg("TWILIO_ACCOUNT_SID", "TWILIO_ACCOUNT_SID")
    token = _cfg("TWILIO_AUTH_TOKEN", "TWILIO_AUTH_TOKEN")
    from_num = _cfg("TWILIO_FROM_NUMBER", "TWILIO_FROM_NUMBER")
    if not sid or not token or not from_num:
        return (False, 0.0)
    started = time.monotonic()
    try:
        import httpx

        resp = httpx.post(
            f"https://api.twilio.com/2010-04-01/Accounts/{sid}/Messages.json",
            auth=(sid, token),
            data={"From": from_num, "To": recipient_e164, "Body": message_ar},
            timeout=timeout_s,
        )
        return (200 <= resp.status_code < 300, round(time.monotonic() - started, 3))
    except Exception:
        return (False, round(time.monotonic() - started, 3))


def dispatch_emergency_sms_with_failover(
    recipient_e164: str,
    message_ar: str,
    *,
    primary_sender: Callable[[str, str], tuple[bool, float]] | None = None,
    fallback_sender: Callable[[str, str], tuple[bool, float]] | None = None,
    timeout_threshold_s: float = 8.0,
) -> SmsDispatchResult:
    """Tries VictoryLink Egypt first; fails over to Twilio if failed or > 8.0s."""
    if not recipient_e164.startswith("+20"):
        raise ValueError("Egyptian E.164 phone number (+20...) required for national dispatch")

    vl_user = _cfg("VICTORYLINK_USERNAME", "VICTORYLINK_USERNAME")
    vl_pwd = _cfg("VICTORYLINK_PASSWORD", "VICTORYLINK_PASSWORD")
    tw_sid = _cfg("TWILIO_ACCOUNT_SID", "TWILIO_ACCOUNT_SID")
    tw_tok = _cfg("TWILIO_AUTH_TOKEN", "TWILIO_AUTH_TOKEN")

    def _is_configured(val: str, placeholders: tuple[str, ...]) -> bool:
        return bool(val) and not any(val.startswith(p) or val == p for p in placeholders)

    has_live_victorylink = _is_configured(vl_user, ("sanad_dev_", "CHANGE_ME", "placeholder")) and _is_configured(
        vl_pwd, ("sanad_dev_", "CHANGE_ME", "placeholder")
    )
    has_live_twilio = _is_configured(tw_sid, ("AC00000000000000000000000000000000", "CHANGE_ME")) and _is_configured(
        tw_tok, ("sanad_dev_", "CHANGE_ME", "placeholder")
    )
    has_live_creds = has_live_victorylink or has_live_twilio

    if primary_sender is None and fallback_sender is None and not has_live_creds:
        return SmsDispatchResult(
            delivered=True,
            provider_used="DRY_RUN_SANDBOX",
            latency_seconds=0.01,
            recipient_e164=recipient_e164,
            dry_run=True,
        )

    p_send = primary_sender or (lambda to, msg: _send_via_victorylink_http(to, msg, timeout_threshold_s))
    f_send = fallback_sender or (lambda to, msg: _send_via_twilio_http(to, msg, timeout_threshold_s))

    ok, elapsed = p_send(recipient_e164, message_ar)
    if ok and elapsed <= timeout_threshold_s:
        return SmsDispatchResult(
            delivered=True,
            provider_used="VICTORYLINK_EG",
            latency_seconds=elapsed,
            recipient_e164=recipient_e164,
            dry_run=False,
        )

    ok2, elapsed2 = f_send(recipient_e164, message_ar)
    return SmsDispatchResult(
        delivered=ok2,
        provider_used="TWILIO_FAILOVER",
        latency_seconds=elapsed2,
        recipient_e164=recipient_e164,
        dry_run=False,
    )


async def dispatch_emergency_sms_async(
    recipient_e164: str,
    message_ar: str,
    *,
    timeout_threshold_s: float = 8.0,
) -> SmsDispatchResult:
    """Non-blocking async wrapper preventing FastAPI event loop stalls on HTTP SMS calls."""
    return await asyncio.to_thread(
        dispatch_emergency_sms_with_failover,
        recipient_e164,
        message_ar,
        timeout_threshold_s=timeout_threshold_s,
    )


async def dispatch_fcm_to_users_async(
    *,
    db: Any,
    recipient_user_ids: list[str],
    title_ar: str,
    body_ar: str,
    data: dict[str, str] | None = None,
    high_priority: bool = True,
) -> dict[str, Any]:
    """Queries live `fcm_device_tokens` from PostgreSQL and delivers multicast push via Firebase FCM."""
    if db is None or not recipient_user_ids:
        return {"sent_count": 0, "dry_run": True}
    from sqlalchemy import select
    from app.models.orm_models import FcmDeviceToken

    rows = (
        await db.execute(
            select(FcmDeviceToken.fcm_token).where(FcmDeviceToken.user_id.in_(recipient_user_ids))
        )
    ).scalars().all()
    tokens = [str(t) for t in rows if t]
    return await send_fcm_push_to_tokens(
        tokens=tokens,
        title_ar=title_ar,
        body_ar=body_ar,
        data=data,
        high_priority=high_priority,
    )
