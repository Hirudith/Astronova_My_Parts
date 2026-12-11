# Astronova: Hirudith's parts

A static TMR (triple modular redundancy) FIR filter for Astronova, the team's research on space-weather-aware fault tolerance in SRAM-based FPGAs. It is built from zero to the spec in [`docs/SPEC.md`](docs/SPEC.md), first for the ZYBO board and later for the Nexys A7-100T.

## Documents

| File | What it holds | When to update it |
|---|---|---|
| [`docs/SPEC.md`](docs/SPEC.md) | What each circuit must do, and how it is tested | Before changing a circuit's behaviour |
| [`docs/DECISIONS.md`](docs/DECISIONS.md) | Every design choice and why, one row each | When a choice is made or changed |
| [`docs/LOG.md`](docs/LOG.md) | What was done each day, and the result | At the end of each working day |
| [`results/`](results/) | Numbers and reports from Vivado | Written by the scripts, never by hand |

## Who wrote what

| Folder | Written by |
|---|---|
| `rtl/` (the circuits) | Hirudith |
| `docs/`, `model/`, `sim/`, `scripts/` (spec, decisions, log, reference model, testbenches, scripts) | Drafted with Claude (Anthropic's AI assistant); checked and owned by Hirudith |

## Folders

```
docs/SPEC.md          what the circuits must do, and why each decision was made
model/fir_model.py    Python reference model; writes the test vectors
rtl/                  the circuits: fir8, then vote3 and fir8_tmr
sim/                  testbenches and run scripts
scripts/              Vivado simulation, build-and-report scripts, overhead table
results/vivado/       Vivado numbers and reports, kept as evidence
```

## How to run a test (in WSL, with Icarus Verilog and Python 3)

```
cd /mnt/c/Users/hirud/OneDrive/Desktop/Astronova/github_my_parts/Astronova_My_Parts
bash sim/run_fir8.sh
```

The script checks the Python model, writes the test vectors, compiles `rtl/fir8.sv` with its testbench, and prints `T1 PASS` or `T1 FAIL`.

The code is SystemVerilog. Icarus accepts only part of it. If Icarus refuses a line that is valid SystemVerilog, run the same test in Vivado's simulator instead: make the vectors in WSL with `python3 model/fir_model.py`, then in the Vivado Tcl Shell:

```
cd C:/Users/hirud/OneDrive/Desktop/Astronova/github_my_parts/Astronova_My_Parts
set argv [list fir8]
source scripts/sim_xsim.tcl
```

## How to get size, timing and power from Vivado (Windows)

Only after the design passes its simulation test. Open the **Vivado Tcl Shell** from the Start menu, then:

```
cd C:/Users/hirud/OneDrive/Desktop/Astronova/github_my_parts/Astronova_My_Parts
set argv [list fir8]
source scripts/vivado_ooc.tcl
```

It takes a few minutes and ends with a short summary. The rules it follows are in `docs/SPEC.md`, section 7. It writes:

- `results/vivado/hw_summary.csv`: one row per design (LUTs, flip-flops, DSPs, block RAM, slack, fastest clock, power estimate, latency). This is the file to share.
- `results/vivado/fir8/`: the utilization, timing, critical-path and power reports, kept as evidence.

When `fir8_tmr` exists, run it the same way with `set argv [list fir8_tmr]`, then build the comparison table with overhead in % (in WSL or any terminal with Python):

```
python3 scripts/overhead.py
```

## Progress

| Stage | Test | Status |
|---|---|---|
| Spec v0.4 (SystemVerilog) | | Draft, to confirm |
| `fir8` | T1 | Passes (11 Dec): 2544 of 2544 outputs match |
| `vote3` | T2 | Test ready (`bash sim/run_vote3.sh`); circuit to write |
| `fir8_tmr` | T3 to T5 | Not started |
| Vivado size and timing | T6 | `fir8` built 11 Dec (see Results); `fir8_tmr` to come |

## Results so far

### `fir8` in Vivado, 11 December 2026

ZYBO chip (`xc7z010clg400-1`), 8.0 ns clock target (125 MHz), built on its own without board pins, Vivado 2026.2. All numbers: [`results/vivado/hw_summary.csv`](results/vivado/hw_summary.csv); full reports: [`results/vivado/fir8/`](results/vivado/fir8/).

| Measure | Value |
|---|---|
| LUTs | 53 |
| Flip-flops | 129 (7 stored samples × 16 bits, 16 for `y_out`, 1 for `out_valid`) |
| DSPs | 4 (for 8 multiplications) |
| Block RAM | 0 |
| Setup slack at 8.0 ns | −6.100 ns: the longest path takes 14.1 ns, so 125 MHz is not met |
| Hold slack (inside the block) | +0.166 ns: met |
| Fastest clock this build allows | about 70.9 MHz |
| Longest path | `x7` → `y_out[15]`: 4 DSPs and 12 carry blocks in a row (18 logic levels) |
| Power (Vivado estimate) | 0.097 W total, 0.008 W dynamic |
| Latency | 1 clock cycle (T1) |

Open after this run: 125 MHz is not met, so the clock speed must be decided (decision F6 in [`docs/DECISIONS.md`](docs/DECISIONS.md)).
