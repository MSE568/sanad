"""Loop-Safe AsyncSession Factory for Celery Sync Workers (`NullPool` per execution)."""

from __future__ import annotations

import asyncio
import os
from collections.abc import Awaitable, Callable
from typing import Any, TypeVar

from app.core.config import settings
from app.database import _build_rds_connect_args

T = TypeVar("T")


async def run_with_worker_db(fn: Callable[[Any], Awaitable[T]]) -> T:
    if os.getenv("SANAD_USE_LIVE_DB", "1") == "0":
        return await fn(None)

    from sqlalchemy.ext.asyncio import AsyncSession, async_sessionmaker, create_async_engine
    from sqlalchemy.pool import NullPool

    worker_engine = create_async_engine(
        settings.DATABASE_URL,
        poolclass=NullPool,
        connect_args=_build_rds_connect_args(settings.DATABASE_URL, settings.POSTGRES_SSL_MODE),
        future=True,
    )
    session_factory = async_sessionmaker(
        bind=worker_engine,
        class_=AsyncSession,
        expire_on_commit=False,
        autoflush=False,
    )
    try:
        async with session_factory() as session:
            return await fn(session)
    finally:
        await worker_engine.dispose()


def run_worker_sync(coro_fn: Callable[[], Awaitable[T]]) -> T:
    return asyncio.run(coro_fn())
