# دليل اختبارات الجودة الشاملة والمراقبة اللحظية لمشروع سَنَد (`SANAD Testing, QA, Load Benchmarking & OpenTelemetry Observability Runbook v2.5.0-Audited`)

**اسم المشروع:** سَنَد — معك في كل خطوة (`SANAD Smart Healthcare & Emergency Response Platform v2.5.0-Audited`)  
**رقم الوثيقة في الموسوعة:** الملف رقم `16` من أصل `18` ملفاً (`SANAD_16`)  
**الهدف الهندسي:** إثبات جاهزية النظام للإنتاج والمناقشة الأكاديمية عبر حزمة اختبارات آلية قابلة للتشغيل (`Pytest Async`, `Flutter bloc_test`, `Locust Load Testing`, `Golden Accessibility Tests`) متطابقة 100% بالاسم والمسار مع ملفات الكود (`SANAD_04`, `SANAD_06`, `SANAD_10`) ومنظومة مراقبة لحظية (`OpenTelemetry + Prometheus + Grafana`).

## 1. هرم الاختبارات الهندسية لمنصة سَنَد (`SANAD 4-Layer Testing Pyramid`)

| طبقة الاختبار | الأداة / الإطار المعتمد | النطاق المستهدف | معيار النجاح الإلزامي (`Pass Gate`) |
| :--- | :--- | :--- | :--- |
| **1. اختبارات الوحدات والمنطق الطبي (`Unit & Clinical Logic Tests`)** | `pytest` + `hypothesis` (Backend) / `flutter_test` + `bloc_test` (Mobile) | دالة `calculate_clinical_stability_7d` (`CSS v2.5`)، مصفوفة `DDInter 2.0`، محلل `Ieee11073Parser`، ومطابقة `RapidFuzz` | تغطية `>= 92%` لمنطق الأعمال الطبي وصفر أخطاء في الحالات الحدية |
| **2. اختبارات التكامل وقواعد البيانات (`Integration & Concurrency Tests`)** | `pytest-asyncio` + `httpx.AsyncClient` + `PostgreSQL 16 Testcontainers` | التريجر `trg_dose_logs_state_machine`، تسلسل `audit_logs` بـ `pg_advisory_xact_lock` (`prev_hash / curr_hash`)، و`Redis GETDEL` | نجاح 50 طلب متزامن بدون `Deadlock` أو `Hash Chain Fork` أو `State Regression` |
| **3. اختبارات الواجهات وإمكانية الوصول (`Widget, Golden & Accessibility Tests`)** | `flutter_test` + `golden_toolkit` + `SemanticsGuideline` | الـ 47 شاشة عند مقاسات الخط الثلاثة (`1.0x`, `1.25x`, `1.45x`) وتباين `AAA` ومساحة اللمس `>= 56dp` | صفر `RenderFlex overflowed` في أي شاشة عند تكبير الخط إلى `145%` |
| **4. اختبارات الضغط والطوارئ (`Load & Chaos Engineering`)** | `Locust` + `python-socketio[client]` | 500 بلاغ طوارئ `SOS` متزامن + 2,000 طلب مزامنة `offline-batch` في الدقيقة | زمن استجابة `POST /sos/trigger` عند `P99 < 250ms`، وطرد المرافق المُلغى في `< 500ms` |

## 2. اختبارات التزامن والحالات الحدية في الباك إند (`Pytest Async Concurrency Suite`)

### 2.1 ملف `sanad_backend_api/tests/test_v25_critical_invariants.py` (متطابق 100% مع `SANAD_04` و`SANAD_10`)
يختبر هذا الملف أخطر 4 ضمانات هندسية في `v2.5.0-Audited`:
1. **اتصال دالة `CSS v2.5` (`piecewise_linear_risk` / `calculate_clinical_stability_7d`) وعدم حدوث `ZeroDivisionError` عند غياب الضغط.**
2. **سقف بطء القلب الحاد مع حاصرات بيتا (`Concor 5mg / C07AB07` -> `css_score <= 25.0 CRITICAL`).**
3. **منع التراجع من حالة `TAKEN` إلى `MISSED_ESCALATED` تحت التزامن (`trg_dose_logs_state_machine`).**
4. **خطية سلسلة التدقيق الجنائي `audit_logs` (`prev_hash / curr_hash`) تحت الإدخال المتوازي (`pg_advisory_xact_lock`).**

```python
# sanad_backend_api/tests/test_v25_critical_invariants.py
import asyncio
import uuid
import pytest
from sqlalchemy import text

from app.services.clinical_stability_calculator import (
    VitalPoint,
    calculate_clinical_stability_7d,
    piecewise_linear_risk,
    SYS_BP_KNOTS,
)
from app.services.audit_chain_service import append_tamper_evident_audit_log


def test_css_v25_continuity_and_zero_division_safety():
    """يثبت عدم وجود قفزة 28 نقطة بين 139 و 140 mmHg وعدم حدوث ZeroDivisionError عند غياب الضغط."""
    risk_139 = piecewise_linear_risk(139.0, SYS_BP_KNOTS)
    risk_140 = piecewise_linear_risk(140.0, SYS_BP_KNOTS)
    assert abs(risk_140 - risk_139) < 3.0

    # مريض سجل قراءات سكر صائم فقط بدون أي قراءات ضغط (len(bp_sys) == 0)
    points = [
        VitalPoint(recorded_date_local=f"2026-11-2{d}", glucose_mg_dl=105, glucose_context="FASTING", heart_rate_bpm=72, spo2_percent=97)
        for d in range(1, 6)
    ]
    result = calculate_clinical_stability_7d(
        points=points,
        adherence_ratio=0.95,
        routine_ratio=0.80,
        active_atc_codes=["A10BA02"],  # Metformin
    )
    assert result["css_score"] > 85.0
    assert result["classification"] == "STABLE"
    assert result["hard_override_applied"] is False


def test_css_v25_beta_blocker_bradycardia_hard_cap():
    """يثبت أن هبوط النبض إلى 42 bpm مع تناول Concor (C07AB07) يفرض سقفاً صارماً <= 25% CRITICAL."""
    points = [
        VitalPoint(recorded_date_local="2026-11-21", systolic_bp=122, diastolic_bp=78, heart_rate_bpm=70, spo2_percent=98),
        VitalPoint(recorded_date_local="2026-11-22", systolic_bp=124, diastolic_bp=80, heart_rate_bpm=42, spo2_percent=98),
    ]
    result = calculate_clinical_stability_7d(
        points=points,
        adherence_ratio=1.0,
        routine_ratio=1.0,
        active_atc_codes=["C07AB07"],  # Bisoprolol (Concor 5mg)
    )
    assert result["hard_override_applied"] is True
    assert result["css_score"] <= 25.0
    assert result["classification"] == "CRITICAL"
    assert "BETA_BLOCKER_SEVERE_BRADYCARDIA" in result["flags"]


@pytest.mark.asyncio
async def test_audit_log_concurrent_inserts_never_fork(db_session_factory):
    """يطلق 20 عملية إدخال متزامنة لنفس المريض ويثبت أن سلسلة SHA-256 (prev_hash -> curr_hash) خطية 100%."""
    patient_id = uuid.uuid4()

    async def _worker(idx: int):
        async with db_session_factory() as session:
            async with session.begin():
                await append_tamper_evident_audit_log(
                    db=session,
                    actor_user_id=patient_id,
                    patient_id=patient_id,
                    event_category="HEALTH_VITAL",
                    event_action=f"CONCURRENT_TEST_{idx}",
                    payload_json={"seq": idx},
                    ip_address="127.0.0.1",
                )

    await asyncio.gather(*[_worker(i) for i in range(20)])

    async with db_session_factory() as verify_session:
        rows = (
            await verify_session.execute(
                text(
                    "SELECT prev_hash, curr_hash FROM audit_logs "
                    "WHERE stream_key = :sk ORDER BY id ASC"
                ),
                {"sk": f"PATIENT:{patient_id}"},
            )
        ).fetchall()
        assert len(rows) == 20
        for i in range(1, len(rows)):
            assert rows[i].prev_hash == rows[i - 1].curr_hash
```

## 3. اختبارات الموبايل وإمكانية الوصول لكبار السن (`Flutter Golden & SFLOAT Unit Tests`)

### 3.1 ملف `sanad_mobile_app/test/ble/ieee_11073_parser_test.dart` (متطابق 100% مع `SANAD_03` و`SANAD_06`)
```dart
import 'dart:typed_data';
import 'package:flutter_test/flutter_test.dart';
import 'package:sanad_healthcare/features/health_record_and_vitals/domain/parsers/ieee_11073_parser.dart';

void main() {
  group('IEEE-11073 16-bit SFLOAT Medical Parser Tests', () {
    test('Returns double.nan for 0x07FF NaN sentinel instead of 2047', () {
      final val = Ieee11073Parser.parseSFloat(0x07FF);
      expect(val.isNaN, isTrue);
    });

    test('Decodes Blood Pressure packet (125/82 mmHg, HR 74 bpm) accurately', () {
      final packet = Uint8List.fromList([
        0x04,
        0x7D, 0x00,
        0x52, 0x00,
        0x60, 0x00,
        0x4A, 0x00,
      ]);
      final reading = Ieee11073Parser.parseBloodPressureMeasurement(packet);
      expect(reading, isNotNull);
      expect(reading!.systolicMmHg, equals(125.0));
      expect(reading.diastolicMmHg, equals(82.0));
      expect(reading.pulseBpm, equals(74.0));
    });
  });
}
```

### 3.2 اختبار عدم انكسار الواجهة عند تكبير الخط إلى `1.45x` (`Accessibility Overflow Gate`)
```dart
// sanad_mobile_app/test/accessibility/elderly_text_scale_overflow_test.dart
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

Future<void> pumpWithElderlyScale(WidgetTester tester, Widget screen) async {
  await tester.pumpWidget(
    MediaQuery(
      data: const MediaQueryData(
        size: Size(406, 848),
        textScaler: TextScaler.linear(1.45), // EXTRA_LARGE preset
      ),
      child: Directionality(
        textDirection: TextDirection.rtl,
        child: MaterialApp(home: screen),
      ),
    ),
  );
  await tester.pumpAndSettle();
}
```

## 4. اختبار الضغط لمسار الطوارئ (`Locust SOS Surge Benchmark`)

```python
# sanad_backend_api/tests/load/locustfile_sos_surge.py
import uuid
from locust import HttpUser, task, between

class ElderlySosSurgeUser(HttpUser):
    wait_time = between(0.5, 1.5)

    @task(3)
    def trigger_indoor_sos_without_gps(self):
        """يحاكي سقوط مسن داخل مصعد بدون إشارة GPS (latitude=None, longitude=None)."""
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
            headers={"Authorization": f"Bearer {self.environment.parsed_options.jwt_token}"},
        )
```

## 5. المراقبة اللحظية ومؤشرات مستوى الخدمة (`OpenTelemetry, Prometheus & SLAs`)

| المؤشر التشغيلي (`Prometheus Metric`) | الهدف الهندسي (`SLO / SLA`) | عتبة التنبيه الفوري (`Alertmanager Rule`) |
| :--- | :--- | :--- |
| **`sanad_sos_trigger_latency_seconds_bucket`** | `P99 < 0.250s` (`250ms`) | إطلاق تنبيه `P0 Critical` إذا تجاوز `P99 > 0.400s` لمدة دقيقة |
| **`sanad_care_circle_eviction_latency_seconds`** | `P99 < 0.500s` (`500ms`) | إطلاق تنبيه أمني إذا تجاوز طرد `Socket.IO SIDs` حاجز `1.0s` |
| **`sanad_ocr_vllm_inference_seconds`** | `P95 < 1.80s` على كارت `L4` | تنبيه عند ارتفاع طابور `vLLM` لأكثر من 8 روشتات متزامنة |
| **`sanad_dead_letter_sync_quarantined_total`** | مراقبة تعارضات `409 DDI` غير المتصلة | إشعار لحظي للطبيب والمرافق عند دخول أي دواء في `dead_letter_sync_logs` |
