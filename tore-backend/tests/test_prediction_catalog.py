"""Votes prêts à ouvrir : seuils adaptés, ouverture groupée et comptage à l'heure."""

from datetime import datetime, timedelta

import pytest

from db import get_session, now_utc
from models import Bet, Event, Order, PredictionRule
from app.services.prediction_catalog_service import CATALOG, _closings
from app.services.prediction_settlement_service import METRIC_LABELS, _best_hour, metric_value, settle_due_markets
from tests.test_event_manager_cohosting import _guest, _headers, _structure, client, setup_function  # noqa: F401


@pytest.fixture(autouse=True)
def _reset_rate_limit():
    from app.routers import polymarket as polymarket_router

    polymarket_router._EVENT_CREATE_RATE_LIMIT.clear()


def _event(token: str, slug: str, *, capacity: int | None = 200, **modules) -> int:
    start = now_utc() + timedelta(hours=1)
    created = client.post(
        f"/forum/structures/{slug}/event-manager",
        json={
            "name": "Soirée catalogue",
            "starts_at": start.isoformat(),
            "ends_at": (start + timedelta(hours=6)).isoformat(),
            "capacity": capacity,
            "modules_on": {"polymarket": True, **modules},
        },
        headers=_headers(token),
    )
    assert created.status_code == 201, created.text
    return created.json()["id"]


def _setup(slug: str, **kwargs):
    token, _ = _guest("Orga")
    structure = _structure(token, f"Comité {slug}", slug)["slug"]
    return token, _event(token, structure, **kwargs)


def _catalog(token: str, event_id: int) -> dict:
    response = client.get(f"/events/{event_id}/polymarket/suggestions", headers=_headers(token))
    assert response.status_code == 200, response.text
    return {item["key"]: item for item in response.json()["items"]}


def _order(db, event_id: int, at: datetime, status: str = "NEW") -> None:
    db.add(Order(event_id=event_id, user_id="u", status=status, created_at=at, updated_at=at))


def test_catalog_is_consistent():
    keys = [template.key for template in CATALOG]
    assert len(set(keys)) == len(keys)
    for template in CATALOG:
        assert template.metric in METRIC_LABELS
        assert template.fixed or "{n}" in template.question
        assert len(template.question) <= 160


def test_suggestions_follow_capacity_and_modules():
    token, event_id = _setup("catalog-a", entry=True, menu=True, hunt=False, battles=False, music=False)
    items = _catalog(token, event_id)
    assert items["sold_out"]["threshold"] == 200 and items["sold_out"]["editable"] is False
    assert items["entries_end"]["threshold"] == 140
    assert "entries_record" not in items
    assert "Au moins 140 entrées" in items["entries_end"]["question"]
    assert not [key for key in items if key.startswith(("hunt", "battle", "music"))]


def test_only_organizers_see_suggestions():
    _, event_id = _setup("catalog-b")
    other, _ = _guest("Visiteur")
    assert client.get(f"/events/{event_id}/polymarket/suggestions", headers=_headers(other)).status_code == 403


def test_open_several_votes_once():
    token, event_id = _setup("catalog-c")
    path = f"/events/{event_id}/polymarket/suggestions"
    body = {"items": [{"key": "entries_end", "threshold": 90}, {"key": "orders_end"}, {"key": "gifts_end"}]}
    first = client.post(path, json=body, headers=_headers(token, "batch-1"))
    assert first.status_code == 200, first.text
    again = client.post(path, json=body, headers=_headers(token, "batch-1"))
    assert again.json() == first.json()
    with get_session() as db:
        bets = db.query(Bet).filter(Bet.event_id == event_id).all()
        assert len(bets) == 3
        assert "Au moins 90 entrées sur toute la soirée ?" in {bet.question for bet in bets}
        assert db.query(PredictionRule).filter(PredictionRule.metric == "entries").one().threshold == 90
    assert _catalog(token, event_id)["orders_end"]["alreadyOpen"] is True


def test_known_answers_and_bad_items_are_refused():
    token, event_id = _setup("catalog-d")
    with get_session() as db:
        for _ in range(4):
            _order(db, event_id, now_utc())
        db.commit()
    path = f"/events/{event_id}/polymarket/suggestions"
    reached = client.post(path, json={"items": [{"key": "orders_end", "threshold": 4}]}, headers=_headers(token, "bad-1"))
    assert reached.status_code == 422 and reached.json()["detail"]["reason"] == "threshold_reached"
    assert client.post(path, json={"items": [{"key": "inconnu"}]}, headers=_headers(token, "bad-2")).status_code == 409
    assert client.post(path, json={"items": []}, headers=_headers(token, "bad-3")).status_code == 422
    # Un refus ne bloque pas l'essai suivant.
    assert client.post(path, json={"items": [{"key": "orders_end"}]}, headers=_headers(token, "good-1")).status_code == 200


def test_midnight_is_local_and_inside_the_event():
    event = Event(starts_at=datetime(2099, 7, 10, 19), ends_at=datetime(2099, 7, 11, 1))
    assert _closings(event)["midnight"] == datetime(2099, 7, 10, 22)
    event.ends_at = datetime(2099, 7, 10, 21)
    assert "midnight" not in _closings(event)


def test_result_ignores_what_happens_after_closing():
    token, event_id = _setup("catalog-e")
    response = client.post(
        f"/events/{event_id}/polymarket/suggestions",
        json={"items": [{"key": "orders_end", "threshold": 2}]},
        headers=_headers(token, "late-1"),
    )
    bet_id = response.json()["items"][0]["id"]
    closing = now_utc() - timedelta(hours=1)
    with get_session() as db:
        db.get(Bet, bet_id).deadline_at = closing
        _order(db, event_id, closing - timedelta(minutes=5))
        _order(db, event_id, closing + timedelta(minutes=5))
        db.commit()
        assert metric_value(db, event_id, "orders") == 2
        settle_due_markets(db, bet_id=bet_id)
        assert db.get(PredictionRule, bet_id).observed_value == 1
        assert db.get(Bet, bet_id).resolved_outcome == "NO"


def test_every_metric_can_be_counted_and_rush_takes_the_best_hour():
    token, event_id = _setup("catalog-f")
    with get_session() as db:
        for metric in METRIC_LABELS:
            assert metric_value(db, event_id, metric, until=now_utc()) == 0
    base = datetime(2030, 1, 1, 20)
    assert _best_hour([base + timedelta(minutes=m) for m in (0, 10, 50, 60, 65, 200)]) == 4
    assert _best_hour([]) == 0
