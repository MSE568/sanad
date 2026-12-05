"""Faster-Whisper Elderly Arabic ASR Engine (`L4 float16` vs `Colab T4 sm_75 int8_float16` — `SANAD_05`)."""

from __future__ import annotations

import io
import os
import tempfile
import threading
from dataclasses import dataclass
from typing import Any

from app.preprocessing.arabic_medical_cleaner import clean_arabic_medical_utterance


class AsrTranscriptionError(RuntimeError):
    """Raised when live audio transcription fails (NEVER silently fabricates a dose confirmation!)."""


@dataclass(frozen=True)
class WhisperProfileConfig:
    hardware_profile: str  # L4_PROD | T4_DEFENSE
    model_id: str
    compute_type: str
    beam_size: int = 5
    language: str = "ar"
    min_silence_duration_ms: int = 400  # Preserves slower elderly speech pauses


@dataclass(frozen=True)
class ElderlyAsrResult:
    raw_transcript_ar: str
    cleaned_transcript_ar: str
    language_probability: float
    model_id: str
    compute_type: str
    inference_backend: str


_WHISPER_LOCK = threading.Lock()
_WHISPER_MODEL_CACHE: dict[str, Any] = {}


def resolve_whisper_profile(hardware_profile: str = "L4_PROD") -> WhisperProfileConfig:
    if hardware_profile.upper() == "T4_DEFENSE":
        return WhisperProfileConfig(
            hardware_profile="T4_DEFENSE",
            model_id="Systran/faster-whisper-medium",
            compute_type="int8_float16",
        )
    return WhisperProfileConfig(
        hardware_profile="L4_PROD",
        model_id="deepdml/faster-whisper-large-v3-turbo-ct2",
        compute_type="float16",
    )


def _detect_cuda_available() -> bool:
    if os.getenv("CUDA_VISIBLE_DEVICES", "") == "-1":
        return False
    try:
        import ctranslate2  # type: ignore

        return int(ctranslate2.get_cuda_device_count()) > 0
    except Exception:
        try:
            import torch  # type: ignore

            return bool(torch.cuda.is_available())
        except Exception:
            return False


def transcribe_arabic_elderly_audio(
    audio_bytes: bytes,
    *,
    hardware_profile: str | None = None,
    fallback_hint_ar: str | None = None,
) -> ElderlyAsrResult:
    """
    Runs CTranslate2 `faster-whisper` with elderly-tuned VAD (`min_silence_duration_ms=400`)
    and Windows-safe temp files, followed by `clean_arabic_medical_utterance`.
    NEVER fabricates a dose confirmation if audio transcription fails!
    """
    profile_name = hardware_profile or os.getenv("SANAD_AI_PROFILE", "T4_DEFENSE")
    cfg = resolve_whisper_profile(profile_name)

    if audio_bytes:
        try:
            from faster_whisper import WhisperModel  # type: ignore

            cache_key = f"{cfg.model_id}:{cfg.compute_type}"
            with _WHISPER_LOCK:
                if cache_key not in _WHISPER_MODEL_CACHE:
                    device = "cuda" if _detect_cuda_available() else "cpu"
                    c_type = cfg.compute_type if device == "cuda" else "int8"
                    _WHISPER_MODEL_CACHE[cache_key] = WhisperModel(
                        cfg.model_id,
                        device=device,
                        compute_type=c_type,
                    )
                model = _WHISPER_MODEL_CACHE[cache_key]
            tmp_path: str | None = None
            try:
                with tempfile.NamedTemporaryFile(suffix=".wav", delete=False) as tmp:
                    tmp.write(audio_bytes)
                    tmp_path = tmp.name
                segments, info = model.transcribe(
                    tmp_path,
                    language=cfg.language,
                    beam_size=cfg.beam_size,
                    vad_filter=True,
                    vad_parameters={"min_silence_duration_ms": cfg.min_silence_duration_ms},
                )
                raw_text = " ".join(seg.text.strip() for seg in segments).strip()
            finally:
                if tmp_path and os.path.exists(tmp_path):
                    os.unlink(tmp_path)

            if not raw_text:
                raise AsrTranscriptionError("EMPTY_AUDIO_TRANSCRIPT")
            cleaned = clean_arabic_medical_utterance(raw_text)
            return ElderlyAsrResult(
                raw_transcript_ar=raw_text,
                cleaned_transcript_ar=cleaned,
                language_probability=round(float(getattr(info, "language_probability", 0.99)), 4),
                model_id=cfg.model_id,
                compute_type=cfg.compute_type,
                inference_backend="ctranslate2_faster_whisper",
            )
        except AsrTranscriptionError:
            raise
        except Exception as exc:
            raise AsrTranscriptionError(f"WHISPER_ASR_FAILED:{exc}") from exc

    if fallback_hint_ar and fallback_hint_ar.strip():
        cleaned_hint = clean_arabic_medical_utterance(fallback_hint_ar)
        return ElderlyAsrResult(
            raw_transcript_ar=fallback_hint_ar.strip(),
            cleaned_transcript_ar=cleaned_hint,
            language_probability=1.0,
            model_id=cfg.model_id,
            compute_type=cfg.compute_type,
            inference_backend="explicit_transcript_passthrough",
        )

    raise AsrTranscriptionError("AUDIO_OR_TRANSCRIPT_REQUIRED")


__all__ = [
    "AsrTranscriptionError",
    "ElderlyAsrResult",
    "WhisperProfileConfig",
    "resolve_whisper_profile",
    "transcribe_arabic_elderly_audio",
    "io",
]
