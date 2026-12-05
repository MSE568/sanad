"""Authentication, Firebase Exchange, TOTP 2FA, ECDSA Biometrics, User Profiles & Law 151/2020 PII Erasure Router."""

from __future__ import annotations

import base64
import hashlib
import hmac
import json
import os
import secrets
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
    Request,
    status,
)
from app.core.config import settings
from app.core.rate_limiter import RateLimitExceededError, constant_time_pad, rate_limiter
from app.core.security import (
    AuthenticatedContext,
    biometric_nonce_store,
    decrypt_phi_aes256_gcm,
    encrypt_phi_aes256_gcm,
    get_authenticated_context,
    get_doctor_doc_upload_context,
    get_totp_stage_context,
    hash_password,
    issue_dev_or_rs256_jwt,
    revoke_jwt_jti_async,
    sanitize_uuid,
    verify_ecdsa_p256_signature,
    verify_jwt_access_token_claims,
    verify_jwt_totp_stage_claims,
    verify_password,
    verify_totp_6digit,
    verify_totp_6digit_async,
)
from app.database import get_async_db
from app.services.audit_chain_service import append_tamper_evident_audit_log
from app.services.firebase_service import verify_firebase_id_token_async
from app.services.runtime_ledger import (
    _hash_opaque_secret,
    hash_otp_code,
    ledger,
    verify_otp_code_hash,
)
from app.services.s3_storage_service import (
    delete_object_from_s3,
    generate_presigned_get_url,
    upload_bytes_to_s3,
)
from app.services.sms_and_fcm_dispatcher import dispatch_emergency_sms_async, dispatch_fcm_to_users_async
from app.sockets.realtime_hub import redis_client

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


def _normalize_egypt_phone(raw_phone: str) -> tuple[str, str, str]:
    digits = "".join(ch for ch in str(raw_phone or "").strip() if ch.isdigit())
    if digits.startswith("20") and len(digits) == 12:
        local = digits[2:]
    elif digits.startswith("0") and len(digits) == 11:
        local = digits[1:]
    elif len(digits) == 10 and digits.startswith("1"):
        local = digits
    else:
        raise HTTPException(
            status_code=status.HTTP_422_UNPROCESSABLE_ENTITY,
            detail="INVALID_EGYPTIAN_PHONE_NUMBER",
        )
    return ("+20", local, f"+20{local}")


def _require_claims(claims: dict[str, Any] | None) -> dict[str, Any]:
    if not claims or "sub" not in claims:
        raise HTTPException(status_code=status.HTTP_401_UNAUTHORIZED, detail="MISSING_BEARER_TOKEN")
    return claims


def _require_ctx(ctx: AuthenticatedContext | None) -> AuthenticatedContext:
    if ctx is None:
        raise HTTPException(status_code=status.HTTP_401_UNAUTHORIZED, detail="MISSING_BEARER_TOKEN")
    return ctx


async def _issue_pg_refresh_token(
    db: Any,
    *,
    user_id: uuid.UUID,
    device_id: str,
    family_id: uuid.UUID | None = None,
) -> str:
    from app.models.orm_models import RefreshToken

    raw = f"rt_{secrets.token_urlsafe(32)}"
    row = RefreshToken(
        user_id=user_id,
        token_family_id=family_id or uuid.uuid4(),
        token_hash=_hash_opaque_secret(raw),
        device_id=device_id[:120] or "mobile-primary",
        is_revoked=False,
        expires_at=datetime.now(timezone.utc) + timedelta(days=14),
    )
    db.add(row)
    return raw


def _serialize_pg_user(user: Any) -> dict[str, Any]:
    data: dict[str, Any] = {
        "id": str(user.id),
        "user_id": str(user.id),
        "public_sanad_code": user.public_sanad_code,
        "role": str(user.role),
        "full_name": user.full_name,
        "full_name_ar": user.full_name,
        "phone_country_code": user.phone_country_code,
        "phone_number": user.phone_number,
        "phone_e164": f"{user.phone_country_code}{user.phone_number}",
        "email": user.email,
        "gender": str(user.gender),
        "birth_year": user.birth_year,
        "preferred_locale": user.preferred_locale,
        "is_phone_verified": bool(user.is_phone_verified),
        "is_active": bool(user.is_active),
        "totp_enrolled": bool(user.admin_totp_secret_enc),
        "avatar_url": user.avatar_url,
    }
    if user.patient_profile is not None:
        p = user.patient_profile
        data.update(
            {
                "clinical_mrn_code": p.clinical_mrn_code,
                "blood_type": p.blood_type,
                "chronic_condition_title": p.chronic_condition_title,
                "has_hepatic_impairment": p.has_hepatic_impairment,
                "diagnosis_year": p.diagnosis_year,
                "clinical_status": p.clinical_status,
                "home_address_ar": p.home_address_ar,
                "last_known_latitude": float(p.last_known_latitude) if p.last_known_latitude is not None else None,
                "last_known_longitude": float(p.last_known_longitude) if p.last_known_longitude is not None else None,
                "emergency_contact_name": p.emergency_contact_name,
                "emergency_contact_relation": p.emergency_contact_relation,
                "emergency_contact_phone": p.emergency_contact_phone,
                "font_scale_mode": p.font_scale_mode,
                "audio_volume_mode": p.audio_volume_mode,
                "ble_paired_devices": p.ble_paired_devices_json or [],
            }
        )
    if user.caregiver_profile is not None:
        c = user.caregiver_profile
        data.update(
            {
                "caregiver_type": str(c.caregiver_type),
                "default_kinship": str(c.default_kinship),
                "active_selected_patient_id": str(c.active_selected_patient_id) if c.active_selected_patient_id else None,
            }
        )
    if user.doctor_profile is not None:
        d = user.doctor_profile
        data.update(
            {
                "specialty_title": d.specialty_title,
                "university_graduation": d.university_graduation,
                "clinic_or_hospital_name": d.clinic_or_hospital_name,
                "syndicate_license_number": d.syndicate_license_number,
                "verification_status": str(d.verification_status),
                "is_available_for_urgent_sos": bool(d.is_available_for_urgent_sos),
            }
        )
    if user.pharmacy_profile is not None:
        ph = user.pharmacy_profile
        data.update(
            {
                "pharmacy_name": ph.pharmacy_name,
                "district_address_ar": ph.district_address_ar,
                "eda_license_number": ph.eda_license_number,
                "verification_status": str(ph.verification_status),
                "supports_home_delivery": bool(ph.supports_home_delivery),
            }
        )
    return data


def _sanitize_client_device_id(raw: Any, fallback: str = "mobile-primary") -> str:
    cleaned = str(raw or fallback).strip() or fallback
    while cleaned.lower().startswith("totp:"):
        cleaned = cleaned[5:].strip()
    return (cleaned or fallback)[:120]


@router.post("/auth/register", status_code=status.HTTP_201_CREATED, operation_id="registerUser")
async def register_user(
    payload: dict[str, Any] = Body(default_factory=dict),
    db: Any = Depends(get_async_db),
) -> dict[str, Any]:
    role = str(payload.get("role", "PATIENT")).upper()
    if role not in ("PATIENT", "CAREGIVER", "DOCTOR", "PHARMACY"):
        raise HTTPException(
            status_code=status.HTTP_403_FORBIDDEN,
            detail="FORBIDDEN_ROLE_SELF_REGISTRATION",
        )
    started = time.monotonic()
    try:

        raw_phone = str(payload.get("phone_e164") or payload.get("phone_number") or payload.get("phone") or "").strip()
        full_name = str(payload.get("full_name_ar") or payload.get("full_name") or "").strip()
        password = str(payload.get("password") or "").strip()
        if not raw_phone or not full_name or len(password) < 6:
            raise HTTPException(
                status_code=status.HTTP_422_UNPROCESSABLE_ENTITY,
                detail="VALID_PHONE_FULLNAME_AND_PASSWORD_6_CHARS_REQUIRED",
            )

        cc, local_phone, phone_e164 = _normalize_egypt_phone(raw_phone)
        gender = str(payload.get("gender") or "MALE").upper()
        if gender not in ("MALE", "FEMALE"):
            gender = "MALE"
        birth_year = int(payload.get("birth_year") or (1955 if role == "PATIENT" else 1988))
        if not (1900 <= birth_year <= 2100):
            raise HTTPException(status_code=status.HTTP_422_UNPROCESSABLE_ENTITY, detail="INVALID_BIRTH_YEAR")

        await rate_limiter.check_and_record(
            key=f"otp_register:{phone_e164}",
            max_requests=5,
            window_seconds=3600,
            redis_client=redis_client,
        )

        pw_hash = hash_password(password)
        fb_token = str(payload.get("firebase_id_token") or "").strip()
        otp_bypass = not settings.OTP_ENABLED
        phone_verified_via_firebase = False
        if fb_token:
            decoded_fb = await verify_firebase_id_token_async(fb_token)
            fb_phone = str(decoded_fb.get("phone_number") or "").strip()
            if not fb_phone or fb_phone != phone_e164:
                raise HTTPException(status_code=status.HTTP_403_FORBIDDEN, detail="FIREBASE_PHONE_MISMATCH")
            phone_verified_via_firebase = True
        phone_verified_now = phone_verified_via_firebase or otp_bypass

        if not _use_live_db(db):
            # Test-harness branch only when SANAD_USE_LIVE_DB=0
            for existing in ledger.users.values():
                if existing.get("phone_e164") == phone_e164 and existing.get("deleted_at") is None:
                    raise HTTPException(status_code=status.HTTP_409_CONFLICT, detail="PHONE_ALREADY_REGISTERED")
            user_id = str(uuid.uuid4())
            ledger.users[user_id] = {
                "id": user_id,
                "public_sanad_code": f"SND-{secrets.randbelow(900000) + 100000}",
                "full_name_ar": full_name,
                "phone_e164": phone_e164,
                "email": payload.get("email"),
                "password_hash": pw_hash,
                "role": role,
                "is_active": True,
                "is_phone_verified": phone_verified_now,
                "deleted_at": None,
                "birth_year": birth_year,
                "verification_status": "PENDING_AUDIT" if role in ("DOCTOR", "PHARMACY") else "APPROVED",
                "home_address_ar": payload.get("home_address_ar"),
                "blood_type": payload.get("blood_type"),
                "chronic_conditions_ar": payload.get("chronic_conditions_ar") or [],
            }
            otp_code = None if phone_verified_now else ledger.issue_otp_challenge(user_id)
            resp: dict[str, Any] = {
                "user_id": user_id,
                "public_sanad_code": ledger.users[user_id]["public_sanad_code"],
                "role": role,
                "otp_sent": not phone_verified_now,
                "otp_required": not phone_verified_now,
                "is_phone_verified": phone_verified_now,
                "verification_status": ledger.users[user_id]["verification_status"],
                "user": ledger.public_user_projection(ledger.users[user_id]),
            }
            if phone_verified_now and role not in ("DOCTOR", "PHARMACY"):
                amr_claims = ["pwd", "firebase"] if phone_verified_via_firebase else ["pwd"]
                resp["access_token"] = issue_dev_or_rs256_jwt(user_id=user_id, role=role, amr=amr_claims)
                resp["refresh_token"] = ledger.issue_refresh_token(user_id, role, amr_claims)
                resp["token_type"] = "Bearer"
                resp["expires_in"] = 900
            if role == "DOCTOR" and not phone_verified_via_firebase:
                resp["verification_upload_token"] = issue_dev_or_rs256_jwt(
                    user_id=user_id,
                    role="DOCTOR",
                    amr=["doc_reg_upload"],
                    ttl_seconds=900,
                    extra_claims={"purpose": "doctor_doc_upload"},
                )
            if not settings.is_production and otp_code:
                resp["debug_otp_code"] = otp_code
            return resp

        from sqlalchemy import select
        from app.models.orm_models import (
            CaregiverProfile,
            DoctorProfile,
            OtpVerification,
            PatientProfile,
            PharmacyProfile,
            User,
        )

        dup = (
            await db.execute(
                select(User.id).where(User.phone_number == local_phone, User.deleted_at.is_(None))
            )
        ).scalar_one_or_none()
        if dup is not None:
            raise HTTPException(status_code=status.HTTP_409_CONFLICT, detail="PHONE_ALREADY_REGISTERED")

        email_clean = str(payload.get("email") or "").strip().lower() or None
        if email_clean:
            dup_email = (
                await db.execute(
                    select(User.id).where(User.email == email_clean, User.deleted_at.is_(None))
                )
            ).scalar_one_or_none()
            if dup_email is not None:
                raise HTTPException(status_code=status.HTTP_409_CONFLICT, detail="EMAIL_ALREADY_REGISTERED")

        user_uuid = uuid.uuid4()
        sanad_code = f"SND-{secrets.randbelow(900000) + 100000}"
        new_user = User(
            id=user_uuid,
            public_sanad_code=sanad_code,
            role=role,
            full_name=full_name,
            phone_country_code=cc,
            phone_number=local_phone,
            email=email_clean,
            password_hash=pw_hash,
            gender=gender,
            birth_year=birth_year,
            preferred_locale=str(payload.get("preferred_locale") or "ar_EG"),
            is_phone_verified=phone_verified_now,
            is_active=True,
        )
        db.add(new_user)

        ver_status = "APPROVED"
        if role == "PATIENT":
            db.add(
                PatientProfile(
                    user_id=user_uuid,
                    clinical_mrn_code=f"MRN-{secrets.randbelow(9000000) + 1000000}",
                    blood_type=payload.get("blood_type"),
                    chronic_condition_title=payload.get("chronic_condition_title"),
                    home_address_ar=payload.get("home_address_ar"),
                    emergency_contact_name=payload.get("emergency_contact_name"),
                    emergency_contact_phone=payload.get("emergency_contact_phone"),
                )
            )
        elif role == "CAREGIVER":
            cg_type = str(payload.get("caregiver_type") or "FAMILY_MEMBER").upper()
            if cg_type not in ("FAMILY_MEMBER", "NURSE_PROFESSIONAL"):
                cg_type = "FAMILY_MEMBER"
            kinship = str(payload.get("default_kinship") or "SON_DAUGHTER").upper()
            if kinship not in ("SON_DAUGHTER", "SPOUSE", "SIBLING", "OTHER_RELATIVE", "PROFESSIONAL_NURSE"):
                kinship = "SON_DAUGHTER"
            db.add(CaregiverProfile(user_id=user_uuid, caregiver_type=cg_type, default_kinship=kinship))
        elif role == "DOCTOR":
            ver_status = "PENDING_AUDIT"
            db.add(
                DoctorProfile(
                    user_id=user_uuid,
                    specialty_title=str(payload.get("specialty_title") or "طب باطني ومسنين"),
                    university_graduation=str(payload.get("university_graduation") or "كلية الطب"),
                    clinic_or_hospital_name=payload.get("clinic_or_hospital_name"),
                    syndicate_license_number=payload.get("syndicate_license_number"),
                    certificate_file_s3_key="",
                    certificate_file_size_bytes=0,
                    verification_status="PENDING_AUDIT",
                )
            )
        elif role == "PHARMACY":
            ver_status = "PENDING_AUDIT"
            eda_lic = str(payload.get("eda_license_number") or f"EDA-{secrets.randbelow(900000) + 100000}").strip()
            db.add(
                PharmacyProfile(
                    user_id=user_uuid,
                    pharmacy_name=str(payload.get("pharmacy_name") or full_name),
                    district_address_ar=str(payload.get("district_address_ar") or payload.get("home_address_ar") or ""),
                    eda_license_number=eda_lic,
                    verification_status="PENDING_AUDIT",
                    supports_home_delivery=bool(payload.get("supports_home_delivery", True)),
                )
            )

        otp_code: str | None = None
        if not phone_verified_now:
            otp_code = f"{secrets.randbelow(900000) + 100000:06d}"
            db.add(
                OtpVerification(
                    user_id=user_uuid,
                    otp_code_hash=hash_otp_code(otp_code, str(user_uuid)),
                    channel="SMS",
                    expires_at=datetime.now(timezone.utc) + timedelta(minutes=5),
                )
            )

        await append_tamper_evident_audit_log(
            db,
            actor_user_id=user_uuid,
            patient_id=user_uuid if role == "PATIENT" else None,
            event_category="AUTH",
            event_action="USER_REGISTERED",
            payload_json={
                "role": role,
                "phone_verified_via_firebase": phone_verified_via_firebase,
                "otp_enabled": settings.OTP_ENABLED,
            },
        )
        await db.commit()

        if otp_code is not None:
            await dispatch_emergency_sms_async(
                phone_e164,
                f"رمز تفعيل حسابك في سَنَد هو: {otp_code} (صالح لمدة 5 دقائق).",
            )

        resp = {
            "user_id": str(user_uuid),
            "public_sanad_code": sanad_code,
            "role": role,
            "otp_sent": otp_code is not None,
            "otp_required": not phone_verified_now,
            "is_phone_verified": phone_verified_now,
            "verification_status": ver_status,
            "user": {
                "id": str(user_uuid),
                "user_id": str(user_uuid),
                "public_sanad_code": sanad_code,
                "role": role,
                "full_name_ar": full_name,
                "phone_e164": phone_e164,
                "email": email_clean,
                "is_phone_verified": phone_verified_now,
                "verification_status": ver_status,
            },
        }
        if phone_verified_now and role not in ("DOCTOR", "PHARMACY"):
            device_id = _sanitize_client_device_id(payload.get("device_id"))
            refresh_tok = await _issue_pg_refresh_token(db, user_id=user_uuid, device_id=device_id)
            await db.commit()
            amr_claims = ["pwd", "firebase"] if phone_verified_via_firebase else ["pwd"]
            resp["access_token"] = issue_dev_or_rs256_jwt(user_id=str(user_uuid), role=role, amr=amr_claims)
            resp["refresh_token"] = refresh_tok
            resp["token_type"] = "Bearer"
            resp["expires_in"] = 900
        elif not phone_verified_now or role in ("DOCTOR", "PHARMACY"):
            if role == "DOCTOR":
                resp["verification_upload_token"] = issue_dev_or_rs256_jwt(
                    user_id=str(user_uuid),
                    role="DOCTOR",
                    amr=["doc_reg_upload"],
                    ttl_seconds=900,
                    extra_claims={"purpose": "doctor_doc_upload"},
                )
            if not settings.is_production and otp_code:
                resp["debug_otp_code"] = otp_code
        return resp
    except RateLimitExceededError as exc:
        raise HTTPException(status_code=status.HTTP_429_TOO_MANY_REQUESTS, detail=str(exc)) from exc
    finally:
        await constant_time_pad(started)


@router.post("/auth/firebase/exchange")
async def exchange_firebase_token(
    payload: dict[str, Any] = Body(default_factory=dict),
    db: Any = Depends(get_async_db),
) -> dict[str, Any]:
    """Verifies a live Firebase Phone/Email ID token (`sanad-29ff5`) and issues SANAD backend tokens."""
    _use_live_db(db)
    fb_token = str(payload.get("firebase_id_token") or payload.get("id_token") or "").strip()
    try:
        decoded = await verify_firebase_id_token_async(fb_token)
    except Exception as exc:
        raise HTTPException(status_code=status.HTTP_401_UNAUTHORIZED, detail=f"INVALID_FIREBASE_TOKEN:{exc}") from exc

    fb_phone = str(decoded.get("phone_number") or "").strip()
    fb_email = str(decoded.get("email") or "").strip().lower()
    if not fb_phone and not fb_email:
        raise HTTPException(status_code=status.HTTP_400_BAD_REQUEST, detail="FIREBASE_TOKEN_MISSING_PHONE_OR_EMAIL")

    from sqlalchemy import select
    from sqlalchemy.orm import selectinload
    from app.models.orm_models import User

    user = None
    if fb_phone:
        _, local_phone, _ = _normalize_egypt_phone(fb_phone)
        user = (
            await db.execute(
                select(User)
                .options(selectinload(User.patient_profile), selectinload(User.caregiver_profile), selectinload(User.doctor_profile), selectinload(User.pharmacy_profile))
                .where(User.phone_number == local_phone, User.deleted_at.is_(None), User.is_active.is_(True))
            )
        ).scalar_one_or_none()
    if user is None and fb_email:
        if not bool(decoded.get("email_verified", False)):
            raise HTTPException(status_code=status.HTTP_403_FORBIDDEN, detail="FIREBASE_EMAIL_NOT_VERIFIED")
        user = (
            await db.execute(
                select(User)
                .options(selectinload(User.patient_profile), selectinload(User.caregiver_profile), selectinload(User.doctor_profile), selectinload(User.pharmacy_profile))
                .where(User.email == fb_email, User.deleted_at.is_(None), User.is_active.is_(True))
            )
        ).scalar_one_or_none()

    if user is None:
        raise HTTPException(status_code=status.HTTP_404_NOT_FOUND, detail="ACCOUNT_NOT_REGISTERED_COMPLETE_SIGNUP")

    if fb_phone:
        user.is_phone_verified = True
    role = str(user.role)
    if role == "ADMIN":
        pre_token = issue_dev_or_rs256_jwt(
            user_id=str(user.id),
            role="ADMIN",
            amr=["pwd"],
            ttl_seconds=300,
            extra_claims={"purpose": "totp_challenge"},
        )
        await db.commit()
        return {
            "requires_totp": True,
            "pre_auth_token": pre_token,
            "totp_enrolled": bool(user.admin_totp_secret_enc),
            "user_id": str(user.id),
            "role": "ADMIN",
        }

    device_id = _sanitize_client_device_id(payload.get("device_id"))
    refresh_raw = await _issue_pg_refresh_token(db, user_id=user.id, device_id=device_id)
    await db.commit()
    access = issue_dev_or_rs256_jwt(user_id=str(user.id), role=role, amr=["firebase"])
    return {
        "access_token": access,
        "refresh_token": refresh_raw,
        "token_type": "Bearer",
        "expires_in": 900,
        "user_id": str(user.id),
        "role": role,
        "user": _serialize_pg_user(user),
    }


@router.post("/auth/login", operation_id="loginUser")
async def login_user(
    payload: dict[str, Any] = Body(default_factory=dict),
    db: Any = Depends(get_async_db),
) -> dict[str, Any]:
    identifier = str(payload.get("identifier") or payload.get("phone_e164") or payload.get("email") or "").strip()
    password = str(payload.get("password") or "")
    device_id = _sanitize_client_device_id(payload.get("device_id"))
    if not identifier or not password:
        raise HTTPException(status_code=status.HTTP_401_UNAUTHORIZED, detail="MISSING_CREDENTIALS")

    try:
        await rate_limiter.check_and_record(
            key=f"login:{identifier.lower()}",
            max_requests=15,
            window_seconds=300,
            redis_client=redis_client,
        )
    except RateLimitExceededError as exc:
        raise HTTPException(status_code=status.HTTP_429_TOO_MANY_REQUESTS, detail=str(exc)) from exc

    if not _use_live_db(db):
        matched_user: dict[str, Any] | None = None
        for user in ledger.users.values():
            if user.get("deleted_at") is not None or not user.get("is_active", True):
                continue
            if identifier in (user.get("phone_e164"), user.get("email"), user.get("public_sanad_code")):
                matched_user = user
                break
        if matched_user is None or not verify_password(password, matched_user.get("password_hash")):
            raise HTTPException(status_code=status.HTTP_401_UNAUTHORIZED, detail="INVALID_CREDENTIALS")
        actual_role = str(matched_user["role"])
        if actual_role == "ADMIN":
            pre_token = issue_dev_or_rs256_jwt(
                user_id=str(matched_user["id"]),
                role="ADMIN",
                amr=["pwd"],
                ttl_seconds=300,
                extra_claims={"purpose": "totp_challenge"},
            )
            return {
                "requires_totp": True,
                "pre_auth_token": pre_token,
                "access_token": pre_token,
                "totp_enrolled": bool(matched_user.get("admin_totp_secret")),
                "user_id": matched_user["id"],
                "role": "ADMIN",
            }
        access = issue_dev_or_rs256_jwt(user_id=str(matched_user["id"]), role=actual_role, amr=["pwd"])
        refresh = ledger.issue_refresh_token(str(matched_user["id"]), actual_role, ["pwd"])
        return {
            "access_token": access,
            "refresh_token": refresh,
            "token_type": "Bearer",
            "expires_in": 900,
            "user_id": matched_user["id"],
            "role": actual_role,
            "user": ledger.public_user_projection(matched_user),
        }

    from sqlalchemy import or_, select
    from sqlalchemy.orm import selectinload
    from app.models.orm_models import User

    filters = [User.email == identifier.lower(), User.public_sanad_code == identifier.upper()]
    try:
        _, local_phone, _ = _normalize_egypt_phone(identifier)
        filters.append(User.phone_number == local_phone)
    except HTTPException:
        pass

    user = (
        await db.execute(
            select(User)
            .options(
                selectinload(User.patient_profile),
                selectinload(User.caregiver_profile),
                selectinload(User.doctor_profile),
                selectinload(User.pharmacy_profile),
            )
            .where(or_(*filters), User.deleted_at.is_(None), User.is_active.is_(True))
        )
    ).scalar_one_or_none()
    if user is None or not verify_password(password, user.password_hash):
        raise HTTPException(status_code=status.HTTP_401_UNAUTHORIZED, detail="INVALID_CREDENTIALS")

    actual_role = str(user.role)
    if actual_role == "ADMIN":
        pre_token = issue_dev_or_rs256_jwt(
            user_id=str(user.id),
            role="ADMIN",
            amr=["pwd"],
            ttl_seconds=300,
            extra_claims={"purpose": "totp_challenge"},
        )
        await append_tamper_evident_audit_log(
            db,
            actor_user_id=user.id,
            patient_id=None,
            event_category="AUTH",
            event_action="ADMIN_PASSWORD_STAGE_PASSED",
            payload_json={"totp_enrolled": bool(user.admin_totp_secret_enc)},
        )
        await db.commit()
        return {
            "requires_totp": True,
            "pre_auth_token": pre_token,
            "totp_enrolled": bool(user.admin_totp_secret_enc),
            "user_id": str(user.id),
            "role": "ADMIN",
        }

    access = issue_dev_or_rs256_jwt(user_id=str(user.id), role=actual_role, amr=["pwd"])
    refresh = await _issue_pg_refresh_token(db, user_id=user.id, device_id=device_id)
    await append_tamper_evident_audit_log(
        db,
        actor_user_id=user.id,
        patient_id=user.id if actual_role == "PATIENT" else None,
        event_category="AUTH",
        event_action="USER_LOGIN_PASSWORD",
        payload_json={"role": actual_role},
    )
    await db.commit()
    return {
        "access_token": access,
        "refresh_token": refresh,
        "token_type": "Bearer",
        "expires_in": 900,
        "user_id": str(user.id),
        "role": actual_role,
        "user": _serialize_pg_user(user),
    }


@router.post("/auth/otp/verify", operation_id="verifyOtpCode")
async def verify_otp_code(
    payload: dict[str, Any] = Body(default_factory=dict),
    db: Any = Depends(get_async_db),
) -> dict[str, Any]:
    started = time.monotonic()
    try:
        user_id = str(payload.get("user_id") or "")
        otp_code = str(payload.get("otp_code") or payload.get("code") or "")
        device_id = _sanitize_client_device_id(payload.get("device_id"))

        if not _use_live_db(db):
            if not user_id or not ledger.verify_otp_challenge(user_id, otp_code):
                raise HTTPException(status_code=status.HTTP_401_UNAUTHORIZED, detail="INVALID_OR_EXPIRED_OTP")
            user = ledger.users.get(user_id)
            if user is None:
                raise HTTPException(status_code=status.HTTP_404_NOT_FOUND, detail="USER_NOT_FOUND")
            role = str(user["role"])
            if role == "ADMIN":
                pre_token = issue_dev_or_rs256_jwt(
                    user_id=user_id,
                    role="ADMIN",
                    amr=["pwd", "otp"],
                    ttl_seconds=300,
                    extra_claims={"purpose": "totp_challenge"},
                )
                return {
                    "verified": True,
                    "requires_totp": True,
                    "pre_auth_token": pre_token,
                    "totp_enrolled": bool(user.get("admin_totp_secret")),
                    "user_id": user_id,
                    "role": "ADMIN",
                }
            return {
                "verified": True,
                "user_id": user_id,
                "role": role,
                "access_token": issue_dev_or_rs256_jwt(user_id=user_id, role=role, amr=["pwd", "otp"]),
                "refresh_token": ledger.issue_refresh_token(user_id, role, ["pwd", "otp"]),
                "user": ledger.public_user_projection(user),
            }

        from sqlalchemy import select
        from sqlalchemy.orm import selectinload
        from app.models.orm_models import OtpVerification, User

        uid = sanitize_uuid(user_id, field_name="user_id")
        now = datetime.now(timezone.utc)
        otp_row = (
            await db.execute(
                select(OtpVerification)
                .where(
                    OtpVerification.user_id == uid,
                    OtpVerification.consumed_at.is_(None),
                    OtpVerification.expires_at > now,
                )
                .order_by(OtpVerification.created_at.desc())
                .limit(1)
                .with_for_update()
            )
        ).scalar_one_or_none()
        if otp_row is None or int(otp_row.attempt_count) >= 5:
            raise HTTPException(status_code=status.HTTP_401_UNAUTHORIZED, detail="INVALID_OR_EXPIRED_OTP")

        otp_row.attempt_count = int(otp_row.attempt_count) + 1
        code_clean = otp_code.strip()
        if len(code_clean) != 6 or not code_clean.isdigit() or not verify_otp_code_hash(
            code_clean, str(uid), str(otp_row.otp_code_hash)
        ):
            await db.commit()
            raise HTTPException(status_code=status.HTTP_401_UNAUTHORIZED, detail="INVALID_OR_EXPIRED_OTP")

        otp_row.consumed_at = now
        user = (
            await db.execute(
                select(User)
                .options(
                    selectinload(User.patient_profile),
                    selectinload(User.caregiver_profile),
                    selectinload(User.doctor_profile),
                    selectinload(User.pharmacy_profile),
                )
                .where(User.id == uid, User.deleted_at.is_(None), User.is_active.is_(True))
            )
        ).scalar_one_or_none()
        if user is None:
            raise HTTPException(status_code=status.HTTP_404_NOT_FOUND, detail="USER_NOT_FOUND")
        user.is_phone_verified = True
        role = str(user.role)
        if role == "ADMIN":
            pre_token = issue_dev_or_rs256_jwt(
                user_id=str(uid),
                role="ADMIN",
                amr=["pwd", "otp"],
                ttl_seconds=300,
                extra_claims={"purpose": "totp_challenge"},
            )
            await db.commit()
            return {
                "verified": True,
                "requires_totp": True,
                "pre_auth_token": pre_token,
                "totp_enrolled": bool(user.admin_totp_secret_enc),
                "user_id": str(uid),
                "role": "ADMIN",
            }
        refresh = await _issue_pg_refresh_token(db, user_id=uid, device_id=device_id)
        await db.commit()
        return {
            "verified": True,
            "user_id": str(uid),
            "role": role,
            "access_token": issue_dev_or_rs256_jwt(user_id=str(uid), role=role, amr=["pwd", "otp"]),
            "refresh_token": refresh,
            "user": _serialize_pg_user(user),
        }
    finally:
        await constant_time_pad(started)


@router.post("/auth/otp/resend", operation_id="resendOtpCode")
async def resend_otp_code(
    payload: dict[str, Any] = Body(default_factory=dict),
    db: Any = Depends(get_async_db),
) -> dict[str, Any]:
    started = time.monotonic()
    if not settings.OTP_ENABLED:
        return {
            "sent": False,
            "otp_enabled": False,
            "detail": "OTP_DISABLED",
            "message_ar": "التحقق عبر رسائل OTP متوقف مؤقتاً؛ يمكنك التسجيل والدخول مباشرة.",
        }
    phone = str(payload.get("phone_e164") or payload.get("phone_number") or "anonymous")
    user_id = str(payload.get("user_id") or "")
    try:
        await rate_limiter.check_and_record(
            key=f"otp:{phone}",
            max_requests=3,
            window_seconds=3600,
            redis_client=redis_client,
        )
        if not _use_live_db(db):
            if user_id and user_id in ledger.users:
                ledger.issue_otp_challenge(user_id)
            return {"sent": True, "cooldown_seconds": 60, "max_per_hour": 3}

        from sqlalchemy import select
        from app.models.orm_models import OtpVerification, User

        user = None
        if user_id:
            uid = sanitize_uuid(user_id, field_name="user_id")
            user = (await db.execute(select(User).where(User.id == uid, User.deleted_at.is_(None)))).scalar_one_or_none()
        elif phone != "anonymous":
            _, local_phone, _ = _normalize_egypt_phone(phone)
            user = (await db.execute(select(User).where(User.phone_number == local_phone, User.deleted_at.is_(None)))).scalar_one_or_none()
        if user is not None:
            code = f"{secrets.randbelow(900000) + 100000:06d}"
            db.add(
                OtpVerification(
                    user_id=user.id,
                    otp_code_hash=hash_otp_code(code, str(user.id)),
                    channel="SMS",
                    expires_at=datetime.now(timezone.utc) + timedelta(minutes=5),
                )
            )
            await db.commit()
            await dispatch_emergency_sms_async(
                f"{user.phone_country_code}{user.phone_number}",
                f"رمز التحقق الخاص بك في سَنَد: {code}",
            )
        return {"sent": True, "cooldown_seconds": 60, "max_per_hour": 3}
    except RateLimitExceededError as exc:
        raise HTTPException(status_code=status.HTTP_429_TOO_MANY_REQUESTS, detail=str(exc)) from exc
    finally:
        await constant_time_pad(started)


@router.post("/auth/token/refresh", operation_id="refreshAccessToken")
async def refresh_access_token(
    payload: dict[str, Any] = Body(default_factory=dict),
    db: Any = Depends(get_async_db),
) -> dict[str, Any]:
    raw_token = str(payload.get("refresh_token") or "")
    device_id = _sanitize_client_device_id(payload.get("device_id"))

    if not _use_live_db(db):
        rotated = ledger.rotate_refresh_token(raw_token)
        if rotated is None:
            raise HTTPException(status_code=status.HTTP_401_UNAUTHORIZED, detail="INVALID_OR_REVOKED_REFRESH_TOKEN")
        rec, new_raw = rotated
        user = ledger.users.get(str(rec["user_id"]))
        if not user or not user.get("is_active", True) or user.get("deleted_at") is not None:
            raise HTTPException(status_code=status.HTTP_401_UNAUTHORIZED, detail="ACCOUNT_DISABLED_OR_ERASED")
        if str(user.get("role")) == "ADMIN" and "totp" not in list(rec.get("amr") or []):
            raise HTTPException(status_code=status.HTTP_401_UNAUTHORIZED, detail="ADMIN_TOTP_2FA_REQUIRED")
        return {
            "access_token": issue_dev_or_rs256_jwt(user_id=str(rec["user_id"]), role=str(rec["role"]), amr=list(rec["amr"])),
            "refresh_token": new_raw,
            "token_type": "Bearer",
            "expires_in": 900,
        }

    from sqlalchemy import select, update
    from app.models.orm_models import RefreshToken, User

    if not raw_token:
        raise HTTPException(status_code=status.HTTP_401_UNAUTHORIZED, detail="INVALID_OR_REVOKED_REFRESH_TOKEN")

    tok_hash = _hash_opaque_secret(raw_token)
    row = (
        await db.execute(
            select(RefreshToken).where(RefreshToken.token_hash == tok_hash).with_for_update()
        )
    ).scalar_one_or_none()
    if row is None:
        raise HTTPException(status_code=status.HTTP_401_UNAUTHORIZED, detail="INVALID_OR_REVOKED_REFRESH_TOKEN")

    if row.is_revoked:
        # Token reuse detection: revoke the entire token family immediately!
        await db.execute(
            update(RefreshToken).where(RefreshToken.token_family_id == row.token_family_id).values(is_revoked=True)
        )
        await db.commit()
        raise HTTPException(status_code=status.HTTP_401_UNAUTHORIZED, detail="REFRESH_TOKEN_REUSE_DETECTED")

    if row.expires_at <= datetime.now(timezone.utc):
        row.is_revoked = True
        await db.commit()
        raise HTTPException(status_code=status.HTTP_401_UNAUTHORIZED, detail="EXPIRED_REFRESH_TOKEN")

    user = (
        await db.execute(select(User).where(User.id == row.user_id, User.deleted_at.is_(None), User.is_active.is_(True)))
    ).scalar_one_or_none()
    if user is None:
        raise HTTPException(status_code=status.HTTP_401_UNAUTHORIZED, detail="ACCOUNT_DISABLED_OR_ERASED")

    has_totp_origin = str(row.device_id or "").startswith("totp:")
    if str(user.role) == "ADMIN" and (not user.admin_totp_secret_enc or not has_totp_origin):
        await db.execute(
            update(RefreshToken).where(RefreshToken.token_family_id == row.token_family_id).values(is_revoked=True)
        )
        await db.commit()
        raise HTTPException(status_code=status.HTTP_401_UNAUTHORIZED, detail="ADMIN_TOTP_2FA_REQUIRED")

    next_device_id = str(row.device_id or device_id) if has_totp_origin else device_id
    new_raw = f"rt_{secrets.token_urlsafe(32)}"
    new_row = RefreshToken(
        id=uuid.uuid4(),
        user_id=user.id,
        token_family_id=row.token_family_id,
        token_hash=_hash_opaque_secret(new_raw),
        device_id=next_device_id[:120],
        is_revoked=False,
        expires_at=datetime.now(timezone.utc) + timedelta(days=14),
    )
    db.add(new_row)
    await db.flush()
    row.is_revoked = True
    row.replaced_by_token_id = new_row.id
    await db.commit()

    amr = ["pwd", "totp"] if has_totp_origin else ["pwd"]
    return {
        "access_token": issue_dev_or_rs256_jwt(user_id=str(user.id), role=str(user.role), amr=amr),
        "refresh_token": new_raw,
        "token_type": "Bearer",
        "expires_in": 900,
    }


@router.post("/auth/logout", operation_id="logoutSession")
async def logout_session(
    payload: dict[str, Any] = Body(default_factory=dict),
    claims: dict[str, Any] | None = Depends(verify_jwt_access_token_claims),
    db: Any = Depends(get_async_db),
) -> dict[str, Any]:
    raw_refresh = str(payload.get("refresh_token") or "")
    if claims and claims.get("jti"):
        await revoke_jwt_jti_async(str(claims["jti"]), ttl_seconds=900)

    if not _use_live_db(db):
        if raw_refresh:
            ledger.revoke_refresh_token(raw_refresh)
        return {"revoked": True, "logged_out_at": datetime.now(timezone.utc).isoformat()}

    from sqlalchemy import update
    from app.models.orm_models import RefreshToken

    if raw_refresh:
        await db.execute(
            update(RefreshToken).where(RefreshToken.token_hash == _hash_opaque_secret(raw_refresh)).values(is_revoked=True)
        )
    elif claims and claims.get("sub"):
        uid = sanitize_uuid(claims["sub"], field_name="sub")
        await db.execute(update(RefreshToken).where(RefreshToken.user_id == uid).values(is_revoked=True))
    await db.commit()
    return {"revoked": True, "logged_out_at": datetime.now(timezone.utc).isoformat()}


@router.post("/auth/biometric/enroll", operation_id="enrollBiometricPublicKey")
async def enroll_biometric_public_key(
    payload: dict[str, Any] = Body(default_factory=dict),
    claims: dict[str, Any] | None = Depends(verify_jwt_access_token_claims),
    db: Any = Depends(get_async_db),
) -> dict[str, Any]:
    c = _require_claims(claims)
    user_id = str(c["sub"])
    device_id = str(payload.get("device_id") or "primary-device").strip()
    public_key_pem = str(payload.get("public_key_pem") or payload.get("public_key_b64") or "").strip()
    if not public_key_pem:
        raise HTTPException(status_code=status.HTTP_422_UNPROCESSABLE_ENTITY, detail="PUBLIC_KEY_REQUIRED")

    try:
        from cryptography.hazmat.primitives import serialization
        from cryptography.hazmat.primitives.asymmetric import ec

        if public_key_pem.startswith("-----BEGIN"):
            pub_key = serialization.load_pem_public_key(public_key_pem.encode("utf-8"))
        else:
            padded = public_key_pem + "=" * ((4 - len(public_key_pem) % 4) % 4)
            pub_key = serialization.load_der_public_key(base64.b64decode(padded))
        if not isinstance(pub_key, ec.EllipticCurvePublicKey) or not isinstance(pub_key.curve, ec.SECP256R1):
            raise HTTPException(status_code=status.HTTP_422_UNPROCESSABLE_ENTITY, detail="INVALID_ECDSA_P256_PUBLIC_KEY")
    except HTTPException:
        raise
    except Exception as exc:
        raise HTTPException(status_code=status.HTTP_422_UNPROCESSABLE_ENTITY, detail="INVALID_ECDSA_P256_PUBLIC_KEY") from exc

    if not _use_live_db(db):
        user = ledger.users.get(user_id)
        if user is None:
            raise HTTPException(status_code=status.HTTP_404_NOT_FOUND, detail="USER_NOT_FOUND")
        user.setdefault("biometric_public_keys", {})[device_id] = public_key_pem
        return {"enrolled": True, "user_id": user_id, "device_id": device_id, "hardware_backed": True}

    from sqlalchemy import select
    from app.models.orm_models import BiometricKey

    uid = sanitize_uuid(user_id, field_name="sub")
    existing = (
        await db.execute(select(BiometricKey).where(BiometricKey.user_id == uid, BiometricKey.device_id == device_id))
    ).scalar_one_or_none()
    if existing is None:
        db.add(BiometricKey(user_id=uid, device_id=device_id, public_key_pem=public_key_pem, hardware_backed=True))
    else:
        existing.public_key_pem = public_key_pem
        existing.hardware_backed = True
    await append_tamper_evident_audit_log(
        db,
        actor_user_id=uid,
        patient_id=uid if c.get("role") == "PATIENT" else None,
        event_category="AUTH",
        event_action="BIOMETRIC_KEY_ENROLLED",
        payload_json={"device_id": device_id},
    )
    await db.commit()
    return {"enrolled": True, "user_id": user_id, "device_id": device_id, "hardware_backed": True}


@router.post("/auth/biometric/challenge", operation_id="issueBiometricChallenge")
async def issue_biometric_challenge(
    payload: dict[str, Any] = Body(default_factory=dict),
    db: Any = Depends(get_async_db),
) -> dict[str, Any]:
    identifier = str(payload.get("user_id") or payload.get("identifier") or payload.get("phone_e164") or "").strip()
    device_id = str(payload.get("device_id") or "primary-device").strip()
    if not identifier:
        raise HTTPException(status_code=status.HTTP_422_UNPROCESSABLE_ENTITY, detail="USER_OR_PHONE_REQUIRED")

    if not _use_live_db(db):
        user_id = identifier
        for u in ledger.users.values():
            if identifier in (u["id"], u.get("phone_e164"), u.get("email"), u.get("public_sanad_code")):
                user_id = str(u["id"])
                break
        nonce = await biometric_nonce_store.issue_nonce_redis(redis_client, device_id, user_id, ttl_seconds=60)
        return {"user_id": user_id, "device_id": device_id, "challenge_nonce": nonce, "expires_in_seconds": 60}

    from sqlalchemy import or_, select
    from app.models.orm_models import User

    filters = [User.email == identifier.lower(), User.public_sanad_code == identifier.upper()]
    try:
        filters.append(User.id == uuid.UUID(identifier))
    except Exception:
        pass
    try:
        _, local_phone, _ = _normalize_egypt_phone(identifier)
        filters.append(User.phone_number == local_phone)
    except HTTPException:
        pass
    user = (await db.execute(select(User).where(or_(*filters), User.deleted_at.is_(None), User.is_active.is_(True)))).scalar_one_or_none()
    if user is None:
        raise HTTPException(status_code=status.HTTP_404_NOT_FOUND, detail="USER_NOT_FOUND")
    user_id = str(user.id)
    nonce = await biometric_nonce_store.issue_nonce_redis(redis_client, device_id, user_id, ttl_seconds=60)
    return {"user_id": user_id, "device_id": device_id, "challenge_nonce": nonce, "expires_in_seconds": 60}


@router.post("/auth/biometric/login", operation_id="loginWithBiometricSignature")
async def login_with_biometric_signature(
    payload: dict[str, Any] = Body(default_factory=dict),
    db: Any = Depends(get_async_db),
) -> dict[str, Any]:
    user_id = str(payload.get("user_id") or "")
    device_id = _sanitize_client_device_id(payload.get("device_id"), fallback="primary-device")
    nonce = str(payload.get("challenge_nonce") or "")
    signature_b64 = str(payload.get("signature_b64") or payload.get("signature") or "")
    if not user_id or not nonce or not signature_b64:
        raise HTTPException(status_code=status.HTTP_401_UNAUTHORIZED, detail="MISSING_BIOMETRIC_ASSERTION")

    try:
        await rate_limiter.check_and_record(
            key=f"bio_login:{user_id}:{device_id}",
            max_requests=15,
            window_seconds=300,
            redis_client=redis_client,
        )
    except RateLimitExceededError as exc:
        raise HTTPException(status_code=status.HTTP_429_TOO_MANY_REQUESTS, detail=str(exc)) from exc

    try:
        await biometric_nonce_store.consume_once_redis(redis_client, device_id, nonce, expected_user_id=user_id)
    except Exception as exc:
        raise HTTPException(status_code=status.HTTP_401_UNAUTHORIZED, detail=str(exc)) from exc

    if not _use_live_db(db):
        user = ledger.users.get(user_id)
        if not user or not user.get("is_active", True) or user.get("deleted_at") is not None:
            raise HTTPException(status_code=status.HTTP_401_UNAUTHORIZED, detail="UNAUTHORIZED_USER")
        pem = (user.get("biometric_public_keys") or {}).get(device_id)
        if not pem or not verify_ecdsa_p256_signature(public_key_pem_or_b64=pem, challenge_nonce=nonce, signature_b64=signature_b64):
            raise HTTPException(status_code=status.HTTP_401_UNAUTHORIZED, detail="INVALID_ECDSA_BIOMETRIC_SIGNATURE")
        role = str(user["role"])
        return {
            "access_token": issue_dev_or_rs256_jwt(user_id=user_id, role=role, amr=["biometric_hw"]),
            "refresh_token": ledger.issue_refresh_token(user_id, role, ["biometric_hw"]),
            "token_type": "Bearer",
            "expires_in": 900,
            "user_id": user_id,
            "role": role,
            "user": ledger.public_user_projection(user),
        }

    from sqlalchemy import select
    from sqlalchemy.orm import selectinload
    from app.models.orm_models import BiometricKey, User

    uid = sanitize_uuid(user_id, field_name="user_id")
    user = (
        await db.execute(
            select(User)
            .options(
                selectinload(User.patient_profile),
                selectinload(User.caregiver_profile),
                selectinload(User.doctor_profile),
                selectinload(User.pharmacy_profile),
            )
            .where(User.id == uid, User.deleted_at.is_(None), User.is_active.is_(True))
        )
    ).scalar_one_or_none()
    if user is None:
        raise HTTPException(status_code=status.HTTP_401_UNAUTHORIZED, detail="UNAUTHORIZED_USER")

    key_row = (
        await db.execute(select(BiometricKey).where(BiometricKey.user_id == uid, BiometricKey.device_id == device_id))
    ).scalar_one_or_none()
    if key_row is None or not verify_ecdsa_p256_signature(
        public_key_pem_or_b64=key_row.public_key_pem, challenge_nonce=nonce, signature_b64=signature_b64
    ):
        raise HTTPException(status_code=status.HTTP_401_UNAUTHORIZED, detail="INVALID_ECDSA_BIOMETRIC_SIGNATURE")

    key_row.last_used_at = datetime.now(timezone.utc)
    role = str(user.role)
    if role == "ADMIN":
        pre_token = issue_dev_or_rs256_jwt(
            user_id=str(uid), role="ADMIN", amr=["pwd"], ttl_seconds=300, extra_claims={"purpose": "totp_challenge"}
        )
        await db.commit()
        return {"requires_totp": True, "pre_auth_token": pre_token, "user_id": str(uid), "role": "ADMIN"}

    refresh = await _issue_pg_refresh_token(db, user_id=uid, device_id=device_id)
    await db.commit()
    return {
        "access_token": issue_dev_or_rs256_jwt(user_id=str(uid), role=role, amr=["biometric_hw"]),
        "refresh_token": refresh,
        "token_type": "Bearer",
        "expires_in": 900,
        "user_id": str(uid),
        "role": role,
        "user": _serialize_pg_user(user),
    }


@router.post("/auth/totp/setup", operation_id="setupTotp2FA")
async def setup_totp_2fa(
    payload: dict[str, Any] = Body(default_factory=dict),
    claims: dict[str, Any] | None = Depends(verify_jwt_totp_stage_claims),
    db: Any = Depends(get_async_db),
) -> dict[str, Any]:
    c = _require_claims(claims)
    user_id = str(c["sub"])
    if c.get("role") not in ("ADMIN", "DOCTOR"):
        raise HTTPException(status_code=status.HTTP_403_FORBIDDEN, detail="TOTP_ONLY_FOR_ADMIN_OR_DOCTOR")

    secret_b32 = base64.b32encode(secrets.token_bytes(20)).decode("ascii").rstrip("=")
    if not _use_live_db(db):
        user = ledger.users.get(user_id)
        if user is None:
            raise HTTPException(status_code=status.HTTP_404_NOT_FOUND, detail="USER_NOT_FOUND")
        if user.get("admin_totp_secret"):
            raise HTTPException(status_code=status.HTTP_403_FORBIDDEN, detail="TOTP_ALREADY_ENROLLED")
        user["admin_totp_secret"] = secret_b32
        return {"secret_base32": secret_b32, "otpauth_uri": f"otpauth://totp/SANAD:{user_id}?secret={secret_b32}&issuer=SANAD"}

    from sqlalchemy import select
    from app.models.orm_models import User

    uid = sanitize_uuid(user_id, field_name="sub")
    user = (await db.execute(select(User).where(User.id == uid, User.deleted_at.is_(None)))).scalar_one_or_none()
    if user is None:
        raise HTTPException(status_code=status.HTTP_404_NOT_FOUND, detail="USER_NOT_FOUND")
    if user.admin_totp_secret_enc:
        curr_code = str(payload.get("current_totp_code") or "")
        existing_secret = decrypt_phi_aes256_gcm(user.admin_totp_secret_enc) or ""
        if not verify_totp_6digit(existing_secret, curr_code, user_id=user_id):
            raise HTTPException(status_code=status.HTTP_403_FORBIDDEN, detail="TOTP_ALREADY_ENROLLED")

    user.admin_totp_secret_enc = encrypt_phi_aes256_gcm(secret_b32)
    await append_tamper_evident_audit_log(
        db, actor_user_id=uid, patient_id=None, event_category="AUTH", event_action="TOTP_2FA_ENROLLED", payload_json={"role": str(user.role)}
    )
    await db.commit()
    return {
        "secret_base32": secret_b32,
        "otpauth_uri": f"otpauth://totp/SANAD:{user.email or user_id}?secret={secret_b32}&issuer=SANAD",
    }


@router.post("/auth/totp/verify", operation_id="verifyTotp2FA")
async def verify_totp_2fa(
    payload: dict[str, Any] = Body(default_factory=dict),
    claims: dict[str, Any] | None = Depends(verify_jwt_totp_stage_claims),
    db: Any = Depends(get_async_db),
) -> dict[str, Any]:
    c = _require_claims(claims)
    user_id = str(c["sub"])
    totp_code = str(payload.get("totp_code") or "")
    device_id = str(payload.get("device_id") or "web-portal")

    if not _use_live_db(db):
        user = ledger.users.get(user_id)
        stored_secret = (user or {}).get("admin_totp_secret") or str(payload.get("secret_base32") or "")
        if not stored_secret or not verify_totp_6digit(str(stored_secret), totp_code, user_id=user_id):
            raise HTTPException(status_code=status.HTTP_401_UNAUTHORIZED, detail="INVALID_OR_REPLAYED_TOTP_CODE")
        role = str((user or {}).get("role") or c.get("role", "ADMIN"))
        return {
            "totp_verified": True,
            "amr": ["pwd", "totp"],
            "access_token": issue_dev_or_rs256_jwt(user_id=user_id, role=role, amr=["pwd", "totp"]),
            "refresh_token": ledger.issue_refresh_token(user_id, role, ["pwd", "totp"]),
        }

    from sqlalchemy import select
    from sqlalchemy.orm import selectinload
    from app.models.orm_models import User

    uid = sanitize_uuid(user_id, field_name="sub")
    user = (
        await db.execute(
            select(User)
            .options(
                selectinload(User.patient_profile),
                selectinload(User.caregiver_profile),
                selectinload(User.doctor_profile),
                selectinload(User.pharmacy_profile),
            )
            .where(User.id == uid, User.deleted_at.is_(None), User.is_active.is_(True))
        )
    ).scalar_one_or_none()
    if user is None or not user.admin_totp_secret_enc:
        raise HTTPException(status_code=status.HTTP_403_FORBIDDEN, detail="ADMIN_TOTP_NOT_ENROLLED")

    plain_secret = decrypt_phi_aes256_gcm(user.admin_totp_secret_enc) or ""
    if not await verify_totp_6digit_async(plain_secret, totp_code, user_id=user_id, redis_client=redis_client):
        raise HTTPException(status_code=status.HTTP_401_UNAUTHORIZED, detail="INVALID_OR_REPLAYED_TOTP_CODE")

    role = str(user.role)
    totp_device_id = device_id if device_id.startswith("totp:") else f"totp:{device_id}"
    refresh = await _issue_pg_refresh_token(db, user_id=uid, device_id=totp_device_id)
    await append_tamper_evident_audit_log(
        db, actor_user_id=uid, patient_id=None, event_category="AUTH", event_action="TOTP_2FA_VERIFIED", payload_json={"role": role}
    )
    await db.commit()
    return {
        "totp_verified": True,
        "amr": ["pwd", "totp"],
        "access_token": issue_dev_or_rs256_jwt(user_id=str(uid), role=role, amr=["pwd", "totp"]),
        "refresh_token": refresh,
        "user_id": str(uid),
        "role": role,
        "user": _serialize_pg_user(user),
    }


@router.post("/auth/forgot-password/notify-caregiver", operation_id="notifyCaregiverForPasswordRecovery")
async def notify_caregiver_for_password_recovery(
    payload: dict[str, Any] = Body(default_factory=dict),
    db: Any = Depends(get_async_db),
) -> dict[str, Any]:
    started = time.monotonic()
    phone = str(payload.get("phone_e164") or payload.get("phone") or "unknown")
    try:
        await rate_limiter.check_and_record(
            key=f"notify_caregiver:{phone}",
            max_requests=1,
            window_seconds=600,
            redis_client=redis_client,
        )
        if db is not None and phone != "unknown":
            from sqlalchemy import select
            from app.models.orm_models import CareCircleLink, Notification, User

            try:
                _, local_phone, _ = _normalize_egypt_phone(phone)
                pat = (await db.execute(select(User).where(User.phone_number == local_phone, User.deleted_at.is_(None)))).scalar_one_or_none()
                if pat is not None:
                    cg_ids = (
                        await db.execute(
                            select(CareCircleLink.member_id).where(
                                CareCircleLink.patient_id == pat.id,
                                CareCircleLink.connection_status == "ACTIVE",
                            )
                        )
                    ).scalars().all()
                    recipient_ids = [str(c) for c in cg_ids]
                    for cid in cg_ids:
                        db.add(
                            Notification(
                                recipient_user_id=cid,
                                category="SYSTEM",
                                title_ar="طلب مساعدة استعادة كلمة المرور",
                                body_ar=f"طلب {pat.full_name} مساعدة في استعادة كلمة مرور حسابه.",
                                deep_link_route="/caregiver/members",
                            )
                        )
                    await db.commit()
                    await dispatch_fcm_to_users_async(
                        db=db,
                        recipient_user_ids=recipient_ids,
                        title_ar="مساعدة استعادة كلمة المرور",
                        body_ar=f"طلب {pat.full_name} المساعدة في تسجيل الدخول.",
                        high_priority=True,
                    )
            except HTTPException:
                pass
        return {
            "notified": True,
            "cooldown_minutes": 10,
            "message_ar": "تم استلام الطلب وإشعار المرافق المسجل عند توفر الربط.",
        }
    except RateLimitExceededError as exc:
        raise HTTPException(status_code=status.HTTP_429_TOO_MANY_REQUESTS, detail=str(exc)) from exc
    finally:
        await constant_time_pad(started)


@router.post("/auth/password/reset")
async def reset_password_via_firebase_or_otp(
    payload: dict[str, Any] = Body(default_factory=dict),
    db: Any = Depends(get_async_db),
) -> dict[str, Any]:
    started = time.monotonic()
    _use_live_db(db)
    new_password = str(payload.get("new_password") or "")
    if len(new_password) < 6:
        raise HTTPException(status_code=status.HTTP_422_UNPROCESSABLE_ENTITY, detail="PASSWORD_TOO_SHORT")

    rl_ident = str(
        payload.get("phone_e164") or payload.get("phone") or payload.get("email") or "anon"
    ).strip().lower()
    try:
        await rate_limiter.check_and_record(
            key=f"pw_reset:{rl_ident}",
            max_requests=5,
            window_seconds=900,
            redis_client=redis_client,
        )

        from sqlalchemy import select, update
        from app.models.orm_models import OtpVerification, RefreshToken, User

        fb_token = str(payload.get("firebase_id_token") or "").strip()
        user = None
        if fb_token:
            decoded = await verify_firebase_id_token_async(fb_token)
            fb_phone = str(decoded.get("phone_number") or "").strip()
            fb_email = str(decoded.get("email") or "").strip().lower()
            if fb_phone:
                _, local_phone, _ = _normalize_egypt_phone(fb_phone)
                user = (
                    await db.execute(select(User).where(User.phone_number == local_phone, User.deleted_at.is_(None)))
                ).scalar_one_or_none()
            elif fb_email and bool(decoded.get("email_verified", False)):
                user = (
                    await db.execute(select(User).where(User.email == fb_email, User.deleted_at.is_(None)))
                ).scalar_one_or_none()
        else:
            raw_phone = str(payload.get("phone_e164") or payload.get("phone") or "")
            otp_code = str(payload.get("otp_code") or "").strip()
            _, local_phone, _ = _normalize_egypt_phone(raw_phone)
            user = (
                await db.execute(select(User).where(User.phone_number == local_phone, User.deleted_at.is_(None)))
            ).scalar_one_or_none()
            if user is None or not otp_code:
                raise HTTPException(status_code=status.HTTP_401_UNAUTHORIZED, detail="INVALID_RESET_VERIFICATION")
            now = datetime.now(timezone.utc)
            otp_row = (
                await db.execute(
                    select(OtpVerification)
                    .where(
                        OtpVerification.user_id == user.id,
                        OtpVerification.consumed_at.is_(None),
                        OtpVerification.expires_at > now,
                    )
                    .order_by(OtpVerification.created_at.desc())
                    .limit(1)
                    .with_for_update()
                )
            ).scalar_one_or_none()
            if otp_row is None or int(otp_row.attempt_count) >= 5:
                raise HTTPException(status_code=status.HTTP_401_UNAUTHORIZED, detail="INVALID_OR_EXPIRED_OTP")
            otp_row.attempt_count = int(otp_row.attempt_count) + 1
            if (
                len(otp_code) != 6
                or not otp_code.isdigit()
                or not verify_otp_code_hash(otp_code, str(user.id), str(otp_row.otp_code_hash))
            ):
                await db.commit()
                raise HTTPException(status_code=status.HTTP_401_UNAUTHORIZED, detail="INVALID_OR_EXPIRED_OTP")
            otp_row.consumed_at = now

        if user is None:
            raise HTTPException(status_code=status.HTTP_404_NOT_FOUND, detail="USER_NOT_FOUND")
        user.password_hash = hash_password(new_password)
        await db.execute(update(RefreshToken).where(RefreshToken.user_id == user.id).values(is_revoked=True))
        await append_tamper_evident_audit_log(
            db, actor_user_id=user.id, patient_id=None, event_category="AUTH", event_action="PASSWORD_RESET_COMPLETED", payload_json={}
        )
        await db.commit()
        return {"reset": True}
    except RateLimitExceededError as exc:
        raise HTTPException(status_code=status.HTTP_429_TOO_MANY_REQUESTS, detail=str(exc)) from exc
    finally:
        await constant_time_pad(started)


@router.post("/auth/password/change")
async def change_authenticated_password(
    payload: dict[str, Any] = Body(default_factory=dict),
    ctx: AuthenticatedContext = Depends(get_authenticated_context),
    db: Any = Depends(get_async_db),
) -> dict[str, Any]:
    _use_live_db(db)
    c = _require_ctx(ctx)
    current_pw = str(payload.get("current_password") or "")
    new_pw = str(payload.get("new_password") or "")
    if len(new_pw) < 6 or not verify_password(current_pw, c.user.password_hash):
        raise HTTPException(status_code=status.HTTP_401_UNAUTHORIZED, detail="INVALID_CURRENT_PASSWORD")
    from sqlalchemy import update
    from app.models.orm_models import RefreshToken

    c.user.password_hash = hash_password(new_pw)
    await db.execute(update(RefreshToken).where(RefreshToken.user_id == c.user.id).values(is_revoked=True))
    await db.commit()
    return {"changed": True}


@router.get("/users/me", operation_id="getCurrentUserProfile")
async def get_current_user_profile(
    claims: dict[str, Any] | None = Depends(verify_jwt_access_token_claims),
    db: Any = Depends(get_async_db),
) -> dict[str, Any]:
    c = _require_claims(claims)
    uid_str = str(c["sub"])
    if not _use_live_db(db):
        user = ledger.users.get(uid_str)
        if user is None:
            raise HTTPException(status_code=status.HTTP_404_NOT_FOUND, detail="USER_NOT_FOUND")
        return ledger.public_user_projection(user)

    from sqlalchemy import select
    from sqlalchemy.orm import selectinload
    from app.models.orm_models import User

    uid = sanitize_uuid(uid_str, field_name="sub")
    user = (
        await db.execute(
            select(User)
            .options(selectinload(User.patient_profile), selectinload(User.caregiver_profile), selectinload(User.doctor_profile), selectinload(User.pharmacy_profile))
            .where(User.id == uid, User.deleted_at.is_(None))
        )
    ).scalar_one_or_none()
    if user is None:
        raise HTTPException(status_code=status.HTTP_404_NOT_FOUND, detail="USER_NOT_FOUND")
    return _serialize_pg_user(user)


@router.patch("/users/me", operation_id="updateCurrentUserProfile")
async def update_current_user_profile(
    payload: dict[str, Any] = Body(default_factory=dict),
    claims: dict[str, Any] | None = Depends(verify_jwt_access_token_claims),
    db: Any = Depends(get_async_db),
) -> dict[str, Any]:
    c = _require_claims(claims)
    uid_str = str(c["sub"])
    if not _use_live_db(db):
        user = ledger.users.get(uid_str)
        if user is None:
            raise HTTPException(status_code=status.HTTP_404_NOT_FOUND, detail="USER_NOT_FOUND")
        allowed = ("full_name_ar", "email", "home_address_ar", "blood_type", "preferred_locale", "chronic_conditions_ar")
        for f in allowed:
            if f in payload:
                user[f] = payload[f]
        return ledger.public_user_projection(user)

    from sqlalchemy import select
    from sqlalchemy.orm import selectinload
    from app.models.orm_models import User

    uid = sanitize_uuid(uid_str, field_name="sub")
    user = (
        await db.execute(
            select(User)
            .options(selectinload(User.patient_profile), selectinload(User.caregiver_profile), selectinload(User.doctor_profile), selectinload(User.pharmacy_profile))
            .where(User.id == uid, User.deleted_at.is_(None))
        )
    ).scalar_one_or_none()
    if user is None:
        raise HTTPException(status_code=status.HTTP_404_NOT_FOUND, detail="USER_NOT_FOUND")

    if "full_name_ar" in payload or "full_name" in payload:
        user.full_name = str(payload.get("full_name_ar") or payload.get("full_name")).strip() or user.full_name
    if "email" in payload:
        user.email = str(payload["email"]).strip().lower() or None
    if "preferred_locale" in payload:
        user.preferred_locale = str(payload["preferred_locale"])
    if "birth_year" in payload and payload["birth_year"]:
        user.birth_year = int(payload["birth_year"])
    if "avatar_url" in payload:
        user.avatar_url = str(payload["avatar_url"])
    if user.patient_profile is not None:
        p = user.patient_profile
        for attr in (
            "blood_type",
            "chronic_condition_title",
            "home_address_ar",
            "emergency_contact_name",
            "emergency_contact_relation",
            "emergency_contact_phone",
            "font_scale_mode",
            "audio_volume_mode",
        ):
            if attr in payload:
                setattr(p, attr, payload[attr])
        if "chronic_conditions_ar" in payload and isinstance(payload["chronic_conditions_ar"], list):
            p.chronic_condition_title = "، ".join(str(x) for x in payload["chronic_conditions_ar"])
    await db.commit()
    return _serialize_pg_user(user)


@router.post("/users/me/fcm-token")
async def register_fcm_device_token(
    payload: dict[str, Any] = Body(default_factory=dict),
    claims: dict[str, Any] | None = Depends(verify_jwt_access_token_claims),
    db: Any = Depends(get_async_db),
) -> dict[str, Any]:
    _use_live_db(db)
    c = _require_claims(claims)
    uid = sanitize_uuid(c["sub"], field_name="sub")
    device_id = str(payload.get("device_id") or "mobile-primary")[:120]
    platform = str(payload.get("platform") or "ANDROID").upper()
    if platform not in ("ANDROID", "IOS"):
        platform = "ANDROID"
    fcm_token = str(payload.get("fcm_token") or "").strip()
    if not fcm_token:
        raise HTTPException(status_code=status.HTTP_422_UNPROCESSABLE_ENTITY, detail="FCM_TOKEN_REQUIRED")

    from sqlalchemy import select
    from app.models.orm_models import FcmDeviceToken

    existing = (
        await db.execute(select(FcmDeviceToken).where(FcmDeviceToken.user_id == uid, FcmDeviceToken.device_id == device_id))
    ).scalar_one_or_none()
    if existing is None:
        db.add(
            FcmDeviceToken(
                user_id=uid,
                device_id=device_id,
                platform=platform,
                fcm_token=fcm_token,
                voip_apns_token=payload.get("voip_apns_token"),
            )
        )
    else:
        existing.fcm_token = fcm_token
        existing.platform = platform
        if "voip_apns_token" in payload:
            existing.voip_apns_token = payload.get("voip_apns_token")
    await db.commit()
    return {"registered": True, "device_id": device_id}


@router.delete("/users/me/erase", operation_id="eraseUserAccountPii")
async def erase_user_account_pii(
    payload: dict[str, Any] = Body(default_factory=dict),
    claims: dict[str, Any] | None = Depends(verify_jwt_access_token_claims),
    db: Any = Depends(get_async_db),
) -> dict[str, Any]:
    c = _require_claims(claims)
    uid_str = str(c["sub"])
    if not payload.get("confirm_erasure", True):
        raise HTTPException(status_code=status.HTTP_400_BAD_REQUEST, detail="CONFIRM_ERASURE_REQUIRED")
    if c.get("jti"):
        await revoke_jwt_jti_async(str(c["jti"]), ttl_seconds=3600)

    if not _use_live_db(db):
        if not ledger.scrub_user_pii(uid_str):
            raise HTTPException(status_code=status.HTTP_404_NOT_FOUND, detail="USER_NOT_FOUND")
        await ledger.append_audit_entry(
            patient_id=uid_str,
            actor_id=uid_str,
            event_category="DATA_ERASURE",
            event_action="LAW_151_2020_PII_ERASURE",
            payload_json={"erased_user_id": uid_str},
        )
        return {"erased": True, "compliance_standard": "EGYPT_LAW_151_2020", "user_id": uid_str}

    from sqlalchemy import delete, or_, select, update
    from app.models.orm_models import (
        BiometricKey,
        CareCircleLink,
        CaregiverProfile,
        DoctorProfile,
        FcmDeviceToken,
        MedicalAttachment,
        OtpVerification,
        PatientProfile,
        PharmacyProfile,
        PrescriptionOcrScan,
        RefreshToken,
        SosIncident,
        SosLocationBreadcrumb,
        User,
    )

    uid = sanitize_uuid(uid_str, field_name="sub")
    user = (await db.execute(select(User).where(User.id == uid, User.deleted_at.is_(None)))).scalar_one_or_none()
    if user is None:
        raise HTTPException(status_code=status.HTTP_404_NOT_FOUND, detail="USER_NOT_FOUND")

    s3_objects_to_purge: list[tuple[str, str]] = []
    doc_prof = (await db.execute(select(DoctorProfile).where(DoctorProfile.user_id == uid))).scalar_one_or_none()
    if doc_prof is not None and doc_prof.certificate_file_s3_key:
        s3_objects_to_purge.append((settings.minio_bucket_certificates, doc_prof.certificate_file_s3_key))
    att_keys = (
        await db.execute(select(MedicalAttachment.file_s3_key).where(MedicalAttachment.patient_id == uid))
    ).scalars().all()
    for k in att_keys:
        if k:
            s3_objects_to_purge.append((settings.minio_bucket_clinical, str(k)))
    ocr_keys = (
        await db.execute(select(PrescriptionOcrScan.image_s3_key).where(PrescriptionOcrScan.patient_id == uid))
    ).scalars().all()
    for k in ocr_keys:
        if k:
            s3_objects_to_purge.append((settings.minio_bucket_prescriptions, str(k)))
    sos_rows = (
        await db.execute(select(SosIncident).where(SosIncident.patient_id == uid))
    ).scalars().all()
    sos_ids = [s.id for s in sos_rows]
    for s in sos_rows:
        if s.recording_s3_key:
            s3_objects_to_purge.append((settings.minio_bucket_sos, str(s.recording_s3_key)))
        s.latitude = None
        s.longitude = None
        s.fallback_latitude = None
        s.fallback_longitude = None
        s.confirmed_address_ar = "REDACTED"
        s.recording_s3_key = None

    now = datetime.now(timezone.utc)
    user.full_name = f"REDACTED_{uid_str[:8]}"
    user.phone_number = f"0000{secrets.randbelow(900000) + 100000}"
    user.email = None
    user.avatar_url = None
    user.password_hash = "REDACTED"
    user.admin_totp_secret_enc = None
    user.is_active = False
    user.deleted_at = now
    await db.execute(
        update(PatientProfile)
        .where(PatientProfile.user_id == uid)
        .values(
            home_address_ar=None,
            last_known_latitude=None,
            last_known_longitude=None,
            emergency_contact_name=None,
            emergency_contact_relation=None,
            emergency_contact_phone=None,
            ble_paired_devices_json=[],
        )
    )
    await db.execute(
        update(DoctorProfile)
        .where(DoctorProfile.user_id == uid)
        .values(clinic_or_hospital_name=None, syndicate_license_number=None, certificate_file_s3_key="")
    )
    await db.execute(update(CaregiverProfile).where(CaregiverProfile.user_id == uid).values(active_selected_patient_id=None))
    await db.execute(update(PharmacyProfile).where(PharmacyProfile.user_id == uid).values(district_address_ar="REDACTED"))

    affected_links = (
        await db.execute(
            select(CareCircleLink).where(
                or_(CareCircleLink.patient_id == uid, CareCircleLink.member_id == uid),
                CareCircleLink.connection_status == "ACTIVE",
            )
        )
    ).scalars().all()
    for lnk in affected_links:
        lnk.connection_status = "REVOKED"
        lnk.revoked_at = now

    if sos_ids:
        await db.execute(delete(SosLocationBreadcrumb).where(SosLocationBreadcrumb.incident_id.in_(sos_ids)))
    await db.execute(update(RefreshToken).where(RefreshToken.user_id == uid).values(is_revoked=True))
    await db.execute(delete(OtpVerification).where(OtpVerification.user_id == uid))
    await db.execute(delete(BiometricKey).where(BiometricKey.user_id == uid))
    await db.execute(delete(FcmDeviceToken).where(FcmDeviceToken.user_id == uid))
    await append_tamper_evident_audit_log(
        db,
        actor_user_id=uid,
        patient_id=uid,
        event_category="DATA_ERASURE",
        event_action="LAW_151_2020_PII_ERASURE",
        payload_json={"erased_user_id": uid_str},
    )
    await db.commit()

    for bucket, obj_key in s3_objects_to_purge:
        try:
            await delete_object_from_s3(bucket=bucket, object_key=obj_key)
        except Exception:
            pass

    try:
        from app.sockets.realtime_hub import emit_care_link_revoked_event

        await emit_care_link_revoked_event(
            patient_id=uid_str,
            revoked_member_id=uid_str,
            link_id=uid_str,
        )
        for lnk in affected_links:
            await emit_care_link_revoked_event(
                patient_id=str(lnk.patient_id),
                revoked_member_id=str(lnk.member_id),
                link_id=str(lnk.id),
            )
    except Exception:
        pass

    return {"erased": True, "compliance_standard": "EGYPT_LAW_151_2020", "user_id": uid_str}


@router.post("/users/me/heartbeat", operation_id="recordPatientOnlineHeartbeat")
async def record_patient_online_heartbeat(
    payload: dict[str, Any] = Body(default_factory=dict),
    claims: dict[str, Any] | None = Depends(verify_jwt_access_token_claims),
    db: Any = Depends(get_async_db),
) -> dict[str, Any]:
    c = _require_claims(claims)
    uid_str = str(c["sub"])
    now = datetime.now(timezone.utc)
    if not _use_live_db(db):
        user = ledger.users.get(uid_str)
        if user is not None:
            user["last_online_at"] = now.isoformat()
        return {"recorded": True, "user_id": uid_str, "last_online_at": now.isoformat()}

    from sqlalchemy import update
    from app.models.orm_models import PatientProfile

    uid = sanitize_uuid(uid_str, field_name="sub")
    values: dict[str, Any] = {"last_online_at": now}
    if payload.get("latitude") is not None and payload.get("longitude") is not None:
        values["last_known_latitude"] = float(payload["latitude"])
        values["last_known_longitude"] = float(payload["longitude"])
    await db.execute(update(PatientProfile).where(PatientProfile.user_id == uid).values(**values))
    await db.commit()
    return {"recorded": True, "user_id": uid_str, "last_online_at": now.isoformat()}


@router.post("/doctors/me/verification-documents", operation_id="uploadDoctorSyndicateDocuments")
async def upload_doctor_syndicate_documents(
    request: Request,
    ctx: AuthenticatedContext | None = Depends(get_doctor_doc_upload_context),
    db: Any = Depends(get_async_db),
) -> dict[str, Any]:
    c = _require_ctx(ctx)
    doctor_id = str(c.user.id)
    if getattr(c.user, "role", None) != "DOCTOR":
        raise HTTPException(status_code=status.HTTP_403_FORBIDDEN, detail="DOCTOR_ROLE_REQUIRED")

    content_type = (request.headers.get("content-type") or "").lower()
    raw_bytes = b""
    specialty = "طب المسنين والأمراض الباطنية"
    syndicate_no = ""
    university = ""
    clinic_name = ""
    ext = "pdf"
    mime_type = "application/pdf"
    max_bytes = 10 * 1024 * 1024

    if "multipart/form-data" in content_type:
        form = await request.form()
        specialty = str(form.get("specialty_title") or specialty)
        syndicate_no = str(form.get("syndicate_license_number") or "")
        university = str(form.get("university_graduation") or "")
        clinic_name = str(form.get("clinic_or_hospital_name") or "")
        file_obj = form.get("certificate_file") or form.get("file")
        if hasattr(file_obj, "read"):
            raw_bytes = await file_obj.read(max_bytes + 1)
            fname = str(getattr(file_obj, "filename", "certificate.pdf") or "certificate.pdf").lower()
            if fname.endswith(".png"):
                ext, mime_type = "png", "image/png"
            elif fname.endswith((".jpg", ".jpeg")):
                ext, mime_type = "jpg", "image/jpeg"
        elif isinstance(file_obj, str) and file_obj.strip():
            try:
                raw_bytes = base64.b64decode(file_obj.strip(), validate=True)
            except Exception as exc:
                raise HTTPException(status_code=status.HTTP_422_UNPROCESSABLE_ENTITY, detail="INVALID_BASE64_PAYLOAD") from exc
    else:
        try:
            body = await request.json()
        except Exception:
            body = {}
        specialty = str(body.get("specialty_title") or specialty)
        syndicate_no = str(body.get("syndicate_license_number") or "")
        university = str(body.get("university_graduation") or "")
        clinic_name = str(body.get("clinic_or_hospital_name") or "")
        if body.get("certificate_base64"):
            try:
                raw_bytes = base64.b64decode(str(body["certificate_base64"]).strip(), validate=True)
            except Exception as exc:
                raise HTTPException(status_code=status.HTTP_422_UNPROCESSABLE_ENTITY, detail="INVALID_BASE64_PAYLOAD") from exc
            if str(body.get("mime_type", "")).startswith("image/png"):
                ext, mime_type = "png", "image/png"
            elif str(body.get("mime_type", "")).startswith("image/jpeg"):
                ext, mime_type = "jpg", "image/jpeg"

    if not raw_bytes:
        raise HTTPException(status_code=status.HTTP_422_UNPROCESSABLE_ENTITY, detail="CERTIFICATE_FILE_REQUIRED")
    if len(raw_bytes) > max_bytes:
        raise HTTPException(status_code=status.HTTP_422_UNPROCESSABLE_ENTITY, detail="CERTIFICATE_EXCEEDS_10MB_LIMIT")
    if not (raw_bytes.startswith(b"%PDF") or raw_bytes.startswith(b"\x89PNG\r\n\x1a\n") or raw_bytes.startswith(b"\xff\xd8\xff")):
        raise HTTPException(
            status_code=status.HTTP_422_UNPROCESSABLE_ENTITY,
            detail="INVALID_FILE_MAGIC_BYTES_ONLY_PDF_PNG_JPG_ALLOWED",
        )

    s3_key = f"syndicate-certs/{doctor_id}/certificate_{int(time.time())}.{ext}"
    await upload_bytes_to_s3(
        bucket=settings.minio_bucket_certificates,
        object_key=s3_key,
        data=raw_bytes,
        content_type=mime_type,
    )

    if not _use_live_db(db):
        ledger.pending_doctors[doctor_id] = {
            "doctor_id": doctor_id,
            "full_name_ar": str((ledger.users.get(doctor_id) or {}).get("full_name_ar") or ""),
            "specialty_title": specialty,
            "syndicate_license_number": syndicate_no,
            "verification_status": "PENDING_AUDIT",
            "certificate_file_s3_key": s3_key,
        }
        return {
            "uploaded": True,
            "doctor_id": doctor_id,
            "verification_status": "PENDING_AUDIT",
            "certificate_file_s3_key": s3_key,
            "presigned_preview_url": generate_presigned_get_url(bucket=settings.minio_bucket_certificates, object_key=s3_key),
        }

    from sqlalchemy import select
    from app.models.orm_models import DoctorProfile

    doc_uuid = sanitize_uuid(doctor_id, field_name="doctor_id")
    doc_prof = (await db.execute(select(DoctorProfile).where(DoctorProfile.user_id == doc_uuid))).scalar_one_or_none()
    if doc_prof is None:
        doc_prof = DoctorProfile(
            user_id=doc_uuid,
            specialty_title=specialty,
            university_graduation=university or "كلية الطب",
            clinic_or_hospital_name=clinic_name or None,
            syndicate_license_number=syndicate_no or None,
            certificate_file_s3_key=s3_key,
            certificate_file_size_bytes=len(raw_bytes),
            verification_status="PENDING_AUDIT",
        )
        db.add(doc_prof)
    else:
        doc_prof.specialty_title = specialty
        if university:
            doc_prof.university_graduation = university
        if clinic_name:
            doc_prof.clinic_or_hospital_name = clinic_name
        if syndicate_no:
            doc_prof.syndicate_license_number = syndicate_no
        doc_prof.certificate_file_s3_key = s3_key
        doc_prof.certificate_file_size_bytes = len(raw_bytes)
        doc_prof.verification_status = "PENDING_AUDIT"
    await append_tamper_evident_audit_log(
        db, actor_user_id=doc_uuid, patient_id=None, event_category="ADMIN_AUDIT", event_action="DOCTOR_CERTIFICATE_UPLOADED", payload_json={"s3_key": s3_key}
    )
    await db.commit()
    return {
        "uploaded": True,
        "doctor_id": doctor_id,
        "verification_status": "PENDING_AUDIT",
        "certificate_file_s3_key": s3_key,
        "presigned_preview_url": generate_presigned_get_url(bucket=settings.minio_bucket_certificates, object_key=s3_key),
    }


@router.get("/doctors/me/clinic-settings", operation_id="getDoctorClinicSettings")
async def get_doctor_clinic_settings(
    ctx: AuthenticatedContext | None = Depends(get_authenticated_context),
    db: Any = Depends(get_async_db),
) -> dict[str, Any]:
    c = _require_ctx(ctx)
    if getattr(c.user, "role", None) != "DOCTOR":
        raise HTTPException(status_code=status.HTTP_403_FORBIDDEN, detail="DOCTOR_ROLE_REQUIRED")
    if not _use_live_db(db):
        doc = ledger.users.get(str(c.user.id)) or {}
        return ledger.public_user_projection(doc)
    return _serialize_pg_user(c.user)


@router.patch("/doctors/me/clinic-settings", operation_id="updateDoctorClinicSettings")
async def update_doctor_clinic_settings(
    payload: dict[str, Any] = Body(default_factory=dict),
    ctx: AuthenticatedContext | None = Depends(get_authenticated_context),
    db: Any = Depends(get_async_db),
) -> dict[str, Any]:
    c = _require_ctx(ctx)
    if getattr(c.user, "role", None) != "DOCTOR":
        raise HTTPException(status_code=status.HTTP_403_FORBIDDEN, detail="DOCTOR_ROLE_REQUIRED")
    if not _use_live_db(db):
        doc = ledger.users.get(str(c.user.id))
        if doc is None:
            raise HTTPException(status_code=status.HTTP_404_NOT_FOUND, detail="DOCTOR_NOT_FOUND")
        for f in ("specialty_title", "clinic_name_ar", "is_available_for_urgent_sos", "backup_doctor_id"):
            if f in payload:
                doc[f] = payload[f]
        return ledger.public_user_projection(doc)

    doc_prof = c.user.doctor_profile
    if doc_prof is None:
        raise HTTPException(status_code=status.HTTP_404_NOT_FOUND, detail="DOCTOR_PROFILE_NOT_FOUND")
    if "specialty_title" in payload:
        doc_prof.specialty_title = str(payload["specialty_title"])
    if "clinic_name_ar" in payload or "clinic_or_hospital_name" in payload:
        doc_prof.clinic_or_hospital_name = str(payload.get("clinic_or_hospital_name") or payload.get("clinic_name_ar"))
    if "is_available_for_urgent_sos" in payload:
        doc_prof.is_available_for_urgent_sos = bool(payload["is_available_for_urgent_sos"])
    if "backup_doctor_id" in payload and payload["backup_doctor_id"]:
        doc_prof.backup_doctor_id = sanitize_uuid(payload["backup_doctor_id"], field_name="backup_doctor_id")
    await db.commit()
    return _serialize_pg_user(c.user)
