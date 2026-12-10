# Astronova: Hirudith's parts

A static TMR (triple modular redundancy) FIR filter for Astronova, the team's research on space-weather-aware fault tolerance in SRAM-based FPGAs. It is built from zero to the spec in [`docs/SPEC.md`](docs/SPEC.md), first for the ZYBO board and later for the Nexys A7-100T.

## Who wrote what

| Folder | Written by |
|---|---|
| `rtl/` (the circuits) | Hirudith |
| `docs/SPEC.md`, `model/`, `sim/` (spec, reference model, testbenches, scripts) | Drafted with Claude (Anthropic's AI assistant); checked and owned by Hirudith |

## Folders

```
docs/SPEC.md          what the circuits must do, and why each decision was made
model/fir_model.py    Python reference model; writes the test vectors
rtl/                  the circuits: fir8, then vote3 and fir8_tmr
sim/                  testbenches and run scripts
```

## How to run a test (in WSL, with Icarus Verilog and Python 3)

```
cd /mnt/c/Users/hirud/OneDrive/Desktop/Astronova/github_my_parts/Astronova_My_Parts
bash sim/run_fir8.sh
```

The script checks the Python model, writes the test vectors, compiles `rtl/fir8.v` with its testbench, and prints `T1 PASS` or `T1 FAIL`.

## Progress

| Stage | Test | Status |
|---|---|---|
| Spec v0.1 | | Draft, to confirm |
| `fir8` | T1 | To write |
| `vote3` | T2 | Not started |
| `fir8_tmr` | T3 to T5 | Not started |
| ZYBO build | T6 | Waiting for Vivado |
