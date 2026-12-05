"""SANAD Production FastAPI Entrypoint (`v2.5.0-Audited` — All 70 OpenAPI Operations + Live PostgreSQL + Socket.IO Hub)."""

from __future__ import annotations

import asyncio
import contextlib
import os
from typing import Any

from app.core.config import settings
from app.core.metrics import metrics_registry
from app.core.security import (
    biometric_nonce_store,
    compute_totp_6digit,
    enforce_care_circle_abac,
    require_admin_totp_amr,
)

nonce_store = biometric_nonce_store


def build_health_payload() -> dict[str, Any]:
    return {
        "status": "healthy",
        "service": settings.app_name,
        "version": settings.version,
        "timezone": settings.timezone_iana,
        "openapi_operations_count": 70,
        "postgresql_tables_count": 35,
        "socketio_canonical_events_count": 6,
    }


try:
    from fastapi import FastAPI, HTTPException, status
    from fastapi.middleware.cors import CORSMiddleware
    from fastapi.responses import PlainTextResponse

    from app.api.v1 import api_v1_router
    from app.database import AsyncSessionLocal
    from app.sockets.realtime_hub import redis_client, sio, start_worker_eviction_listener

    def _live_redis_enabled() -> bool:
        return (
            os.getenv("SANAD_USE_LIVE_DB", "1") != "0"
            and (os.getenv("SANAD_USE_LIVE_REDIS") or settings.SANAD_USE_LIVE_REDIS) == "1"
        )

    @contextlib.asynccontextmanager
    async def _lifespan(_app: FastAPI):  # type: ignore[no-untyped-def]
        settings.validate_production_secrets()
        evict_task = None
        if _live_redis_enabled():
            evict_task = asyncio.create_task(start_worker_eviction_listener())
        try:
            yield
        finally:
            if evict_task is not None:
                evict_task.cancel()
                with contextlib.suppress(asyncio.CancelledError):
                    await evict_task

    fastapi_app = FastAPI(
        title=settings.app_name,
        version=settings.version,
        openapi_url="/api/v1/openapi.json",
        lifespan=_lifespan,
    )
    fastapi_app.add_middleware(
        CORSMiddleware,
        allow_origins=settings.CORS_ALLOWED_ORIGINS,
        allow_credentials=True,
        allow_methods=["*"],
        allow_headers=["*"],
    )

    @fastapi_app.get("/health")
    async def health_root() -> dict[str, Any]:
        return build_health_payload()

    @fastapi_app.get("/api/v1/health/live")
    async def health_live() -> dict[str, Any]:
        return build_health_payload()

    @fastapi_app.get("/api/v1/health/ready")
    async def health_ready() -> dict[str, Any]:
        checks: dict[str, str] = {"database": "disabled", "redis": "disabled"}
        if os.getenv("SANAD_USE_LIVE_DB", "1") != "0" and AsyncSessionLocal is not None:
            try:
                from sqlalchemy import text

                async with AsyncSessionLocal() as session:
                    await session.execute(text("SELECT 1"))
                checks["database"] = "ok"
            except Exception as exc:
                raise HTTPException(
                    status_code=status.HTTP_503_SERVICE_UNAVAILABLE,
                    detail={"ready": False, "database": f"error:{exc}"},
                ) from exc
        if _live_redis_enabled() and redis_client is not None:
            try:
                await redis_client.ping()
                checks["redis"] = "ok"
            except Exception as exc:
                raise HTTPException(
                    status_code=status.HTTP_503_SERVICE_UNAVAILABLE,
                    detail={"ready": False, "redis": f"error:{exc}"},
                ) from exc
        return {**build_health_payload(), "ready": True, "checks": checks}

    @fastapi_app.get("/metrics", response_class=PlainTextResponse)
    async def prometheus_metrics() -> str:
        return metrics_registry.render_prometheus_text()

    fastapi_app.include_router(api_v1_router)

    if sio is not None:
        import socketio

        sio_asgi = socketio.ASGIApp(sio, socketio_path="")
        fastapi_app.mount("/socket.io", sio_asgi)

    app = fastapi_app

except ImportError:  # pragma: no cover
    app = None  # type: ignore[assignment]
    fastapi_app = None  # type: ignore[assignment]

__all__ = [
    "app",
    "fastapi_app",
    "build_health_payload",
    "compute_totp_6digit",
    "enforce_care_circle_abac",
    "require_admin_totp_amr",
    "nonce_store",
]
