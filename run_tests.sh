#!/bin/sh
# Generate vectors from the Python models, then run every testbench in Icarus.
set -e
python model/golden.py
fail=0
for t in fir cordic nco cic hb; do
    iverilog -g2012 -I . -o sim_$t tb/tb_$t.v rtl/*.v
    out=$(vvp -n sim_$t | grep -E "PASS|FAIL")
    echo "$out"
    echo "$out" | grep -q PASS || fail=1
done
rm -f sim_*
exit $fail
