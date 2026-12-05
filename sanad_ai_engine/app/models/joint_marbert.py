"""JointMARBERT (`UBC-NLP/MARBERTv2`) Dual-Head PyTorch Architecture + All 14 Intents & 19 BIO Slots (`SANAD_05`)."""

from __future__ import annotations

import os
import re
import threading
from dataclasses import dataclass
from typing import Any

from app.preprocessing.arabic_medical_cleaner import clean_arabic_medical_utterance


OOD_CONFIDENCE_THRESHOLD: float = 0.75

CANONICAL_INTENTS: tuple[str, ...] = (
    "QUERY_MEDICATION_SCHEDULE",
    "CONFIRM_MEDICATION_TAKEN",
    "SNOOZE_MEDICATION_REMINDER",
    "ADD_NEW_MEDICATION",
    "CHECK_MEDICATION_STOCK",
    "LOG_VITAL_READING",
    "QUERY_HEALTH_SUMMARY",
    "TRIGGER_EMERGENCY_SOS",
    "CALL_CAREGIVER_OR_DOCTOR",
    "SEND_HEALTHCARE_MESSAGE",
    "BOOK_DOCTOR_APPOINTMENT",
    "SCAN_PRESCRIPTION_OCR",
    "DAILY_WELLNESS_CHECKIN",
    "OUT_OF_DOMAIN_REDIRECT",
)

# Exact 19 BIO Slot Tagging Schema from SANAD Master 04 Section 3
BIO_SLOT_TAGS: tuple[str, ...] = (
    "O",
    "B-DRUG",
    "I-DRUG",
    "B-FORM",
    "I-FORM",
    "B-DOSE",
    "I-DOSE",
    "B-TIME",
    "I-TIME",
    "B-VITAL",
    "I-VITAL",
    "B-VAL",
    "I-VAL",
    "B-DOC",
    "I-DOC",
    "B-SYMPTOM",
    "I-SYMPTOM",
    "B-QTY",
    "I-QTY",
)

INTENT_TO_ID: dict[str, int] = {intent: idx for idx, intent in enumerate(CANONICAL_INTENTS)}
ID_TO_INTENT: dict[int, str] = {idx: intent for idx, intent in enumerate(CANONICAL_INTENTS)}
SLOT_TO_ID: dict[str, int] = {slot: idx for idx, slot in enumerate(BIO_SLOT_TAGS)}
ID_TO_SLOT: dict[int, str] = {idx: slot for idx, slot in enumerate(BIO_SLOT_TAGS)}


try:
    import torch
    import torch.nn as nn
    from transformers import AutoConfig, AutoModel, AutoTokenizer

    class JointMARBERTForMedicalNLU(nn.Module):
        """
        Dual-Head Medical NLU Model built on `UBC-NLP/MARBERTv2`:
        Classifies 14 Intents and extracts 19 BIO Slots in a single forward pass (~28ms on L4 FP16).
        Dual Loss: L_total = L_Intent_CE + 1.5 * L_Slot_CE
        """

        def __init__(
            self,
            model_name: str = "UBC-NLP/MARBERTv2",
            num_intents: int = 14,
            num_slots: int = 19,
            dropout: float = 0.15,
            pretrained: bool = True,
            from_config_only: bool = False,
        ) -> None:
            super().__init__()
            if from_config_only:
                self.config = AutoConfig.from_pretrained(model_name)
                self.encoder = AutoModel.from_config(self.config)
            elif pretrained:
                self.config = AutoConfig.from_pretrained(model_name)
                self.encoder = AutoModel.from_pretrained(model_name, config=self.config)
            else:
                from transformers import BertConfig, BertModel

                self.config = BertConfig(vocab_size=100000, hidden_size=768, num_hidden_layers=12, num_attention_heads=12)
                self.encoder = BertModel(self.config)

            hidden = self.config.hidden_size
            self.dropout = nn.Dropout(dropout)
            self.intent_classifier = nn.Linear(hidden, num_intents)
            self.slot_classifier = nn.Linear(hidden, num_slots)

        def forward(
            self,
            input_ids: torch.Tensor,
            attention_mask: torch.Tensor,
            intent_labels: torch.Tensor | None = None,
            slot_labels: torch.Tensor | None = None,
        ) -> dict[str, torch.Tensor]:
            outputs = self.encoder(input_ids=input_ids, attention_mask=attention_mask)
            sequence_output = self.dropout(outputs.last_hidden_state)
            pooled_cls = self.dropout(outputs.last_hidden_state[:, 0, :])

            intent_logits = self.intent_classifier(pooled_cls)
            slot_logits = self.slot_classifier(sequence_output)

            result: dict[str, torch.Tensor] = {
                "intent_logits": intent_logits,
                "slot_logits": slot_logits,
            }
            if intent_labels is not None and slot_labels is not None:
                intent_loss = nn.CrossEntropyLoss()(intent_logits, intent_labels)
                slot_loss = nn.CrossEntropyLoss(ignore_index=-100)(
                    slot_logits.view(-1, slot_logits.shape[-1]),
                    slot_labels.view(-1),
                )
                result["loss"] = intent_loss + 1.5 * slot_loss
            return result

except ImportError:  # pragma: no cover - stdlib fallback when PyTorch/Transformers are absent
    JointMARBERTForMedicalNLU = None  # type: ignore[assignment,misc]
    AutoTokenizer = None  # type: ignore[assignment,misc]
    torch = None  # type: ignore[assignment]


@dataclass(frozen=True)
class JointNluPrediction:
    normalized_text: str
    intent: str
    confidence: float
    slots: dict[str, str]
    bio_tags: list[tuple[str, str]]
    spoken_reply_ar: str
    inference_backend: str = "deterministic_safety_gate"


_CKPT_LOAD_LOCK = threading.Lock()
_LOADED_CHECKPOINT_BUNDLE: dict[str, Any] | None = None


def _try_load_checkpoint_bundle() -> dict[str, Any] | None:
    global _LOADED_CHECKPOINT_BUNDLE
    if _LOADED_CHECKPOINT_BUNDLE is not None:
        return _LOADED_CHECKPOINT_BUNDLE

    ckpt_dir = os.getenv("SANAD_MARBERT_CHECKPOINT_DIR", "").strip()
    if not ckpt_dir or JointMARBERTForMedicalNLU is None or not os.path.isdir(ckpt_dir):
        return None

    with _CKPT_LOAD_LOCK:
        if _LOADED_CHECKPOINT_BUNDLE is not None:
            return _LOADED_CHECKPOINT_BUNDLE
        device = "cuda" if torch.cuda.is_available() else "cpu"
        tokenizer = AutoTokenizer.from_pretrained(ckpt_dir)
        weights_path = os.path.join(ckpt_dir, "joint_marbert_weights.pt")
        has_hf_weights = any(
            os.path.exists(os.path.join(ckpt_dir, f)) for f in ("model.safetensors", "pytorch_model.bin")
        )
        model = JointMARBERTForMedicalNLU(
            model_name=ckpt_dir,
            pretrained=has_hf_weights,
            from_config_only=not has_hf_weights,
        )
        if os.path.exists(weights_path):
            try:
                state = torch.load(weights_path, map_location=device, weights_only=True)
            except TypeError:
                state = torch.load(weights_path, map_location=device)
            model.load_state_dict(state)
        model.to(device)
        if device == "cuda":
            model.half()
        model.eval()
        _LOADED_CHECKPOINT_BUNDLE = {"model": model, "tokenizer": tokenizer, "device": device}
        return _LOADED_CHECKPOINT_BUNDLE


def _normalize_extracted_vital_slots(slots: dict[str, str], cleaned: str) -> dict[str, str]:
    """Aligns PyTorch BIO slot keys (`vital`, `val`) with canonical API slot keys (`vital_type`, `systolic`, `diastolic`, `value_mg_dl`)."""
    out = dict(slots)
    raw_val = out.get("val", "")
    bp_m = re.search(r"(\d{2,3})/(\d{2,3})", raw_val or cleaned)
    vital_text = out.get("vital", "")
    if bp_m and ("ضغط" in vital_text or "ضغط" in cleaned or "/" in raw_val):
        out["vital_type"] = "BLOOD_PRESSURE"
        out["systolic"] = bp_m.group(1)
        out["diastolic"] = bp_m.group(2)
    elif "سكر" in vital_text or "سكر" in cleaned:
        m = re.search(r"\d+", raw_val or cleaned)
        if m:
            out["vital_type"] = "BLOOD_GLUCOSE"
            out["value_mg_dl"] = m.group(0)
    return out


def _build_spoken_reply(
    intent: str,
    slots: dict[str, str],
    *,
    patient_name_ar: str | None = None,
) -> str:
    greet = f"يا {patient_name_ar}" if patient_name_ar else "يا فندم"
    replies = {
        "TRIGGER_EMERGENCY_SOS": f"سلامتك {greet}، جاري فتح استغاثة الطوارئ وإبلاغ الإسعاف ومرافقك فوراً.",
        "CONFIRM_MEDICATION_TAKEN": "تم تأكيد تناول جرعتك في الجدول الزمني بالصحة والعافية.",
        "SNOOZE_MEDICATION_REMINDER": f"حاضر {greet}، تم تأجيل التذكير لمدة خمس عشرة دقيقة.",
        "QUERY_MEDICATION_SCHEDULE": "سأعرض لك جدول مواعيد أدويتك المحدثة لليوم الآن.",
        "CHECK_MEDICATION_STOCK": "جاري مراجعة رصيد أدويتك المتبقية في المنزل وتنبيهك بأي دواء قارب على الانتهاء.",
        "QUERY_HEALTH_SUMMARY": "جاري عرض ملخص مؤشر الاستقرار الصحي وقراءاتك الحيوية الأخيرة.",
        "CALL_CAREGIVER_OR_DOCTOR": "جاري فتح الاتصال المباشر بدائرة الرعاية الصحية الآن.",
        "SEND_HEALTHCARE_MESSAGE": "تم فتح رسائل الرعاية الصحية لإرسال رسالتك إلى الطبيب أو المرافق.",
        "BOOK_DOCTOR_APPOINTMENT": "جاري فتح شاشة حجز موعد المتابعة مع طبيبك المعالج.",
        "SCAN_PRESCRIPTION_OCR": "جاري فتح الكاميرا لتصوير الروشتة وتحليل الأدوية بأمان.",
        "ADD_NEW_MEDICATION": "جاري فتح شاشة إضافة دواء جديد مع فحص التعارضات الدوائية.",
        "DAILY_WELLNESS_CHECKIN": f"الحمد لله على سلامتك {greet}، تم تسجيل اطمئنانك اليومي بنجاح.",
    }
    if intent == "LOG_VITAL_READING":
        if slots.get("vital_type") == "BLOOD_PRESSURE":
            return f"تم تسجيل قياس الضغط ({slots.get('systolic')}/{slots.get('diastolic')}) بنجاح."
        if slots.get("value_mg_dl"):
            return f"تم تسجيل قراءة السكر ({slots['value_mg_dl']} مجم/ديسيلتر) في سجلك الصحي."
        return "تم تسجيل القياس الحيوي الجديد في سجلك الصحي."
    return replies.get(
        intent,
        "يمكنني مساعدتك في مواعيد أدويتك أو قياساتك أو توصيلك بطبيبك ومرافقك عبر رسائل سند.",
    )


def _is_true_emergency_utterance(cleaned: str) -> bool:
    """Guards the hard emergency reflex against negations (`مش دايخ`) and routine clinic appointments (`موعد دكتور قلبي`)."""
    if any(k in cleaned for k in ("الحقوني", "اسعاف", "طوارئ", "نجده", "وقعت", "اغماء", "مش قادر اتنفس")):
        return True

    # Word-boundary negation check prevents substring hits like `لا` inside `حالا` or `علاج`
    if re.search(r"(?<![\u0621-\u064A])(?:مش|لا|مفيش|بدون|مافيش|كويس|بخير)(?![\u0621-\u064A])", cleaned):
        return False
    if any(ctx in cleaned for ctx in ("موعد", "حجز", "احجز", "كشف", "عياده", "متابعه", "ميعاد دكتور")):
        return False

    return any(k in cleaned for k in ("قلبي واجعني", "الم في صدري", "صدري واجعني", "دايخ", "دوخه شديده"))


def predict_egyptian_medical_intent(
    raw_utterance: str,
    *,
    patient_name_ar: str | None = None,
) -> JointNluPrediction:
    """Runs 10-stage normalization + Negation-Aware Emergency Reflex + JointMARBERT (or full 14-intent fallback)."""
    cleaned = clean_arabic_medical_utterance(raw_utterance)

    # 1. Hard Clinical Safety Reflex Gate (< 5ms)
    if _is_true_emergency_utterance(cleaned):
        return JointNluPrediction(
            normalized_text=cleaned,
            intent="TRIGGER_EMERGENCY_SOS",
            confidence=0.99,
            slots={"sos_tier": "LEVEL_1"},
            bio_tags=[(tok, "B-SYMPTOM" if idx == 0 else "I-SYMPTOM") for idx, tok in enumerate(cleaned.split())],
            spoken_reply_ar=_build_spoken_reply("TRIGGER_EMERGENCY_SOS", {"sos_tier": "LEVEL_1"}, patient_name_ar=patient_name_ar),
            inference_backend="emergency_reflex_gate",
        )

    # 2. Live PyTorch JointMARBERTv2 Forward Pass when trained checkpoint is mounted
    bundle = _try_load_checkpoint_bundle()
    if bundle is not None:
        tokenizer = bundle["tokenizer"]
        model = bundle["model"]
        device = bundle["device"]
        enc = tokenizer(
            cleaned.split(),
            is_split_into_words=True,
            return_tensors="pt",
            truncation=True,
            max_length=64,
        )
        input_ids = enc["input_ids"].to(device)
        attention_mask = enc["attention_mask"].to(device)
        with torch.no_grad():
            out = model(input_ids=input_ids, attention_mask=attention_mask)
            probs = torch.softmax(out["intent_logits"].float(), dim=-1)[0]
            conf_tensor, pred_idx_tensor = torch.max(probs, dim=-1)
            conf = float(conf_tensor.item())
            intent_name = ID_TO_INTENT[int(pred_idx_tensor.item())]
            slot_preds = torch.argmax(out["slot_logits"], dim=-1)[0].tolist()

        words = cleaned.split()
        word_ids = enc.word_ids(batch_index=0)
        bio_tags: list[tuple[str, str]] = []
        extracted_slots: dict[str, str] = {}
        seen_word_idx: set[int] = set()
        for tok_i, w_idx in enumerate(word_ids):
            if w_idx is not None and w_idx not in seen_word_idx and w_idx < len(words):
                seen_word_idx.add(w_idx)
                tag = ID_TO_SLOT.get(slot_preds[tok_i], "O")
                bio_tags.append((words[w_idx], tag))
                if tag != "O":
                    slot_key = tag.split("-", 1)[-1].lower()
                    extracted_slots[slot_key] = (
                        f"{extracted_slots[slot_key]} {words[w_idx]}".strip()
                        if slot_key in extracted_slots
                        else words[w_idx]
                    )

        extracted_slots = _normalize_extracted_vital_slots(extracted_slots, cleaned)
        if conf < OOD_CONFIDENCE_THRESHOLD:
            intent_name = "OUT_OF_DOMAIN_REDIRECT"

        return JointNluPrediction(
            normalized_text=cleaned,
            intent=intent_name,
            confidence=round(conf, 4),
            slots=extracted_slots,
            bio_tags=bio_tags,
            spoken_reply_ar=_build_spoken_reply(intent_name, extracted_slots, patient_name_ar=patient_name_ar),
            inference_backend="pytorch_joint_marbert_v2",
        )

    # 3. Complete 14-Intent Deterministic Safety-Gated NLU Fallback
    nums = re.findall(r"\d+", cleaned)
    bp_match = re.search(r"(\d{2,3})/(\d{2,3})", cleaned)
    if ("ضغط" in cleaned or bp_match) and (bp_match or len(nums) >= 2):
        sys_val = bp_match.group(1) if bp_match else nums[0]
        dia_val = bp_match.group(2) if bp_match else nums[1]
        slots = {"vital_type": "BLOOD_PRESSURE", "systolic": sys_val, "diastolic": dia_val}
        return JointNluPrediction(
            normalized_text=cleaned,
            intent="LOG_VITAL_READING",
            confidence=0.96,
            slots=slots,
            bio_tags=[("ضغط", "B-VITAL"), (f"{sys_val}/{dia_val}", "B-VAL")],
            spoken_reply_ar=_build_spoken_reply("LOG_VITAL_READING", slots, patient_name_ar=patient_name_ar),
        )

    if "سكر" in cleaned and nums:
        slots = {"vital_type": "BLOOD_GLUCOSE", "value_mg_dl": nums[0]}
        return JointNluPrediction(
            normalized_text=cleaned,
            intent="LOG_VITAL_READING",
            confidence=0.95,
            slots=slots,
            bio_tags=[("سكر", "B-VITAL"), (nums[0], "B-VAL")],
            spoken_reply_ar=_build_spoken_reply("LOG_VITAL_READING", slots, patient_name_ar=patient_name_ar),
        )

    if any(k in cleaned for k in ("روشته", "صور الروشته", "امسح الروشته", "سكان")):
        return JointNluPrediction(
            normalized_text=cleaned,
            intent="SCAN_PRESCRIPTION_OCR",
            confidence=0.95,
            slots={},
            bio_tags=[(w, "O") for w in cleaned.split()],
            spoken_reply_ar=_build_spoken_reply("SCAN_PRESCRIPTION_OCR", {}, patient_name_ar=patient_name_ar),
        )

    if any(k in cleaned for k in ("احجز", "حجز", "موعد دكتور", "موعد طبيب", "معاد دكتور", "كشف")):
        return JointNluPrediction(
            normalized_text=cleaned,
            intent="BOOK_DOCTOR_APPOINTMENT",
            confidence=0.94,
            slots={},
            bio_tags=[(w, "B-DOC" if w in ("دكتور", "طبيب") else "O") for w in cleaned.split()],
            spoken_reply_ar=_build_spoken_reply("BOOK_DOCTOR_APPOINTMENT", {}, patient_name_ar=patient_name_ar),
        )

    if any(k in cleaned for k in ("ابعت رساله", "ارسل رساله", "كلمني علي الشات", "رساله للدكتور", "رساله لمحمد")):
        return JointNluPrediction(
            normalized_text=cleaned,
            intent="SEND_HEALTHCARE_MESSAGE",
            confidence=0.93,
            slots={},
            bio_tags=[(w, "O") for w in cleaned.split()],
            spoken_reply_ar=_build_spoken_reply("SEND_HEALTHCARE_MESSAGE", {}, patient_name_ar=patient_name_ar),
        )

    if any(k in cleaned for k in ("اتصل", "كلم ابني", "كلم الدكتور", "كلم المرافق", "رن علي")):
        return JointNluPrediction(
            normalized_text=cleaned,
            intent="CALL_CAREGIVER_OR_DOCTOR",
            confidence=0.94,
            slots={},
            bio_tags=[(w, "B-DOC" if "دكتور" in w else "O") for w in cleaned.split()],
            spoken_reply_ar=_build_spoken_reply("CALL_CAREGIVER_OR_DOCTOR", {}, patient_name_ar=patient_name_ar),
        )

    if any(k in cleaned for k in ("اضيف دواء", "ضيف دواء", "اضافه دواء", "دواء جديد", "دوا جديد")):
        return JointNluPrediction(
            normalized_text=cleaned,
            intent="ADD_NEW_MEDICATION",
            confidence=0.93,
            slots={},
            bio_tags=[(w, "O") for w in cleaned.split()],
            spoken_reply_ar=_build_spoken_reply("ADD_NEW_MEDICATION", {}, patient_name_ar=patient_name_ar),
        )

    if any(k in cleaned for k in ("مؤشر الاستقرار", "ملخص صحتي", "تقرير صحتي", "حالتي الصحيه", "صحتي عامله ايه")):
        return JointNluPrediction(
            normalized_text=cleaned,
            intent="QUERY_HEALTH_SUMMARY",
            confidence=0.93,
            slots={},
            bio_tags=[(w, "O") for w in cleaned.split()],
            spoken_reply_ar=_build_spoken_reply("QUERY_HEALTH_SUMMARY", {}, patient_name_ar=patient_name_ar),
        )

    if any(k in cleaned for k in ("انا كويس", "الحمد لله", "بخير", "اطمئنان", "ميه", "مايه", "شربت", "مشيت", "مشي", "رتب يومي", "نمت", "ارتحت")):
        return JointNluPrediction(
            normalized_text=cleaned,
            intent="DAILY_WELLNESS_CHECKIN",
            confidence=0.92,
            slots={},
            bio_tags=[(w, "O") for w in cleaned.split()],
            spoken_reply_ar=_build_spoken_reply("DAILY_WELLNESS_CHECKIN", {}, patient_name_ar=patient_name_ar),
        )

    if any(k in cleaned for k in ("اجل", "تاجيل", "بعد شويه", "ذكرني بعد")):
        return JointNluPrediction(
            normalized_text=cleaned,
            intent="SNOOZE_MEDICATION_REMINDER",
            confidence=0.94,
            slots={"snooze_minutes": "15"},
            bio_tags=[("15", "B-TIME")],
            spoken_reply_ar=_build_spoken_reply("SNOOZE_MEDICATION_REMINDER", {}, patient_name_ar=patient_name_ar),
        )

    if any(k in cleaned for k in ("اخدت", "اخذت", "خدت", "بلعت", "سجل دواء", "تناولت", "شربت الدواء")):
        slots = {"time_period": "MORNING" if "صباح" in cleaned or "صبح" in cleaned else "CURRENT"}
        return JointNluPrediction(
            normalized_text=cleaned,
            intent="CONFIRM_MEDICATION_TAKEN",
            confidence=0.93,
            slots=slots,
            bio_tags=[(w, "B-DRUG" if w in ("كونكور", "ميتفورمين", "باراسيتامول", "املوديبين") else "O") for w in cleaned.split()],
            spoken_reply_ar=_build_spoken_reply("CONFIRM_MEDICATION_TAKEN", slots, patient_name_ar=patient_name_ar),
        )

    if any(k in cleaned for k in ("مخزون", "فاضل كام", "باقي كام", "رصيد الدواء")):
        return JointNluPrediction(
            normalized_text=cleaned,
            intent="CHECK_MEDICATION_STOCK",
            confidence=0.92,
            slots={},
            bio_tags=[(w, "B-DRUG" if w in ("كونكور", "ميتفورمين", "باراسيتامول", "املوديبين") else "O") for w in cleaned.split()],
            spoken_reply_ar=_build_spoken_reply("CHECK_MEDICATION_STOCK", {}, patient_name_ar=patient_name_ar),
        )

    if any(k in cleaned for k in ("ميعاد", "امتي", "امتى", "دوا", "دواء", "كونكور", "جرعه")):
        slots = {"medication_hint": "كونكور" if "كونكور" in cleaned else "GENERAL"}
        return JointNluPrediction(
            normalized_text=cleaned,
            intent="QUERY_MEDICATION_SCHEDULE",
            confidence=0.92,
            slots=slots,
            bio_tags=[("كونكور", "B-DRUG")] if "كونكور" in cleaned else [],
            spoken_reply_ar=_build_spoken_reply("QUERY_MEDICATION_SCHEDULE", slots, patient_name_ar=patient_name_ar),
        )

    return JointNluPrediction(
        normalized_text=cleaned,
        intent="OUT_OF_DOMAIN_REDIRECT",
        confidence=0.42,
        slots={},
        bio_tags=[(w, "O") for w in cleaned.split()],
        spoken_reply_ar=_build_spoken_reply("OUT_OF_DOMAIN_REDIRECT", {}, patient_name_ar=patient_name_ar),
    )
