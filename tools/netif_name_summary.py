#!/usr/bin/env python3
"""Summarize pinned interface-name conversion shootout samples."""

import csv
import statistics
import sys
from collections import defaultdict

samples = defaultdict(list)
with open(sys.argv[1], newline="", encoding="utf-8") as source:
    for row in csv.DictReader(source):
        samples[row["implementation"], row["case"]].append(float(row["ns_per_op"]))

print("# Interface name conversion shootout\n")
print("Median nanoseconds per call from five runs pinned to CPU 0 on Bak")
print("(Intel Core i5-10400, Linux 6.18.54-0-lts, GCC 12.2, Zig 0.17.0).")
print("Each sample makes 50,000 calls on the loopback interface. Lower is faster.")
print("The benchmark includes socket creation, ioctl, and close where used.\n")
print("Run `make netif-name-diff` to compare behavior and")
print("`make netif-name-shootout` for fresh timings. Raw samples are in")
print("`docs/netif-name-shootout-20261211.csv`.\n")
print("| Function | Profile | Host ns | Nelibc ns | Ratio |")
print("|---|---|---:|---:|---:|")
for case, function in (("nametoindex", "if_nametoindex"),
                       ("indextoname", "if_indextoname")):
    for suffix in ("gcc", "musl"):
        host = statistics.median(samples[f"host-{suffix}", case])
        nelibc = statistics.median(samples[f"nelibc-{suffix}", case])
        print(f"| {function} | {suffix} | {host:.2f} | {nelibc:.2f} | {nelibc / host:.2f}x |")
