# Static TMR FIR filter: design specification

Version 0.8, 11 December 2026. Drafted with Claude; to be confirmed by Hirudith. It says what the circuits must do and how they are tested; why each choice was made is in [`DECISIONS.md`](DECISIONS.md). Note every change in section 10.

## 1. Purpose

This is the test circuit for Hirudith's part of Astronova: an 8-tap FIR filter, and the same filter protected by triple modular redundancy (TMR). It is used to measure two things:

- whether TMR hides a single flipped bit, and
- what TMR costs in size, speed and power.

It is built first for the borrowed ZYBO (Zynq XC7Z010-1CLG400C), and later for the Nexys A7-100T. Every module is checked against this page, so this page is what you defend.

## 2. Ground rules

| # | Rule | Why it matters when you defend the paper |
|---|---|---|
| R1 | Write the spec before the code. | A reviewer asks "correct compared with what?". The answer is this page. |
| R2 | Expected answers come from a separate Python model written from the formula, not from the Verilog. | A testbench that copies the design's own logic can only confirm its own mistakes. |
| R3 | No test switches inside the circuit. Faults are flipped from outside: by the testbench in simulation, by the SEM IP on the board. | The circuit you simulate is exactly the circuit you build and measure. |
| R4 | Every version is built for the same chip, with the same clock, tool version and settings. | Otherwise a size or power difference may come from the settings, not from TMR. |
| R5 | One saved step (commit) per finished stage. Files drafted with Claude's help say so at the top. | The history shows what you did and when, and who wrote what. |

## 3. The FIR filter (module `fir8`)

### What it computes

y[n] = floor( (h[0]·x[n] + h[1]·x[n−1] + … + h[7]·x[n−7]) / 2^15 )

- **x** is a 16-bit signed whole number (−32768 to 32767). It stands for a fraction: x / 32768. This way of reading a number is called Q15.
- **h** are the team's coefficients, also Q15: 512, 2048, 5120, 8704, 8704, 5120, 2048, 512. They add up to 32768, which stands for 1.0, so a steady input comes out unchanged.
- **floor** means round down, towards minus infinity: −0.4 becomes −1. In hardware, dividing by 2^15 and rounding down is an arithmetic shift right by 15 bits. The team's filter does the same.
- Samples before the first one after a reset count as 0.
- The team's filter also clamps the result to the 16-bit range. Exercise E2 asks whether that clamp can ever act with these coefficients.

### Ports

| Port | Direction | Width | Meaning |
|---|---|---|---|
| `clk` | in | 1 | Clock. Everything happens on the rising edge. |
| `rst` | in | 1 | Reset, synchronous and active high: at a rising edge with `rst` = 1, the 7 stored samples become 0, `y_out` becomes 0 and `out_valid` becomes 0 (decision F7). |
| `in_valid` | in | 1 | 1 = `x_in` holds a new sample, taken at this rising edge. |
| `x_in` | in | 16, signed | Input sample. |
| `out_valid` | out | 1 | 1 while `y_out` holds a new result (see Timing), otherwise 0. |
| `y_out` | out | 16, signed | The result for that sample. |

### Timing

The filter works in two stages (decision F8). At the rising edge t where a sample is taken, two half-sums (the newest four products and the oldest four) are stored. At edge t+1 their total goes to `y_out`. So the result is on `y_out` right after edge t+1, and `out_valid` is 1 from edge t+1 until edge t+2. The delay (latency) is two clock cycles, one more than the team's filter, and a new sample can still be taken at every edge. When `in_valid` is 0 at an edge, no new sample is stored, and `out_valid` is 0 after the next edge. A reset empties the pipeline: a result still inside it is lost.

### Decisions

The choices behind this design (reset, storage, language, structure, sum width, clock speed) are decisions F1 to F7 in [`DECISIONS.md`](DECISIONS.md).

## 4. The voter (module `vote3`)

For every bit position: Y = A·B + B·C + C·A (output 1 when at least two of the three inputs are 1).

- Parameter `W`: number of bits.
- Ports: `a`, `b`, `c` (inputs, `W` bits), `y` (output, `W` bits).
- No clock: it reacts at once to its inputs.

## 5. The TMR filter (module `fir8_tmr`)

- Three `fir8` copies, called lanes 0, 1 and 2. All three get the same `clk`, `rst`, `in_valid` and `x_in`.
- The voter works on the 17-bit word {`out_valid`, `y_out`} of each lane, so `out_valid` is also decided by 2 of 3.
- `mismatch[2:0]`: bit i is 1 when lane i's 17-bit word differs from the voted word. It shows which lane is wrong.
- Ports: the same as `fir8`, plus `mismatch[2:0]` (output).
- Each lane carries the Vivado setting `(* DONT_TOUCH = "yes" *)` so that Vivado cannot merge the three copies. Checked after synthesis (test T6).
- Not tripled, so a single fault there can still cause a wrong output: the clock, the reset, the input wires, the voter and the mismatch logic. The paper lists them.

## 6. How faults are injected in simulation

- One upset = one stored bit (one flip-flop) inverted at one chosen clock cycle, in one lane. The testbench does this from outside, by the signal's full name, for example `dut.lane1.<register>[3]`. Nothing is added to the circuit.
- The result of each trial is either **masked** (every output right) or **wrong output** (at least one valid output differs from the Python model). The testbench also records how many outputs were wrong, and whether `mismatch` named the right lane.
- This copies upsets in flip-flops only. Upsets in configuration memory (the bits that define the circuit itself) are injected on the board with the SEM IP. The two kinds of result are always labelled and never mixed.

## 7. Tests and pass criteria

| Test | What | Passes when |
|---|---|---|
| T1 | `fir8` against the Python model | Every output matches exactly, on all vectors, with idle cycles and resets in between. |
| T2 | `vote3` | All 8 input combinations correct (W = 1); 10,000 random cases correct (W = 17). |
| T3 | `fir8_tmr`, no fault | The same outputs as `fir8`. |
| T4 | `fir8_tmr`, one bit flipped in one lane | No wrong outputs, for every stored bit of every lane; `mismatch` names the lane. |
| T5 | `fir8_tmr`, the same bit flipped in two lanes | Wrong outputs appear: the limit of TMR. |
| T6 | Vivado build for the ZYBO | Three separate copies after synthesis; size, timing and power reports saved for `fir8` and `fir8_tmr`. |

Testbenches for T2 to T5 are added after T1 passes.

### Which simulator

- **Icarus Verilog in WSL** (`bash sim/run_fir8.sh`): fast, for everyday runs. It accepts only part of SystemVerilog. Checked on 10 Dec with Icarus 11 and 12: both refuse a list of constants written as `'{...}`, which is valid SystemVerilog.
- **Vivado's own simulator, xsim** (`scripts/sim_xsim.tcl`): accepts all of SystemVerilog. Use it when Icarus refuses a line, and for the final run of every test, since Vivado builds the hardware.
- The testbench `sim/tb_fir8.sv` runs unchanged in both, and in Verilator 5.

### How size, timing and power are measured (T6)

The measurement rules are decisions M1 and M3 to M8 in [`DECISIONS.md`](DECISIONS.md) (M7 replaced M2). Stored bits are counted from the code (M8; [`FINDINGS.md`](FINDINGS.md), finding 7). Run with `scripts/vivado_ooc.tcl` (one design at a time), then `python3 scripts/overhead.py` for the table. Each run adds or replaces that design's row in `results/vivado/hw_summary.csv`.

## 8. Board plan for the ZYBO (when Vivado is ready)

- Clock: the board's 125 MHz oscillator on pin L16. The design runs at 100 MHz (decision F8), so the board build needs a clock block (MMCM) that makes 100 MHz from it.
- A built-in self-test: test samples stored on the chip go into the filter, and each output is compared with the expected value stored next to it. The LEDs show a heartbeat, PASS, FAIL and lane disagreement. The first build reports through LEDs, because the ZYBO's USB serial port is wired to the processor side of the chip, not to the FPGA logic.
- Pins, from the ZYBO reference manual: switches SW0 to SW3 on G15, P15, W13, T16; buttons BTN0 to BTN3 on R18, P16, V16, Y16; LEDs LD0 to LD3 on M14, M15, G14, D18.

## 9. Exercises for Hirudith

Write your answers in your journal first, then bring the result into this spec.

- **E1.** What is the smallest accumulator width that can never overflow with these coefficients? Show the working. Then check it with `python3 model/fir_model.py --check-width W`.
- **E2.** Can the 16-bit clamp ever act? If not, does the filter need it? Compare your answer with `python3 model/fir_model.py --report`. A test run is evidence, not proof: your working is the proof.
- **E3.** Read the reset section of AMD UG949. Does it support decision F1? Copy the key sentence (one line) into your journal.
- **E4.** In AMD PG036 (SEM IP), find how the SEM IP handles LUT memory and shift registers.
- **E5.** Before T4 runs, predict how many wrong outputs one flipped bit causes in `fir8_tmr`. Then predict how many the same flip causes in plain `fir8`. Does it depend on which bit?

## 10. Changes

| Version | Date | Change |
|---|---|---|
| 0.1 | 9 Dec 2026 | First draft (drafted with Claude). |
| 0.2 | 10 Dec 2026 | Added how size, timing and power are measured, rules M1 to M6 (drafted with Claude). |
| 0.3 | 10 Dec 2026 | F3 changed from Verilog-2001 to SystemVerilog at Hirudith's request; files renamed to `.sv`; simulator notes added (drafted with Claude). |
| 0.4 | 11 Dec 2026 | M3: hold checked between internal flip-flops only, after the first `fir8` build (drafted with Claude). |
| 0.5 | 11 Dec 2026 | Decisions F1 to F7 and rules M1 to M6 moved to `DECISIONS.md`, so each is written in one place (drafted with Claude). |
| 0.6 | 11 Dec 2026 | `fir8` in two stages (F6, option B): timing section and `out_valid` row changed to a 2-cycle delay; T1 checks every edge against the expected delay (drafted with Claude). |
| 0.7 | 11 Dec 2026 | Clock 10.0 ns (100 MHz) for every design (decisions F8, M7); ZYBO board build needs a clock block; stored bits counted from the code (M8; `FINDINGS.md`, finding 7) (drafted with Claude). |
| 0.8 | 11 Dec 2026 | Reset also clears `y_out` (decision F7) (drafted with Claude). |
