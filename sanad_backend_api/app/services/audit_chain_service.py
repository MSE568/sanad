# sanad_backend_api/app/services/audit_chain_service.py
from __future__ import annotations

import hashlib
import inspect
import json
import uuid
from typing import Any

GENESIS_HASH = "GENESIS_" + ("0" * 56)


def compute_audit_entry_hash(
    *,
    stream_key: str,
    prev_hash: str,
    actor_id: str | None,
    patient_id: str | None = None,
    event_category: str = "SOS_EMERGENCY",
    action: str,
    payload: dict[str, Any] | str,
) -> str:
    canonical_payload = (
        payload
        if isinstance(payload, str)
        else json.dumps(payload, sort_keys=True, ensure_ascii=False)
    )
    digest_input = (
        f"{stream_key}|{actor_id}|{patient_id}|{event_category}|"
        f"{action}|{canonical_payload}|{prev_hash}"
    )
    return hashlib.sha256(digest_input.encode("utf-8")).hexdigest()


async def append_tamper_evident_audit_log(
    db: Any,
    actor_user_id: uuid.UUID | None,
    patient_id: uuid.UUID | None,
    event_category: str,
    event_action: str,
    payload_json: dict[str, Any],
    ip_address: str | None = None,
) -> str:
    from sqlalchemy import text

    # Ensure pending ORM inserts (such as a newly registered User) are flushed
    # before raw SQL inserts into audit_logs, preventing FK violations when
    # AsyncSession uses autoflush=False.
    flush_fn = getattr(db, "flush", None)
    if callable(flush_fn):
        maybe_awaitable = flush_fn()
        if inspect.isawaitable(maybe_awaitable):
            await maybe_awaitable

    stream_key = f"PATIENT:{patient_id}" if patient_id else "SYSTEM"

    await db.execute(
        text("SELECT pg_advisory_xact_lock(hashtext(:sk))"), {"sk": stream_key}
    )

    row = (
        await db.execute(
            text(
                "SELECT curr_hash FROM audit_logs WHERE stream_key = :sk ORDER BY id DESC LIMIT 1"
            ),
            {"sk": stream_key},
        )
    ).fetchone()
    prev_hash = row[0] if row else GENESIS_HASH

    canonical_payload = json.dumps(payload_json, sort_keys=True, ensure_ascii=False)
    curr_hash = compute_audit_entry_hash(
        stream_key=stream_key,
        prev_hash=prev_hash,
        actor_id=str(actor_user_id) if actor_user_id else None,
        patient_id=str(patient_id) if patient_id else None,
        event_category=event_category,
        action=event_action,
        payload=canonical_payload,
    )

    await db.execute(
        text(
            """
            INSERT INTO audit_logs (
                stream_key, actor_user_id, patient_id, event_category,
                event_action, payload_json, ip_address, prev_hash, curr_hash
            )
            VALUES (
                :sk, CAST(:actor_id AS uuid), CAST(:pat_id AS uuid), :cat,
                :act, CAST(:payload AS jsonb), :ip, :prev_h, :curr_h
            )
            """
        ),
        {
            "sk": stream_key,
            "actor_id": str(actor_user_id) if actor_user_id else None,
            "pat_id": str(patient_id) if patient_id else None,
            "cat": event_category,
            "act": event_action,
            "payload": canonical_payload,
            "ip": ip_address,
            "prev_h": prev_hash,
            "curr_h": curr_hash,
        },
    )
    return curr_hash
