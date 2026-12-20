import os, re, sys
sys.path.insert(0, os.path.dirname(__file__))
import gen5 as g
from gen5 import T, grad, rg, ds, blur, rim, SQ, BACK, FRONT, BR, FR, card, BUB, mbase, bubble, sheet

BGR = f'<rect width="1024" height="1024" {SQ} fill="url(#'
def enlarge(svg, tf="translate(512 512) scale(1.1) translate(-512 -512)"):
    svg = svg.replace('x="0" y="0" width="1024" height="1024"><fe', 'x="-200" y="-200" width="1424" height="1424"><fe')
    i = svg.index(BGR); j = svg.index('/>', i) + 2
    return svg[:j] + f'<g transform="{tf}">' + svg[j:] + '</g>'

# ===== Szron (błękit i cytryna) =====
sz = lambda p, b1, b2, k1="#FFEB80", k2="#FFBA2A", kch="#A35F00": enlarge(g.szron(p, b1, b2, k1, k2, kch, "0.26", "#FFFFFF", "#FFFFFF", "#06307A", "0.35"))
sheet("Szron2.dc.html","Szron — błękit i cytryna","Runda 6 · Szron","Szron — błękit i cytryna",
 "Wybrana paleta, ikona o 10% większa. Trzy odcienie błękitu tła; cytrynowa karta z tłumaczeniem zostaje.",
 [("Klasyczny","jak w rundzie 5, tylko większy",sz("a","#4DB8FF","#1C6EEA"),"Ikona Szron: niebieskie tło, żółta karta z 文, matowa szklana karta z A"),
  ("Głębszy błękit","więcej kontrastu dla cytryny",sz("b","#3A8DFF","#1240C8"),"Ikona Szron: ciemniejsze niebieskie tło, żółta karta z 文, szklana karta z A"),
  ("Turkusowy","chłodniejszy, bardziej „morski”",sz("c","#3BD3E8","#1677E0"),"Ikona Szron: turkusowo-niebieskie tło, żółta karta z 文, szklana karta z A")])

# ===== Talia =====
def talia(p, bg1, bg2, glowc, glowop, backfill, backop, rimc, backch, f1, f2, letter, shc, shop):
    defs = (grad(f"{p}g", bg1, bg2) + grad(f"{p}k", "#FFEB80", "#FFBA2A", "1", "1") + rg(f"{p}l", glowc, glowop) + grad(f"{p}f", f1, f2) + rim(f"{p}r", rimc, "0.9", "0.15") + ds(f"{p}s", shc, shop, 0, 20, 40))
    return enlarge(f'''<defs>{defs}</defs>
<rect width="1024" height="1024" {SQ} fill="url(#{p}g)"/><ellipse cx="560" cy="580" rx="380" ry="280" fill="url(#{p}l)"/>
<g transform="{BACK}">{BR} fill="{backfill}" fill-opacity="{backop}" stroke="url(#{p}r)" stroke-width="6"/>{T(330,330,110,"文",backch)}</g>
<g transform="{FRONT}" filter="url(#{p}s)">{FR} fill="url(#{p}f)"/>{T(574,622,230,"A",letter)}</g>
<g transform="{FRONT}">{FR} fill="none" stroke="#FFFFFF" stroke-opacity="0.4" stroke-width="4"/></g>''')
sheet("Talia2.dc.html","Talia — większa","Runda 6 · Talia","Talia — większa, z akcentem",
 "Szklana karta z tłumaczeniem z tyłu, biała lub świecąca fiszka ze słowem z przodu. Ikona o 10% większa.",
 [("Błękit","biała fiszka na mocnym błękicie",talia("d","#45A0FF","#1A47CC","#FFFFFF","0.3","#FFFFFF","0.18","#FFFFFF","#FFFFFF","#FFFFFF","#DCEAFF","#1E5FE0","#0A2A80","0.45"),"Ikona Talia: niebieskie tło, szklana karta z 文, biała karta z niebieskim A"),
  ("Błękit z cytryną","tylna karta w kolorze cytryny",talia("e","#45A0FF","#1A47CC","#FFFFFF","0.3","url(#ek)","1","#FFF3B8","#A35F00","#FFFFFF","#DCEAFF","#1E5FE0","#0A2A80","0.45"),"Ikona Talia: niebieskie tło, cytrynowa karta z 文, biała karta z niebieskim A"),
  ("Indygo","świecąca błękitna fiszka na indygo",talia("f","#5D66FF","#2A2BB2","#9FC2FF","0.5","#FFFFFF","0.14","#D6E2FF","#E3EAFF","#4FCBFF","#1F78FF","#FFFFFF","#38A8FF","0.75"),"Ikona Talia: indygo tło, szklana karta z 文, świecąca niebieska karta z A")])

# ===== Stos stonowany =====
def stos2(p, bg1, bg2, c1, e1, c1op, c2, e2, c2op, t1, t2, te, letter, shc, shop, border=False, second="#8AAEE8"):
    defs = grad(f"{p}g", bg1, bg2) + grad(f"{p}t", t1, t2) + blur(f"{p}b", 34)
    bgr = (f'<rect x="4" y="4" width="1016" height="1016" rx="228" fill="url(#{p}g)" stroke="#000000" stroke-opacity="0.08" stroke-width="8"/>' if border
           else f'<rect width="1024" height="1024" {SQ} fill="url(#{p}g)"/>')
    def cardo(Y, fill, edge, op, inner=""):
        return (f'<g opacity="{op}"><g transform="translate(512 {Y+24}) scale(1 0.58) rotate(-45)"><rect x="-230" y="-150" width="460" height="300" rx="56" fill="{edge}"/></g>'
                f'<g transform="translate(512 {Y}) scale(1 0.58) rotate(-45)"><rect x="-230" y="-150" width="460" height="300" rx="56" fill="{fill}"/>{inner}</g></g>')
    return f'''<defs>{defs}</defs>
{bgr}
<g transform="translate(512 512) scale(1.4) translate(-512 -522)">
<g transform="translate(0 70)" opacity="{shop}" filter="url(#{p}b)"><g transform="translate(512 636) scale(1 0.58) rotate(-45)"><rect x="-230" y="-150" width="460" height="300" rx="56" fill="{shc}"/></g></g>
{cardo(612, c1, e1, c1op)}{cardo(512, c2, e2, c2op)}{cardo(412, f"url(#{p}t)", te, "1", T(-80,8,200,"A",letter) + T(115,22,120,"文",second))}
</g>'''.replace('x="0" y="0" width="1024" height="1024"><fe', 'x="-200" y="-200" width="1424" height="1424"><fe')
sheet("Stos3.dc.html","Stos — słowo i tłumaczenie","Runda 7 · Stos","Stos — słowo i tłumaczenie",
 "Neutralne karty i jeden akcent; na wierzchniej karcie słowo i jego tłumaczenie (A i 文).",
 [("Biel i błękit","jasne tło, akcentem jest wierzchnia karta",stos2("g","#F7F9FF","#DCE4F7","#FFFFFF","#C9D3EA","1","#FFFFFF","#C9D3EA","1","#4DA6FF","#1E5FE0","#1648B8","#FFFFFF","#2A3F9E","0.3",True,"#CFE0FF"),"Ikona Stos: jasne tło, dwie białe karty i niebieska wierzchnia karta z białym A"),
  ("Tonalny błękit","jeden kolor w trzech jasnościach",stos2("h","#4DB8FF","#1C6EEA","#9CC8FF","#6F9FE6","1","#CFE3FF","#9CBDF0","1","#FFFFFF","#E6EEFF","#B5C8EE","#1E5FE0","#06307A","0.4"),"Ikona Stos: niebieskie tło, karty w odcieniach błękitu, biała wierzchnia z A"),
  ("Szkło i cytryna","szklane karty, jedna cytrynowa — jak w Szronie",stos2("i","#4DB8FF","#1C6EEA","#FFFFFF","#FFFFFF","0.35","#FFDD6E","#E0A520","1","#FFFFFF","#E6EEFF","#B5C8EE","#1E5FE0","#06307A","0.4"),"Ikona Stos: niebieskie tło, szklana karta, cytrynowa karta i biała wierzchnia z A")])

# ===== Fiszka na talii z kolorem =====
def m_talia2(p, k1, k1op, k1s, k2, k2op, k2s, badge=False):
    defs = mbase(p) + grad(f"{p}o","#FFB347","#FF5F3D")
    b = (f'<circle cx="752" cy="430" r="104" fill="url(#{p}o)" stroke="#FFFFFF" stroke-width="14" filter="url(#{p}s)"/>{T(752,432,104,"文","#FFFFFF")}' if badge
         else T(650,590,100,"文","#8AAEE8"))
    a = T(470,555,200,"A","#0A63E0") if not badge else T(520,560,210,"A","#0A63E0")
    svg = f'''<defs>{defs}</defs>
<rect width="1024" height="1024" {SQ} fill="url(#{p}g)"/>
<rect x="190" y="190" width="520" height="340" rx="70" transform="rotate(-12 450 360)" fill="{k1}" fill-opacity="{k1op}" stroke="{k1s}" stroke-width="6"/>
<rect x="240" y="260" width="520" height="340" rx="70" transform="rotate(-5 500 430)" fill="{k2}" fill-opacity="{k2op}" stroke="{k2s}" stroke-width="6"/>
{bubble(p, "translate(150 170) scale(0.78)")}
{a}{b}'''
    return enlarge(svg, "translate(538 529) scale(1.1) translate(-512 -512)")
sheet("Mowi3.dc.html","Fiszka na talii — szklana karta","Runda 7 · Fiszka mówi","Fiszka na talii — szklana karta",
 "Dymek ze słowem leży na talii fiszek; talia dostaje kolor. Ikona o 10% większa.",
 [("Cytrynowa talia","szklana karta z tyłu, cytrynowa pod dymkiem",m_talia2("j","#FFFFFF","0.3","url(#jr)","#FFCF4A","1","#FFE58A"),"Ikona: biały dymek z A i 文 na cytrynowej i szklanej fiszce, niebieskie tło"),
  ("Talia z odznaką","szklana talia, tłumaczenie w pomarańczowej odznace",m_talia2("k","#FFFFFF","0.18","url(#kr)","#FFFFFF","0.26","url(#kr)",True),"Ikona: biały dymek z A na szklanych fiszkach, pomarańczowa odznaka z 文"),
  ("Koralowa talia","karty w ciepłym koralu",m_talia2("l","#FFC2B0","1","#FFFFFF","#FF7E8C","1","#FFB0B8"),"Ikona: biały dymek z A i 文 na dwóch koralowych fiszkach, niebieskie tło")])

os.makedirs(os.path.join(os.path.dirname(os.path.abspath(__file__)), "_check", "check7"), exist_ok=True)
for n in ["Stos3","Mowi3"]:
    s=open(f"{g.OUT}/{n}.dc.html").read()
    for i,v in enumerate(re.findall(r'<svg.*?</svg>',s,re.S)):
        v=v.replace('<svg ','<svg xmlns="http://www.w3.org/2000/svg" ',1); v=re.sub(r' style="[^"]*"','',v,count=1)
        open(os.path.dirname(os.path.abspath(__file__)) + f"/_check/check7/{n}_{i}.svg","w").write(v)
