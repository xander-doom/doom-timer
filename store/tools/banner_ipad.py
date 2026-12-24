"""Builds the 13" iPad App Store screenshots: one wide canvas with the red brush line, sliced into 2064x2752 panels.

Raw captures (2064x2752 from the iPad Pro 13" simulator, landscape one rotated to 2752x2064) are read from RAW.
"""
import base64, math, subprocess, os, sys

RAW = sys.argv[1] if len(sys.argv) > 1 else '/private/tmp/claude-502/s/230729019735/scratchpad/rawpad'
WORK = os.path.dirname(RAW)
ROOT = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
OUT = os.path.join(ROOT, 'store/screenshots/ipad13')
ICON = os.path.join(ROOT, 'DoomTimer/Assets.xcassets/AppIcon.appiconset/AppIcon.png')
PW, PH = 2064, 2752
N = 7
W = PW * N
RED = '#EF4444'
FONT = 'System Font'


def b64(path):
    return 'data:image/png;base64,' + base64.b64encode(open(path, 'rb').read()).decode()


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


def calligraphy_path(pts, thin=34, thick=230, nib_deg=35):
    """A broad-nib stroke: thickest where the line moves across the nib, thinnest along it."""
    c = catmull_points(pts)
    nib = math.radians(nib_deg)
    left, right = [], []
    for i, (x, y) in enumerate(c):
        a, b = c[max(0, i - 1)], c[min(len(c) - 1, i + 1)]
        dx, dy = b[0] - a[0], b[1] - a[1]
        w = thin + (thick - thin) * abs(math.sin(math.atan2(dy, dx) - nib))
        ln = math.hypot(dx, dy) or 1
        nx, ny = -dy / ln, dx / ln
        left.append((x + nx * w / 2, y + ny * w / 2))
        right.append((x - nx * w / 2, y - ny * w / 2))
    return 'M' + ' L'.join(f'{x:.1f} {y:.1f}' for x, y in left + right[::-1]) + ' Z'


# Same flow as the iPhone banner, stretched to the iPad canvas.
LINE = [(x * PW / 1320, y * PH / 2868) for x, y in [
    (-200, 2500), (300, 2350), (700, 2650), (1150, 2250), (1500, 1350), (1900, 900),
    (2500, 1250), (2900, 2300), (3400, 2650), (3900, 1900), (4300, 1100), (4800, 1500),
    (5300, 2550), (5800, 2400), (6300, 1300), (6900, 1000), (7500, 1800), (8000, 2600),
    (8600, 2200), (9000, 1200), (9500, 1000)]]

parts = []


def text(x, y, s, size, weight=800, fill='#fff', spacing=0):
    parts.append(f'<text x="{x}" y="{y}" text-anchor="middle" font-family="{FONT}" font-weight="{weight}" '
                 f'font-size="{size}" letter-spacing="{spacing}" fill="{fill}">{s}</text>')


def ipad(img, cx, top, w, h, ident):
    """An iPad: even black bezel, gently rounded corners."""
    x = cx - w / 2
    r = 0.03 * min(w, h)
    bez = 0.028 * min(w, h)
    parts.append(f'<rect x="{x - bez}" y="{top - bez}" width="{w + 2 * bez}" height="{h + 2 * bez}" rx="{r + bez}" '
                 f'fill="#0A0A0A" stroke="#2A2A2E" stroke-width="4" filter="url(#shadow)"/>')
    parts.append(f'<clipPath id="c{ident}"><rect x="{x}" y="{top}" width="{w}" height="{h}" rx="{r}"/></clipPath>')
    parts.append(f'<image href="{b64(img)}" x="{x}" y="{top}" width="{w}" height="{h}" clip-path="url(#c{ident})"/>')


def portrait(panel, name, top=760, scale=0.66):
    ipad(os.path.join(RAW, name), panel * PW + PW / 2, top, PW * scale, PH * scale, panel)


def headline(panel, lines, y0=330, size=176, sub=None):
    cx = panel * PW + PW / 2
    for i, l in enumerate(lines):
        text(cx, y0 + i * (size * 1.08), l, size, spacing=size * 0.08)
    if sub:
        y = y0 + len(lines) * size * 1.08 - size * 0.35 + 100
        for j, sl in enumerate(sub):
            text(cx, y + j * 88, sl, 64, weight=500, fill='#A1A1AA')


d = calligraphy_path(LINE)
parts.append(f'<rect width="{W}" height="{PH}" fill="#000"/>')
parts.append(f'<path d="{d}" fill="{RED}" opacity=".45" filter="url(#blur)"/>')
parts.append(f'<path d="{d}" fill="{RED}"/>')

# 1. Free. No ads. Forever.
cx, s = PW / 2, 460
parts.append(f'<clipPath id="icon"><rect x="{cx - s / 2}" y="380" width="{s}" height="{s}" rx="{s * 0.2237}"/></clipPath>')
parts.append(f'<rect x="{cx - s / 2 - 5}" y="375" width="{s + 10}" height="{s + 10}" rx="{s * 0.2237 + 5}" fill="#000" '
             f'stroke="#2A2A2E" stroke-width="5" filter="url(#shadow)"/>')
parts.append(f'<image href="{b64(ICON)}" x="{cx - s / 2}" y="380" width="{s}" height="{s}" clip-path="url(#icon)"/>')
text(cx, 1030, '<tspan fill="#EF4444">DOOM</tspan> TIMER', 92, spacing=26)
for i, word in enumerate(['FREE.', 'NO ADS.', 'FOREVER.']):
    text(cx, 1480 + i * 300, word, 280, spacing=20)

# 2–6. Portrait screens.
headline(1, ['SIMPLE'], sub=['Tap to pause. Double-tap to skip.'])
portrait(1, 'work_c.png', top=700)

headline(2, ['ALL YOUR', 'TIMERS'], y0=280, sub=['Intervals, Tabata, EMOM, circuits and more.'])
portrait(2, 'list_c.png')

headline(3, ['BUILD YOUR', 'WORKOUT'], y0=280, sub=['Pick a type, set the times, go.'])
portrait(3, 'create_c.png')

headline(4, ['CUSTOM', 'TIMERS'], y0=280, sub=['Name every step. Repeat the whole set.'])
portrait(4, 'custom_c.png')

headline(5, ['TRACK YOUR', 'PROGRESS'], y0=280, sub=['Every workout logged, with your notes.'])
portrait(5, 'history_c.png')

# 7. Landscape.
headline(6, ['MADE FOR THE', 'BIG SCREEN'], y0=280, sub=['Prop it up and see it from across the room.'])
lw = PW * 0.86
ipad(os.path.join(RAW, 'land_c.png'), 6 * PW + PW / 2, 1020, lw, lw * 2064 / 2752, 'land')

svg = (f'<svg xmlns="http://www.w3.org/2000/svg" width="{W}" height="{PH}" viewBox="0 0 {W} {PH}">'
       f'<defs><filter id="blur" x="-10%" y="-50%" width="120%" height="200%"><feGaussianBlur stdDeviation="55"/></filter>'
       f'<filter id="shadow" x="-20%" y="-20%" width="140%" height="140%"><feDropShadow dx="0" dy="30" stdDeviation="40" flood-color="#000" flood-opacity=".85"/></filter></defs>'
       + ''.join(parts) + '</svg>')
svg_path, png_path = os.path.join(WORK, 'banner_ipad.svg'), os.path.join(WORK, 'banner_ipad.png')
open(svg_path, 'w').write(svg)
subprocess.run(['rsvg-convert', svg_path, '-o', png_path], check=True)

os.makedirs(OUT, exist_ok=True)
names = ['1_free', '2_simple', '3_timers', '4_build', '5_custom', '6_progress', '7_bigscreen']
for i, n in enumerate(names):
    subprocess.run(['magick', png_path, '-crop', f'{PW}x{PH}+{i * PW}+0', '+repage',
                    '-background', 'black', '-alpha', 'remove', '-alpha', 'off', f'PNG24:{OUT}/{n}.png'], check=True)
subprocess.run(['magick', png_path, '-resize', '11%', os.path.join(ROOT, 'store/banner_preview_ipad.png')], check=True)
print('ok')
