# Team updates

Short notes from Hirudith's part for the rest of the team, newest first. Full details: [`docs/SPEC.md`](docs/SPEC.md), [`docs/DECISIONS.md`](docs/DECISIONS.md), [`docs/FINDINGS.md`](docs/FINDINGS.md).

## 11 December 2026: for Rivija

### What changed that affects you

- **The delay is now 2 clock cycles** (the team's filter: 1). The filter works in two stages so that it can run at 100 MHz. A sample taken at clock edge t has its result on `y_out` after edge t+1, and `out_valid` is 1 for that one cycle. Still one result per clock cycle.
- **The clock is 100 MHz (10 ns).** It is the Nexys A7's own clock; on the ZYBO it needs a clock block to turn 125 MHz into 100 MHz.
- **The voter is a bit-by-bit majority (2 of 3)** on each lane's 17-bit word {`out_valid`, `y_out`}, not an average.

### Signals

`fir8_tmr` (the protected filter); `fir8` is the same without `mismatch`.

| Signal | Direction | Width | Meaning |
|---|---|---|---|
| `clk` | in | 1 | 100 MHz clock |
| `rst` | in | 1 | Synchronous, active high: clears the stored samples and the valid flags |
| `in_valid` | in | 1 | 1 = take `x_in` at this clock edge |
| `x_in` | in | 16, signed | Input sample (Q15) |
| `out_valid` | out | 1 | 1 while `y_out` holds a new result |
| `y_out` | out | 16, signed | The result |
| `mismatch` | out | 3 | Bit i is 1 when lane i disagrees with the vote |

### Results in simulation (flipped stored bits; configuration upsets with SEM come later)

| Test | Result |
|---|---|
| No faults | 2,544 of 2,544 outputs correct |
| One bit flipped in one lane (516 flips) | 0 wrong outputs; `mismatch` named the right lane every time. Without TMR, 450 of the 516 would have changed the output |
| The same bit flipped in two lanes (172 flips) | 150 wrong outputs: the limit of TMR |

### Size and power (Vivado, ZYBO chip, 100 MHz; power is an estimate)

| | `fir8` | `fir8_tmr` | Overhead |
|---|---|---|---|
| LUTs | 93 | 306 | +229 % |
| Flip-flops | 115 | 345 | +200 % |
| DSPs | 4 | 12 | +200 % |
| Dynamic power | 0.006 W | 0.019 W | about 3 times |

Both meet timing at 100 MHz. Full table: [`results/vivado/comparison.csv`](results/vivado/comparison.csv).

### Two things for your controller

1. **Read `mismatch` only while `out_valid` is 1.** Before the first result after a reset its value is not meaningful (decision F7, being settled this week).
2. **`mismatch` can blame the wrong lane.** When two lanes fail the same way, they win the vote and `mismatch` points at the healthy lane (all 150 cases in the test). Do not use it to choose which lane to repair once more than one lane may be faulty (finding 8).

### What I need from you

- Is the 2-cycle delay a problem for your controller or your testbenches?
- Please confirm this signal list, or tell me what to change, before Sunday's meeting.
