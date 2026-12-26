"""Une soirée créée dans l'app se retrouve sur le Forum, et inversement."""
from fastapi.testclient import TestClient

from db import Base, engine, get_session
from main import app
from models import OrganizationMembership

client = TestClient(app)
SITE = "https://forum.example"
START, END = "2030-07-01T20:00:00Z", "2030-07-02T02:00:00Z"


def setup_function():
    Base.metadata.drop_all(bind=engine)
    Base.metadata.create_all(bind=engine)


def _user(name):
    token = client.post("/auth/guest", json={"display_name": name}).json()["token"]
    headers = {"Authorization": f"Bearer {token}"}
    return headers, client.get("/auth/me", headers=headers).json()["id"]


def _key(headers, key):
    return {**headers, "Idempotency-Key": key}


def _structure(headers):
    org = client.post(
        "/orgas",
        json={"name": "Comité Pont", "city": "Liège", "org_type": "COMMITTEE"},
        headers=_key(headers, "org"),
    ).json()["orga"]
    base = f"/forum/structures/{org['slug']}"
    assert client.post(f"{base}/publish", json={"reason": "Publication du test"}, headers=_key(headers, "pub")).status_code == 200
    assert client.patch(f"{base}/visibility", json={"events": "PUBLIC"}, headers=_key(headers, "vis")).status_code == 200
    return org, base


def _app_event(headers, org_id, key="app-event"):
    return client.post(
        "/events",
        json={
            "name": "Soirée née dans l'app", "startAt": START, "endAt": END, "visibility": "PUBLIC",
            "host_type": "orga", "host_id": str(org_id), "venue": {"name": "Le Carré", "address": "Liège"},
        },
        headers=_key(headers, key),
    )


def test_app_event_is_found_on_the_forum(monkeypatch):
    monkeypatch.setenv("TORE_SITE_URL", SITE)
    owner, _ = _user("owner")
    org, base = _structure(owner)
    created = _app_event(owner, org["id"])
    assert created.status_code == 200, created.text
    event_id = created.json()["event_id"]

    # Brouillon : visible des gestionnaires du Forum, pas du public.
    managed = client.get(f"{base}/event-manager", headers=owner).json()["items"]
    assert [(e["id"], e["publicationStatus"]) for e in managed] == [(event_id, "DRAFT")]
    assert client.get(base).json()["events"] == []

    assert client.post(f"/events/{event_id}/publish", headers=_key(owner, "publish")).status_code == 200
    public = client.get(base).json()["events"]
    assert [e["id"] for e in public] == [event_id]
    assert public[0]["startsAt"].startswith("2030-07-01T20:00:00")

    assert [e["id"] for e in client.get("/events", params={"city": "Liège"}).json()] == [event_id]
    detail = client.get(f"/events/{event_id}/public").json()
    assert detail["host"]["name"] == "Comité Pont"
    forum_url = detail["links"]["forumUrl"]
    assert forum_url.startswith(f"{SITE}/forum/events/")
    page = client.get(forum_url.removeprefix(SITE))
    assert page.status_code == 200 and page.json()["id"] == event_id


def test_forum_event_is_found_in_the_app():
    owner, _ = _user("owner")
    org, base = _structure(owner)
    created = client.post(
        f"{base}/event-manager",
        json={"name": "Soirée née sur le Forum", "starts_at": START, "ends_at": END, "venue": "Le Carré", "city": "Liège"},
        headers=owner,
    )
    assert created.status_code == 201, created.text
    event_id = created.json()["id"]

    # L'organisateur retrouve son brouillon dans l'app ; le public non.
    mine = client.get("/me/events", headers=owner).json()
    assert event_id in [e["id"] for e in mine["UPCOMING"]]
    assert client.get("/events").json() == []

    published = client.patch(f"{base}/event-manager/{event_id}", json={"publication_status": "PUBLISHED"}, headers=owner)
    assert published.status_code == 200, published.text
    listed = client.get("/events").json()
    assert [(e["id"], e["city"], e["starts_at"][:19]) for e in listed] == [(event_id, "Liège", "2030-07-01T20:00:00")]
    assert client.get(f"/events/{event_id}/public").status_code == 200
    assert client.get(f"/events/{event_id}/share").status_code == 200

    # Une modification faite dans l'app revient sur le Forum.
    edited = client.patch(
        f"/events/{event_id}/public-content", json={"public_description": "Apporte ta penne"}, headers=owner
    )
    assert edited.status_code == 200, edited.text
    assert client.get(f"{base}/event-manager/{event_id}", headers=owner).json()["description"] == "Apporte ta penne"
    assert client.get(base).json()["events"][0]["description"] == "Apporte ta penne"


def test_app_uses_the_same_event_rights_as_the_forum():
    owner, _ = _user("owner")
    org, base = _structure(owner)
    other, other_id = _user("autre")
    assert _app_event(other, org["id"], "outsider").status_code == 403
    client.post(f"/orgas/{org['id']}/join", headers=_key(other, "join"))

    def set_membership(**values):
        session = get_session()
        try:
            row = session.query(OrganizationMembership).filter_by(organization_id=org["id"], user_id=other_id).one()
            for field, value in values.items():
                setattr(row, field, value)
            session.commit()
        finally:
            session.close()

    set_membership(role="MEMBER", status="ACTIVE")
    assert _app_event(other, org["id"], "member").status_code == 403
    set_membership(role="PRESIDENT")
    allowed = _app_event(other, org["id"], "president")
    assert allowed.status_code == 200
    assert client.post(f"/events/{allowed.json()['event_id']}/publish", headers=_key(other, "p")).status_code == 200
    set_membership(role="MANAGER", status="REVOKED")
    assert _app_event(other, org["id"], "revoked").status_code == 403


def test_structure_share_links_to_the_forum(monkeypatch):
    monkeypatch.setenv("TORE_SITE_URL", f"{SITE}/")
    owner, _ = _user("owner")
    org = client.post("/orgas", json={"name": "Cercle Lien", "org_type": "CIRCLE"}, headers=_key(owner, "o")).json()["orga"]
    url = f"/orgas/{org['id']}/share"
    page = f"{SITE}/forum/structures/{org['slug']}"
    assert client.get(url, headers=owner).json()["forumUrl"] == f"{page}/dashboard"
    client.post(f"/forum/structures/{org['slug']}/publish", json={"reason": "Publication du test"}, headers=_key(owner, "p"))
    assert client.get(url).json()["forumUrl"] == page
