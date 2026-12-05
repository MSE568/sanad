# الدليل الشامل لتفاصيل تطبيق سَنَد والمكتبات وملفات الأذونات (`pubspec.yaml`, `requirements`, `AndroidManifest.xml`, `data_extraction_rules.xml`, `Info.plist` — `v2.5.0-Audited`)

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
