"""Initial SANAD v2.5.0-Audited 35-Table PostgreSQL 16 Production Schema."""

from __future__ import annotations

import pathlib
from alembic import op

revision = "0001_sanad_v25_35_tables"
down_revision = None
branch_labels = None
depends_on = None


def _split_pg_statements(sql_text: str) -> list[str]:
    """Splits PostgreSQL DDL into individual statements while preserving `$$ ... $$` PL/pgSQL blocks."""
    statements: list[str] = []
    buf: list[str] = []
    in_dollar_quote = False
    i = 0
    n = len(sql_text)
    while i < n:
        if sql_text[i : i + 2] == "$$":
            in_dollar_quote = not in_dollar_quote
            buf.append("$$")
            i += 2
            continue
        ch = sql_text[i]
        if ch == ";" and not in_dollar_quote:
            stmt = "".join(buf).strip()
            if stmt:
                statements.append(stmt)
            buf = []
        else:
            buf.append(ch)
        i += 1
    tail = "".join(buf).strip()
    if tail:
        statements.append(tail)
    return statements


def upgrade() -> None:
    schema_path = pathlib.Path(__file__).resolve().parents[2] / "sql" / "schema.sql"
    sql = schema_path.read_text(encoding="utf-8")
    for stmt in _split_pg_statements(sql):
        op.execute(stmt)


def downgrade() -> None:
    op.execute("DROP SCHEMA public CASCADE; CREATE SCHEMA public;")
