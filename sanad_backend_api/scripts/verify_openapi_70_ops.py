"""CI Contract & Implementation Parity Verifier (`v2.5.0-Audited`).

Asserts:
1. Exactly 70 unique `operationId` operations in `openapi.yaml`
2. All 70 `(HTTP_METHOD, /path)` operations are implemented in `app/api/v1/endpoints/*.py`
3. Exactly 35 PostgreSQL tables in `sql/schema.sql` and 35 SQLAlchemy ORM models in `app/models/orm_models.py`
"""

from __future__ import annotations

import pathlib
import re
import sys

import yaml


def verify_contracts(repo_root: pathlib.Path) -> tuple[int, int]:
    openapi_path = repo_root / "sanad_backend_api" / "openapi.yaml"
    schema_path = repo_root / "sanad_backend_api" / "sql" / "schema.sql"
    orm_path = repo_root / "sanad_backend_api" / "app" / "models" / "orm_models.py"
    endpoints_dir = repo_root / "sanad_backend_api" / "app" / "api" / "v1" / "endpoints"

    spec = yaml.safe_load(openapi_path.read_text(encoding="utf-8"))
    spec_ops: dict[tuple[str, str], str] = {}
    for path_str, methods in spec.get("paths", {}).items():
        for method, meta in methods.items():
            if method.lower() in ("get", "post", "put", "patch", "delete"):
                oid = meta.get("operationId")
                if not oid:
                    raise AssertionError(f"Missing operationId on {method.upper()} {path_str}")
                spec_ops[(method.upper(), path_str)] = oid

    if len(spec_ops) != 70:
        raise AssertionError(f"Expected 70 OpenAPI operations, found {len(spec_ops)}")
    if len(set(spec_ops.values())) != 70:
        raise AssertionError("Duplicate operationId detected in openapi.yaml")

    implemented_ops: set[tuple[str, str]] = set()
    decorator_re = re.compile(
        r'@router\.(get|post|put|patch|delete)\(\s*"([^"]+)"',
        re.M,
    )
    for router_file in sorted(endpoints_dir.glob("*.py")):
        src = router_file.read_text(encoding="utf-8")
        for m in decorator_re.finditer(src):
            implemented_ops.add((m.group(1).upper(), m.group(2)))

    missing_ops = sorted(set(spec_ops.keys()) - implemented_ops)
    if missing_ops:
        raise AssertionError(
            f"Missing {len(missing_ops)} OpenAPI routes in FastAPI routers: {missing_ops}"
        )

    schema_text = schema_path.read_text(encoding="utf-8")
    tables = re.findall(
        r"CREATE\s+TABLE\s+(?:IF\s+NOT\s+EXISTS\s+)?([a-z0-9_]+)\s*\(",
        schema_text,
        re.I,
    )
    if len(tables) != 35:
        raise AssertionError(f"Expected 35 PostgreSQL tables in schema.sql, found {len(tables)}")

    orm_text = orm_path.read_text(encoding="utf-8")
    orm_tables = re.findall(r'__tablename__\s*=\s*"([a-z0-9_]+)"', orm_text)
    if len(orm_tables) != 35 or set(orm_tables) != set(tables):
        raise AssertionError(
            f"ORM table mismatch: SQL={len(tables)} vs ORM={len(orm_tables)} "
            f"(diff={set(tables) ^ set(orm_tables)})"
        )

    return len(spec_ops), len(tables)


if __name__ == "__main__":
    root = pathlib.Path(__file__).resolve().parents[2]
    ops_count, tables_count = verify_contracts(root)
    print(
        f"VERIFIED_OPENAPI_OPS={ops_count} "
        f"VERIFIED_FASTAPI_IMPLEMENTED_OPS={ops_count} "
        f"VERIFIED_SQL_AND_ORM_TABLES={tables_count}"
    )
    sys.exit(0)
