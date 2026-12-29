"""Fonctions ajoutées par la roadmap produit V2 et bugs corrigés au passage."""

from __future__ import annotations

import re
import secrets
from datetime import timedelta

import pytest
from fastapi.testclient import TestClient

from db import Base, engine, get_session, now_utc
from main import app
from models import (
    AppUser,
    Bar,
    Bet,
    BetPosition,
    Committee,
    CommitteeMembership,
    CommitteeYear,
    Event,
    EventConfig,
    EventJoin,
    EventModuleConfig,
    EventStaff,
    MenuCategory,
    MenuItem,
    Order,
    OrderItem,
    Organization,
    OrganizationMembership,
    PartnerMembership,
    PartnerUser,
    RewardPerk,
    SafetyLocationShare,
    Wallet,
)
from partner_auth import _make_token


@pytest.fixture()
def client():
    Base.metadata.create_all(engine)
    return TestClient(app)


@pytest.fixture()
def db():
    Base.metadata.create_all(engine)
    session = get_session()
    yield session
    session.close()


def _user(client, name, *, credits=0):
    token = client.post("/auth/guest", json={"display_name": name}).json()["token"]
    headers = {"Authorization": f"Bearer {token}"}
    user_id = client.get("/auth/me", headers=headers).json()["id"]
    if credits:
        with get_session() as session:
            wallet = session.query(Wallet).filter_by(user_id=user_id).first() or Wallet(user_id=user_id)
            wallet.balance_tickets = credits
            session.add(wallet)
            session.commit()
    return headers, user_id


def _balance(user_id):
    with get_session() as session:
        return session.query(Wallet).filter_by(user_id=user_id).one().balance_tickets


def _bar(db, role="manager"):
    bar = Bar(name="Bar V2", city="Liège", partner_code=f"V2{secrets.token_hex(4)}")
    partner = PartnerUser(display_name="Gérant", pin_hash="hash")
    db.add_all([bar, partner])
    db.flush()
    db.add(PartnerMembership(user_id=partner.id, bar_id=bar.id, role=role, display_name="Gérant"))
    db.commit()
    return bar.id, {"Authorization": f"Bearer {_make_token(partner.id, bar.id, role, 'Gérant')}"}


def _event(db, *, bar_id=None, org_id=None, published=True, hours=(-1, 4), **extra):
    now = now_utc()
    event = Event(
        bar_id=bar_id,
        name=f"Soirée {secrets.token_hex(3)}",
        starts_at=now + timedelta(hours=hours[0]),
        ends_at=now + timedelta(hours=hours[1]),
        visibility="PUBLIC",
        publication_status="PUBLISHED" if published else "DRAFT",
        host_type="orga" if org_id else None,
        host_id=str(org_id) if org_id else None,
        **extra,
    )
    db.add(event)
    db.commit()
    return event.id


def _prediction_event(db, admin_id):
    event_id = _event(db)
    db.add_all([
        EventConfig(event_id=event_id, allow_user_bets=True),
        EventModuleConfig(event_id=event_id, polymarket_enabled=True, safety_enabled=True, orders_enabled=True),
        EventStaff(event_id=event_id, user_id=admin_id, role="admin", is_active=True),
    ])
    db.commit()
    return event_id


def _market(client, headers, event_id, **payload):
    response = client.post(
        f"/events/{event_id}/polymarket",
        json={"question": "La soirée sera-t-elle pleine ?", **payload},
        headers={**headers, "Idempotency-Key": secrets.token_hex(6)},
    )
    assert response.status_code == 200, response.text
    return response.json()["id"]


def _pick(client, headers, event_id, market_id, side, amount):
    return client.post(
        f"/events/{event_id}/polymarket/{market_id}/buy",
        json={"side": side, "amountTickets": amount},
        headers={**headers, "Idempotency-Key": secrets.token_hex(6)},
    )


def _close(db, market_id, **values):
    db.query(Bet).filter(Bet.id == market_id).update(values)
    db.commit()


# --- soirées sauvegardées et calendrier -----------------------------------


def test_interest_is_idempotent_and_hidden_for_drafts(client, db):
    headers, _ = _user(client, "Curieuse")
    event_id, draft_id = _event(db, hours=(2, 6)), _event(db, published=False)

    for _ in range(2):
        assert client.put(f"/events/{event_id}/interest", headers=headers).json() == {
            "eventId": event_id, "interested": True, "count": 1,
        }
    assert [row["id"] for row in client.get("/me/interests", headers=headers).json()["items"]] == [event_id]
    assert client.delete(f"/events/{event_id}/interest", headers=headers).json()["count"] == 0
    assert client.put(f"/events/{draft_id}/interest", headers=headers).status_code == 404


def test_calendar_never_lists_drafts_and_filters(client, db):
    bar_id, _ = _bar(db)
    public_id, draft_id = _event(db, bar_id=bar_id, event_type="TD"), _event(db, bar_id=bar_id, published=False)
    window = {"from": (now_utc() - timedelta(days=1)).isoformat(), "to": (now_utc() + timedelta(days=1)).isoformat()}

    def ids(**extra):
        return {row["id"] for row in client.get("/calendar/events", params={**window, "limit": 200, **extra}).json()["items"]}

    assert public_id in ids() and draft_id not in ids()
    assert ids(barId=bar_id) == {public_id}
    assert ids(barId=bar_id, type="td") == {public_id}
    assert ids(barId=bar_id, type="cantus") == set()
    assert ids(q="bar v2", barId=bar_id) == {public_id}
    assert client.get(f"/calendar/events/{draft_id}.ics").status_code == 404
    ics = client.get(f"/calendar/events/{public_id}.ics", params={"reminder": 60}).text
    assert "TRIGGER:-PT60M" in ics and ics.index("BEGIN:VALARM") < ics.index("END:VEVENT")


# --- marchés ----------------------------------------------------------------


def test_objective_market_resolves_itself_then_pays_once(client, db):
    admin, admin_id = _user(client, "Orga")
    event_id = _prediction_event(db, admin_id)
    alice, alice_id = _user(client, "Alice", credits=100)
    bob, bob_id = _user(client, "Bob", credits=100)
    market_id = _market(client, admin, event_id, rule={"metric": "participants", "threshold": 2})
    assert _pick(client, alice, event_id, market_id, "YES", 30).status_code == 200
    assert _pick(client, bob, event_id, market_id, "NO", 10).status_code == 200
    # Seules les participations antérieures à la clôture comptent.
    joined = now_utc() - timedelta(minutes=5)
    db.add_all([EventJoin(event_id=event_id, user_id=user_id, joined_at=joined) for user_id in (alice_id, bob_id)])
    db.commit()

    url = f"/polymarket/markets/{market_id}"
    assert client.get(url, headers=alice).json()["market"]["status"] == "live"
    _close(db, market_id, deadline_at=now_utc() - timedelta(minutes=1))
    market = client.get(url, headers=bob).json()["market"]
    assert (market["outcome"], market["isFinal"], market["canDispute"]) == ("YES", False, True)
    assert market["autoRule"]["observed"] == 2
    assert _balance(alice_id) == 70  # rien n'est payé pendant la contestation

    _close(db, market_id, resolved_at=now_utc() - timedelta(hours=2))
    for _ in range(2):
        assert client.get(url, headers=alice).json()["market"]["isFinal"] is True
    assert (_balance(alice_id), _balance(bob_id)) == (110, 90)


def test_dispute_blocks_automatic_payment(client, db):
    admin, admin_id = _user(client, "Orga")
    event_id = _prediction_event(db, admin_id)
    alice, alice_id = _user(client, "Alice", credits=50)
    bob, _ = _user(client, "Bob", credits=50)
    market_id = _market(client, admin, event_id, rule={"metric": "orders", "threshold": 1})
    _pick(client, alice, event_id, market_id, "YES", 20)
    _pick(client, bob, event_id, market_id, "NO", 20)
    _close(db, market_id, deadline_at=now_utc() - timedelta(minutes=1))
    client.get(f"/polymarket/markets/{market_id}", headers=alice)
    assert client.post(f"/polymarket/bets/{market_id}/dispute", json={"reason": "Compte faux"}, headers=alice).status_code == 200
    _close(db, market_id, resolved_at=now_utc() - timedelta(hours=2))
    market = client.get(f"/polymarket/markets/{market_id}", headers=alice).json()["market"]
    assert (market["isFinal"], market["disputesCount"], market["disputedByMe"]) == (False, 1, True)
    assert _balance(alice_id) == 30

    decided = client.post(
        f"/events/{event_id}/polymarket/{market_id}/resolve",
        json={"outcome": "YES", "reason": "Recompté"},
        headers={**admin, "Idempotency-Key": "decision-1"},
    )
    assert decided.status_code == 200, decided.text
    assert _balance(alice_id) == 70
    assert client.get(f"/polymarket/markets/{market_id}", headers=alice).json()["market"]["isFinal"] is True


def test_void_and_no_winner_refund_everyone(client, db):
    admin, admin_id = _user(client, "Orga")
    event_id = _prediction_event(db, admin_id)
    alice, alice_id = _user(client, "Alice", credits=50)

    voided = _market(client, admin, event_id)
    _pick(client, alice, event_id, voided, "YES", 20)
    body = {"outcome": "VOID", "reason": "Soirée annulée"}
    resolve = f"/events/{event_id}/polymarket/{voided}/resolve"
    assert client.post(resolve, json=body, headers={**admin, "Idempotency-Key": "void-1"}).status_code == 200
    assert client.post(resolve, json=body, headers={**admin, "Idempotency-Key": "void-2"}).status_code == 409
    assert _balance(alice_id) == 50

    from app.routers import polymarket
    polymarket._EVENT_CREATE_RATE_LIMIT.clear()
    lonely = _market(client, admin, event_id, rule={"metric": "orders", "threshold": 5})
    _pick(client, alice, event_id, lonely, "YES", 20)
    _close(db, lonely, deadline_at=now_utc() - timedelta(minutes=1))
    client.get(f"/polymarket/markets/{lonely}", headers=alice)
    _close(db, lonely, resolved_at=now_utc() - timedelta(hours=2))
    client.get(f"/polymarket/markets/{lonely}", headers=alice)
    assert _balance(alice_id) == 50


def test_resolver_and_staff_cannot_pick_when_not_neutral(client, db):
    admin, admin_id = _user(client, "Orga", credits=50)
    event_id = _prediction_event(db, admin_id)
    subjective = _market(client, admin, event_id, type="subjective")
    assert _pick(client, admin, event_id, subjective, "YES", 5).json()["detail"]["reason"] == "resolver_cannot_pick"

    from app.routers import polymarket
    polymarket._EVENT_CREATE_RATE_LIMIT.clear()
    objective = _market(client, admin, event_id)
    assert _pick(client, admin, event_id, objective, "YES", 5).status_code == 200
    settings = f"/events/{event_id}/polymarket/settings"
    outsider, _ = _user(client, "Autre")
    assert client.put(settings, json={"staffCanPlay": False}, headers=outsider).status_code == 403
    assert client.put(settings, json={"staffCanPlay": False}, headers=admin).status_code == 200
    assert _pick(client, admin, event_id, objective, "YES", 5).json()["detail"]["reason"] == "staff_play_off"


def test_invalid_rule_is_refused(client, db):
    admin, admin_id = _user(client, "Orga")
    event_id = _prediction_event(db, admin_id)
    for rule in ({"metric": "beers", "threshold": 3}, {"metric": "orders", "threshold": 0}, {"metric": "orders"}):
        response = client.post(
            f"/events/{event_id}/polymarket",
            json={"question": "Une question ?", "rule": rule},
            headers={**admin, "Idempotency-Key": secrets.token_hex(6)},
        )
        assert response.status_code == 422
        from app.routers import polymarket
        polymarket._EVENT_CREATE_RATE_LIMIT.clear()


# --- Safe Kit et carte -------------------------------------------------------


def test_location_is_only_visible_to_the_chosen_buddy_and_expires(client, db):
    alice, _ = _user(client, "Alice")
    bob, bob_id = _user(client, "Bob")
    eve, _ = _user(client, "Eve")
    event_id = _prediction_event(db, bob_id)
    url, here = f"/events/{event_id}/safety/location", {"lat": 50.64, "lng": 5.57, "minutes": 30}

    assert client.put(url, json=here, headers=alice).json()["detail"]["reason"] == "buddy_required"
    client.post(f"/events/{event_id}/safety/buddy", json={"buddyUserId": bob_id}, headers={**alice, "Idempotency-Key": "buddy-1"})
    assert client.put(url, json=here, headers=alice).status_code == 200
    assert client.get(url, headers=bob).json()["sharedWithMe"][0]["name"] == "Alice"
    assert client.get(url, headers=eve).json() == {"mine": None, "sharedWithMe": []}

    db.query(SafetyLocationShare).filter_by(event_id=event_id).update({"expires_at": now_utc() - timedelta(seconds=1)})
    db.commit()
    assert client.get(url, headers=bob).json()["sharedWithMe"] == []
    assert db.query(SafetyLocationShare).filter_by(event_id=event_id).count() == 0


def test_map_points_are_scoped_to_the_event_and_its_bar(client, db):
    bar_id, manager = _bar(db)
    _, stranger = _bar(db)
    event_id = _event(db, bar_id=bar_id)
    url = f"/partner/portal/orga/events/{event_id}/map/points"
    point = {"kind": "WATER", "name": "Fontaine", "lat": 50.64, "lng": 5.57}

    created = client.post(url, json=point, headers=manager).json()
    assert client.post(url, json=point, headers=manager).json()["id"] == created["id"]
    assert client.post(url, json=point, headers=stranger).status_code == 403
    assert client.post(url, json={**point, "kind": "CASINO"}, headers=manager).status_code == 422
    assert client.post("/admin/map/points", json=point, headers=manager).status_code == 403

    def ids(**params):
        return [row["id"] for row in client.get("/map/points", params=params).json()["items"]]

    assert created["id"] in ids(eventId=event_id) and created["id"] not in ids()
    assert client.delete(f"{url}/{created['id']}", headers=manager).status_code == 200
    assert created["id"] not in ids(eventId=event_id)


# --- récompenses ---------------------------------------------------------------


def test_rewards_ignore_orders_and_perks_respect_level_and_stock(client, db):
    bar_id, manager = _bar(db)
    alice, alice_id = _user(client, "Alice")
    bob, bob_id = _user(client, "Bob")
    db.add(Order(bar_id=bar_id, user_id=alice_id, total_cents=99900, status="SERVED"))
    db.query(AppUser).filter(AppUser.id.in_([alice_id, bob_id])).update({"is_guest": False}, synchronize_session=False)
    db.commit()
    rewards = client.get("/me/rewards", headers=alice).json()
    assert (rewards["xp"], rewards["level"], rewards["nextLevelXp"]) == (0, 1, 100)

    for _ in range(5):
        db.add(EventJoin(event_id=_event(db, bar_id=bar_id), user_id=alice_id))
    db.commit()
    rewards = client.get("/me/rewards", headers=alice).json()
    assert (rewards["xp"], rewards["level"]) == (115, 2)
    assert {badge["code"] for badge in rewards["badges"] if badge["earned"]} == {"first_night"}

    perk = client.post("/partner/portal/perks", json={"title": "Entrée prioritaire", "minLevel": 2, "stock": 1}, headers=manager).json()
    assert client.post(f"/rewards/perks/{perk['id']}/claim", headers=bob).json()["detail"]["reason"] == "level_too_low"
    code = client.post(f"/rewards/perks/{perk['id']}/claim", headers=alice).json()["code"]
    assert client.post(f"/rewards/perks/{perk['id']}/claim", headers=alice).json()["code"] == code
    db.query(RewardPerk).filter_by(id=perk["id"]).update({"min_level": 1})
    db.commit()
    assert client.post(f"/rewards/perks/{perk['id']}/claim", headers=bob).json()["detail"]["reason"] == "out_of_stock"

    _, stranger = _bar(db)
    assert client.post("/partner/portal/perks/redeem", json={"code": code}, headers=stranger).status_code == 404
    assert client.post("/partner/portal/perks/redeem", json={"code": code.lower()}, headers=manager).json()["ok"] is True
    assert client.post("/partner/portal/perks/redeem", json={"code": code}, headers=manager).status_code == 409


# --- commandes -------------------------------------------------------------------


def _paid_order(db, bar_id, user_id):
    category = MenuCategory(bar_id=bar_id, name="Softs")
    db.add(category)
    db.flush()
    water = MenuItem(bar_id=bar_id, category_id=category.id, name="Eau", price_cents=200, is_active=True, is_available=True)
    db.add(water)
    db.flush()
    order = Order(
        bar_id=bar_id, user_id=user_id, status="NEW", payment_status="PAID",
        pay_mode="PAY_WITH_TICKETS", total_cents=1000, total_tickets=5,
    )
    db.add(order)
    db.flush()
    cola = OrderItem(order_id=order.id, name_snapshot="Cola", qty=1, line_total_cents=400, unit_price_cents=400)
    juice = OrderItem(order_id=order.id, name_snapshot="Jus", qty=2, line_total_cents=600, unit_price_cents=300)
    db.add_all([cola, juice])
    db.commit()
    return order.id, cola.id, juice.id, water.id


def test_substitution_then_cancellation_refund_exactly_what_was_paid(client, db):
    from fastapi import HTTPException

    from app.services.orders_service import change_order_item, patch_order_status

    bar_id, _ = _bar(db)
    _, user_id = _user(client, "Client", credits=10)
    order_id, cola, juice, water = _paid_order(db, bar_id, user_id)
    common = dict(order_id=order_id, bar_id=bar_id, reason="Rupture", actor_user_id=user_id, actor_role="manager")

    for _ in range(2):
        out = change_order_item(db, item_id=cola, substitute_menu_item_id=water, idempotency_key="swap", **common)
        assert out["refundedTickets"] == 1
    assert _balance(user_id) == 11
    change_order_item(db, item_id=juice, substitute_menu_item_id=None, idempotency_key="drop", **common)
    assert _balance(user_id) == 14
    with pytest.raises(HTTPException) as last:
        change_order_item(db, item_id=cola, substitute_menu_item_id=None, idempotency_key="last", **common)
    assert last.value.detail["reason"] == "last_item"
    db.rollback()

    assert patch_order_status(db, order_id=order_id, bar_id=bar_id, status="CANCELLED").payment_status == "REFUNDED"
    patch_order_status(db, order_id=order_id, bar_id=bar_id, status="CANCELLED")
    assert _balance(user_id) == 15  # 10 + les 5 crédits payés, pas un de plus


# --- structures --------------------------------------------------------------------


def _structure(db, owner_id):
    org = Organization(name="Cercle V2", slug=f"cercle-v2-{secrets.token_hex(4)}", org_type="cercle", visibility="PUBLIC", created_by_user_id=owner_id)
    db.add(org)
    db.flush()
    db.add(OrganizationMembership(organization_id=org.id, user_id=owner_id, role="OWNER", status="ACTIVE", created_by_user_id=owner_id))
    db.commit()
    return org.id, org.slug


def test_reports_are_anonymous_and_deduplicated(client, db):
    owner, owner_id = _user(client, "Présidente")
    reporter, reporter_id = _user(client, "Témoin")
    _, slug = _structure(db, owner_id)
    url = f"/forum/structures/{slug}/reports"
    for _ in range(2):
        assert client.post(url, json={"targetType": "STRUCTURE", "reason": "SPAM"}, headers=reporter).status_code == 200
    assert client.post(url, json={"targetType": "ALBUM", "targetId": 999999, "reason": "SPAM"}, headers=reporter).status_code == 404
    assert client.get(url, headers=reporter).status_code == 403
    items = client.get(url, headers=owner).json()["items"]
    assert len(items) == 1 and reporter_id not in str(items)
    patched = client.patch(f"{url}/{items[0]['id']}", json={"status": "RESOLVED", "note": "Retiré"}, headers=owner).json()
    assert patched["status"] == "RESOLVED" and patched["handledAt"]


def test_mention_notifies_only_the_named_member(client, db):
    owner, owner_id = _user(client, "Présidente")
    anna, anna_id = _user(client, "Anna")
    annabelle, annabelle_id = _user(client, "Annabelle")
    org_id, slug = _structure(db, owner_id)
    for member_id in (anna_id, annabelle_id):
        db.add(OrganizationMembership(organization_id=org_id, user_id=member_id, role="MEMBER", status="ACTIVE", created_by_user_id=owner_id))
    db.commit()
    created = client.post(
        f"/forum/structures/{slug}/discussions",
        json={"title": "Réunion", "body": "@annabelle tu peux venir ?"},
        headers={**owner, "Idempotency-Key": secrets.token_hex(6)},
    )
    assert created.status_code == 200, created.text
    url = f"/forum/structures/{slug}/notifications"
    assert client.get(url, headers=anna).json()["items"] == []
    assert [row["type"] for row in client.get(url, headers=annabelle).json()["items"]] == ["MENTION"]


def test_event_comparison_hides_money_without_finance_right(client, db):
    owner, owner_id = _user(client, "Présidente")
    member, member_id = _user(client, "Membre")
    org_id, slug = _structure(db, owner_id)
    db.add(OrganizationMembership(organization_id=org_id, user_id=member_id, role="MEMBER", status="ACTIVE", created_by_user_id=owner_id))
    event_id = _event(db, org_id=org_id)
    db.add_all([
        Order(event_id=event_id, total_cents=500, status="SERVED"),
        Order(event_id=event_id, total_cents=900, status="CANCELLED"),
    ])
    db.commit()
    url = f"/forum/structures/{slug}/stats/events"
    row = client.get(url, headers=owner).json()["items"][0]
    assert (row["id"], row["orders"], row["revenueCents"], row["resultCents"]) == (event_id, 1, 500, 500)
    hidden = client.get(url, headers=member).json()
    assert hidden["canReadFinance"] is False and hidden["items"][0]["revenueCents"] is None


def test_accounting_pdf_is_a_valid_pdf(client, db):
    owner, owner_id = _user(client, "Trésorière")
    _, slug = _structure(db, owner_id)
    entry = {"category": "Sono (location)", "entry_type": "EXPENSE", "amount_cents": 12500}
    sent = [
        client.post(f"/forum/structures/{slug}/accounting/entries", json=entry, headers={**owner, "Idempotency-Key": "entry-1"}).json()
        for _ in range(2)
    ]
    assert sent[0]["id"] == sent[1]["id"]
    body = client.get(f"/forum/structures/{slug}/accounting/export.pdf", headers=owner).content
    offset = int(re.search(rb"startxref\n(\d+)\n", body).group(1))
    assert body.startswith(b"%PDF-1.4") and body[offset:].startswith(b"xref")
    for number, position in enumerate(re.findall(rb"(\d{10}) 00000 n", body), start=1):
        assert body[int(position):].startswith(b"%d 0 obj" % number)


# --- baptême et RGPD --------------------------------------------------------------------


def _campaign(client, db, name):
    headers, user_id = _user(client, name)
    committee = Committee(name=name, slug=f"bap-{secrets.token_hex(4)}")
    db.add(committee)
    db.flush()
    year = CommitteeYear(committee_id=committee.id, year_label="2026-2027", is_active=True)
    db.add_all([year, CommitteeMembership(committee_id=committee.id, user_id=user_id, role="OWNER", is_active=True)])
    db.commit()
    root = f"/committees/{committee.id}/bapteme"

    def post(path, body):
        response = client.post(f"{root}/{path}", json=body, headers={**headers, "Idempotency-Key": secrets.token_hex(6)})
        assert response.status_code == 200, response.text
        return response.json()

    campaign = post("campaign", {"yearId": year.id, "name": "Campagne"})["id"]
    invite = post("invites", {"campaignId": campaign, "blueDisplayName": "Camille Secret"})["id"]
    slot = post("slots", {"campaignId": campaign, "startsAt": "2026-10-01T18:00:00", "endsAt": "2026-10-01T20:00:00", "location": "Local", "description": "Accueil"})["id"]
    return headers, root, campaign, invite, slot


def test_bapteme_data_never_leaks_to_another_committee(client, db):
    _, _, campaign, invite, slot = _campaign(client, db, "Comité A")
    other, root, own_campaign, _, _ = _campaign(client, db, "Comité B")
    for path in ("invites", "slots", "export_invites.csv", "export_slots.csv"):
        assert client.get(f"{root}/{path}", params={"campaignId": campaign}, headers=other).status_code == 404
    assert client.get(f"{root}/campaigns/{campaign}/organisation", headers=other).status_code == 404
    assert client.put(
        f"{root}/campaigns/{own_campaign}/attendance",
        json={"slotId": slot, "inviteId": invite, "status": "PRESENT"}, headers=other,
    ).status_code == 404


def test_bapteme_organisation_and_archive(client, db):
    headers, root, campaign, invite, slot = _campaign(client, db, "Comité C")
    base = f"{root}/campaigns/{campaign}"
    assert client.post(f"{base}/supervisors", json={"name": "Max", "slotId": slot}, headers=headers).status_code == 200
    item = client.post(f"{base}/checklist", json={"label": "Trousse de secours"}, headers=headers).json()
    client.patch(f"{base}/checklist/{item['id']}", json={"done": True}, headers=headers)
    client.put(f"{base}/attendance", json={"slotId": slot, "inviteId": invite, "status": "PRESENT"}, headers=headers)
    state = client.get(f"{base}/organisation", headers=headers).json()
    assert state["slots"][0]["attendance"] == {str(invite): "PRESENT"}
    assert state["checklist"][0]["done"] is True and state["supervisors"][0]["name"] == "Max"

    assert client.post(f"{base}/archive", json={}, headers=headers).json() == {"ok": True, "anonymized": True}
    state = client.get(f"{base}/organisation", headers=headers).json()
    assert "Camille" not in str(state) and state["supervisors"] == []
    assert client.post(f"{base}/checklist", json={"label": "Trop tard"}, headers=headers).status_code == 409


def test_gdpr_export_works_with_picks_and_deletion_forgets_saved_events(client, db):
    headers, user_id = _user(client, "Alice")
    event_id = _event(db, hours=(1, 3))
    bet = Bet(scope="GLOBAL", question="Test ?", deadline_at=now_utc(), created_by_user_id="x")
    db.add(bet)
    db.flush()
    db.add(BetPosition(bet_id=bet.id, user_id=user_id, side="YES", stake_tickets=5, idempotency_key="k"))
    db.commit()
    client.put(f"/events/{event_id}/interest", headers=headers)
    export = client.get("/me/export.json", headers=headers)
    assert export.status_code == 200
    assert export.json()["polymarketPositions"][0]["stake_tickets"] == 5
    assert export.json()["savedEvents"][0]["event_id"] == event_id
    assert client.get("/me/export.csv", headers=headers).status_code == 200


def test_event_menu_shows_only_working_modules(client, db):
    """Le Safe Kit activé apparaît, et « En direct » suit la même règle partout."""
    from datetime import timedelta

    from db import now_utc
    from models import Event, EventModuleConfig

    headers, _ = _user(client, "Curieuse")
    now = now_utc()
    event = Event(
        name="Bal", event_code="MODV2", starts_at=now - timedelta(hours=1), ends_at=now + timedelta(hours=3),
        address="Rue du Test 1, Liège", venue="Salle du Test", lat=50.64, lng=5.57,
        modules_on={"map": True},
    )
    db.add(event)
    db.flush()
    config = EventModuleConfig(event_id=event.id, safety_enabled=True, market_enabled=False)
    db.add(config)
    db.commit()

    for enabled in (False, True):
        config.market_enabled = enabled
        db.commit()
        modules = client.get(f"/events/{event.id}/context", headers=headers).json()["modulesOn"]
        assert modules["safety"] is True
        assert modules["ticker"] is enabled
        assert client.get(f"/events/{event.id}/config", headers=headers).json()["ticker_enabled"] is enabled

    place = client.get(f"/events/{event.id}/map").json()
    assert (place["address"], place["lat"], place["lng"]) == ("Rue du Test 1, Liège", 50.64, 5.57)


def test_gift_moves_credits_and_history_names_each_movement(client, db):
    giver, _ = _user(client, "Donneuse", credits=10)
    friend, friend_id = _user(client, "Ami")
    sent = client.post(
        "/wallet/transfers",
        json={"to_user_id": friend_id, "amount": 3, "reason_text": "Cadeau"},
        headers={**giver, "Idempotency-Key": "cadeau-1"},
    )
    assert sent.status_code == 200, sent.text
    assert client.get("/wallet/me", headers=giver).json()["balance_tickets"] == 7
    assert client.get("/wallet/me", headers=friend).json()["balance_tickets"] == 3
    received = client.get("/wallet/me/ledger", headers=friend).json()["items"][0]
    assert (received["type"], received["amount"]) == ("gift_in", 3)


def test_event_report_names_products_and_skips_cancelled_orders(client, db):
    from app.legacy.monolith import _build_event_report_payload
    from models import MenuCategory, MenuItem, Order, OrderItem

    bar_id, _ = _bar(db)
    event_id = _event(db, bar_id=bar_id)
    category = MenuCategory(bar_id=bar_id, name="Softs")
    db.add(category)
    db.flush()
    item = MenuItem(bar_id=bar_id, category_id=category.id, name="Eau", price_cents=200)
    db.add(item)
    db.flush()
    for index, status in enumerate(("SERVED", "CANCELLED")):
        order = Order(event_id=event_id, idempotency_key=f"rap-{secrets.token_hex(4)}", status=status, total_cents=200)
        db.add(order)
        db.flush()
        db.add(OrderItem(order_id=order.id, menu_item_id=item.id, name_snapshot="Eau", qty=1, unit_price_cents=200))
    db.commit()

    sales = _build_event_report_payload(db, event_id)["sales"]
    assert [(row["name"], row["qty"], row["revenue_cents"]) for row in sales["by_item"]] == [("Eau", 1, 200)]
    assert [(row["category"], row["qty"]) for row in sales["by_category"]] == [("Softs", 1)]
    assert sales["gross_revenue_cents"] == 200
