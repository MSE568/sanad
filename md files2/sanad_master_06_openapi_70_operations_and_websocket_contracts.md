# العقد الموحد الكامل لواجهات البرمجة (`OpenAPI 3.1.0 — 70 Atomic REST Operations`) وأحداث `Socket.IO` اللحظية وأمثلة الـ `JSON` (`SANAD Master 06: Complete OpenAPI 3.1 Specification, JSON Payloads & WebSocket Contracts v2.5.0-Audited`)

**نطاق الملف المدمج (100% بدون أي اختصار):** يجمع هذا الملف المرجعي الواحد كلاً من: **(1) دليل عقود الـ `JSON` التفصيلية (`Request/Response Payloads`) وجدول أحداث `Socket.IO` الستة** + **(2) ملف `openapi.yaml` الكامل الصالح للاستيراد المباشر بـ 70 عملية REST ذرية (`Op 01`..`Op 70`)**.

# الجزء 1 (أمثلة حزم الـ JSON التفصيلية وجدول أحداث Socket.IO اللحظية): دليل عقود واجهات البرمجة والاتصال اللحظي وهياكل البيانات (`SANAD API Contracts, WebSockets & JSON Payloads — Aligned 100% with OpenAPI 3.1 v2.5.0-Audited`)

**اسم النظام:** سَنَد — معك في كل خطوة (`SANAD Smart Healthcare & Emergency Response System v2.5.0-Audited`)  
**الغرض من الدليل:** توثيق أمثلة الـ `JSON` التفصيلية (`Request & Response Payloads`) المتطابقة 100% مع ملف **`SANAD_11_OpenAPI_Complete_Specification.md` (70 عملية REST ذرية)**، وأحداث الـ `WebSockets (Socket.IO)` الستة المحمية بالـ `JWT` وحارس `ABAC` و`AsyncRedisManager`.

## 1. القواعد القياسية الموحدة لجميع طلبات واستجابات الـ API (`Global API Conventions`)

1. **التسمية الموحدة (`100% snake_case`):** جميع مفاتيح الـ `JSON` تستخدم `snake_case` حصرياً.
2. **الترويسات الإلزامية (`Mandatory Headers` — متطابقة مع `SANAD_11`):**
   * `Authorization: Bearer <jwt_access_token>` (صالح لمدة 15 دقيقة، ويتضمن مطالبة `amr: ["pwd", "totp"]` للعمليات الحساسة للطبيب والأدمن).
   * `X-Idempotency-Key: <uuidv7>` (إلزامي في طلبات الكتابة لمنع التكرار عند إعادة المحاولة).
   * `X-Active-Patient-Id: <patient_uuid>` (يُمرر من تطبيق المرافق/الممرض أو الطبيب ويُفحص بواسطة `RequireCareCirclePermission`).

## 2. عقود المصادقة، البصمة العتادية، واستعادة الحساب المحمية (`Auth & Recovery Payloads`)

### 2.1 تسجيل حساب مستخدم جديد أو مرافق عائلي (`POST /api/v1/auth/register` —Op 01 في `SANAD_11`، شاشة 1 و18 و33)

**Request Payload:**
```json
{
  "full_name_ar": "محمد أحمد المنشاوي",
  "phone_e164": "+201099887711",
  "email": "m.menshawy@sanadcare.eg",
  "password": "SanadCare#2026",
  "role": "CAREGIVER",
  "caregiver_type": "FAMILY_MEMBER",
  "kinship_relation": "SON_DAUGHTER",
  "birth_year": 1988,
  "gender": "MALE"
}
```

**Response Payload (`201 Created`):**
```json
{
  "access_token": "eyJhbGciOiJSUzI1NiIs...",
  "refresh_token": "rt_0195f3a08b127c009a110d1e2f3a4b5c",
  "token_type": "Bearer",
  "expires_in": 900,
  "user_id": "019374a0-8b12-7c00-9a11-0d1e2f3a4b5c",
  "public_sanad_code": "CG-20451",
  "role": "CAREGIVER",
  "amr": ["pwd"],
  "otp_required": true,
  "masked_destination": "+20 10 *** 7711",
  "otp_expires_in_seconds": 60
}
```

### 2.2 إصدار تحدي البصمة العتادية مع دعم الأجهزة العائلية المشتركة (`POST /api/v1/auth/biometric/challenge` — Op 08 في `SANAD_11`، شاشة 20)

**Request Payload:**
```json
{
  "user_id": "0193749f-1a00-7000-8000-112233445566",
  "device_id": "0193749f-9921-7000-8000-000000008a01",
  "biometric_key_id": "bkey_ecdsa_p256_9921"
}
```

**Response Payload (`200 OK` — يُستهلك ذرياً عبر `Redis GETDEL` عند استدعاء `POST /api/v1/auth/biometric/login`):**
```json
{
  "user_id": "0193749f-1a00-7000-8000-112233445566",
  "device_id": "0193749f-9921-7000-8000-000000008a01",
  "challenge_nonce": "q7x9LmN2pR5vW8yB1cE4fH7jK0mN3qT6wZ9aB2cD5eF=",
  "expires_in_seconds": 60
}
```

### 2.3 طلب مساعدة المرافق في استعادة الحساب — النسخة الآمنة ضد تسريب البيانات (`POST /api/v1/auth/forgot-password/notify-caregiver` — Op 12 في `SANAD_11`، شاشة 8 و7)

**Request Payload:**
```json
{
  "patient_identifier": "+201012345678",
  "assistance_type": "PASSWORD_RECOVERY_AND_OTP_HELP"
}
```

**Response Payload (`200 OK` — Constant-Time Generic Response `250ms`، Zero PII Leak):**
```json
{
  "status": "success",
  "message_ar": "إذا كان الحساب مسجلاً ومرتبطاً بمرافق عائلي، فقد تم إرسال تنبيه المساعدة له بنجاح.",
  "request_accepted": true,
  "cooldown_seconds": 600
}
```

## 3. عقود الأدوية، خصم المخزون الآمن عند الصفر، وفحص التداخل الدوائي (`Medications & DDI Check`)

### 3.1 تسجيل إجراء الجرعة (`TAKE | SNOOZE | SKIP`) مع حماية الرصيد الصفري (`POST /api/v1/medications/doses/action` — Op 27 في `SANAD_11`، شاشة 16، 17، 27)

**Request Payload:**
```json
{
  "dose_log_id": "019374b2-3c44-7111-a222-334455667788",
  "patient_user_id": "0193749f-1a00-7000-8000-112233445566",
  "schedule_id": "0195f3a0-7c20-7000-8000-000000000201",
  "medication_id": "0195f3a0-7c20-7000-8000-000000000101",
  "action": "TAKE",
  "client_recorded_at": "2026-11-29T06:02:10Z",
  "confirmation_source": "TOUCH_CARD"
}
```

**Response Payload (`200 OK` — محمي بواسطة `trg_dose_logs_state_machine`):**
```json
{
  "status": "success",
  "message_ar": "تم تسجيل تناول الجرعة بنجاح",
  "data": {
    "dose_log_id": "019374b2-3c44-7111-a222-334455667788",
    "schedule_id": "0195f3a0-7c20-7000-8000-000000000201",
    "was_duplicate_idempotent_replay": false,
    "new_status": "TAKEN",
    "remaining_stock_units": 35,
    "estimated_days_remaining": 35,
    "needs_stock_reconciliation": false,
    "low_stock_alert": false,
    "today_summary": {
      "completed_doses_today": 3,
      "total_doses_today": 4
    }
  }
}
```

### 3.2 استجابة كشف تكرار المادة الفعالة في الأدوية المركبة (`POST /api/v1/medications` -> `409 Conflict` — Op 21 في `SANAD_11`، شاشة 28 و32)

```json
{
  "error_code": "DUPLICATE_ACTIVE_INGREDIENT_DETECTED",
  "message_ar": "تنبيه سلامة دوائية: الدواء المضاف (بنادول إكسترا 500 ملجم) يحتوي على المادة الفعالة (باراسيتامول - ATC: N02BE01) الموجودة بالفعل في دوائك النشط (باراسيتامول 500 مجم).",
  "message_en": "Duplicate active ingredient Paracetamol (ATC: N02BE01) detected across active medications.",
  "details": {
    "overlapping_ingredients": [
      {
        "atc_code": "N02BE01",
        "ingredient_name_ar": "باراسيتامول",
        "existing_medication_name_ar": "باراسيتامول 500 مجم",
        "combined_daily_dose_mg": 2500,
        "geriatric_max_daily_mg": 3000,
        "hepatic_impairment_max_mg": 2000
      }
    ],
    "resolution_options": [
      "REPLACE_EXISTING_MEDICATION",
      "CANCEL_ADDITION",
      "REQUEST_DOCTOR_APPROVAL"
    ]
  },
  "trace_id": "4bf92f3577b34da6a3ce929d0e0e4736"
}
```

## 4. جدول أحداث الـ `WebSockets` اللحظية المحمية (`Socket.IO Real-Time Events Catalog`)

| اسم الحدث (`Event Name`) | الاتجاه الفعلي | الغرض والشاشات المتأثرة | هيكل الـ `Payload` (`snake_case`) |
| :--- | :--- | :--- | :--- |
| `sos:location_update` | `Patient App -> SANAD Server -> Caregiver App (Screen 44)` | بث إحداثيات المريض كل 3 ثوانٍ لخريطة تتبع الطوارئ الحية لدى المرافق العائلي (مع دعم `LAST_KNOWN_CACHE` عند غياب GPS) | `{"incident_id": "sos_7741", "lat": 29.9592, "lng": 31.2584, "location_source": "LIVE_GPS", "address_ar": "شارع 9، المعادي، القاهرة"}` |
| `sos:critical_family_alert` | `SANAD Server -> Caregiver App (CallKit / Screen 44)` | رنين طارئ يتجاوز وضع الصامت على هاتف المرافق مع إرسال `SMS` رديف من السيرفر تلقائياً | `{"incident_id": "sos_7741", "patient_name": "عم أحمد المنشاوي", "sos_level": 1, "address_ar": "شارع 9، المعادي، القاهرة"}` |
| `dose:missed_escalation` | `SANAD Server -> Caregiver App (Screen 45)` | إشعار المرافق بعد انتهاء `effective_grace_deadline_utc` مع توضيح ما إذا كان هاتف المريض متصلاً أم أوفلاين | `{"dose_log_id": "dlog_99", "patient_code": "SND-84920", "medicine_ar": "كونكور 5 ملجم", "patient_is_offline": false}` |
| `session:care_link_revoked` | `SANAD Server -> Revoked Doctor/Caregiver App` | طرد فوري من غرفة `patient_stream:{patient_id}` وإغلاق شاشة بيانات المريض فور ضغط المريض على `إلغاء ربط الحساب` (شاشة 25) | `{"patient_id": "0193749f-...", "message_ar": "قام المريض بإلغاء ربط الحساب وإيقاف مشاركة البيانات"}` |
| `vitals:abnormal_doctor_alert` | `SANAD Server -> Doctor Portal (Screen 37 & 34)` | إرسال تنبيه سريري فوري لبوابة `سَنَد الطبيب` عند تسجيل ضغط مرتفع (`150/95` -> مؤشر استقرار **`33%`**) أو هبوط حاد (`< 90/60`) | `{"patient_clinical_code": "PAT-20481", "patient_name": "أحمد المنشاوي", "vital_type": "BP", "value": "150/95", "stability_score": 33}` |
| `chat:message_received` | `Bidirectional (Patient <-> Doctor/Caregiver/Pharmacy)` | إرسال واستقبال الرسائل الفورية والردود السريعة وتحديثات الصيدلية (شاشة 29 و31) | `{"room_id": "room_doc_4410", "sender_code": "DOC-04410", "text": "اتفضل، قولّي سؤالك. صحتك أهم حاجة.", "sent_at_ar": "09:38 ص"}` |

## 5. عقود الطوارئ `SOS` وإصدار توكن `LiveKit WebRTC` (`Op 38 & Op 44` في `SANAD_11`)

### 5.1 إطلاق بلاغ طوارئ مع دعم غياب إشارة GPS داخل المصعد (`POST /api/v1/sos/trigger`)
```json
{
  "id": "0195f3a0-7741-7000-8000-000000007741",
  "patient_user_id": "0193749f-1a00-7000-8000-112233445566",
  "trigger_source": "SOS_BUTTON",
  "escalation_level": 2,
  "latitude": null,
  "longitude": null,
  "location_accuracy_m": null,
  "indoor_fallback_used": true,
  "battery_percent": 34,
  "recording_consent_acknowledged": true
}
```

### 5.2 استجابة إصدار توكن مكالمة الطوارئ المسجلة (`GET /api/v1/sos/{incident_id}/webrtc-token`)
```json
{
  "room_name": "sos_room_0195f3a07741",
  "livekit_ws_url": "wss://rtc.sanad.health",
  "participant_jwt": "eyJhbGciOiJIUzI1NiIsInR5cCI6IkpXVCJ9...",
  "egress_recording_active": true,
  "turn_servers": [
    {
      "urls": ["turn:turn.sanad.health:3478?transport=udp", "turns:turn.sanad.health:5349?transport=tcp"],
      "username": "sanad_turn_ephemeral",
      "credential": "x8Kp2Lm9Qv4R"
    }
  ]
}
```

## 6. عقود مسح الروشتات الطبية وحارس التشابه `LASA` (`GET /api/v1/ocr/prescriptions/{job_id}` — Op 29 في `SANAD_11`)

```json
{
  "job_id": "0195f3a0-9001-7000-8000-000000009001",
  "patient_user_id": "0193749f-1a00-7000-8000-112233445566",
  "status": "COMPLETED",
  "prescribing_doctor_name": "د. أحمد محمد الهاشمي",
  "extracted_items": [
    {
      "line_index": 1,
      "raw_ocr_text": "Concor 5mg tab 1x1 after breakfast",
      "matched_drug_catalog_id": "0195f3a0-d001-7000-8000-000000000001",
      "trade_name_ar": "كونكور 5 ملجم",
      "atc_code": "C07AB07",
      "rapidfuzz_score": 98.4,
      "top1_top2_margin": 19.2,
      "verification_state": "READY_TO_CONFIRM",
      "suggested_schedule_time": "08:00",
      "instructions_timing": "AFTER_FOOD"
    },
    {
      "line_index": 2,
      "raw_ocr_text": "Metformin tab twice daily",
      "matched_drug_catalog_id": "0195f3a0-d002-7000-8000-000000000002",
      "trade_name_ar": "ميتفورمين",
      "atc_code": "A10BA02",
      "rapidfuzz_score": 94.1,
      "top1_top2_margin": 14.0,
      "verification_state": "NEEDS_COMPLETION",
      "missing_field": "STRENGTH_MG",
      "candidate_strengths_mg": [500, 850, 1000]
    }
  ]
}
```

## 7. عقود القياسات الحيوية (`Wide + Single Sensor`) ودفعة المزامنة أوفلاين (`Op 33 & Op 66` في `SANAD_11`)

### 7.1 تسجيل قراءة حيوية متوافقة مع جدول `vital_readings` (`[TABLE 18]`) (`POST /api/v1/vitals`)
يدعم العقد إرسال قراءة مركبة كاملة (`Wide Row`: ضغط + نبض + أكسجين + سكر مع سياقه) أو قراءة حساس بلوتوث منفرد:

```json
{
  "id": "0195f3a0-5501-7000-8000-000000005501",
  "patient_user_id": "0193749f-1a00-7000-8000-112233445566",
  "systolic_bp": 124,
  "diastolic_bp": 80,
  "heart_rate_bpm": 72,
  "spo2_percent": 98,
  "temperature_celsius": 36.6,
  "glucose_mg_dl": 105,
  "glucose_context": "FASTING",
  "source_type": "BLE_DEVICE",
  "ble_device_mac": "A4:C1:38:99:11:02",
  "recorded_at": "2026-11-29T07:15:00Z"
}
```

### 7.2 دفعة المزامنة أوفلاين مع عزل `depends_on_action_id` (`POST /api/v1/sync/offline-batch` — Op 66)
```json
{
  "committed_action_ids": [
    "0195f3a0-8003-7000-8000-000000000003"
  ],
  "quarantined_dead_letters": [
    {
      "action_id": "0195f3a0-8001-7000-8000-000000000001",
      "dead_letter_id": "0195f3a0-dead-7000-8000-000000000001",
      "error_code": "DUPLICATE_ACTIVE_INGREDIENT_DETECTED",
      "reason_ar": "تم تعليق إضافة (بنادول إكسترا) لوجود مادة باراسيتامول (N02BE01) نشطة بالفعل."
    },
    {
      "action_id": "0195f3a0-8002-7000-8000-000000000002",
      "dead_letter_id": "0195f3a0-dead-7000-8000-000000000002",
      "error_code": "PARENT_ACTION_QUARANTINED",
      "reason_ar": "تم تعليق تأكيد الجرعة لارتباطه بعملية إضافة الدواء المعلقة رقم 0195f3a0-8001."
    }
  ]
}
```

## 8. ترقيات `v2.5.0-Audited` لعقود المزامنة (`ScheduleCreateItem` UUIDv7) و`Socket.IO AsyncRedisManager`

### 8.1 عقد إنشاء الدواء الذري مع معرّفات الجداول المولّدة محلياً (`ScheduleCreateItem` with Client `UUIDv7`)
```json
{
  "id": "0195f3a0-7c20-7000-8000-000000000101",
  "patient_user_id": "0193749f-1a00-7000-8000-112233445566",
  "custom_name_ar": "كونكور 5 مجم",
  "dosage_text_ar": "قرص واحد",
  "frequency_type": "ONCE_DAILY",
  "is_prn": false,
  "instructions_timing": "AFTER_FOOD",
  "schedules": [
    {
      "id": "0195f3a0-7c20-7000-8000-000000000201",
      "scheduled_time": "08:00",
      "days_of_week": [1, 2, 3, 4, 5, 6, 7],
      "max_daily_doses": 1
    }
  ]
}
```

### 8.2 طرد المرافق أو الطبيب المُلغى صلاحيته لحظياً عبر `AsyncRedisManager` (`realtime_hub.py`)
* في الملف الموحد `sanad_backend_api/app/sockets/realtime_hub.py` (الموثق بالكامل في `SANAD_13` القسم 3)، يتم تسجيل كل `sid` عند الاتصال في `SADD sio:user_sids:{user_id} {sid}`، وعند استدعاء `DELETE /api/v1/care-circle/links/{link_id}` يتم استدعاء `revoke_member_realtime_access(patient_id, revoked_member_id)` لإرسال الحدث `session:care_link_revoked` وإخراج جميع الـ `SIDs` من الغرفة `patient_stream:{patient_id}` عبر جميع عمال `Uvicorn` الأربعة في `< 500ms`.

# الجزء 2 (مواصفة OpenAPI 3.1.0 الكاملة للـ 70 عملية REST ذرية (openapi.yaml)): مواصفة OpenAPI 3.1.0 الكاملة لمشروع سَنَد (`SANAD OpenAPI 3.1.0 Full Specification — 70 Atomic REST Operations v2.5.0-Audited`)

**اسم المشروع:** سَنَد — معك في كل خطوة (`SANAD Healthcare Platform v2.5.0-Audited`)  
**إصدار المواصفة:** `OpenAPI 3.1.0`  
**إجمالي العمليات الموثقة بالكامل داخل كتلة الـ YAML:** **70 عملية REST ذرية (`70 Atomic HTTP Operations: Method + Path`)** موزعة على **49 مساراً (`49 Distinct URL Paths`)**، بالإضافة إلى **6 أحداث `Socket.IO` لحظية** موثقة في `SANAD_07`.  
**التطابق المعماري (`SSOT`):** جميع المسارات والـ Schemas متطابقة 100% مع قاعدة البيانات (`35 جدولاً` في `SANAD_10`)، ومع طبقة الموبايل (`17 Blocs/Cubits` و`11 Encrypted Hive Boxes` في `SANAD_06`)، ومع بوابات الويب (`Admin Screen 41` و`Pharmacy Screen 47`).

## 1. الإصلاحات الجوهرية في عقد `OpenAPI 3.1.0` (`v2.5.0-Audited`)
1. **إغلاق فجوة المزامنة غير المتصلة (`ScheduleCreateItem` with Client `UUIDv7`):** يستقبل مخطط `MedicationCreateRequest` مصفوفة `schedules` من نوع `ScheduleCreateItem` تحتوي على `id` (`UUIDv7` مولّد محلياً على هاتف المريض) و`scheduled_time` و`days_of_week`، بحيث يستطيع الموبايل تسجيل تأكيدات الجرعات (`dose_logs`) أثناء انقطاع الإنترنت وربطها بـ `schedule_id` حقيقي قبل المزامنة.
2. **دعم عزل الأخطاء في طابور المزامنة (`depends_on_action_id` في `OfflineSyncBatchRequest`):** كل عنصر في طابور المزامنة يحمل `action_id` و`depends_on_action_id` (اختياري) و`idempotency_key`، مما يسمح للسيرفر بنقل العملية المرفوضة (`409 DDI Conflict`) والعمليات التابعة لها فقط إلى جدول `dead_letter_sync_logs` (`TABLE 34`) مع تنفيذ باقي العمليات المستقلة في نفس الدفعة.
3. **تغطية كاملة لعمليات `CRUD` والـ `2FA` وأجهزة `BLE` وبوابتي الإدارة والصيدلية (`70 Atomic Operations`):**
   * إضافة مسارات `TOTP 2FA` (`POST /auth/totp/setup`, `POST /auth/totp/verify`) وتحدي البصمة (`POST /auth/biometric/challenge`).
   * إضافة مسارات تعديل وحذف الأدوية (`GET/PATCH/DELETE /medications/{medication_id}`).
   * إضافة مسارات إقران وإلغاء إقران أجهزة البلوتوث الطبية (`POST /vitals/ble-devices`, `DELETE /vitals/ble-devices/{device_id}`).
   * إضافة مسارات تعديل صلاحيات دائرة الرعاية (`PATCH /care-circle/links/{link_id}`) وتحديث الملاحظات الطبية والمواعيد وطلبات الصيدلية.

## 2. ملف `openapi.yaml` الكامل (70 عملية ذرية قابلة للاستيراد في Swagger / Postman / FastAPI)

```yaml
openapi: 3.1.0
info:
  title: SANAD Healthcare & Emergency Response Platform API
  version: 2.5.0-Audited
  summary: Complete 70-Operation OpenAPI 3.1.0 Contract for SANAD Mobile (45 Screens) & Web Portals (Screens 41 & 47)
  description: 'Production API specification for SANAD (سَنَد — معك في كل خطوة).

    Enforces JWT RS256 authentication, TOTP 2FA (amr=[''pwd'',''totp'']) for medical & admin actions,

    client-side UUIDv7 idempotency for offline-first synchronization, and Egyptian Law 151/2020 compliance.

    '
  contact:
    name: SANAD Core Engineering Team
    email: engineering@sanad.health
servers:
- url: https://api.sanad.health/api/v1
  description: Production API Gateway (Nginx TLS 1.3 + FastAPI 4 Workers)
- url: http://localhost:8000/api/v1
  description: Local Development & Graduation Defense Environment
tags:
- name: 01-Auth-and-Security
  description: Registration, Login, OTP, Biometric Challenge-Response (GETDEL), and TOTP 2FA (12 operations)
- name: 02-Users-and-Clinic-Settings
  description: User Profile, Elderly Preferences, and Doctor Clinic Settings (7 operations)
- name: 03-Medications-and-Doses
  description: Medication CRUD, ScheduleCreateItem (UUIDv7), DDInter 2.0 Check, and Dose State Machine (8 operations)
- name: 04-Prescription-OCR
  description: Qwen2-VL-7B-Instruct-AWQ Prescription Scanning & RapidFuzz Drug Resolution (3 operations)
- name: 05-Voice-Assistant
  description: Faster-Whisper + JointMARBERT Arabic Dialect Intent & Slot Extraction (2 operations)
- name: 06-Vitals-and-BLE-Devices
  description: Health Vitals, CSS v2.5 Analytics, and BLE GATT Medical Devices (5 operations)
- name: 07-Emergency-SOS-and-LiveKit
  description: Dual-Stage SOS State Machine, GPS Tracking, and LiveKit WebRTC Token Issuance (7 operations)
- name: 08-Care-Circle-and-Permissions
  description: Dynamic QR Pairing, Granular Permissions, and Instant Socket.IO Room Eviction (5 operations)
- name: 09-Chat-Notes-and-Appointments
  description: Healthcare Chat, Doctor Structured Notes, and Clinic Appointments (10 operations)
- name: 10-Routine-Pharmacy-Sync-and-Admin
  description: Daily Routine, Pharmacy Refill Orders (PH-30120), Offline Batch Sync, Notifications, and Admin Verification
    (11 operations)
components:
  securitySchemes:
    BearerAuth:
      type: http
      scheme: bearer
      bearerFormat: JWT
      description: RS256 JWT Access Token. Sensitive doctor/admin routes require `amr` claim containing `"totp"`.
  parameters:
    IdempotencyKeyHeader:
      name: X-Idempotency-Key
      in: header
      required: false
      schema:
        type: string
        format: uuid
      description: Client-generated UUIDv7 to guarantee idempotent execution across retries.
  schemas:
    ErrorResponse:
      type: object
      required:
      - error_code
      - message_ar
      - message_en
      - trace_id
      properties:
        error_code:
          type: string
          example: DDI_MAJOR_CONFLICT
        message_ar:
          type: string
          example: 'تحذير طبي: يوجد تعارض دوائي خطير بين الأسبرين والوارفارين.'
        message_en:
          type: string
          example: Major drug-drug interaction detected.
        details:
          type: object
          additionalProperties: true
        trace_id:
          type: string
          example: 4bf92f3577b34da6a3ce929d0e0e4736
    UserRole:
      type: string
      enum:
      - PATIENT
      - CAREGIVER
      - DOCTOR
      - PHARMACY
      - ADMIN
    RegisterRequest:
      type: object
      required:
      - full_name_ar
      - phone_e164
      - password
      - role
      properties:
        full_name_ar:
          type: string
          minLength: 3
          example: أحمد محمود حسن
        phone_e164:
          type: string
          pattern: ^\+201[0125][0-9]{8}$
          example: '+201012345678'
        email:
          type:
          - string
          - 'null'
          format: email
        password:
          type: string
          minLength: 8
        role:
          $ref: '#/components/schemas/UserRole'
        birth_year:
          type:
          - integer
          - 'null'
          minimum: 1900
          maximum: 2100
          example: 1954
        blood_type:
          type:
          - string
          - 'null'
          enum:
          - A+
          - A-
          - B+
          - B-
          - AB+
          - AB-
          - O+
          - O-
          - null
        syndicate_license_number:
          type:
          - string
          - 'null'
          example: EMS-2019-88412
    LoginRequest:
      type: object
      required:
      - identifier
      - password
      properties:
        identifier:
          type: string
          description: Phone E.164 or email
          example: '+201012345678'
        password:
          type: string
        totp_code:
          type:
          - string
          - 'null'
          pattern: ^[0-9]{6}$
          description: Required for DOCTOR/ADMIN if 2FA enabled
        device_fingerprint:
          type:
          - string
          - 'null'
    AuthTokenResponse:
      type: object
      required:
      - access_token
      - refresh_token
      - token_type
      - expires_in
      - user_id
      - role
      - amr
      properties:
        access_token:
          type: string
        refresh_token:
          type: string
        token_type:
          type: string
          default: Bearer
        expires_in:
          type: integer
          example: 900
        user_id:
          type: string
          format: uuid
        role:
          $ref: '#/components/schemas/UserRole'
        amr:
          type: array
          items:
            type: string
          example:
          - pwd
          - totp
    TotpSetupResponse:
      type: object
      required:
      - secret_base32
      - otpauth_uri
      - qr_svg_base64
      properties:
        secret_base32:
          type: string
        otpauth_uri:
          type: string
        qr_svg_base64:
          type: string
    BiometricChallengeResponse:
      type: object
      required:
      - user_id
      - device_id
      - challenge_nonce
      - expires_in_seconds
      properties:
        user_id:
          type: string
          format: uuid
        device_id:
          type: string
          format: uuid
        challenge_nonce:
          type: string
          description: 32-byte single-use nonce stored in Redis with 60s TTL and consumed atomically via GETDEL
        expires_in_seconds:
          type: integer
          example: 60
    BiometricLoginRequest:
      type: object
      required:
      - user_id
      - device_id
      - biometric_key_id
      - challenge_nonce
      - signature_base64
      properties:
        user_id:
          type: string
          format: uuid
        device_id:
          type: string
          format: uuid
        biometric_key_id:
          type: string
        challenge_nonce:
          type: string
        signature_base64:
          type: string
          description: ECDSA P-256 signature over challenge_nonce
    UserProfileResponse:
      type: object
      required:
      - id
      - full_name_ar
      - phone_e164
      - role
      - font_scale_preset
      - high_contrast_enabled
      properties:
        id:
          type: string
          format: uuid
        full_name_ar:
          type: string
        phone_e164:
          type: string
        email:
          type:
          - string
          - 'null'
        role:
          $ref: '#/components/schemas/UserRole'
        birth_year:
          type:
          - integer
          - 'null'
        age_years:
          type:
          - integer
          - 'null'
          description: Computed dynamically via v_users_with_age view
        blood_type:
          type:
          - string
          - 'null'
        chronic_conditions_ar:
          type: array
          items:
            type: string
        allergies_ar:
          type: array
          items:
            type: string
        font_scale_preset:
          type: string
          enum:
          - NORMAL
          - LARGE
          - EXTRA_LARGE
          default: LARGE
        high_contrast_enabled:
          type: boolean
          default: false
    ScheduleCreateItem:
      type: object
      required:
      - id
      - scheduled_time
      - days_of_week
      description: v2.5.0-Audited atomic schedule item with client-generated UUIDv7 so offline dose_logs can reference schedule_id
        before server sync.
      properties:
        id:
          type: string
          format: uuid
          description: Client-generated UUIDv7 for offline referential integrity
          example: 0195f3a0-7c20-7000-8000-000000000201
        scheduled_time:
          type: string
          pattern: ^([01][0-9]|2[0-3]):[0-5][0-9]$
          example: 08:00
        days_of_week:
          type: array
          items:
            type: integer
            minimum: 1
            maximum: 7
          example:
          - 1
          - 2
          - 3
          - 4
          - 5
          - 6
          - 7
        max_daily_doses:
          type: integer
          minimum: 1
          maximum: 12
          default: 4
    MedicationCreateRequest:
      type: object
      required:
      - id
      - patient_user_id
      - custom_name_ar
      - dosage_text_ar
      - frequency_type
      - is_prn
      properties:
        id:
          type: string
          format: uuid
          description: Client-generated UUIDv7 for offline idempotency
        patient_user_id:
          type: string
          format: uuid
        drug_catalog_id:
          type:
          - string
          - 'null'
          format: uuid
        custom_name_ar:
          type: string
          example: كونكور 5 مجم
        dosage_text_ar:
          type: string
          example: قرص واحد
        frequency_type:
          type: string
          enum:
          - ONCE_DAILY
          - TWICE_DAILY
          - THRICE_DAILY
          - CUSTOM_TIMES
          - PRN_AS_NEEDED
        is_prn:
          type: boolean
          default: false
        instructions_timing:
          type: string
          enum:
          - BEFORE_FOOD
          - AFTER_FOOD
          - WITH_FOOD
          - ANYTIME
          default: AFTER_FOOD
        stock_pills_remaining:
          type:
          - integer
          - 'null'
          minimum: 0
          example: 28
        low_stock_threshold:
          type: integer
          default: 5
        override_ddi_warning:
          type: boolean
          default: false
          description: Only honored when caller is a verified DOCTOR with 2FA
        schedules:
          type: array
          items:
            $ref: '#/components/schemas/ScheduleCreateItem'
          description: Required when is_prn=false; may contain 1 PRN guardrail entry when is_prn=true
    MedicationResponse:
      allOf:
      - $ref: '#/components/schemas/MedicationCreateRequest'
      - type: object
        required:
        - created_at
        - is_active
        properties:
          is_active:
            type: boolean
          atc_code:
            type:
            - string
            - 'null'
            example: C07AB07
          ddi_warnings:
            type: array
            items:
              type: object
              properties:
                interacting_drug_ar:
                  type: string
                severity:
                  type: string
                  enum:
                  - MINOR
                  - MODERATE
                  - MAJOR
                  - CONTRAINDICATED
                clinical_advice_ar:
                  type: string
          created_at:
            type: string
            format: date-time
    DoseActionRequest:
      type: object
      required:
      - dose_log_id
      - patient_user_id
      - action
      properties:
        dose_log_id:
          type: string
          format: uuid
        patient_user_id:
          type: string
          format: uuid
        schedule_id:
          type:
          - string
          - 'null'
          format: uuid
        medication_id:
          type: string
          format: uuid
        action:
          type: string
          enum:
          - TAKE
          - SNOOZE
          - SKIP
        snooze_minutes:
          type: integer
          enum:
          - 10
          - 15
          - 30
          default: 15
        client_recorded_at:
          type: string
          format: date-time
        confirmation_source:
          type: string
          enum:
          - TOUCH_CARD
          - VOICE_ASSISTANT
          - LOCKSCREEN_WIDGET
          - CAREGIVER_ASSIST
          default: TOUCH_CARD
    VitalReadingCreateRequest:
      type: object
      required:
      - id
      - patient_user_id
      - recorded_at
      description: Aligned 100% with [TABLE 18] vital_readings Wide Row schema and VitalPoint in SANAD_04.
      properties:
        id:
          type: string
          format: uuid
        patient_user_id:
          type: string
          format: uuid
        systolic_bp:
          type:
          - integer
          - 'null'
          minimum: 50
          maximum: 260
          example: 124
        diastolic_bp:
          type:
          - integer
          - 'null'
          minimum: 30
          maximum: 160
          example: 80
        heart_rate_bpm:
          type:
          - integer
          - 'null'
          minimum: 25
          maximum: 240
          example: 72
        spo2_percent:
          type:
          - integer
          - 'null'
          minimum: 50
          maximum: 100
          example: 98
        temperature_celsius:
          type:
          - number
          - 'null'
          minimum: 33.0
          maximum: 43.0
          example: 36.6
        glucose_mg_dl:
          type:
          - integer
          - 'null'
          minimum: 20
          maximum: 600
          example: 105
        glucose_context:
          type:
          - string
          - 'null'
          enum:
          - FASTING
          - POST_PRANDIAL_2H
          - RANDOM
          - BEDTIME
          - null
          default: FASTING
        source_type:
          type: string
          enum:
          - MANUAL_TOUCH
          - VOICE_COMMAND
          - BLE_DEVICE
          default: MANUAL_TOUCH
        ble_device_mac:
          type:
          - string
          - 'null'
          example: A4:C1:38:99:11:02
        recorded_at:
          type: string
          format: date-time
    ClinicalStabilityAnalyticsResponse:
      type: object
      required:
      - css_score
      - classification
      - hard_override_applied
      - components
      - clinical_recommendations_ar
      properties:
        css_score:
          type: number
          minimum: 0
          maximum: 100
          example: 92.4
        classification:
          type: string
          enum:
          - STABLE
          - MODERATE_RISK
          - HIGH_RISK
          - CRITICAL
        hard_override_applied:
          type: boolean
          example: false
        override_reason_ar:
          type:
          - string
          - 'null'
        components:
          type: object
          properties:
            medication_adherence_score:
              type: number
            vital_stability_score:
              type: number
            spo2_score:
              type: number
            routine_engagement_score:
              type: number
        clinical_recommendations_ar:
          type: array
          items:
            type: string
    SosTriggerRequest:
      type: object
      required:
      - id
      - patient_user_id
      - trigger_source
      - escalation_level
      properties:
        id:
          type: string
          format: uuid
        patient_user_id:
          type: string
          format: uuid
        trigger_source:
          type: string
          enum:
          - SOS_BUTTON
          - TOUCH_BUTTON
          - VOICE_DISTRESS
          - LOCK_SCREEN_WIDGET
          - CRITICAL_VITAL_AUTO
          - FALL_SENSOR
          - FALL_DETECTION
        escalation_level:
          type: integer
          enum:
          - 1
          - 2
          - 3
          description: 1 = National Ambulance 123 + GPS, 2 = Recorded Doctor WebRTC Call, 3 = Critical Family Alert
        latitude:
          type:
          - number
          - 'null'
          minimum: -90
          maximum: 90
          description: Nullable for indoor/elevator blind spots
        longitude:
          type:
          - number
          - 'null'
          minimum: -180
          maximum: 180
        location_accuracy_m:
          type:
          - number
          - 'null'
        indoor_fallback_used:
          type: boolean
          default: false
        battery_percent:
          type:
          - integer
          - 'null'
          minimum: 0
          maximum: 100
    OfflineSyncOperationItem:
      type: object
      required:
      - action_id
      - idempotency_key
      - entity_type
      - operation
      - payload
      - client_timestamp
      properties:
        action_id:
          type: string
          format: uuid
        depends_on_action_id:
          type:
          - string
          - 'null'
          format: uuid
          description: If parent action is quarantined to dead_letter_sync_logs, child actions referencing it are also quarantined
            without blocking independent items.
        idempotency_key:
          type: string
          format: uuid
        entity_type:
          type: string
          enum:
          - MEDICATION
          - DOSE_LOG
          - VITAL_READING
          - ROUTINE_LOG
          - CHAT_MESSAGE
          - SOS_INCIDENT
        operation:
          type: string
          enum:
          - CREATE
          - UPDATE
          - DELETE
        payload:
          type: object
          additionalProperties: true
        client_timestamp:
          type: string
          format: date-time
    OfflineSyncBatchRequest:
      type: object
      required:
      - device_id
      - operations
      properties:
        device_id:
          type: string
          format: uuid
        operations:
          type: array
          maxItems: 100
          items:
            $ref: '#/components/schemas/OfflineSyncOperationItem'
    OfflineSyncBatchResponse:
      type: object
      required:
      - committed_action_ids
      - quarantined_dead_letters
      properties:
        committed_action_ids:
          type: array
          items:
            type: string
            format: uuid
        quarantined_dead_letters:
          type: array
          items:
            type: object
            properties:
              action_id:
                type: string
                format: uuid
              dead_letter_id:
                type: string
                format: uuid
              error_code:
                type: string
              reason_ar:
                type: string
paths:
  /auth/register:
    post:
      tags:
      - 01-Auth-and-Security
      operationId: registerUser
      summary: 'Op 01: Register new Patient, Caregiver, Doctor, or Pharmacist'
      requestBody:
        required: true
        content:
          application/json:
            schema:
              $ref: '#/components/schemas/RegisterRequest'
      responses:
        '201':
          description: User registered and OTP dispatched
          content:
            application/json:
              schema:
                $ref: '#/components/schemas/AuthTokenResponse'
  /auth/login:
    post:
      tags:
      - 01-Auth-and-Security
      operationId: loginUser
      summary: 'Op 02: Authenticate with phone/email + password (+ optional TOTP)'
      requestBody:
        required: true
        content:
          application/json:
            schema:
              $ref: '#/components/schemas/LoginRequest'
      responses:
        '200':
          description: JWT tokens issued
          content:
            application/json:
              schema:
                $ref: '#/components/schemas/AuthTokenResponse'
  /auth/otp/verify:
    post:
      tags:
      - 01-Auth-and-Security
      operationId: verifyOtpCode
      summary: 'Op 03: Verify 6-digit SMS/WhatsApp OTP code'
      requestBody:
        required: true
        content:
          application/json:
            schema:
              type: object
              required:
              - phone_e164
              - otp_code
              properties:
                phone_e164:
                  type: string
                otp_code:
                  type: string
                  pattern: ^[0-9]{6}$
      responses:
        '200':
          description: Phone verified and session activated
  /auth/otp/resend:
    post:
      tags:
      - 01-Auth-and-Security
      operationId: resendOtpCode
      summary: 'Op 04: Resend OTP code with 60-second rate-limit cooldown'
      requestBody:
        required: true
        content:
          application/json:
            schema:
              type: object
              required:
              - phone_e164
              properties:
                phone_e164:
                  type: string
      responses:
        '200':
          description: OTP resent
  /auth/token/refresh:
    post:
      tags:
      - 01-Auth-and-Security
      operationId: refreshAccessToken
      summary: 'Op 05: Rotate Refresh Token and issue new RS256 Access Token'
      requestBody:
        required: true
        content:
          application/json:
            schema:
              type: object
              required:
              - refresh_token
              properties:
                refresh_token:
                  type: string
      responses:
        '200':
          description: Rotated token pair
          content:
            application/json:
              schema:
                $ref: '#/components/schemas/AuthTokenResponse'
  /auth/logout:
    post:
      tags:
      - 01-Auth-and-Security
      operationId: logoutSession
      summary: 'Op 06: Revoke current refresh token and disconnect Socket.IO SIDs'
      security:
      - BearerAuth: []
      responses:
        '204':
          description: Logged out cleanly
  /auth/biometric/enroll:
    post:
      tags:
      - 01-Auth-and-Security
      operationId: enrollBiometricPublicKey
      summary: 'Op 07: Register device hardware-backed ECDSA P-256 public key (SPKI)'
      security:
      - BearerAuth: []
      requestBody:
        required: true
        content:
          application/json:
            schema:
              type: object
              required:
              - device_id
              - public_key_spki_pem
              - device_model
              properties:
                device_id:
                  type: string
                  format: uuid
                public_key_spki_pem:
                  type: string
                device_model:
                  type: string
      responses:
        '201':
          description: Biometric public key enrolled
  /auth/biometric/challenge:
    post:
      tags:
      - 01-Auth-and-Security
      operationId: issueBiometricChallenge
      summary: 'Op 08: Generate 32-byte single-use challenge nonce in Redis (60s TTL, supports shared family devices)'
      requestBody:
        required: true
        content:
          application/json:
            schema:
              type: object
              required:
              - user_id
              - device_id
              - biometric_key_id
              properties:
                user_id:
                  type: string
                  format: uuid
                device_id:
                  type: string
                  format: uuid
                biometric_key_id:
                  type: string
      responses:
        '200':
          description: Challenge issued
          content:
            application/json:
              schema:
                $ref: '#/components/schemas/BiometricChallengeResponse'
  /auth/biometric/login:
    post:
      tags:
      - 01-Auth-and-Security
      operationId: loginWithBiometricSignature
      summary: 'Op 09: Verify ECDSA P-256 signature and atomically consume nonce via Redis GETDEL'
      requestBody:
        required: true
        content:
          application/json:
            schema:
              $ref: '#/components/schemas/BiometricLoginRequest'
      responses:
        '200':
          description: Authenticated via biometric signature
          content:
            application/json:
              schema:
                $ref: '#/components/schemas/AuthTokenResponse'
  /auth/totp/setup:
    post:
      tags:
      - 01-Auth-and-Security
      operationId: setupTotp2FA
      summary: 'Op 10: Provision RFC 6238 TOTP secret for Doctor or Admin account'
      security:
      - BearerAuth: []
      responses:
        '200':
          description: TOTP provisioning URI and QR returned
          content:
            application/json:
              schema:
                $ref: '#/components/schemas/TotpSetupResponse'
  /auth/totp/verify:
    post:
      tags:
      - 01-Auth-and-Security
      operationId: verifyTotp2FA
      summary: 'Op 11: Verify 6-digit TOTP code and elevate JWT amr claim to [''pwd'', ''totp'']'
      security:
      - BearerAuth: []
      requestBody:
        required: true
        content:
          application/json:
            schema:
              type: object
              required:
              - totp_code
              properties:
                totp_code:
                  type: string
                  pattern: ^[0-9]{6}$
      responses:
        '200':
          description: Elevated JWT issued with amr=['pwd','totp']
          content:
            application/json:
              schema:
                $ref: '#/components/schemas/AuthTokenResponse'
  /auth/forgot-password/notify-caregiver:
    post:
      tags:
      - 01-Auth-and-Security
      operationId: notifyCaregiverForPasswordRecovery
      summary: 'Op 12: Constant-time (250ms) zero-PII caregiver assistance alert for elderly password recovery (Screen 8 &
        7)'
      requestBody:
        required: true
        content:
          application/json:
            schema:
              type: object
              required:
              - patient_identifier
              - assistance_type
              properties:
                patient_identifier:
                  type: string
                  example: '+201012345678'
                assistance_type:
                  type: string
                  enum:
                  - PASSWORD_RECOVERY_AND_OTP_HELP
      responses:
        '200':
          description: Generic constant-time acceptance response
  /users/me:
    get:
      tags:
      - 02-Users-and-Clinic-Settings
      operationId: getCurrentUserProfile
      summary: 'Op 13: Get authenticated user profile and computed age via v_users_with_age'
      security:
      - BearerAuth: []
      responses:
        '200':
          description: Current user profile
          content:
            application/json:
              schema:
                $ref: '#/components/schemas/UserProfileResponse'
    patch:
      tags:
      - 02-Users-and-Clinic-Settings
      operationId: updateCurrentUserProfile
      summary: 'Op 14: Update profile details, font_scale_preset, high_contrast, or emergency contacts'
      security:
      - BearerAuth: []
      requestBody:
        required: true
        content:
          application/json:
            schema:
              type: object
              properties:
                full_name_ar:
                  type: string
                font_scale_preset:
                  type: string
                  enum:
                  - NORMAL
                  - LARGE
                  - EXTRA_LARGE
                high_contrast_enabled:
                  type: boolean
                chronic_conditions_ar:
                  type: array
                  items:
                    type: string
                allergies_ar:
                  type: array
                  items:
                    type: string
      responses:
        '200':
          description: Updated user profile
  /users/me/erase:
    delete:
      tags:
      - 02-Users-and-Clinic-Settings
      operationId: eraseUserAccountPii
      summary: 'Op 15: Immediate PII scrubbing & 5-year pseudonymized clinical archival (Egyptian Law 151/2020 Art. 36 - Screen
        12)'
      security:
      - BearerAuth: []
      responses:
        '200':
          description: Account PII scrubbed and tokens revoked
  /users/me/heartbeat:
    post:
      tags:
      - 02-Users-and-Clinic-Settings
      operationId: recordPatientOnlineHeartbeat
      summary: 'Op 16: Update patient_profiles.last_online_at to prevent false missed-dose panic when offline (Screen 43 &
        45)'
      security:
      - BearerAuth: []
      responses:
        '200':
          description: Heartbeat timestamp updated
  /doctors/me/verification-documents:
    post:
      tags:
      - 02-Users-and-Clinic-Settings
      operationId: uploadDoctorSyndicateDocuments
      summary: 'Op 17: Upload or re-upload Egyptian Medical Syndicate license (Screen 12 & Screen 42)'
      security:
      - BearerAuth: []
      requestBody:
        required: true
        content:
          multipart/form-data:
            schema:
              type: object
              required:
              - syndicate_card_image
              - national_id_image
              - syndicate_number
              properties:
                syndicate_number:
                  type: string
                syndicate_card_image:
                  type: string
                  format: binary
                national_id_image:
                  type: string
                  format: binary
      responses:
        '202':
          description: Documents queued for Admin verification
  /doctors/me/clinic-settings:
    get:
      tags:
      - 02-Users-and-Clinic-Settings
      operationId: getDoctorClinicSettings
      summary: 'Op 18: Retrieve doctor clinic hours, consultation fee, and emergency escalation toggle (Screen 40)'
      security:
      - BearerAuth: []
      responses:
        '200':
          description: Doctor clinic configuration
    patch:
      tags:
      - 02-Users-and-Clinic-Settings
      operationId: updateDoctorClinicSettings
      summary: 'Op 19: Update doctor clinic working hours and teleconsultation availability (Screen 40)'
      security:
      - BearerAuth: []
      requestBody:
        required: true
        content:
          application/json:
            schema:
              type: object
              properties:
                clinic_name_ar:
                  type: string
                clinic_address_ar:
                  type: string
                consultation_fee_egp:
                  type: number
                accepts_emergency_calls:
                  type: boolean
                working_days:
                  type: array
                  items:
                    type: integer
      responses:
        '200':
          description: Clinic settings updated
  /medications:
    get:
      tags:
      - 03-Medications-and-Doses
      operationId: listPatientMedications
      summary: 'Op 20: List active and PRN medications with schedules and pill stock for a patient'
      security:
      - BearerAuth: []
      parameters:
      - name: patient_user_id
        in: query
        required: true
        schema:
          type: string
          format: uuid
      responses:
        '200':
          description: List of patient medications
    post:
      tags:
      - 03-Medications-and-Doses
      operationId: createMedicationWithSchedules
      summary: 'Op 21: Create medication with atomic ScheduleCreateItem (UUIDv7) & DDInter 2.0 DDI check'
      security:
      - BearerAuth: []
      parameters:
      - $ref: '#/components/parameters/IdempotencyKeyHeader'
      requestBody:
        required: true
        content:
          application/json:
            schema:
              $ref: '#/components/schemas/MedicationCreateRequest'
      responses:
        '201':
          description: Medication and schedules created
          content:
            application/json:
              schema:
                $ref: '#/components/schemas/MedicationResponse'
        '409':
          description: Major or Contraindicated Drug-Drug Interaction detected
          content:
            application/json:
              schema:
                $ref: '#/components/schemas/ErrorResponse'
  /medications/{medication_id}:
    get:
      tags:
      - 03-Medications-and-Doses
      operationId: getMedicationDetails
      summary: 'Op 22: Get single medication details, ATC classification, and adherence stats'
      security:
      - BearerAuth: []
      parameters:
      - name: medication_id
        in: path
        required: true
        schema:
          type: string
          format: uuid
      responses:
        '200':
          description: Medication details
          content:
            application/json:
              schema:
                $ref: '#/components/schemas/MedicationResponse'
    patch:
      tags:
      - 03-Medications-and-Doses
      operationId: updateMedicationAndSchedules
      summary: 'Op 23: Update dosage, pill stock, or schedule times with DDI re-validation'
      security:
      - BearerAuth: []
      parameters:
      - name: medication_id
        in: path
        required: true
        schema:
          type: string
          format: uuid
      requestBody:
        required: true
        content:
          application/json:
            schema:
              $ref: '#/components/schemas/MedicationCreateRequest'
      responses:
        '200':
          description: Medication updated
    delete:
      tags:
      - 03-Medications-and-Doses
      operationId: discontinueMedication
      summary: 'Op 24: Soft-delete/discontinue medication and cancel pending future dose alarms'
      security:
      - BearerAuth: []
      parameters:
      - name: medication_id
        in: path
        required: true
        schema:
          type: string
          format: uuid
      responses:
        '204':
          description: Medication discontinued
  /medications/catalog/search:
    get:
      tags:
      - 03-Medications-and-Doses
      operationId: searchEgyptianDrugCatalog
      summary: 'Op 25: Server-side search across 25,000 Egyptian drugs + WHO ATC codes'
      security:
      - BearerAuth: []
      parameters:
      - name: q
        in: query
        required: true
        schema:
          type: string
          minLength: 2
      responses:
        '200':
          description: Matching Egyptian drugs with ATC codes and active ingredients
  /medications/doses/today:
    get:
      tags:
      - 03-Medications-and-Doses
      operationId: getTodayDoseTimeline
      summary: 'Op 26: Retrieve today''s chronological dose timeline (Scheduled + PRN)'
      security:
      - BearerAuth: []
      parameters:
      - name: patient_user_id
        in: query
        required: true
        schema:
          type: string
          format: uuid
      responses:
        '200':
          description: Today's dose logs
  /medications/doses/action:
    post:
      tags:
      - 03-Medications-and-Doses
      operationId: recordDoseAction
      summary: 'Op 27: Record TAKE, SNOOZE, or SKIP (protected by trg_dose_logs_state_machine)'
      security:
      - BearerAuth: []
      parameters:
      - $ref: '#/components/parameters/IdempotencyKeyHeader'
      requestBody:
        required: true
        content:
          application/json:
            schema:
              $ref: '#/components/schemas/DoseActionRequest'
      responses:
        '200':
          description: Dose status updated and stock decremented atomically
  /ocr/prescriptions/scan:
    post:
      tags:
      - 04-Prescription-OCR
      operationId: scanPrescriptionImage
      summary: 'Op 28: Upload prescription image for Qwen2-VL-7B-Instruct-AWQ + RapidFuzz extraction'
      security:
      - BearerAuth: []
      requestBody:
        required: true
        content:
          multipart/form-data:
            schema:
              type: object
              required:
              - patient_user_id
              - image
              properties:
                patient_user_id:
                  type: string
                  format: uuid
                image:
                  type: string
                  format: binary
      responses:
        '202':
          description: OCR extraction completed or queued
  /ocr/prescriptions/{job_id}:
    get:
      tags:
      - 04-Prescription-OCR
      operationId: getPrescriptionOcrResult
      summary: 'Op 29: Get extracted drugs, confidence scores, and DDInter 2.0 interaction alerts'
      security:
      - BearerAuth: []
      parameters:
      - name: job_id
        in: path
        required: true
        schema:
          type: string
          format: uuid
      responses:
        '200':
          description: Structured OCR extraction result
  /ocr/prescriptions/{job_id}/confirm:
    post:
      tags:
      - 04-Prescription-OCR
      operationId: confirmAndImportOcrMedications
      summary: 'Op 30: Confirm human-reviewed OCR items and create active medication schedules'
      security:
      - BearerAuth: []
      parameters:
      - name: job_id
        in: path
        required: true
        schema:
          type: string
          format: uuid
      requestBody:
        required: true
        content:
          application/json:
            schema:
              type: object
              required:
              - approved_medications
              properties:
                approved_medications:
                  type: array
                  items:
                    $ref: '#/components/schemas/MedicationCreateRequest'
      responses:
        '201':
          description: Medications imported into patient schedule
  /voice/command:
    post:
      tags:
      - 05-Voice-Assistant
      operationId: processArabicVoiceCommand
      summary: 'Op 31: Process Egyptian Arabic audio via Faster-Whisper + JointMARBERT (8 intents / 19 BIO tags)'
      security:
      - BearerAuth: []
      requestBody:
        required: true
        content:
          multipart/form-data:
            schema:
              type: object
              required:
              - patient_user_id
              - audio_wav
              properties:
                patient_user_id:
                  type: string
                  format: uuid
                audio_wav:
                  type: string
                  format: binary
      responses:
        '200':
          description: Parsed intent, BIO slots, confidence, and spoken Arabic reply
  /voice/tts:
    post:
      tags:
      - 05-Voice-Assistant
      operationId: synthesizeEgyptianArabicSpeech
      summary: 'Op 32: Synthesize warm Egyptian Arabic voice response (ar-EG)'
      security:
      - BearerAuth: []
      requestBody:
        required: true
        content:
          application/json:
            schema:
              type: object
              required:
              - text_ar
              properties:
                text_ar:
                  type: string
                speech_rate:
                  type: number
                  default: 0.9
      responses:
        '200':
          description: Audio stream returned
  /vitals:
    post:
      tags:
      - 06-Vitals-and-BLE-Devices
      operationId: recordVitalReading
      summary: 'Op 33: Log vital reading (Manual, Voice, or BLE GATT) and evaluate emergency thresholds'
      security:
      - BearerAuth: []
      parameters:
      - $ref: '#/components/parameters/IdempotencyKeyHeader'
      requestBody:
        required: true
        content:
          application/json:
            schema:
              $ref: '#/components/schemas/VitalReadingCreateRequest'
      responses:
        '201':
          description: Vital reading stored and CSS v2.5 recalculated
    get:
      tags:
      - 06-Vitals-and-BLE-Devices
      operationId: listVitalReadings
      summary: 'Op 34: List patient vital readings filtered by vital_type and date window'
      security:
      - BearerAuth: []
      parameters:
      - name: patient_user_id
        in: query
        required: true
        schema:
          type: string
          format: uuid
      - name: vital_type
        in: query
        required: false
        schema:
          type: string
      responses:
        '200':
          description: List of vital readings
  /vitals/analytics:
    get:
      tags:
      - 06-Vitals-and-BLE-Devices
      operationId: getClinicalStabilityAnalytics
      summary: 'Op 35: Compute smooth CSS v2.5 score, SD variability, and Beta-Blocker Bradycardia cap'
      security:
      - BearerAuth: []
      parameters:
      - name: patient_user_id
        in: query
        required: true
        schema:
          type: string
          format: uuid
      - name: window_days
        in: query
        required: false
        schema:
          type: integer
          default: 7
      responses:
        '200':
          description: Clinical Stability Score v2.5 breakdown
          content:
            application/json:
              schema:
                $ref: '#/components/schemas/ClinicalStabilityAnalyticsResponse'
  /vitals/ble-devices:
    post:
      tags:
      - 06-Vitals-and-BLE-Devices
      operationId: registerBleMedicalDevice
      summary: 'Op 36: Register paired BLE GATT medical device (0x1810 BP / 0x1808 Glucose / 0x180D HR - Screen 46)'
      security:
      - BearerAuth: []
      requestBody:
        required: true
        content:
          application/json:
            schema:
              type: object
              required:
              - patient_user_id
              - mac_address
              - gatt_service_uuid
              - manufacturer_name
              properties:
                patient_user_id:
                  type: string
                  format: uuid
                mac_address:
                  type: string
                gatt_service_uuid:
                  type: string
                  enum:
                  - '0x1810'
                  - '0x1808'
                  - '0x180D'
                  - '0x1822'
                manufacturer_name:
                  type: string
      responses:
        '201':
          description: BLE medical device registered
  /vitals/ble-devices/{device_id}:
    delete:
      tags:
      - 06-Vitals-and-BLE-Devices
      operationId: unpairBleMedicalDevice
      summary: 'Op 37: Unpair and remove BLE medical device (Screen 46)'
      security:
      - BearerAuth: []
      parameters:
      - name: device_id
        in: path
        required: true
        schema:
          type: string
          format: uuid
      responses:
        '204':
          description: BLE device unpaired
  /sos/trigger:
    post:
      tags:
      - 07-Emergency-SOS-and-LiveKit
      operationId: triggerEmergencySos
      summary: 'Op 38: Trigger Level 1 Check-In or Level 2 Critical SOS (supports nullable indoor GPS fallback)'
      security:
      - BearerAuth: []
      requestBody:
        required: true
        content:
          application/json:
            schema:
              $ref: '#/components/schemas/SosTriggerRequest'
      responses:
        '201':
          description: SOS incident created and broadcast to Care Circle
  /sos/{incident_id}:
    get:
      tags:
      - 07-Emergency-SOS-and-LiveKit
      operationId: getSosIncidentDetails
      summary: 'Op 39: Get SOS incident status, GPS trail, and responder acknowledgments (Screen 44)'
      security:
      - BearerAuth: []
      parameters:
      - name: incident_id
        in: path
        required: true
        schema:
          type: string
          format: uuid
      responses:
        '200':
          description: SOS incident state and breadcrumb trail
  /sos/{incident_id}/location:
    post:
      tags:
      - 07-Emergency-SOS-and-LiveKit
      operationId: appendSosGpsBreadcrumb
      summary: 'Op 40: Append live GPS breadcrumb to active SOS incident'
      security:
      - BearerAuth: []
      parameters:
      - name: incident_id
        in: path
        required: true
        schema:
          type: string
          format: uuid
      requestBody:
        required: true
        content:
          application/json:
            schema:
              type: object
              required:
              - latitude
              - longitude
              - battery_percent
              properties:
                latitude:
                  type: number
                longitude:
                  type: number
                accuracy_m:
                  type: number
                battery_percent:
                  type: integer
      responses:
        '200':
          description: GPS breadcrumb recorded and broadcast via Socket.IO
  /sos/{incident_id}/acknowledge:
    post:
      tags:
      - 07-Emergency-SOS-and-LiveKit
      operationId: acknowledgeSosIncident
      summary: 'Op 41: Caregiver or Doctor claims active responder ownership (''أنا في الطريق'' - Screen 44)'
      security:
      - BearerAuth: []
      parameters:
      - name: incident_id
        in: path
        required: true
        schema:
          type: string
          format: uuid
      responses:
        '200':
          description: Responder acknowledgement broadcast to all Care Circle members
  /sos/{incident_id}/resolve:
    post:
      tags:
      - 07-Emergency-SOS-and-LiveKit
      operationId: resolveSosIncident
      summary: 'Op 42: Mark SOS incident resolved with outcome note and stop LiveKit Egress recording'
      security:
      - BearerAuth: []
      parameters:
      - name: incident_id
        in: path
        required: true
        schema:
          type: string
          format: uuid
      requestBody:
        required: true
        content:
          application/json:
            schema:
              type: object
              required:
              - resolution_notes_ar
              properties:
                resolution_notes_ar:
                  type: string
      responses:
        '200':
          description: Incident resolved
  /sos/{incident_id}/cancel:
    post:
      tags:
      - 07-Emergency-SOS-and-LiveKit
      operationId: cancelSosFalseAlarm
      summary: 'Op 43: Patient cancels SOS during countdown or marks false alarm (''أنا بخير'')'
      security:
      - BearerAuth: []
      parameters:
      - name: incident_id
        in: path
        required: true
        schema:
          type: string
          format: uuid
      responses:
        '200':
          description: SOS cancelled
  /sos/{incident_id}/webrtc-token:
    get:
      tags:
      - 07-Emergency-SOS-and-LiveKit
      operationId: getSosLiveKitToken
      summary: 'Op 44: Issue LiveKit SFU WebRTC room token + TURN credentials for emergency audio/video'
      security:
      - BearerAuth: []
      parameters:
      - name: incident_id
        in: path
        required: true
        schema:
          type: string
          format: uuid
      responses:
        '200':
          description: LiveKit JWT token and ICE/TURN server list
  /care-circle/qr-token:
    post:
      tags:
      - 08-Care-Circle-and-Permissions
      operationId: generateCareCircleQrToken
      summary: 'Op 45: Generate ephemeral 5-minute single-use QR pairing token (Screen 28)'
      security:
      - BearerAuth: []
      responses:
        '201':
          description: Ephemeral QR token generated
  /care-circle/join:
    post:
      tags:
      - 08-Care-Circle-and-Permissions
      operationId: joinCareCircleViaQrOrCode
      summary: 'Op 46: Caregiver or Doctor scans QR token to link with Patient (Screen 13 & Screen 29)'
      security:
      - BearerAuth: []
      requestBody:
        required: true
        content:
          application/json:
            schema:
              type: object
              required:
              - qr_token
              - relationship_label_ar
              properties:
                qr_token:
                  type: string
                relationship_label_ar:
                  type: string
                  example: الابن الأكبر
      responses:
        '201':
          description: Care circle link established
  /care-circle/members:
    get:
      tags:
      - 08-Care-Circle-and-Permissions
      operationId: listCareCircleMembers
      summary: 'Op 47: List all linked Caregivers and Doctors for a patient (or all linked patients for Screen 43)'
      security:
      - BearerAuth: []
      parameters:
      - name: patient_user_id
        in: query
        required: false
        schema:
          type: string
          format: uuid
      responses:
        '200':
          description: Linked care circle members and granular permission flags
  /care-circle/links/{link_id}:
    patch:
      tags:
      - 08-Care-Circle-and-Permissions
      operationId: updateCareCirclePermissions
      summary: 'Op 48: Toggle can_view_location, can_edit_meds, can_view_vitals, or escalation priority (Screen 33)'
      security:
      - BearerAuth: []
      parameters:
      - name: link_id
        in: path
        required: true
        schema:
          type: string
          format: uuid
      requestBody:
        required: true
        content:
          application/json:
            schema:
              type: object
              properties:
                can_receive_med_alerts:
                  type: boolean
                  description: DB column in care_circle_links (Table 06)
                can_view_daily_vitals:
                  type: boolean
                  description: DB column in care_circle_links (Table 06)
                can_receive_sos_alerts:
                  type: boolean
                  description: DB column in care_circle_links (Table 06)
                can_edit_med_schedule:
                  type: boolean
                  description: DB column in care_circle_links (Table 06)
                can_view_location:
                  type: boolean
                  description: Alias mapped to can_receive_sos_alerts
                can_edit_meds:
                  type: boolean
                  description: Alias mapped to can_edit_med_schedule
                can_view_vitals:
                  type: boolean
                  description: Alias mapped to can_view_daily_vitals
                receive_missed_dose_alerts:
                  type: boolean
                  description: Alias mapped to can_receive_med_alerts
                is_primary_supervisor:
                  type: boolean
      responses:
        '200':
          description: Permissions updated
    delete:
      tags:
      - 08-Care-Circle-and-Permissions
      operationId: revokeCareCircleLink
      summary: 'Op 49: Revoke Caregiver/Doctor link & immediately evict all SIDs across Uvicorn workers via Redis'
      security:
      - BearerAuth: []
      parameters:
      - name: link_id
        in: path
        required: true
        schema:
          type: string
          format: uuid
      responses:
        '204':
          description: Link revoked and active Socket.IO rooms evicted in < 500ms
  /chat/rooms:
    get:
      tags:
      - 09-Chat-Notes-and-Appointments
      operationId: listChatRooms
      summary: 'Op 50: List patient-doctor-caregiver chat rooms with unread counts (Screen 16 & Screen 30)'
      security:
      - BearerAuth: []
      responses:
        '200':
          description: List of chat rooms
    post:
      tags:
      - 09-Chat-Notes-and-Appointments
      operationId: createOrGetChatRoom
      summary: 'Op 51: Create or retrieve encrypted chat room within an active care circle'
      security:
      - BearerAuth: []
      requestBody:
        required: true
        content:
          application/json:
            schema:
              type: object
              required:
              - patient_user_id
              - participant_user_id
              properties:
                patient_user_id:
                  type: string
                  format: uuid
                participant_user_id:
                  type: string
                  format: uuid
      responses:
        '200':
          description: Chat room details
  /chat/rooms/{room_id}/messages:
    get:
      tags:
      - 09-Chat-Notes-and-Appointments
      operationId: listChatMessages
      summary: 'Op 52: Paginate messages in a chat room using UUIDv7 cursor'
      security:
      - BearerAuth: []
      parameters:
      - name: room_id
        in: path
        required: true
        schema:
          type: string
          format: uuid
      - name: before_id
        in: query
        required: false
        schema:
          type: string
          format: uuid
      responses:
        '200':
          description: Chat message history
    post:
      tags:
      - 09-Chat-Notes-and-Appointments
      operationId: sendChatMessage
      summary: 'Op 53: Send text or voice-note message and broadcast to room'
      security:
      - BearerAuth: []
      parameters:
      - name: room_id
        in: path
        required: true
        schema:
          type: string
          format: uuid
      requestBody:
        required: true
        content:
          application/json:
            schema:
              type: object
              required:
              - id
              - content_text
              properties:
                id:
                  type: string
                  format: uuid
                content_text:
                  type: string
                attachment_url:
                  type:
                  - string
                  - 'null'
      responses:
        '201':
          description: Message sent
  /doctor-notes:
    get:
      tags:
      - 09-Chat-Notes-and-Appointments
      operationId: listDoctorClinicalNotes
      summary: 'Op 54: List structured clinical notes and care recommendations (Screen 15 & Screen 32)'
      security:
      - BearerAuth: []
      parameters:
      - name: patient_user_id
        in: query
        required: true
        schema:
          type: string
          format: uuid
      responses:
        '200':
          description: Structured doctor notes
    post:
      tags:
      - 09-Chat-Notes-and-Appointments
      operationId: createDoctorClinicalNote
      summary: 'Op 55: Doctor creates structured SOAP clinical note (requires amr=[''pwd'',''totp''])'
      security:
      - BearerAuth: []
      requestBody:
        required: true
        content:
          application/json:
            schema:
              type: object
              required:
              - patient_user_id
              - assessment_ar
              - plan_recommendations_ar
              properties:
                patient_user_id:
                  type: string
                  format: uuid
                assessment_ar:
                  type: string
                plan_recommendations_ar:
                  type: string
                follow_up_date:
                  type:
                  - string
                  - 'null'
                  format: date
      responses:
        '201':
          description: Clinical note created
  /doctor-notes/{note_id}:
    patch:
      tags:
      - 09-Chat-Notes-and-Appointments
      operationId: updateDoctorClinicalNote
      summary: 'Op 56: Doctor updates or appends addendum to clinical note'
      security:
      - BearerAuth: []
      parameters:
      - name: note_id
        in: path
        required: true
        schema:
          type: string
          format: uuid
      requestBody:
        required: true
        content:
          application/json:
            schema:
              type: object
              properties:
                assessment_ar:
                  type: string
                plan_recommendations_ar:
                  type: string
      responses:
        '200':
          description: Clinical note updated
  /appointments:
    get:
      tags:
      - 09-Chat-Notes-and-Appointments
      operationId: listAppointments
      summary: 'Op 57: List upcoming and past clinic or teleconsultation appointments (Screen 39)'
      security:
      - BearerAuth: []
      responses:
        '200':
          description: Appointment list
    post:
      tags:
      - 09-Chat-Notes-and-Appointments
      operationId: bookAppointment
      summary: 'Op 58: Book clinic or teleconsultation appointment with linked doctor (Screen 39)'
      security:
      - BearerAuth: []
      requestBody:
        required: true
        content:
          application/json:
            schema:
              type: object
              required:
              - patient_user_id
              - doctor_user_id
              - scheduled_at
              - appointment_type
              properties:
                patient_user_id:
                  type: string
                  format: uuid
                doctor_user_id:
                  type: string
                  format: uuid
                scheduled_at:
                  type: string
                  format: date-time
                appointment_type:
                  type: string
                  enum:
                  - IN_CLINIC
                  - TELECONSULTATION
                  - HOME_VISIT
                reason_ar:
                  type: string
      responses:
        '201':
          description: Appointment booked
  /appointments/{appointment_id}:
    patch:
      tags:
      - 09-Chat-Notes-and-Appointments
      operationId: updateAppointmentStatus
      summary: 'Op 59: Confirm, reschedule, or cancel appointment'
      security:
      - BearerAuth: []
      parameters:
      - name: appointment_id
        in: path
        required: true
        schema:
          type: string
          format: uuid
      requestBody:
        required: true
        content:
          application/json:
            schema:
              type: object
              properties:
                status:
                  type: string
                  enum:
                  - CONFIRMED
                  - RESCHEDULED
                  - COMPLETED
                  - CANCELLED
                scheduled_at:
                  type: string
                  format: date-time
      responses:
        '200':
          description: Appointment updated
  /sync/dead-letter/{dead_letter_id}/resolve:
    post:
      tags:
      - 10-Routine-Pharmacy-Sync-and-Admin
      operationId: resolveQuarantinedDeadLetterAction
      summary: 'Op 60: Resolve quarantined offline sync conflict (REPLACE_EXISTING_MEDICATION | CANCEL_ADDITION | DOCTOR_OVERRIDE)'
      security:
      - BearerAuth: []
      parameters:
      - name: dead_letter_id
        in: path
        required: true
        schema:
          type: string
          format: uuid
      requestBody:
        required: true
        content:
          application/json:
            schema:
              type: object
              required:
              - resolution_choice
              properties:
                resolution_choice:
                  type: string
                  enum:
                  - REPLACE_EXISTING_MEDICATION
                  - CANCEL_ADDITION
                  - REQUEST_DOCTOR_APPROVAL
      responses:
        '200':
          description: Dead-letter conflict resolved
  /routine/today:
    get:
      tags:
      - 10-Routine-Pharmacy-Sync-and-Admin
      operationId: getTodayRoutineChecklist
      summary: 'Op 61: Get daily routine checklist (hydration, walking, breathing, sleep - Screen 31)'
      security:
      - BearerAuth: []
      parameters:
      - name: patient_user_id
        in: query
        required: true
        schema:
          type: string
          format: uuid
      responses:
        '200':
          description: Today's routine items and completion progress
  /routine/logs:
    post:
      tags:
      - 10-Routine-Pharmacy-Sync-and-Admin
      operationId: logRoutineActivityCompletion
      summary: 'Op 62: Log completion of daily habit item and update CSS v2.5 engagement component'
      security:
      - BearerAuth: []
      requestBody:
        required: true
        content:
          application/json:
            schema:
              type: object
              required:
              - patient_user_id
              properties:
                patient_user_id:
                  type: string
                  format: uuid
                routine_date_local:
                  type: string
                  format: date
                water_completed:
                  type: boolean
                  description: Matches daily_routine_logs.water_completed (Table 32)
                movement_completed:
                  type: boolean
                  description: Matches daily_routine_logs.movement_completed (Table 32)
                rest_completed:
                  type: boolean
                  description: Matches daily_routine_logs.rest_completed (Table 32)
                habit_code:
                  type:
                  - string
                  - 'null'
                  enum:
                  - MORNING_WATER
                  - WALK_15_MIN
                  - BREATHING_EXERCISE
                  - BLOOD_PRESSURE_CHECK
                  - EARLY_SLEEP
                  - null
                completed:
                  type:
                  - boolean
                  - 'null'
      responses:
        '201':
          description: Routine completion recorded
  /pharmacy/orders:
    post:
      tags:
      - 10-Routine-Pharmacy-Sync-and-Admin
      operationId: createPharmacyRefillOrder
      summary: 'Op 63: Create medication refill order when stock <= threshold (Screen 47 / PH-30120)'
      security:
      - BearerAuth: []
      requestBody:
        required: true
        content:
          application/json:
            schema:
              type: object
              required:
              - patient_user_id
              - pharmacy_license_code
              - items
              - delivery_address_ar
              properties:
                patient_user_id:
                  type: string
                  format: uuid
                pharmacy_license_code:
                  type: string
                  example: PH-30120
                delivery_address_ar:
                  type: string
                items:
                  type: array
                  items:
                    type: object
                    required:
                    - medication_id
                    - quantity_boxes
                    properties:
                      medication_id:
                        type: string
                        format: uuid
                      quantity_boxes:
                        type: integer
                        minimum: 1
      responses:
        '201':
          description: Pharmacy refill order dispatched
    get:
      tags:
      - 10-Routine-Pharmacy-Sync-and-Admin
      operationId: listPharmacyRefillOrders
      summary: 'Op 64: List pharmacy refill orders for Patient, Caregiver, or Pharmacist Portal (Screen 47)'
      security:
      - BearerAuth: []
      responses:
        '200':
          description: Pharmacy refill order list
  /pharmacy/orders/{order_id}:
    patch:
      tags:
      - 10-Routine-Pharmacy-Sync-and-Admin
      operationId: updatePharmacyOrderStatus
      summary: 'Op 65: Pharmacist updates order status (PREPARING -> OUT_FOR_DELIVERY -> DELIVERED + auto stock replenish)'
      security:
      - BearerAuth: []
      parameters:
      - name: order_id
        in: path
        required: true
        schema:
          type: string
          format: uuid
      requestBody:
        required: true
        content:
          application/json:
            schema:
              type: object
              required:
              - status
              properties:
                status:
                  type: string
                  enum:
                  - PENDING
                  - ACCEPTED
                  - PREPARING
                  - READY_FOR_DELIVERY
                  - OUT_FOR_DELIVERY
                  - DELIVERED
                  - REJECTED
                  - CANCELLED
      responses:
        '200':
          description: Order status updated and pill inventory incremented on DELIVERED
  /sync/offline-batch:
    post:
      tags:
      - 10-Routine-Pharmacy-Sync-and-Admin
      operationId: syncOfflineOperationBatch
      summary: 'Op 66: Process offline FIFO queue with depends_on_action_id & Dead-Letter Quarantine (TABLE 34)'
      security:
      - BearerAuth: []
      requestBody:
        required: true
        content:
          application/json:
            schema:
              $ref: '#/components/schemas/OfflineSyncBatchRequest'
      responses:
        '200':
          description: Partial-success batch commit report with quarantined dead-letter IDs
          content:
            application/json:
              schema:
                $ref: '#/components/schemas/OfflineSyncBatchResponse'
  /notifications:
    get:
      tags:
      - 10-Routine-Pharmacy-Sync-and-Admin
      operationId: listUserNotifications
      summary: 'Op 67: List in-app notifications filtered by category (SOS, Doses, Vitals, System - Screen 38)'
      security:
      - BearerAuth: []
      responses:
        '200':
          description: Paginated notification list
  /notifications/{notification_id}/read:
    patch:
      tags:
      - 10-Routine-Pharmacy-Sync-and-Admin
      operationId: markNotificationRead
      summary: 'Op 68: Mark notification as read (Screen 38)'
      security:
      - BearerAuth: []
      parameters:
      - name: notification_id
        in: path
        required: true
        schema:
          type: string
          format: uuid
      responses:
        '200':
          description: Notification marked read
  /admin/doctors/pending:
    get:
      tags:
      - 10-Routine-Pharmacy-Sync-and-Admin
      operationId: listPendingDoctorVerifications
      summary: 'Op 69: Admin lists doctors awaiting Egyptian Medical Syndicate license verification (Screen 41)'
      security:
      - BearerAuth: []
      responses:
        '200':
          description: List of pending doctor verification requests
  /admin/doctors/{doctor_id}/verify:
    post:
      tags:
      - 10-Routine-Pharmacy-Sync-and-Admin
      operationId: decideDoctorVerification
      summary: 'Op 70: Admin approves or rejects doctor syndicate credentials (requires ADMIN + TOTP 2FA - Screen 41)'
      security:
      - BearerAuth: []
      parameters:
      - name: doctor_id
        in: path
        required: true
        schema:
          type: string
          format: uuid
      requestBody:
        required: true
        content:
          application/json:
            schema:
              type: object
              required:
              - decision
              - review_notes_ar
              properties:
                decision:
                  type: string
                  enum:
                  - VERIFIED
                  - REJECTED
                review_notes_ar:
                  type: string
      responses:
        '200':
          description: Doctor status updated and notification sent
```
