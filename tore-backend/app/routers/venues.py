"""Lieux prédéfinis, communs au Forum et à l'application."""
from __future__ import annotations

from typing import Optional

from fastapi import APIRouter, Depends, Query
from sqlalchemy import func
from sqlalchemy.orm import Session

from app.deps.db import get_db
from models import Bar, Event, Organization

router = APIRouter(tags=["venues"])

# Lieux habituels à Liège, classés par usage. Positions relevées sur OpenStreetMap
# (Bota et Sainte-Véronique : Wikipédia) le 26 décembre 2026.
_KNOWN_VENUES = [
    ("Soirées", "L'Embuscade", "Rue d'Amay 4, 4000 Liège", 50.641288, 5.569559),
    ("Soirées", "Saloon (étage de l'Embuscade)", "Rue d'Amay 4, 4000 Liège", 50.641288, 5.569559),
    ("Soirées", "Le Pourquoi Pas", "Rue d'Amay 3, 4000 Liège", 50.641322, 5.569647),
    ("Soirées", "L'École du Carré", "Rue Tête de Bœuf 19, 4000 Liège", 50.640786, 5.569452),
    ("Bleusailles", "Le Bota (Jardin botanique)", None, 50.634989, 5.561378),
    ("Bleusailles", "Parc Sainte-Véronique", "Place Sainte-Véronique, 4000 Liège", 50.631755, 5.565225),
    ("Baptêmes", "Le Chapi", "Rue de Droixhe 10, 4020 Liège", 50.647916, 5.615519),
]


def _row(group: str, name: str, address: Optional[str], city: Optional[str], lat: float, lng: float) -> dict:
    return {"group": group, "name": name, "address": address, "city": city, "lat": lat, "lng": lng}


def _structure_venues(db: Session, structure: str) -> list[dict]:
    query = db.query(Organization.id)
    org_id = query.filter(Organization.id == int(structure)).scalar() if structure.isdigit() else None
    if org_id is None:
        org_id = query.filter(Organization.slug == structure).scalar()
    if org_id is None:
        return []
    # Route publique : seules les soirées déjà publiques donnent leurs lieux.
    events = (
        db.query(Event)
        .filter(
            func.lower(Event.host_type) == "orga",
            Event.host_id == str(org_id),
            Event.visibility == "PUBLIC",
            Event.publication_status == "PUBLISHED",
            Event.venue.is_not(None),
            Event.lat.is_not(None),
            Event.lng.is_not(None),
        )
        .order_by(Event.starts_at.desc())
        .limit(50)
        .all()
    )
    rows: dict[str, dict] = {}
    for event in events:
        rows.setdefault(event.venue.strip().lower(), _row("Vos lieux", event.venue, event.address, event.city, event.lat, event.lng))
    return list(rows.values())[:10]


@router.get("/venues")
def list_venues(structure: Optional[str] = Query(default=None, max_length=180), db: Session = Depends(get_db)):
    bars = (
        db.query(Bar)
        .filter(
            Bar.partner_status == "ACTIVE", Bar.public_visibility == "PUBLIC",
            Bar.lat.is_not(None), Bar.lng.is_not(None),
        )
        .order_by(Bar.name)
        .all()
    )
    return {
        "items": [
            *(_structure_venues(db, structure.strip()) if structure else []),
            *(_row(group, name, address, "Liège", lat, lng) for group, name, address, lat, lng in _KNOWN_VENUES),
            *(_row("Bars TORÈ", bar.name, bar.address, bar.city, bar.lat, bar.lng) for bar in bars),
        ]
    }
