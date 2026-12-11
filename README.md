# Astronova: Hirudith's parts

A static TMR (triple modular redundancy) FIR filter for Astronova, the team's research on space-weather-aware fault tolerance in SRAM-based FPGAs. It is built from zero to the spec in [`docs/SPEC.md`](docs/SPEC.md), first for the ZYBO board and later for the Nexys A7-100T.

## Documents

| File | What it holds | When to update it |
|---|---|---|
| [`docs/SPEC.md`](docs/SPEC.md) | What each circuit must do, and how it is tested | Before changing a circuit's behaviour |
| [`docs/DECISIONS.md`](docs/DECISIONS.md) | Every design choice and why, one row each | When a choice is made or changed |
| [`TEAM_UPDATES.md`](TEAM_UPDATES.md) | Short notes for teammates: what changed and what they need to know | When something changes that a teammate depends on |
| [`docs/LOG.md`](docs/LOG.md) | What was done each day, and the result | At the end of each working day |
| [`docs/FINDINGS.md`](docs/FINDINGS.md) | Surprises met along the way, each with the decision or test it changed | When something behaves unexpectedly and changes a decision, a test or a reported number |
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

The clock is 10.0 ns (100 MHz) unless you give another period, for example `set argv [list fir8 10.0 xc7a100tcsg324-1]` for the Nexys A7's chip. It takes a few minutes and ends with a short summary. The rules it follows are in `docs/SPEC.md`, section 7. It writes:

- `results/vivado/hw_summary.csv`: one row per design (LUTs, flip-flops, DSPs, block RAM, slack, fastest clock, power estimate, latency). This is the file to share.
- `results/vivado/fir8/`: the utilization, timing, critical-path and power reports, kept as evidence.

When `fir8_tmr` exists, run it the same way with `set argv [list fir8_tmr]`, then build the comparison table with overhead in % (in WSL or any terminal with Python):

```
python3 scripts/overhead.py
```

## Progress

| Stage | Test | Status |
|---|---|---|
| Spec v0.7 (SystemVerilog) | | Draft, to confirm |
| `fir8` | T1 | Passes (11 Dec): two-stage version (F6, option B), 2544 of 2544 outputs match, 2-cycle delay |
| `vote3` | T2 | Passes (11 Dec): 8 of 8 one-bit cases, 10,000 of 10,000 17-bit cases |
| `fir8_tmr` | T3 to T5 | Passes (11 Dec): no wrong outputs with one faulty lane (516 flips); 150 of 172 double flips wrong, as expected |
| Vivado size and timing | T6 | Passes (11 Dec): `fir8` and `fir8_tmr` at 10.0 ns, timing met, three copies kept (see Results) |

## Results so far

### `fir8` (two stages) in Vivado, 11 December 2026 (rebuilt after decision F7)

ZYBO chip (`xc7z010clg400-1`), 10.0 ns clock target (100 MHz, decision F8), built on its own without board pins, Vivado 2026.2. All numbers: [`results/vivado/hw_summary.csv`](results/vivado/hw_summary.csv); full reports: [`results/vivado/fir8/`](results/vivado/fir8/).

| Measure | Value |
|---|---|
| LUTs | 94 |
| Flip-flops in slices | 115 (the code stores 190 bits; the other 76 are inside the DSP blocks: see [`docs/FINDINGS.md`](docs/FINDINGS.md), finding 7) |
| DSPs | 4 (for 8 multiplications) |
| Block RAM | 0 |
| Setup slack at 10.0 ns | +0.989 ns: met |
| Hold slack (inside the block) | +0.135 ns: met |
| Fastest clock this build allows | about 111.0 MHz |
| Power (Vivado estimate) | 0.095 W total, 0.006 W dynamic |
| Latency | 2 clock cycles, one result per cycle (T1) |

Earlier builds, kept in `hw_summary.csv` and the log: one stage at 8.0 ns (slack −6.100 ns, about 71 MHz) and two stages at 8.0 ns (slack −0.871 ns, about 113 MHz). Why 10.0 ns was chosen: decision F8 in [`docs/DECISIONS.md`](docs/DECISIONS.md).

### `fir8_tmr` against `fir8`, 11 December 2026

Rebuilt after decision F7 (reset also clears `y_out`).

Same chip, 10.0 ns clock and settings (M7). Made with `python3 scripts/overhead.py`; saved in [`results/vivado/comparison.csv`](results/vivado/comparison.csv).

| Measure | `fir8` | `fir8_tmr` | Overhead |
|---|---|---|---|
| LUTs | 94 | 314 | +234 % (three lanes = 282; the other 32 are the voter and mismatch logic) |
| Flip-flops in slices | 115 | 345 | +200 % (stored bits in the code: 190 and 570) |
| DSPs | 4 | 12 | +200 % (three copies kept: T6) |
| Block RAM | 0 | 0 | 0 |
| Setup slack | +0.989 ns | +0.821 ns | both met |
| Fastest clock | 111.0 MHz | 108.9 MHz | |
| Dynamic power (estimate) | 0.006 W | 0.019 W | +217 %, roughly 3 times; three-decimal estimates |
| Total power (estimate) | 0.095 W | 0.109 W | mostly the chip's fixed power |
| Latency, outputs per cycle | 2, 1 | 2, 1 | no change |
