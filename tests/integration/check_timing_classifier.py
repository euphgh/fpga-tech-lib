#!/usr/bin/env python3
"""Exercise the synthetic timing-classification branches of check_synth_timing.py."""
import subprocess
import sys
import tempfile
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
CHECKER = ROOT / "scripts" / "check_synth_timing.py"

TIMING = """| Design Timing Summary
| ---------------------
-------------------------------------------------------------------------------------------------

    WNS(ns)      TNS(ns)  TNS Failing Endpoints  TNS Total Endpoints      WHS(ns)      THS(ns)  THS Failing Endpoints  THS Total Endpoints     WPWS(ns)     TPWS(ns)  TPWS Failing Endpoints  TPWS Total Endpoints
    -------      -------  ---------------------  -------------------      -------      -------  ---------------------  -------------------     --------     --------  ----------------------  --------------------
{values}
"""

CHECK_TIMING = "\n".join(
    f"{index}. checking {name} ({count})"
    for index, (name, count) in enumerate(
        [
            ("no_clock", 0),
            ("constant_clock", 0),
            ("pulse_width_clock", 0),
            ("unconstrained_internal_endpoints", 0),
            ("no_input_delay", 0),
            ("no_output_delay", 0),
            ("multiple_clock", 0),
            ("generated_clocks", 0),
            ("loops", 0),
            ("partial_input_delay", 0),
            ("partial_output_delay", 0),
            ("latch_loops", 0),
        ],
        1,
    )
) + "\n"

MET = "7.202 0.000 0 320 0.198 0.000 0 320 4.332 0.000 0 64"
VIOLATED = "-1.798 -407.218 320 320 0.198 0.000 0 320 -0.336 -10.752 32 64"


def run_case(name, expected, *, values=MET, checks=CHECK_TIMING, period="10.000",
             requested="10", timing=True):
    with tempfile.TemporaryDirectory() as directory:
        work = Path(directory)
        if timing:
            (work / "timing.rpt").write_text(TIMING.format(values=values))
        else:
            (work / "timing.rpt").write_text("Timing Summary Report\nNo aggregate values.\n")
        (work / "check_timing.rpt").write_text(checks)
        if period is not None:
            (work / "clock-period.txt").write_text(period + "\n")
        result = subprocess.run(
            [sys.executable, str(CHECKER), str(work), requested],
            text=True, capture_output=True, check=False,
        )
        actual = result.stdout.splitlines()[0] if result.stdout else "<empty>"
        if actual == expected:
            print(f"PASS timing {name}: {actual}")
            return 0
        print(f"FAIL timing {name}: expected {expected}, got {actual}")
        print(result.stdout)
        print(result.stderr)
        return 1


def main():
    failures = 0
    failures += run_case("met", "TIMING=MET")
    failures += run_case("violated", "TIMING=VIOLATED", values=VIOLATED, requested="1")
    failures += run_case(
        "incomplete-constraints", "TIMING=NOT_ASSESSED",
        checks=CHECK_TIMING.replace("no_clock (0)", "no_clock (2)"),
    )
    failures += run_case(
        "missing-category", "TIMING=NOT_ASSESSED",
        checks=CHECK_TIMING.replace("12. checking latch_loops (0)\n", ""),
    )
    failures += run_case("malformed-report", "TIMING=NOT_ASSESSED", timing=False)
    failures += run_case("period-mismatch", "TIMING=NOT_ASSESSED", requested="20")
    failures += run_case("unparseable-period", "TIMING=NOT_ASSESSED", period="NA")
    failures += run_case("missing-period-file", "TIMING=NOT_ASSESSED", period=None)
    failures += run_case(
        "failing-endpoint", "TIMING=VIOLATED", values=MET.replace("0 320", "1 320", 1),
    )
    if failures:
        print(f"{failures} timing classification test(s) failed", file=sys.stderr)
        return 1
    print("All timing classification tests passed")
    return 0


if __name__ == "__main__":
    sys.exit(main())
