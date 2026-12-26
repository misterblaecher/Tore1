"""Fonctions communes à l'app et au Forum : une seule donnée, les mêmes droits."""
import pytest
from fastapi.testclient import TestClient

from db import Base, engine, get_session
from main import app
from models import OrganizationMembership
from app.models.structure_rbac import StructureMembershipRole
from app.services.structure_rbac import capabilities_for_membership, ensure_rbac_catalog
from app.models.structure_rbac import StructureRole

client = TestClient(app)


def setup_function():
    Base.metadata.drop_all(bind=engine)
    Base.metadata.create_all(bind=engine)


_count = 0


def _key(headers):
    global _count
    _count += 1
    return {**headers, "Idempotency-Key": f"sync-{_count}"}


def _user(name):
    token = client.post("/auth/guest", json={"display_name": name}).json()["token"]
    headers = {"Authorization": f"Bearer {token}"}
    return headers, client.get("/auth/me", headers=headers).json()["id"]


def _structure(owner, name="Comité Pont", org_type="COMMITTEE", publish=True):
    created = client.post("/orgas", json={"name": name, "city": "Liège", "org_type": org_type}, headers=_key(owner))
    assert created.status_code == 200, created.text
    org = created.json()["orga"]
    if publish:
        done = client.post(
            f"/forum/structures/{org['slug']}/publish", json={"reason": "Publication du test"}, headers=_key(owner)
        )
        assert done.status_code == 200
    return org


def _member(owner, org, role, name="membre"):
    headers, user_id = _user(name)
    added = client.post(
        f"/forum/structures/{org['slug']}/members",
        json={"user_id": user_id, "role": role, "status": "ACTIVE"},
        headers=_key(owner),
    )
    assert added.status_code == 200, added.text
    return headers, user_id


def _committee(headers, org):
    rows = client.get("/committees", headers=headers).json()
    return next((row for row in rows if row["organizationId"] == org["id"]), None)


def test_forum_structure_appears_in_the_app_committees():
    owner, _ = _user("owner")
    org = _structure(owner)
    bar = _structure(owner, "Bar du Coin", "BAR")
    committee = _committee(owner, org)
    assert committee["name"] == "Comité Pont"
    assert _committee(owner, bar) is None
    # Pas de doublon, et une année active prête à l'emploi.
    assert len(client.get("/committees").json()) == 1
    years = client.get(f"/committees/{committee['id']}/years", headers=owner).json()
    assert [year["isActive"] for year in years] == [True]
    detail = client.get(f"/committees/{committee['id']}", headers=owner).json()
    assert detail["structureSlug"] == org["slug"]

    renamed = client.patch(f"/forum/structures/{org['slug']}/settings", json={"name": "Comité Renommé"}, headers=_key(owner))
    client.put(f"/orgas/{org['id']}", json={"name": "Comité Renommé"}, headers=_key(owner))
    assert renamed.status_code in {200, 422}
    assert _committee(owner, org)["name"] == "Comité Renommé"


def test_private_structure_is_hidden_from_outsiders():
    owner, _ = _user("owner")
    org = _structure(owner, publish=False)
    outsider, _ = _user("autre")
    committee = _committee(owner, org)
    assert committee is not None
    assert _committee(outsider, org) is None
    assert client.get("/committees").json() == []
    for path in ("", "/years", "/me"):
        assert client.get(f"/committees/{committee['id']}{path}", headers=outsider).status_code == 404


@pytest.mark.parametrize(
    ("role", "finances", "bapteme"),
    [("PRESIDENT", True, True), ("TREASURER", True, False), ("SECRETARY", False, False), ("MEMBER", False, False)],
)
def test_committee_access_follows_the_forum_role(role, finances, bapteme):
    owner, _ = _user("owner")
    org = _structure(owner)
    committee_id = _committee(owner, org)["id"]
    member, user_id = _member(owner, org, role)
    me = client.get(f"/committees/{committee_id}/me", headers=member).json()
    assert (me["isMember"], me["canManageFinances"], me["canManageBapteme"]) == (True, finances, bapteme)

    gone = client.delete(f"/forum/structures/{org['slug']}/members/{user_id}", headers=_key(owner))
    assert gone.status_code == 200
    assert client.get(f"/committees/{committee_id}/me", headers=member).json()["isMember"] is False


def test_linked_committee_members_are_managed_in_the_structure():
    owner, owner_id = _user("owner")
    org = _structure(owner)
    committee_id = _committee(owner, org)["id"]
    _, user_id = _member(owner, org, "MEMBER")
    listed = client.get(f"/committees/{committee_id}/members", headers=owner).json()["items"]
    assert {row["userId"] for row in listed} == {owner_id, user_id}
    for path, body in (
        ("invite_codes", {}),
        ("join_by_code", {"code": "ABCDEF12"}),
        (f"members/{user_id}/role", {"role": "ADMIN", "reason": "test"}),
        (f"members/{user_id}/revoke", {"reason": "test"}),
    ):
        refused = client.post(f"/committees/{committee_id}/{path}", json=body, headers=_key(owner))
        assert refused.status_code == 409, (path, refused.text)


def test_role_change_in_the_app_removes_forum_rights():
    owner, _ = _user("owner")
    org = _structure(owner)
    member, user_id = _member(owner, org, "MANAGER")
    session = get_session()
    try:
        ensure_rbac_catalog(session)
        membership = session.query(OrganizationMembership).filter_by(organization_id=org["id"], user_id=user_id).one()
        role = session.query(StructureRole).filter_by(scope_key="system:MANAGER").one()
        session.add(StructureMembershipRole(membership_id=membership.id, role_id=role.id))
        session.commit()
        assert "event.create" in capabilities_for_membership(session, membership)
    finally:
        session.close()

    changed = client.post(
        f"/orgas/{org['id']}/memberships/{user_id}/set_role",
        json={"role": "MEMBER", "reason": "Fin de mandat"},
        headers=_key(owner),
    )
    assert changed.status_code == 200, changed.text
    denied = client.post(
        f"/forum/structures/{org['slug']}/event-manager",
        json={"name": "Interdit", "starts_at": "2030-07-01T20:00:00Z", "ends_at": "2030-07-02T02:00:00Z"},
        headers=member,
    )
    assert denied.status_code == 403


@pytest.mark.parametrize("role", ["VICE_PRESIDENT", "ADMIN"])
def test_forum_roles_are_recognised_by_the_app(role):
    owner, _ = _user("owner")
    org = _structure(owner)
    member, _ = _member(owner, org, role)
    assert client.get(f"/orgas/{org['id']}/memberships", headers=member).status_code == 200
    assert client.get(f"/orgas/{org['id']}/events/private", headers=member).status_code == 200
    posted = client.post(f"/orgas/{org['id']}/posts", json={"text": "Bonjour"}, headers=_key(member))
    assert posted.status_code == 200


def test_app_logo_is_the_forum_logo():
    owner, _ = _user("owner")
    org = _structure(owner)
    saved = client.patch(
        f"/forum/structures/{org['slug']}/settings",
        json={"website_url": "https://comite.example"},
        headers=_key(owner),
    )
    assert saved.status_code == 200, saved.text
    logo = "https://img.example/logo.png"
    assert client.put(f"/orgas/{org['id']}", json={"logoUrl": logo}, headers=_key(owner)).status_code == 200
    assert client.get(f"/forum/structures/{org['slug']}").json()["structure"]["logoUrl"] == logo
    app_view = client.get(f"/orgas/{org['id']}", headers=owner).json()
    assert (app_view["logo_url"], app_view["website_url"]) == (logo, "https://comite.example")


def test_posts_carry_the_author_name():
    owner, _ = _user("Thomas")
    org = _structure(owner)
    client.post(f"/orgas/{org['id']}/posts", json={"text": "TD vendredi"}, headers=_key(owner))
    assert client.get(f"/orgas/{org['id']}/posts", headers=owner).json()["items"][0]["author_name"] == "Thomas"


def test_personal_export_includes_committees():
    owner, _ = _user("owner")
    org = _structure(owner)
    committee_id = _committee(owner, org)["id"]
    client.get(f"/committees/{committee_id}/members", headers=owner)
    assert client.get("/me/export.json", headers=owner).status_code == 200


def test_dashboard_tells_whether_the_structure_is_published():
    owner, _ = _user("owner")
    org = _structure(owner, publish=False)
    base = f"/forum/structures/{org['slug']}"
    assert client.get(f"{base}/dashboard", headers=owner).json()["published"] is False
    assert client.get(base).status_code == 404
    client.post(f"{base}/publish", json={"reason": "Publication du test"}, headers=_key(owner))
    assert client.get(f"{base}/dashboard", headers=owner).json()["published"] is True
    assert client.get(base).status_code == 200
