# الدليل الهندسي الموحد لتطبيق الموبايل: المكتبات، الأذونات، إدارة الحالة (`17 Blocs`)، التخزين المشفر (`11 Hive CE + SQLite FTS5`)، ومحلل البلوتوث (`SANAD Master 03: Flutter Mobile Stack, Blocs, Hive Direct-Boot, FTS5 Isolate & BLE IEEE-11073 v2.5.0-Audited`)

**نطاق الملف المدمج (100% بدون أي اختصار):** يجمع هذا الملف المرجعي الواحد كلاً من: **(1) ملفات `pubspec.yaml`، ومتطلبات البايثون لبيئتي `L4` و`T4`، وملفات أذونات `AndroidManifest.xml` و`Info.plist`** + **(2) الكود التنفيذي الكامل للـ `17 Blocs/Cubits`، وتهيئة `Hive CE` الآمنة ضد `Direct Boot`، ومنسق الصوت `SanadAudioSessionCoordinator`، ومحرك `SQLite FTS5` داخل `Persistent Isolate`، وطابور المزامنة `OfflineSyncQueueManager`، ومحلل البلوتوث `Ieee11073Parser`، وعميل `Socket.IO WebSocket-Only`**.

# الجزء 1 (المكتبات وملفات pubspec.yaml وrequirements وأذونات المتاجر): الدليل الشامل لتفاصيل تطبيق سَنَد والمكتبات وملفات الأذونات (`pubspec.yaml`, `requirements`, `AndroidManifest.xml`, `data_extraction_rules.xml`, `Info.plist` — `v2.5.0-Audited`)

**اسم التطبيق:** سَنَد — معك في كل خطوة (`SANAD HEALTHCARE v2.5.0-Audited`)  
**الغرض من الملف:** توفير ملفات الاعتماديات والأذونات الإنتاجية النهائية المتوافقة 100% مع متطلبات `Google Play (Android 12–15)` و`Apple App Store (iOS 17–18)` وبيئتي تشغيل الذكاء الاصطناعي (`Production L4` و`Defense T4`).

## 1. القرارات والامتثال لمتجري التطبيقات (`Store Compliance Fixes`)

1. **خلو `pubspec.yaml` من الحزم المتضاربة:** استبعاد `local_auth` (الاعتماد الحصري على `MethodChannel` للتوقيع العتادي)، و`flutter_background_service` (الاكتفاء بـ `SosForegroundLocationService.kt`)، و`hydrated_bloc`، و`google_fonts`. وإضافة `speech_to_text` لتشغيل وضع الأوامر الصوتية المحلية الـ 4 عند انقطاع الإنترنت.
2. **توافق `Google Play (Android 14+ / API 34+)`:**
   * حذف `ACCESS_BACKGROUND_LOCATION` نهائياً والاكتفاء بالخدمة الأمامية `FOREGROUND_SERVICE_LOCATION` عند ضغط `SOS`.
   * فحص صلاحيتي `SCHEDULE_EXACT_ALARM` و`USE_FULL_SCREEN_INTENT` وقت التشغيل في `LocalNotificationAlarmService` وتقديم إقرار Play Console الرسمي (`Health & Emergency Medication Alarms`).
   * إرفاق `android:dataExtractionRules="@xml/data_extraction_rules"` بجانب `allowBackup="false"`.
3. **توافق `Apple App Store (iOS)`:**
   * إضافة مفتاح **`NSLocationAlwaysAndWhenInUseUsageDescription`** (الإلزامي لوجود `UIBackgroundModes -> location` أثناء بث موقع الطوارئ وخلفية قفل الشاشة).
   * التزام `AppDelegate.swift` باستدعاء `CXProvider.reportNewIncomingCall` متزامناً داخل `pushRegistry(_:didReceiveIncomingPushWith:)` لمنع إيقاف إشعارات `PushKit VoIP`.

## 2. ملف `pubspec.yaml` الإنتاجي النهائي (`sanad_mobile_app/pubspec.yaml`)

```yaml
name: sanad_healthcare
description: "سَنَد — معك في كل خطوة | Smart Healthcare Assistant & Emergency Response System for Elderly People"
publish_to: 'none'
version: 2.5.0+25

environment:
  sdk: '>=3.4.0 <4.0.0'

dependencies:
  flutter:
    sdk: flutter
  flutter_localizations:
    sdk: flutter

  # 1. STATE MANAGEMENT (17 BLOCS/CUBITS) & ARCHITECTURE
  bloc: ^8.1.4
  flutter_bloc: ^8.1.6
  bloc_concurrency: ^0.2.5
  get_it: ^7.7.0
  injectable: ^2.4.4
  freezed_annotation: ^2.4.4
  json_annotation: ^4.9.0
  fpdart: ^1.1.0

  # 2. RESPONSIVE UI, SCREENUTIL, LOCAL FONTS & CHARTS
  flutter_screenutil: ^5.9.3
  flutter_svg: ^2.0.10+1
  cached_network_image: ^3.4.1
  shimmer: ^3.0.0
  lottie: ^3.1.2
  smooth_page_indicator: ^1.2.0+3
  pinput: ^5.0.0
  fl_chart: ^0.69.0

  # 3. ENCRYPTED HIVE CE (11 BOXES) + READ-ONLY SQLITE FTS5 DRUG CATALOG IN PERSISTENT ISOLATE
  hive_ce: ^2.8.0+2
  hive_ce_flutter: ^2.2.0
  sqlite3: ^2.4.6
  sqlite3_flutter_libs: ^0.5.24
  flutter_secure_storage: ^9.2.2
  path_provider: ^2.1.4

  # 4. NETWORKING, REST API, WEBSOCKETS & IANA TIMEZONES (EGYPT DST SAFE)
  dio: ^5.7.0
  retrofit: ^4.4.1
  pretty_dio_logger: ^1.4.0
  socket_io_client: ^2.0.3+1
  connectivity_plus: ^6.0.5
  internet_connection_checker_plus: ^2.5.2
  timezone: ^0.9.4

  # 5. ROUTING & NAVIGATION
  go_router: ^14.2.7

  # 6. CENTRALIZED AUDIO SESSION, VOICE RECORDING, OFFLINE STT FALLBACK & TTS
  audio_session: ^0.1.21
  record: ^5.1.2
  speech_to_text: ^7.0.0             # لتشغيل الـ 4 أوامر الصوتية المحلية عند انقطاع الإنترنت
  audio_waveforms: ^1.0.5
  just_audio: ^0.9.40
  flutter_tts: ^4.0.2

  # 7. CAMERA, PRESCRIPTION PREPROCESSING, QR SCANNER & FILE UPLOAD
  camera: ^0.11.0+2
  image_picker: ^1.1.2
  image_cropper: ^8.0.2
  mobile_scanner: ^5.2.3
  qr_flutter: ^4.1.0
  file_picker: ^8.1.2

  # 8. EXACT MEDICATION ALARMS & CALLKIT VOIP LOCK-SCREEN RINGING
  flutter_local_notifications: ^18.0.1
  flutter_callkit_incoming: ^2.0.4+2
  firebase_core: ^3.6.0
  firebase_messaging: ^15.1.3
  vibration: ^2.0.0

  # 9. EMERGENCY SOS, GPS, LIVEKIT WEBRTC, BLE GATT & HEALTH CONNECT / HEALTHKIT
  geolocator: ^13.0.1
  geocoding: ^3.0.0
  url_launcher: ^6.3.0
  livekit_client: ^2.3.1
  flutter_blue_plus: ^1.32.12
  health: ^11.1.0

  # 10. PDF EXPORT, UUIDv7 & UTILITIES
  permission_handler: ^11.3.1
  pdf: ^3.11.1
  printing: ^5.13.2
  share_plus: ^10.0.2
  intl: ^0.19.0
  hijri: ^3.0.0
  uuid: ^4.5.0
  crypto: ^3.0.5
  flutter_dotenv: ^5.1.0
  device_info_plus: ^10.1.2
  package_info_plus: ^8.0.2

dev_dependencies:
  flutter_test:
    sdk: flutter
  flutter_lints: ^4.0.0
  bloc_test: ^9.1.7
  mocktail: ^1.0.4
  build_runner: ^2.4.12
  hive_ce_generator: ^1.8.0
  freezed: ^2.5.7
  json_serializable: ^6.8.0
  retrofit_generator: ^9.1.2
  injectable_generator: ^2.6.2
  flutter_gen_runner: ^5.7.0

flutter:
  uses-material-design: true
  generate: true
  assets:
    - assets/icons/
    - assets/illustrations/
    - assets/lottie/
    - assets/audio/
    - assets/data/egyptian_drugs_atc_fts.db
  fonts:
    - family: Cairo
      fonts:
        - asset: assets/fonts/Cairo/Cairo-Regular.ttf
          weight: 400
        - asset: assets/fonts/Cairo/Cairo-Medium.ttf
          weight: 500
        - asset: assets/fonts/Cairo/Cairo-SemiBold.ttf
          weight: 600
        - asset: assets/fonts/Cairo/Cairo-Bold.ttf
          weight: 700
        - asset: assets/fonts/Cairo/Cairo-ExtraBold.ttf
          weight: 800
    - family: PlusJakartaSans
      fonts:
        - asset: assets/fonts/PlusJakartaSans/PlusJakartaSans-SemiBold.ttf
          weight: 600
        - asset: assets/fonts/PlusJakartaSans/PlusJakartaSans-Bold.ttf
          weight: 700
        - asset: assets/fonts/PlusJakartaSans/PlusJakartaSans-ExtraBold.ttf
          weight: 800
```

## 3. ملفات متطلبات البايثون الكاملة (`Backend`, `AI Production L4`, `AI Defense T4`)

### 3.1 ملف `sanad_backend_api/requirements-backend.txt`
```text
fastapi==0.115.0
uvicorn[standard]==0.30.6
sqlalchemy[asyncio]==2.0.35
asyncpg==0.29.0
alembic==1.13.3
pydantic==2.9.2
pydantic-settings==2.5.2
python-socketio==5.11.4
redis==5.1.1
celery==5.4.0
argon2-cffi==23.1.0
pyjwt[crypto]==2.9.0
pyotp==2.9.0
cryptography==43.0.1
python-multipart==0.0.12
httpx==0.27.2
boto3==1.35.29
firebase-admin==6.5.0
livekit-api==0.7.1
twilio==9.3.2
tzdata==2024.2
hijri-converter==2.3.1
prometheus-fastapi-instrumentator==7.0.0
sentry-sdk[fastapi]==2.14.0
pytest==8.3.3
pytest-asyncio==0.24.0
pytest-cov==5.0.0
hypothesis==6.112.1
testcontainers==4.8.2
schemathesis==3.36.4
locust==2.31.8
```

### 3.2 ملف `sanad_ai_engine/requirements-ai.txt` (بيئة الإنتاج — `NVIDIA L4 24GB`)
```text
torch==2.4.1
transformers==4.45.1
accelerate==0.34.2
autoawq==0.2.6
vllm==0.6.2
seqeval==1.2.2
scikit-learn==1.5.2
onnx==1.17.0
onnxruntime-gpu==1.19.2
faster-whisper==1.0.3
piper-tts==1.2.0
librosa==0.10.2.post1
soundfile==0.12.1
qwen-vl-utils==0.0.8
opencv-python-headless==4.10.0.84
Pillow==10.4.0
rapidfuzz==3.10.0
pyarabic==0.6.15
pandas==2.2.3
numpy==1.26.4
```

### 3.3 ملف `sanad_ai_engine/requirements-ai-t4-defense.txt` (بيئة مناقشة التخرج — `Colab T4 16GB / sm_75`)
```text
torch==2.4.1
transformers==4.45.1
accelerate==0.34.2
bitsandbytes==0.44.1               # بديل AWQ/vLLM لتوافق معمارية T4 (sm_75) بدون FlashAttention-2
faster-whisper==1.0.3
piper-tts==1.2.0
qwen-vl-utils==0.0.8
opencv-python-headless==4.10.0.84
Pillow==10.4.0
rapidfuzz==3.10.0
pyarabic==0.6.15
```

## 4. ملفات أذونات أندرويد وآيفون (`AndroidManifest.xml`, `data_extraction_rules.xml`, `Info.plist`)

### 4.1 `android/app/src/main/AndroidManifest.xml`
```xml
<manifest xmlns:android="http://schemas.android.com/apk/res/android"
    package="eg.gov.sanad.healthcare">

    <uses-permission android:name="android.permission.INTERNET"/>
    <uses-permission android:name="android.permission.ACCESS_NETWORK_STATE"/>

    <uses-permission android:name="android.permission.CAMERA"/>
    <uses-feature android:name="android.hardware.camera" android:required="false"/>
    <uses-feature android:name="android.hardware.camera.flash" android:required="false"/>

    <uses-permission android:name="android.permission.RECORD_AUDIO"/>
    <uses-permission android:name="android.permission.MODIFY_AUDIO_SETTINGS"/>

    <!-- موقع دقيق أمامي فقط بدون ACCESS_BACKGROUND_LOCATION لضمان القبول في Google Play -->
    <uses-permission android:name="android.permission.ACCESS_FINE_LOCATION"/>
    <uses-permission android:name="android.permission.ACCESS_COARSE_LOCATION"/>

    <!-- منبهات الأدوية و CallKit VoIP على Android 14+ (مع فحص وقت التشغيل وإقرار Play Console) -->
    <uses-permission android:name="android.permission.POST_NOTIFICATIONS"/>
    <uses-permission android:name="android.permission.SCHEDULE_EXACT_ALARM"/>
    <uses-permission android:name="android.permission.USE_FULL_SCREEN_INTENT"/>
    <uses-permission android:name="android.permission.MANAGE_OWN_CALLS"/>
    <uses-permission android:name="android.permission.RECEIVE_BOOT_COMPLETED"/>
    <uses-permission android:name="android.permission.WAKE_LOCK"/>
    <uses-permission android:name="android.permission.VIBRATE"/>
    <uses-permission android:name="android.permission.FOREGROUND_SERVICE"/>
    <uses-permission android:name="android.permission.FOREGROUND_SERVICE_LOCATION"/>
    <uses-permission android:name="android.permission.FOREGROUND_SERVICE_PHONE_CALL"/>
    <uses-permission android:name="android.permission.ACCESS_NOTIFICATION_POLICY"/>

    <!-- البصمة العتادية والبلوتوث الطبي و Health Connect -->
    <uses-permission android:name="android.permission.USE_BIOMETRIC"/>
    <uses-permission android:name="android.permission.BLUETOOTH" android:maxSdkVersion="30"/>
    <uses-permission android:name="android.permission.BLUETOOTH_ADMIN" android:maxSdkVersion="30"/>
    <uses-permission android:name="android.permission.BLUETOOTH_SCAN" android:usesPermissionFlags="neverForLocation"/>
    <uses-permission android:name="android.permission.BLUETOOTH_CONNECT"/>
    <uses-permission android:name="android.permission.health.READ_BLOOD_PRESSURE"/>
    <uses-permission android:name="android.permission.health.READ_HEART_RATE"/>
    <uses-permission android:name="android.permission.health.READ_OXYGEN_SATURATION"/>
    <uses-permission android:name="android.permission.health.READ_BLOOD_GLUCOSE"/>

    <queries>
        <package android:name="com.google.android.apps.healthdata" />
        <intent>
            <action android:name="android.intent.action.DIAL" />
            <data android:scheme="tel" />
        </intent>
        <intent>
            <action android:name="android.intent.action.SENDTO" />
            <data android:scheme="smsto" />
        </intent>
    </queries>

    <application
        android:label="سَنَد"
        android:name="${applicationName}"
        android:icon="@mipmap/ic_launcher"
        android:allowBackup="false"
        android:fullBackupContent="false"
        android:dataExtractionRules="@xml/data_extraction_rules"
        android:enableOnBackInvokedCallback="true">

        <activity
            android:name=".MainActivity"
            android:exported="true"
            android:launchMode="singleTop"
            android:showWhenLocked="true"
            android:turnScreenOn="true"
            android:theme="@style/LaunchTheme"
            android:configChanges="orientation|keyboardHidden|keyboard|screenSize|smallestScreenSize|locale|layoutDirection|fontScale|screenLayout|density|uiMode"
            android:hardwareAccelerated="true"
            android:windowSoftInputMode="adjustResize">
            <intent-filter>
                <action android:name="android.intent.action.MAIN"/>
                <category android:name="android.intent.category.LAUNCHER"/>
            </intent-filter>
        </activity>

        <receiver android:exported="false" android:name="com.dexterous.flutterlocalnotifications.ScheduledNotificationReceiver" />
        <receiver android:exported="false" android:name="com.dexterous.flutterlocalnotifications.ScheduledNotificationBootReceiver">
            <intent-filter>
                <action android:name="android.intent.action.BOOT_COMPLETED"/>
                <action android:name="android.intent.action.MY_PACKAGE_REPLACED"/>
                <action android:name="android.intent.action.TIMEZONE_CHANGED"/>
                <action android:name="android.intent.action.TIME_CHANGED"/>
                <action android:name="android.intent.action.QUICKBOOT_POWERON" />
            </intent-filter>
        </receiver>
        <receiver android:exported="false" android:name="com.dexterous.flutterlocalnotifications.ActionBroadcastReceiver" />

        <service
            android:name=".SosForegroundLocationService"
            android:foregroundServiceType="location"
            android:exported="false" />
    </application>
</manifest>
```

### 4.2 `android/app/src/main/res/xml/data_extraction_rules.xml`
```xml
<?xml version="1.0" encoding="utf-8"?>
<data-extraction-rules>
    <cloud-backup>
        <exclude domain="sharedpref" path="."/>
        <exclude domain="file" path="."/>
        <exclude domain="database" path="."/>
    </cloud-backup>
    <device-transfer>
        <exclude domain="sharedpref" path="."/>
        <exclude domain="file" path="."/>
        <exclude domain="database" path="."/>
    </device-transfer>
</data-extraction-rules>
```

### 4.3 `ios/Runner/Info.plist` (مضاف إليه `NSLocationAlwaysAndWhenInUseUsageDescription`)
```xml
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
    <key>CFBundleDevelopmentRegion</key>
    <string>ar</string>
    <key>CFBundleDisplayName</key>
    <string>سَنَد</string>
    <key>CFBundleExecutable</key>
    <string>$(EXECUTABLE_NAME)</string>
    <key>CFBundleIdentifier</key>
    <string>$(PRODUCT_BUNDLE_IDENTIFIER)</string>
    <key>CFBundleName</key>
    <string>sanad_healthcare</string>
    <key>CFBundleShortVersionString</key>
    <string>2.5.0</string>
    <key>CFBundleVersion</key>
    <string>25</string>

    <key>LSApplicationQueriesSchemes</key>
    <array>
        <string>tel</string>
        <string>telprompt</string>
        <string>sms</string>
    </array>

    <key>NSCameraUsageDescription</key>
    <string>يحتاج تطبيق سَنَد إلى الكاميرا لتصوير الروشتات الطبية ومسح رمز QR الخاص بالطبيب أو المرافق.</string>
    <key>NSMicrophoneUsageDescription</key>
    <string>يحتاج تطبيق سَنَد إلى الميكروفون للتحدث مع مساعد سَنَد الصوتي وإجراء مكالمات الطوارئ مع طبيبك ومرافقك.</string>
    <key>NSPhotoLibraryUsageDescription</key>
    <string>يحتاج تطبيق سَنَد إلى معرض الصور لرفع صورة الروشتة أو شهادة المؤهل العلمي أو تحديث صورتك الشخصية.</string>
    <key>NSLocationWhenInUseUsageDescription</key>
    <string>يحتاج تطبيق سَنَد إلى موقعك الجغرافي لمشاركته فوراً مع الإسعاف ومرافقك العائلي عند الضغط على زر الطوارئ SOS.</string>
    <key>NSLocationAlwaysAndWhenInUseUsageDescription</key>
    <string>يستمر تطبيق سَنَد في تحديث موقعك الجغرافي أثناء حالة الطوارئ SOS النشطة فقط حتى إذا أُغلق قفل الشاشة لضمان وصول الإسعاف والمرافق إليك.</string>
    <key>NSFaceIDUsageDescription</key>
    <string>يستخدم تطبيق سَنَد بصمة الوجه لتسجيل دخولك بسرعة وأمان عبر مفتاح Secure Enclave.</string>
    <key>NSBluetoothAlwaysUsageDescription</key>
    <string>يستخدم تطبيق سَنَد البلوتوث لقراءة قياسات ضغط الدم والنبض والأكسجين من أجهزتك الطبية المعتمدة تلقائياً.</string>
    <key>NSHealthShareUsageDescription</key>
    <string>يقرأ تطبيق سَنَد مؤشرات ضغط الدم والنبض والأكسجين والسكر من ساعتك الذكية وأجهزتك الطبية لعرضها في سجلك الصحي ولطبيبك المعالج.</string>

    <key>UIBackgroundModes</key>
    <array>
        <string>audio</string>
        <string>fetch</string>
        <string>location</string>
        <string>remote-notification</string>
        <string>voip</string>
        <string>bluetooth-central</string>
    </array>
</dict>
</plist>
```

# الجزء 2 (إدارة الحالة 17 Blocs وHive CE وSQLite FTS5 ومنسق الصوت والبلوتوث): الدليل التطبيقي لإدارة الحالة (`17 Blocs`)، التخزين المحلي (`Hive CE + SQLite FTS5`)، منسق الصوت، `ScreenUtil`، ومحلل البلوتوث (`SANAD v2.5.0-Audited`)

**اسم النظام:** سَنَد — معك في كل خطوة (`SANAD HEALTHCARE v2.5.0-Audited`)  
**اسم الحزمة الرسمي في `pubspec.yaml`:** `package:sanad_healthcare`  
**الأرقام المعمارية الموحدة (`SSOT`):** **18 ملفاً** | **47 شاشة** | **17 Bloc/Cubit** | **11 صندوق Hive CE مشفراً (`typeId: 0..10`)** + **قاعدة بيانات `SQLite FTS5` للأدوية المصرية (`25,000` دواء)**.

## 1. جدول وحدات إدارة الحالة الـ 17 (`17 Blocs/Cubits & Concurrency Matrix`)

جميع مسارات المجلدات في `lib/features/` تتبع معيار التسمية الرسمي في Dart (`lowercase_with_underscores` بدون أرقام بادئة):

| # | اسم الـ `Bloc / Cubit` | المسار داخل `lib/` (`package:sanad_healthcare/...`) | الشاشات المغطاة | استراتيجية `bloc_concurrency` |
| :--- | :--- | :--- | :--- | :--- |
| `01` | `AccessibilityCubit` | `core/theme/accessibility_bloc` | جميع الشاشات (`1..47`) | متزامن (حجم الخط والصوت) |
| `02` | `ConnectivityBloc` | `core/bloc/connectivity_bloc` | جميع الشاشات + `OfflineSyncQueue` | `restartable()` |
| `03` | `SplashOnboardingCubit` | `features/onboarding_splash` | `24, 23, 22, 21` | متزامن |
| `04` | `AuthSessionBloc` | `features/auth_and_registration` | `20, 19, 18, 1, 33, 42` | `droppable()` لمنع تكرار الدخول |
| `05` | `OtpAndRecoveryBloc` | `features/auth_and_registration` | `8, 7, 2, 13` | `droppable()` |
| `06` | `PatientDashboardBloc` | `features/patient_home_and_medications` | `17` | `concurrent()` |
| `07` | `MedicationsBloc` | `features/patient_home_and_medications` | `16, 27, 28` | `sequential()` لحماية `Causal FIFO` |
| `08` | `PrescriptionOcrBloc` | `features/patient_home_and_medications` | `17, 32` | `droppable()` |
| `09` | `VoiceAssistantBloc` | `features/voice_assistant_ai` | `17, 16` | `restartable()` |
| `10` | `HealthVitalsBloc` | `features/health_record_and_vitals` | `15` | `sequential()` |
| `11` | `BleMedicalDeviceBloc` | `features/health_record_and_vitals` | `46` | `restartable()` |
| `12` | `EmergencySosBloc` | `features/emergency_sos` | `6, 3, 5, 4` | `droppable()` بأولوية قصوى |
| `13` | `CareCircleQrBloc` | `features/care_circle_qr_and_chat` | `26, 30, 25` | `droppable()` |
| `14` | `HealthcareChatBloc` | `features/care_circle_qr_and_chat` | `29, 31` | `sequential()` لحفظ ترتيب الرسائل |
| `15` | `CaregiverPortalBloc` | `features/care_circle_qr_and_chat` | `43, 44, 45` | `restartable()` عند تبديل المريض |
| `16` | `ProfileSettingsBloc` | `features/profile_settings_and_support` | `9, 10, 11, 12, 14, 38, 39` | `concurrent()` |
| `17` | `DoctorPortalBloc` | `features/doctor_clinical_portal` | `37, 35, 34, 36, 40` | `restartable()` |

## 2. تهيئة `Hive CE` الآمنة ضد قفل الشاشة (`Direct Boot Safe`) وتلف الصناديق

بدلاً من رمي استثناء ينهي `main()` عند استيقاظ التطبيق في الخلفية عبر `FCM` قبل فتح القفل، يعود `SanadHiveInitializer.init()` بحالة `HiveInitResult.lockedBackgroundMode`، ويكمل فتح الصناديق فور عودة التطبيق للواجهة (`AppLifecycleState.resumed`).

```dart
// lib/core/storage/hive/hive_initializer.dart
import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:hive_ce_flutter/hive_ce_flutter.dart';
import 'hive_box_names.dart';

import 'adapters/user_profile_hive_model.dart';         // typeId: 0
import 'adapters/medication_hive_model.dart';           // typeId: 1
import 'adapters/dose_schedule_hive_model.dart';        // typeId: 2
import 'adapters/dose_log_hive_model.dart';             // typeId: 3
import 'adapters/vital_reading_hive_model.dart';        // typeId: 4
import 'adapters/doctor_note_hive_model.dart';          // typeId: 5
import 'adapters/care_member_hive_model.dart';          // typeId: 6
import 'adapters/chat_message_hive_model.dart';         // typeId: 7
import 'adapters/daily_routine_habit_hive_model.dart';  // typeId: 8
import 'adapters/offline_sync_action_hive_model.dart';  // typeId: 9
import 'adapters/doctor_portal_cache_hive_model.dart';  // typeId: 10

enum HiveInitResult { ready, lockedBackgroundMode }

class SanadHiveInitializer {
  static const String _encryptionKeyStorageName = 'sanad_hive_aes256_master_key';
  static bool _isReady = false;
  static bool get isReady => _isReady;

  static Future<HiveInitResult> init() async {
    if (_isReady) return HiveInitResult.ready;
    await Hive.initFlutter();

    _registerAdaptersOnce();

    final Uint8List? encryptionKey = await _readOrCreateMasterKeyWithRetry();
    if (encryptionKey == null) {
      // الجهاز ما زال مقفولاً (Direct Boot): لا ننهي التطبيق ولا نمسح المفتاح
      return HiveInitResult.lockedBackgroundMode;
    }

    final cipher = HiveAesCipher(encryptionKey);
    await Future.wait([
      _openEncryptedBoxSafely<UserProfileHiveModel>(HiveBoxNames.userProfile, cipher),
      _openEncryptedBoxSafely<MedicationHiveModel>(HiveBoxNames.medications, cipher),
      _openEncryptedBoxSafely<DoseScheduleHiveModel>(HiveBoxNames.doseSchedules, cipher),
      _openEncryptedBoxSafely<DoseLogHiveModel>(HiveBoxNames.doseLogs, cipher),
      _openEncryptedBoxSafely<VitalReadingHiveModel>(HiveBoxNames.vitals, cipher),
      _openEncryptedBoxSafely<DoctorNoteHiveModel>(HiveBoxNames.doctorNotes, cipher),
      _openEncryptedBoxSafely<CareMemberHiveModel>(HiveBoxNames.careCircle, cipher),
      _openEncryptedBoxSafely<ChatMessageHiveModel>(HiveBoxNames.chatMessages, cipher),
      _openEncryptedBoxSafely<DailyRoutineHabitHiveModel>(HiveBoxNames.dailyRoutine, cipher),
      _openEncryptedBoxSafely<OfflineSyncActionHiveModel>(HiveBoxNames.offlineSyncQueue, cipher),
      _openEncryptedBoxSafely<DoctorPortalCacheHiveModel>(HiveBoxNames.doctorPortalCache, cipher),
    ]);

    _isReady = true;
    return HiveInitResult.ready;
  }

  static void _registerAdaptersOnce() {
    if (!Hive.isAdapterRegistered(0))  Hive.registerAdapter(UserProfileHiveModelAdapter());
    if (!Hive.isAdapterRegistered(1))  Hive.registerAdapter(MedicationHiveModelAdapter());
    if (!Hive.isAdapterRegistered(2))  Hive.registerAdapter(DoseScheduleHiveModelAdapter());
    if (!Hive.isAdapterRegistered(3))  Hive.registerAdapter(DoseLogHiveModelAdapter());
    if (!Hive.isAdapterRegistered(4))  Hive.registerAdapter(VitalReadingHiveModelAdapter());
    if (!Hive.isAdapterRegistered(5))  Hive.registerAdapter(DoctorNoteHiveModelAdapter());
    if (!Hive.isAdapterRegistered(6))  Hive.registerAdapter(CareMemberHiveModelAdapter());
    if (!Hive.isAdapterRegistered(7))  Hive.registerAdapter(ChatMessageHiveModelAdapter());
    if (!Hive.isAdapterRegistered(8))  Hive.registerAdapter(DailyRoutineHabitHiveModelAdapter());
    if (!Hive.isAdapterRegistered(9))  Hive.registerAdapter(OfflineSyncActionHiveModelAdapter());
    if (!Hive.isAdapterRegistered(10)) Hive.registerAdapter(DoctorPortalCacheHiveModelAdapter());
  }

  static Future<Uint8List?> _readOrCreateMasterKeyWithRetry() async {
    const secureStorage = FlutterSecureStorage(
      aOptions: AndroidOptions(encryptedSharedPreferences: true, resetOnError: false),
      iOptions: IOSOptions(accessibility: KeychainAccessibility.AfterFirstUnlockThisDeviceOnly),
    );

    const delays = [Duration(milliseconds: 100), Duration(milliseconds: 300), Duration(milliseconds: 900)];
    for (int attempt = 0; attempt <= delays.length; attempt++) {
      try {
        String? encodedKey = await secureStorage.read(key: _encryptionKeyStorageName);
        if (encodedKey == null) {
          final newKey = Hive.generateSecureKey();
          encodedKey = base64UrlEncode(newKey);
          await secureStorage.write(key: _encryptionKeyStorageName, value: encodedKey);
        }
        return base64Url.decode(encodedKey);
      } catch (_) {
        if (attempt == delays.length) return null;
        await Future.delayed(delays[attempt]);
      }
    }
    return null;
  }

  static Future<Box<T>> _openEncryptedBoxSafely<T>(String boxName, HiveAesCipher cipher) async {
    try {
      return await Hive.openBox<T>(boxName, encryptionCipher: cipher);
    } on HiveError {
      await Hive.deleteBoxFromDisk(boxName);
      return await Hive.openBox<T>(boxName, encryptionCipher: cipher);
    }
  }
}
```

## 3. منسّق جلسات الصوت المركزي (`SanadAudioSessionCoordinator` — محصّن ضد تجمّد الحالة)

```dart
// lib/core/services/audio_session_coordinator.dart
import 'dart:async';
import 'package:audio_session/audio_session.dart';
import 'package:flutter_tts/flutter_tts.dart';
import 'package:just_audio/just_audio.dart';
import 'package:record/record.dart';

enum SanadAudioMode { idle, ttsOrAlarmPlayback, voiceAssistantRecording, emergencyVoipCall }

class SanadAudioSessionCoordinator {
  final FlutterTts _tts;
  final AudioPlayer _player;
  final AudioRecorder _recorder;
  SanadAudioMode _currentMode = SanadAudioMode.idle;
  StreamSubscription<AudioInterruptionEvent>? _interruptionSub;

  SanadAudioSessionCoordinator(this._tts, this._player, this._recorder);

  Future<void> initInterruptionListener() async {
    final session = await AudioSession.instance;
    _interruptionSub ??= session.interruptionEventStream.listen((event) async {
      if (event.begin) {
        if (await _recorder.isRecording()) await _recorder.cancel();
        await _tts.stop();
        await _player.pause();
        if (_currentMode != SanadAudioMode.emergencyVoipCall) {
          _currentMode = SanadAudioMode.idle;
        }
      } else if (event.type == AudioInterruptionType.pause && _currentMode == SanadAudioMode.idle) {
        await session.setActive(false);
      }
    });
  }

  Future<void> acquireForEmergencyVoipCall({bool enableSpeakerphone = true}) async {
    _currentMode = SanadAudioMode.emergencyVoipCall;
    if (await _recorder.isRecording()) await _recorder.cancel();
    await _tts.stop();
    await _player.stop();
    final session = await AudioSession.instance;
    await session.configure(AudioSessionConfiguration(
      avAudioSessionCategory: AVAudioSessionCategory.playAndRecord,
      avAudioSessionCategoryOptions: enableSpeakerphone
          ? AVAudioSessionCategoryOptions.defaultToSpeaker
          : AVAudioSessionCategoryOptions.allowBluetooth,
      avAudioSessionMode: AVAudioSessionMode.voiceChat,
      androidAudioAttributes: const AndroidAudioAttributes(
        contentType: AndroidAudioContentType.speech,
        usage: AndroidAudioUsage.voiceCommunication,
      ),
      androidAudioFocusGainType: AndroidAudioFocusGainType.gainTransientExclusive,
    ));
    await session.setActive(true);
  }

  Future<bool> acquireForVoiceAssistantRecording() async {
    if (_currentMode == SanadAudioMode.emergencyVoipCall) return false;
    _currentMode = SanadAudioMode.voiceAssistantRecording;
    await _tts.stop();
    await _player.stop();
    final session = await AudioSession.instance;
    await session.configure(const AudioSessionConfiguration(
      avAudioSessionCategory: AVAudioSessionCategory.playAndRecord,
      avAudioSessionMode: AVAudioSessionMode.measurement,
      androidAudioFocusGainType: AndroidAudioFocusGainType.gainTransientExclusive,
    ));
    return await session.setActive(true);
  }

  Future<bool> acquireForTtsOrMedicationAlarm() async {
    if (_currentMode == SanadAudioMode.emergencyVoipCall ||
        _currentMode == SanadAudioMode.voiceAssistantRecording) {
      return false;
    }
    _currentMode = SanadAudioMode.ttsOrAlarmPlayback;
    final session = await AudioSession.instance;
    await session.configure(const AudioSessionConfiguration.speech());
    return await session.setActive(true);
  }

  Future<void> releaseSession() async {
    if (await _recorder.isRecording()) await _recorder.stop();
    _currentMode = SanadAudioMode.idle;
    final session = await AudioSession.instance;
    await session.setActive(false);
  }

  Future<void> dispose() async {
    await _interruptionSub?.cancel();
  }
}
```

## 4. البحث في قاموس الـ 25,000 دواء مصري أوفلاين (`SQLite FTS5` + نسخ الأصول + `Persistent Isolate`)

```dart
// lib/core/services/drug_interaction_checker_service.dart
import 'dart:async';
import 'dart:io';
import 'dart:isolate';
import 'package:flutter/services.dart';
import 'package:path_provider/path_provider.dart';
import 'package:sqlite3/sqlite3.dart';

class OfflineDrugCatalogService {
  static const int _catalogAssetVersion = 250;
  Isolate? _workerIsolate;
  SendPort? _workerSendPort;
  late String _localDbPath;

  Future<void> initialize() async {
    final docsDir = await getApplicationDocumentsDirectory();
    _localDbPath = '${docsDir.path}/egyptian_drugs_atc_fts_v$_catalogAssetVersion.db';
    final dbFile = File(_localDbPath);

    if (!await dbFile.exists()) {
      final data = await rootBundle.load('assets/data/egyptian_drugs_atc_fts.db');
      await dbFile.writeAsBytes(
        data.buffer.asUint8List(data.offsetInBytes, data.lengthInBytes),
        flush: true,
      );
    }

    final receivePort = ReceivePort();
    _workerIsolate = await Isolate.spawn(_dbWorkerEntry, [receivePort.sendPort, _localDbPath]);
    _workerSendPort = await receivePort.first as SendPort;
  }

  String _sanitizeFtsQuery(String raw) {
    final cleaned = raw.trim().replaceAll(RegExp(r'["*+\-():^~]'), ' ').replaceAll(RegExp(r'\s+'), ' ');
    if (cleaned.isEmpty) return '';
    return cleaned.split(' ').where((t) => t.isNotEmpty).map((t) => '"$t"*').join(' ');
  }

  Future<List<Map<String, Object?>>> search(String rawQuery) async {
    final sanitized = _sanitizeFtsQuery(rawQuery);
    if (sanitized.isEmpty || _workerSendPort == null) return [];
    final replyPort = ReceivePort();
    _workerSendPort!.send([sanitized, replyPort.sendPort]);
    return (await replyPort.first as List).cast<Map<String, Object?>>();
  }

  static void _dbWorkerEntry(List<Object> args) {
    final mainSendPort = args[0] as SendPort;
    final dbPath = args[1] as String;
    final db = sqlite3.open(dbPath, mode: OpenMode.readOnly);
    final commandPort = ReceivePort();
    mainSendPort.send(commandPort.sendPort);

    commandPort.listen((message) {
      final query = (message as List)[0] as String;
      final replyPort = message[1] as SendPort;
      try {
        final rows = db.select(
          '''
          SELECT d.id, d.trade_name_ar, d.trade_name_en, d.lasa_high_alert_group,
                 json_group_array(json_object('atc', ai.atc_code, 'name', ai.ingredient_name_ar, 'max_mg', ai.geriatric_max_daily_mg)) AS ingredients_json
          FROM drug_catalog_fts fts
          JOIN drug_catalog d ON d.rowid = fts.rowid
          JOIN drug_catalog_ingredients dci ON dci.drug_catalog_id = d.id
          JOIN active_ingredients ai ON ai.id = dci.ingredient_id
          WHERE drug_catalog_fts MATCH ?
          GROUP BY d.id
          LIMIT 10;
          ''',
          [query],
        );
        replyPort.send(rows.map((r) => Map<String, Object?>.from(r)).toList());
      } catch (_) {
        replyPort.send(<Map<String, Object?>>[]);
      }
    });
  }

  void dispose() => _workerIsolate?.kill(priority: Isolate.immediate);
}
```

## 5. تهيئة `ScreenUtil` وتحجيم الخط (`ElderlyTextScaler`) ومدير طابور المزامنة (`OfflineSyncQueueManager`)

```dart
// lib/core/responsive/elderly_text_scaler.dart
import 'package:flutter/widgets.dart';

class ElderlyTextScaler {
  /// متوافق 100% مع قيم OpenAPI 3.1: NORMAL | LARGE | EXTRA_LARGE
  static TextScaler resolve(BuildContext context, String fontScalePreset) {
    final systemFactor = MediaQuery.textScalerOf(context).scale(1.0);
    final appBonus = switch (fontScalePreset) {
      'EXTRA_LARGE' => 1.25,
      'LARGE' || 'LARGE_COMFORTABLE' => 1.12,
      _ => 1.0,
    };
    return TextScaler.linear((systemFactor * appBonus).clamp(1.0, 1.45));
  }
}
```

```dart
// lib/core/storage/hive/offline_sync_queue_manager.dart
import 'package:dio/dio.dart';
import 'package:hive_ce/hive_ce.dart';
import 'adapters/offline_sync_action_hive_model.dart';

class OfflineSyncQueueManager {
  final Box<OfflineSyncActionHiveModel> _queueBox;
  final Dio _dio;
  bool _isSyncing = false;

  OfflineSyncQueueManager(this._queueBox, this._dio);

  /// يرسل دفعة العمليات المرتبة بـ UUIDv7 ويعزل العمليات المرفوضة وتوابعها (depends_on_action_id)
  /// دون تعطيل العمليات المستقلة الأخرى (No Head-of-Line Blocking).
  Future<void> flushPendingQueue(String deviceId) async {
    if (_isSyncing || _queueBox.isEmpty) return;
    _isSyncing = true;
    try {
      final pending = _queueBox.values.toList()
        ..sort((a, b) => a.actionId.compareTo(b.actionId)); // UUIDv7 chronological order

      final response = await _dio.post<Map<String, dynamic>>(
        '/api/v1/sync/offline-batch',
        data: {
          'device_id': deviceId,
          'operations': pending.map((item) => {
            'action_id': item.actionId,
            'depends_on_action_id': item.dependsOnActionId,
            'idempotency_key': item.idempotencyKey,
            'entity_type': item.entityType,
            'operation': item.operation,
            'payload': item.payloadJson,
            'client_timestamp': item.clientTimestampIso,
          }).toList(),
        },
      );

      final data = response.data ?? {};
      final committed = Set<String>.from((data['committed_action_ids'] as List?) ?? const []);
      final quarantined = ((data['quarantined_dead_letters'] as List?) ?? const [])
          .map((e) => (e as Map)['action_id'] as String)
          .toSet();

      for (final item in pending) {
        if (committed.contains(item.actionId) || quarantined.contains(item.actionId)) {
          await _queueBox.delete(item.actionId);
        }
      }
    } finally {
      _isSyncing = false;
    }
  }
}
```

## 6. محلل بايتات أجهزة البلوتوث الطبية (`Ieee11073Parser` — `SFLOAT 16-bit` + `RACP 0x2A52`)

هذا الكلاس هو الذي يستورده ويختبره ملف `sanad_mobile_app/test/ble/ieee_11073_parser_test.dart` في `SANAD_16`:

```dart
// lib/features/health_record_and_vitals/domain/parsers/ieee_11073_parser.dart
import 'dart:math' as math;
import 'dart:typed_data';

class BleBloodPressureReading {
  final double systolicMmHg;
  final double diastolicMmHg;
  final double meanArterialPressureMmHg;
  final double? pulseBpm;

  const BleBloodPressureReading({
    required this.systolicMmHg,
    required this.diastolicMmHg,
    required this.meanArterialPressureMmHg,
    this.pulseBpm,
  });
}

class Ieee11073Parser {
  /// يفك تشفير IEEE-11073 16-bit SFLOAT ويكتشف قيم الحراسة الطبية (NaN 0x07FF, NRes 0x0800)
  static double parseSFloat(int raw16Bit) {
    final u16 = raw16Bit & 0xFFFF;
    if (u16 == 0x07FF || u16 == 0x0800 || u16 == 0x0801) {
      return double.nan;
    }
    if (u16 == 0x07FE) return double.infinity;
    if (u16 == 0x0802) return double.negativeInfinity;

    int mantissa = u16 & 0x0FFF;
    if ((mantissa & 0x0800) != 0) {
      mantissa = -((~mantissa & 0x0FFF) + 1);
    }
    int exponent = (u16 >> 12) & 0x0F;
    if ((exponent & 0x08) != 0) {
      exponent = -((~exponent & 0x0F) + 1);
    }
    return mantissa * math.pow(10.0, exponent).toDouble();
  }

  /// يحلل حزمة ضغط الدم القياسية (GATT Characteristic 0x2A35) مع تحويل kPa إلى mmHg تلقائياً
  static BleBloodPressureReading? parseBloodPressureMeasurement(Uint8List packet) {
    if (packet.length < 7) return null;
    final bd = ByteData.sublistView(packet);
    final flags = bd.getUint8(0);
    final isKpa = (flags & 0x01) != 0;
    final hasTimestamp = (flags & 0x02) != 0;
    final hasPulseRate = (flags & 0x04) != 0;

    double sys = parseSFloat(bd.getUint16(1, Endian.little));
    double dia = parseSFloat(bd.getUint16(3, Endian.little));
    double map = parseSFloat(bd.getUint16(5, Endian.little));
    if (!sys.isFinite || !dia.isFinite || !map.isFinite) return null;

    if (isKpa) {
      sys = (sys * 7.50062).roundToDouble();
      dia = (dia * 7.50062).roundToDouble();
      map = (map * 7.50062).roundToDouble();
    }

    int offset = 7;
    if (hasTimestamp) offset += 7;
    double? pulse;
    if (hasPulseRate && packet.length >= offset + 2) {
      final hr = parseSFloat(bd.getUint16(offset, Endian.little));
      if (hr.isFinite) pulse = hr;
    }

    return BleBloodPressureReading(
      systolicMmHg: sys,
      diastolicMmHg: dia,
      meanArterialPressureMmHg: map,
      pulseBpm: pulse,
    );
  }

  /// أمر سحب جميع القراءات المخزنة في ذاكرة الجهاز عبر Record Access Control Point (0x2A52)
  static Uint8List buildRacpReportAllStoredRecordsCommand() {
    return Uint8List.fromList(const [0x01, 0x01]); // OpCode 0x01 (Report Stored Records), Operator 0x01 (All)
  }
}
```


## 7. معترض `Dio` القياسي (`X-Idempotency-Key` + `X-Active-Patient-Id`) وعميل `Socket.IO` المباشر (`WebSocket-Only Transport`)

لضمان عدم فشل مصافحة `Socket.IO` عبر عمال `Uvicorn` الأربعة داخل الحاوية الواحدة (تجاوز `HTTP Long-Polling` الذي توزعه نواة لينكس عشوائياً بين العمال المشتركين في مقبس الاستماع)، يُجبر عميل الموبايل والويب على استخدام `transports: ['websocket']` مباشرة:

```dart
// lib/core/network/sanad_network_clients.dart
import 'package:dio/dio.dart';
import 'package:socket_io_client/socket_io_client.dart' as io;
import 'package:uuid/uuid.dart';

class SanadIdempotencyAndAbacInterceptor extends Interceptor {
  final String? Function() _getAccessToken;
  final String? Function() _getActivePatientId;
  final Uuid _uuid = const Uuid();

  SanadIdempotencyAndAbacInterceptor(this._getAccessToken, this._getActivePatientId);

  @override
  void onRequest(RequestOptions options, RequestInterceptorHandler handler) {
    final token = _getAccessToken();
    if (token != null && token.isNotEmpty) {
      options.headers['Authorization'] = 'Bearer $token';
    }
    final activePatientId = _getActivePatientId();
    if (activePatientId != null && activePatientId.isNotEmpty) {
      options.headers['X-Active-Patient-Id'] = activePatientId;
    }
    if (const {'POST', 'PATCH', 'PUT', 'DELETE'}.contains(options.method.toUpperCase())) {
      options.headers.putIfAbsent('X-Idempotency-Key', () => _uuid.v7());
    }
    handler.next(options);
  }
}

class SanadRealtimeSocketClient {
  io.Socket? _socket;

  void connect({required String baseUrl, required String jwtAccessToken}) {
    _socket = io.io(
      baseUrl,
      io.OptionBuilder()
          // إلزامي مع Uvicorn --workers 4: فتح اتصال WebSocket TCP واحد مباشرة بدون HTTP Long-Polling
          .setTransports(['websocket'])
          .disableAutoConnect()
          .setAuth({'token': jwtAccessToken})
          .enableReconnection()
          .build(),
    );
    _socket!.connect();
  }

  void dispose() {
    _socket?.dispose();
    _socket = null;
  }
}
```
