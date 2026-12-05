"""Extended security, auth lifecycle, Law 151/2020 erasure, and contract tests for SANAD."""

from __future__ import annotations

import os
import pathlib
import sys
import unittest
from unittest.mock import patch

os.environ.setdefault("SANAD_USE_LIVE_DB", "0")

REPO_ROOT = pathlib.Path(__file__).resolve().parents[2]
BACKEND_DIR = REPO_ROOT / "sanad_backend_api"
if str(BACKEND_DIR) not in sys.path:
    sys.path.insert(0, str(BACKEND_DIR))

from app.api.v1._fastapi_compat import HTTPException  # noqa: E402
from app.api.v1.endpoints.auth_and_users_router import (  # noqa: E402
    erase_user_account_pii,
    login_user,
    refresh_access_token,
    register_user,
)
from app.core.security import (  # noqa: E402
    AuthenticatedContext,
    RequireCareCirclePermission,
    SecurityViolationError,
    decode_and_verify_jwt,
    verify_jwt_sync,
)
from app.services.runtime_ledger import (  # noqa: E402
    SanadRuntimeLedger,
    hash_otp_code,
    ledger,
    verify_otp_code_hash,
)


def _run(coro):
    try:
        coro.send(None)
        raise AssertionError("Unexpected suspension inside unit coroutine")
    except StopIteration as stop:
        return stop.value


async def _noop_constant_time_pad(*_args, **_kwargs) -> None:
    return None


class SecurityAndContractsExtendedTests(unittest.TestCase):
    def test_otp_hmac_salted_per_user_and_locks_after_five_wrong_attempts(self) -> None:
        local = SanadRuntimeLedger()
        uid_a = "user-alpha-001"
        uid_b = "user-beta-002"

        # Same numeric code produces different per-user HMAC digests
        h_a = hash_otp_code("482910", uid_a)
        h_b = hash_otp_code("482910", uid_b)
        self.assertTrue(h_a.startswith("hmacv1:"))
        self.assertNotEqual(h_a, h_b)
        self.assertTrue(verify_otp_code_hash("482910", uid_a, h_a))
        self.assertFalse(verify_otp_code_hash("482910", uid_b, h_a))

        # 5 wrong OTP attempts invalidate challenge; 6th attempt even with right code fails
        real_code = local.issue_otp_challenge(uid_a, ttl_seconds=300)
        wrong_code = "000000" if real_code != "000000" else "999999"
        for _ in range(5):
            self.assertFalse(local.verify_otp_challenge(uid_a, wrong_code))
        self.assertFalse(local.verify_otp_challenge(uid_a, real_code))

    def test_admin_refresh_enforces_totp_amr(self) -> None:
        admin_id = "0195f3a0-9999-7000-8000-000000000099"
        ledger.users[admin_id] = {
            "id": admin_id,
            "public_sanad_code": "ADM-99999",
            "role": "ADMIN",
            "full_name_ar": "مراجع اختبار",
            "phone_e164": "+201099999999",
            "is_active": True,
            "deleted_at": None,
        }
        try:
            rt_pwd_only = ledger.issue_refresh_token(admin_id, "ADMIN", ["pwd"])
            with self.assertRaises(HTTPException) as err:
                _run(refresh_access_token({"refresh_token": rt_pwd_only}, db=None))
            self.assertEqual(err.exception.status_code, 401)
            self.assertEqual(err.exception.detail, "ADMIN_TOTP_2FA_REQUIRED")

            rt_with_totp = ledger.issue_refresh_token(admin_id, "ADMIN", ["pwd", "totp"])
            rotated = _run(refresh_access_token({"refresh_token": rt_with_totp}, db=None))
            claims = verify_jwt_sync(rotated["access_token"])
            self.assertIn("totp", claims.get("amr", []))
            self.assertNotEqual(rotated["refresh_token"], rt_with_totp)

            # Reuse of already-rotated refresh token must fail
            with self.assertRaises(HTTPException) as reuse_err:
                _run(refresh_access_token({"refresh_token": rt_with_totp}, db=None))
            self.assertEqual(reuse_err.exception.status_code, 401)
        finally:
            ledger.users.pop(admin_id, None)

    def test_doctor_upload_token_scoped_and_rejected_on_regular_endpoints(self) -> None:
        with patch(
            "app.api.v1.endpoints.auth_and_users_router.constant_time_pad",
            new=_noop_constant_time_pad,
        ):
            res = _run(
                register_user(
                    {
                        "role": "DOCTOR",
                        "full_name_ar": "د. سمير اختبار",
                        "phone_e164": "+201077771234",
                        "password": "StrongPassword!123",
                        "specialty_title": "باطنة",
                        "syndicate_license_number": "EMS-88123",
                    },
                    db=None,
                )
            )
        doc_uid = res["user_id"]
        upload_tok = res.get("verification_upload_token")
        self.assertTrue(upload_tok)
        try:
            with self.assertRaises(SecurityViolationError):
                _run(decode_and_verify_jwt(f"Bearer {upload_tok}", allow_doctor_doc_upload=False))

            claims = _run(decode_and_verify_jwt(f"Bearer {upload_tok}", allow_doctor_doc_upload=True))
            self.assertEqual(claims["sub"], doc_uid)
            self.assertEqual(claims["purpose"], "doctor_doc_upload")
        finally:
            ledger.users.pop(doc_uid, None)

    def test_law_151_erasure_scrubs_pii_and_blocks_login_and_refresh(self) -> None:
        with patch(
            "app.api.v1.endpoints.auth_and_users_router.constant_time_pad",
            new=_noop_constant_time_pad,
        ):
            reg = _run(
                register_user(
                    {
                        "role": "PATIENT",
                        "full_name_ar": "مريض للحذف",
                        "phone_e164": "+201066665432",
                        "email": "erase.me@example.eg",
                        "password": "StrongPassword!123",
                    },
                    db=None,
                )
            )
        uid = reg["user_id"]
        rt = ledger.issue_refresh_token(uid, "PATIENT", ["pwd", "otp"])
        try:
            res = _run(
                erase_user_account_pii(
                    {"confirm_erasure": True},
                    claims={"sub": uid, "role": "PATIENT", "amr": ["pwd", "otp"]},
                    db=None,
                )
            )
            self.assertTrue(res["erased"])
            self.assertEqual(res["compliance_standard"], "EGYPT_LAW_151_2020")
            self.assertTrue(ledger.users[uid]["full_name_ar"].startswith("REDACTED_"))
            self.assertIsNone(ledger.users[uid]["email"])
            self.assertFalse(ledger.users[uid]["is_active"])

            with self.assertRaises(HTTPException) as rt_err:
                _run(refresh_access_token({"refresh_token": rt}, db=None))
            self.assertEqual(rt_err.exception.status_code, 401)

            with patch(
                "app.api.v1.endpoints.auth_and_users_router.constant_time_pad",
                new=_noop_constant_time_pad,
            ):
                with self.assertRaises(HTTPException) as login_err:
                    _run(login_user({"identifier": "+201066665432", "password": "StrongPassword!123"}, db=None))
            self.assertEqual(login_err.exception.status_code, 401)
        finally:
            ledger.users.pop(uid, None)

    def test_abac_guard_denies_unlinked_member_and_allows_granted_caregiver(self) -> None:
        pat_id = "0195f3a0-1111-7000-8000-000000000111"
        cg_id = "0195f3a0-2222-7000-8000-000000000222"
        outsider_id = "0195f3a0-3333-7000-8000-000000000333"
        link_id = "lnk-test-abac-01"

        ledger.users[pat_id] = {"id": pat_id, "role": "PATIENT", "is_active": True}
        ledger.users[cg_id] = {"id": cg_id, "role": "CAREGIVER", "is_active": True}
        ledger.users[outsider_id] = {"id": outsider_id, "role": "CAREGIVER", "is_active": True}
        ledger.care_circle_links[link_id] = {
            "id": link_id,
            "patient_id": pat_id,
            "member_id": cg_id,
            "member_role": "CAREGIVER",
            "connection_status": "ACTIVE",
            "can_view_daily_vitals": True,
            "can_edit_med_schedule": False,
        }
        try:
            guard_vitals = RequireCareCirclePermission("can_view_daily_vitals")
            guard_med_edit = RequireCareCirclePermission("can_edit_med_schedule")

            outsider_ctx = AuthenticatedContext(
                user=type("U", (), {"id": outsider_id, "role": "CAREGIVER"})(),
                token_claims={"sub": outsider_id, "role": "CAREGIVER"},
            )
            cg_ctx = AuthenticatedContext(
                user=type("U", (), {"id": cg_id, "role": "CAREGIVER"})(),
                token_claims={"sub": cg_id, "role": "CAREGIVER"},
            )

            with self.assertRaises(HTTPException) as err_outsider:
                _run(guard_vitals(x_active_patient_id=pat_id, ctx=outsider_ctx, db=None))
            self.assertEqual(err_outsider.exception.status_code, 403)

            allowed_pid = _run(guard_vitals(x_active_patient_id=pat_id, ctx=cg_ctx, db=None))
            self.assertEqual(allowed_pid, pat_id)

            with self.assertRaises(HTTPException) as err_edit:
                _run(guard_med_edit(x_active_patient_id=pat_id, ctx=cg_ctx, db=None))
            self.assertEqual(err_edit.exception.status_code, 403)
        finally:
            ledger.care_circle_links.pop(link_id, None)
            ledger.users.pop(pat_id, None)
            ledger.users.pop(cg_id, None)
            ledger.users.pop(outsider_id, None)


if __name__ == "__main__":
    unittest.main(verbosity=2)
