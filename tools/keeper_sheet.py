# Builds an orthographic reference sheet for the Keeper of Dawn (SVG). Usage:
#   python tools/keeper_sheet.py reference/keeper_reference.svg
#   python tools/keeper_sheet.py reference/keeper_front.svg --front     (just the front view)
# Every size is in metres (S = pixels per metre); edit the shapes below to change the design.
import math, sys
OUT = sys.argv[1]
FRONT_ONLY = "--front" in sys.argv   # just the front view: no labels, cropped to it
S = 200.0            # pixels per metre
GY = 990.0           # ground line
W, H = 2260, 1270
BRONZE, DARK, LIGHT = "#85634A", "#5C4434", "#9C7759"
BRASS, BRASS_D = "#BF8F4D", "#8E6A39"
EYE, DAWN, SHADOW = "#FFCC59", "#FFCC8C", "#2A1F18"
INK, MUTED, BG = "#E8E2D8", "#9A948C", "#1B1A1D"
out = []
def add(s): out.append(s)
def P(cx, x, y): return f"{cx + x*S:.1f},{GY - y*S:.1f}"
def poly(cx, pts, fill, stroke=SHADOW, sw=2, extra=""):
    add(f'<polygon points="{" ".join(P(cx,x,y) for x,y in pts)}" fill="{fill}" stroke="{stroke}" stroke-width="{sw}" stroke-linejoin="round" {extra}/>')
def circ(cx, x, y, r, fill, stroke=SHADOW, sw=2, extra=""):
    add(f'<circle cx="{cx+x*S:.1f}" cy="{GY-y*S:.1f}" r="{r*S:.1f}" fill="{fill}" stroke="{stroke}" stroke-width="{sw}" {extra}/>')
def ell(cx, x, y, rx, ry, fill, stroke=SHADOW, sw=2, extra=""):
    add(f'<ellipse cx="{cx+x*S:.1f}" cy="{GY-y*S:.1f}" rx="{rx*S:.1f}" ry="{ry*S:.1f}" fill="{fill}" stroke="{stroke}" stroke-width="{sw}" {extra}/>')
def line(cx, x0, y0, x1, y1, col=SHADOW, sw=2, extra=""):
    add(f'<line x1="{cx+x0*S:.1f}" y1="{GY-y0*S:.1f}" x2="{cx+x1*S:.1f}" y2="{GY-y1*S:.1f}" stroke="{col}" stroke-width="{sw}" {extra}/>')
def text(x, y, s, size=18, col=INK, anchor="start", weight="400"):
    add(f'<text x="{x:.1f}" y="{y:.1f}" font-family="Segoe UI, Arial, sans-serif" font-size="{size}" fill="{col}" text-anchor="{anchor}" font-weight="{weight}">{s}</text>')
def half(y):   # robe half-width at height y (0..2.3)
    return 0.95 + (0.38 - 0.95) * y / 2.3
def callout(cx, x, y, tx, ty, s, anchor="start"):
    if FRONT_ONLY:
        return
    line(cx, x, y, tx, ty, MUTED, 1.2)
    circ(cx, x, y, 0.018, MUTED, "none", 0)
    text(cx + tx*S + (6 if anchor == "start" else -6), GY - ty*S + 6, s, 16, INK, anchor)

def robe(cx, front=True):
    # Octagonal robe: a dark facet each side, the middle facet lit.
    k = 0.414
    poly(cx, [(-0.95,0),(0.95,0),(0.38,2.3),(-0.38,2.3)], BRONZE)
    poly(cx, [(-0.95,0),(-0.95*k,0),(-0.38*k,2.3),(-0.38,2.3)], DARK, "none", 0)
    poly(cx, [(0.95*k,0),(0.95,0),(0.38,2.3),(0.38*k,2.3)], LIGHT, "none", 0)
    poly(cx, [(-0.95,0),(0.95,0),(0.38,2.3),(-0.38,2.3)], "none")
    # Brass hem band with hour notches, and a belt.
    poly(cx, [(-0.95,0),(0.95,0),(half(0.2),0.2),(-half(0.2),0.2)], BRASS)
    for i, x in enumerate([-0.62,-0.31,0.0,0.31,0.62]):
        h = 0.15 if x == 0 else 0.09
        poly(cx, [(x-0.025,0.03),(x+0.025,0.03),(x+0.025,0.03+h),(x-0.025,0.03+h)], SHADOW, "none", 0)
    poly(cx, [(-half(1.3),1.3),(half(1.3),1.3),(half(1.38),1.38),(-half(1.38),1.38)], BRASS)

def gear(cx, x, y, r, teeth, fill):
    pts = []
    for i in range(teeth*2):
        a = math.pi * i / teeth
        rr = r if i % 2 == 0 else r*0.78
        pts.append((x + math.cos(a)*rr, y + math.sin(a)*rr))
    poly(cx, pts, fill, SHADOW, 1.5)
    circ(cx, x, y, r*0.3, BRASS_D, SHADOW, 1.5)

def crest(cx, x, y, r):
    # The dawn crest: a half-sun with rays (emissive).
    for i in range(9):
        a = math.pi * (i + 0.5) / 9
        a0, a1 = a - 0.09, a + 0.09
        poly(cx, [(x+math.cos(a0)*r*0.95, y+math.sin(a0)*r*0.95),(x+math.cos(a)*r*1.45, y+math.sin(a)*r*1.45),(x+math.cos(a1)*r*0.95, y+math.sin(a1)*r*0.95)], DAWN, BRASS_D, 1.5)
    pts = [(x+math.cos(math.pi*i/24)*r, y+math.sin(math.pi*i/24)*r) for i in range(25)]
    poly(cx, pts, DAWN, BRASS_D, 2)

def arm(cx, sx, side, forward=0.0):
    # Shoulder ball, upper arm, elbow ball, telescoping forearm, 3-finger hand.
    ex, ey = sx + side*0.17 + forward*0.2, 1.62
    hx, hy = sx + side*0.24 + forward*0.55, 0.86
    def seg(x0,y0,x1,y1,w,fill):
        dx, dy = x1-x0, y1-y0; l = math.hypot(dx,dy); nx, ny = -dy/l*w/2, dx/l*w/2
        poly(cx, [(x0+nx,y0+ny),(x1+nx,y1+ny),(x1-nx,y1-ny),(x0-nx,y0-ny)], fill)
    seg(sx, 2.45, ex, ey, 0.2, BRONZE)
    seg(ex, ey, (ex+hx)/2, (ey+hy)/2, 0.17, BRONZE)
    seg((ex+hx)/2, (ey+hy)/2, hx, hy, 0.13, DARK)       # the inner, telescoping part
    circ(cx, ex, ey, 0.11, BRASS)
    for f in (-0.06, 0.0, 0.06):
        line(cx, hx+f, hy, hx+f*1.6, hy-0.2, BRASS_D, 6, 'stroke-linecap="round"')
    circ(cx, hx, hy, 0.085, BRASS)
    circ(cx, sx, 2.45, 0.14, BRASS)

def mantle(cx, w=0.65, top=0.3):
    poly(cx, [(-w,2.25),(w,2.25),(w-0.03,2.62),(top,2.72),(-top,2.72),(-w+0.03,2.62)], LIGHT)
    line(cx, -w+0.02, 2.29, w-0.02, 2.29, BRASS, 5)

# ---------------------------------------------------------------- the sheet
add(f'<svg xmlns="http://www.w3.org/2000/svg" width="{W}" height="{H}" viewBox="0 0 {W} {H}">')
add(f'<rect width="{W}" height="{H}" fill="{BG}"/>')
text(60, 62, "The Keeper of Dawn", 34, INK, "start", "600")
text(60, 94, "Model reference sheet. Orthographic views, 1 square = 0.5 m. Rewind Runner, built from the cutscene Keeper (scripts/ui/clock_hall.gd).", 18, MUTED)
# Grid
for i in range(0, 9):
    y = GY - i * 0.5 * S
    add(f'<line x1="60" y1="{y:.1f}" x2="{W-60}" y2="{y:.1f}" stroke="#2C2B30" stroke-width="1"/>')
    text(370 if FRONT_ONLY else 52, y + 6, f"{i*0.5:.1f} m", 14, MUTED, "end")
add(f'<line x1="60" y1="{GY}" x2="{W-60}" y2="{GY}" stroke="#55525A" stroke-width="2"/>')

# FRONT ---------------------------------------------------------------
cx = 600
crest(cx, 0, 3.32, 0.6)
robe(cx)
circ(cx, 0, 1.85, 0.24, BRASS)
circ(cx, 0, 1.85, 0.19, "#3A2A1C")
gear(cx, 0, 1.85, 0.15, 10, DAWN)
mantle(cx)
arm(cx, -0.65, -1); arm(cx, 0.65, 1)
poly(cx, [(-0.12,2.7),(0.12,2.7),(0.12,2.84),(-0.12,2.84)], DARK)
circ(cx, 0, 3.02, 0.42, BRONZE)
ell(cx, 0, 2.98, 0.29, 0.25, "#3A2A1C", SHADOW, 2)
circ(cx, 0, 3.0, 0.17, "none", EYE, 3, 'opacity="0.35"')
circ(cx, 0, 3.0, 0.11, EYE, BRASS_D, 2)
poly(cx, [(-0.6,3.16),(0.6,3.16),(0,4.02)], DARK)
poly(cx, [(-0.6,3.16),(0,3.16),(0,4.02)], BRONZE, "none", 0)
poly(cx, [(-0.6,3.16),(0.6,3.16),(0,4.02)], "none")
line(cx, -0.6, 3.16, 0.6, 3.16, BRASS, 5)
text(cx, GY + 40, "FRONT", 20, INK, "middle", "600")
callout(cx, 0.08, 3.02, -1.45, 3.45, "one gold eye (emissive)", "end")
callout(cx, -0.2, 3.6, -1.45, 3.85, "hood: 8-sided cone, brass brim", "end")
callout(cx, 0.5, 3.6, 1.05, 3.85, "dawn crest: half-sun, emissive")
callout(cx, 0.17, 1.85, 1.05, 2.1, "chest window: turning gear")
callout(cx, 0.45, 1.34, 1.05, 1.55, "brass belt")
callout(cx, 0.31, 0.12, 1.05, 0.45, "brass hem: 12 hour notches")
callout(cx, -0.86, 1.2, -1.45, 1.4, "forearms telescope", "end")
callout(cx, -0.65, 2.45, -1.45, 2.6, "brass ball joints", "end")

# SIDE (facing right) ------------------------------------------------
cx = 1300
poly(cx, [(-0.5,3.28),(-0.43,3.28),(-0.43,4.2),(-0.5,4.2)], DAWN, BRASS_D, 1.5)   # crest, edge-on
arm(cx, 0.0, 1, 0.25) if False else None
robe(cx)
poly(cx, [(half(1.85)-0.01,1.6),(half(1.85)+0.06,1.62),(half(1.85)+0.06,2.08),(half(1.85)-0.01,2.1)], BRASS)
poly(cx, [(-0.32,2.25),(0.34,2.25),(0.31,2.72),(-0.3,2.72)], LIGHT)
line(cx, -0.3, 2.29, 0.32, 2.29, BRASS, 5)
poly(cx, [(-0.12,2.7),(0.12,2.7),(0.12,2.84),(-0.12,2.84)], DARK)
circ(cx, 0, 3.02, 0.42, BRONZE)
ell(cx, 0.36, 3.0, 0.045, 0.12, EYE, BRASS_D, 2)
poly(cx, [(-0.62,3.16),(0.48,3.16),(-0.2,4.02)], DARK)
line(cx, -0.62, 3.16, 0.48, 3.16, BRASS, 5)
arm(cx, 0.0, 0, 1.0)
text(cx, GY + 40, "SIDE", 20, INK, "middle", "600")
text(cx, GY + 64, "faces right; the hood tips back a little", 15, MUTED, "middle")
# Tick for scale (1.2 m)
tx = 1.45
poly(cx, [(tx-0.22,0.0),(tx-0.05,0.0),(tx-0.05,0.3),(tx-0.22,0.3)], "#C9CCD2", "#6B6F78")
poly(cx, [(tx+0.05,0.0),(tx+0.22,0.0),(tx+0.22,0.3),(tx+0.05,0.3)], "#C9CCD2", "#6B6F78")
add(f'<rect x="{cx+(tx-0.3)*S:.1f}" y="{GY-0.78*S:.1f}" width="{0.6*S:.1f}" height="{0.5*S:.1f}" rx="14" fill="#E4E6EA" stroke="#6B6F78" stroke-width="2"/>')
add(f'<rect x="{cx+(tx-0.25)*S:.1f}" y="{GY-1.18*S:.1f}" width="{0.5*S:.1f}" height="{0.38*S:.1f}" rx="12" fill="#E4E6EA" stroke="#6B6F78" stroke-width="2"/>')
circ(cx, tx, 0.53, 0.1, "#7FD8FF", "#3F7FA0", 2)
text(cx + tx*S, GY + 40, "Tick, 1.2 m", 16, MUTED, "middle")

# BACK ----------------------------------------------------------------
cx = 1930
robe(cx)
poly(cx, [(-0.15,0.42),(0.15,0.42),(0.15,1.98),(-0.15,1.98)], "#3A2A1C", BRASS, 3)
line(cx, 0, 1.92, 0, 0.82, BRASS_D, 4)
circ(cx, 0, 0.72, 0.12, BRASS)
mantle(cx)
arm(cx, -0.65, -1); arm(cx, 0.65, 1)
circ(cx, 0, 3.02, 0.42, BRONZE)
poly(cx, [(-0.5,2.8),(0.5,2.8),(0.6,3.16),(0,4.02),(-0.6,3.16)], DARK)
line(cx, -0.6, 3.16, 0.6, 3.16, BRASS, 5)
crest(cx, 0, 3.32, 0.6)
text(cx, GY + 40, "BACK", 20, INK, "middle", "600")
callout(cx, 0.15, 1.3, 0.75, 1.05, "pendulum slot:")
text(cx + 0.75*S + 6, GY - 1.05*S + 26, "the bob swings", 16, INK)

# Palette + notes ------------------------------------------------------
y0 = 1095
sw = [("Bronze", BRONZE, "#85634A  (0.52, 0.39, 0.28)"), ("Dark bronze", DARK, "#5C4434"),
      ("Brass", BRASS, "#BF8F4D  (0.75, 0.56, 0.30)"), ("Gold eye", EYE, "#FFCC59  emissive x4"),
      ("Dawn glow", DAWN, "#FFCC8C  emissive"), ("Shadow / inside", "#3A2A1C", "#3A2A1C")]
for i, (n, c, v) in enumerate(sw):
    x = 60 + i * 300
    add(f'<rect x="{x}" y="{y0}" width="44" height="44" rx="6" fill="{c}" stroke="#55525A"/>')
    text(x + 56, y0 + 18, n, 17, INK, "start", "600")
    text(x + 56, y0 + 40, v, 14, MUTED)
notes = ["Style: low-poly and flat-shaded like the rest of the game; no textures, colours only (metallic 0.5, roughness 0.45 on bronze; 0.6 / 0.35 on brass).",
         "Robe, hood and joints use 8 sides (8 radial segments). Separate objects for Head, Hood, Crest, ArmL/ArmR (upper, forearm, hand) and the Pendulum bob, pivots at the joints, so they can be animated from code like Tick.",
         "In the cutscenes it faces the gears, both hands on the crank: the forearms stretch to reach the handle. Height 3.5 m to the hood tip, 4.2 m with the crest."]
for i, n in enumerate(notes):
    text(60, y0 + 84 + i * 26, n, 15, MUTED)
add("</svg>")
if FRONT_ONLY:
    # Crop to the front view (its grid, ruler and name).
    out[0] = f'<svg xmlns="http://www.w3.org/2000/svg" width="620" height="960" viewBox="300 110 620 960">'
    out[1] = '<rect x="300" y="110" width="620" height="960" fill="#1B1A1D"/>'
open(OUT, "w", encoding="utf-8").write("\n".join(o for o in out if o))
