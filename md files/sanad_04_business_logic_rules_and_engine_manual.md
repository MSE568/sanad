# دليل المنطق البرمجي والقواعد السريرية وفحص التداخل الدوائي لتطبيق سَنَد (`SANAD Business Logic, Multi-Vital Stability Index v2.5 & DDI Manual`)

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
