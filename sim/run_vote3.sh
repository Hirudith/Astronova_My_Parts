#!/usr/bin/env bash
# Test T2 (docs/SPEC.md): vote3, the majority voter, in Icarus Verilog.
# Drafted with Claude. Run from anywhere: bash sim/run_vote3.sh
# If Icarus refuses a line that Vivado accepts, use: set argv [list vote3]; source scripts/sim_xsim.tcl
set -e
cd "$(dirname "$0")/.."          # go to the repository root

mkdir -p build
iverilog -g2012 -Wall -o build/tb_vote3.vvp rtl/vote3.sv sim/tb_vote3.sv
vvp -n build/tb_vote3.vvp
