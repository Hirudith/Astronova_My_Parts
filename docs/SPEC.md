# Static TMR FIR filter: design specification

Version 0.4, 11 December 2026. Drafted with Claude; to be confirmed by Hirudith. Change it whenever a decision changes, and note the change in section 10.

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
| `rst` | in | 1 | Reset, synchronous and active high: at a rising edge with `rst` = 1, the 7 stored samples become 0 and `out_valid` becomes 0. |
| `in_valid` | in | 1 | 1 = `x_in` holds a new sample, taken at this rising edge. |
| `x_in` | in | 16, signed | Input sample. |
| `out_valid` | out | 1 | 1 in the cycle after a sample was taken, otherwise 0. |
| `y_out` | out | 16, signed | The result for that sample. |

### Timing

A sample taken at rising edge t has its result on `y_out` right after edge t, and `out_valid` is 1 until edge t+1. The delay (latency) is one clock cycle, the same as the team's filter. When `in_valid` is 0 at an edge, nothing is stored and `out_valid` becomes 0.

### Decisions

| # | Decision | Why |
|---|---|---|
| F1 | Synchronous, active-high reset. | AMD's design-method guide (UG949) advises this for its FPGAs. Exercise E3: find the passage yourself. |
| F2 | The 7 stored samples are cleared by the reset. | A reset gives every stored bit its own flip-flop. Without one, Vivado may pack the stored samples into LUTs used as shift registers (SRLs), where the bits sit in LUT memory. Flip-flops keep the state where the simulation can flip it. Exercise E4 asks how the SEM IP treats LUT memory. |
| F3 | SystemVerilog (IEEE 1800-2017), only the parts that turn into hardware. Files end in `.sv`. Use `logic`, `always_ff` for flip-flops and `always_comb` for logic between them. | The current standard, used by the rest of the team, and fully supported by Vivado. `always_ff` and `always_comb` state what you mean, so the tools warn when the code does something else. |
| F4 | Direct form: one multiplier per tap, nothing shared or folded. | Easiest to check against the formula, and a fault in one tap stays in that tap. |
| F5 | Accumulator width: your answer to E1. | The smallest width that can never overflow. |
| F6 | Clock speed: open. | Decided when Vivado reports timing on the ZYBO (board clock 125 MHz). |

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

| # | Rule | Why |
|---|---|---|
| M1 | Each design is built on its own ("out of context"), not inside a board top. | The numbers then belong to the filter alone, not to the self-test logic or the board pins around it. |
| M2 | Same chip, clock constraint, Vivado version and default settings for every design (rule R4). The ZYBO numbers use `xc7z010clg400-1` at 8.0 ns (125 MHz). | A difference between the designs can only come from the designs. |
| M3 | Inputs and outputs get zero delay against the clock. Setup ("fast enough") is checked on every path; hold ("not too fast") only on paths between flip-flops inside the block. | Every input acts as if it comes from a flip-flop just outside, so the path from `x_in` through the multipliers is timed too. A hold check on an input pin depends on whatever drives that pin, which this build does not contain: in the first `fir8` run (11 Dec) it reported −0.502 ns on `x_in` → `x1` only because the imagined outside flip-flop gets its clock 0.97 ns earlier than the real ones. |
| M4 | Numbers are read from the reports after routing, not after synthesis. | After routing, the wire delays are real; after synthesis they are guesses. |
| M5 | Power is Vivado's estimate, with its default activity guess, and is always labelled as an estimate. | Only a measurement on the board (decision D9) counts as measured power. |
| M6 | Overhead = (protected − unprotected) / unprotected × 100 %. When the unprotected count is 0, the absolute difference is given instead. | The formula in the task sheet; a percentage of zero has no meaning. |

Run with `scripts/vivado_ooc.tcl` (one design at a time), then `python3 scripts/overhead.py` for the table. Each run adds or replaces that design's row in `results/vivado/hw_summary.csv`.

## 8. Board plan for the ZYBO (when Vivado is ready)

- Clock: 125 MHz on pin L16.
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
