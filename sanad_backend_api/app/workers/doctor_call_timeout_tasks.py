"""Celery 30-Second Doctor SOS Call Timeout Failover Worker (`PostgreSQL 16` + SMS + FCM + Socket.IO)."""

from __future__ import annotations

import asyncio
import uuid
from datetime import datetime, timezone
from typing import Any

from app.services.audit_chain_service import append_tamper_evident_audit_log
from app.services.runtime_ledger import ledger
from app.services.sms_and_fcm_dispatcher import (
    dispatch_emergency_sms_async,
    dispatch_fcm_to_users_async,
)
from app.sockets.realtime_hub import emit_sanad_event
from app.workers.celery_app import celery_app
from app.workers.worker_db import run_with_worker_db


async def handle_doctor_sos_call_timeout_async(
    incident_id: str,
    caregiver_phone: str | None = None,
) -> dict[str, Any]:
    async def _run(db: Any) -> dict[str, Any]:
        if db is not None:
            from sqlalchemy import select
            from app.models.orm_models import (
                CareCircleLink,
                Notification,
                PatientProfile,
                SosIncident,
                User,
            )

            inc_uuid = uuid.UUID(str(incident_id))
            inc = (await db.execute(select(SosIncident).where(SosIncident.id == inc_uuid))).scalar_one_or_none()
            if inc is None:
                return {"incident_id": incident_id, "action": "INCIDENT_NOT_FOUND"}
            if inc.status in ("RESOLVED", "CANCELLED") or inc.caregiver_acknowledged_at is not None:
                return {"incident_id": incident_id, "action": "NO_ESCALATION_NEEDED"}

            patient = (await db.execute(select(User).where(User.id == inc.patient_id))).scalar_one_or_none()
            prof = (await db.execute(select(PatientProfile).where(PatientProfile.user_id == inc.patient_id))).scalar_one_or_none()
            patient_name = patient.full_name if patient else "المريض"

            target_phone = caregiver_phone or (prof.emergency_contact_phone if prof else None)
            cg_rows = (
                await db.execute(
                    select(CareCircleLink, User.phone_country_code, User.phone_number)
                    .join(User, User.id == CareCircleLink.member_id)
                    .where(
                        CareCircleLink.patient_id == inc.patient_id,
                        CareCircleLink.connection_status == "ACTIVE",
                        CareCircleLink.can_receive_sos_alerts.is_(True),
                    )
                    .order_by(CareCircleLink.is_primary_supervisor.desc())
                )
            ).all()
            if not target_phone and cg_rows:
                _link, cc, pnum = cg_rows[0]
                target_phone = f"{cc}{pnum}"

            sms_provider = "NO_CAREGIVER_PHONE"
            sms_delivered = False
            msg_ar = f"تصعيد طوارئ سَنَد: تعذر رد الطبيب خلال 30 ثانية — يرجى الاتصال فوراً بـ {patient_name}."
            if target_phone and str(target_phone).startswith("+20"):
                sms = await dispatch_emergency_sms_async(str(target_phone), msg_ar)
                sms_provider = sms.provider_used
                sms_delivered = sms.delivered

            inc.status = "ESCALATED"
            inc.server_sms_dispatched = bool(inc.server_sms_dispatched or sms_delivered)

            cg_ids = [str(link.member_id) for link, _, _ in cg_rows]
            for cid in set(cg_ids):
                db.add(
                    Notification(
                        recipient_user_id=uuid.UUID(cid),
                        category="SOS_FAMILY",
                        title_ar="تصعيد استغاثة عاجل (عدم رد الطبيب)",
                        body_ar=msg_ar,
                        deep_link_route=f"/caregiver/sos-map?incidentId={incident_id}",
                    )
                )
            await append_tamper_evident_audit_log(
                db,
                actor_user_id=None,
                patient_id=inc.patient_id,
                event_category="SOS_EMERGENCY",
                event_action="DOCTOR_30S_TIMEOUT_ESCALATED",
                payload_json={"incident_id": incident_id, "sms_provider": sms_provider},
            )
            await db.commit()

            await emit_sanad_event(
                "sos:critical_family_alert",
                {
                    "incident_id": incident_id,
                    "patient_id": str(inc.patient_id),
                    "sos_level": "LEVEL_3_CAREGIVER",
                    "status": "ESCALATED",
                    "escalated_from_doctor_timeout": True,
                },
                room=f"patient_stream:{inc.patient_id}",
            )
            await dispatch_fcm_to_users_async(
                db=db,
                recipient_user_ids=cg_ids,
                title_ar="تصعيد استغاثة عاجل — سَنَد",
                body_ar=msg_ar,
                data={"route": "/caregiver/sos-map", "incident_id": incident_id},
                high_priority=True,
            )
            return {
                "incident_id": incident_id,
                "action": "ESCALATED_TO_BACKUP_AND_CAREGIVER",
                "sms_provider": sms_provider,
                "sms_delivered": sms_delivered,
            }

        inc_dict = ledger.sos_incidents.get(incident_id)
        if inc_dict and (inc_dict.get("status") in ("RESOLVED", "CANCELLED") or inc_dict.get("caregiver_acknowledged_at")):
            return {"incident_id": incident_id, "action": "NO_ESCALATION_NEEDED"}
        sms_provider = "NO_CAREGIVER_PHONE"
        sms_delivered = False
        if caregiver_phone and caregiver_phone.startswith("+20"):
            sms = await dispatch_emergency_sms_async(
                caregiver_phone,
                "تصعيد طوارئ سَنَد: تعذر رد الطبيب خلال 30 ثانية — يرجى المتابعة فوراً.",
            )
            sms_provider = sms.provider_used
            sms_delivered = sms.delivered
        if inc_dict is not None:
            inc_dict["status"] = "ESCALATED"
            inc_dict["incident_status"] = "ESCALATED"
            inc_dict["escalated_at_utc"] = datetime.now(timezone.utc).isoformat()
        return {
            "incident_id": incident_id,
            "action": "ESCALATED_TO_BACKUP_AND_CAREGIVER",
            "sms_provider": sms_provider,
            "sms_delivered": sms_delivered,
        }

    return await run_with_worker_db(_run)


def handle_doctor_sos_call_timeout(
    incident_id: str,
    caregiver_phone: str | None = None,
) -> dict[str, Any]:
    return asyncio.run(handle_doctor_sos_call_timeout_async(incident_id, caregiver_phone))


if celery_app is not None:
    handle_doctor_sos_call_timeout_task = celery_app.task(
        name="app.workers.doctor_call_timeout_tasks.handle_doctor_sos_call_timeout_task"
    )(handle_doctor_sos_call_timeout)
else:
    handle_doctor_sos_call_timeout_task = handle_doctor_sos_call_timeout
