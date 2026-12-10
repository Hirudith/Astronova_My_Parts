#!/usr/bin/env bash
# Test T1 (docs/SPEC.md): fir8 against the Python model.
# Drafted with Claude. Run from anywhere: bash sim/run_fir8.sh
set -e
cd "$(dirname "$0")/.."          # go to the repository root

python3 model/fir_model.py       # check the model and write the vectors
mkdir -p build
iverilog -g2005 -Wall -o build/tb_fir8.vvp rtl/fir8.v sim/tb_fir8.v
vvp -n build/tb_fir8.vvp +VECTORS=sim/vectors/fir_vectors.txt
