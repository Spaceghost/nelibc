#!/usr/bin/env python3
"""Alternate pinned benchmark consumers and keep the raw observations."""

import argparse
import csv
import os
from pathlib import Path
import statistics
import subprocess

RAW_FIELDS = ("case", "profile", "cpu", "sample", "calls", "elapsed_ns", "checksum")


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--cpu", type=int, default=min(os.sched_getaffinity(0)))
    parser.add_argument("--out", type=Path, required=True)
    parser.add_argument("--samples", type=int, default=5)
    parser.add_argument("programs", nargs="+", metavar="PROFILE=PATH")
    args = parser.parse_args()
    programs = {}
    for item in args.programs:
        profile, _, path = item.partition("=")
        if not profile or not path or profile in programs:
            parser.error("expected distinct PROFILE=PATH arguments")
        programs[profile] = path
    if args.samples < 1:
        parser.error("expected a positive sample count")
    if args.cpu not in os.sched_getaffinity(0):
        parser.error(f"CPU {args.cpu} is outside the current affinity mask")
    os.sched_setaffinity(0, {args.cpu})
    times = {}
    checks = {}
    cases = {}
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
            seen = set()
            for name, count, elapsed, checksum in csv.reader(raw.splitlines()):
                if not name or name in seen:
                    raise ValueError(f"{profile} sample {sample}: missing or duplicate case {name!r}")
                if not checksum.strip():
                    raise ValueError(f"{profile} sample {sample}: missing checksum for {name}")
                seen.add(name)
                n, ns = int(count), int(elapsed)
                if n <= 0 or ns <= 0:
                    raise ValueError(f"invalid timing for {profile} {name}")
                if checks.setdefault(name, (n, checksum)) != (n, checksum):
                    raise ValueError(f"different results for {profile} {name}")
                times.setdefault((name, profile), []).append(ns / n)
                rows.append((name, profile, args.cpu, sample, n, ns, checksum))
            # Profiles may offer different APIs, but each must run the same
            # cases once per sample. Check before aggregating across samples.
            if cases.setdefault(profile, seen) != seen:
                changed = sorted(cases[profile] ^ seen)
                raise ValueError(f"{profile} sample {sample}: changed cases {changed}")
    with args.out.open("w", newline="") as stream:
        writer = csv.writer(stream, lineterminator="\n")
        writer.writerow(RAW_FIELDS)
        writer.writerows(rows)
    print(f"Median ns per call on CPU {args.cpu} over {args.samples} samples")
    print("case," + ",".join(programs))
    for name in checks:
        print(name + "," + ",".join(
            f"{statistics.median(times[name, p]):.2f}" if (name, p) in times else ""
            for p in programs))


if __name__ == "__main__":
    main()
