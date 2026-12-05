"""Health Vitals, Clinical Stability Score v2.5, BLE GATT Devices & 3-Level Emergency SOS Router."""

from __future__ import annotations

import os
import time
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
    status,
)
from app.core.config import settings
from app.core.metrics import metrics_registry
from app.core.security import (
    AuthenticatedContext,
    RequireCareCirclePermission,
    get_authenticated_context,
    sanitize_uuid,
    verify_jwt_access_token_claims,
)
from app.core.timezone_utils import now_cairo
from app.database import get_async_db
from app.services.audit_chain_service import append_tamper_evident_audit_log
from app.services.clinical_stability_calculator import VitalPoint, calculate_clinical_stability_7d
from app.services.livekit_egress_service import (
    ensure_livekit_room_and_start_egress,
    mint_livekit_room_token,
)
from app.services.runtime_ledger import ledger
from app.services.sms_and_fcm_dispatcher import dispatch_emergency_sms_async, dispatch_fcm_to_users_async
from app.sockets.realtime_hub import emit_sanad_event, redis_client
from app.workers.doctor_call_timeout_tasks import handle_doctor_sos_call_timeout_task

router = APIRouter()


def _use_live_db(db: Any | None) -> bool:
    if db is not None:
        return True
    if os.getenv("SANAD_USE_LIVE_DB", "1") != "0":
        raise HTTPException(
            status_code=status.HTTP_503_SERVICE_UNAVAILABLE,
            detail="DATABASE_SESSION_REQUIRED",
        )
    return False


def _require_patient(patient_id: str | None) -> str:
    if not patient_id:
        raise HTTPException(status_code=status.HTTP_401_UNAUTHORIZED, detail="PATIENT_AUTH_REQUIRED")
    return str(patient_id)


def _validate_vital_bounds(
    *,
    systolic: int | None,
    diastolic: int | None,
    heart_rate: int | None,
    spo2: int | None,
    temp_c: float | None,
    glucose: int | None,
) -> None:
    if systolic is not None and not (40 <= systolic <= 300):
        raise HTTPException(status_code=status.HTTP_422_UNPROCESSABLE_ENTITY, detail="SYSTOLIC_OUT_OF_RANGE")
    if diastolic is not None and not (20 <= diastolic <= 200):
        raise HTTPException(status_code=status.HTTP_422_UNPROCESSABLE_ENTITY, detail="DIASTOLIC_OUT_OF_RANGE")
    if systolic is not None and diastolic is not None and systolic <= diastolic:
        raise HTTPException(status_code=status.HTTP_422_UNPROCESSABLE_ENTITY, detail="SYSTOLIC_MUST_EXCEED_DIASTOLIC")
    if heart_rate is not None and not (25 <= heart_rate <= 250):
        raise HTTPException(status_code=status.HTTP_422_UNPROCESSABLE_ENTITY, detail="HEART_RATE_OUT_OF_RANGE")
    if spo2 is not None and not (50 <= spo2 <= 100):
        raise HTTPException(status_code=status.HTTP_422_UNPROCESSABLE_ENTITY, detail="SPO2_OUT_OF_RANGE")
    if temp_c is not None and not (32.0 <= temp_c <= 43.0):
        raise HTTPException(status_code=status.HTTP_422_UNPROCESSABLE_ENTITY, detail="TEMPERATURE_OUT_OF_RANGE")
    if glucose is not None and not (20 <= glucose <= 800):
        raise HTTPException(status_code=status.HTTP_422_UNPROCESSABLE_ENTITY, detail="GLUCOSE_OUT_OF_RANGE")


async def _load_active_atc_codes(db: Any | None, pid: str) -> list[str]:
    if db is None:
        codes: list[str] = []
        for med in ledger.medications.values():
            if med.get("patient_user_id") == pid and med.get("is_active", True):
                codes.extend(str(c) for c in (med.get("atc_codes") or []))
        return codes

    from sqlalchemy import select
    from app.models.orm_models import ActiveIngredient, Medication, MedicationIngredient

    p_uuid = sanitize_uuid(pid, field_name="patient_id")
    rows = (
        await db.execute(
            select(ActiveIngredient.atc_code)
            .join(MedicationIngredient, MedicationIngredient.ingredient_id == ActiveIngredient.id)
            .join(Medication, Medication.id == MedicationIngredient.medication_id)
            .where(Medication.patient_id == p_uuid, Medication.status == "ACTIVE", Medication.deleted_at.is_(None))
        )
    ).scalars().all()
    return [str(c) for c in rows if c]


async def _record_vital_reading_impl(
    payload: dict[str, Any],
    *,
    x_idempotency_key: str | None = None,
    patient_id: str | None = None,
    db: Any = None,
) -> dict[str, Any]:
    pid = _require_patient(patient_id)
    sys_bp = int(payload["systolic_bp"]) if payload.get("systolic_bp") is not None else None
    dia_bp = int(payload["diastolic_bp"]) if payload.get("diastolic_bp") is not None else None
    hr = int(payload["heart_rate_bpm"]) if payload.get("heart_rate_bpm") is not None else None
    spo2 = int(payload["spo2_percent"]) if payload.get("spo2_percent") is not None else None
    temp = float(payload["temperature_celsius"]) if payload.get("temperature_celsius") is not None else None
    glucose = int(payload["glucose_mg_dl"]) if payload.get("glucose_mg_dl") is not None else None
    g_ctx = str(payload.get("glucose_context") or "RANDOM").upper() if glucose is not None else None
    if g_ctx and g_ctx not in ("FASTING", "POST_PRANDIAL_2H", "RANDOM", "BEDTIME"):
        g_ctx = "RANDOM"

    _validate_vital_bounds(systolic=sys_bp, diastolic=dia_bp, heart_rate=hr, spo2=spo2, temp_c=temp, glucose=glucose)

    source_type = str(payload.get("source_type") or "MANUAL_INPUT").upper()
    if source_type in ("BLE_MEDICAL_DEVICE", "BLE_AUTO", "CERTIFIED_BLE_DEVICE"):
        source_type = "CERTIFIED_BLE_DEVICE"
    elif source_type in ("VOICE_ASSISTANT", "VOICE_COMMAND"):
        source_type = "VOICE_COMMAND"
    elif source_type not in ("CERTIFIED_BLE_DEVICE", "HEALTH_CONNECT_WATCH", "MANUAL_INPUT", "VOICE_COMMAND"):
        source_type = "MANUAL_INPUT"

    raw_idem = str(x_idempotency_key or payload.get("idempotency_key") or uuid.uuid4().hex).strip()
    scoped_idem = f"{pid}:{raw_idem}"[:64]

    active_atcs = await _load_active_atc_codes(db, pid)
    today_str = now_cairo().date().isoformat()
    point = VitalPoint(
        recorded_date_local=today_str,
        systolic_bp=sys_bp,
        diastolic_bp=dia_bp,
        heart_rate_bpm=hr,
        spo2_percent=spo2,
        glucose_mg_dl=glucose,
        glucose_context=g_ctx,
        temperature_celsius=temp,
    )
    css = calculate_clinical_stability_7d([point], active_atc_codes=active_atcs)
    eval_status = str(css["classification"])

    if not _use_live_db(db):
        rec = {
            "id": str(payload.get("id") or uuid.uuid4()),
            "patient_id": pid,
            "systolic_bp": sys_bp,
            "diastolic_bp": dia_bp,
            "heart_rate_bpm": hr,
            "spo2_percent": spo2,
            "temperature_celsius": temp,
            "glucose_mg_dl": glucose,
            "glucose_context": g_ctx,
            "source_type": source_type,
            "evaluation_status": eval_status,
            "recorded_at": datetime.now(timezone.utc).isoformat(),
        }
        ledger.vitals.append(rec)
        if eval_status == "CRITICAL":
            await emit_sanad_event(
                "vitals:abnormal_doctor_alert",
                {"patient_id": pid, "vital_id": rec["id"], "css_score": css["css_score"]},
                room=f"patient_stream:{pid}",
            )
        return rec

    from sqlalchemy import select
    from app.models.orm_models import CareCircleLink, Notification, PatientProfile, VitalReading

    p_uuid = sanitize_uuid(pid, field_name="patient_id")
    existing = (
        await db.execute(
            select(VitalReading).where(
                VitalReading.patient_id == p_uuid,
                VitalReading.idempotency_key.in_([scoped_idem, raw_idem[:64]]),
            )
        )
    ).scalar_one_or_none()
    if existing is not None:
        return {
            "id": str(existing.id),
            "patient_id": str(existing.patient_id),
            "systolic_bp": existing.systolic_bp,
            "diastolic_bp": existing.diastolic_bp,
            "heart_rate_bpm": existing.heart_rate_bpm,
            "spo2_percent": existing.spo2_percent,
            "glucose_mg_dl": existing.glucose_mg_dl,
            "evaluation_status": existing.evaluation_status,
            "recorded_at": existing.recorded_at.isoformat(),
            "idempotent_replay": True,
        }

    try:
        vital_uuid = sanitize_uuid(payload["id"], field_name="id") if payload.get("id") else uuid.uuid4()
    except HTTPException:
        vital_uuid = uuid.uuid4()
    row = VitalReading(
        id=vital_uuid,
        patient_id=p_uuid,
        systolic_bp=sys_bp,
        diastolic_bp=dia_bp,
        heart_rate_bpm=hr,
        spo2_percent=spo2,
        temperature_celsius=temp,
        glucose_mg_dl=glucose,
        glucose_context=g_ctx,
        source_type=source_type,
        ble_device_mac_or_name=payload.get("ble_device_mac_or_name"),
        evaluation_status=eval_status,
        idempotency_key=scoped_idem,
    )
    db.add(row)

    prof = (await db.execute(select(PatientProfile).where(PatientProfile.user_id == p_uuid))).scalar_one_or_none()
    if prof is not None:
        mapped_status = "NEEDS_FOLLOWUP" if eval_status == "MODERATE_RISK" else eval_status
        prof.clinical_status = mapped_status if mapped_status in ("STABLE", "NEEDS_FOLLOWUP", "CRITICAL") else "STABLE"

    notify_uids: list[str] = []
    if eval_status == "CRITICAL":
        links = (
            await db.execute(
                select(CareCircleLink.member_id).where(
                    CareCircleLink.patient_id == p_uuid,
                    CareCircleLink.connection_status == "ACTIVE",
                    CareCircleLink.can_view_daily_vitals.is_(True),
                )
            )
        ).scalars().all()
        notify_uids = [str(uid) for uid in links]
        for uid in set(notify_uids):
            db.add(
                Notification(
                    recipient_user_id=uuid.UUID(uid),
                    category="VITALS_DOCTOR",
                    title_ar="تنبيه قياس حيوي حرج",
                    body_ar=f"تم تسجيل مؤشر حيوي حرج ({eval_status}) يستدعي المراجعة الطبية.",
                    deep_link_route="/doctor/patients",
                )
            )

    await append_tamper_evident_audit_log(
        db,
        actor_user_id=p_uuid,
        patient_id=p_uuid,
        event_category="HEALTH_VITAL",
        event_action="VITAL_RECORDED",
        payload_json={"vital_id": str(vital_uuid), "evaluation_status": eval_status, "css_score": css["css_score"]},
    )
    await db.commit()

    if eval_status == "CRITICAL":
        await emit_sanad_event(
            "vitals:abnormal_doctor_alert",
            {"patient_id": pid, "vital_id": str(vital_uuid), "css_score": css["css_score"]},
            room=f"patient_stream:{pid}",
        )
        await dispatch_fcm_to_users_async(
            db=db,
            recipient_user_ids=notify_uids,
            title_ar="تنبيه قياس حيوي حرج",
            body_ar="يرجى مراجعة قياسات المريض الحيوية فوراً.",
            data={"route": "/patient/health-record", "patient_id": pid},
            high_priority=True,
        )

    return {
        "id": str(vital_uuid),
        "patient_id": pid,
        "systolic_bp": sys_bp,
        "diastolic_bp": dia_bp,
        "heart_rate_bpm": hr,
        "spo2_percent": spo2,
        "temperature_celsius": temp,
        "glucose_mg_dl": glucose,
        "glucose_context": g_ctx,
        "source_type": source_type,
        "evaluation_status": eval_status,
        "css_score": css["css_score"],
        "recorded_at": datetime.now(timezone.utc).isoformat(),
        "idempotent_replay": False,
    }


@router.post("/vitals", status_code=status.HTTP_201_CREATED, operation_id="recordVitalReading")
async def record_vital_reading(
    payload: dict[str, Any] = Body(default_factory=dict),
    x_idempotency_key: str | None = Header(default=None),
    patient_id: str | None = Depends(RequireCareCirclePermission("can_edit_med_schedule")),
    db: Any = Depends(get_async_db),
) -> dict[str, Any]:
    idem = str(x_idempotency_key) if isinstance(x_idempotency_key, str) else None
    return await _record_vital_reading_impl(
        payload,
        x_idempotency_key=idem,
        patient_id=patient_id,
        db=db,
    )


@router.get("/vitals", operation_id="listVitalReadings")
async def list_vital_readings(
    patient_id: str | None = Depends(RequireCareCirclePermission("can_view_daily_vitals")),
    limit: int = Query(default=30, ge=1, le=200),
    db: Any = Depends(get_async_db),
) -> list[dict[str, Any]]:
    pid = _require_patient(patient_id)
    if not _use_live_db(db):
        return [v for v in ledger.vitals if v.get("patient_id") == pid][-limit:]

    from sqlalchemy import select
    from app.models.orm_models import VitalReading

    p_uuid = sanitize_uuid(pid, field_name="patient_id")
    rows = (
        await db.execute(
            select(VitalReading).where(VitalReading.patient_id == p_uuid).order_by(VitalReading.recorded_at.desc()).limit(limit)
        )
    ).scalars().all()
    return [
        {
            "id": str(r.id),
            "patient_id": str(r.patient_id),
            "systolic_bp": r.systolic_bp,
            "diastolic_bp": r.diastolic_bp,
            "heart_rate_bpm": r.heart_rate_bpm,
            "spo2_percent": r.spo2_percent,
            "temperature_celsius": float(r.temperature_celsius) if r.temperature_celsius is not None else None,
            "glucose_mg_dl": r.glucose_mg_dl,
            "glucose_context": r.glucose_context,
            "source_type": r.source_type,
            "evaluation_status": r.evaluation_status,
            "recorded_at": r.recorded_at.isoformat(),
        }
        for r in rows
    ]


@router.get("/vitals/analytics", operation_id="getClinicalStabilityAnalytics")
async def get_clinical_stability_analytics(
    patient_id: str | None = Depends(RequireCareCirclePermission("can_view_daily_vitals")),
    db: Any = Depends(get_async_db),
) -> dict[str, Any]:
    pid = _require_patient(patient_id)
    if not _use_live_db(db):
        points = [
            VitalPoint(
                recorded_date_local=str(v.get("recorded_at", ""))[:10],
                systolic_bp=v.get("systolic_bp"),
                diastolic_bp=v.get("diastolic_bp"),
                heart_rate_bpm=v.get("heart_rate_bpm"),
                spo2_percent=v.get("spo2_percent"),
                glucose_mg_dl=v.get("glucose_mg_dl"),
                glucose_context=v.get("glucose_context"),
                temperature_celsius=v.get("temperature_celsius"),
            )
            for v in ledger.vitals
            if v.get("patient_id") == pid
        ]
        return calculate_clinical_stability_7d(points, active_atc_codes=await _load_active_atc_codes(None, pid))

    from sqlalchemy import select
    from app.models.orm_models import DailyRoutineLog, DoseLog, VitalReading

    p_uuid = sanitize_uuid(pid, field_name="patient_id")
    cutoff = datetime.now(timezone.utc) - timedelta(days=7)
    vitals_rows = (
        await db.execute(select(VitalReading).where(VitalReading.patient_id == p_uuid, VitalReading.recorded_at >= cutoff))
    ).scalars().all()
    points = [
        VitalPoint(
            recorded_date_local=v.recorded_at.date().isoformat(),
            systolic_bp=v.systolic_bp,
            diastolic_bp=v.diastolic_bp,
            heart_rate_bpm=v.heart_rate_bpm,
            spo2_percent=v.spo2_percent,
            glucose_mg_dl=v.glucose_mg_dl,
            glucose_context=v.glucose_context,
            temperature_celsius=float(v.temperature_celsius) if v.temperature_celsius is not None else None,
        )
        for v in vitals_rows
    ]

    doses = (
        await db.execute(select(DoseLog.status).where(DoseLog.patient_id == p_uuid, DoseLog.scheduled_date_local >= now_cairo().date() - timedelta(days=6)))
    ).scalars().all()
    adherence_ratio = (sum(1 for s in doses if str(s) == "TAKEN") / len(doses)) if doses else 1.0

    routines = (
        await db.execute(select(DailyRoutineLog).where(DailyRoutineLog.patient_id == p_uuid, DailyRoutineLog.routine_date_local >= now_cairo().date() - timedelta(days=6)))
    ).scalars().all()
    if routines:
        done_checks = sum((1 if r.water_completed else 0) + (1 if r.movement_completed else 0) + (1 if r.rest_completed else 0) for r in routines)
        routine_ratio = done_checks / (len(routines) * 3.0)
    else:
        routine_ratio = 0.8

    atcs = await _load_active_atc_codes(db, pid)
    return calculate_clinical_stability_7d(
        points,
        adherence_ratio=adherence_ratio,
        routine_ratio=routine_ratio,
        active_atc_codes=atcs,
    )


@router.post("/vitals/evaluate-css")
async def evaluate_vitals_css(
    payload: dict[str, Any] = Body(default_factory=dict),
    claims: dict[str, Any] | None = Depends(verify_jwt_access_token_claims),
) -> dict[str, Any]:
    if not claims or "sub" not in claims:
        raise HTTPException(status_code=status.HTTP_401_UNAUTHORIZED, detail="MISSING_BEARER_TOKEN")
    raw_points = list(payload.get("points") or [])
    points = [
        VitalPoint(
            recorded_date_local=str(p.get("recorded_date_local") or now_cairo().date().isoformat()),
            systolic_bp=p.get("systolic_bp"),
            diastolic_bp=p.get("diastolic_bp"),
            heart_rate_bpm=p.get("heart_rate_bpm"),
            spo2_percent=p.get("spo2_percent"),
            glucose_mg_dl=p.get("glucose_mg_dl"),
            glucose_context=p.get("glucose_context"),
            temperature_celsius=p.get("temperature_celsius") if p.get("temperature_celsius") is not None else p.get("temperature_c"),
        )
        for p in raw_points
    ]
    return calculate_clinical_stability_7d(
        points,
        adherence_ratio=float(payload.get("adherence_ratio", 1.0)),
        routine_ratio=float(payload.get("routine_ratio", 1.0)),
        active_atc_codes=list(payload.get("active_atc_codes") or []),
    )


@router.post("/vitals/ble-devices", status_code=status.HTTP_201_CREATED, operation_id="registerBleMedicalDevice")
async def register_ble_medical_device(
    payload: dict[str, Any] = Body(default_factory=dict),
    patient_id: str | None = Depends(RequireCareCirclePermission("can_edit_med_schedule")),
    db: Any = Depends(get_async_db),
) -> dict[str, Any]:
    pid = _require_patient(patient_id)
    dev_id = str(payload.get("device_id") or payload.get("mac_address") or uuid.uuid4())
    device = {
        "device_id": dev_id,
        "patient_id": pid,
        "device_name": str(payload.get("device_name") or "جهاز طبي بلوتوث"),
        "gatt_service_uuid": str(payload.get("gatt_service_uuid") or "1810"),
        "paired_at": datetime.now(timezone.utc).isoformat(),
    }
    if not _use_live_db(db):
        ledger.ble_devices[dev_id] = device
        return device

    from sqlalchemy import select
    from app.models.orm_models import PatientProfile

    p_uuid = sanitize_uuid(pid, field_name="patient_id")
    prof = (await db.execute(select(PatientProfile).where(PatientProfile.user_id == p_uuid))).scalar_one_or_none()
    if prof is None:
        raise HTTPException(status_code=status.HTTP_404_NOT_FOUND, detail="PATIENT_PROFILE_NOT_FOUND")
    paired = [d for d in (prof.ble_paired_devices_json or []) if d.get("device_id") != dev_id]
    paired.append(device)
    prof.ble_paired_devices_json = paired
    await db.commit()
    return device


@router.delete("/vitals/ble-devices/{device_id}", operation_id="unpairBleMedicalDevice")
async def unpair_ble_medical_device(
    device_id: str,
    patient_id: str | None = Depends(RequireCareCirclePermission("can_edit_med_schedule")),
    db: Any = Depends(get_async_db),
) -> dict[str, Any]:
    pid = _require_patient(patient_id)
    if not _use_live_db(db):
        ledger.ble_devices.pop(device_id, None)
        return {"device_id": device_id, "unpaired": True}

    from sqlalchemy import select
    from app.models.orm_models import PatientProfile

    p_uuid = sanitize_uuid(pid, field_name="patient_id")
    prof = (await db.execute(select(PatientProfile).where(PatientProfile.user_id == p_uuid))).scalar_one_or_none()
    if prof is not None:
        prof.ble_paired_devices_json = [d for d in (prof.ble_paired_devices_json or []) if d.get("device_id") != device_id]
        await db.commit()
    return {"device_id": device_id, "unpaired": True}


@router.post("/sos/trigger", status_code=status.HTTP_201_CREATED, operation_id="triggerEmergencySos")
async def trigger_emergency_sos(
    payload: dict[str, Any] = Body(default_factory=dict),
    patient_id: str | None = Depends(RequireCareCirclePermission("can_receive_sos_alerts")),
    db: Any = Depends(get_async_db),
) -> dict[str, Any]:
    started = time.monotonic()
    pid = _require_patient(patient_id)
    raw_level = payload.get("sos_level")
    level_int_map = {
        "1": "LEVEL_1_AMBULANCE",
        "2": "LEVEL_2_DOCTOR",
        "3": "LEVEL_3_CAREGIVER",
        "LEVEL_1": "LEVEL_1_AMBULANCE",
        "LEVEL_2": "LEVEL_2_DOCTOR",
        "LEVEL_3": "LEVEL_3_CAREGIVER",
    }
    raw_level_str = str(raw_level or "LEVEL_3_CAREGIVER").upper().strip()
    sos_level = level_int_map.get(raw_level_str, raw_level_str)
    if sos_level not in ("LEVEL_1_AMBULANCE", "LEVEL_2_DOCTOR", "LEVEL_3_CAREGIVER"):
        sos_level = "LEVEL_3_CAREGIVER"
    raw_via = str(payload.get("triggered_via") or "SOS_BUTTON").upper().strip()
    if raw_via in ("APP_BUTTON", "SOS_BUTTON", "TOUCH_BUTTON"):
        triggered_via = "TOUCH_BUTTON" if raw_via in ("APP_BUTTON", "TOUCH_BUTTON") else raw_via
    elif raw_via in ("VOICE_KEYWORD", "VOICE_DISTRESS"):
        triggered_via = "VOICE_DISTRESS"
    elif raw_via == "BLE_FALL_CRITICAL":
        triggered_via = "FALL_SENSOR"
    elif raw_via in ("LOCK_SCREEN_WIDGET", "FALL_DETECTION", "FALL_SENSOR", "CRITICAL_VITAL_AUTO"):
        triggered_via = raw_via
    else:
        triggered_via = "SOS_BUTTON"

    lat = payload.get("latitude")
    lng = payload.get("longitude")
    inc_id = str(payload.get("id") or uuid.uuid4())

    if not _use_live_db(db):
        pat = ledger.users.get(pid) or {}
        if lat is not None and lng is not None:
            loc_source = "LIVE_GPS"
            eff_lat, eff_lng = float(lat), float(lng)
        elif pat.get("last_known_latitude") is not None and pat.get("last_known_longitude") is not None:
            loc_source = "LAST_KNOWN_CACHE"
            eff_lat, eff_lng = float(pat["last_known_latitude"]), float(pat["last_known_longitude"])
        elif pat.get("home_address_ar"):
            loc_source = "REGISTERED_HOME_ADDRESS"
            eff_lat, eff_lng = None, None
        else:
            loc_source = "UNAVAILABLE"
            eff_lat, eff_lng = None, None
        inc = {
            "incident_id": inc_id,
            "id": inc_id,
            "patient_id": pid,
            "sos_level": sos_level,
            "triggered_via": triggered_via,
            "latitude": eff_lat,
            "longitude": eff_lng,
            "location_source": loc_source,
            "confirmed_address_ar": pat.get("home_address_ar") or "جاري تحديد الموقع",
            "status": "ACTIVE",
            "created_at": datetime.now(timezone.utc).isoformat(),
        }
        ledger.sos_incidents[inc_id] = inc
        await emit_sanad_event("sos:critical_family_alert", inc, room=f"patient_stream:{pid}")
        metrics_registry.observe_sos_latency(time.monotonic() - started)
        return inc

    from sqlalchemy import select
    from app.models.orm_models import CareCircleLink, Notification, PatientProfile, SosIncident, User

    p_uuid = sanitize_uuid(pid, field_name="patient_id")
    pat_user = (await db.execute(select(User).where(User.id == p_uuid))).scalar_one_or_none()
    prof = (await db.execute(select(PatientProfile).where(PatientProfile.user_id == p_uuid))).scalar_one_or_none()

    if lat is not None and lng is not None:
        loc_source = "LIVE_GPS"
        eff_lat, eff_lng = float(lat), float(lng)
        if prof is not None:
            prof.last_known_latitude = eff_lat
            prof.last_known_longitude = eff_lng
    elif prof and prof.last_known_latitude is not None and prof.last_known_longitude is not None:
        loc_source = "LAST_KNOWN_CACHE"
        eff_lat, eff_lng = float(prof.last_known_latitude), float(prof.last_known_longitude)
    elif prof and prof.home_address_ar:
        loc_source = "REGISTERED_HOME_ADDRESS"
        eff_lat, eff_lng = None, None
    else:
        loc_source = "UNAVAILABLE"
        eff_lat, eff_lng = None, None

    addr_ar = str(payload.get("confirmed_address_ar") or (prof.home_address_ar if prof else None) or "جاري تحديث الموقع الجغرافي")
    room_name = f"sanad-sos-l2-{inc_id}" if sos_level == "LEVEL_2_DOCTOR" else None
    inc_uuid = sanitize_uuid(inc_id, field_name="incident_id")
    inc_obj = SosIncident(
        id=inc_uuid,
        patient_id=p_uuid,
        sos_level=sos_level,
        triggered_via=triggered_via,
        latitude=eff_lat,
        longitude=eff_lng,
        fallback_latitude=float(prof.last_known_latitude) if prof and prof.last_known_latitude is not None else None,
        fallback_longitude=float(prof.last_known_longitude) if prof and prof.last_known_longitude is not None else None,
        location_source=loc_source,
        confirmed_address_ar=addr_ar,
        livekit_room_name=room_name,
        status="ACTIVE",
    )
    db.add(inc_obj)

    cg_rows = (
        await db.execute(
            select(CareCircleLink, User.phone_country_code, User.phone_number)
            .join(User, User.id == CareCircleLink.member_id)
            .where(
                CareCircleLink.patient_id == p_uuid,
                CareCircleLink.connection_status == "ACTIVE",
                CareCircleLink.can_receive_sos_alerts.is_(True),
            )
            .order_by(CareCircleLink.is_primary_supervisor.desc())
        )
    ).all()

    pat_name = pat_user.full_name if pat_user else "المريض"
    sms_msg = f"استغاثة طوارئ عاجلة من {pat_name} عبر سَنَد ({sos_level}). الموقع: {addr_ar}"
    target_phones: list[str] = []
    if prof and prof.emergency_contact_phone and str(prof.emergency_contact_phone).startswith("+20"):
        target_phones.append(str(prof.emergency_contact_phone))
    for _lnk, cc, pnum in cg_rows:
        target_phones.append(f"{cc}{pnum}")

    recipient_ids = [str(lnk.member_id) for lnk, _, _ in cg_rows]
    for cid in set(recipient_ids):
        db.add(
            Notification(
                recipient_user_id=uuid.UUID(cid),
                category="SOS_FAMILY",
                title_ar="استغاثة طوارئ SOS عاجلة",
                body_ar=sms_msg,
                deep_link_route=f"/caregiver/sos-live-map/{inc_id}",
            )
        )

    await append_tamper_evident_audit_log(
        db,
        actor_user_id=p_uuid,
        patient_id=p_uuid,
        event_category="SOS_EMERGENCY",
        event_action=f"SOS_TRIGGERED_{sos_level}",
        payload_json={"incident_id": inc_id, "location_source": loc_source, "has_gps": eff_lat is not None},
    )
    await db.commit()

    sms_dispatched = False
    for phone in dict.fromkeys(target_phones):
        try:
            res = await dispatch_emergency_sms_async(phone, sms_msg)
            if res.delivered:
                sms_dispatched = True
        except Exception:
            pass
    if sms_dispatched:
        inc_obj.server_sms_dispatched = True
        await db.commit()

    if sos_level == "LEVEL_2_DOCTOR":
        try:
            primary_phone = target_phones[0] if target_phones else None
            handle_doctor_sos_call_timeout_task.apply_async(args=[inc_id, primary_phone], countdown=30)
        except Exception:
            pass

    out = {
        "incident_id": inc_id,
        "id": inc_id,
        "patient_id": pid,
        "patient_name_ar": pat_name,
        "sos_level": sos_level,
        "triggered_via": triggered_via,
        "latitude": eff_lat,
        "longitude": eff_lng,
        "location_source": loc_source,
        "confirmed_address_ar": addr_ar,
        "livekit_room_name": room_name,
        "server_sms_dispatched": sms_dispatched,
        "status": "ACTIVE",
        "created_at": datetime.now(timezone.utc).isoformat(),
    }
    await emit_sanad_event("sos:critical_family_alert", out, room=f"patient_stream:{pid}")
    await dispatch_fcm_to_users_async(
        db=db,
        recipient_user_ids=recipient_ids,
        title_ar="استغاثة طوارئ عاجلة — سَنَد",
        body_ar=sms_msg,
        data={"route": f"/caregiver/sos-live-map/{inc_id}", "incident_id": inc_id, "patient_id": pid, "sos_level": sos_level},
        high_priority=True,
    )
    metrics_registry.observe_sos_latency(time.monotonic() - started)
    return out


@router.get("/sos/{incident_id}", operation_id="getSosIncidentDetails")
async def get_sos_incident_details(
    incident_id: str,
    patient_id: str | None = Depends(RequireCareCirclePermission("can_receive_sos_alerts")),
    db: Any = Depends(get_async_db),
) -> dict[str, Any]:
    pid = _require_patient(patient_id)
    if not _use_live_db(db):
        inc = ledger.sos_incidents.get(incident_id)
        if not inc or inc.get("patient_id") != pid:
            raise HTTPException(status_code=status.HTTP_404_NOT_FOUND, detail="SOS_INCIDENT_NOT_FOUND")
        return inc

    from sqlalchemy import select
    from app.models.orm_models import SosIncident, SosLocationBreadcrumb

    inc_uuid = sanitize_uuid(incident_id, field_name="incident_id")
    p_uuid = sanitize_uuid(pid, field_name="patient_id")
    inc = (await db.execute(select(SosIncident).where(SosIncident.id == inc_uuid, SosIncident.patient_id == p_uuid))).scalar_one_or_none()
    if inc is None:
        raise HTTPException(status_code=status.HTTP_404_NOT_FOUND, detail="SOS_INCIDENT_NOT_FOUND")
    crumbs = (
        await db.execute(
            select(SosLocationBreadcrumb)
            .where(SosLocationBreadcrumb.incident_id == inc_uuid)
            .order_by(SosLocationBreadcrumb.recorded_at.desc())
            .limit(30)
        )
    ).scalars().all()
    return {
        "incident_id": str(inc.id),
        "patient_id": str(inc.patient_id),
        "sos_level": str(inc.sos_level),
        "status": inc.status,
        "latitude": float(inc.latitude) if inc.latitude is not None else None,
        "longitude": float(inc.longitude) if inc.longitude is not None else None,
        "location_source": inc.location_source,
        "confirmed_address_ar": inc.confirmed_address_ar,
        "livekit_room_name": inc.livekit_room_name,
        "caregiver_acknowledged_at": inc.caregiver_acknowledged_at.isoformat() if inc.caregiver_acknowledged_at else None,
        "breadcrumbs": [
            {"latitude": float(b.latitude), "longitude": float(b.longitude), "accuracy_meters": float(b.accuracy_meters) if b.accuracy_meters else None, "recorded_at": b.recorded_at.isoformat()}
            for b in crumbs
        ],
    }


@router.post("/sos/{incident_id}/location", operation_id="appendSosGpsBreadcrumb")
async def append_sos_gps_breadcrumb(
    incident_id: str,
    payload: dict[str, Any] = Body(default_factory=dict),
    patient_id: str | None = Depends(RequireCareCirclePermission("can_receive_sos_alerts")),
    db: Any = Depends(get_async_db),
) -> dict[str, Any]:
    pid = _require_patient(patient_id)
    lat = float(payload["latitude"])
    lng = float(payload["longitude"])
    acc = float(payload["accuracy_meters"]) if payload.get("accuracy_meters") is not None else None
    crumb = {"latitude": lat, "longitude": lng, "accuracy_meters": acc, "recorded_at": datetime.now(timezone.utc).isoformat()}

    if not _use_live_db(db):
        inc = ledger.sos_incidents.get(incident_id)
        if inc:
            inc["latitude"] = lat
            inc["longitude"] = lng
        await emit_sanad_event("sos:location_update", {"incident_id": incident_id, "patient_id": pid, **crumb}, room=f"patient_stream:{pid}")
        return {"incident_id": incident_id, "socket_event": "sos:location_update", "breadcrumb": crumb}

    from sqlalchemy import select
    from app.models.orm_models import PatientProfile, SosIncident, SosLocationBreadcrumb

    inc_uuid = sanitize_uuid(incident_id, field_name="incident_id")
    p_uuid = sanitize_uuid(pid, field_name="patient_id")
    inc = (await db.execute(select(SosIncident).where(SosIncident.id == inc_uuid, SosIncident.patient_id == p_uuid))).scalar_one_or_none()
    if inc is None:
        raise HTTPException(status_code=status.HTTP_404_NOT_FOUND, detail="SOS_INCIDENT_NOT_FOUND")
    inc.latitude = lat
    inc.longitude = lng
    inc.location_source = "LIVE_GPS"
    db.add(SosLocationBreadcrumb(incident_id=inc_uuid, latitude=lat, longitude=lng, accuracy_meters=acc))
    prof = (await db.execute(select(PatientProfile).where(PatientProfile.user_id == p_uuid))).scalar_one_or_none()
    if prof is not None:
        prof.last_known_latitude = lat
        prof.last_known_longitude = lng
    await db.commit()
    await emit_sanad_event("sos:location_update", {"incident_id": incident_id, "patient_id": pid, **crumb}, room=f"patient_stream:{pid}")
    return {"incident_id": incident_id, "socket_event": "sos:location_update", "breadcrumb": crumb}


@router.post("/sos/{incident_id}/acknowledge", operation_id="acknowledgeSosIncident")
async def acknowledge_sos_incident(
    incident_id: str,
    patient_id: str | None = Depends(RequireCareCirclePermission("can_receive_sos_alerts")),
    ctx: AuthenticatedContext | None = Depends(get_authenticated_context),
    db: Any = Depends(get_async_db),
) -> dict[str, Any]:
    pid = _require_patient(patient_id)
    now = datetime.now(timezone.utc)
    if not _use_live_db(db):
        inc = ledger.sos_incidents.get(incident_id)
        if inc:
            inc["caregiver_acknowledged_at"] = now.isoformat()
        return {"incident_id": incident_id, "caregiver_acknowledged_at": now.isoformat()}

    from sqlalchemy import select
    from app.models.orm_models import SosIncident

    inc_uuid = sanitize_uuid(incident_id, field_name="incident_id")
    p_uuid = sanitize_uuid(pid, field_name="patient_id")
    inc = (await db.execute(select(SosIncident).where(SosIncident.id == inc_uuid, SosIncident.patient_id == p_uuid))).scalar_one_or_none()
    if inc is None:
        raise HTTPException(status_code=status.HTTP_404_NOT_FOUND, detail="SOS_INCIDENT_NOT_FOUND")
    inc.caregiver_acknowledged_at = now
    actor_uuid = sanitize_uuid(ctx.user.id, field_name="actor") if ctx else p_uuid
    await append_tamper_evident_audit_log(
        db, actor_user_id=actor_uuid, patient_id=p_uuid, event_category="SOS_EMERGENCY", event_action="SOS_ACKNOWLEDGED", payload_json={"incident_id": incident_id}
    )
    await db.commit()
    return {"incident_id": incident_id, "caregiver_acknowledged_at": now.isoformat()}


@router.post("/sos/{incident_id}/resolve", operation_id="resolveSosIncident")
async def resolve_sos_incident(
    incident_id: str,
    patient_id: str | None = Depends(RequireCareCirclePermission("can_receive_sos_alerts", allow_admin=True)),
    ctx: AuthenticatedContext | None = Depends(get_authenticated_context),
    db: Any = Depends(get_async_db),
) -> dict[str, Any]:
    pid = _require_patient(patient_id)
    now = datetime.now(timezone.utc)
    is_admin = ctx is not None and getattr(ctx.user, "role", None) == "ADMIN"
    if not _use_live_db(db):
        inc = ledger.sos_incidents.get(incident_id)
        if inc:
            inc["status"] = "RESOLVED"
        return {"incident_id": incident_id, "status": "RESOLVED"}

    from sqlalchemy import select
    from app.models.orm_models import SosIncident

    inc_uuid = sanitize_uuid(incident_id, field_name="incident_id")
    p_uuid = sanitize_uuid(pid, field_name="patient_id")
    stmt = select(SosIncident).where(SosIncident.id == inc_uuid)
    if not is_admin:
        stmt = stmt.where(SosIncident.patient_id == p_uuid)
    inc = (await db.execute(stmt)).scalar_one_or_none()
    if inc is None:
        raise HTTPException(status_code=status.HTTP_404_NOT_FOUND, detail="SOS_INCIDENT_NOT_FOUND")
    inc.status = "RESOLVED"
    inc.resolved_at = now
    actor_uuid = sanitize_uuid(ctx.user.id, field_name="actor") if ctx else inc.patient_id
    await append_tamper_evident_audit_log(
        db, actor_user_id=actor_uuid, patient_id=inc.patient_id, event_category="SOS_EMERGENCY", event_action="SOS_RESOLVED", payload_json={"incident_id": incident_id}
    )
    await db.commit()
    return {"incident_id": incident_id, "status": "RESOLVED"}


@router.post("/sos/{incident_id}/cancel", operation_id="cancelSosFalseAlarm")
async def cancel_sos_false_alarm(
    incident_id: str,
    patient_id: str | None = Depends(RequireCareCirclePermission("can_receive_sos_alerts")),
    ctx: AuthenticatedContext | None = Depends(get_authenticated_context),
    db: Any = Depends(get_async_db),
) -> dict[str, Any]:
    pid = _require_patient(patient_id)
    now = datetime.now(timezone.utc)
    if not _use_live_db(db):
        inc = ledger.sos_incidents.get(incident_id)
        if inc:
            inc["status"] = "CANCELLED"
        return {"incident_id": incident_id, "status": "CANCELLED"}

    from sqlalchemy import select
    from app.models.orm_models import SosIncident

    inc_uuid = sanitize_uuid(incident_id, field_name="incident_id")
    p_uuid = sanitize_uuid(pid, field_name="patient_id")
    inc = (await db.execute(select(SosIncident).where(SosIncident.id == inc_uuid, SosIncident.patient_id == p_uuid))).scalar_one_or_none()
    if inc is None:
        raise HTTPException(status_code=status.HTTP_404_NOT_FOUND, detail="SOS_INCIDENT_NOT_FOUND")
    inc.status = "CANCELLED"
    inc.resolved_at = now
    actor_uuid = sanitize_uuid(ctx.user.id, field_name="actor") if ctx else p_uuid
    await append_tamper_evident_audit_log(
        db, actor_user_id=actor_uuid, patient_id=p_uuid, event_category="SOS_EMERGENCY", event_action="SOS_CANCELLED_FALSE_ALARM", payload_json={"incident_id": incident_id}
    )
    await db.commit()
    return {"incident_id": incident_id, "status": "CANCELLED"}


@router.get("/sos/{incident_id}/webrtc-token", operation_id="getSosLiveKitToken")
async def get_sos_livekit_token(
    incident_id: str,
    patient_consent: bool = Query(default=False),
    doctor_consent: bool = Query(default=False),
    join_waiting_room: bool = Query(default=False),
    patient_id: str | None = Depends(RequireCareCirclePermission("can_receive_sos_alerts")),
    claims: dict[str, Any] | None = Depends(verify_jwt_access_token_claims),
    db: Any = Depends(get_async_db),
) -> dict[str, Any]:
    pid = _require_patient(patient_id)
    if not claims or "sub" not in claims:
        raise HTTPException(status_code=status.HTTP_401_UNAUTHORIZED, detail="MISSING_BEARER_TOKEN")

    caller_id = str(claims["sub"])
    caller_role = str(claims.get("role", "PATIENT")).upper()
    if caller_role not in ("PATIENT", "DOCTOR"):
        raise HTTPException(
            status_code=status.HTTP_403_FORBIDDEN,
            detail="ONLY_PATIENT_OR_DOCTOR_MAY_JOIN_TELECONSULTATION",
        )

    eff_patient_consent = patient_consent
    eff_doctor_consent = doctor_consent
    room_name = f"sanad-sos-l2-{incident_id}"
    recording_s3_key: str | None = None
    dual_verified = False

    if db is not None:
        from sqlalchemy import select
        from app.models.orm_models import SosIncident

        inc_uuid = sanitize_uuid(incident_id, field_name="incident_id")
        p_uuid = sanitize_uuid(pid, field_name="patient_id")
        inc = (
            await db.execute(select(SosIncident).where(SosIncident.id == inc_uuid, SosIncident.patient_id == p_uuid))
        ).scalar_one_or_none()
        if inc is None:
            raise HTTPException(status_code=status.HTTP_404_NOT_FOUND, detail="SOS_INCIDENT_NOT_FOUND")

        if caller_role == "PATIENT":
            eff_doctor_consent = False
            if redis_client is not None:
                try:
                    eff_doctor_consent = bool(await redis_client.get(f"sos:doc_consent:{incident_id}"))
                    if patient_consent:
                        await redis_client.setex(f"sos:pat_consent:{incident_id}", 1800, "1")
                except Exception:
                    pass
        elif caller_role == "DOCTOR":
            eff_patient_consent = False
            if redis_client is not None:
                try:
                    eff_patient_consent = bool(await redis_client.get(f"sos:pat_consent:{incident_id}"))
                    if doctor_consent:
                        await redis_client.setex(f"sos:doc_consent:{incident_id}", 1800, "1")
                except Exception:
                    pass

        if inc.recording_consent_acknowledged:
            eff_patient_consent = True
            eff_doctor_consent = True

        if eff_patient_consent and eff_doctor_consent:
            egress = await ensure_livekit_room_and_start_egress(
                incident_id=incident_id,
                patient_consent=True,
                doctor_consent=True,
            )
            room_name = egress.room_name
            recording_s3_key = egress.s3_object_key
            dual_verified = True
            inc.recording_consent_acknowledged = True
            inc.recording_s3_key = recording_s3_key
            inc.livekit_room_name = room_name
            await db.commit()
        elif join_waiting_room and (
            (caller_role == "PATIENT" and eff_patient_consent)
            or (caller_role == "DOCTOR" and eff_doctor_consent)
        ):
            inc.livekit_room_name = room_name
            await db.commit()
        else:
            raise HTTPException(status_code=status.HTTP_403_FORBIDDEN, detail="DUAL_PARTY_RECORDING_CONSENT_REQUIRED")
    else:
        if eff_patient_consent and eff_doctor_consent:
            egress = await ensure_livekit_room_and_start_egress(
                incident_id=incident_id,
                patient_consent=True,
                doctor_consent=True,
            )
            room_name = egress.room_name
            recording_s3_key = egress.s3_object_key
            dual_verified = True
        elif not (
            join_waiting_room
            and ((caller_role == "PATIENT" and eff_patient_consent) or (caller_role == "DOCTOR" and eff_doctor_consent))
        ):
            raise HTTPException(status_code=status.HTTP_403_FORBIDDEN, detail="DUAL_PARTY_RECORDING_CONSENT_REQUIRED")

    jwt_tok = mint_livekit_room_token(
        room_name=room_name,
        participant_identity=caller_id,
        participant_name=f"{caller_role}:{caller_id[:8]}",
    )
    return {
        "incident_id": incident_id,
        "patient_id": pid,
        "room_name": room_name,
        "livekit_ws_url": settings.livekit_ws_url,
        "webrtc_access_token": jwt_tok,
        "webrtc_token": jwt_tok,
        "dual_party_consent_verified": dual_verified,
        "recording_started": dual_verified,
        "recording_s3_key": recording_s3_key,
    }
