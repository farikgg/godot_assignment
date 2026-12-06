#!/usr/bin/env python3
"""Builds docs/store/store_page_draft.pdf: a draft of the Google Play store page.

    python3 tools/build_store_pdf.py

Page 1 is the shared art (icon, feature graphic); then one section per language with the title,
short and full description from docs/store/listing/<locale>/ and that language's screenshots from
docs/store/screenshots/. Uses only the Python standard library to write an HTML page and the
WeasyPrint command-line tool (https://weasyprint.org, `brew install weasyprint`) to print it.
The HTML is written to a temporary folder and removed afterwards.
"""
from __future__ import annotations

import html
import shutil
import subprocess
import sys
import tempfile
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
STORE = ROOT / "docs" / "store"
OUT = STORE / "store_page_draft.pdf"
FONT = ROOT / "assets" / "fonts" / "Rubik-Bold.ttf"
# Play locale folder -> (screenshot prefix, heading)
LOCALES = {
    "en-US": ("en", "English (en-US)"),
    "ru-RU": ("ru", "Русский (ru-RU)"),
    "kk": ("kk", "Қазақша (kk)"),
}
LIMITS = {"title.txt": 30, "short_description.txt": 80, "full_description.txt": 4000}

CSS = """
@font-face { font-family: Rubik; src: url("%(font)s"); font-weight: bold; }
@page { size: A4; margin: 16mm 15mm 18mm 15mm;
        @bottom-center { content: "Dungeon Delver · store page draft · " counter(page);
                         font: 8pt "Helvetica Neue", Arial, sans-serif; color: #888; } }
body { font: 10pt/1.45 "Helvetica Neue", Arial, sans-serif; color: #1d1d24; }
h1, h2, h3 { font-family: Rubik, "Helvetica Neue", Arial, sans-serif; font-weight: bold; }
h1 { font-size: 22pt; margin: 0 0 2mm; }
h2 { font-size: 15pt; margin: 0 0 3mm; padding-bottom: 1.5mm; border-bottom: 1px solid #ccd; }
h3 { font-size: 10.5pt; margin: 4mm 0 1.5mm; color: #555; text-transform: uppercase; letter-spacing: .04em; }
.note { color: #666; font-size: 9pt; }
.art { display: flex; gap: 6mm; align-items: flex-start; margin-top: 4mm; }
.art figure { margin: 0; }
figcaption { font-size: 8pt; color: #777; margin-top: 1mm; }
.icon { width: 40mm; height: 40mm; border-radius: 9mm; border: 1px solid #ddd; }
.graphic { width: 125mm; border: 1px solid #ddd; }
.listing { break-before: page; }
.head { display: flex; gap: 5mm; align-items: center; margin-bottom: 3mm; }
.head img { width: 20mm; height: 20mm; border-radius: 4.5mm; }
.title { font-family: Rubik, sans-serif; font-size: 18pt; }
.short { font-size: 11pt; margin: 1mm 0 0; }
.count { font-size: 7.5pt; color: #999; }
.full { white-space: pre-wrap; font-size: 9.3pt; }
.shots { display: grid; grid-template-columns: 1fr 1fr; gap: 4mm 3mm; break-before: page; }
.shots img { width: 100%%; box-sizing: border-box; border: 1px solid #ddd; }
"""


def read(path: Path) -> str:
    return path.read_text(encoding="utf-8")


def count(text: str, limit: int) -> str:
    return f'<span class="count">{len(text)} / {limit}</span>'


def section(locale: str, prefix: str, heading: str) -> str:
    folder = STORE / "listing" / locale
    title = read(folder / "title.txt")
    short = read(folder / "short_description.txt")
    full = read(folder / "full_description.txt")
    shots = sorted((STORE / "screenshots").glob(f"{prefix}_*.jpg"))
    images = "\n".join(f'<img src="{s.as_uri()}" alt="{html.escape(s.name)}">' for s in shots)
    return f"""
<section class="listing">
  <h2>{html.escape(heading)}</h2>
  <div class="head">
    <img src="{(STORE / 'icon_512.png').as_uri()}" alt="icon">
    <div><div class="title">{html.escape(title)} {count(title, LIMITS['title.txt'])}</div>
      <p class="short">{html.escape(short)} {count(short, LIMITS['short_description.txt'])}</p></div>
  </div>
  <h3>Full description {count(full, LIMITS['full_description.txt'])}</h3>
  <div class="full">{html.escape(full)}</div>
  <div class="shots">{images}</div>
</section>"""


def build() -> int:
    weasyprint = shutil.which("weasyprint")
    if weasyprint is None:
        print("build_store_pdf: WeasyPrint is not installed (brew install weasyprint)", file=sys.stderr)
        return 2
    for locale in LOCALES:
        for name, limit in LIMITS.items():
            text = read(STORE / "listing" / locale / name)
            if not text.strip() or len(text) > limit:
                print(f"build_store_pdf: {locale}/{name} is {len(text)} characters (limit {limit})", file=sys.stderr)
                return 1
    sections = "\n".join(section(locale, *info) for locale, info in LOCALES.items())
    page = f"""<!DOCTYPE html>
<html lang="en"><head><meta charset="utf-8"><title>Dungeon Delver — store page draft</title>
<style>{CSS % {"font": FONT.as_uri()}}</style></head><body>
<h1>Dungeon Delver</h1>
<p class="note">Google Play store page draft · package com.rafi.dungeondelver · version 1.0.0 (1) ·
languages en-US, ru-RU, kk. Art and screenshots are made from the game by tools/capture_store.gd;
texts are in docs/store/listing. Character counts are shown against Play's limits.</p>
<div class="art">
  <figure><img class="icon" src="{(STORE / 'icon_512.png').as_uri()}" alt="icon">
    <figcaption>App icon, 512 × 512</figcaption></figure>
  <figure><img class="graphic" src="{(STORE / 'feature_graphic.png').as_uri()}" alt="feature graphic">
    <figcaption>Feature graphic, 1024 × 500</figcaption></figure>
</div>
{sections}
</body></html>"""
    with tempfile.TemporaryDirectory() as tmp:
        source = Path(tmp) / "store_page.html"
        source.write_text(page, encoding="utf-8")
        result = subprocess.run([weasyprint, str(source), str(OUT)], capture_output=True, text=True)
    if result.returncode != 0:
        print(result.stderr, file=sys.stderr)
        return result.returncode
    if result.stderr.strip():
        print(result.stderr.strip(), file=sys.stderr)
    print(f"build_store_pdf: {OUT.relative_to(ROOT)} ({OUT.stat().st_size // 1024} KB)")
    return 0


if __name__ == "__main__":
    sys.exit(build())
