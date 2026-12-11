#!/usr/bin/env bash
# Tests T3, T4 and T5 (docs/SPEC.md): fir8_tmr with and without flipped bits, in Icarus Verilog.
# Drafted with Claude. Run from anywhere: bash sim/run_fir8_tmr.sh
# If Icarus refuses a line that Vivado accepts, use: set argv [list fir8_tmr]; source scripts/sim_xsim.tcl
set -e
cd "$(dirname "$0")/.."          # go to the repository root

python3 model/fir_model.py       # check the model and write the vectors
mkdir -p build
iverilog -g2012 -Wall -o build/tb_fir8_tmr.vvp rtl/fir8.sv rtl/vote3.sv rtl/fir8_tmr.sv sim/tb_fir8_tmr.sv
vvp -n build/tb_fir8_tmr.vvp +VECTORS=sim/vectors/fir_vectors.txt +TRIAL=sim/vectors/fir_trial.txt
