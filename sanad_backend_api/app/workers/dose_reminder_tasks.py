"""Celery Periodic Medication Low-Stock & Upcoming Dose Audit Worker (`PostgreSQL 16` + `FCM`)."""

from __future__ import annotations

import asyncio
import uuid
from datetime import datetime, timedelta, timezone
from typing import Any

from app.services.runtime_ledger import ledger
from app.services.sms_and_fcm_dispatcher import dispatch_fcm_to_users_async
from app.workers.celery_app import celery_app
from app.workers.worker_db import run_with_worker_db


async def audit_low_medication_stock_async() -> list[dict[str, Any]]:
    async def _run(db: Any) -> list[dict[str, Any]]:
        alerts: list[dict[str, Any]] = []
        if db is not None:
            from sqlalchemy import select
            from app.models.orm_models import CareCircleLink, Medication, Notification

            rows = (
                await db.execute(
                    select(Medication).where(
                        Medication.status == "ACTIVE",
                        Medication.deleted_at.is_(None),
                        Medication.remaining_stock_units <= Medication.low_stock_threshold_days,
                    )
                )
            ).scalars().all()
            cutoff = datetime.now(timezone.utc) - timedelta(hours=12)
            for med in rows:
                title_ar = f"تنبيه انخفاض رصيد {med.trade_name_ar}"
                # Deduplicate notification within last 12 hours
                existing = (
                    await db.execute(
                        select(Notification.id).where(
                            Notification.recipient_user_id == med.patient_id,
                            Notification.title_ar == title_ar,
                            Notification.created_at >= cutoff,
                        )
                    )
                ).scalar_one_or_none()
                if existing is not None:
                    continue

                body_ar = (
                    f"المتبقي في المنزل {med.remaining_stock_units} وحدة فقط — "
                    "يرجى طلب إعادة الصرف من الصيدلية."
                )
                cg_ids = (
                    await db.execute(
                        select(CareCircleLink.member_id).where(
                            CareCircleLink.patient_id == med.patient_id,
                            CareCircleLink.connection_status == "ACTIVE",
                            CareCircleLink.can_receive_med_alerts.is_(True),
                        )
                    )
                ).scalars().all()
                recipients = [str(med.patient_id), *[str(cid) for cid in cg_ids]]
                for uid in set(recipients):
                    db.add(
                        Notification(
                            recipient_user_id=uuid.UUID(uid),
                            category="MEDICATION",
                            title_ar=title_ar,
                            body_ar=body_ar,
                            deep_link_route="/medications",
                        )
                    )
                await dispatch_fcm_to_users_async(
                    db=db,
                    recipient_user_ids=recipients,
                    title_ar=title_ar,
                    body_ar=body_ar,
                    data={"route": "/medications", "medication_id": str(med.id)},
                    high_priority=False,
                )
                alerts.append(
                    {
                        "medication_id": str(med.id),
                        "patient_user_id": str(med.patient_id),
                        "custom_name_ar": med.trade_name_ar,
                        "remaining_stock_units": int(med.remaining_stock_units),
                    }
                )
            if alerts:
                await db.commit()
            return alerts

        for med in ledger.medications.values():
            remaining = int(med.get("stock_pills_remaining", 30))
            threshold = int(med.get("low_stock_threshold", 5))
            if med.get("is_active", True) and remaining <= threshold:
                alert = {
                    "medication_id": med["id"],
                    "patient_user_id": med["patient_user_id"],
                    "custom_name_ar": med["custom_name_ar"],
                    "remaining_stock_units": remaining,
                }
                alerts.append(alert)
                notif_id = f"notif-lowstock-{med['id']}"
                ledger.notifications[notif_id] = {
                    "id": notif_id,
                    "user_id": med["patient_user_id"],
                    "category": "MEDICATION",
                    "title_ar": f"تنبيه انخفاض رصيد {med['custom_name_ar']}",
                    "body_ar": f"المتبقي في المنزل {remaining} قرص فقط — يرجى طلب إعادة الصرف من الصيدلية.",
                    "is_read": False,
                }
        return alerts

    return await run_with_worker_db(_run)


def audit_low_medication_stock() -> list[dict[str, Any]]:
    return asyncio.run(audit_low_medication_stock_async())


if celery_app is not None:
    audit_low_medication_stock_task = celery_app.task(
        name="app.workers.dose_reminder_tasks.audit_low_medication_stock_task"
    )(audit_low_medication_stock)
else:
    audit_low_medication_stock_task = audit_low_medication_stock
