"""Pack a complete libcBench matrix for the static release dashboard."""
import csv
import json
import math
import sys
from pathlib import Path


def read_csv(path):
    with path.open(newline="") as stream:
        return list(csv.DictReader(stream))


def pack(root, revision):
    groups = {}
    for target in ("x86_64", "aarch64", "ftlc", "armv7"):
        directory = max(root.glob(f"libcBench-{target}-*"), key=lambda p: int(p.name.split("-")[-1]))
        meta = json.loads((directory / "run.json").read_text())
        native = target != "armv7"
        if (meta["target"] != target or meta["nelibc"] != revision
                or meta["full_checks"] != native or meta["emulated"] == native):
            raise ValueError(f"wrong revision or check mode for {target}")
        profiles = json.loads((directory / "profiles.json").read_text())
        checks = read_csv(directory / "checks.csv")
        sweep = read_csv(directory / "sweep.csv") if native else []
        if target != "ftlc":
            profiles["glibc"] = {"functions": "memcpy memmove memset memcmp bcmp memchr strlen".split()}
        entries = {}
        for name, profile in profiles.items():
            required = [c for c in checks if c["impl"] == name and c["kind"] == "REQ"]
            if {c["func"] for c in required} != set(profile["functions"]):
                raise ValueError(f"incomplete checks for {name}")
            failed = [c for c in required if c["status"] not in ("ok", "SKIP")]
            passed = [c for c in required if c["status"] == "ok"]
            valid = {c["func"] for c in passed} - {c["func"] for c in failed}
            times = {}
            for row in sweep:
                if row["impl"] != name:
                    continue
                key = "/".join(row[k] for k in ("bench", "align", "size"))
                ns = float(row["ns"])
                if key in times or not math.isfinite(ns) or ns <= 0:
                    raise ValueError(f"invalid measurement for {name} {key}")
                times[key] = ns
            expected = {f"{fn}/{align}/{size}" for fn in valid
                        for align in ("aligned", "misaligned")
                        for size in (16, 64, 256, 1024, 4096, 65536)} if native else set()
            if not valid or set(times) != expected:
                raise ValueError(f"incomplete or excluded timings for {name}")
            entries[name] = dict(passed=len(passed), total=len(required),
                                 skipped=len(required)-len(passed)-len(failed),
                                 failed=[[c["func"], c["test"], c["status"]] for c in failed],
                                 functions=profile["functions"], times=times)
        groups[target] = dict(meta=meta, cpu=sweep[0]["cpu"] if native else "QEMU", entries=entries)
    return dict(schema=1, revision=revision, groups=groups)


if __name__ == "__main__":
    print(json.dumps(pack(Path(sys.argv[1]), sys.argv[2]), separators=(",", ":")))
