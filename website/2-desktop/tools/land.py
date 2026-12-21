#!/usr/bin/env python3
"""Generates the inline dune SVGs: the hero desert (between <!--LAND--> markers, in pages/index.html) and the
dusk desert (between <!--LAND2--> markers, in partials/land-dusk.html).

    python3 tools/land.py pages/index.html && python3 tools/land.py partials/land-dusk.html && python3 build.py
"""
import math, re, sys

W, H = 1440, 560

def parse(d):
    toks = re.findall(r'[MCLZ]|-?\d+(?:\.\d+)?', d)
    segs, i, cur, cmd = [], 0, None, None
    while i < len(toks):
        t = toks[i]
        if t in 'MCLZ':
            cmd = t; i += 1
            if t == 'Z':
                continue
        if cmd == 'M':
            cur = (float(toks[i]), float(toks[i+1])); i += 2; cmd = 'L'
        elif cmd == 'L':
            p = (float(toks[i]), float(toks[i+1])); i += 2
            segs.append(('L', cur, p)); cur = p
        elif cmd == 'C':
            c1 = (float(toks[i]), float(toks[i+1])); c2 = (float(toks[i+2]), float(toks[i+3])); p = (float(toks[i+4]), float(toks[i+5])); i += 6
            segs.append(('C', cur, c1, c2, p)); cur = p
    return segs

def sample(d, n=40):
    pts = []
    for s in parse(d):
        if s[0] == 'L':
            a, b = s[1], s[2]
            for k in range(n):
                t = k / n; pts.append((a[0] + (b[0]-a[0])*t, a[1] + (b[1]-a[1])*t))
        else:
            p0, p1, p2, p3 = s[1:]
            for k in range(n):
                t = k / n; mt = 1 - t
                x = mt**3*p0[0] + 3*mt*mt*t*p1[0] + 3*mt*t*t*p2[0] + t**3*p3[0]
                y = mt**3*p0[1] + 3*mt*mt*t*p1[1] + 3*mt*t*t*p2[1] + t**3*p3[1]
                pts.append((x, y))
    return pts

def edge_y(pts, x):
    best = None
    for (ax, ay), (bx, by) in zip(pts, pts[1:]):
        if min(ax, bx) <= x <= max(ax, bx) and ax != bx:
            y = ay + (by - ay) * (x - ax) / (bx - ax)
            best = y if best is None else min(best, y)
    return best

def smooth(points):
    """Catmull-Rom to cubic bezier path."""
    d = f'M{points[0][0]:.1f},{points[0][1]:.1f}'
    for i in range(len(points) - 1):
        p0 = points[i-1] if i > 0 else points[i]
        p1, p2 = points[i], points[i+1]
        p3 = points[i+2] if i + 2 < len(points) else p2
        c1 = (p1[0] + (p2[0]-p0[0])/6, p1[1] + (p2[1]-p0[1])/6)
        c2 = (p2[0] - (p3[0]-p1[0])/6, p2[1] - (p3[1]-p1[1])/6)
        d += f' C{c1[0]:.1f},{c1[1]:.1f} {c2[0]:.1f},{c2[1]:.1f} {p2[0]:.1f},{p2[1]:.1f}'
    return d

import random
def ripples(edge_d, x0, x1, offsets, amp=2.2, step=14, seed=0):
    pts = sample(edge_d)
    rnd = random.Random(int(seed * 1000))
    out = []
    for j, off in enumerate(offsets):
        # break each ripple line into a few irregular pieces
        x = x0 + rnd.uniform(0, 40)
        while x < x1:
            length = rnd.uniform(110, 300)
            end = min(x + length, x1)
            line = []
            xx = x
            jitter = rnd.uniform(-3, 3)
            while xx <= end:
                ey = edge_y(pts, xx)
                if ey is not None:
                    wob = amp * math.sin(xx / (26 + j * 2.3) + seed + j * 1.3) + amp * 0.2 * math.sin(xx / 9.5 + j * 2.1)
                    line.append((xx, ey + off + jitter + wob))
                xx += step
            if len(line) > 2:
                out.append(smooth(line))
            x = end + rnd.uniform(10, 38)
    return out

# ---------------------------------------------------------------- shapes
MTN_FAR = ('M0,190 C30,186 52,176 80,172 C104,169 118,160 140,156 C160,152 172,158 190,155 '
           'C214,151 232,136 262,131 C284,127 298,138 318,140 C344,143 360,150 392,150 '
           'C420,150 440,140 470,141 C500,142 520,156 556,160 C600,165 640,150 690,146 '
           'C730,143 760,128 800,120 C830,115 850,124 880,130 C920,138 950,132 990,128 '
           'C1030,124 1060,108 1100,104 C1130,101 1150,112 1180,118 C1220,126 1250,140 1300,142 '
           'C1350,144 1400,150 1440,152 L1440,300 L0,300 Z')

MTN_NEAR = ('M0,222 C60,214 110,206 160,204 C200,203 222,192 250,190 L300,189 C318,189 330,198 352,204 '
            'C400,214 470,212 520,206 C560,201 600,196 640,198 C700,201 740,214 800,216 '
            'C860,218 900,206 960,200 C990,197 1012,186 1040,184 L1110,183 C1130,184 1142,196 1170,202 '
            'C1230,212 1320,216 1440,212 L1440,300 L0,300 Z')

FAR = ('M0,252 C30,249 60,246 90,246 C130,246 170,254 220,262 C300,272 380,244 470,236 '
       'C510,233 550,240 600,250 C680,264 780,246 860,240 C900,237 940,244 990,254 '
       'C1080,270 1200,238 1290,232 C1340,229 1390,236 1440,244 L1440,560 L0,560 Z')
FAR_SH = [
    'M90,246 C130,246 170,254 220,262 C200,280 190,300 186,330 L140,330 C128,296 112,266 90,246 Z',
    'M470,236 C510,233 550,240 600,250 C640,258 662,262 690,262 C676,286 668,306 664,330 L560,330 C538,292 506,258 470,236 Z',
    'M860,240 C900,237 940,244 990,254 C1020,260 1040,264 1060,264 C1048,290 1040,310 1036,330 L944,330 C924,292 894,260 860,240 Z',
    'M1290,232 C1340,229 1390,236 1440,244 L1440,330 L1380,330 C1356,290 1326,254 1290,232 Z',
]

MID = ('M0,322 C50,314 100,306 150,306 C190,306 228,314 270,326 C350,348 420,350 480,340 '
       'C530,331 570,284 610,276 C650,270 690,282 740,300 C800,322 850,330 900,322 '
       'C915,320 925,318 935,318 C960,318 985,326 1010,330 C1090,342 1180,300 1270,290 '
       'C1320,286 1380,300 1440,312 L1440,560 L0,560 Z')
MID_SH = [
    'M150,306 C190,306 228,314 270,326 C350,348 420,350 480,340 C468,380 462,420 460,460 L300,460 '
    'C280,416 250,380 220,352 C196,330 172,316 150,306 Z',
    'M610,276 C650,270 690,282 740,300 C800,322 850,330 900,322 C890,360 884,410 882,460 L744,460 '
    'C728,410 708,370 682,340 C662,314 638,292 610,276 Z',
    'M935,318 C960,318 985,326 1010,330 C1002,360 998,400 998,460 L968,460 C964,404 954,352 935,318 Z',
    'M1270,290 C1320,286 1380,300 1440,312 L1440,460 L1400,460 C1380,410 1350,370 1320,340 '
    'C1300,320 1286,304 1270,290 Z',
]
MID_CRESTS = [
    'M150,306 C172,316 196,330 220,352 C250,380 280,416 300,460',
    'M610,276 C638,292 662,314 682,340 C708,370 728,410 744,460',
    'M1270,290 C1286,304 1300,320 1320,340 C1350,370 1380,410 1400,460',
]

NEAR = ('M0,222 C60,214 110,206 160,204 C200,203 222,192 250,190 L300,189 C318,189 330,198 352,204 '
            'C400,214 470,212 520,206 C560,201 600,196 640,198 C700,201 740,214 800,216 '
            'C860,218 900,206 960,200 C990,197 1012,186 1040,184 L1110,183 C1130,184 1142,196 1170,202 '
            'C1230,212 1320,216 1440,212 L1440,300 L0,300 Z')

FAR = ('M0,252 C30,249 60,246 90,246 C130,246 170,254 220,262 C300,272 380,244 470,236 '
       'C510,233 550,240 600,250 C680,264 780,246 860,240 C900,237 940,244 990,254 '
       'C1080,270 1200,238 1290,232 C1340,229 1390,236 1440,244 L1440,560 L0,560 Z')
FAR_SH = [
    'M90,246 C130,246 170,254 220,262 C200,280 190,300 186,330 L140,330 C128,296 112,266 90,246 Z',
    'M470,236 C510,233 550,240 600,250 C640,258 662,262 690,262 C676,286 668,306 664,330 L560,330 C538,292 506,258 470,236 Z',
    'M860,240 C900,237 940,244 990,254 C1020,260 1040,264 1060,264 C1048,290 1040,310 1036,330 L944,330 C924,292 894,260 860,240 Z',
    'M1290,232 C1340,229 1390,236 1440,244 L1440,330 L1380,330 C1356,290 1326,254 1290,232 Z',
]

MID = ('M0,318 C60,312 130,302 200,300 C240,299 280,306 330,318 C410,338 470,346 530,338 '
       'C600,328 660,292 720,282 C760,276 800,286 850,302 C930,326 990,334 1060,326 '
       'C1130,318 1190,298 1240,296 C1290,294 1340,306 1390,316 C1410,320 1430,322 1440,322 L1440,560 L0,560 Z')
MID_SH = [
    'M200,300 C240,299 280,306 330,318 C410,338 470,346 530,338 C518,372 510,410 506,460 L344,460 '
    'C320,420 300,388 268,356 C244,334 222,314 200,300 Z',
    'M720,282 C760,276 800,286 850,302 C930,326 990,334 1060,326 C1050,360 1044,400 1042,460 L878,460 '
    'C856,416 834,380 800,348 C770,320 744,298 720,282 Z',
    'M1240,296 C1290,294 1340,306 1390,316 C1410,320 1430,322 1440,322 L1440,460 L1384,460 '
    'C1364,420 1340,382 1306,350 C1282,328 1262,308 1240,296 Z',
]
MID_CRESTS = [
    'M200,300 C222,314 244,334 268,356 C300,388 320,420 344,460',
    'M720,282 C744,298 770,320 800,348 C834,380 856,416 878,460',
    'M1240,296 C1262,308 1282,328 1306,350 C1340,382 1364,420 1384,460',
]

NEAR = ('M0,452 C90,432 190,394 290,372 C330,363 358,358 380,358 C420,359 462,374 512,394 '
        'C584,422 640,436 704,432 C800,424 884,376 984,348 C1012,340 1034,336 1052,337 '
        'C1092,340 1132,360 1182,388 C1230,412 1262,428 1300,430 C1350,432 1400,416 1440,404 L1440,560 L0,560 Z')
NEAR_SH = [
    'M380,358 C420,359 462,374 512,394 C584,422 640,436 704,432 C684,470 668,516 662,560 L536,560 '
    'C530,520 512,484 480,452 C444,418 404,392 380,358 Z',
    'M1052,337 C1092,340 1132,360 1182,388 C1230,412 1262,428 1300,430 C1296,470 1300,520 1310,560 L1196,560 '
    'C1180,514 1160,474 1132,440 C1100,402 1072,368 1052,337 Z',
]
NEAR_CRESTS = [
    'M380,358 C404,392 444,418 480,452 C512,484 530,520 536,560',
    'M1052,337 C1072,368 1100,402 1132,440 C1160,474 1180,514 1196,560',
]
NEAR_LIT_EDGES = [  # silhouette edge on the sunny side of each peak (rim light)
    'M0,452 C90,432 190,394 290,372 C330,363 358,358 380,358',
    'M704,432 C800,424 884,376 984,348 C1012,340 1034,336 1052,337',
    'M1300,430 C1350,432 1400,416 1440,404',
]
MID_LIT_EDGES = [
    'M0,322 C50,314 100,306 150,306',
    'M480,340 C530,331 570,284 610,276',
    'M1010,330 C1090,342 1180,300 1270,290',
]

def build(px='', detail=True, mirror=False, cls='land'):
    o = []
    # The hero crops from the bottom (so the pale far dunes stay behind the text); the dusk band crops from the top.
    align = 'xMidYMin' if cls == 'land' else 'xMidYMax'
    o.append(f'<svg class="{cls}" viewBox="0 90 {W} {H - 90}" preserveAspectRatio="{align} slice" aria-hidden="true" focusable="false">')
    o.append('<defs>')
    def lg(id_, stops, x2=0, y2=1, x1=0, y1=0):
        s = ''.join(f'<stop offset="{off}" style="stop-color:var({var})"/>' for off, var in stops)
        return f'<linearGradient id="{id_}" x1="{x1}" y1="{y1}" x2="{x2}" y2="{y2}">{s}</linearGradient>'
    o.append(lg(px + 'g-mtn-far', [(0, '--mtn-far-1'), (1, '--mtn-far-2')]))
    o.append(lg(px + 'g-mtn-near', [(0, '--mtn-near-1'), (1, '--mtn-near-2')]))
    o.append(f'<linearGradient id="{px}g-haze" x1="0" y1="0" x2="0" y2="1">'
             '<stop offset="0" style="stop-color:var(--haze);stop-opacity:0"/>'
             '<stop offset=".55" style="stop-color:var(--haze);stop-opacity:.75"/>'
             '<stop offset="1" style="stop-color:var(--haze);stop-opacity:0"/></linearGradient>')
    o.append(lg(px + 'g-far', [(0, '--far-lit-1'), (1, '--far-lit-2')]))
    o.append(lg(px + 'g-far-sh', [(0, '--far-sh-1'), (1, '--far-sh-2')], x2=1, y2=.3))
    o.append(lg(px + 'g-mid', [(0, '--mid-lit-1'), (1, '--mid-lit-2')]))
    o.append(lg(px + 'g-mid-sh', [(0, '--mid-sh-1'), (1, '--mid-sh-2')], x2=1, y2=.35))
    o.append(lg(px + 'g-near', [(0, '--near-lit-1'), (.55, '--near-lit-2'), (1, '--near-lit-3')]))
    o.append(lg(px + 'g-near-sh', [(0, '--near-sh-1'), (1, '--near-sh-2')], x2=1, y2=.35))
    o.append(f'<radialGradient id="{px}g-glow"><stop offset="0" style="stop-color:var(--glow);stop-opacity:var(--glow-opacity)"/><stop offset="1" style="stop-color:var(--glow);stop-opacity:0"/></radialGradient>')
    o.append(f'<clipPath id="{px}c-near"><path d="{NEAR}"/></clipPath>')
    o.append(f'<clipPath id="{px}c-mid"><path d="{MID}"/></clipPath>')
    o.append('</defs>')
    if mirror:
        o.append('<g transform="matrix(-1 0 0 1 1440 0)">')

    o.append(f'<path d="{MTN_FAR}" fill="url(#{px}g-mtn-far)"/>')
    o.append(f'<path d="{MTN_NEAR}" fill="url(#{px}g-mtn-near)"/>')
    o.append(f'<rect x="0" y="150" width="1440" height="120" fill="url(#{px}g-haze)"/>')

    o.append(f'<path d="{FAR}" fill="url(#{px}g-far)"/>')
    for d in FAR_SH:
        o.append(f'<path d="{d}" fill="url(#{px}g-far-sh)"/>')

    o.append(f'<path d="{MID}" fill="url(#{px}g-mid)"/>')
    rip = []
    for x0, x1, seed in ((0, 150, 1), (480, 610, 2), (1010, 1270, 3)):
        rip += ripples(MID, x0 - 40, x1 + 10, [10, 22, 36, 52], amp=1.4, step=12, seed=seed)
    if detail: o.append(f'<g class="ripples ripples-mid" clip-path="url(#{px}c-mid)">' + ''.join(f'<path d="{d}"/>' for d in rip) + '</g>')
    o.append(f'<g clip-path="url(#{px}c-mid)">'
             f'<ellipse cx="80" cy="330" rx="170" ry="46" fill="url(#{px}g-glow)"/>'
             f'<ellipse cx="540" cy="318" rx="150" ry="44" fill="url(#{px}g-glow)"/>'
             f'<ellipse cx="1170" cy="318" rx="190" ry="46" fill="url(#{px}g-glow)"/></g>')
    for d in MID_SH:
        o.append(f'<path d="{d}" fill="url(#{px}g-mid-sh)"/>')
    o.append('<g class="rim rim-mid">' + ''.join(f'<path d="{d}"/>' for d in MID_CRESTS) + '</g>')

    o.append(f'<path d="{NEAR}" fill="url(#{px}g-near)"/>')
    rip = []
    rip += ripples(NEAR, -10, 420, [12, 26, 43, 63, 86, 112, 141, 173], amp=2.2, step=13, seed=0.4)
    rip += ripples(NEAR, 640, 1090, [12, 27, 45, 66, 90, 117, 147, 180], amp=2.2, step=13, seed=2.1)
    rip += ripples(NEAR, 1290, 1450, [10, 24, 41, 61, 84, 110], amp=2, step=13, seed=3.3)
    if detail: o.append(f'<g class="ripples ripples-near" clip-path="url(#{px}c-near)">' + ''.join(f'<path d="{d}"/>' for d in rip) + '</g>')
    o.append(f'<g clip-path="url(#{px}c-near)">'
             f'<ellipse cx="270" cy="410" rx="260" ry="80" fill="url(#{px}g-glow)"/>'
             f'<ellipse cx="930" cy="392" rx="250" ry="78" fill="url(#{px}g-glow)"/>'
             f'<ellipse cx="1420" cy="440" rx="150" ry="60" fill="url(#{px}g-glow)"/></g>')
    for d in NEAR_SH:
        o.append(f'<path d="{d}" fill="url(#{px}g-near-sh)"/>')
    o.append('<g class="rim rim-near">' + ''.join(f'<path d="{d}"/>' for d in NEAR_CRESTS + NEAR_LIT_EDGES) + '</g>')
    if mirror:
        o.append('</g>')
    o.append('</svg>')
    return '\n'.join(o)

if __name__ == '__main__':
    svg = build()
    svg2 = build(px='d-', detail=False, mirror=True, cls='land land--dusk')
    if len(sys.argv) > 1:
        path = sys.argv[1]
        html = open(path).read()
        html = re.sub(r'<!--LAND-->.*?<!--/LAND-->', lambda m: '<!--LAND-->\n' + svg + '\n<!--/LAND-->', html, flags=re.S)
        html = re.sub(r'<!--LAND2-->.*?<!--/LAND2-->', lambda m: '<!--LAND2-->\n' + svg2 + '\n<!--/LAND2-->', html, flags=re.S)
        open(path, 'w').write(html)
    else:
        print(svg)
