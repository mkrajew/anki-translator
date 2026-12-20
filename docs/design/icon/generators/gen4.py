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
BACK='rotate(-8 450 400)'; FRONT='rotate(4 574 614)'
BR='<rect x="200" y="230" width="500" height="340" rx="68"'
FR='<rect x="324" y="444" width="500" height="340" rx="68"'
def blur(id, sd): return f'<filter id="{id}" filterUnits="userSpaceOnUse" x="0" y="0" width="1024" height="1024"><feGaussianBlur stdDeviation="{sd}"/></filter>'
def rim(id, top="0.95", bot="0.15"): return f'<linearGradient id="{id}" x1="0" y1="0" x2="0.4" y2="1"><stop offset="0" stop-color="#FFFFFF" stop-opacity="{top}"/><stop offset="1" stop-color="#FFFFFF" stop-opacity="{bot}"/></linearGradient>'

# ---------- 13. Szron ----------
def szron(p, bg, back, backch, frontfill, frontop, letter, rimc, hero=False, defs=""):
    backg = f'<g transform="{BACK}">{BR} fill="{back}"/>{T(330,330,110,"文",backch)}</g>'
    if hero:
        glass = f'''<g transform="translate(0 30)" opacity="0.35"><g transform="{FRONT}">{FR} fill="#0A1A66" filter="url(#{p}b2)"/></g></g>
<g clip-path="url(#{p}c)"><g filter="url(#{p}b)">{backg}</g><rect width="1024" height="1024" fill="#FFFFFF" fill-opacity="{frontop}"/></g>'''
    else:
        glass = f'<g transform="{FRONT}">{FR} fill="{frontfill}" fill-opacity="{frontop}"/></g>'
    return f'''<defs><clipPath id="{p}c"><rect x="324" y="444" width="500" height="340" rx="68" transform="{FRONT}"/></clipPath>{defs}</defs>
{bgrect(bg)}
{backg}
{glass}
<g transform="{FRONT}">{FR} fill="none" stroke="{rimc}" stroke-width="6"/>{T(574,622,230,"A",letter)}</g>'''
s_hero = szron("sa","url(#sab)","url(#sak)","#FFFFFF","#FFFFFF","0.26","#FFFFFF","url(#sar)",True,
  grad("sab","#5C9DFF","#1C3CD4") + grad("sak","#FFAE6E","#FF4F7B","1","1") + blur("sab2",30).replace('id="sab2"','id="sab"').replace('id="sab"','id="sab_unused"') + blur("sab",28).replace('id="sab"','id="sab"') )
# fix ids: blur filters
s_hero = s_hero.replace('filter="url(#sab)"','filter="url(#saf)"').replace('filter="url(#sab2)"','filter="url(#saf2)"')
s_hero = s_hero.replace('<filter id="sab_unused"','<filter id="saf2"').replace('<filter id="sab" filterUnits','<filter id="saf" filterUnits')
s_hero = s_hero.replace(rim("x")[:0], "")
s_hero = s_hero.replace('</defs>', rim("sar") + '</defs>',1)
open(f"{OUT}/Szron.dc.html","w").write(page("Koncepcja 13 — Szron","Koncepcja 13 · rozwinięcie Talii","Szron",
 "Talia w szkle: przednia fiszka jest matowa jak szron i rozmywa kolorową kartę pod spodem. Słowo widać ostro, tłumaczenie prześwituje. Pełny Liquid Glass.",
 "najbardziej „iOS 26+”, warstwy idealne do Icon Composer","efekt szkła w pełni zagra dopiero w Icon Composer",
 s_hero,"Ikona: matowa szklana fiszka z literą A nad koralową fiszką z 文 na niebieskim tle","rgba(20, 40, 150, 0.3)",
 szron("sb","#2F6BF0","#FF7A6E","#FFFFFF","#FFFFFF","0.3","#FFFFFF","#FFFFFF"),
 szron("sd","#0B1022","#FF6F76","#FFFFFF","#FFFFFF","0.16","#FFFFFF","#8FA8FF"),
 szron("st","#1F1F1F","#8E8E8E","#1F1F1F","#FFFFFF","0.25","#FFFFFF","#EDEDED")))

# ---------- 14. Stos ----------
def card(Y, fill, edge, inner=""):
    tf = f'translate(512 {Y}) scale(1 0.58) rotate(-45)'
    return (f'<g transform="translate(512 {Y+24}) scale(1 0.58) rotate(-45)"><rect x="-230" y="-150" width="460" height="300" rx="56" fill="{edge}"/></g>'
            f'<g transform="{tf}"><rect x="-230" y="-150" width="460" height="300" rx="56" fill="{fill}"/>{inner}</g>')
def stos(p, bg, c1, e1, c2, e2, c3, e3, letter, glow="", border=False, defs=""):
    return f'''<defs>{defs}</defs>
{bgrect(bg, border)}{glow}
<g transform="translate(512 512) scale(1.28) translate(-512 -522)">{card(612, c1, e1)}{card(512, c2, e2)}{card(412, c3, e3, T(0,8,210,"A",letter))}</g>'''
k_glow = '<ellipse cx="512" cy="520" rx="380" ry="300" fill="url(#kgl)"/>'
k_hero = stos("ka","url(#kab)","url(#kc1)","#0F8F7A","url(#kc2)","#4A2FD0","url(#kc3)","#AFBCE3","#2B54E8",k_glow,False,
  grad("kab","#1D2550","#0A0D1F") + '<radialGradient id="kgl"><stop offset="0" stop-color="#4C6BFF" stop-opacity="0.45"/><stop offset="1" stop-color="#4C6BFF" stop-opacity="0"/></radialGradient>'
  + grad("kc1","#3BE3C3","#17B39A") + grad("kc2","#9B7BFF","#6A45F0") + grad("kc3","#FFFFFF","#E4EAFF"))
open(f"{OUT}/Stos.dc.html","w").write(page("Koncepcja 14 — Stos","Koncepcja 14 · rozwinięcie Talii","Stos",
 "Talia w perspektywie: trzy fiszki leżą jedna na drugiej, każda w innym kolorze — każda to inny język. Na wierzchu słowo, które właśnie dodajesz.",
 "głębia i kolor, wygląda „drogo”, mocna sylwetka","najwięcej detalu — w Icon Composer trzeba będzie uprościć",
 k_hero,"Ikona: trzy fiszki w perspektywie, turkusowa, fioletowa i biała z literą A, na granatowym tle","rgba(10, 15, 50, 0.35)",
 stos("kb","#EEF2FF","#2CCFB1","#13A08A","#8A66FF","#5A38E0","#FFFFFF","#C5CEEA","#2B54E8","",True),
 stos("kd","#0A0D1F","#2CCFB1","#0F8F7A","#8A66FF","#4A2FD0","#FFFFFF","#AFBCE3","#2B54E8"),
 stos("kt","#1F1F1F","#6E6E6E","#4A4A4A","#A8A8A8","#7A7A7A","#EDEDED","#BDBDBD","#1F1F1F")))

# ---------- 15. Fiszka mówi ----------
BUB="M292 290 H732 Q812 290 812 370 V610 Q812 690 732 690 H450 L262 822 L336 690 H292 Q212 690 212 610 V370 Q212 290 292 290 Z"
def mowi(p, bg, cardf, a, b, filt=False, border=False, defs=""):
    f = f' filter="url(#{p}s)"' if filt else ''
    return f'''<defs>{defs}</defs>
{bgrect(bg, border)}
<path d="{BUB}" fill="{cardf}" stroke="{cardf}" stroke-width="16" stroke-linejoin="round"{f}/>
{T(420,490,250,"A",a)}{T(655,535,130,"文",b)}'''
f_hero = mowi("fa","url(#fab)","url(#fac)","#0A63E0","#8AAEE8",True,False,
  grad("fab","#36BEFF","#0A55DA") + grad("fac","#FFFFFF","#E3EDFF") + shadow("fas","#00256E","0.35",0,26,30))
open(f"{OUT}/Mowi.dc.html","w").write(page("Koncepcja 15 — Fiszka mówi","Koncepcja 15 · błękitna","Fiszka mówi",
 "Jedna fiszka, która jest zarazem dymkiem rozmowy: słowo „A” i jego tłumaczenie 文 na jednej karcie. Fiszka + mowa w jednym kształcie.",
 "jedna prosta sylwetka, czytelna w każdym rozmiarze","dymek to znany motyw komunikatorów",
 f_hero,"Ikona: biała fiszka w kształcie dymka z literą A i znakiem 文 na niebieskim tle","rgba(0, 40, 120, 0.28)",
 mowi("fb","#1C86F2","#FFFFFF","#0A63E0","#8AAEE8"),
 mowi("fd","#0B1424","#2E86FF","#FFFFFF","#A9CBFF"),
 mowi("ft","#1F1F1F","#EDEDED","#1F1F1F","#8E8E8E")))

# ---------- 16. Talia nocą ----------
def noc(p, bg, backfill, backop, backstroke, backch, front, letter, glow="", filt=False, defs=""):
    f = f' filter="url(#{p}s)"' if filt else ''
    return f'''<defs>{defs}</defs>
{bgrect(bg)}{glow}
<g transform="{BACK}">{BR} fill="{backfill}" fill-opacity="{backop}" stroke="{backstroke}" stroke-width="6"/>{T(330,330,110,"文",backch)}</g>
<g transform="{FRONT}"{f}>{FR} fill="{front}"/>{T(574,622,230,"A",letter)}</g>
<g transform="{FRONT}">{FR} fill="none" stroke="#FFFFFF" stroke-opacity="0.35" stroke-width="4"/></g>'''
n_glow = '<ellipse cx="560" cy="580" rx="360" ry="260" fill="url(#ngl)"/>'
n_hero = noc("na","url(#nab)","#5AA8FF","0.12","url(#nar)","#9CCBFF","url(#naf)","#FFFFFF",n_glow,True,
  grad("nab","#142048","#05070F") + '<radialGradient id="ngl"><stop offset="0" stop-color="#2E7BFF" stop-opacity="0.55"/><stop offset="1" stop-color="#2E7BFF" stop-opacity="0"/></radialGradient>'
  + grad("naf","#4C9BFF","#1F55E0") + '<linearGradient id="nar" x1="0" y1="0" x2="0.4" y2="1"><stop offset="0" stop-color="#9CCBFF" stop-opacity="0.9"/><stop offset="1" stop-color="#9CCBFF" stop-opacity="0.15"/></linearGradient>'
  + '<filter id="nas" filterUnits="userSpaceOnUse" x="0" y="0" width="1024" height="1024"><feDropShadow dx="0" dy="20" stdDeviation="40" flood-color="#2E7BFF" flood-opacity="0.7"/></filter>')
open(f"{OUT}/Noc.dc.html","w").write(page("Koncepcja 16 — Talia nocą","Koncepcja 16 · rozwinięcie Talii","Talia nocą",
 "Opcja 1 w ciemnej, „nocnej” wersji: szklana karta z 文 z tyłu, świecąca niebieska fiszka z przodu. Bardziej elegancka i mniej typowa niż jasnoniebieski.",
 "ten sam czytelny pomysł, ale wygląda drożej","ciemna ikona mniej odstaje na ciemnej tapecie",
 n_hero,"Ikona: świecąca niebieska fiszka z literą A przed szklaną fiszką z 文 na granatowo-czarnym tle","rgba(10, 30, 90, 0.35)",
 noc("nb","#142048","#5AA8FF","0.14","#9CCBFF","#9CCBFF","#3D86FF","#FFFFFF"),
 noc("nd","#05070F","#5AA8FF","0.12","#7FB6FF","#9CCBFF","#2E78F0","#FFFFFF"),
 noc("nt","#1F1F1F","#FFFFFF","0.14","#BDBDBD","#BDBDBD","#EDEDED","#1F1F1F")))

os.makedirs(os.path.join(os.path.dirname(os.path.abspath(__file__)), "_check", "check4"), exist_ok=True)
for n in ["Szron","Stos","Mowi","Noc"]:
    s=open(f"{OUT}/{n}.dc.html").read()
    for i,v in enumerate(re.findall(r'<svg.*?</svg>',s,re.S)):
        v=v.replace('<svg ','<svg xmlns="http://www.w3.org/2000/svg" ',1); v=re.sub(r' style="[^"]*"','',v,count=1)
        open(os.path.dirname(os.path.abspath(__file__)) + f"/_check/check4/{n}_{i}.svg","w").write(v)
