"""10-Stage Egyptian Colloquial (`ar_EG`) & MSA Medical Utterance Normalizer (`SANAD Master 04`).

Safely normalizes Hindi numerals, diacritics, Alef/Yaa/Taa-Marbouta, compound spoken Egyptian
numbers (e.g. "ميه وعشرين على تمانين" -> "120/80"), dosage units, and non-ambiguous colloquial
references — without clinically dangerous forced drug-brand overwrites!
"""

from __future__ import annotations

import re

ARABIC_DIGITS_MAP = str.maketrans("٠١٢٣٤٥٦٧٨٩", "0123456789")

_HUNDREDS: dict[str, int] = {
    "ميه": 100,
    "مائه": 100,
    "ميتين": 200,
    "تلتوميه": 300,
    "تلتميه": 300,
    "ربعميه": 400,
    "خمسميه": 500,
    "ستميه": 600,
    "سبعميه": 700,
    "تمنميه": 800,
    "تسعميه": 900,
}

_TENS: dict[str, int] = {
    "عشره": 10,
    "عشرين": 20,
    "تلاتين": 30,
    "ثلاثين": 30,
    "اربعين": 40,
    "خمسين": 50,
    "ستين": 60,
    "سبعين": 70,
    "تمانين": 80,
    "ثمانين": 80,
    "تسعين": 90,
}

_UNITS: dict[str, int] = {
    "واحد": 1,
    "واحده": 1,
    "اتنين": 2,
    "اثنين": 2,
    "تلاته": 3,
    "ثلاثه": 3,
    "اربعه": 4,
    "خمسه": 5,
    "سته": 6,
    "سبعه": 7,
    "تمانيه": 8,
    "ثمانيه": 8,
    "تسعه": 9,
    "حداشر": 11,
    "اتناشر": 12,
    "تلتاشر": 13,
    "اربعتاشر": 14,
    "خمستاشر": 15,
    "ستاشر": 16,
    "سبعتاشر": 17,
    "تمنتاشر": 18,
    "تسعتاشر": 19,
}

SPOKEN_FRACTIONS_AND_FORMS: dict[str, str] = {
    "قرصين": "2 قرص",
    "حبايتين": "2 قرص",
    "نص": "0.5",
    "نصف": "0.5",
    "ربع": "0.25",
    "تلت": "0.33",
}

# Only clinically unambiguous colloquial phrases (NEVER force generic "دوا الضغط" -> "كونكور"!)
COLLOQUIAL_DRUG_SYNONYMS: dict[str, str] = {
    "برشامه الضغط": "دواء الضغط",
    "دوا الضغط": "دواء الضغط",
    "منظم السكر": "ميتفورمين",
    "برشامه الصداع": "باراسيتامول",
}


def _replace_compound_arabic_numbers(text: str) -> str:
    """Converts compound Egyptian spoken numbers such as `ميه وعشرين` -> `120`, `ميه وخمسه وعشرين` -> `125`."""
    tokens = text.split()
    out: list[str] = []
    i = 0
    n = len(tokens)

    def _strip_waw(tok: str) -> tuple[bool, str]:
        if tok.startswith("و") and len(tok) > 2:
            rest = tok[1:]
            if rest in _HUNDREDS or rest in _TENS or rest in _UNITS:
                return True, rest
        return False, tok

    while i < n:
        tok = tokens[i]
        has_waw, base = _strip_waw(tok)
        if base in _HUNDREDS:
            total = _HUNDREDS[base]
            j = i + 1
            # Optional `+ units` (e.g. `ميه وخمسه وعشرين`) or `+ tens` (`ميه وعشرين`)
            if j < n:
                w1, b1 = _strip_waw(tokens[j])
                if w1 and b1 in _UNITS:
                    total += _UNITS[b1]
                    j += 1
                    if j < n:
                        w2, b2 = _strip_waw(tokens[j])
                        if w2 and b2 in _TENS:
                            total += _TENS[b2]
                            j += 1
                elif w1 and b1 in _TENS:
                    total += _TENS[b1]
                    j += 1
            out.append(f"و {total}" if has_waw else str(total))
            i = j
            continue

        if base in _UNITS:
            total = _UNITS[base]
            j = i + 1
            if j < n:
                w1, b1 = _strip_waw(tokens[j])
                if w1 and b1 in _TENS:
                    total += _TENS[b1]
                    j += 1
            out.append(f"و {total}" if has_waw else str(total))
            i = j
            continue

        if base in _TENS:
            out.append(f"و {_TENS[base]}" if has_waw else str(_TENS[base]))
            i += 1
            continue

        out.append(tok)
        i += 1

    return " ".join(out)


def clean_arabic_medical_utterance(raw_text: str) -> str:
    t = str(raw_text or "").strip()
    t = t.translate(ARABIC_DIGITS_MAP)
    t = re.sub(r"[\u064B-\u065F\u0670\u0640]", "", t)
    t = re.sub(r"[أإآ]", "ا", t)
    t = re.sub(r"ى(?=\s|$|[.,،؟!])", "ي", t)
    t = re.sub(r"ة(?=\s|$|[.,،؟!])", "ه", t)
    t = _replace_compound_arabic_numbers(t)
    for word, replacement in SPOKEN_FRACTIONS_AND_FORMS.items():
        t = re.sub(
            rf"(?<![\u0621-\u064A0-9])(و|ف|ب)?{word}(?=\s|$|[.,،؟!])",
            lambda m, r=replacement: (f"{m.group(1)} " if m.group(1) else "") + r,
            t,
        )
    t = re.sub(r"(\d{2,3})\s*(?:علي|على|/)\s*(\d{2,3})", r"\1/\2", t)
    t = re.sub(r"(?<![\u0621-\u064A])(?:ملجم|مليجرام|ملغ|ميللي جرام)(?=\s|$|[.,،؟!])", "مجم", t)
    for phrase, canonical in COLLOQUIAL_DRUG_SYNONYMS.items():
        t = t.replace(phrase, canonical)
    return re.sub(r"\s+", " ", t).strip()
