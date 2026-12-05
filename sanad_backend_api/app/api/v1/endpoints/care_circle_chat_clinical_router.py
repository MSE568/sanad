"""Care Circle QR Invites & ABAC Links, Encrypted Chat Rooms, Doctor Clinical Notes, Attachments & Appointments Router."""

from __future__ import annotations

import base64
import os
import secrets
import uuid
from datetime import datetime, timedelta, timezone
from typing import Any

from app.api.v1._fastapi_compat import (
    APIRouter,
    Body,
    Depends,
    Header,
    HTTPException,
    Query,
    Request,
    status,
)
from app.core.config import settings
from app.core.security import (
    AuthenticatedContext,
    RequireCareCirclePermission,
    check_active_care_circle_link,
    get_authenticated_context,
    issue_care_circle_qr_token,
    sanitize_uuid,
    verify_and_consume_care_circle_qr_token_async,
    verify_jwt_access_token_claims,
)
from app.database import get_async_db
from app.services.audit_chain_service import append_tamper_evident_audit_log
from app.services.runtime_ledger import ledger
from app.services.s3_storage_service import generate_presigned_get_url, upload_bytes_to_s3
from app.services.sms_and_fcm_dispatcher import dispatch_fcm_to_users_async
from app.sockets.realtime_hub import emit_sanad_event, redis_client, revoke_member_realtime_access

router = APIRouter()


def _use_live_db(db: Any | None) -> bool:
    if db is not None:
        return True
    if os.getenv("SANAD_USE_LIVE_DB", "1") != "0":
        raise HTTPException(status_code=status.HTTP_503_SERVICE_UNAVAILABLE, detail="DATABASE_SESSION_REQUIRED")
    return False


def _require_patient(patient_id: str | None) -> str:
    if not patient_id:
        raise HTTPException(status_code=status.HTTP_401_UNAUTHORIZED, detail="PATIENT_AUTH_REQUIRED")
    return str(patient_id)


def _require_ctx(ctx: AuthenticatedContext | None) -> AuthenticatedContext:
    if ctx is None:
        raise HTTPException(status_code=status.HTTP_401_UNAUTHORIZED, detail="MISSING_BEARER_TOKEN")
    return ctx


@router.post("/care-circle/qr-token", operation_id="generateCareCircleQrToken")
async def generate_care_circle_qr_token(
    payload: dict[str, Any] = Body(default_factory=dict),
    ctx: AuthenticatedContext | None = Depends(get_authenticated_context),
    db: Any = Depends(get_async_db),
) -> dict[str, Any]:
    c = _require_ctx(ctx)
    if c.user.role != "PATIENT":
        raise HTTPException(status_code=status.HTTP_403_FORBIDDEN, detail="ONLY_PATIENT_CAN_GENERATE_QR_INVITE")
    ttl = min(int(payload.get("ttl_seconds", 300)), 300)
    patient_id = str(c.user.id)
    token = issue_care_circle_qr_token(patient_id, ttl_seconds=ttl)
    short_code = f"SND-{secrets.randbelow(900000) + 100000}"
    if redis_client is not None:
        try:
            await redis_client.setex(f"care_invite:{short_code}", ttl, patient_id)
        except Exception:
            pass
    if not _use_live_db(db):
        ledger.idempotency_responses[f"care_invite:{short_code}"] = {"patient_id": patient_id}
    return {
        "qr_token": token,
        "manual_invite_code": short_code,
        "patient_id": patient_id,
        "expires_in_seconds": ttl,
    }


@router.post("/care-circle/join", status_code=status.HTTP_201_CREATED, operation_id="joinCareCircleViaQrOrCode")
async def join_care_circle_via_qr_or_code(
    payload: dict[str, Any] = Body(default_factory=dict),
    ctx: AuthenticatedContext | None = Depends(get_authenticated_context),
    db: Any = Depends(get_async_db),
) -> dict[str, Any]:
    c = _require_ctx(ctx)
    member_id = str(c.user.id)
    member_role = str(c.user.role)
    qr_token = str(payload.get("qr_token") or "").strip()
    manual_code = str(
        payload.get("manual_invite_code") or payload.get("sanad_code") or payload.get("public_sanad_code") or ""
    ).strip()
    target_patient_id: str | None = None

    if member_role == "PATIENT":
        if not manual_code:
            raise HTTPException(status_code=status.HTTP_403_FORBIDDEN, detail="ONLY_CAREGIVER_OR_DOCTOR_CAN_JOIN")
        # Patient linking an approved Doctor via clinic Sanad code
        if _use_live_db(db):
            from sqlalchemy import select
            from app.models.orm_models import DoctorProfile, User

            doc_row = (
                await db.execute(
                    select(User, DoctorProfile)
                    .join(DoctorProfile, DoctorProfile.user_id == User.id)
                    .where(
                        User.public_sanad_code == manual_code.upper(),
                        User.role == "DOCTOR",
                        User.deleted_at.is_(None),
                        DoctorProfile.verification_status == "APPROVED",
                    )
                )
            ).first()
            if doc_row is None:
                raise HTTPException(status_code=status.HTTP_404_NOT_FOUND, detail="APPROVED_DOCTOR_CODE_NOT_FOUND")
            doc_user, _ = doc_row
            target_patient_id = str(c.user.id)
            member_id = str(doc_user.id)
            member_role = "DOCTOR"
        else:
            raise HTTPException(status_code=status.HTTP_403_FORBIDDEN, detail="ONLY_CAREGIVER_OR_DOCTOR_CAN_JOIN")
    elif member_role not in ("CAREGIVER", "DOCTOR"):
        raise HTTPException(status_code=status.HTTP_403_FORBIDDEN, detail="ONLY_CAREGIVER_OR_DOCTOR_CAN_JOIN")
    elif member_role == "DOCTOR" and (
        getattr(c.user, "doctor_profile", None) is None or c.user.doctor_profile.verification_status != "APPROVED"
    ):
        raise HTTPException(status_code=status.HTTP_403_FORBIDDEN, detail="DOCTOR_MUST_BE_APPROVED_TO_JOIN")

    if qr_token and target_patient_id is None:
        try:
            target_patient_id = await verify_and_consume_care_circle_qr_token_async(qr_token)
        except Exception as exc:
            raise HTTPException(status_code=status.HTTP_400_BAD_REQUEST, detail=str(exc)) from exc
    elif manual_code and target_patient_id is None:
        if redis_client is not None:
            try:
                val = await redis_client.getdel(f"care_invite:{manual_code}")
                if val:
                    target_patient_id = str(val)
            except Exception:
                pass
        if not target_patient_id and _use_live_db(db):
            from sqlalchemy import select
            from app.models.orm_models import User

            pat = (
                await db.execute(
                    select(User).where(
                        User.public_sanad_code == manual_code.upper(),
                        User.role == "PATIENT",
                        User.deleted_at.is_(None),
                    )
                )
            ).scalar_one_or_none()
            if pat is not None:
                target_patient_id = str(pat.id)
        if not target_patient_id and db is None:
            cached = ledger.idempotency_responses.pop(f"care_invite:{manual_code}", None)
            if cached:
                target_patient_id = str(cached["patient_id"])
            else:
                for u in ledger.users.values():
                    if u.get("public_sanad_code") == manual_code and u.get("role") == "PATIENT":
                        target_patient_id = str(u["id"])
                        break

    if not target_patient_id:
        raise HTTPException(status_code=status.HTTP_404_NOT_FOUND, detail="PATIENT_INVITE_NOT_FOUND_OR_EXPIRED")
    if target_patient_id == member_id:
        raise HTTPException(status_code=status.HTTP_400_BAD_REQUEST, detail="CANNOT_LINK_SELF")

    kinship = str(payload.get("kinship_with_patient") or ("SON_DAUGHTER" if member_role == "CAREGIVER" else "OTHER_RELATIVE")).upper()
    if kinship not in ("SON_DAUGHTER", "SPOUSE", "SIBLING", "OTHER_RELATIVE", "PROFESSIONAL_NURSE"):
        kinship = "OTHER_RELATIVE"

    if not _use_live_db(db):
        link_id = str(uuid.uuid4())
        link = {
            "id": link_id,
            "patient_id": target_patient_id,
            "member_id": member_id,
            "member_role": member_role,
            "connection_status": "ACTIVE",
            "can_receive_med_alerts": bool(payload.get("can_receive_med_alerts", True)),
            "can_view_daily_vitals": bool(payload.get("can_view_daily_vitals", True)),
            "can_receive_sos_alerts": bool(payload.get("can_receive_sos_alerts", True)),
            "can_edit_med_schedule": bool(payload.get("can_edit_med_schedule", member_role == "DOCTOR")),
        }
        ledger.care_circle_links[link_id] = link
        return link

    from sqlalchemy import select
    from app.models.orm_models import CareCircleLink, ChatRoom, Notification

    p_uuid = sanitize_uuid(target_patient_id, field_name="patient_id")
    m_uuid = sanitize_uuid(member_id, field_name="member_id")
    existing = (
        await db.execute(select(CareCircleLink).where(CareCircleLink.patient_id == p_uuid, CareCircleLink.member_id == m_uuid))
    ).scalar_one_or_none()

    if existing is None:
        link_obj = CareCircleLink(
            id=uuid.uuid4(),
            patient_id=p_uuid,
            member_id=m_uuid,
            member_role=member_role,
            kinship_with_patient=kinship,
            is_primary_supervisor=bool(payload.get("is_primary_supervisor", False)),
            connection_status="ACTIVE",
            can_receive_med_alerts=bool(payload.get("can_receive_med_alerts", True)),
            can_view_daily_vitals=bool(payload.get("can_view_daily_vitals", True)),
            can_receive_sos_alerts=bool(payload.get("can_receive_sos_alerts", True)),
            can_edit_med_schedule=bool(payload.get("can_edit_med_schedule", True)),
        )
        db.add(link_obj)
    else:
        existing.connection_status = "ACTIVE"
        existing.revoked_at = None
        existing.member_role = member_role
        link_obj = existing

    # Ensure bidirectional ChatRoom exists
    room = (
        await db.execute(select(ChatRoom).where(ChatRoom.patient_id == p_uuid, ChatRoom.participant_id == m_uuid))
    ).scalar_one_or_none()
    if room is None:
        db.add(ChatRoom(patient_id=p_uuid, participant_id=m_uuid, participant_role=member_role))

    db.add(
        Notification(
            recipient_user_id=p_uuid,
            category="SYSTEM",
            title_ar="انضمام عضو جديد لدائرة الرعاية",
            body_ar=f"تم ربط ({c.user.full_name}) بدائرة رعايتك الصحية.",
            deep_link_route="/care-circle",
        )
    )
    await append_tamper_evident_audit_log(
        db,
        actor_user_id=m_uuid,
        patient_id=p_uuid,
        event_category="QR_LINK_CHANGE",
        event_action="CARE_CIRCLE_MEMBER_JOINED",
        payload_json={"link_id": str(link_obj.id), "member_role": member_role},
    )
    await db.commit()
    await dispatch_fcm_to_users_async(
        db=db,
        recipient_user_ids=[target_patient_id],
        title_ar="دائرة الرعاية — سَنَد",
        body_ar=f"انضم ({c.user.full_name}) إلى دائرة رعايتك.",
        data={"route": "/care-circle"},
    )
    return {
        "id": str(link_obj.id),
        "patient_id": str(link_obj.patient_id),
        "member_id": str(link_obj.member_id),
        "member_role": str(link_obj.member_role),
        "connection_status": str(link_obj.connection_status),
        "can_receive_med_alerts": bool(link_obj.can_receive_med_alerts),
        "can_view_daily_vitals": bool(link_obj.can_view_daily_vitals),
        "can_receive_sos_alerts": bool(link_obj.can_receive_sos_alerts),
        "can_edit_med_schedule": bool(link_obj.can_edit_med_schedule),
    }


@router.get("/care-circle/patients")
async def list_linked_patients_for_member(
    ctx: AuthenticatedContext | None = Depends(get_authenticated_context),
    db: Any = Depends(get_async_db),
) -> list[dict[str, Any]]:
    """Lists all patients managed by the authenticated Caregiver or Approved Doctor."""
    c = _require_ctx(ctx)
    if not _use_live_db(db):
        return []
    from sqlalchemy import select
    from app.core.timezone_utils import now_cairo
    from app.models.orm_models import CareCircleLink, DoctorProfile, DoseLog, PatientProfile, SosIncident, User, VitalReading

    m_uuid = sanitize_uuid(c.user.id, field_name="sub")
    if str(c.user.role) == "DOCTOR":
        doc_ver = (
            await db.execute(select(DoctorProfile.verification_status).where(DoctorProfile.user_id == m_uuid))
        ).scalar_one_or_none()
        if str(doc_ver or "") != "APPROVED":
            return []
    rows = (
        await db.execute(
            select(CareCircleLink, User, PatientProfile)
            .join(User, User.id == CareCircleLink.patient_id)
            .outerjoin(PatientProfile, PatientProfile.user_id == User.id)
            .where(
                CareCircleLink.member_id == m_uuid,
                CareCircleLink.connection_status == "ACTIVE",
                User.deleted_at.is_(None),
            )
        )
    ).all()
    if not rows:
        return []

    pat_ids = [pat.id for _lnk, pat, _prof in rows]
    today_local = now_cairo().date()
    curr_year = datetime.now(timezone.utc).year

    dose_rows = (
        await db.execute(
            select(DoseLog.patient_id, DoseLog.status)
            .where(DoseLog.patient_id.in_(pat_ids), DoseLog.scheduled_date_local == today_local)
        )
    ).all()
    dose_counts: dict[uuid.UUID, list[int]] = {}
    for p_id, st in dose_rows:
        pair = dose_counts.setdefault(p_id, [0, 0])
        pair[1] += 1
        if str(st) == "TAKEN":
            pair[0] += 1

    vital_rows = (
        await db.execute(
            select(VitalReading)
            .where(VitalReading.patient_id.in_(pat_ids))
            .order_by(VitalReading.recorded_at.desc())
        )
    ).scalars().all()
    latest_vitals: dict[uuid.UUID, VitalReading] = {}
    for v in vital_rows:
        latest_vitals.setdefault(v.patient_id, v)

    sos_rows = (
        await db.execute(
            select(SosIncident)
            .where(SosIncident.patient_id.in_(pat_ids), SosIncident.status == "ACTIVE")
            .order_by(SosIncident.created_at.desc())
        )
    ).scalars().all()
    active_sos_map: dict[uuid.UUID, str] = {}
    for s in sos_rows:
        active_sos_map.setdefault(s.patient_id, str(s.id))

    out: list[dict[str, Any]] = []
    for lnk, pat, prof in rows:
        can_vitals = bool(lnk.can_view_daily_vitals)
        can_meds = bool(lnk.can_receive_med_alerts)
        can_sos = bool(lnk.can_receive_sos_alerts)
        taken_cnt, total_cnt = dose_counts.get(pat.id, [0, 0])
        lv = latest_vitals.get(pat.id) if can_vitals else None
        bp_label = (
            f"{lv.systolic_bp}/{lv.diastolic_bp}"
            if lv is not None and lv.systolic_bp is not None and lv.diastolic_bp is not None
            else None
        )
        out.append(
            {
                "patient_id": str(pat.id),
                "full_name_ar": pat.full_name,
                "public_sanad_code": pat.public_sanad_code,
                "phone_e164": f"{pat.phone_country_code}{pat.phone_number}",
                "birth_year": pat.birth_year,
                "age_years": max(0, curr_year - int(pat.birth_year or 1955)),
                "blood_type": prof.blood_type if (prof and can_vitals) else None,
                "chronic_condition_title": prof.chronic_condition_title if (prof and can_vitals) else None,
                "clinical_status": prof.clinical_status if (prof and can_vitals) else None,
                "home_address_ar": prof.home_address_ar if (prof and can_sos) else None,
                "last_known_latitude": float(prof.last_known_latitude) if (prof and can_sos and prof.last_known_latitude is not None) else None,
                "last_known_longitude": float(prof.last_known_longitude) if (prof and can_sos and prof.last_known_longitude is not None) else None,
                "completed_doses_today": taken_cnt if can_meds else 0,
                "total_doses_today": total_cnt if can_meds else 0,
                "latest_bp_label": bp_label,
                "latest_pulse_bpm": lv.heart_rate_bpm if lv else None,
                "latest_glucose_mg_dl": lv.glucose_mg_dl if lv else None,
                "latest_vital_status": str(lv.evaluation_status) if lv else (prof.clinical_status if (prof and can_vitals) else None),
                "active_sos_incident_id": active_sos_map.get(pat.id) if can_sos else None,
                "permissions": {
                    "can_receive_med_alerts": can_meds,
                    "can_view_daily_vitals": can_vitals,
                    "can_receive_sos_alerts": can_sos,
                    "can_edit_med_schedule": bool(lnk.can_edit_med_schedule),
                },
            }
        )
    return out


@router.get("/care-circle/members", operation_id="listCareCircleMembers")
async def list_care_circle_members(
    patient_id: str | None = Depends(RequireCareCirclePermission("can_view_daily_vitals")),
    db: Any = Depends(get_async_db),
) -> list[dict[str, Any]]:
    pid = _require_patient(patient_id)
    if not _use_live_db(db):
        return [
            {
                **lnk,
                "member_name_ar": (ledger.users.get(str(lnk["member_id"])) or {}).get("full_name_ar", ""),
                "public_sanad_code": (ledger.users.get(str(lnk["member_id"])) or {}).get("public_sanad_code", ""),
            }
            for lnk in ledger.care_circle_links.values()
            if lnk.get("patient_id") == pid and lnk.get("connection_status") == "ACTIVE"
        ]

    from sqlalchemy import select
    from app.models.orm_models import CareCircleLink, DoctorProfile, User

    p_uuid = sanitize_uuid(pid, field_name="patient_id")
    rows = (
        await db.execute(
            select(CareCircleLink, User, DoctorProfile)
            .join(User, User.id == CareCircleLink.member_id)
            .outerjoin(DoctorProfile, DoctorProfile.user_id == User.id)
            .where(CareCircleLink.patient_id == p_uuid, CareCircleLink.connection_status == "ACTIVE")
        )
    ).all()
    return [
        {
            "id": str(lnk.id),
            "patient_id": str(lnk.patient_id),
            "member_id": str(lnk.member_id),
            "public_sanad_code": u.public_sanad_code,
            "member_name_ar": u.full_name,
            "phone_e164": f"{u.phone_country_code}{u.phone_number}",
            "member_role": str(lnk.member_role),
            "kinship_with_patient": str(lnk.kinship_with_patient) if lnk.kinship_with_patient else None,
            "is_primary_supervisor": bool(lnk.is_primary_supervisor),
            "specialty_title": d.specialty_title if d else None,
            "connection_status": str(lnk.connection_status),
            "can_receive_med_alerts": bool(lnk.can_receive_med_alerts),
            "can_view_daily_vitals": bool(lnk.can_view_daily_vitals),
            "can_receive_sos_alerts": bool(lnk.can_receive_sos_alerts),
            "can_edit_med_schedule": bool(lnk.can_edit_med_schedule),
        }
        for lnk, u, d in rows
    ]


@router.patch("/care-circle/links/{link_id}", operation_id="updateCareCirclePermissions")
async def update_care_circle_permissions(
    link_id: str,
    payload: dict[str, Any] = Body(default_factory=dict),
    ctx: AuthenticatedContext | None = Depends(get_authenticated_context),
    db: Any = Depends(get_async_db),
) -> dict[str, Any]:
    c = _require_ctx(ctx)
    if not _use_live_db(db):
        link = ledger.care_circle_links.get(link_id)
        if not link:
            raise HTTPException(status_code=status.HTTP_404_NOT_FOUND, detail="LINK_NOT_FOUND")
        if str(link["patient_id"]) != str(c.user.id) and c.user.role != "ADMIN":
            raise HTTPException(status_code=status.HTTP_403_FORBIDDEN, detail="ONLY_PATIENT_CAN_EDIT_LINK")
        for flag in ("can_receive_med_alerts", "can_view_daily_vitals", "can_receive_sos_alerts", "can_edit_med_schedule"):
            if flag in payload:
                link[flag] = bool(payload[flag])
        return link

    from sqlalchemy import select
    from app.models.orm_models import CareCircleLink

    l_uuid = sanitize_uuid(link_id, field_name="link_id")
    link_obj = (await db.execute(select(CareCircleLink).where(CareCircleLink.id == l_uuid))).scalar_one_or_none()
    if link_obj is None:
        raise HTTPException(status_code=status.HTTP_404_NOT_FOUND, detail="LINK_NOT_FOUND")
    if str(link_obj.patient_id) != str(c.user.id) and str(c.user.role) != "ADMIN":
        raise HTTPException(status_code=status.HTTP_403_FORBIDDEN, detail="ONLY_PATIENT_CAN_EDIT_LINK")

    for flag in ("can_receive_med_alerts", "can_view_daily_vitals", "can_receive_sos_alerts", "can_edit_med_schedule", "is_primary_supervisor"):
        if flag in payload:
            setattr(link_obj, flag, bool(payload[flag]))
    await append_tamper_evident_audit_log(
        db,
        actor_user_id=c.user.id,
        patient_id=link_obj.patient_id,
        event_category="QR_LINK_CHANGE",
        event_action="CARE_CIRCLE_PERMISSIONS_UPDATED",
        payload_json={"link_id": link_id, "updates": payload},
    )
    await db.commit()
    return {
        "id": str(link_obj.id),
        "can_receive_med_alerts": bool(link_obj.can_receive_med_alerts),
        "can_view_daily_vitals": bool(link_obj.can_view_daily_vitals),
        "can_receive_sos_alerts": bool(link_obj.can_receive_sos_alerts),
        "can_edit_med_schedule": bool(link_obj.can_edit_med_schedule),
    }


@router.delete("/care-circle/links/{link_id}", operation_id="revokeCareCircleLink")
async def revoke_care_circle_link(
    link_id: str,
    ctx: AuthenticatedContext | None = Depends(get_authenticated_context),
    db: Any = Depends(get_async_db),
) -> dict[str, Any]:
    c = _require_ctx(ctx)
    if not _use_live_db(db):
        link = ledger.care_circle_links.get(link_id)
        if not link:
            raise HTTPException(status_code=status.HTTP_404_NOT_FOUND, detail="LINK_NOT_FOUND")
        if str(link["patient_id"]) != str(c.user.id) and str(link["member_id"]) != str(c.user.id):
            raise HTTPException(status_code=status.HTTP_403_FORBIDDEN, detail="FORBIDDEN_REVOKE")
        link["connection_status"] = "REVOKED"
        evicted = await revoke_member_realtime_access(str(link["patient_id"]), str(link["member_id"]))
        return {"revoked": True, "link_id": link_id, "evicted_sids": evicted}

    from sqlalchemy import select
    from app.models.orm_models import CareCircleLink

    l_uuid = sanitize_uuid(link_id, field_name="link_id")
    link_obj = (await db.execute(select(CareCircleLink).where(CareCircleLink.id == l_uuid))).scalar_one_or_none()
    if link_obj is None:
        raise HTTPException(status_code=status.HTTP_404_NOT_FOUND, detail="LINK_NOT_FOUND")
    if str(link_obj.patient_id) != str(c.user.id) and str(link_obj.member_id) != str(c.user.id):
        raise HTTPException(status_code=status.HTTP_403_FORBIDDEN, detail="FORBIDDEN_REVOKE")

    link_obj.connection_status = "REVOKED"
    link_obj.revoked_at = datetime.now(timezone.utc)
    await append_tamper_evident_audit_log(
        db,
        actor_user_id=c.user.id,
        patient_id=link_obj.patient_id,
        event_category="QR_LINK_CHANGE",
        event_action="CARE_CIRCLE_LINK_REVOKED",
        payload_json={"link_id": link_id, "member_id": str(link_obj.member_id)},
    )
    await db.commit()
    evicted = await revoke_member_realtime_access(str(link_obj.patient_id), str(link_obj.member_id))
    return {"revoked": True, "link_id": link_id, "evicted_sids": evicted}


async def _authorize_room_access(
    db: Any | None,
    room_id: str,
    ctx: AuthenticatedContext,
    *,
    expected_patient_id: str | None = None,
) -> Any:
    if db is None:
        room = ledger.chat_rooms.get(room_id)
        if not room:
            raise HTTPException(status_code=status.HTTP_404_NOT_FOUND, detail="CHAT_ROOM_NOT_FOUND")
        if expected_patient_id and str(room.get("patient_id")) != expected_patient_id:
            raise HTTPException(status_code=status.HTTP_403_FORBIDDEN, detail="FORBIDDEN_CHAT_ROOM_PATIENT_MISMATCH")
        uid = str(ctx.user.id)
        if uid not in (str(room.get("patient_id")), str(room.get("participant_id"))):
            raise HTTPException(status_code=status.HTTP_403_FORBIDDEN, detail="FORBIDDEN_CHAT_ROOM_IDOR")
        return room

    from sqlalchemy import select
    from app.models.orm_models import ChatRoom

    r_uuid = sanitize_uuid(room_id, field_name="room_id")
    room = (await db.execute(select(ChatRoom).where(ChatRoom.id == r_uuid))).scalar_one_or_none()
    if room is None:
        raise HTTPException(status_code=status.HTTP_404_NOT_FOUND, detail="CHAT_ROOM_NOT_FOUND")
    if expected_patient_id and str(room.patient_id) != expected_patient_id:
        raise HTTPException(status_code=status.HTTP_403_FORBIDDEN, detail="FORBIDDEN_CHAT_ROOM_PATIENT_MISMATCH")
    uid = str(ctx.user.id)
    if uid not in (str(room.patient_id), str(room.participant_id)):
        raise HTTPException(status_code=status.HTTP_403_FORBIDDEN, detail="FORBIDDEN_CHAT_ROOM_IDOR")
    return room


@router.get("/chat/rooms", operation_id="listChatRooms")
async def list_chat_rooms(
    patient_id: str | None = Depends(RequireCareCirclePermission("can_view_daily_vitals")),
    ctx: AuthenticatedContext | None = Depends(get_authenticated_context),
    db: Any = Depends(get_async_db),
) -> list[dict[str, Any]]:
    pid = _require_patient(patient_id)
    if not _use_live_db(db):
        return [r for r in ledger.chat_rooms.values() if r.get("patient_id") == pid]

    from sqlalchemy import select
    from app.models.orm_models import ChatRoom, User

    p_uuid = sanitize_uuid(pid, field_name="patient_id")
    stmt = (
        select(ChatRoom, User)
        .join(User, User.id == ChatRoom.participant_id)
        .where(ChatRoom.patient_id == p_uuid)
        .order_by(ChatRoom.last_message_at.desc())
    )
    if ctx is not None and str(ctx.user.role) != "PATIENT":
        m_uuid = sanitize_uuid(ctx.user.id, field_name="actor")
        stmt = stmt.where(ChatRoom.participant_id == m_uuid)

    rows = (await db.execute(stmt)).all()
    return [
        {
            "id": str(r.id),
            "patient_id": str(r.patient_id),
            "participant_id": str(r.participant_id),
            "participant_name_ar": u.full_name,
            "participant_role": str(r.participant_role),
            "last_message_preview": r.last_message_preview or "",
            "last_message_at": r.last_message_at.isoformat() if r.last_message_at else None,
        }
        for r, u in rows
    ]


@router.post("/chat/rooms", status_code=status.HTTP_201_CREATED, operation_id="createOrGetChatRoom")
async def create_or_get_chat_room(
    payload: dict[str, Any] = Body(default_factory=dict),
    patient_id: str | None = Depends(RequireCareCirclePermission("can_view_daily_vitals")),
    db: Any = Depends(get_async_db),
) -> dict[str, Any]:
    pid = _require_patient(patient_id)
    participant_id = str(payload.get("participant_id") or "")
    if not participant_id:
        raise HTTPException(status_code=status.HTTP_422_UNPROCESSABLE_ENTITY, detail="PARTICIPANT_ID_REQUIRED")

    if not _use_live_db(db):
        for r in ledger.chat_rooms.values():
            if r.get("patient_id") == pid and r.get("participant_id") == participant_id:
                return r
        room_id = f"room_{uuid.uuid4().hex[:10]}"
        room = {
            "id": room_id,
            "patient_id": pid,
            "participant_id": participant_id,
            "participant_name_ar": str((ledger.users.get(participant_id) or {}).get("full_name_ar") or ""),
            "participant_role": str(payload.get("participant_role") or "CAREGIVER"),
            "last_message_preview": "",
        }
        ledger.chat_rooms[room_id] = room
        return room

    from sqlalchemy import select
    from app.models.orm_models import CareCircleLink, ChatRoom, User

    p_uuid = sanitize_uuid(pid, field_name="patient_id")
    m_uuid = sanitize_uuid(participant_id, field_name="participant_id")
    existing = (
        await db.execute(select(ChatRoom).where(ChatRoom.patient_id == p_uuid, ChatRoom.participant_id == m_uuid))
    ).scalar_one_or_none()
    participant = (await db.execute(select(User).where(User.id == m_uuid))).scalar_one_or_none()
    if participant is None:
        raise HTTPException(status_code=status.HTTP_404_NOT_FOUND, detail="PARTICIPANT_NOT_FOUND")

    # Ensure active care circle link exists between patient and participant
    lnk = (
        await db.execute(
            select(CareCircleLink.id).where(
                CareCircleLink.patient_id == p_uuid, CareCircleLink.member_id == m_uuid, CareCircleLink.connection_status == "ACTIVE"
            )
        )
    ).scalar_one_or_none()
    if lnk is None:
        raise HTTPException(status_code=status.HTTP_403_FORBIDDEN, detail="PARTICIPANT_NOT_IN_ACTIVE_CARE_CIRCLE")

    if existing is None:
        existing = ChatRoom(
            id=uuid.uuid4(),
            patient_id=p_uuid,
            participant_id=m_uuid,
            participant_role=str(participant.role),
        )
        db.add(existing)
        await db.commit()

    return {
        "id": str(existing.id),
        "patient_id": str(existing.patient_id),
        "participant_id": str(existing.participant_id),
        "participant_name_ar": participant.full_name,
        "participant_role": str(existing.participant_role),
        "last_message_preview": existing.last_message_preview or "",
    }


@router.get("/chat/rooms/{room_id}/messages", operation_id="listChatMessages")
async def list_chat_messages(
    room_id: str,
    patient_id: str | None = Depends(RequireCareCirclePermission("can_view_daily_vitals")),
    ctx: AuthenticatedContext | None = Depends(get_authenticated_context),
    db: Any = Depends(get_async_db),
) -> list[dict[str, Any]]:
    pid = _require_patient(patient_id)
    if ctx is not None:
        await _authorize_room_access(db, room_id, ctx, expected_patient_id=pid)
    if not _use_live_db(db):
        return ledger.chat_messages.get(room_id, [])

    from sqlalchemy import select
    from app.models.orm_models import ChatMessage, User

    r_uuid = sanitize_uuid(room_id, field_name="room_id")
    rows = (
        await db.execute(
            select(ChatMessage, User.full_name)
            .join(User, User.id == ChatMessage.sender_id)
            .where(ChatMessage.room_id == r_uuid)
            .order_by(ChatMessage.created_at.asc())
            .limit(100)
        )
    ).all()
    out: list[dict[str, Any]] = []
    for m, sender_name in rows:
        media_url = (
            generate_presigned_get_url(bucket=settings.minio_bucket_clinical, object_key=m.media_s3_key)
            if m.media_s3_key
            else None
        )
        out.append(
            {
                "id": str(m.id),
                "room_id": str(m.room_id),
                "sender_id": str(m.sender_id),
                "sender_name_ar": sender_name,
                "message_type": m.message_type,
                "content_text": m.content_text,
                "media_url": media_url,
                "created_at": m.created_at.isoformat(),
            }
        )
    return out


@router.post("/chat/rooms/{room_id}/messages", status_code=status.HTTP_201_CREATED, operation_id="sendChatMessage")
async def send_chat_message(
    room_id: str,
    payload: dict[str, Any] = Body(default_factory=dict),
    patient_id: str | None = Depends(RequireCareCirclePermission("can_view_daily_vitals")),
    claims: dict[str, Any] | None = Depends(verify_jwt_access_token_claims),
    ctx: AuthenticatedContext | None = Depends(get_authenticated_context),
    db: Any = Depends(get_async_db),
) -> dict[str, Any]:
    pid = _require_patient(patient_id)
    sender_id = str(claims["sub"]) if claims and "sub" in claims else (str(ctx.user.id) if ctx else pid)
    if ctx is not None:
        await _authorize_room_access(db, room_id, ctx, expected_patient_id=pid)

    msg_type = str(payload.get("message_type") or "TEXT").upper()
    if msg_type not in ("TEXT", "QUICK_REPLY", "VOICE_NOTE", "IMAGE", "SYSTEM_ALERT"):
        msg_type = "TEXT"
    content_text = str(payload.get("content_text") or "").strip()
    media_s3_key: str | None = None
    max_media_bytes = 10 * 1024 * 1024
    if payload.get("media_base64"):
        try:
            raw = base64.b64decode(str(payload["media_base64"]).strip(), validate=True)
        except Exception as exc:
            raise HTTPException(status_code=status.HTTP_422_UNPROCESSABLE_ENTITY, detail="INVALID_BASE64_MEDIA") from exc
        if len(raw) > max_media_bytes:
            raise HTTPException(status_code=status.HTTP_422_UNPROCESSABLE_ENTITY, detail="MEDIA_EXCEEDS_10MB_LIMIT")
        if msg_type == "IMAGE":
            if raw.startswith(b"\x89PNG\r\n\x1a\n"):
                ext, ctype = "png", "image/png"
            elif raw.startswith(b"\xff\xd8\xff"):
                ext, ctype = "jpg", "image/jpeg"
            else:
                raise HTTPException(status_code=status.HTTP_422_UNPROCESSABLE_ENTITY, detail="INVALID_IMAGE_MAGIC_BYTES")
        else:
            if raw.startswith(b"OggS"):
                ext, ctype = "ogg", "audio/ogg"
            elif raw.startswith(b"RIFF") and raw[8:12] == b"WAVE":
                ext, ctype = "wav", "audio/wav"
            elif raw.startswith((b"ID3", b"\xff\xfb", b"\xff\xf3")):
                ext, ctype = "mp3", "audio/mpeg"
            elif b"ftyp" in raw[4:12]:
                ext, ctype = "m4a", "audio/mp4"
            else:
                raise HTTPException(status_code=status.HTTP_422_UNPROCESSABLE_ENTITY, detail="INVALID_AUDIO_MAGIC_BYTES")
        media_s3_key = f"chat/{room_id}/{uuid.uuid4()}.{ext}"
        await upload_bytes_to_s3(
            bucket=settings.minio_bucket_clinical,
            object_key=media_s3_key,
            data=raw,
            content_type=ctype,
        )

    raw_idem = str(payload.get("idempotency_key") or uuid.uuid4().hex).strip()
    idem_key = f"{room_id}:{raw_idem}"[:64]

    if not _use_live_db(db):
        msg = {
            "id": str(uuid.uuid4()),
            "room_id": room_id,
            "sender_id": sender_id,
            "message_type": msg_type,
            "content_text": content_text,
            "created_at": datetime.now(timezone.utc).isoformat(),
        }
        ledger.chat_messages.setdefault(room_id, []).append(msg)
        if room_id in ledger.chat_rooms:
            ledger.chat_rooms[room_id]["last_message_preview"] = content_text
        await emit_sanad_event("chat:message_received", {**msg, "patient_id": pid}, room=f"chat_room:{room_id}")
        await emit_sanad_event("chat:message_received", {**msg, "patient_id": pid}, room=f"patient_stream:{pid}")
        return msg

    from sqlalchemy import select
    from app.models.orm_models import ChatMessage, ChatRoom

    r_uuid = sanitize_uuid(room_id, field_name="room_id")
    s_uuid = sanitize_uuid(sender_id, field_name="sender_id")
    existing = (
        await db.execute(
            select(ChatMessage).where(
                ChatMessage.room_id == r_uuid,
                ChatMessage.idempotency_key.in_([idem_key, raw_idem[:64]]),
            )
        )
    ).scalar_one_or_none()
    if existing is not None:
        return {"id": str(existing.id), "room_id": room_id, "content_text": existing.content_text, "idempotent_replay": True}

    room = (await db.execute(select(ChatRoom).where(ChatRoom.id == r_uuid))).scalar_one_or_none()
    if room is None:
        raise HTTPException(status_code=status.HTTP_404_NOT_FOUND, detail="CHAT_ROOM_NOT_FOUND")

    msg_obj = ChatMessage(
        id=uuid.uuid4(),
        room_id=r_uuid,
        sender_id=s_uuid,
        message_type=msg_type,
        content_text=content_text,
        media_s3_key=media_s3_key,
        idempotency_key=idem_key,
    )
    db.add(msg_obj)
    room.last_message_preview = content_text[:120] or f"[{msg_type}]"
    room.last_message_at = datetime.now(timezone.utc)
    await db.commit()

    out = {
        "id": str(msg_obj.id),
        "room_id": str(room.id),
        "patient_id": str(room.patient_id),
        "sender_id": sender_id,
        "message_type": msg_type,
        "content_text": content_text,
        "media_url": generate_presigned_get_url(bucket=settings.minio_bucket_clinical, object_key=media_s3_key)
        if media_s3_key
        else None,
        "created_at": datetime.now(timezone.utc).isoformat(),
    }
    await emit_sanad_event("chat:message_received", out, room=f"chat_room:{room.id}")
    recipient = str(room.participant_id) if str(room.patient_id) == sender_id else str(room.patient_id)
    await emit_sanad_event("chat:message_received", out, room=f"user:{recipient}")
    await dispatch_fcm_to_users_async(
        db=db,
        recipient_user_ids=[recipient],
        title_ar="رسالة جديدة في سَنَد",
        body_ar=content_text[:100] or "رسالة وسائط جديدة",
        data={"route": f"/chat/rooms/{room_id}", "room_id": room_id, "patient_id": str(room.patient_id)},
        high_priority=False,
    )
    return out


@router.get("/doctor-notes", operation_id="listDoctorClinicalNotes")
async def list_doctor_clinical_notes(
    patient_id: str | None = Depends(RequireCareCirclePermission("can_view_daily_vitals")),
    db: Any = Depends(get_async_db),
) -> list[dict[str, Any]]:
    pid = _require_patient(patient_id)
    if not _use_live_db(db):
        return [n for n in ledger.doctor_notes.values() if n.get("patient_id") == pid]

    from sqlalchemy import select
    from app.models.orm_models import DoctorNote, User

    p_uuid = sanitize_uuid(pid, field_name="patient_id")
    rows = (
        await db.execute(
            select(DoctorNote, User.full_name)
            .join(User, User.id == DoctorNote.author_user_id)
            .where(DoctorNote.patient_id == p_uuid)
            .order_by(DoctorNote.created_at.desc())
        )
    ).all()
    return [
        {
            "id": str(n.id),
            "patient_id": str(n.patient_id),
            "author_user_id": str(n.author_user_id),
            "author_name_ar": author_name,
            "note_text_ar": n.note_text_ar,
            "assessment_ar": n.assessment_ar,
            "plan_recommendations_ar": n.plan_recommendations_ar,
            "follow_up_date": n.follow_up_date.isoformat() if n.follow_up_date else None,
            "is_pinned_clinical_recommendation": bool(n.is_pinned_clinical_recommendation),
            "created_at": n.created_at.isoformat(),
        }
        for n, author_name in rows
    ]


@router.post("/doctor-notes", status_code=status.HTTP_201_CREATED, operation_id="createDoctorClinicalNote")
async def create_doctor_clinical_note(
    payload: dict[str, Any] = Body(default_factory=dict),
    patient_id: str | None = Depends(RequireCareCirclePermission("can_view_daily_vitals")),
    ctx: AuthenticatedContext | None = Depends(get_authenticated_context),
    db: Any = Depends(get_async_db),
) -> dict[str, Any]:
    pid = _require_patient(patient_id)
    c = _require_ctx(ctx)
    if c.user.role != "DOCTOR" or getattr(c.user.doctor_profile, "verification_status", None) != "APPROVED":
        raise HTTPException(status_code=status.HTTP_403_FORBIDDEN, detail="APPROVED_DOCTOR_ONLY")
    note_text = str(payload.get("note_text_ar") or "").strip()
    if not note_text:
        raise HTTPException(status_code=status.HTTP_422_UNPROCESSABLE_ENTITY, detail="NOTE_TEXT_REQUIRED")

    if not _use_live_db(db):
        note_id = f"note-{uuid.uuid4().hex[:8]}"
        note = {
            "id": note_id,
            "patient_id": pid,
            "author_user_id": str(c.user.id),
            "note_text_ar": note_text,
            "is_pinned_clinical_recommendation": bool(payload.get("is_pinned_clinical_recommendation", True)),
        }
        ledger.doctor_notes[note_id] = note
        return note

    from app.models.orm_models import DoctorNote

    p_uuid = sanitize_uuid(pid, field_name="patient_id")
    n_obj = DoctorNote(
        id=uuid.uuid4(),
        patient_id=p_uuid,
        author_user_id=c.user.id,
        author_role="DOCTOR",
        note_text_ar=note_text,
        assessment_ar=payload.get("assessment_ar"),
        plan_recommendations_ar=payload.get("plan_recommendations_ar"),
        is_pinned_clinical_recommendation=bool(payload.get("is_pinned_clinical_recommendation", True)),
    )
    db.add(n_obj)
    await db.commit()
    return {
        "id": str(n_obj.id),
        "patient_id": pid,
        "author_user_id": str(c.user.id),
        "note_text_ar": n_obj.note_text_ar,
        "assessment_ar": n_obj.assessment_ar,
        "plan_recommendations_ar": n_obj.plan_recommendations_ar,
        "is_pinned_clinical_recommendation": bool(n_obj.is_pinned_clinical_recommendation),
    }


@router.patch("/doctor-notes/{note_id}", operation_id="updateDoctorClinicalNote")
async def update_doctor_clinical_note(
    note_id: str,
    payload: dict[str, Any] = Body(default_factory=dict),
    patient_id: str | None = Depends(RequireCareCirclePermission("can_view_daily_vitals")),
    ctx: AuthenticatedContext | None = Depends(get_authenticated_context),
    db: Any = Depends(get_async_db),
) -> dict[str, Any]:
    _require_patient(patient_id)
    c = _require_ctx(ctx)
    if c.user.role != "DOCTOR":
        raise HTTPException(status_code=status.HTTP_403_FORBIDDEN, detail="DOCTOR_ONLY")
    if not _use_live_db(db):
        note = ledger.doctor_notes.get(note_id)
        if not note:
            raise HTTPException(status_code=status.HTTP_404_NOT_FOUND, detail="NOTE_NOT_FOUND")
        for f in ("note_text_ar", "is_pinned_clinical_recommendation"):
            if f in payload:
                note[f] = payload[f]
        return note

    from sqlalchemy import select
    from app.models.orm_models import DoctorNote

    n_uuid = sanitize_uuid(note_id, field_name="note_id")
    note = (await db.execute(select(DoctorNote).where(DoctorNote.id == n_uuid))).scalar_one_or_none()
    if note is None:
        raise HTTPException(status_code=status.HTTP_404_NOT_FOUND, detail="NOTE_NOT_FOUND")
    if str(note.author_user_id) != str(c.user.id):
        raise HTTPException(status_code=status.HTTP_403_FORBIDDEN, detail="ONLY_NOTE_AUTHOR_CAN_EDIT")
    if "note_text_ar" in payload:
        note.note_text_ar = str(payload["note_text_ar"])
    if "assessment_ar" in payload:
        note.assessment_ar = payload["assessment_ar"]
    if "plan_recommendations_ar" in payload:
        note.plan_recommendations_ar = payload["plan_recommendations_ar"]
    if "is_pinned_clinical_recommendation" in payload:
        note.is_pinned_clinical_recommendation = bool(payload["is_pinned_clinical_recommendation"])
    await db.commit()
    return {"id": str(note.id), "note_text_ar": note.note_text_ar, "is_pinned_clinical_recommendation": note.is_pinned_clinical_recommendation}


@router.get("/doctors/directory")
async def list_approved_doctors_directory(
    claims: dict[str, Any] | None = Depends(verify_jwt_access_token_claims),
    db: Any = Depends(get_async_db),
) -> list[dict[str, Any]]:
    if not claims or "sub" not in claims:
        raise HTTPException(status_code=status.HTTP_401_UNAUTHORIZED, detail="MISSING_BEARER_TOKEN")
    if not _use_live_db(db):
        return []
    from sqlalchemy import select
    from app.models.orm_models import DoctorProfile, User

    rows = (
        await db.execute(
            select(User, DoctorProfile)
            .join(DoctorProfile, DoctorProfile.user_id == User.id)
            .where(User.role == "DOCTOR", User.deleted_at.is_(None), DoctorProfile.verification_status == "APPROVED")
        )
    ).all()
    return [
        {
            "id": str(u.id),
            "doctor_id": str(u.id),
            "public_sanad_code": u.public_sanad_code,
            "full_name_ar": u.full_name,
            "phone_e164": f"{u.phone_country_code}{u.phone_number}",
            "specialty_title": d.specialty_title,
            "clinic_or_hospital_name": d.clinic_or_hospital_name,
            "is_available_for_urgent_sos": bool(d.is_available_for_urgent_sos),
        }
        for u, d in rows
    ]


@router.get("/appointments", operation_id="listAppointments")
async def list_appointments(
    ctx: AuthenticatedContext | None = Depends(get_authenticated_context),
    db: Any = Depends(get_async_db),
    x_active_patient_id: str | None = Header(default=None),
) -> list[dict[str, Any]]:
    c = _require_ctx(ctx)
    role = str(c.user.role)
    if not _use_live_db(db):
        if role == "DOCTOR" and not x_active_patient_id:
            return [a for a in ledger.appointments.values() if a.get("doctor_id") == str(c.user.id)]
        pid = str(x_active_patient_id or c.user.id)
        return [a for a in ledger.appointments.values() if a.get("patient_id") == pid]

    from sqlalchemy import select
    from sqlalchemy.orm import aliased
    from app.models.orm_models import Appointment, DoctorProfile, User

    DocUser = aliased(User)
    PatUser = aliased(User)
    curr_year = datetime.now(timezone.utc).year

    if role == "DOCTOR" and not x_active_patient_id:
        if getattr(c.user, "doctor_profile", None) is None or c.user.doctor_profile.verification_status != "APPROVED":
            raise HTTPException(
                status_code=status.HTTP_403_FORBIDDEN,
                detail="DOCTOR_PENDING_SYNDICATE_AUDIT: حسابك قيد مراجعة وتدقيق المؤهل العلمي",
            )
        rows = (
            await db.execute(
                select(Appointment, DocUser.full_name, DoctorProfile.specialty_title, PatUser.full_name, PatUser.birth_year)
                .join(DocUser, DocUser.id == Appointment.doctor_id)
                .outerjoin(DoctorProfile, DoctorProfile.user_id == DocUser.id)
                .join(PatUser, PatUser.id == Appointment.patient_id)
                .where(Appointment.doctor_id == sanitize_uuid(c.user.id, field_name="doctor_id"))
                .order_by(Appointment.scheduled_start_utc.asc())
            )
        ).all()
    else:
        pid = str(c.user.id) if role == "PATIENT" else str(x_active_patient_id or "")
        if not pid:
            raise HTTPException(status_code=status.HTTP_400_BAD_REQUEST, detail="MISSING_ACTIVE_PATIENT_ID_HEADER")
        if role != "PATIENT":
            allowed = await check_active_care_circle_link(
                actor_user_id=str(c.user.id),
                actor_role=role,
                patient_id=pid,
                db=db,
                required_flag="can_view_daily_vitals",
            )
            if not allowed:
                raise HTTPException(status_code=status.HTTP_403_FORBIDDEN, detail="FORBIDDEN_ABAC_PERMISSION:can_view_daily_vitals")
        p_uuid = sanitize_uuid(pid, field_name="patient_id")
        rows = (
            await db.execute(
                select(Appointment, DocUser.full_name, DoctorProfile.specialty_title, PatUser.full_name, PatUser.birth_year)
                .join(DocUser, DocUser.id == Appointment.doctor_id)
                .outerjoin(DoctorProfile, DoctorProfile.user_id == DocUser.id)
                .join(PatUser, PatUser.id == Appointment.patient_id)
                .where(Appointment.patient_id == p_uuid)
                .order_by(Appointment.scheduled_start_utc.asc())
            )
        ).all()

    return [
        {
            "id": str(a.id),
            "patient_id": str(a.patient_id),
            "patient_name_ar": pat_name,
            "patient_age_years": max(0, curr_year - int(pat_birth_year or 1955)),
            "doctor_id": str(a.doctor_id),
            "doctor_name_ar": doc_name,
            "specialty_title": spec,
            "appointment_type_ar": a.appointment_type_ar,
            "visit_mode": a.visit_mode,
            "clinic_room_label_ar": a.clinic_room_label_ar,
            "scheduled_start_utc": a.scheduled_start_utc.isoformat(),
            "duration_minutes": int(a.duration_minutes),
            "status": str(a.status),
        }
        for a, doc_name, spec, pat_name, pat_birth_year in rows
    ]


@router.post("/appointments", status_code=status.HTTP_201_CREATED, operation_id="bookAppointment")
async def book_appointment(
    payload: dict[str, Any] = Body(default_factory=dict),
    patient_id: str | None = Depends(RequireCareCirclePermission("can_edit_med_schedule")),
    db: Any = Depends(get_async_db),
) -> dict[str, Any]:
    pid = _require_patient(patient_id)
    doctor_id = str(payload.get("doctor_id") or "")
    start_iso = str(payload.get("scheduled_start_utc") or "").strip()
    if not doctor_id or not start_iso:
        raise HTTPException(status_code=status.HTTP_422_UNPROCESSABLE_ENTITY, detail="DOCTOR_AND_SCHEDULED_START_REQUIRED")

    if not _use_live_db(db):
        appt_id = f"appt-{uuid.uuid4().hex[:8]}"
        appt = {
            "id": appt_id,
            "patient_id": pid,
            "doctor_id": doctor_id,
            "appointment_type_ar": str(payload.get("appointment_type_ar") or "كشف متابعة"),
            "visit_mode": str(payload.get("visit_mode") or "IN_CLINIC"),
            "scheduled_start_utc": start_iso,
            "status": "UPCOMING",
        }
        ledger.appointments[appt_id] = appt
        return appt

    from sqlalchemy import select
    from app.models.orm_models import Appointment, CareCircleLink, DoctorProfile, Notification

    p_uuid = sanitize_uuid(pid, field_name="patient_id")
    d_uuid = sanitize_uuid(doctor_id, field_name="doctor_id")
    doc = (
        await db.execute(select(DoctorProfile).where(DoctorProfile.user_id == d_uuid, DoctorProfile.verification_status == "APPROVED"))
    ).scalar_one_or_none()
    if doc is None:
        raise HTTPException(status_code=status.HTTP_404_NOT_FOUND, detail="APPROVED_DOCTOR_NOT_FOUND")

    start_dt = datetime.fromisoformat(start_iso.replace("Z", "+00:00"))
    if start_dt.tzinfo is None:
        start_dt = start_dt.replace(tzinfo=timezone.utc)
    duration = max(15, min(120, int(payload.get("duration_minutes", 30))))

    overlap = (
        await db.execute(
            select(Appointment.id).where(
                Appointment.doctor_id == d_uuid,
                Appointment.status == "UPCOMING",
                Appointment.scheduled_start_utc >= start_dt - timedelta(minutes=25),
                Appointment.scheduled_start_utc <= start_dt + timedelta(minutes=25),
            )
        )
    ).scalar_one_or_none()
    if overlap is not None:
        raise HTTPException(status_code=status.HTTP_409_CONFLICT, detail="APPOINTMENT_SLOT_ALREADY_BOOKED")

    visit_mode = str(payload.get("visit_mode") or "IN_CLINIC").upper()
    if visit_mode not in ("IN_CLINIC", "REMOTE_VIDEO_AUDIO"):
        visit_mode = "IN_CLINIC"

    # Ensure active CareCircleLink between patient and approved doctor so doctor can review file at appointment time
    existing_doc_link = (
        await db.execute(select(CareCircleLink).where(CareCircleLink.patient_id == p_uuid, CareCircleLink.member_id == d_uuid))
    ).scalar_one_or_none()
    if existing_doc_link is None:
        db.add(
            CareCircleLink(
                id=uuid.uuid4(),
                patient_id=p_uuid,
                member_id=d_uuid,
                member_role="DOCTOR",
                kinship_with_patient="OTHER_RELATIVE",
                is_primary_supervisor=False,
                connection_status="ACTIVE",
                can_receive_med_alerts=True,
                can_view_daily_vitals=True,
                can_receive_sos_alerts=True,
                can_edit_med_schedule=True,
            )
        )

    appt = Appointment(
        id=uuid.uuid4(),
        patient_id=p_uuid,
        doctor_id=d_uuid,
        accompanying_caregiver_name=payload.get("accompanying_caregiver_name"),
        appointment_type_ar=str(payload.get("appointment_type_ar") or "متابعة طبية"),
        visit_mode=visit_mode,
        clinic_room_label_ar=doc.clinic_or_hospital_name,
        scheduled_start_utc=start_dt,
        duration_minutes=duration,
        status="UPCOMING",
    )
    db.add(appt)
    db.add(
        Notification(
            recipient_user_id=d_uuid,
            category="SYSTEM",
            title_ar="موعد طبي جديد",
            body_ar=f"تم حجز موعد ({appt.appointment_type_ar}) بتاريخ {start_dt.strftime('%Y-%m-%d %H:%M')}.",
            deep_link_route="/doctor/appointments",
        )
    )
    await db.commit()
    return {
        "id": str(appt.id),
        "patient_id": pid,
        "doctor_id": doctor_id,
        "appointment_type_ar": appt.appointment_type_ar,
        "visit_mode": appt.visit_mode,
        "scheduled_start_utc": appt.scheduled_start_utc.isoformat(),
        "status": "UPCOMING",
    }


@router.patch("/appointments/{appointment_id}", operation_id="updateAppointmentStatus")
async def update_appointment_status(
    appointment_id: str,
    payload: dict[str, Any] = Body(default_factory=dict),
    ctx: AuthenticatedContext | None = Depends(get_authenticated_context),
    db: Any = Depends(get_async_db),
    x_active_patient_id: str | None = Header(default=None),
) -> dict[str, Any]:
    c = _require_ctx(ctx)
    role = str(c.user.role)
    new_status = str(payload.get("status") or "COMPLETED").upper()
    if new_status not in ("UPCOMING", "COMPLETED", "CANCELLED"):
        raise HTTPException(status_code=status.HTTP_422_UNPROCESSABLE_ENTITY, detail="INVALID_APPOINTMENT_STATUS")
    if new_status == "COMPLETED" and role != "DOCTOR":
        raise HTTPException(status_code=status.HTTP_403_FORBIDDEN, detail="ONLY_DOCTOR_MAY_MARK_COMPLETED")

    if not _use_live_db(db):
        appt = ledger.appointments.get(appointment_id)
        if not appt:
            raise HTTPException(status_code=status.HTTP_404_NOT_FOUND, detail="APPOINTMENT_NOT_FOUND")
        if role == "PATIENT" and appt.get("patient_id") != str(c.user.id):
            raise HTTPException(status_code=status.HTTP_403_FORBIDDEN, detail="FORBIDDEN_APPOINTMENT")
        if role == "DOCTOR" and appt.get("doctor_id") != str(c.user.id):
            raise HTTPException(status_code=status.HTTP_403_FORBIDDEN, detail="FORBIDDEN_APPOINTMENT")
        appt["status"] = new_status
        return appt

    from sqlalchemy import select
    from app.models.orm_models import Appointment

    a_uuid = sanitize_uuid(appointment_id, field_name="appointment_id")
    appt = (await db.execute(select(Appointment).where(Appointment.id == a_uuid))).scalar_one_or_none()
    if appt is None:
        raise HTTPException(status_code=status.HTTP_404_NOT_FOUND, detail="APPOINTMENT_NOT_FOUND")
    if role == "PATIENT":
        if str(appt.patient_id) != str(c.user.id):
            raise HTTPException(status_code=status.HTTP_403_FORBIDDEN, detail="FORBIDDEN_APPOINTMENT")
    elif role == "DOCTOR":
        if str(appt.doctor_id) != str(c.user.id):
            raise HTTPException(status_code=status.HTTP_403_FORBIDDEN, detail="FORBIDDEN_APPOINTMENT")
    else:
        pid = str(x_active_patient_id or appt.patient_id)
        if pid != str(appt.patient_id):
            raise HTTPException(status_code=status.HTTP_403_FORBIDDEN, detail="FORBIDDEN_APPOINTMENT")
        allowed = await check_active_care_circle_link(
            actor_user_id=str(c.user.id),
            actor_role=role,
            patient_id=str(appt.patient_id),
            db=db,
            required_flag="can_edit_med_schedule",
        )
        if not allowed:
            raise HTTPException(status_code=status.HTTP_403_FORBIDDEN, detail="FORBIDDEN_ABAC_PERMISSION:can_edit_med_schedule")

    appt.status = new_status
    await db.commit()
    return {"id": str(appt.id), "status": str(appt.status)}


@router.get("/attachments")
async def list_medical_attachments(
    patient_id: str | None = Depends(RequireCareCirclePermission("can_view_daily_vitals")),
    db: Any = Depends(get_async_db),
) -> list[dict[str, Any]]:
    _use_live_db(db)
    pid = _require_patient(patient_id)
    from sqlalchemy import select
    from app.models.orm_models import MedicalAttachment

    p_uuid = sanitize_uuid(pid, field_name="patient_id")
    rows = (
        await db.execute(select(MedicalAttachment).where(MedicalAttachment.patient_id == p_uuid).order_by(MedicalAttachment.created_at.desc()))
    ).scalars().all()
    return [
        {
            "id": str(a.id),
            "category": a.category,
            "title_ar": a.title_ar,
            "mime_type": a.mime_type,
            "download_url": generate_presigned_get_url(bucket=settings.minio_bucket_clinical, object_key=a.file_s3_key),
            "is_viewed_by_doctor": bool(a.is_viewed_by_doctor),
            "created_at": a.created_at.isoformat(),
        }
        for a in rows
    ]


@router.post("/attachments", status_code=status.HTTP_201_CREATED)
async def upload_medical_attachment(
    request: Request,
    patient_id: str | None = Depends(RequireCareCirclePermission("can_edit_med_schedule")),
    ctx: AuthenticatedContext | None = Depends(get_authenticated_context),
    db: Any = Depends(get_async_db),
) -> dict[str, Any]:
    _use_live_db(db)
    pid = _require_patient(patient_id)
    c = _require_ctx(ctx)
    form = await request.form() if "multipart/form-data" in (request.headers.get("content-type") or "").lower() else None
    raw_bytes = b""
    category = "BLOOD_LAB"
    title_ar = "مرفق طبي"
    mime_type = "application/pdf"
    ext = "pdf"
    max_bytes = 10 * 1024 * 1024

    if form is not None:
        category = str(form.get("category") or "BLOOD_LAB").upper()
        title_ar = str(form.get("title_ar") or title_ar)
        f = form.get("file")
        if hasattr(f, "read"):
            raw_bytes = await f.read(max_bytes + 1)
            fname = str(getattr(f, "filename", "doc.pdf") or "doc.pdf").lower()
            if fname.endswith(".png"):
                ext, mime_type = "png", "image/png"
            elif fname.endswith((".jpg", ".jpeg")):
                ext, mime_type = "jpg", "image/jpeg"
    else:
        body = await request.json()
        category = str(body.get("category") or "BLOOD_LAB").upper()
        title_ar = str(body.get("title_ar") or title_ar)
        mime_type = str(body.get("mime_type") or mime_type)
        if body.get("file_base64"):
            try:
                raw_bytes = base64.b64decode(str(body["file_base64"]).strip(), validate=True)
            except Exception as exc:
                raise HTTPException(status_code=status.HTTP_422_UNPROCESSABLE_ENTITY, detail="INVALID_BASE64_FILE") from exc
            if "png" in mime_type:
                ext = "png"
            elif "jpeg" in mime_type or "jpg" in mime_type:
                ext = "jpg"

    if category not in ("BLOOD_LAB", "ECHO_CARDIOGRAM", "ECG", "RADIOLOGY", "VITALS_PDF_REPORT"):
        category = "BLOOD_LAB"
    if not raw_bytes or len(raw_bytes) > max_bytes:
        raise HTTPException(status_code=status.HTTP_422_UNPROCESSABLE_ENTITY, detail="VALID_FILE_UP_TO_10MB_REQUIRED")
    if not (raw_bytes.startswith(b"%PDF") or raw_bytes.startswith(b"\x89PNG\r\n\x1a\n") or raw_bytes.startswith(b"\xff\xd8\xff")):
        raise HTTPException(
            status_code=status.HTTP_422_UNPROCESSABLE_ENTITY,
            detail="INVALID_FILE_MAGIC_BYTES_ONLY_PDF_PNG_JPG_ALLOWED",
        )

    s3_key = f"attachments/{pid}/{uuid.uuid4()}.{ext}"
    await upload_bytes_to_s3(bucket=settings.minio_bucket_clinical, object_key=s3_key, data=raw_bytes, content_type=mime_type)

    from app.models.orm_models import MedicalAttachment

    att = MedicalAttachment(
        id=uuid.uuid4(),
        patient_id=sanitize_uuid(pid, field_name="patient_id"),
        uploaded_by_user_id=c.user.id,
        category=category,
        title_ar=title_ar[:200],
        file_s3_key=s3_key,
        mime_type=mime_type[:60],
    )
    db.add(att)
    await db.commit()
    return {
        "id": str(att.id),
        "category": category,
        "title_ar": att.title_ar,
        "download_url": generate_presigned_get_url(bucket=settings.minio_bucket_clinical, object_key=s3_key),
    }
