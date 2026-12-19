# Verilog DSP cores

[![simulation](https://github.com/VedaMahi321/verilog-dsp-cores/actions/workflows/sim.yml/badge.svg)](https://github.com/VedaMahi321/verilog-dsp-cores/actions/workflows/sim.yml) [![DOI](https://zenodo.org/badge/DOI/10.5281/zenodo.25416858.svg)](https://doi.org/10.5281/zenodo.25416858)

Fixed-point DSP building blocks in Verilog, each checked **bit for bit** against a
Python model of the same arithmetic, then placed and routed for an Artix-7.

| Core | What it does | Test |
|---|---|---|
| [fir_tdf.v](rtl/fir_tdf.v) | 8-tap transposed direct-form FIR, Q1.15, round half up, saturation | 2000 samples (random, sine, full-scale +/- steps) bit-exact |
| [cordic_rot.v](rtl/cordic_rot.v) | 14-stage pipelined CORDIC, rotation mode, quadrant pre-rotation | 3000 random vectors and angles bit-exact |
| [nco.v](rtl/nco.v) | 32-bit phase accumulator driving the CORDIC: cos and sin out | 4096 samples bit-exact |

## Accuracy against ideal arithmetic

From [model/golden.py](model/golden.py):

- FIR: largest difference from floating-point filtering (with the unquantised taps) is 2.2 LSB.
- CORDIC: largest vector error 14.7 LSB on outputs up to 52,403 (about 0.03%); angle error 0.0096 deg rms. The CORDIC gain K = 1.646760 is left in the output, as is usual; the NCO pre-scales its input by 1/K.
- NCO: spurious-free dynamic range 73.2 dB at f = 0.0123456 fs (16-bit phase into the CORDIC, 4096-point Blackman FFT).

## Artix-7 results

Out-of-context synthesis, placement and routing in Vivado 2018.2 for XC7A35T-1 ([syn/synth.tcl](syn/synth.tcl), reports in [syn/reports](syn/reports)). The constraint was a 4 ns clock; none met it, so the table gives the estimated maximum clock, 1 / (4 ns - WNS).

| Core | LUTs | Registers | DSP48 | Estimated f_max |
|---|---|---|---|---|
| FIR (8 taps) | 30 | 16 | 8 | ~146 MHz |
| CORDIC (14 stages) | 1035 | 762 | 0 | ~206 MHz |
| NCO | 990 | 762 | 0 | ~213 MHz |

The FIR is limited by the multiply-add path from x into each tap; a registered input and use of the DSP48 cascade port are the next steps.

## Run

```
sh run_tests.sh        # needs Python (numpy, scipy) and Icarus Verilog
vivado -mode batch -source syn/synth.tcl
```

## References

- J. E. Volder, "The CORDIC trigonometric computing technique," *IRE Trans. Electronic Computers*, 1959.
- R. Andraka, "A survey of CORDIC algorithms for FPGA based computers," *Proc. ACM/SIGDA FPGA*, 1998.
- U. Meyer-Baese, *Digital Signal Processing with Field Programmable Gate Arrays*, 4th ed., Springer, 2014.

MIT licence.
