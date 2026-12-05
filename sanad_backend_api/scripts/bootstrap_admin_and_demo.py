"""Idempotent SANAD Admin (2FA TOTP) & Approved Pharmacy Bootstrap Script.

Usage (environment-driven — never hardcodes default credentials in source):
    SANAD_BOOTSTRAP_ADMIN_PHONE=+201000000001 \
    SANAD_BOOTSTRAP_ADMIN_EMAIL=admin@sanad.health \
    SANAD_BOOTSTRAP_ADMIN_PASSWORD='<strong-password>' \
    python -m scripts.bootstrap_admin_and_demo

Optional pharmacy provisioning:
    SANAD_BOOTSTRAP_PHARMACY_PHONE=+201000000002 \
    SANAD_BOOTSTRAP_PHARMACY_PASSWORD='<strong-password>' \
    SANAD_BOOTSTRAP_PHARMACY_NAME='صيدلية سَنَد المركزية' \
    SANAD_BOOTSTRAP_PHARMACY_DISTRICT='المعادي، القاهرة'
"""

from __future__ import annotations

import asyncio
import base64
import os
import secrets
import sys
import uuid
from datetime import datetime, timezone

from sqlalchemy import select

from app.core.security import encrypt_phi_aes256_gcm, hash_password
from app.database import AsyncSessionLocal
from app.models.orm_models import PharmacyProfile, User


def _normalize_egypt(raw_phone: str) -> tuple[str, str]:
    digits = "".join(ch for ch in raw_phone.strip() if ch.isdigit())
    if digits.startswith("20") and len(digits) == 12:
        local = digits[2:]
    elif digits.startswith("0") and len(digits) == 11:
        local = digits[1:]
    elif len(digits) == 10 and digits.startswith("1"):
        local = digits
    else:
        raise ValueError(f"Invalid Egyptian phone number: {raw_phone}")
    return "+20", local


async def bootstrap() -> int:
    admin_phone_raw = os.getenv("SANAD_BOOTSTRAP_ADMIN_PHONE", "").strip()
    admin_password = os.getenv("SANAD_BOOTSTRAP_ADMIN_PASSWORD", "").strip()
    admin_email = os.getenv("SANAD_BOOTSTRAP_ADMIN_EMAIL", "").strip().lower() or None
    admin_name = os.getenv("SANAD_BOOTSTRAP_ADMIN_NAME", "مسؤول نظام سَنَد").strip()
    admin_totp_b32 = os.getenv("SANAD_BOOTSTRAP_ADMIN_TOTP_SECRET", "").strip()

    if not admin_phone_raw or not admin_password:
        print(
            "ERROR: Set SANAD_BOOTSTRAP_ADMIN_PHONE and SANAD_BOOTSTRAP_ADMIN_PASSWORD "
            "before running bootstrap.",
            file=sys.stderr,
        )
        return 1

    cc, local_phone = _normalize_egypt(admin_phone_raw)
    generated_totp = False
    if not admin_totp_b32:
        admin_totp_b32 = base64.b32encode(secrets.token_bytes(20)).decode("ascii").rstrip("=")
        generated_totp = True

    async with AsyncSessionLocal() as db:
        admin_user = (
            await db.execute(
                select(User).where(
                    User.phone_number == local_phone,
                    User.deleted_at.is_(None),
                )
            )
        ).scalar_one_or_none()

        if admin_user is None:
            admin_id = uuid.uuid4()
            admin_user = User(
                id=admin_id,
                public_sanad_code=f"SND-{secrets.randbelow(900000) + 100000}",
                role="ADMIN",
                full_name=admin_name,
                phone_country_code=cc,
                phone_number=local_phone,
                email=admin_email,
                password_hash=hash_password(admin_password),
                gender="MALE",
                birth_year=1985,
                preferred_locale="ar_EG",
                admin_totp_secret_enc=encrypt_phi_aes256_gcm(admin_totp_b32),
                is_phone_verified=True,
                is_active=True,
            )
            db.add(admin_user)
            print(f"BOOTSTRAP_ADMIN_CREATED user_id={admin_id} code={admin_user.public_sanad_code}")
            if generated_totp:
                label = admin_email or f"{cc}{local_phone}"
                print(f"BOOTSTRAP_ADMIN_TOTP_BASE32={admin_totp_b32}")
                print(
                    f"BOOTSTRAP_ADMIN_OTPAUTH_URI=otpauth://totp/SANAD:{label}"
                    f"?secret={admin_totp_b32}&issuer=SANAD"
                )
        else:
            if admin_user.role != "ADMIN":
                raise RuntimeError(f"Existing account {local_phone} has non-ADMIN role {admin_user.role}")
            if not admin_user.admin_totp_secret_enc:
                admin_user.admin_totp_secret_enc = encrypt_phi_aes256_gcm(admin_totp_b32)
                print(f"BOOTSTRAP_ADMIN_TOTP_ATTACHED user_id={admin_user.id}")
            else:
                print(f"BOOTSTRAP_ADMIN_EXISTS user_id={admin_user.id}")

        pharm_phone_raw = os.getenv("SANAD_BOOTSTRAP_PHARMACY_PHONE", "").strip()
        pharm_password = os.getenv("SANAD_BOOTSTRAP_PHARMACY_PASSWORD", "").strip()
        if pharm_phone_raw and pharm_password:
            p_cc, p_local = _normalize_egypt(pharm_phone_raw)
            pharm_user = (
                await db.execute(
                    select(User).where(
                        User.phone_number == p_local,
                        User.deleted_at.is_(None),
                    )
                )
            ).scalar_one_or_none()
            if pharm_user is None:
                p_id = uuid.uuid4()
                pharm_name = os.getenv("SANAD_BOOTSTRAP_PHARMACY_NAME", "صيدلية سَنَد الشريكة").strip()
                pharm_dist = os.getenv("SANAD_BOOTSTRAP_PHARMACY_DISTRICT", "القاهرة").strip()
                pharm_lic = os.getenv(
                    "SANAD_BOOTSTRAP_PHARMACY_EDA_LICENSE",
                    f"EDA-{secrets.randbelow(900000) + 100000}",
                ).strip()
                pharm_user = User(
                    id=p_id,
                    public_sanad_code=f"SND-{secrets.randbelow(900000) + 100000}",
                    role="PHARMACY",
                    full_name=pharm_name,
                    phone_country_code=p_cc,
                    phone_number=p_local,
                    email=os.getenv("SANAD_BOOTSTRAP_PHARMACY_EMAIL", "").strip().lower() or None,
                    password_hash=hash_password(pharm_password),
                    gender="MALE",
                    birth_year=1988,
                    preferred_locale="ar_EG",
                    is_phone_verified=True,
                    is_active=True,
                )
                db.add(pharm_user)
                db.add(
                    PharmacyProfile(
                        user_id=p_id,
                        pharmacy_name=pharm_name,
                        district_address_ar=pharm_dist,
                        eda_license_number=pharm_lic,
                        verification_status="APPROVED",
                        supports_home_delivery=True,
                        updated_at=datetime.now(timezone.utc),
                    )
                )
                print(f"BOOTSTRAP_PHARMACY_CREATED user_id={p_id} license={pharm_lic}")
            else:
                prof = (
                    await db.execute(select(PharmacyProfile).where(PharmacyProfile.user_id == pharm_user.id))
                ).scalar_one_or_none()
                if prof is not None and prof.verification_status != "APPROVED":
                    prof.verification_status = "APPROVED"
                print(f"BOOTSTRAP_PHARMACY_EXISTS user_id={pharm_user.id}")

        await db.commit()
    return 0


if __name__ == "__main__":
    raise SystemExit(asyncio.run(bootstrap()))
