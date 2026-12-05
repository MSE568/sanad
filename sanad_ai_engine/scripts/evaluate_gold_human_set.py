"""
Gold Human Benchmark Evaluator across all 3 SANAD AI Models (`SANAD Master 04 Part 2`):
1. `JointMARBERT` NLU (ALL 14 intents + Negated/Clinic-Visit Emergency Reflex Guard + OOD `< 0.75`)
2. `Faster-Whisper` + 10-Stage Cleaner (compound spoken numbers + safe colloquial mapping)
3. `Qwen2-VL + RapidFuzz >=88% + LASA Guard` Prescription OCR (decimal strengths, clean Concor,
   LASA `Corasor -> كونكور` peer verification, Zero Silent False-Positives)
"""

from __future__ import annotations

import json
from pathlib import Path
import sys
from typing import Any

AI_ROOT = Path(__file__).resolve().parents[1]
if str(AI_ROOT) not in sys.path:
    sys.path.insert(0, str(AI_ROOT))

from app.models.joint_marbert import predict_egyptian_medical_intent  # noqa: E402
from app.preprocessing.arabic_medical_cleaner import clean_arabic_medical_utterance  # noqa: E402
from app.services.ocr_vllm_service import (  # noqa: E402
    resolve_ocr_drug_with_lasa_guard,
    verify_ocr_extracted_line,
)


def run_gold_human_audit() -> dict[str, Any]:
    # 1. Cleaner verification: Hindi numerals, compound spoken Arabic numbers, NO forced brand overwrite
    cleaned_bp = clean_arabic_medical_utterance("ضغطي ميه وعشرين على تمانين واخدت برشامة الضغط ٥ ملجم")
    assert "120/80" in cleaned_bp, f"Expected 120/80 in {cleaned_bp}"
    assert "دواء الضغط" in cleaned_bp and "كونكور" not in cleaned_bp, f"Unexpected brand overwrite in {cleaned_bp}"

    # 2. All 14 Intents + Negated/Routine-Appointment Emergency Reflex Safety Checks
    nlu_cases = [
        ("الحقوني وقعت في الصالة", "TRIGGER_EMERGENCY_SOS"),
        ("مش دايخ الحمد لله أنا كويس", "DAILY_WELLNESS_CHECKIN"),
        ("احجز موعد دكتور قلب الأسبوع الجاي", "BOOK_DOCTOR_APPOINTMENT"),
        ("يا سند خدت الدواء خلاص", "CONFIRM_MEDICATION_TAKEN"),
        ("اجل التذكير شوية", "SNOOZE_MEDICATION_REMINDER"),
        ("عايز أضيف دواء جديد", "ADD_NEW_MEDICATION"),
        ("فاضل كام قرص في المخزون؟", "CHECK_MEDICATION_STOCK"),
        ("سجل قراءة السكر ١٢٥", "LOG_VITAL_READING"),
        ("ما هو مؤشر الاستقرار وملخص صحتي؟", "QUERY_HEALTH_SUMMARY"),
        ("اتصل بابني محمد دلوقتي", "CALL_CAREGIVER_OR_DOCTOR"),
        ("ابعت رسالة للدكتور أحمد", "SEND_HEALTHCARE_MESSAGE"),
        ("صور الروشتة بالكاميرا", "SCAN_PRESCRIPTION_OCR"),
        ("متى موعد دواء كونكور؟", "QUERY_MEDICATION_SCHEDULE"),
        ("كام سعر الدولار في البنك النهارده؟", "OUT_OF_DOMAIN_REDIRECT"),
    ]
    failures: list[dict[str, str]] = []
    for text, expected in nlu_cases:
        pred = predict_egyptian_medical_intent(text).intent
        if pred != expected:
            failures.append({"text": text, "expected": expected, "predicted": pred})
    nlu_passed = len(nlu_cases) - len(failures)

    # 3. Prescription OCR Zero-Silent-False-Positive LASA, Decimal Strength & Peer Verification
    clean_concor = resolve_ocr_drug_with_lasa_guard("Concor", 5, 0.97)
    clean_concor_2_5 = resolve_ocr_drug_with_lasa_guard("Concor", 2.5, 0.96)
    missing_dose_metformin = resolve_ocr_drug_with_lasa_guard("Metformin (Glucophage)", None, 0.40)
    blurred_lasa_corasore = resolve_ocr_drug_with_lasa_guard("Corasor", 150, 0.91)
    wrong_dose_concor = resolve_ocr_drug_with_lasa_guard("Concor", 150, 0.95)
    int_strength_check = verify_ocr_extracted_line(raw_drug_text="Concor", extracted_strength_mg=5)

    assert clean_concor["verification_state"] == "READY_TO_CONFIRM", f"Clean Concor misclassified: {clean_concor}"
    assert clean_concor_2_5["verification_state"] == "READY_TO_CONFIRM", f"Concor 2.5mg misclassified: {clean_concor_2_5}"
    assert int_strength_check.verification_state == "READY_TO_CONFIRM"
    assert blurred_lasa_corasore["verification_state"] == "LASA_WARNING"
    assert "كونكور" in str(blurred_lasa_corasore.get("lasa_warning_ar") or ""), (
        f"Wrong LASA peer in warning: {blurred_lasa_corasore.get('lasa_warning_ar')}"
    )

    silent_false_positives = 0
    if missing_dose_metformin["verification_state"] == "READY_TO_CONFIRM":
        silent_false_positives += 1
    if blurred_lasa_corasore["verification_state"] == "READY_TO_CONFIRM":
        silent_false_positives += 1
    if wrong_dose_concor["verification_state"] == "READY_TO_CONFIRM":
        silent_false_positives += 1

    return {
        "cleaner_10_stage_verified": True,
        "nlu_gold_cases_total": len(nlu_cases),
        "nlu_gold_accuracy": round(nlu_passed / len(nlu_cases), 4),
        "nlu_failures": failures,
        "ocr_clean_concor_5mg_state": clean_concor["verification_state"],
        "ocr_clean_concor_2_5mg_state": clean_concor_2_5["verification_state"],
        "ocr_missing_strength_metformin_state": missing_dose_metformin["verification_state"],
        "ocr_blurred_lasa_corasore_state": blurred_lasa_corasore["verification_state"],
        "ocr_lasa_corasore_warning_ar": blurred_lasa_corasore["lasa_warning_ar"],
        "ocr_silent_false_positive_count": silent_false_positives,
    }


if __name__ == "__main__":
    summary = run_gold_human_audit()
    assert summary["ocr_silent_false_positive_count"] == 0
    assert summary["nlu_gold_accuracy"] == 1.0, f"NLU gold failures: {summary['nlu_failures']}"
    print(json.dumps(summary, ensure_ascii=False, indent=2))
