"""IANA `Africa/Cairo` DST-Safe Timezone & Hijri Date Utilities (`SANAD_02 & SANAD_04`)."""

from __future__ import annotations

from datetime import date, datetime, time, timedelta, timezone
from zoneinfo import ZoneInfo


CAIRO_TZ = ZoneInfo("Africa/Cairo")


def now_cairo() -> datetime:
    return datetime.now(tz=CAIRO_TZ)


def today_cairo_iso() -> str:
    return now_cairo().date().isoformat()


def combine_cairo_local_to_utc(local_day: date, hhmm: str) -> datetime:
    parts = [int(p) for p in hhmm.split(":")[:2]]
    local_dt = datetime.combine(local_day, time(hour=parts[0], minute=parts[1]), tzinfo=CAIRO_TZ)
    return local_dt.astimezone(timezone.utc)


def format_hijri_gregorian_ar(target_date: date | None = None) -> str:
    d = target_date or now_cairo().date()
    try:
        from hijri_converter import Gregorian  # type: ignore

        h = Gregorian(d.year, d.month, d.day).to_hijri()
        return f"{h.day} {h.month_name('ar')} {h.year} هـ — {d.isoformat()}"
    except ImportError:
        # Astronomical tabular Hijri approximation fallback
        jd = d.toordinal() + 1721425
        l_val = jd - 1948440 + 10632
        n_val = (l_val - 1) // 10631
        l_val = l_val - 10631 * n_val + 354
        j_val = ((10985 - l_val) // 5316) * ((50 * l_val) // 17719) + (l_val // 5670) * ((43 * l_val) // 15238)
        l_val = l_val - ((30 - j_val) // 15) * ((17719 * j_val) // 50) - (j_val // 16) * ((15238 * j_val) // 43) + 29
        h_month = (24 * l_val) // 709
        h_day = l_val - (709 * h_month) // 24
        h_year = 30 * n_val + j_val - 30
        months_ar = (
            "",
            "محرم",
            "صفر",
            "ربيع الأول",
            "ربيع الآخر",
            "جمادى الأولى",
            "جمادى الآخرة",
            "رجب",
            "شعبان",
            "رمضان",
            "شوال",
            "ذو القعدة",
            "ذو الحجة",
        )
        m_name = months_ar[h_month] if 1 <= h_month <= 12 else "شعبان"
        return f"{h_day} {m_name} {h_year} هـ — {d.isoformat()}"


__all__ = ["CAIRO_TZ", "now_cairo", "today_cairo_iso", "combine_cairo_local_to_utc", "format_hijri_gregorian_ar", "timedelta"]
