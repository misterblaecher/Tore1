"""Rattache un compte au staff d'une soirée quand il scanne un QR staff signé.

Le portail partenaire émet des QR staff « par jeton » (pack QR, attributions
ENTRY/BAR/MANAGER), alors que l'app vérifie un rôle staff « par compte »
(table ``event_staff``). Sans ce pont, un QR staff valide était refusé à tout
le monde sur une soirée créée depuis le portail.

Règles :
- seulement pour un QR staff dont la signature, l'expiration et la révocation
  ont déjà été vérifiées (``validate_signed_qr``) ;
- le jeton doit exister pour cette soirée et ne pas être révoqué ; si le jeton
  vient d'une attribution du portail, celle-ci ne doit pas être révoquée ;
- jamais de réactivation d'un staff révoqué, jamais de rétrogradation ;
- le rôle accordé expire avec le jeton.
"""

from __future__ import annotations

import logging
from datetime import datetime

from sqlalchemy.orm import Session

from db import now_utc
from models import EventQrToken, EventStaff, EventStaffAssignment

logger = logging.getLogger(__name__)

STAFF_QR_TYPES = {"entry_staff", "staff_entry", "bar_staff"}

_ROLE_RANK = {"entry": 1, "bar": 1, "manager": 2, "admin": 3}


def _role_for_token(qr_type: str, token: EventQrToken, assignment: EventStaffAssignment | None) -> str:
    raw = (token.role or (assignment.role if assignment else "") or "").strip().lower()
    if raw in {"manager", "entry", "bar"}:
        return raw
    return "bar" if qr_type == "bar_staff" else "entry"


def _naive(value: datetime | None) -> datetime | None:
    if value is None:
        return None
    return value.replace(tzinfo=None) if value.tzinfo else value


def claim_staff_from_signed_qr(
    db: Session,
    *,
    user_id: str,
    event_id: int | None,
    qr_type: str,
    token_id: str | None,
) -> bool:
    """Crée ou élève le rôle staff du compte. Renvoie True si quelque chose a changé."""
    if not user_id or event_id is None or not token_id or qr_type not in STAFF_QR_TYPES:
        return False

    token = (
        db.query(EventQrToken)
        .filter(EventQrToken.token_id == token_id, EventQrToken.event_id == event_id)
        .first()
    )
    if token is None or token.revoked_at is not None:
        return False
    if _naive(token.expires_at) is not None and _naive(token.expires_at) <= _naive(now_utc()):
        return False

    assignment = db.get(EventStaffAssignment, token.assignment_id) if token.assignment_id else None
    if assignment is not None and (assignment.revoked_at is not None or assignment.event_id != event_id):
        return False

    role = _role_for_token(qr_type, token, assignment)
    staff = (
        db.query(EventStaff)
        .filter(EventStaff.event_id == event_id, EventStaff.user_id == user_id)
        .first()
    )
    if staff is not None and (staff.revoked_at is not None or staff.is_active is False):
        # Un organisateur a retiré ce compte : un QR ne doit pas le réintégrer.
        return False

    if staff is None:
        db.add(
            EventStaff(
                event_id=event_id,
                user_id=user_id,
                role=role,
                is_active=True,
                created_at=now_utc(),
                created_by_user_id=f"qr:{token_id}"[:64],
                expires_at=_naive(token.expires_at),
            )
        )
    else:
        changed = False
        if _ROLE_RANK.get(role, 0) > _ROLE_RANK.get((staff.role or "").lower(), 0):
            staff.role = role
            changed = True
        token_expiry = _naive(token.expires_at)
        staff_expiry = _naive(staff.expires_at)
        if staff_expiry is not None and token_expiry is not None and token_expiry > staff_expiry:
            # Prolonge un accès staff expiré ou plus court que le jeton scanné.
            staff.expires_at = token_expiry
            changed = True
        if not changed:
            return False

    db.commit()
    logger.info("staff.qr_claim event_id=%s user_id=%s role=%s token_id=%s", event_id, user_id, role, token_id)
    return True
