#!/usr/bin/env python3
"""Compare checked profile_shootout.py CSVs from two build directories."""

import argparse
import csv
from pathlib import Path
from statistics import median
import sys

from profile_shootout import RAW_FIELDS


def read_suite(path, samples):
    times = {}
    checks = {}
    cpu = None
    with path.open(newline="") as stream:
        reader = csv.reader(stream, strict=True)
        if tuple(next(reader, ())) != RAW_FIELDS:
            raise ValueError(f"{path}: expected a profile shootout CSV")
        for row in reader:
            where = f"{path}:{reader.line_num}"
            if len(row) != len(RAW_FIELDS) or not all(row[:2]):
                raise ValueError(f"{where}: malformed observation")
            case, profile = row[:2]
            checksum = row[-1]
            if not checksum.strip():
                raise ValueError(f"{where}: missing checksum for {case}")
            try:
                core, sample, calls, ns = map(int, row[2:-1])
            except ValueError as error:
                raise ValueError(f"{where}: invalid measurement") from error
            if core < 0 or calls < 1 or ns < 1 or not 1 <= sample <= samples:
                raise ValueError(f"{where}: invalid measurement")
            if cpu is None:
                cpu = core
            if core != cpu:
                raise ValueError(f"{where}: changed CPU")
            if checks.setdefault(case, (calls, checksum)) != (calls, checksum):
                raise ValueError(f"{where}: different results for {case}")
            pair = times.setdefault((case, profile), {})
            if sample in pair:
                raise ValueError(f"{where}: duplicate sample for {case}/{profile}")
            pair[sample] = ns / calls

    if not times:
        raise ValueError(f"{path}: no observations")
    for (case, profile), pair in times.items():
        if len(pair) != samples:
            raise ValueError(f"{path}: incomplete samples for {case}/{profile}")
    return cpu, checks, {key: median(pair.values()) for key, pair in times.items()}


def compare(before, after, suites, samples):
    rows = []
    for suite in suites:
        name = suite + ".csv"
        cpu, checks, first = read_suite(before / name, samples)
        other_cpu, other_checks, second = read_suite(after / name, samples)
        if cpu != other_cpu:
            raise ValueError(f"{suite}: different CPUs")
        if first.keys() != second.keys():
            raise ValueError(f"{suite}: different cases or profiles")
        for (case, profile), a in first.items():
            if checks[case] != other_checks[case]:
                raise ValueError(f"{suite}: different call count or checksum for {case}")
            b = second[case, profile]
            rows.append((suite, case, profile, checks[case][0], cpu,
                         f"{a:.2f}", f"{b:.2f}", f"{100 * (b / a - 1):.2f}"))
    return rows


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("before", type=Path)
    parser.add_argument("after", type=Path)
    parser.add_argument("suites", nargs="+", help="CSV basenames without .csv")
    parser.add_argument("--samples", type=int, default=5, help="expected samples per pair")
    parser.add_argument("--labels", nargs=2, default=("before", "after"))
    args = parser.parse_args()
    if args.samples < 1:
        parser.error("--samples must be positive")
    if len(set(args.suites)) != len(args.suites) or any(Path(s).name != s for s in args.suites):
        parser.error("expected distinct suite basenames")
    if args.labels[0] == args.labels[1]:
        parser.error("expected distinct column labels")
    try:
        rows = compare(args.before, args.after, args.suites, args.samples)
    except (OSError, ValueError, csv.Error) as error:
        parser.error(str(error))

    writer = csv.writer(sys.stdout, lineterminator="\n")
    writer.writerow(("suite", "case", "profile", "calls", "cpu",
                     "ns_" + args.labels[0], "ns_" + args.labels[1], "change_pct"))
    writer.writerows(rows)


if __name__ == "__main__":
    main()
