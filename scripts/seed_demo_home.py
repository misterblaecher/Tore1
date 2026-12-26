#!/usr/bin/env python3
"""Remplit une base SQLite de DÉMO pour voir l'accueil de l'app garni.

Relançable : les fiches sont mises à jour et les horaires recalés sur l'heure
actuelle. Refuse toute base qui n'est pas un fichier SQLite nommé « demo ».
"""

from __future__ import annotations

import os
import sys
from datetime import timedelta
from pathlib import Path

BACKEND_DIR = Path(__file__).resolve().parents[1] / "tore-backend"
sys.path.insert(0, str(BACKEND_DIR))

DEMO_EMAIL = "demo@example.com"
DEMO_USER_ID = "demo-home-user"
ORGA_EMAIL = "orga@example.com"
ORGA_USER_ID = "demo-orga-user"
CREATED_BY = "seed_demo_home.py"


def assert_demo_database() -> None:
    url = (os.getenv("DATABASE_URL") or "").strip()
    if not url.startswith("sqlite:///") or "demo" not in Path(url[len("sqlite:///") :]).name.lower():
        raise SystemExit("Refus : DATABASE_URL doit viser un fichier SQLite de démo (ex. demo.db).")


# (slug, nom, type, suivie par le compte démo)
STRUCTURES = [
    ("demo-cercle-sciences", "Cercle des Sciences (démo)", "cercle", True),
    ("demo-ordre-perron", "Ordre du Perron (démo)", "ordre", True),
    ("demo-comite-carre", "Comité du Carré (démo)", "comite", True),
    ("demo-cercle-agro", "Cercle Agro (démo)", "cercle", False),
]

# (code, nom, structure, début en h, durée en h, lieu, lat, lng, prix en cents)
EVENTS = [
    ("DEMO-HOME-01", "Bal des Sciences", "demo-cercle-sciences", -1, 6, "Salle du Trink (démo)", 50.6433, 5.5746, 500),
    ("DEMO-HOME-02", "Drink d'accueil", "demo-cercle-agro", -0.5, 5, "Foyer Outremeuse (démo)", 50.6405, 5.5843, 0),
    ("DEMO-HOME-03", "Banquet du Perron", "demo-ordre-perron", 20, 6, "Cave Saint-Paul (démo)", 50.6398, 5.5709, 1500),
    ("DEMO-HOME-04", "Apéro du Comité", "demo-comite-carre", 45, 4, "Place du Marché (démo)", 50.6457, 5.5757, 0),
]

# (question, type, règles, oui, non, issue)
MARKETS = [
    ("Le Bal des Sciences dépasse 300 entrées ?", "OBJECTIVE", "Compteur d'entrées à la fermeture.", 340, 160, None),
    ("Il pleut sur Liège samedi soir ?", "OBJECTIVE", "Relevé météo de 20 h à minuit.", 90, 110, None),
    ("Le Banquet du Perron sera la soirée du mois ?", "SUBJECTIVE", "Vote des participants.", 60, 45, None),
    ("L'Apéro du Comité affiche complet ?", "OBJECTIVE", "Jauge atteinte avant 22 h.", 120, 80, "YES"),
]

# Marché rattaché à la soirée en cours (hub de soirée > Polymarket).
EVENT_MARKET = ("Le DJ passe trois rappels avant minuit ?", "OBJECTIVE", "Compté par l'organisateur à minuit.", 75, 50)

# Marché que l'app tranche seule à la fin de la soirée : (question, règles, compteur, seuil, oui, non)
AUTO_MARKET = ("Plus de 3 commandes au bar ce soir ?", "Compteur de commandes de l'app.", "orders", 3, 40, 30)

# (type, nom, précision, lat, lng)
POINTS = [
    ("WATER", "Fontaine (démo)", "Eau potable", 50.6440, 5.5730),
    ("TOILET", "Toilettes (démo)", "Ouvertes jusque 3 h", 50.6426, 5.5755),
    ("SAFE", "Safe zone (démo)", "Équipe présente toute la nuit", 50.6431, 5.5733),
]

# (nom, prix en cents, alcool, stock) ; 1 crédit = 2 €
MENU = [
    ("Eau", 200, False, "IN"),
    ("Soft", 200, False, "IN"),
    ("Bière spéciale", 400, True, "IN"),
    ("Croque-monsieur", 400, False, "LOW"),
]

# (titre, détail, niveau minimum, quantité)
PERKS = [
    ("Entrée prioritaire (démo)", "Passe devant la file du prochain bal.", 1, 20),
    ("Photo avec le comité (démo)", "À demander sur place.", 3, None),
]

PLAYERS = ["Alex", "Sam", "Noa", "Charlie", "Lou"]

# (joueur, crédits, statut, il y a … minutes)
ORDERS = [(0, 12, "SERVED", 50), (1, 6, "READY", 25), (2, 9, "PREPARING", 12), (0, 4, "NEW", 4)]


def add_demo_picks(session, bet, yes: int, no: int, now) -> None:
    """Répartit les totaux de départ en Picks, pour tracer une vraie courbe."""
    from models import BetPosition

    if session.query(BetPosition).filter(BetPosition.idempotency_key.like("demo-pick-%"), BetPosition.bet_id == bet.id).count():
        return
    bet.created_at = now - timedelta(days=3)
    shares = [("NO", 0.4), ("YES", 0.2), ("YES", 0.3), ("NO", 0.25), ("YES", 0.15), ("NO", 0.35), ("YES", 0.35)]
    left = {"YES": yes, "NO": no}
    last = {side: max(i for i, item in enumerate(shares) if item[0] == side) for side in left}
    for index, (side, share) in enumerate(shares):
        total = yes if side == "YES" else no
        stake = left[side] if index == last[side] else round(total * share)
        left[side] -= stake
        session.add(
            BetPosition(
                bet_id=bet.id,
                user_id=f"demo-player-{index % len(PLAYERS)}",
                side=side,
                stake_tickets=stake,
                idempotency_key=f"demo-pick-{index}",
                created_at=now - timedelta(hours=60 - index * 8),
            )
        )


def main() -> None:
    assert_demo_database()

    import seed_local_discovery
    from app.services.wallet_service import apply_wallet_tx, get_or_create_wallet
    from db import get_session, now_utc
    from models import (
        AppUser,
        Bar,
        CommitteeBaptemeCampaign,
        Bet,
        Committee,
        CommitteeMembership,
        CommitteeYear,
        Event,
        EventConfig,
        EventModuleConfig,
        EventRuntimeState,
        MapPoint,
        MenuCategory,
        MenuItem,
        Order,
        EventStaff,
        Organization,
        OrganizationMembership,
        PartnerBarAccess,
        PartnerUser,
        PredictionRule,
        RewardPerk,
    )

    seed_local_discovery.main()

    now = now_utc()
    session = get_session()
    try:
        user = session.get(AppUser, DEMO_USER_ID)
        if user is None:
            user = AppUser(id=DEMO_USER_ID, email=DEMO_EMAIL, display_name="Compte démo", username="demo", city="Liège")
            session.add(user)
            session.flush()

        for index, player in enumerate(PLAYERS):
            if session.get(AppUser, f"demo-player-{index}") is None:
                session.add(AppUser(id=f"demo-player-{index}", display_name=f"{player} (démo)"))

        orgs: dict[str, Organization] = {}
        for index, (slug, name, org_type, followed) in enumerate(STRUCTURES):
            org = session.query(Organization).filter(Organization.slug == slug).first()
            if org is None:
                org = Organization(slug=slug, name=name, created_by_user_id=user.id)
                session.add(org)
            org.name = name
            org.org_type = org_type
            org.city = "Liège"
            org.visibility = "PUBLIC"
            org.description = "Structure fictive, données de démonstration."
            session.flush()
            orgs[slug] = org
            membership = (
                session.query(OrganizationMembership)
                .filter(OrganizationMembership.organization_id == org.id, OrganizationMembership.user_id == user.id)
                .first()
            )
            if followed and membership is None:
                since = now - timedelta(days=index + 1)
                session.add(
                    OrganizationMembership(
                        organization_id=org.id,
                        user_id=user.id,
                        role="FOLLOWER",
                        status="ACTIVE",
                        joined_at=since,
                        starts_at=since,
                        created_by_user_id=user.id,
                        validation_source="FOLLOW_POLICY",
                    )
                )

        for code, name, slug, start_h, duration_h, venue, lat, lng, price in EVENTS:
            event = session.query(Event).filter(Event.event_code == code).first()
            if event is None:
                event = Event(event_code=code)
                session.add(event)
            org = orgs[slug]
            live = start_h < 0
            event.name = name
            event.starts_at = now + timedelta(hours=start_h)
            event.ends_at = event.starts_at + timedelta(hours=duration_h)
            event.entry_price_cents = price
            event.ticket_mode = True
            event.ticket_value_cents = 200
            event.venue = venue
            event.address = f"{venue}, Liège"
            event.city = "Liège"
            event.lat, event.lng = lat, lng
            event.timezone = "Europe/Brussels"
            event.event_state = "LIVE" if live else "SCHEDULED"
            event.modules_on = {"menu": True, "entry": True, "map": True}
            event.created_by = CREATED_BY
            event.host_type = "orga"
            event.host_id = str(org.id)
            event.host_display_name = org.name
            event.visibility = "PUBLIC"
            event.publication_status = "PUBLISHED"
            event.short_description = "Soirée fictive, données de démonstration."
            event.currency = "EUR"
            session.flush()
            runtime = session.query(EventRuntimeState).filter(EventRuntimeState.event_id == event.id).first()
            if runtime is None:
                runtime = EventRuntimeState(event_id=event.id)
                session.add(runtime)
            runtime.state = event.event_state

        live = session.query(Event).filter(Event.event_code == EVENTS[0][0]).one()
        config = session.query(EventConfig).filter(EventConfig.event_id == live.id).first()
        if config is None:
            config = EventConfig(event_id=live.id)
            session.add(config)
        config.allow_user_bets = True
        modules = session.query(EventModuleConfig).filter(EventModuleConfig.event_id == live.id).first()
        if modules is None:
            modules = EventModuleConfig(event_id=live.id)
            session.add(modules)
        modules.orders_enabled = modules.polymarket_enabled = modules.safety_enabled = True
        modules.market_enabled = True  # le fil « En direct »

        # Une commande passe par un bar : la soirée utilise la carte d'un bar de démo.
        bar = session.query(Bar).order_by(Bar.id).first()
        live.bar_id = bar.id
        category = session.query(MenuCategory).filter_by(bar_id=bar.id, name="Carte de démo").first()
        if category is None:
            category = MenuCategory(bar_id=bar.id, name="Carte de démo")
            session.add(category)
            session.flush()
        for name, price, alcohol, stock in MENU:
            if session.query(MenuItem).filter_by(category_id=category.id, name=name).first() is None:
                session.add(
                    MenuItem(
                        bar_id=bar.id,
                        category_id=category.id,
                        name=name,
                        price_cents=price,
                        alcohol=alcohol,
                        stock_status=stock,
                    )
                )

        # Second compte : organisateur, gérant de bar et responsable de comité.
        orga = session.get(AppUser, ORGA_USER_ID)
        if orga is None:
            orga = AppUser(id=ORGA_USER_ID, email=ORGA_EMAIL, display_name="Orga démo", username="orga_demo", city="Liège")
            session.add(orga)
            session.flush()

        def ensure(model, defaults=None, **keys):
            row = session.query(model).filter_by(**keys).first()
            if row is None:
                row = model(**keys, **(defaults or {}))
                session.add(row)
                session.flush()
            return row

        ensure(
            OrganizationMembership,
            {"role": "OWNER", "status": "ACTIVE", "created_by_user_id": orga.id},
            organization_id=orgs["demo-cercle-sciences"].id,
            user_id=orga.id,
        )
        ensure(EventStaff, {"role": "admin", "is_active": True}, event_id=live.id, user_id=orga.id)
        # PIN volontairement inutilisable : ce compte se connecte par email.
        partner = ensure(PartnerUser, {"display_name": "Orga démo", "pin_hash": "!"}, app_user_id=orga.id)
        ensure(PartnerBarAccess, {"role": "manager"}, partner_user_id=partner.id, bar_id=bar.id)
        committee = ensure(
            Committee,
            {"name": "Comité de baptême (démo)", "description_public": "Comité fictif, données de démonstration."},
            slug="demo-comite-bapteme",
        )
        year = ensure(CommitteeYear, {"is_active": True}, committee_id=committee.id, year_label="2026-2027")
        ensure(CommitteeMembership, {"role": "OWNER", "is_active": True}, committee_id=committee.id, user_id=orga.id)
        ensure(CommitteeBaptemeCampaign, committee_id=committee.id, year_id=year.id, name="Baptême 2026 (démo)")

        for index, (player, tickets, status, minutes) in enumerate(ORDERS):
            key = f"demo-order-{index}"
            order = session.query(Order).filter(Order.idempotency_key == key).first()
            if order is None:
                order = Order(event_id=live.id, idempotency_key=key, user_id=f"demo-player-{player}")
                session.add(order)
            order.status = status
            order.total_tickets = tickets
            order.created_at = now - timedelta(minutes=minutes)
            order.updated_at = order.created_at if status == "NEW" else order.created_at + timedelta(minutes=2)

        question, kind, rules, yes, no = EVENT_MARKET
        bet = session.query(Bet).filter(Bet.question == question, Bet.created_by_user_id == CREATED_BY).first()
        if bet is None:
            bet = Bet(
                scope="EVENT",
                event_id=live.id,
                question=question,
                kind=kind,
                rules_text=rules,
                pool_yes_tickets=yes,
                pool_no_tickets=no,
                created_by_user_id=CREATED_BY,
                deadline_at=now,
            )
            session.add(bet)
            session.flush()
        bet.deadline_at = live.ends_at
        add_demo_picks(session, bet, yes, no, now)

        question, rules, metric, threshold, yes, no = AUTO_MARKET
        bet = session.query(Bet).filter(Bet.question == question, Bet.created_by_user_id == CREATED_BY).first()
        # Déjà tranché automatiquement lors d'une démo passée : on ne le rouvre pas.
        if bet is None or bet.status == "LIVE":
            if bet is None:
                bet = Bet(
                    scope="EVENT",
                    event_id=live.id,
                    question=question,
                    kind="OBJECTIVE",
                    rules_text=rules,
                    pool_yes_tickets=yes,
                    pool_no_tickets=no,
                    created_by_user_id=CREATED_BY,
                    deadline_at=now,
                )
                session.add(bet)
                session.flush()
                session.add(PredictionRule(bet_id=bet.id, metric=metric, threshold=threshold))
            bet.deadline_at = live.ends_at
            session.flush()
            add_demo_picks(session, bet, yes, no, now)

        for kind, name, note, lat, lng in POINTS:
            point = session.query(MapPoint).filter(MapPoint.name == name, MapPoint.created_by == CREATED_BY).first()
            if point is None:
                session.add(MapPoint(kind=kind, name=name, note=note, lat=lat, lng=lng, created_by=CREATED_BY))

        for title, description, level, stock in PERKS:
            perk = session.query(RewardPerk).filter(RewardPerk.title == title, RewardPerk.created_by == CREATED_BY).first()
            if perk is None:
                session.add(
                    RewardPerk(
                        organization_id=orgs["demo-cercle-sciences"].id,
                        title=title,
                        description=description,
                        min_level=level,
                        stock=stock,
                        created_by=CREATED_BY,
                    )
                )

        for question, kind, rules, yes, no, outcome in MARKETS:
            bet = session.query(Bet).filter(Bet.question == question, Bet.created_by_user_id == CREATED_BY).first()
            if bet is None:
                bet = Bet(
                    scope="GLOBAL",
                    question=question,
                    kind=kind,
                    rules_text=rules,
                    pool_yes_tickets=yes,
                    pool_no_tickets=no,
                    created_by_user_id=CREATED_BY,
                    deadline_at=now,
                )
                session.add(bet)
            if outcome is None:
                bet.deadline_at = now + timedelta(days=5)
            elif bet.resolved_outcome is None:
                bet.status = "FINALIZED"
                bet.resolved_outcome = outcome
                bet.deadline_at = now - timedelta(days=1)
                bet.resolved_at = bet.finalized_at = now
            session.flush()
            add_demo_picks(session, bet, yes, no, now)

        # Mouvements idempotents : relancer le script ne recrédite pas.
        get_or_create_wallet(session, user.id)
        get_or_create_wallet(session, orga.id)
        for owner, kind, amount, ref_type, key in (
            (user, "CREDIT", 150, "ADMIN_TOPUP", "demo-home-topup"),
            (user, "DEBIT", -25, "ORDER_DEBIT", "demo-home-order"),
            (orga, "CREDIT", 50, "ADMIN_TOPUP", "demo-orga-topup"),
        ):
            apply_wallet_tx(
                session,
                user_id=owner.id,
                kind=kind,
                amount_tickets=amount,
                ref_type=ref_type,
                ref_id="demo",
                created_by_user_id=None,
                idempotency_key=key,
            )
        session.commit()
    finally:
        session.close()
    print(f"Démo prête. Connexion par email : {DEMO_EMAIL} (étudiant) ou {ORGA_EMAIL} (organisateur, bar, comité)")


if __name__ == "__main__":
    main()
