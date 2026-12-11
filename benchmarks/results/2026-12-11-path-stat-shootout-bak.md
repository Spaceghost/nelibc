# Path and filesystem shootout (Bak, 2026-12-11)

The [summary CSV](2026-12-11-path-stat-shootout-bak.csv) contains medians of
three CPU-0 runs of each built binary in the `path-stat-shootout-matrix` as
the unprivileged build user in Bak's `nelibc-writ` container. Each run takes
seven samples of 100,000 path or terminal calls, or 4,000 filesystem calls.
All 90 run medians are in the [raw CSV](2026-12-11-path-stat-shootout-bak-raw.csv).
The path cases start from the same mutable `alpha/beta///` string on each
call. The filesystem cases query `.` on Bak's container filesystem.

| Case (ns/call) | glibc | Nelibc/GCC hybrid | Zig musl | Nelibc/Zig musl hybrid | Nelibc/GCC standalone | Nelibc/Zig standalone |
| --- | ---: | ---: | ---: | ---: | ---: | ---: |
| `basename` | 11.63 | 10.65 | 11.08 | 10.43 | 12.31 | 8.96 |
| `dirname` | 16.18 | 8.90 | 11.40 | 10.85 | 9.38 | 10.93 |
| `ctermid(buffer)` | 1.51 | 3.68 | 1.22 | 2.69 | 6.53 | 2.69 |
| `statvfs(".")` | 710.04 | 737.19 | 703.39 | 714.79 | 728.32 | 722.57 |
| `fstatvfs(fd)` | 388.29 | 407.47 | 385.67 | 396.07 | 410.03 | 397.65 |

Nelibc's `dirname` is faster on this short trailing-slash path, especially
against glibc. The `statvfs` and `fstatvfs` paths trail host libc by roughly
10–27 ns. The `ctermid` gap is a few nanoseconds and is unlikely to matter
outside repeated calls. One glibc `basename` run median was 56.03 ns, so the
single-path ranking should be treated cautiously. These cases do not cover
all path shapes, filesystems, or mount options.

The `path-stat-compare-gcc` gate compares stable `statvfs` fields for `.` and
`/proc` on Bak. Nelibc matched glibc on block size, fragment size, total
blocks, full filesystem ID, public mount flags, and name length in that probe.
