import os
OUT=os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "concepts")
SQ='rx="230"'
def page(title, eyebrow, name, desc, plus, minus, hero, aria, shadow, light, dark, tinted):
    def tile(bg, svg, label, lc):
        return f'''<div style="flex: 1; height: 124px; border-radius: 16px; background: {bg}; display: flex; flex-direction: column; align-items: center; justify-content: center; gap: 10px">
<svg viewBox="0 0 1024 1024" width="68" height="68" aria-hidden="true">{svg}</svg>
<div style="font-size: 12px; color: {lc}">{label}</div>
</div>'''
    return f'''<!doctype html>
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
<div style="width: 960px; height: 560px; box-sizing: border-box; padding: 48px; display: flex; gap: 48px; align-items: center; background: #F5F5F7; font-family: -apple-system, 'SF Pro Text', Inter, system-ui, sans-serif; color: #1D1D1F">
<svg viewBox="0 0 1024 1024" width="464" height="464" role="img" aria-label="{aria}" style="flex: none; filter: drop-shadow(0 24px 40px {shadow})">
{hero}
</svg>
<div style="flex: 1; min-width: 0; display: flex; flex-direction: column; gap: 18px">
<div style="font-size: 13px; font-weight: 600; letter-spacing: 0.08em; text-transform: uppercase; color: #6E6E73">{eyebrow}</div>
<h1 style="margin: -10px 0 0; font-size: 44px; font-weight: 700; letter-spacing: -0.02em">{name}</h1>
<p style="margin: 0; font-size: 16px; line-height: 1.45; color: #3A3A3C">{desc}</p>
<div style="display: flex; flex-direction: column; gap: 6px; font-size: 14px; line-height: 1.4; color: #3A3A3C">
<div><strong style="color: #1E7F3C">+</strong> {plus}</div>
<div><strong style="color: #B4361F">−</strong> {minus}</div>
</div>
<div style="display: flex; gap: 12px; margin-top: 6px">
{tile("#FFFFFF", light, "Jasna", "#3C3C43")}
{tile("#1C1C1E", dark, "Ciemna", "#C7C7CC")}
{tile("#3A3A3C", tinted, "Przyciemniana", "#E5E5EA")}
</div>
</div>
</div>
</x-dc>
<script type="text/x-dc" data-dc-script data-props='{{"$preview":{{"width":960,"height":560}}}}'>
class Component extends DCLogic {{
renderVals() {{
return {{}};
}}
}}
</script>
</body>
</html>
'''
def grad(id, a, b, x2="0", y2="1", x1="0", y1="0"):
    return f'<linearGradient id="{id}" x1="{x1}" y1="{y1}" x2="{x2}" y2="{y2}"><stop offset="0" stop-color="{a}"/><stop offset="1" stop-color="{b}"/></linearGradient>'
def shadow(id, color, op, dx=0, dy=24, sd=26):
    return f'<filter id="{id}" filterUnits="userSpaceOnUse" x="0" y="0" width="1024" height="1024"><feDropShadow dx="{dx}" dy="{dy}" stdDeviation="{sd}" flood-color="{color}" flood-opacity="{op}"/></filter>'

# ---------- 5. Zagięcie ----------
def fold(p, under, front, flap, filt=True, extra_defs=""):
    f = f' filter="url(#{p}s)"' if filt else ''
    return f'''<defs><clipPath id="{p}c"><rect width="1024" height="1024" {SQ}/></clipPath>{extra_defs}</defs>
<g clip-path="url(#{p}c)">
<rect width="1024" height="1024" fill="{under}"/>
<polygon points="0,0 560,0 1024,464 1024,1024 0,1024" fill="{front}"/>
<polygon points="560,0 560,464 1024,464" fill="{flap}"{f}/>
</g>'''
z_hero = fold("za", "url(#zau)", "url(#zaf)", "url(#zap)", True,
    grad("zaf","#2A3A75","#121A3A") + grad("zap","#FFFFFF","#DCE2F2","1","1") + grad("zau","#FFD85E","#FFAE1F","0","1","1","0") + shadow("zas","#000000","0.45",-10,24,26))
z_light = fold("zb", "#FFC23D", "#1E2A55", "#FFFFFF", False)
z_dark = fold("zd", "#FFC23D", "#0D1222", "#3A4466", False)
z_tint = fold("zt", "#EDEDED", "#1F1F1F", "#8E8E8E", False)
open(f"{OUT}/Zagiecie.dc.html","w").write(page("Koncepcja 5 — Zagięcie","Koncepcja 5 · granat i żółć","Zagięcie",
 "Cała ikona to fiszka. Zagięty róg odsłania to, co pod spodem — tłumaczenie. Gest „podejrzyj odpowiedź”, bez liter i bez strzałek.",
 "czysta geometria, rozpoznawalna z daleka","abstrakcyjna — znaczenie trzeba raz załapać",
 z_hero,"Ikona: granatowa fiszka z zagiętym białym rogiem, spod którego widać żółtą warstwę","rgba(10, 20, 60, 0.3)",z_light,z_dark,z_tint))

# ---------- 6. Prawie równe ----------
W1="M262 460 C332 350 442 340 512 410 C582 480 692 470 762 360"
W2="M262 650 C332 540 442 530 512 600 C582 670 692 660 762 550"
def waves(p, bg, top, topop, bottom, filt=False, defs=""):
    f = f' filter="url(#{p}s)"' if filt else ''
    return f'''<defs>{defs}</defs><rect width="1024" height="1024" {SQ} fill="{bg}"/>
<g fill="none" stroke-width="110" stroke-linecap="round">
<path d="{W2}" stroke="{bottom}"{f}/>
<path d="{W1}" stroke="{top}" stroke-opacity="{topop}"/>
</g>'''
r_hero = waves("ra","url(#rab)","#FFFFFF","0.55","url(#raw)",True, grad("rab","#25D69D","#078F69") + f'<linearGradient id="raw" gradientUnits="userSpaceOnUse" x1="0" y1="480" x2="0" y2="720"><stop offset="0" stop-color="#FFFFFF"/><stop offset="1" stop-color="#E3FFF4"/></linearGradient>' + shadow("ras","#014D38","0.4",0,22,22))
r_light = waves("rb","#15B886","#FFFFFF","0.55","#FFFFFF")
r_dark = waves("rd","#0C1915","#35E0A3","0.45","#35E0A3")
r_tint = waves("rt","#1F1F1F","#EDEDED","0.4","#EDEDED")
open(f"{OUT}/Rownosc.dc.html","w").write(page("Koncepcja 6 — Prawie równe","Koncepcja 6 · szmaragdowa","Prawie równe",
 "Znak ≈: tłumaczenie nigdy nie jest idealnym „=”, tylko „prawie równe”. Górna fala szklana — słowo, dolna pełna — jego znaczenie.",
 "bystra idea, której nie używa żaden tłumacz","bez opisu można ją wziąć za ikonę matematyczną",
 r_hero,"Ikona: znak prawie równe z dwóch białych fal na szmaragdowym tle","rgba(0, 90, 60, 0.28)",r_light,r_dark,r_tint))

# ---------- 7. Soczewka ----------
LINES=[(380,200,700),(512,200,824),(644,200,620)]
def lens(p, bg, line, lineop, hot, glass, rim, filt=False, defs=""):
    ls=''.join(f'<line x1="{a}" y1="{y}" x2="{b}" y2="{y}"/>' for y,a,b in LINES)
    f = f' filter="url(#{p}s)"' if filt else ''
    return f'''<defs><clipPath id="{p}c"><circle cx="560" cy="500" r="224"/></clipPath>{defs}</defs>
<rect width="1024" height="1024" {SQ} fill="{bg}"/>
<g stroke="{line}" stroke-opacity="{lineop}" stroke-width="64" stroke-linecap="round">{ls}</g>
<circle cx="560" cy="500" r="230" fill="{glass}"{f}/>
<g clip-path="url(#{p}c)"><g transform="translate(560 500) scale(1.18) translate(-560 -500)" stroke="{hot}" stroke-width="64" stroke-linecap="round">{ls}</g></g>
<circle cx="560" cy="500" r="230" fill="none" stroke="{rim}" stroke-width="12"/>
<path d="M410 380 A190 190 0 0 1 520 300" fill="none" stroke="#FFFFFF" stroke-opacity="0.75" stroke-width="22" stroke-linecap="round"/>'''
k_hero = lens("ka","url(#kab)","#FFFFFF","0.32","url(#kah)","#FFFFFF","#FFFFFF",True, grad("kab","#149A8E","#0A5650") + '<linearGradient id="kah" gradientUnits="userSpaceOnUse" x1="0" y1="300" x2="0" y2="720"><stop offset="0" stop-color="#FFE27A"/><stop offset="1" stop-color="#FFB534"/></linearGradient>' + shadow("kas","#022E2A","0.45",0,26,30)).replace('fill="#FFFFFF" filter','fill="#FFFFFF" fill-opacity="0.14" filter').replace('stroke="#FFFFFF" stroke-width="12"','stroke="#FFFFFF" stroke-opacity="0.7" stroke-width="12"')
k_light = lens("kb","#11867C","#FFFFFF","0.32","#FFC94A","#FFFFFF","#FFFFFF").replace('fill="#FFFFFF"/>','fill="#FFFFFF" fill-opacity="0.14"/>',1)
k_dark = lens("kd","#0B1B1A","#2BC4B4","0.35","#FFC94A","#2BC4B4","#2BC4B4").replace('fill="#2BC4B4"/>','fill="#2BC4B4" fill-opacity="0.12"/>',1)
k_tint = lens("kt","#1F1F1F","#EDEDED","0.3","#EDEDED","#FFFFFF","#BDBDBD").replace('fill="#FFFFFF"/>','fill="#FFFFFF" fill-opacity="0.1"/>',1)
open(f"{OUT}/Soczewka.dc.html","w").write(page("Koncepcja 7 — Soczewka","Koncepcja 7 · morska","Soczewka",
 "Szklana soczewka nad linijkami tekstu: to, co pod nią, zmienia kolor — „tłumaczy się”. Naturalny pokaz efektu Liquid Glass z iOS.",
 "najbardziej „szklana”, świetnie zagra w Icon Composer","bez rączki, ale wciąż blisko ikony wyszukiwania",
 k_hero,"Ikona: szklane koło nad trzema liniami tekstu, linie pod szkłem są żółte, tło morskie","rgba(5, 60, 55, 0.3)",k_light,k_dark,k_tint))

# ---------- 8. Ogonek ----------
def ogonek(p, bg, letter, hook, filt=False, defs=""):
    f = f' filter="url(#{p}s)"' if filt else ''
    return f'''<defs>{defs}</defs><rect width="1024" height="1024" {SQ} fill="{bg}"/>
<g fill="none" stroke-linecap="round"{f}>
<circle cx="496" cy="420" r="230" stroke="{letter}" stroke-width="120"/>
<line x1="726" y1="190" x2="726" y2="650" stroke="{letter}" stroke-width="120"/>
<path d="M726 670 C640 760 650 850 770 840" stroke="{hook}" stroke-width="72"/>
</g>'''
o_hero = ogonek("oa","url(#oab)","url(#oaw)","#FFD66B",True, grad("oab","#FF6555","#D42739") + '<linearGradient id="oaw" gradientUnits="userSpaceOnUse" x1="0" y1="130" x2="0" y2="710"><stop offset="0" stop-color="#FFFFFF"/><stop offset="1" stop-color="#FFE6E3"/></linearGradient>' + shadow("oas","#6E0010","0.35",0,22,24))
o_light = ogonek("ob","#E8413F","#FFFFFF","#FFD66B")
o_dark = ogonek("od","#1E1012","#FF6B5E","#FFD66B")
o_tint = ogonek("ot","#1F1F1F","#EDEDED","#9E9E9E")
open(f"{OUT}/Ogonek.dc.html","w").write(page("Koncepcja 8 — Ogonek","Koncepcja 8 · czerwono-biała","Ogonek",
 "Geometryczne „ą” — znak rozpoznawczy polszczyzny. Aplikacja dla Polaka uczącego się języków: punktem wyjścia zawsze jest polski.",
 "najbardziej autorska, mocna jak logotyp","kolory blisko flagi; dla obcokrajowca mniej czytelna",
 o_hero,"Ikona: geometryczna litera ą, biała z żółtym ogonkiem, na czerwonym tle","rgba(120, 10, 25, 0.28)",o_light,o_dark,o_tint))

# preview svgs
import re
os.makedirs(os.path.join(os.path.dirname(os.path.abspath(__file__)), "_check", "check2"), exist_ok=True)
for n in ["Zagiecie","Rownosc","Soczewka","Ogonek"]:
    s=open(f"{OUT}/{n}.dc.html").read()
    for i,v in enumerate(re.findall(r'<svg.*?</svg>',s,re.S)):
        v=v.replace('<svg ','<svg xmlns="http://www.w3.org/2000/svg" ',1); v=re.sub(r' style="[^"]*"','',v,count=1)
        open(os.path.dirname(os.path.abspath(__file__)) + f"/_check/check2/{n}_{i}.svg","w").write(v)
