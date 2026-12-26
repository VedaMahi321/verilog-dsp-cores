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

# ---------------- CIC decimator ----------------
CN, CR, CB = 3, 8, 16 + 3 * 3          # stages, decimation, register width


def cic_model(x):
    """Cycle-accurate model of rtl/cic_dec.v (registers wrap at CB bits)."""
    integ = [0] * CN
    comb = [0] * CN
    cnt = 0
    out = []
    for v in x:
        old = integ[:]
        integ[0] = wrap(old[0] + int(v), CB)
        for k in range(1, CN):
            integ[k] = wrap(old[k] + old[k - 1], CB)
        if cnt == CR - 1:
            cnt = 0
            c = old[CN - 1]
            for k in range(CN):
                c, comb[k] = wrap(c - comb[k], CB), c
            out.append(c)
        else:
            cnt += 1
    return out


ncic = 4096
xc = np.concatenate([rng.integers(-32768, 32768, 2048),
                     np.round(32767 * np.cos(2 * np.pi * 0.002 * np.arange(1024))),
                     np.full(512, 32767), np.full(512, -32768)]).astype(int)
yc = cic_model(xc)
save("cic_x.hex", [hexw(v, 16) for v in xc])
save("cic_y.hex", [hexw(v, CB).zfill(7) for v in yc])
# ideal CIC: N cascaded length-R moving sums, then keep every R-th sample
ideal = xc.astype(np.int64)
for _ in range(CN):
    ideal = np.convolve(ideal, np.ones(CR, dtype=np.int64))[:len(xc)]
best = None
for d in range(0, 3 * CR):
    for ph in range(CR):
        cand = ideal[ph::CR]
        a = np.array(yc[d:d + 400]); b = cand[:400]
        if len(b) == 400 and np.array_equal(a, b):
            best = (d, ph)
            break
    if best:
        break
assert best is not None, "CIC model does not match the ideal moving-sum cascade"
assert 32767 * CR ** CN < 2 ** (CB - 1) and -32768 * CR ** CN >= -2 ** (CB - 1), "bit growth"
assert max(yc) < 2 ** (CB - 1) and min(yc) >= -2 ** (CB - 1)
neg = cic_model(np.full(200, -32768))[-1]
assert neg == -32768 * CR ** CN == -2 ** (CB - 1), "full-scale negative input reaches the register limit exactly"
dc = cic_model(np.full(200, 32767))[-1]
assert dc == 32767 * CR ** CN, "DC gain must be (R M)^N"
f = np.linspace(1e-4, 0.5, 2000)
Hcf = np.abs(np.sin(np.pi * f * CR) / np.sin(np.pi * f)) ** CN
hi = np.ones(1)
for _ in range(CN):
    hi = np.convolve(hi, np.ones(CR))
Hfft = np.abs(np.exp(-2j * np.pi * np.outer(f, np.arange(len(hi)))) @ hi)
assert np.max(np.abs(Hfft - Hcf)) < 1e-9 * CR ** CN
alias = 20 * np.log10(Hcf[np.argmin(np.abs(f - (1 / CR - 0.01)))] / CR ** CN)
print(f"CIC: N={CN} R={CR}, {len(yc)} outputs, exact moving-sum cascade (lag {best[0]} outputs, phase {best[1]}), "
      f"DC gain {CR**CN}, {CB} bits, |H| at f = 1/R - 0.01: {alias:.1f} dB")

# ---------------- half-band filter: design checks ----------------
nh = np.arange(23) - 11
hb = 0.5 * np.sinc(nh / 2) * np.kaiser(23, 8.0)          # windowed ideal half-band, centre tap 1/2
idx = np.arange(len(hb)) - len(hb) // 2
assert np.all(np.abs(hb[(idx % 2 == 0) & (idx != 0)]) < 1e-12), "even-offset taps must be zero"
assert abs(hb[len(hb) // 2] - 0.5) < 1e-12, "centre tap must be 1/2"
fz = np.linspace(0, 0.5, 1001)
Hz = np.real(np.exp(-2j * np.pi * np.outer(fz, idx)) @ hb)       # zero-phase response
assert np.max(np.abs(Hz + Hz[::-1] - 1)) < 1e-12, "H(f) + H(1/2 - f) = 1"
stop = 20 * np.log10(np.max(np.abs(Hz[fz >= 0.4])))
print(f"Half-band: {len(hb)} taps, {np.count_nonzero(np.abs(hb) > 1e-12)} nonzero, "
      f"H(f) + H(0.5 - f) = 1 to {np.max(np.abs(Hz + Hz[::-1] - 1)):.1e}, stopband above 0.4 fs {stop:.1f} dB")

# ---------------- half-band decimator rtl/hb_dec.v ----------------
HW, HCW, HK = 16, 18, 6
hq = np.round(hb * 2 ** (HCW - 1)).astype(int)
hq[len(hq) // 2] = 1 << (HCW - 2)                         # centre 1/2 exactly
assert np.all(hq[(idx % 2 == 0) & (idx != 0)] == 0), "quantised even-offset taps stay zero"
assert np.array_equal(hq, hq[::-1]), "quantised taps stay symmetric"
hodd = [int(hq[len(hq) // 2 + 2 * j + 1]) for j in range(HK)]
assert all(-(1 << (HCW - 1)) <= v < (1 << (HCW - 1)) for v in hodd)
packed = 0
for j, v in enumerate(hodd):
    packed |= (v & ((1 << HCW) - 1)) << (j * HCW)
(OUT / "hb_coeffs.vh").write_text(
    f"localparam [{HK * HCW}-1:0] HB_COEFFS = {HK * HCW}'h{packed:0{HK * HCW // 4}x};\n")


def hb_model(x):
    """Bit-exact model of rtl/hb_dec.v: full-rate FIR evaluated at odd n only."""
    out = []
    for n in range(1, len(x), 2):
        acc = sum(int(hq[k]) * int(x[n - k]) for k in range(len(hq)) if n - k >= 0)
        v = (acc + (1 << (HCW - 2))) >> (HCW - 1)
        out.append(max(-(1 << (HW - 1)), min((1 << (HW - 1)) - 1, v)))
    return out


nhb = 4096
worst = np.where(hq[::-1] >= 0, 32767, -32767)            # drives the accumulator to its maximum
xh = np.concatenate([rng.integers(-32768, 32768, 2048),
                     np.round(30000 * np.cos(2 * np.pi * 0.05 * np.arange(768))),
                     np.round(30000 * np.cos(2 * np.pi * 0.45 * np.arange(768))),
                     np.resize(np.concatenate([worst, -worst]), 512)]).astype(int)
assert xh.min() >= -32768 and xh.max() <= 32767, "inputs must fit in 16 bits"
assert len(xh) == nhb
yh = hb_model(xh)
save("hb_x.hex", [hexw(v, HW) for v in xh])
save("hb_y.hex", [hexw(v, HW) for v in yh])
# polyphase identity: the decimated output equals even taps on odd input phase plus centre on the other
full = np.convolve(xh, hq)[:nhb]
assert all(min(max(((int(full[n]) + (1 << (HCW - 2))) >> (HCW - 1)), -32768), 32767) == yh[(n - 1) // 2]
           for n in range(1, nhb, 2)), "model equals the full-rate convolution at odd samples"
Hq = np.real(np.exp(-2j * np.pi * np.outer(fz, idx)) @ (hq / 2 ** (HCW - 1)))
stopq = 20 * np.log10(np.max(np.abs(Hq[fz >= 0.4])))
gain = np.sum(np.abs(hq)) / 2 ** (HCW - 1)
sat = sum(1 for v in yh if v in (32767, -32768))
yf = np.convolve(xh[:2048] / 32768, hb)[1:2048:2] * 32768
ok = np.abs(yf) < 32767                                   # leave out outputs that saturate
err = np.max(np.abs(np.array(yh[:1024])[ok] - yf[ok]))
bound = 0.5 + np.sum(np.abs(hq / 2 ** (HCW - 1) - hb)) * 32768   # rounding + coefficient quantisation
assert err <= bound, "fixed-point output within rounding + coefficient-quantisation bound"
pas = np.array(yh[1024 + 50:1024 + 384]); sto = np.array(yh[1024 + 384 + 50:1024 + 768])
print(f"Half-band decimator: {HK} multipliers + 1 shift for {len(hq)} taps, quantised stopband above 0.4 fs "
      f"{stopq:.1f} dB, sum|h| = {gain:.4f} (saturation reachable: {sat} saturated outputs on the worst-case "
      f"pattern), max error vs float {err:.2f} LSB (bound {bound:.2f}, {np.count_nonzero(~ok)} saturating random outputs left out), 0.05 fs tone peak {np.max(np.abs(pas))}, "
      f"0.45 fs tone peak {np.max(np.abs(sto))}")
