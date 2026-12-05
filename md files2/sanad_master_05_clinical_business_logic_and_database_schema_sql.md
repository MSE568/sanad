# الدليل الموحد للمنطق الطبي (`CSS v2.5` & `DDInter 2.0`) والمخطط الكامل لقاعدة البيانات (`PostgreSQL 16 — 35 Tables DDL`) (`SANAD Master 05: Clinical Business Logic, Stability Calculator & Complete 35-Table PostgreSQL Schema v2.5.0-Audited`)

**نطاق الملف المدمج (100% بدون أي اختصار):** يجمع هذا الملف المرجعي الواحد كلاً من: **(1) المنطق الطبي، بوابات فحص التداخل الدوائي الثلاث (`ATC Overlap + Geriatric Cap + DDInter 2.0`)، والكود الكامل لمعادلة الاستقرار `clinical_stability_calculator.py (CSS v2.5)`** + **(2) مخطط علاقات الكيانات `Mermaid ERD` وكود `schema.sql` الكامل للـ 35 جدولاً مرقماً فردياً (`[TABLE 01]`..`[TABLE 35]`) مع التريجرز وسلسلة التدقيق**.

# الجزء 1 (المنطق البرمجي والقواعد السريرية وفحص التداخل الدوائي ومعادلة CSS v2.5): دليل المنطق البرمجي والقواعد السريرية وفحص التداخل الدوائي لتطبيق سَنَد (`SANAD Business Logic, Multi-Vital Stability Index v2.5 & DDI Manual`)

**اسم النظام:** سَنَد — معك في كل خطوة (`SANAD Smart Healthcare & Emergency Response System v2.5.0-Audited`)  
**الأرقام المعمارية الموحدة (`SSOT`):** **18 ملفاً هندسياً** | **47 شاشة** | **35 جدولاً في PostgreSQL 16** | **70 عملية OpenAPI 3.1** | **17 Bloc/Cubit** | **11 صندوق Hive CE + قاعدة بيانات `SQLite FTS5` للأدوية المصرية (`25,000` دواء)**.  
**الغرض من الدليل:** التوصيف الرياضي والسريري والأمني والتنظيمي الدقيق لجميع القواعد البرمجية في طبقة المنطق الخلفية (`FastAPI Services`) وتطبيق الموبايل.

## 1. الإطار التنظيمي وحدود المسؤولية السريرية (`Non-Diagnostic CDS / SaMD Boundary`)

* يُصنَّف تطبيق **سَنَد** كمنصة مساندة لإدارة الالتزام الدوائي والمتابعة المنزلية والتواصل الطارئ (`Medication Adherence, Care Coordination & Clinical Decision Support Aid`)، وليس جهازاً طبياً تشخيصياً مستقلاً (`Non-Diagnostic SaMD`).
* لا يقوم النظام بتعديل أي جرعة دوائية تلقائياً ولا يصدر تشخيصاً مرضياً؛ بل يكتفي بإظهار تنبيهات سلامة موثقة (تكرار مادة فعالة، تداخل دوائي، قراءة حيوية خارج النطاق الآمن) مع توجيه صريح لمراجعة الطبيب المعالج أو الاتصال بالإسعاف (`123`).

## 2. محرك فحص التفاعلات الدوائية وتكرار المواد الفعالة المركبة (`Multi-Ingredient ATC + DDInter 2.0 Engine`)

تحتوي معظم الأدوية المتداولة في السوق المصري على أكثر من مادة فعالة (مثل **`بنادول إكسترا`** = `Paracetamol 500mg [N02BE01]` + `Caffeine 65mg [N06BC01]`؛ أو **`كونكور بلس`** = `Bisoprolol 5mg [C07AB07]` + `Hydrochlorothiazide 12.5mg [C03AA03]`). عند محاولة إضافة دواء جديد $M_{\text{new}}$ عبر `POST /api/v1/medications` أو `POST /api/v1/ocr/prescriptions/{job_id}/confirm`، ينفذ المحرك ثلاث بوابات فحص إلزامية بالترتيب:

1. **البوابة (1) — كشف تكرار أي مادة فعالة مشتركة (`Any-Ingredient Overlap Detection`):**
   * يستخرج مجموعة أكواد `ATC` لجميع المواد الفعالة للدواء الجديد $\mathcal{A}(M_{\text{new}})$ ويقاطعها مع أدوية المريض النشطة:
     $$\mathcal{A}_{\text{overlap}} = \mathcal{A}(M_{\text{new}}) \cap \left(\bigcup_{m \in \text{ActiveMeds}} \mathcal{A}(m)\right)$$
   * إذا كانت $\mathcal{A}_{\text{overlap}} \neq \emptyset$ (مثل `بنادول إكسترا` مع `باراسيتامول 500 مجم` في `N02BE01`) $\implies$ يرجع **`409 DUPLICATE_ACTIVE_INGREDIENT_DETECTED`**.
2. **البوابة (2) — السقف اليومي التراكمي لكبار السن (`Geriatric Cumulative Daily Cap`):**
   * يحسب إجمالي الجرعة اليومية بالمليجرام لكل مادة فعالة $a$:
     $$\text{Daily\_mg}(a) = \sum_{m \in \text{ActiveMeds} \cup \{M_{\text{new}}\}} \text{strength\_mg}(m, a) \times \text{qty\_per\_intake}(m) \times \text{daily\_freq}(m)$$
   * يقارن الناتج بـ `geriatric_max_daily_mg` (أو `hepatic_impairment_max_mg` إذا كان `patient_profiles.has_hepatic_impairment = TRUE`). عند التجاوز $\implies$ **`409 GERIATRIC_DAILY_CAP_EXCEEDED`**.
3. **البوابة (3) — فحص التفاعلات الزوجية (`Pairwise DDI Check` عبر `TABLE 10` المبذور من `DDInter 2.0`):**
   * يفحص أخطر **500 تفاعل دوائي لكبار السن** (`Bisoprolol + Verapamil`, `Warfarin + NSAIDs`, `ACEi + Spironolactone`...).
   * عند خطورة `CONTRAINDICATED` أو `MAJOR` $\implies$ يمنع الحفظ (`409 DRUG_INTERACTION_DETECTED`) ولا يُسمح بالتجاوز إلا بتوقيع طبيب معتمد حاصل على `TOTP 2FA` (`override_ddi_warning = true`).
4. **توحيد الجرعة المرجعية لدواء `كونكور 5 ملجم`:** قرص واحد يومياً (`08:00 صباحاً بعد الإفطار`)، بينما جرعة المساء (`08:00 مساءً`) في شاشة 16 هي لدواء **`أملوديبين 5 ملجم (Amlodipine 5mg)`** الظاهر بشاشة 34.

## 3. المعادلة السريرية متعددة المؤشرات (`Multi-Vital CSS v2.5` — شاشة 15 و34 و37)

### 3.1 الكود المرجعي الإنتاجي للمعادلة (`clinical_stability_calculator.py` — متطابق 100% مع اختبارات `SANAD_16` وعقد `SANAD_11`)

```python
# sanad_backend_api/app/services/clinical_stability_calculator.py
from dataclasses import dataclass
from statistics import mean, stdev
from typing import Optional

SYS_BP_KNOTS: list[tuple[float, float]] = [
    (70.0, 86.0),
    (90.0, 42.0),
    (100.0, 0.0),
    (135.0, 0.0),
    (140.0, 12.0),
    (160.0, 68.0),
    (180.0, 100.0),
]

@dataclass
class VitalPoint:
    recorded_date_local: str
    systolic_bp: Optional[int] = None
    diastolic_bp: Optional[int] = None
    heart_rate_bpm: Optional[int] = None
    spo2_percent: Optional[int] = None
    temperature_celsius: Optional[float] = None
    glucose_mg_dl: Optional[int] = None
    glucose_context: Optional[str] = None  # FASTING | POST_PRANDIAL_2H | RANDOM | BEDTIME

def piecewise_linear_risk(val: float, knots: list[tuple[float, float]]) -> float:
    """دالة استيفاء خطي متصلة رياضياً تمنع القفزات الحادة (Cliff Effect) بين 139 و 140 mmHg."""
    if val <= knots[0][0]:
        return knots[0][1]
    for i in range(len(knots) - 1):
        x0, y0 = knots[i]
        x1, y1 = knots[i + 1]
        if x0 <= val <= x1:
            if x1 == x0:
                return y1
            return y0 + (y1 - y0) * ((val - x0) / (x1 - x0))
    return knots[-1][1]

def _bp_penalty_smooth(s: Optional[int], d: Optional[int]) -> float:
    if s is None or d is None:
        return 0.0
    p = 0.0
    if s > 135:
        ds = s - 135
        p += (2.4 * ds) if ds <= 5 else (12.0 + 2.8 * (ds - 5))
    elif s < 100:
        p += 20.0 + 2.2 * (100 - s)
    if d > 85:
        dd = d - 85
        p += (2.4 * dd) if dd <= 5 else (12.0 + 3.0 * (dd - 5))
    elif d < 60:
        p += 20.0 + 2.5 * (60 - d)
    return p

def _glucose_penalty(g: Optional[int], ctx: Optional[str]) -> float:
    if g is None:
        return 0.0
    if g < 70:
        return 25.0 + 1.8 * (70 - g)
    upper = 130 if ctx == "FASTING" else (180 if ctx == "POST_PRANDIAL_2H" else 200)
    if g > upper:
        return 0.35 * (g - upper)
    return 0.0

def calculate_clinical_stability_7d(
    points: list[VitalPoint],
    adherence_ratio: float = 1.0,
    routine_ratio: float = 1.0,
    active_atc_codes: Optional[list[str]] = None,
) -> dict:
    """
    تحسب مؤشر الاستقرار السريري (CSS v2.5) وتعيد كلاً من الحقول المختصرة وحقول OpenAPI 3.1
    (css_score, classification, hard_override_applied, components, flags).
    """
    unique_days = {p.recorded_date_local for p in points}
    if len(points) < 1:
        return {
            "status": "INSUFFICIENT_DATA",
            "classification": "MODERATE_RISK",
            "score": None,
            "css_score": 0.0,
            "hard_override_applied": False,
            "override_reason_ar": None,
            "components": {
                "medication_adherence_score": round(adherence_ratio * 100.0, 1),
                "vital_stability_score": 0.0,
                "spo2_score": 100.0,
                "routine_engagement_score": round(routine_ratio * 100.0, 1),
            },
            "flags": [],
            "clinical_recommendations_ar": ["يرجى تسجيل قراءاتك الحيوية لحساب مؤشر الاستقرار."],
        }

    penalties: list[float] = []
    bp_sys, bp_dia, spo2_vals = [], [], []
    high_bp_days: set[str] = set()
    hard_cap = 100
    flags: list[str] = []
    override_reason_ar: Optional[str] = None
    atc_list = active_atc_codes or []
    on_beta_blocker = any(code.startswith("C07") for code in atc_list)

    for pt in points:
        r = _bp_penalty_smooth(pt.systolic_bp, pt.diastolic_bp)
        r += _glucose_penalty(pt.glucose_mg_dl, pt.glucose_context)

        if pt.systolic_bp is not None and pt.diastolic_bp is not None:
            bp_sys.append(pt.systolic_bp)
            bp_dia.append(pt.diastolic_bp)
            if pt.systolic_bp >= 140 or pt.diastolic_bp >= 90:
                high_bp_days.add(pt.recorded_date_local)
            if pt.systolic_bp >= 180 or pt.diastolic_bp >= 120:
                hard_cap = min(hard_cap, 20)
                flags.append("HYPERTENSIVE_CRISIS")
                override_reason_ar = "أزمة ارتفاع ضغط دم حادة (>= 180/120 mmHg)"
            elif pt.systolic_bp < 90 or pt.diastolic_bp < 60:
                hard_cap = min(hard_cap, 30)
                flags.append("SEVERE_HYPOTENSION")

        if pt.spo2_percent is not None:
            spo2_vals.append(pt.spo2_percent)
            if pt.spo2_percent < 95:
                r += 15.0 + 8.0 * (95 - pt.spo2_percent)
            if pt.spo2_percent < 90:
                hard_cap = min(hard_cap, 20)
                flags.append("CRITICAL_HYPOXIA")
                override_reason_ar = "نقص أكسجين حاد بالدم (< 90%)"
            elif pt.spo2_percent < 92:
                hard_cap = min(hard_cap, 30)
                flags.append("LOW_OXYGEN")

        if pt.heart_rate_bpm is not None:
            if pt.heart_rate_bpm < 60:
                r += 1.5 * (60 - pt.heart_rate_bpm)
            elif pt.heart_rate_bpm > 100:
                r += 1.2 * (pt.heart_rate_bpm - 100)
            if pt.heart_rate_bpm < 45 or pt.heart_rate_bpm > 130:
                hard_cap = min(hard_cap, 25)
                flags.append("CRITICAL_ARRHYTHMIA_OR_BRADYCARDIA")
                if on_beta_blocker and pt.heart_rate_bpm < 45:
                    flags.append("BETA_BLOCKER_SEVERE_BRADYCARDIA")
                    override_reason_ar = "بطء قلب حاد (< 45 نبضة/د) متزامن مع تناول حاصرات بيتا (Concor)"
                else:
                    override_reason_ar = "اضطراب حاد في معدل نبضات القلب"
            elif pt.heart_rate_bpm < 50 or pt.heart_rate_bpm > 115:
                hard_cap = min(hard_cap, 45)
                flags.append("ABNORMAL_HEART_RATE")

        if pt.temperature_celsius is not None:
            if pt.temperature_celsius > 37.4:
                r += 15.0 * (pt.temperature_celsius - 37.4)
            elif pt.temperature_celsius < 36.1:
                r += 15.0 * (36.1 - pt.temperature_celsius)
            if pt.temperature_celsius >= 39.0 or pt.temperature_celsius <= 35.0:
                hard_cap = min(hard_cap, 25)
                flags.append("CRITICAL_TEMPERATURE")

        if pt.glucose_mg_dl is not None:
            if pt.glucose_mg_dl < 54 or pt.glucose_mg_dl >= 300:
                hard_cap = min(hard_cap, 20)
                flags.append("CRITICAL_GLYCEMIC_EMERGENCY")
                override_reason_ar = "اضطراب طارئ في مستوى سكر الدم"
            elif pt.glucose_mg_dl < 70 or pt.glucose_mg_dl >= 250:
                hard_cap = min(hard_cap, 30)
                flags.append("UNSAFE_GLUCOSE_LEVEL")

        penalties.append(r)

    if len(high_bp_days) >= 3:
        hard_cap = min(hard_cap, 65)
        flags.append("SUSTAINED_HYPERTENSION_3PLUS_DAYS")

    r_agg = 0.60 * mean(penalties) + 0.40 * max(penalties)

    cv_penalty = 0.0
    if len(bp_sys) >= 2 and mean(bp_sys) > 0 and mean(bp_dia) > 0:
        cv_penalty = 0.5 * ((stdev(bp_sys) / mean(bp_sys)) + (stdev(bp_dia) / mean(bp_dia))) * 100.0

    vital_raw = max(0.0, min(100.0, 100.0 - cv_penalty - r_agg))
    adherence_penalty = (1.0 - max(0.0, min(1.0, adherence_ratio))) * 15.0
    routine_penalty = (1.0 - max(0.0, min(1.0, routine_ratio))) * 5.0

    raw_score = round(vital_raw - adherence_penalty - routine_penalty)
    final_score = max(0, min(hard_cap, raw_score))
    hard_override_applied = hard_cap < 100 and final_score == hard_cap
    tier = "STABLE" if final_score >= 80 else ("NEEDS_FOLLOWUP" if final_score >= 50 else "CRITICAL")
    openapi_class = "STABLE" if final_score >= 80 else ("MODERATE_RISK" if final_score >= 50 else "CRITICAL")

    spo2_score = 100.0 if not spo2_vals else max(0.0, min(100.0, 100.0 - max(0.0, (96.0 - min(spo2_vals)) * 12.0)))

    return {
        "status": tier,
        "classification": openapi_class,
        "score": final_score,
        "css_score": float(final_score),
        "hard_override_applied": hard_override_applied,
        "override_reason_ar": override_reason_ar,
        "components": {
            "medication_adherence_score": round(adherence_ratio * 100.0, 1),
            "vital_stability_score": round(vital_raw, 1),
            "spo2_score": round(spo2_score, 1),
            "routine_engagement_score": round(routine_ratio * 100.0, 1),
        },
        "flags": sorted(set(flags)),
        "clinical_recommendations_ar": (
            [override_reason_ar] if override_reason_ar else ["المؤشرات الحيوية ضمن النطاق المتوقع."]
        ),
    }
```

### 3.2 جدول التحقق الرياضي الموحد من `CSS v2.5` على السيناريوهات السريرية الستة

| السيناريو السريري خلال 7 أيام | القيم المسجلة | نتيجة `CSS v2.5` الموحدة | التصنيف الظاهر في شاشة 15 و34 و37 |
| :--- | :--- | :--- | :--- |
| **1. مريض منضبط تماماً (شاشة 15)** | ضغط `118/78–124/82`، نبض `72`، أكسجين `98%`، حرارة `36.6°` | **`98%`** | **`مستقرة ومطمئنة` (`STABLE`)** |
| **2. ضغط مرتفع ثابت `140/88` طوال الأسبوع** | `140/88 mmHg` يومياً ($\sigma = 0$) | **`65%`** | **`يحتاج متابعة دورية — أعلى من المستهدف` (`NEEDS_FOLLOWUP`)** |
| **3. ضغط مرتفع `150/95` (شاشة 34 و37)** | `150/95 mmHg`، نبض `82` | **`33%`** | **`غير مستقر — تنبيه سريري للطبيب` (`CRITICAL`)** |
| **4. أزمة ضغط منفردة `180/110` وسط 6 قراءات طبيعية** | 6 أيام `120/80` + يوم `180/110` | **`0%` (`Cap <= 20%`)** | **`⚠️ أزمة ارتفاع ضغط حادة — استشارة عاجلة`** |
| **5. بطء قلب حاد `HR = 38..42 bpm` (تأثير `Concor 5mg`)** | 6 أيام طبيعية + قراءة نبض `42 bpm` | **`25%` (`Cap = 25%`)** | **`⚠️ بطء قلب حاد — مراجعة جرعة حاصر بيتا فوراً`** |
| **6. ارتفاع سكر عشوائي `450 mg/dL` بدون قياس ضغط** | قراءات سكر فقط بينها `450 mg/dL` | **`20%` (بدون `Div/0`)** | **`⚠️ ارتفاع حاد في سكر الدم — طوارئ`** |

## 4. البصمة العتادية، رمز الـ `QR` الموقّع، وإذن تسجيل مكالمات المستوى الثاني

1. **البصمة العتادية ومقاومة الإعادة (`MethodChannel + Redis GETDEL`):** مفتاح `ECDSA P-256` داخل `AndroidKeyStore / Secure Enclave`، طلب `nonce` عبر `POST /api/v1/auth/biometric/challenge` بـ `(user_id, device_id, biometric_key_id)` لدعم الأجهزة العائلية المشتركة، واستهلاكه ذرياً بأمر `GETDEL` خلال 60 ثانية.
2. **الفصل بين `QR` اللحظي ورابط المشاركة الثابت:** مسح الكاميرا يستخدم توكن `RS256` (`صلاحية 5 دقائق`) للربط الفوري عبر `POST /api/v1/care-circle/join`؛ وتعديل أو قبول/إلغاء الصلاحيات يتم عبر `PATCH /api/v1/care-circle/links/{link_id}` و`DELETE /api/v1/care-circle/links/{link_id}`.
3. **إذن تسجيل مكالمات المستوى الثاني (`Level 2`):** بث إشعار صوتي تلقائي للطرفين عند الاتصال وحفظ `recording_consent_acknowledged = TRUE` في `sos_incidents` قبل بدء `LiveKit Egress`، مع مشغل صوتي مؤمّن بـ `Presigned URL` (`5 دقائق`) في شاشتي 15 و34.

# الجزء 2 (مخطط ERD وكود schema.sql الكامل للـ 35 جدولاً في PostgreSQL 16): المخطط الكامل لقاعدة البيانات وسياسة الترحيل (`PostgreSQL 16 Complete DDL Schema v2.5.0-Audited — All 35 Numbered Tables`)

**اسم النظام:** سَنَد — معك في كل خطوة (`SANAD Smart Healthcare & Emergency Response System v2.5.0-Audited`)  
**محرك قاعدة البيانات:** `PostgreSQL 16` + `Alembic Migrations`  
**العدد الفعلي الموحد للجداول:** **35 جدولاً علائقياً مرقماً فردياً (`[TABLE 01]` إلى `[TABLE 35]`)** + `v_users_with_age` + مشغلات `updated_at` + حارس انتقال حالات `dose_logs` + تحصين `audit_logs` بسلسلة هاش معزولة لكل مسار (`Per-Stream Hash Chaining`).

## 1. الإصلاحات الهندسية الحاسمة المدمجة في `v2.5.0-Audited`

1. **سلامة `pg_restore` في `[TABLE 01] users`:** استبدال قيد `CURRENT_DATE` غير الحتمي بقيد ثابت `CHECK (birth_year BETWEEN 1900 AND 2100)`.
2. **حارس انتقال الحالات في `[TABLE 14] dose_logs`:** مشغل `trg_dose_logs_state_machine` يمنع التراجع عن حالة `TAKEN` إلى `PENDING_CONFIRMATION` أو `SNOOZED_15M` أو `MISSED_ESCALATED`.
3. **دعم سياق قياس السكر في `[TABLE 18] vital_readings`:** استبدال `fasting_glucose_mg_dl` بالعمودين `glucose_mg_dl` و`glucose_context` (`FASTING`, `POST_PRANDIAL_2H`, `RANDOM`, `BEDTIME`) لتتطابق مع القراءات الصوتية والعشوائية في شاشة 17.
4. **نقل نافذة تحديد `OTP` إلى Redis:** حذف `resend_count_last_hour` الثابت من `[TABLE 21] otp_verifications` والاعتماد على `Redis Sliding Window ZSET` (بحد أقصى 3 رسائل/ساعة).
5. **إذن تسجيل الطوارئ وفهرسة مسار الموقع:** إضافة `recording_consent_acknowledged` في `[TABLE 25] sos_incidents` وفهرس `idx_sos_breadcrumbs_incident_time` في `[TABLE 26] sos_location_breadcrumbs`.
6. **منع اختناق وتفرع `audit_logs` (`[TABLE 35]`):** إضافة `stream_key` مع فهرس فريد `uq_audit_logs_stream_prev_hash` واستخدام `pg_advisory_xact_lock(hashtext(stream_key))` أثناء الإدراج؛ مما يمنع تفرع السلسلة (`Forked Chain`) دون حظر التوازي بين المرضى المختلفين.

## 2. مخطط علاقات الكيانات البصري (`Mermaid ERD`)

```mermaid
erDiagram
    USERS ||--o| PATIENT_PROFILES : "01->02"
    USERS ||--o| CAREGIVER_PROFILES : "01->03"
    USERS ||--o| DOCTOR_PROFILES : "01->04"
    USERS ||--o| PHARMACY_PROFILES : "01->05"
    USERS ||--o{ CARE_CIRCLE_LINKS : "01->06"
    DRUG_CATALOG ||--o{ DRUG_CATALOG_INGREDIENTS : "08->09"
    ACTIVE_INGREDIENTS ||--o{ DRUG_CATALOG_INGREDIENTS : "07->09"
    ACTIVE_INGREDIENTS ||--o{ DRUG_INTERACTIONS : "07->10"
    USERS ||--o{ MEDICATIONS : "01->11"
    MEDICATIONS ||--o{ MEDICATION_INGREDIENTS : "11->12"
    MEDICATIONS ||--o{ MEDICATION_SCHEDULES : "11->13"
    MEDICATION_SCHEDULES ||--o{ DOSE_LOGS : "13->14"
    MEDICATIONS ||--o{ REFILL_REQUESTS : "11->15"
    USERS ||--o{ PRESCRIPTION_OCR_SCANS : "01->16"
    PRESCRIPTION_OCR_SCANS ||--o{ PRESCRIPTION_OCR_ITEMS : "16->17"
    USERS ||--o{ VITAL_READINGS : "01->18"
    USERS ||--o{ DOCTOR_NOTES : "01->19"
    USERS ||--o{ MEDICAL_ATTACHMENTS : "01->20"
    USERS ||--o{ OTP_VERIFICATIONS : "01->21"
    USERS ||--o{ REFRESH_TOKENS : "01->22"
    USERS ||--o{ BIOMETRIC_KEYS : "01->23"
    USERS ||--o{ FCM_DEVICE_TOKENS : "01->24"
    USERS ||--o{ SOS_INCIDENTS : "01->25"
    SOS_INCIDENTS ||--o{ SOS_LOCATION_BREADCRUMBS : "25->26"
    USERS ||--o{ NOTIFICATIONS : "01->27"
    USERS ||--o{ ADMIN_VERIFICATIONS : "01->28"
    USERS ||--o{ CHAT_ROOMS : "01->29"
    CHAT_ROOMS ||--o{ CHAT_MESSAGES : "29->30"
    USERS ||--o{ APPOINTMENTS : "01->31"
    USERS ||--o{ DAILY_ROUTINE_LOGS : "01->32"
    USERS ||--o{ SUPPORT_TICKETS : "01->33"
    USERS ||--o{ DEAD_LETTER_SYNC_LOGS : "01->34"
    USERS ||--o{ AUDIT_LOGS : "01->35"
```

## 3. كود `schema.sql` الإنتاجي الكامل للـ 35 جدولاً (`PostgreSQL 16`)

```sql
-- ============================================================================
-- SANAD HEALTHCARE PLATFORM v2.5.0-Audited — COMPLETE 35-TABLE POSTGRESQL 16 DDL
-- ============================================================================
CREATE EXTENSION IF NOT EXISTS "uuid-ossp";
CREATE EXTENSION IF NOT EXISTS "pgcrypto";
CREATE EXTENSION IF NOT EXISTS "pg_trgm";

-- 1. دالة تحديث updated_at تلقائياً
CREATE OR REPLACE FUNCTION set_updated_at_timestamp()
RETURNS TRIGGER AS $$
BEGIN
    NEW.updated_at = NOW();
    RETURN NEW;
END;
$$ LANGUAGE plpgsql;

-- 2. دالة منع التعديل أو الحذف على سجل التدقيق
CREATE OR REPLACE FUNCTION prevent_audit_log_mutation()
RETURNS TRIGGER AS $$
BEGIN
    RAISE EXCEPTION 'AUDIT_LOG_IMMUTABLE: Updates and deletes are strictly prohibited on audit_logs (Table 35).';
END;
$$ LANGUAGE plpgsql;

-- 3. دالة حارس انتقال الحالات لـ dose_logs
CREATE OR REPLACE FUNCTION enforce_dose_log_state_machine()
RETURNS TRIGGER AS $$
BEGIN
    IF OLD.status = 'TAKEN' AND NEW.status IN ('PENDING_CONFIRMATION', 'SNOOZED_15M', 'MISSED_ESCALATED') THEN
        RAISE EXCEPTION 'INVALID_DOSE_TRANSITION: Cannot revert TAKEN dose % to %', OLD.id, NEW.status;
    END IF;
    RETURN NEW;
END;
$$ LANGUAGE plpgsql;

-- الأنواع المخصصة (ENUMS)
CREATE TYPE user_role_enum AS ENUM ('PATIENT', 'CAREGIVER', 'DOCTOR', 'PHARMACY', 'ADMIN');
CREATE TYPE gender_enum AS ENUM ('MALE', 'FEMALE');
CREATE TYPE caregiver_type_enum AS ENUM ('FAMILY_MEMBER', 'NURSE_PROFESSIONAL');
CREATE TYPE kinship_enum AS ENUM ('SON_DAUGHTER', 'SPOUSE', 'SIBLING', 'OTHER_RELATIVE', 'PROFESSIONAL_NURSE');
CREATE TYPE verification_status_enum AS ENUM ('PENDING_AUDIT', 'APPROVED', 'REJECTED');
CREATE TYPE connection_status_enum AS ENUM ('PENDING', 'ACTIVE', 'REVOKED');
CREATE TYPE dosage_form_enum AS ENUM ('TABLETS', 'CAPSULES', 'SYRUP', 'INJECTIONS', 'DROPS', 'OTHER');
CREATE TYPE recurrence_type_enum AS ENUM ('DAILY', 'WEEKLY_DAYS', 'INTERVAL_DAYS', 'PRN_AS_NEEDED');
CREATE TYPE meal_timing_enum AS ENUM ('BEFORE_MEAL', 'AFTER_MEAL', 'WITH_MEAL', 'AS_DIRECTED');
CREATE TYPE dose_status_enum AS ENUM ('PENDING_CONFIRMATION', 'TAKEN', 'SNOOZED_15M', 'MISSED_ESCALATED');
CREATE TYPE sos_level_enum AS ENUM ('LEVEL_1_AMBULANCE', 'LEVEL_2_DOCTOR', 'LEVEL_3_CAREGIVER');
CREATE TYPE appointment_status_enum AS ENUM ('UPCOMING', 'COMPLETED', 'CANCELLED');

-- [TABLE 01] users
CREATE TABLE users (
    id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    public_sanad_code VARCHAR(24) NOT NULL,
    role user_role_enum NOT NULL,
    full_name VARCHAR(150) NOT NULL,
    phone_country_code VARCHAR(6) NOT NULL DEFAULT '+20',
    phone_number VARCHAR(20) NOT NULL,
    email VARCHAR(150),
    password_hash TEXT NOT NULL,
    gender gender_enum NOT NULL,
    birth_year INT NOT NULL CONSTRAINT chk_users_birth_year_static CHECK (birth_year BETWEEN 1900 AND 2100),
    date_of_birth DATE,
    avatar_url TEXT,
    preferred_locale VARCHAR(10) NOT NULL DEFAULT 'ar_EG',
    admin_totp_secret_enc TEXT,
    is_phone_verified BOOLEAN NOT NULL DEFAULT FALSE,
    is_active BOOLEAN NOT NULL DEFAULT TRUE,
    created_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    updated_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    deleted_at TIMESTAMPTZ
);
CREATE UNIQUE INDEX uq_users_sanad_code_active ON users(public_sanad_code) WHERE deleted_at IS NULL;
CREATE UNIQUE INDEX uq_users_phone_active ON users(phone_number) WHERE deleted_at IS NULL;
CREATE UNIQUE INDEX uq_users_email_active ON users(email) WHERE email IS NOT NULL AND deleted_at IS NULL;
CREATE INDEX idx_users_role_active ON users(role, is_active) WHERE deleted_at IS NULL;
CREATE INDEX idx_users_full_name_trgm ON users USING gin (full_name gin_trgm_ops);
CREATE TRIGGER trg_users_updated_at BEFORE UPDATE ON users FOR EACH ROW EXECUTE FUNCTION set_updated_at_timestamp();

CREATE OR REPLACE VIEW v_users_with_age AS
SELECT u.*,
       COALESCE(
           EXTRACT(YEAR FROM AGE(CURRENT_DATE, u.date_of_birth))::INT,
           EXTRACT(YEAR FROM CURRENT_DATE)::INT - u.birth_year
       ) AS computed_age_years
FROM users u
WHERE u.deleted_at IS NULL;

-- [TABLE 02] patient_profiles
CREATE TABLE patient_profiles (
    user_id UUID PRIMARY KEY REFERENCES users(id) ON DELETE CASCADE,
    clinical_mrn_code VARCHAR(24) UNIQUE NOT NULL,
    blood_type VARCHAR(5) DEFAULT 'O+',
    chronic_condition_title VARCHAR(200) DEFAULT 'ارتفاع ضغط الدم',
    has_hepatic_impairment BOOLEAN NOT NULL DEFAULT FALSE,
    diagnosis_year INT CHECK (diagnosis_year BETWEEN 1950 AND 2100),
    clinical_status VARCHAR(30) NOT NULL DEFAULT 'STABLE' CHECK (clinical_status IN ('STABLE', 'NEEDS_FOLLOWUP', 'CRITICAL')),
    patient_timezone VARCHAR(64) NOT NULL DEFAULT 'Africa/Cairo',
    home_address_ar TEXT DEFAULT 'شارع 9، المعادي، القاهرة',
    last_known_latitude NUMERIC(10,7),
    last_known_longitude NUMERIC(10,7),
    last_online_at TIMESTAMPTZ DEFAULT NOW(),
    emergency_contact_name VARCHAR(150),
    emergency_contact_relation VARCHAR(50),
    emergency_contact_phone VARCHAR(20),
    font_scale_mode VARCHAR(30) NOT NULL DEFAULT 'LARGE_COMFORTABLE',
    audio_volume_mode VARCHAR(30) NOT NULL DEFAULT 'HIGH_AUTO_SPEAK',
    updated_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
);
CREATE TRIGGER trg_patient_profiles_updated_at BEFORE UPDATE ON patient_profiles FOR EACH ROW EXECUTE FUNCTION set_updated_at_timestamp();

-- [TABLE 03] caregiver_profiles
CREATE TABLE caregiver_profiles (
    user_id UUID PRIMARY KEY REFERENCES users(id) ON DELETE CASCADE,
    caregiver_type caregiver_type_enum NOT NULL DEFAULT 'FAMILY_MEMBER',
    default_kinship kinship_enum NOT NULL DEFAULT 'SON_DAUGHTER',
    active_selected_patient_id UUID REFERENCES users(id),
    updated_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
);
CREATE TRIGGER trg_caregiver_profiles_updated_at BEFORE UPDATE ON caregiver_profiles FOR EACH ROW EXECUTE FUNCTION set_updated_at_timestamp();

-- [TABLE 04] doctor_profiles
CREATE TABLE doctor_profiles (
    user_id UUID PRIMARY KEY REFERENCES users(id) ON DELETE CASCADE,
    specialty_title VARCHAR(150) NOT NULL,
    university_graduation VARCHAR(200) NOT NULL,
    clinic_or_hospital_name VARCHAR(200),
    syndicate_license_number VARCHAR(60),
    certificate_file_s3_key TEXT NOT NULL,
    certificate_file_size_bytes INT NOT NULL CHECK (certificate_file_size_bytes <= 10485760),
    verification_status verification_status_enum NOT NULL DEFAULT 'PENDING_AUDIT',
    is_available_for_urgent_sos BOOLEAN NOT NULL DEFAULT TRUE,
    backup_doctor_id UUID REFERENCES users(id),
    verified_by_admin_id UUID REFERENCES users(id),
    verified_at TIMESTAMPTZ,
    rejection_reason TEXT,
    updated_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
);
CREATE UNIQUE INDEX uq_doctor_syndicate_license ON doctor_profiles(syndicate_license_number) WHERE syndicate_license_number IS NOT NULL;
CREATE TRIGGER trg_doctor_profiles_updated_at BEFORE UPDATE ON doctor_profiles FOR EACH ROW EXECUTE FUNCTION set_updated_at_timestamp();

-- [TABLE 05] pharmacy_profiles
CREATE TABLE pharmacy_profiles (
    user_id UUID PRIMARY KEY REFERENCES users(id) ON DELETE CASCADE,
    pharmacy_name VARCHAR(200) NOT NULL,
    district_address_ar VARCHAR(250) NOT NULL,
    eda_license_number VARCHAR(60) UNIQUE NOT NULL,
    verification_status verification_status_enum NOT NULL DEFAULT 'APPROVED',
    supports_home_delivery BOOLEAN NOT NULL DEFAULT TRUE,
    updated_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
);
CREATE TRIGGER trg_pharmacy_profiles_updated_at BEFORE UPDATE ON pharmacy_profiles FOR EACH ROW EXECUTE FUNCTION set_updated_at_timestamp();

-- [TABLE 06] care_circle_links
CREATE TABLE care_circle_links (
    id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    patient_id UUID NOT NULL REFERENCES users(id) ON DELETE CASCADE,
    member_id UUID NOT NULL REFERENCES users(id) ON DELETE CASCADE,
    member_role user_role_enum NOT NULL,
    kinship_with_patient kinship_enum,
    is_primary_supervisor BOOLEAN NOT NULL DEFAULT FALSE,
    connection_status connection_status_enum NOT NULL DEFAULT 'PENDING',
    can_receive_med_alerts BOOLEAN NOT NULL DEFAULT TRUE,
    can_view_daily_vitals BOOLEAN NOT NULL DEFAULT TRUE,
    can_receive_sos_alerts BOOLEAN NOT NULL DEFAULT TRUE,
    can_edit_med_schedule BOOLEAN NOT NULL DEFAULT TRUE,
    last_synced_at TIMESTAMPTZ DEFAULT NOW(),
    created_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    updated_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    revoked_at TIMESTAMPTZ,
    UNIQUE (patient_id, member_id)
);
CREATE INDEX idx_care_circle_patient_active ON care_circle_links(patient_id, connection_status);
CREATE INDEX idx_care_circle_member_active ON care_circle_links(member_id, connection_status);
CREATE TRIGGER trg_care_circle_links_updated_at BEFORE UPDATE ON care_circle_links FOR EACH ROW EXECUTE FUNCTION set_updated_at_timestamp();

-- [TABLE 07] active_ingredients
CREATE TABLE active_ingredients (
    id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    atc_code VARCHAR(20) UNIQUE NOT NULL,
    ingredient_name_en VARCHAR(150) NOT NULL,
    ingredient_name_ar VARCHAR(150) NOT NULL,
    geriatric_max_daily_mg NUMERIC(10,2),
    hepatic_impairment_max_mg NUMERIC(10,2),
    geriatric_precaution_ar TEXT
);

-- [TABLE 08] drug_catalog
CREATE TABLE drug_catalog (
    id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    eda_registration_no VARCHAR(50),
    trade_name_ar VARCHAR(200) NOT NULL,
    trade_name_en VARCHAR(200) NOT NULL,
    scientific_summary VARCHAR(250) NOT NULL,
    default_dosage_form dosage_form_enum NOT NULL,
    available_concentrations_json JSONB NOT NULL,
    lasa_high_alert_group VARCHAR(100),
    simplified_leaflet_ar TEXT
);
CREATE INDEX idx_drug_catalog_trgm_ar ON drug_catalog USING gin (trade_name_ar gin_trgm_ops);
CREATE INDEX idx_drug_catalog_trgm_en ON drug_catalog USING gin (trade_name_en gin_trgm_ops);

-- [TABLE 09] drug_catalog_ingredients
CREATE TABLE drug_catalog_ingredients (
    drug_catalog_id UUID NOT NULL REFERENCES drug_catalog(id) ON DELETE CASCADE,
    ingredient_id UUID NOT NULL REFERENCES active_ingredients(id) ON DELETE RESTRICT,
    strength_mg NUMERIC(10,2) NOT NULL,
    strength_unit VARCHAR(20) NOT NULL DEFAULT 'mg',
    PRIMARY KEY (drug_catalog_id, ingredient_id)
);
CREATE INDEX idx_dci_ingredient ON drug_catalog_ingredients(ingredient_id);

-- [TABLE 10] drug_interactions (مبذور من DDInter 2.0 + WHO ATC لأخطر 500 تفاعل لكبار السن)
CREATE TABLE drug_interactions (
    id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    atc_code_a VARCHAR(20) NOT NULL REFERENCES active_ingredients(atc_code),
    atc_code_b VARCHAR(20) NOT NULL REFERENCES active_ingredients(atc_code),
    severity VARCHAR(20) NOT NULL CHECK (severity IN ('MODERATE', 'HIGH', 'CONTRAINDICATED')),
    warning_message_ar TEXT NOT NULL,
    CHECK (atc_code_a < atc_code_b),
    UNIQUE (atc_code_a, atc_code_b)
);

-- [TABLE 11] medications (يقبل Client-Generated UUIDv7)
CREATE TABLE medications (
    id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    patient_id UUID NOT NULL REFERENCES users(id) ON DELETE CASCADE,
    drug_catalog_id UUID REFERENCES drug_catalog(id),
    prescribed_by_doctor_id UUID REFERENCES users(id),
    ddi_override_by_doctor_id UUID REFERENCES users(id),
    trade_name_ar VARCHAR(200) NOT NULL,
    trade_name_en VARCHAR(200),
    scientific_name VARCHAR(250),
    concentration_text VARCHAR(50) NOT NULL,
    dosage_form dosage_form_enum NOT NULL DEFAULT 'TABLETS',
    dose_quantity_per_intake INT NOT NULL DEFAULT 1 CHECK (dose_quantity_per_intake > 0),
    daily_frequency_count INT NOT NULL DEFAULT 1 CHECK (daily_frequency_count >= 0),
    frequency_label_ar VARCHAR(100) NOT NULL,
    meal_timing meal_timing_enum NOT NULL DEFAULT 'AFTER_MEAL',
    meal_instructions_ar TEXT,
    start_date DATE NOT NULL DEFAULT CURRENT_DATE,
    end_date DATE,
    is_chronic_continuous BOOLEAN NOT NULL DEFAULT TRUE,
    remaining_stock_units INT NOT NULL DEFAULT 30 CHECK (remaining_stock_units >= 0),
    needs_stock_reconciliation BOOLEAN NOT NULL DEFAULT FALSE,
    low_stock_threshold_days INT NOT NULL DEFAULT 5,
    status VARCHAR(30) NOT NULL DEFAULT 'ACTIVE' CHECK (status IN ('ACTIVE', 'PAUSED_TEMPORARILY', 'DELETED')),
    version INT NOT NULL DEFAULT 1,
    last_modified_by_role user_role_enum NOT NULL DEFAULT 'PATIENT',
    created_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    updated_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    deleted_at TIMESTAMPTZ
);
CREATE INDEX idx_medications_patient_active ON medications(patient_id, status) WHERE deleted_at IS NULL;
CREATE TRIGGER trg_medications_updated_at BEFORE UPDATE ON medications FOR EACH ROW EXECUTE FUNCTION set_updated_at_timestamp();

-- [TABLE 12] medication_ingredients
CREATE TABLE medication_ingredients (
    medication_id UUID NOT NULL REFERENCES medications(id) ON DELETE CASCADE,
    ingredient_id UUID NOT NULL REFERENCES active_ingredients(id) ON DELETE RESTRICT,
    strength_mg_per_unit NUMERIC(10,2) NOT NULL,
    PRIMARY KEY (medication_id, ingredient_id)
);
CREATE INDEX idx_med_ingredients_ing ON medication_ingredients(ingredient_id);

-- [TABLE 13] medication_schedules (يقبل Client-Generated UUIDv7 لدعم Causal Sync)
CREATE TABLE medication_schedules (
    id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    medication_id UUID NOT NULL REFERENCES medications(id) ON DELETE CASCADE,
    recurrence_type recurrence_type_enum NOT NULL DEFAULT 'DAILY',
    scheduled_local_time TIME,
    days_of_week SMALLINT[],
    interval_days INT CHECK (interval_days >= 1),
    rrule_string VARCHAR(250),
    period_label_ar VARCHAR(100) NOT NULL,
    is_enabled BOOLEAN NOT NULL DEFAULT TRUE,
    pre_reminder_minutes INT NOT NULL DEFAULT 15,
    grace_period_minutes INT NOT NULL DEFAULT 30
);

-- [TABLE 14] dose_logs
CREATE TABLE dose_logs (
    id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    schedule_id UUID NOT NULL REFERENCES medication_schedules(id) ON DELETE CASCADE,
    medication_id UUID NOT NULL REFERENCES medications(id) ON DELETE CASCADE,
    patient_id UUID NOT NULL REFERENCES users(id) ON DELETE CASCADE,
    is_prn_dose BOOLEAN NOT NULL DEFAULT FALSE,
    scheduled_date_local DATE NOT NULL,
    scheduled_for_utc TIMESTAMPTZ,
    effective_grace_deadline_utc TIMESTAMPTZ,
    status dose_status_enum NOT NULL DEFAULT 'PENDING_CONFIRMATION',
    taken_at_utc TIMESTAMPTZ,
    confirmed_by_user_id UUID REFERENCES users(id),
    confirmed_via VARCHAR(30) CHECK (confirmed_via IN ('TOUCH_BUTTON', 'VOICE_ASSISTANT', 'CAREGIVER_REMOTE')),
    snooze_count INT NOT NULL DEFAULT 0 CHECK (snooze_count <= 2),
    caregiver_notified_at TIMESTAMPTZ,
    was_patient_offline_at_escalation BOOLEAN DEFAULT FALSE,
    idempotency_key VARCHAR(64) UNIQUE NOT NULL
);
CREATE UNIQUE INDEX uq_dose_logs_scheduled_once ON dose_logs(schedule_id, scheduled_date_local) WHERE is_prn_dose = FALSE;
CREATE INDEX idx_dose_logs_patient_date ON dose_logs(patient_id, scheduled_date_local);
CREATE INDEX idx_dose_logs_pending_grace ON dose_logs(status, effective_grace_deadline_utc) WHERE status IN ('PENDING_CONFIRMATION', 'SNOOZED_15M');
CREATE TRIGGER trg_dose_logs_state_machine BEFORE UPDATE OF status ON dose_logs FOR EACH ROW EXECUTE FUNCTION enforce_dose_log_state_machine();

-- [TABLE 15] refill_requests
CREATE TABLE refill_requests (
    id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    patient_id UUID NOT NULL REFERENCES users(id) ON DELETE CASCADE,
    medication_id UUID NOT NULL REFERENCES medications(id) ON DELETE CASCADE,
    pharmacy_id UUID NOT NULL REFERENCES users(id),
    requested_quantity_boxes INT NOT NULL DEFAULT 1,
    status VARCHAR(30) NOT NULL DEFAULT 'PENDING' CHECK (status IN ('PENDING', 'PREPARING', 'READY_FOR_DELIVERY', 'DELIVERED', 'CANCELLED')),
    pharmacy_note_ar TEXT,
    created_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    updated_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
);
CREATE TRIGGER trg_refill_requests_updated_at BEFORE UPDATE ON refill_requests FOR EACH ROW EXECUTE FUNCTION set_updated_at_timestamp();

-- [TABLE 16] prescription_ocr_scans
CREATE TABLE prescription_ocr_scans (
    id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    patient_id UUID NOT NULL REFERENCES users(id) ON DELETE CASCADE,
    image_s3_key TEXT NOT NULL,
    extracted_doctor_name VARCHAR(150),
    has_ambiguous_items BOOLEAN NOT NULL DEFAULT FALSE,
    is_confirmed_by_user BOOLEAN NOT NULL DEFAULT FALSE,
    confirmed_by_user_id UUID REFERENCES users(id),
    created_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    confirmed_at TIMESTAMPTZ
);

-- [TABLE 17] prescription_ocr_items
CREATE TABLE prescription_ocr_items (
    id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    scan_id UUID NOT NULL REFERENCES prescription_ocr_scans(id) ON DELETE CASCADE,
    matched_drug_catalog_id UUID REFERENCES drug_catalog(id),
    extracted_name_raw VARCHAR(200) NOT NULL,
    matched_trade_name_ar VARCHAR(200),
    extracted_concentration VARCHAR(50),
    verification_state VARCHAR(30) NOT NULL CHECK (verification_state IN ('READY_TO_CONFIRM', 'NEEDS_COMPLETION', 'LASA_WARNING')),
    name_confidence NUMERIC(4,3) NOT NULL,
    concentration_confidence NUMERIC(4,3) NOT NULL,
    suggested_concentrations_json JSONB,
    dosage_form dosage_form_enum DEFAULT 'TABLETS',
    meal_timing meal_timing_enum DEFAULT 'AFTER_MEAL',
    frequency_ar VARCHAR(100),
    first_dose_time TIME DEFAULT '08:00:00'
);

-- [TABLE 18] vital_readings (يدعم سياق قياس السكر)
CREATE TABLE vital_readings (
    id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    patient_id UUID NOT NULL REFERENCES users(id) ON DELETE CASCADE,
    recorded_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    systolic_bp INT CHECK (systolic_bp BETWEEN 40 AND 300),
    diastolic_bp INT CHECK (diastolic_bp BETWEEN 20 AND 200),
    heart_rate_bpm INT CHECK (heart_rate_bpm BETWEEN 25 AND 250),
    spo2_percent INT CHECK (spo2_percent BETWEEN 50 AND 100),
    temperature_celsius NUMERIC(4,1) CHECK (temperature_celsius BETWEEN 32.0 AND 43.0),
    glucose_mg_dl INT CHECK (glucose_mg_dl BETWEEN 20 AND 800),
    glucose_context VARCHAR(20) CHECK (glucose_context IN ('FASTING', 'POST_PRANDIAL_2H', 'RANDOM', 'BEDTIME')),
    source_type VARCHAR(30) NOT NULL DEFAULT 'MANUAL_INPUT' CHECK (source_type IN ('CERTIFIED_BLE_DEVICE', 'HEALTH_CONNECT_WATCH', 'MANUAL_INPUT', 'VOICE_COMMAND')),
    ble_device_mac_or_name VARCHAR(100),
    evaluation_status VARCHAR(40) NOT NULL,
    idempotency_key VARCHAR(64) UNIQUE NOT NULL
);
CREATE INDEX idx_vitals_patient_time ON vital_readings(patient_id, recorded_at DESC);

-- [TABLE 19] doctor_notes
CREATE TABLE doctor_notes (
    id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    patient_id UUID NOT NULL REFERENCES users(id) ON DELETE CASCADE,
    author_user_id UUID NOT NULL REFERENCES users(id),
    author_role user_role_enum NOT NULL,
    note_text_ar TEXT NOT NULL,
    assessment_ar TEXT,
    plan_recommendations_ar TEXT,
    follow_up_date DATE,
    is_pinned_clinical_recommendation BOOLEAN NOT NULL DEFAULT TRUE,
    created_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    updated_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
);
CREATE TRIGGER trg_doctor_notes_updated_at BEFORE UPDATE ON doctor_notes FOR EACH ROW EXECUTE FUNCTION set_updated_at_timestamp();

-- [TABLE 20] medical_attachments
CREATE TABLE medical_attachments (
    id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    patient_id UUID NOT NULL REFERENCES users(id) ON DELETE CASCADE,
    uploaded_by_user_id UUID NOT NULL REFERENCES users(id),
    category VARCHAR(40) NOT NULL CHECK (category IN ('BLOOD_LAB', 'ECHO_CARDIOGRAM', 'ECG', 'RADIOLOGY', 'VITALS_PDF_REPORT')),
    title_ar VARCHAR(200) NOT NULL,
    file_s3_key TEXT NOT NULL,
    mime_type VARCHAR(60) NOT NULL,
    is_viewed_by_doctor BOOLEAN NOT NULL DEFAULT FALSE,
    created_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

-- [TABLE 21] otp_verifications (الحد الزمني 3 رسائل/ساعة يُدار عبر Redis Sliding Window ZSET)
CREATE TABLE otp_verifications (
    id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    user_id UUID NOT NULL REFERENCES users(id) ON DELETE CASCADE,
    otp_code_hash TEXT NOT NULL,
    channel VARCHAR(10) NOT NULL CHECK (channel IN ('SMS', 'EMAIL')),
    attempt_count INT NOT NULL DEFAULT 0 CHECK (attempt_count <= 5),
    expires_at TIMESTAMPTZ NOT NULL,
    consumed_at TIMESTAMPTZ,
    created_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
);
CREATE INDEX idx_otp_user_active ON otp_verifications(user_id, expires_at DESC) WHERE consumed_at IS NULL;

-- [TABLE 22] refresh_tokens
CREATE TABLE refresh_tokens (
    id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    user_id UUID NOT NULL REFERENCES users(id) ON DELETE CASCADE,
    token_family_id UUID NOT NULL,
    token_hash TEXT UNIQUE NOT NULL,
    device_id VARCHAR(120) NOT NULL,
    is_revoked BOOLEAN NOT NULL DEFAULT FALSE,
    replaced_by_token_id UUID REFERENCES refresh_tokens(id),
    expires_at TIMESTAMPTZ NOT NULL,
    created_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
);
CREATE INDEX idx_refresh_tokens_user_family ON refresh_tokens(user_id, token_family_id);

-- [TABLE 23] biometric_keys
CREATE TABLE biometric_keys (
    id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    user_id UUID NOT NULL REFERENCES users(id) ON DELETE CASCADE,
    device_id VARCHAR(120) NOT NULL,
    public_key_pem TEXT NOT NULL,
    hardware_backed BOOLEAN NOT NULL DEFAULT TRUE,
    last_used_at TIMESTAMPTZ,
    created_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    UNIQUE (user_id, device_id)
);

-- [TABLE 24] fcm_device_tokens
CREATE TABLE fcm_device_tokens (
    id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    user_id UUID NOT NULL REFERENCES users(id) ON DELETE CASCADE,
    device_id VARCHAR(120) NOT NULL,
    platform VARCHAR(15) NOT NULL CHECK (platform IN ('ANDROID', 'IOS')),
    fcm_token TEXT NOT NULL,
    voip_apns_token TEXT,
    updated_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    UNIQUE (user_id, device_id)
);
CREATE TRIGGER trg_fcm_device_tokens_updated_at BEFORE UPDATE ON fcm_device_tokens FOR EACH ROW EXECUTE FUNCTION set_updated_at_timestamp();

-- [TABLE 25] sos_incidents
CREATE TABLE sos_incidents (
    id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    patient_id UUID NOT NULL REFERENCES users(id) ON DELETE CASCADE,
    sos_level sos_level_enum NOT NULL,
    triggered_via VARCHAR(30) NOT NULL CHECK (triggered_via IN ('SOS_BUTTON', 'TOUCH_BUTTON', 'VOICE_DISTRESS', 'LOCK_SCREEN_WIDGET', 'FALL_DETECTION', 'FALL_SENSOR', 'CRITICAL_VITAL_AUTO')),
    latitude NUMERIC(10,7),
    longitude NUMERIC(10,7),
    fallback_latitude NUMERIC(10,7),
    fallback_longitude NUMERIC(10,7),
    location_source VARCHAR(30) NOT NULL DEFAULT 'LIVE_GPS' CHECK (location_source IN ('LIVE_GPS', 'LAST_KNOWN_CACHE', 'REGISTERED_HOME_ADDRESS', 'UNAVAILABLE')),
    confirmed_address_ar TEXT NOT NULL DEFAULT 'عنوان المنزل المسجل — جاري تحديث إحداثيات GPS',
    livekit_room_name VARCHAR(100),
    recording_consent_acknowledged BOOLEAN NOT NULL DEFAULT FALSE,
    recording_s3_key TEXT,
    call_duration_seconds INT DEFAULT 0,
    server_sms_dispatched BOOLEAN NOT NULL DEFAULT FALSE,
    caregiver_acknowledged_at TIMESTAMPTZ,
    status VARCHAR(20) NOT NULL DEFAULT 'ACTIVE' CHECK (status IN ('COUNTDOWN_30S', 'ACTIVE', 'ESCALATED', 'RESOLVED', 'CANCELLED')),
    created_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    resolved_at TIMESTAMPTZ
);
CREATE INDEX idx_sos_incidents_patient_status ON sos_incidents(patient_id, status, created_at DESC);

-- [TABLE 26] sos_location_breadcrumbs
CREATE TABLE sos_location_breadcrumbs (
    id BIGSERIAL PRIMARY KEY,
    incident_id UUID NOT NULL REFERENCES sos_incidents(id) ON DELETE CASCADE,
    latitude NUMERIC(10,7) NOT NULL,
    longitude NUMERIC(10,7) NOT NULL,
    accuracy_meters NUMERIC(6,2),
    recorded_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
);
CREATE INDEX idx_sos_breadcrumbs_incident_time ON sos_location_breadcrumbs(incident_id, recorded_at DESC);

-- [TABLE 27] notifications
CREATE TABLE notifications (
    id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    recipient_user_id UUID NOT NULL REFERENCES users(id) ON DELETE CASCADE,
    category VARCHAR(30) NOT NULL CHECK (category IN ('MEDICATION', 'VITALS_DOCTOR', 'SOS_FAMILY', 'SYSTEM')),
    title_ar VARCHAR(200) NOT NULL,
    body_ar TEXT NOT NULL,
    deep_link_route VARCHAR(150),
    is_read BOOLEAN NOT NULL DEFAULT FALSE,
    created_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
);
CREATE INDEX idx_notifications_user_unread ON notifications(recipient_user_id, is_read, created_at DESC);

-- [TABLE 28] admin_verifications
CREATE TABLE admin_verifications (
    id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    target_user_id UUID NOT NULL REFERENCES users(id) ON DELETE CASCADE,
    target_role user_role_enum NOT NULL,
    reviewer_admin_id UUID NOT NULL REFERENCES users(id),
    decision verification_status_enum NOT NULL,
    syndicate_license_verified VARCHAR(60),
    review_notes_ar TEXT,
    created_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

-- [TABLE 29] chat_rooms
CREATE TABLE chat_rooms (
    id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    patient_id UUID NOT NULL REFERENCES users(id) ON DELETE CASCADE,
    participant_id UUID NOT NULL REFERENCES users(id) ON DELETE CASCADE,
    participant_role user_role_enum NOT NULL,
    last_message_preview TEXT,
    last_message_at TIMESTAMPTZ DEFAULT NOW(),
    UNIQUE (patient_id, participant_id)
);

-- [TABLE 30] chat_messages
CREATE TABLE chat_messages (
    id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    room_id UUID NOT NULL REFERENCES chat_rooms(id) ON DELETE CASCADE,
    sender_id UUID NOT NULL REFERENCES users(id),
    message_type VARCHAR(20) NOT NULL DEFAULT 'TEXT' CHECK (message_type IN ('TEXT', 'QUICK_REPLY', 'VOICE_NOTE', 'IMAGE', 'SYSTEM_ALERT')),
    content_text TEXT,
    media_s3_key TEXT,
    is_read BOOLEAN NOT NULL DEFAULT FALSE,
    idempotency_key VARCHAR(64) UNIQUE NOT NULL,
    created_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
);
CREATE INDEX idx_chat_messages_room_time ON chat_messages(room_id, created_at DESC);

-- [TABLE 31] appointments
CREATE TABLE appointments (
    id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    patient_id UUID NOT NULL REFERENCES users(id) ON DELETE CASCADE,
    doctor_id UUID NOT NULL REFERENCES users(id) ON DELETE CASCADE,
    accompanying_caregiver_name VARCHAR(150),
    appointment_type_ar VARCHAR(150) NOT NULL,
    visit_mode VARCHAR(30) NOT NULL DEFAULT 'IN_CLINIC' CHECK (visit_mode IN ('IN_CLINIC', 'REMOTE_VIDEO_AUDIO')),
    clinic_room_label_ar VARCHAR(100),
    scheduled_start_utc TIMESTAMPTZ NOT NULL,
    duration_minutes INT NOT NULL DEFAULT 30,
    status appointment_status_enum NOT NULL DEFAULT 'UPCOMING',
    created_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    updated_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
);
CREATE INDEX idx_appointments_doctor_date ON appointments(doctor_id, scheduled_start_utc);
CREATE INDEX idx_appointments_patient_date ON appointments(patient_id, scheduled_start_utc);
CREATE TRIGGER trg_appointments_updated_at BEFORE UPDATE ON appointments FOR EACH ROW EXECUTE FUNCTION set_updated_at_timestamp();

-- [TABLE 32] daily_routine_logs
CREATE TABLE daily_routine_logs (
    id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    patient_id UUID NOT NULL REFERENCES users(id) ON DELETE CASCADE,
    routine_date_local DATE NOT NULL DEFAULT CURRENT_DATE,
    water_completed BOOLEAN NOT NULL DEFAULT FALSE,
    movement_completed BOOLEAN NOT NULL DEFAULT FALSE,
    rest_completed BOOLEAN NOT NULL DEFAULT FALSE,
    UNIQUE (patient_id, routine_date_local)
);

-- [TABLE 33] support_tickets
CREATE TABLE support_tickets (
    id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    user_id UUID NOT NULL REFERENCES users(id) ON DELETE CASCADE,
    ticket_type VARCHAR(30) NOT NULL CHECK (ticket_type IN ('LIVE_SUPPORT', 'ISSUE_REPORT', 'INQUIRY')),
    subject_ar VARCHAR(200) NOT NULL,
    description_ar TEXT NOT NULL,
    status VARCHAR(20) NOT NULL DEFAULT 'OPEN' CHECK (status IN ('OPEN', 'IN_PROGRESS', 'RESOLVED')),
    created_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

-- [TABLE 34] dead_letter_sync_logs
CREATE TABLE dead_letter_sync_logs (
    id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    user_id UUID NOT NULL REFERENCES users(id) ON DELETE CASCADE,
    action_type VARCHAR(60) NOT NULL,
    depends_on_action_id UUID,
    payload_json JSONB NOT NULL,
    failure_reason_code VARCHAR(60) NOT NULL,
    is_resolved_by_user BOOLEAN NOT NULL DEFAULT FALSE,
    created_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

-- [TABLE 35] audit_logs (سلسلة هاش معزولة لكل مسار stream_key تمنع التفرع والاختناق)
CREATE TABLE audit_logs (
    id BIGSERIAL PRIMARY KEY,
    stream_key VARCHAR(64) NOT NULL DEFAULT 'SYSTEM',
    actor_user_id UUID REFERENCES users(id),
    patient_id UUID REFERENCES users(id),
    event_category VARCHAR(40) NOT NULL CHECK (event_category IN ('AUTH', 'MEDICATION', 'DDI_ALERT', 'HEALTH_VITAL', 'VOICE_COMMAND', 'SOS_EMERGENCY', 'QR_LINK_CHANGE', 'ADMIN_AUDIT', 'DATA_ERASURE')),
    event_action VARCHAR(100) NOT NULL,
    payload_json JSONB NOT NULL,
    ip_address VARCHAR(45),
    prev_hash VARCHAR(64) NOT NULL DEFAULT 'GENESIS_HASH_0000000000000000000000000000000000000000000000000000',
    curr_hash VARCHAR(64) NOT NULL,
    created_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
);
CREATE UNIQUE INDEX uq_audit_logs_stream_prev_hash
    ON audit_logs(stream_key, prev_hash)
    WHERE prev_hash <> 'GENESIS_HASH_0000000000000000000000000000000000000000000000000000';
CREATE INDEX idx_audit_logs_patient_time ON audit_logs(patient_id, created_at DESC);
CREATE TRIGGER trg_prevent_audit_log_mutation
BEFORE UPDATE OR DELETE ON audit_logs
FOR EACH ROW EXECUTE FUNCTION prevent_audit_log_mutation();
```
