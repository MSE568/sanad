"""Clinical Stability Score (CSS v2.5.0-Audited) — Continuous Piecewise-Linear Risk Engine.

Zero step discontinuities at clinical boundaries (BP 100/135, Diastolic 60/85, SpO2 95,
Glucose 70, HR 60/100, Temp 36.1/37.4) plus geriatric hard safety ceilings (`<= 20..65%`).
"""

from __future__ import annotations

from dataclasses import dataclass
from statistics import mean, stdev
from typing import Optional

SYS_BP_KNOTS: list[tuple[float, float]] = [
    (70.0, 86.0),
    (90.0, 36.0),
    (100.0, 0.0),
    (135.0, 0.0),
    (140.0, 12.0),
    (160.0, 68.0),
    (180.0, 100.0),
]

DIA_BP_KNOTS: list[tuple[float, float]] = [
    (40.0, 80.0),
    (50.0, 35.0),
    (60.0, 0.0),
    (85.0, 0.0),
    (90.0, 12.0),
    (105.0, 57.0),
    (120.0, 100.0),
]

SPO2_KNOTS: list[tuple[float, float]] = [
    (85.0, 100.0),
    (90.0, 55.0),
    (92.0, 24.0),
    (95.0, 0.0),
    (100.0, 0.0),
]

HR_KNOTS: list[tuple[float, float]] = [
    (35.0, 95.0),
    (45.0, 48.0),
    (50.0, 20.0),
    (60.0, 0.0),
    (100.0, 0.0),
    (115.0, 20.0),
    (130.0, 55.0),
    (160.0, 100.0),
]

TEMP_KNOTS: list[tuple[float, float]] = [
    (34.5, 90.0),
    (35.0, 55.0),
    (36.1, 0.0),
    (37.4, 0.0),
    (38.2, 22.0),
    (39.0, 55.0),
    (40.5, 100.0),
]

GLUCOSE_KNOTS_BY_CONTEXT: dict[str, list[tuple[float, float]]] = {
    "FASTING": [
        (45.0, 95.0),
        (54.0, 56.0),
        (70.0, 0.0),
        (130.0, 0.0),
        (180.0, 22.0),
        (250.0, 55.0),
        (300.0, 90.0),
    ],
    "POST_PRANDIAL_2H": [
        (45.0, 95.0),
        (54.0, 56.0),
        (70.0, 0.0),
        (180.0, 0.0),
        (250.0, 45.0),
        (300.0, 85.0),
    ],
    "RANDOM": [
        (45.0, 95.0),
        (54.0, 56.0),
        (70.0, 0.0),
        (200.0, 0.0),
        (250.0, 40.0),
        (300.0, 85.0),
    ],
    "BEDTIME": [
        (45.0, 95.0),
        (54.0, 56.0),
        (70.0, 0.0),
        (180.0, 0.0),
        (250.0, 45.0),
        (300.0, 85.0),
    ],
}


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
    p = 0.0
    if s is not None:
        p += piecewise_linear_risk(float(s), SYS_BP_KNOTS)
    if d is not None:
        p += piecewise_linear_risk(float(d), DIA_BP_KNOTS)
    return p


def _glucose_penalty(g: Optional[int], ctx: Optional[str]) -> float:
    if g is None:
        return 0.0
    knots = GLUCOSE_KNOTS_BY_CONTEXT.get(str(ctx or "RANDOM").upper(), GLUCOSE_KNOTS_BY_CONTEXT["RANDOM"])
    return piecewise_linear_risk(float(g), knots)


def calculate_clinical_stability_7d(
    points: list[VitalPoint],
    adherence_ratio: float = 1.0,
    routine_ratio: float = 1.0,
    active_atc_codes: Optional[list[str]] = None,
) -> dict:
    if len(points) < 1:
        return {
            "status": "INSUFFICIENT_DATA",
            "classification": "MODERATE_RISK",
            "score": None,
            "css_score": 0.0,
            "hard_override_applied": False,
            "override_reason_ar": None,
            "override_reasons_ar": [],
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
    bp_sys: list[int] = []
    bp_dia: list[int] = []
    spo2_vals: list[int] = []
    high_bp_days: set[str] = set()
    hard_cap = 100
    flags: list[str] = []
    override_reasons: list[str] = []
    atc_list = active_atc_codes or []
    on_beta_blocker = any(code.startswith("C07") for code in atc_list)

    def _add_reason(msg: str) -> None:
        if msg not in override_reasons:
            override_reasons.append(msg)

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
                _add_reason("أزمة ارتفاع ضغط دم حادة (>= 180/120 mmHg)")
            elif pt.systolic_bp < 90 or pt.diastolic_bp < 60:
                hard_cap = min(hard_cap, 30)
                flags.append("SEVERE_HYPOTENSION")
                _add_reason("هبوط حاد في ضغط الدم (< 90/60 mmHg)")

        if pt.spo2_percent is not None:
            spo2_vals.append(pt.spo2_percent)
            r += piecewise_linear_risk(float(pt.spo2_percent), SPO2_KNOTS)
            if pt.spo2_percent < 90:
                hard_cap = min(hard_cap, 20)
                flags.append("CRITICAL_HYPOXIA")
                _add_reason("نقص أكسجين حاد بالدم (< 90%)")
            elif pt.spo2_percent < 92:
                hard_cap = min(hard_cap, 30)
                flags.append("LOW_OXYGEN")
                _add_reason("انخفاض نسبة الأكسجين بالدم (< 92%)")

        if pt.heart_rate_bpm is not None:
            r += piecewise_linear_risk(float(pt.heart_rate_bpm), HR_KNOTS)
            if pt.heart_rate_bpm < 45 or pt.heart_rate_bpm > 130:
                hard_cap = min(hard_cap, 25)
                flags.append("CRITICAL_ARRHYTHMIA_OR_BRADYCARDIA")
                if on_beta_blocker and pt.heart_rate_bpm < 45:
                    flags.append("BETA_BLOCKER_SEVERE_BRADYCARDIA")
                    _add_reason("بطء قلب حاد (< 45 نبضة/د) متزامن مع تناول حاصرات بيتا (Concor)")
                else:
                    _add_reason("اضطراب حاد في معدل نبضات القلب")
            elif pt.heart_rate_bpm < 50 or pt.heart_rate_bpm > 115:
                hard_cap = min(hard_cap, 45)
                flags.append("ABNORMAL_HEART_RATE")
                _add_reason("معدل نبض القلب خارج النطاق المستقر")

        if pt.temperature_celsius is not None:
            r += piecewise_linear_risk(float(pt.temperature_celsius), TEMP_KNOTS)
            if pt.temperature_celsius >= 39.0 or pt.temperature_celsius <= 35.0:
                hard_cap = min(hard_cap, 25)
                flags.append("CRITICAL_TEMPERATURE")
                _add_reason("اضطراب حاد في درجة حرارة الجسم")

        if pt.glucose_mg_dl is not None:
            if pt.glucose_mg_dl < 54 or pt.glucose_mg_dl >= 300:
                hard_cap = min(hard_cap, 20)
                flags.append("CRITICAL_GLYCEMIC_EMERGENCY")
                _add_reason("اضطراب طارئ في مستوى سكر الدم")
            elif pt.glucose_mg_dl < 70 or pt.glucose_mg_dl >= 250:
                hard_cap = min(hard_cap, 30)
                flags.append("UNSAFE_GLUCOSE_LEVEL")
                _add_reason("مستوى سكر الدم خارج النطاق الآمن")

        penalties.append(r)

    if len(high_bp_days) >= 3:
        hard_cap = min(hard_cap, 65)
        flags.append("SUSTAINED_HYPERTENSION_3PLUS_DAYS")
        _add_reason("ارتفاع متكرر في ضغط الدم لمدة 3 أيام أو أكثر")

    r_agg = 0.60 * mean(penalties) + 0.40 * max(penalties)

    cv_penalty = 0.0
    if len(bp_sys) >= 2 and mean(bp_sys) > 0 and mean(bp_dia) > 0:
        cv_penalty = 0.5 * ((stdev(bp_sys) / mean(bp_sys)) + (stdev(bp_dia) / mean(bp_dia))) * 100.0

    vital_raw = max(0.0, min(100.0, 100.0 - cv_penalty - r_agg))
    adherence_penalty = (1.0 - max(0.0, min(1.0, adherence_ratio))) * 15.0
    routine_penalty = (1.0 - max(0.0, min(1.0, routine_ratio))) * 5.0

    raw_score = round(vital_raw - adherence_penalty - routine_penalty)
    final_score = max(0, min(hard_cap, raw_score))
    hard_override_applied = hard_cap < 100 and raw_score > hard_cap
    tier = "STABLE" if final_score >= 80 else ("NEEDS_FOLLOWUP" if final_score >= 50 else "CRITICAL")
    openapi_class = "STABLE" if final_score >= 80 else ("MODERATE_RISK" if final_score >= 50 else "CRITICAL")

    spo2_score = (
        100.0
        if not spo2_vals
        else max(0.0, min(100.0, 100.0 - piecewise_linear_risk(float(min(spo2_vals)), SPO2_KNOTS)))
    )
    override_reason_ar = " • ".join(override_reasons) if override_reasons else None

    return {
        "status": tier,
        "classification": openapi_class,
        "score": final_score,
        "css_score": float(final_score),
        "hard_override_applied": hard_override_applied,
        "override_reason_ar": override_reason_ar,
        "override_reasons_ar": override_reasons,
        "components": {
            "medication_adherence_score": round(adherence_ratio * 100.0, 1),
            "vital_stability_score": round(vital_raw, 1),
            "spo2_score": round(spo2_score, 1),
            "routine_engagement_score": round(routine_ratio * 100.0, 1),
        },
        "flags": sorted(set(flags)),
        "clinical_recommendations_ar": (
            override_reasons if override_reasons else ["المؤشرات الحيوية ضمن النطاق المتوقع."]
        ),
    }
