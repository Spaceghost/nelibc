#!/usr/bin/env python3
"""Summarize pinned CPU information timings against the matching libc."""

import csv
import statistics
import sys
from collections import defaultdict


def main(path: str) -> None:
    samples = defaultdict(list)
    with open(path, newline="", encoding="utf-8") as stream:
        for row in csv.DictReader(stream):
            samples[(row["implementation"], row["case"])].append(float(row["ns_per_op"]))

    cases = ("get_nprocs", "get_nprocs_conf", "get_phys_pages",
             "get_avphys_pages", "getloadavg", "sched_getcpu")
    implementations = (("nelibc-gcc", "host-gcc"),
                       ("nelibc-musl", "host-musl"),
                       ("standalone-gcc", "host-musl"),
                       ("standalone-zig", "host-musl"))
    print("# CPU and memory information shootout")
    print()
    print("Median nanoseconds per call from five runs pinned to CPU 0.")
    print("The ratio is Nelibc time divided by the matching host libc time; lower is faster.")
    print("Each sample makes 100,000 calls. Host GCC uses glibc; Zig uses musl.")
    print("Hybrid `sched_getcpu` remains host delegated; standalone rows measure Nelibc's vDSO path.")
    print("The glibc CPU counts use the online/configured system count, while Nelibc and musl use the calling thread's affinity mask; their timing ratios compare different count semantics.")
    print()
    print("| Function | Profile | Host ns | Nelibc ns | Ratio |")
    print("|---|---|---:|---:|---:|")
    for case in cases:
        for implementation, host in implementations:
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
        raise SystemExit("usage: cpu_info_summary.py raw.csv")
    main(sys.argv[1])
