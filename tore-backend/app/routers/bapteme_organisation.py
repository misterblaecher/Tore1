"""Module baptême : encadrants, présences, checklist, incidents et archivage.

Tout est réservé aux responsables habilités du comité, comme le reste du
module, et chaque campagne est vérifiée contre le comité de l'URL.
"""

from __future__ import annotations

from typing import Literal, Optional

from fastapi import APIRouter, Depends, HTTPException
from pydantic import BaseModel, Field
from sqlalchemy.orm import Session

from app.deps.db import get_db
from app.legacy.monolith import (
    _bapteme_campaign_or_404,
    _require_committee_bapteme_manager,
    _require_committee_module,
    get_current_user,
)
from app.services.audit_service import write_audit_log
from db import now_utc
from models import (
    AppUser,
    BaptemeAttendance,
    BaptemeChecklistItem,
    BaptemeSupervisor,
    CommitteeBaptemeAssignment,
    CommitteeBaptemeCampaign,
    CommitteeBaptemeIncident,
    CommitteeBaptemeInvite,
    CommitteeBaptemeSlot,
)

router = APIRouter(prefix="/committees/{committee_id}/bapteme/campaigns/{campaign_id}", tags=["bapteme"])


def _campaign(committee_id: int, campaign_id: int, user: AppUser = Depends(get_current_user), db: Session = Depends(get_db)):
    _require_committee_module()
    _require_committee_bapteme_manager(db, committee_id, user)
    return _bapteme_campaign_or_404(db, committee_id, campaign_id)


def _writable(campaign: CommitteeBaptemeCampaign = Depends(_campaign)):
    if not campaign.is_active:
        raise HTTPException(status_code=409, detail={"reason": "campaign_archived"})
    return campaign


def _slot_or_404(db: Session, campaign_id: int, slot_id: int) -> CommitteeBaptemeSlot:
    slot = db.get(CommitteeBaptemeSlot, slot_id)
    if slot is None or slot.campaign_id != campaign_id:
        raise HTTPException(status_code=404, detail={"reason": "slot_not_found"})
    return slot


def _audit(db: Session, campaign: CommitteeBaptemeCampaign, user: AppUser, action: str, entity_id: object) -> None:
    write_audit_log(
        db,
        actor_partner_id=None,
        actor_user_id=user.id,
        actor_role="app_user",
        action=f"committee.bapteme.{action}",
        entity_type="committee_bapteme",
        entity_id=str(entity_id),
        event_id=None,
        committee_id=campaign.committee_id,
        bar_id=None,
        payload={"campaign_id": campaign.id},
    )


class SupervisorIn(BaseModel):
    name: str = Field(min_length=2, max_length=180)
    role: str = Field(default="Encadrant", min_length=2, max_length=80)
    slotId: Optional[int] = None


class AttendanceIn(BaseModel):
    slotId: int
    inviteId: int
    status: Literal["PRESENT", "ABSENT", "EXCUSED"]


class ChecklistIn(BaseModel):
    label: str = Field(min_length=2, max_length=240)


class ChecklistPatchIn(BaseModel):
    done: bool


class ArchiveIn(BaseModel):
    anonymize: bool = True


@router.get("/organisation")
def organisation(campaign: CommitteeBaptemeCampaign = Depends(_campaign), db: Session = Depends(get_db)):
    invites = db.query(CommitteeBaptemeInvite).filter_by(campaign_id=campaign.id).order_by(CommitteeBaptemeInvite.id).all()
    slots = db.query(CommitteeBaptemeSlot).filter_by(campaign_id=campaign.id).order_by(CommitteeBaptemeSlot.starts_at).all()
    slot_ids = [slot.id for slot in slots]
    assignments = (
        db.query(CommitteeBaptemeAssignment).filter(CommitteeBaptemeAssignment.slot_id.in_(slot_ids)).all() if slot_ids else []
    )
    attendance = db.query(BaptemeAttendance).filter(BaptemeAttendance.slot_id.in_(slot_ids)).all() if slot_ids else []
    return {
        "campaign": {"id": campaign.id, "name": campaign.name, "isActive": bool(campaign.is_active)},
        "participants": [{"id": row.id, "name": row.blue_display_name, "status": row.status} for row in invites],
        "slots": [
            {
                "id": slot.id,
                "startsAt": slot.starts_at.isoformat(),
                "endsAt": slot.ends_at.isoformat(),
                "location": slot.location,
                "description": slot.description,
                "assignedInviteIds": [row.invite_id for row in assignments if row.slot_id == slot.id],
                "attendance": {str(row.invite_id): row.status for row in attendance if row.slot_id == slot.id},
            }
            for slot in slots
        ],
        "supervisors": [
            {"id": row.id, "name": row.name, "role": row.role, "slotId": row.slot_id}
            for row in db.query(BaptemeSupervisor).filter_by(campaign_id=campaign.id).order_by(BaptemeSupervisor.id).all()
        ],
        "checklist": [
            {"id": row.id, "label": row.label, "done": row.done_at is not None}
            for row in db.query(BaptemeChecklistItem).filter_by(campaign_id=campaign.id).order_by(BaptemeChecklistItem.id).all()
        ],
        "incidents": [
            {
                "id": row.id,
                "inviteId": row.invite_id,
                "type": row.incident_type,
                "note": row.note,
                "createdAt": row.created_at.isoformat(),
            }
            for row in db.query(CommitteeBaptemeIncident).filter_by(campaign_id=campaign.id).order_by(CommitteeBaptemeIncident.id.desc()).all()
        ],
    }


@router.post("/supervisors")
def add_supervisor(
    payload: SupervisorIn, campaign=Depends(_writable), user: AppUser = Depends(get_current_user), db: Session = Depends(get_db)
):
    if payload.slotId is not None:
        _slot_or_404(db, campaign.id, payload.slotId)
    values = {"campaign_id": campaign.id, "slot_id": payload.slotId, "name": payload.name.strip(), "role": payload.role.strip()}
    row = db.query(BaptemeSupervisor).filter_by(**values).first()
    if row is None:
        row = BaptemeSupervisor(**values)
        db.add(row)
        db.flush()
        _audit(db, campaign, user, "supervisor.add", row.id)
        db.commit()
    return {"id": row.id}


@router.delete("/supervisors/{supervisor_id}")
def remove_supervisor(
    supervisor_id: int, campaign=Depends(_writable), user: AppUser = Depends(get_current_user), db: Session = Depends(get_db)
):
    db.query(BaptemeSupervisor).filter_by(id=supervisor_id, campaign_id=campaign.id).delete()
    _audit(db, campaign, user, "supervisor.remove", supervisor_id)
    db.commit()
    return {"ok": True}


@router.put("/attendance")
def mark_attendance(
    payload: AttendanceIn, campaign=Depends(_writable), user: AppUser = Depends(get_current_user), db: Session = Depends(get_db)
):
    _slot_or_404(db, campaign.id, payload.slotId)
    invite = db.get(CommitteeBaptemeInvite, payload.inviteId)
    if invite is None or invite.campaign_id != campaign.id:
        raise HTTPException(status_code=404, detail={"reason": "invite_not_found"})
    row = db.query(BaptemeAttendance).filter_by(slot_id=payload.slotId, invite_id=payload.inviteId).first()
    if row is None:
        row = BaptemeAttendance(slot_id=payload.slotId, invite_id=payload.inviteId)
        db.add(row)
    row.status = payload.status
    row.marked_by = user.id
    row.marked_at = now_utc()
    db.commit()
    return {"ok": True, "status": row.status}


@router.post("/checklist")
def add_checklist_item(payload: ChecklistIn, campaign=Depends(_writable), db: Session = Depends(get_db)):
    label = payload.label.strip()
    row = db.query(BaptemeChecklistItem).filter_by(campaign_id=campaign.id, label=label).first()
    if row is None:
        row = BaptemeChecklistItem(campaign_id=campaign.id, label=label)
        db.add(row)
        db.commit()
    return {"id": row.id, "label": row.label, "done": row.done_at is not None}


@router.patch("/checklist/{item_id}")
def check_item(
    item_id: int, payload: ChecklistPatchIn, campaign=Depends(_writable),
    user: AppUser = Depends(get_current_user), db: Session = Depends(get_db),
):
    row = db.query(BaptemeChecklistItem).filter_by(id=item_id, campaign_id=campaign.id).first()
    if row is None:
        raise HTTPException(status_code=404, detail={"reason": "item_not_found"})
    row.done_at = now_utc() if payload.done else None
    row.done_by = user.id if payload.done else None
    db.commit()
    return {"id": row.id, "label": row.label, "done": payload.done}


@router.delete("/checklist/{item_id}")
def remove_checklist_item(item_id: int, campaign=Depends(_writable), db: Session = Depends(get_db)):
    db.query(BaptemeChecklistItem).filter_by(id=item_id, campaign_id=campaign.id).delete()
    db.commit()
    return {"ok": True}


@router.post("/archive")
def archive_campaign(
    payload: ArchiveIn, campaign=Depends(_campaign), user: AppUser = Depends(get_current_user), db: Session = Depends(get_db)
):
    """Clôture l'année. Par défaut, efface les noms et les notes d'incident."""
    campaign.is_active = False
    if payload.anonymize:
        invites = db.query(CommitteeBaptemeInvite).filter_by(campaign_id=campaign.id).order_by(CommitteeBaptemeInvite.id).all()
        for number, invite in enumerate(invites, start=1):
            invite.blue_display_name = f"Participant {number}"
        for incident in db.query(CommitteeBaptemeIncident).filter_by(campaign_id=campaign.id).all():
            incident.note = "Effacé à l'archivage"
        db.query(BaptemeSupervisor).filter_by(campaign_id=campaign.id).delete()
    _audit(db, campaign, user, "campaign.archive", campaign.id)
    db.commit()
    return {"ok": True, "anonymized": payload.anonymize}
