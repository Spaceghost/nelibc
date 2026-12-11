#!/usr/bin/env python3
"""Summarize pinned search.h helper timing samples."""

import csv
import statistics
import sys
from collections import defaultdict


def main(path: str) -> None:
    samples = defaultdict(list)
    with open(path, newline="", encoding="utf-8") as stream:
        for row in csv.DictReader(stream):
            samples[(row["implementation"], row["case"])].append(float(row["ns_per_op"]))

    cases = ("lfind-hit", "lfind-miss", "lsearch-hit", "lsearch-append", "insque-remque")
    comparisons = (("nelibc-gcc", "host-gcc"),
                   ("nelibc-musl", "host-musl"),
                   ("standalone-gcc", "host-musl"),
                   ("standalone-zig", "host-musl"))
    print("# Linear search and queue shootout")
    print()
    print("Median nanoseconds per operation from five runs pinned to CPU 0 on Bak")
    print("(Intel Core i5-10400, Linux 6.18.54-0-lts, GCC 12.2, Zig 0.17.0).")
    print("Each sample makes 200,000 calls; searches use 32 integers, with a hit at index 20.")
    print("`lsearch-append` resets the count to 32 before each call, so the same spare slot is reused.")
    print("The queue case times two `insque` calls and one `remque` call together.")
    print("Ratio is Nelibc time divided by the matching host libc time; lower is faster.")
    print()
    print("Run `make search-linear-diff` for the six-profile behavior comparison and")
    print("`make search-linear-shootout` for fresh timings. Both targets are part of the")
    print("repository smoke and shootout matrices. Raw samples are in")
    print("`docs/search-linear-shootout-20261211.csv`.")
    print()
    print("| Case | Profile | Host ns | Nelibc ns | Ratio |")
    print("|---|---|---:|---:|---:|")
    for case in cases:
        for implementation, host in comparisons:
            host_samples = samples[(host, case)]
            implementation_samples = samples[(implementation, case)]
            if len(host_samples) != 5 or len(implementation_samples) != 5:
                raise ValueError(f"expected five samples for {case}: {host}, {implementation}")
            host_ns = statistics.median(host_samples)
            implementation_ns = statistics.median(implementation_samples)
            print(f"| {case} | {implementation} vs {host} | "
                  f"{host_ns:.2f} | {implementation_ns:.2f} | "
                  f"{implementation_ns / host_ns:.2f}x |")


if __name__ == "__main__":
    if len(sys.argv) != 2:
        raise SystemExit("usage: search_linear_summary.py raw.csv")
    main(sys.argv[1])
