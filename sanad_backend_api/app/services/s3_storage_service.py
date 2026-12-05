"""Amazon S3 / MinIO Object Upload & Presigned GET URL Service (5-min strict TTL, `eu-north-1`)."""

from __future__ import annotations

import asyncio
import hashlib
import hmac
import os
import time
from functools import lru_cache
from typing import Any

from app.core.config import settings


def _get_s3_creds() -> tuple[str | None, str]:
    access_key = (
        os.getenv("AWS_ACCESS_KEY_ID")
        or settings.AWS_ACCESS_KEY_ID
        or os.getenv("S3_ACCESS_KEY")
        or settings.S3_ACCESS_KEY
        or os.getenv("MINIO_ACCESS_KEY")
        or settings.minio_root_user
        or os.getenv("MINIO_ROOT_USER")
    )
    secret_key = (
        os.getenv("AWS_SECRET_ACCESS_KEY")
        or settings.AWS_SECRET_ACCESS_KEY
        or os.getenv("S3_SECRET_KEY")
        or settings.S3_SECRET_KEY
        or os.getenv("MINIO_SECRET_KEY")
        or settings.minio_root_password
        or os.getenv("MINIO_ROOT_PASSWORD")
    )
    return (access_key or None), str(secret_key or settings.jwt_secret_fallback)


def _get_s3_region() -> str:
    return (os.getenv("AWS_REGION") or settings.aws_region or "eu-north-1").strip()


def _get_s3_endpoint(*, public: bool = False) -> str | None:
    override = os.getenv("S3_ENDPOINT_URL")
    if override is not None:
        return override.strip() or None
    effective = settings.effective_s3_endpoint_url
    if effective is None:
        return None
    if public:
        return settings.MINIO_PUBLIC_ENDPOINT_URL or effective
    return effective


def _live_s3_enabled() -> bool:
    if os.getenv("SANAD_USE_LIVE_DB", "1") == "0":
        return False
    access_key, _ = _get_s3_creds()
    live_flag = os.getenv("SANAD_USE_LIVE_S3")
    if live_flag is None:
        live_flag = settings.SANAD_USE_LIVE_S3 if hasattr(settings, "SANAD_USE_LIVE_S3") else "0"
    return bool(access_key and str(live_flag).strip() == "1")


@lru_cache(maxsize=8)
def _boto_client(endpoint_url: str | None, region_name: str, access_key: str, secret_key: str) -> Any:
    import boto3  # type: ignore[import-not-found]
    from botocore.config import Config  # type: ignore[import-not-found]

    if endpoint_url:
        cfg = Config(signature_version="s3v4", s3={"addressing_style": "path"})
        return boto3.client(
            "s3",
            endpoint_url=endpoint_url,
            aws_access_key_id=access_key,
            aws_secret_access_key=secret_key,
            region_name=region_name,
            config=cfg,
        )

    cfg = Config(signature_version="s3v4")
    return boto3.client(
        "s3",
        aws_access_key_id=access_key,
        aws_secret_access_key=secret_key,
        region_name=region_name,
        config=cfg,
    )


def _upload_sync(bucket: str, object_key: str, data: bytes, content_type: str) -> None:
    access_key, secret_key = _get_s3_creds()
    if not access_key:
        raise RuntimeError("S3_CREDENTIALS_NOT_CONFIGURED")
    region = _get_s3_region()
    client = _boto_client(_get_s3_endpoint(public=False), region, access_key, secret_key)
    try:
        client.head_bucket(Bucket=bucket)
    except Exception:
        try:
            if region == "us-east-1":
                client.create_bucket(Bucket=bucket)
            else:
                client.create_bucket(
                    Bucket=bucket,
                    CreateBucketConfiguration={"LocationConstraint": region},
                )
        except Exception:
            pass
    client.put_object(
        Bucket=bucket,
        Key=object_key,
        Body=data,
        ContentType=content_type,
    )


async def upload_bytes_to_s3(
    *,
    bucket: str,
    object_key: str,
    data: bytes,
    content_type: str = "application/octet-stream",
) -> str:
    """Uploads encrypted/binary object to Amazon S3 (or MinIO) when `SANAD_USE_LIVE_S3=1`; returns object key."""
    if _live_s3_enabled():
        await asyncio.to_thread(_upload_sync, bucket, object_key, data, content_type)
    return object_key


def _delete_sync(bucket: str, object_key: str) -> None:
    access_key, secret_key = _get_s3_creds()
    if not access_key or not object_key:
        return
    client = _boto_client(_get_s3_endpoint(public=False), _get_s3_region(), access_key, secret_key)
    client.delete_object(Bucket=bucket, Key=object_key)


async def delete_object_from_s3(*, bucket: str, object_key: str) -> None:
    """Deletes an object from S3 (used for Law 151/2020 PII erasure)."""
    if not object_key or not _live_s3_enabled():
        return
    await asyncio.to_thread(_delete_sync, bucket, object_key)


def generate_presigned_get_url(
    *,
    bucket: str,
    object_key: str,
    ttl_seconds: int = 300,
) -> str:
    """Generates an AWSv4 presigned GET URL clamped <= 300s (native S3 eu-north-1 or MinIO)."""
    clamped_ttl = min(max(int(ttl_seconds), 30), 300)
    access_key, secret_key = _get_s3_creds()
    if access_key and _live_s3_enabled():
        try:
            client = _boto_client(
                _get_s3_endpoint(public=True),
                _get_s3_region(),
                access_key,
                secret_key,
            )
            return str(
                client.generate_presigned_url(
                    "get_object",
                    Params={"Bucket": bucket, "Key": object_key},
                    ExpiresIn=clamped_ttl,
                )
            )
        except Exception:
            pass

    expires = int(time.time()) + clamped_ttl
    sig = hmac.new(
        secret_key.encode("utf-8"),
        f"GET:{bucket}/{object_key}:{expires}".encode("utf-8"),
        hashlib.sha256,
    ).hexdigest()
    base = settings.minio_public_endpoint.rstrip("/")
    return f"{base}/{bucket}/{object_key}?expires={expires}&sig={sig}"
