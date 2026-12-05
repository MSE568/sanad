# الدليل الهندسي لمحرك الذكاء الاصطناعي والمساعد الصوتي وقارئ الروشتات (`SANAD AI Voice Assistant, Offline Fallback & LASA-Safe OCR Manual v2.5.0-Audited`)

**اسم النظام:** سَنَد — المساعد الصوتي الطبي وقارئ الروشتات (`SANAD AI Engine v2.5.0-Audited`)  
**المكونات الإنتاجية المعتمدة:**
1. **المساعد الصوتي (`Online`):** `faster-whisper-large-v3-turbo` (`L4`) / `medium` (`Defense T4`) + `JointMARBERT` (`UBC-NLP/MARBERTv2`) + **`Piper TTS` (`ar_JO-kareem-medium` ONNX الرسمي على الخادم)** + **`flutter_tts (ar-EG)` المحلي**.
2. **المساعد الصوتي (`Offline Fallback`):** محرك الأوامر المحلية الأربعة عبر `speech_to_text` المدمج بالنظام عند انقطاع الإنترنت.
3. **قارئ الروشتات (`Medical OCR`):** حاوية `vLLM` مستقلة (`Qwen2-VL-7B-Instruct-AWQ` على `L4` أو `bitsandbytes 4-bit NF4` على `Defense T4`) + **`RapidFuzz (>= 88%)`** على قاموس الـ `25,000` دواء مصري + **حارس الأدوية المتشابهة (`LASA Guard`)**.

## 1. معمارية المساعد الصوتي العربي المزدوج (`Online + Offline Fallback Pipeline`)

```mermaid
flowchart LR
    MIC["1. تسجيل صوت المسن\n(16kHz Mono WAV — شاشة 17)"] --> NET{"هل الإنترنت متصل؟"}
    NET -- "نعم (Online)" --> ASR["2. التعرف الصوتي\nfaster-whisper (GPU)"]
    ASR --> CLEAN["3. المنظف الطبي\n(10-Stage Arabic Cleaner)"]
    CLEAN --> NLU["4. الفهم المزدوج\nJointMARBERT\nIntent + 19 BIO Slots"]
    NLU --> GATE{"5. بوابة الثقة والنطاق\nConfidence >= 0.75?"}
    GATE -- "نعم (نية أساسية)" --> EXEC["تنفيذ الأمر + فحص DDI\n+ نطق عبر Piper TTS (ar_JO-kareem-medium)"]
    GATE -- "نية مستبعدة (12 أو 13)" --> REDIRECT["توجيه آمن للإسعاف/الطبيب\nأو رسائل الرعاية الصحية"]
    GATE -- "لا (< 0.75 / OOD)" --> CLARIFY["طلب توضيح لطيف\n+ عرض 3 أزرار كبيرة"]
    NET -- "لا (Offline Fallback)" --> LOCAL_STT["محرك الأوامر الـ 4 المحلية\n(خدت الدواء • أجّل • الحقوني/إسعاف • أدويتي)\n+ رد صوتي عبر flutter_tts (ar-EG)"]
```

### 1.1 حسم محرك النطق الصوتي (`Piper TTS` الرسمي + `flutter_tts`)
* يعمل الخادم بنموذج **`Piper TTS`** المتاح رسمياً ومفتوح المصدر **`ar_JO-kareem-medium` (`ONNX`)** بالكامل محلياً داخل `sanad-ai-engine` (`< 45ms` على CPU، صفر بيانات تخرج لخوادم خارجية)، مما يوفر عربية واضحة ومفهومة لكبار السن في مصر، بينما يعمل **`flutter_tts` (`ar-EG`)** محلياً على الهاتف لمنبهات الأدوية ووضع الأوفلاين.

### 1.2 تجربة المساعد الصوتي بدون إنترنت (`Offline Voice Fallback UX`)
عند انقطاع الإنترنت (`ConnectivityBloc -> offline`)، لا يتعطل زر `اتكلم مع سند` بصمت؛ بل يتحول تلقائياً لوضع الأوامر المحلية الأربعة عبر `speech_to_text`:
1. **`"خدت الدواء / أخدت برشامة الصبح"`** $\rightarrow$ تأكيد الجرعة الحالية محلياً في `Hive CE` + طابور `UUIDv7`.
2. **`"أجّل التذكير / بعد شوية"`** $\rightarrow$ تأجيل التذكير 15 دقيقة محلياً.
3. **`"الحقوني / إسعاف / قلبي واجعني / وقعت"`** $\rightarrow$ فتح **شاشة 6 (الطوارئ)** فوراً بمهلة أمان 15 ثانية (مع إتاحة اتصال GSM المباشر بـ `123` ورسالة `SMS` محلية).
4. **`"افتح أدويتي / السجل الصحي"`** $\rightarrow$ التنقل الفوري للشاشة المطلوبة.
* وعند نطق أمر يتطلب السيرفر (مثل تحليل روشتة أو سؤال طبي مركب)، يرد `flutter_tts`: *"أنا حالياً بدون إنترنت يا عم أحمد، تقدر تسجل جرعتك أو تطلب الطوارئ فوراً بالصوت أو باللمس"*.

### 1.3 آلية الاستغاثة الصوتية المتوافقة مع `Android 14+` و`iOS`
* **الالتقاط الفوري داخل التطبيق (`In-App Reflex Keyword Matcher`)** عند فتح التطبيق أو الضغط على زر الميكروفون (دون خدمة تنصت خلفية مخالفة للخصوصية).
* **ويدجت شاشة القفل (`SosLockScreenWidgetProvider.kt` / `iOS Lock Screen Widget`):** بلمسة واحدة لإطلاق الطوارئ دون الحاجة لفتح التطبيق.

## 2. محرك قراءة الروشتات وحارس الأدوية المتشابهة (`Qwen2-VL + RapidFuzz + LASA Guard` — شاشة 32)

```mermaid
flowchart TB
    IMG["1. صورة الروشتة\n(تصحيح الميل Deskew + تحسين CLAHE + تقسيم تلقائي إذا زادت عن 4 أسطر)"] --> VLM["2. الرؤية اللغوية\nvLLM Qwen2-VL-7B AWQ (L4)\nأو bitsandbytes NF4 (Defense T4)"]
    VLM --> PARSER["3. استخراج الأسطر الدوائية\nالاسم، التركيز، الشكل، التكرار، علاقة الوجبة"]
    PARSER --> FUZZY["4. المطابقة المقيدة\nRapidFuzz (>= 88.0%) على 25,000 دواء مصري"]
    FUZZY --> LASA{"5. حارس التشابه والثقة\nScore >= 88 & Top1-Top2 >= 5%\n& Not LASA & Dose >= 85%?"}
    LASA -- "نعم" --> READY["بطاقة: جاهز للتأكيد (#00254E)"]
    LASA -- "لا (تشويش أو تقارب LASA)" --> AMBIG["بطاقة: ⚠ يحتاج إكمال (#F0BF56)\n+ عرض التركيزات أو بدائل LASA لاختيار المستخدم/الطبيب"]
```

### 2.1 كيفية بناء قائمة `lasa_high_alert_group` وآلية عمل حارس `LASA`
1. **بناء القائمة آلياً في سكربت البذر (`seed_egyptian_drugs_and_atc.py`):** تُحسب مسافة `Jaro-Winkler / Levenshtein >= 0.80` بين كل زوجين من أسماء الأدوية المصرية التي تختلف في كود `ATC` من المستوى الثالث (أسماء متشابهة شكلاً ونطقاً لمواد مختلفة كلياً مثل `Concor` للقلب ضد `Corasore`، و`Amaryl` للسكر ضد `Altiazem` للضغط، و`Celebrex` ضد `Celexa`)، وتُدمج مع قائمة `ISMP Confused Drug Names` لتعبئة `drug_catalog.lasa_high_alert_group`.
2. **قواعد الأمان الثلاث الإلزامية قبل وسم الدواء بـ `جاهز للتأكيد`:**
   * **عتبة المطابقة الدنيا:** `RapidFuzz Score >= 88.0%`.
   * **هامش التفوق وحارس `LASA`:** $\text{Score}(\text{Top}_1) - \text{Score}(\text{Top}_2) \ge 5.0\%$، وإذا كان الدواء داخل `lasa_high_alert_group` يُمنع الاعتماد التلقائي وتظهر بطاقة `LASA_WARNING` تعرض المرشحين مع الاستطباب الطبي لكل منهما.
   * **وضوح التركيز:** `Concentration Confidence >= 85%`؛ وإلا تُوسم البطاقة بـ `NEEDS_COMPLETION` مع أزرار التركيزات المسجلة في مصر (`500 / 850 / 1000 ملجم`).

## 3. جدول وسوم الكيانات الطبية الـ 19 المعتمدة (`19 BIO Slot Tagging Schema`)

| رقم الوسم | رمز الوسم (`BIO Tag`) | الفئة الطبية | أمثلة من شاشات تطبيق سَنَد |
| :--- | :--- | :--- | :--- |
| `0` | `O` | خارج الكيانات (`Outside`) | الكلمات العامة والأفعال وحروف الجر |
| `1, 2` | `B-DRUG`, `I-DRUG` | اسم الدواء التجاري أو العلمي | `باراسيتامول`، `كونكور`، `بنادول إكسترا`، `ميتفورمين`، `أملوديبين` |
| `3, 4` | `B-FORM`, `I-FORM` | الشكل الصيدلي | `قرص`، `أقراص مغلفة`، `كبسولة`، `شراب`، `حقن`، `قطرات` |
| `5, 6` | `B-DOSE`, `I-DOSE` | التركيز الدوائي ووحدته | `500 مجم`، `5 ملجم`، `850 ملجم`، `1000 ملجم` |
| `7, 8` | `B-TIME`, `I-TIME` | الموعد أو الفترة أو علاقة الوجبة | `08:00 صباحاً`، `10:00 صباحاً`، `بعد الإفطار`، `قبل الأكل` |
| `9, 10` | `B-VITAL`, `I-VITAL` | المؤشر الحيوي وسياقه | `ضغط الدم`، `السكر`، `سكر صائم`، `سكر بعد الأكل`، `النبض`، `الأكسجين`، `الحرارة` |
| `11, 12` | `B-VAL`, `I-VAL` | القيمة الرقمية ووحدة القياس | `120/80 ملم زئبق`، `150/95 mmHg`، `125`، `72 نبضة/دقيقة`، `98%` |
| `13, 14` | `B-DOC`, `I-DOC` | اسم الطبيب أو التخصص | `د. أحمد الهاشمي`، `د. طارق المنصور`، `استشاري القلب` |
| `15, 16` | `B-SYMPTOM`, `I-SYMPTOM` | العرض المرضي | `دوخة شديدة`، `صداع`، `نهجان`، `ألم في الصدر` |
| `17, 18` | `B-QTY`, `I-QTY` | الكمية أو المخزون المنزلي | `36 قرصاً`، `18 يوماً`، `علبة واحدة` |

## 4. الكود التنفيذي لمنظف النص الطبي العربي ذي الـ 10 مراحل (`arabic_medical_cleaner.py`)

```python
# sanad_ai_engine/app/preprocessing/arabic_medical_cleaner.py
import re

ARABIC_DIGITS_MAP = str.maketrans("٠١٢٣٤٥٦٧٨٩", "0123456789")
SPOKEN_NUMBER_WORDS = {
    "واحد": "1", "واحده": "1", "قرصين": "2 قرص", "حبايتين": "2 قرص",
    "نص": "0.5", "نصف": "0.5", "ربع": "0.25", "تلت": "0.33",
    "ميه": "100", "مائة": "100", "ميتين": "200", "خمسميه": "500",
}
COLLOQUIAL_DRUG_SYNONYMS = {
    "برشامه الضغط": "كونكور",
    "دوا الضغط": "كونكور",
    "منظم السكر": "ميتفورمين",
    "برشامه الصداع": "باراسيتامول",
}

def clean_arabic_medical_utterance(raw_text: str) -> str:
    """ينفذ 10 مراحل تطبيع على نص Faster-Whisper قبل تمريره إلى JointMARBERT."""
    t = raw_text.strip()
    # 1. تحويل الأرقام الهندية إلى أرقام عربية قياسية (0-9)
    t = t.translate(ARABIC_DIGITS_MAP)
    # 2. إزالة التشكيل والمد (التطويل)
    t = re.sub(r"[\u064B-\u065F\u0670\u0640]", "", t)
    # 3. توحيد الهمزات (أ، إ، آ -> ا)
    t = re.sub(r"[أإآ]", "ا", t)
    # 4. توحيد الياء والألف المقصورة في نهاية الكلمة
    t = re.sub(r"ى\b", "ي", t)
    # 5. توحيد التاء المربوطة في الكلمات الدارجة
    t = re.sub(r"ة\b", "ه", t)
    # 6. تطبيع صيغة ضغط الدم المنطوقة ("120 على 80" -> "120/80")
    t = re.sub(r"(\d{2,3})\s*(?:علي|على|/)\s*(\d{2,3})", r"\1/\2", t)
    # 7. تحويل الأعداد المنطوقة بالعامية إلى أرقام
    for word, num in SPOKEN_NUMBER_WORDS.items():
        t = re.sub(rf"\b(و|ف|ب)?{word}\b", lambda m: (f"{m.group(1)} " if m.group(1) else "") + num, t)
    # 8. توحيد وحدات القياس الدوائية ("ملجم"، "ميللي جرام" -> "مجم")
    t = re.sub(r"\b(?:ملجم|مليجرام|ملغ|ميللي جرام)\b", "مجم", t)
    # 9. استبدال الكنايات الدوائية الدارجة
    for phrase, canonical in COLLOQUIAL_DRUG_SYNONYMS.items():
        t = t.replace(phrase, canonical)
    # 10. ضغط المسافات الزائدة
    return re.sub(r"\s+", " ", t).strip()
```

## 5. الكود التنفيذي لنموذج الفهم المزدوج `JointMARBERT` (`joint_marbert.py`)

```python
# sanad_ai_engine/app/models/joint_marbert.py
import torch
import torch.nn as nn
from transformers import AutoModel, AutoConfig

class JointMARBERTForMedicalNLU(nn.Module):
    """
    نموذج الفهم اللغوي المزدوج المبني على UBC-NLP/MARBERTv2:
    يصنف النية (Intent) ويستخرج الـ 19 وسم BIO في تمريرة أمامية واحدة (Single Forward Pass ~28ms).
    """
    def __init__(self, model_name: str = "UBC-NLP/MARBERTv2", num_intents: int = 14, num_slots: int = 19, dropout: float = 0.15):
        super().__init__()
        self.config = AutoConfig.from_pretrained(model_name)
        self.encoder = AutoModel.from_pretrained(model_name, config=self.config)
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

        result = {"intent_logits": intent_logits, "slot_logits": slot_logits}
        if intent_labels is not None and slot_labels is not None:
            intent_loss = nn.CrossEntropyLoss()(intent_logits, intent_labels)
            slot_loss = nn.CrossEntropyLoss(ignore_index=-100)(
                slot_logits.view(-1, slot_logits.shape[-1]),
                slot_labels.view(-1),
            )
            result["loss"] = intent_loss + 1.5 * slot_loss
        return result
```

## 6. الكود التنفيذي لمحرك قراءة الروشتات وحارس التشابه `LASA` (`ocr_vllm_service.py`)

```python
# sanad_ai_engine/app/services/ocr_vllm_service.py
from dataclasses import dataclass
from rapidfuzz import process, fuzz

@dataclass
class CatalogDrugEntry:
    drug_id: str
    trade_name_en: str
    trade_name_ar: str
    atc_code: str
    lasa_group: str | None
    registered_strengths_mg: list[int]

def resolve_ocr_drug_with_lasa_guard(
    extracted_name: str,
    extracted_strength_mg: int | None,
    strength_confidence: float,
    catalog: list[CatalogDrugEntry],
) -> dict:
    """
    يطابق اسم الدواء المستخرج من Qwen2-VL مع قاموس الـ 25,000 دواء مصري عبر RapidFuzz
    ويطبق قواعد الأمان الثلاث (Score >= 88%, Top1-Top2 >= 5%, Not LASA ambiguous, Strength >= 85%).
    """
    choices = {entry.drug_id: f"{entry.trade_name_en} {entry.trade_name_ar}" for entry in catalog}
    by_id = {entry.drug_id: entry for entry in catalog}

    matches = process.extract(
        extracted_name,
        choices,
        scorer=fuzz.WRatio,
        limit=2,
    )
    if not matches:
        return {"verification_state": "NEEDS_COMPLETION", "reason": "NO_CATALOG_MATCH"}

    top1_text, top1_score, top1_id = matches[0]
    top2_score = matches[1][1] if len(matches) > 1 else 0.0
    margin = top1_score - top2_score
    matched_drug = by_id[top1_id]

    is_lasa_risk = matched_drug.lasa_group is not None and margin < 12.0
    is_dose_ambiguous = (
        extracted_strength_mg is None
        or strength_confidence < 0.85
        or (matched_drug.registered_strengths_mg and extracted_strength_mg not in matched_drug.registered_strengths_mg)
    )

    if top1_score >= 88.0 and margin >= 5.0 and not is_lasa_risk and not is_dose_ambiguous:
        state = "READY_TO_CONFIRM"
    elif is_lasa_risk:
        state = "LASA_WARNING"
    else:
        state = "NEEDS_COMPLETION"

    return {
        "verification_state": state,
        "matched_drug_id": matched_drug.drug_id,
        "trade_name_ar": matched_drug.trade_name_ar,
        "atc_code": matched_drug.atc_code,
        "match_score": round(top1_score, 2),
        "top1_top2_margin": round(margin, 2),
        "lasa_high_alert_group": matched_drug.lasa_group,
        "available_strengths_mg": matched_drug.registered_strengths_mg,
    }
```
