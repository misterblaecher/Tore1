"""Envoi d'emails transactionnels via l'API HTTPS de Brevo.

Les hébergeurs (Render gratuit, etc.) bloquent les ports SMTP sortants
25/465/587. Quand ``BREVO_API_KEY`` est défini, les emails partent par HTTPS
(port 443) au lieu du SMTP ; sinon le SMTP existant reste utilisé.

Expéditeur : ``EMAIL_FROM`` ou, à défaut, ``SMTP_FROM`` (ex. « TORÈ <x@y> »).
L'adresse doit être validée comme expéditeur dans le compte Brevo.
"""

from __future__ import annotations

import json
import logging
import os
import urllib.error
import urllib.request
from email.utils import parseaddr
from typing import Optional

logger = logging.getLogger(__name__)

BREVO_ENDPOINT = "https://api.brevo.com/v3/smtp/email"


class EmailHttpError(RuntimeError):
    """Échec d'envoi via l'API HTTP (sans données sensibles dans le message)."""


def http_email_configured() -> bool:
    return bool((os.getenv("BREVO_API_KEY") or "").strip())


def _sender() -> tuple[str, str]:
    raw = (
        os.getenv("EMAIL_FROM")
        or os.getenv("SMTP_FROM")
        or os.getenv("SMTP_USERNAME")
        or ""
    ).strip()
    name, address = parseaddr(raw)
    return name.strip(), address.strip()


def send_via_brevo(
    *,
    subject: str,
    text: str,
    to_email: str,
    html: Optional[str] = None,
    reply_to: Optional[str] = None,
    timeout: float = 10.0,
) -> None:
    api_key = (os.getenv("BREVO_API_KEY") or "").strip()
    if not api_key:
        raise EmailHttpError("brevo_api_key_missing")
    name, address = _sender()
    if "@" not in address:
        raise EmailHttpError("email_sender_missing")

    sender: dict[str, str] = {"email": address}
    if name:
        sender["name"] = name
    payload: dict[str, object] = {
        "sender": sender,
        "to": [{"email": to_email}],
        "subject": subject,
        "textContent": text,
    }
    if html:
        payload["htmlContent"] = html
    if reply_to and "@" in reply_to:
        payload["replyTo"] = {"email": reply_to}

    request = urllib.request.Request(
        BREVO_ENDPOINT,
        data=json.dumps(payload).encode("utf-8"),
        method="POST",
        headers={
            "api-key": api_key,
            "accept": "application/json",
            "content-type": "application/json",
        },
    )
    try:
        with urllib.request.urlopen(request, timeout=timeout) as response:
            status = getattr(response, "status", 200)
            if status >= 300:
                raise EmailHttpError(f"brevo_status_{status}")
    except urllib.error.HTTPError as exc:
        # Le corps d'erreur Brevo ne contient ni la clé ni le contenu du mail.
        detail = exc.read(300).decode("utf-8", "replace") if exc.fp else ""
        logger.error("email.brevo.http_error status=%s detail=%s", exc.code, detail)
        raise EmailHttpError(f"brevo_status_{exc.code}") from exc
    except urllib.error.URLError as exc:
        logger.error("email.brevo.unreachable reason=%s", exc.reason)
        raise EmailHttpError("brevo_unreachable") from exc
