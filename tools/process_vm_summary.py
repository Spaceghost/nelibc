#!/usr/bin/env python3
"""Summarize pinned process_vm read/write timing samples."""

import csv
import statistics
import sys
from collections import defaultdict


def main(path: str) -> None:
    samples = defaultdict(list)
    with open(path, newline="", encoding="utf-8") as stream:
        for row in csv.DictReader(stream):
            key = (row["implementation"], row["case"], int(row["bytes"]))
            samples[key].append(float(row["ns_per_op"]))

    implementations = (("nelibc-gcc", "host-gcc"),
                       ("nelibc-musl", "host-musl"),
                       ("standalone-gcc", "host-musl"),
                       ("standalone-zig", "host-musl"))
    print("# Cross-process memory shootout")
    print()
    print("Median nanoseconds per call from five runs pinned to CPU 0.")
    print("Each sample copies between two buffers in the same process using 20,000 calls.")
    print("The ratio is Nelibc time divided by the matching host libc time; lower is faster.")
    print()
    print("| Function | Bytes | Profile | Host ns | Nelibc ns | Ratio |")
    print("|---|---:|---|---:|---:|---:|")
    for case in ("readv", "writev"):
        for size in (64, 4096, 65536):
            for implementation, host in implementations:
                host_samples = samples[(host, case, size)]
                implementation_samples = samples[(implementation, case, size)]
                if len(host_samples) != 5 or len(implementation_samples) != 5:
                    raise ValueError(f"expected five samples for {case}/{size}: {host}, {implementation}")
                host_ns = statistics.median(host_samples)
                implementation_ns = statistics.median(implementation_samples)
                print(f"| process_vm_{case} | {size} | {implementation} vs {host} | "
                      f"{host_ns:.2f} | {implementation_ns:.2f} | "
                      f"{implementation_ns / host_ns:.2f}x |")


if __name__ == "__main__":
    if len(sys.argv) != 2:
        raise SystemExit("usage: process_vm_summary.py raw.csv")
    main(sys.argv[1])
