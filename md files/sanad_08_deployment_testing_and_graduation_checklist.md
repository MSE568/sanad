# دليل النشر والاختبار وفهرس الموسوعة الهندسية الكاملة وسيناريوهات مناقشة التخرج (`SANAD Master 18-File Index, Runbook & Graduation Defense Checklist v2.5.0-Audited`)

**اسم المشروع:** سَنَد — معك في كل خطوة (`SANAD Smart Healthcare & Emergency Response System v2.5.0-Audited`)  
**الأرقام المعمارية الموحدة في كامل الموسوعة (`100% SSOT` عبر جميع الملفات الـ 18):**
* **إجمالي ملفات الموسوعة الهندسية:** **18 ملفاً إنتاجياً متكاملاً** (`SANAD_Design_System_and_App_Flow.md` + `SANAD_01` إلى `SANAD_17`).
* **عدد شاشات المنظومة:** **37 شاشة أساسية في Figma** + **10 شاشات تكميلية (`38..47` شاملة شاشات المرافق الـ 3، وشاشة إقران البلوتوث، وبوابتي ويب الإدارة والصيدلية)** = **47 شاشة متكاملة** (`45` شاشة موبايل + شاشتا ويب `41` و`47`).
* **عدد جداول قاعدة البيانات (`PostgreSQL 16`):** **35 جدولاً علائقياً مرقماً فردياً (`[TABLE 01]` إلى `[TABLE 35]`)** + View ديناميكي لحساب العمر (`v_users_with_age`).
* **عدد صناديق التخزين المحلي (`Hive CE` المشفرة بـ `AES-256`):** **11 صندوقاً (`typeId: 0` إلى `typeId: 10`)** + قاعدة بيانات الأدوية المصرية المفهرسة للقراءة فقط **`egyptian_drugs_atc_fts.db` (`SQLite FTS5` داخل `Persistent Worker Isolate`)**.
* **عدد وحدات إدارة الحالة (`Flutter Bloc / Cubit`):** **17 وحدة (`15 Feature Blocs + 2 Core Blocs`)**.
* **عدد عمليات واجهة البرمجة (`OpenAPI 3.1.0`):** **70 عملية REST ذرية** + **6 أحداث `Socket.IO` لحظية محمية بـ `JWT + ABAC + AsyncRedisManager`**.

## 1. فهرس الموسوعة الهندسية الكاملة لمشروع سَنَد (`Master Index — All 18 Production Files`)

| رقم واسم الملف | المحتوى الهندسي والتنفيذي الذي يغطيه |
| :--- | :--- |
| **00. `SANAD_Design_System_and_App_Flow.md`** | نظام التصميم البصري (`UI/UX Design System`)، جميع أكواد الألوان المستخرجة من Figma (`#00254E`, `#2060A3`, `#F0BF56`, `#BA1A1A`...)، الخطوط العربية المحلية (`Cairo` & `PlusJakartaSans`)، مخطط النظام (`Mermaid Flowchart`)، وشرح الشاشات الـ 37 شاشة بشاشة. |
| **01. `SANAD_01_File_Structure.md`** | شجرة الملفات التفصيلية الكاملة للمشاريع الأربعة: تطبيق الموبايل `sanad_mobile_app/` (`17 Blocs + 11 Hive CE Boxes + SQLite FTS5 Drug DB + 45 Mobile Screens`)، بوابة الويب `sanad_web_portals/` (شاشة 41 للإدارة بـ `2FA` وشاشة 47 للصيدلية)، الخادم `sanad_backend_api/` (`35 جدولاً + 70 عملية API`)، ومحرك الذكاء الاصطناعي `sanad_ai_engine/`. |
| **02. `SANAD_02_System_Design_and_Architecture.md`** | القرارات المعمارية الحاسمة، جدول التحول من 14 قسماً إلى 47 شاشة، مخطط `Mermaid C4 Container & Network Topology`، مخطط تسلسل الطوارئ `LiveKit WebRTC + Egress`، ومخطط تسلسل المزامنة أوفلاين عبر **`Client-Generated UUIDv7`** وعزل `Dead-Letter Queue`. |
| **03. `SANAD_03_App_Details_Libraries_and_Tech_Stack.md`** | ملف `pubspec.yaml` (`name: sanad_healthcare`) الخالي من التعارضات، وملفات `requirements-backend.txt` و`requirements-ai.txt` (`L4`) و`requirements-ai-t4-defense.txt` (`Colab T4 sm_75`)، وملفات `AndroidManifest.xml` و`data_extraction_rules.xml` و`Info.plist`. |
| **04. `SANAD_04_Business_Logic_Rules_and_Engine_Manual.md`** | محرك فحص التداخل الدوائي للأدوية المركبة (`Multi-Ingredient ATC + DDInter 2.0`)، الكود الكامل لـ `clinical_stability_calculator.py` (`CSS v2.5` المتصل رياضياً مع سقف بطء القلب لحاصرات بيتا `Concor <= 25%` وقراءة `150/95 -> 33%`)، والتوقيع العتادي بالبصمة. |
| **05. `SANAD_05_AI_Voice_Assistant_and_OCR_Manual.md`** | معمارية المساعد الصوتي (`Faster-Whisper` + `JointMARBERT` + `Piper-TTS` + `flutter_tts`)، الكود الكامل لمنظف النص الطبي ذي الـ 10 مراحل، كود `JointMARBERTForMedicalNLU` (`PyTorch`)، وكود قارئ الروشتات `resolve_ocr_drug_with_lasa_guard` (`Qwen2-VL + RapidFuzz >=88% + LASA Guard`). |
| **06. `SANAD_06_State_Management_Hive_and_ScreenUtil_Guide.md`** | الكود الكامل لـ `SanadHiveInitializer.init()` (`Direct Boot Safe`)، ومنسق الصوت `SanadAudioSessionCoordinator`، واستعلام الـ 25,000 دواء عبر `SQLite FTS5` داخل `Persistent Isolate`، وكود `OfflineSyncQueueManager`، وكود محلل البلوتوث `Ieee11073Parser`. |
| **07. `SANAD_07_API_Contracts_WebSockets_and_Payloads.md`** | عقود الـ `JSON` المتطابقة 100% مع الـ 70 عملية في `SANAD_11` (`X-Idempotency-Key`, `ScheduleCreateItem`, `SOS`, `OCR`, `Vitals`, `Offline Sync Batch`)، وجدول أحداث `Socket.IO` الستة مع `realtime_hub.py`. |
| **08. `SANAD_08_Deployment_Testing_and_Graduation_Checklist.md`** | *(هذا الملف)* الفهرس المرجعي الشامل للملفات الـ 18، خطوات التشغيل العملي، سيناريوهات العرض الـ 6 أمام لجنة المناقشة، بروتوكول التشغيل المزدوج (`L4` مقابل `Colab T4`)، وقائمة التحقق الهندسي النهائية. |
| **09. `SANAD_09_Deep_Audit_SubViews_Content_and_Edge_Cases.md`** | جدول توحيد البيانات المرجعية على مصر (`+20`، `عم أحمد المنشاوي — 72 سنة`)، توصيف التبويبات والنوافذ الفرعية، النصوص القانونية، **مصفوفة التتبع الكاملة للـ 47 شاشة (`47-Screen Traceability Matrix`)**، والحالات الحدية الـ 12. |
| **10. `SANAD_10_Database_Schema_and_Migrations.sql.md`** | مخطط علاقات الكيانات البصري (`Mermaid ERD`) + كود `schema.sql` الكامل لـ `PostgreSQL 16` (**35 جدولاً مرقماً فردياً `[TABLE 01]` إلى `[TABLE 35]`**، تريجر `trg_dose_logs_state_machine`، وسلسلة التدقيق `audit_logs` بـ `pg_advisory_xact_lock`). |
| **11. `SANAD_11_OpenAPI_Complete_Specification.md`** | مواصفة `OpenAPI 3.1.0` الكاملة لجميع عمليات الـ REST API الـ **70** مكتوبة بالكامل داخل كتلة `openapi.yaml` واحدة صالحة للاستيراد المباشر. |
| **12. `SANAD_12_AI_Model_Card_and_Evaluation_Report.md`** | بطاقات التقييم الكاملة للنماذج الثلاثة (`JointMARBERT NLU`، و`Faster-Whisper ASR` على صوت كبار السن، و`Qwen2-VL-7B + RapidFuzz + LASA Guard OCR`)، وزمن الاستجابة عبر `4G`، وميزانية `VRAM` لكارتي `L4` و`T4`. |
| **13. `SANAD_13_Security_Threat_Model_and_Compliance.md`** | جدول تهديدات `STRIDE`، كود حارس `RequireCareCirclePermission` (`selectinload` + `TOTP 2FA amr`)، كود `realtime_hub.py` لطرد جلسات `Socket.IO` عبر `AsyncRedisManager`، والامتثال للقانون المصري **151 لسنة 2020**. |
| **14. `SANAD_14_DevOps_Docker_and_Testing_Plan.md`** | ملف `docker-compose.yml` (12 خدمة شاملة `sanad-db-migrate` و`sanad-livekit-egress` و3 شبكات معزولة)، و`nginx.conf` (مع `ip_hash` وتوجيه `LiveKit`)، وسكربت البذر `seed_egyptian_drugs_and_atc.py`، وملف `ci_cd_pipeline.yml`، ودراسة التكلفة السحابية. |
| **15. `SANAD_15_Usability_Testing_and_Missing_Screens_Spec.md`** | التوصيف الكامل للشاشات التكميلية العشر (**شاشات 38 إلى 47**)، وآلة حالة `CallKit / PushKit VoIP`، والاستبيان القياسي العشري لقابلية الاستخدام `SUS` ومعادلة حسابه. |
| **16. `SANAD_16_Testing_QA_and_Observability_Runbook.md`** | هرم الاختبارات الرباعي، كود اختبارات `Pytest Async` (`test_v25_critical_invariants.py`) المتطابق مع `SANAD_04` و`SANAD_10`، واختبارات Flutter لـ `Ieee11073Parser` وتكبير الخط `1.45x`، واختبار ضغط الطوارئ `Locust`، ومقاييس `Prometheus`. |
| **17. `SANAD_17_CS_Architectural_Audit_and_Problem_Resolution_Matrix.md`** | المصفوفة المرجعية لتحليل المشاكل الـ 14 وإثبات جذورها في علوم الحاسب (`POSIX VFS`, `Android FBE Direct Boot`, `Database MVCC & Advisory Locks`, `CUDA sm_75 vs sm_89`) وحلولها في سَنَد. |

## 2. خطوات التشغيل العملي الكامل للمنظومة (`Full-Stack Step-by-Step Runbook`)

```bash
# الخطوة 1: تجهيز ملف البيئة وتشغيل الـ 12 خدمة في Docker Compose
# ملاحظة: حاوية sanad-db-migrate تشغل تلقائياً alembic upgrade head قبل إقلاع sanad-api
cp infra/.env.example .env
docker compose up -d --build

# الخطوة 2: بذر قاموس الـ 25,000 دواء مصري وأكواد ATC ومجموعات LASA وتوليد ملف SQLite FTS5
docker compose exec sanad-api python scripts/seed_egyptian_drugs_and_atc.py

# الخطوة 3: تجهيز تطبيق الموبايل وتوليد أكواد Hive CE (11 Adapters) و Freezed و Retrofit
cd sanad_mobile_app
flutter pub get
dart run build_runner build --delete-conflicting-outputs

# الخطوة 4: تشغيل حزمة الاختبارات الآلية في الباك إند والموبايل
docker compose exec sanad-api pytest -v
flutter test
```

## 3. سيناريوهات العرض العملي الستة أمام لجنة مناقشة مشروع التخرج (`6 Live Graduation Defense Scenarios`)

1. **السيناريو الأول — المساعد الصوتي بالعامية المصرية والفصحى (`شاشة 17 و15 و16`):**
   * اضغط على زر الميكروفون الذهبي في بطاقة **`اتكلم مع سند`** (شاشة 17) وانطق: *"يا سند أنا خدت برشامة الصبح خلاص"* ثم *"سجل قراءة السكر 125"*.
   * اعرض كيف يحول `faster-whisper` الصوت لنص، ويطبّعه `clean_arabic_medical_utterance` في 10 مراحل، ويستخرج `JointMARBERT` النية والكيانات، ويرد بصوت عربي محلي عبر `Piper-TTS` خلال `~1.6 ثانية`، ويحدث شريط التقدم مع خصم قرص واحد فقط عبر `X-Idempotency-Key`.
2. **السيناريو الثاني — تصوير روشتة، حارس التشابه `LASA`، وكشف تكرار المادة الفعالة في الأدوية المركبة (`شاشة 17، 28، 32`):**
   * اعرض **شاشة 32 (`مراجعة بيانات الروشتة`)**: يظهر `كونكور 5 ملجم` بشارة **`جاهز للتأكيد`**، ويظهر `ميتفورمين` المشوش بشارة **`⚠ يحتاج إكمال`** مع أزرار التركيز (`500 / 850 / 1000 ملجم`).
   * حاول إضافة **`بنادول إكسترا 500 ملجم`** بينما المريض يتناول **`باراسيتامول 500 مجم`** -> يكتشف جدول `medication_ingredients` تقاطع مادة `Paracetamol (ATC: N02BE01)` داخل `Persistent Isolate` في أقل من `1ms` ويمنع التسمم الكبدي بنافذة تحذير فورية (`409 Conflict`).
3. **السيناريو الثالث — إقران جهاز ضغط بلوتوث (`BLE GATT`) ومعادلة الاستقرار متعددة المؤشرات (`شاشة 46، 15، 34، 37`):**
   * افتح **شاشة 46 (`إقران الأجهزة الطبية`)** لقراءة جهاز ضغط عبر خدمة `0x1810 -> 0x2A35` (`Ieee11073Parser.parseBloodPressureMeasurement`).
   * سجّل قراءة ضغط مرتفعة (`150/95 mmHg`) -> ينخفض مؤشر الاستقرار `CSS v2.5` في **شاشة 15** إلى **`33%`** ويظهر تنبيه سريري لحظي في بوابة **`سَنَد الطبيب`** (**شاشة 37 و34**).
4. **السيناريو الرابع — طوارئ `SOS` الثلاثية وخريطة التتبع الحية على هاتف الابن (`شاشة 6، 3، 5، 4، 44`):**
   * اضغط على زر **`SOS`** المركزي البارز: حتى لو كان المسن داخل مصعد بدون إشارة GPS، يقبل جدول `sos_incidents` البلاغ فوراً بآخر موقع معروف (`شارع 9، المعادي، القاهرة`)، ويرسل السيرفر `SMS` وتنبيه `CallKit` يتجاوز الصامت ليفتح **شاشة 44 (خريطة تتبع الطوارئ الحية)** على هاتف الابن المرافق، بينما يفتح هاتف المسن الاتصال بالإسعاف `123` أو مكالمة الطبيب المسجلة عبر `LiveKit WebRTC + sanad-livekit-egress`.
5. **السيناريو الخامس — العمل بدون إنترنت (`Airplane Mode`) وسلسلة العمليات بـ `UUIDv7` وعزل `Dead-Letter` (`شاشة 28، 16، 43، 45`):**
   * افعل وضع الطيران على هاتف المريض، وأضف دواءً جديداً (`ScheduleCreateItem` بمعرّف `UUIDv7`) ثم أكد تناول أول جرعة منه أوفلاين (`depends_on_action_id`).
   * اعرض **شاشة 43 و45** على هاتف الابن المرافق: يميز النظام أن هاتف الوالد غير متصل بالإنترنت (`last_online_at`) فلا يطلق إنذار تفويت كاذب، وبمجرد عودة الإنترنت لموبايل الوالد تتزامن الدفعة عبر `POST /api/v1/sync/offline-batch` بدون `Head-of-Line Blocking`.
6. **السيناريو السادس — اعتماد الطبيب في لوحة ويب الإدارة المحمية بـ `TOTP 2FA` وبوابة ويب الصيدلية (`شاشة 33، 42، 41، 27، 47، 29`):**
   * سجل حساب طبيب برفع شهادة التخرج (`شاشة 33`) -> تظهر له **شاشة 42 (`قيد التدقيق`)**، ثم افتح لوحة ويب الإدارة (`portal.sanad.health/admin` — **شاشة 41** المحمية بـ `TOTP 2FA amr=['pwd','totp']`) واعتمد الشهادة، ثم اطلب إعادة صرف دواء من **شاشة 27** واعتمده من بوابة ويب الصيدلية (**شاشة 47**) لتصل رسالة *"تم تجهيز عبوة علاج الضغط للشحن"* إلى **شاشة 29**.

## 4. بروتوكول التشغيل المزدوج للذكاء الاصطناعي (`Dual GPU Profile: Cloud L4 vs Defense Colab T4`)

* **حقيقة العتاد (`sm_75` مقابل `sm_89`):** كارت `Tesla T4 (16GB)` في Google Colab مبني على معمارية `Turing (sm_75)` التي لا تدعم `FlashAttention-2` (تتطلب `Ampere sm_80+`). لذلك وفرنا ملف `sanad_ai_engine/requirements-ai-t4-defense.txt` (`bitsandbytes 4-bit NF4` + `SDPA Attention` باستهلاك `7.7 GB VRAM`) ليوم المناقشة، بجانب ملف الإنتاج السحابي على `NVIDIA L4 (24GB)` باستخدام `vLLM (--gpu-memory-utilization 0.55)`.

## 5. قائمة التحقق الهندسي النهائية قبل المناقشة (`Pre-Defense 100% Verification Checklist`)

| البند الهندسي | القيمة المرجعية الموحدة (`SSOT`) | أمر/طريقة التحقق المباشر |
| :--- | :--- | :--- |
| **إجمالي ملفات الموسوعة** | **18 ملفاً** (`00` + `01..17`) | فحص قائمة ملفات المشروع والتأكد من وجود `SANAD_16` و`SANAD_17` |
| **إجمالي شاشات النظام** | **47 شاشة** (`37` فيجما + `10` مكملة) | مطابقة مصفوفة التتبع الكاملة في `SANAD_09` و`SANAD_15` |
| **إجمالي جداول PostgreSQL 16** | **35 جدولاً مرقماً (`[TABLE 01]`..`[TABLE 35]`)** | `grep -c "\\[TABLE " SANAD_10_Database_Schema_and_Migrations.sql.md` يعطي `35` |
| **إجمالي عمليات OpenAPI 3.1.0** | **70 عملية REST ذرية** + **6 أحداث Socket.IO** | عدّ العمليات تحت `paths:` في `SANAD_11_OpenAPI_Complete_Specification.md` يعطي `70` |
| **إجمالي وحدات الحالة (`Blocs/Cubits`)** | **17 وحدة** (`15` ميزات + `2` نواة) | مراجعة جدول الـ 17 Blocs في `SANAD_06` |
| **إجمالي صناديق التخزين المحلية** | **11 صندوق `Hive CE` (`typeId: 0..10`)** + **`SQLite FTS5`** | مراجعة `SanadHiveInitializer` و`OfflineDrugCatalogService` في `SANAD_06` |
