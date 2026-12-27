#!/usr/bin/env python3
"""Alternate pinned benchmark consumers and keep the raw observations."""

import argparse
import csv
import os
from pathlib import Path
import statistics
import subprocess


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--cpu", type=int, default=min(os.sched_getaffinity(0)))
    parser.add_argument("--out", type=Path, required=True)
    parser.add_argument("--samples", type=int, default=5)
    parser.add_argument("programs", nargs="+", metavar="PROFILE=PATH")
    args = parser.parse_args()
    programs = dict(item.split("=", 1) for item in args.programs)
    if len(programs) != len(args.programs) or args.samples < 1:
        parser.error("expected distinct profiles and a positive sample count")
    os.sched_setaffinity(0, {args.cpu})
    times = {}
    checks = {}
    rows = []
    for sample in range(1, args.samples + 1):
        # Alternate the order to distribute slow machine-wide drift.
        order = list(programs)
        if not sample % 2:
            order.reverse()
        for profile in order:
            raw = subprocess.check_output([programs[profile]], text=True, timeout=120)
            if not raw.strip():
                raise ValueError(f"{profile} produced no samples")
            for name, count, elapsed, checksum in csv.reader(raw.splitlines()):
                n, ns = int(count), int(elapsed)
                if n <= 0 or ns <= 0:
                    raise ValueError(f"invalid timing for {profile} {name}")
                if checks.setdefault(name, (n, checksum)) != (n, checksum):
                    raise ValueError(f"different results for {profile} {name}")
                times.setdefault((name, profile), []).append(ns / n)
                rows.append((name, profile, args.cpu, sample, n, ns, checksum))
    if any(len(values) != args.samples for values in times.values()):
        raise ValueError("incomplete or duplicate benchmark observations")
    with args.out.open("w", newline="") as stream:
        writer = csv.writer(stream, lineterminator="\n")
        writer.writerow(("case", "profile", "cpu", "sample", "calls", "elapsed_ns", "checksum"))
        writer.writerows(rows)
    print(f"Median ns per call on CPU {args.cpu} over {args.samples} samples")
    print("case," + ",".join(programs))
    for name in checks:
        print(name + "," + ",".join(
            f"{statistics.median(times[name, p]):.2f}" if (name, p) in times else ""
            for p in programs))


if __name__ == "__main__":
    main()
