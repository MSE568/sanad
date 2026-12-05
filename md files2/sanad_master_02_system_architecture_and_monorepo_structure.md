# وثيقة معمارية النظام الشاملة وهيكل ملفات المستودع الموحد (`SANAD Master 02: System Design, C4 Architecture, Sequence Diagrams & Complete Monorepo File Structure v2.5.0-Audited`)

**نطاق الملف المدمج (100% بدون أي اختصار):** يجمع هذا الملف المرجعي الواحد كلاً من: **(1) شجرة ملفات الـ `Monorepo` الكاملة للمشاريع الأربعة والبنية التحتية** + **(2) وثيقة تصميم النظام، القرارات المعمارية، مخطط الحاويات والشبكات الثلاث `Mermaid C4`، ومخططي تسلسل الطوارئ والمزامنة أوفلاين**.

# الجزء 1 (هيكل الملفات والمجلدات الشامل للمشاريع الأربعة Monorepo): دليل هيكل الملفات والمجلدات الشامل لمشروع سَنَد (`SANAD Complete Monorepo File Structure v2.5.0-Audited`)

**اسم المشروع:** سَنَد — معك في كل خطوة (`SANAD Smart Healthcare & Emergency Response System v2.5.0-Audited`)  
**الحقيقة الموحدة للموسوعة (`Single Source of Truth — SSOT`):**
* **4 مشاريع فرعية + طبقة البنية التحتية (`Monorepo`):**
  1. `sanad_mobile_app/` (Flutter Mobile — **45 شاشة موبايل** + ويدجت شاشة القفل)
  2. `sanad_web_portals/` (Flutter Web — بوابة الإدارة شاشة `41` + بوابة الصيدلية شاشة `47` = **47 شاشة إجمالاً**)
  3. `sanad_backend_api/` (Python FastAPI + **35 جدولاً علائقياً في PostgreSQL 16** + **70 عملية REST ذرية OpenAPI 3.1** + **6 أحداث Socket.IO**)
  4. `sanad_ai_engine/` (حاوية `vLLM OCR` المعزولة للإنتاج `L4` + حاوية `Voice AI` + ملف تشغيل مناقشة التخرج `Defense T4 Profile`)
  5. `infra/` (ملفات `Nginx`, `LiveKit`, `LiveKit Egress`, `CI/CD`, `.env.example`, `docker-compose.yml`)
* **17 وحدة إدارة حالة (`17 Blocs/Cubits`):** 15 في `lib/features/` + 2 في `lib/core/`.
* **11 صندوق تخزين مشفر (`11 Encrypted Hive CE Boxes`):** `typeId: 0` إلى `typeId: 10` + قاعدة بيانات الأدوية المصرية المفهرسة للقراءة فقط **`assets/data/egyptian_drugs_atc_fts.db` (`SQLite FTS5` — 25,000 دواء، تُنسخ إلى `ApplicationDocumentsDirectory` وتُقرأ عبر `Persistent Worker Isolate`)**.

## 1. شجرة جذر المستودع والبنية التحتية (`sanad_monorepo/`)

```text
sanad_monorepo/
├── .env.example                                     # كافة متغيرات البيئة والمفاتيح وبوابتي الـ SMS (VictoryLink الأساسية + Twilio الرديفة)
├── docker-compose.yml                               # تكوين الشبكات المعزولة (edge_net, app_net, data_net) + db-migrate + Nginx + Egress
├── .github/
│   └── workflows/
│       └── ci_cd_pipeline.yml                       # بوابات الاختبار الآلي وفحص تطابق الـ 70 عملية OpenAPI
├── infra/
│   ├── nginx/
│   │   └── nginx.conf                               # TLS 1.3 + ip_hash لـ Socket.IO + Proxy لـ LiveKit و Web Portals
│   └── livekit/
│       ├── livekit.yaml                             # إعدادات خادم WebRTC SFU و Coturn TURN
│       └── egress.yaml                              # إعدادات تسجيل مكالمات المستوى الثاني وتخزينها بـ S3 SSE-KMS
├── docs/                                            # الموسوعة الهندسية الكاملة (18 ملفاً: SANAD_00..17)
├── sanad_mobile_app/
├── sanad_web_portals/
├── sanad_backend_api/
└── sanad_ai_engine/
```

## 2. شجرة الملفات التفصيلية لتطبيق الموبايل (`sanad_mobile_app/`)

```text
sanad_mobile_app/
├── android/
│   ├── app/
│   │   ├── src/main/
│   │   │   ├── AndroidManifest.xml                  # allowBackup="false" + dataExtractionRules + بدون ACCESS_BACKGROUND_LOCATION
│   │   │   ├── kotlin/eg/gov/sanad/healthcare/
│   │   │   │   ├── MainActivity.kt                  # يسجل MethodChannel('eg.gov.sanad/biometric_keystore')
│   │   │   │   ├── BiometricKeystoreHelper.kt       # توقيع ECDSA P-256 عتادي عبر BiometricPrompt.CryptoObject
│   │   │   │   ├── SosForegroundLocationService.kt  # الخدمة الأمامية الوحيدة لبث موقع الطوارئ عند ضغط SOS
│   │   │   │   └── SosLockScreenWidgetProvider.kt   # ويدجت شاشة القفل والشاشة الرئيسية لإطلاق الطوارئ بلمسة واحدة
│   │   │   └── res/
│   │   │       ├── raw/ (medication_alarm_ar.mp3, emergency_siren_high.mp3)
│   │   │       └── xml/data_extraction_rules.xml    # منع استرجاع الملفات المشفرة على Android 12+
│   │   └── build.gradle
│   └── build.gradle
├── ios/
│   ├── Runner/
│   │   ├── Info.plist                               # يتضمن NSLocationAlwaysAndWhenInUseUsageDescription + HealthKit + VoIP
│   │   ├── Runner.entitlements                      # Critical Alerts & PushKit VoIP
│   │   ├── AppDelegate.swift                        # إبلاغ CallKit المتزامن الفوري عند وصول PushKit VoIP
│   │   └── SecureEnclaveBiometricSigner.swift       # توقيع ECDSA P-256 عبر Secure Enclave (.biometryCurrentSet)
│   └── Podfile
├── assets/
│   ├── fonts/ (Cairo/ & PlusJakartaSans/ — مدمجة محلياً بدون google_fonts)
│   ├── icons/
│   ├── illustrations/
│   ├── lottie/
│   ├── audio/
│   └── data/
│       └── egyptian_drugs_atc_fts.db                # قاعدة بيانات SQLite FTS5 (3.2MB) للـ 25,000 دواء مصري وأكواد ATC وLASA
│
├── lib/
│   ├── main.dart                                    # تهيئة SanadHiveInitializer.init() (Direct Boot Safe)، GetIt، و Bloc.observer
│   ├── app.dart                                     # ScreenUtilInit(406x848) + ElderlyTextScaler
│   ├── l10n/ (app_ar.arb, app_en.arb)
│   ├── core/
│   │   ├── bloc/
│   │   │   ├── app_bloc_observer.dart
│   │   │   ├── bloc_transformers.dart
│   │   │   └── connectivity_bloc/                   # [Bloc 02] ConnectivityBloc
│   │   ├── theme/
│   │   │   ├── sanad_theme.dart
│   │   │   └── accessibility_bloc/                  # [Bloc 01] AccessibilityCubit
│   │   ├── responsive/ (screen_util_config.dart, elderly_text_scaler.dart)
│   │   ├── storage/
│   │   │   ├── hive/
│   │   │   │   ├── hive_initializer.dart            # Exponential Backoff + Direct Boot Graceful Mode + Per-Box Recovery
│   │   │   │   ├── hive_box_names.dart
│   │   │   │   ├── hive_type_ids.dart               # 0..10
│   │   │   │   ├── adapters/ (11 Hive Models & *.g.dart)
│   │   │   │   └── offline_sync_queue_manager.dart  # Causal FIFO بـ UUIDv7 + منع Head-of-Line Blocking عبر depends_on_action_id
│   │   │   └── secure_storage_service.dart
│   │   ├── di/ (injection_container.dart)
│   │   ├── network/ (sanad_network_clients.dart, dio_client.dart, auth_token_interceptor.dart, idempotency_interceptor.dart, websocket_service.dart)
│   │   ├── constants/ (app_colors.dart, app_typography.dart, app_dimensions.dart, api_endpoints.dart, clinical_thresholds.dart)
│   │   ├── routing/ (app_router.dart, route_names.dart, role_navigation_guard.dart)
│   │   ├── services/
│   │   │   ├── audio_session_coordinator.dart       # يوقف AudioRecorder و TTS عند LiveKit ويعيد ضبط _currentMode بعد مقاطعات GSM
│   │   │   ├── local_notification_alarm_service.dart# يعيد جدولة المنبهات عند TIMEZONE_CHANGED ويفحص صلاحيات Android 14+
│   │   │   ├── ble_gatt_medical_service.dart        # محلل IEEE-11073 SFLOAT + RACP (0x2A52) وتحويل kPa->mmHg و mmol/L->mg/dL
│   │   │   ├── health_connect_kit_service.dart      # التكامل الرسمي لأجهزة Omron / Accu-Chek / Beurer / الساعات الذكية
│   │   │   ├── livekit_webrtc_call_service.dart
│   │   │   ├── callkit_voip_signaling_service.dart
│   │   │   ├── drug_interaction_checker_service.dart# ينسخ SQLite FTS5 للأقراص المحلية ويستعلم داخل Persistent Worker Isolate (< 1ms)
│   │   │   ├── hardware_biometric_channel.dart
│   │   │   ├── offline_voice_fallback_service.dart  # 4 أوامر صوتية محلية عبر speech_to_text عند انقطاع الإنترنت
│   │   │   ├── voice_recorder_waveform_service.dart
│   │   │   ├── tts_voice_service.dart
│   │   │   ├── location_gps_service.dart
│   │   │   └── pdf_report_generator.dart
│   │   └── widgets/
│   │
│   └── features/                                    # 9 وحدات (15 Feature Blocs + 2 Core = 17 Blocs تغطي 45 شاشة موبايل)
│       ├── onboarding_splash/                    # [Bloc 03] الشاشات 24، 23، 22، 21
│       ├── auth_and_registration/                # [Blocs 04, 05] الشاشات 20، 19، 18، 1، 33، 42، 8، 7، 2، 13
│       ├── patient_home_and_medications/         # [Blocs 06, 07, 08] الشاشات 17، 16، 27، 28، 32
│       ├── voice_assistant_ai/                   # [Bloc 09] مدمج في الشاشتين 17 و16
│       ├── health_record_and_vitals/             # [Blocs 10, 11] الشاشة 15 + شاشة 46 (domain/parsers/ieee_11073_parser.dart)
│       ├── emergency_sos/                        # [Bloc 12] الشاشات 6، 3، 5، 4
│       ├── care_circle_qr_and_chat/              # [Blocs 13, 14, 15] الشاشات 26، 30، 25، 29، 31 + شاشات المرافق 43، 44، 45
│       ├── profile_settings_and_support/         # [Bloc 16] الشاشات 9، 10، 11، 12، 14، 38، 39
│       └── doctor_clinical_portal/               # [Bloc 17] الشاشات 37، 35، 34، 36، 40
└── test/                                            # ble/ieee_11073_parser_test.dart & accessibility/elderly_text_scale_overflow_test.dart
```

## 3. شجرة ملفات بوابة الويب للإدارة والصيدلية (`sanad_web_portals/` — الشاشتان 41 و47)

```text
sanad_web_portals/
├── lib/
│   ├── main_web.dart
│   ├── admin_verification_portal/
│   │   ├── pages/admin_totp_2fa_login_page.dart             # تسجيل دخول الأدمن المحمي بـ TOTP 2FA (amr: ["pwd","totp"])
│   │   ├── pages/admin_doctor_certificates_review_page.dart # شاشة 41: مراجعة واعتماد شهادات الأطباء وتراخيص الصيدليات (Split Pane 50/50)
│   │   └── pages/admin_support_tickets_and_sos_monitor.dart # مراقبة تذاكر الدعم وبلاغات SOS غير المستجاب لها
│   └── pharmacy_refill_portal/
│       └── pages/pharmacy_refill_orders_dashboard_page.dart # شاشة 47: إدارة طلبات إعادة صرف الأدوية (PH-30120)
├── Dockerfile
└── pubspec.yaml
```

## 4. شجرة الملفات التفصيلية للخادم الخلفي (`sanad_backend_api/` — FastAPI + 35 Tables + 70 Operations)

```text
sanad_backend_api/
├── alembic/versions/0001_sanad_35_tables_production_schema.py
├── scripts/
│   ├── seed_egyptian_drugs_and_atc.py               # يبذر الـ 25,000 دواء + DDInter 2.0 (500 تفاعل) + LASA + يبني egyptian_drugs_atc_fts.db
│   └── verify_openapi_70_ops.py                     # يتحقق في CI من تطابق الـ 70 عملية OpenAPI 3.1
├── app/
│   ├── main.py
│   ├── core/ (config.py, database.py, security.py, rate_limiter.py, timezone_utils.py, metrics.py)
│   ├── models/                                      # الـ 35 جدولاً المرقمة فردياً في SANAD_10
│   ├── schemas/                                     # عقود Pydantic v2 (snake_case 100%) للـ 70 عملية
│   ├── api/v1/endpoints/                            # الـ 70 عملية الذرية الموثقة في SANAD_11
│   ├── services/
│   │   ├── ddi_checker_service.py                   # البوابات الثلاث: Overlap + Geriatric Cap + DDInter 2.0 Pairwise
│   │   ├── clinical_stability_calculator.py         # المعادلة السريرية المصححة CSS v2.5
│   │   ├── livekit_egress_service.py                # التسجيل مع موافقة الطرفين + Presigned URLs
│   │   ├── sms_and_fcm_dispatcher.py                # VictoryLink Egypt أساسي + Twilio رديف تلقائي خلال 8 ثوانٍ
│   │   └── audit_chain_service.py                   # Per-Stream Advisory Lock + SHA-256 Hash Chaining
│   ├── sockets/realtime_hub.py                      # Socket.IO AsyncRedisManager + تتبع SIDs + طرد فوري عبر 4 Workers
│   └── workers/ (celery_app.py, dose_reminder_tasks.py, grace_period_escalation_tasks.py, doctor_call_timeout_tasks.py)
├── tests/ (test_v25_critical_invariants.py, load/locustfile_sos_surge.py, unit/, integration/)
├── Dockerfile
└── requirements-backend.txt
```

## 5. شجرة الملفات التفصيلية لمحرك الذكاء الاصطناعي (`sanad_ai_engine/`)

```text
sanad_ai_engine/
├── notebooks/
│   ├── SANAD_Colab_Full_Pipeline_280K.ipynb         # تدريب وتقييم JointMARBERT على الـ 280K + Gold Set
│   └── SANAD_Defense_T4_Runner.ipynb                # ملف تشغيل مناقشة التخرج الآمن على Colab T4 (16GB / bitsandbytes NF4)
├── scripts/ (preprocess_and_clean_sanad.py, train_and_evaluate_sanad.py, evaluate_gold_human_set.py)
├── app/
│   ├── main.py                                      # FastAPI server (--port 8082)
│   ├── preprocessing/arabic_medical_cleaner.py      # منظف النص العربي الطبي ذي الـ 10 مراحل
│   ├── models/joint_marbert.py                      # UBC-NLP/MARBERTv2 (Intent + 19 BIO Slots + OOD Gate 0.75)
│   ├── services/ocr_vllm_service.py                 # عميل vLLM (Qwen2-VL-7B AWQ) + RapidFuzz + LASA Guard
│   ├── asr_whisper/faster_whisper_engine.py         # faster-whisper-large-v3-turbo (L4) / medium (Defense T4)
│   └── tts_arabic/piper_tts_synthesizer.py          # Piper TTS (ar_JO-kareem-medium ONNX الرسمي)
├── Dockerfile
├── requirements-ai.txt                              # بيئة الإنتاج (NVIDIA L4)
└── requirements-ai-t4-defense.txt                   # بيئة مناقشة التخرج (Colab T4 بدون vLLM/AutoAWQ)
```

# الجزء 2 (تصميم النظام والمعمارية الهندسية ومخططات C4 والتسلسل): وثيقة تصميم النظام والمعمارية الهندسية لتطبيق سَنَد (`SANAD System Design & Production Architecture v2.5.0-Audited`)

**اسم النظام:** سَنَد — نظام المتابعة الطبية والتنبيه الذكي والاستجابة للطوارئ لكبار السن (`SANAD Smart Healthcare & Emergency Response System`)  
**الإصدار المعماري الموحد (`SSOT`):** `v2.5.0-Audited`  
**الأرقام المعمارية الموحدة:** **18 ملفاً هندسياً** | **35 جدولاً علائقياً في PostgreSQL 16** | **47 شاشة (`37 أساسية + 10 تكميلية`)** | **17 `Bloc/Cubit`** | **11 صندوق `Hive CE` مشفراً + فهرس `SQLite FTS5` للأدوية (`25,000` دواء)** | **70 عملية `OpenAPI 3.1` ذرية** + **6 أحداث `Socket.IO`**.

## 1. القرارات المعمارية الحاسمة (`Definitive Architectural Decisions`)

1. **التخزين المحلي الموحد في الموبايل (`Encrypted Hive CE + Read-Only SQLite FTS5 in Persistent Isolate`):**
   * تُخزن كافة بيانات المستخدم والأدوية والسجل الصحي في **11 صندوقاً مشفراً بـ `AES-256`** داخل **`hive_ce` (`^2.8.0+2`)** مع آلية **`Direct Boot Graceful Degradation`** التي تمنع انهيار التطبيق أو مسح مفتاح التشفير عند إيقاظ التطبيق بالخلفية والهاتف مقفول.
   * يُشحن قاموس الأدوية المصرية (`25,000+` دواء + أكواد `WHO ATC` + مجموعات `LASA`) كقاعدة بيانات `SQLite FTS5` للقراءة فقط (`assets/data/egyptian_drugs_atc_fts.db` بحجم `~3.2 MB`) تُنسخ مرة واحدة إلى `ApplicationDocumentsDirectory` ويُستعلم عنها عبر **`Persistent Worker Isolate`** بأقل من `1ms` وبدون أي استهلاك لذاكرة الواجهة.
2. **التقنية المعتمدة للخادم الخلفي (`100% Python FastAPI + PostgreSQL 16 [35 Tables] + Redis 7 + Celery`):**
   * يعمل الخادم الخلفي بـ `FastAPI` (`4 Uvicorn Workers`) و`SQLAlchemy 2.0 Async` (مع `selectinload` المسبق لمنع `MissingGreenlet`) و`Alembic` في حاوية ترحيل مستقلة (`sanad-db-migrate`).
   * يعمل `Socket.IO` بـ **`AsyncRedisManager`** مع تتبع جلسات المستخدمين (`SIDs`) في Redis لضمان البث والطرد الفوري عند إلغاء الربط عبر جميع العمال الأربعة (`realtime_hub.py`).
3. **عزل أحمال الذكاء الاصطناعي والواقعية العتادية (`Decoupled AI Services & Two Hardware Profiles`):**
   * في الإنتاج (`NVIDIA L4 24GB — sm_89`): تُعزل حاوية **`vLLM` (`Qwen2-VL-7B AWQ` بسقف `55% VRAM`)** عن حاوية الصوت (`faster-whisper + JointMARBERT + Piper`) لمنع `CUDA OOM`.
   * في مناقشة التخرج (`Colab T4 16GB — sm_75`): يُستخدم ملف تشغيل **`Defense T4 Profile`** (`bitsandbytes 4-bit NF4` بدون `vLLM/AutoAWQ`) لضمان استقرار كامل على كارت `T4` الذي لا يدعم `FlashAttention-2`.
4. **الفصل بين بيئة المناقشة وبيئة الإنتاج عالية التوفر (`Defense/MVP Profile vs. Production HA Profile`):**
   * بيئة المناقشة تعمل بعقدة واحدة محصنة شبكياً (`data_net` معزولة تماماً بخاصية `internal: true` بدون منافذ مفتوحة على المضيف) مع أرشفة `WAL` آلية.
   * بيئة الإنتاج (`10,000+` مريض) تُرقى إلى `PostgreSQL Primary + Streaming Read Replica` و`Redis Sentinel (3 Nodes)` وبوابتي SMS مزدوجتين (`VictoryLink Egypt` أساسي + `Twilio` رديف تلقائي خلال 8 ثوانٍ).
5. **توحيد الهويات والشخصيات المرجعية (`Canonical Egypt Personas — 2026`):**
   * **المريض:** `عم أحمد بن عبد الرحمن المنشاوي` (مواليد `15 مارس 1954` — **`72 سنة`** في 2026، الهاتف `+20 10 1234 5678`، العنوان: `شارع 9، المعادي، القاهرة`، المعرف العام: `SND-84920`، الملف السريري: `PAT-20481`).
   * **المرافق العائلي الأساسي (الابن الأول):** `محمد أحمد المنشاوي` (`CG-20451`، `+20 10 9988 7711`)، والمشرف الثاني (الابن الطبيب): `د. طارق أحمد المنشاوي` (`CG-20452`).
   * **الأطباء المعالجون:** `د. أحمد محمد الهاشمي` (`DOC-04410` — استشاري الباطنة والقلب، طب قصر العيني) و`د. طارق المنصور` (`DOC-10245` — استشاري القلب والأوعية الدموية).
   * **الصيدلية المعتمدة:** `صيدلية الشفاء الحديثة` (`PH-30120` — المعادي، القاهرة).

## 2. جدول التحول من المسودة القديمة (`14 Sections`) إلى المنظومة الكاملة (`47 Screens`)

| القسم في البيانات القديمة (`14 Sections`) | حالته في المنظومة الإنتاجية | التنفيذ الفعلي في الشاشات والـ Backend |
| :--- | :--- | :--- |
| `01_medication_reminders` | **قسم أساسي أول (Core 1)** | شاشات 17، 16، 27، 28 + دعم الجرعات اليومية والأسبوعية و`PRN` + إعادة جدولة التوقيت الصيفي المصري (`TIMEZONE_CHANGED`) |
| `02_family_notifications_missed_dose` | **قسم أساسي ثانٍ (Core 2)** | شاشة 45 (تصعيد الجرعة الفائتة الذكي مع التمييز بين مريض متصل ومريض أوفلاين عبر `last_online_at`) |
| `03_emergency_sos` | **قسم أساسي ثالث (Core 3)** | شاشات 6، 3، 5، 4 للمريض + شاشة 44 (خريطة تتبع الطوارئ الحية للمرافق) + `LiveKit WebRTC + Egress + Coturn TURN` |
| `04_health_dashboard_records` | **قسم أساسي رابع (Core 4)** | شاشة 15 (`السجل الصحي` بمعادلة `CSS v2.5` + سياق السكر + تصدير `PDF`) وشاشة 34 لبوابة الطبيب |
| `05_ocr_camera_medicine_confirm` | **قسم أساسي خامس (Core 5)** | شاشة 17 و32 عبر `Qwen2-VL + RapidFuzz (>=88%) + LASA Guard` + فحص `ATC & DDInter 2.0` |
| `06_stock_counter_pharmacy` | **قسم أساسي سادس (Core 6)** | شاشة 27 (خصم آمن `GREATEST(0, stock - qty)` + `طلب إعادة صرف`) + شاشة 47 (بوابة ويب الصيدلية `PH-30120`) |
| `07_mental_health_daily_checkin` | **مدمج في الترحيب والردود السريعة** | شاشة 17 (`مرحبًا يا عم أحمد`) وشاشة 31 (`أنا بخير والحمد لله`) |
| `08_vital_signs_ble_smartwatch` | **مدمج مع شاشة إقران الأجهزة** | شاشة 46 (`BLE GATT 0x1810/0x1822/0x1808 + RACP 0x2A52` + المسار الرسمي `Health Connect / HealthKit` لأجهزة Omron/Accu-Chek) |
| `09_doctor_chat` | **قسم أساسي في دائرة الرعاية** | شاشة 29 و31 (`Socket.IO + AsyncRedisManager + ABAC` والطرد اللحظي عبر `SIDs`) |
| `10_doctor_appointment_booking` | **قسم أساسي للطبيب والمريض** | شاشة 36 و37 (مواعيد الطبيب) + شاشة 39 (حجز موعد للمريض) + شاشة 40 (إعدادات الطبيب) |
| `11_daily_routine` | **مدمج في الشاشة الرئيسية** | شاشة 17 (`اقتراحات ليومك`: `اشرب مياه`، `وقت للحركة`، `وقت للراحة`) |
| `12_patient_community_support` | **مستبعد (يحول لدائرة الرعاية)** | يحوله حارس النطاق في `JointMARBERT` إلى صندوق `رسائل الرعاية الصحية` (شاشة 29) |
| `13_hospital_room_booking` | **مستبدل بطوارئ الإسعاف والطبيب** | يحوله المساعد الصوتي فوراً لاقتراح فتح المستوى الأول (الإسعاف `123`) أو المستوى الثاني (الطبيب) |
| `14_home_nurse_physiotherapy_request` | **مدمج في بوابة المرافق والممرض** | شاشة 1 (تسجيل مرافق/ممرض) + شاشة 43 (لوحة المرافق ومبدّل المرضى `Multi-Patient Switcher`) |

## 3. استراتيجية المزامنة بدون إنترنت (`Client UUIDv7 + No Head-of-Line Blocking`)

1. **الربط السببي الكامل لإنشاء الدواء ومواعيده أوفلاين (`Medication + Schedule UUIDv7`):**
   * عند إضافة دواء جديد في شاشة 28 أوفلاين، يولّد التطبيق معرف `UUIDv7` (`RFC 9562`) لكل من **`medication.id`** ولكل عنصر في مصفوفة **`schedules[].id`** (`ScheduleCreateItem` في `SANAD_11`)، ويُرسلها معاً في `POST /api/v1/medications`.
   * عند تأكيد تناول أول جرعة أوفلاين، يرتبط `dose_log` بنفس `schedule_id` المولد محلياً، ويحمل سجل الطابور حقل `depends_on_action_id = add_medication_action_id`.
2. **منع انسداد طابور المزامنة (`Head-of-Line Blocking Prevention`):**
   * عند عودة الإنترنت، إذا رُفضت عملية إنشاء الدواء بخطأ دلالي نهائي (`409 DUPLICATE_ACTIVE_INGREDIENT_DETECTED` أو `409 DRUG_INTERACTION_DETECTED` أو `422`)، يقوم `OfflineSyncQueueManager` بترحيل العملية الأب وكل العمليات الأبناء المرتبطة بـ `depends_on_action_id` إلى **`dead_letter_sync_logs` (`TABLE 34`)** مع عرض تنبيه للمسن/المرافق لحل التعارض عبر `POST /api/v1/sync/dead-letter/{dead_letter_id}/resolve`، بينما تستمر كافة العمليات المستقلة الأخرى (القياسات الحيوية، الرسائل، الروتين) في التزامن دون أي توقف.
3. **منع إنذارات الجرعة الفائتة الكاذبة (`Heartbeat & Last-Online Check`):**
   * يرسل تطبيق المريض نبضة دورية إلى `POST /api/v1/users/me/heartbeat` لتحديث `patient_profiles.last_online_at`. إذا انتهت مهلة السماح `effective_grace_deadline_utc` وكان `last_online_at < scheduled_for_utc`، يُبلغ المرافق في **شاشة 45** بهدوء أن هاتف الوالد غير متصل بالإنترنت وقد يكون سجل الجرعة محلياً.

## 4. المخطط المعماري الشامل للنظام والشبكات الثلاث المعزولة (`Mermaid C4 Container & Network Topology Diagram`)

```mermaid
flowchart TB
    subgraph Clients["1. طبقة تطبيقات المستخدمين (47 شاشة إجمالاً)"]
        MOB_PAT["تطبيق المريض وكبير السن\nFlutter Mobile (RTL • 1.45x TextScaler)\n11 Encrypted Hive CE Boxes + SQLite FTS5 Isolate"]
        MOB_CG["تطبيق المرافق العائلي والممرض\nScreens 1, 43, 44, 45 + CallKit VoIP"]
        MOB_DOC["بوابة سَنَد الطبيب (موبايل)\nScreens 33..37, 40, 42"]
        WEB_PORTALS["بوابات الويب (Flutter Web)\nScreen 41: Admin (TOTP 2FA)\nScreen 47: Pharmacy (PH-30120)"]
        BLE_HW["أجهزة البلوتوث الطبية\nBLE GATT 0x1810 / 0x1808 / RACP 0x2A52"]
    end

    subgraph EdgeNet["2. شبكة الحافة العامة (edge_net — DMZ)"]
        NGINX["sanad-nginx (TLS 1.3 Reverse Proxy)\nip_hash Socket.IO + Web Portals Host"]
        LIVEKIT["sanad-livekit (WebRTC SFU + Coturn TURN)\nUDP 3478 / 50000-50100"]
    end

    subgraph AppNet["3. شبكة التطبيقات والذكاء الاصطناعي (app_net)"]
        API["sanad-api (FastAPI — 4 Uvicorn Workers)\n70 REST Ops + Socket.IO AsyncRedisManager"]
        CELERY_W["sanad-celery-worker\nQueues: sos_priority, dose_escalation, default"]
        CELERY_B["sanad-celery-beat\nPeriodic Grace & Stock Scheduler"]
        EGRESS["sanad-livekit-egress\nLevel-2 Emergency Call Recorder"]
        VLLM["sanad-vllm-ocr (GPU L4 55% VRAM / Colab T4 NF4)\nQwen2-VL-7B-Instruct"]
        VOICE_AI["sanad-ai-engine (GPU 4.1GB VRAM)\nFaster-Whisper + JointMARBERT + Piper TTS + RapidFuzz"]
    end

    subgraph DataNet["4. شبكة البيانات المعزولة (data_net — internal: true, Zero Host Ports)"]
        PG[("sanad-postgres (PostgreSQL 16)\n35 Tables + Advisory Lock Audit Chain\n+ trg_dose_logs_state_machine")]
        REDIS[("sanad-redis (Redis 7.4)\nSocket.IO SIDs + Biometric GETDEL + Celery Broker")]
        MINIO[("sanad-minio (S3 SSE-KMS)\nPrescriptions + SOS Audio + Syndicate Docs")]
        MIGRATE["sanad-db-migrate (Init Container)\nalembic upgrade head"]
    end

    BLE_HW -- "IEEE-11073 SFLOAT" --> MOB_PAT
    MOB_PAT & MOB_CG & MOB_DOC & WEB_PORTALS -- "HTTPS / WSS (TLS 1.3)" --> NGINX
    MOB_PAT & MOB_CG & MOB_DOC -- "SRTP WebRTC (Level-2 SOS)" --> LIVEKIT
    NGINX --> API
    NGINX -. "ws://sanad-livekit:7880" .-> LIVEKIT
    API <--> REDIS
    API --> PG
    API --> MINIO
    API --> VLLM
    API --> VOICE_AI
    CELERY_W & CELERY_B <--> REDIS
    CELERY_W --> PG
    LIVEKIT <--> REDIS
    EGRESS --> LIVEKIT
    EGRESS --> MINIO
    MIGRATE --> PG
```

## 5. مخطط تسلسل استغاثة الطوارئ الثلاثية وتسجيل المكالمة (`Mermaid SOS & LiveKit Egress Sequence Diagram`)

```mermaid
sequenceDiagram
    autonumber
    actor Patient as المسن (عم أحمد - شاشة 6/3/5)
    participant Mobile as تطبيق المريض (SosForegroundService)
    participant API as FastAPI + Socket.IO (4 Workers)
    participant DB as PostgreSQL 16 (Table 25 & 26)
    participant LK as LiveKit SFU + Egress + MinIO
    actor Caregiver as الابن المرافق (محمد - شاشة 44)
    actor Doctor as الطبيب المعالج (د. أحمد - شاشة 37)

    Patient->>Mobile: يضغط زر SOS (أو ينطق: "الحقوني / قلبي واجعني")
    Mobile->>Mobile: بدء مهلة أمان 15 ثانية + قراءة GPS (أو Last Known Cache لو داخل مصعد)
    Mobile->>API: POST /api/v1/sos/trigger (latitude: nullable, indoor_fallback_used: true)
    API->>DB: INSERT INTO sos_incidents (status='ACTIVE') + Audit Log (stream_key='PATIENT:uuid')
    par تنبيه متزامن للعائلة والطبيب
        API->>Caregiver: Socket.IO (sos:critical_family_alert) + CallKit VoIP Push + VictoryLink SMS
        API->>Doctor: Socket.IO (sos:critical_family_alert)
    end
    Caregiver->>Mobile: يفتح شاشة 44 (خريطة التتبع الحية) ويضغط "أنا في الطريق"
    Caregiver->>API: POST /api/v1/sos/{incident_id}/acknowledge
    loop كل 3 ثوانٍ أثناء الطوارئ
        Mobile->>API: POST /api/v1/sos/{incident_id}/location
        API->>Caregiver: Socket.IO (sos:location_update) -> تحريك الدبوس في شاشة 44
    end
    opt المستوى الثاني: مكالمة طوارئ مسجلة مع الطبيب
        Mobile->>API: GET /api/v1/sos/{incident_id}/webrtc-token
        API->>LK: إنشاء غرفة WebRTC + بث تنويه تسجيل المكالمة للطرفين
        LK->>LK: بدء sanad-livekit-egress وحفظ التسجيل المشفر في MinIO S3
    end
```

## 6. مخطط تسلسل المزامنة بدون إنترنت وعزل الأخطاء (`Mermaid Offline Sync & Dead-Letter Quarantine Sequence Diagram`)

```mermaid
sequenceDiagram
    autonumber
    actor Patient as المسن (وضع الطيران Offline)
    participant Hive as Hive CE + OfflineSyncQueueManager
    participant API as FastAPI (POST /api/v1/sync/offline-batch)
    participant DDI as Multi-Ingredient ATC + DDInter 2.0
    participant DB as PostgreSQL 16 (Tables 11..14, 18, 34)

    Patient->>Hive: 1. إضافة دواء "بنادول إكسترا" أوفلاين (Action A1, med_id=UUIDv7, schedule_id=UUIDv7)
    Patient->>Hive: 2. تأكيد تناول أول جرعة منه أوفلاين (Action A2, depends_on_action_id=A1)
    Patient->>Hive: 3. تسجيل قياس ضغط 124/80 أوفلاين (Action A3, depends_on_action_id=null)
    Note over Patient,Hive: عودة الاتصال بالإنترنت (ConnectivityBloc -> online)
    Hive->>API: POST /api/v1/sync/offline-batch [A1, A2, A3]
    API->>DDI: فحص Action A1 ("بنادول إكسترا" ضد "باراسيتامول 500" النشط)
    DDI-->>API: 409 DUPLICATE_ACTIVE_INGREDIENT_DETECTED (ATC: N02BE01)
    API->>DB: عزل A1 و A2 (لأن A2 يعتمد على A1) في dead_letter_sync_logs [TABLE 34]
    API->>DB: تنفيذ وحفظ Action A3 (قياس الضغط 124/80) بنجاح في vital_readings [TABLE 18]
    API-->>Hive: 200 OK {committed_action_ids: [A3], quarantined_dead_letters: [A1, A2]}
    Hive->>Patient: إزالة A3 من الطابور + إظهار تنبيه لحل تعارض "بنادول إكسترا"
```
