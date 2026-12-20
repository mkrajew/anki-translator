import os
import sys, os, re
sys.path.insert(0, os.path.dirname(__file__))
from common import page, grad, shadow, OUT, SQ
FONT = 'font-family="-apple-system, \'SF Pro Rounded\', \'Hiragino Sans\', system-ui, sans-serif" font-weight="700" text-anchor="middle" dominant-baseline="central"'
def T(x, y, size, ch, fill, extra=""):
    return f'<text x="{x}" y="{y}" font-size="{size}" fill="{fill}" {FONT}{extra}>{ch}</text>'
def bgrect(fill, border=False):
    if border:
        return f'<rect x="4" y="4" width="1016" height="1016" rx="228" fill="{fill}" stroke="#000000" stroke-opacity="0.1" stroke-width="8"/>'
    return f'<rect width="1024" height="1024" {SQ} fill="{fill}"/>'

# ---------- 9. Orbita ----------
def orbita(p, bg, globe, grid, gridop, band, bandop, letters, defs="", filt=False):
    f = f' filter="url(#{p}s)"' if filt else ''
    pts=[(876,560,"Ж"),(722,604,"あ"),(512,620,"A"),(302,604,"Ω"),(148,560,"ع")]
    lt=''.join(T(x,y,66,c,letters) for x,y,c in pts)
    return f'''<defs><clipPath id="{p}c"><circle cx="512" cy="500" r="250"/></clipPath>{defs}</defs>
{bgrect(bg)}
<g transform="rotate(-15 512 500)"><path d="M92 500 A420 120 0 0 1 932 500" fill="none" stroke="{band}" stroke-opacity="{float(bandop)*0.55:.2f}" stroke-width="90"/></g>
<circle cx="512" cy="500" r="250" fill="{globe}"{f}/>
<g clip-path="url(#{p}c)" fill="none" stroke="{grid}" stroke-opacity="{gridop}" stroke-width="10">
<ellipse cx="512" cy="500" rx="160" ry="250"/><line x1="512" y1="240" x2="512" y2="760"/>
<line x1="250" y1="500" x2="774" y2="500"/><line x1="250" y1="390" x2="774" y2="390"/><line x1="250" y1="610" x2="774" y2="610"/>
</g>
<g transform="rotate(-15 512 500)"><path d="M932 500 A420 120 0 0 1 92 500" fill="none" stroke="{band}" stroke-opacity="{bandop}" stroke-width="90"/>{lt}</g>'''
o_hero = orbita("oa","url(#oab)","url(#oag)","#FFFFFF","0.3","#FFFFFF","0.32","#FFFFFF",
  grad("oab","#2A1F66","#0B0824") + '<radialGradient id="oag" cx="0.35" cy="0.3" r="0.8"><stop offset="0" stop-color="#7CF0DC"/><stop offset="0.55" stop-color="#2F86F0"/><stop offset="1" stop-color="#1C3FB8"/></radialGradient>' + shadow("oas","#000000","0.5",0,20,30), True)
open(f"{OUT}/Orbita.dc.html","w").write(page("Koncepcja 9 — Orbita","Koncepcja 9 · kosmiczna","Orbita",
 "Glob z pierścieniem jak Saturn — pierścień to alfabety świata: A, Ж, あ, Ω, ع. Słowa krążą wokół Ziemi.",
 "od razu „języki świata”, a przy tym własny, zapamiętywalny motyw","najbardziej szczegółowa — litery na pierścieniu giną w małym rozmiarze",
 o_hero,"Ikona: niebieski glob z pierścieniem z liter różnych alfabetów na tle nocnego nieba","rgba(20, 10, 70, 0.35)",
 orbita("ob","#2A1F66","#2F86F0","#FFFFFF","0.3","#FFFFFF","0.32","#FFFFFF"),
 orbita("od","#07060F","#2F86F0","#FFFFFF","0.3","#7CF0DC","0.35","#FFFFFF"),
 orbita("ot","#1F1F1F","#BDBDBD","#1F1F1F","0.4","#FFFFFF","0.3","#FFFFFF")))

# ---------- 10. Mapa pism ----------
def mapa(p, bg, globe, grid, gridop, letters, rim, defs="", filt=False):
    f = f' filter="url(#{p}s)"' if filt else ''
    lt = (T(395,440,210,"A",letters) + T(660,380,130,"Я",letters,' transform="translate(660 380) scale(0.85 1) translate(-660 -380)"')
          + T(655,605,140,"あ",letters,' transform="translate(655 605) scale(0.85 1) translate(-655 -605)"') + T(445,690,110,"Ω",letters))
    return f'''<defs><clipPath id="{p}c"><circle cx="512" cy="512" r="330"/></clipPath>{defs}</defs>
{bgrect(bg)}
<circle cx="512" cy="512" r="330" fill="{globe}"{f}/>
<g clip-path="url(#{p}c)" fill="none" stroke="{grid}" stroke-opacity="{gridop}" stroke-width="8">
<ellipse cx="512" cy="512" rx="220" ry="330"/><ellipse cx="512" cy="512" rx="105" ry="330"/><line x1="180" y1="512" x2="844" y2="512"/>
</g>
{lt}
<circle cx="512" cy="512" r="327" fill="none" stroke="{rim}" stroke-opacity="0.5" stroke-width="6"/>'''
m_hero = mapa("ma","url(#mab)","url(#mag)","#FFFFFF","0.18","#FFFFFF","#FFFFFF",
  grad("mab","#FFB547","#FF6A3D") + '<radialGradient id="mag" cx="0.35" cy="0.3" r="0.85"><stop offset="0" stop-color="#5B9BFF"/><stop offset="1" stop-color="#1636B0"/></radialGradient>' + shadow("mas","#8A2A00","0.4",0,24,28), True)
open(f"{OUT}/Mapa.dc.html","w").write(page("Koncepcja 10 — Mapa pism","Koncepcja 10 · pomarańcz i kobalt","Mapa pism",
 "Glob, na którym zamiast kontynentów leżą litery różnych pism: A, Я, あ, Ω. Mapa świata zrobiona z języków.",
 "jednoznacznie o językach, mocny kontrast kolorów","litery muszą być ścieżkami, żeby wyglądały wszędzie tak samo",
 m_hero,"Ikona: kobaltowy glob z literami A, Я, あ i Ω zamiast kontynentów na pomarańczowym tle","rgba(140, 50, 0, 0.28)",
 mapa("mb","#FF8A42","#2456D6","#FFFFFF","0.18","#FFFFFF","#FFFFFF"),
 mapa("md","#140E0A","#2456D6","#FFFFFF","0.18","#FFFFFF","#FF9A4D"),
 mapa("mt","#1F1F1F","#5A5A5A","#FFFFFF","0.2","#EDEDED","#BDBDBD")))

# ---------- 11. Mówiący glob ----------
def glob(p, bg, fg, inner, innerop, defs="", filt=False):
    f = f' filter="url(#{p}s)"' if filt else ''
    return f'''<defs>{defs}</defs>
{bgrect(bg)}
<g{f}>
<path d="M300 640 L210 830 L400 720 Z" fill="{fg}" stroke="{fg}" stroke-width="24" stroke-linejoin="round"/>
<circle cx="530" cy="470" r="290" fill="{inner}" fill-opacity="{innerop}" stroke="{fg}" stroke-width="40"/>
<g fill="none" stroke="{fg}" stroke-width="26" stroke-linecap="round">
<ellipse cx="530" cy="470" rx="130" ry="290"/><line x1="240" y1="470" x2="820" y2="470"/>
<line x1="276" y1="330" x2="784" y2="330"/><line x1="276" y1="610" x2="784" y2="610"/>
</g></g>'''
g_hero = glob("ga","url(#gab)","url(#gaw)","#FFFFFF","0.16",
  grad("gab","#2BC6C8","#1A6ED8") + '<linearGradient id="gaw" gradientUnits="userSpaceOnUse" x1="0" y1="160" x2="0" y2="850"><stop offset="0" stop-color="#FFFFFF"/><stop offset="1" stop-color="#E2F4FF"/></linearGradient>' + shadow("gas","#06306E","0.35",0,22,24), True)
open(f"{OUT}/Glob.dc.html","w").write(page("Koncepcja 11 — Mówiący glob","Koncepcja 11 · turkus i błękit","Mówiący glob",
 "Glob, który mówi: siatka południków w kształcie dymka. Najprostszy i najbardziej oczywisty znak „języki świata”.",
 "czytelny w każdym rozmiarze, zero wątpliwości co do funkcji","oczywisty — podobne ikony już istnieją",
 g_hero,"Ikona: biały glob z siatką południków i ogonkiem dymka na turkusowo-niebieskim tle","rgba(5, 50, 110, 0.28)",
 glob("gb","#1F97D0","#FFFFFF","#FFFFFF","0.16"),
 glob("gd","#0A1620","#3CC8E8","#3CC8E8","0.12"),
 glob("gt","#1F1F1F","#EDEDED","#FFFFFF","0.1")))

# ---------- 12. Dwie półkule ----------
def polkule(p, bg, left, right, line, lineop, letters, defs="", filt=False):
    f = f' filter="url(#{p}s)"' if filt else ''
    return f'''<defs>{defs}</defs>
{bgrect(bg)}
<g{f}>
<path d="M497 212 A300 300 0 0 0 497 812 Z" fill="{left}"/>
<path d="M527 212 A300 300 0 0 1 527 812 Z" fill="{right}"/>
</g>
<g fill="none" stroke="{line}" stroke-opacity="{lineop}" stroke-width="10">
<path d="M497 212 A150 300 0 0 0 497 812"/><path d="M527 212 A150 300 0 0 1 527 812"/>
<line x1="197" y1="512" x2="497" y2="512"/><line x1="527" y1="512" x2="827" y2="512"/>
</g>
{T(392,500,210,"A",letters)}{T(632,500,210,"Я",letters)}'''
p_hero = polkule("pa","url(#pab)","url(#pal)","url(#par)","#FFFFFF","0.22","#FFFFFF",
  grad("pab","#1B2238","#0A0E18") + grad("pal","#5AA8FF","#1D5FE0") + grad("par","#FFC55A","#F07A1A") + shadow("pas","#000000","0.45",0,22,26), True)
open(f"{OUT}/Polkule.dc.html","w").write(page("Koncepcja 12 — Dwie półkule","Koncepcja 12 · niebieski i bursztyn","Dwie półkule",
 "Glob przecięty na pół: jedna półkula to Twój język, druga — obcy. Jedno znaczenie, dwa światy, a między nimi szczelina tłumaczenia.",
 "prosty, symetryczny, mocny w małym rozmiarze","litery do wymiany na ścieżki; para A/Я to tylko przykład",
 p_hero,"Ikona: glob rozcięty na niebieską półkulę z literą A i bursztynową z literą Я na ciemnym tle","rgba(0, 0, 0, 0.3)",
 polkule("pb","#1B2238","#3B86F5","#F59A2A","#FFFFFF","0.22","#FFFFFF"),
 polkule("pd","#050608","#2F6FD8","#E08A20","#FFFFFF","0.2","#FFFFFF"),
 polkule("pt","#1F1F1F","#EDEDED","#9E9E9E","#1F1F1F","0.25","#1F1F1F")))

os.makedirs(os.path.join(os.path.dirname(os.path.abspath(__file__)), "_check", "check3"), exist_ok=True)
for n in ["Orbita","Mapa","Glob","Polkule"]:
    s=open(f"{OUT}/{n}.dc.html").read()
    for i,v in enumerate(re.findall(r'<svg.*?</svg>',s,re.S)):
        v=v.replace('<svg ','<svg xmlns="http://www.w3.org/2000/svg" ',1); v=re.sub(r' style="[^"]*"','',v,count=1)
        open(os.path.dirname(os.path.abspath(__file__)) + f"/_check/check3/{n}_{i}.svg","w").write(v)
