#!/usr/bin/env python3
"""Compare statvfs snapshots while allowing a small live pool-size change."""

import csv
import sys


FIELDS = ("label", "f_bsize", "f_frsize", "f_blocks", "f_fsid", "f_flag", "f_namemax")
BLOCK_DRIFT = 16


def read(path: str) -> list[tuple[str, ...]]:
    with open(path, newline="", encoding="utf-8") as stream:
        rows = [tuple(row) for row in csv.reader(stream)]
    if len(rows) != 3 or any(len(row) != len(FIELDS) for row in rows):
        raise ValueError(f"{path}: expected three seven-column statvfs rows")
    return rows


def main(host_path: str, nelibc_path: str) -> None:
    for host, nelibc in zip(read(host_path), read(nelibc_path)):
        if host[0] != nelibc[0]:
            raise ValueError(f"row mismatch: {host[0]} != {nelibc[0]}")
        for index, field in enumerate(FIELDS[1:], 1):
            left, right = int(host[index]), int(nelibc[index])
            allowed = BLOCK_DRIFT if field == "f_blocks" and host[0] != "proc" else 0
            if abs(left - right) > allowed:
                raise ValueError(f"{host[0]} {field}: host={left}, nelibc={right}, allowed drift={allowed}")
    print("path-stat-compare: stable fields match; live f_blocks differs by at most 16")


if __name__ == "__main__":
    if len(sys.argv) != 3:
        raise SystemExit("usage: path_stat_compare.py host.csv nelibc.csv")
    main(sys.argv[1], sys.argv[2])
