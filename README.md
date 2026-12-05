# منظومة سَنَد الذكية للرعاية الصحية والاستجابة للطوارئ لكبار السن (`SANAD v2.5.0-Audited`)

**الشعار الرسمي:** `سَنَد — معك في كل خطوة`

## هيكل المستودع الموحد (`Monorepo Architecture`)

1. **`sanad_mobile_app/`** — تطبيق Flutter للموبايل (**45 شاشة كاملة** مطابقة لـ Figma + **17 Bloc/Cubit** + **11 صندوق Hive CE مشفر** + **فهرس الأدوية المصرية SQLite FTS5 داخل Persistent Isolate** + **محلل البلوتوث الطبي IEEE-11073 SFLOAT & RACP 0x2A52** + **توافق تكبير الخط `1.45x` بصفر تجاوز بصري**).
2. **`sanad_web_portals/`** — بوابات الويب التفاعلية (**شاشة 41:** لوحة الإدارة الطبية المحمية بـ `TOTP 2FA` + **شاشة 47:** بوابة صيدلية الشفاء الحديثة `PH-30120` لإعادة صرف الأدوية).
3. **`sanad_backend_api/`** — خادم `FastAPI` الخلفي (**70 عملية OpenAPI 3.1 ذرية** + **35 جدول PostgreSQL 16** + **البوابات الدوائية الثلاث ATC/Geriatric/DDInter 2.0** + **معادلة الاستقرار السريري CSS v2.5** + **سلسلة التدقيق الجنائي SHA-256** + **Socket.IO & Celery**).
4. **`sanad_ai_engine/`** — محرك الذكاء الاصطناعي المعزول (**منظف النصوص الطبية العربية ذو الـ 10 مراحل** + **JointMARBERTv2 ببوابة الثقة 0.75** + **Qwen2-VL OCR مع حارس LASA** + **Faster-Whisper & Piper TTS**).
5. **`infra/` & `docker-compose.yml`** — بنية التشغيل المعزولة إلى 3 شبكات (`edge_net`, `app_net`, `data_net` المعزولة داخلياً).

## أوامر الفحص والتشغيل السريع

```powershell
# 1. فحص واختبار تطبيق الموبايل (45 شاشة عند تكبير 1.45x)
flutter analyze sanad_mobile_app
cd sanad_mobile_app ; flutter test

# 2. فحص واختبار بوابات الويب (الشاشتان 41 و47)
flutter analyze sanad_web_portals
cd sanad_web_portals ; flutter test

# 3. التحقق من عقود الـ 70 عملية والـ 35 جدولاً وثوابت السلامة السريرية والأمنية
python sanad_backend_api/scripts/verify_openapi_70_ops.py
python sanad_backend_api/tests/test_v25_critical_invariants.py
```
