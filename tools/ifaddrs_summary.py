#!/usr/bin/env python3
"""Summarize pinned interface snapshot shootout samples."""

import csv
import statistics
import sys
from collections import defaultdict

samples = defaultdict(list)
with open(sys.argv[1], newline="", encoding="utf-8") as source:
    for row in csv.DictReader(source):
        samples[row["implementation"], row["case"]].append(float(row["ns_per_op"]))

print("# Interface snapshot shootout\n")
print("Median nanoseconds per call from five runs pinned to CPU 0 on Bak")
print("(Intel Core i5-10400, Linux 6.18.54-0-lts, GCC 12.2, Zig 0.17.0).")
print("Each sample takes and frees 2,000 loopback/network interface snapshots.")
print("The getifaddrs cost includes netlink I/O and allocation; lower is faster.\n")
print("Run `make ifaddrs-diff` for a normalized behavior comparison and")
print("`make ifaddrs-shootout` for fresh timings. Raw samples are in")
print("`docs/ifaddrs-shootout-20261211.csv`.\n")
print("| Function | Profile | Host ns | Nelibc ns | Ratio |")
print("|---|---|---:|---:|---:|")
for case in ("getifaddrs", "freeifaddrs"):
    for suffix in ("gcc", "musl"):
        host = statistics.median(samples[f"host-{suffix}", case])
        nelibc = statistics.median(samples[f"nelibc-{suffix}", case])
        print(f"| {case} | {suffix} | {host:.2f} | {nelibc:.2f} | {nelibc / host:.2f}x |")
