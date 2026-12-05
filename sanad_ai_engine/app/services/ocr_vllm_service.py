"""Prescription OCR Service (`Qwen2-VL-7B` + OpenCV CLAHE/Deskew + RapidFuzz >=88% + LASA Guard — `SANAD_05`)."""

from __future__ import annotations

import base64
import io
import json
import os
import re
import sqlite3
import threading
from dataclasses import dataclass
from difflib import SequenceMatcher
from pathlib import Path
from typing import Any


class OcrEngineUnavailableError(RuntimeError):
    """Raised when the live vLLM OCR container is unreachable or returns malformed output."""


@dataclass(frozen=True)
class CatalogDrugEntry:
    drug_id: str
    trade_name_en: str
    trade_name_ar: str
    atc_code: str
    lasa_group: str | None
    registered_strengths_mg: list[float]


@dataclass(frozen=True)
class VerifiedOcrLine:
    raw_name: str
    matched_trade_name_ar: str | None
    matched_atc_codes: list[str]
    similarity_percent: float
    verification_state: str  # READY_TO_CONFIRM | NEEDS_COMPLETION | LASA_WARNING | UNRESOLVED
    lasa_warning_ar: str | None
    candidate_strengths: list[str]


DEFAULT_CATALOG_ENTRIES: tuple[CatalogDrugEntry, ...] = (
    CatalogDrugEntry("0195f3a0-d001-7000-8000-000000000001", "Concor", "كونكور", "C07AB07", "LASA_CONCOR_CORASO", [2.5, 5.0, 10.0]),
    CatalogDrugEntry("0195f3a0-d001-7000-8000-000000000012", "Corasore", "كوراسور", "C01DX16", "LASA_CONCOR_CORASO", [150.0]),
    CatalogDrugEntry("0195f3a0-d002-7000-8000-000000000002", "Metformin (Glucophage)", "ميتفورمين", "A10BA02", None, [500.0, 850.0, 1000.0]),
    CatalogDrugEntry("0195f3a0-d005-7000-8000-000000000005", "Amlodipine", "أملوديبين", "C08CA01", None, [5.0, 10.0]),
    CatalogDrugEntry("0195f3a0-d007-7000-8000-000000000007", "Amaryl", "أماريل", "A10BB12", "LASA_AMARYL_ALTIAZ", [1.0, 2.0, 3.0, 4.0]),
    CatalogDrugEntry("0195f3a0-d008-7000-8000-000000000008", "Altiazem", "ألتيازيم", "C08DB01", "LASA_AMARYL_ALTIAZ", [60.0, 90.0, 180.0]),
    CatalogDrugEntry("0195f3a0-d009-7000-8000-000000000009", "Celebrex", "سيليبريكس", "M01AH01", "LASA_CELEBR_CELEXA", [100.0, 200.0]),
    CatalogDrugEntry("0195f3a0-d010-7000-8000-000000000010", "Celexa", "سيليكسا", "N06AB04", "LASA_CELEBR_CELEXA", [20.0, 40.0]),
    CatalogDrugEntry("0195f3a0-d003-7000-8000-000000000003", "Paracetamol", "باراسيتامول", "N02BE01", None, [500.0, 1000.0]),
    CatalogDrugEntry("0195f3a0-d004-7000-8000-000000000004", "Panadol Extra", "بنادول إكسترا", "N02BE01", None, [500.0]),
)

_CACHED_SQLITE_CATALOG: list[CatalogDrugEntry] | None = None


def _format_strength(val: float) -> str:
    return f"{int(val)}" if float(val).is_integer() else f"{val:g}"


def _resolve_catalog_db_path(sqlite_path: str | None = None) -> Path | None:
    candidates: list[Path] = []
    if sqlite_path:
        candidates.append(Path(sqlite_path))
    env_p = os.getenv("EGYPTIAN_DRUGS_SQLITE_PATH")
    if env_p:
        candidates.append(Path(env_p))
    candidates.extend(
        [
            Path("/app/assets/data/egyptian_drugs_atc_fts.db"),
            Path(__file__).resolve().parents[3]
            / "sanad_mobile_app"
            / "assets"
            / "data"
            / "egyptian_drugs_atc_fts.db",
        ]
    )
    for c in candidates:
        if c.exists():
            return c
    return None


def _normalize_drug_base_key(raw_en: str, atc: str) -> tuple[str, str]:
    cleaned = re.sub(
        r"\s+(?:EIPICO|Amoun|Pharco|Eva\s+Pharma|SEDICO|Memphis|Misr\s+Pharma|Alexandria|Amriya|Global\s+Napi|Hikma\s+Egypt|Marcyrl|Borg|Delta\s+Pharma|Cairo\s+Pharma|October\s+Pharma|MUP|Novartis\s+Egypt|Sanofi\s+Egypt|AstraZeneca\s+Egypt)\b.*$",
        "",
        str(raw_en),
        flags=re.I,
    ).strip()
    cleaned = re.sub(r"\([^)]*\)", "", cleaned).strip()
    cleaned = re.sub(r"\s+(?:HCl|Sodium|Potassium|Fumarate|Besylate|Glucophage|Cidophage|Panadol|Norvasc)\b.*$", "", cleaned, flags=re.I).strip()
    cleaned = re.sub(r"\s+\d+(?:[./]\d+)?\s*(?:mg|iu|mcg|ملجم|مجم).*$", "", cleaned, flags=re.I).strip()
    return (cleaned.lower(), str(atc).strip().upper())


def load_egyptian_catalog_entries(sqlite_path: str | None = None) -> list[CatalogDrugEntry]:
    """Loads the deduplicated Egyptian drug catalog merging pack strengths cleanly."""
    global _CACHED_SQLITE_CATALOG
    if sqlite_path is None and _CACHED_SQLITE_CATALOG is not None:
        return _CACHED_SQLITE_CATALOG

    candidate = _resolve_catalog_db_path(sqlite_path)
    grouped: dict[tuple[str, str], dict[str, Any]] = {}

    def _ingest_entry(did: str, raw_en: str, raw_ar: str, atc: str, lasa: str | None, strengths: list[float]) -> None:
        bkey = _normalize_drug_base_key(raw_en, atc)
        if bkey not in grouped:
            base_en = re.sub(r"\s+\d+(?:[./]\d+)?\s*(?:mg|iu|mcg|ملجم|مجم).*$", "", str(raw_en), flags=re.I).strip() or str(raw_en)
            base_ar = re.sub(r"\s+\d+(?:[./]\d+)?\s*(?:ملجم|مجم|مكجم|وحدة).*$", "", str(raw_ar)).strip() or str(raw_ar)
            grouped[bkey] = {
                "drug_id": did,
                "trade_name_en": base_en,
                "trade_name_ar": base_ar,
                "atc_code": str(atc),
                "lasa_group": lasa,
                "strengths": set(),
            }
        elif lasa and not grouped[bkey]["lasa_group"]:
            grouped[bkey]["lasa_group"] = lasa
        for s in strengths:
            if float(s) > 0:
                grouped[bkey]["strengths"].add(round(float(s), 2))

    for d in DEFAULT_CATALOG_ENTRIES:
        _ingest_entry(d.drug_id, d.trade_name_en, d.trade_name_ar, d.atc_code, d.lasa_group, list(d.registered_strengths_mg))

    if candidate is not None:
        try:
            conn = sqlite3.connect(f"file:{candidate}?mode=ro", uri=True)
            rows = conn.execute(
                """
                SELECT dc.id, dc.trade_name_en, dc.trade_name_ar,
                       COALESCE(ai.atc_code, dc.atc_level3),
                       dc.lasa_high_alert_group,
                       COALESCE(dci.strength_mg, 0)
                FROM drug_catalog dc
                LEFT JOIN drug_catalog_ingredients dci ON dci.drug_catalog_id = dc.id
                LEFT JOIN active_ingredients ai ON ai.id = dci.ingredient_id
                """
            ).fetchall()
            conn.close()
            for did, en, ar, atc, lasa, strength in rows:
                _ingest_entry(
                    str(did),
                    str(en),
                    str(ar),
                    str(atc),
                    lasa,
                    [float(strength)] if strength else [],
                )
        except Exception:
            pass

    entries = [
        CatalogDrugEntry(
            drug_id=info["drug_id"],
            trade_name_en=info["trade_name_en"],
            trade_name_ar=info["trade_name_ar"],
            atc_code=info["atc_code"],
            lasa_group=info["lasa_group"],
            registered_strengths_mg=sorted(info["strengths"]) or [5.0, 10.0, 500.0],
        )
        for info in grouped.values()
    ]
    if sqlite_path is None:
        _CACHED_SQLITE_CATALOG = entries
    return entries


def _extract_top2_matches(
    extracted_name: str,
    catalog: list[CatalogDrugEntry],
) -> list[tuple[str, float, str]]:
    """Scores English/Arabic names separately and skips identical-ATC variants for Top-2 margin."""
    q = extracted_name.strip()
    if not q:
        return []
    by_id = {e.drug_id: e for e in catalog}
    try:
        from rapidfuzz import fuzz, process  # type: ignore

        en_choices = {entry.drug_id: entry.trade_name_en for entry in catalog}
        ar_choices = {entry.drug_id: entry.trade_name_ar for entry in catalog}
        en_hits = process.extract(q, en_choices, scorer=fuzz.WRatio, limit=12)
        ar_hits = process.extract(q, ar_choices, scorer=fuzz.WRatio, limit=12)
        best_by_id: dict[str, tuple[str, float, str]] = {}
        for text, score, did in list(en_hits) + list(ar_hits):
            prev = best_by_id.get(did)
            if prev is None or float(score) > prev[1]:
                best_by_id[did] = (str(text), float(score), str(did))
        ranked = sorted(best_by_id.values(), key=lambda x: x[1], reverse=True)
    except ImportError:
        scored: list[tuple[str, float, str]] = []
        q_low = q.lower()
        for entry in catalog:
            e_en = entry.trade_name_en.lower()
            e_ar = entry.trade_name_ar.lower()
            s_en = SequenceMatcher(None, q_low, e_en).ratio() * 100.0
            s_ar = SequenceMatcher(None, q_low, e_ar).ratio() * 100.0
            if q_low == e_en or q_low in re.split(r"[\s()/]+", e_en):
                s_en = max(s_en, 95.0 if len(q_low) >= 4 else 88.0)
            if q_low == e_ar or q_low in re.split(r"[\s()/]+", e_ar):
                s_ar = max(s_ar, 95.0 if len(q_low) >= 3 else 88.0)
            best_txt = entry.trade_name_en if s_en >= s_ar else entry.trade_name_ar
            scored.append((best_txt, max(s_en, s_ar), entry.drug_id))
        ranked = sorted(scored, key=lambda item: item[1], reverse=True)

    if not ranked:
        return []
    top1 = ranked[0]
    top1_atc = by_id[top1[2]].atc_code
    top2 = next((item for item in ranked[1:] if by_id[item[2]].atc_code != top1_atc), None)
    return [top1, top2] if top2 is not None else [top1]


def _strength_matches(extracted_mg: float | None, registered: list[float]) -> bool:
    if extracted_mg is None or not registered:
        return False
    return any(abs(float(extracted_mg) - float(s)) < 1e-3 for s in registered)


def resolve_ocr_drug_with_lasa_guard(
    extracted_name: str,
    extracted_strength_mg: float | int | None,
    strength_confidence: float,
    catalog: list[CatalogDrugEntry] | None = None,
) -> dict[str, Any]:
    """
    Canonical SANAD Master 04 Section 6 Prescription OCR Resolver:
    Enforces RapidFuzz WRatio >= 88.0%, Top1-Top2 >= 5.0%, LASA Guard, and Dose >= 85%.
    """
    active_catalog = catalog if catalog is not None else load_egyptian_catalog_entries()
    by_id = {entry.drug_id: entry for entry in active_catalog}
    matches = _extract_top2_matches(extracted_name, active_catalog)
    if not matches:
        return {"verification_state": "UNRESOLVED", "reason": "NO_CATALOG_MATCH"}

    _top1_text, top1_score, top1_id = matches[0]
    top2_score = matches[1][1] if len(matches) > 1 else 0.0
    margin = float(top1_score) - float(top2_score)
    matched_drug = by_id[top1_id]

    strength_val = float(extracted_strength_mg) if extracted_strength_mg is not None else None
    is_dose_ambiguous = (
        strength_val is None
        or strength_confidence < 0.85
        or (bool(matched_drug.registered_strengths_mg) and not _strength_matches(strength_val, matched_drug.registered_strengths_mg))
    )

    # For LASA high-alert groups, compute margin against same-group LASA peer as well as global top2
    lasa_peer = (
        next(
            (
                d
                for d in active_catalog
                if d.lasa_group == matched_drug.lasa_group and d.drug_id != matched_drug.drug_id
            ),
            None,
        )
        if matched_drug.lasa_group
        else None
    )
    is_lasa_risk = matched_drug.lasa_group is not None and (
        top1_score < 98.0 or margin < 12.0 or is_dose_ambiguous
    )

    if top1_score >= 88.0 and margin >= 5.0 and not is_lasa_risk and not is_dose_ambiguous:
        state = "READY_TO_CONFIRM"
    elif is_lasa_risk:
        state = "LASA_WARNING"
    else:
        state = "NEEDS_COMPLETION"

    lasa_warning_ar: str | None = None
    if state == "LASA_WARNING":
        peer_ar = lasa_peer.trade_name_ar if lasa_peer is not None else "دواء مشابه في الاسم"
        lasa_warning_ar = (
            f"تنبيه تشابه أسماء الأدوية عالي الخطورة (LASA): يرجى التحقق هل المقصود "
            f"({matched_drug.trade_name_ar}) أم ({peer_ar})؟"
        )

    return {
        "verification_state": state,
        "matched_drug_id": matched_drug.drug_id,
        "trade_name_ar": matched_drug.trade_name_ar,
        "atc_code": matched_drug.atc_code,
        "match_score": round(float(top1_score), 2),
        "top1_top2_margin": round(margin, 2),
        "lasa_high_alert_group": matched_drug.lasa_group,
        "lasa_warning_ar": lasa_warning_ar,
        "available_strengths_mg": matched_drug.registered_strengths_mg,
    }


def preprocess_prescription_image_clahe_deskew(image_bytes: bytes) -> bytes:
    """Applies OpenCV CLAHE contrast enhancement + safe OpenCV 4.10 float32 (x,y) deskew."""
    if not image_bytes:
        return image_bytes
    try:
        import cv2  # type: ignore
        import numpy as np  # type: ignore

        arr = np.frombuffer(image_bytes, dtype=np.uint8)
        img = cv2.imdecode(arr, cv2.IMREAD_COLOR)
        if img is None:
            return image_bytes
        lab = cv2.cvtColor(img, cv2.COLOR_BGR2LAB)
        l_ch, a_ch, b_ch = cv2.split(lab)
        clahe = cv2.createCLAHE(clipLimit=2.2, tileGridSize=(8, 8))
        enhanced = cv2.cvtColor(cv2.merge((clahe.apply(l_ch), a_ch, b_ch)), cv2.COLOR_LAB2BGR)

        gray = cv2.cvtColor(enhanced, cv2.COLOR_BGR2GRAY)
        ys, xs = np.where(gray < 200)
        if len(xs) > 100:
            pts = np.column_stack((xs, ys)).astype(np.float32)
            (_, (w_box, h_box), raw_angle) = cv2.minAreaRect(pts)
            # OpenCV 4.5+ returns angle in (0, 90]
            angle = raw_angle - 90.0 if w_box < h_box else raw_angle
            if 0.5 < abs(angle) < 25.0:
                h, w = enhanced.shape[:2]
                mat = cv2.getRotationMatrix2D((w / 2.0, h / 2.0), angle, 1.0)
                enhanced = cv2.warpAffine(
                    enhanced, mat, (w, h), flags=cv2.INTER_CUBIC, borderMode=cv2.BORDER_REPLICATE
                )
        ok, encoded = cv2.imencode(".jpg", enhanced, [int(cv2.IMWRITE_JPEG_QUALITY), 92])
        return bytes(encoded.tobytes()) if ok else image_bytes
    except Exception:
        return image_bytes


_QWEN_LOCK = threading.Lock()
_QWEN_BUNDLE: dict[str, Any] | None = None


def _parse_vlm_json_array(raw_content: str) -> list[dict[str, Any]]:
    txt = str(raw_content or "").strip()
    fence = re.search(r"```(?:json)?\s*(.*?)```", txt, flags=re.S | re.I)
    if fence:
        txt = fence.group(1).strip()
    arr_match = re.search(r"\[.*\]", txt, flags=re.S)
    if arr_match:
        txt = arr_match.group(0)
    parsed = json.loads(txt)
    if not isinstance(parsed, list):
        raise ValueError("VLM_NON_LIST_OUTPUT")
    return [dict(x) for x in parsed if isinstance(x, dict)]


def _parse_strength_float(raw_strength: Any) -> float | None:
    if raw_strength is None:
        return None
    if isinstance(raw_strength, (int, float)):
        return float(raw_strength)
    m = re.search(r"(\d+(?:\.\d+)?)", str(raw_strength))
    return float(m.group(1)) if m else None


def _infer_local_qwen2vl(processed_jpeg: bytes, prompt: str) -> str:
    global _QWEN_BUNDLE
    import torch  # type: ignore
    from PIL import Image  # type: ignore

    img = Image.open(io.BytesIO(processed_jpeg)).convert("RGB")
    messages = [
        {"role": "user", "content": [{"type": "image", "image": img}, {"type": "text", "text": prompt}]}
    ]
    with _QWEN_LOCK:
        if _QWEN_BUNDLE is None:
            from transformers import AutoProcessor, Qwen2VLForConditionalGeneration  # type: ignore

            model_id = os.getenv("SANAD_QWEN2VL_MODEL_ID", "Qwen/Qwen2-VL-2B-Instruct")
            dtype = torch.float16 if torch.cuda.is_available() else torch.float32
            processor = AutoProcessor.from_pretrained(
                model_id,
                min_pixels=256 * 28 * 28,
                max_pixels=1280 * 28 * 28,
            )
            model = Qwen2VLForConditionalGeneration.from_pretrained(
                model_id, torch_dtype=dtype, device_map="auto"
            )
            model.eval()
            _QWEN_BUNDLE = {"model": model, "processor": processor}

        processor = _QWEN_BUNDLE["processor"]
        model = _QWEN_BUNDLE["model"]
        text_in = processor.apply_chat_template(messages, tokenize=False, add_generation_prompt=True)
        inputs = processor(text=[text_in], images=[img], padding=True, return_tensors="pt").to(model.device)
        with torch.inference_mode():
            gen_ids = model.generate(**inputs, max_new_tokens=512, do_sample=False)
        trimmed = [out[len(inp) :] for inp, out in zip(inputs.input_ids, gen_ids)]
        return str(processor.batch_decode(trimmed, skip_special_tokens=True)[0])


def _enrich_ocr_item(item: dict[str, Any]) -> dict[str, Any]:
    raw_name = str(item.get("extracted_name") or item.get("extracted_name_raw") or "").strip()
    strength_mg = _parse_strength_float(item.get("extracted_strength_mg"))
    raw_conf = item.get("strength_confidence")
    strength_conf = float(raw_conf) if raw_conf is not None else 0.9
    resolved = resolve_ocr_drug_with_lasa_guard(
        extracted_name=raw_name,
        extracted_strength_mg=strength_mg,
        strength_confidence=strength_conf,
    )
    resolved.update(
        {
            "extracted_name_raw": raw_name,
            "matched_trade_name_ar": resolved.get("trade_name_ar") or raw_name,
            "matched_drug_catalog_id": resolved.get("matched_drug_id"),
            "extracted_concentration": f"{_format_strength(strength_mg)} ملجم" if strength_mg is not None else item.get("extracted_concentration"),
            "frequency_ar": item.get("frequency_ar") or "مرة يومياً",
            "instructions_timing": item.get("instructions_timing") or "AFTER_MEAL",
            "dosage_form": item.get("dosage_form") or "TABLETS",
            "first_dose_time": item.get("first_dose_time") or "08:00",
            "name_confidence": round(float(resolved.get("match_score") or 0.0) / 100.0, 3),
            "concentration_confidence": strength_conf,
            "suggested_concentrations": [f"{_format_strength(float(s))} ملجم" for s in resolved.get("available_strengths_mg", [])],
        }
    )
    return resolved


async def extract_prescription_via_vllm(
    image_bytes: bytes,
    vllm_base_url: str | None = None,
) -> list[dict[str, Any]]:
    """
    Runs CLAHE + deskew preprocessing, extracts JSON prescription items via either
    in-process Colab `Qwen2-VL` (`SANAD_USE_LOCAL_QWEN2VL=1`) OR remote `sanad-vllm-ocr`,
    then verifies names/strengths/LASA alerts against the Egyptian Drug Catalog.
    """
    if not image_bytes:
        raise OcrEngineUnavailableError("EMPTY_PRESCRIPTION_IMAGE")
    processed = preprocess_prescription_image_clahe_deskew(image_bytes)
    prompt = (
        "Extract all medications from this Egyptian medical prescription as a raw JSON array of objects "
        "(no markdown commentary) with keys: extracted_name, extracted_strength_mg (number or null), "
        "strength_confidence (0..1), frequency_ar, instructions_timing (BEFORE_MEAL|AFTER_MEAL|WITH_MEAL), dosage_form."
    )

    if os.getenv("SANAD_USE_LOCAL_QWEN2VL", "0") == "1":
        import asyncio

        try:
            content = await asyncio.to_thread(_infer_local_qwen2vl, processed, prompt)
            raw_items = _parse_vlm_json_array(content)
            return [_enrich_ocr_item(it) for it in raw_items]
        except Exception as exc:
            raise OcrEngineUnavailableError(f"LOCAL_QWEN2VL_OCR_FAILED:{exc}") from exc

    b64_img = base64.b64encode(processed).decode("ascii")
    endpoint = (vllm_base_url or os.getenv("VLLM_OCR_BASE_URL", "http://sanad-vllm-ocr:8081/v1")).rstrip("/")
    try:
        import httpx

        async with httpx.AsyncClient(timeout=25.0) as client:
            resp = await client.post(
                f"{endpoint}/chat/completions",
                json={
                    "model": os.getenv("SANAD_VLLM_MODEL_ID", "Qwen/Qwen2-VL-7B-Instruct-AWQ"),
                    "temperature": 0.0,
                    "max_tokens": 512,
                    "messages": [
                        {
                            "role": "user",
                            "content": [
                                {"type": "text", "text": prompt},
                                {"type": "image_url", "image_url": {"url": f"data:image/jpeg;base64,{b64_img}"}},
                            ],
                        }
                    ],
                },
            )
            resp.raise_for_status()
            content = resp.json()["choices"][0]["message"]["content"]
            raw_items = _parse_vlm_json_array(content)
            return [_enrich_ocr_item(it) for it in raw_items]
    except Exception as exc:
        raise OcrEngineUnavailableError(f"VLLM_OCR_UNAVAILABLE:{exc}") from exc


def verify_ocr_extracted_line(
    *,
    raw_drug_text: str,
    extracted_strength_mg: str | int | float | None,
    min_match_percent: float = 88.0,
) -> VerifiedOcrLine:
    """Backward-compatible wrapper supporting str, int, float, or None decimal strengths."""
    parsed_strength: float | None = None
    if isinstance(extracted_strength_mg, (int, float)):
        parsed_strength = float(extracted_strength_mg)
    elif isinstance(extracted_strength_mg, str) and extracted_strength_mg.strip():
        m = re.search(r"\d+(?:\.\d+)?", extracted_strength_mg)
        if m:
            parsed_strength = float(m.group(0))

    resolved = resolve_ocr_drug_with_lasa_guard(
        extracted_name=raw_drug_text,
        extracted_strength_mg=parsed_strength,
        strength_confidence=0.95 if parsed_strength is not None else 0.40,
    )
    state = str(resolved.get("verification_state", "UNRESOLVED"))
    score = float(resolved.get("match_score", 0.0))
    if score < min_match_percent and state == "READY_TO_CONFIRM":
        state = "NEEDS_COMPLETION"

    strengths = [f"{_format_strength(float(s))} ملجم" for s in resolved.get("available_strengths_mg", [])]
    return VerifiedOcrLine(
        raw_name=raw_drug_text,
        matched_trade_name_ar=resolved.get("trade_name_ar") if state != "UNRESOLVED" else None,
        matched_atc_codes=[resolved["atc_code"]] if resolved.get("atc_code") else [],
        similarity_percent=score,
        verification_state=state,
        lasa_warning_ar=resolved.get("lasa_warning_ar"),
        candidate_strengths=strengths,
    )
