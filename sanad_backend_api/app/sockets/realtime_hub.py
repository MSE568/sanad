"""Socket.IO Multi-Worker Realtime Hub (`AsyncRedisManager`, All 6 Canonical Events & Cross-Worker SID Eviction)."""

from __future__ import annotations

import asyncio
import json
import os
import time
import uuid
from collections import deque
from dataclasses import dataclass, field
from typing import Any

from app.core.config import settings
from app.core.metrics import metrics_registry


CANONICAL_SOCKET_EVENTS: tuple[str, ...] = (
    "sos:location_update",
    "sos:critical_family_alert",
    "dose:missed_escalation",
    "session:care_link_revoked",
    "vitals:abnormal_doctor_alert",
    "chat:message_received",
)


@dataclass
class RealtimeSessionRegistry:
    user_sids: dict[str, set[str]] = field(default_factory=dict)
    room_members: dict[str, set[str]] = field(default_factory=dict)
    emitted_events: deque[dict[str, Any]] = field(default_factory=lambda: deque(maxlen=200))

    def register_connection(self, user_id: str, sid: str, patient_room: str | None = None) -> None:
        self.user_sids.setdefault(user_id, set()).add(sid)
        if patient_room:
            self.room_members.setdefault(patient_room, set()).add(sid)

    def unregister_sid(self, user_id: str, sid: str) -> None:
        if user_id in self.user_sids:
            self.user_sids[user_id].discard(sid)
        for members in self.room_members.values():
            members.discard(sid)

    def revoke_user_from_patient_room(self, revoked_user_id: str, patient_room: str) -> list[str]:
        sids = list(self.user_sids.get(revoked_user_id, set()))
        room_set = self.room_members.get(patient_room, set())
        evicted: list[str] = []
        for sid in sids:
            if sid in room_set:
                room_set.remove(sid)
                evicted.append(sid)
        return evicted

    def record_event(self, event_name: str, room: str, payload: dict[str, Any]) -> None:
        self.emitted_events.append({"event": event_name, "room": room, "payload": payload})


session_registry = RealtimeSessionRegistry()

try:
    import socketio
    from redis.asyncio import Redis
    from app.core.security import check_active_care_circle_link, decode_and_verify_jwt
    from app.database import AsyncSessionLocal

    _use_live_redis = (
        os.getenv("SANAD_USE_LIVE_DB", "1") != "0"
        and (os.getenv("SANAD_USE_LIVE_REDIS") or settings.SANAD_USE_LIVE_REDIS) == "1"
    )
    redis_client: Redis | None = (
        Redis.from_url(settings.REDIS_URL, decode_responses=True) if _use_live_redis else None
    )
    redis_mgr: Any = socketio.AsyncRedisManager(settings.REDIS_URL) if _use_live_redis else None

    sio = socketio.AsyncServer(
        async_mode="asgi",
        client_manager=redis_mgr,
        cors_allowed_origins=settings.CORS_ALLOWED_ORIGINS,
    )

    async def start_worker_eviction_listener() -> None:
        """Subscribes to Redis pub/sub channel so ALL 4 Uvicorn workers evict revoked SIDs locally."""
        if redis_client is None:
            return
        try:
            pubsub = redis_client.pubsub()
            await pubsub.subscribe("sanad:sid_evict")
            async for msg in pubsub.listen():
                if msg.get("type") != "message":
                    continue
                data = json.loads(str(msg["data"]))
                room_name = str(data.get("room_name") or "")
                revoked_member_id = str(data.get("revoked_member_id") or "")
                sids = list(session_registry.user_sids.get(revoked_member_id, set()))
                for sid in sids:
                    try:
                        await sio.leave_room(sid, room_name)
                    except Exception:
                        pass
                session_registry.revoke_user_from_patient_room(revoked_member_id, room_name)
        except asyncio.CancelledError:
            pass
        except Exception:
            pass

    @sio.event
    async def connect(sid: str, environ: dict[str, Any], auth: dict[str, Any] | None) -> None:
        token = None
        if isinstance(auth, dict):
            token = auth.get("token")
        if not token:
            raw_hdr = environ.get("HTTP_AUTHORIZATION") or ""
            if str(raw_hdr).startswith("Bearer "):
                token = str(raw_hdr).removeprefix("Bearer ").strip()
        if not token:
            raise socketio.exceptions.ConnectionRefusedError("MISSING_JWT_TOKEN")
        try:
            claims = await decode_and_verify_jwt(str(token))
        except Exception as exc:
            raise socketio.exceptions.ConnectionRefusedError(f"INVALID_JWT:{exc}") from exc
        user_id = str(claims["sub"])
        role = str(claims.get("role", "PATIENT"))
        await sio.save_session(sid, {"user_id": user_id, "role": role})
        await sio.enter_room(sid, f"user:{user_id}")
        session_registry.register_connection(user_id, sid)
        if redis_client is not None:
            try:
                await redis_client.sadd(f"sio:user_sids:{user_id}", sid)
                await redis_client.expire(f"sio:user_sids:{user_id}", 86400)
            except Exception:
                pass

    @sio.event
    async def disconnect(sid: str) -> None:
        session = await sio.get_session(sid)
        if session and "user_id" in session:
            uid = str(session["user_id"])
            session_registry.unregister_sid(uid, sid)
            if redis_client is not None:
                try:
                    await redis_client.srem(f"sio:user_sids:{uid}", sid)
                except Exception:
                    pass

    @sio.event
    async def join_patient_telemetry_room(sid: str, data: dict[str, Any]) -> None:
        session = await sio.get_session(sid)
        payload = data or {}
        patient_id = str(payload.get("patient_id", ""))
        required_flag = str(payload.get("required_flag") or "can_view_daily_vitals")
        if required_flag not in ("can_view_daily_vitals", "can_receive_sos_alerts", "can_receive_med_alerts"):
            required_flag = "can_view_daily_vitals"
        if not session or not patient_id:
            await sio.emit("error", {"code": "FORBIDDEN_ROOM_JOIN"}, to=sid)
            return

        use_live_db = os.getenv("SANAD_USE_LIVE_DB", "1") != "0" and AsyncSessionLocal is not None
        if use_live_db:
            async with AsyncSessionLocal() as db:
                allowed = await check_active_care_circle_link(
                    str(session["user_id"]),
                    str(session["role"]),
                    patient_id,
                    db=db,
                    required_flag=required_flag,
                )
        else:
            allowed = await check_active_care_circle_link(
                str(session["user_id"]),
                str(session["role"]),
                patient_id,
                db=None,
                required_flag=required_flag,
            )

        if not allowed:
            await sio.emit("error", {"code": "FORBIDDEN_ROOM_JOIN"}, to=sid)
            return
        room_name = f"patient_stream:{patient_id}"
        await sio.enter_room(sid, room_name)
        session_registry.register_connection(str(session["user_id"]), sid, room_name)

    @sio.event
    async def join_chat_room(sid: str, data: dict[str, Any]) -> None:
        session = await sio.get_session(sid)
        payload = data or {}
        room_id = str(payload.get("room_id") or "").strip()
        if not session or not room_id:
            await sio.emit("error", {"code": "FORBIDDEN_CHAT_ROOM_JOIN"}, to=sid)
            return
        uid = str(session["user_id"])
        allowed = False
        use_live_db = os.getenv("SANAD_USE_LIVE_DB", "1") != "0" and AsyncSessionLocal is not None
        if use_live_db:
            try:
                from sqlalchemy import select
                from app.models.orm_models import ChatRoom

                async with AsyncSessionLocal() as db:
                    r_uuid = uuid.UUID(room_id)
                    room_obj = (await db.execute(select(ChatRoom).where(ChatRoom.id == r_uuid))).scalar_one_or_none()
                    if room_obj is not None and uid in (str(room_obj.patient_id), str(room_obj.participant_id)):
                        allowed = True
            except Exception:
                allowed = False
        else:
            from app.services.runtime_ledger import ledger

            room_dict = ledger.chat_rooms.get(room_id)
            allowed = bool(room_dict and uid in (str(room_dict.get("patient_id")), str(room_dict.get("participant_id"))))
        if not allowed:
            await sio.emit("error", {"code": "FORBIDDEN_CHAT_ROOM_JOIN"}, to=sid)
            return
        chat_room_name = f"chat_room:{room_id}"
        await sio.enter_room(sid, chat_room_name)
        session_registry.register_connection(uid, sid, chat_room_name)

    _sync_write_mgr: Any = None

    def _emit_via_sync_redis(event_name: str, payload: dict[str, Any], room: str) -> None:
        global _sync_write_mgr
        if not _use_live_redis:
            return
        if _sync_write_mgr is None:
            _sync_write_mgr = socketio.RedisManager(settings.REDIS_URL, write_only=True)
        _sync_write_mgr.emit(event_name, payload, room=room)

    async def emit_sanad_event(
        event_name: str,
        payload: dict[str, Any],
        *,
        room: str,
    ) -> None:
        if event_name not in CANONICAL_SOCKET_EVENTS:
            raise ValueError(f"UNREGISTERED_SOCKET_EVENT:{event_name}")
        session_registry.record_event(event_name, room, payload)
        try:
            await sio.emit(event_name, payload, room=room)
        except Exception:
            try:
                _emit_via_sync_redis(event_name, payload, room)
            except Exception:
                pass

    async def emit_care_link_revoked_event(*, patient_id: str, revoked_member_id: str, link_id: str) -> None:
        await emit_sanad_event(
            "session:care_link_revoked",
            {
                "link_id": link_id,
                "patient_id": patient_id,
                "message_ar": "قام المريض بإلغاء ربط الحساب وإيقاف مشاركة البيانات اللحظية",
            },
            room=f"user:{revoked_member_id}",
        )

    async def revoke_member_realtime_access(patient_id: str, revoked_member_id: str) -> list[str]:
        started = time.monotonic()
        room_name = f"patient_stream:{patient_id}"
        evicted = session_registry.revoke_user_from_patient_room(revoked_member_id, room_name)
        await emit_sanad_event(
            "session:care_link_revoked",
            {
                "patient_id": patient_id,
                "message_ar": "قام المريض بإلغاء ربط الحساب وإيقاف مشاركة البيانات اللحظية",
            },
            room=f"user:{revoked_member_id}",
        )
        active_sids: set[str] = set(evicted)
        if redis_client is not None:
            try:
                redis_sids = await redis_client.smembers(f"sio:user_sids:{revoked_member_id}")
                active_sids.update(redis_sids)
                await redis_client.publish(
                    "sanad:sid_evict",
                    json.dumps({"room_name": room_name, "revoked_member_id": revoked_member_id}),
                )
            except Exception:
                pass
        for sid in active_sids:
            try:
                await sio.leave_room(sid, room_name)
            except Exception:
                pass
        metrics_registry.observe_eviction_latency(time.monotonic() - started)
        return sorted(active_sids)

except ImportError:  # pragma: no cover
    sio = None  # type: ignore[assignment]
    redis_client = None  # type: ignore[assignment]

    async def start_worker_eviction_listener() -> None:
        return None

    async def emit_sanad_event(
        event_name: str,
        payload: dict[str, Any],
        *,
        room: str,
    ) -> None:
        if event_name not in CANONICAL_SOCKET_EVENTS:
            raise ValueError(f"UNREGISTERED_SOCKET_EVENT:{event_name}")
        session_registry.record_event(event_name, room, payload)

    async def emit_care_link_revoked_event(*, patient_id: str, revoked_member_id: str, link_id: str) -> None:
        await emit_sanad_event(
            "session:care_link_revoked",
            {
                "link_id": link_id,
                "patient_id": patient_id,
                "message_ar": "قام المريض بإلغاء ربط الحساب وإيقاف مشاركة البيانات اللحظية",
            },
            room=f"user:{revoked_member_id}",
        )

    async def revoke_member_realtime_access(patient_id: str, revoked_member_id: str) -> list[str]:
        await emit_sanad_event(
            "session:care_link_revoked",
            {
                "patient_id": patient_id,
                "message_ar": "قام المريض بإلغاء ربط الحساب وإيقاف مشاركة البيانات اللحظية",
            },
            room=f"user:{revoked_member_id}",
        )
        return session_registry.revoke_user_from_patient_room(
            revoked_member_id, f"patient_stream:{patient_id}"
        )
