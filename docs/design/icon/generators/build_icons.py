"""Builds the three app icons (Icon Composer `.icon` bundles) from the chosen concepts.

| Icon        | Concept board -> variant                 |
|-------------|------------------------------------------|
| Stos.icon   | Stos3  -> "Szkło i cytryna"  (round 7)   |
| Talia.icon  | Talia2 -> "Błękit z cytryną" (round 6)   |
| Fiszka.icon | Mowi3  -> "Cytrynowa talia"  (round 7)   |

Each bundle: icon.json (background gradient + groups) and flat SVG layers in Assets/.
Liquid Glass (specular, shadows, dark/tinted variants) is added by the system, so layers
carry no hand-made shadows or blur. Letters are outlines (no fonts): see glyph.swift.

Usage: python3 build_icons.py [output-dir]   (default: AnkiTranslator/AnkiTranslator/AppIcons)
"""
import json, os, shutil, sys

HERE = os.path.dirname(os.path.abspath(__file__))
DEFAULT_OUT = os.path.normpath(os.path.join(HERE, "..", "..", "..", "..", "AnkiTranslator", "AnkiTranslator", "AppIcons"))

# Glyph outlines from glyph.swift (`glyph A 0 0 100`, `glyph wen 0 0 100`): centred at 0,0, ~100 units tall.
GLYPH = {
    "A": "M47.1 36.4C49.3 41.2 47.3 46.8 42.6 49.1C37.8 51.3 32.2 49.3 29.9 44.6L21.1 26.0L-21.1 26.0L-29.9 44.6C-32.2 49.3 -37.8 51.3 -42.6 49.1C-47.3 46.8 -49.3 41.2 -47.1 36.4L-8.6 -44.6L8.6 -44.6ZM-12.1 7.0L12.1 7.0L0.0 -18.4Z",
    "wen": "M27.1 -17.1C29.9 -16.0 31.2 -12.8 30.1 -9.9C25.2 2.1 18.5 12.5 9.8 21.3C20.1 29.5 32.0 35.6 45.6 39.7C48.5 40.6 50.1 43.7 49.3 46.6C48.4 49.5 45.3 51.1 42.4 50.3C26.8 45.5 13.2 38.4 1.6 28.8C-9.9 38.2 -23.9 45.3 -40.4 50.3C-43.3 51.1 -46.4 49.5 -47.3 46.6C-48.1 43.7 -46.5 40.6 -43.6 39.7C-29.0 35.4 -16.7 29.3 -6.7 21.4C-15.4 12.7 -22.8 2.4 -28.9 -9.5C-30.3 -12.2 -29.2 -15.5 -26.5 -16.9C-23.8 -18.3 -20.5 -17.2 -19.1 -14.5C-13.5 -3.5 -6.6 6.1 1.5 14.0C9.4 6.1 15.5 -3.3 19.9 -14.1C21.0 -16.9 24.2 -18.2 27.1 -17.1ZM48.5 -23.5C48.5 -20.5 46.0 -18.0 43.0 -18.0L-43.0 -18.0C-46.0 -18.0 -48.5 -20.5 -48.5 -23.5C-48.5 -26.5 -46.0 -29.0 -43.0 -29.0L43.0 -29.0C46.0 -29.0 48.5 -26.5 48.5 -23.5ZM5.4 -48.0L7.4 -37.0C8.0 -34.0 6.0 -31.1 3.0 -30.6C-0.0 -30.0 -2.9 -32.0 -3.4 -35.0L-5.4 -46.0C-6.0 -49.0 -4.0 -51.9 -1.0 -52.4C2.0 -53.0 4.9 -51.0 5.4 -48.0Z",
}
# Visual size of the concept's <text>: cap height of A ~0.70 em, 文 ~0.84 em.
GSCALE = {"A": 0.70, "wen": 0.84}


def glyph(name, cx, cy, font_size, fill, dy=0.0):
    s = font_size * GSCALE[name] / 100
    return f'<path transform="translate({cx} {cy + dy}) scale({s:.4f})" d="{GLYPH[name]}" fill="{fill}"/>'


def svg(body, defs=""):
    d = f"<defs>{defs}</defs>" if defs else ""
    return f'<svg xmlns="http://www.w3.org/2000/svg" width="1024" height="1024" viewBox="0 0 1024 1024">{d}{body}</svg>\n'


def lin(id, a, b, x2="0", y2="1"):
    return (f'<linearGradient id="{id}" x1="0" y1="0" x2="{x2}" y2="{y2}">'
            f'<stop offset="0" stop-color="{a}"/><stop offset="1" stop-color="{b}"/></linearGradient>')


def rgb(hexc, alpha=1.0):
    h = hexc.lstrip("#")
    r, g, b = (int(h[i:i + 2], 16) / 255 for i in (0, 2, 4))
    return f"srgb:{r:.5f},{g:.5f},{b:.5f},{alpha:.5f}"


def layer(name, glass=True, dark=None):
    """dark: colour for the dark appearance (Icon Composer tints the layer with it)."""
    l = {"name": name, "image-name": f"{name}.svg"}
    if not glass:
        l["glass"] = False
    if dark:
        l["fill-specializations"] = [{"appearance": "dark", "value": {"solid": rgb(dark)}}]
    return l


def group(name, layers, shadow=0.5, translucency=None):
    """layers: names or layer() dicts, top first. translucency None = opaque."""
    g = {"name": name, "layers": [layer(l) if isinstance(l, str) else l for l in layers],
         "shadow": {"kind": "neutral", "opacity": shadow},
         "translucency": {"enabled": translucency is not None, "value": translucency or 0.5}}
    return g


def write_icon(out, name, bg, groups, assets):
    path = os.path.join(out, f"{name}.icon")
    if os.path.exists(path):
        shutil.rmtree(path)
    os.makedirs(os.path.join(path, "Assets"))
    for n, content in assets.items():
        with open(os.path.join(path, "Assets", f"{n}.svg"), "w") as f:
            f.write(content)
    doc = {"fill": {"linear-gradient": [rgb(bg[0]), rgb(bg[1])]},
           "groups": groups,  # first group is drawn on top
           "supported-platforms": {"squares": "shared"}}
    with open(os.path.join(path, "icon.json"), "w") as f:
        json.dump(doc, f, indent=2, ensure_ascii=False)
        f.write("\n")
    return path


# ---------- Stos: isometric stack (glass, lemon, white card with A + 文) ----------
STACK = "translate(512 512) scale(1.4) translate(-512 -522)"
ISO = "scale(1 0.58) rotate(-45)"
CARD = '<rect x="-230" y="-150" width="460" height="300" rx="56" fill="{f}"{extra}/>'


def iso_card(y, fill, edge, inner="", defs="", extra=""):
    body = (f'<g transform="{STACK}">'
            f'<g transform="translate(512 {y + 24}) {ISO}">{CARD.format(f=edge, extra=extra)}</g>'
            f'<g transform="translate(512 {y}) {ISO}">{CARD.format(f=fill, extra=extra)}{inner}</g></g>')
    return svg(body, defs)


def stos(out):
    on_top = lambda g: svg(f'<g transform="{STACK}"><g transform="translate(512 412) {ISO}">' + g + "</g></g>")
    assets = {
        "glyph-a": on_top(glyph("A", -80, 8, 200, "#1E5FE0")),
        "glyph-wen": on_top(glyph("wen", 115, 22, 120, "#8AAEE8")),
        "top": iso_card(412, "url(#t)", "#B5C8EE", defs=lin("t", "#FFFFFF", "#E6EEFF")),
        "lemon": iso_card(512, "#FFDD6E", "#E0A520"),
        "glass": iso_card(612, "#FFFFFF", "#FFFFFF", extra=' fill-opacity="0.45"'),
    }
    groups = [group("Top", [layer("glyph-a", False), layer("glyph-wen", False), "top"]),
              group("Lemon", ["lemon"]), group("Glass", ["glass"], translucency=0.5)]
    return write_icon(out, "Stos", ("#4DB8FF", "#1C6EEA"), groups, assets)


# ---------- Talia: lemon card with 文 behind, white card with A in front ----------
ENL = "translate(512 512) scale(1.1) translate(-512 -512)"


def talia(out):
    back = svg(f'<g transform="{ENL}"><g transform="rotate(-8 450 400)">'
               '<rect x="200" y="230" width="500" height="340" rx="68" fill="url(#k)"/></g></g>',
               lin("k", "#FFEB80", "#FFBA2A", "1", "1"))
    back_glyph = svg(f'<g transform="{ENL}"><g transform="rotate(-8 450 400)">'
                     + glyph("wen", 330, 330, 110, "#A35F00") + "</g></g>")
    front = svg(f'<g transform="{ENL}"><g transform="rotate(4 574 614)">'
                '<rect x="324" y="444" width="500" height="340" rx="68" fill="url(#f)"/></g></g>',
                lin("f", "#FFFFFF", "#DCEAFF"))
    front_glyph = svg(f'<g transform="{ENL}"><g transform="rotate(4 574 614)">'
                      + glyph("A", 574, 622, 230, "#1E5FE0") + "</g></g>")
    assets = {"front-glyph": front_glyph, "front": front, "back-glyph": back_glyph, "back": back}
    groups = [group("Front", [layer("front-glyph", False, "#FFFFFF"), "front"], shadow=0.6),
              group("Back", [layer("back-glyph", False), "back"])]
    return write_icon(out, "Talia", ("#45A0FF", "#1A47CC"), groups, assets)


# ---------- Fiszka: speech bubble with A + 文 on a lemon card and a glass card ----------
FENL = "translate(538 529) scale(1.1) translate(-512 -512)"
BUB = "M292 290 H732 Q812 290 812 370 V610 Q812 690 732 690 H450 L262 822 L336 690 H292 Q212 690 212 610 V370 Q212 290 292 290 Z"


def fiszka(out):
    glass = svg(f'<g transform="{FENL}"><rect x="190" y="190" width="520" height="340" rx="70" '
                'transform="rotate(-12 450 360)" fill="#FFFFFF" fill-opacity="0.45"/></g>')
    lemon = svg(f'<g transform="{FENL}"><rect x="240" y="260" width="520" height="340" rx="70" '
                'transform="rotate(-5 500 430)" fill="#FFCF4A"/></g>')
    bubble = svg(f'<g transform="{FENL}"><path d="{BUB}" transform="translate(150 170) scale(0.78)" '
                 'fill="url(#w)" stroke="url(#w)" stroke-width="16" stroke-linejoin="round"/></g>',
                 lin("w", "#FFFFFF", "#E3EDFF"))
    assets = {"glyph-a": svg(f'<g transform="{FENL}">' + glyph("A", 470, 555, 200, "#0A63E0") + "</g>"),
              "glyph-wen": svg(f'<g transform="{FENL}">' + glyph("wen", 650, 590, 100, "#8AAEE8") + "</g>"),
              "bubble": bubble, "lemon": lemon, "glass": glass}
    groups = [group("Bubble", [layer("glyph-a", False, "#FFFFFF"), layer("glyph-wen", False, "#CFE0FF"), "bubble"], shadow=0.6),
              group("Lemon", ["lemon"]), group("Glass", ["glass"], translucency=0.5)]
    return write_icon(out, "Fiszka", ("#36BEFF", "#0A55DA"), groups, assets)


if __name__ == "__main__":
    out = sys.argv[1] if len(sys.argv) > 1 else DEFAULT_OUT
    for build in (stos, talia, fiszka):
        print(build(out))
