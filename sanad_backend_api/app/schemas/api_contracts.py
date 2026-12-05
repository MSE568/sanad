"""Pydantic v2 Request/Response Contracts for all 70 OpenAPI 3.1.0 Operations (`SANAD_07 & SANAD_11`)."""

from __future__ import annotations

from typing import Any
from pydantic import BaseModel, Field


class ScheduleCreateItem(BaseModel):
    id: str = Field(..., description="Client-generated UUIDv7 for offline referential integrity")
    scheduled_time: str = Field(default="08:00")
    days_of_week: list[int] = Field(default_factory=lambda: [1, 2, 3, 4, 5, 6, 7])
    max_daily_doses: int = Field(default=4, ge=1, le=12)


class MedicationCreateRequest(BaseModel):
    id: str | None = None
    patient_user_id: str = "0195f3a0-0001-7000-8000-000000000001"
    drug_catalog_id: str | None = None
    custom_name_ar: str
    dosage_text_ar: str = "قرص واحد"
    frequency_type: str = "ONCE_DAILY"
    is_prn: bool = False
    instructions_timing: str = "AFTER_FOOD"
    stock_pills_remaining: int = Field(default=30, ge=0)
    low_stock_threshold: int = 5
    override_ddi_warning: bool = False
    candidate_atc_codes: list[str] = Field(default_factory=list)
    candidate_daily_mg: float = 0.0
    schedules: list[ScheduleCreateItem] = Field(default_factory=list)


class DoseActionRequest(BaseModel):
    dose_log_id: str
    patient_user_id: str = "0195f3a0-0001-7000-8000-000000000001"
    schedule_id: str | None = None
    medication_id: str = "0195f3a0-d001-7000-8000-000000000001"
    action: str  # TAKEN | SNOOZED_15M | SKIPPED
    confirmed_via: str = "TOUCH_BUTTON"
    idempotency_key: str | None = None


class OfflineSyncOperationItem(BaseModel):
    action_id: str
    action_type: str
    depends_on_action_id: str | None = None
    idempotency_key: str | None = None
    payload: dict[str, Any] = Field(default_factory=dict)


class OfflineBatchSyncRequest(BaseModel):
    patient_user_id: str = "0195f3a0-0001-7000-8000-000000000001"
    operations: list[OfflineSyncOperationItem] = Field(default_factory=list)
