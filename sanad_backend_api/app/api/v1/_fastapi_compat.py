"""Uses real `fastapi` in Docker/venv and provides a zero-dependency shim for bare stdlib unit tests."""

from __future__ import annotations

from typing import Any

try:
    from fastapi import APIRouter, Body, Depends, Header, HTTPException, Query, Request, status
except ImportError:  # pragma: no cover

    class status:  # type: ignore[no-redef]
        HTTP_200_OK = 200
        HTTP_201_CREATED = 201
        HTTP_202_ACCEPTED = 202
        HTTP_400_BAD_REQUEST = 400
        HTTP_401_UNAUTHORIZED = 401
        HTTP_403_FORBIDDEN = 403
        HTTP_404_NOT_FOUND = 404
        HTTP_409_CONFLICT = 409
        HTTP_422_UNPROCESSABLE_ENTITY = 422
        HTTP_429_TOO_MANY_REQUESTS = 429
        HTTP_503_SERVICE_UNAVAILABLE = 503

    class HTTPException(Exception):  # type: ignore[no-redef]
        def __init__(self, status_code: int, detail: Any = None) -> None:
            super().__init__(f"{status_code}: {detail}")
            self.status_code = status_code
            self.detail = detail

    def Body(default: Any = None, *, default_factory: Any = None, **_: Any) -> Any:  # type: ignore[no-redef]
        return default_factory() if default_factory is not None else default

    def Query(default: Any = None, **_: Any) -> Any:  # type: ignore[no-redef]
        return default

    def Header(default: Any = None, **_: Any) -> Any:  # type: ignore[no-redef]
        return default

    def Depends(dependency: Any = None, **_: Any) -> Any:  # type: ignore[no-redef]
        return None

    class Request:  # type: ignore[no-redef]
        headers: dict[str, str] = {}

        async def json(self) -> dict[str, Any]:
            return {}

        async def form(self) -> dict[str, Any]:
            return {}

    class APIRouter:  # type: ignore[no-redef]
        def __init__(self, prefix: str = "", **_: Any) -> None:
            self.prefix = prefix
            self.routes: list[tuple[str, str, Any]] = []

        def _reg(self, method: str, path: str):
            def _decorator(fn: Any) -> Any:
                self.routes.append((method, f"{self.prefix}{path}", fn))
                return fn

            return _decorator

        def get(self, path: str, **_: Any):
            return self._reg("GET", path)

        def post(self, path: str, **_: Any):
            return self._reg("POST", path)

        def put(self, path: str, **_: Any):
            return self._reg("PUT", path)

        def patch(self, path: str, **_: Any):
            return self._reg("PATCH", path)

        def delete(self, path: str, **_: Any):
            return self._reg("DELETE", path)

        def include_router(self, other: "APIRouter", **_: Any) -> None:
            for m, p, fn in other.routes:
                self.routes.append((m, f"{self.prefix}{p}", fn))


__all__ = ["APIRouter", "Body", "Depends", "Header", "HTTPException", "Query", "Request", "status"]
