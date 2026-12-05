"""Complete 35-Table SQLAlchemy 2.0 Async ORM Models (`[TABLE 01]`..`[TABLE 35]` — Native PG ENUMs Aligned)."""

from __future__ import annotations

import uuid
from datetime import date, datetime, time
from decimal import Decimal
from typing import Any

import sqlalchemy as sa
from sqlalchemy import (
    BigInteger,
    Boolean,
    Date,
    DateTime,
    ForeignKey,
    Integer,
    Numeric,
    SmallInteger,
    String,
    Text,
    Time,
    func,
)
from sqlalchemy.dialects.postgresql import ARRAY, JSONB, UUID
from sqlalchemy.orm import Mapped, mapped_column, relationship

from app.database import Base
from app.services.audit_chain_service import GENESIS_HASH

# Native PostgreSQL 16 ENUM definitions (`sql/schema.sql:37-48`, `create_type=False`)
USER_ROLE_ENUM = sa.Enum("PATIENT", "CAREGIVER", "DOCTOR", "PHARMACY", "ADMIN", name="user_role_enum", create_type=False)
GENDER_ENUM = sa.Enum("MALE", "FEMALE", name="gender_enum", create_type=False)
CAREGIVER_TYPE_ENUM = sa.Enum("FAMILY_MEMBER", "NURSE_PROFESSIONAL", name="caregiver_type_enum", create_type=False)
KINSHIP_ENUM = sa.Enum("SON_DAUGHTER", "SPOUSE", "SIBLING", "OTHER_RELATIVE", "PROFESSIONAL_NURSE", name="kinship_enum", create_type=False)
VERIFICATION_STATUS_ENUM = sa.Enum("PENDING_AUDIT", "APPROVED", "REJECTED", name="verification_status_enum", create_type=False)
CONNECTION_STATUS_ENUM = sa.Enum("PENDING", "ACTIVE", "REVOKED", name="connection_status_enum", create_type=False)
DOSAGE_FORM_ENUM = sa.Enum("TABLETS", "CAPSULES", "SYRUP", "INJECTIONS", "DROPS", "OTHER", name="dosage_form_enum", create_type=False)
RECURRENCE_TYPE_ENUM = sa.Enum("DAILY", "WEEKLY_DAYS", "INTERVAL_DAYS", "PRN_AS_NEEDED", name="recurrence_type_enum", create_type=False)
MEAL_TIMING_ENUM = sa.Enum("BEFORE_MEAL", "AFTER_MEAL", "WITH_MEAL", "AS_DIRECTED", name="meal_timing_enum", create_type=False)
DOSE_STATUS_ENUM = sa.Enum("PENDING_CONFIRMATION", "TAKEN", "SNOOZED_15M", "MISSED_ESCALATED", "SKIPPED", name="dose_status_enum", create_type=False)
SOS_LEVEL_ENUM = sa.Enum("LEVEL_1_AMBULANCE", "LEVEL_2_DOCTOR", "LEVEL_3_CAREGIVER", name="sos_level_enum", create_type=False)
APPOINTMENT_STATUS_ENUM = sa.Enum("UPCOMING", "COMPLETED", "CANCELLED", name="appointment_status_enum", create_type=False)


# [TABLE 01] users
class User(Base):
    __tablename__ = "users"

    id: Mapped[uuid.UUID] = mapped_column(UUID(as_uuid=True), primary_key=True, default=uuid.uuid4)
    public_sanad_code: Mapped[str] = mapped_column(String(24), nullable=False)
    role: Mapped[str] = mapped_column(USER_ROLE_ENUM, nullable=False)
    full_name: Mapped[str] = mapped_column(String(150), nullable=False)
    phone_country_code: Mapped[str] = mapped_column(String(6), default="+20", nullable=False)
    phone_number: Mapped[str] = mapped_column(String(20), nullable=False)
    email: Mapped[str | None] = mapped_column(String(150))
    password_hash: Mapped[str] = mapped_column(Text, nullable=False)
    gender: Mapped[str] = mapped_column(GENDER_ENUM, nullable=False)
    birth_year: Mapped[int] = mapped_column(Integer, nullable=False)
    date_of_birth: Mapped[date | None] = mapped_column(Date)
    avatar_url: Mapped[str | None] = mapped_column(Text)
    preferred_locale: Mapped[str] = mapped_column(String(10), default="ar_EG", nullable=False)
    admin_totp_secret_enc: Mapped[str | None] = mapped_column(Text)
    is_phone_verified: Mapped[bool] = mapped_column(Boolean, default=False, nullable=False)
    is_active: Mapped[bool] = mapped_column(Boolean, default=True, nullable=False)
    created_at: Mapped[datetime] = mapped_column(DateTime(timezone=True), server_default=func.now())
    updated_at: Mapped[datetime] = mapped_column(DateTime(timezone=True), server_default=func.now())
    deleted_at: Mapped[datetime | None] = mapped_column(DateTime(timezone=True))

    patient_profile: Mapped[PatientProfile | None] = relationship(
        back_populates="user", uselist=False, foreign_keys="PatientProfile.user_id"
    )
    caregiver_profile: Mapped[CaregiverProfile | None] = relationship(
        back_populates="user", uselist=False, foreign_keys="CaregiverProfile.user_id"
    )
    doctor_profile: Mapped[DoctorProfile | None] = relationship(
        back_populates="user", uselist=False, foreign_keys="DoctorProfile.user_id"
    )
    pharmacy_profile: Mapped[PharmacyProfile | None] = relationship(
        back_populates="user", uselist=False, foreign_keys="PharmacyProfile.user_id"
    )


# [TABLE 02] patient_profiles
class PatientProfile(Base):
    __tablename__ = "patient_profiles"

    user_id: Mapped[uuid.UUID] = mapped_column(
        UUID(as_uuid=True), ForeignKey("users.id", ondelete="CASCADE"), primary_key=True
    )
    clinical_mrn_code: Mapped[str] = mapped_column(String(24), unique=True, nullable=False)
    blood_type: Mapped[str | None] = mapped_column(String(5))
    chronic_condition_title: Mapped[str | None] = mapped_column(String(200))
    has_hepatic_impairment: Mapped[bool] = mapped_column(Boolean, default=False, nullable=False)
    diagnosis_year: Mapped[int | None] = mapped_column(Integer)
    clinical_status: Mapped[str] = mapped_column(String(30), default="STABLE", nullable=False)
    patient_timezone: Mapped[str] = mapped_column(String(64), default="Africa/Cairo", nullable=False)
    home_address_ar: Mapped[str | None] = mapped_column(Text)
    last_known_latitude: Mapped[Decimal | None] = mapped_column(Numeric(10, 7))
    last_known_longitude: Mapped[Decimal | None] = mapped_column(Numeric(10, 7))
    last_online_at: Mapped[datetime | None] = mapped_column(DateTime(timezone=True), server_default=func.now())
    emergency_contact_name: Mapped[str | None] = mapped_column(String(150))
    emergency_contact_relation: Mapped[str | None] = mapped_column(String(50))
    emergency_contact_phone: Mapped[str | None] = mapped_column(String(20))
    font_scale_mode: Mapped[str] = mapped_column(String(30), default="LARGE_COMFORTABLE", nullable=False)
    audio_volume_mode: Mapped[str] = mapped_column(String(30), default="HIGH_AUTO_SPEAK", nullable=False)
    ble_paired_devices_json: Mapped[list[Any]] = mapped_column(JSONB, default=list, nullable=False)
    updated_at: Mapped[datetime] = mapped_column(DateTime(timezone=True), server_default=func.now())

    user: Mapped[User] = relationship(back_populates="patient_profile", foreign_keys=[user_id])


# [TABLE 03] caregiver_profiles
class CaregiverProfile(Base):
    __tablename__ = "caregiver_profiles"

    user_id: Mapped[uuid.UUID] = mapped_column(
        UUID(as_uuid=True), ForeignKey("users.id", ondelete="CASCADE"), primary_key=True
    )
    caregiver_type: Mapped[str] = mapped_column(CAREGIVER_TYPE_ENUM, default="FAMILY_MEMBER", nullable=False)
    default_kinship: Mapped[str] = mapped_column(KINSHIP_ENUM, default="SON_DAUGHTER", nullable=False)
    active_selected_patient_id: Mapped[uuid.UUID | None] = mapped_column(
        UUID(as_uuid=True), ForeignKey("users.id")
    )
    updated_at: Mapped[datetime] = mapped_column(DateTime(timezone=True), server_default=func.now())

    user: Mapped[User] = relationship(back_populates="caregiver_profile", foreign_keys=[user_id])


# [TABLE 04] doctor_profiles
class DoctorProfile(Base):
    __tablename__ = "doctor_profiles"

    user_id: Mapped[uuid.UUID] = mapped_column(
        UUID(as_uuid=True), ForeignKey("users.id", ondelete="CASCADE"), primary_key=True
    )
    specialty_title: Mapped[str] = mapped_column(String(150), nullable=False)
    university_graduation: Mapped[str] = mapped_column(String(200), nullable=False)
    clinic_or_hospital_name: Mapped[str | None] = mapped_column(String(200))
    syndicate_license_number: Mapped[str | None] = mapped_column(String(60))
    certificate_file_s3_key: Mapped[str] = mapped_column(Text, nullable=False)
    certificate_file_size_bytes: Mapped[int] = mapped_column(Integer, nullable=False)
    verification_status: Mapped[str] = mapped_column(VERIFICATION_STATUS_ENUM, default="PENDING_AUDIT", nullable=False)
    is_available_for_urgent_sos: Mapped[bool] = mapped_column(Boolean, default=True, nullable=False)
    backup_doctor_id: Mapped[uuid.UUID | None] = mapped_column(UUID(as_uuid=True), ForeignKey("users.id"))
    verified_by_admin_id: Mapped[uuid.UUID | None] = mapped_column(UUID(as_uuid=True), ForeignKey("users.id"))
    verified_at: Mapped[datetime | None] = mapped_column(DateTime(timezone=True))
    rejection_reason: Mapped[str | None] = mapped_column(Text)
    updated_at: Mapped[datetime] = mapped_column(DateTime(timezone=True), server_default=func.now())

    user: Mapped[User] = relationship(back_populates="doctor_profile", foreign_keys=[user_id])


# [TABLE 05] pharmacy_profiles
class PharmacyProfile(Base):
    __tablename__ = "pharmacy_profiles"

    user_id: Mapped[uuid.UUID] = mapped_column(
        UUID(as_uuid=True), ForeignKey("users.id", ondelete="CASCADE"), primary_key=True
    )
    pharmacy_name: Mapped[str] = mapped_column(String(200), nullable=False)
    district_address_ar: Mapped[str] = mapped_column(String(250), nullable=False)
    eda_license_number: Mapped[str] = mapped_column(String(60), unique=True, nullable=False)
    verification_status: Mapped[str] = mapped_column(VERIFICATION_STATUS_ENUM, default="APPROVED", nullable=False)
    supports_home_delivery: Mapped[bool] = mapped_column(Boolean, default=True, nullable=False)
    updated_at: Mapped[datetime] = mapped_column(DateTime(timezone=True), server_default=func.now())

    user: Mapped[User] = relationship(back_populates="pharmacy_profile", foreign_keys=[user_id])


# [TABLE 06] care_circle_links
class CareCircleLink(Base):
    __tablename__ = "care_circle_links"

    id: Mapped[uuid.UUID] = mapped_column(UUID(as_uuid=True), primary_key=True, default=uuid.uuid4)
    patient_id: Mapped[uuid.UUID] = mapped_column(UUID(as_uuid=True), ForeignKey("users.id", ondelete="CASCADE"))
    member_id: Mapped[uuid.UUID] = mapped_column(UUID(as_uuid=True), ForeignKey("users.id", ondelete="CASCADE"))
    member_role: Mapped[str] = mapped_column(USER_ROLE_ENUM, nullable=False)
    kinship_with_patient: Mapped[str | None] = mapped_column(KINSHIP_ENUM)
    is_primary_supervisor: Mapped[bool] = mapped_column(Boolean, default=False, nullable=False)
    connection_status: Mapped[str] = mapped_column(CONNECTION_STATUS_ENUM, default="PENDING", nullable=False)
    can_receive_med_alerts: Mapped[bool] = mapped_column(Boolean, default=True, nullable=False)
    can_view_daily_vitals: Mapped[bool] = mapped_column(Boolean, default=True, nullable=False)
    can_receive_sos_alerts: Mapped[bool] = mapped_column(Boolean, default=True, nullable=False)
    can_edit_med_schedule: Mapped[bool] = mapped_column(Boolean, default=True, nullable=False)
    last_synced_at: Mapped[datetime | None] = mapped_column(DateTime(timezone=True), server_default=func.now())
    created_at: Mapped[datetime] = mapped_column(DateTime(timezone=True), server_default=func.now())
    updated_at: Mapped[datetime] = mapped_column(DateTime(timezone=True), server_default=func.now())
    revoked_at: Mapped[datetime | None] = mapped_column(DateTime(timezone=True))


# [TABLE 07] active_ingredients
class ActiveIngredient(Base):
    __tablename__ = "active_ingredients"

    id: Mapped[uuid.UUID] = mapped_column(UUID(as_uuid=True), primary_key=True, default=uuid.uuid4)
    atc_code: Mapped[str] = mapped_column(String(20), unique=True, nullable=False)
    ingredient_name_en: Mapped[str] = mapped_column(String(150), nullable=False)
    ingredient_name_ar: Mapped[str] = mapped_column(String(150), nullable=False)
    geriatric_max_daily_mg: Mapped[Decimal | None] = mapped_column(Numeric(10, 2))
    hepatic_impairment_max_mg: Mapped[Decimal | None] = mapped_column(Numeric(10, 2))
    geriatric_precaution_ar: Mapped[str | None] = mapped_column(Text)


# [TABLE 08] drug_catalog
class DrugCatalog(Base):
    __tablename__ = "drug_catalog"

    id: Mapped[uuid.UUID] = mapped_column(UUID(as_uuid=True), primary_key=True, default=uuid.uuid4)
    eda_registration_no: Mapped[str | None] = mapped_column(String(50))
    trade_name_ar: Mapped[str] = mapped_column(String(200), nullable=False)
    trade_name_en: Mapped[str] = mapped_column(String(200), nullable=False)
    scientific_summary: Mapped[str] = mapped_column(String(250), nullable=False)
    default_dosage_form: Mapped[str] = mapped_column(DOSAGE_FORM_ENUM, nullable=False)
    available_concentrations_json: Mapped[Any] = mapped_column(JSONB, nullable=False)
    lasa_high_alert_group: Mapped[str | None] = mapped_column(String(100))
    simplified_leaflet_ar: Mapped[str | None] = mapped_column(Text)


# [TABLE 09] drug_catalog_ingredients
class DrugCatalogIngredient(Base):
    __tablename__ = "drug_catalog_ingredients"

    drug_catalog_id: Mapped[uuid.UUID] = mapped_column(
        UUID(as_uuid=True), ForeignKey("drug_catalog.id", ondelete="CASCADE"), primary_key=True
    )
    ingredient_id: Mapped[uuid.UUID] = mapped_column(
        UUID(as_uuid=True), ForeignKey("active_ingredients.id", ondelete="RESTRICT"), primary_key=True
    )
    strength_mg: Mapped[Decimal] = mapped_column(Numeric(10, 2), nullable=False)
    strength_unit: Mapped[str] = mapped_column(String(20), default="mg", nullable=False)


# [TABLE 10] drug_interactions
class DrugInteraction(Base):
    __tablename__ = "drug_interactions"

    id: Mapped[uuid.UUID] = mapped_column(UUID(as_uuid=True), primary_key=True, default=uuid.uuid4)
    atc_code_a: Mapped[str] = mapped_column(String(20), ForeignKey("active_ingredients.atc_code"), nullable=False)
    atc_code_b: Mapped[str] = mapped_column(String(20), ForeignKey("active_ingredients.atc_code"), nullable=False)
    severity: Mapped[str] = mapped_column(String(20), nullable=False)
    warning_message_ar: Mapped[str] = mapped_column(Text, nullable=False)


# [TABLE 11] medications
class Medication(Base):
    __tablename__ = "medications"

    id: Mapped[uuid.UUID] = mapped_column(UUID(as_uuid=True), primary_key=True, default=uuid.uuid4)
    patient_id: Mapped[uuid.UUID] = mapped_column(UUID(as_uuid=True), ForeignKey("users.id", ondelete="CASCADE"))
    drug_catalog_id: Mapped[uuid.UUID | None] = mapped_column(UUID(as_uuid=True), ForeignKey("drug_catalog.id"))
    prescribed_by_doctor_id: Mapped[uuid.UUID | None] = mapped_column(UUID(as_uuid=True), ForeignKey("users.id"))
    ddi_override_by_doctor_id: Mapped[uuid.UUID | None] = mapped_column(UUID(as_uuid=True), ForeignKey("users.id"))
    trade_name_ar: Mapped[str] = mapped_column(String(200), nullable=False)
    trade_name_en: Mapped[str | None] = mapped_column(String(200))
    scientific_name: Mapped[str | None] = mapped_column(String(250))
    concentration_text: Mapped[str] = mapped_column(String(50), nullable=False)
    dosage_form: Mapped[str] = mapped_column(DOSAGE_FORM_ENUM, default="TABLETS", nullable=False)
    dose_quantity_per_intake: Mapped[int] = mapped_column(Integer, default=1, nullable=False)
    daily_frequency_count: Mapped[int] = mapped_column(Integer, default=1, nullable=False)
    frequency_label_ar: Mapped[str] = mapped_column(String(100), nullable=False)
    meal_timing: Mapped[str] = mapped_column(MEAL_TIMING_ENUM, default="AFTER_MEAL", nullable=False)
    meal_instructions_ar: Mapped[str | None] = mapped_column(Text)
    start_date: Mapped[date] = mapped_column(Date, server_default=func.current_date(), nullable=False)
    end_date: Mapped[date | None] = mapped_column(Date)
    is_chronic_continuous: Mapped[bool] = mapped_column(Boolean, default=True, nullable=False)
    remaining_stock_units: Mapped[int] = mapped_column(Integer, default=30, nullable=False)
    needs_stock_reconciliation: Mapped[bool] = mapped_column(Boolean, default=False, nullable=False)
    low_stock_threshold_days: Mapped[int] = mapped_column(Integer, default=5, nullable=False)
    status: Mapped[str] = mapped_column(String(30), default="ACTIVE", nullable=False)
    version: Mapped[int] = mapped_column(Integer, default=1, nullable=False)
    last_modified_by_role: Mapped[str] = mapped_column(USER_ROLE_ENUM, default="PATIENT", nullable=False)
    created_at: Mapped[datetime] = mapped_column(DateTime(timezone=True), server_default=func.now())
    updated_at: Mapped[datetime] = mapped_column(DateTime(timezone=True), server_default=func.now())
    deleted_at: Mapped[datetime | None] = mapped_column(DateTime(timezone=True))


# [TABLE 12] medication_ingredients
class MedicationIngredient(Base):
    __tablename__ = "medication_ingredients"

    medication_id: Mapped[uuid.UUID] = mapped_column(
        UUID(as_uuid=True), ForeignKey("medications.id", ondelete="CASCADE"), primary_key=True
    )
    ingredient_id: Mapped[uuid.UUID] = mapped_column(
        UUID(as_uuid=True), ForeignKey("active_ingredients.id", ondelete="RESTRICT"), primary_key=True
    )
    strength_mg_per_unit: Mapped[Decimal] = mapped_column(Numeric(10, 2), nullable=False)


# [TABLE 13] medication_schedules
class MedicationSchedule(Base):
    __tablename__ = "medication_schedules"

    id: Mapped[uuid.UUID] = mapped_column(UUID(as_uuid=True), primary_key=True, default=uuid.uuid4)
    medication_id: Mapped[uuid.UUID] = mapped_column(
        UUID(as_uuid=True), ForeignKey("medications.id", ondelete="CASCADE"), nullable=False
    )
    recurrence_type: Mapped[str] = mapped_column(RECURRENCE_TYPE_ENUM, default="DAILY", nullable=False)
    scheduled_local_time: Mapped[time | None] = mapped_column(Time)
    days_of_week: Mapped[list[int] | None] = mapped_column(ARRAY(SmallInteger))
    interval_days: Mapped[int | None] = mapped_column(Integer)
    rrule_string: Mapped[str | None] = mapped_column(String(250))
    period_label_ar: Mapped[str] = mapped_column(String(100), nullable=False)
    is_enabled: Mapped[bool] = mapped_column(Boolean, default=True, nullable=False)
    pre_reminder_minutes: Mapped[int] = mapped_column(Integer, default=15, nullable=False)
    grace_period_minutes: Mapped[int] = mapped_column(Integer, default=30, nullable=False)


# [TABLE 14] dose_logs
class DoseLog(Base):
    __tablename__ = "dose_logs"

    id: Mapped[uuid.UUID] = mapped_column(UUID(as_uuid=True), primary_key=True, default=uuid.uuid4)
    schedule_id: Mapped[uuid.UUID] = mapped_column(
        UUID(as_uuid=True), ForeignKey("medication_schedules.id", ondelete="CASCADE"), nullable=False
    )
    medication_id: Mapped[uuid.UUID] = mapped_column(
        UUID(as_uuid=True), ForeignKey("medications.id", ondelete="CASCADE"), nullable=False
    )
    patient_id: Mapped[uuid.UUID] = mapped_column(
        UUID(as_uuid=True), ForeignKey("users.id", ondelete="CASCADE"), nullable=False
    )
    is_prn_dose: Mapped[bool] = mapped_column(Boolean, default=False, nullable=False)
    scheduled_date_local: Mapped[date] = mapped_column(Date, nullable=False)
    scheduled_for_utc: Mapped[datetime | None] = mapped_column(DateTime(timezone=True))
    effective_grace_deadline_utc: Mapped[datetime | None] = mapped_column(DateTime(timezone=True))
    status: Mapped[str] = mapped_column(DOSE_STATUS_ENUM, default="PENDING_CONFIRMATION", nullable=False)
    taken_at_utc: Mapped[datetime | None] = mapped_column(DateTime(timezone=True))
    confirmed_by_user_id: Mapped[uuid.UUID | None] = mapped_column(UUID(as_uuid=True), ForeignKey("users.id"))
    confirmed_via: Mapped[str | None] = mapped_column(String(30))
    snooze_count: Mapped[int] = mapped_column(Integer, default=0, nullable=False)
    caregiver_notified_at: Mapped[datetime | None] = mapped_column(DateTime(timezone=True))
    was_patient_offline_at_escalation: Mapped[bool | None] = mapped_column(Boolean, default=False)
    idempotency_key: Mapped[str] = mapped_column(String(64), unique=True, nullable=False)


# [TABLE 15] refill_requests
class RefillRequest(Base):
    __tablename__ = "refill_requests"

    id: Mapped[uuid.UUID] = mapped_column(UUID(as_uuid=True), primary_key=True, default=uuid.uuid4)
    patient_id: Mapped[uuid.UUID] = mapped_column(UUID(as_uuid=True), ForeignKey("users.id", ondelete="CASCADE"))
    medication_id: Mapped[uuid.UUID] = mapped_column(
        UUID(as_uuid=True), ForeignKey("medications.id", ondelete="CASCADE")
    )
    pharmacy_id: Mapped[uuid.UUID] = mapped_column(UUID(as_uuid=True), ForeignKey("users.id"))
    requested_quantity_boxes: Mapped[int] = mapped_column(Integer, default=1, nullable=False)
    status: Mapped[str] = mapped_column(String(30), default="PENDING", nullable=False)
    pharmacy_note_ar: Mapped[str | None] = mapped_column(Text)
    created_at: Mapped[datetime] = mapped_column(DateTime(timezone=True), server_default=func.now())
    updated_at: Mapped[datetime] = mapped_column(DateTime(timezone=True), server_default=func.now())


# [TABLE 16] prescription_ocr_scans
class PrescriptionOcrScan(Base):
    __tablename__ = "prescription_ocr_scans"

    id: Mapped[uuid.UUID] = mapped_column(UUID(as_uuid=True), primary_key=True, default=uuid.uuid4)
    patient_id: Mapped[uuid.UUID] = mapped_column(UUID(as_uuid=True), ForeignKey("users.id", ondelete="CASCADE"))
    image_s3_key: Mapped[str] = mapped_column(Text, nullable=False)
    extracted_doctor_name: Mapped[str | None] = mapped_column(String(150))
    has_ambiguous_items: Mapped[bool] = mapped_column(Boolean, default=False, nullable=False)
    is_confirmed_by_user: Mapped[bool] = mapped_column(Boolean, default=False, nullable=False)
    confirmed_by_user_id: Mapped[uuid.UUID | None] = mapped_column(UUID(as_uuid=True), ForeignKey("users.id"))
    created_at: Mapped[datetime] = mapped_column(DateTime(timezone=True), server_default=func.now())
    confirmed_at: Mapped[datetime | None] = mapped_column(DateTime(timezone=True))


# [TABLE 17] prescription_ocr_items
class PrescriptionOcrItem(Base):
    __tablename__ = "prescription_ocr_items"

    id: Mapped[uuid.UUID] = mapped_column(UUID(as_uuid=True), primary_key=True, default=uuid.uuid4)
    scan_id: Mapped[uuid.UUID] = mapped_column(
        UUID(as_uuid=True), ForeignKey("prescription_ocr_scans.id", ondelete="CASCADE"), nullable=False
    )
    matched_drug_catalog_id: Mapped[uuid.UUID | None] = mapped_column(
        UUID(as_uuid=True), ForeignKey("drug_catalog.id")
    )
    extracted_name_raw: Mapped[str] = mapped_column(String(200), nullable=False)
    matched_trade_name_ar: Mapped[str | None] = mapped_column(String(200))
    extracted_concentration: Mapped[str | None] = mapped_column(String(50))
    verification_state: Mapped[str] = mapped_column(String(30), nullable=False)
    name_confidence: Mapped[Decimal] = mapped_column(Numeric(4, 3), nullable=False)
    concentration_confidence: Mapped[Decimal] = mapped_column(Numeric(4, 3), nullable=False)
    suggested_concentrations_json: Mapped[list[Any] | None] = mapped_column(JSONB)
    dosage_form: Mapped[str | None] = mapped_column(DOSAGE_FORM_ENUM, default="TABLETS")
    meal_timing: Mapped[str | None] = mapped_column(MEAL_TIMING_ENUM, default="AFTER_MEAL")
    frequency_ar: Mapped[str | None] = mapped_column(String(100))
    first_dose_time: Mapped[time | None] = mapped_column(Time, default=time(8, 0))


# [TABLE 18] vital_readings
class VitalReading(Base):
    __tablename__ = "vital_readings"

    id: Mapped[uuid.UUID] = mapped_column(UUID(as_uuid=True), primary_key=True, default=uuid.uuid4)
    patient_id: Mapped[uuid.UUID] = mapped_column(UUID(as_uuid=True), ForeignKey("users.id", ondelete="CASCADE"))
    recorded_at: Mapped[datetime] = mapped_column(DateTime(timezone=True), server_default=func.now())
    systolic_bp: Mapped[int | None] = mapped_column(Integer)
    diastolic_bp: Mapped[int | None] = mapped_column(Integer)
    heart_rate_bpm: Mapped[int | None] = mapped_column(Integer)
    spo2_percent: Mapped[int | None] = mapped_column(Integer)
    temperature_celsius: Mapped[Decimal | None] = mapped_column(Numeric(4, 1))
    glucose_mg_dl: Mapped[int | None] = mapped_column(Integer)
    glucose_context: Mapped[str | None] = mapped_column(String(20))
    source_type: Mapped[str] = mapped_column(String(30), default="MANUAL_INPUT", nullable=False)
    ble_device_mac_or_name: Mapped[str | None] = mapped_column(String(100))
    evaluation_status: Mapped[str] = mapped_column(String(40), nullable=False)
    idempotency_key: Mapped[str] = mapped_column(String(64), unique=True, nullable=False)


# [TABLE 19] doctor_notes
class DoctorNote(Base):
    __tablename__ = "doctor_notes"

    id: Mapped[uuid.UUID] = mapped_column(UUID(as_uuid=True), primary_key=True, default=uuid.uuid4)
    patient_id: Mapped[uuid.UUID] = mapped_column(UUID(as_uuid=True), ForeignKey("users.id", ondelete="CASCADE"))
    author_user_id: Mapped[uuid.UUID] = mapped_column(UUID(as_uuid=True), ForeignKey("users.id"))
    author_role: Mapped[str] = mapped_column(USER_ROLE_ENUM, nullable=False)
    note_text_ar: Mapped[str] = mapped_column(Text, nullable=False)
    assessment_ar: Mapped[str | None] = mapped_column(Text)
    plan_recommendations_ar: Mapped[str | None] = mapped_column(Text)
    follow_up_date: Mapped[date | None] = mapped_column(Date)
    is_pinned_clinical_recommendation: Mapped[bool] = mapped_column(Boolean, default=True, nullable=False)
    created_at: Mapped[datetime] = mapped_column(DateTime(timezone=True), server_default=func.now())
    updated_at: Mapped[datetime] = mapped_column(DateTime(timezone=True), server_default=func.now())


# [TABLE 20] medical_attachments
class MedicalAttachment(Base):
    __tablename__ = "medical_attachments"

    id: Mapped[uuid.UUID] = mapped_column(UUID(as_uuid=True), primary_key=True, default=uuid.uuid4)
    patient_id: Mapped[uuid.UUID] = mapped_column(UUID(as_uuid=True), ForeignKey("users.id", ondelete="CASCADE"))
    uploaded_by_user_id: Mapped[uuid.UUID] = mapped_column(UUID(as_uuid=True), ForeignKey("users.id"))
    category: Mapped[str] = mapped_column(String(40), nullable=False)
    title_ar: Mapped[str] = mapped_column(String(200), nullable=False)
    file_s3_key: Mapped[str] = mapped_column(Text, nullable=False)
    mime_type: Mapped[str] = mapped_column(String(60), nullable=False)
    is_viewed_by_doctor: Mapped[bool] = mapped_column(Boolean, default=False, nullable=False)
    created_at: Mapped[datetime] = mapped_column(DateTime(timezone=True), server_default=func.now())


# [TABLE 21] otp_verifications
class OtpVerification(Base):
    __tablename__ = "otp_verifications"

    id: Mapped[uuid.UUID] = mapped_column(UUID(as_uuid=True), primary_key=True, default=uuid.uuid4)
    user_id: Mapped[uuid.UUID] = mapped_column(UUID(as_uuid=True), ForeignKey("users.id", ondelete="CASCADE"))
    otp_code_hash: Mapped[str] = mapped_column(Text, nullable=False)
    channel: Mapped[str] = mapped_column(String(10), nullable=False, default="SMS")
    attempt_count: Mapped[int] = mapped_column(Integer, default=0, nullable=False)
    expires_at: Mapped[datetime] = mapped_column(DateTime(timezone=True), nullable=False)
    consumed_at: Mapped[datetime | None] = mapped_column(DateTime(timezone=True))
    created_at: Mapped[datetime] = mapped_column(DateTime(timezone=True), server_default=func.now())


# [TABLE 22] refresh_tokens
class RefreshToken(Base):
    __tablename__ = "refresh_tokens"

    id: Mapped[uuid.UUID] = mapped_column(UUID(as_uuid=True), primary_key=True, default=uuid.uuid4)
    user_id: Mapped[uuid.UUID] = mapped_column(UUID(as_uuid=True), ForeignKey("users.id", ondelete="CASCADE"))
    token_family_id: Mapped[uuid.UUID] = mapped_column(UUID(as_uuid=True), nullable=False)
    token_hash: Mapped[str] = mapped_column(Text, unique=True, nullable=False)
    device_id: Mapped[str] = mapped_column(String(120), nullable=False)
    is_revoked: Mapped[bool] = mapped_column(Boolean, default=False, nullable=False)
    replaced_by_token_id: Mapped[uuid.UUID | None] = mapped_column(
        UUID(as_uuid=True), ForeignKey("refresh_tokens.id")
    )
    expires_at: Mapped[datetime] = mapped_column(DateTime(timezone=True), nullable=False)
    created_at: Mapped[datetime] = mapped_column(DateTime(timezone=True), server_default=func.now())


# [TABLE 23] biometric_keys
class BiometricKey(Base):
    __tablename__ = "biometric_keys"

    id: Mapped[uuid.UUID] = mapped_column(UUID(as_uuid=True), primary_key=True, default=uuid.uuid4)
    user_id: Mapped[uuid.UUID] = mapped_column(UUID(as_uuid=True), ForeignKey("users.id", ondelete="CASCADE"))
    device_id: Mapped[str] = mapped_column(String(120), nullable=False)
    public_key_pem: Mapped[str] = mapped_column(Text, nullable=False)
    hardware_backed: Mapped[bool] = mapped_column(Boolean, default=True, nullable=False)
    last_used_at: Mapped[datetime | None] = mapped_column(DateTime(timezone=True))
    created_at: Mapped[datetime] = mapped_column(DateTime(timezone=True), server_default=func.now())


# [TABLE 24] fcm_device_tokens
class FcmDeviceToken(Base):
    __tablename__ = "fcm_device_tokens"

    id: Mapped[uuid.UUID] = mapped_column(UUID(as_uuid=True), primary_key=True, default=uuid.uuid4)
    user_id: Mapped[uuid.UUID] = mapped_column(UUID(as_uuid=True), ForeignKey("users.id", ondelete="CASCADE"))
    device_id: Mapped[str] = mapped_column(String(120), nullable=False)
    platform: Mapped[str] = mapped_column(String(15), nullable=False)
    fcm_token: Mapped[str] = mapped_column(Text, nullable=False)
    voip_apns_token: Mapped[str | None] = mapped_column(Text)
    updated_at: Mapped[datetime] = mapped_column(DateTime(timezone=True), server_default=func.now())


# [TABLE 25] sos_incidents
class SosIncident(Base):
    __tablename__ = "sos_incidents"

    id: Mapped[uuid.UUID] = mapped_column(UUID(as_uuid=True), primary_key=True, default=uuid.uuid4)
    patient_id: Mapped[uuid.UUID] = mapped_column(UUID(as_uuid=True), ForeignKey("users.id", ondelete="CASCADE"))
    sos_level: Mapped[str] = mapped_column(SOS_LEVEL_ENUM, nullable=False)
    triggered_via: Mapped[str] = mapped_column(String(30), nullable=False)
    latitude: Mapped[Decimal | None] = mapped_column(Numeric(10, 7))
    longitude: Mapped[Decimal | None] = mapped_column(Numeric(10, 7))
    fallback_latitude: Mapped[Decimal | None] = mapped_column(Numeric(10, 7))
    fallback_longitude: Mapped[Decimal | None] = mapped_column(Numeric(10, 7))
    location_source: Mapped[str] = mapped_column(String(30), default="LIVE_GPS", nullable=False)
    confirmed_address_ar: Mapped[str] = mapped_column(
        Text, default="عنوان المنزل المسجل — جاري تحديث إحداثيات GPS", nullable=False
    )
    livekit_room_name: Mapped[str | None] = mapped_column(String(100))
    recording_consent_acknowledged: Mapped[bool] = mapped_column(Boolean, default=False, nullable=False)
    recording_s3_key: Mapped[str | None] = mapped_column(Text)
    call_duration_seconds: Mapped[int | None] = mapped_column(Integer, default=0)
    server_sms_dispatched: Mapped[bool] = mapped_column(Boolean, default=False, nullable=False)
    caregiver_acknowledged_at: Mapped[datetime | None] = mapped_column(DateTime(timezone=True))
    status: Mapped[str] = mapped_column(String(20), default="ACTIVE", nullable=False)
    created_at: Mapped[datetime] = mapped_column(DateTime(timezone=True), server_default=func.now())
    resolved_at: Mapped[datetime | None] = mapped_column(DateTime(timezone=True))


# [TABLE 26] sos_location_breadcrumbs
class SosLocationBreadcrumb(Base):
    __tablename__ = "sos_location_breadcrumbs"

    id: Mapped[int] = mapped_column(BigInteger, primary_key=True, autoincrement=True)
    incident_id: Mapped[uuid.UUID] = mapped_column(
        UUID(as_uuid=True), ForeignKey("sos_incidents.id", ondelete="CASCADE"), nullable=False
    )
    latitude: Mapped[Decimal] = mapped_column(Numeric(10, 7), nullable=False)
    longitude: Mapped[Decimal] = mapped_column(Numeric(10, 7), nullable=False)
    accuracy_meters: Mapped[Decimal | None] = mapped_column(Numeric(6, 2))
    recorded_at: Mapped[datetime] = mapped_column(DateTime(timezone=True), server_default=func.now())


# [TABLE 27] notifications
class Notification(Base):
    __tablename__ = "notifications"

    id: Mapped[uuid.UUID] = mapped_column(UUID(as_uuid=True), primary_key=True, default=uuid.uuid4)
    recipient_user_id: Mapped[uuid.UUID] = mapped_column(
        UUID(as_uuid=True), ForeignKey("users.id", ondelete="CASCADE"), nullable=False
    )
    category: Mapped[str] = mapped_column(String(30), nullable=False)
    title_ar: Mapped[str] = mapped_column(String(200), nullable=False)
    body_ar: Mapped[str] = mapped_column(Text, nullable=False)
    deep_link_route: Mapped[str | None] = mapped_column(String(150))
    is_read: Mapped[bool] = mapped_column(Boolean, default=False, nullable=False)
    created_at: Mapped[datetime] = mapped_column(DateTime(timezone=True), server_default=func.now())


# [TABLE 28] admin_verifications
class AdminVerification(Base):
    __tablename__ = "admin_verifications"

    id: Mapped[uuid.UUID] = mapped_column(UUID(as_uuid=True), primary_key=True, default=uuid.uuid4)
    target_user_id: Mapped[uuid.UUID] = mapped_column(
        UUID(as_uuid=True), ForeignKey("users.id", ondelete="CASCADE"), nullable=False
    )
    target_role: Mapped[str] = mapped_column(USER_ROLE_ENUM, nullable=False)
    reviewer_admin_id: Mapped[uuid.UUID] = mapped_column(UUID(as_uuid=True), ForeignKey("users.id"))
    decision: Mapped[str] = mapped_column(VERIFICATION_STATUS_ENUM, nullable=False)
    syndicate_license_verified: Mapped[str | None] = mapped_column(String(60))
    review_notes_ar: Mapped[str | None] = mapped_column(Text)
    created_at: Mapped[datetime] = mapped_column(DateTime(timezone=True), server_default=func.now())


# [TABLE 29] chat_rooms
class ChatRoom(Base):
    __tablename__ = "chat_rooms"

    id: Mapped[uuid.UUID] = mapped_column(UUID(as_uuid=True), primary_key=True, default=uuid.uuid4)
    patient_id: Mapped[uuid.UUID] = mapped_column(UUID(as_uuid=True), ForeignKey("users.id", ondelete="CASCADE"))
    participant_id: Mapped[uuid.UUID] = mapped_column(
        UUID(as_uuid=True), ForeignKey("users.id", ondelete="CASCADE")
    )
    participant_role: Mapped[str] = mapped_column(USER_ROLE_ENUM, nullable=False)
    last_message_preview: Mapped[str | None] = mapped_column(Text)
    last_message_at: Mapped[datetime | None] = mapped_column(DateTime(timezone=True), server_default=func.now())


# [TABLE 30] chat_messages
class ChatMessage(Base):
    __tablename__ = "chat_messages"

    id: Mapped[uuid.UUID] = mapped_column(UUID(as_uuid=True), primary_key=True, default=uuid.uuid4)
    room_id: Mapped[uuid.UUID] = mapped_column(
        UUID(as_uuid=True), ForeignKey("chat_rooms.id", ondelete="CASCADE"), nullable=False
    )
    sender_id: Mapped[uuid.UUID] = mapped_column(UUID(as_uuid=True), ForeignKey("users.id"), nullable=False)
    message_type: Mapped[str] = mapped_column(String(20), default="TEXT", nullable=False)
    content_text: Mapped[str | None] = mapped_column(Text)
    media_s3_key: Mapped[str | None] = mapped_column(Text)
    is_read: Mapped[bool] = mapped_column(Boolean, default=False, nullable=False)
    idempotency_key: Mapped[str] = mapped_column(String(64), unique=True, nullable=False)
    created_at: Mapped[datetime] = mapped_column(DateTime(timezone=True), server_default=func.now())


# [TABLE 31] appointments
class Appointment(Base):
    __tablename__ = "appointments"

    id: Mapped[uuid.UUID] = mapped_column(UUID(as_uuid=True), primary_key=True, default=uuid.uuid4)
    patient_id: Mapped[uuid.UUID] = mapped_column(UUID(as_uuid=True), ForeignKey("users.id", ondelete="CASCADE"))
    doctor_id: Mapped[uuid.UUID] = mapped_column(UUID(as_uuid=True), ForeignKey("users.id", ondelete="CASCADE"))
    accompanying_caregiver_name: Mapped[str | None] = mapped_column(String(150))
    appointment_type_ar: Mapped[str] = mapped_column(String(150), nullable=False)
    visit_mode: Mapped[str] = mapped_column(String(30), default="IN_CLINIC", nullable=False)
    clinic_room_label_ar: Mapped[str | None] = mapped_column(String(100))
    scheduled_start_utc: Mapped[datetime] = mapped_column(DateTime(timezone=True), nullable=False)
    duration_minutes: Mapped[int] = mapped_column(Integer, default=30, nullable=False)
    status: Mapped[str] = mapped_column(APPOINTMENT_STATUS_ENUM, default="UPCOMING", nullable=False)
    created_at: Mapped[datetime] = mapped_column(DateTime(timezone=True), server_default=func.now())
    updated_at: Mapped[datetime] = mapped_column(DateTime(timezone=True), server_default=func.now())


# [TABLE 32] daily_routine_logs
class DailyRoutineLog(Base):
    __tablename__ = "daily_routine_logs"

    id: Mapped[uuid.UUID] = mapped_column(UUID(as_uuid=True), primary_key=True, default=uuid.uuid4)
    patient_id: Mapped[uuid.UUID] = mapped_column(UUID(as_uuid=True), ForeignKey("users.id", ondelete="CASCADE"))
    routine_date_local: Mapped[date] = mapped_column(Date, server_default=func.current_date(), nullable=False)
    water_completed: Mapped[bool] = mapped_column(Boolean, default=False, nullable=False)
    movement_completed: Mapped[bool] = mapped_column(Boolean, default=False, nullable=False)
    rest_completed: Mapped[bool] = mapped_column(Boolean, default=False, nullable=False)


# [TABLE 33] support_tickets
class SupportTicket(Base):
    __tablename__ = "support_tickets"

    id: Mapped[uuid.UUID] = mapped_column(UUID(as_uuid=True), primary_key=True, default=uuid.uuid4)
    user_id: Mapped[uuid.UUID] = mapped_column(UUID(as_uuid=True), ForeignKey("users.id", ondelete="CASCADE"))
    ticket_type: Mapped[str] = mapped_column(String(30), nullable=False)
    subject_ar: Mapped[str] = mapped_column(String(200), nullable=False)
    description_ar: Mapped[str] = mapped_column(Text, nullable=False)
    status: Mapped[str] = mapped_column(String(20), default="OPEN", nullable=False)
    created_at: Mapped[datetime] = mapped_column(DateTime(timezone=True), server_default=func.now())


# [TABLE 34] dead_letter_sync_logs
class DeadLetterSyncLog(Base):
    __tablename__ = "dead_letter_sync_logs"

    id: Mapped[uuid.UUID] = mapped_column(UUID(as_uuid=True), primary_key=True, default=uuid.uuid4)
    user_id: Mapped[uuid.UUID] = mapped_column(UUID(as_uuid=True), ForeignKey("users.id", ondelete="CASCADE"))
    action_type: Mapped[str] = mapped_column(String(60), nullable=False)
    depends_on_action_id: Mapped[uuid.UUID | None] = mapped_column(UUID(as_uuid=True))
    payload_json: Mapped[dict[str, Any]] = mapped_column(JSONB, nullable=False)
    failure_reason_code: Mapped[str] = mapped_column(String(60), nullable=False)
    is_resolved_by_user: Mapped[bool] = mapped_column(Boolean, default=False, nullable=False)
    created_at: Mapped[datetime] = mapped_column(DateTime(timezone=True), server_default=func.now())


# [TABLE 35] audit_logs
class AuditLog(Base):
    __tablename__ = "audit_logs"

    id: Mapped[int] = mapped_column(BigInteger, primary_key=True, autoincrement=True)
    stream_key: Mapped[str] = mapped_column(String(64), default="SYSTEM", nullable=False)
    actor_user_id: Mapped[uuid.UUID | None] = mapped_column(UUID(as_uuid=True), ForeignKey("users.id"))
    patient_id: Mapped[uuid.UUID | None] = mapped_column(UUID(as_uuid=True), ForeignKey("users.id"))
    event_category: Mapped[str] = mapped_column(String(40), nullable=False)
    event_action: Mapped[str] = mapped_column(String(100), nullable=False)
    payload_json: Mapped[dict[str, Any]] = mapped_column(JSONB, nullable=False)
    ip_address: Mapped[str | None] = mapped_column(String(45))
    prev_hash: Mapped[str] = mapped_column(String(80), default=GENESIS_HASH, nullable=False)
    curr_hash: Mapped[str] = mapped_column(String(80), nullable=False)
    created_at: Mapped[datetime] = mapped_column(DateTime(timezone=True), server_default=func.now())


ALL_35_ORM_MODELS: tuple[type[Any], ...] = (
    User,
    PatientProfile,
    CaregiverProfile,
    DoctorProfile,
    PharmacyProfile,
    CareCircleLink,
    ActiveIngredient,
    DrugCatalog,
    DrugCatalogIngredient,
    DrugInteraction,
    Medication,
    MedicationIngredient,
    MedicationSchedule,
    DoseLog,
    RefillRequest,
    PrescriptionOcrScan,
    PrescriptionOcrItem,
    VitalReading,
    DoctorNote,
    MedicalAttachment,
    OtpVerification,
    RefreshToken,
    BiometricKey,
    FcmDeviceToken,
    SosIncident,
    SosLocationBreadcrumb,
    Notification,
    AdminVerification,
    ChatRoom,
    ChatMessage,
    Appointment,
    DailyRoutineLog,
    SupportTicket,
    DeadLetterSyncLog,
    AuditLog,
)
