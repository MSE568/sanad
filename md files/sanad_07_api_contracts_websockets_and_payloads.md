# دليل عقود واجهات البرمجة والاتصال اللحظي وهياكل البيانات (`SANAD API Contracts, WebSockets & JSON Payloads — Aligned 100% with OpenAPI 3.1 v2.5.0-Audited`)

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
