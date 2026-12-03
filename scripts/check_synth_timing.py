#!/usr/bin/env python3
"""Classify Vivado OOC reports; synthesis success is independent of timing."""
import re
import sys
from pathlib import Path


def classify(work: Path, requested_period: float) -> str:
    timing = (work / "timing.rpt").read_text()
    checks = (work / "check_timing.rpt").read_text()
    period = float((work / "clock-period.txt").read_text())
    # Parse only the Design Timing Summary, never an individual clock/path row.
    match = re.search(r"^\s+WNS\(ns\).*\n[^\n]*\n([^\n]+)", timing, re.M)
    values = match.group(1).split() if match else []
    if len(values) != 12:
        return "TIMING=NOT_ASSESSED\nREASON=unrecognized aggregate timing report\n"
    try:
        wns, tns, sfail, stotal, whs, ths, hfail, htotal, wpws, tpws, pfail, ptotal = map(float, values)
    except ValueError:
        return "TIMING=NOT_ASSESSED\nREASON=missing aggregate timing values\n"
    required = {"no_clock", "constant_clock", "pulse_width_clock",
                "unconstrained_internal_endpoints", "no_input_delay", "no_output_delay",
                "multiple_clock", "generated_clocks", "loops", "partial_input_delay",
                "partial_output_delay", "latch_loops"}
    counts = dict(re.findall(r"^\d+\. checking (\w+) \((\d+)\)", checks, re.M))
    complete = (required <= counts.keys() and all(int(counts[key]) == 0 for key in required)
                and stotal > 0 and htotal > 0 and requested_period > 0
                and abs(period - requested_period) < 1e-6)
    violated = min(wns, tns, whs, ths, wpws, tpws) < 0 or max(sfail, hfail, pfail) > 0
    status = "VIOLATED" if violated else "MET" if complete else "NOT_ASSESSED"
    return (f"TIMING={status}\nWNS={wns} TNS={tns} WHS={whs} THS={ths} "
            f"WPWS={wpws} TPWS={tpws}\nCLOCK_PERIOD={period} "
            f"CONSTRAINTS={'COMPLETE' if complete else 'NOT_ASSESSED'}\n"
            "SCOPE=post-synthesis OOC estimate; not routed signoff\n")


if __name__ == "__main__":
    try:
        print(classify(Path(sys.argv[1]), float(sys.argv[2])), end="")
    except (OSError, ValueError) as error:
        print(f"TIMING=NOT_ASSESSED\nREASON={error}")
