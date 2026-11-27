"""Tavla sesleri (kodla sentez, fiziksel darbe modeli) -> sfx/tavla_pul_N.wav, sfx/tavla_zar_N.wav
uv run --no-project --with numpy python tools/tavla_sesler.py
Darbe = kısa süzülmüş gürültü (temas) + sönümlü kipler (pulun/zarın ve tahtanın rezonansı)."""
import os, wave
import numpy as np

SR = 44100
OUT = os.path.join(os.path.dirname(__file__), "..", "sfx")


def impact(buf, t0, amp, modes, bright, rg):
    st = int(t0 * SR)
    if st >= len(buf):
        return
    n = min(int(0.3 * SR), len(buf) - st)
    t = np.arange(n) / SR
    nz = rg.uniform(-1, 1, n)
    # tek kutuplu alçak geçiren temas gürültüsü
    a = float(np.clip(0.08 + bright * 0.75, 0.05, 0.95))
    lp = np.empty(n); y = 0.0
    m = min(n, int(0.02 * SR))
    for i in range(m):
        y += a * (nz[i] - y); lp[i] = y
    lp[m:] = 0
    cont = lp * np.minimum(t / 0.0004, 1) * np.exp(-t * 400) * 1.3
    md = np.zeros(n)
    for f, g, d in modes:
        md += np.sin(2 * np.pi * f * t + rg.uniform(0, 2 * np.pi)) * g * np.exp(-t * d)
    md *= np.minimum(t / 0.0006, 1)
    buf[st:st + n] += (cont + md) * amp


def save(name, buf, peak=0.9):
    buf = buf / max(1e-6, np.abs(buf).max()) * peak
    fade = int(0.03 * SR)
    buf[-fade:] *= np.linspace(1, 0, fade)
    d = (np.clip(buf, -1, 1) * 32767).astype("<i2")
    with wave.open(os.path.join(OUT, name), "wb") as w:
        w.setnchannels(1); w.setsampwidth(2); w.setframerate(SR); w.writeframes(d.tobytes())


def pul(v):
    rg = np.random.default_rng(101 + v * 17)
    buf = np.zeros(int(0.18 * SR))
    f = rg.uniform(0.93, 1.08)
    modes = [(165 * f, .55, 38), (310 * f, .45, 55), (690 * f, .35, 90),
             (1270 * f, .22, 160), (2380 * f, .12, 260), (3900 * f, .06, 420)]
    impact(buf, 0.0, 1.0, modes, 0.45, rg)
    impact(buf, rg.uniform(0.011, 0.02), 0.18, modes[2:], 0.6, rg)   # pul oturur
    save("tavla_pul_%d.wav" % v, buf)


def zar(v):
    rg = np.random.default_rng(900 + v * 31)
    dur = 0.95
    buf = np.zeros(int(dur * SR))
    board = [(150, .35, 30), (240, .30, 45), (520, .18, 80)]
    for d in range(2):
        t = 0.005 + d * rg.uniform(0.012, 0.035)
        gap = rg.uniform(0.075, 0.10)
        a = 1.0 - d * 0.15
        fz = rg.uniform(0.9, 1.12)
        die = [(2650 * fz, .5, 220), (4100 * fz, .35, 320), (5900 * fz, .2, 450), (1650 * fz, .25, 160)]
        hits = 0
        while t < dur - 0.08 and a > 0.03 and hits < 16:
            wb = 1.0 if hits == 0 else 0.55
            m = [(f, g * wb, dd) for f, g, dd in board] + die
            impact(buf, t, a, m, rg.uniform(0.55, 0.9), rg)
            if rg.random() < 0.7:   # kenar/köşe tıkırtısı
                impact(buf, t + rg.uniform(0.006, 0.016), a * rg.uniform(0.2, 0.45), die, 0.85, rg)
            hits += 1
            t += gap * rg.uniform(0.8, 1.2)
            gap = max(gap * rg.uniform(0.72, 0.86), 0.018)
            a *= rg.uniform(0.62, 0.78)
        for q in range(3):   # yan yatıp durur
            tq = t + q * rg.uniform(0.01, 0.018)
            if tq < dur - 0.03:
                impact(buf, tq, a * 0.5 * (1 - q * 0.3), die, 0.9, rg)
    # biri kutu kenarına çarpar (tok)
    impact(buf, rg.uniform(0.16, 0.26), 0.55, [(210, .5, 35), (430, .35, 60), (2900, .3, 240), (4400, .15, 380)], 0.6, rg)
    save("tavla_zar_%d.wav" % v, buf)


for i in range(5):
    pul(i)
for i in range(4):
    zar(i)
print("tamam")
