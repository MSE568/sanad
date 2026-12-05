"""Celery Application, Queues, Beat Schedule & Smart Missed-Dose Escalation (`SANAD_14 & SANAD_15`)."""

from __future__ import annotations

from dataclasses import dataclass
from datetime import datetime, timedelta
from typing import Any

from app.core.config import settings


CELERY_TASK_QUEUES: tuple[str, ...] = (
    "sos_priority",
    "dose_escalation",
    "default",
)


@dataclass(frozen=True)
class MissedDoseEscalationDecision:
    should_escalate: bool
    escalation_mode: str  # NONE | ONLINE_MISSED_ALERT | OFFLINE_CALM_NOTICE
    effective_deadline_utc: datetime


def evaluate_missed_dose_escalation(
    *,
    scheduled_for_utc: datetime,
    now_utc: datetime,
    grace_minutes: int = 30,
    snooze_minutes_total: int = 0,
    dose_status: str,
    patient_last_online_utc: datetime | None,
) -> MissedDoseEscalationDecision:
    """Implements SANAD_15 Screen 45 anti-false-panic escalation rule."""
    effective_deadline = scheduled_for_utc + timedelta(
        minutes=grace_minutes + snooze_minutes_total
    )
    if dose_status == "TAKEN" or now_utc < effective_deadline:
        return MissedDoseEscalationDecision(
            should_escalate=False,
            escalation_mode="NONE",
            effective_deadline_utc=effective_deadline,
        )

    if patient_last_online_utc is None or patient_last_online_utc < scheduled_for_utc:
        return MissedDoseEscalationDecision(
            should_escalate=True,
            escalation_mode="OFFLINE_CALM_NOTICE",
            effective_deadline_utc=effective_deadline,
        )

    return MissedDoseEscalationDecision(
        should_escalate=True,
        escalation_mode="ONLINE_MISSED_ALERT",
        effective_deadline_utc=effective_deadline,
    )


try:
    import ssl
    from celery import Celery
    from kombu import Queue

    def _celery_redis_url(raw_url: str) -> str:
        url = (raw_url or "").strip()
        if url.startswith("rediss://") and "ssl_cert_reqs" not in url:
            sep = "&" if "?" in url else "?"
            return f"{url}{sep}ssl_cert_reqs=CERT_REQUIRED"
        return url

    _celery_broker = _celery_redis_url(settings.CELERY_BROKER_URL or settings.REDIS_URL)
    _celery_backend = _celery_redis_url(settings.CELERY_RESULT_BACKEND or settings.REDIS_URL)

    celery_app = Celery(
        "sanad_healthcare_workers",
        broker=_celery_broker,
        backend=_celery_backend,
        include=[
            "app.workers.dose_reminder_tasks",
            "app.workers.grace_period_escalation_tasks",
            "app.workers.doctor_call_timeout_tasks",
        ],
    )
    _tls_opts = (
        {
            "broker_use_ssl": {"ssl_cert_reqs": ssl.CERT_REQUIRED},
            "redis_backend_use_ssl": {"ssl_cert_reqs": ssl.CERT_REQUIRED},
        }
        if _celery_broker.startswith("rediss://")
        else {}
    )
    celery_app.conf.update(
        timezone=settings.timezone_iana,
        enable_utc=True,
        task_default_queue="default",
        **_tls_opts,
        task_queues=(
            Queue("sos_priority"),
            Queue("dose_escalation"),
            Queue("default"),
        ),
        task_routes={
            "app.workers.doctor_call_timeout_tasks.*": {"queue": "sos_priority"},
            "app.workers.grace_period_escalation_tasks.*": {"queue": "dose_escalation"},
            "app.workers.dose_reminder_tasks.*": {"queue": "default"},
        },
        beat_schedule={
            "sweep-missed-dose-grace-windows-every-60s": {
                "task": "app.workers.grace_period_escalation_tasks.sweep_overdue_doses_task",
                "schedule": 60.0,
            },
            "audit-low-medication-stock-every-30m": {
                "task": "app.workers.dose_reminder_tasks.audit_low_medication_stock_task",
                "schedule": 1800.0,
            },
        },
    )
    # Alias `app` so `celery -A app.workers.celery_app worker` resolves automatically
    app: Any = celery_app
except ImportError:  # pragma: no cover - stdlib fallback when celery is not installed locally
    celery_app = None  # type: ignore[assignment]
    app = None
