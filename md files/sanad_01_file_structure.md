# دليل هيكل الملفات والمجلدات الشامل لمشروع سَنَد (`SANAD Complete Monorepo File Structure v2.5.0-Audited`)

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
