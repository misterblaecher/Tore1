from datetime import datetime, timedelta

from fastapi.testclient import TestClient

from app.legacy import models_monolith, monolith
from db import Base, engine
from main import app


def test_code_stays_valid_when_the_second_changes_before_insert(monkeypatch):
    """Le hash du code et `created_at` doivent partager le même instant."""
    Base.metadata.create_all(bind=engine)
    monkeypatch.setenv("TORE_EMAIL_OTP_DEV_MODE", "1")
    monkeypatch.delenv("SMTP_HOST", raising=False)
    base = datetime.utcnow()

    with TestClient(app) as client:
        monkeypatch.setattr(monolith, "now_utc", lambda: base)
        monkeypatch.setattr(models_monolith, "now_utc", lambda: base + timedelta(seconds=1))
        payload = {"email": "second-boundary@example.com"}
        requested = client.post("/auth/email/request_otp", json=payload)
        assert requested.status_code == 200
        verified = client.post(
            "/auth/email/verify_otp",
            json={**payload, "code": requested.json()["otp_debug"]},
        )
    assert verified.status_code == 200, verified.text
