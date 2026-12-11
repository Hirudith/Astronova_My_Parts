"""Reference model for fir8 (docs/SPEC.md, section 3).

Drafted with Claude; checked and owned by Hirudith.

The model is written from the formula, not from the Verilog:

    y[n] = floor( sum_{k=0..7} h[k] * x[n-k] / 2**15 )

Running this file:
  1. checks the model against cases worked out by hand,
  2. writes sim/vectors/fir_vectors.txt for the testbenches (T1, T3),
  3. writes sim/vectors/fir_trial.txt, a short stream for the fault trials (T4, T5).

Vector file format, one input sample per line:
    <rst> <x> <y>
  rst  1 = reset the filter just before this sample, 0 = no reset
  x    input sample, 4 hex digits (16-bit two's complement)
  y    output the filter must give for this sample, 4 hex digits

Options (use them only after writing your own answers to E1 and E2 in SPEC.md):
  --check-width W   is a W-bit accumulator always big enough? (exercise E1)
  --report          largest |sum| seen in the vectors, and how often the
                    16-bit clamp changed a result (exercise E2)
"""
from pathlib import Path
import argparse
import random

COEFFS = [512, 2048, 5120, 8704, 8704, 5120, 2048, 512]  # Q15, same as the team's filter
TAPS = len(COEFFS)
FRAC_BITS = 15
XMIN, XMAX = -32768, 32767          # range of a 16-bit signed number
SEED = 20261209                     # fixed, so the random vectors are the same every run

REPO = Path(__file__).resolve().parent.parent
VECTOR_FILE = REPO / "sim" / "vectors" / "fir_vectors.txt"
TRIAL_FILE = REPO / "sim" / "vectors" / "fir_trial.txt"   # short stream for fault trials (T4, T5)
TRIAL_SAMPLES = 24


class Fir8Model:
    """Bit-exact model of one fir8 filter."""

    def __init__(self):
        self.history = [0] * (TAPS - 1)  # x[n-1], x[n-2], ..., x[n-7]
        self.max_abs_sum = 0             # for --report
        self.clamp_used = 0              # for --report

    def reset(self):
        self.history = [0] * (TAPS - 1)

    def step(self, x):
        """Take one input sample, return the output for it."""
        assert XMIN <= x <= XMAX, f"input {x} is not a 16-bit signed number"
        samples = [x] + self.history                      # x[n], x[n-1], ..., x[n-7]
        total = sum(h * s for h, s in zip(COEFFS, samples))
        self.max_abs_sum = max(self.max_abs_sum, abs(total))
        y = total >> FRAC_BITS        # Python's >> rounds down, also for negative numbers
        if y > XMAX:
            y, self.clamp_used = XMAX, self.clamp_used + 1
        elif y < XMIN:
            y, self.clamp_used = XMIN, self.clamp_used + 1
        self.history = [x] + self.history[:-1]            # shift the stored samples
        return y


def hand_checks():
    """Cases worked out by hand. If one fails, the model is wrong, not the Verilog."""
    m = Fir8Model()
    # Impulse of 32767 (just under 1.0): each output is floor(32767*h/32768) = h - 1.
    got = [m.step(32767)] + [m.step(0) for _ in range(9)]
    assert got == [h - 1 for h in COEFFS] + [0, 0], got

    m.reset()
    # Impulse of -32768 (exactly -1.0): each output is exactly -h.
    got = [m.step(-32768)] + [m.step(0) for _ in range(8)]
    assert got == [-h for h in COEFFS] + [0], got

    m.reset()
    # Constant 0.5: running sums of h times 0.5, then 16384 once all 8 taps are full.
    got = [m.step(16384) for _ in range(9)]
    running, expect = 0, []
    for h in COEFFS:
        running += h
        expect.append(running // 2)
    assert got == expect + [16384], got
    assert got[0] == 256  # the team's TMR testbench expects 256 for this input too

    m.reset()
    # Constant -1: rounding DOWN gives -1 every time. Rounding towards zero would give 0.
    got = [m.step(-1) for _ in range(9)]
    assert got == [-1] * 9, got


def to_hex16(value):
    return f"{value & 0xFFFF:04x}"


def build_vectors():
    """Return a list of (rst, x) pairs covering the cases in SPEC.md, test T1."""
    rng = random.Random(SEED)
    blocks = [
        [32767] + [0] * 15,                                   # positive impulse
        [-32768] + [0] * 15,                                  # negative impulse
        [16384] * 20,                                         # constant 0.5
        [32767] * 20 + [-32768] * 20,                         # largest step up and down
        [-1] * 20,                                            # checks rounding down
        [32767 if i % 2 == 0 else -32768 for i in range(32)], # fastest possible change
        [rng.randint(-100, 100) for _ in range(300)],          # small values: rounding
        [rng.randint(XMIN, XMAX) for _ in range(2000)],        # random, full range
    ]
    vectors = []
    for block in blocks:                                      # reset before every block
        vectors += [(1 if i == 0 else 0, x) for i, x in enumerate(block)]
    # A reset in the middle of a stream, without a gap in the samples.
    tail = [rng.randint(XMIN, XMAX) for _ in range(100)]
    vectors += [(1 if i in (0, 50) else 0, x) for i, x in enumerate(tail)]
    return vectors


def write_vectors(vectors, path=VECTOR_FILE):
    model = Fir8Model()
    lines = []
    for rst, x in vectors:
        if rst:
            model.reset()
        y = model.step(x)
        lines.append(f"{rst} {to_hex16(x)} {to_hex16(y)}")
    path.parent.mkdir(parents=True, exist_ok=True)
    path.write_text("\n".join(lines) + "\n")
    return model


def trial_vectors():
    """One short stream, reset first, that every fault trial replays (tests T4, T5)."""
    rng = random.Random(SEED + 1)
    return [(1 if i == 0 else 0, rng.randint(XMIN, XMAX)) for i in range(TRIAL_SAMPLES)]


def check_width(width):
    """Exercise E1: is a signed accumulator of `width` bits always big enough?"""
    pos = sum(h for h in COEFFS if h > 0)
    neg = sum(h for h in COEFFS if h < 0)
    largest = XMAX * pos + XMIN * neg      # biggest possible sum
    smallest = XMIN * pos + XMAX * neg     # most negative possible sum
    fits = -(2 ** (width - 1)) <= smallest and largest <= 2 ** (width - 1) - 1
    print(f"E1: a {width}-bit signed accumulator {'always fits' if fits else 'can overflow'}.")


def main():
    parser = argparse.ArgumentParser(description=__doc__.splitlines()[0])
    parser.add_argument("--check-width", type=int, metavar="W")
    parser.add_argument("--report", action="store_true")
    args = parser.parse_args()

    hand_checks()
    vectors = build_vectors()
    model = write_vectors(vectors)
    write_vectors(trial_vectors(), TRIAL_FILE)
    print(f"Model hand checks passed. Wrote {len(vectors)} vectors to "
          f"{VECTOR_FILE.relative_to(REPO)} and {TRIAL_SAMPLES} to {TRIAL_FILE.relative_to(REPO)}")

    if args.check_width:
        check_width(args.check_width)
    if args.report:
        print(f"E2 data: largest |sum| in the vectors = {model.max_abs_sum}; "
              f"the 16-bit clamp changed {model.clamp_used} results.")


if __name__ == "__main__":
    main()
