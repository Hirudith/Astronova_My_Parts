#!/usr/bin/env bash
# Test T1 (docs/SPEC.md): fir8 against the Python model, in Icarus Verilog.
# Drafted with Claude. Run from anywhere: bash sim/run_fir8.sh
# Icarus accepts only part of SystemVerilog (SPEC.md, decision F3). If it refuses
# a line that Vivado accepts, run the same test in Vivado: scripts/sim_xsim.tcl
set -e
cd "$(dirname "$0")/.."          # go to the repository root

python3 model/fir_model.py       # check the model and write the vectors
mkdir -p build
iverilog -g2012 -Wall -o build/tb_fir8.vvp rtl/fir8.sv sim/tb_fir8.sv
vvp -n build/tb_fir8.vvp +VECTORS=sim/vectors/fir_vectors.txt
