# Findings

Surprises met while building, each with what it changed. One short entry per finding; the full story lives in the files each entry points to. Drafted with Claude; owned by Hirudith.

Add an entry when something behaves differently from what was expected **and** it changes a decision, a test, or how a number is reported. Copy the template at the end. Never delete an entry: update its status.

| # | Finding | What it changed | Status |
|---|---|---|---|
| 1 | The team's TMR voter averages instead of voting | Our own bit-by-bit voter (`vote3`) | Resolved |
| 2 | Synthesis tools can merge the three TMR copies into one | `DONT_TOUCH` on each lane; test T6 | Open until T6 |
| 3 | Icarus refuses constant lists written `'{...}` | Eight separate constants; xsim as backup | Resolved |
| 4 | Hold slack −0.502 ns on an input pin was not real | M3 | Resolved |
| 5 | One-stage sum too slow for 125 MHz | Two stages at 100 MHz (F8, M7) | Resolved |
| 6 | A reset throws away a result still in the pipeline | Spec timing text; T1 waits before resets | Resolved |
| 7 | The report's flip-flop count is not the number of stored bits | M8; S1 open | To confirm |

## 1. The team's TMR voter averages instead of voting

- **Seen (9 Dec):** in the team repository, the voter averages outputs that are close. In its GLE #77 replay, 411 of 1,000 faults in one copy gave a wrong output (all off by 43 or less). A bit-by-bit majority voter would hide them.
- **Changed:** this part is built from zero, with a bit-by-bit voter (SPEC section 4). Reported to the team in the plan doc.

## 2. Synthesis tools can merge the three TMR copies into one

- **Seen (30 Nov):** the open-source tool Yosys merged the three copies of an earlier TMR design into one, because they compute the same thing.
- **Changed:** each lane of `fir8_tmr` carries `DONT_TOUCH`; test T6 checks that three copies survive in Vivado (SPEC sections 5 and 7).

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

- **Seen (11 Dec):** the two-stage `fir8` stores 190 bits in the code (samples 112, half-sums 60, `y_out` 16, valid flags 2), but the 10.0 ns build reports 115 slice flip-flops.
- **Likely why, to confirm:** (a) Vivado put half-sum bits into the DSP blocks' built-in flip-flops: the slowest paths of the 8.0 ns build start and end at DSP cells named `half_b_q0` and `half_b_q_reg`. (b) Every weight is a multiple of 512, so the lowest 9 bits of each half-sum are always 0 and are probably deleted (up to 18 bits).
- **Why it matters:** an upset can hit a stored bit wherever it is, so fault counts use the bits in the code, never the report's number. A simulated flip in an always-0 bit can never change the output, so counting such flips would inflate the "masked" share.
- **Changed:** M8 (count stored bits from the code); S1 open (should T4 skip always-0 bits?).
- **To confirm:** right after a build, in the same Vivado Tcl Shell (drafted, not yet run):

```
foreach c [get_cells -hier -filter {REF_NAME == DSP48E1}] { puts "$c: AREG=[get_property AREG $c] BREG=[get_property BREG $c] CREG=[get_property CREG $c] MREG=[get_property MREG $c] PREG=[get_property PREG $c]" }
foreach n {x1 x2 x3 x4 x5 x6 x7 half_a_q half_b_q valid_1 y_out out_valid} { puts "$n: [llength [get_cells -hier -filter "REF_NAME == FDRE && NAME =~ ${n}_reg*"]] slice flip-flops" }
```

Record here, for each register, how many bits are in slices, in DSP blocks, or removed; then decide S1.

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
