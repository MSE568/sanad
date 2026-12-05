"""FastAPI v1 Master Router aggregating all 70 OpenAPI 3.1.0 Operations."""

from __future__ import annotations

from app.api.v1._fastapi_compat import APIRouter

from app.api.v1.endpoints.auth_and_users_router import router as auth_users_router
from app.api.v1.endpoints.care_circle_chat_clinical_router import router as care_chat_router
from app.api.v1.endpoints.medications_ocr_voice_router import router as meds_ocr_voice_router
from app.api.v1.endpoints.sync_pharmacy_admin_router import router as sync_pharmacy_admin_router
from app.api.v1.endpoints.vitals_and_sos_router import router as vitals_sos_router

api_v1_router = APIRouter(prefix="/api/v1")
api_v1_router.include_router(auth_users_router, tags=["01-Auth-and-Users"])
api_v1_router.include_router(meds_ocr_voice_router, tags=["03-Medications-OCR-Voice"])
api_v1_router.include_router(vitals_sos_router, tags=["06-Vitals-and-SOS"])
api_v1_router.include_router(care_chat_router, tags=["08-CareCircle-Chat-Clinical"])
api_v1_router.include_router(sync_pharmacy_admin_router, tags=["10-Sync-Pharmacy-Admin"])
