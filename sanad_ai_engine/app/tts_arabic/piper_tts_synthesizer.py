"""Piper ONNX Arabic Elderly-Friendly TTS Synthesizer (`ar_JO-kareem-medium` — Singleton Cached `< 45ms` CPU)."""

from __future__ import annotations

import io
import os
import threading
import wave
from dataclasses import dataclass
from pathlib import Path
from typing import Any


class TtsEngineUnavailableError(RuntimeError):
    """Raised when no real Arabic Piper ONNX voice model is loaded (never emits fake audio!)."""


@dataclass(frozen=True)
class PiperTtsConfig:
    voice_model: str = "ar_JO-kareem-medium.onnx"
    sample_rate_hz: int = 22050
    length_scale: float = 1.12  # Slightly slower, crystal-clear cadence for older adults
    noise_scale: float = 0.667


DEFAULT_PIPER_CONFIG = PiperTtsConfig()
_PIPER_CACHE_LOCK = threading.Lock()
_PIPER_VOICE_CACHE: dict[str, Any] = {}

_PIPER_HF_BASE = "https://huggingface.co/rhasspy/piper-voices/resolve/v1.0.0/ar/ar_JO/kareem/medium"


def ensure_piper_voice_downloaded(model_dir: str | Path) -> Path:
    """Downloads `ar_JO-kareem-medium.onnx` + `.onnx.json` into `model_dir` if missing."""
    target_dir = Path(model_dir)
    target_dir.mkdir(parents=True, exist_ok=True)
    onnx_file = target_dir / DEFAULT_PIPER_CONFIG.voice_model
    json_file = target_dir / f"{DEFAULT_PIPER_CONFIG.voice_model}.json"
    if onnx_file.is_file() and json_file.is_file():
        return onnx_file

    import httpx

    for fname in (DEFAULT_PIPER_CONFIG.voice_model, f"{DEFAULT_PIPER_CONFIG.voice_model}.json"):
        dest = target_dir / fname
        if dest.is_file():
            continue
        with httpx.Client(timeout=120.0, follow_redirects=True) as client:
            resp = client.get(f"{_PIPER_HF_BASE}/{fname}")
            resp.raise_for_status()
            dest.write_bytes(resp.content)
    return onnx_file


def _resolve_piper_model_path(config: PiperTtsConfig) -> str:
    env_p = os.getenv("SANAD_PIPER_MODEL_PATH", "").strip()
    if env_p and os.path.exists(env_p):
        return env_p
    candidates = [
        Path("/app/models") / config.voice_model,
        Path("/content/models") / config.voice_model,
        Path(__file__).resolve().parents[2] / "models" / config.voice_model,
    ]
    for c in candidates:
        if c.exists():
            return str(c)
    if os.getenv("SANAD_PIPER_AUTO_DOWNLOAD", "0") == "1":
        target_dir = Path(env_p).parent if env_p else Path(__file__).resolve().parents[2] / "models"
        return str(ensure_piper_voice_downloaded(target_dir))
    return env_p or str(candidates[0])


def _get_cached_piper_voice(onnx_path: str) -> Any | None:
    if not os.path.exists(onnx_path):
        return None
    with _PIPER_CACHE_LOCK:
        if onnx_path in _PIPER_VOICE_CACHE:
            return _PIPER_VOICE_CACHE[onnx_path]
        try:
            from piper.voice import PiperVoice  # type: ignore

            voice = PiperVoice.load(onnx_path)
            _PIPER_VOICE_CACHE[onnx_path] = voice
            return voice
        except Exception:
            return None


def synthesize_arabic_speech_wav(
    text_ar: str,
    config: PiperTtsConfig = DEFAULT_PIPER_CONFIG,
    *,
    length_scale_override: float | None = None,
) -> bytes:
    """Synthesizes natural Arabic speech via cached `piper-tts` ONNX (`ar_JO-kareem-medium`)."""
    onnx_path = _resolve_piper_model_path(config)
    voice = _get_cached_piper_voice(onnx_path)
    if voice is None:
        raise TtsEngineUnavailableError(
            f"PIPER_VOICE_MODEL_NOT_FOUND:{onnx_path} — mount model or set SANAD_PIPER_AUTO_DOWNLOAD=1"
        )
    buf = io.BytesIO()
    with wave.open(buf, "wb") as wav_file:
        l_scale = float(length_scale_override) if length_scale_override else config.length_scale
        try:
            from piper.config import SynthesisConfig  # type: ignore

            syn_cfg = SynthesisConfig(length_scale=l_scale, noise_scale=config.noise_scale)
            voice.synthesize_wav(text_ar, wav_file, syn_config=syn_cfg)
        except Exception:
            voice.synthesize(
                text_ar,
                wav_file,
                length_scale=l_scale,
                noise_scale=config.noise_scale,
            )
    return buf.getvalue()
