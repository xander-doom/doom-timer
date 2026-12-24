"""Builds the App Store screenshot banner: one wide canvas with a flowing green line, sliced into 1320x2868 panels."""
import base64, math, subprocess, os

S = '/private/tmp/claude-502/s/230729019735/scratchpad'
R = S + '/raw2'
OUT = '/Users/xander/dev/doom-timer/store/screenshots'
PW, PH = 1320, 2868
N = 7
W = PW * N
GREEN = '#22C55E'
RED = '#EF4444'
FONT = 'System Font'


def b64(path):
    return 'data:image/png;base64,' + base64.b64encode(open(path, 'rb').read()).decode()


def smooth_path(pts):
    """Catmull-Rom through pts, as cubic Beziers."""
    d = f'M{pts[0][0]:.0f} {pts[0][1]:.0f}'
    for i in range(len(pts) - 1):
        p0 = pts[i - 1] if i > 0 else pts[i]
        p1, p2 = pts[i], pts[i + 1]
        p3 = pts[i + 2] if i + 2 < len(pts) else p2
        c1 = (p1[0] + (p2[0] - p0[0]) / 6, p1[1] + (p2[1] - p0[1]) / 6)
        c2 = (p2[0] - (p3[0] - p1[0]) / 6, p2[1] - (p3[1] - p1[1]) / 6)
        d += f' C{c1[0]:.0f} {c1[1]:.0f} {c2[0]:.0f} {c2[1]:.0f} {p2[0]:.0f} {p2[1]:.0f}'
    return d


def catmull_points(pts, steps=60):
    out = []
    for i in range(len(pts) - 1):
        p0 = pts[i - 1] if i > 0 else pts[i]
        p1, p2 = pts[i], pts[i + 1]
        p3 = pts[i + 2] if i + 2 < len(pts) else p2
        for k in range(steps):
            t = k / steps
            t2, t3 = t * t, t * t * t
            out.append(tuple(0.5 * ((2 * p1[j]) + (-p0[j] + p2[j]) * t + (2 * p0[j] - 5 * p1[j] + 4 * p2[j] - p3[j]) * t2
                                    + (-p0[j] + 3 * p1[j] - 3 * p2[j] + p3[j]) * t3) for j in range(2)))
    out.append(pts[-1])
    return out


def calligraphy_path(pts, thin=26, thick=170, nib_deg=35):
    """A broad-nib stroke: the ribbon is thickest where the line moves across the nib and thinnest along it."""
    c = catmull_points(pts)
    nib = math.radians(nib_deg)
    left, right = [], []
    for i, (x, y) in enumerate(c):
        a = c[max(0, i - 1)]
        b = c[min(len(c) - 1, i + 1)]
        dx, dy = b[0] - a[0], b[1] - a[1]
        ang = math.atan2(dy, dx)
        w = thin + (thick - thin) * abs(math.sin(ang - nib))
        nx, ny = -dy, dx
        ln = math.hypot(nx, ny) or 1
        nx, ny = nx / ln, ny / ln
        left.append((x + nx * w / 2, y + ny * w / 2))
        right.append((x - nx * w / 2, y - ny * w / 2))
    ring = left + right[::-1]
    return 'M' + ' L'.join(f'{x:.1f} {y:.1f}' for x, y in ring) + ' Z'


# The line: enters low on panel 1, loops under the headline, then weaves behind each phone.
LINE = [(-200, 2500), (300, 2350), (700, 2650), (1150, 2250), (1500, 1350), (1900, 900),
        (2500, 1250), (2900, 2300), (3400, 2650), (3900, 1900), (4300, 1100), (4800, 1500),
        (5300, 2550), (5800, 2400), (6300, 1300), (6900, 1000), (7500, 1800), (8000, 2600),
        (8600, 2200), (9000, 1200), (9500, 1000)]

parts = []


def text(x, y, s, size, weight=800, fill='#fff', spacing=0, anchor='middle', opacity=1):
    parts.append(f'<text x="{x}" y="{y}" text-anchor="{anchor}" font-family="{FONT}" font-weight="{weight}" '
                 f'font-size="{size}" letter-spacing="{spacing}" fill="{fill}" fill-opacity="{opacity}">{s}</text>')


def phone(img, cx, top, scale=0.72, ident=''):
    w, h = PW * scale, PH * scale
    x = cx - w / 2
    r = 160 * scale
    bez = 14
    parts.append(f'<rect x="{x - bez}" y="{top - bez}" width="{w + 2 * bez}" height="{h + 2 * bez}" rx="{r + bez}" '
                 f'fill="#0A0A0A" stroke="#2A2A2E" stroke-width="3" filter="url(#shadow)"/>')
    parts.append(f'<clipPath id="c{ident}"><rect x="{x}" y="{top}" width="{w}" height="{h}" rx="{r}"/></clipPath>')
    parts.append(f'<image href="{b64(img)}" x="{x}" y="{top}" width="{w}" height="{h}" clip-path="url(#c{ident})"/>')
    return x, top, w, h


def headline(panel, lines, y0=300, size=124, sub=None):
    cx = panel * PW + PW / 2
    for i, l in enumerate(lines):
        text(cx, y0 + i * (size * 1.08), l, size, spacing=size * 0.08)
    if sub:
        y = y0 + len(lines) * size * 1.08 - size * 0.35 + 70
        for j, sl in enumerate(sub):
            text(cx, y + j * 62, sl, 46, weight=500, fill='#A1A1AA')


# Background and the red brush line (glow underneath, crisp ribbon on top).
d = calligraphy_path(LINE)
parts.append(f'<rect width="{W}" height="{PH}" fill="#000"/>')
parts.append(f'<path d="{d}" fill="{RED}" opacity=".45" filter="url(#blur)"/>')
parts.append(f'<path d="{d}" fill="{RED}"/>')

# 1. Free. No ads. Forever.
cx = PW / 2
parts.append(f'<clipPath id="icon"><rect x="{cx - 170}" y="380" width="340" height="340" rx="76"/></clipPath>')
parts.append(f'<rect x="{cx - 174}" y="376" width="348" height="348" rx="80" fill="#000" stroke="#2A2A2E" stroke-width="4" filter="url(#shadow)"/>')
parts.append(f'<image href="{b64(R + "/icon.png")}" x="{cx - 170}" y="380" width="340" height="340" clip-path="url(#icon)"/>')
text(cx, 880, '<tspan fill="#EF4444">DOOM</tspan> TIMER', 64, spacing=18)
for i, word in enumerate(['FREE.', 'NO ADS.', 'FOREVER.']):
    text(cx, 1260 + i * 215, word, 200, spacing=14)

# 2. Simple
headline(1, ['SIMPLE'], sub=['Tap to pause. Double-tap to skip.'])
phone(R + '/work.png', 1 * PW + PW / 2, 640, ident='2')

# 3. Build your workout
headline(2, ['BUILD YOUR', 'WORKOUT'], y0=250, sub=['Interval, Tabata, EMOM, and more.'])
phone(R + '/create.png', 2 * PW + PW / 2, 700, ident='3')

# 4. Custom timers
headline(3, ['CUSTOM', 'TIMERS'], y0=250, sub=['Name every step. Repeat the whole set.'])
phone(R + '/custom.png', 3 * PW + PW / 2, 700, ident='4')

# 5. Track your progress
headline(4, ['TRACK YOUR', 'PROGRESS'], y0=250, sub=['Every workout logged, with your notes.'])
phone(R + '/history.png', 4 * PW + PW / 2, 700, ident='5')

# 6–7. Always in view: Lock Screen and Dynamic Island, with the cue caption on the second panel.
headline(5, ['ALWAYS', 'IN VIEW'], y0=250, sub=['Live on your Lock Screen.'])
phone(R + '/lock_clean.png', 5 * PW + PW / 2, 700, ident='6')

headline(6, ['INCLUDING', 'WARNING CUES'], y0=250, size=112,
         sub=['15 seconds before the next interval,', 'live in the Dynamic Island.'])
x, top, w, h = phone(R + '/island.png', 6 * PW + PW / 2, 760, ident='7')
# Enlarged Dynamic Island callout.
crop = S + '/island_crop2.png'
subprocess.run(['magick', R + '/island.png', '-crop', '760x150+280+16', '+repage', crop], check=True)
cw, ch = 760 * 1.4, 150 * 1.4
ccx, ccy = 6 * PW + (PW - cw) / 2, top + 260
parts.append(f'<rect x="{ccx - 14}" y="{ccy - 14}" width="{cw + 28}" height="{ch + 28}" rx="{(ch + 28) / 2}" fill="#000" '
             f'stroke="{RED}" stroke-width="5" filter="url(#shadow)"/>')
parts.append(f'<clipPath id="isl"><rect x="{ccx}" y="{ccy}" width="{cw}" height="{ch}" rx="{ch / 2}"/></clipPath>')
parts.append(f'<image href="{b64(crop)}" x="{ccx}" y="{ccy}" width="{cw}" height="{ch}" clip-path="url(#isl)"/>')

svg = (f'<svg xmlns="http://www.w3.org/2000/svg" width="{W}" height="{PH}" viewBox="0 0 {W} {PH}">'
       f'<defs><filter id="blur" x="-10%" y="-50%" width="120%" height="200%"><feGaussianBlur stdDeviation="40"/></filter>'
       f'<filter id="shadow" x="-20%" y="-20%" width="140%" height="140%"><feDropShadow dx="0" dy="24" stdDeviation="30" flood-color="#000" flood-opacity=".85"/></filter></defs>'
       + ''.join(parts) + '</svg>')
open(S + '/banner.svg', 'w').write(svg)
subprocess.run(['rsvg-convert', S + '/banner.svg', '-o', S + '/banner.png'], check=True)

for f in os.listdir(OUT):
    if f.endswith('.png'):
        os.remove(os.path.join(OUT, f))
names = ['1_free', '2_simple', '3_build', '4_custom', '5_progress', '6_lockscreen', '7_island']
for i, n in enumerate(names):
    subprocess.run(['magick', S + '/banner.png', '-crop', f'{PW}x{PH}+{i * PW}+0', '+repage',
                    '-background', 'black', '-alpha', 'remove', '-alpha', 'off', f'PNG24:{OUT}/{n}.png'], check=True)
subprocess.run(['magick', S + '/banner.png', '-resize', '16%', S + '/banner_small.png'], check=True)
print('ok')
