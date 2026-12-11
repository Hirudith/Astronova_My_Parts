# Work log

What was done on Hirudith's part, newest first. One entry per working day, five lines at most: what was done, what came out, what is next. Details live in the files the entry points to.

## 11 Dec 2026

- `fir8` passes T1: 2,544 of 2,544 outputs match the Python model (Icarus 11, also Verilator 5). Output now `sum[30:15]` (decision F5).
- First Vivado build on the ZYBO chip at 8.0 ns: 53 LUTs, 129 flip-flops, 4 DSPs, 0 block RAM; setup slack −6.1 ns (longest path 14.1 ns, about 71 MHz); hold +0.166 ns; power estimate 0.097 W. Numbers in `results/vivado/hw_summary.csv`.
- Script fixed to check hold inside the block only (M3; the first run's −0.502 ns was an input-pin artifact). Documents reorganised: `docs/DECISIONS.md`, this log, `docs/FINDINGS.md`, spec v0.7.
- Clock decided (F8, M7): two stages at 10.0 ns (100 MHz, the Nexys A7's clock). T1 passes with a 2-cycle delay, 2,544 of 2,544. Vivado at 10.0 ns: timing met, slack +1.002 ns (about 111 MHz), 93 LUTs, 115 slice flip-flops for 190 stored bits (the other 76 are inside the DSP blocks, checked: `docs/FINDINGS.md`, finding 7). S1 decided: T4 skips the 18 always-0 bits (simplicity).
- `vote3` passes T2; `fir8_tmr` passes T3 to T5 (T4: 516 single flips, 0 wrong outputs; T5: 150 of 172 double flips wrong, and `mismatch` then blames the healthy lane: finding 8). T6 at 10.0 ns: three copies kept (12 DSPs, `DONT_TOUCH` on all lanes). F7 decided: reset also clears `y_out`; both rebuilt: LUTs 94 and 314 (+234 %), flip-flops 115 and 345 (+200 %), dynamic power estimate 0.006 and 0.019 W (+217 %), slack +0.989 and +0.821 ns; table in `results/vivado/comparison.csv`. Next: CSV and finding 8 to Rivija (`TEAM_UPDATES.md`); switchable-TMR page for 13 Dec; Nexys A7 chip build.

## 10 Dec 2026

- Switched from Verilog-2001 to SystemVerilog (F3). Checked: Icarus 11 and 12 refuse constant lists written `'{...}`; Vivado's simulator accepts all of SystemVerilog (`scripts/sim_xsim.tcl`).
- Vivado 2026.2 installed. Added `scripts/vivado_ooc.tcl` (size, timing, power, CSV) and `scripts/overhead.py` (comparison table), rules M1 to M6.

## 9 Dec 2026

- Decided to build this part from zero to a written spec, without the team's TMR code. Split: Hirudith writes the circuits; Claude drafts spec, model, tests and scripts, labelled as such.
- Repository set up; spec v0.1, Python reference model, test T1.
- Board in use: original ZYBO (`xc7z010clg400-1`); the team moves to the Nexys A7 in about a week.
- Found in the team repository: its TMR voter averages close outputs, so 411 of 1,000 single-copy faults gave small wrong outputs; a bit-by-bit majority voter would mask them. Reported in the plan doc for the team.
