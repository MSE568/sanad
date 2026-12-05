"""Pytest bootstrap ensuring repo root and backend package paths resolve in CI and local runs."""

from __future__ import annotations

import os
import pathlib
import sys

os.environ.setdefault("SANAD_USE_LIVE_DB", "0")
os.environ.setdefault("SANAD_USE_LIVE_REDIS", "0")

_REPO_ROOT = pathlib.Path(__file__).resolve().parents[2]
_BACKEND_DIR = _REPO_ROOT / "sanad_backend_api"
for _path in (str(_REPO_ROOT), str(_BACKEND_DIR)):
    if _path not in sys.path:
        sys.path.insert(0, _path)
