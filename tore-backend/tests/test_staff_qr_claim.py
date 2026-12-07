"""Un compte qui scanne un QR staff signé (pack QR / attribution portail)
rejoint le staff de la soirée, sans contourner révocation ni expiration."""
from __future__ import annotations

import secrets
from datetime import datetime, timedelta

from fastapi.testclient import TestClient

from app.services.qr_signing_service import sign_payload
from db import Base, engine, get_session, now_utc
from main import app
from models import (
    AppToken,
    Bar,
    Event,
    EventModuleConfig,
    EventQrToken,
    EventStaff,
    EventStaffAssignment,
    PartnerUser,
)


def _guest(client: TestClient) -> tuple[str, str]:
    out = client.post("/auth/guest", json={"display_name": f"staff-{secrets.token_hex(2)}"}).json()
    token = out["token"]
    me = client.get("/auth/me", headers={"Authorization": f"Bearer {token}"}).json()
    user_id = me.get("id") or me.get("user_id") or (me.get("user") or {}).get("id")
    return token, str(user_id)


def _event() -> int:
    Base.metadata.create_all(engine)
    s = get_session()
    try:
        bar = Bar(name="Staff Bar", city="Liege", partner_code=f"ST{secrets.token_hex(3)}")
        s.add(bar)
        s.flush()
        event = Event(
            bar_id=bar.id,
            name="Staff Event",
            starts_at=datetime.utcnow().replace(microsecond=0) - timedelta(hours=1),
            ends_at=datetime.utcnow().replace(microsecond=0) + timedelta(hours=4),
        )
        s.add(event)
        s.flush()
        s.add(EventModuleConfig(event_id=event.id, entry_enabled=True, orders_enabled=True))
        s.commit()
        return event.id
    finally:
        s.close()


def _signed_token(event_id: int, qr_type: str, *, role: str | None = None, assignment_role: str | None = None) -> str:
    token_id = f"tok-{secrets.token_hex(5)}"
    nonce = secrets.token_hex(4)
    issued = (now_utc() - timedelta(minutes=1)).replace(microsecond=0)
    expires = (now_utc() + timedelta(hours=2)).replace(microsecond=0)
    issued_iso, expires_iso = issued.isoformat() + "Z", expires.isoformat() + "Z"
    sig = sign_payload(qr_type, event_id, issued_iso, expires_iso, token_id, nonce)
    raw = f"tore://{qr_type}?event_id={event_id}&issued_at={issued_iso}&expires_at={expires_iso}&token_id={token_id}&nonce={nonce}&sig={sig}"
    s = get_session()
    try:
        assignment_id = None
        if assignment_role:
            partner = PartnerUser(display_name=f"mgr-{secrets.token_hex(2)}", pin_hash="x", is_active=True)
            s.add(partner)
            s.flush()
            assignment = EventStaffAssignment(event_id=event_id, role=assignment_role, created_by_user_id=partner.id)
            s.add(assignment)
            s.flush()
            assignment_id = assignment.id
        s.add(EventQrToken(event_id=event_id, qr_type=qr_type.upper(), role=role, assignment_id=assignment_id,
                           token_id=token_id, nonce=nonce, payload=raw, signature=sig,
                           issued_at=issued, expires_at=expires))
        s.commit()
    finally:
        s.close()
    return raw


def _resolve(client: TestClient, token: str, raw: str) -> dict:
    res = client.post("/qr/resolve", json={"raw": raw}, headers={"Authorization": f"Bearer {token}"})
    assert res.status_code == 200, res.text
    return res.json()


def _staff_row(event_id: int, user_id: str):
    s = get_session()
    try:
        return s.query(EventStaff).filter(EventStaff.event_id == event_id, EventStaff.user_id == user_id).first()
    finally:
        s.close()


def test_entry_staff_pack_qr_makes_scanner_entry_staff():
    client = TestClient(app)
    event_id = _event()
    token, user_id = _guest(client)
    out = _resolve(client, token, _signed_token(event_id, "entry_staff"))
    assert out["valid"] is True
    assert out["granted_role"] == "entry"
    row = _staff_row(event_id, user_id)
    assert row is not None and row.role == "entry" and row.expires_at is not None


def test_manager_assignment_qr_grants_admin_and_bar_role_works():
    client = TestClient(app)
    event_id = _event()
    token, _ = _guest(client)
    manager = _resolve(client, token, _signed_token(event_id, "bar_staff", role="manager", assignment_role="MANAGER"))
    assert manager["valid"] is True
    assert manager["granted_role"] == "admin"

    token_bar, user_bar = _guest(client)
    bar = _resolve(client, token_bar, _signed_token(event_id, "bar_staff"))
    assert bar["valid"] is True
    assert _staff_row(event_id, user_bar).role == "bar"


def test_revoked_staff_is_not_reactivated_by_qr():
    client = TestClient(app)
    event_id = _event()
    token, user_id = _guest(client)
    s = get_session()
    try:
        s.add(EventStaff(event_id=event_id, user_id=user_id, role="entry", is_active=False,
                         created_at=now_utc(), revoked_at=now_utc()))
        s.commit()
    finally:
        s.close()
    out = _resolve(client, token, _signed_token(event_id, "entry_staff"))
    assert out["valid"] is False
    assert out["reason"] == "forbidden"


def test_revoked_assignment_does_not_grant_staff():
    client = TestClient(app)
    event_id = _event()
    token, user_id = _guest(client)
    raw = _signed_token(event_id, "bar_staff", role="manager", assignment_role="MANAGER")
    s = get_session()
    try:
        assignment = s.query(EventStaffAssignment).filter(EventStaffAssignment.event_id == event_id).first()
        assignment.revoked_at = now_utc()
        s.commit()
    finally:
        s.close()
    out = _resolve(client, token, raw)
    assert out["valid"] is False
    assert _staff_row(event_id, user_id) is None


def test_join_qr_never_grants_staff():
    client = TestClient(app)
    event_id = _event()
    token, user_id = _guest(client)
    _resolve(client, token, _signed_token(event_id, "join_event"))
    assert _staff_row(event_id, user_id) is None
