#!/usr/bin/env python3
"""NoxOS Plymouth temasının görsellerini üretir (assets/logo/boot-animation.html simülatörünün Plymouth karşılığı).

Plymouth betiği şekil çizemez, yalnızca PNG yerleştirip döndürüp ölçekleyebilir. Bu yüzden simülatördeki SVG katmanları
(yörünge, iğneler, yıldız, yazı) ayrı PNG'ler olarak, dalgalı yükleme çubuğu ise bir döngünün tüm kareleri olarak çizilir.
Betik (noxos.script) katmanları her yenilemede dönüştürür; çubuk karelerini sırayla değiştirir.

Kullanım: gen-plymouth-theme.py ÇIKTI_DİZİNİ        (Pillow ve numpy gerekir; yalnızca geliştirici makinesinde çalışır,
çıktılar depoya girer, imaj derlemesi bu betiği çalıştırmaz.)
"""
import math
import re
import sys
from pathlib import Path

import numpy as np
from PIL import Image, ImageDraw

SCALE = 0.45          # SVG birimi -> piksel (logo 800x950 birim = 360x428 px)
SS = 4                # süper örnekleme (yumuşatma)
FRAMES = 125          # çubuk döngüsü: 2600 ms, 125 kare (~48 kare/sn)
CYCLE_MS = 2600

ORBIT = ["M 724.45 322.74 A 286.00 286.00 0 0 0 226.79 584.57 A 340.15 340.15 0 0 1 724.45 322.74 Z",
         "M 275.55 677.26 A 286.00 286.00 0 0 0 773.21 415.43 A 340.15 340.15 0 0 1 275.55 677.26 Z"]
NEEDLES = ["M 875.0,285.0 L 599.0,419.0 L 688.0,438.0 Z", "M 404.0,581.0 L 310.0,563.0 L 124.0,710.0 Z"]
STAR = ["M 500.00 404.00 Q 511.40 488.60 596.00 500.00 Q 511.40 511.40 500.00 596.00 "
        "Q 488.60 511.40 404.00 500.00 Q 488.60 488.60 500.00 404.00 Z"]
# (x_çevirisi, yol) — simülatördeki glifler: translate(x, 990) scale(0.18571, -0.18571)
GLYPHS = [
    (171.79, "M66 0V700H317L456 90H474V700H604V0H353L214 610H196V0Z"),
    (312.22, "M306 -14Q232 -14 173.0 16.0Q114 46 80.0 103.0Q46 160 46 240V256Q46 336 80.0 393.0Q114 450 173.0 480.0Q232 510 306 510Q380 510 439.0 480.0Q498 450 532.0 393.0Q566 336 566 256V240Q566 160 532.0 103.0Q498 46 439.0 16.0Q380 -14 306 -14ZM306 98Q364 98 402.0 135.5Q440 173 440 243V253Q440 323 402.5 360.5Q365 398 306 398Q248 398 210.0 360.5Q172 323 172 253V243Q172 173 210.0 135.5Q248 98 306 98Z"),
    (441.88, "M26 0 206 250 28 496H174L287 331H305L418 496H564L386 250L566 0H418L305 167H287L174 0Z"),
    (567.82, "M338 -14Q206 -14 128.0 58.5Q50 131 50 266V434Q50 569 128.0 641.5Q206 714 338 714Q470 714 548.0 641.5Q626 569 626 434V266Q626 131 548.0 58.5Q470 -14 338 -14ZM338 104Q412 104 453.0 147.0Q494 190 494 262V438Q494 510 453.0 553.0Q412 596 338 596Q265 596 223.5 553.0Q182 510 182 438V262Q182 190 223.5 147.0Q265 104 338 104Z"),
    (709.36, "M309 -14Q228 -14 166.0 15.0Q104 44 69.0 98.0Q34 152 34 228V256H164V228Q164 165 203.0 133.5Q242 102 309 102Q377 102 410.5 129.0Q444 156 444 198Q444 227 427.5 245.0Q411 263 379.5 274.5Q348 286 303 296L280 301Q208 317 156.5 341.5Q105 366 77.5 406.0Q50 446 50 510Q50 574 80.5 619.5Q111 665 166.5 689.5Q222 714 297 714Q372 714 430.5 688.5Q489 663 522.5 612.5Q556 562 556 486V456H426V486Q426 526 410.5 550.5Q395 575 366.0 586.5Q337 598 297 598Q237 598 208.5 575.5Q180 553 180 514Q180 488 193.5 470.0Q207 452 234.0 440.0Q261 428 303 419L326 414Q401 398 456.5 373.0Q512 348 543.0 307.0Q574 266 574 202Q574 138 541.5 89.5Q509 41 449.5 13.5Q390 -14 309 -14Z"),
]
GLYPH_K = 0.18571


def arc_points(x0, y0, rx, ry, phi, large, sweep, x1, y1, steps=64):
    """SVG eliptik yay uç noktası -> merkez parametrelemesi -> noktalar (W3C ek F.6)."""
    if rx == 0 or ry == 0:
        return [(x1, y1)]
    phi = math.radians(phi)
    cp, sp = math.cos(phi), math.sin(phi)
    dx, dy = (x0 - x1) / 2, (y0 - y1) / 2
    x1p, y1p = cp * dx + sp * dy, -sp * dx + cp * dy
    rx, ry = abs(rx), abs(ry)
    lam = x1p ** 2 / rx ** 2 + y1p ** 2 / ry ** 2
    if lam > 1:
        rx, ry = rx * math.sqrt(lam), ry * math.sqrt(lam)
    num = rx ** 2 * ry ** 2 - rx ** 2 * y1p ** 2 - ry ** 2 * x1p ** 2
    den = rx ** 2 * y1p ** 2 + ry ** 2 * x1p ** 2
    co = math.sqrt(max(0.0, num / den)) * (-1 if large == sweep else 1)
    cxp, cyp = co * rx * y1p / ry, -co * ry * x1p / rx
    cx, cy = cp * cxp - sp * cyp + (x0 + x1) / 2, sp * cxp + cp * cyp + (y0 + y1) / 2

    def ang(ux, uy, vx, vy):
        a = math.atan2(ux * vy - uy * vx, ux * vx + uy * vy)
        return a

    t1 = ang(1, 0, (x1p - cxp) / rx, (y1p - cyp) / ry)
    dt = ang((x1p - cxp) / rx, (y1p - cyp) / ry, (-x1p - cxp) / rx, (-y1p - cyp) / ry)
    if not sweep and dt > 0:
        dt -= 2 * math.pi
    elif sweep and dt < 0:
        dt += 2 * math.pi
    pts = []
    for i in range(1, steps + 1):
        t = t1 + dt * i / steps
        ex, ey = rx * math.cos(t), ry * math.sin(t)
        pts.append((cp * ex - sp * ey + cx, sp * ex + cp * ey + cy))
    return pts


def flatten(d):
    """Mutlak M/L/H/V/Q/A/Z komutlarını alt yol (çokgen) listesine çevirir."""
    tokens = re.findall(r"[MLHVQAZ]|-?\d*\.?\d+(?:e-?\d+)?", d)
    subpaths, cur, i = [], [], 0
    x = y = sx = sy = 0.0
    cmd = None

    def num():
        nonlocal i
        v = float(tokens[i])
        i += 1
        return v

    while i < len(tokens):
        if tokens[i].isalpha():
            cmd = tokens[i]
            i += 1
            if cmd == "Z":
                if cur:
                    subpaths.append(cur)
                cur, x, y = [], sx, sy
                continue
        if cmd == "M":
            if cur:
                subpaths.append(cur)
            x, y = num(), num()
            sx, sy = x, y
            cur = [(x, y)]
            cmd = "L"
        elif cmd == "L":
            x, y = num(), num()
            cur.append((x, y))
        elif cmd == "H":
            x = num()
            cur.append((x, y))
        elif cmd == "V":
            y = num()
            cur.append((x, y))
        elif cmd == "Q":
            cx, cy, ex, ey = num(), num(), num(), num()
            for k in range(1, 17):
                t = k / 16
                cur.append(((1 - t) ** 2 * x + 2 * (1 - t) * t * cx + t * t * ex,
                            (1 - t) ** 2 * y + 2 * (1 - t) * t * cy + t * t * ey))
            x, y = ex, ey
        elif cmd == "A":
            rx, ry, rot, large, sweep, ex, ey = num(), num(), num(), int(num()), int(num()), num(), num()
            cur.extend(arc_points(x, y, rx, ry, rot, large, sweep, ex, ey))
            x, y = ex, ey
        else:
            raise ValueError(f"desteklenmeyen komut: {cmd}")
    if cur:
        subpaths.append(cur)
    return subpaths


def fill_even_odd(polys, box, size):
    """polys: SVG koordinatlı çokgenler. box: (x0,y0,x1,y1) SVG alanı. Çıktı: RGBA beyaz, yumuşatılmış."""
    x0, y0, x1, y1 = box
    w, h = round((x1 - x0) * SCALE), round((y1 - y0) * SCALE)
    mask = np.zeros((h * SS, w * SS), dtype=bool)
    for poly in polys:
        im = Image.new("1", (w * SS, h * SS), 0)
        ImageDraw.Draw(im).polygon([((px - x0) * SCALE * SS, (py - y0) * SCALE * SS) for px, py in poly], fill=1)
        mask ^= np.array(im, dtype=bool)
    alpha = Image.fromarray((mask * 255).astype(np.uint8), "L").resize((w, h), Image.BOX)
    out = Image.new("RGBA", (w, h), (255, 255, 255, 0))
    out.putalpha(alpha)
    return out


def wave_path(tail, head, phase):
    """Simülatördeki dalga yolu: 10 birimlik yarım dalgalar, her biri bir Q eğrisi. Noktalara çevrilir."""
    pts, x = [], tail
    while x < head:
        half = math.floor((x - phase) / 10 + 1e-10)
        end = min(head, phase + (half + 1) * 10)
        t0, t1 = (x - phase) / 10 - half, (end - phase) / 10 - half
        control = 6 if half % 2 == 0 else -6
        y0, y1 = 2 * control * t0 * (1 - t0), 2 * control * t1 * (1 - t1)
        cy = y0 + control * (1 - 2 * t0) * (end - x) / 10
        for k in range(0, 9):
            t = k / 8
            pts.append(((1 - t) ** 2 * x + 2 * (1 - t) * t * (x + end) / 2 + t * t * end,
                        (1 - t) ** 2 * y0 + 2 * (1 - t) * t * cy + t * t * y1))
        x = end
    return pts


def ease(progress):
    """Simülatördeki ease(): kübik Bezier (0.25,0.1)-(0.75,1) ters çözümü."""
    t = progress
    for _ in range(8):
        u = 1 - t
        xx = 0.75 * u * u * t + 0.75 * u * t * t + t ** 3
        t -= (xx - progress) / (0.75 * u * u + 2.25 * t * t)
    u = 1 - t
    return 0.3 * u * u * t + 3 * u * t * t + t ** 3


# Çubuk, logo koordinatlarında translate(147.06 1068) scale(2.941176) altında; bu birimde çizilir.
BAR_K = 2.941176
BAR_X0, BAR_X1, BAR_PAD_Y = -3.0, 243.0, 6.0   # birim cinsinden tuval


def bar_frame(u_ms):
    progress = min(max(0.0, u_ms) / 2400.0, 1.0)
    packet_tail = -48 + 294 * ease(progress)
    tail, head = max(2.0, packet_tail), min(238.0, packet_tail + 48)
    phase = ((u_ms + 900) % 1000) / 1000 * 20
    w = round((BAR_X1 - BAR_X0) * BAR_K * SCALE)
    h = round(2 * BAR_PAD_Y * BAR_K * SCALE)
    img = Image.new("RGBA", (w * SS, h * SS), (0, 0, 0, 0))
    draw = ImageDraw.Draw(img)
    stroke = 4 * BAR_K * SCALE * SS

    def px(pt):
        return ((pt[0] - BAR_X0) * BAR_K * SCALE * SS, (pt[1] + BAR_PAD_Y) * BAR_K * SCALE * SS)

    def line(points, color):
        pts = [px(p) for p in points]
        if len(pts) > 1:
            draw.line(pts, fill=color, width=round(stroke), joint="curve")
        r = stroke / 2
        for cx, cy in (pts[0], pts[-1]):
            draw.ellipse((cx - r, cy - r, cx + r, cy + r), fill=color)

    track = (0x49, 0x49, 0x49, 255)
    wave = wave_path(tail, head, phase) if head > tail else []
    if not wave:
        line([(2, 0), (238, 0)], track)
    else:
        if tail - 8 > 2:
            line([(2, 0), (tail - 8, 0)], track)
        if head + 8 < 238:
            line([(head + 8, 0), (238, 0)], track)
        line(wave, (255, 255, 255, 255))
    return img.resize((w, h), Image.LANCZOS)


def main():
    if len(sys.argv) != 2:
        sys.exit(__doc__)
    out = Path(sys.argv[1])
    out.mkdir(parents=True, exist_ok=True)
    sq = (100, 100, 900, 900)   # orbit/iğne/yıldız: merkezi (500,500) olan kare tuval (döndürme/ölçek için)
    fill_even_odd([p for d in ORBIT for p in flatten(d)], sq, None).save(out / "orbit.png", optimize=True)
    fill_even_odd([p for d in NEEDLES for p in flatten(d)], sq, None).save(out / "needles.png", optimize=True)
    fill_even_odd([p for d in STAR for p in flatten(d)], sq, None).save(out / "star.png", optimize=True)

    polys = []
    for tx, d in GLYPHS:
        for poly in flatten(d):
            polys.append([(tx + px * GLYPH_K, 990 - py * GLYPH_K) for px, py in poly])
    fill_even_odd(polys, (100, 860, 900, 1010), None).save(out / "wordmark.png", optimize=True)

    for i in range(FRAMES):
        bar_frame(CYCLE_MS * i / FRAMES).save(out / f"bar-{i:03d}.png", optimize=True)
    sample = bar_frame(0)
    print(f"görseller yazıldı: {out} (çubuk karesi {sample.size[0]}x{sample.size[1]}, {FRAMES} kare)")


if __name__ == "__main__":
    main()
