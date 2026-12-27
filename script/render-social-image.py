#!/usr/bin/env python3
"""Rebuild the 1200×630 share card from the checked-in mascot and web fonts."""

import base64
from pathlib import Path
import subprocess

from fontTools.pens.svgPathPen import SVGPathPen
from fontTools.ttLib import TTFont


ASSETS = Path(__file__).resolve().parents[1] / "app" / "assets"
IMAGES = ASSETS / "images"
FONTS = ASSETS / "fonts"


def centered_text(font, text, size, baseline, color):
    """Outline the exact self-hosted font so rendering needs no font installation."""
    glyphs = font.getGlyphSet()
    cmap = font.getBestCmap()
    scale = size / font["head"].unitsPerEm
    paths = []
    advance = 0
    for character in text:
        glyph = glyphs[cmap[ord(character)]]
        pen = SVGPathPen(glyphs)
        glyph.draw(pen)
        if commands := pen.getCommands():
            paths.append(f'<path d="{commands}" transform="translate({advance} 0)"/>')
        advance += glyph.width
    left = 600 - advance * scale / 2
    return (
        f'<g fill="{color}" transform="translate({left:.4f} {baseline}) scale({scale} {-scale})">'
        + "".join(paths)
        + "</g>"
    )


def main():
    oxanium = TTFont(FONTS / "oxanium-latin-700-normal.woff2")
    comic_neue = TTFont(FONTS / "comic-neue-latin-700-normal.woff2")
    fox = base64.b64encode((IMAGES / "we-beat-games-logo-transparent.png").read_bytes()).decode("ascii")
    title = centered_text(oxanium, "We Beat Games", 76, 412, "#fff9ee")
    slogan_top = centered_text(comic_neue, "What if beating video games", 34, 477, "#24113d")
    slogan_bottom = centered_text(comic_neue, "was a game itself?", 34, 515, "#24113d")
    domain = centered_text(oxanium, "WEBEAT.GAMES", 19, 583, "#e1caff")

    # Keep the mascot and text in the center square so they also survive square crops.
    # The nested SVG crops only the original artwork's transparent padding.
    svg = f"""<svg xmlns="http://www.w3.org/2000/svg" width="1200" height="630" viewBox="0 0 1200 630">
      <defs>
        <radialGradient id="background" cx="50%" cy="28%" r="79%">
          <stop stop-color="#6b3bab"/>
          <stop offset=".50" stop-color="#512691"/>
          <stop offset="1" stop-color="#30184f"/>
        </radialGradient>
        <pattern id="dots" width="32" height="32" patternUnits="userSpaceOnUse">
          <circle cx="16" cy="16" r="1.25" fill="#e1caff" opacity=".20"/>
        </pattern>
        <path id="spark" d="M0 -12h4v8h8v4H4v8H0V0h-8v-4h8z"/>
        <path id="bubble" d="M382 440h436a24 24 0 0 1 24 24v54a24 24 0 0 1-24 24h-26l7 16-28-16H382a24 24 0 0 1-24-24v-54a24 24 0 0 1 24-24z"/>
      </defs>
      <rect width="1200" height="630" fill="url(#background)"/>
      <rect x="34" y="30" width="1132" height="570" rx="27" fill="url(#dots)" opacity=".34"/>
      <rect x="34" y="30" width="1132" height="570" rx="27" fill="none" stroke="#d7baff" stroke-opacity=".29" stroke-width="2"/>
      <g fill="none" stroke="#d0a6ff" stroke-width="1.5" opacity=".31">
        <path d="M34 174h116l49-49h106M34 489h97l46 46h101M1166 143h-116l-49 49H900M1166 478h-101l-49-49H912"/>
        <circle cx="600" cy="199" r="158"/>
        <circle cx="600" cy="199" r="181" stroke-dasharray="2 8"/>
      </g>
      <g fill="#e8cfff" opacity=".65">
        <circle cx="305" cy="125" r="4"/>
        <circle cx="278" cy="535" r="4"/>
        <circle cx="900" cy="192" r="4"/>
        <circle cx="912" cy="429" r="4"/>
      </g>
      <use href="#spark" transform="translate(397 151)" fill="#ffb16b"/>
      <use href="#spark" transform="translate(812 248) scale(.8)" fill="#ffd7a3"/>
      <svg x="466" y="44" width="268" height="291" viewBox="209 151 1009 1096">
        <image width="1408" height="1408" href="data:image/png;base64,{fox}"/>
      </svg>
      {title}
      <use href="#bubble" fill="#26123d" transform="translate(0 5)" opacity=".55"/>
      <use href="#bubble" fill="#fff9ee" stroke="#24113d" stroke-width="3" stroke-linejoin="round"/>
      {slogan_top}
      {slogan_bottom}
      {domain}
    </svg>"""
    card = subprocess.run(["rsvg-convert"], input=svg.encode(), capture_output=True, check=True).stdout
    png = subprocess.run(
        ["magick", "png:-", "-strip", "-define", "png:compression-level=9", "png24:-"],
        input=card,
        capture_output=True,
        check=True,
    ).stdout
    (IMAGES / "we-beat-games-social.png").write_bytes(png)


if __name__ == "__main__":
    main()
