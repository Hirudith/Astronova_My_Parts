"""Comparison table and TMR overhead, from results/vivado/hw_summary.csv.

Drafted with Claude; checked and owned by Hirudith.

Builds the table in Hirudith's task sheet (section 5): one row per parameter,
one column per design, and the overhead of each protected design against the
unprotected one (fir8), using

    overhead = (R_protected - R_unprotected) / R_unprotected x 100 %

When the unprotected count is 0 (for example block RAM), a percentage has no
meaning, so the absolute difference is given instead, as the sheet asks.
Only designs built for the same part and clock as fir8 are compared. The clock is
10.0 ns (decision M7) unless another period is given, for example
python3 scripts/overhead.py 8.0

Run from the repository root:  python3 scripts/overhead.py
Writes results/vivado/comparison.csv and prints the same table.
"""
import csv
import sys
from pathlib import Path

REPO = Path(__file__).resolve().parent.parent
SUMMARY = REPO / "results" / "vivado" / "hw_summary.csv"
OUT = REPO / "results" / "vivado" / "comparison.csv"

BASELINE = "fir8"
PERIOD = sys.argv[1] if len(sys.argv) > 1 else "10.0"   # clock period to compare (decision M7)
ORDER = ["fir8", "fir8_tmr", "fir8_switchable"]          # column order when present
ROWS = [  # (label, column in hw_summary.csv, compute overhead?)
    ("LUTs", "luts", True),
    ("Flip-flops", "ffs", True),
    ("DSPs", "dsps", True),
    ("Block RAM tiles", "bram_tiles", True),
    ("Setup slack (ns)", "wns_ns", False),
    ("Fastest clock (MHz)", "fmax_mhz", False),
    ("Dynamic power, estimate (W)", "power_dynamic_w", True),
    ("Total power, estimate (W)", "power_total_w", False),
    ("Latency (clock cycles)", "latency_cycles", False),
    ("Outputs per clock cycle", "outputs_per_cycle", False),
]


def as_number(text):
    try:
        return float(text)
    except (TypeError, ValueError):
        return None


def overhead(protected, base):
    p, b = as_number(protected), as_number(base)
    if p is None or b is None:
        return "NA"
    if b == 0:
        return f"{p - b:+g} (absolute)"
    return f"{(p - b) / b * 100:+.1f} %"


def main():
    if not SUMMARY.exists():
        raise SystemExit("No results/vivado/hw_summary.csv yet: run scripts/vivado_ooc.tcl first.")
    rows = list(csv.DictReader(SUMMARY.open(newline="")))
    base = next((r for r in rows
                 if r["design"] == BASELINE and r["clock_period_ns"] == PERIOD), None)
    if base is None:
        raise SystemExit(f"fir8 at {PERIOD} ns is not in hw_summary.csv yet: build it first.")

    same = [r for r in rows
            if r["part"] == base["part"] and r["clock_period_ns"] == base["clock_period_ns"]]
    same.sort(key=lambda r: ORDER.index(r["design"]) if r["design"] in ORDER else len(ORDER))
    others = [r for r in same if r["design"] != BASELINE]

    header = ["parameter"] + [r["design"] for r in same] + [f"overhead {r['design']}" for r in others]
    table = []
    for label, key, with_overhead in ROWS:
        line = [label] + [r.get(key, "NA") for r in same]
        line += [overhead(r.get(key), base.get(key)) if with_overhead else "" for r in others]
        table.append(line)

    with OUT.open("w", newline="") as f:
        writer = csv.writer(f)
        writer.writerow(header)
        writer.writerows(table)

    print(f"Part {base['part']}, clock period {base['clock_period_ns']} ns "
          f"(built out of context; power figures are Vivado estimates)\n")
    widths = [max(len(str(x)) for x in col) for col in zip(header, *table)]
    for line in [header] + table:
        print("  ".join(str(x).ljust(w) for x, w in zip(line, widths)))
    print(f"\nWritten to {OUT.relative_to(REPO)}")


if __name__ == "__main__":
    main()
