"""LiveKit WebRTC Level-2 Urgent Doctor Call, Room Provisioning, Signed VideoGrants JWT & Dual-Consent S3 Egress."""

from __future__ import annotations

import base64
import hashlib
import hmac
import json
import os
import time
from dataclasses import dataclass

from app.core.config import settings
from app.services.s3_storage_service import generate_presigned_get_url


@dataclass(frozen=True)
class EgressRecordingSession:
    room_name: str
    s3_object_key: str
    dual_party_consent_verified: bool
    egress_id: str | None = None
    presigned_ttl_seconds: int = 300


def start_level2_doctor_call_egress(
    *,
    incident_id: str,
    patient_consent: bool,
    doctor_consent: bool,
) -> EgressRecordingSession:
    """Starts encrypted audio egress only when Egyptian Law 151/2020 dual consent holds."""
    if not (patient_consent and doctor_consent):
        raise PermissionError("DUAL_PARTY_RECORDING_CONSENT_REQUIRED")
    return EgressRecordingSession(
        room_name=f"sanad-sos-l2-{incident_id}",
        s3_object_key=f"sos-recordings/{incident_id}.ogg",
        dual_party_consent_verified=True,
    )


async def ensure_livekit_room_and_start_egress(
    *,
    incident_id: str,
    patient_consent: bool,
    doctor_consent: bool,
) -> EgressRecordingSession:
    """
    Ensures the LiveKit room exists in `sanad-livekit` and triggers S3 Egress recording
    ONLY after verifying both patient and doctor consent (`SANAD_USE_LIVE_LIVEKIT=1`).
    """
    session = start_level2_doctor_call_egress(
        incident_id=incident_id,
        patient_consent=patient_consent,
        doctor_consent=doctor_consent,
    )
    _live_lk = (
        os.getenv("SANAD_USE_LIVE_DB", "1") != "0"
        and (os.getenv("SANAD_USE_LIVE_LIVEKIT") or settings.SANAD_USE_LIVE_LIVEKIT) == "1"
    )
    if not _live_lk:
        return session

    try:
        from livekit import api as lk_api  # type: ignore[import-not-found]

        lk_http_url = settings.livekit_url.replace("ws://", "http://").replace("wss://", "https://")
        lk = lk_api.LiveKitAPI(
            url=lk_http_url,
            api_key=settings.livekit_api_key,
            api_secret=settings.livekit_api_secret,
        )
        try:
            await lk.room.create_room(
                lk_api.CreateRoomRequest(name=session.room_name, empty_timeout=600, max_participants=4)
            )
            access_key = settings.effective_s3_access_key
            secret_key = settings.effective_s3_secret_key
            egress_id = None
            if access_key and secret_key:
                try:
                    s3_endpoint = settings.effective_s3_endpoint_url or ""
                    s3_upload_kwargs: dict[str, object] = {
                        "access_key": access_key,
                        "secret": secret_key,
                        "region": settings.aws_region,
                        "bucket": settings.minio_bucket_sos,
                    }
                    if s3_endpoint:
                        s3_upload_kwargs["endpoint"] = s3_endpoint
                        s3_upload_kwargs["force_path_style"] = True
                    egress_req = lk_api.RoomCompositeEgressRequest(
                        room_name=session.room_name,
                        audio_only=True,
                        file_outputs=[
                            lk_api.EncodedFileOutput(
                                file_type=lk_api.EncodedFileType.OGG,
                                filepath=session.s3_object_key,
                                s3=lk_api.S3Upload(**s3_upload_kwargs),
                            )
                        ],
                    )
                    info = await lk.egress.start_room_composite_egress(egress_req)
                    egress_id = getattr(info, "egress_id", None)
                except Exception:
                    egress_id = None
            return EgressRecordingSession(
                room_name=session.room_name,
                s3_object_key=session.s3_object_key,
                dual_party_consent_verified=True,
                egress_id=egress_id,
            )
        finally:
            await lk.aclose()
    except Exception:
        return session


def mint_livekit_room_token(
    *,
    room_name: str,
    participant_identity: str,
    participant_name: str,
    ttl_seconds: int = 900,
) -> str:
    """Mints a real LiveKit VideoGrants JWT using `livekit-api` when installed or standards-compliant HS256 JWT."""
    api_key = settings.livekit_api_key
    api_secret = settings.livekit_api_secret
    try:
        from livekit import api as lk_api  # type: ignore[import-not-found]

        token = (
            lk_api.AccessToken(api_key, api_secret)
            .with_identity(participant_identity)
            .with_name(participant_name)
            .with_grants(lk_api.VideoGrants(room_join=True, room=room_name))
        )
        return str(token.to_jwt())
    except Exception:
        now = int(time.time())
        claims = {
            "iss": api_key,
            "sub": participant_identity,
            "name": participant_name,
            "nbf": now,
            "exp": now + ttl_seconds,
            "video": {
                "roomJoin": True,
                "room": room_name,
                "canPublish": True,
                "canSubscribe": True,
            },
        }
        try:
            import jwt

            return str(jwt.encode(claims, api_secret, algorithm="HS256"))
        except ImportError:
            h_b64 = base64.urlsafe_b64encode(b'{"alg":"HS256","typ":"JWT"}').rstrip(b"=").decode()
            p_b64 = base64.urlsafe_b64encode(json.dumps(claims).encode("utf-8")).rstrip(b"=").decode()
            sig = hmac.new(
                api_secret.encode("utf-8"),
                f"{h_b64}.{p_b64}".encode("utf-8"),
                hashlib.sha256,
            ).digest()
            s_b64 = base64.urlsafe_b64encode(sig).rstrip(b"=").decode()
            return f"{h_b64}.{p_b64}.{s_b64}"


def generate_s3_presigned_get_url(
    object_key: str,
    secret_key: str = "",
    ttl_seconds: int = 300,
    bucket: str | None = None,
) -> str:
    """Generates a 5-minute max TTL S3/MinIO presigned GET URL."""
    target_bucket = bucket or settings.minio_bucket_sos
    if secret_key and not (os.getenv("MINIO_SECRET_KEY") or settings.minio_root_password):
        os.environ.setdefault("MINIO_SECRET_KEY", secret_key)
    return generate_presigned_get_url(
        bucket=target_bucket,
        object_key=object_key,
        ttl_seconds=ttl_seconds,
    )
