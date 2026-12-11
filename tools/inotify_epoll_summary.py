#!/usr/bin/env python3
"""Summarize pinned inotify and epoll timing runs against the matching libc."""

import csv
import statistics
import sys
from collections import defaultdict


def main(path: str) -> None:
    samples = defaultdict(list)
    with open(path, newline="", encoding="utf-8") as stream:
        for row in csv.DictReader(stream):
            samples[(row["implementation"], row["case"])].append(float(row["ns_per_op"]))

    cases = ("epoll_create", "inotify_init", "inotify_init1",
             "inotify_add_watch", "inotify_rm_watch")
    implementations = (("nelibc-gcc", "host-gcc"),
                       ("nelibc-musl", "host-musl"),
                       ("standalone-gcc", "host-musl"),
                       ("standalone-zig", "host-musl"))
    print("# Inotify and epoll shootout")
    print()
    print("Median nanoseconds per call from five runs pinned to one CPU.")
    print("The ratio is Nelibc time divided by the matching host libc time; lower is faster.")
    print("Each sample times 400 batches of 64 calls. Descriptor creation, watch addition,")
    print("and watch removal are timed separately from their setup and cleanup.")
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
        raise SystemExit("usage: inotify_epoll_summary.py raw.csv")
    main(sys.argv[1])
