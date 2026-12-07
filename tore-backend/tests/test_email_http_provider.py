import io
import json
import urllib.error

import pytest

from app.services import email_http_provider as provider


class _Resp:
    status = 201

    def __enter__(self):
        return self

    def __exit__(self, *exc):
        return False


def test_not_configured_without_api_key(monkeypatch):
    monkeypatch.delenv("BREVO_API_KEY", raising=False)
    assert provider.http_email_configured() is False


def test_sends_expected_brevo_payload(monkeypatch):
    monkeypatch.setenv("BREVO_API_KEY", "test-key")
    monkeypatch.setenv("SMTP_FROM", "TORÈ <tore@example.org>")
    monkeypatch.delenv("EMAIL_FROM", raising=False)
    captured = {}

    def fake_urlopen(request, timeout):
        captured["url"] = request.full_url
        captured["headers"] = {k.lower(): v for k, v in request.header_items()}
        captured["body"] = json.loads(request.data.decode("utf-8"))
        captured["timeout"] = timeout
        return _Resp()

    monkeypatch.setattr(provider.urllib.request, "urlopen", fake_urlopen)
    provider.send_via_brevo(subject="Ton code TORÈ", text="Code : 123456", to_email="a@b.c")

    assert captured["url"] == provider.BREVO_ENDPOINT
    assert captured["headers"]["api-key"] == "test-key"
    assert captured["body"]["sender"] == {"email": "tore@example.org", "name": "TORÈ"}
    assert captured["body"]["to"] == [{"email": "a@b.c"}]
    assert captured["body"]["textContent"] == "Code : 123456"
    assert "htmlContent" not in captured["body"]


def test_http_error_raises_without_leaking_key(monkeypatch):
    monkeypatch.setenv("BREVO_API_KEY", "secret-key")
    monkeypatch.setenv("SMTP_FROM", "tore@example.org")

    def fake_urlopen(request, timeout):
        raise urllib.error.HTTPError(
            provider.BREVO_ENDPOINT, 401, "Unauthorized", {}, io.BytesIO(b'{"code":"unauthorized"}')
        )

    monkeypatch.setattr(provider.urllib.request, "urlopen", fake_urlopen)
    with pytest.raises(provider.EmailHttpError) as exc:
        provider.send_via_brevo(subject="s", text="t", to_email="a@b.c")
    assert "secret-key" not in str(exc.value)
    assert "401" in str(exc.value)


def test_missing_sender_is_rejected(monkeypatch):
    monkeypatch.setenv("BREVO_API_KEY", "k")
    for key in ("EMAIL_FROM", "SMTP_FROM", "SMTP_USERNAME"):
        monkeypatch.delenv(key, raising=False)
    with pytest.raises(provider.EmailHttpError):
        provider.send_via_brevo(subject="s", text="t", to_email="a@b.c")
