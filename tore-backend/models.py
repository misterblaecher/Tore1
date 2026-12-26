"""Compatibility wrapper for ORM models."""
from app.compat.reexport import reexport_public
from app.legacy import models_monolith as _models_monolith
from app.models.event_cohosting import EventManagerSettings, EventStructure
from app.models.forum_events import ForumEventPage
from app.models.roadmap_v2 import ROADMAP_V2_MODELS
from app.models.storage import StoredFile
from app.models_structure_claim import StructureClaim
from app.models_structure_invitations import StructureInvitation

reexport_public(_models_monolith, globals())
for _model in ROADMAP_V2_MODELS:
    globals()[_model.__name__] = _model
    if _model.__name__ not in __all__: __all__.append(_model.__name__)
for _model_name in ("StoredFile","ForumEventPage","StructureClaim","StructureInvitation","EventStructure","EventManagerSettings","RateLimitBucket"):
    if _model_name not in __all__: __all__.append(_model_name)
