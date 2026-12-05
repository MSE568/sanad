"""Medications, 3-Gate Clinical DDI Safety, Egyptian Drug Catalog, Prescription OCR & Colab Voice AI Router."""

from __future__ import annotations

import base64
import json
import os
import sqlite3
import time
import uuid
from datetime import date, datetime, time as dt_time, timezone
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
from app.core.metrics import metrics_registry
from app.core.security import (
    AuthenticatedContext,
    RequireCareCirclePermission,
    get_authenticated_context,
    sanitize_uuid,
    verify_jwt_access_token_claims,
)
from app.core.timezone_utils import combine_cairo_local_to_utc, now_cairo, today_cairo_iso
from app.database import get_async_db
from app.services.audit_chain_service import append_tamper_evident_audit_log
from app.services.ddi_checker_service import (
    ActivePatientDrug,
    evaluate_three_gate_medication_safety,
    load_ddinter_rules_from_postgres,
    resolve_drug_catalog_db_path,
)
from app.services.runtime_ledger import InvalidDoseTransitionError, ledger
from app.services.s3_storage_service import generate_presigned_get_url, upload_bytes_to_s3
from app.services.sms_and_fcm_dispatcher import dispatch_emergency_sms_async, dispatch_fcm_to_users_async
from app.sockets.realtime_hub import emit_sanad_event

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


def _require_claims(claims: dict[str, Any] | None) -> dict[str, Any]:
    if not claims or "sub" not in claims:
        raise HTTPException(status_code=status.HTTP_401_UNAUTHORIZED, detail="MISSING_BEARER_TOKEN")
    return claims


def _map_meal_timing(raw: Any) -> str:
    val = str(raw or "AFTER_MEAL").upper().strip()
    mapping = {
        "BEFORE_MEAL": "BEFORE_MEAL",
        "BEFORE_FOOD": "BEFORE_MEAL",
        "AFTER_MEAL": "AFTER_MEAL",
        "AFTER_FOOD": "AFTER_MEAL",
        "WITH_MEAL": "WITH_MEAL",
        "WITH_FOOD": "WITH_MEAL",
        "AS_DIRECTED": "AS_DIRECTED",
    }
    return mapping.get(val, "AFTER_MEAL")


def _map_dosage_form(raw: Any) -> str:
    val = str(raw or "TABLETS").upper().strip()
    if val in ("TABLETS", "CAPSULES", "SYRUP", "INJECTIONS", "DROPS", "OTHER"):
        return val
    return "TABLETS"


def _parse_hhmm(raw: str | None) -> dt_time:
    try:
        parts = [int(p) for p in str(raw or "08:00").split(":")[:2]]
        return dt_time(hour=max(0, min(23, parts[0])), minute=max(0, min(59, parts[1])))
    except Exception:
        return dt_time(hour=8, minute=0)


def _ai_headers() -> dict[str, str]:
    key = settings.ai_engine_api_key.strip()
    return {"X-Sanad-AI-Key": key} if key else {}


async def _load_pg_active_meds_for_ddi(db: Any, patient_uuid: uuid.UUID) -> list[ActivePatientDrug]:
    from sqlalchemy import select
    from app.models.orm_models import ActiveIngredient, Medication, MedicationIngredient

    meds = (
        await db.execute(
            select(Medication).where(
                Medication.patient_id == patient_uuid,
                Medication.deleted_at.is_(None),
                Medication.status == "ACTIVE",
            )
        )
    ).scalars().all()
    if not meds:
        return []

    med_ids = [m.id for m in meds]
    ing_rows = (
        await db.execute(
            select(
                MedicationIngredient.medication_id,
                ActiveIngredient.atc_code,
                MedicationIngredient.strength_mg_per_unit,
            )
            .join(ActiveIngredient, ActiveIngredient.id == MedicationIngredient.ingredient_id)
            .where(MedicationIngredient.medication_id.in_(med_ids))
        )
    ).all()

    atc_by_med: dict[uuid.UUID, list[str]] = {}
    mg_by_med: dict[uuid.UUID, float] = {}
    for mid, atc, s_mg in ing_rows:
        atc_by_med.setdefault(mid, []).append(str(atc))
        mg_by_med[mid] = mg_by_med.get(mid, 0.0) + float(s_mg or 0.0)

    out: list[ActivePatientDrug] = []
    for m in meds:
        codes = tuple(atc_by_med.get(m.id) or [])
        daily_mg = mg_by_med.get(m.id, 0.0) * max(1, int(m.dose_quantity_per_intake or 1)) * max(1, int(m.daily_frequency_count or 1))
        out.append(ActivePatientDrug(trade_name_ar=m.trade_name_ar, atc_codes=codes, daily_total_mg=daily_mg))
    return out


async def _search_catalog_pg_or_sqlite(db: Any | None, query: str) -> list[dict[str, Any]]:
    cleaned = query.strip()
    if not cleaned:
        return []

    if db is not None:
        from sqlalchemy import text

        sql = text(
            """
            SELECT
                dc.id::text AS id,
                dc.trade_name_ar,
                dc.trade_name_en,
                dc.scientific_summary,
                dc.lasa_high_alert_group,
                dc.available_concentrations_json,
                COALESCE(ARRAY_AGG(DISTINCT ai.atc_code) FILTER (WHERE ai.atc_code IS NOT NULL), '{}') AS atc_codes,
                COALESCE(MAX(dci.strength_mg), 0) AS default_strength_mg
            FROM drug_catalog dc
            LEFT JOIN drug_catalog_ingredients dci ON dci.drug_catalog_id = dc.id
            LEFT JOIN active_ingredients ai ON ai.id = dci.ingredient_id
            WHERE dc.trade_name_ar ILIKE :pat
               OR dc.trade_name_en ILIKE :pat
               OR dc.scientific_summary ILIKE :pat
            GROUP BY dc.id
            ORDER BY
                CASE WHEN dc.trade_name_ar ILIKE :prefix OR dc.trade_name_en ILIKE :prefix THEN 0 ELSE 1 END,
                LENGTH(dc.trade_name_ar) ASC
            LIMIT 25
            """
        )
        rows = (await db.execute(sql, {"pat": f"%{cleaned}%", "prefix": f"{cleaned}%"})).fetchall()
        if rows:
            return [
                {
                    "id": r[0],
                    "trade_name_ar": r[1],
                    "trade_name_en": r[2],
                    "scientific_summary": r[3],
                    "lasa_high_alert_group": r[4],
                    "available_concentrations": r[5] or [],
                    "atc_codes": list(r[6] or []),
                    "default_strength_mg": float(r[7] or 0.0),
                }
                for r in rows
            ]

    db_path = resolve_drug_catalog_db_path()
    if db_path is None:
        return []
    conn = sqlite3.connect(f"file:{db_path}?mode=ro", uri=True)
    safe_q = cleaned.replace('"', "")
    rows = conn.execute(
        """
        SELECT d.id, d.trade_name_ar, d.trade_name_en, d.atc_level3, d.lasa_high_alert_group,
               COALESCE(GROUP_CONCAT(DISTINCT ai.atc_code), ''), COALESCE(MAX(dci.strength_mg), 0)
        FROM drug_catalog_fts f
        JOIN drug_catalog d ON d.rowid = f.rowid
        LEFT JOIN drug_catalog_ingredients dci ON dci.drug_catalog_id = d.id
        LEFT JOIN active_ingredients ai ON ai.id = dci.ingredient_id
        WHERE drug_catalog_fts MATCH ?
        GROUP BY d.id
        ORDER BY LENGTH(d.trade_name_ar) ASC
        LIMIT 25
        """,
        (f'"{safe_q}"*',),
    ).fetchall()
    conn.close()
    return [
        {
            "id": r[0],
            "trade_name_ar": r[1],
            "trade_name_en": r[2],
            "atc_level3": r[3],
            "lasa_high_alert_group": r[4],
            "atc_codes": [c for c in str(r[5] or "").split(",") if c],
            "default_strength_mg": float(r[6] or 0.0),
        }
        for r in rows
    ]


@router.get("/medications", operation_id="listPatientMedications")
async def list_patient_medications(
    patient_id: str | None = Depends(RequireCareCirclePermission("can_view_daily_vitals")),
    db: Any = Depends(get_async_db),
) -> list[dict[str, Any]]:
    pid = _require_patient(patient_id)
    if not _use_live_db(db):
        return [
            m
            for m in ledger.medications.values()
            if m.get("patient_user_id") == pid and m.get("is_active", True)
        ]

    from sqlalchemy import select
    from app.models.orm_models import ActiveIngredient, Medication, MedicationIngredient, MedicationSchedule

    p_uuid = sanitize_uuid(pid, field_name="patient_id")
    meds = (
        await db.execute(
            select(Medication)
            .where(Medication.patient_id == p_uuid, Medication.deleted_at.is_(None), Medication.status != "DELETED")
            .order_by(Medication.created_at.desc())
        )
    ).scalars().all()
    if not meds:
        return []

    med_ids = [m.id for m in meds]
    sched_rows = (
        await db.execute(select(MedicationSchedule).where(MedicationSchedule.medication_id.in_(med_ids)))
    ).scalars().all()
    scheds_by_med: dict[uuid.UUID, list[dict[str, Any]]] = {}
    for s in sched_rows:
        scheds_by_med.setdefault(s.medication_id, []).append(
            {
                "id": str(s.id),
                "scheduled_time": s.scheduled_local_time.strftime("%H:%M") if s.scheduled_local_time else "08:00",
                "period_label_ar": s.period_label_ar,
                "recurrence_type": str(s.recurrence_type),
                "is_enabled": bool(s.is_enabled),
            }
        )

    ing_rows = (
        await db.execute(
            select(
                MedicationIngredient.medication_id,
                ActiveIngredient.atc_code,
                ActiveIngredient.ingredient_name_ar,
                MedicationIngredient.strength_mg_per_unit,
            )
            .join(ActiveIngredient, ActiveIngredient.id == MedicationIngredient.ingredient_id)
            .where(MedicationIngredient.medication_id.in_(med_ids))
        )
    ).all()
    atcs_by_med: dict[uuid.UUID, list[str]] = {}
    ing_names_by_med: dict[uuid.UUID, list[str]] = {}
    strength_sum_by_med: dict[uuid.UUID, float] = {}
    for mid, atc, ing_name_ar, strength_mg in ing_rows:
        atcs_by_med.setdefault(mid, []).append(str(atc))
        if ing_name_ar:
            ing_names_by_med.setdefault(mid, []).append(str(ing_name_ar))
        strength_sum_by_med[mid] = strength_sum_by_med.get(mid, 0.0) + float(strength_mg or 0.0)

    return [
        {
            "id": str(m.id),
            "patient_user_id": str(m.patient_id),
            "drug_catalog_id": str(m.drug_catalog_id) if m.drug_catalog_id else None,
            "custom_name_ar": m.trade_name_ar,
            "trade_name_en": m.trade_name_en,
            "scientific_name": m.scientific_name,
            "dosage_text_ar": m.concentration_text,
            "concentration_text": m.concentration_text,
            "dosage_form": str(m.dosage_form),
            "dose_quantity_per_intake": int(m.dose_quantity_per_intake or 1),
            "frequency_label_ar": m.frequency_label_ar,
            "daily_frequency_count": int(m.daily_frequency_count or 1),
            "instructions_timing": str(m.meal_timing),
            "meal_timing": str(m.meal_timing),
            "meal_instructions_ar": m.meal_instructions_ar,
            "is_chronic_continuous": bool(m.is_chronic_continuous),
            "daily_total_mg": round(
                strength_sum_by_med.get(m.id, 0.0)
                * max(1, int(m.dose_quantity_per_intake or 1))
                * max(1, int(m.daily_frequency_count or 1)),
                2,
            ),
            "active_ingredients_ar": " + ".join(ing_names_by_med.get(m.id, [])),
            "stock_pills_remaining": int(m.remaining_stock_units),
            "low_stock_threshold": int(m.low_stock_threshold_days),
            "status": m.status,
            "is_active": m.status == "ACTIVE",
            "atc_codes": atcs_by_med.get(m.id, []),
            "schedules": scheds_by_med.get(m.id, []),
        }
        for m in meds
    ]


@router.post("/medications", status_code=status.HTTP_201_CREATED, operation_id="createMedicationWithSchedules")
async def create_medication_with_schedules(
    payload: dict[str, Any] = Body(default_factory=dict),
    patient_id: str | None = Depends(RequireCareCirclePermission("can_edit_med_schedule")),
    ctx: AuthenticatedContext | None = Depends(get_authenticated_context),
    db: Any = Depends(get_async_db),
) -> dict[str, Any]:
    pid = _require_patient(patient_id)
    custom_name = str(payload.get("custom_name_ar") or payload.get("trade_name_ar") or "").strip()
    if not custom_name:
        raise HTTPException(status_code=status.HTTP_422_UNPROCESSABLE_ENTITY, detail="MEDICATION_NAME_REQUIRED")

    candidate_atcs = [str(c).strip().upper() for c in (payload.get("candidate_atc_codes") or []) if str(c).strip()]
    candidate_daily_mg = float(payload.get("candidate_daily_mg") or 0.0)
    override_requested = bool(payload.get("override_ddi_warning", False))
    schedules_in = list(payload.get("schedules") or [{"id": str(uuid.uuid4()), "scheduled_time": "08:00"}])

    if not _use_live_db(db):
        pat = ledger.users.get(pid) or {}
        age_years = int(pat.get("age_years", 70))
        active_list = [
            ActivePatientDrug(
                trade_name_ar=str(m["custom_name_ar"]),
                atc_codes=tuple(m.get("atc_codes") or ()),
                daily_total_mg=float(m.get("daily_total_mg", 0.0)),
            )
            for m in ledger.medications.values()
            if m.get("patient_user_id") == pid and m.get("is_active", True)
        ]
        verdict = evaluate_three_gate_medication_safety(
            patient_age_years=age_years,
            candidate_name_ar=custom_name,
            candidate_atc_codes=candidate_atcs,
            candidate_daily_mg=candidate_daily_mg,
            active_medications=active_list,
            allow_same_ingredient_stacking=override_requested,
        )
        if not verdict.allowed:
            can_doctor_override = (
                override_requested
                and ctx is not None
                and getattr(ctx.user, "role", None) == "DOCTOR"
                and getattr(getattr(ctx.user, "doctor_profile", None), "verification_status", None) == "APPROVED"
            )
            if not can_doctor_override:
                raise HTTPException(
                    status_code=status.HTTP_409_CONFLICT,
                    detail={"error_code": verdict.error_code, "severity": verdict.severity, "message_ar": verdict.message_ar},
                )
        med_id = str(payload.get("id") or uuid.uuid4())
        med = {
            "id": med_id,
            "patient_user_id": pid,
            "custom_name_ar": custom_name,
            "dosage_text_ar": str(payload.get("dosage_text_ar") or "قرص واحد"),
            "stock_pills_remaining": int(payload.get("stock_pills_remaining", 30)),
            "low_stock_threshold": int(payload.get("low_stock_threshold", 5)),
            "atc_codes": candidate_atcs,
            "daily_total_mg": candidate_daily_mg,
            "schedules": schedules_in,
            "is_active": True,
        }
        ledger.medications[med_id] = med
        return med

    from sqlalchemy import select
    from app.models.orm_models import (
        ActiveIngredient,
        DoseLog,
        DrugCatalog,
        DrugCatalogIngredient,
        Medication,
        MedicationIngredient,
        MedicationSchedule,
        User,
    )

    p_uuid = sanitize_uuid(pid, field_name="patient_id")
    pat_user = (await db.execute(select(User).where(User.id == p_uuid))).scalar_one_or_none()
    if pat_user is None:
        raise HTTPException(status_code=status.HTTP_404_NOT_FOUND, detail="PATIENT_NOT_FOUND")
    age_years = max(0, now_cairo().year - int(pat_user.birth_year))

    # Resolve catalog ingredients if `drug_catalog_id` provided
    catalog_uuid: uuid.UUID | None = None
    ing_links: list[tuple[uuid.UUID, str, float]] = []
    if payload.get("drug_catalog_id"):
        catalog_uuid = sanitize_uuid(payload["drug_catalog_id"], field_name="drug_catalog_id")
        cat_rows = (
            await db.execute(
                select(ActiveIngredient.id, ActiveIngredient.atc_code, DrugCatalogIngredient.strength_mg)
                .join(DrugCatalogIngredient, DrugCatalogIngredient.ingredient_id == ActiveIngredient.id)
                .where(DrugCatalogIngredient.drug_catalog_id == catalog_uuid)
            )
        ).all()
        for iid, atc, smg in cat_rows:
            ing_links.append((iid, str(atc), float(smg)))
            if str(atc) not in candidate_atcs:
                candidate_atcs.append(str(atc))
        if candidate_daily_mg <= 0.0 and ing_links:
            freq = max(1, len(schedules_in))
            qty = max(1, int(payload.get("dose_quantity_per_intake", 1)))
            candidate_daily_mg = sum(s for _, _, s in ing_links) * qty * freq
    elif candidate_atcs:
        ai_rows = (
            await db.execute(select(ActiveIngredient.id, ActiveIngredient.atc_code).where(ActiveIngredient.atc_code.in_(candidate_atcs)))
        ).all()
        per_ing_mg = candidate_daily_mg / max(1, len(ai_rows) * max(1, len(schedules_in)))
        for iid, atc in ai_rows:
            ing_links.append((iid, str(atc), max(0.0, per_ing_mg)))

    active_meds = await _load_pg_active_meds_for_ddi(db, p_uuid)
    pg_rules = await load_ddinter_rules_from_postgres(db)

    actor_uuid = sanitize_uuid(ctx.user.id, field_name="actor") if ctx else p_uuid
    actor_role = str(getattr(ctx.user, "role", "PATIENT")) if ctx else "PATIENT"
    can_doctor_override = (
        override_requested
        and ctx is not None
        and actor_role == "DOCTOR"
        and getattr(getattr(ctx.user, "doctor_profile", None), "verification_status", None) == "APPROVED"
    )

    # Evaluate Gate 1, Gate 2, and Gate 3 using live PG active meds & live PG DDInter matrix
    verdict = evaluate_three_gate_medication_safety(
        patient_age_years=age_years,
        candidate_name_ar=custom_name,
        candidate_atc_codes=candidate_atcs,
        candidate_daily_mg=candidate_daily_mg,
        active_medications=active_meds,
        allow_same_ingredient_stacking=can_doctor_override,
    )
    if verdict.allowed and active_meds and candidate_atcs:
        # Also verify against dynamic PostgreSQL drug_interactions rows added post-startup
        for act in active_meds:
            for c_atc in candidate_atcs:
                for a_atc in act.atc_codes:
                    if c_atc == a_atc:
                        continue
                    hit = pg_rules.get(frozenset({c_atc, a_atc}))
                    if hit and hit[0] in ("HIGH", "CONTRAINDICATED"):
                        from app.services.ddi_checker_service import DdiSafetyVerdict

                        verdict = DdiSafetyVerdict(
                            allowed=False,
                            http_status=409,
                            error_code="DRUG_INTERACTION_DETECTED",
                            severity=hit[0],
                            message_ar=hit[1],
                        )
                        break

    ddi_overridden_by: uuid.UUID | None = None
    if not verdict.allowed:
        if not can_doctor_override:
            raise HTTPException(
                status_code=status.HTTP_409_CONFLICT,
                detail={"error_code": verdict.error_code, "severity": verdict.severity, "message_ar": verdict.message_ar},
            )
        ddi_overridden_by = actor_uuid

    med_uuid = sanitize_uuid(payload["id"], field_name="id") if payload.get("id") else uuid.uuid4()
    med_obj = Medication(
        id=med_uuid,
        patient_id=p_uuid,
        drug_catalog_id=catalog_uuid,
        prescribed_by_doctor_id=actor_uuid if actor_role == "DOCTOR" else None,
        ddi_override_by_doctor_id=ddi_overridden_by,
        trade_name_ar=custom_name,
        trade_name_en=payload.get("trade_name_en"),
        scientific_name=payload.get("scientific_name"),
        concentration_text=str(payload.get("dosage_text_ar") or payload.get("concentration_text") or "قرص واحد")[:50],
        dosage_form=_map_dosage_form(payload.get("dosage_form")),
        dose_quantity_per_intake=max(1, int(payload.get("dose_quantity_per_intake", 1))),
        daily_frequency_count=0 if payload.get("is_prn") else max(1, len(schedules_in)),
        frequency_label_ar=str(payload.get("frequency_label_ar") or f"{max(1, len(schedules_in))} مرة يومياً"),
        meal_timing=_map_meal_timing(payload.get("instructions_timing") or payload.get("meal_timing")),
        meal_instructions_ar=payload.get("meal_instructions_ar"),
        is_chronic_continuous=bool(payload.get("is_chronic_continuous", True)),
        remaining_stock_units=max(0, int(payload.get("stock_pills_remaining", 30))),
        low_stock_threshold_days=max(1, int(payload.get("low_stock_threshold", 5))),
        status="ACTIVE",
        last_modified_by_role=actor_role,
    )
    db.add(med_obj)
    await db.flush()

    for iid, _atc, strength_mg in ing_links:
        db.add(MedicationIngredient(medication_id=med_uuid, ingredient_id=iid, strength_mg_per_unit=strength_mg))

    today_local = now_cairo().date()
    created_scheds: list[dict[str, Any]] = []
    pending_dose_logs: list[DoseLog] = []
    for idx, sc in enumerate(schedules_in):
        sc_uuid = sanitize_uuid(sc["id"], field_name="schedule_id") if sc.get("id") else uuid.uuid4()
        t_str = str(sc.get("scheduled_time") or sc.get("scheduled_time_hhmm") or "08:00")
        t_obj = _parse_hhmm(t_str)
        sched_row = MedicationSchedule(
            id=sc_uuid,
            medication_id=med_uuid,
            recurrence_type="PRN_AS_NEEDED" if payload.get("is_prn") else "DAILY",
            scheduled_local_time=t_obj,
            days_of_week=sc.get("days_of_week") or [1, 2, 3, 4, 5, 6, 7],
            period_label_ar=str(sc.get("period_label_ar") or ("صباحاً" if t_obj.hour < 12 else "مساءً")),
            is_enabled=True,
        )
        db.add(sched_row)
        created_scheds.append({"id": str(sc_uuid), "scheduled_time": t_obj.strftime("%H:%M")})

        if not payload.get("is_prn"):
            sched_utc = combine_cairo_local_to_utc(today_local, t_obj.strftime("%H:%M"))
            pending_dose_logs.append(
                DoseLog(
                    id=uuid.uuid4(),
                    schedule_id=sc_uuid,
                    medication_id=med_uuid,
                    patient_id=p_uuid,
                    is_prn_dose=False,
                    scheduled_date_local=today_local,
                    scheduled_for_utc=sched_utc,
                    status="PENDING_CONFIRMATION",
                    idempotency_key=f"init:{sc_uuid}:{today_local.isoformat()}:{idx}",
                )
            )

    if pending_dose_logs:
        await db.flush()
        for dl in pending_dose_logs:
            db.add(dl)

    await append_tamper_evident_audit_log(
        db,
        actor_user_id=actor_uuid,
        patient_id=p_uuid,
        event_category="MEDICATION_DDI_OVERRIDE" if ddi_overridden_by else "MEDICATION",
        event_action="MEDICATION_CREATED_DDI_OVERRIDDEN" if ddi_overridden_by else "MEDICATION_CREATED",
        payload_json={"medication_id": str(med_uuid), "trade_name_ar": custom_name, "atcs": candidate_atcs},
    )
    await db.commit()
    return {
        "id": str(med_uuid),
        "patient_user_id": pid,
        "custom_name_ar": custom_name,
        "dosage_text_ar": med_obj.concentration_text,
        "dosage_form": str(med_obj.dosage_form),
        "dose_quantity_per_intake": int(med_obj.dose_quantity_per_intake),
        "daily_frequency_count": int(med_obj.daily_frequency_count),
        "frequency_label_ar": med_obj.frequency_label_ar,
        "instructions_timing": str(med_obj.meal_timing),
        "meal_timing": str(med_obj.meal_timing),
        "is_chronic_continuous": bool(med_obj.is_chronic_continuous),
        "candidate_daily_mg": candidate_daily_mg,
        "stock_pills_remaining": med_obj.remaining_stock_units,
        "low_stock_threshold": med_obj.low_stock_threshold_days,
        "status": med_obj.status,
        "atc_codes": candidate_atcs,
        "schedules": created_scheds,
        "is_active": True,
    }


@router.post("/medications/safety-check")
async def check_medication_safety(
    payload: dict[str, Any] = Body(default_factory=dict),
    patient_id: str | None = Depends(RequireCareCirclePermission("can_view_daily_vitals")),
    ctx: AuthenticatedContext | None = Depends(get_authenticated_context),
    db: Any = Depends(get_async_db),
) -> dict[str, Any]:
    if patient_id:
        pid = str(patient_id)
    elif ctx is not None:
        pid = str(ctx.user.id)
    else:
        raise HTTPException(status_code=status.HTTP_401_UNAUTHORIZED, detail="MISSING_BEARER_TOKEN")
    requested_pid = str(payload.get("patient_user_id") or "").strip()
    if requested_pid and requested_pid != pid:
        if ctx is None:
            raise HTTPException(status_code=status.HTTP_403_FORBIDDEN, detail="FORBIDDEN_PATIENT_SCOPE")
        from app.core.security import check_active_care_circle_link

        allowed = await check_active_care_circle_link(
            actor_user_id=str(ctx.user.id),
            actor_role=str(ctx.user.role),
            patient_id=requested_pid,
            db=db,
            required_flag="can_view_daily_vitals",
        )
        if not allowed:
            raise HTTPException(status_code=status.HTTP_403_FORBIDDEN, detail="FORBIDDEN_ABAC_PERMISSION:can_view_daily_vitals")
        pid = requested_pid
    custom_name = str(payload.get("custom_name_ar") or "")
    candidate_atcs = [str(c).strip().upper() for c in (payload.get("candidate_atc_codes") or [])]
    candidate_daily_mg = float(payload.get("candidate_daily_mg") or 0.0)

    if not _use_live_db(db):
        age_years = int((ledger.users.get(pid) or {}).get("age_years", 70))
        active_list = [
            ActivePatientDrug(str(m["custom_name_ar"]), tuple(m.get("atc_codes") or ()), float(m.get("daily_total_mg", 0.0)))
            for m in ledger.medications.values()
            if m.get("patient_user_id") == pid and m.get("is_active", True)
        ]
    else:
        from sqlalchemy import select
        from app.models.orm_models import User

        p_uuid = sanitize_uuid(pid, field_name="patient_user_id")
        pat = (await db.execute(select(User.birth_year).where(User.id == p_uuid))).scalar_one_or_none()
        age_years = max(0, now_cairo().year - int(pat or 1955))
        active_list = await _load_pg_active_meds_for_ddi(db, p_uuid)

    verdict = evaluate_three_gate_medication_safety(
        patient_age_years=age_years,
        candidate_name_ar=custom_name,
        candidate_atc_codes=candidate_atcs,
        candidate_daily_mg=candidate_daily_mg,
        active_medications=active_list,
    )
    return {
        "safe": verdict.allowed,
        "allowed": verdict.allowed,
        "error_code": verdict.error_code,
        "severity": verdict.severity,
        "message_ar": verdict.message_ar,
    }


@router.get("/medications/catalog/search", operation_id="searchEgyptianDrugCatalog")
async def search_egyptian_drug_catalog(
    q: str = Query(default="", min_length=0),
    claims: dict[str, Any] | None = Depends(verify_jwt_access_token_claims),
    db: Any = Depends(get_async_db),
) -> list[dict[str, Any]]:
    _require_claims(claims)
    cleaned = q.strip()
    if not cleaned:
        return []
    return await _search_catalog_pg_or_sqlite(db, cleaned)


@router.get("/medications/doses/today", operation_id="getTodayDoseTimeline")
async def get_today_dose_timeline(
    patient_id: str | None = Depends(RequireCareCirclePermission("can_view_daily_vitals")),
    db: Any = Depends(get_async_db),
) -> list[dict[str, Any]]:
    pid = _require_patient(patient_id)
    if not _use_live_db(db):
        return [d for d in ledger.dose_logs.values() if d.get("patient_id") == pid]

    from sqlalchemy import select, text
    from app.models.orm_models import DoseLog, Medication, MedicationSchedule

    p_uuid = sanitize_uuid(pid, field_name="patient_id")
    today_local = now_cairo().date()

    # Materialize today's missing DAILY schedule logs idempotently
    scheds = (
        await db.execute(
            select(MedicationSchedule, Medication)
            .join(Medication, Medication.id == MedicationSchedule.medication_id)
            .where(
                Medication.patient_id == p_uuid,
                Medication.status == "ACTIVE",
                Medication.deleted_at.is_(None),
                MedicationSchedule.is_enabled.is_(True),
                MedicationSchedule.recurrence_type == "DAILY",
            )
        )
    ).all()

    inserted_any = False
    for sc, med in scheds:
        t_str = sc.scheduled_local_time.strftime("%H:%M") if sc.scheduled_local_time else "08:00"
        sched_utc = combine_cairo_local_to_utc(today_local, t_str)
        res = await db.execute(
            text(
                """
                INSERT INTO dose_logs (
                    id, schedule_id, medication_id, patient_id, is_prn_dose,
                    scheduled_date_local, scheduled_for_utc, status, idempotency_key
                )
                VALUES (
                    CAST(:id AS uuid), CAST(:sid AS uuid), CAST(:mid AS uuid), CAST(:pid AS uuid), FALSE,
                    :d_local, :s_utc, 'PENDING_CONFIRMATION', :ikey
                )
                ON CONFLICT (schedule_id, scheduled_date_local) WHERE is_prn_dose = FALSE DO NOTHING
                RETURNING id
                """
            ),
            {
                "id": str(uuid.uuid4()),
                "sid": str(sc.id),
                "mid": str(med.id),
                "pid": str(p_uuid),
                "d_local": today_local,
                "s_utc": sched_utc,
                "ikey": f"daily:{sc.id}:{today_local.isoformat()}",
            },
        )
        if res.fetchone() is not None:
            inserted_any = True
    if inserted_any:
        await db.commit()

    rows = (
        await db.execute(
            select(DoseLog, Medication, MedicationSchedule)
            .join(Medication, Medication.id == DoseLog.medication_id)
            .join(MedicationSchedule, MedicationSchedule.id == DoseLog.schedule_id)
            .where(DoseLog.patient_id == p_uuid, DoseLog.scheduled_date_local == today_local)
            .order_by(DoseLog.scheduled_for_utc.asc())
        )
    ).all()

    return [
        {
            "dose_log_id": str(dl.id),
            "schedule_id": str(dl.schedule_id),
            "medication_id": str(dl.medication_id),
            "trade_name_ar": med.trade_name_ar,
            "concentration_text": med.concentration_text,
            "dosage_text_ar": med.concentration_text,
            "meal_timing": str(med.meal_timing),
            "meal_instructions_ar": med.meal_instructions_ar or str(med.meal_timing),
            "scheduled_date_local": dl.scheduled_date_local.isoformat() if dl.scheduled_date_local else today_local.isoformat(),
            "scheduled_time": sc.scheduled_local_time.strftime("%H:%M") if sc.scheduled_local_time else "08:00",
            "scheduled_time_ar": sc.period_label_ar or (sc.scheduled_local_time.strftime("%H:%M") if sc.scheduled_local_time else "08:00"),
            "scheduled_for_utc": dl.scheduled_for_utc.isoformat() if dl.scheduled_for_utc else None,
            "status": str(dl.status),
            "snooze_count": int(dl.snooze_count),
            "taken_at_utc": dl.taken_at_utc.isoformat() if dl.taken_at_utc else None,
            "remaining_stock_units": int(med.remaining_stock_units),
        }
        for dl, med, sc in rows
    ]


_DOSE_ACTION_ALIASES: dict[str, str] = {
    "TAKEN": "TAKEN",
    "TAKE": "TAKEN",
    "CONFIRM_TAKEN": "TAKEN",
    "SNOOZED_15M": "SNOOZED_15M",
    "SNOOZE": "SNOOZED_15M",
    "SKIPPED": "SKIPPED",
    "SKIP": "SKIPPED",
}


async def _record_dose_action_impl(
    payload: dict[str, Any],
    *,
    x_idempotency_key: str | None = None,
    patient_id: str | None = None,
    ctx: AuthenticatedContext | None = None,
    db: Any = None,
) -> dict[str, Any]:
    pid = _require_patient(patient_id)
    dose_log_id = str(payload.get("dose_log_id") or "")
    medication_id = str(payload.get("medication_id") or "")
    raw_action = str(payload.get("action") or "TAKEN").upper().strip()
    action = _DOSE_ACTION_ALIASES.get(raw_action, raw_action)
    if not dose_log_id or action not in ("TAKEN", "SNOOZED_15M", "SKIPPED"):
        raise HTTPException(status_code=status.HTTP_422_UNPROCESSABLE_ENTITY, detail="INVALID_DOSE_ACTION_PAYLOAD")
    raw_idem = str(x_idempotency_key or payload.get("idempotency_key") or "").strip()
    scoped_idem = f"{pid}:{raw_idem}"[:64] if raw_idem else None

    if not _use_live_db(db):
        if not medication_id:
            medication_id = str((ledger.dose_logs.get(dose_log_id) or {}).get("medication_id") or "")
        try:
            res = await ledger.transition_dose_status(
                dose_log_id=dose_log_id,
                medication_id=medication_id,
                new_status=action,
                idempotency_key=scoped_idem,
            )
            return res
        except InvalidDoseTransitionError as exc:
            raise HTTPException(status_code=status.HTTP_409_CONFLICT, detail=str(exc)) from exc

    from sqlalchemy import select
    from app.models.orm_models import DoseLog, Medication, Notification

    d_uuid = sanitize_uuid(dose_log_id, field_name="dose_log_id")
    p_uuid = sanitize_uuid(pid, field_name="patient_id")
    if scoped_idem:
        replay = (
            await db.execute(
                select(DoseLog).where(
                    DoseLog.patient_id == p_uuid,
                    DoseLog.idempotency_key.in_([scoped_idem, raw_idem[:64]]),
                )
            )
        ).scalar_one_or_none()
        if replay is not None:
            med_r = (await db.execute(select(Medication).where(Medication.id == replay.medication_id))).scalar_one_or_none()
            return {
                "dose_log_id": str(replay.id),
                "medication_id": str(replay.medication_id),
                "status": str(replay.status),
                "snooze_count": int(replay.snooze_count),
                "remaining_stock_units": int(med_r.remaining_stock_units) if med_r else 0,
                "idempotent_replay": True,
            }

    dose_row = (
        await db.execute(
            select(DoseLog).where(DoseLog.id == d_uuid, DoseLog.patient_id == p_uuid).with_for_update()
        )
    ).scalar_one_or_none()
    if dose_row is None:
        raise HTTPException(status_code=status.HTTP_404_NOT_FOUND, detail="DOSE_LOG_NOT_FOUND")

    med_row = (
        await db.execute(select(Medication).where(Medication.id == dose_row.medication_id).with_for_update())
    ).scalar_one_or_none()
    was_taken = str(dose_row.status) == "TAKEN"
    if was_taken and action in ("SNOOZED_15M", "SKIPPED"):
        raise HTTPException(status_code=status.HTTP_409_CONFLICT, detail="INVALID_DOSE_TRANSITION:CANNOT_REVERT_TAKEN")

    if action == "SNOOZED_15M":
        if int(dose_row.snooze_count or 0) >= 2:
            raise HTTPException(status_code=status.HTTP_409_CONFLICT, detail="MAX_SNOOZE_LIMIT_EXCEEDED")
        dose_row.snooze_count = int(dose_row.snooze_count or 0) + 1

    via = str(payload.get("confirmed_via") or "TOUCH_BUTTON").upper()
    if via not in ("TOUCH_BUTTON", "VOICE_ASSISTANT", "CAREGIVER_REMOTE"):
        via = "TOUCH_BUTTON"

    actor_uuid = sanitize_uuid(ctx.user.id, field_name="actor") if ctx else p_uuid
    dose_row.status = action
    if action == "TAKEN" and not was_taken:
        dose_row.taken_at_utc = datetime.now(timezone.utc)
        dose_row.confirmed_by_user_id = actor_uuid
        dose_row.confirmed_via = via
        if med_row is not None:
            qty = max(1, int(med_row.dose_quantity_per_intake or 1))
            med_row.remaining_stock_units = max(0, int(med_row.remaining_stock_units or 0) - qty)
            if med_row.remaining_stock_units <= int(med_row.low_stock_threshold_days or 5):
                db.add(
                    Notification(
                        recipient_user_id=p_uuid,
                        category="MEDICATION",
                        title_ar=f"انخفاض مخزون {med_row.trade_name_ar}",
                        body_ar=f"الرصيد المتبقي {med_row.remaining_stock_units} وحدة فقط.",
                        deep_link_route=f"/medications/{med_row.id}",
                    )
                )

    if scoped_idem:
        dose_row.idempotency_key = scoped_idem

    await append_tamper_evident_audit_log(
        db,
        actor_user_id=actor_uuid,
        patient_id=p_uuid,
        event_category="MEDICATION",
        event_action=f"DOSE_{action}",
        payload_json={"dose_log_id": dose_log_id, "medication_id": str(dose_row.medication_id)},
    )
    await db.commit()
    return {
        "dose_log_id": str(dose_row.id),
        "medication_id": str(dose_row.medication_id),
        "status": str(dose_row.status),
        "snooze_count": int(dose_row.snooze_count),
        "remaining_stock_units": int(med_row.remaining_stock_units) if med_row else 0,
        "idempotent_replay": False,
    }


@router.post("/medications/doses/action", operation_id="recordDoseAction")
async def record_dose_action(
    payload: dict[str, Any] = Body(default_factory=dict),
    x_idempotency_key: str | None = Header(default=None),
    patient_id: str | None = Depends(RequireCareCirclePermission("can_edit_med_schedule")),
    ctx: AuthenticatedContext | None = Depends(get_authenticated_context),
    db: Any = Depends(get_async_db),
) -> dict[str, Any]:
    idem = str(x_idempotency_key) if isinstance(x_idempotency_key, str) else None
    return await _record_dose_action_impl(
        payload,
        x_idempotency_key=idem,
        patient_id=patient_id,
        ctx=ctx,
        db=db,
    )


@router.get("/medications/{medication_id}", operation_id="getMedicationDetails")
async def get_medication_details(
    medication_id: str,
    patient_id: str | None = Depends(RequireCareCirclePermission("can_view_daily_vitals")),
    db: Any = Depends(get_async_db),
) -> dict[str, Any]:
    pid = _require_patient(patient_id)
    if not _use_live_db(db):
        med = ledger.medications.get(medication_id)
        if not med or med.get("patient_user_id") != pid:
            raise HTTPException(status_code=status.HTTP_404_NOT_FOUND, detail="MEDICATION_NOT_FOUND")
        return med

    from sqlalchemy import select
    from app.models.orm_models import ActiveIngredient, Medication, MedicationIngredient, MedicationSchedule

    m_uuid = sanitize_uuid(medication_id, field_name="medication_id")
    p_uuid = sanitize_uuid(pid, field_name="patient_id")
    med = (
        await db.execute(
            select(Medication).where(Medication.id == m_uuid, Medication.patient_id == p_uuid, Medication.deleted_at.is_(None))
        )
    ).scalar_one_or_none()
    if med is None:
        raise HTTPException(status_code=status.HTTP_404_NOT_FOUND, detail="MEDICATION_NOT_FOUND")

    scheds = (await db.execute(select(MedicationSchedule).where(MedicationSchedule.medication_id == m_uuid))).scalars().all()
    ings = (
        await db.execute(
            select(ActiveIngredient.atc_code, ActiveIngredient.ingredient_name_ar, MedicationIngredient.strength_mg_per_unit)
            .join(ActiveIngredient, ActiveIngredient.id == MedicationIngredient.ingredient_id)
            .where(MedicationIngredient.medication_id == m_uuid)
        )
    ).all()
    return {
        "id": str(med.id),
        "patient_user_id": str(med.patient_id),
        "custom_name_ar": med.trade_name_ar,
        "dosage_text_ar": med.concentration_text,
        "dosage_form": str(med.dosage_form),
        "instructions_timing": str(med.meal_timing),
        "frequency_label_ar": med.frequency_label_ar,
        "stock_pills_remaining": int(med.remaining_stock_units),
        "low_stock_threshold": int(med.low_stock_threshold_days),
        "status": med.status,
        "ingredients": [{"atc_code": a, "name_ar": n, "strength_mg": float(s)} for a, n, s in ings],
        "schedules": [
            {"id": str(s.id), "scheduled_time": s.scheduled_local_time.strftime("%H:%M") if s.scheduled_local_time else "08:00", "period_label_ar": s.period_label_ar}
            for s in scheds
        ],
    }


@router.patch("/medications/{medication_id}", operation_id="updateMedicationAndSchedules")
async def update_medication_and_schedules(
    medication_id: str,
    payload: dict[str, Any] = Body(default_factory=dict),
    patient_id: str | None = Depends(RequireCareCirclePermission("can_edit_med_schedule")),
    ctx: AuthenticatedContext | None = Depends(get_authenticated_context),
    db: Any = Depends(get_async_db),
) -> dict[str, Any]:
    pid = _require_patient(patient_id)
    if not _use_live_db(db):
        med = ledger.medications.get(medication_id)
        if not med or med.get("patient_user_id") != pid:
            raise HTTPException(status_code=status.HTTP_404_NOT_FOUND, detail="MEDICATION_NOT_FOUND")
        for f in ("dosage_text_ar", "instructions_timing", "stock_pills_remaining", "is_active", "schedules"):
            if f in payload:
                med[f] = payload[f]
        return med

    from sqlalchemy import select, text
    from app.models.orm_models import Medication, MedicationSchedule

    m_uuid = sanitize_uuid(medication_id, field_name="medication_id")
    p_uuid = sanitize_uuid(pid, field_name="patient_id")
    med = (
        await db.execute(select(Medication).where(Medication.id == m_uuid, Medication.patient_id == p_uuid, Medication.deleted_at.is_(None)))
    ).scalar_one_or_none()
    if med is None:
        raise HTTPException(status_code=status.HTTP_404_NOT_FOUND, detail="MEDICATION_NOT_FOUND")

    if payload.get("custom_name_ar") or payload.get("trade_name_ar"):
        med.trade_name_ar = str(payload.get("custom_name_ar") or payload.get("trade_name_ar")).strip()[:200]
    if "dosage_text_ar" in payload or "concentration_text" in payload:
        med.concentration_text = str(payload.get("dosage_text_ar") or payload.get("concentration_text") or med.concentration_text)[:50]
    if "instructions_timing" in payload or "meal_timing" in payload:
        med.meal_timing = _map_meal_timing(payload.get("instructions_timing") or payload.get("meal_timing"))
    if "meal_instructions_ar" in payload:
        med.meal_instructions_ar = payload["meal_instructions_ar"]
    if "dose_quantity_per_intake" in payload:
        med.dose_quantity_per_intake = max(1, int(payload["dose_quantity_per_intake"]))
    if "frequency_label_ar" in payload:
        med.frequency_label_ar = str(payload["frequency_label_ar"])[:100]
    if "is_chronic_continuous" in payload:
        med.is_chronic_continuous = bool(payload["is_chronic_continuous"])
    if "stock_pills_remaining" in payload:
        med.remaining_stock_units = max(0, int(payload["stock_pills_remaining"]))
    if "low_stock_threshold" in payload:
        med.low_stock_threshold_days = max(1, int(payload["low_stock_threshold"]))
    if "status" in payload:
        raw_st = str(payload["status"]).upper().strip()
        if raw_st == "PAUSED":
            raw_st = "PAUSED_TEMPORARILY"
        if raw_st in ("ACTIVE", "PAUSED_TEMPORARILY"):
            med.status = raw_st
    elif "is_active" in payload:
        med.status = "ACTIVE" if payload["is_active"] else "PAUSED_TEMPORARILY"

    if isinstance(payload.get("schedules"), list) and payload["schedules"]:
        existing_scheds = {
            str(s.id): s
            for s in (
                await db.execute(select(MedicationSchedule).where(MedicationSchedule.medication_id == m_uuid))
            )
            .scalars()
            .all()
        }
        today_local = now_cairo().date()
        for sc in payload["schedules"]:
            t_obj = _parse_hhmm(sc.get("scheduled_time"))
            sc_id = str(sc.get("id") or "")
            sc_row = existing_scheds.get(sc_id)
            if sc_row is not None:
                sc_row.scheduled_local_time = t_obj
                if "is_enabled" in sc:
                    sc_row.is_enabled = bool(sc["is_enabled"])
                if "period_label_ar" in sc and sc["period_label_ar"]:
                    sc_row.period_label_ar = str(sc["period_label_ar"])
                sc_uuid = sc_row.id
            else:
                try:
                    sc_uuid = sanitize_uuid(sc_id, field_name="schedule_id") if sc_id else uuid.uuid4()
                except HTTPException:
                    sc_uuid = uuid.uuid4()
                db.add(
                    MedicationSchedule(
                        id=sc_uuid,
                        medication_id=m_uuid,
                        recurrence_type="DAILY",
                        scheduled_local_time=t_obj,
                        days_of_week=sc.get("days_of_week") or [1, 2, 3, 4, 5, 6, 7],
                        period_label_ar=str(sc.get("period_label_ar") or ("صباحاً" if t_obj.hour < 12 else "مساءً")),
                        is_enabled=bool(sc.get("is_enabled", True)),
                    )
                )
                await db.flush()
            if med.status == "ACTIVE" and bool(sc.get("is_enabled", True)):
                sched_utc = combine_cairo_local_to_utc(today_local, t_obj.strftime("%H:%M"))
                await db.execute(
                    text(
                        """
                        INSERT INTO dose_logs (
                            id, schedule_id, medication_id, patient_id, is_prn_dose,
                            scheduled_date_local, scheduled_for_utc, status, idempotency_key
                        )
                        VALUES (
                            CAST(:id AS uuid), CAST(:sid AS uuid), CAST(:mid AS uuid), CAST(:pid AS uuid), FALSE,
                            :d_local, :s_utc, 'PENDING_CONFIRMATION', :ikey
                        )
                        ON CONFLICT (schedule_id, scheduled_date_local) WHERE is_prn_dose = FALSE DO NOTHING
                        """
                    ),
                    {
                        "id": str(uuid.uuid4()),
                        "sid": str(sc_uuid),
                        "mid": str(m_uuid),
                        "pid": str(p_uuid),
                        "d_local": today_local,
                        "s_utc": sched_utc,
                        "ikey": f"upd:{sc_uuid}:{today_local.isoformat()}",
                    },
                )
        med.daily_frequency_count = max(1, len(payload["schedules"]))

    med.version = int(med.version) + 1
    if ctx is not None:
        med.last_modified_by_role = str(getattr(ctx.user, "role", "PATIENT"))
    await db.commit()
    updated_scheds = (
        await db.execute(select(MedicationSchedule).where(MedicationSchedule.medication_id == m_uuid))
    ).scalars().all()
    return {
        "id": str(med.id),
        "custom_name_ar": med.trade_name_ar,
        "dosage_text_ar": med.concentration_text,
        "instructions_timing": str(med.meal_timing),
        "meal_timing": str(med.meal_timing),
        "stock_pills_remaining": int(med.remaining_stock_units),
        "low_stock_threshold": int(med.low_stock_threshold_days),
        "status": med.status,
        "is_active": med.status == "ACTIVE",
        "schedules": [
            {
                "id": str(s.id),
                "scheduled_time": s.scheduled_local_time.strftime("%H:%M") if s.scheduled_local_time else "08:00",
                "period_label_ar": s.period_label_ar,
                "is_enabled": bool(s.is_enabled),
            }
            for s in updated_scheds
        ],
    }


@router.delete("/medications/{medication_id}", operation_id="discontinueMedication")
async def discontinue_medication(
    medication_id: str,
    patient_id: str | None = Depends(RequireCareCirclePermission("can_edit_med_schedule")),
    ctx: AuthenticatedContext | None = Depends(get_authenticated_context),
    db: Any = Depends(get_async_db),
) -> dict[str, Any]:
    pid = _require_patient(patient_id)
    if not _use_live_db(db):
        med = ledger.medications.get(medication_id)
        if not med or med.get("patient_user_id") != pid:
            raise HTTPException(status_code=status.HTTP_404_NOT_FOUND, detail="MEDICATION_NOT_FOUND")
        med["is_active"] = False
        return {"discontinued": True, "medication_id": medication_id}

    from sqlalchemy import select
    from app.models.orm_models import Medication

    m_uuid = sanitize_uuid(medication_id, field_name="medication_id")
    p_uuid = sanitize_uuid(pid, field_name="patient_id")
    med = (await db.execute(select(Medication).where(Medication.id == m_uuid, Medication.patient_id == p_uuid))).scalar_one_or_none()
    if med is None:
        raise HTTPException(status_code=status.HTTP_404_NOT_FOUND, detail="MEDICATION_NOT_FOUND")
    med.status = "DELETED"
    med.deleted_at = datetime.now(timezone.utc)
    actor_uuid = sanitize_uuid(ctx.user.id, field_name="actor") if ctx else p_uuid
    await append_tamper_evident_audit_log(
        db, actor_user_id=actor_uuid, patient_id=p_uuid, event_category="MEDICATION", event_action="MEDICATION_DISCONTINUED", payload_json={"medication_id": medication_id}
    )
    await db.commit()
    return {"discontinued": True, "medication_id": medication_id}


@router.post("/ocr/prescriptions/scan", status_code=status.HTTP_202_ACCEPTED, operation_id="scanPrescriptionImage")
async def scan_prescription_image(
    request: Request,
    patient_id: str | None = Depends(RequireCareCirclePermission("can_edit_med_schedule")),
    db: Any = Depends(get_async_db),
) -> dict[str, Any]:
    pid = _require_patient(patient_id)
    started = time.monotonic()
    content_type = (request.headers.get("content-type") or "").lower()
    image_bytes = b""
    max_bytes = 10 * 1024 * 1024
    if "multipart/form-data" in content_type:
        form = await request.form()
        img = form.get("prescription_image") or form.get("file") or form.get("image")
        if hasattr(img, "read"):
            image_bytes = await img.read(max_bytes + 1)
        elif isinstance(img, str) and img.strip():
            try:
                image_bytes = base64.b64decode(img.strip(), validate=True)
            except Exception as exc:
                raise HTTPException(status_code=status.HTTP_422_UNPROCESSABLE_ENTITY, detail="INVALID_BASE64_IMAGE") from exc
    else:
        try:
            body = await request.json()
        except Exception:
            body = {}
        if body.get("image_base64"):
            try:
                image_bytes = base64.b64decode(str(body["image_base64"]).strip(), validate=True)
            except Exception as exc:
                raise HTTPException(status_code=status.HTTP_422_UNPROCESSABLE_ENTITY, detail="INVALID_BASE64_IMAGE") from exc

    if not image_bytes:
        raise HTTPException(status_code=status.HTTP_422_UNPROCESSABLE_ENTITY, detail="PRESCRIPTION_IMAGE_REQUIRED")
    if len(image_bytes) > max_bytes:
        raise HTTPException(status_code=status.HTTP_422_UNPROCESSABLE_ENTITY, detail="IMAGE_EXCEEDS_10MB_LIMIT")
    is_valid_img = (
        image_bytes.startswith(b"\xff\xd8\xff")
        or image_bytes.startswith(b"\x89PNG\r\n\x1a\n")
        or (image_bytes.startswith(b"RIFF") and image_bytes[8:12] == b"WEBP")
    )
    if not is_valid_img:
        raise HTTPException(status_code=status.HTTP_422_UNPROCESSABLE_ENTITY, detail="INVALID_IMAGE_MAGIC_BYTES_ONLY_JPG_PNG_WEBP_ALLOWED")

    job_uuid = uuid.uuid4()
    s3_key = f"prescriptions/{pid}/{job_uuid}.jpg"
    await upload_bytes_to_s3(bucket=settings.minio_bucket_prescriptions, object_key=s3_key, data=image_bytes, content_type="image/jpeg")

    extracted_items: list[dict[str, Any]] = []
    doctor_name: str | None = None
    try:
        import httpx

        async with httpx.AsyncClient(timeout=65.0) as client:
            resp = await client.post(
                f"{settings.ai_engine_url.rstrip('/')}/ai/ocr/extract",
                headers=_ai_headers(),
                files={"file": ("prescription.jpg", image_bytes, "image/jpeg")},
            )
            if resp.status_code != 200:
                raise HTTPException(status_code=status.HTTP_503_SERVICE_UNAVAILABLE, detail=f"AI_OCR_UPSTREAM_{resp.status_code}")
            ai_json = resp.json()
            doctor_name = ai_json.get("doctor_name")
            extracted_items = list(ai_json.get("items") or [])
    except HTTPException:
        raise
    except Exception as exc:
        raise HTTPException(status_code=status.HTTP_503_SERVICE_UNAVAILABLE, detail=f"AI_OCR_ENGINE_UNAVAILABLE:{exc}") from exc

    metrics_registry.observe_ocr_latency(time.monotonic() - started)

    _ocr_state_map = {
        "READY_TO_CONFIRM": "READY_TO_CONFIRM",
        "MATCHED": "READY_TO_CONFIRM",
        "AMBIGUOUS_STRENGTH": "NEEDS_COMPLETION",
        "LASA_WARNING": "LASA_WARNING",
        "NEEDS_COMPLETION": "NEEDS_COMPLETION",
        "UNRESOLVED": "NEEDS_COMPLETION",
    }
    enriched_items: list[dict[str, Any]] = []
    has_ambiguous = False
    for raw_item in extracted_items:
        q_name = str(raw_item.get("matched_trade_name_ar") or raw_item.get("extracted_name_raw") or "")
        cat_hits = await _search_catalog_pg_or_sqlite(db, q_name) if q_name else []
        top_hit = cat_hits[0] if cat_hits else {}
        raw_state = str(raw_item.get("verification_state") or "READY_TO_CONFIRM").upper().strip()
        ver_state = _ocr_state_map.get(raw_state, "NEEDS_COMPLETION")
        if ver_state != "READY_TO_CONFIRM":
            has_ambiguous = True
        name_conf = float(raw_item.get("name_confidence") if raw_item.get("name_confidence") is not None else 0.9)
        conc_conf = float(raw_item.get("concentration_confidence") if raw_item.get("concentration_confidence") is not None else 0.8)
        enriched_items.append(
            {
                "id": str(uuid.uuid4()),
                "matched_drug_catalog_id": top_hit.get("id") or raw_item.get("matched_drug_catalog_id"),
                "extracted_name_raw": str(raw_item.get("extracted_name_raw") or q_name),
                "matched_trade_name_ar": top_hit.get("trade_name_ar") or q_name,
                "extracted_concentration": raw_item.get("extracted_concentration"),
                "verification_state": ver_state,
                "name_confidence": name_conf,
                "concentration_confidence": conc_conf,
                "suggested_concentrations": raw_item.get("suggested_concentrations") or top_hit.get("available_concentrations") or [],
                "atc_codes": top_hit.get("atc_codes") or raw_item.get("atc_codes") or [],
                "dosage_form": _map_dosage_form(raw_item.get("dosage_form")),
                "meal_timing": _map_meal_timing(raw_item.get("instructions_timing") or raw_item.get("meal_timing")),
                "frequency_ar": str(raw_item.get("frequency_ar") or "مرة يومياً"),
                "first_dose_time": str(raw_item.get("first_dose_time") or "08:00"),
            }
        )

    if not _use_live_db(db):
        job = {"job_id": str(job_uuid), "patient_user_id": pid, "status": "COMPLETED", "items": enriched_items}
        ledger.ocr_jobs[str(job_uuid)] = job
        return job

    from app.models.orm_models import PrescriptionOcrItem, PrescriptionOcrScan

    p_uuid = sanitize_uuid(pid, field_name="patient_id")
    scan = PrescriptionOcrScan(
        id=job_uuid,
        patient_id=p_uuid,
        image_s3_key=s3_key,
        extracted_doctor_name=doctor_name,
        has_ambiguous_items=has_ambiguous,
    )
    db.add(scan)
    await db.flush()
    for it in enriched_items:
        cat_uuid = sanitize_uuid(it["matched_drug_catalog_id"], field_name="matched_drug_catalog_id") if it.get("matched_drug_catalog_id") else None
        db.add(
            PrescriptionOcrItem(
                id=uuid.UUID(it["id"]),
                scan_id=job_uuid,
                matched_drug_catalog_id=cat_uuid,
                extracted_name_raw=it["extracted_name_raw"][:200],
                matched_trade_name_ar=(it.get("matched_trade_name_ar") or "")[:200],
                extracted_concentration=it.get("extracted_concentration"),
                verification_state=it["verification_state"],
                name_confidence=it["name_confidence"],
                concentration_confidence=it["concentration_confidence"],
                suggested_concentrations_json=it["suggested_concentrations"],
                dosage_form=it["dosage_form"],
                meal_timing=it["meal_timing"],
                frequency_ar=it.get("frequency_ar"),
                first_dose_time=_parse_hhmm(it.get("first_dose_time")),
            )
        )
    await db.commit()
    return {
        "job_id": str(job_uuid),
        "patient_user_id": pid,
        "status": "COMPLETED",
        "extracted_doctor_name": doctor_name,
        "has_ambiguous_items": has_ambiguous,
        "image_url": generate_presigned_get_url(bucket=settings.minio_bucket_prescriptions, object_key=s3_key),
        "items": enriched_items,
    }


@router.get("/ocr/prescriptions/{job_id}", operation_id="getPrescriptionOcrResult")
async def get_prescription_ocr_result(
    job_id: str,
    patient_id: str | None = Depends(RequireCareCirclePermission("can_edit_med_schedule")),
    db: Any = Depends(get_async_db),
) -> dict[str, Any]:
    pid = _require_patient(patient_id)
    if not _use_live_db(db):
        job = ledger.ocr_jobs.get(job_id)
        if not job or job.get("patient_user_id") != pid:
            raise HTTPException(status_code=status.HTTP_404_NOT_FOUND, detail="OCR_JOB_NOT_FOUND")
        return job

    from sqlalchemy import select
    from app.models.orm_models import PrescriptionOcrItem, PrescriptionOcrScan

    j_uuid = sanitize_uuid(job_id, field_name="job_id")
    p_uuid = sanitize_uuid(pid, field_name="patient_id")
    scan = (await db.execute(select(PrescriptionOcrScan).where(PrescriptionOcrScan.id == j_uuid, PrescriptionOcrScan.patient_id == p_uuid))).scalar_one_or_none()
    if scan is None:
        raise HTTPException(status_code=status.HTTP_404_NOT_FOUND, detail="OCR_JOB_NOT_FOUND")
    items = (await db.execute(select(PrescriptionOcrItem).where(PrescriptionOcrItem.scan_id == j_uuid))).scalars().all()
    return {
        "job_id": str(scan.id),
        "patient_user_id": pid,
        "status": "CONFIRMED" if scan.is_confirmed_by_user else "COMPLETED",
        "extracted_doctor_name": scan.extracted_doctor_name,
        "items": [
            {
                "id": str(it.id),
                "matched_drug_catalog_id": str(it.matched_drug_catalog_id) if it.matched_drug_catalog_id else None,
                "extracted_name_raw": it.extracted_name_raw,
                "matched_trade_name_ar": it.matched_trade_name_ar,
                "extracted_concentration": it.extracted_concentration,
                "verification_state": it.verification_state,
                "suggested_concentrations": it.suggested_concentrations_json or [],
                "frequency_ar": it.frequency_ar,
                "meal_timing": str(it.meal_timing),
            }
            for it in items
        ],
    }


@router.post("/ocr/prescriptions/{job_id}/confirm", operation_id="confirmAndImportOcrMedications")
async def confirm_and_import_ocr_medications(
    job_id: str,
    payload: dict[str, Any] = Body(default_factory=dict),
    patient_id: str | None = Depends(RequireCareCirclePermission("can_edit_med_schedule")),
    ctx: AuthenticatedContext | None = Depends(get_authenticated_context),
    db: Any = Depends(get_async_db),
) -> dict[str, Any]:
    pid = _require_patient(patient_id)
    items = list(payload.get("confirmed_items") or payload.get("items") or [])
    if not items and _use_live_db(db):
        from sqlalchemy import select
        from app.models.orm_models import PrescriptionOcrItem, PrescriptionOcrScan

        j_uuid = sanitize_uuid(job_id, field_name="job_id")
        p_uuid = sanitize_uuid(pid, field_name="patient_id")
        scan_owner = (
            await db.execute(
                select(PrescriptionOcrScan.id).where(
                    PrescriptionOcrScan.id == j_uuid,
                    PrescriptionOcrScan.patient_id == p_uuid,
                )
            )
        ).scalar_one_or_none()
        if scan_owner is None:
            raise HTTPException(status_code=status.HTTP_404_NOT_FOUND, detail="OCR_SCAN_NOT_FOUND")
        rows = (await db.execute(select(PrescriptionOcrItem).where(PrescriptionOcrItem.scan_id == j_uuid))).scalars().all()
        items = [
            {
                "matched_trade_name_ar": r.matched_trade_name_ar or r.extracted_name_raw,
                "drug_catalog_id": str(r.matched_drug_catalog_id) if r.matched_drug_catalog_id else None,
                "dosage_text_ar": r.extracted_concentration or "قرص واحد",
                "instructions_timing": str(r.meal_timing or "AFTER_MEAL"),
                "scheduled_time": r.first_dose_time.strftime("%H:%M") if r.first_dose_time else "08:00",
            }
            for r in rows
        ]

    created: list[dict[str, Any]] = []
    for item in items:
        med_payload = {
            "custom_name_ar": item.get("trade_name_ar") or item.get("matched_trade_name_ar") or item.get("custom_name_ar"),
            "drug_catalog_id": item.get("drug_catalog_id") or item.get("matched_drug_catalog_id"),
            "dosage_text_ar": item.get("concentration_text") or item.get("dosage_text_ar") or item.get("extracted_concentration") or "قرص واحد",
            "instructions_timing": item.get("instructions_timing") or item.get("meal_timing") or "AFTER_MEAL",
            "candidate_atc_codes": item.get("candidate_atc_codes") or item.get("atc_codes") or [],
            "candidate_daily_mg": float(item.get("candidate_daily_mg") or 0.0),
            "override_ddi_warning": bool(item.get("override_ddi_warning", False)),
            "schedules": item.get("schedules") or [{"id": str(uuid.uuid4()), "scheduled_time": item.get("scheduled_time", "08:00")}],
        }
        res = await create_medication_with_schedules(med_payload, patient_id=pid, ctx=ctx, db=db)
        created.append(res)

    if _use_live_db(db):
        from sqlalchemy import select
        from app.models.orm_models import PrescriptionOcrScan

        j_uuid = sanitize_uuid(job_id, field_name="job_id")
        p_uuid = sanitize_uuid(pid, field_name="patient_id")
        scan = (
            await db.execute(
                select(PrescriptionOcrScan).where(
                    PrescriptionOcrScan.id == j_uuid,
                    PrescriptionOcrScan.patient_id == p_uuid,
                )
            )
        ).scalar_one_or_none()
        if scan is None:
            raise HTTPException(status_code=status.HTTP_404_NOT_FOUND, detail="OCR_SCAN_NOT_FOUND")
        scan.is_confirmed_by_user = True
        scan.confirmed_at = datetime.now(timezone.utc)
        if ctx is not None:
            scan.confirmed_by_user_id = sanitize_uuid(ctx.user.id, field_name="actor")
        await db.commit()

    return {"job_id": job_id, "confirmed_count": len(created), "medications": created}


@router.post("/voice/command", operation_id="processArabicVoiceCommand")
async def process_arabic_voice_command(
    request: Request,
    patient_id: str | None = Depends(RequireCareCirclePermission("can_edit_med_schedule")),
    ctx: AuthenticatedContext | None = Depends(get_authenticated_context),
    db: Any = Depends(get_async_db),
) -> dict[str, Any]:
    pid = _require_patient(patient_id)
    content_type = (request.headers.get("content-type") or "").lower()
    transcript = ""
    audio_bytes = b""
    max_audio_bytes = 10 * 1024 * 1024

    if "multipart/form-data" in content_type:
        form = await request.form()
        transcript = str(form.get("transcript") or form.get("text") or "")
        audio_file = form.get("audio") or form.get("file")
        if hasattr(audio_file, "read"):
            audio_bytes = await audio_file.read(max_audio_bytes + 1)
    else:
        try:
            body = await request.json()
        except Exception:
            body = {}
        transcript = str(body.get("transcript") or body.get("text") or "")
        if body.get("audio_base64"):
            try:
                audio_bytes = base64.b64decode(str(body["audio_base64"]).strip(), validate=True)
            except Exception as exc:
                raise HTTPException(status_code=status.HTTP_422_UNPROCESSABLE_ENTITY, detail="INVALID_BASE64_AUDIO") from exc

    if len(audio_bytes) > max_audio_bytes:
        raise HTTPException(status_code=status.HTTP_422_UNPROCESSABLE_ENTITY, detail="AUDIO_EXCEEDS_10MB_LIMIT")
    if not transcript.strip() and not audio_bytes:
        raise HTTPException(status_code=status.HTTP_422_UNPROCESSABLE_ENTITY, detail="AUDIO_OR_TRANSCRIPT_REQUIRED")

    try:
        import httpx

        async with httpx.AsyncClient(timeout=45.0) as client:
            if audio_bytes:
                resp = await client.post(
                    f"{settings.ai_engine_url.rstrip('/')}/ai/voice/command",
                    headers=_ai_headers(),
                    files={"audio": ("command.wav", audio_bytes, "audio/wav")},
                    data={"transcript": transcript},
                )
            else:
                resp = await client.post(
                    f"{settings.ai_engine_url.rstrip('/')}/ai/nlu/predict",
                    headers=_ai_headers(),
                    json={"text": transcript},
                )
            if resp.status_code != 200:
                raise HTTPException(status_code=status.HTTP_503_SERVICE_UNAVAILABLE, detail=f"AI_VOICE_UPSTREAM_{resp.status_code}")
            nlu = resp.json()
    except HTTPException:
        raise
    except Exception as exc:
        raise HTTPException(status_code=status.HTTP_503_SERVICE_UNAVAILABLE, detail=f"AI_VOICE_ENGINE_UNAVAILABLE:{exc}") from exc

    intent = str(nlu.get("intent") or "INQUIRY_NEXT_DOSE").upper()
    slots = dict(nlu.get("slots") or {})
    eff_transcript = str(nlu.get("transcript") or transcript).strip()
    executed_effect: dict[str, Any] = {}
    dynamic_reply_ar: str | None = None

    if db is not None:
        from sqlalchemy import select
        from app.models.orm_models import DailyRoutineLog, DoseLog, Medication, MedicationSchedule

        p_uuid = sanitize_uuid(pid, field_name="patient_id")
        if intent in ("CONFIRM_MEDICATION_TAKEN", "CONFIRM_DOSE", "SNOOZE_MEDICATION", "SKIP_MEDICATION"):
            today_local = now_cairo().date()
            pending = (
                await db.execute(
                    select(DoseLog)
                    .where(
                        DoseLog.patient_id == p_uuid,
                        DoseLog.scheduled_date_local == today_local,
                        DoseLog.status.in_(["PENDING_CONFIRMATION", "SNOOZED_15M"]),
                    )
                    .order_by(DoseLog.scheduled_for_utc.asc())
                    .limit(1)
                )
            ).scalar_one_or_none()
            if pending is not None:
                dose_act = "SNOOZED_15M" if intent == "SNOOZE_MEDICATION" else ("SKIPPED" if intent == "SKIP_MEDICATION" else "TAKEN")
                executed_effect = await _record_dose_action_impl(
                    {"dose_log_id": str(pending.id), "action": dose_act, "confirmed_via": "VOICE_ASSISTANT"},
                    patient_id=pid,
                    ctx=ctx,
                    db=db,
                )
                med_r = (await db.execute(select(Medication.trade_name_ar).where(Medication.id == pending.medication_id))).scalar_one_or_none()
                mname = str(med_r or "الدواء")
                if dose_act == "TAKEN":
                    dynamic_reply_ar = f"تم تسجيل أخذ جرعة {mname} بنجاح، الرصيد المتبقي {executed_effect.get('remaining_stock_units', 0)} وحدة."
                elif dose_act == "SNOOZED_15M":
                    dynamic_reply_ar = f"تم تأجيل تذكير جرعة {mname} لمدة 15 دقيقة."
                else:
                    dynamic_reply_ar = f"تم تسجيل تخطي جرعة {mname}."
            else:
                dynamic_reply_ar = "لا توجد جرعات معلقة متبقية لليوم حتى الآن."
        elif intent in ("LOG_VITAL_READING", "RECORD_VITAL"):
            vital_payload: dict[str, Any] = {"source_type": "VOICE_COMMAND"}
            if slots.get("systolic") and str(slots["systolic"]).isdigit():
                vital_payload["systolic_bp"] = int(slots["systolic"])
            if slots.get("diastolic") and str(slots["diastolic"]).isdigit():
                vital_payload["diastolic_bp"] = int(slots["diastolic"])
            if slots.get("value_mg_dl") and str(slots["value_mg_dl"]).isdigit():
                vital_payload["glucose_mg_dl"] = int(slots["value_mg_dl"])
            elif slots.get("vital_value"):
                raw_vv = str(slots["vital_value"]).replace("/", " ")
                nums = [int(n) for n in raw_vv.split() if n.isdigit()]
                if len(nums) >= 2:
                    vital_payload["systolic_bp"], vital_payload["diastolic_bp"] = nums[0], nums[1]
                elif len(nums) == 1:
                    vital_payload["glucose_mg_dl"] = nums[0]
            if len(vital_payload) > 1:
                from app.api.v1.endpoints.vitals_and_sos_router import _record_vital_reading_impl

                executed_effect = await _record_vital_reading_impl(vital_payload, patient_id=pid, db=db)
                st_ar = "مستقرة" if executed_effect.get("evaluation_status") == "STABLE" else "تحتاج متابعة"
                dynamic_reply_ar = f"تم تسجيل القياس الحيوي وحساب درجة الاستقرار، الحالة الحالية {st_ar}."
        elif intent in ("DAILY_WELLNESS_CHECKIN", "LOG_WATER", "LOG_MOVEMENT", "LOG_REST"):
            today_local = now_cairo().date()
            routine = (
                await db.execute(select(DailyRoutineLog).where(DailyRoutineLog.patient_id == p_uuid, DailyRoutineLog.routine_date_local == today_local))
            ).scalar_one_or_none()
            if routine is None:
                routine = DailyRoutineLog(patient_id=p_uuid, routine_date_local=today_local)
                db.add(routine)
            t_low = eff_transcript
            did_water = intent == "LOG_WATER" or any(w in t_low for w in ("مياه", "مايه", "شرب", "كوب"))
            did_move = intent == "LOG_MOVEMENT" or any(w in t_low for w in ("مشي", "مشيت", "حركة", "رياضة"))
            did_rest = intent == "LOG_REST" or any(w in t_low for w in ("راحة", "نوم", "ارتحت", "كويس"))
            if not (did_water or did_move or did_rest):
                did_rest = True
            if did_water:
                routine.water_completed = True
            if did_move:
                routine.movement_completed = True
            if did_rest:
                routine.rest_completed = True
            await db.commit()
            executed_effect = {
                "routine_updated": intent,
                "water_completed": bool(routine.water_completed),
                "movement_completed": bool(routine.movement_completed),
                "rest_completed": bool(routine.rest_completed),
            }
            dynamic_reply_ar = "أحسنت، تم تحديث متابعة عاداتك اليومية بنجاح."
        elif intent in ("TRIGGER_EMERGENCY_SOS", "EMERGENCY_SOS"):
            from app.api.v1.endpoints.vitals_and_sos_router import trigger_emergency_sos

            executed_effect = await trigger_emergency_sos(
                {"sos_level": "LEVEL_3_CAREGIVER", "triggered_via": "VOICE_KEYWORD"},
                patient_id=pid,
                db=db,
            )
            dynamic_reply_ar = "تم تفعيل نداء الطوارئ وإشعار دائرة الرعاية بموقعك الحالي فوراً."
        elif intent == "INQUIRY_NEXT_DOSE":
            today_local = now_cairo().date()
            nxt = (
                await db.execute(
                    select(DoseLog, Medication, MedicationSchedule)
                    .join(Medication, Medication.id == DoseLog.medication_id)
                    .join(MedicationSchedule, MedicationSchedule.id == DoseLog.schedule_id)
                    .where(
                        DoseLog.patient_id == p_uuid,
                        DoseLog.scheduled_date_local == today_local,
                        DoseLog.status.in_(["PENDING_CONFIRMATION", "SNOOZED_15M"]),
                    )
                    .order_by(DoseLog.scheduled_for_utc.asc())
                    .limit(1)
                )
            ).first()
            if nxt is not None:
                _dl, med_r, sc_r = nxt
                t_hhmm = sc_r.scheduled_local_time.strftime("%H:%M") if sc_r.scheduled_local_time else "08:00"
                executed_effect = {"next_medication_id": str(med_r.id), "trade_name_ar": med_r.trade_name_ar, "scheduled_time": t_hhmm}
                dynamic_reply_ar = f"جرعتك القادمة هي {med_r.trade_name_ar} ({med_r.concentration_text}) الساعة {t_hhmm}."
            else:
                dynamic_reply_ar = "أنهيت جميع جرعاتك المجدولة لليوم، بالشفاء والعافية."
        elif intent == "INQUIRY_DRUG_STOCK":
            low_meds = (
                await db.execute(
                    select(Medication)
                    .where(Medication.patient_id == p_uuid, Medication.status == "ACTIVE", Medication.deleted_at.is_(None))
                    .order_by(Medication.remaining_stock_units.asc())
                )
            ).scalars().all()
            if low_meds:
                summary = "، ".join(f"{m.trade_name_ar}: {int(m.remaining_stock_units)} وحدة" for m in low_meds[:3])
                executed_effect = {"stock_items": [{"id": str(m.id), "name": m.trade_name_ar, "remaining": int(m.remaining_stock_units)} for m in low_meds[:5]]}
                dynamic_reply_ar = f"مخزون أدويتك الحالي: {summary}."
            else:
                dynamic_reply_ar = "لا توجد أدوية مسجلة حالياً في جدولك."

        await append_tamper_evident_audit_log(
            db,
            actor_user_id=sanitize_uuid(ctx.user.id, field_name="actor") if ctx else p_uuid,
            patient_id=p_uuid,
            event_category="VOICE_COMMAND",
            event_action=f"VOICE_INTENT_{intent}",
            payload_json={"transcript": eff_transcript[:200], "slots": slots},
        )
        await db.commit()

    reply_text = dynamic_reply_ar or str(nlu.get("tts_reply_ar") or "تم استلام طلبك الصوتي بنجاح.")
    tts_audio_b64 = nlu.get("audio_wav_base64") or nlu.get("tts_audio_base64")
    if not tts_audio_b64 and reply_text:
        try:
            import httpx

            async with httpx.AsyncClient(timeout=10.0) as client:
                t_resp = await client.post(
                    f"{settings.ai_engine_url.rstrip('/')}/ai/tts",
                    headers=_ai_headers(),
                    json={"text_ar": reply_text, "speed": 0.92},
                )
                if t_resp.status_code == 200:
                    tts_json = t_resp.json()
                    tts_audio_b64 = tts_json.get("audio_wav_base64") or tts_json.get("tts_audio_base64")
        except Exception:
            pass

    return {
        "patient_user_id": pid,
        "transcript": eff_transcript,
        "intent": intent,
        "confidence": float(nlu.get("confidence", 0.9)),
        "slots": slots,
        "executed_effect": executed_effect,
        "tts_reply_ar": reply_text,
        "tts_audio_base64": tts_audio_b64,
        "audio_wav_base64": tts_audio_b64,
    }


@router.post("/voice/tts", operation_id="synthesizeEgyptianArabicSpeech")
async def synthesize_egyptian_arabic_speech(
    payload: dict[str, Any] = Body(default_factory=dict),
    claims: dict[str, Any] | None = Depends(verify_jwt_access_token_claims),
) -> dict[str, Any]:
    _require_claims(claims)
    text_ar = str(payload.get("text_ar") or "").strip()
    if not text_ar:
        raise HTTPException(status_code=status.HTTP_422_UNPROCESSABLE_ENTITY, detail="TEXT_AR_REQUIRED")
    try:
        import httpx

        async with httpx.AsyncClient(timeout=15.0) as client:
            resp = await client.post(
                f"{settings.ai_engine_url.rstrip('/')}/ai/tts",
                headers=_ai_headers(),
                json={"text_ar": text_ar, "speed": float(payload.get("speed", 0.92))},
            )
            if resp.status_code != 200:
                raise HTTPException(status_code=status.HTTP_503_SERVICE_UNAVAILABLE, detail=f"AI_TTS_UPSTREAM_{resp.status_code}")
            return dict(resp.json())
    except HTTPException:
        raise
    except Exception as exc:
        raise HTTPException(status_code=status.HTTP_503_SERVICE_UNAVAILABLE, detail=f"AI_TTS_ENGINE_UNAVAILABLE:{exc}") from exc
