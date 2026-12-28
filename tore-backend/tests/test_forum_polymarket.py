"""Polymarket sur le Forum : la case de la soirée active vraiment les marchés."""

from datetime import timedelta

from db import get_session, now_utc
from models import EventConfig, EventModuleConfig
from tests.test_event_manager_cohosting import _guest, _headers, _structure, client, setup_function  # noqa: F401


def _event(token: str, slug: str, *, polymarket: bool, name: str = "Soirée défis") -> int:
    start = now_utc() - timedelta(hours=1)
    created = client.post(
        f"/forum/structures/{slug}/event-manager",
        json={
            "name": name,
            "starts_at": start.isoformat(),
            "ends_at": (start + timedelta(hours=6)).isoformat(),
            "modules_on": {"polymarket": polymarket, "battles": True},
        },
        headers=_headers(token),
    )
    assert created.status_code == 201, created.text
    return created.json()["id"]


def _market(token: str, event_id: int, key: str = "market-1"):
    return client.post(
        f"/events/{event_id}/polymarket",
        json={"question": "Plus de 100 entrées ce soir ?", "type": "objective", "rule": {"metric": "entries", "threshold": 100}},
        headers=_headers(token, key),
    )


def _publish(token: str, slug: str, event_id: int) -> None:
    base = f"/forum/structures/{slug}"
    structure = client.post(f"{base}/publish", json={"reason": "Ouverture au public"}, headers=_headers(token, "publish-structure"))
    assert structure.status_code == 200, structure.text
    event = client.patch(f"{base}/event-manager/{event_id}", json={"publication_status": "PUBLISHED"}, headers=_headers(token))
    assert event.status_code == 200, event.text


def test_forum_checkbox_switches_markets_on_and_off():
    token, _ = _guest("Orga")
    slug = _structure(token, "Comité Picks", "picks-structure")["slug"]
    event_id = _event(token, slug, polymarket=False)
    path = f"/forum/structures/{slug}/event-manager/{event_id}"
    assert _market(token, event_id).status_code == 403

    client.patch(path, json={"modules_on": {"polymarket": True}}, headers=_headers(token))
    assert _market(token, event_id).status_code == 200
    assert len(client.get(f"/events/{event_id}/polymarket").json()["items"]) == 1

    # Un ancien réglage de l'app ou du portail ne doit pas contredire la case.
    with get_session() as db:
        db.query(EventConfig).filter(EventConfig.event_id == event_id).delete()
        db.add(EventConfig(event_id=event_id, allow_user_bets=True))
        db.add(EventModuleConfig(event_id=event_id, polymarket_enabled=True))
        db.commit()
    client.patch(path, json={"modules_on": {"polymarket": False}}, headers=_headers(token))
    assert client.get(f"/events/{event_id}/polymarket").status_code == 403
    client.patch(path, json={"modules_on": {"polymarket": True}}, headers=_headers(token))
    assert client.get(f"/events/{event_id}/polymarket").status_code == 200


def test_portal_module_setting_keeps_the_last_word():
    token, _ = _guest("Orga")
    slug = _structure(token, "Comité Portail", "portal-structure")["slug"]
    event_id = _event(token, slug, polymarket=True)
    with get_session() as db:
        db.add(EventModuleConfig(event_id=event_id, polymarket_enabled=False))
        db.commit()
    assert client.get(f"/events/{event_id}/polymarket").status_code == 403


def test_only_organizers_create_markets():
    owner, _ = _guest("Orga")
    other, _ = _guest("Visiteur")
    slug = _structure(owner, "Comité Droits", "rights-structure")["slug"]
    event_id = _event(owner, slug, polymarket=True)
    assert _market(other, event_id).status_code == 403


def test_public_hub_hides_private_events_and_disabled_modules():
    token, _ = _guest("Orga")
    slug = _structure(token, "Comité Hub", "hub-structure")["slug"]
    event_id = _event(token, slug, polymarket=True, name="Bal public")
    assert _market(token, event_id).status_code == 200

    assert client.get("/forum/polymarket").json()["items"] == []
    _publish(token, slug, event_id)
    items = client.get("/forum/polymarket").json()["items"]
    assert [(row["eventId"], row["eventName"]) for row in items] == [(event_id, "Bal public")]
    assert client.get("/forum/polymarket?status=resolved").json()["items"] == []

    client.patch(f"/forum/structures/{slug}/event-manager/{event_id}", json={"modules_on": {"polymarket": False}}, headers=_headers(token))
    assert client.get("/forum/polymarket").json()["items"] == []


def test_event_created_in_the_app_with_markets_checked():
    token, _ = _guest("Orga app")
    start = now_utc() + timedelta(hours=1)
    created = client.post(
        "/events",
        json={
            "name": "Soirée app",
            "starts_at": start.isoformat(),
            "ends_at": (start + timedelta(hours=4)).isoformat(),
            "modulesOn": {"polymarket_event": True},
            "visibility": "PUBLIC",
        },
        headers=_headers(token, "app-event-1"),
    )
    assert created.status_code == 200, created.text
    assert _market(token, created.json()["event_id"]).status_code == 200


def test_public_hub_filters_by_type():
    token, _ = _guest("Orga")
    slug = _structure(token, "Comité Type", "type-structure")["slug"]
    event_id = _event(token, slug, polymarket=True)
    assert _market(token, event_id).status_code == 200
    _publish(token, slug, event_id)
    assert len(client.get("/forum/polymarket?type=objective").json()["items"]) == 1
    assert client.get("/forum/polymarket?type=subjective").json()["items"] == []
