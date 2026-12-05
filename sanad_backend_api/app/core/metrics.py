"""OpenTelemetry / Prometheus Operational Metrics & SLA Trackers (`SANAD Master 08 Section 5`)."""

from __future__ import annotations

from dataclasses import dataclass, field


@dataclass
class SanadMetricsRegistry:
    sos_trigger_latencies_sec: list[float] = field(default_factory=list)
    care_circle_eviction_latencies_sec: list[float] = field(default_factory=list)
    ocr_vllm_inference_latencies_sec: list[float] = field(default_factory=list)
    dead_letter_sync_quarantined_total: int = 0

    def observe_sos_latency(self, seconds: float) -> None:
        self.sos_trigger_latencies_sec.append(round(seconds, 5))

    def observe_eviction_latency(self, seconds: float) -> None:
        self.care_circle_eviction_latencies_sec.append(round(seconds, 5))

    def observe_ocr_latency(self, seconds: float) -> None:
        self.ocr_vllm_inference_latencies_sec.append(round(seconds, 5))

    def inc_dead_letter_quarantined(self, count: int = 1) -> None:
        self.dead_letter_sync_quarantined_total += count

    def render_prometheus_text(self) -> str:
        sos_count = len(self.sos_trigger_latencies_sec)
        sos_sum = sum(self.sos_trigger_latencies_sec)
        ev_count = len(self.care_circle_eviction_latencies_sec)
        ev_sum = sum(self.care_circle_eviction_latencies_sec)
        ocr_count = len(self.ocr_vllm_inference_latencies_sec)
        ocr_sum = sum(self.ocr_vllm_inference_latencies_sec)
        return "\n".join(
            [
                "# HELP sanad_sos_trigger_latency_seconds SOS trigger latency (SLA P99 < 0.250s)",
                "# TYPE sanad_sos_trigger_latency_seconds summary",
                f"sanad_sos_trigger_latency_seconds_count {sos_count}",
                f"sanad_sos_trigger_latency_seconds_sum {sos_sum:.5f}",
                "# HELP sanad_care_circle_eviction_latency_seconds Socket.IO SID eviction latency (SLA P99 < 0.500s)",
                "# TYPE sanad_care_circle_eviction_latency_seconds summary",
                f"sanad_care_circle_eviction_latency_seconds_count {ev_count}",
                f"sanad_care_circle_eviction_latency_seconds_sum {ev_sum:.5f}",
                "# HELP sanad_ocr_vllm_inference_seconds Prescription OCR inference latency (SLA P95 < 1.80s)",
                "# TYPE sanad_ocr_vllm_inference_seconds summary",
                f"sanad_ocr_vllm_inference_seconds_count {ocr_count}",
                f"sanad_ocr_vllm_inference_seconds_sum {ocr_sum:.5f}",
                "# HELP sanad_dead_letter_sync_quarantined_total Offline sync operations quarantined on 409 DDI",
                "# TYPE sanad_dead_letter_sync_quarantined_total counter",
                f"sanad_dead_letter_sync_quarantined_total {self.dead_letter_sync_quarantined_total}",
                "",
            ]
        )


metrics_registry = SanadMetricsRegistry()
