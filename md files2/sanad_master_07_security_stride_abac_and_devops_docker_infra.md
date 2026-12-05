# الدليل الموحد للأمن السيبراني (`STRIDE & Law 151/2020`) والبنية التحتية السحابية (`Docker Compose, Nginx, LiveKit, Egress & CI/CD`) (`SANAD Master 07: Security Architecture, ABAC, Audit Chain & DevOps Infrastructure v2.5.0-Audited`)

**نطاق الملف المدمج (100% بدون أي اختصار):** يجمع هذا الملف المرجعي الواحد كلاً من: **(1) نموذج تهديدات `STRIDE`، وكود حارس `RequireCareCirclePermission` (`ABAC + TOTP 2FA`)، وكود `realtime_hub.py`، وكود سلسلة التدقيق `audit_chain_service.py`، والامتثال للقانون المصري 151/2020** + **(2) ملف `docker-compose.yml` (12 خدمة و3 شبكات معزولة)، وملفات `nginx.conf` و`livekit.yaml` و`egress.yaml` و`.env.example`، وسكربت البذر `seed_egyptian_drugs_and_atc.py`، وخط أنابيب `ci_cd_pipeline.yml`، ودراسة التكلفة السحابية**.

# الجزء 1 (الأمن السيبراني STRIDE وحارس ABAC وسلسلة التدقيق والقانون 151/2020): نموذج تحليل التهديدات الأمنية، التحكم بالصلاحيات (`ABAC`)، تأمين `Socket.IO` متعدد العمال، وسلسلة التدقيق الجنائي (`SANAD Security Architecture v2.5.0-Audited`)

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

# الجزء 2 (البنية التحتية Docker Compose وNginx وLiveKit وسكربت البذر وCI/CD): دليل البنية التحتية والحاويات والتشغيل السحابي لمشروع سَنَد (`SANAD DevOps, Docker Compose, Nginx, LiveKit & Egress Architecture v2.5.0-Audited`)

**اسم المشروع:** سَنَد — معك في كل خطوة (`SANAD Healthcare Platform v2.5.0-Audited`)  
**الإصدار المعماري:** `v2.5.0-Audited`  
**الهدف الهندسي:** توفير بنية تحتية إنتاجية معزولة شبكياً (`3-Tier Docker Networks: edge_net, app_net, data_net`)، خالية من سباقات تهجير قاعدة البيانات (`Dedicated sanad-db-migrate Init Container`)، ومزودة بحاوية تسجيل الطوارئ الفعلية (`sanad-livekit-egress`) وملفات الإعداد الكاملة (`docker-compose.yml`, `nginx.conf`, `livekit.yaml`, `egress.yaml`, `.env.example`).

## 1. المشاكل الحقيقية في الأنظمة الموزعة التي يحلها هذا الملف (`Real-World DevOps Fixes`)

| # | المشكلة الهندسية في البيئات الحقيقية | لماذا تحدث فعلياً في أنظمة Linux / Docker؟ | الحل المعماري المنفذ في `v2.5.0-Audited` |
| :--- | :--- | :--- | :--- |
| **1** | **سباق التهجير عند الإقلاع (`Alembic Migration Race Condition`)** | إذا تم وضع `alembic upgrade head` داخل أمر تشغيل `sanad-api` مع `--workers 4` أو عدة نسخ، يتسابق العمال على جدول `alembic_version` وعمل `DDL Locks` متزامنة تفشل الإقلاع | فصل التهجير في حاوية تمهيدية مستقلة `sanad-db-migrate`، وجعل `sanad-api` و`sanad-celery-worker` يعتمدون عليها بشرط `condition: service_completed_successfully` |
| **2** | **غياب محرك تسجيل مكالمات الطوارئ (`Missing LiveKit Egress Service`)** | خادم `livekit-server` الأساسي يوجه حزم `WebRTC SFU` فقط ولا يملك `Headless Chromium / GStreamer` لتسجيل الصوت ورفعه إلى `MinIO S3`؛ استدعاء `StartRoomCompositeEgress` بدونه يفشل بـ `503 Egress Unavailable` | إضافة حاوية `sanad-livekit-egress` (`livekit/egress:v1.8.4`) مع `SYS_ADMIN` ومشاركة `redis` و`minio` وملف `infra/livekit/egress.yaml` |
| **3** | **انكشاف منافذ قاعدة البيانات وRedis على المضيف (`Host Port Exposure`)** | ربط `ports: ["5432:5432"]` في `docker-compose.yml` يتجاوز جدار الحماية `UFW` في لينكس (لأن Docker يعدل `iptables` مباشرة) ويعرض قاعدة البيانات الطبية للخارج | إزالة `ports:` من `postgres` و`redis` و`minio`، ووضعها في شبكة داخلية معزولة `data_net` بخاصية `internal: true` |
| **4** | **تضارب ذاكرة الكارت الرسومي (`GPU VRAM Contention`)** | تشغيل `vLLM` و`Faster-Whisper` بدون سقف ذاكرة صارم يؤدي لاستحواذ `vLLM` على 90% من الـ VRAM وفشل حاوية الصوت بـ `CUDA OOM` | ضبط `--gpu-memory-utilization 0.55` في حاوية `sanad-vllm-ocr` وتخصيص `4.1 GB` لحاوية `sanad-ai-engine` على كارت `NVIDIA L4 (24GB)` |

## 2. ملف `docker-compose.yml` الإنتاجي الكامل (12 خدمة متكاملة + 3 شبكات معزولة)

```yaml
name: sanad-healthcare-prod

services:
  # ---------------------------------------------------------------------------
  # 1. PostgreSQL 16 Relational Database (35 Tables + Advisory Lock Audit Chain)
  # ---------------------------------------------------------------------------
  sanad-postgres:
    image: postgres:16.4-alpine
    container_name: sanad-postgres
    restart: unless-stopped
    environment:
      POSTGRES_DB: ${POSTGRES_DB:-sanad_prod}
      POSTGRES_USER: ${POSTGRES_USER:-sanad_app}
      POSTGRES_PASSWORD: ${POSTGRES_PASSWORD:?POSTGRES_PASSWORD is required}
      PGDATA: /var/lib/postgresql/data/pgdata
    volumes:
      - pg_data:/var/lib/postgresql/data
    networks:
      - data_net
    healthcheck:
      test: ["CMD-SHELL", "pg_isready -U ${POSTGRES_USER:-sanad_app} -d ${POSTGRES_DB:-sanad_prod}"]
      interval: 5s
      timeout: 5s
      retries: 10

  # ---------------------------------------------------------------------------
  # 2. Redis 7.4 (Socket.IO AsyncRedisManager + Biometric GETDEL + Celery Broker)
  # ---------------------------------------------------------------------------
  sanad-redis:
    image: redis:7.4-alpine
    container_name: sanad-redis
    restart: unless-stopped
    command: >
      redis-server
      --requirepass ${REDIS_PASSWORD:?REDIS_PASSWORD is required}
      --appendonly yes
      --maxmemory 2gb
      --maxmemory-policy volatile-lru
    volumes:
      - redis_data:/data
    networks:
      - data_net
      - app_net
    healthcheck:
      test: ["CMD", "redis-cli", "-a", "${REDIS_PASSWORD}", "ping"]
      interval: 5s
      timeout: 3s
      retries: 10

  # ---------------------------------------------------------------------------
  # 3. MinIO S3-Compatible Encrypted Object Storage (Prescriptions & SOS Audio)
  # ---------------------------------------------------------------------------
  sanad-minio:
    image: minio/minio:RELEASE.2024-10-13T13-34-11Z
    container_name: sanad-minio
    restart: unless-stopped
    command: server /data --console-address ":9001"
    environment:
      MINIO_ROOT_USER: ${MINIO_ROOT_USER:?MINIO_ROOT_USER is required}
      MINIO_ROOT_PASSWORD: ${MINIO_ROOT_PASSWORD:?MINIO_ROOT_PASSWORD is required}
    volumes:
      - minio_data:/data
    networks:
      - data_net
      - app_net
    healthcheck:
      test: ["CMD", "mc", "ready", "local"]
      interval: 10s
      timeout: 5s
      retries: 5

  # ---------------------------------------------------------------------------
  # 4. Dedicated Database Migration Init Container (Zero Race Condition)
  # ---------------------------------------------------------------------------
  sanad-db-migrate:
    build:
      context: ./sanad_backend_api
      dockerfile: Dockerfile
    container_name: sanad-db-migrate
    restart: "no"
    command: ["alembic", "upgrade", "head"]
    env_file: .env
    depends_on:
      sanad-postgres:
        condition: service_healthy
    networks:
      - data_net

  # ---------------------------------------------------------------------------
  # 5. FastAPI Core Backend (4 Uvicorn Workers + AsyncRedisManager Socket.IO)
  # ---------------------------------------------------------------------------
  sanad-api:
    build:
      context: ./sanad_backend_api
      dockerfile: Dockerfile
    container_name: sanad-api
    restart: unless-stopped
    command: >
      uvicorn app.main:app
      --host 0.0.0.0
      --port 8000
      --workers 4
      --proxy-headers
      --forwarded-allow-ips="*"
    env_file: .env
    depends_on:
      sanad-db-migrate:
        condition: service_completed_successfully
      sanad-redis:
        condition: service_healthy
      sanad-minio:
        condition: service_healthy
    networks:
      - edge_net
      - app_net
      - data_net
    healthcheck:
      test: ["CMD", "curl", "-f", "http://localhost:8000/api/v1/health/live"]
      interval: 10s
      timeout: 5s
      retries: 5

  # ---------------------------------------------------------------------------
  # 6. Celery Worker (Missed-Dose Escalation & SOS Timeout Escalation)
  # ---------------------------------------------------------------------------
  sanad-celery-worker:
    build:
      context: ./sanad_backend_api
      dockerfile: Dockerfile
    container_name: sanad-celery-worker
    restart: unless-stopped
    command: >
      celery -A app.workers.celery_app worker
      --loglevel=info
      --concurrency=4
      -Q sos_priority,dose_escalation,default
    env_file: .env
    depends_on:
      sanad-db-migrate:
        condition: service_completed_successfully
      sanad-redis:
        condition: service_healthy
    networks:
      - app_net
      - data_net

  # ---------------------------------------------------------------------------
  # 7. Celery Beat Scheduler (Periodic Stock Audit & Partition Maintenance)
  # ---------------------------------------------------------------------------
  sanad-celery-beat:
    build:
      context: ./sanad_backend_api
      dockerfile: Dockerfile
    container_name: sanad-celery-beat
    restart: unless-stopped
    command: celery -A app.workers.celery_app beat --loglevel=info
    env_file: .env
    depends_on:
      sanad-db-migrate:
        condition: service_completed_successfully
      sanad-redis:
        condition: service_healthy
    networks:
      - app_net
      - data_net

  # ---------------------------------------------------------------------------
  # 8. vLLM Prescription OCR Engine (Qwen2-VL-7B-Instruct-AWQ — 55% L4 VRAM)
  # ---------------------------------------------------------------------------
  sanad-vllm-ocr:
    image: vllm/vllm-openai:v0.6.3.post1
    container_name: sanad-vllm-ocr
    restart: unless-stopped
    command: >
      --model Qwen/Qwen2-VL-7B-Instruct-AWQ
      --quantization awq
      --dtype half
      --max-model-len 4096
      --gpu-memory-utilization 0.55
      --limit-mm-per-prompt image=1
      --port 8081
    deploy:
      resources:
        reservations:
          devices:
            - driver: nvidia
              count: 1
              capabilities: [gpu]
    networks:
      - app_net

  # ---------------------------------------------------------------------------
  # 9. Voice AI & RapidFuzz Engine (Faster-Whisper + JointMARBERT — 4.1GB VRAM)
  # ---------------------------------------------------------------------------
  sanad-ai-engine:
    build:
      context: ./sanad_ai_engine
      dockerfile: Dockerfile
    container_name: sanad-ai-engine
    restart: unless-stopped
    command: >
      uvicorn app.main:app
      --host 0.0.0.0
      --port 8082
      --workers 1
    env_file: .env
    deploy:
      resources:
        reservations:
          devices:
            - driver: nvidia
              count: 1
              capabilities: [gpu]
    depends_on:
      - sanad-vllm-ocr
    networks:
      - app_net
    healthcheck:
      test: ["CMD", "curl", "-f", "http://localhost:8082/health"]
      interval: 15s
      timeout: 5s
      retries: 5

  # ---------------------------------------------------------------------------
  # 10. LiveKit WebRTC SFU + Built-in TURN Server (Emergency Level-2 Rooms)
  # ---------------------------------------------------------------------------
  sanad-livekit:
    image: livekit/livekit-server:v1.7.2
    container_name: sanad-livekit
    restart: unless-stopped
    command: --config /etc/livekit.yaml
    ports:
      - "7880:7880"
      - "7881:7881"
      - "3478:3478/udp"
      - "5349:5349/tcp"
      - "50000-50100:50000-50100/udp"
    volumes:
      - ./infra/livekit/livekit.yaml:/etc/livekit.yaml:ro
    depends_on:
      sanad-redis:
        condition: service_healthy
    networks:
      - edge_net
      - app_net

  # ---------------------------------------------------------------------------
  # 11. LiveKit Egress Service (Records Emergency SOS Audio directly to MinIO S3)
  # ---------------------------------------------------------------------------
  sanad-livekit-egress:
    image: livekit/egress:v1.8.4
    container_name: sanad-livekit-egress
    restart: unless-stopped
    environment:
      EGRESS_CONFIG_FILE: /etc/egress.yaml
    cap_add:
      - SYS_ADMIN
    volumes:
      - ./infra/livekit/egress.yaml:/etc/egress.yaml:ro
    depends_on:
      - sanad-livekit
      - sanad-redis
      - sanad-minio
    networks:
      - app_net

  # ---------------------------------------------------------------------------
  # 12. Nginx TLS 1.3 Reverse Proxy & Web Portals Host (Admin 41 & Pharmacy 47)
  # ---------------------------------------------------------------------------
  sanad-nginx:
    image: nginx:1.27-alpine
    container_name: sanad-nginx
    restart: unless-stopped
    ports:
      - "80:80"
      - "443:443"
    volumes:
      - ./infra/nginx/nginx.conf:/etc/nginx/nginx.conf:ro
      - ./sanad_web_portals/build/web:/usr/share/nginx/html:ro
      - ./infra/certs:/etc/nginx/certs:ro
    depends_on:
      sanad-api:
        condition: service_healthy
    networks:
      - edge_net

volumes:
  pg_data:
  redis_data:
  minio_data:

networks:
  edge_net:
    driver: bridge
  app_net:
    driver: bridge
  data_net:
    driver: bridge
    internal: true
```

## 3. ملفات الإعداد الإنتاجية الكاملة (`infra/nginx/nginx.conf`, `livekit.yaml`, `egress.yaml`, `.env.example`)

### 3.1 ملف `infra/nginx/nginx.conf` (يدعم `Socket.IO WebSockets` وبوابات الويب ورفع صور الروشتات)
```nginx
worker_processes auto;
events {
    worker_connections 4096;
}

http {
    include       /etc/nginx/mime.types;
    default_type  application/octet-stream;
    sendfile      on;
    client_max_body_size 15M;

    map $http_upgrade $connection_upgrade {
        default upgrade;
        ''      close;
    }

    upstream sanad_api_upstream {
        ip_hash; # إلزامي لضمان توجيه مصافحة Socket.IO لنفس العامل من عمال Uvicorn الأربعة
        server sanad-api:8000;
        keepalive 64;
    }

    upstream sanad_livekit_upstream {
        server sanad-livekit:7880;
    }

    server {
        listen 443 ssl http2;
        server_name api.sanad.health portal.sanad.health;

        ssl_certificate     /etc/nginx/certs/fullchain.pem;
        ssl_certificate_key /etc/nginx/certs/privkey.pem;
        ssl_protocols       TLSv1.3;

        add_header Strict-Transport-Security "max-age=63072000; includeSubDomains; preload" always;
        add_header X-Content-Type-Options "nosniff" always;
        add_header X-Frame-Options "DENY" always;

        # Flutter Web Portals (Admin Screen 41 & Pharmacy Screen 47)
        location / {
            root /usr/share/nginx/html;
            try_files $uri $uri/ /index.html;
        }

        # REST API v1
        location /api/v1/ {
            proxy_pass http://sanad_api_upstream/api/v1/;
            proxy_http_version 1.1;
            proxy_set_header Host $host;
            proxy_set_header X-Real-IP $remote_addr;
            proxy_set_header X-Forwarded-For $proxy_add_x_forwarded_for;
            proxy_set_header X-Forwarded-Proto $scheme;
            proxy_read_timeout 60s;
        }

        # Socket.IO Real-Time Sticky WebSocket Upgrade
        location /socket.io/ {
            proxy_pass http://sanad_api_upstream/socket.io/;
            proxy_http_version 1.1;
            proxy_set_header Upgrade $http_upgrade;
            proxy_set_header Connection $connection_upgrade;
            proxy_set_header Host $host;
            proxy_set_header X-Real-IP $remote_addr;
            proxy_read_timeout 3600s;
            proxy_send_timeout 3600s;
        }

        # LiveKit WebRTC Signaling Proxy (rtc.sanad.health / /rtc/)
        location /rtc/ {
            proxy_pass http://sanad_livekit_upstream/;
            proxy_http_version 1.1;
            proxy_set_header Upgrade $http_upgrade;
            proxy_set_header Connection $connection_upgrade;
            proxy_set_header Host $host;
            proxy_read_timeout 3600s;
        }
    }
}
```

### 3.2 ملف `infra/livekit/livekit.yaml` وملف `infra/livekit/egress.yaml`
```yaml
# infra/livekit/livekit.yaml
port: 7880
rtc:
  tcp_port: 7881
  port_range_start: 50000
  port_range_end: 50100
  use_external_ip: true
redis:
  address: sanad-redis:6379
  password: ${REDIS_PASSWORD}
turn:
  enabled: true
  domain: turn.sanad.health
  udp_port: 3478
  tls_port: 5349
keys:
  ${LIVEKIT_API_KEY}: ${LIVEKIT_API_SECRET}
```

```yaml
# infra/livekit/egress.yaml
redis:
  address: sanad-redis:6379
  password: ${REDIS_PASSWORD}
api_key: ${LIVEKIT_API_KEY}
api_secret: ${LIVEKIT_API_SECRET}
ws_url: ws://sanad-livekit:7880
s3:
  access_key: ${MINIO_ROOT_USER}
  secret: ${MINIO_ROOT_PASSWORD}
  region: us-east-1
  endpoint: http://sanad-minio:9000
  bucket: sanad-sos-recordings
  force_path_style: true
```

### 3.3 ملف `.env.example` الموحد (`infra/.env.example`)
```ini
# Database & Redis
POSTGRES_DB=sanad_prod
POSTGRES_USER=sanad_app
POSTGRES_PASSWORD=CHANGE_ME_STRONG_DB_PASSWORD
DATABASE_URL=postgresql+asyncpg://sanad_app:CHANGE_ME_STRONG_DB_PASSWORD@sanad-postgres:5432/sanad_prod
REDIS_PASSWORD=CHANGE_ME_STRONG_REDIS_PASSWORD
REDIS_URL=redis://:CHANGE_ME_STRONG_REDIS_PASSWORD@sanad-redis:6379/0

# JWT RS256 & Field Encryption (AES-256-GCM)
JWT_PRIVATE_KEY_PATH=/app/certs/jwt_rs256_private.pem
JWT_PUBLIC_KEY_PATH=/app/certs/jwt_rs256_public.pem
PHI_AES256_MASTER_KEY_BASE64=CHANGE_ME_32_BYTE_BASE64_KEY

# MinIO & LiveKit WebRTC / Egress
MINIO_ROOT_USER=sanad_minio_admin
MINIO_ROOT_PASSWORD=CHANGE_ME_STRONG_MINIO_SECRET
LIVEKIT_API_KEY=APISanadLiveKitProdKey
LIVEKIT_API_SECRET=CHANGE_ME_LIVEKIT_32_CHAR_SECRET
LIVEKIT_WS_URL=wss://rtc.sanad.health

# AI Services
VLLM_OCR_BASE_URL=http://sanad-vllm-ocr:8081/v1
AI_ENGINE_BASE_URL=http://sanad-ai-engine:8082
```


## 4. سكربت بذر الـ 25,000 دواء مصري، حساب مجموعات `LASA`، وتوليد `egyptian_drugs_atc_fts.db` (`scripts/seed_egyptian_drugs_and_atc.py`)

```python
# sanad_backend_api/scripts/seed_egyptian_drugs_and_atc.py
import csv
import sqlite3
from pathlib import Path
from rapidfuzz.distance import JaroWinkler

def build_mobile_fts5_database(csv_path: str, output_db_path: str) -> None:
    """
    يقرأ قاموس الأدوية المصرية (25,000+ دواء وأكواد WHO ATC)، ويحسب مجموعات التشابه LASA
    بمسافة Jaro-Winkler >= 0.84 عند اختلاف كود ATC من المستوى الثالث، ويولد ملف SQLite FTS5 للموبايل.
    """
    Path(output_db_path).parent.mkdir(parents=True, exist_ok=True)
    conn = sqlite3.connect(output_db_path)
    cur = conn.cursor()

    cur.executescript('''
        PRAGMA journal_mode = OFF;
        PRAGMA synchronous = OFF;
        CREATE TABLE active_ingredients (
            id TEXT PRIMARY KEY,
            atc_code TEXT NOT NULL,
            ingredient_name_ar TEXT NOT NULL,
            geriatric_max_daily_mg REAL NOT NULL
        );
        CREATE TABLE drug_catalog (
            id TEXT PRIMARY KEY,
            trade_name_ar TEXT NOT NULL,
            trade_name_en TEXT NOT NULL,
            atc_level3 TEXT NOT NULL,
            lasa_high_alert_group TEXT
        );
        CREATE TABLE drug_catalog_ingredients (
            drug_catalog_id TEXT NOT NULL,
            ingredient_id TEXT NOT NULL,
            strength_mg REAL NOT NULL
        );
        CREATE VIRTUAL TABLE drug_catalog_fts USING fts5(
            trade_name_ar,
            trade_name_en,
            content='drug_catalog',
            content_rowid='rowid',
            tokenize='unicode61 remove_diacritics 2'
        );
    ''')

    drugs = []
    with open(csv_path, "r", encoding="utf-8") as f:
        reader = csv.DictReader(f)
        for row in reader:
            drugs.append(row)

    # اكتشاف أزواج LASA آلياً (أسماء متشابهة لمواد فعالة مختلفة في المستوى الثالث من ATC)
    for i, d1 in enumerate(drugs):
        for j in range(i + 1, min(i + 150, len(drugs))):
            d2 = drugs[j]
            if d1["atc_code"][:4] != d2["atc_code"][:4]:
                sim = JaroWinkler.normalized_similarity(d1["trade_name_en"].lower(), d2["trade_name_en"].lower())
                if sim >= 0.84:
                    grp = f"LASA_{d1['trade_name_en'][:6].upper()}_{d2['trade_name_en'][:6].upper()}"
                    d1["lasa_group"] = grp
                    d2["lasa_group"] = grp

    seen_ingredients: set[str] = set()
    for d in drugs:
        cur.execute(
            "INSERT INTO drug_catalog VALUES (?, ?, ?, ?, ?)",
            (d["id"], d["trade_name_ar"], d["trade_name_en"], d["atc_code"][:4], d.get("lasa_group")),
        )
        # بذر المواد الفعالة وربطها في drug_catalog_ingredients لضمان عمل INNER JOIN في الموبايل (SANAD_06)
        ing_id = d.get("ingredient_id", f"ing_{d['atc_code']}")
        if ing_id not in seen_ingredients:
            cur.execute(
                "INSERT INTO active_ingredients VALUES (?, ?, ?, ?)",
                (ing_id, d["atc_code"], d.get("ingredient_name_ar", d["trade_name_ar"]), float(d.get("geriatric_max_daily_mg", 3000.0))),
            )
            seen_ingredients.add(ing_id)
        cur.execute(
            "INSERT INTO drug_catalog_ingredients VALUES (?, ?, ?)",
            (d["id"], ing_id, float(d.get("strength_mg", 500.0))),
        )
    cur.execute("INSERT INTO drug_catalog_fts(drug_catalog_fts) VALUES('rebuild');")
    conn.commit()  # إلزامي في Python sqlite3 قبل تنفيذ VACUUM خارج المعاملة
    cur.execute("VACUUM;")
    conn.close()
```

## 5. خط أنابيب التكامل والنشر المستمر (`GitHub Actions CI/CD — .github/workflows/ci_cd_pipeline.yml`)

```yaml
# .github/workflows/ci_cd_pipeline.yml
name: SANAD v2.5.0-Audited CI/CD Pipeline

on:
  push:
    branches: [main]
  pull_request:
    branches: [main]

jobs:
  backend-and-openapi-audit:
    runs-on: ubuntu-latest
    steps:
      - uses: actions/checkout@v4
      - uses: actions/setup-python@v5
        with:
          python-version: "3.11"
      - name: Install Backend Dependencies & Run Pytest Concurrency Suite
        run: |
          pip install -r sanad_backend_api/requirements-backend.txt pytest pytest-asyncio
          pytest sanad_backend_api/tests/ -v

  mobile-flutter-and-accessibility-gate:
    runs-on: ubuntu-latest
    steps:
      - uses: actions/checkout@v4
      - uses: subosito/flutter-action@v2
        with:
          flutter-version: "3.24.3"
      - name: Run Flutter SFLOAT & 1.45x Elderly Accessibility Tests
        working-directory: ./sanad_mobile_app
        run: |
          flutter pub get
          flutter test
```

## 6. دراسة حجم السيرفرات والتكلفة السحابية الشهرية (`Cloud Hardware Sizing & Cost Estimation`)

| البيئة المستهدفة | مواصفات الخادم والكارت الرسومي | القدرة الاستيعابية (`Capacity`) | التكلفة الشهرية التقديرية (`USD / Month`) |
| :--- | :--- | :--- | :--- |
| **1. بيئة مناقشة التخرج (`Graduation Defense MVP`)** | `Google Colab Tesla T4 (16GB VRAM — sm_75)` مع `Defense T4 Profile (bitsandbytes NF4)` + `VPS 4 vCPU / 8GB RAM` للباك إند وPostgreSQL | عرض حي كامل لجميع السيناريوهات الـ 6 أمام اللجنة | **`$0 – $24 / شهر`** |
| **2. بيئة الإطلاق الأولي (`Production Pilot — 2,500 Patients`)** | `1x GCP g2-standard-8 (NVIDIA L4 24GB VRAM, 8 vCPU, 32GB RAM)` يشغل `docker-compose.yml` الكامل (12 خدمة) | `2,500` مسن نشط + `15,000` أمر صوتي/يوم + `1,500` روشتة/يوم | **`~$485 / شهر`** |
| **3. بيئة التوسع العالي (`Production HA — 25,000+ Patients`)** | `2x g2-standard-8 (L4 GPUs)` + `Managed Cloud SQL PostgreSQL 16 HA (Primary + Read Replica)` + `Redis Sentinel` | `25,000+` مسن مع توفر عالي `99.95% SLA` | **`~$1,420 / شهر`** |
