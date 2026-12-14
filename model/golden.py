"""Bit-exact Python models of the RTL, and vector generation.

Writes vectors/*.hex for the testbenches and prints float-accuracy figures
(how far the fixed-point design is from ideal arithmetic).
"""
import math
from pathlib import Path

import numpy as np
from scipy import signal

OUT = Path(__file__).resolve().parents[1] / "vectors"
OUT.mkdir(exist_ok=True)
rng = np.random.default_rng(2026)


def hexw(v, bits):
    return format(int(v) & ((1 << bits) - 1), "0{}x".format((bits + 3) // 4))


def save(name, rows):
    (OUT / name).write_text("\n".join(rows) + "\n")


# ---------------- FIR ----------------
W, CW, N = 16, 16, 8
h_f = signal.firwin(N, 0.25)
H = np.round(h_f * 2 ** (CW - 1)).astype(int)


def fir_model(x):
    y = []
    for n in range(len(x)):
        acc = sum(int(H[k]) * int(x[n - k]) for k in range(N) if n - k >= 0)
        v = (acc + (1 << (CW - 2))) >> (CW - 1)
        y.append(max(-(1 << (W - 1)), min((1 << (W - 1)) - 1, v)))
    return y


nf = 2000
x = np.concatenate([rng.integers(-30000, 30000, 1000),
                    np.round(32767 * np.sin(2 * np.pi * 0.03 * np.arange(500))),
                    np.full(250, 32767), np.full(250, -32768)]).astype(int)
y = fir_model(x)
save("fir_x.hex", [hexw(v, W) for v in x])
save("fir_y.hex", [hexw(v, W) for v in y])
coef = "".join(hexw(c, CW) for c in H)
(OUT / "fir_coeffs.vh").write_text(f"localparam [{N*CW}-1:0] COEFFS = {N*CW}'h{coef};\n")
yf = np.convolve(x, h_f)[:len(x)] / 1.0
err = np.array(y) - yf
print(f"FIR: {len(x)} samples, max |fixed - float| = {np.max(np.abs(err)):.2f} LSB")

# ---------------- CORDIC ----------------
ITER, AW, CWID = 14, 16, 18
ATAN = [round(math.atan(2.0 ** -i) / (2 * math.pi) * 2 ** AW) for i in range(ITER)]
Q = 1 << (AW - 2)


def wrap(v, bits):
    v &= (1 << bits) - 1
    return v - (1 << bits) if v >> (bits - 1) else v


def cordic_model(xi, yi, zi):
    if zi > Q:
        x, y, z = -yi, xi, zi - Q
    elif zi < -Q:
        x, y, z = yi, -xi, zi + Q
    else:
        x, y, z = xi, yi, zi
    for i in range(ITER):
        if z >= 0:
            x, y, z = x - (y >> i), y + (x >> i), z - ATAN[i]
        else:
            x, y, z = x + (y >> i), y - (x >> i), z + ATAN[i]
        x, y, z = wrap(x, CWID), wrap(y, CWID), wrap(z, AW)
    return x, y


nc = 3000
xs = rng.integers(-23000, 23000, nc); ys = rng.integers(-23000, 23000, nc)
zs = rng.integers(-32768, 32768, nc)
res = [cordic_model(int(a), int(b), int(c)) for a, b, c in zip(xs, ys, zs)]
save("cordic_in.hex", [hexw(a, 16) + hexw(b, 16) + hexw(c, 16) for a, b, c in zip(xs, ys, zs)])
save("cordic_out.hex", [hexw(a, CWID).zfill(5) + hexw(b, CWID).zfill(5) for a, b in res])
K = np.prod([math.sqrt(1 + 2.0 ** (-2 * i)) for i in range(ITER)])
th = zs / 2 ** AW * 2 * np.pi
ref = K * (xs + 1j * ys) * np.exp(1j * th)
got = np.array([a + 1j * b for a, b in res])
print(f"CORDIC: {nc} vectors, K = {K:.6f}, max |error| = {np.max(np.abs(got - ref)):.1f} LSB "
      f"of {np.max(np.abs(ref)):.0f}, angle error rms = "
      f"{np.degrees(np.std(np.angle(got / ref))):.4f} deg")

# ---------------- NCO ----------------
PW = 32
FTW = round(0.0123456 * 2 ** PW)
AMP = round(32767 / K)
nn = 4096
ph = [(k * FTW) % (1 << PW) for k in range(nn)]
out = [cordic_model(AMP, 0, wrap(p >> (PW - 16), 16)) for p in ph]
save("nco_out.hex", [hexw(a, CWID).zfill(5) + hexw(b, CWID).zfill(5) for a, b in out])
(OUT / "nco_ftw.vh").write_text(f"localparam [31:0] FTW = 32'd{FTW};\n")
s = np.array([a + 1j * b for a, b in out])
S = np.abs(np.fft.fft(s * np.blackman(nn))) ** 2
k0 = np.argmax(S)
mask = np.ones(nn, bool); mask[max(0, k0 - 8):k0 + 9] = False
sfdr = 10 * np.log10(S[k0] / S[mask].max())
print(f"NCO: f = {FTW / 2**PW:.7f} fs, amplitude {np.max(np.abs(s)):.0f}, SFDR = {sfdr:.1f} dB")
(OUT / "summary.txt").write_text(f"{np.max(np.abs(err)):.2f} {np.max(np.abs(got-ref)):.2f} {sfdr:.2f}\n")
