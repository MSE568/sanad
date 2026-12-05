"""Idempotent PostgreSQL 16 catalog & DDI seeder (runs after `alembic upgrade head`)."""

from __future__ import annotations

import asyncio
import json
import sys
import uuid
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parents[1]))

from sqlalchemy import text

from app.database import AsyncSessionLocal
from scripts.seed_egyptian_drugs_and_atc import (
    CANONICAL_DRUGS,
    CANONICAL_INGREDIENTS,
    DOSAGE_VARIANTS,
    EGYPTIAN_MANUFACTURER_LINES,
    _generate_500_ddinter_geriatric_rules,
)


def _ing_uuid(ing_id: str) -> str:
    return str(uuid.uuid5(uuid.NAMESPACE_DNS, f"sanad:ingredient:{ing_id}"))


async def seed_postgres_catalog(target_catalog_size: int = 25020) -> tuple[int, int]:
    async with AsyncSessionLocal() as db:
        ing_map: dict[str, tuple[str, str]] = {}
        for ing_id, atc_code, name_ar, name_en, max_mg in CANONICAL_INGREDIENTS:
            uid = _ing_uuid(ing_id)
            ing_map[ing_id] = (uid, atc_code)
            await db.execute(
                text(
                    """
                    INSERT INTO active_ingredients (
                        id, atc_code, ingredient_name_en, ingredient_name_ar, geriatric_max_daily_mg
                    )
                    VALUES (CAST(:id AS uuid), :atc, :en, :ar, :max_mg)
                    ON CONFLICT (atc_code) DO UPDATE SET
                        ingredient_name_en = EXCLUDED.ingredient_name_en,
                        ingredient_name_ar = EXCLUDED.ingredient_name_ar,
                        geriatric_max_daily_mg = EXCLUDED.geriatric_max_daily_mg
                    """
                ),
                {"id": uid, "atc": atc_code, "en": name_en, "ar": name_ar, "max_mg": max_mg},
            )

        # Ensure every ATC code referenced by 500 DDI rules exists in active_ingredients (FK integrity)
        ddi_rules = _generate_500_ddinter_geriatric_rules()
        known_atcs = {atc for _, atc, _, _, _ in CANONICAL_INGREDIENTS}
        extra_ingredients: list[dict[str, object]] = []
        for _, atc_a, atc_b, _, _ in ddi_rules:
            for code in (atc_a, atc_b):
                if code not in known_atcs:
                    known_atcs.add(code)
                    extra_ingredients.append(
                        {
                            "id": _ing_uuid(f"ing_{code}"),
                            "atc": code,
                            "en": f"ATC {code}",
                            "ar": f"مادة فعالة ({code})",
                        }
                    )
        if extra_ingredients:
            await db.execute(
                text(
                    """
                    INSERT INTO active_ingredients (
                        id, atc_code, ingredient_name_en, ingredient_name_ar
                    )
                    VALUES (CAST(:id AS uuid), :atc, :en, :ar)
                    ON CONFLICT (atc_code) DO NOTHING
                    """
                ),
                extra_ingredients,
            )

        seeded_drugs = 0
        for drug in CANONICAL_DRUGS:
            did = str(drug["id"])
            concs = [f"{s:g}mg" for _, s in list(drug["ingredients"])]  # type: ignore[call-overload]
            summary = " + ".join(
                ing_map[ing_id][1] for ing_id, _ in list(drug["ingredients"]) if ing_id in ing_map  # type: ignore[call-overload]
            )
            await db.execute(
                text(
                    """
                    INSERT INTO drug_catalog (
                        id, trade_name_ar, trade_name_en, scientific_summary,
                        default_dosage_form, available_concentrations_json, lasa_high_alert_group
                    )
                    VALUES (
                        CAST(:id AS uuid), :ar, :en, :summary,
                        'TABLETS', CAST(:concs AS jsonb), :lasa
                    )
                    ON CONFLICT (id) DO UPDATE SET
                        trade_name_ar = EXCLUDED.trade_name_ar,
                        trade_name_en = EXCLUDED.trade_name_en,
                        lasa_high_alert_group = EXCLUDED.lasa_high_alert_group
                    """
                ),
                {
                    "id": did,
                    "ar": str(drug["trade_name_ar"]),
                    "en": str(drug["trade_name_en"]),
                    "summary": summary or str(drug["atc_level3"]),
                    "concs": json.dumps(concs),
                    "lasa": drug.get("lasa_group"),
                },
            )
            for ing_id, strength_mg in list(drug["ingredients"]):  # type: ignore[call-overload]
                if ing_id in ing_map:
                    await db.execute(
                        text(
                            """
                            INSERT INTO drug_catalog_ingredients (drug_catalog_id, ingredient_id, strength_mg)
                            VALUES (CAST(:did AS uuid), CAST(:iid AS uuid), :mg)
                            ON CONFLICT (drug_catalog_id, ingredient_id) DO NOTHING
                            """
                        ),
                        {"did": did, "iid": ing_map[ing_id][0], "mg": float(strength_mg)},
                    )
            seeded_drugs += 1

        existing_count = (await db.execute(text("SELECT COUNT(*) FROM drug_catalog"))).scalar_one()
        if int(existing_count) < target_catalog_size:
            sku_seq = 1
            batch_catalog: list[dict[str, object]] = []
            batch_ing: list[dict[str, object]] = []
            while existing_count + len(batch_catalog) < target_catalog_size:
                for ing_id, atc_code, name_ar, name_en, max_mg in CANONICAL_INGREDIENTS:
                    for mfg_ar, mfg_en in EGYPTIAN_MANUFACTURER_LINES:
                        for form_ar, form_en, mult in DOSAGE_VARIANTS:
                            if existing_count + len(batch_catalog) >= target_catalog_size:
                                break
                            base_mg = round(max(0.25, min(max_mg / 4.0, 500.0) * mult), 2)
                            sku_id = f"0195f3a0-eda0-7000-8000-{sku_seq:012d}"
                            batch_catalog.append(
                                {
                                    "id": sku_id,
                                    "ar": f"{name_ar} {mfg_ar} {base_mg:g} مجم ({form_ar})",
                                    "en": f"{name_en} {mfg_en} {base_mg:g}mg {form_en}",
                                    "summary": f"{name_en} ({atc_code})",
                                    "concs": json.dumps([f"{base_mg:g}mg"]),
                                }
                            )
                            batch_ing.append(
                                {"did": sku_id, "iid": ing_map[ing_id][0], "mg": base_mg}
                            )
                            sku_seq += 1
                        if existing_count + len(batch_catalog) >= target_catalog_size:
                            break
                    if existing_count + len(batch_catalog) >= target_catalog_size:
                        break

            for start in range(0, len(batch_catalog), 1000):
                await db.execute(
                    text(
                        """
                        INSERT INTO drug_catalog (
                            id, trade_name_ar, trade_name_en, scientific_summary,
                            default_dosage_form, available_concentrations_json
                        )
                        VALUES (
                            CAST(:id AS uuid), :ar, :en, :summary,
                            'TABLETS', CAST(:concs AS jsonb)
                        )
                        ON CONFLICT (id) DO NOTHING
                        """
                    ),
                    batch_catalog[start : start + 1000],
                )
                await db.execute(
                    text(
                        """
                        INSERT INTO drug_catalog_ingredients (drug_catalog_id, ingredient_id, strength_mg)
                        VALUES (CAST(:did AS uuid), CAST(:iid AS uuid), :mg)
                        ON CONFLICT (drug_catalog_id, ingredient_id) DO NOTHING
                        """
                    ),
                    batch_ing[start : start + 1000],
                )
            seeded_drugs += len(batch_catalog)

        # Replace stale interaction rules with verified 500-rule clinical dataset
        await db.execute(text("DELETE FROM drug_interactions"))
        ddi_payload = [
            {"a": atc_a, "b": atc_b, "sev": sev, "msg": msg_ar}
            for _, atc_a, atc_b, sev, msg_ar in ddi_rules
        ]
        if ddi_payload:
            await db.execute(
                text(
                    """
                    INSERT INTO drug_interactions (atc_code_a, atc_code_b, severity, warning_message_ar)
                    VALUES (:a, :b, :sev, :msg)
                    ON CONFLICT (atc_code_a, atc_code_b) DO UPDATE SET
                        severity = EXCLUDED.severity,
                        warning_message_ar = EXCLUDED.warning_message_ar
                    """
                ),
                ddi_payload,
            )

        await db.commit()
        return seeded_drugs, len(ddi_rules)


if __name__ == "__main__":
    drugs_n, ddi_n = asyncio.run(seed_postgres_catalog())
    print(f"POSTGRES_CATALOG_SEEDED drugs={drugs_n} ddi_rules={ddi_n}")
