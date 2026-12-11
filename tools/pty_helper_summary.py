#!/usr/bin/env python3
"""Summarize pinned pseudo-terminal helper shootout samples."""

import csv
import statistics
import sys
from collections import defaultdict

samples = defaultdict(list)
with open(sys.argv[1], newline="", encoding="utf-8") as source:
    for row in csv.DictReader(source):
        samples[row["implementation"], row["case"]].append(float(row["ns_per_op"]))

print("# Pseudo-terminal helper shootout\n")
print("Median nanoseconds per call from five runs pinned to CPU 0 on Bak")
print("(Intel Core i5-10400, Linux 6.18.54-0-lts, GCC 12.2, Zig 0.17.0).")
print("Each sample makes 50,000 calls per function. The posix_openpt case")
print("includes close on each returned descriptor. Lower is faster.")
print("Ratio = Nelibc profile time / host time; below 1x is faster.\n")
print("Run `make pty-helper-diff` for a six-profile behavior comparison and")
print("`make pty-helper-shootout` for fresh timings. Raw samples are in")
print("`docs/pty-helper-shootout-20261211.csv`.\n")
print("| Function | Profile | Host ns | Nelibc ns | Ratio |")
print("|---|---|---:|---:|---:|")
for case in ("posix_openpt", "grantpt", "unlockpt", "ptsname_r", "ptsname"):
    for profile, host_profile in (("nelibc-gcc", "host-gcc"),
                                  ("nelibc-musl", "host-musl"),
                                  ("standalone-gcc", "host-musl"),
                                  ("standalone-zig", "host-musl")):
        host = statistics.median(samples[host_profile, case])
        nelibc = statistics.median(samples[profile, case])
        print(f"| {case} | {profile} vs {host_profile} | {host:.2f} | {nelibc:.2f} | {nelibc / host:.2f}x |")
