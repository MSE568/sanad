"""Causal Offline Batch Sync, Daily Routine, Pharmacy Orders, Notifications, Support Tickets & Admin Portal Router."""

from __future__ import annotations

import os
import uuid
from datetime import datetime, timezone
from typing import Any

from app.api.v1._fastapi_compat import (
    APIRouter,
    Body,
    Depends,
    HTTPException,
    Query,
    status,
)
from app.core.config import settings
from app.core.metrics import metrics_registry
from app.core.security import (
    AuthenticatedContext,
    RequireCareCirclePermission,
    RequireRole,
    SecurityViolationError,
    get_authenticated_context,
    require_admin_totp_amr,
    sanitize_uuid,
    verify_jwt_access_token_claims,
)
from app.core.timezone_utils import now_cairo
from app.database import get_async_db
from app.services.audit_chain_service import append_tamper_evident_audit_log
from app.services.runtime_ledger import ledger
from app.services.s3_storage_service import generate_presigned_get_url
from app.services.sms_and_fcm_dispatcher import dispatch_fcm_to_users_async
from app.sockets.realtime_hub import emit_sanad_event

router = APIRouter()

VALID_PHARMACY_STATUSES = (
    "PENDING",
    "PREPARING",
    "READY_FOR_DELIVERY",
    "OUT_FOR_DELIVERY",
    "DELIVERED",
    "CANCELLED",
)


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


def _require_admin_totp_ctx(ctx: AuthenticatedContext | None) -> AuthenticatedContext:
    c = _require_ctx(ctx)
    try:
        require_admin_totp_amr(c.token_claims)
    except SecurityViolationError as exc:
        raise HTTPException(status_code=status.HTTP_403_FORBIDDEN, detail=str(exc)) from exc
    return c


def _topological_sort_ops(ops: list[dict[str, Any]]) -> list[dict[str, Any]]:
    by_id = {str(op.get("action_id") or f"idx-{i}"): op for i, op in enumerate(ops)}
    ordered: list[dict[str, Any]] = []
    visiting: set[str] = set()
    visited: set[str] = set()

    def visit(aid: str) -> None:
        if aid in visited or aid in visiting:
            return
        visiting.add(aid)
        op = by_id[aid]
        dep = op.get("depends_on_action_id")
        if dep and str(dep) in by_id:
            visit(str(dep))
        visiting.discard(aid)
        visited.add(aid)
        ordered.append(op)

    for aid in list(by_id.keys()):
        visit(aid)
    return ordered


@router.post("/sync/offline-batch", operation_id="syncOfflineOperationBatch")
async def sync_offline_operation_batch(
    payload: dict[str, Any] = Body(default_factory=dict),
    patient_id: str | None = Depends(RequireCareCirclePermission("can_edit_med_schedule")),
    ctx: AuthenticatedContext | None = Depends(get_authenticated_context),
    db: Any = Depends(get_async_db),
) -> dict[str, Any]:
    from app.api.v1.endpoints.medications_ocr_voice_router import (
        create_medication_with_schedules,
        record_dose_action,
    )
    from app.api.v1.endpoints.vitals_and_sos_router import record_vital_reading

    pid = _require_patient(patient_id)
    raw_ops = list(payload.get("operations") or [])
    ordered_ops = _topological_sort_ops(raw_ops)

    committed_ids: list[str] = []
    failed_action_ids: set[str] = set()
    quarantined_dead_letters: list[dict[str, Any]] = []
    pending_dl_rows: list[Any] = []

    for op in ordered_ops:
        aid = str(op.get("action_id") or uuid.uuid4())
        dep = str(op.get("depends_on_action_id") or "")
        entity = str(op.get("entity_type") or "").upper().strip()
        verb = str(op.get("operation") or "").upper().strip()
        explicit_action = str(op.get("action_type") or "").upper().strip()
        if explicit_action:
            op_type = explicit_action
        elif entity == "MEDICATION" and verb in ("UPDATE", "PAUSE"):
            op_type = f"MEDICATION_{verb}"
        else:
            op_type = entity
        op_body = dict(op.get("payload") or {})

        if dep and dep in failed_action_ids:
            failed_action_ids.add(aid)
            dl = {
                "dead_letter_id": f"dlq-{aid}",
                "action_id": aid,
                "patient_id": pid,
                "action_type": op_type or "UNKNOWN",
                "depends_on_action_id": dep,
                "failure_reason_code": "CASCADE_PARENT_FAILED",
                "payload": op_body,
            }
            quarantined_dead_letters.append(dl)
            if _use_live_db(db):
                from app.models.orm_models import DeadLetterSyncLog

                dep_uuid = None
                try:
                    dep_uuid = uuid.UUID(dep)
                except Exception:
                    pass
                pending_dl_rows.append(
                    DeadLetterSyncLog(
                        user_id=sanitize_uuid(pid, field_name="patient_id"),
                        action_type=(op_type or "UNKNOWN")[:60],
                        depends_on_action_id=dep_uuid,
                        payload_json=op_body,
                        failure_reason_code="CASCADE_PARENT_FAILED",
                    )
                )
            else:
                ledger.dead_letters[dl["dead_letter_id"]] = dl
            continue

        try:
            if op_type in ("MEDICATION", "MEDICATION_CREATE"):
                await create_medication_with_schedules(op_body, patient_id=pid, ctx=ctx, db=db)
            elif op_type in ("MEDICATION_UPDATE", "MEDICATION_PAUSE"):
                from app.api.v1.endpoints.medications_ocr_voice_router import update_medication_and_schedules

                target_med_id = str(op_body.get("medication_id") or op_body.get("id") or "")
                if not target_med_id:
                    raise HTTPException(status_code=422, detail="MEDICATION_ID_REQUIRED")
                await update_medication_and_schedules(target_med_id, op_body, patient_id=pid, ctx=ctx, db=db)
            elif op_type in ("DOSE_LOG", "DOSE_CONFIRM", "CONFIRM_TAKEN"):
                from app.api.v1.endpoints.medications_ocr_voice_router import _record_dose_action_impl

                if "action" not in op_body:
                    op_body["action"] = "TAKEN"
                if "dose_log_id" not in op_body:
                    raise HTTPException(status_code=422, detail="DOSE_LOG_ID_REQUIRED")
                await _record_dose_action_impl(
                    op_body,
                    x_idempotency_key=str(op.get("idempotency_key") or aid),
                    patient_id=pid,
                    ctx=ctx,
                    db=db,
                )
            elif op_type in ("VITAL", "VITAL_RECORD", "VITAL_READING"):
                from app.api.v1.endpoints.vitals_and_sos_router import _record_vital_reading_impl

                await _record_vital_reading_impl(
                    op_body,
                    x_idempotency_key=str(op.get("idempotency_key") or aid),
                    patient_id=pid,
                    db=db,
                )
            elif op_type in ("ROUTINE", "ROUTINE_LOG"):
                await log_routine_activity_completion(op_body, patient_id=pid, db=db)
            else:
                raise HTTPException(status_code=422, detail=f"UNSUPPORTED_SYNC_OP:{op_type}")

            committed_ids.append(aid)
        except Exception as exc:
            if _use_live_db(db):
                await db.rollback()
            failed_action_ids.add(aid)
            reason = str(getattr(exc, "detail", exc))[:60]
            dl_id = str(uuid.uuid4())
            dl = {
                "dead_letter_id": dl_id,
                "action_id": aid,
                "patient_id": pid,
                "action_type": op_type or "UNKNOWN",
                "failure_reason_code": reason,
                "payload": op_body,
            }
            quarantined_dead_letters.append(dl)
            if _use_live_db(db):
                from app.models.orm_models import DeadLetterSyncLog

                pending_dl_rows.append(
                    DeadLetterSyncLog(
                        id=uuid.UUID(dl_id),
                        user_id=sanitize_uuid(pid, field_name="patient_id"),
                        action_type=(op_type or "UNKNOWN")[:60],
                        payload_json=op_body,
                        failure_reason_code=reason,
                    )
                )
            else:
                ledger.dead_letters[dl_id] = dl

    if _use_live_db(db) and pending_dl_rows:
        db.add_all(pending_dl_rows)
        await db.commit()
    if quarantined_dead_letters:
        metrics_registry.inc_dead_letter_quarantined(len(quarantined_dead_letters))

    return {
        "patient_id": pid,
        "applied_count": len(committed_ids),
        "quarantined_count": len(quarantined_dead_letters),
        "committed_action_ids": committed_ids,
        "quarantined_dead_letters": quarantined_dead_letters,
    }


@router.get("/sync/dead-letter")
async def list_dead_letter_actions(
    patient_id: str | None = Depends(RequireCareCirclePermission("can_edit_med_schedule")),
    db: Any = Depends(get_async_db),
) -> list[dict[str, Any]]:
    _use_live_db(db)
    pid = _require_patient(patient_id)
    from sqlalchemy import select
    from app.models.orm_models import DeadLetterSyncLog

    p_uuid = sanitize_uuid(pid, field_name="patient_id")
    rows = (
        await db.execute(
            select(DeadLetterSyncLog).where(DeadLetterSyncLog.user_id == p_uuid, DeadLetterSyncLog.is_resolved_by_user.is_(False))
        )
    ).scalars().all()
    return [
        {
            "dead_letter_id": str(r.id),
            "action_type": r.action_type,
            "failure_reason_code": r.failure_reason_code,
            "payload": r.payload_json,
            "created_at": r.created_at.isoformat(),
        }
        for r in rows
    ]


@router.post("/sync/dead-letter/{dead_letter_id}/resolve", operation_id="resolveQuarantinedDeadLetterAction")
async def resolve_quarantined_dead_letter_action(
    dead_letter_id: str,
    payload: dict[str, Any] = Body(default_factory=dict),
    patient_id: str | None = Depends(RequireCareCirclePermission("can_edit_med_schedule")),
    db: Any = Depends(get_async_db),
) -> dict[str, Any]:
    pid = _require_patient(patient_id)
    if not _use_live_db(db):
        dl = ledger.dead_letters.get(dead_letter_id)
        if not dl or dl.get("patient_id") != pid:
            raise HTTPException(status_code=status.HTTP_404_NOT_FOUND, detail="DEAD_LETTER_NOT_FOUND")
        dl["resolved"] = True
        return dl

    from sqlalchemy import select
    from app.models.orm_models import DeadLetterSyncLog

    dl_uuid = sanitize_uuid(dead_letter_id, field_name="dead_letter_id")
    p_uuid = sanitize_uuid(pid, field_name="patient_id")
    dl = (await db.execute(select(DeadLetterSyncLog).where(DeadLetterSyncLog.id == dl_uuid, DeadLetterSyncLog.user_id == p_uuid))).scalar_one_or_none()
    if dl is None:
        raise HTTPException(status_code=status.HTTP_404_NOT_FOUND, detail="DEAD_LETTER_NOT_FOUND")
    dl.is_resolved_by_user = True
    await db.commit()
    return {"dead_letter_id": str(dl.id), "resolved": True}


@router.get("/routine/today", operation_id="getTodayRoutineChecklist")
async def get_today_routine_checklist(
    patient_id: str | None = Depends(RequireCareCirclePermission("can_view_daily_vitals")),
    db: Any = Depends(get_async_db),
) -> dict[str, Any]:
    pid = _require_patient(patient_id)
    today_date = now_cairo().date()
    if not _use_live_db(db):
        state = ledger.routine_by_patient_date.setdefault(
            (pid, today_date.isoformat()),
            {"water_completed": False, "movement_completed": False, "rest_completed": False},
        )
        return {"patient_id": pid, "routine_date_local": today_date.isoformat(), **state}

    from sqlalchemy import select
    from app.models.orm_models import DailyRoutineLog

    p_uuid = sanitize_uuid(pid, field_name="patient_id")
    row = (
        await db.execute(
            select(DailyRoutineLog).where(DailyRoutineLog.patient_id == p_uuid, DailyRoutineLog.routine_date_local == today_date)
        )
    ).scalar_one_or_none()
    if row is None:
        row = DailyRoutineLog(patient_id=p_uuid, routine_date_local=today_date)
        db.add(row)
        await db.commit()
    return {
        "id": str(row.id),
        "patient_id": pid,
        "routine_date_local": today_date.isoformat(),
        "water_completed": bool(row.water_completed),
        "movement_completed": bool(row.movement_completed),
        "rest_completed": bool(row.rest_completed),
    }


@router.post("/routine/logs", operation_id="logRoutineActivityCompletion")
async def log_routine_activity_completion(
    payload: dict[str, Any] = Body(default_factory=dict),
    patient_id: str | None = Depends(RequireCareCirclePermission("can_edit_med_schedule")),
    db: Any = Depends(get_async_db),
) -> dict[str, Any]:
    pid = _require_patient(patient_id)
    today_date = now_cairo().date()
    if not _use_live_db(db):
        state = ledger.routine_by_patient_date.setdefault(
            (pid, today_date.isoformat()),
            {"water_completed": False, "movement_completed": False, "rest_completed": False},
        )
        for k in ("water_completed", "movement_completed", "rest_completed"):
            if k in payload:
                state[k] = bool(payload[k])
        return {"patient_id": pid, "routine_date_local": today_date.isoformat(), **state}

    from sqlalchemy import select
    from app.models.orm_models import DailyRoutineLog

    p_uuid = sanitize_uuid(pid, field_name="patient_id")
    row = (
        await db.execute(
            select(DailyRoutineLog).where(DailyRoutineLog.patient_id == p_uuid, DailyRoutineLog.routine_date_local == today_date)
        )
    ).scalar_one_or_none()
    if row is None:
        row = DailyRoutineLog(patient_id=p_uuid, routine_date_local=today_date)
        db.add(row)
    for k in ("water_completed", "movement_completed", "rest_completed"):
        if k in payload:
            setattr(row, k, bool(payload[k]))
    await db.commit()
    return {
        "id": str(row.id),
        "patient_id": pid,
        "routine_date_local": today_date.isoformat(),
        "water_completed": bool(row.water_completed),
        "movement_completed": bool(row.movement_completed),
        "rest_completed": bool(row.rest_completed),
    }


@router.get("/pharmacy/directory")
async def list_approved_pharmacies(
    claims: dict[str, Any] | None = Depends(verify_jwt_access_token_claims),
    db: Any = Depends(get_async_db),
) -> list[dict[str, Any]]:
    _use_live_db(db)
    if not claims:
        raise HTTPException(status_code=status.HTTP_401_UNAUTHORIZED, detail="MISSING_BEARER_TOKEN")
    from sqlalchemy import select
    from app.models.orm_models import PharmacyProfile, User

    rows = (
        await db.execute(
            select(PharmacyProfile, User.phone_country_code, User.phone_number)
            .join(User, User.id == PharmacyProfile.user_id)
            .where(PharmacyProfile.verification_status == "APPROVED", User.deleted_at.is_(None))
        )
    ).all()
    return [
        {
            "pharmacy_id": str(ph.user_id),
            "pharmacy_name": ph.pharmacy_name,
            "district_address_ar": ph.district_address_ar,
            "supports_home_delivery": bool(ph.supports_home_delivery),
            "phone_e164": f"{cc}{pn}",
        }
        for ph, cc, pn in rows
    ]


@router.post("/pharmacy/orders", status_code=status.HTTP_201_CREATED, operation_id="createPharmacyRefillOrder")
async def create_pharmacy_refill_order(
    payload: dict[str, Any] = Body(default_factory=dict),
    patient_id: str | None = Depends(RequireCareCirclePermission("can_edit_med_schedule")),
    db: Any = Depends(get_async_db),
) -> dict[str, Any]:
    pid = _require_patient(patient_id)
    med_id = str(payload.get("medication_id") or "")
    if not med_id:
        raise HTTPException(status_code=status.HTTP_422_UNPROCESSABLE_ENTITY, detail="MEDICATION_ID_REQUIRED")

    if not _use_live_db(db):
        ord_id = f"ord-{uuid.uuid4().hex[:8]}"
        order = {
            "id": ord_id,
            "patient_id": pid,
            "medication_id": med_id,
            "medication_name_ar": str((ledger.medications.get(med_id) or {}).get("custom_name_ar") or payload.get("medication_name_ar") or ""),
            "requested_quantity_boxes": int(payload.get("requested_quantity_boxes", 1)),
            "status": "PENDING",
        }
        ledger.pharmacy_orders[ord_id] = order
        return order

    from sqlalchemy import select
    from app.models.orm_models import Medication, Notification, PharmacyProfile, RefillRequest

    p_uuid = sanitize_uuid(pid, field_name="patient_id")
    m_uuid = sanitize_uuid(med_id, field_name="medication_id")
    med = (await db.execute(select(Medication).where(Medication.id == m_uuid, Medication.patient_id == p_uuid))).scalar_one_or_none()
    if med is None:
        raise HTTPException(status_code=status.HTTP_404_NOT_FOUND, detail="MEDICATION_NOT_FOUND")

    pharmacy_id = payload.get("pharmacy_id")
    if pharmacy_id:
        ph_uuid = sanitize_uuid(pharmacy_id, field_name="pharmacy_id")
        ph = (await db.execute(select(PharmacyProfile).where(PharmacyProfile.user_id == ph_uuid, PharmacyProfile.verification_status == "APPROVED"))).scalar_one_or_none()
    else:
        ph = (await db.execute(select(PharmacyProfile).where(PharmacyProfile.verification_status == "APPROVED").limit(1))).scalar_one_or_none()
    if ph is None:
        raise HTTPException(status_code=status.HTTP_404_NOT_FOUND, detail="NO_APPROVED_PHARMACY_AVAILABLE")

    boxes = max(1, min(12, int(payload.get("requested_quantity_boxes", 1))))
    order = RefillRequest(
        id=uuid.uuid4(),
        patient_id=p_uuid,
        medication_id=m_uuid,
        pharmacy_id=ph.user_id,
        requested_quantity_boxes=boxes,
        status="PENDING",
        pharmacy_note_ar=payload.get("pharmacy_note_ar"),
    )
    db.add(order)
    db.add(
        Notification(
            recipient_user_id=ph.user_id,
            category="MEDICATION",
            title_ar="طلب إعادة صرف دواء جديد",
            body_ar=f"طلب صرف ({boxes}) عبوة من {med.trade_name_ar}.",
            deep_link_route="/pharmacy/orders",
        )
    )
    await append_tamper_evident_audit_log(
        db, actor_user_id=p_uuid, patient_id=p_uuid, event_category="PHARMACY_ORDER", event_action="REFILL_ORDER_CREATED", payload_json={"order_id": str(order.id), "medication": med.trade_name_ar}
    )
    await db.commit()
    await dispatch_fcm_to_users_async(
        db=db,
        recipient_user_ids=[str(ph.user_id)],
        title_ar="طلب صرف دواء جديد",
        body_ar=f"({boxes}) عبوة من {med.trade_name_ar}",
        data={"route": "/pharmacy/orders", "order_id": str(order.id)},
    )
    return {
        "id": str(order.id),
        "patient_id": pid,
        "medication_id": str(med.id),
        "medication_name_ar": med.trade_name_ar,
        "pharmacy_id": str(ph.user_id),
        "pharmacy_name": ph.pharmacy_name,
        "requested_quantity_boxes": boxes,
        "status": "PENDING",
    }


@router.get("/pharmacy/orders", operation_id="listPharmacyRefillOrders")
async def list_pharmacy_refill_orders(
    patient_id: str | None = Depends(RequireCareCirclePermission("can_view_daily_vitals", allow_pharmacy=True, allow_admin=True)),
    ctx: AuthenticatedContext | None = Depends(get_authenticated_context),
    db: Any = Depends(get_async_db),
) -> list[dict[str, Any]]:
    pid = _require_patient(patient_id)
    if not _use_live_db(db):
        if ctx is not None and getattr(ctx.user, "role", None) in ("PHARMACY", "ADMIN"):
            return list(ledger.pharmacy_orders.values())
        return [o for o in ledger.pharmacy_orders.values() if o.get("patient_id") == pid]

    from sqlalchemy import select
    from app.models.orm_models import Medication, PatientProfile, PharmacyProfile, RefillRequest, User

    stmt = (
        select(RefillRequest, Medication.trade_name_ar, User.full_name, PatientProfile.home_address_ar, PharmacyProfile.pharmacy_name)
        .join(Medication, Medication.id == RefillRequest.medication_id)
        .join(User, User.id == RefillRequest.patient_id)
        .outerjoin(PatientProfile, PatientProfile.user_id == RefillRequest.patient_id)
        .outerjoin(PharmacyProfile, PharmacyProfile.user_id == RefillRequest.pharmacy_id)
        .order_by(RefillRequest.created_at.desc())
    )
    role = str(getattr(ctx.user, "role", "PATIENT")) if ctx else "PATIENT"
    if role == "PHARMACY":
        stmt = stmt.where(RefillRequest.pharmacy_id == ctx.user.id)
    elif role != "ADMIN":
        stmt = stmt.where(RefillRequest.patient_id == sanitize_uuid(pid, field_name="patient_id"))

    rows = (await db.execute(stmt)).all()
    return [
        {
            "id": str(r.id),
            "patient_id": str(r.patient_id),
            "patient_name_ar": p_name,
            "delivery_address_ar": p_addr or "",
            "medication_id": str(r.medication_id),
            "medication_name_ar": med_name,
            "pharmacy_id": str(r.pharmacy_id),
            "pharmacy_name": ph_name or "",
            "requested_quantity_boxes": int(r.requested_quantity_boxes),
            "status": r.status,
            "pharmacy_note_ar": r.pharmacy_note_ar,
            "created_at": r.created_at.isoformat(),
        }
        for r, med_name, p_name, p_addr, ph_name in rows
    ]


@router.patch("/pharmacy/orders/{order_id}", operation_id="updatePharmacyOrderStatus")
async def update_pharmacy_order_status(
    order_id: str,
    payload: dict[str, Any] = Body(default_factory=dict),
    ctx: AuthenticatedContext | None = Depends(RequireRole(("PHARMACY", "ADMIN"))),
    db: Any = Depends(get_async_db),
) -> dict[str, Any]:
    c = _require_ctx(ctx)
    new_status = str(payload.get("status") or "PREPARING").upper()
    if new_status not in VALID_PHARMACY_STATUSES:
        raise HTTPException(status_code=status.HTTP_422_UNPROCESSABLE_ENTITY, detail="INVALID_PHARMACY_STATUS")

    if not _use_live_db(db):
        order = ledger.pharmacy_orders.get(order_id)
        if not order:
            raise HTTPException(status_code=status.HTTP_404_NOT_FOUND, detail="PHARMACY_ORDER_NOT_FOUND")
        order["status"] = new_status
        return order

    from sqlalchemy import select
    from app.models.orm_models import Medication, Notification, RefillRequest

    o_uuid = sanitize_uuid(order_id, field_name="order_id")
    order = (await db.execute(select(RefillRequest).where(RefillRequest.id == o_uuid))).scalar_one_or_none()
    if order is None:
        raise HTTPException(status_code=status.HTTP_404_NOT_FOUND, detail="PHARMACY_ORDER_NOT_FOUND")

    if str(c.user.role) == "PHARMACY":
        if getattr(c.user.pharmacy_profile, "verification_status", None) != "APPROVED" or str(order.pharmacy_id) != str(c.user.id):
            raise HTTPException(status_code=status.HTTP_403_FORBIDDEN, detail="NOT_ASSIGNED_APPROVED_PHARMACY")

    old_status = str(order.status)
    order.status = new_status
    if "pharmacy_note_ar" in payload:
        order.pharmacy_note_ar = str(payload["pharmacy_note_ar"])

    med = (await db.execute(select(Medication).where(Medication.id == order.medication_id))).scalar_one_or_none()
    if new_status == "DELIVERED" and old_status != "DELIVERED" and med is not None:
        added_units = max(1, int(order.requested_quantity_boxes)) * int(payload.get("units_per_box", 30))
        med.remaining_stock_units = int(med.remaining_stock_units or 0) + added_units
        med.needs_stock_reconciliation = False

    db.add(
        Notification(
            recipient_user_id=order.patient_id,
            category="MEDICATION",
            title_ar="تحديث حالة طلب الصيدلية",
            body_ar=f"أصبحت حالة طلب ({med.trade_name_ar if med else 'الدواء'}): {new_status}",
            deep_link_route="/medications",
        )
    )
    await append_tamper_evident_audit_log(
        db,
        actor_user_id=c.user.id,
        patient_id=order.patient_id,
        event_category="PHARMACY_ORDER",
        event_action=f"ORDER_STATUS_{new_status}",
        payload_json={"order_id": order_id, "old_status": old_status, "new_status": new_status},
    )
    await db.commit()
    await dispatch_fcm_to_users_async(
        db=db,
        recipient_user_ids=[str(order.patient_id)],
        title_ar="تحديث طلب الصيدلية",
        body_ar=f"حالة طلبك الآن: {new_status}",
        data={"route": "/medications", "order_id": order_id},
    )
    return {"id": str(order.id), "status": order.status, "medication_stock_updated": new_status == "DELIVERED"}


@router.get("/notifications", operation_id="listUserNotifications")
async def list_user_notifications(
    claims: dict[str, Any] | None = Depends(verify_jwt_access_token_claims),
    db: Any = Depends(get_async_db),
) -> list[dict[str, Any]]:
    if not claims or "sub" not in claims:
        raise HTTPException(status_code=status.HTTP_401_UNAUTHORIZED, detail="MISSING_BEARER_TOKEN")
    uid = str(claims["sub"])
    if not _use_live_db(db):
        return [n for n in ledger.notifications.values() if n.get("user_id") == uid]

    from sqlalchemy import select
    from app.models.orm_models import Notification

    u_uuid = sanitize_uuid(uid, field_name="sub")
    rows = (
        await db.execute(
            select(Notification).where(Notification.recipient_user_id == u_uuid).order_by(Notification.created_at.desc()).limit(50)
        )
    ).scalars().all()
    return [
        {
            "id": str(n.id),
            "category": n.category,
            "title_ar": n.title_ar,
            "body_ar": n.body_ar,
            "deep_link_route": n.deep_link_route,
            "is_read": bool(n.is_read),
            "created_at": n.created_at.isoformat(),
        }
        for n in rows
    ]


@router.patch("/notifications/{notification_id}/read", operation_id="markNotificationRead")
async def mark_notification_read(
    notification_id: str,
    claims: dict[str, Any] | None = Depends(verify_jwt_access_token_claims),
    db: Any = Depends(get_async_db),
) -> dict[str, Any]:
    if not claims or "sub" not in claims:
        raise HTTPException(status_code=status.HTTP_401_UNAUTHORIZED, detail="MISSING_BEARER_TOKEN")
    uid = str(claims["sub"])
    if not _use_live_db(db):
        notif = ledger.notifications.get(notification_id)
        if not notif or notif.get("user_id") != uid:
            raise HTTPException(status_code=status.HTTP_404_NOT_FOUND, detail="NOTIFICATION_NOT_FOUND")
        notif["is_read"] = True
        return notif

    from sqlalchemy import select
    from app.models.orm_models import Notification

    n_uuid = sanitize_uuid(notification_id, field_name="notification_id")
    u_uuid = sanitize_uuid(uid, field_name="sub")
    notif = (
        await db.execute(select(Notification).where(Notification.id == n_uuid, Notification.recipient_user_id == u_uuid))
    ).scalar_one_or_none()
    if notif is None:
        raise HTTPException(status_code=status.HTTP_404_NOT_FOUND, detail="NOTIFICATION_NOT_FOUND")
    notif.is_read = True
    await db.commit()
    return {"id": str(notif.id), "is_read": True}


@router.get("/admin/doctors/pending", operation_id="listPendingDoctorVerifications")
async def list_pending_doctor_verifications(
    ctx: AuthenticatedContext | None = Depends(RequireRole(("ADMIN",), require_totp_2fa=True)),
    db: Any = Depends(get_async_db),
) -> list[dict[str, Any]]:
    _require_admin_totp_ctx(ctx)
    if not _use_live_db(db):
        return list(ledger.pending_doctors.values())

    from sqlalchemy import select
    from app.models.orm_models import DoctorProfile, User

    rows = (
        await db.execute(
            select(DoctorProfile, User)
            .join(User, User.id == DoctorProfile.user_id)
            .where(DoctorProfile.verification_status == "PENDING_AUDIT", User.deleted_at.is_(None))
            .order_by(DoctorProfile.updated_at.asc())
        )
    ).all()
    return [
        {
            "doctor_id": str(d.user_id),
            "full_name_ar": u.full_name,
            "email": u.email,
            "phone_e164": f"{u.phone_country_code}{u.phone_number}",
            "specialty_title": d.specialty_title,
            "university_graduation": d.university_graduation,
            "syndicate_license_number": d.syndicate_license_number,
            "verification_status": str(d.verification_status),
            "certificate_file_s3_key": d.certificate_file_s3_key,
            "certificate_preview_url": (
                generate_presigned_get_url(bucket=settings.minio_bucket_certificates, object_key=d.certificate_file_s3_key)
                if d.certificate_file_s3_key
                else None
            ),
        }
        for d, u in rows
    ]


@router.post("/admin/doctors/{doctor_id}/verify", operation_id="decideDoctorVerification")
async def decide_doctor_verification(
    doctor_id: str,
    payload: dict[str, Any] = Body(default_factory=dict),
    ctx: AuthenticatedContext | None = Depends(RequireRole(("ADMIN",), require_totp_2fa=True)),
    db: Any = Depends(get_async_db),
) -> dict[str, Any]:
    c = _require_admin_totp_ctx(ctx)
    decision = str(payload.get("decision") or "APPROVED").upper()
    if decision not in ("APPROVED", "REJECTED"):
        raise HTTPException(status_code=status.HTTP_422_UNPROCESSABLE_ENTITY, detail="INVALID_VERIFICATION_DECISION")

    if not _use_live_db(db):
        doc = ledger.pending_doctors.get(doctor_id)
        if not doc:
            raise HTTPException(status_code=status.HTTP_404_NOT_FOUND, detail="PENDING_DOCTOR_NOT_FOUND")
        doc["verification_status"] = decision
        if doctor_id in ledger.users:
            ledger.users[doctor_id]["verification_status"] = decision
        return {"doctor_id": doctor_id, "audit_status": decision, "verified_by": str(c.user.id)}

    from sqlalchemy import select
    from app.models.orm_models import AdminVerification, DoctorProfile, Notification

    d_uuid = sanitize_uuid(doctor_id, field_name="doctor_id")
    doc = (await db.execute(select(DoctorProfile).where(DoctorProfile.user_id == d_uuid))).scalar_one_or_none()
    if doc is None:
        raise HTTPException(status_code=status.HTTP_404_NOT_FOUND, detail="DOCTOR_NOT_FOUND")

    doc.verification_status = decision
    doc.verified_by_admin_id = c.user.id
    doc.verified_at = datetime.now(timezone.utc)
    if payload.get("syndicate_license_number"):
        doc.syndicate_license_number = str(payload["syndicate_license_number"]).strip()[:60]
    if decision == "REJECTED":
        doc.rejection_reason = str(payload.get("review_notes_ar") or payload.get("rejection_reason") or "المستندات غير مكتملة")
    db.add(
        AdminVerification(
            target_user_id=d_uuid,
            target_role="DOCTOR",
            reviewer_admin_id=c.user.id,
            decision=decision,
            syndicate_license_verified=doc.syndicate_license_number,
            review_notes_ar=payload.get("review_notes_ar"),
        )
    )
    db.add(
        Notification(
            recipient_user_id=d_uuid,
            category="SYSTEM",
            title_ar="قرار مراجعة المؤهل الطبي",
            body_ar="تم اعتماد حسابك الطبي بنجاح." if decision == "APPROVED" else f"تم رفض طلب التوثيق: {doc.rejection_reason}",
            deep_link_route="/doctor/home",
        )
    )
    await append_tamper_evident_audit_log(
        db,
        actor_user_id=c.user.id,
        patient_id=None,
        event_category="ADMIN_AUDIT",
        event_action=f"DOCTOR_VERIFICATION_{decision}",
        payload_json={"doctor_id": doctor_id, "decision": decision},
    )
    await db.commit()
    await dispatch_fcm_to_users_async(
        db=db,
        recipient_user_ids=[doctor_id],
        title_ar="قرار توثيق الحساب الطبي",
        body_ar="تم تفعيل حسابك بنجاح" if decision == "APPROVED" else "مطلوب مراجعة بيانات التوثيق",
    )
    return {"doctor_id": doctor_id, "audit_status": decision, "verified_by": str(c.user.id)}


@router.get("/admin/pharmacies/pending", operation_id="listPendingPharmacyVerifications")
async def list_pending_pharmacy_verifications(
    ctx: AuthenticatedContext | None = Depends(RequireRole(("ADMIN",), require_totp_2fa=True)),
    db: Any = Depends(get_async_db),
) -> list[dict[str, Any]]:
    _use_live_db(db)
    _require_admin_totp_ctx(ctx)
    from sqlalchemy import select
    from app.models.orm_models import PharmacyProfile, User

    rows = (
        await db.execute(
            select(PharmacyProfile, User)
            .join(User, User.id == PharmacyProfile.user_id)
            .where(PharmacyProfile.verification_status == "PENDING_AUDIT", User.deleted_at.is_(None))
            .order_by(PharmacyProfile.updated_at.asc())
        )
    ).all()
    return [
        {
            "pharmacy_id": str(ph.user_id),
            "full_name_ar": ph.pharmacy_name,
            "email": u.email,
            "phone_e164": f"{u.phone_country_code}{u.phone_number}",
            "district_address_ar": ph.district_address_ar,
            "eda_license_number": ph.eda_license_number,
            "verification_status": str(ph.verification_status),
            "supports_home_delivery": bool(ph.supports_home_delivery),
        }
        for ph, u in rows
    ]


@router.post("/admin/pharmacies/{pharmacy_id}/verify", operation_id="decidePharmacyVerification")
async def decide_pharmacy_verification(
    pharmacy_id: str,
    payload: dict[str, Any] = Body(default_factory=dict),
    ctx: AuthenticatedContext | None = Depends(RequireRole(("ADMIN",), require_totp_2fa=True)),
    db: Any = Depends(get_async_db),
) -> dict[str, Any]:
    _use_live_db(db)
    c = _require_admin_totp_ctx(ctx)
    decision = str(payload.get("decision") or "APPROVED").upper()
    if decision not in ("APPROVED", "REJECTED"):
        raise HTTPException(status_code=status.HTTP_422_UNPROCESSABLE_ENTITY, detail="INVALID_VERIFICATION_DECISION")

    from sqlalchemy import select
    from app.models.orm_models import AdminVerification, Notification, PharmacyProfile

    p_uuid = sanitize_uuid(pharmacy_id, field_name="pharmacy_id")
    ph = (await db.execute(select(PharmacyProfile).where(PharmacyProfile.user_id == p_uuid))).scalar_one_or_none()
    if ph is None:
        raise HTTPException(status_code=status.HTTP_404_NOT_FOUND, detail="PHARMACY_NOT_FOUND")

    ph.verification_status = decision
    if payload.get("eda_license_number"):
        ph.eda_license_number = str(payload["eda_license_number"]).strip()[:60]
    db.add(
        AdminVerification(
            target_user_id=p_uuid,
            target_role="PHARMACY",
            reviewer_admin_id=c.user.id,
            decision=decision,
            syndicate_license_verified=ph.eda_license_number,
            review_notes_ar=payload.get("review_notes_ar"),
        )
    )
    db.add(
        Notification(
            recipient_user_id=p_uuid,
            category="SYSTEM",
            title_ar="قرار مراجعة ترخيص الصيدلية",
            body_ar="تم اعتماد الصيدلية بنجاح." if decision == "APPROVED" else "تم رفض طلب اعتماد الصيدلية.",
            deep_link_route="/pharmacy/orders",
        )
    )
    await append_tamper_evident_audit_log(
        db,
        actor_user_id=c.user.id,
        patient_id=None,
        event_category="ADMIN_AUDIT",
        event_action=f"PHARMACY_VERIFICATION_{decision}",
        payload_json={"pharmacy_id": pharmacy_id, "decision": decision},
    )
    await db.commit()
    return {"pharmacy_id": pharmacy_id, "audit_status": decision, "verified_by": str(c.user.id)}


@router.get("/admin/sos-incidents")
async def list_admin_sos_incidents(
    ctx: AuthenticatedContext | None = Depends(RequireRole(("ADMIN",), require_totp_2fa=True)),
    db: Any = Depends(get_async_db),
) -> list[dict[str, Any]]:
    _use_live_db(db)
    _require_admin_totp_ctx(ctx)
    from sqlalchemy import select
    from app.models.orm_models import SosIncident, User

    rows = (
        await db.execute(
            select(SosIncident, User.full_name)
            .join(User, User.id == SosIncident.patient_id)
            .order_by(SosIncident.created_at.desc())
            .limit(50)
        )
    ).all()
    return [
        {
            "incident_id": str(inc.id),
            "patient_id": str(inc.patient_id),
            "patient_name_ar": pname,
            "sos_level": str(inc.sos_level),
            "status": inc.status,
            "latitude": float(inc.latitude) if inc.latitude is not None else None,
            "longitude": float(inc.longitude) if inc.longitude is not None else None,
            "confirmed_address_ar": inc.confirmed_address_ar,
            "created_at": inc.created_at.isoformat(),
        }
        for inc, pname in rows
    ]


@router.post("/support/tickets", status_code=status.HTTP_201_CREATED)
async def create_support_ticket(
    payload: dict[str, Any] = Body(default_factory=dict),
    ctx: AuthenticatedContext | None = Depends(get_authenticated_context),
    db: Any = Depends(get_async_db),
) -> dict[str, Any]:
    c = _require_ctx(ctx)
    t_type = str(payload.get("ticket_type") or "INQUIRY").upper()
    if t_type not in ("LIVE_SUPPORT", "ISSUE_REPORT", "INQUIRY"):
        t_type = "INQUIRY"
    subj = str(payload.get("subject_ar") or "").strip()
    desc = str(payload.get("description_ar") or "").strip()
    if not subj or not desc:
        raise HTTPException(status_code=status.HTTP_422_UNPROCESSABLE_ENTITY, detail="SUBJECT_AND_DESCRIPTION_REQUIRED")

    if not _use_live_db(db):
        tid = str(uuid.uuid4())
        t = {"id": tid, "user_id": str(c.user.id), "ticket_type": t_type, "subject_ar": subj, "description_ar": desc, "status": "OPEN"}
        ledger.support_tickets[tid] = t
        return t

    from app.models.orm_models import SupportTicket

    ticket = SupportTicket(id=uuid.uuid4(), user_id=c.user.id, ticket_type=t_type, subject_ar=subj[:200], description_ar=desc, status="OPEN")
    db.add(ticket)
    await db.commit()
    return {"id": str(ticket.id), "ticket_type": t_type, "subject_ar": subj, "description_ar": desc, "status": "OPEN"}


@router.get("/support/tickets")
async def list_support_tickets(
    ctx: AuthenticatedContext | None = Depends(get_authenticated_context),
    db: Any = Depends(get_async_db),
) -> list[dict[str, Any]]:
    _use_live_db(db)
    c = _require_ctx(ctx)
    from sqlalchemy import select
    from app.models.orm_models import SupportTicket, User

    stmt = select(SupportTicket, User.full_name).join(User, User.id == SupportTicket.user_id).order_by(SupportTicket.created_at.desc())
    if str(c.user.role) != "ADMIN":
        stmt = stmt.where(SupportTicket.user_id == c.user.id)
    rows = (await db.execute(stmt)).all()
    return [
        {
            "id": str(t.id),
            "user_id": str(t.user_id),
            "user_name_ar": uname,
            "ticket_type": t.ticket_type,
            "subject_ar": t.subject_ar,
            "description_ar": t.description_ar,
            "status": t.status,
            "created_at": t.created_at.isoformat(),
        }
        for t, uname in rows
    ]


@router.patch("/admin/support-tickets/{ticket_id}")
async def update_support_ticket_status(
    ticket_id: str,
    payload: dict[str, Any] = Body(default_factory=dict),
    ctx: AuthenticatedContext | None = Depends(RequireRole(("ADMIN",), require_totp_2fa=True)),
    db: Any = Depends(get_async_db),
) -> dict[str, Any]:
    _use_live_db(db)
    _require_ctx(ctx)
    new_status = str(payload.get("status") or "IN_PROGRESS").upper()
    if new_status not in ("OPEN", "IN_PROGRESS", "RESOLVED"):
        raise HTTPException(status_code=status.HTTP_422_UNPROCESSABLE_ENTITY, detail="INVALID_TICKET_STATUS")
    from sqlalchemy import select
    from app.models.orm_models import SupportTicket

    t = (await db.execute(select(SupportTicket).where(SupportTicket.id == sanitize_uuid(ticket_id, field_name="ticket_id")))).scalar_one_or_none()
    if t is None:
        raise HTTPException(status_code=status.HTTP_404_NOT_FOUND, detail="TICKET_NOT_FOUND")
    t.status = new_status
    await db.commit()
    return {"id": str(t.id), "status": t.status}
