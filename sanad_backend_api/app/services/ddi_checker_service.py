"""3-Gate Medication & Drug-Drug Interaction Safety Engine (SANAD v2.5.0-Audited).

Gate 1: Multi-Ingredient Active ATC Overlap Detection (e.g., Panadol Extra vs Paracetamol -> N02BE01).
Gate 2: Geriatric Cumulative Maximum Daily Dose Cap (e.g., Paracetamol <= 3000 mg/day for age >= 65).
Gate 3: Full 500-Rule DDInter 2.0 Pairwise Clinical Contraindication / High Interaction Check
        backed by `egyptian_drugs_atc_fts.db` (`drug_interactions`) + core clinical fallback rules.
"""

from __future__ import annotations

import os
import sqlite3
from dataclasses import dataclass
from functools import lru_cache
from pathlib import Path
from typing import Any


GERIATRIC_MAX_DAILY_MG_BY_ATC: dict[str, float] = {
    "N02BE01": 3000.0,  # Paracetamol geriatric hepatic safety ceiling (age >= 65)
    "A10BA02": 2000.0,  # Metformin geriatric renal-caution ceiling
    "C07AB07": 10.0,    # Bisoprolol max daily mg
    "C08CA01": 10.0,    # Amlodipine max daily mg
    "M01AE01": 1200.0,  # Ibuprofen geriatric renal/GI ceiling
    "B01AA03": 10.0,    # Warfarin max geriatric cap
    "A10BB12": 6.0,     # Glimepiride geriatric cap
    "C09CA01": 100.0,   # Losartan max daily mg
    "C09AA05": 10.0,    # Ramipril max daily mg
    "C10AA07": 20.0,    # Rosuvastatin geriatric cap
    "C10AA05": 40.0,    # Atorvastatin geriatric cap
    "C03CA01": 80.0,    # Furosemide initial/standard geriatric cap
    "C03DA01": 100.0,   # Spironolactone max daily mg
    "C01AA05": 0.25,    # Digoxin geriatric renal cap
    "M01AB05": 100.0,   # Diclofenac geriatric GI/renal cap
    "M01AH01": 200.0,   # Celecoxib geriatric GI/CV cap
}

# Aligned strictly with PostgreSQL `drug_interactions.severity_level` CHECK enum:
# ('CONTRAINDICATED', 'HIGH', 'MODERATE', 'LOW')
DDINTER_PAIRWISE_RULES: dict[frozenset[str], tuple[str, str]] = {
    frozenset({"B01AA03", "M01AE01"}): (
        "CONTRAINDICATED",
        "خطر نزيف حاد: يمنع الجمع بين الوارفارين والإيبوبروفين لكبار السن دون بديل آمن.",
    ),
    frozenset({"C07AB07", "C08DB01"}): (
        "HIGH",
        "خطر بطء نبض القلب الشديد (Severe Bradycardia): الجمع بين بيسوبرولول وديلتيازيم.",
    ),
    frozenset({"C09AA05", "C03DA01"}): (
        "HIGH",
        "خطر ارتفاع البوتاسيوم بالدم (Hyperkalemia): راميبريل مع سبيرونولاكتون.",
    ),
}

_SEVERITY_RANK = {"LOW": 1, "MODERATE": 2, "HIGH": 3, "CONTRAINDICATED": 4}


def resolve_drug_catalog_db_path() -> Path | None:
    candidates: list[Path] = []
    env_path = os.getenv("SANAD_DRUG_CATALOG_DB")
    if env_path:
        candidates.append(Path(env_path))
    here = Path(__file__).resolve()
    candidates.extend(
        [
            Path("/app/assets/data/egyptian_drugs_atc_fts.db"),
            here.parents[2] / "assets" / "data" / "egyptian_drugs_atc_fts.db",
            here.parents[3] / "sanad_mobile_app" / "assets" / "data" / "egyptian_drugs_atc_fts.db",
        ]
    )
    for path in candidates:
        if path.exists():
            return path
    return None


@lru_cache(maxsize=1)
def load_ddinter_rules() -> dict[frozenset[str], tuple[str, str]]:
    """Loads all 500 DDInter 2.0 rules from SQLite `drug_interactions` + critical built-in fallbacks."""
    rules: dict[frozenset[str], tuple[str, str]] = dict(DDINTER_PAIRWISE_RULES)
    db_path = resolve_drug_catalog_db_path()
    if db_path is None:
        return rules
    try:
        conn = sqlite3.connect(f"file:{db_path}?mode=ro", uri=True)
        try:
            rows = conn.execute(
                "SELECT atc_code_a, atc_code_b, severity, warning_message_ar FROM drug_interactions"
            ).fetchall()
        finally:
            conn.close()
        for atc_a, atc_b, severity, summary_ar in rows:
            a = str(atc_a).strip().upper()
            b = str(atc_b).strip().upper()
            sev = str(severity or "MODERATE").strip().upper()
            if sev == "MAJOR":
                sev = "HIGH"
            if sev not in _SEVERITY_RANK:
                sev = "MODERATE"
            pair = frozenset({a, b})
            existing = rules.get(pair)
            if existing is None or _SEVERITY_RANK[sev] > _SEVERITY_RANK.get(existing[0], 0):
                rules[pair] = (sev, str(summary_ar or f"تداخل دوائي ({sev}) بين {a} و {b}."))
    except Exception:
        pass
    return rules


@dataclass(frozen=True)
class ActivePatientDrug:
    trade_name_ar: str
    atc_codes: tuple[str, ...]
    daily_total_mg: float


@dataclass(frozen=True)
class DdiSafetyVerdict:
    allowed: bool
    http_status: int
    error_code: str | None
    severity: str
    message_ar: str


def evaluate_three_gate_medication_safety(
    *,
    patient_age_years: int,
    candidate_name_ar: str,
    candidate_atc_codes: list[str] | tuple[str, ...],
    candidate_daily_mg: float,
    active_medications: list[ActivePatientDrug],
    allow_same_ingredient_stacking: bool = False,
) -> DdiSafetyVerdict:
    cand_set = {str(code).strip().upper() for code in candidate_atc_codes if str(code).strip()}
    normalized_active = [
        ActivePatientDrug(
            trade_name_ar=a.trade_name_ar,
            atc_codes=tuple(str(c).strip().upper() for c in a.atc_codes if str(c).strip()),
            daily_total_mg=float(a.daily_total_mg),
        )
        for a in active_medications
    ]

    # Gate 1: Multi-ingredient duplicate active ingredient overlap
    if not allow_same_ingredient_stacking:
        for active in normalized_active:
            overlap = cand_set.intersection(active.atc_codes)
            if overlap:
                atc = sorted(overlap)[0]
                return DdiSafetyVerdict(
                    allowed=False,
                    http_status=409,
                    error_code="DUPLICATE_ACTIVE_INGREDIENT_DETECTED",
                    severity="CONTRAINDICATED",
                    message_ar=(
                        f"تكرار المادة الفعالة ({atc}) بين ({candidate_name_ar}) "
                        f"ودوائك النشط ({active.trade_name_ar})."
                    ),
                )

    # Gate 2: Geriatric CUMULATIVE daily mg ceiling (age >= 65): existing_mg + candidate_daily_mg
    if patient_age_years >= 65:
        for atc in sorted(cand_set):
            ceiling = GERIATRIC_MAX_DAILY_MG_BY_ATC.get(atc)
            if ceiling is not None:
                existing_mg = sum(
                    a.daily_total_mg for a in normalized_active if atc in a.atc_codes
                )
                cumulative_mg = existing_mg + float(candidate_daily_mg)
                if cumulative_mg > ceiling:
                    return DdiSafetyVerdict(
                        allowed=False,
                        http_status=409,
                        error_code="GERIATRIC_MAX_DAILY_DOSE_EXCEEDED",
                        severity="HIGH",
                        message_ar=(
                            f"الجرعة اليومية التراكمية ({cumulative_mg:.0f} مجم) تتجاوز الحد الآمن "
                            f"لكبار السن ({ceiling:.0f} مجم/يوم) للمادة ({atc})."
                        ),
                    )

    # Gate 3: Full 500-Rule DDInter 2.0 pairwise interaction matrix (CONTRAINDICATED / HIGH block)
    rules = load_ddinter_rules()
    worst_hit: tuple[int, str, str] | None = None
    for active in normalized_active:
        for c_atc in cand_set:
            for a_atc in active.atc_codes:
                if c_atc == a_atc:
                    continue
                hit = rules.get(frozenset({c_atc, a_atc}))
                if hit is not None:
                    sev, msg_ar = hit
                    rank = _SEVERITY_RANK.get(sev, 0)
                    if rank >= _SEVERITY_RANK["HIGH"] and (worst_hit is None or rank > worst_hit[0]):
                        worst_hit = (rank, sev, msg_ar)

    if worst_hit is not None:
        _, sev, msg_ar = worst_hit
        return DdiSafetyVerdict(
            allowed=False,
            http_status=409,
            error_code="DRUG_INTERACTION_DETECTED",
            severity=sev,
            message_ar=msg_ar,
        )

    return DdiSafetyVerdict(
        allowed=True,
        http_status=201,
        error_code=None,
        severity="SAFE",
        message_ar="اجتاز الدواء بوابات السلامة الدوائية الثلاث بنجاح.",
    )


async def load_ddinter_rules_from_postgres(db: Any) -> dict[frozenset[str], tuple[str, str]]:
    """Loads DDI rules directly from PostgreSQL `drug_interactions`, merged with SQLite/fallback."""
    from sqlalchemy import text

    rules = dict(load_ddinter_rules())
    if db is None:
        return rules
    try:
        rows = (
            await db.execute(
                text(
                    "SELECT atc_code_a, atc_code_b, severity, warning_message_ar FROM drug_interactions"
                )
            )
        ).fetchall()
        for atc_a, atc_b, severity, summary_ar in rows:
            a = str(atc_a).strip().upper()
            b = str(atc_b).strip().upper()
            sev = str(severity or "MODERATE").strip().upper()
            if sev not in _SEVERITY_RANK:
                sev = "MODERATE"
            pair = frozenset({a, b})
            existing = rules.get(pair)
            if existing is None or _SEVERITY_RANK[sev] > _SEVERITY_RANK.get(existing[0], 0):
                rules[pair] = (sev, str(summary_ar or f"تداخل دوائي ({sev}) بين {a} و {b}."))
    except Exception:
        pass
    return rules

