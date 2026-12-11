#!/usr/bin/env python3
"""Summarize pinned DNS integer-field timing samples."""

import csv
import statistics
import sys
from collections import defaultdict


def main(path: str) -> None:
    samples = defaultdict(list)
    with open(path, newline="", encoding="utf-8") as stream:
        for row in csv.DictReader(stream):
            samples[(row["implementation"], row["case"])].append(float(row["ns_per_op"]))

    comparisons = (("nelibc-gcc", "host-gcc"),
                   ("nelibc-musl", "host-musl"),
                   ("standalone-gcc", "host-musl"),
                   ("standalone-zig", "host-musl"))
    print("# DNS integer field shootout")
    print()
    print("Median nanoseconds per call from five runs pinned to CPU 0 on Bak")
    print("(Intel Core i5-10400, Linux 6.18.54-0-lts, GCC 12.2, Zig 0.17.0).")
    print("Each sample makes 5,000,000 direct function calls on an unaligned byte buffer.")
    print("Host and Nelibc processes alternate for each sample to reduce timing drift.")
    print("Ratio is Nelibc time divided by the matching host library time; lower is faster.")
    print("The GCC host calls glibc's libresolv; the Zig/musl host calls musl libc.")
    print()
    print("Run `make nameser-integer-diff` for the six-profile behavior comparison and")
    print("`make nameser-integer-shootout` for fresh timings. Raw samples are in")
    print("`docs/nameser-integer-shootout-20261211.csv`.")
    print()
    print("| Function | Profile | Host ns | Nelibc ns | Ratio |")
    print("|---|---|---:|---:|---:|")
    for case in ("get16", "get32", "put16", "put32"):
        for implementation, host in comparisons:
            host_samples = samples[(host, case)]
            implementation_samples = samples[(implementation, case)]
            if len(host_samples) != 5 or len(implementation_samples) != 5:
                raise ValueError(f"expected five samples for {case}: {host}, {implementation}")
            host_ns = statistics.median(host_samples)
            implementation_ns = statistics.median(implementation_samples)
            print(f"| ns_{case} | {implementation} vs {host} | "
                  f"{host_ns:.2f} | {implementation_ns:.2f} | "
                  f"{implementation_ns / host_ns:.2f}x |")


if __name__ == "__main__":
    if len(sys.argv) != 2:
        raise SystemExit("usage: nameser_integer_summary.py raw.csv")
    main(sys.argv[1])
