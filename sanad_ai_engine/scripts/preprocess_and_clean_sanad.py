"""
SANAD 280,000 Clean Benchmark Corpus Preprocessing & Stratified Template-Group Splitter (`SANAD Master 04`).

Enforces strict ML Best Practices:
1. Audits NULL / missing / malformed rows BEFORE transformation and logs exact counts.
2. Applies 10-stage `clean_arabic_medical_utterance` normalization while preserving word-aligned BIO tags
   (handling multi-token expansions such as `قرصين` -> `2 قرص` with `B-X -> [B-X, I-X]`).
3. Deduplicates near-identical utterances across the ENTIRE intent corpus via an inverted 4-gram
   shingle index (`Jaccard < 0.85` — zero rolling-window truncation!).
4. Performs Stratified Template-Group Split (`80% Train / 10% Val / 10% Test`) per intent by
   `template_group_id` BEFORE fitting any tokenizer/TF-IDF/label encoders — guaranteeing ZERO leakage.
"""

from __future__ import annotations

import csv
import hashlib
import json
from collections import defaultdict
from pathlib import Path
import sys
from typing import Any

AI_ROOT = Path(__file__).resolve().parents[1]
if str(AI_ROOT) not in sys.path:
    sys.path.insert(0, str(AI_ROOT))

from app.models.joint_marbert import BIO_SLOT_TAGS, CANONICAL_INTENTS  # noqa: E402
from app.preprocessing.arabic_medical_cleaner import clean_arabic_medical_utterance  # noqa: E402


def _char_shingles(text: str, k: int = 4) -> set[str]:
    padded = f" {text} "
    return {padded[i : i + k] for i in range(max(1, len(padded) - k + 1))}


def jaccard_similarity_sets(sa: set[str], sb: set[str]) -> float:
    if not sa or not sb:
        return 0.0
    return len(sa & sb) / float(len(sa | sb))


def jaccard_similarity(a: str, b: str) -> float:
    return jaccard_similarity_sets(_char_shingles(a), _char_shingles(b))


def _clean_and_align_bio(raw_text: str, raw_slots: Any) -> tuple[str, list[str]]:
    """Cleans raw utterance while keeping token-level BIO tags aligned across token expansions/contractions."""
    cleaned = clean_arabic_medical_utterance(raw_text)
    cleaned_tokens = cleaned.split()
    if raw_slots is None:
        return cleaned, ["O"] * len(cleaned_tokens)

    if isinstance(raw_slots, str):
        orig_slots = raw_slots.split()
    elif isinstance(raw_slots, list):
        orig_slots = [str(s) for s in raw_slots]
    else:
        return cleaned, ["O"] * len(cleaned_tokens)

    raw_tokens = raw_text.strip().split()
    if len(raw_tokens) != len(orig_slots):
        # Fallback proportional alignment if input annotation length already differed from raw tokens
        aligned = [s if s in BIO_SLOT_TAGS else "O" for s in orig_slots[: len(cleaned_tokens)]]
        if len(aligned) < len(cleaned_tokens):
            aligned.extend(["O"] * (len(cleaned_tokens) - len(aligned)))
        return cleaned, aligned

    # Clean each raw token individually to expand/preserve its BIO span faithfully
    word_aligned_slots: list[str] = []
    for tok, slot in zip(raw_tokens, orig_slots):
        clean_tok = clean_arabic_medical_utterance(tok)
        parts = clean_tok.split() if clean_tok else []
        valid_slot = slot if slot in BIO_SLOT_TAGS else "O"
        if not parts:
            continue
        word_aligned_slots.append(valid_slot)
        if len(parts) > 1:
            cont = f"I-{valid_slot[2:]}" if valid_slot.startswith(("B-", "I-")) else "O"
            cont = cont if cont in BIO_SLOT_TAGS else "O"
            word_aligned_slots.extend([cont] * (len(parts) - 1))

    # Handle multi-token contractions like "120 على 80" -> "120/80"
    if len(word_aligned_slots) > len(cleaned_tokens):
        word_aligned_slots = word_aligned_slots[: len(cleaned_tokens)]
    elif len(word_aligned_slots) < len(cleaned_tokens):
        word_aligned_slots.extend(["O"] * (len(cleaned_tokens) - len(word_aligned_slots)))
    return cleaned, word_aligned_slots


def audit_and_split_corpus(
    rows: list[dict[str, Any]],
    dedup_threshold: float = 0.85,
) -> dict[str, Any]:
    """Audits missing/null rows, normalizes with BIO alignment, full-set deduplicates, and group-splits 80/10/10."""
    null_target_count = 0
    malformed_count = 0
    valid_rows: list[dict[str, Any]] = []

    for r in rows:
        raw_text = (r.get("utterance") or "").strip()
        intent = (r.get("intent") or "").strip()
        if not intent:
            null_target_count += 1
            continue
        if not raw_text or intent not in CANONICAL_INTENTS:
            malformed_count += 1
            continue

        cleaned, slot_list = _clean_and_align_bio(raw_text, r.get("bio_slots"))
        valid_rows.append(
            {
                "utterance_raw": raw_text,
                "utterance_clean": cleaned,
                "dialect": r.get("dialect") or "ar_EG",
                "intent": intent,
                "bio_slots": slot_list,
                "template_group_id": str(
                    r.get("template_group_id")
                    or f"grp_{hashlib.md5(cleaned[:12].encode('utf-8')).hexdigest()[:8]}"
                ),
            }
        )

    # Full-corpus near-duplicate pruning per intent via inverted shingle index (no 40-item window limit!)
    deduped: list[dict[str, Any]] = []
    shingles_by_intent: dict[str, list[set[str]]] = defaultdict(list)
    inv_index_by_intent: dict[str, dict[str, list[int]]] = defaultdict(lambda: defaultdict(list))
    duplicates_removed = 0

    for item in valid_rows:
        intent = item["intent"]
        sh = _char_shingles(item["utterance_clean"])
        inv = inv_index_by_intent[intent]
        seen_shingles = shingles_by_intent[intent]

        # Collect candidate indices sharing at least one shingle
        cand_counts: dict[int, int] = defaultdict(int)
        for gram in sh:
            for idx in inv.get(gram, ()):
                cand_counts[idx] += 1

        is_dup = False
        min_overlap = max(1, int(dedup_threshold * len(sh) * 0.5))
        for idx, shared_n in cand_counts.items():
            if shared_n >= min_overlap and jaccard_similarity_sets(sh, seen_shingles[idx]) >= dedup_threshold:
                is_dup = True
                break

        if is_dup:
            duplicates_removed += 1
            continue

        new_idx = len(seen_shingles)
        seen_shingles.append(sh)
        for gram in sh:
            inv[gram].append(new_idx)
        deduped.append(item)

    # Stratified Group Split (`80% Train / 10% Val / 10% Test`) per intent by `template_group_id`
    groups_by_intent: dict[str, dict[str, list[dict[str, Any]]]] = defaultdict(lambda: defaultdict(list))
    for item in deduped:
        groups_by_intent[item["intent"]][item["template_group_id"]].append(item)

    train: list[dict[str, Any]] = []
    val: list[dict[str, Any]] = []
    test: list[dict[str, Any]] = []
    global_group_split: dict[str, str] = {}

    for _intent, grp_map in sorted(groups_by_intent.items()):
        sorted_gids = sorted(
            grp_map.keys(),
            key=lambda gid: hashlib.sha256(gid.encode("utf-8")).hexdigest(),
        )
        for pos, gid in enumerate(sorted_gids):
            if gid not in global_group_split:
                mod = pos % 10
                if mod < 8:
                    global_group_split[gid] = "train"
                elif mod == 8:
                    global_group_split[gid] = "val"
                else:
                    global_group_split[gid] = "test"
            target_split = global_group_split[gid]
            if target_split == "train":
                train.extend(grp_map[gid])
            elif target_split == "val":
                val.extend(grp_map[gid])
            else:
                test.extend(grp_map[gid])

    train_groups = {r["template_group_id"] for r in train}
    val_groups = {r["template_group_id"] for r in val}
    test_groups = {r["template_group_id"] for r in test}
    assert train_groups.isdisjoint(test_groups), "FATAL_DATA_LEAKAGE: Overlapping train/test template_group_id!"
    assert train_groups.isdisjoint(val_groups), "FATAL_DATA_LEAKAGE: Overlapping train/val template_group_id!"

    return {
        "audit": {
            "total_input_rows": len(rows),
            "null_target_dropped": null_target_count,
            "malformed_dropped": malformed_count,
            "duplicates_removed": duplicates_removed,
            "clean_retained_rows": len(deduped),
            "train_rows": len(train),
            "val_rows": len(val),
            "test_rows": len(test),
            "zero_template_group_leakage": True,
        },
        "splits": {"train": train, "val": val, "test": test},
    }


def load_csv_corpus(csv_path: Path) -> list[dict[str, Any]]:
    with csv_path.open("r", encoding="utf-8") as f:
        return list(csv.DictReader(f))


if __name__ == "__main__":
    sample_corpus = [
        {"utterance": "يا سند أنا خدت برشامة الضغط ٥ ملجم خلاص", "dialect": "ar_EG", "intent": "CONFIRM_MEDICATION_TAKEN", "template_group_id": "tpl_confirm_01"},
        {"utterance": "سجل قراءة السكر ١٢٥ صائم", "dialect": "ar_EG", "intent": "LOG_VITAL_READING", "template_group_id": "tpl_vital_02"},
        {"utterance": "الحقوني قلبي واجعني أوي", "dialect": "ar_EG", "intent": "TRIGGER_EMERGENCY_SOS", "template_group_id": "tpl_sos_03"},
        {"utterance": "ما هو موعد جرعة كونكور القادمة؟", "dialect": "ar_MSA", "intent": "QUERY_MEDICATION_SCHEDULE", "template_group_id": "tpl_sched_04"},
    ]
    report = audit_and_split_corpus(sample_corpus)
    print(json.dumps(report["audit"], ensure_ascii=False, indent=2))
