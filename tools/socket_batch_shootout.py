"""Compare correctness-checked loopback UDP batches using randomized rounds."""

import argparse
import csv
import os
from pathlib import Path
import random
import statistics
import subprocess


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("output", type=Path)
    parser.add_argument("binaries", nargs="+", metavar="LABEL=EXECUTABLE")
    parser.add_argument("--cpu", type=int)
    parser.add_argument("--rounds", type=int, default=31)
    args = parser.parse_args()
    if args.rounds < 2:
        parser.error("--rounds must be at least two")
    if args.cpu is not None:
        os.sched_setaffinity(0, {args.cpu})

    cases = {}
    for binary in args.binaries:
        label, separator, path = binary.partition("=")
        if not label or not separator or not path:
            parser.error("provide each binary as LABEL=EXECUTABLE")
        executable = Path(path).resolve(strict=True)
        for batch in (1, 8, 32):
            case = (label, batch)
            if case in cases:
                parser.error(f"duplicate label: {label}")
            cases[case] = [executable, str(batch)]

    def sample(case):
        result = subprocess.check_output(cases[case], text=True, timeout=10)
        duration, datagrams = map(int, result.strip().split(","))
        return duration, datagrams

    order = list(cases)
    for case in order:
        sample(case)
    rng = random.Random(2911)
    timings = {case: [] for case in order}
    with args.output.open("w", newline="") as output:
        writer = csv.writer(output)
        writer.writerow(["round", "profile", "batch", "elapsed_ns", "datagrams"])
        for turn in range(1, args.rounds + 1):
            rng.shuffle(order)
            for profile, batch in order:
                duration, datagrams = sample((profile, batch))
                writer.writerow([turn, profile, batch, duration, datagrams])
                timings[profile, batch].append(duration / datagrams)

    print("profile,batch,median_ns_per_datagram,q1_ns,q3_ns")
    for (profile, batch), observations in sorted(timings.items()):
        q1, median, q3 = statistics.quantiles(observations, n=4, method="inclusive")
        print(f"{profile},{batch},{median:.2f},{q1:.2f},{q3:.2f}")


if __name__ == "__main__":
    main()
