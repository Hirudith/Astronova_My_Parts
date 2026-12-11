# Findings

Surprises met while building, each with what it changed. One short entry per finding; the full story lives in the files each entry points to. Drafted with Claude; owned by Hirudith.

Add an entry when something behaves differently from what was expected **and** it changes a decision, a test, or how a number is reported. Copy the template at the end. Never delete an entry: update its status.

| # | Finding | What it changed | Status |
|---|---|---|---|
| 1 | The team's TMR voter averages instead of voting | Our own bit-by-bit voter (`vote3`) | Resolved |
| 2 | Synthesis tools can merge the three TMR copies into one | `DONT_TOUCH` on each lane; test T6 | Resolved |
| 3 | Icarus refuses constant lists written `'{...}` | Eight separate constants; xsim as backup | Resolved |
| 4 | Hold slack −0.502 ns on an input pin was not real | M3 | Resolved |
| 5 | One-stage sum too slow for 125 MHz | Two stages at 100 MHz (F8, M7) | Resolved |
| 6 | A reset throws away a result still in the pipeline | Spec timing text; T1 waits before resets | Resolved |
| 7 | The report's flip-flop count is not the number of stored bits | M8, S1 | Resolved |
| 8 | With two faulty lanes, `mismatch` blames the healthy lane | Tell Rivija; state the limit in the paper | Open |

## 1. The team's TMR voter averages instead of voting

- **Seen (9 Dec):** in the team repository, the voter averages outputs that are close. In its GLE #77 replay, 411 of 1,000 faults in one copy gave a wrong output (all off by 43 or less). A bit-by-bit majority voter would hide them.
- **Changed:** this part is built from zero, with a bit-by-bit voter (SPEC section 4). Reported to the team in the plan doc.

## 2. Synthesis tools can merge the three TMR copies into one

- **Seen (30 Nov):** the open-source tool Yosys merged the three copies of an earlier TMR design into one, because they compute the same thing.
- **Changed:** each lane of `fir8_tmr` carries `DONT_TOUCH`; test T6 checks that three copies survive in Vivado (SPEC sections 5 and 7).
- **Checked (11 Dec, T6):** three copies kept in Vivado: 12 DSPs (4 per lane), one row per lane in the hierarchical report, `DONT_TOUCH` = 1 on all three.

## 3. Icarus refuses constant lists written `'{...}`

- **Seen (10 Dec):** Icarus 11 and 12 reject `'{512, 2048, ...}`, which is valid SystemVerilog.
- **Changed:** the weights are eight separate constants; anything Icarus refuses runs in Vivado's simulator (SPEC section 7).

## 4. Hold slack −0.502 ns on an input pin was not real

- **Seen (11 Dec):** the first `fir8` build reported a hold failure on `x_in`.
- **Why:** a block built on its own has nothing driving its input pins, so a hold check there has no meaning.
- **Changed:** M3: hold is checked between flip-flops inside the block (+0.166 ns, met).

## 5. One-stage sum too slow for 125 MHz

- **Seen (11 Dec):** the one-stage sum takes 14.1 ns (4 DSPs and 12 carry blocks in a row, about 71 MHz). Two stages at 8.0 ns still missed by 0.871 ns: half B runs DSP → adder → DSP.
- **Changed:** two stages at 10.0 ns, met with +1.002 ns (F8, M7). 100 MHz is the Nexys A7's clock and the SEM IP's maximum. The delay is 2 cycles, and the ZYBO board build needs a clock block to make 100 MHz.

## 6. A reset throws away a result still in the pipeline

- **Seen (11 Dec):** with two stages, a reset just after a sample loses that sample's result. T1 first checked only 2,535 of 2,544 results.
- **Changed:** the spec's timing section says so; T1 lets results in flight come out before each reset, so all 2,544 are checked.

## 7. The report's flip-flop count is not the number of stored bits

- **Seen (11 Dec):** the two-stage `fir8` stores 190 bits in the code, but the 10.0 ns build reports 115 slice flip-flops.
- **Checked (11 Dec, commands below):** nothing was deleted. The slices are 75 bits short and the DSP blocks' built-in flip-flops hold 76, because one bit of `x5` has an extra copy in the slices:

| Register | Bits in the code | In slices | Inside DSP blocks |
|---|---|---|---|
| `x1`, `x2`, `x6` | 48 | 48 | 0 |
| `x3`, `x4` | 32 | 2 | 30, input flip-flops |
| `x5` | 16 | 17 | 0 (one extra copy in slices) |
| `x7` | 16 | 0 | 16, input flip-flops |
| `half_a_q` | 30 | 30 | 0 |
| `half_b_q` | 30 | 0 | 30, output flip-flops of `half_b_q_reg` (PREG=1) |
| `valid_1`, `out_valid`, `y_out` | 18 | 18 | 0 |
| **Total** | **190** | **115** | **76** |

  DSP settings: `half_a_q0` AREG=2; `half_a_q0__0` AREG=2, CREG=1; `half_b_q0` AREG=2, CREG=1; `half_b_q_reg` AREG=1, PREG=1. Which DSP input register holds which sample is inferred from these settings and the missing slice bits.
- **Also seen:** AREG=2 is a two-step queue inside a DSP, and CREG=1 stores the value added in from outside: Vivado moved flip-flops across the adders to shorten paths without changing any result. The DSP registers are wider than our numbers (A input 30 bits, C and P 48 bits), so the chip may hold more flip-flops than the 190 in the code, and simulation cannot flip those.
- **Rejected:** "Vivado deletes the always-0 bits". All 30 bits of `half_a_q`, including the 9 that are always 0, are slice flip-flops.
- **Why it matters:** fault counts use the 190 bits in the code, and the paper says where they are after the build. A flip in an always-0 bit adds at most 256 and never reaches bit 15 (the lowest bit of `y_out`), so it is always masked.
- **Changed:** M8 (count stored bits from the code). S1: T4 does not flip the 18 always-0 bits, for simplicity; they stay in the 190 and the paper says why they were left out.
- **To check again** after any build, in the same Vivado Tcl Shell:

```
foreach c [get_cells -hier -filter {REF_NAME == DSP48E1}] { puts "$c: AREG=[get_property AREG $c] BREG=[get_property BREG $c] CREG=[get_property CREG $c] MREG=[get_property MREG $c] PREG=[get_property PREG $c]" }
foreach n {x1 x2 x3 x4 x5 x6 x7 half_a_q half_b_q valid_1 y_out out_valid} { puts "$n: [llength [get_cells -hier -filter "REF_NAME == FDRE && NAME =~ ${n}_reg*"]] slice flip-flops" }
```

## 8. With two faulty lanes, `mismatch` blames the healthy lane

- **Seen (11 Dec, T5):** the same bit flipped in lanes 0 and 1 gave a wrong output in 150 of 172 cases, and in all 150 `mismatch` pointed at lane 2, the healthy one: two equal wrong answers win the vote.
- **Why it matters:** anything that uses `mismatch` to choose which lane to repair, or to judge that protection worked, acts on the wrong lane once two lanes are faulty.
- **Changed:** nothing in the circuit yet. To tell Rivija (his controller); the paper states that `mismatch` is only trustworthy while at most one lane is faulty.

---

## Template

```
## N. <the finding in one line>

- **Seen (date):** what happened, with the number.
- **Why:** the cause, or "to confirm".
- **Why it matters:** only if not obvious.
- **Changed:** the decision, test or file, by its number.
```

Add a row to the table at the top too.
