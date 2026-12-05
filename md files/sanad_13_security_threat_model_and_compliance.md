# نموذج تحليل التهديدات الأمنية، التحكم بالصلاحيات (`ABAC`)، تأمين `Socket.IO` متعدد العمال، وسلسلة التدقيق الجنائي (`SANAD Security Architecture v2.5.0-Audited`)

**اسم النظام:** سَنَد — معك في كل خطوة (`SANAD Smart Healthcare & Emergency Response System v2.5.0-Audited`)  
**الإطار القانوني والأمني:** قانون حماية البيانات الشخصية المصري (**قانون رقم 151 لسنة 2020**) + ضوابط **HIPAA Security Rule** + نموذج **STRIDE**.

## 1. تحليل التهديدات الأمنية الكامل بنموذج `STRIDE` والضوابط المطبقة فعلياً

| فئة التهديد (`STRIDE`) | سيناريو الهجوم المحتمل | الضابط الهندسي المضاد المطبق في الكود |
| :--- | :--- | :--- |
| **1. انتحال الهوية (`Spoofing`)** | ادعاء صفة طبيب معتمد، إعادة استخدام تحدي بصمة (`Replay Attack`)، أو تنفيذ إجراء حساس بدون `2FA` | • قفل مسارات الطبيب حتى `verification_status == 'APPROVED'`.<br>• طلب تحدي البصمة عبر `POST /api/v1/auth/biometric/challenge` مع استهلاك ذري في Redis بأمر `GETDEL` خلال 60 ثانية.<br>• فحص برمجي صريح لـ `amr: ["pwd", "totp"]` داخل الـ `JWT` لجميع مسارات `ADMIN` والعمليات السريرية الحساسة للطبيب (`require_totp_2fa=True`). |
| **2. التلاعب بالبيانات (`Tampering`)** | تعديل سجل التدقيق `audit_logs` أو كسر سلسلة الهاش بعمليات متزامنة | • سلسلة هاش معزولة لكل مسار (`stream_key`) محمية بقفل `pg_advisory_xact_lock(hashtext(stream_key))` يُنفذ **قبل** قراءة `curr_hash`، وفهرس فريد `uq_audit_logs_stream_prev_hash` ومشغل `trg_prevent_audit_log_mutation`.<br>• حماية `X-Idempotency-Key` + `GREATEST(0, remaining_stock_units - qty)` + مشغل `trg_dose_logs_state_machine`. |
| **3. الإنكار (`Repudiation`)** | إنكار تأكيد جرعة أو تعديل خطة علاجية أو موافقة تسجيل مكالمة طارئة | • حفظ `confirmed_by_user_id` و`confirmed_via` و`recording_consent_acknowledged` في `dose_logs` و`sos_incidents` و`audit_logs`. |
| **4. إفشاء المعلومات (`Information Disclosure`)** | استغلال `notify-caregiver` لكشف بيانات العائلة أو استمرار تنصت عضو ملغى ربطه على `Socket.IO` | • استجابة عامة بزمن ثابت (`250ms`, Zero PII) في `POST /api/v1/auth/forgot-password/notify-caregiver`.<br>• تتبع كافة جلسات المستخدم (`SIDs`) في Redis مع طرد لحظي عبر `AsyncRedisManager` في جميع عمال `Uvicorn` الأربعة فور إلغاء الربط. |
| **5. حجب الخدمة (`DoS / SMS Pumping`)** | استنزاف رصيد رسائل الـ `OTP` أو `notify-caregiver` | • نافذة متدحرجة في `Redis ZSET` (`3 OTP/hour`)، وطلب `notify-caregiver` واحد كل 10 دقائق يُرسل عبر `FCM Push` أولاً. |
| **6. تصعيد الصلاحيات (`Elevation of Privilege`)** | محاولة وصول `IDOR` لمريض آخر أو استخدام صلاحية فرعية معطلة | • حارس `RequireCareCirclePermission` غير المتزامن بـ `SQLAlchemy 2.0 selectinload` مع قاموس توحيد أسماء الصلاحيات (`ABAC_FLAG_ALIASES`) وفحص الصلاحية الفرعية الدقيقة. |

## 2. كود حارس الصلاحيات `ABAC` + فحص `2FA TOTP` الفعلي (`sanad_backend_api/app/core/security.py`)

```python
# sanad_backend_api/app/core/security.py
from dataclasses import dataclass
from fastapi import Depends, Header, HTTPException, status
from sqlalchemy import select
from sqlalchemy.ext.asyncio import AsyncSession
from sqlalchemy.orm import selectinload
from app.models.care_circle_models import CareCircleLink
from app.models.user_models import User

# توحيد أسماء أعمدة قاعدة البيانات [TABLE 06] مع الأسماء المختصرة في الـ API
ABAC_FLAG_ALIASES: dict[str, str] = {
    "can_receive_med_alerts": "can_receive_med_alerts",
    "receive_missed_dose_alerts": "can_receive_med_alerts",
    "can_view_daily_vitals": "can_view_daily_vitals",
    "can_view_vitals": "can_view_daily_vitals",
    "can_receive_sos_alerts": "can_receive_sos_alerts",
    "can_view_location": "can_receive_sos_alerts",
    "can_edit_med_schedule": "can_edit_med_schedule",
    "can_edit_meds": "can_edit_med_schedule",
}

@dataclass
class AuthenticatedContext:
    user: User
    token_claims: dict

async def get_authenticated_context(
    token_claims: dict = Depends(verify_jwt_access_token_claims),
    db: AsyncSession = Depends(get_async_db),
) -> AuthenticatedContext:
    """جلب المستخدم مع ملفاته المهنية مسبقاً (Eager Loading) مع الاحتفاظ بـ JWT Claims للتحقق من amr/2FA"""
    stmt = (
        select(User)
        .options(
            selectinload(User.doctor_profile),
            selectinload(User.caregiver_profile),
            selectinload(User.pharmacy_profile),
        )
        .where(User.id == token_claims["sub"], User.deleted_at.is_(None), User.is_active.is_(True))
    )
    user = (await db.execute(stmt)).scalar_one_or_none()
    if not user:
        raise HTTPException(status_code=status.HTTP_401_UNAUTHORIZED, detail="UNAUTHORIZED_USER")
    return AuthenticatedContext(user=user, token_claims=token_claims)

class RequireCareCirclePermission:
    def __init__(
        self,
        required_flag: str | None = None,
        allow_admin: bool = False,
        allow_pharmacy: bool = False,
        require_totp_2fa: bool = False,
    ):
        self.required_flag = ABAC_FLAG_ALIASES.get(required_flag, required_flag) if required_flag else None
        self.allow_admin = allow_admin
        self.allow_pharmacy = allow_pharmacy
        self.require_totp_2fa = require_totp_2fa

    async def __call__(
        self,
        x_active_patient_id: str | None = Header(default=None),
        ctx: AuthenticatedContext = Depends(get_authenticated_context),
        db: AsyncSession = Depends(get_async_db),
    ) -> str:
        current_user = ctx.user
        claims = ctx.token_claims

        # 1. مدير النظام (ADMIN): تحقق إلزامي من TOTP 2FA داخل JWT amr
        if current_user.role == "ADMIN":
            if not self.allow_admin:
                raise HTTPException(status_code=status.HTTP_403_FORBIDDEN, detail="ADMIN_NOT_PERMITTED_ON_CLINICAL_ROUTE")
            if not current_user.admin_totp_secret_enc or "totp" not in claims.get("amr", []):
                raise HTTPException(status_code=status.HTTP_403_FORBIDDEN, detail="ADMIN_TOTP_2FA_REQUIRED")
            return x_active_patient_id or str(current_user.id)

        # 2. الصيدلية المعتمدة (PHARMACY)
        if current_user.role == "PHARMACY":
            if not self.allow_pharmacy or not current_user.pharmacy_profile or current_user.pharmacy_profile.verification_status != "APPROVED":
                raise HTTPException(status_code=status.HTTP_403_FORBIDDEN, detail="PHARMACY_NOT_AUTHORIZED")
            return x_active_patient_id or str(current_user.id)

        # 3. المريض نفسه
        if current_user.role == "PATIENT":
            if x_active_patient_id and x_active_patient_id != str(current_user.id):
                raise HTTPException(status_code=status.HTTP_403_FORBIDDEN, detail="PATIENT_CANNOT_ACCESS_OTHER_PATIENT")
            return str(current_user.id)

        # 4. الطبيب: التحقق من اعتماد شهادة النقابة + TOTP 2FA للعمليات السريرية الحساسة (DDI Override / Clinical Notes)
        if current_user.role == "DOCTOR":
            if current_user.doctor_profile is None or current_user.doctor_profile.verification_status != "APPROVED":
                raise HTTPException(
                    status_code=status.HTTP_403_FORBIDDEN,
                    detail="DOCTOR_PENDING_SYNDICATE_AUDIT: حسابك قيد مراجعة وتدقيق المؤهل العلمي",
                )
            if self.require_totp_2fa and (not current_user.admin_totp_secret_enc or "totp" not in claims.get("amr", [])):
                raise HTTPException(status_code=status.HTTP_403_FORBIDDEN, detail="DOCTOR_TOTP_2FA_REQUIRED")

        # 5. المرافق أو الطبيب المعتمد: التحقق من الرابط النشط والصلاحية الفرعية الموحدة
        if not x_active_patient_id:
            raise HTTPException(status_code=status.HTTP_400_BAD_REQUEST, detail="MISSING_ACTIVE_PATIENT_ID_HEADER")

        stmt = select(CareCircleLink).where(
            CareCircleLink.patient_id == x_active_patient_id,
            CareCircleLink.member_id == current_user.id,
            CareCircleLink.connection_status == "ACTIVE",
        )
        link = (await db.execute(stmt)).scalar_one_or_none()
        if not link:
            raise HTTPException(status_code=status.HTTP_403_FORBIDDEN, detail="FORBIDDEN_ABAC_NO_ACTIVE_LINK")

        if self.required_flag and not getattr(link, self.required_flag, False):
            raise HTTPException(
                status_code=status.HTTP_403_FORBIDDEN,
                detail=f"FORBIDDEN_ABAC_PERMISSION: تفتقر لصلاحية ({self.required_flag})",
            )
        return x_active_patient_id
```

## 3. تأمين `Socket.IO` متعدد العمال والطرد الفوري عبر `AsyncRedisManager` و`SIDs` (`realtime_hub.py`)

```python
# sanad_backend_api/app/sockets/realtime_hub.py
import socketio
from redis.asyncio import Redis
from app.core.config import settings
from app.core.security import decode_and_verify_jwt, check_active_care_circle_link

redis_mgr = socketio.AsyncRedisManager(settings.REDIS_URL)
redis_client = Redis.from_url(settings.REDIS_URL, decode_responses=True)

sio = socketio.AsyncServer(
    async_mode="asgi",
    client_manager=redis_mgr,
    cors_allowed_origins=settings.CORS_ALLOWED_ORIGINS,
)

@sio.event
async def connect(sid, environ, auth):
    if not auth or "token" not in auth:
        raise socketio.exceptions.ConnectionRefusedError("MISSING_JWT_TOKEN")
    claims = await decode_and_verify_jwt(auth["token"])
    user_id = claims["sub"]
    await sio.save_session(sid, {"user_id": user_id, "role": claims["role"]})
    await sio.enter_room(sid, f"user:{user_id}")
    await redis_client.sadd(f"sio:user_sids:{user_id}", sid)
    await redis_client.expire(f"sio:user_sids:{user_id}", 86400)

@sio.event
async def disconnect(sid):
    session = await sio.get_session(sid)
    if session and "user_id" in session:
        await redis_client.srem(f"sio:user_sids:{session['user_id']}", sid)

@sio.event
async def join_patient_telemetry_room(sid, data):
    session = await sio.get_session(sid)
    patient_id = data.get("patient_id")
    if not await check_active_care_circle_link(session["user_id"], session["role"], patient_id):
        await sio.emit("error", {"code": "FORBIDDEN_ROOM_JOIN"}, to=sid)
        return
    await sio.enter_room(sid, f"patient_stream:{patient_id}")

async def revoke_member_realtime_access(patient_id: str, revoked_member_id: str):
    """طرد لحظي لكافة جلسات (SIDs) العضو الملغى عبر جميع عمال Uvicorn الأربعة"""
    await sio.emit(
        "session:care_link_revoked",
        {"patient_id": patient_id, "message_ar": "قام المريض بإلغاء ربط الحساب وإيقاف مشاركة البيانات"},
        room=f"user:{revoked_member_id}",
    )
    active_sids = await redis_client.smembers(f"sio:user_sids:{revoked_member_id}")
    for sid in active_sids:
        await sio.leave_room(sid, f"patient_stream:{patient_id}")
```

## 4. الكود التنفيذي لسلسلة التدقيق الجنائي غير القابلة للتفرع (`audit_chain_service.py`)

يضمن هذا الكود أخذ القفل الاستشاري `pg_advisory_xact_lock(hashtext(stream_key))` **قبل** قراءة آخر `curr_hash` داخل المعاملة (`READ COMMITTED`)، وهو متطابق 100% مع جدول `[TABLE 35] audit_logs` في `SANAD_10` واختبار التزامن في `SANAD_16`:

```python
# sanad_backend_api/app/services/audit_chain_service.py
import hashlib
import json
import uuid
from sqlalchemy import text
from sqlalchemy.ext.asyncio import AsyncSession

GENESIS_HASH = "GENESIS_HASH_0000000000000000000000000000000000000000000000000000"

async def append_tamper_evident_audit_log(
    db: AsyncSession,
    actor_user_id: uuid.UUID | None,
    patient_id: uuid.UUID | None,
    event_category: str,
    event_action: str,
    payload_json: dict,
    ip_address: str | None = None,
) -> str:
    """
    يدرج سجلاً جنائياً محمياً بسلسلة SHA-256 لكل مسار (stream_key) بدون تفرع تحت التزامن العالي.
    """
    stream_key = f"PATIENT:{patient_id}" if patient_id else "SYSTEM"

    # 1. أخذ قفل استشاري على مستوى المعاملة لهذا المريض فقط قبل قراءة آخر هاش (يمنع Forking دون قفل الجدول)
    await db.execute(text("SELECT pg_advisory_xact_lock(hashtext(:sk))"), {"sk": stream_key})

    # 2. قراءة آخر curr_hash بعد اكتساب القفل مباشرة
    row = (
        await db.execute(
            text("SELECT curr_hash FROM audit_logs WHERE stream_key = :sk ORDER BY id DESC LIMIT 1"),
            {"sk": stream_key},
        )
    ).fetchone()
    prev_hash = row[0] if row else GENESIS_HASH

    # 3. حساب curr_hash الجديد بشكل حتمي (Canonical JSON)
    canonical_payload = json.dumps(payload_json, sort_keys=True, ensure_ascii=False)
    digest_input = f"{stream_key}|{actor_user_id}|{patient_id}|{event_category}|{event_action}|{canonical_payload}|{prev_hash}"
    curr_hash = hashlib.sha256(digest_input.encode("utf-8")).hexdigest()

    # 4. الإدراج المحمي بالفهرس الفريد uq_audit_logs_stream_prev_hash والتريجر trg_prevent_audit_log_mutation
    await db.execute(
        text(
            """
            INSERT INTO audit_logs (
                stream_key, actor_user_id, patient_id, event_category,
                event_action, payload_json, ip_address, prev_hash, curr_hash
            )
            VALUES (
                :sk, :actor_id, :pat_id, :cat,
                :act, CAST(:payload AS jsonb), :ip, :prev_h, :curr_h
            )
            """
        ),
        {
            "sk": stream_key,
            "actor_id": str(actor_user_id) if actor_user_id else None,
            "pat_id": str(patient_id) if patient_id else None,
            "cat": event_category,
            "act": event_action,
            "payload": canonical_payload,
            "ip": ip_address,
            "prev_h": prev_hash,
            "curr_h": curr_hash,
        },
    )
    return curr_hash
```

## 5. سياسة الامتثال للقانون المصري رقم 151 لسنة 2020 (`Right to Erasure vs. 5-Year Clinical Archival`)

عند استدعاء المريض لنقطة `DELETE /api/v1/users/me/erase` (`Op 15` في `SANAD_11` — شاشة 12) بعد إعادة التحقق (`Re-Authentication`):
* **المحو الفوري لبيانات الهوية (`Immediate PII Scrubbing`):** تصفير وتعمية الاسم والهاتف والبريد والصورة وجهات الاتصال في `users` و`patient_profiles`، مع إبطال كافة `refresh_tokens` و`biometric_keys` و`fcm_device_tokens` ووضع `deleted_at = NOW()`.
* **الأرشفة المعماة لمدة 5 سنوات (`Pseudonymized Clinical Archival`):** بقاء السجلات السريرية و`audit_logs` و`sos_incidents` مرتبطة بمعرف `UUID` غير قابل للربط بالهوية، ونقل تسجيلات الطوارئ إلى أرشفة باردة مشفرة (`S3 Glacier Deep Archive SSE-KMS`) تُحذف آلياً بعد 5 سنوات.
