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

