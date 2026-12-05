"""SANAD Colab / GPU AI Engine Server (`--port 8082` — Whisper ASR + JointMARBERT + Qwen2-VL LASA OCR + Piper TTS)."""

from __future__ import annotations

import base64
import binascii
import hmac
import os
from typing import Any

from app.asr_whisper.faster_whisper_engine import (
    AsrTranscriptionError,
    resolve_whisper_profile,
    transcribe_arabic_elderly_audio,
)
from app.models.joint_marbert import (
    BIO_SLOT_TAGS,
    CANONICAL_INTENTS,
    predict_egyptian_medical_intent,
)
from app.services.ocr_vllm_service import (
    OcrEngineUnavailableError,
    extract_prescription_via_vllm,
    verify_ocr_extracted_line,
)
from app.tts_arabic.piper_tts_synthesizer import (
    DEFAULT_PIPER_CONFIG,
    TtsEngineUnavailableError,
    synthesize_arabic_speech_wav,
)

_MAX_B64_CHARS = 20 * 1024 * 1024


def build_ai_health_status() -> dict[str, Any]:
    hw = os.getenv("SANAD_AI_PROFILE", "T4_DEFENSE")
    whisper_cfg = resolve_whisper_profile(hw)
    return {
        "status": "healthy",
        "service": "sanad-ai-engine",
        "version": "2.5.0-Audited",
        "hardware_profile": whisper_cfg.hardware_profile,
        "whisper_model": whisper_cfg.model_id,
        "nlu_backbone": "UBC-NLP/MARBERTv2",
        "ocr_backend": "local_qwen2vl" if os.getenv("SANAD_USE_LOCAL_QWEN2VL", "0") == "1" else "vllm_remote",
        "intents_count": len(CANONICAL_INTENTS),
        "bio_slots_count": len(BIO_SLOT_TAGS),
        "tts_voice": DEFAULT_PIPER_CONFIG.voice_model,
    }


def _decode_base64_safe(raw_b64: str) -> bytes:
    if not raw_b64:
        return b""
    if len(raw_b64) > _MAX_B64_CHARS:
        raise ValueError("BASE64_PAYLOAD_TOO_LARGE")
    try:
        return base64.b64decode(raw_b64, validate=True)
    except (binascii.Error, ValueError) as exc:
        raise ValueError("INVALID_BASE64_ENCODING") from exc


try:
    from fastapi import Depends, FastAPI, File, Form, Header, HTTPException, UploadFile, status

    app = FastAPI(title="SANAD AI Engine", version="2.5.0-Audited")

    async def verify_ai_api_key(x_sanad_ai_key: str | None = Header(default=None)) -> None:
        expected = os.getenv("AI_ENGINE_API_KEY", "").strip()
        if not expected:
            if os.getenv("SANAD_ENV", "development").strip().lower() == "production":
                raise HTTPException(
                    status_code=status.HTTP_503_SERVICE_UNAVAILABLE,
                    detail="AI_ENGINE_API_KEY_NOT_CONFIGURED",
                )
            return
        if not hmac.compare_digest(str(x_sanad_ai_key or ""), expected):
            raise HTTPException(status_code=status.HTTP_401_UNAUTHORIZED, detail="INVALID_AI_ENGINE_API_KEY")

    @app.get("/health")
    async def health() -> dict[str, Any]:
        return build_ai_health_status()

    @app.post("/api/v1/ai/asr", dependencies=[Depends(verify_ai_api_key)])
    async def run_asr(payload: dict[str, Any]) -> dict[str, Any]:
        try:
            audio_bytes = _decode_base64_safe(str(payload.get("audio_wav_base64", "")))
        except ValueError as exc:
            raise HTTPException(status_code=status.HTTP_422_UNPROCESSABLE_ENTITY, detail=str(exc)) from exc
        try:
            asr = transcribe_arabic_elderly_audio(audio_bytes, fallback_hint_ar=payload.get("hint_text_ar"))
        except AsrTranscriptionError as exc:
            raise HTTPException(status_code=status.HTTP_503_SERVICE_UNAVAILABLE, detail=str(exc)) from exc
        return {
            "raw_transcript_ar": asr.raw_transcript_ar,
            "cleaned_transcript_ar": asr.cleaned_transcript_ar,
            "language_probability": asr.language_probability,
            "model_id": asr.model_id,
            "inference_backend": asr.inference_backend,
        }

    @app.post("/api/v1/ai/nlu", dependencies=[Depends(verify_ai_api_key)])
    @app.post("/ai/nlu/predict", dependencies=[Depends(verify_ai_api_key)])
    async def run_nlu(payload: dict[str, Any]) -> dict[str, Any]:
        text = str(payload.get("text") or payload.get("transcript_ar") or "").strip()
        if not text:
            raise HTTPException(status_code=status.HTTP_422_UNPROCESSABLE_ENTITY, detail="TEXT_REQUIRED")
        pred = predict_egyptian_medical_intent(text, patient_name_ar=payload.get("patient_name_ar"))
        return {
            "transcript": text,
            "normalized_text": pred.normalized_text,
            "intent": pred.intent,
            "confidence": pred.confidence,
            "slots": pred.slots,
            "bio_tags": pred.bio_tags,
            "tts_reply_ar": pred.spoken_reply_ar,
            "spoken_reply_ar": pred.spoken_reply_ar,
            "inference_backend": pred.inference_backend,
        }

    @app.post("/ai/voice/command", dependencies=[Depends(verify_ai_api_key)])
    async def run_voice_multipart(
        audio: UploadFile | None = File(default=None),
        transcript: str = Form(default=""),
        patient_name_ar: str | None = Form(default=None),
    ) -> dict[str, Any]:
        audio_bytes = await audio.read() if audio is not None else b""
        try:
            asr = transcribe_arabic_elderly_audio(audio_bytes, fallback_hint_ar=transcript)
        except AsrTranscriptionError as exc:
            raise HTTPException(status_code=status.HTTP_503_SERVICE_UNAVAILABLE, detail=str(exc)) from exc
        nlu = predict_egyptian_medical_intent(asr.cleaned_transcript_ar, patient_name_ar=patient_name_ar)
        audio_wav_b64: str | None = None
        try:
            wav_bytes = synthesize_arabic_speech_wav(nlu.spoken_reply_ar)
            audio_wav_b64 = base64.b64encode(wav_bytes).decode("ascii")
        except TtsEngineUnavailableError:
            audio_wav_b64 = None
        return {
            "transcript": asr.raw_transcript_ar,
            "normalized_text": nlu.normalized_text,
            "intent": nlu.intent,
            "confidence": nlu.confidence,
            "slots": nlu.slots,
            "tts_reply_ar": nlu.spoken_reply_ar,
            "tts_audio_base64": audio_wav_b64,
            "audio_wav_base64": audio_wav_b64,
            "inference_backend": nlu.inference_backend,
        }

    @app.post("/api/v1/ai/voice-pipeline", dependencies=[Depends(verify_ai_api_key)])
    @app.post("/v1/voice/nlu", dependencies=[Depends(verify_ai_api_key)])
    async def run_full_voice_pipeline(payload: dict[str, Any]) -> dict[str, Any]:
        try:
            raw_b64 = str(payload.get("audio_wav_base64") or payload.get("audio_base64") or "")
            audio_bytes = _decode_base64_safe(raw_b64)
        except ValueError as exc:
            raise HTTPException(status_code=status.HTTP_422_UNPROCESSABLE_ENTITY, detail=str(exc)) from exc
        try:
            asr = transcribe_arabic_elderly_audio(audio_bytes, fallback_hint_ar=payload.get("transcript_ar"))
        except AsrTranscriptionError as exc:
            raise HTTPException(status_code=status.HTTP_503_SERVICE_UNAVAILABLE, detail=str(exc)) from exc
        nlu = predict_egyptian_medical_intent(asr.cleaned_transcript_ar, patient_name_ar=payload.get("patient_name_ar"))
        try:
            wav_bytes = synthesize_arabic_speech_wav(nlu.spoken_reply_ar)
            wav_b64 = base64.b64encode(wav_bytes).decode("ascii")
        except TtsEngineUnavailableError as exc:
            raise HTTPException(status_code=status.HTTP_503_SERVICE_UNAVAILABLE, detail=str(exc)) from exc
        return {
            "transcript_ar": asr.raw_transcript_ar,
            "normalized_text": nlu.normalized_text,
            "intent": nlu.intent,
            "confidence": nlu.confidence,
            "slots": nlu.slots,
            "spoken_reply_ar": nlu.spoken_reply_ar,
            "tts_wav_base64": wav_b64,
        }

    @app.post("/ai/ocr/extract", dependencies=[Depends(verify_ai_api_key)])
    async def run_ocr_multipart(file: UploadFile = File(...)) -> dict[str, Any]:
        img_bytes = await file.read()
        try:
            items = await extract_prescription_via_vllm(img_bytes)
        except OcrEngineUnavailableError as exc:
            raise HTTPException(status_code=status.HTTP_503_SERVICE_UNAVAILABLE, detail=str(exc)) from exc
        return {"items": items, "count": len(items)}

    @app.post("/api/v1/ai/ocr-verify-line", dependencies=[Depends(verify_ai_api_key)])
    async def run_ocr_verify(payload: dict[str, Any]) -> dict[str, Any]:
        raw_drug = str(payload.get("raw_drug_text") or "").strip()
        if not raw_drug:
            raise HTTPException(status_code=status.HTTP_422_UNPROCESSABLE_ENTITY, detail="RAW_DRUG_TEXT_REQUIRED")
        res = verify_ocr_extracted_line(raw_drug_text=raw_drug, extracted_strength_mg=payload.get("extracted_strength_mg"))
        return {
            "matched_trade_name_ar": res.matched_trade_name_ar,
            "matched_atc_codes": res.matched_atc_codes,
            "similarity_percent": res.similarity_percent,
            "verification_state": res.verification_state,
            "lasa_warning_ar": res.lasa_warning_ar,
            "candidate_strengths": res.candidate_strengths,
        }

    @app.post("/api/v1/ai/ocr-scan", dependencies=[Depends(verify_ai_api_key)])
    @app.post("/v1/ocr/prescription", dependencies=[Depends(verify_ai_api_key)])
    async def run_ocr_scan(payload: dict[str, Any]) -> dict[str, Any]:
        try:
            img_bytes = _decode_base64_safe(str(payload.get("image_base64", "")))
        except ValueError as exc:
            raise HTTPException(status_code=status.HTTP_422_UNPROCESSABLE_ENTITY, detail=str(exc)) from exc
        try:
            items = await extract_prescription_via_vllm(img_bytes)
        except OcrEngineUnavailableError as exc:
            raise HTTPException(status_code=status.HTTP_503_SERVICE_UNAVAILABLE, detail=str(exc)) from exc
        return {"items": items, "count": len(items)}

    @app.post("/api/v1/ai/tts", dependencies=[Depends(verify_ai_api_key)])
    @app.post("/v1/voice/tts", dependencies=[Depends(verify_ai_api_key)])
    @app.post("/ai/tts", dependencies=[Depends(verify_ai_api_key)])
    async def run_piper_tts(payload: dict[str, Any]) -> dict[str, Any]:
        text_ar = str(payload.get("text_ar") or "").strip()
        if not text_ar:
            raise HTTPException(status_code=status.HTTP_422_UNPROCESSABLE_ENTITY, detail="TEXT_AR_REQUIRED")
        try:
            speed = float(payload.get("speed", 0.92))
            length_scale = max(0.75, min(1.5, 1.0 / max(speed, 0.5)))
            wav_bytes = synthesize_arabic_speech_wav(text_ar, length_scale_override=length_scale)
        except TtsEngineUnavailableError as exc:
            raise HTTPException(status_code=status.HTTP_503_SERVICE_UNAVAILABLE, detail=str(exc)) from exc
        return {
            "voice_model": DEFAULT_PIPER_CONFIG.voice_model,
            "audio_wav_base64": base64.b64encode(wav_bytes).decode("ascii"),
        }

except ImportError:  # pragma: no cover
    app = None
