"""Petit générateur PDF texte (A4, Helvetica), sans dépendance externe."""

from __future__ import annotations

import textwrap
from typing import Iterable

_WIDTH, _HEIGHT, _MARGIN = 595, 842, 48
_LINE = 15
_CHARS = 95


def _escape(text: str) -> bytes:
    raw = text.replace("€", "EUR").encode("cp1252", "replace")
    return raw.replace(b"\\", b"\\\\").replace(b"(", b"\\(").replace(b")", b"\\)")


def text_pdf(title: str, lines: Iterable[str]) -> bytes:
    """Une ligne qui commence par « # » devient un sous-titre."""
    rows: list[tuple[str, int, str]] = [("F2", 16, title), ("F1", 10, "")]
    for line in lines:
        if line.startswith("# "):
            rows += [("F1", 10, ""), ("F2", 12, line[2:])]
        else:
            rows += [("F1", 10, part) for part in (textwrap.wrap(line, _CHARS) or [""])]

    per_page = (_HEIGHT - 2 * _MARGIN) // _LINE
    pages = [rows[i : i + per_page] for i in range(0, len(rows), per_page)]
    objects: list[bytes] = [
        b"<< /Type /Catalog /Pages 2 0 R >>",
        b"",  # arbre des pages, rempli plus bas
        b"<< /Type /Font /Subtype /Type1 /BaseFont /Helvetica /Encoding /WinAnsiEncoding >>",
        b"<< /Type /Font /Subtype /Type1 /BaseFont /Helvetica-Bold /Encoding /WinAnsiEncoding >>",
    ]
    kids = []
    for page in pages:
        stream = bytearray(b"BT\n")
        for index, (font, size, text) in enumerate(page):
            y = _HEIGHT - _MARGIN - index * _LINE
            stream += b"/%s %d Tf 1 0 0 1 %d %d Tm (%s) Tj\n" % (font.encode(), size, _MARGIN, y, _escape(text))
        stream += b"ET"
        objects.append(b"<< /Length %d >>\nstream\n%s\nendstream" % (len(stream), bytes(stream)))
        objects.append(
            b"<< /Type /Page /Parent 2 0 R /MediaBox [0 0 %d %d] "
            b"/Resources << /Font << /F1 3 0 R /F2 4 0 R >> >> /Contents %d 0 R >>" % (_WIDTH, _HEIGHT, len(objects))
        )
        kids.append(b"%d 0 R" % len(objects))
    objects[1] = b"<< /Type /Pages /Kids [%s] /Count %d >>" % (b" ".join(kids), len(kids))

    out = bytearray(b"%PDF-1.4\n%\xe2\xe3\xcf\xd3\n")
    offsets = []
    for number, body in enumerate(objects, start=1):
        offsets.append(len(out))
        out += b"%d 0 obj\n%s\nendobj\n" % (number, body)
    xref = len(out)
    out += b"xref\n0 %d\n0000000000 65535 f \n" % (len(objects) + 1)
    out += b"".join(b"%010d 00000 n \n" % offset for offset in offsets)
    out += b"trailer\n<< /Size %d /Root 1 0 R >>\nstartxref\n%d\n%%%%EOF\n" % (len(objects) + 1, xref)
    return bytes(out)


def euros(cents: int) -> str:
    sign = "-" if cents < 0 else ""
    whole, rest = divmod(abs(int(cents)), 100)
    return f"{sign}{whole:,}".replace(",", " ") + f",{rest:02d} €"
