from __future__ import annotations

import pathlib
import sys

_REPO_ROOT = pathlib.Path(__file__).resolve().parents[2]
_BACKEND_DIR = _REPO_ROOT / "sanad_backend_api"
for _p in (str(_REPO_ROOT), str(_BACKEND_DIR)):
    if _p not in sys.path:
        sys.path.insert(0, _p)

from sanad_backend_api.app.services.clinical_stability_calculator import (
    SYS_BP_KNOTS,
    VitalPoint,
    calculate_clinical_stability_7d,
    piecewise_linear_risk,
)
from sanad_ai_engine.app.preprocessing.arabic_medical_cleaner import (
    clean_arabic_medical_utterance,
)


def run_checks() -> None:
    # 1. Continuity around 139..140 mmHg
    assert abs(piecewise_linear_risk(140.0, SYS_BP_KNOTS) - piecewise_linear_risk(139.0, SYS_BP_KNOTS)) < 3.0

    # 2. Glucose-only stability without ZeroDivisionError
    res_gluc = calculate_clinical_stability_7d(
        points=[
            VitalPoint(recorded_date_local="2026-11-28", glucose_mg_dl=105, glucose_context="FASTING"),
        ],
        adherence_ratio=0.95,
        routine_ratio=0.85,
        active_atc_codes=["A10BA02"],
    )
    assert res_gluc["css_score"] > 85.0
    assert res_gluc["classification"] == "STABLE"

    # 3. Beta-Blocker Bradycardia Hard Cap (<= 25% CRITICAL)
    res_brady = calculate_clinical_stability_7d(
        points=[
            VitalPoint(recorded_date_local="2026-11-28", systolic_bp=122, diastolic_bp=78, heart_rate_bpm=42, spo2_percent=98),
        ],
        adherence_ratio=1.0,
        routine_ratio=1.0,
        active_atc_codes=["C07AB07"],
    )
    assert res_brady["hard_override_applied"] is True
    assert res_brady["css_score"] <= 25.0
    assert res_brady["classification"] == "CRITICAL"

    # 4. 10-Stage Arabic Medical Cleaner (preserves ambiguous drug phrases safely without overwriting brands)
    cleaned = clean_arabic_medical_utterance("يا سند خدت برشامة الضغط وحبايتين والقياس ١٢٠ على ٨٠")
    assert "دواء الضغط" in cleaned
    assert "و 2 قرص" in cleaned
    assert "120/80" in cleaned
    print("ALL_BACKEND_AND_AI_INVARIANTS_PASSED")


def test_clinical_logic_standalone() -> None:
    run_checks()


if __name__ == "__main__":
    run_checks()
