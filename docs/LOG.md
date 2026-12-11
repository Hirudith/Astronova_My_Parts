# Work log

What was done on Hirudith's part, newest first. One entry per working day, five lines at most: what was done, what came out, what is next. Details live in the files the entry points to.

## 11 Dec 2026

- `fir8` passes T1: 2,544 of 2,544 outputs match the Python model (Icarus 11, also Verilator 5). Output now `sum[30:15]` (decision F5).
- First Vivado build on the ZYBO chip at 8.0 ns: 53 LUTs, 129 flip-flops, 4 DSPs, 0 block RAM; setup slack −6.1 ns (longest path 14.1 ns, about 71 MHz); hold +0.166 ns; power estimate 0.097 W. Numbers in `results/vivado/hw_summary.csv`.
- Script fixed to check hold inside the block only (M3); first run's −0.502 ns was an input-pin artifact.
- Documents reorganised: decisions in `docs/DECISIONS.md`, this log, spec v0.5.
- Next: decide F6 (clock) and F7; send the CSV to Rivija; write `vote3` (T2); then `fir8_tmr`.

## 10 Dec 2026

- Switched from Verilog-2001 to SystemVerilog (F3). Checked: Icarus 11 and 12 refuse constant lists written `'{...}`; Vivado's simulator accepts all of SystemVerilog (`scripts/sim_xsim.tcl`).
- Vivado 2026.2 installed. Added `scripts/vivado_ooc.tcl` (size, timing, power, CSV) and `scripts/overhead.py` (comparison table), rules M1 to M6.

## 9 Dec 2026

- Decided to build this part from zero to a written spec, without the team's TMR code. Split: Hirudith writes the circuits; Claude drafts spec, model, tests and scripts, labelled as such.
- Repository set up; spec v0.1, Python reference model, test T1.
- Board in use: original ZYBO (`xc7z010clg400-1`); the team moves to the Nexys A7 in about a week.
- Found in the team repository: its TMR voter averages close outputs, so 411 of 1,000 single-copy faults gave small wrong outputs; a bit-by-bit majority voter would mask them. Reported in the plan doc for the team.
