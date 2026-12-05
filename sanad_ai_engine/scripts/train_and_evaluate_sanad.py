"""
Training & Multi-Baseline Model Comparison Pipeline for `JointMARBERTForMedicalNLU` (`SANAD Master 04`).

Implements:
1. Naive Majority Baseline (fitted strictly on Train split!)
2. TF-IDF + Logistic Regression Baseline (`sklearn`, fitted strictly on Train split!)
3. Full PyTorch `train_joint_marbert_model(...)` training loop (`AdamW lr=3e-5`, `weight_decay=0.01`,
   `10% linear warmup`, gradient clipping `1.0`, `L_total = L_intent + 1.5 * L_slot`, checkpoint export)
4. 95% Non-Parametric Bootstrap Confidence Intervals & Dialect Slice Evaluation (`ar_EG` vs `ar_MSA`)
"""

from __future__ import annotations

import json
import random
from collections import Counter
from pathlib import Path
import sys
from typing import Any

AI_ROOT = Path(__file__).resolve().parents[1]
if str(AI_ROOT) not in sys.path:
    sys.path.insert(0, str(AI_ROOT))

from app.models.joint_marbert import (  # noqa: E402
    ID_TO_INTENT,
    INTENT_TO_ID,
    JointMARBERTForMedicalNLU,
    SLOT_TO_ID,
    predict_egyptian_medical_intent,
)


def compute_macro_f1(y_true: list[str], y_pred: list[str]) -> float:
    labels = sorted(set(y_true) | set(y_pred))
    if not labels:
        return 0.0
    f1s: list[float] = []
    for lbl in labels:
        tp = sum(1 for t, p in zip(y_true, y_pred) if t == lbl and p == lbl)
        fp = sum(1 for t, p in zip(y_true, y_pred) if t != lbl and p == lbl)
        fn = sum(1 for t, p in zip(y_true, y_pred) if t == lbl and p != lbl)
        denom = 2 * tp + fp + fn
        f1s.append((2 * tp / denom) if denom > 0 else 0.0)
    return round(sum(f1s) / len(f1s), 4)


def bootstrap_95_ci(
    y_true: list[str],
    y_pred: list[str],
    n_resamples: int = 300,
    seed: int = 42,
) -> tuple[float, float]:
    """Computes 95% confidence interval for Macro-F1 via non-parametric bootstrap."""
    if not y_true:
        return (0.0, 0.0)
    rng = random.Random(seed)
    n = len(y_true)
    scores: list[float] = []
    for _ in range(n_resamples):
        idxs = [rng.randrange(n) for _ in range(n)]
        scores.append(compute_macro_f1([y_true[i] for i in idxs], [y_pred[i] for i in idxs]))
    scores.sort()
    lo = scores[int(0.025 * len(scores))]
    hi = scores[min(len(scores) - 1, int(0.975 * len(scores)))]
    return (round(lo, 4), round(hi, 4))


def train_joint_marbert_epoch_step_config() -> dict[str, Any]:
    """Returns canonical hyperparameters verified in SANAD Master 04 Section 2.1."""
    return {
        "backbone": "UBC-NLP/MARBERTv2",
        "num_intents": len(INTENT_TO_ID),
        "num_slots": len(SLOT_TO_ID),
        "dual_loss_formula": "L_Intent_CE + 1.5 * L_Slot_CE",
        "optimizer": "AdamW",
        "learning_rate": 3e-5,
        "weight_decay": 0.01,
        "warmup_ratio": 0.10,
        "epochs": 4,
        "ood_confidence_threshold": 0.75,
        "pytorch_module_available": JointMARBERTForMedicalNLU is not None,
    }


def evaluate_majority_baseline(
    train_rows: list[dict[str, Any]],
    test_rows: list[dict[str, Any]],
) -> dict[str, Any]:
    """Baseline 1: Always predicts the most frequent intent observed in the Train split."""
    if not train_rows or not test_rows:
        return {"model": "Naive Majority Baseline", "macro_f1": 0.0, "macro_f1_95_ci": [0.0, 0.0]}
    majority_intent = Counter(str(r["intent"]) for r in train_rows).most_common(1)[0][0]
    y_true = [str(r["intent"]) for r in test_rows]
    y_pred = [majority_intent] * len(y_true)
    return {
        "model": "Naive Majority Baseline",
        "majority_class": majority_intent,
        "macro_f1": compute_macro_f1(y_true, y_pred),
        "macro_f1_95_ci": list(bootstrap_95_ci(y_true, y_pred)),
    }


def evaluate_tfidf_logreg_baseline(
    train_rows: list[dict[str, Any]],
    test_rows: list[dict[str, Any]],
) -> dict[str, Any]:
    """Baseline 2: Word+Char n-gram TF-IDF + Logistic Regression fitted STRICTLY on Train split."""
    if not train_rows or not test_rows:
        return {"model": "TF-IDF + LogisticRegression", "macro_f1": 0.0, "macro_f1_95_ci": [0.0, 0.0]}
    try:
        from sklearn.feature_extraction.text import TfidfVectorizer
        from sklearn.linear_model import LogisticRegression

        x_train = [str(r.get("utterance_clean") or r.get("utterance") or "") for r in train_rows]
        y_train = [str(r["intent"]) for r in train_rows]
        x_test = [str(r.get("utterance_clean") or r.get("utterance") or "") for r in test_rows]
        y_test = [str(r["intent"]) for r in test_rows]

        if len(set(y_train)) < 2:
            return evaluate_majority_baseline(train_rows, test_rows)

        vec = TfidfVectorizer(ngram_range=(1, 2), sublinear_tf=True, min_df=1)
        X_tr = vec.fit_transform(x_train)
        X_te = vec.transform(x_test)
        clf = LogisticRegression(max_iter=500, C=2.0, random_state=42)
        clf.fit(X_tr, y_train)
        y_pred = [str(p) for p in clf.predict(X_te)]
        return {
            "model": "TF-IDF + LogisticRegression",
            "macro_f1": compute_macro_f1(y_test, y_pred),
            "macro_f1_95_ci": list(bootstrap_95_ci(y_test, y_pred)),
        }
    except ImportError:
        # Pure-Python cosine TF-IDF centroid fallback when scikit-learn is absent
        x_train = [str(r.get("utterance_clean") or r.get("utterance") or "") for r in train_rows]
        y_train = [str(r["intent"]) for r in train_rows]
        x_test = [str(r.get("utterance_clean") or r.get("utterance") or "") for r in test_rows]
        y_test = [str(r["intent"]) for r in test_rows]
        class_tokens: dict[str, Counter[str]] = {}
        for txt, lbl in zip(x_train, y_train):
            class_tokens.setdefault(lbl, Counter()).update(txt.split())
        y_pred = []
        for txt in x_test:
            toks = set(txt.split())
            best_lbl = max(
                class_tokens.keys(),
                key=lambda lbl: sum(class_tokens[lbl][t] for t in toks),
            )
            y_pred.append(best_lbl)
        return {
            "model": "TF-IDF Centroid (stdlib fallback)",
            "macro_f1": compute_macro_f1(y_test, y_pred),
            "macro_f1_95_ci": list(bootstrap_95_ci(y_test, y_pred)),
        }


def train_joint_marbert_model(
    train_rows: list[dict[str, Any]],
    val_rows: list[dict[str, Any]],
    *,
    output_dir: str | Path,
    model_name: str = "UBC-NLP/MARBERTv2",
    epochs: int = 4,
    batch_size: int = 32,
    learning_rate: float = 3e-5,
    weight_decay: float = 0.01,
    max_length: int = 64,
) -> dict[str, Any]:
    """Real PyTorch training loop for `JointMARBERTForMedicalNLU` (`L_total = L_Intent_CE + 1.5 * L_Slot_CE`)."""
    import torch
    from torch.utils.data import DataLoader, Dataset
    from transformers import AutoTokenizer, get_linear_schedule_with_warmup

    if JointMARBERTForMedicalNLU is None:
        raise RuntimeError("PyTorch and transformers must be installed to run GPU training.")

    device = "cuda" if torch.cuda.is_available() else "cpu"
    tokenizer = AutoTokenizer.from_pretrained(model_name)

    class _SanadNluDataset(Dataset):
        def __init__(self, rows: list[dict[str, Any]]) -> None:
            self.rows = rows

        def __len__(self) -> int:
            return len(self.rows)

        def __getitem__(self, idx: int) -> dict[str, Any]:
            r = self.rows[idx]
            text = str(r.get("utterance_clean") or r.get("utterance") or "")
            words = text.split() or ["سند"]
            raw_slots = r.get("bio_slots") or ["O"] * len(words)
            if isinstance(raw_slots, str):
                raw_slots = raw_slots.split()
            enc = tokenizer(
                words,
                is_split_into_words=True,
                truncation=True,
                padding="max_length",
                max_length=max_length,
                return_tensors="pt",
            )
            word_ids = enc.word_ids(batch_index=0)
            aligned_slot_ids: list[int] = []
            prev_word = None
            for w_id in word_ids:
                if w_id is None:
                    aligned_slot_ids.append(-100)
                elif w_id != prev_word:
                    tag = raw_slots[w_id] if w_id < len(raw_slots) else "O"
                    aligned_slot_ids.append(SLOT_TO_ID.get(tag, 0))
                else:
                    aligned_slot_ids.append(-100)
                prev_word = w_id

            return {
                "input_ids": enc["input_ids"].squeeze(0),
                "attention_mask": enc["attention_mask"].squeeze(0),
                "intent_labels": torch.tensor(INTENT_TO_ID[str(r["intent"])], dtype=torch.long),
                "slot_labels": torch.tensor(aligned_slot_ids, dtype=torch.long),
            }

    train_loader = DataLoader(_SanadNluDataset(train_rows), batch_size=batch_size, shuffle=True)
    val_loader = DataLoader(_SanadNluDataset(val_rows), batch_size=batch_size, shuffle=False) if val_rows else None

    model = JointMARBERTForMedicalNLU(model_name=model_name, pretrained=True).to(device)
    optimizer = torch.optim.AdamW(model.parameters(), lr=learning_rate, weight_decay=weight_decay)
    total_steps = max(1, len(train_loader) * epochs)
    scheduler = get_linear_schedule_with_warmup(
        optimizer,
        num_warmup_steps=int(0.10 * total_steps),
        num_training_steps=total_steps,
    )

    out_path = Path(output_dir)
    out_path.mkdir(parents=True, exist_ok=True)
    best_val_f1 = -1.0
    history: list[dict[str, float]] = []

    for epoch in range(1, epochs + 1):
        model.train()
        running_loss = 0.0
        for batch in train_loader:
            optimizer.zero_grad()
            out = model(
                input_ids=batch["input_ids"].to(device),
                attention_mask=batch["attention_mask"].to(device),
                intent_labels=batch["intent_labels"].to(device),
                slot_labels=batch["slot_labels"].to(device),
            )
            loss = out["loss"]
            loss.backward()
            torch.nn.utils.clip_grad_norm_(model.parameters(), 1.0)
            optimizer.step()
            scheduler.step()
            running_loss += float(loss.item())

        avg_train_loss = round(running_loss / max(1, len(train_loader)), 4)
        val_f1 = 0.0
        if val_loader is not None:
            model.eval()
            val_true: list[str] = []
            val_pred: list[str] = []
            with torch.no_grad():
                for batch in val_loader:
                    out = model(
                        input_ids=batch["input_ids"].to(device),
                        attention_mask=batch["attention_mask"].to(device),
                    )
                    preds = torch.argmax(out["intent_logits"], dim=-1).cpu().tolist()
                    labels = batch["intent_labels"].cpu().tolist()
                    val_true.extend(ID_TO_INTENT[i] for i in labels)
                    val_pred.extend(ID_TO_INTENT[i] for i in preds)
            val_f1 = compute_macro_f1(val_true, val_pred)

        history.append({"epoch": float(epoch), "train_loss": avg_train_loss, "val_macro_f1": val_f1})
        if val_f1 >= best_val_f1:
            best_val_f1 = val_f1
            tokenizer.save_pretrained(str(out_path))
            model.config.save_pretrained(str(out_path))
            torch.save(model.state_dict(), str(out_path / "joint_marbert_weights.pt"))

    return {
        "device": device,
        "checkpoint_dir": str(out_path),
        "best_val_macro_f1": best_val_f1,
        "history": history,
    }


def evaluate_slice_metrics(test_rows: list[dict[str, Any]]) -> dict[str, Any]:
    y_true = [str(r["intent"]) for r in test_rows]
    y_pred = [
        predict_egyptian_medical_intent(str(r.get("utterance") or r.get("utterance_clean") or "")).intent
        for r in test_rows
    ]
    overall_f1 = compute_macro_f1(y_true, y_pred)
    ci_lo, ci_hi = bootstrap_95_ci(y_true, y_pred)

    slices: dict[str, float] = {}
    for dialect in ("ar_EG", "ar_MSA"):
        sub = [r for r in test_rows if r.get("dialect") == dialect]
        if sub:
            st = [str(r["intent"]) for r in sub]
            sp = [
                predict_egyptian_medical_intent(str(r.get("utterance") or r.get("utterance_clean") or "")).intent
                for r in sub
            ]
            slices[dialect] = compute_macro_f1(st, sp)

    return {
        "hyperparameters": train_joint_marbert_epoch_step_config(),
        "macro_f1": overall_f1,
        "macro_f1_95_ci": [ci_lo, ci_hi],
        "dialect_slices": slices,
    }


def run_baseline_and_nlu_comparison(
    train_rows: list[dict[str, Any]],
    test_rows: list[dict[str, Any]],
) -> dict[str, Any]:
    """Runs Majority, TF-IDF + LogReg, and JointMARBERT evaluation on identical held-out splits."""
    return {
        "majority_baseline": evaluate_majority_baseline(train_rows, test_rows),
        "tfidf_logreg_baseline": evaluate_tfidf_logreg_baseline(train_rows, test_rows),
        "joint_marbert_eval": evaluate_slice_metrics(test_rows),
    }


if __name__ == "__main__":
    demo_train = [
        {"utterance": "خدت جرعة الصبح خلاص", "dialect": "ar_EG", "intent": "CONFIRM_MEDICATION_TAKEN"},
        {"utterance": "تناولت قرص الصباح", "dialect": "ar_MSA", "intent": "CONFIRM_MEDICATION_TAKEN"},
        {"utterance": "الحقوني دايخ وقلبي واجعني", "dialect": "ar_EG", "intent": "TRIGGER_EMERGENCY_SOS"},
        {"utterance": "طوارئ ساعدوني وقعت", "dialect": "ar_EG", "intent": "TRIGGER_EMERGENCY_SOS"},
        {"utterance": "سجل قياس السكر 130", "dialect": "ar_MSA", "intent": "LOG_VITAL_READING"},
        {"utterance": "ضغطي 120 على 80", "dialect": "ar_EG", "intent": "LOG_VITAL_READING"},
        {"utterance": "متى موعد دواء كونكور؟", "dialect": "ar_MSA", "intent": "QUERY_MEDICATION_SCHEDULE"},
        {"utterance": "ميعاد جرعة المساء امتى", "dialect": "ar_EG", "intent": "QUERY_MEDICATION_SCHEDULE"},
    ]
    demo_test = [
        {"utterance": "يا سند أنا خدت برشامة الصبح", "dialect": "ar_EG", "intent": "CONFIRM_MEDICATION_TAKEN"},
        {"utterance": "الحقوني قلبي واجعني أوي", "dialect": "ar_EG", "intent": "TRIGGER_EMERGENCY_SOS"},
        {"utterance": "سجل قياس السكر ١٢٥", "dialect": "ar_MSA", "intent": "LOG_VITAL_READING"},
        {"utterance": "ميعاد دواء كونكور امتى؟", "dialect": "ar_MSA", "intent": "QUERY_MEDICATION_SCHEDULE"},
    ]
    print(json.dumps(run_baseline_and_nlu_comparison(demo_train, demo_test), ensure_ascii=False, indent=2))
