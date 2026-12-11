#!/usr/bin/env python3
"""Summarize pinned Ethernet text conversion timings."""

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
    print("# Ethernet text conversion shootout")
    print()
    print("Median nanoseconds per call from five runs pinned to CPU 0 on Bak")
    print("(Intel Core i5-10400, Linux 6.18.54-0-lts, GCC 12.2, Zig 0.17.0).")
    print("Each sample makes 200,000 calls on one valid six-octet address.")
    print("Host and Nelibc processes alternate for each sample to reduce timing drift.")
    print("Ratio is Nelibc time divided by the matching host library time; lower is faster.")
    print("glibc emits unpadded lowercase octets; musl and standalone emit padded uppercase octets.")
    print()
    print("Run `make ether-text-diff` for the six-profile behavior comparison and")
    print("`make ether-text-shootout` for fresh timings. Raw samples are in")
    print("`docs/ether-text-shootout-20261211.csv`.")
    print()
    print("| Function | Profile | Host ns | Nelibc ns | Ratio |")
    print("|---|---|---:|---:|---:|")
    for case in ("aton-r", "aton", "ntoa-r", "ntoa"):
        for implementation, host in comparisons:
            host_samples = samples[(host, case)]
            implementation_samples = samples[(implementation, case)]
            if len(host_samples) != 5 or len(implementation_samples) != 5:
                raise ValueError(f"expected five samples for {case}: {host}, {implementation}")
            host_ns = statistics.median(host_samples)
            implementation_ns = statistics.median(implementation_samples)
            print(f"| ether_{case.replace('-', '_')} | {implementation} vs {host} | "
                  f"{host_ns:.2f} | {implementation_ns:.2f} | "
                  f"{implementation_ns / host_ns:.2f}x |")


if __name__ == "__main__":
    if len(sys.argv) != 2:
        raise SystemExit("usage: ether_text_summary.py raw.csv")
    main(sys.argv[1])
