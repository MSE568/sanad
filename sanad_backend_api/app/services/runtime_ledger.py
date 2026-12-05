"""Stateless Test Ledger & Dose State Machine Exception Helper (Zero Fake Seed Data in Production)."""

from __future__ import annotations

import hashlib
import hmac
import secrets
import threading
import time
import uuid
from datetime import datetime, timezone
from typing import Any

from app.services.audit_chain_service import GENESIS_HASH, compute_audit_entry_hash


class InvalidDoseTransitionError(ValueError):
    """Mirrors PostgreSQL trigger `trg_dose_logs_state_machine` (`SQLSTATE P0001`)."""


def _hash_opaque_secret(secret_value: str) -> str:
    return hashlib.sha256(secret_value.encode("utf-8")).hexdigest()


def _otp_hmac_key() -> bytes:
    from app.core.config import settings

    material = settings.phi_aes256_master_key_base64.strip() or settings.jwt_secret_fallback
    return hashlib.sha256(f"sanad-otp-hmac-v1:{material}".encode("utf-8")).digest()


def hash_otp_code(code: str, user_id: str) -> str:
    digest = hmac.new(_otp_hmac_key(), f"{user_id}:{code.strip()}".encode("utf-8"), hashlib.sha256).hexdigest()
    return f"hmacv1:{digest}"


def verify_otp_code_hash(code: str, user_id: str, stored_hash: str) -> bool:
    cleaned = str(code or "").strip()
    if not cleaned:
        return False
    stored = str(stored_hash or "")
    if stored.startswith("hmacv1:"):
        expected = hash_otp_code(cleaned, user_id)
        return hmac.compare_digest(expected, stored)
    return hmac.compare_digest(_hash_opaque_secret(cleaned), stored)


class SanadRuntimeLedger:
    """
    Lightweight empty state container strictly for explicit isolated unit-test harnesses
    (`SANAD_USE_LIVE_DB=0`). Production runtime persists 100% of entities in PostgreSQL 16.
    Contains ZERO hardcoded personas, medications, vitals, or demo orders.
    """

    MAX_IDEMPOTENCY_ENTRIES = 10_000

    def __init__(self) -> None:
        self._meta_lock = threading.Lock()
        self._stream_locks: dict[str, threading.Lock] = {}
        self._dose_lock = threading.Lock()
        self.reset_empty()

    def reset_empty(self) -> None:
        self.audit_streams: dict[str, list[dict[str, Any]]] = {}
        self.idempotency_responses: dict[str, dict[str, Any]] = {}
        self.otp_challenges: dict[str, dict[str, Any]] = {}
        self.refresh_tokens: dict[str, dict[str, Any]] = {}
        self.revoked_access_jtis: set[str] = set()
        self.used_qr_jtis: set[str] = set()
        self.users: dict[str, dict[str, Any]] = {}
        self.care_circle_links: dict[str, dict[str, Any]] = {}
        self.medications: dict[str, dict[str, Any]] = {}
        self.dose_logs: dict[str, dict[str, Any]] = {}
        self.vitals: list[dict[str, Any]] = []
        self.ble_devices: dict[str, dict[str, Any]] = {}
        self.sos_incidents: dict[str, dict[str, Any]] = {}
        self.ocr_jobs: dict[str, dict[str, Any]] = {}
        self.chat_rooms: dict[str, dict[str, Any]] = {}
        self.chat_messages: dict[str, list[dict[str, Any]]] = {}
        self.doctor_notes: dict[str, dict[str, Any]] = {}
        self.appointments: dict[str, dict[str, Any]] = {}
        self.pharmacy_orders: dict[str, dict[str, Any]] = {}
        self.notifications: dict[str, dict[str, Any]] = {}
        self.pending_doctors: dict[str, dict[str, Any]] = {}
        self.routine_by_patient_date: dict[tuple[str, str], dict[str, bool]] = {}
        self.routine_today: dict[str, bool] = {
            "water_completed": False,
            "movement_completed": False,
            "rest_completed": False,
        }
        self.dead_letters: dict[str, dict[str, Any]] = {}
        self.support_tickets: dict[str, dict[str, Any]] = {}

    def issue_otp_challenge(self, user_id: str, ttl_seconds: int = 300) -> str:
        code = f"{secrets.randbelow(900000) + 100000:06d}"
        self.otp_challenges[user_id] = {
            "code_hash": hash_otp_code(code, user_id),
            "expires_at": time.time() + ttl_seconds,
            "attempts": 0,
            "max_attempts": 5,
        }
        return code

    def verify_otp_challenge(self, user_id: str, provided_code: str) -> bool:
        rec = self.otp_challenges.get(user_id)
        if rec is None:
            return False
        if time.time() > float(rec["expires_at"]):
            self.otp_challenges.pop(user_id, None)
            return False
        if int(rec["attempts"]) >= int(rec["max_attempts"]):
            self.otp_challenges.pop(user_id, None)
            return False
        rec["attempts"] = int(rec["attempts"]) + 1
        code = str(provided_code or "").strip()
        if len(code) != 6 or not code.isdigit():
            return False
        if verify_otp_code_hash(code, user_id, str(rec["code_hash"])):
            self.otp_challenges.pop(user_id, None)
            return True
        return False

    def issue_refresh_token(self, user_id: str, role: str, amr: list[str], ttl_seconds: int = 86400 * 14) -> str:
        raw_token = f"rt_{secrets.token_urlsafe(32)}"
        self.refresh_tokens[_hash_opaque_secret(raw_token)] = {
            "user_id": user_id,
            "role": role,
            "amr": list(amr),
            "revoked": False,
            "expires_at": time.time() + ttl_seconds,
        }
        return raw_token

    def rotate_refresh_token(self, raw_token: str) -> tuple[dict[str, Any], str] | None:
        token_hash = _hash_opaque_secret(raw_token)
        rec = self.refresh_tokens.get(token_hash)
        if rec is None or rec.get("revoked") or time.time() > float(rec.get("expires_at", 0)):
            return None
        rec["revoked"] = True
        new_raw = self.issue_refresh_token(
            user_id=str(rec["user_id"]),
            role=str(rec["role"]),
            amr=list(rec.get("amr") or ["pwd"]),
        )
        return rec, new_raw

    def revoke_refresh_token(self, raw_token: str) -> None:
        rec = self.refresh_tokens.get(_hash_opaque_secret(raw_token))
        if rec is not None:
            rec["revoked"] = True

    def scrub_user_pii(self, user_id: str) -> bool:
        user = self.users.get(user_id)
        if user is None:
            return False
        now_iso = datetime.now(timezone.utc).isoformat()
        user["full_name_ar"] = f"REDACTED_{user_id[:8]}"
        user["phone_e164"] = f"+20000000{secrets.randbelow(9000) + 1000}"
        user["email"] = None
        user["home_address_ar"] = None
        user["last_known_latitude"] = None
        user["last_known_longitude"] = None
        user["password_hash"] = None
        user["admin_totp_secret"] = None
        user["biometric_public_keys"] = {}
        user["is_active"] = False
        user["deleted_at"] = now_iso
        self.otp_challenges.pop(user_id, None)
        for rec in self.refresh_tokens.values():
            if rec.get("user_id") == user_id:
                rec["revoked"] = True
        return True

    def public_user_projection(self, user_dict: dict[str, Any]) -> dict[str, Any]:
        excluded = {"password_hash", "admin_totp_secret", "admin_totp_secret_enc", "biometric_public_keys"}
        return {k: v for k, v in user_dict.items() if k not in excluded}

    async def append_audit_entry(
        self,
        *,
        patient_id: str | None,
        actor_id: str | None,
        event_category: str,
        event_action: str,
        payload_json: dict[str, Any],
    ) -> str:
        stream_key = f"PATIENT:{patient_id}" if patient_id else "SYSTEM"
        with self._meta_lock:
            lock = self._stream_locks.setdefault(stream_key, threading.Lock())
        with lock:
            chain = self.audit_streams.setdefault(stream_key, [])
            prev_hash = chain[-1]["curr_hash"] if chain else GENESIS_HASH
            curr_hash = compute_audit_entry_hash(
                stream_key=stream_key,
                prev_hash=prev_hash,
                actor_id=actor_id,
                patient_id=patient_id,
                event_category=event_category,
                action=event_action,
                payload=payload_json,
            )
            chain.append(
                {
                    "id": len(chain) + 1,
                    "stream_key": stream_key,
                    "actor_user_id": actor_id,
                    "patient_id": patient_id,
                    "event_category": event_category,
                    "event_action": event_action,
                    "payload_json": payload_json,
                    "prev_hash": prev_hash,
                    "curr_hash": curr_hash,
                }
            )
            return curr_hash

    async def transition_dose_status(
        self,
        *,
        dose_log_id: str,
        medication_id: str,
        new_status: str,
        idempotency_key: str | None = None,
    ) -> dict[str, Any]:
        allowed_statuses = {"PENDING_CONFIRMATION", "TAKEN", "SNOOZED_15M", "SKIPPED", "MISSED_ESCALATED"}
        if new_status not in allowed_statuses:
            raise InvalidDoseTransitionError(f"INVALID_DOSE_STATUS:{new_status}")

        with self._dose_lock:
            if idempotency_key and idempotency_key in self.idempotency_responses:
                return self.idempotency_responses[idempotency_key]

            dose = self.dose_logs.setdefault(
                dose_log_id,
                {"id": dose_log_id, "medication_id": medication_id, "status": "PENDING_CONFIRMATION", "snooze_count": 0},
            )
            old_status = dose["status"]
            if old_status == "TAKEN" and new_status in (
                "PENDING_CONFIRMATION",
                "SNOOZED_15M",
                "MISSED_ESCALATED",
                "SKIPPED",
            ):
                raise InvalidDoseTransitionError(
                    f"INVALID_DOSE_TRANSITION: Cannot revert TAKEN dose {dose_log_id} to {new_status}"
                )

            if new_status == "SNOOZED_15M":
                if int(dose.get("snooze_count", 0)) >= 2:
                    raise InvalidDoseTransitionError("MAX_SNOOZE_LIMIT_EXCEEDED")
                dose["snooze_count"] = int(dose.get("snooze_count", 0)) + 1

            was_already_taken = old_status == "TAKEN"
            dose["status"] = new_status
            med = self.medications.get(medication_id)
            remaining = med["stock_pills_remaining"] if med else 0
            if new_status == "TAKEN" and not was_already_taken and med is not None:
                med["stock_pills_remaining"] = max(0, int(med["stock_pills_remaining"]) - 1)
                remaining = med["stock_pills_remaining"]

            response = {
                "dose_log_id": dose_log_id,
                "medication_id": medication_id,
                "status": dose["status"],
                "snooze_count": dose["snooze_count"],
                "remaining_stock_units": remaining,
                "idempotent_replay": False,
            }
            if idempotency_key:
                if len(self.idempotency_responses) >= self.MAX_IDEMPOTENCY_ENTRIES:
                    oldest = next(iter(self.idempotency_responses))
                    self.idempotency_responses.pop(oldest, None)
                self.idempotency_responses[idempotency_key] = {**response, "idempotent_replay": True}
            return response


ledger = SanadRuntimeLedger()
__all__ = ["InvalidDoseTransitionError", "SanadRuntimeLedger", "ledger", "uuid"]
