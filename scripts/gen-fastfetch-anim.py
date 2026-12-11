#!/usr/bin/env python3
"""NoxOS fastfetch logosunu ve animasyon karelerini, logonun SVG yollarından üretir (GIF -> ASCII çevirisinin çevrimdışı hali).

Animasyon, assets/logo/boot-animation.html koreografisinin kısaltılmış tek turudur: hilal (yörünge) cubic-bezier(.65,0,.35,1)
eğrisiyle bir tam tur döner; yıldız ve iğneler bir kez "nefes alır". Her kare, 80x36 pikselli bir ızgaradan 2x2 çeyrek-blok
karakterlere (▘▝▀▖▌▞▛▗▚▐▜▄▙▟█) çevrilir: 40 sütun x 18 satır, tek renk (beyaz). İlk ve son kare dinlenme pozudur ve statik
logoyla (noxos.ascii) birebir aynıdır, bu yüzden oynatıcı geçişi görünmez.

Kullanım: gen-fastfetch-anim.py ASCII_ÇIKTISI KARE_DOSYASI [kare_sayısı]
Gereksinim: Pillow, numpy ve scripts/gen-plymouth-theme.py (yol çözücü); yalnızca geliştirici makinesinde çalışır, çıktılar depoya girer.
"""
import importlib.machinery
import importlib.util
import math
import sys
from pathlib import Path

import numpy as np
from PIL import Image, ImageDraw

COLS, ROWS = 40, 18            # karakter hücresi; piksel ızgarası 2x2 çeyrek bloktan: 80 x 36
PW, PH = COLS * 2, ROWS * 2
SSX, SSY = 8, 16               # piksel başına alt örnek (birim başına kare alt örnekler: 10/8 = 20/16)
THRESHOLD = 0.5
DEFAULT_FRAMES = 108           # 60 kare/sn'de 1,8 sn

# Çeyrek-blok karakterleri: bit sırası (sol-üst=1, sağ-üst=2, sol-alt=4, sağ-alt=8).
QUAD = " ▘▝▀▖▌▞▛▗▚▐▜▄▙▟█"

_here = Path(__file__).resolve().parent
_loader = importlib.machinery.SourceFileLoader("gen_plymouth_theme", str(_here / "gen-plymouth-theme.py"))
_spec = importlib.util.spec_from_loader(_loader.name, _loader)
_gp = importlib.util.module_from_spec(_spec)
_loader.exec_module(_gp)
flatten = _gp.flatten

ORBIT = [p for d in _gp.ORBIT for p in flatten(d)]
NEEDLES = [p for d in _gp.NEEDLES for p in flatten(d)]
STAR = [p for d in _gp.STAR for p in flatten(d)]
CX = CY = 500.0
BOX = (100.0, 140.0, 900.0, 860.0)   # logo alanı (SVG birimi): 800 x 720; piksel 10 x 20 birim


def bezier(p, x1, y1, x2, y2):
    """CSS cubic-bezier: x ekseni p için y (Newton)."""
    t = min(max(p, 0.0), 1.0)
    for _ in range(8):
        u = 1 - t
        x = 3 * u * u * t * x1 + 3 * u * t * t * x2 + t ** 3
        dx = 3 * u * u * x1 + 6 * u * t * (x2 - x1) + 3 * t * t * (1 - x2)
        if abs(dx) > 1e-6:
            t -= (x - p) / dx
        t = min(max(t, 0.0), 1.0)
    u = 1 - t
    return 3 * u * u * t * y1 + 3 * u * t * t * y2 + t ** 3


def transform(poly, angle, scale):
    c, s = math.cos(angle), math.sin(angle)
    out = []
    for x, y in poly:
        dx, dy = (x - CX) * scale, (y - CY) * scale
        out.append((CX + dx * c - dy * s, CY + dx * s + dy * c))
    return out


def mask_for(polys):
    w, h = PW * SSX, PH * SSY
    kx, ky = w / (BOX[2] - BOX[0]), h / (BOX[3] - BOX[1])
    im = Image.new("1", (w, h), 0)
    draw = ImageDraw.Draw(im)
    for poly in polys:
        draw.polygon([((x - BOX[0]) * kx, (y - BOX[1]) * ky) for x, y in poly], fill=1)
    a = np.array(im, dtype=np.float32).reshape(PH, SSY, PW, SSX).mean(axis=(1, 3))
    return a >= THRESHOLD


def render(t):
    """t: 0..1 tek tur. Döndürülen: ROWS satırlık metin listesi (çeyrek bloklar)."""
    angle = 2 * math.pi * bezier(t, 0.65, 0, 0.35, 1)
    breath = 0.5 - 0.5 * math.cos(2 * math.pi * t)
    mask = np.zeros((PH, PW), dtype=bool)
    mask |= mask_for([transform(p, angle, 1 + 0.035 * breath) for p in ORBIT])
    mask |= mask_for([transform(p, 0.0, 1 + 0.05 * breath) for p in NEEDLES])
    mask |= mask_for([transform(p, 0.0, 0.94 + 0.16 * breath) for p in STAR])
    rows = []
    for r in range(ROWS):
        line = []
        for c in range(COLS):
            tl, tr = mask[2 * r, 2 * c], mask[2 * r, 2 * c + 1]
            bl, br = mask[2 * r + 1, 2 * c], mask[2 * r + 1, 2 * c + 1]
            line.append(QUAD[int(tl) | int(tr) << 1 | int(bl) << 2 | int(br) << 3])
        rows.append("".join(line))
    return rows


def main():
    if len(sys.argv) not in (3, 4):
        sys.exit(__doc__)
    ascii_path, frames_path = Path(sys.argv[1]), Path(sys.argv[2])
    n = int(sys.argv[3]) if len(sys.argv) == 4 else DEFAULT_FRAMES

    rest = render(0.0)
    # fastfetch logosu: her satır $1 (beyaz) ile başlar; sondaki boşluklar atılır.
    ascii_path.write_text("".join(f"$1{row.rstrip()}\n" for row in rest), encoding="utf-8", newline="\n")

    frames = []
    for i in range(n):
        rows = rest if i in (0, n - 1) else render(i / (n - 1))
        # Her satır tam genişlikte yeniden çizilir (önceki karenin izi kalmasın). İmleç logonun ilk satırının 3. sütununda.
        body = "\x1b[1B\x1b[3G".join("\x1b[37m" + row + "\x1b[0m" for row in rows)
        frames.append("\x1b[3G" + body)
    frames_path.write_text("\f".join(frames), encoding="utf-8", newline="")
    unique = len(set(frames))
    print(f"{n} kare ({unique} farklı), {sum(map(len, frames))} karakter, {ROWS} satır x {COLS} sütun")


if __name__ == "__main__":
    main()
