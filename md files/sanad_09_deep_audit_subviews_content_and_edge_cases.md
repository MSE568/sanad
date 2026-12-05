# تقرير الفحص العميق، النوافذ الفرعية، توحيد البيانات المرجعية، ومصفوفة التتبع الكاملة للـ 47 شاشة (`SANAD Deep Audit, Unified Egypt Personas & 47-Screen Traceability Matrix v2.5.0-Audited`)

**اسم النظام:** سَنَد — معك في كل خطوة (`SANAD Smart Healthcare & Emergency Response System v2.5.0-Audited`)  
**الغرض من الملف:** توثيق التبويبات والنوافذ الفرعية، وتوحيد كافة الأسماء والأرقام والتواريخ على **البيئة المرجعية المصرية (`+20`، القاهرة، إسعاف `123`، الخط الساخن `19800`، النطاق `sanad.health`، والإصدار `v2.5.0-Audited`)**، مع **مصفوفة التتبع الكاملة للشاشات الـ 47 (`Screen -> Route -> Bloc -> Hive Box -> API Operation -> PostgreSQL Table`)** والحالات الحدية الاثنتي عشرة.

## 1. جدول توحيد البيانات المرجعية بين لقطات Figma الأولية وقاعدة بيانات الإنتاج (`Prototype-to-Production Data Normalization`)

| العنصر | ما ظهر في بعض لقطات Figma الأولية (`Mockup`) | القيمة القياسية الموحدة في الكود وقاعدة البيانات (`Production Canonical Value`) |
| :--- | :--- | :--- |
| **الدولة، كود الهاتف، والإسعاف** | خليط بين `+20` (شاشات 1، 3، 18، 33) و`+966` (شاشات 7، 8، 9، 25) | **جمهورية مصر العربية (`+20`، توقيت `Africa/Cairo`، الإسعاف الوطني `123`، الخط الساخن `19800`، النطاق `sanad.health`)** |
| **هوية المريض وعمره** | `عم أحمد المنشاوي` (72 سنة في شاشة 9/10/14) و`أحمد محمود` (68 سنة في شاشة 34/35) | **`عم أحمد بن عبد الرحمن المنشاوي`** — مواليد `15 مارس 1954` (**`72 سنة`**)، المعرف العام: **`SND-84920`**، الملف السريري لدى الطبيب: **`PAT-20481`**، الهاتف: **`+20 10 1234 5678`**، العنوان: **`شارع 9، المعادي، القاهرة`** |
| **المرافقون العائليون (الأبناء)** | `محمد أحمد` (شاشة 4/14/29)، `د. طارق المنشاوي` (شاشة 9/34)، `م. فيصل المنشاوي` (شاشة 10) | • **المرافق العائلي الأساسي (الابن الأول):** **`محمد أحمد المنشاوي`** (`CG-20451`، الهاتف `+20 10 9988 7711`).<br>• **المرافق العائلي الثاني (الابن الطبيب):** **`د. طارق أحمد المنشاوي`** (`CG-20452`، الهاتف `+20 10 5599 8877`). |
| **الأطباء المعالجون** | `د. أحمد محمد الهاشمي / الشمري` و`د. طارق المنصور` | • **طبيب الباطنة والقلب الأساسي:** **`د. أحمد محمد الهاشمي`** (`DOC-04410` — استشاري الباطنة والقلب، مستشفى قصر العيني، `dr.ahmed@sanad.health`).<br>• **استشاري القلب الثاني:** **`د. طارق المنصور`** (`DOC-10245` — استشاري أمراض القلب والأوعية الدموية). |
| **الصيدلية المعتمدة** | `صيدلية الشفاء الحديثة — حي العليا` (شاشة 26) | **`صيدلية الشفاء الحديثة`** (`PH-30120` — شارع 9، المعادي، القاهرة). |
| **جرعة دواء `كونكور 5 ملجم`** | مرتان يومياً في شاشة 27 مقابل قرص واحد صباحاً في شاشة 32 | **قرص واحد يومياً (`08:00 صباحاً بعد الإفطار`)** لدواء `كونكور 5 ملجم (Bisoprolol)`، بينما جرعة المساء (`08:00 مساءً` في شاشة 16) هي لدواء **`أملوديبين 5 ملجم (Amlodipine)`** (الظاهر في شاشة 34)، والمخزون المنزلي `36 قرصاً` يكفي لمدة `36 يوماً` لكونكور (أو `18 يوماً` لدواء يؤخذ مرتين يومياً مثل `ميتفورمين 850 ملجم`). |
| **رقم الإصدار والتواريخ** | `1.0.0` في شاشة 12 و`2.4.0` في شاشة 14 | **`الإصدار 2.5.0-Audited (`2.5.0+25`)`** (يُقرأ ديناميكياً عبر `package_info_plus`)، والتواريخ ديناميكية تُحسب من تاريخ اليوم الفعلي بتوقيت `Africa/Cairo`. |

## 2. توصيف التبويبات والحالات الفرعية والنوافذ المنبثقة (`Sub-Views, Tabs & Bottom Sheets`)

### 2.1 التبويب الثاني في شاشة 25: `المرافق العائلي` (مقابل `الطبيب المعالج`)
عند التبديل إلى تبويب **`المرافق العائلي`** في أعلى **شاشة 25 (`تفاصيل الشخص المرتبط`)**:
* يعرض بطاقة **`محمد أحمد المنشاوي`** (`مرافق عائلي معتمد ✓`، `معرّف: CG-20451`، `الابن — المسؤول الأساسي وجهة الاتصال الأولى للطوارئ`، الهاتف `+20 10 9988 7711`).
* يعرض الصلاحيات الأربع الممنوحة له (`can_view_location`, `can_edit_meds`, `can_view_vitals`, `receive_missed_dose_alerts`) مع إمكانية تعطيل أي صلاحية فردية عبر `PATCH /api/v1/care-circle/links/{link_id}` أو الضغط على **`إلغاء ربط الحساب`** (`DELETE /api/v1/care-circle/links/{link_id}`).

### 2.2 الحالات الثلاث لمعاينة المسح في شاشة 30 (`مسح رمز QR`)
1. **`طبيب جديد`:** يعرض بطاقة `د. طارق المنصور (DOC-10245)` مع زر **`+ إرسال طلب اتصال`**.
2. **`متصل سابقاً`:** يعرض شارة `مرتبط بحسابك ✓` مع زرين: **`عرض التفاصيل`** (شاشة 25) و**`محادثة مباشرة`** (شاشة 31).
3. **`طلب معلق`:** يعرض شارة كهرمانية `قيد انتظار الموافقة ⏳` مع زر **`إلغاء الطلب المعلق`**.

### 2.3 النوافذ المنبثقة الثلاث (`Bottom Sheets`) في شاشات المريض (15، 16، 27)
1. **نافذة `+ إضافة` في شاشة 15 (`السجل الصحي`):** تتيح تسجيل قراءة حيوية جديدة (يدوياً أو عبر بلوتوث `BLE GATT / Health Connect` -> شاشة 46) أو إضافة ملاحظة صحية.
2. **نافذة `عرض تقرير الالتزام الأسبوعي` في شاشة 16 (`أدويتي`):** تعرض نسبة التزام المسن بجرعاته خلال آخر 7 أيام (`92% — 26 من 28 جرعة في موعدها`) مع زر مشاركة مع الطبيب.
3. **نافذة `اقرأ النشرة الدوائية المبسطة` في شاشة 27 (`تفاصيل الدواء`):** تعرض نص عمود `drug_catalog.simplified_leaflet_ar` بخط كبير (`كبير ومريح`) مع زر **`🔊 استمع للنشرة المبسطة بصوت سند`**.

## 3. النصوص الكاملة للأسئلة الشائعة (`شاشة 11`) والسياسات القانونية (`شاشة 12`)

### 3.1 الإجابات الرسمية للأسئلة الشائعة الخمسة في شاشة 11 (`المساعدة والدعم`)
1. **كيفية إضافة الأدوية والتذكير بمواعيدها؟** — من تبويب **"أدويتي"** اضغط **"+ إضافة دواء"** أو صوّر الروشتة بالكاميرا من الشاشة الرئيسية؛ يفحص التطبيق تلقائياً أي تداخل دوائي أو تكرار للمادة الفعالة، ويرن بصوت ناطق واضح واهتزاز قبل الموعد بـ 15 دقيقة وعند حلول الموعد.
2. **كيف أضيف طبيب أو مرافق لحسابي؟** — من **"الإعدادات -> فريق الرعاية الصحية -> إضافة شخص جديد +"** ابحث بالاسم أو الكود (`DOC-10245`) أو امسح رمز `QR` الموقّع للربط الفوري.
3. **كيف أستخدم زر الطوارئ SOS؟** — اضغط على زر **`SOS`** المركزي البارز لاختيار: **المستوى الأول** (الاتصال الفوري بالإسعاف الوطني `123` مع إرسال موقعك المؤكد ورسالة `SMS` لعائلتك من السيرفر)، أو **المستوى الثاني** (مكالمة مشفرة ومسجلة مع طبيبك)، أو **المستوى الثالث** (رنين يتجاوز الصامت ورسالة `SMS` لمرافقك العائلي).
4. **كيف أقرأ الروشتة باستخدام الكاميرا؟** — اضغط **"تصوير الروشتة"**؛ يستخرج الذكاء الاصطناعي الأدوية ويطابقها مع قاعدة الدواء المصري، وإذا وُجد تشويش في خط الطبيب أو تشابه بين دواءين (`LASA`)، ينبهك لاختيار التركيز الصحيح بلمسة واحدة قبل الاعتماد.
5. **كيف أتواصل مع الطبيب؟** — من **"رسائل الرعاية الصحية"** يمكنك إرسال رسالة نصية أو صوتية أو استخدام **"ردود سريعة بلمسة واحدة"** (`سؤال عن الجرعة`، `تأكيد الموعد`).

### 3.2 النصوص القانونية الثلاثة في شاشة 12 (`حول التطبيق — متوافقة مع القانون المصري 151 لسنة 2020`)
* **`سياسة الخصوصية وحماية البيانات`:** تشفير كامل لجميع البيانات الصحية محلياً (`AES-256 Hive CE`) وسحابياً (`TLS 1.3 & S3 SSE-KMS`) مع تحكم كامل للمريض في صلاحيات `ABAC` وإلغاء الربط الفوري طبقاً لقانون حماية البيانات الشخصية المصري رقم 151 لسنة 2020.
* **`شروط وأحكام الاستخدام`:** التزام الأطباء بتوثيق شهادة المؤهل العلمي ورقم قيد النقابة، والتزام المستخدم أو مرافقه بتأكيد الجرعات المستخرجة بالكاميرا قبل جدولتها.
* **`إخلاء المسؤولية الطبية والاستشارات`:** التطبيق أداة مساندة لمتابعة الخطة العلاجية الموصوفة ولا يغني عن الفحص السريري؛ وفي الطوارئ الحرجة يُستخدم المستوى الأول للاتصال الفوري بالإسعاف الوطني (`123`).

## 4. مصفوفة التتبع الهندسية الشاملة للـ 47 شاشة (`47-Screen End-to-End Traceability Matrix`)

تربط هذه المصفوفة كل شاشة من الشاشات الـ **47** (`37` شاشة Figma أساسية + `10` شاشات مكملة `38..47`) بمسار `GoRouter`، ووحدة `Bloc/Cubit`، وصندوق `Hive CE`، وعملية `OpenAPI 3.1` في `SANAD_11`، وجدول `PostgreSQL 16` في `SANAD_10`:

| رقم الشاشة | اسم الشاشة في التصميم (`Figma Page / Screen Title`) | مسار `GoRouter` | وحدة `Bloc / Cubit` (`SANAD_06`) | صندوق `Hive CE` | عملية `OpenAPI 3.1` (`SANAD_11`) | جدول `PostgreSQL 16` (`SANAD_10`) |
| :--- | :--- | :--- | :--- | :--- | :--- | :--- |
| **`01`** | تسجيل حساب مرافق/ممرض (`إنشاء حساب مرافق`) | `/auth/register/caregiver` | `AuthSessionBloc (04)` | `userProfile (0)` | `Op 01: POST /auth/register` | `T01 users`, `T03 caregiver_profiles` |
| **`02`** | تم التحقق بنجاح (`Success Verification`) | `/auth/otp/success` | `OtpAndRecoveryBloc (05)` | `userProfile (0)` | `Op 03: POST /auth/otp/verify` | `T01 users`, `T21 otp_verifications` |
| **`03`** | طوارئ المستوى الأول: الإسعاف (`اتصال بالإسعاف 123`) | `/sos/level-1-ambulance` | `EmergencySosBloc (12)` | `offlineSyncQueue (9)` | `Op 38: POST /sos/trigger` | `T25 sos_incidents`, `T26 breadcrumbs` |
| **`04`** | طوارئ المستوى الثالث: تنبيه العائلة (`إبلاغ المرافق`) | `/sos/level-3-family` | `EmergencySosBloc (12)` | `careCircle (6)` | `Op 38: POST /sos/trigger` | `T25 sos_incidents`, `T27 notifications` |
| **`05`** | طوارئ المستوى الثاني: مكالمة الطبيب (`LiveKit WebRTC`) | `/sos/level-2-doctor-call` | `EmergencySosBloc (12)` | `careCircle (6)` | `Op 44: GET /sos/{id}/webrtc-token` | `T25 sos_incidents`, `T20 attachments` |
| **`06`** | مركز استغاثة الطوارئ الثلاثي (`شاشة SOS الرئيسية`) | `/sos/hub` | `EmergencySosBloc (12)` | `userProfile (0)` | `Op 38, Op 43: POST /sos/{id}/cancel` | `T25 sos_incidents` |
| **`07`** | إدخال كود التحقق واستعادة الحساب (`OTP 4/6 Digits`) | `/auth/otp/verify` | `OtpAndRecoveryBloc (05)` | `userProfile (0)` | `Op 03, Op 04: POST /auth/otp/resend` | `T21 otp_verifications` |
| **`08`** | نسيت كلمة المرور وطلب مساعدة المرافق | `/auth/forgot-password` | `OtpAndRecoveryBloc (05)` | `userProfile (0)` | `Op 12: POST /auth/forgot-password/notify-caregiver` | `T01 users`, `T27 notifications` |
| **`09`** | الملف الشخصي للمريض (`عم أحمد المنشاوي`) | `/patient/profile` | `ProfileSettingsBloc (16)` | `userProfile (0)` | `Op 13: GET /users/me` | `T01 users`, `T02 patient_profiles` |
| **`10`** | تعديل الملف الشخصي وجهات اتصال الطوارئ | `/patient/profile/edit` | `ProfileSettingsBloc (16)` | `userProfile (0)` | `Op 14: PATCH /users/me` | `T01 users`, `T02 patient_profiles` |
| **`11`** | المساعدة والدعم والأسئلة الشائعة (`19800`) | `/settings/help-support` | `ProfileSettingsBloc (16)` | `userProfile (0)` | `Op 13: GET /users/me` | `T33 support_tickets` |
| **`12`** | حول التطبيق والسياسات القانونية (`قانون 151/2020`) | `/settings/about-legal` | `ProfileSettingsBloc (16)` | `userProfile (0)` | `Op 15: DELETE /users/me/erase` | `T01 users`, `T35 audit_logs` |
| **`13`** | تعيين كلمة مرور جديدة (`Reset Password`) | `/auth/reset-password` | `OtpAndRecoveryBloc (05)` | `userProfile (0)` | `Op 03: POST /auth/otp/verify` | `T01 users`, `T22 refresh_tokens` |
| **`14`** | الإعدادات وتخصيص حجم الخط والصوت (`Accessibility`) | `/settings/main` | `AccessibilityCubit (01)` | `userProfile (0)` | `Op 14: PATCH /users/me` | `T02 patient_profiles` |
| **`15`** | السجل الصحي ومؤشر الاستقرار `CSS v2.5` (`98% / 33%`) | `/patient/health-record` | `HealthVitalsBloc (10)` | `vitals (4)`, `doctorNotes (5)` | `Op 33, Op 34, Op 35: GET /vitals/analytics` | `T18 vital_readings`, `T19 doctor_notes` |
| **`16`** | جدول أدويتي اليومي والأسبوعي (`أدويتي`) | `/patient/medications` | `MedicationsBloc (07)` | `medications (1)`, `doseLogs (3)` | `Op 20, Op 26, Op 27: POST /medications/doses/action` | `T11 medications`, `T13 schedules`, `T14 dose_logs` |
| **`17`** | الرئيسية للمريض + `اتكلم مع سند` + `اقتراحات ليومك` | `/patient/home` | `PatientDashboardBloc (06)` + `VoiceAssistantBloc (09)` | `doseLogs (3)`, `dailyRoutine (8)` | `Op 26, Op 31: POST /voice/command`, `Op 61` | `T14 dose_logs`, `T32 daily_routine_logs` |
| **`18`** | إنشاء حساب مريض جديد (`بياناتك الأساسية والصحية`) | `/auth/register/patient` | `AuthSessionBloc (04)` | `userProfile (0)` | `Op 01: POST /auth/register` | `T01 users`, `T02 patient_profiles` |
| **`19`** | اختيار نوع الحساب (`مريض • مرافق • طبيب`) | `/auth/role-selection` | `AuthSessionBloc (04)` | `userProfile (0)` | محلي قبل التسجيل | `T01 users` |
| **`20`** | تسجيل الدخول + البصمة العتادية (`ECDSA P-256`) | `/auth/login` | `AuthSessionBloc (04)` | `userProfile (0)` | `Op 02, Op 08, Op 09: POST /auth/biometric/login` | `T01 users`, `T22 refresh_tokens`, `T23 biometric_keys` |
| **`21`** | شاشة الترحيب التوجيهية 3 (`طوارئ SOS بلمسة واحدة`) | `/onboarding/step-3` | `SplashOnboardingCubit (03)` | `userProfile (0)` | محلي | لا يوجد |
| **`22`** | شاشة الترحيب التوجيهية 2 (`عائلتك وطبيبك معك`) | `/onboarding/step-2` | `SplashOnboardingCubit (03)` | `userProfile (0)` | محلي | لا يوجد |
| **`23`** | شاشة الترحيب التوجيهية 1 (`تذكير ذكي بأدويتك`) | `/onboarding/step-1` | `SplashOnboardingCubit (03)` | `userProfile (0)` | محلي | لا يوجد |
| **`24`** | شاشة الإقلاع (`سَنَد — معك في كل خطوة`) | `/splash` | `SplashOnboardingCubit (03)` | جميع الصناديق (`0..10`) | `Op 05: POST /auth/token/refresh` | `T22 refresh_tokens` |
| **`25`** | تفاصيل الشخص المرتبط وإدارة صلاحيات `ABAC` | `/care-circle/member/:id` | `CareCircleQrBloc (13)` | `careCircle (6)` | `Op 48: PATCH /care-circle/links/{id}`, `Op 49: DELETE` | `T06 care_circle_links` |
| **`26`** | فريق الرعاية الصحية (`الأطباء والمرافقون والصيدلية`) | `/care-circle/list` | `CareCircleQrBloc (13)` | `careCircle (6)` | `Op 47: GET /care-circle/members` | `T06 care_circle_links` |
| **`27`** | تفاصيل الدواء، عداد الأقراص، وطلب إعادة الصرف | `/patient/medications/:id` | `MedicationsBloc (07)` | `medications (1)` | `Op 22, Op 24, Op 63: POST /pharmacy/orders` | `T11 medications`, `T15 refill_requests` |
| **`28`** | إضافة أو تعديل دواء + فحص `SQLite FTS5 & DDI` | `/patient/medications/add` | `MedicationsBloc (07)` | `medications (1)` + `FTS5 DB` | `Op 21: POST /medications`, `Op 23: PATCH` | `T07..T13` (`drug_catalog`, `medications`) |
| **`29`** | صندوق رسائل الرعاية الصحية (`قائمة المحادثات`) | `/chat/rooms` | `HealthcareChatBloc (14)` | `chatMessages (7)` | `Op 50: GET /chat/rooms`, `Op 51: POST` | `T29 chat_rooms`, `T30 chat_messages` |
| **`30`** | إضافة عضو جديد ومسح رمز `QR` الموقّع (`RS256`) | `/care-circle/qr-scan` | `CareCircleQrBloc (13)` | `careCircle (6)` | `Op 45: POST /care-circle/qr-token`, `Op 46: join` | `T06 care_circle_links` |
| **`31`** | غرفة المحادثة المباشرة والردود السريعة والصوتية | `/chat/rooms/:room_id` | `HealthcareChatBloc (14)` | `chatMessages (7)` | `Op 52, Op 53: POST /chat/rooms/{id}/messages` | `T30 chat_messages` |
| **`32`** | مراجعة بيانات الروشتة الممسوحة (`Qwen2-VL + LASA`) | `/patient/ocr/review/:job_id` | `PrescriptionOcrBloc (08)` | `medications (1)` | `Op 28, Op 29, Op 30: POST /ocr/prescriptions/{id}/confirm` | `T16 prescription_ocr_scans`, `T17 items` |
| **`33`** | تسجيل حساب طبيب ورفع شهادة النقابة (`سَنَد الطبيب`) | `/auth/register/doctor` | `AuthSessionBloc (04)` | `userProfile (0)` | `Op 01, Op 17: POST /doctors/me/verification-documents` | `T01 users`, `T04 doctor_profiles`, `T28` |
| **`34`** | ملف المريض السريري الشامل لدى الطبيب (`PAT-20481`) | `/doctor/patients/:id` | `DoctorPortalBloc (17)` | `doctorPortalCache (10)` | `Op 35, Op 54, Op 55: POST /doctor-notes` | `T18 vital_readings`, `T19 doctor_notes` |
| **`35`** | قائمة مرضى الطبيب ومؤشرات استقرارهم (`قائمة المرضى`) | `/doctor/patients` | `DoctorPortalBloc (17)` | `doctorPortalCache (10)` | `Op 47: GET /care-circle/members` | `T06 care_circle_links`, `T02 patient_profiles` |
| **`36`** | جدول مواعيد عيادة الطبيب (`إدارة المواعيد`) | `/doctor/appointments` | `DoctorPortalBloc (17)` | `doctorPortalCache (10)` | `Op 57: GET /appointments`, `Op 59: PATCH` | `T31 appointments` |
| **`37`** | اللوحة الرئيسية لبوابة الطبيب والتنبيهات السريرية | `/doctor/home` | `DoctorPortalBloc (17)` | `doctorPortalCache (10)` | `Op 35, Op 57, Op 67: GET /notifications` | `T18 vital_readings`, `T27 notifications`, `T31` |
| **`38`** | مركز الإشعارات الموحد (`الأدوية • القياسات • الطوارئ`) | `/notifications` | `ProfileSettingsBloc (16)` | `userProfile (0)` | `Op 67: GET /notifications`, `Op 68: PATCH` | `T27 notifications` |
| **`39`** | حجز موعد عيادة أو استشارة عن بُعد للمريض | `/patient/appointments/book` | `ProfileSettingsBloc (16)` | `userProfile (0)` | `Op 58: POST /appointments` | `T31 appointments` |
| **`40`** | إعدادات عيادة الطبيب وساعات العمل والطوارئ | `/doctor/settings` | `DoctorPortalBloc (17)` | `doctorPortalCache (10)` | `Op 18: GET /doctors/me/clinic-settings`, `Op 19` | `T04 doctor_profiles` |
| **`41`** | **[بوابة ويب]** لوحة الإدارة لاعتماد الأطباء بـ `TOTP 2FA` | `/admin/verifications` | `Flutter Web Admin State` | جلسة ويب آمنة | `Op 10, Op 69, Op 70: POST /admin/doctors/{id}/verify` | `T28 admin_verifications`, `T04 doctor_profiles` |
| **`42`** | شاشة انتظار الطبيب قيد التدقيق وإعادة رفع الوثيقة | `/doctor/pending-audit` | `AuthSessionBloc (04)` | `userProfile (0)` | `Op 17: POST /doctors/me/verification-documents` | `T04 doctor_profiles`, `T28 admin_verifications` |
| **`43`** | اللوحة الرئيسية للمرافق ومبدّل المرضى (`Caregiver Home`) | `/caregiver/home` | `CaregiverPortalBloc (15)` | `careCircle (6)` | `Op 47, Op 26, Op 35` | `T06 care_circle_links`, `T02 patient_profiles` |
| **`44`** | خريطة تتبع الطوارئ الحية للمرافق (`Live SOS Map`) | `/caregiver/sos-live-map/:id` | `CaregiverPortalBloc (15)` | `careCircle (6)` | `Op 39: GET /sos/{id}`, `Op 41: acknowledge`, `Op 42` | `T25 sos_incidents`, `T26 breadcrumbs` |
| **`45`** | شاشة تصعيد الجرعة الفائتة الذكية للمرافق | `/caregiver/missed-dose/:id` | `CaregiverPortalBloc (15)` | `doseLogs (3)` | `Op 27: POST /medications/doses/action` | `T14 dose_logs`, `T02 patient_profiles` |
| **`46`** | شاشة إقران أجهزة البلوتوث الطبية (`BLE GATT & RACP`) | `/patient/vitals/ble-pairing` | `BleMedicalDeviceBloc (11)` | `vitals (4)` | `Op 36: POST /vitals/ble-devices`, `Op 37: DELETE` | `T18 vital_readings` |
| **`47`** | **[بوابة ويب]** بوابة الصيدلية المعتمدة (`PH-30120`) | `/pharmacy/orders` | `Flutter Web Pharmacy State` | جلسة ويب آمنة | `Op 64: GET /pharmacy/orders`, `Op 65: PATCH` | `T05 pharmacy_profiles`, `T15 refill_requests` |

## 5. ملخص الحالات الحدية الاثنتي عشرة المغلقة في `v2.5.0-Audited`

1. **قفل `AndroidKeyStore` في وضع `Direct Boot` قبل فك قفل الهاتف:** إرجاع `HiveInitResult.lockedBackgroundMode` وتشغيل منبه صوتي عام بدون لمس الصناديق المشفرة أو مسح المفتاح.
2. **فتح `SQLite FTS5` من `assets/` والرموز الخاصة:** النسخ عبر `rootBundle` إلى `ApplicationDocumentsDirectory`، وتطهير الاستعلام بـ `_sanitizeFtsQuery`، والتشغيل داخل `Persistent Worker Isolate` في `< 1ms`.
3. **تجمد `AudioSession` عند ورود مكالمة `GSM`:** الاستماع لـ `interruptionEventStream` وإعادة `_currentMode = SanadAudioMode.idle` فور بدء المكالمة.
4. **توقف طابور المزامنة (`Head-of-Line Blocking`):** استخدام `ScheduleCreateItem` (`UUIDv7`) و`depends_on_action_id` لعزل العمليات المرفوضة في `dead_letter_sync_logs` (`[TABLE 34]`).
5. **طرد المرافق عبر 4 عمال `Uvicorn`:** استخدام `AsyncRedisManager` ومجموعة `sio:user_sids:{user_id}` في `realtime_hub.py`.
6. **سباق الحالة بين `TAKEN` ومهمة تصعيد `Celery`:** التريجر `trg_dose_logs_state_machine` في PostgreSQL 16 يمنع التراجع من `TAKEN`.
7. **تفرع سلسلة `audit_logs` تحت التزامن:** تقسيم السلسلة حسب `stream_key` مع `pg_advisory_xact_lock(hashtext(stream_key))`.
8. **بطء القلب الحاد مع حاصرات بيتا (`Concor 5mg`):** فرض سقف حرج `CSS <= 25% (CRITICAL)` عند `HR < 45 bpm`.
9. **قيم الحراسة `0x07FF NaN` في أجهزة بلوتوث الضغط والسكر:** فحصها في `Ieee11073Parser.parseSFloat` وإرجاع `double.nan` مع سحب القراءات المخزنة عبر `RACP 0x2A52`.
10. **انقطاع GPS داخل المصعد أو البدروم أثناء الطوارئ:** جعل `latitude/longitude NULLABLE` في `sos_incidents` مع `indoor_fallback_used = true` واستخدام آخر عنوان مؤكد.
11. **تعارض `FlashAttention-2` مع كارت `Colab Tesla T4 (sm_75)` يوم المناقشة:** توفير ملف `requirements-ai-t4-defense.txt` بـ `bitsandbytes 4-bit NF4` و`SDPA`.
12. **إعادة استخدام تحدي البصمة (`Replay Attack`) أو دخول الأدمن بدون `2FA`:** استهلاك التحدي ذرياً بأمر `Redis GETDEL` وفحص `"totp" in claims["amr"]` في `RequireCareCirclePermission`.
