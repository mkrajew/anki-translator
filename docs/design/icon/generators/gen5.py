import os, re
OUT=os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "concepts")
SQ='rx="230"'
FONT = 'font-family="-apple-system, \'SF Pro Rounded\', \'Hiragino Sans\', system-ui, sans-serif" font-weight="700" text-anchor="middle" dominant-baseline="central"'
def T(x, y, size, ch, fill, extra=""): return f'<text x="{x}" y="{y}" font-size="{size}" fill="{fill}" {FONT}{extra}>{ch}</text>'
def grad(id, a, b, x2="0", y2="1", x1="0", y1="0"): return f'<linearGradient id="{id}" x1="{x1}" y1="{y1}" x2="{x2}" y2="{y2}"><stop offset="0" stop-color="{a}"/><stop offset="1" stop-color="{b}"/></linearGradient>'
def rg(id, c, op): return f'<radialGradient id="{id}"><stop offset="0" stop-color="{c}" stop-opacity="{op}"/><stop offset="1" stop-color="{c}" stop-opacity="0"/></radialGradient>'
def ds(id, color, op, dx=0, dy=24, sd=26): return f'<filter id="{id}" filterUnits="userSpaceOnUse" x="0" y="0" width="1024" height="1024"><feDropShadow dx="{dx}" dy="{dy}" stdDeviation="{sd}" flood-color="{color}" flood-opacity="{op}"/></filter>'
def blur(id, sd): return f'<filter id="{id}" filterUnits="userSpaceOnUse" x="0" y="0" width="1024" height="1024"><feGaussianBlur stdDeviation="{sd}"/></filter>'
def rim(id, c="#FFFFFF", top="0.95", bot="0.15"): return f'<linearGradient id="{id}" x1="0" y1="0" x2="0.4" y2="1"><stop offset="0" stop-color="{c}" stop-opacity="{top}"/><stop offset="1" stop-color="{c}" stop-opacity="{bot}"/></linearGradient>'
BACK='rotate(-8 450 400)'; FRONT='rotate(4 574 614)'
BR='<rect x="200" y="230" width="500" height="340" rx="68"'
FR='<rect x="324" y="444" width="500" height="340" rx="68"'

def sheet(fname, title, eyebrow, h1, sub, variants):
    tiles=''.join(f'''<div style="flex: 1; display: flex; flex-direction: column; align-items: center; gap: 14px">
<svg viewBox="0 0 1024 1024" width="300" height="300" role="img" aria-label="{aria}" style="filter: drop-shadow(0 18px 30px rgba(20, 30, 80, 0.22))">{svg}</svg>
<div style="text-align: center"><div style="font-size: 17px; font-weight: 600">{name}</div><div style="font-size: 14px; line-height: 1.4; color: #6E6E73; margin-top: 2px">{desc}</div></div>
</div>''' for name,desc,svg,aria in variants)
    html=f'''<!doctype html>
<html lang="pl">
<head>
<meta charset="utf-8">
<title>{title}</title>
<script src="./support.js"></script>
</head>
<body>
<x-dc>
<helmet>
<style>
body{{margin:0}}
a{{color:#0064D2}}a:hover{{color:#004A9C}}
</style>
</helmet>
<div style="width: 1100px; height: 620px; box-sizing: border-box; padding: 44px 48px; display: flex; flex-direction: column; gap: 28px; background: #F5F5F7; font-family: -apple-system, 'SF Pro Text', Inter, system-ui, sans-serif; color: #1D1D1F">
<div style="display: flex; flex-direction: column; gap: 6px">
<div style="font-size: 13px; font-weight: 600; letter-spacing: 0.08em; text-transform: uppercase; color: #6E6E73">{eyebrow}</div>
<h1 style="margin: 0; font-size: 36px; font-weight: 700; letter-spacing: -0.02em">{h1}</h1>
<p style="margin: 0; font-size: 16px; line-height: 1.45; color: #3A3A3C">{sub}</p>
</div>
<div style="display: flex; gap: 48px">
{tiles}
</div>
</div>
</x-dc>
<script type="text/x-dc" data-dc-script data-props='{{"$preview":{{"width":1100,"height":620}}}}'>
class Component extends DCLogic {{
renderVals() {{
return {{}};
}}
}}
</script>
</body>
</html>
'''
    open(f"{OUT}/{fname}","w").write(html)

# ===== Szron =====
def szron(p, bg1, bg2, k1, k2, kch, over, letter, rimc, shadowc, shadowop):
    defs = (f'<clipPath id="{p}c"><rect x="324" y="444" width="500" height="340" rx="68" transform="{FRONT}"/></clipPath>'
            + grad(f"{p}g", bg1, bg2) + grad(f"{p}k", k1, k2, "1", "1") + blur(f"{p}fb", 28) + blur(f"{p}fs", 30) + rim(f"{p}r", rimc))
    backg = f'<g transform="{BACK}">{BR} fill="url(#{p}k)"/>{T(330,330,110,"文",kch)}</g>'
    return f'''<defs>{defs}</defs>
<rect width="1024" height="1024" {SQ} fill="url(#{p}g)"/>
{backg}
<g transform="translate(0 30)" opacity="{shadowop}"><g transform="{FRONT}">{FR} fill="{shadowc}" filter="url(#{p}fs)"/></g></g>
<g clip-path="url(#{p}c)"><g filter="url(#{p}fb)">{backg}</g><rect width="1024" height="1024" fill="#FFFFFF" fill-opacity="{over}"/></g>
<g transform="{FRONT}">{FR} fill="none" stroke="url(#{p}r)" stroke-width="6"/>{T(574,622,230,"A",letter)}</g>'''
sheet("SzronV.dc.html","Szron — warianty kolorów","Rozwinięcie · Szron","Szron — nowe palety",
 "Ten sam układ: matowa szklana fiszka ze słowem nad kolorową kartą z tłumaczeniem. Zmieniam tylko kolory.",
 [("Błękit i cytryna","świeży, jasny, mocny kontrast",szron("a","#4DB8FF","#1C6EEA","#FFEB80","#FFBA2A","#A35F00","0.26","#FFFFFF","#FFFFFF","#06307A","0.35"),"Ikona Szron: niebieskie tło, żółta karta, matowa szklana karta z A"),
  ("Jasny","biało-niebieski, lekki jak nowe ikony Apple",szron("b","#F6F8FF","#D6E0FF","#5BAEFF","#1E5FE6","#FFFFFF","0.5","#1E4FD6","#FFFFFF","#3050B0","0.3"),"Ikona Szron: jasne tło, niebieska karta, matowa szklana karta z niebieskim A"),
  ("Fiolet i róż","ciepły, wyrazisty, mniej „bankowy”",szron("c","#9384FF","#4E33D8","#FFA3D4","#FF4F93","#FFFFFF","0.24","#FFFFFF","#FFFFFF","#22106E","0.35"),"Ikona Szron: fioletowe tło, różowa karta, matowa szklana karta z A")])

# ===== Talia jaśniej (Noc) =====
def noc(p, bg1, bg2, glowc, glowop, backop, rimc, backch, f1, f2, letter, shc, shop):
    defs = (grad(f"{p}g", bg1, bg2) + rg(f"{p}l", glowc, glowop) + grad(f"{p}f", f1, f2) + rim(f"{p}r", rimc, "0.9", "0.15") + ds(f"{p}s", shc, shop, 0, 20, 40))
    return f'''<defs>{defs}</defs>
<rect width="1024" height="1024" {SQ} fill="url(#{p}g)"/><ellipse cx="560" cy="580" rx="380" ry="280" fill="url(#{p}l)"/>
<g transform="{BACK}">{BR} fill="#FFFFFF" fill-opacity="{backop}" stroke="url(#{p}r)" stroke-width="6"/>{T(330,330,110,"文",backch)}</g>
<g transform="{FRONT}" filter="url(#{p}s)">{FR} fill="url(#{p}f)"/>{T(574,622,230,"A",letter)}</g>
<g transform="{FRONT}">{FR} fill="none" stroke="#FFFFFF" stroke-opacity="0.4" stroke-width="4"/></g>'''
sheet("NocV.dc.html","Talia — jaśniejsze warianty","Rozwinięcie · Talia nocą","Talia — jaśniej",
 "Szklana karta z tyłu i świecąca fiszka z przodu zostają; tło jest jaśniejsze i bardziej kolorowe.",
 [("Indygo","świecąca błękitna karta na indygo",noc("d","#5D66FF","#2A2BB2","#9FC2FF","0.5","0.14","#D6E2FF","#E3EAFF","#4FCBFF","#1F78FF","#FFFFFF","#38A8FF","0.75"),"Ikona Talia: indygo tło, szklana karta z 文, świecąca niebieska karta z A"),
  ("Błękit","biała karta z poświatą na mocnym błękicie",noc("e","#45A0FF","#1A47CC","#FFFFFF","0.3","0.18","#FFFFFF","#FFFFFF","#FFFFFF","#DCEAFF","#1E5FE0","#0A2A80","0.45"),"Ikona Talia: niebieskie tło, szklana karta z 文, biała karta z niebieskim A"),
  ("Granat jaśniej","jak „nocą”, ale o dwa tony jaśniej",noc("f","#3A4D96","#1D2659","#2E7BFF","0.6","0.14","#9CCBFF","#B5D6FF","#4C9BFF","#1F55E0","#FFFFFF","#2E7BFF","0.7"),"Ikona Talia: granatowe tło, szklana karta z 文, świecąca niebieska karta z A")])

# ===== Stos jaśniej =====
def card(Y, fill, edge, inner=""):
    return (f'<g transform="translate(512 {Y+24}) scale(1 0.58) rotate(-45)"><rect x="-230" y="-150" width="460" height="300" rx="56" fill="{edge}"/></g>'
            f'<g transform="translate(512 {Y}) scale(1 0.58) rotate(-45)"><rect x="-230" y="-150" width="460" height="300" rx="56" fill="{fill}"/>{inner}</g>')
def stos(p, bg1, bg2, a1, a2, ae, b1, b2, be, ce, letter, shc, shop):
    defs = (grad(f"{p}g", bg1, bg2) + grad(f"{p}1", a1, a2) + grad(f"{p}2", b1, b2) + grad(f"{p}3", "#FFFFFF", "#E6ECFF") + blur(f"{p}b", 34))
    return f'''<defs>{defs}</defs>
<rect width="1024" height="1024" {SQ} fill="url(#{p}g)"/>
<g transform="translate(512 512) scale(1.28) translate(-512 -522)">
<g transform="translate(0 70)" opacity="{shop}" filter="url(#{p}b)"><g transform="translate(512 636) scale(1 0.58) rotate(-45)"><rect x="-230" y="-150" width="460" height="300" rx="56" fill="{shc}"/></g></g>
{card(612, f"url(#{p}1)", ae)}{card(512, f"url(#{p}2)", be)}{card(412, f"url(#{p}3)", ce, T(0,8,210,"A",letter))}
</g>'''
sheet("StosV.dc.html","Stos — jaśniejsze warianty","Rozwinięcie · Stos","Stos — jaśniej",
 "Trzy fiszki w perspektywie, każda w innym kolorze — każda to inny język. Jasne tła zamiast nocnego.",
 [("Jasny","biały, turkus i fiolet",stos("g","#F7F9FF","#D9E2FA","#3BE3C3","#17B39A","#0F8F7A","#9B7BFF","#6A45F0","#4A2FD0","#B3C0E6","#2B54E8","#2A3F9E","0.35"),"Ikona Stos: jasne tło, turkusowa, fioletowa i biała fiszka z A"),
  ("Niebo","błękit, żółć i róż — najbardziej radosny",stos("h","#70CBFF","#2A78EE","#FFD860","#FFB52A","#D98A10","#FF94BD","#FF5A92","#D63A72","#B5C8EE","#2A78EE","#0A2E80","0.4"),"Ikona Stos: błękitne tło, żółta, różowa i biała fiszka z A"),
  ("Fiolet","fiolet, mięta i bursztyn",stos("i","#A592FF","#5E42E4","#45E6C8","#17B39A","#0F8F7A","#FFCB62","#FFA62A","#D98410","#C2B8F0","#5E42E4","#22106E","0.4"),"Ikona Stos: fioletowe tło, miętowa, bursztynowa i biała fiszka z A")])

# ===== Fiszka mówi — więcej się dzieje =====
BUB="M292 290 H732 Q812 290 812 370 V610 Q812 690 732 690 H450 L262 822 L336 690 H292 Q212 690 212 610 V370 Q212 290 292 290 Z"
def mbase(p):
    return grad(f"{p}g", "#36BEFF", "#0A55DA") + grad(f"{p}w", "#FFFFFF", "#E3EDFF") + ds(f"{p}s", "#00256E", "0.35", 0, 24, 28) + rim(f"{p}r")
def bubble(p, tf):
    return f'<path d="{BUB}" transform="{tf}" fill="url(#{p}w)" stroke="url(#{p}w)" stroke-width="16" stroke-linejoin="round" filter="url(#{p}s)"/>'
def m_talia(p):
    return f'''<defs>{mbase(p)}</defs>
<rect width="1024" height="1024" {SQ} fill="url(#{p}g)"/>
<rect x="190" y="190" width="520" height="340" rx="70" transform="rotate(-12 450 360)" fill="#FFFFFF" fill-opacity="0.18" stroke="url(#{p}r)" stroke-width="6"/>
<rect x="240" y="260" width="520" height="340" rx="70" transform="rotate(-5 500 430)" fill="#FFFFFF" fill-opacity="0.26" stroke="url(#{p}r)" stroke-width="6"/>
{bubble(p, "translate(150 170) scale(0.78)")}
{T(470,555,200,"A","#0A63E0")}{T(650,590,100,"文","#8AAEE8")}'''
def m_rozmowa(p):
    return f'''<defs>{mbase(p)}</defs>
<rect width="1024" height="1024" {SQ} fill="url(#{p}g)"/>
<path d="{BUB}" transform="translate(940 60) scale(-0.62 0.62)" fill="#FFFFFF" fill-opacity="0.26" stroke="url(#{p}r)" stroke-width="10" stroke-linejoin="round"/>
{T(640,330,120,"文","#FFFFFF")}
{bubble(p, "translate(110 210) scale(0.78)")}
{T(509,592,210,"A","#0A63E0")}'''
def m_odznaka(p):
    return f'''<defs>{mbase(p)}{grad(f"{p}o","#FFB347","#FF5F3D")}</defs>
<rect width="1024" height="1024" {SQ} fill="url(#{p}g)"/>
{bubble(p, "translate(60 110) scale(0.86)")}
{T(500,535,250,"A","#0A63E0")}
<circle cx="752" cy="340" r="130" fill="url(#{p}o)" stroke="#FFFFFF" stroke-width="16" filter="url(#{p}s)"/>
{T(752,342,130,"文","#FFFFFF")}'''
sheet("MowiV.dc.html","Fiszka mówi — więcej treści","Rozwinięcie · Fiszka mówi","Fiszka mówi — więcej się dzieje",
 "Ta sama fiszka-dymek, ale z drugim planem: talią pod spodem, odpowiedzią albo kolorową odznaką z tłumaczeniem.",
 [("Na talii","dymek leży na szklanych fiszkach",m_talia("j"),"Ikona: biały dymek z A i 文 na dwóch szklanych fiszkach, niebieskie tło"),
  ("Rozmowa","słowo i odpowiedź w drugim, szklanym dymku",m_rozmowa("k"),"Ikona: biały dymek z A przed szklanym dymkiem z 文, niebieskie tło"),
  ("Z odznaką","tłumaczenie jak pomarańczowa odznaka",m_odznaka("l"),"Ikona: biały dymek z A i pomarańczowa okrągła odznaka z 文, niebieskie tło")])

if __name__ == "__main__": os.makedirs(os.path.join(os.path.dirname(os.path.abspath(__file__)), "_check", "check5"), exist_ok=True)
for n in ["SzronV","NocV","StosV","MowiV"]:
    s=open(f"{OUT}/{n}.dc.html").read()
    for i,v in enumerate(re.findall(r'<svg.*?</svg>',s,re.S)):
        v=v.replace('<svg ','<svg xmlns="http://www.w3.org/2000/svg" ',1); v=re.sub(r' style="[^"]*"','',v,count=1)
        open(os.path.dirname(os.path.abspath(__file__)) + f"/_check/check5/{n}_{i}.svg","w").write(v)
