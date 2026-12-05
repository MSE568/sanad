"""Locust Load & Chaos Benchmark (`SANAD Master 08 / SANAD_16 Section 4`).

Simulates:
- 500 concurrent Emergency SOS triggers (including indoor/elevator null-GPS fallback; SLA: P99 < 250ms)
- 2,000/min causal offline-batch sync uploads (`UUIDv7` + `depends_on_action_id` non-blocking quarantine)
"""

from __future__ import annotations

import uuid

try:
    from locust import HttpUser, between, events, task

    @events.init_command_line_parser.add_listener
    def _add_jwt_arg(parser) -> None:  # type: ignore[no-untyped-def]
        parser.add_argument(
            "--jwt-token",
            type=str,
            default="dev-load-test-token",
            help="Bearer JWT token used by simulated elderly devices",
        )

    class ElderlySosSurgeUser(HttpUser):
        wait_time = between(0.5, 1.5)

        def _headers(self) -> dict[str, str]:
            token = getattr(self.environment.parsed_options, "jwt_token", "dev-load-test-token")
            return {"Authorization": f"Bearer {token}"}

        @task(3)
        def trigger_indoor_sos_without_gps(self) -> None:
            """Simulates an elderly fall inside an elevator with `latitude=None, longitude=None`."""
            self.client.post(
                "/api/v1/sos/trigger",
                json={
                    "id": str(uuid.uuid4()),
                    "patient_user_id": "0195f3a0-0001-7000-8000-000000000001",
                    "trigger_source": "SOS_BUTTON",
                    "escalation_level": 2,
                    "latitude": None,
                    "longitude": None,
                    "indoor_fallback_used": True,
                    "battery_percent": 34,
                },
                headers=self._headers(),
            )

        @task(2)
        def sync_causal_offline_batch(self) -> None:
            """Simulates Airplane-Mode reconnection flushing UUIDv7 dose & vital operations."""
            create_med_action_id = str(uuid.uuid4())
            self.client.post(
                "/api/v1/sync/offline-batch",
                json={
                    "patient_user_id": "0195f3a0-0001-7000-8000-000000000001",
                    "operations": [
                        {
                            "action_id": create_med_action_id,
                            "action_type": "CREATE_MEDICATION",
                            "payload": {
                                "custom_name_ar": "فيتامين د3 1000 وحدة",
                                "candidate_atc_codes": ["A11CC05"],
                                "candidate_daily_mg": 25.0,
                            },
                        },
                        {
                            "action_id": str(uuid.uuid4()),
                            "action_type": "RECORD_DOSE_TAKEN",
                            "depends_on_action_id": create_med_action_id,
                            "payload": {"status": "TAKEN"},
                        },
                        {
                            "action_id": str(uuid.uuid4()),
                            "action_type": "RECORD_VITAL",
                            "payload": {"systolic_bp": 124, "diastolic_bp": 79},
                        },
                    ],
                },
                headers=self._headers(),
            )

except ImportError:  # pragma: no cover
    ElderlySosSurgeUser = None  # type: ignore[assignment,misc]
