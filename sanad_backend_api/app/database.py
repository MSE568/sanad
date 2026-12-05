"""Async SQLAlchemy 2.0 Engine & Session Factory (`AWS RDS PostgreSQL 16` + `asyncpg`)."""

from __future__ import annotations

import os
from collections.abc import AsyncGenerator
from typing import Any

from app.core.config import settings


def _build_rds_connect_args(db_url: str, ssl_mode: str) -> dict[str, Any]:
    mode = (ssl_mode or "").strip().lower()
    if "rds.amazonaws.com" in db_url or mode in {"require", "verify-ca", "verify-full"}:
        return {"ssl": "require"}
    return {}


try:
    from sqlalchemy.ext.asyncio import (
        AsyncEngine,
        AsyncSession,
        async_sessionmaker,
        create_async_engine,
    )
    from sqlalchemy.orm import DeclarativeBase

    class Base(DeclarativeBase):
        """Base ORM class inherited by all 35 clinical & operational PostgreSQL tables."""

        pass

    engine: AsyncEngine = create_async_engine(
        settings.ASYNC_DATABASE_URL,
        echo=False,
        pool_size=20,
        max_overflow=30,
        pool_timeout=30,
        pool_recycle=1800,
        pool_pre_ping=True,
        connect_args=_build_rds_connect_args(settings.ASYNC_DATABASE_URL, settings.POSTGRES_SSL_MODE),
        future=True,
    )

    AsyncSessionLocal = async_sessionmaker(
        bind=engine,
        class_=AsyncSession,
        expire_on_commit=False,
        autoflush=False,
    )

    async def get_async_db() -> AsyncGenerator[AsyncSession | None, None]:
        """
        Yields a live PostgreSQL AsyncSession with clean rollback on unhandled errors.
        Yields `None` only when `SANAD_USE_LIVE_DB=0` is explicitly set for isolated unit tests.
        """
        if os.getenv("SANAD_USE_LIVE_DB", "1") == "0":
            yield None
            return
        async with AsyncSessionLocal() as session:
            try:
                yield session
            except Exception:
                await session.rollback()
                raise

    get_db = get_async_db

except ImportError:  # pragma: no cover
    Base = object  # type: ignore[assignment,misc]
    engine = None  # type: ignore[assignment]
    AsyncSessionLocal = None  # type: ignore[assignment]

    async def get_async_db() -> AsyncGenerator[Any, None]:
        yield None

    get_db = get_async_db
