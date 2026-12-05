"""Celery Grace-Period Missed-Dose Escalation Worker (`SANAD_15` + Live PostgreSQL + FCM)."""

from __future__ import annotations

import asyncio
import os
import uuid
from datetime import datetime, timezone
from typing import Any

from app.services.audit_chain_service import append_tamper_evident_audit_log
from app.services.runtime_ledger import InvalidDoseTransitionError, ledger
from app.services.sms_and_fcm_dispatcher import dispatch_fcm_to_users_async
from app.sockets.realtime_hub import emit_sanad_event
from app.workers.celery_app import celery_app, evaluate_missed_dose_escalation
from app.workers.worker_db import run_with_worker_db


def _parse_iso_utc(value: Any) -> datetime | None:
    if not value:
        return None
    if isinstance(value, datetime):
        return value if value.tzinfo else value.replace(tzinfo=timezone.utc)
    try:
        dt = datetime.fromisoformat(str(value).replace("Z", "+00:00"))
        if dt.tzinfo is None:
            return dt.replace(tzinfo=timezone.utc)
        return dt.astimezone(timezone.utc)
    except ValueError:
        return None


async def process_single_dose_grace_expiry(
    *,
    dose_log_id: str,
    medication_id: str,
    scheduled_for_utc: datetime,
    now_utc: datetime,
    patient_last_online_utc: datetime | None,
    db: Any | None = None,
) -> dict[str, Any]:
    """
    Evaluates missed-dose grace window, persists `MISSED_ESCALATED` in PostgreSQL
    (cancelling safely if patient confirmed `TAKEN` concurrently), emits Socket.IO event,
    inserts notifications, and pushes Firebase FCM alerts.
    """
    if db is not None:
        from sqlalchemy import select, text
        from app.models.orm_models import CareCircleLink, DoseLog, Notification

        d_uuid = uuid.UUID(str(dose_log_id))
        dose_row = (await db.execute(select(DoseLog).where(DoseLog.id == d_uuid))).scalar_one_or_none()
        if dose_row is None:
            return {"escalated": False, "mode": "NOT_FOUND"}

        decision = evaluate_missed_dose_escalation(
            scheduled_for_utc=scheduled_for_utc,
            now_utc=now_utc,
            grace_minutes=30,
            snooze_minutes_total=int(dose_row.snooze_count or 0) * 15,
            dose_status=str(dose_row.status),
            patient_last_online_utc=patient_last_online_utc,
        )
        if not decision.should_escalate:
            return {"escalated": False, "mode": decision.escalation_mode}

        try:
            updated = await db.execute(
                text(
                    """
                    UPDATE dose_logs
                    SET status = 'MISSED_ESCALATED',
                        caregiver_notified_at = :now_utc,
                        was_patient_offline_at_escalation = :offline_flag
                    WHERE id = CAST(:did AS uuid)
                      AND status IN ('PENDING_CONFIRMATION', 'SNOOZED_15M')
                    RETURNING patient_id
                    """
                ),
                {
                    "now_utc": now_utc,
                    "offline_flag": decision.escalation_mode == "OFFLINE_CALM_NOTICE",
                    "did": str(dose_log_id),
                },
            )
            ret = updated.fetchone()
            if ret is None:
                return {"escalated": False, "mode": "CANCELLED_RACE_ALREADY_TAKEN"}
            patient_id = str(ret[0])
        except Exception:
            await db.rollback()
            return {"escalated": False, "mode": "CANCELLED_RACE_ALREADY_TAKEN"}

        body_ar = (
            "انقطع اتصال هاتف المريض — يرجى الاطمئنان بهدوء."
            if decision.escalation_mode == "OFFLINE_CALM_NOTICE"
            else "تجاوز موعد الجرعة فترة السماح (30 دقيقة) وتم إشعار المرافق."
        )
        cg_links = (
            await db.execute(
                select(CareCircleLink.member_id).where(
                    CareCircleLink.patient_id == uuid.UUID(patient_id),
                    CareCircleLink.connection_status == "ACTIVE",
                    CareCircleLink.can_receive_med_alerts.is_(True),
                )
            )
        ).scalars().all()
        recipient_ids = [patient_id, *[str(cid) for cid in cg_links]]

        for r_uid in set(recipient_ids):
            db.add(
                Notification(
                    recipient_user_id=uuid.UUID(r_uid),
                    category="MEDICATION",
                    title_ar="تصعيد جرعة فائتة",
                    body_ar=body_ar,
                    deep_link_route="/patient/medications",
                )
            )
        await append_tamper_evident_audit_log(
            db,
            actor_user_id=None,
            patient_id=uuid.UUID(patient_id),
            event_category="MEDICATION",
            event_action="DOSE_MISSED_ESCALATION",
            payload_json={"dose_log_id": dose_log_id, "mode": decision.escalation_mode},
        )
        await db.commit()

        payload = {
            "dose_log_id": dose_log_id,
            "medication_id": medication_id,
            "patient_id": patient_id,
            "escalation_mode": decision.escalation_mode,
            "escalated_at_utc": now_utc.isoformat(),
        }
        await emit_sanad_event("dose:missed_escalation", payload, room=f"patient_stream:{patient_id}")
        await dispatch_fcm_to_users_async(
            db=db,
            recipient_user_ids=recipient_ids,
            title_ar="تصعيد جرعة فائتة",
            body_ar=body_ar,
            data={"route": "/patient/medications", "dose_log_id": dose_log_id},
            high_priority=True,
        )
        return {
            "escalated": True,
            "mode": decision.escalation_mode,
            "socket_event": "dose:missed_escalation",
            "dose_log_id": dose_log_id,
        }

    # Test-harness fallback when SANAD_USE_LIVE_DB=0
    dose = ledger.dose_logs.get(dose_log_id, {"status": "PENDING_CONFIRMATION", "snooze_count": 0})
    decision = evaluate_missed_dose_escalation(
        scheduled_for_utc=scheduled_for_utc,
        now_utc=now_utc,
        grace_minutes=30,
        snooze_minutes_total=int(dose.get("snooze_count", 0)) * 15,
        dose_status=str(dose.get("status", "PENDING_CONFIRMATION")),
        patient_last_online_utc=patient_last_online_utc,
    )
    if not decision.should_escalate:
        return {"escalated": False, "mode": decision.escalation_mode}

    try:
        await ledger.transition_dose_status(
            dose_log_id=dose_log_id,
            medication_id=medication_id,
            new_status="MISSED_ESCALATED",
        )
    except InvalidDoseTransitionError:
        return {"escalated": False, "mode": "CANCELLED_RACE_ALREADY_TAKEN"}

    patient_id = str(dose.get("patient_id") or "")
    if patient_id:
        await emit_sanad_event(
            "dose:missed_escalation",
            {
                "dose_log_id": dose_log_id,
                "medication_id": medication_id,
                "patient_id": patient_id,
                "escalation_mode": decision.escalation_mode,
                "escalated_at_utc": now_utc.isoformat(),
            },
            room=f"patient_stream:{patient_id}",
        )
        ledger.notifications[f"notif-missed-{dose_log_id}"] = {
            "id": f"notif-missed-{dose_log_id}",
            "user_id": patient_id,
            "category": "MEDICATION",
            "title_ar": "تصعيد جرعة فائتة",
            "body_ar": (
                "انقطع اتصال هاتف المريض — يرجى الاطمئنان بهدوء."
                if decision.escalation_mode == "OFFLINE_CALM_NOTICE"
                else "تجاوز موعد الجرعة فترة السماح (30 دقيقة) وتم إشعار المرافق."
            ),
            "is_read": False,
        }
    return {
        "escalated": True,
        "mode": decision.escalation_mode,
        "socket_event": "dose:missed_escalation",
        "dose_log_id": dose_log_id,
    }


async def sweep_overdue_doses_async(now_utc: datetime | None = None) -> dict[str, Any]:
    now = now_utc or datetime.now(timezone.utc)

    async def _run(db: Any) -> dict[str, Any]:
        checked = 0
        escalated_ids: list[str] = []
        if db is not None:
            from datetime import timedelta
            from sqlalchemy import select
            from app.models.orm_models import DoseLog, PatientProfile

            cutoff = now - timedelta(minutes=30)
            rows = (
                await db.execute(
                    select(DoseLog, PatientProfile.last_online_at)
                    .outerjoin(PatientProfile, PatientProfile.user_id == DoseLog.patient_id)
                    .where(
                        DoseLog.status.in_(["PENDING_CONFIRMATION", "SNOOZED_15M"]),
                        DoseLog.scheduled_for_utc <= cutoff,
                    )
                    .limit(500)
                )
            ).all()
            for dose_row, last_online in rows:
                checked += 1
                sched = _parse_iso_utc(dose_row.scheduled_for_utc)
                if sched is None:
                    continue
                res = await process_single_dose_grace_expiry(
                    dose_log_id=str(dose_row.id),
                    medication_id=str(dose_row.medication_id),
                    scheduled_for_utc=sched,
                    now_utc=now,
                    patient_last_online_utc=_parse_iso_utc(last_online),
                    db=db,
                )
                if res.get("escalated"):
                    escalated_ids.append(str(dose_row.id))
            return {
                "checked_doses": checked,
                "escalated_count": len(escalated_ids),
                "escalated_dose_ids": escalated_ids,
                "swept_at_utc": now.isoformat(),
            }

        for dose_id, dose in list(ledger.dose_logs.items()):
            checked += 1
            if dose.get("status") not in ("PENDING_CONFIRMATION", "SNOOZED_15M"):
                continue
            scheduled = _parse_iso_utc(dose.get("scheduled_for_utc"))
            if scheduled is None:
                continue
            patient_id = str(dose.get("patient_id") or "")
            patient = ledger.users.get(patient_id, {})
            res = await process_single_dose_grace_expiry(
                dose_log_id=dose_id,
                medication_id=str(dose.get("medication_id") or ""),
                scheduled_for_utc=scheduled,
                now_utc=now,
                patient_last_online_utc=_parse_iso_utc(patient.get("last_online_at")),
                db=None,
            )
            if res.get("escalated"):
                escalated_ids.append(dose_id)
        return {
            "checked_doses": checked,
            "escalated_count": len(escalated_ids),
            "escalated_dose_ids": escalated_ids,
            "swept_at_utc": now.isoformat(),
        }

    return await run_with_worker_db(_run)


def sweep_overdue_doses() -> dict[str, Any]:
    if os.getenv("SANAD_USE_LIVE_DB", "1") == "0":
        try:
            return asyncio.run(sweep_overdue_doses_async())
        except RuntimeError:
            coro = sweep_overdue_doses_async()
            try:
                coro.send(None)
            except StopIteration as stop:
                return dict(stop.value)
            return {"checked_doses": 0, "escalated_count": 0}
    return asyncio.run(sweep_overdue_doses_async())


if celery_app is not None:
    sweep_overdue_doses_task = celery_app.task(
        name="app.workers.grace_period_escalation_tasks.sweep_overdue_doses_task"
    )(sweep_overdue_doses)
else:
    sweep_overdue_doses_task = sweep_overdue_doses
