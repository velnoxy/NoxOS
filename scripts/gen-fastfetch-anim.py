#!/usr/bin/env python3
"""NoxOS fastfetch logosu için parlama animasyonu karelerini üretir.

Girdi: configs/fastfetch/noxos.ascii ($1/$2 renk işaretli). Çıktı: kare dosyası (kareler \\f ile ayrılır).
Her kare, logo hücrelerini bir kerede yeniden çizen bir kaçış dizisi dizisidir (imleç logonun ilk satırının
3. sütununda varsayılır; yukarı hareket oynatıcı tarafından eklenir). Renk yalnızca bandın içinde gerçek renk
(truecolor); bandın dışı terminal paletindeki adlı renk (cyan=36, blue=34) kalır, böylece ilk ve son kare
fastfetch'in statik çıktısıyla birebir aynıdır ve tema ne olursa olsun geçiş görünmez.

Kullanım: gen-fastfetch-anim.py GİRDİ.ascii ÇIKTI.frames [kare_sayısı]
"""
import math
import re
import sys

SLOT_SGR = {1: "36", 2: "34"}                       # fastfetch config: 1 cyan, 2 blue
BASE_RGB = {1: (0, 190, 210), 2: (50, 110, 235)}    # adlı renklerin yaklaşık truecolor karşılığı (yalnız band içinde)
HIGHLIGHT = {1: (215, 255, 255), 2: (200, 220, 255)}
SIGMA = 5.0          # parlama bandının genişliği (sütun birimi)
LEVELS = 24          # yoğunluk nicemleme: aynı renkli koşular birleşir, çıktı küçülür
THRESHOLD = 0.05     # altında adlı renk kullanılır


def parse(path):
    rows = []
    for raw in open(path, encoding="utf-8").read().splitlines():
        cells, slot, i = [], 1, 0
        while i < len(raw):
            m = re.match(r"\$([1-9])", raw[i:])
            if m:
                slot = int(m.group(1))
                i += 2
                continue
            cells.append((raw[i], slot))
            i += 1
        rows.append(cells)
    return rows


def smooth(t):
    return t * t * (3 - 2 * t)


def frame(rows, center):
    out = []
    for y, cells in enumerate(rows):
        line, last = [], None
        for x, (ch, slot) in enumerate(cells):
            if ch == " ":
                line.append(ch)
                continue
            u = x + 2.2 * y                          # karakterler ~2 kat uzun: bant yaklaşık 45 derece eğik görünür
            inten = math.exp(-(((u - center) / SIGMA) ** 2))
            inten = round(inten * LEVELS) / LEVELS
            if inten < THRESHOLD:
                sgr = SLOT_SGR[slot]
            else:
                k = inten ** 0.8
                r, g, b = (round(a + (c - a) * k) for a, c in zip(BASE_RGB[slot], HIGHLIGHT[slot]))
                sgr = f"38;2;{r};{g};{b}"
            if sgr != last:
                line.append(f"\x1b[{sgr}m")
                last = sgr
            line.append(ch)
        line.append("\x1b[0m")
        out.append("".join(line))
    return "\x1b[3G" + "\x1b[1B\x1b[3G".join(out)


def main():
    if len(sys.argv) not in (3, 4):
        sys.exit(__doc__)
    rows = parse(sys.argv[1])
    n = int(sys.argv[3]) if len(sys.argv) == 4 else 66
    umax = max(len(c) for c in rows) + 2.2 * len(rows)
    start, end = -2.5 * SIGMA, umax + 2.5 * SIGMA
    frames = []
    for i in range(n):
        t = i / (n - 1)
        frames.append(frame(rows, start + (end - start) * smooth(t)))
    with open(sys.argv[2], "w", encoding="utf-8", newline="") as f:
        f.write("\f".join(frames))
    print(f"{n} kare, {sum(map(len, frames))} bayt")


if __name__ == "__main__":
    main()
