#!/usr/bin/env python3
"""Summarize pinned interface-list shootout samples."""

import csv
import statistics
import sys
from collections import defaultdict

samples = defaultdict(list)
with open(sys.argv[1], newline="", encoding="utf-8") as source:
    for row in csv.DictReader(source):
        samples[row["implementation"], row["case"]].append(float(row["ns_per_op"]))

print("# Interface list shootout\n")
print("Median nanoseconds per call from five runs pinned to CPU 0 on Bak")
print("(Intel Core i5-10400, Linux 6.18.54-0-lts, GCC 12.2, Zig 0.17.0).")
print("Each sample creates and frees 2,000 interface lists. Lower is faster.")
print("List creation includes netlink I/O and allocation; freeing is timed separately.\n")
print("Run `make if-nameindex-diff` for a six-profile behavior comparison and")
print("`make if-nameindex-shootout` for fresh timings. Raw samples are in")
print("`docs/if-nameindex-shootout-20261211.csv`.\n")
print("| Function | Profile | Host ns | Nelibc ns | Ratio |")
print("|---|---|---:|---:|---:|")
for case in ("if_nameindex", "if_freenameindex"):
    for profile, host_profile in (("nelibc-gcc", "host-gcc"),
                                  ("nelibc-musl", "host-musl"),
                                  ("standalone-gcc", "host-musl"),
                                  ("standalone-zig", "host-musl")):
        host = statistics.median(samples[host_profile, case])
        nelibc = statistics.median(samples[profile, case])
        print(f"| {case} | {profile} vs {host_profile} | {host:.2f} | {nelibc:.2f} | {nelibc / host:.2f}x |")
