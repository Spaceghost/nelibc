# Filesystem identity and file lock shootout (Bak, 2026-12-11)

The [CSV](2026-12-11-process-lock-shootout-bak.csv) was produced with
`taskset -c 0 make process-lock-shootout-matrix` as the unprivileged build
user in Bak's `nelibc-writ` container. Seven samples of 20,000 calls are
reduced to median nanoseconds per call. `setfsuid(-1)`, `setfsgid(-1)`, and
`personality(~0UL)` query current state. The lock cases use an unlinked
temporary file and include an uncontended lock/unlock pair.

| Case | glibc | Nelibc/GCC hybrid | Zig musl | Nelibc/Zig musl hybrid | Nelibc/GCC standalone | Nelibc/Zig standalone |
| --- | ---: | ---: | ---: | ---: | ---: | ---: |
| `setfsuid` query | 108.20 | 116.87 | 110.14 | 117.92 | 117.41 | 120.24 |
| `setfsgid` query | 109.50 | 115.93 | 111.41 | 117.30 | 121.85 | 117.44 |
| `personality` query | 100.30 | 108.04 | 102.05 | 107.48 | 111.66 | 110.01 |
| `lockf(F_TEST)` | 208.66 | 221.78 | 205.23 | 220.65 | 222.05 | 228.07 |
| `lockf(F_TLOCK)` + `lockf(F_ULOCK)` | 556.18 | 579.80 | 626.40 | 594.83 | 575.67 | 599.96 |

Nelibc trails host libc by roughly 6–11% on the query cases in this
syscall-dominated run. Its uncontended `lockf` test is about 13–15 ns slower
than the host variants, while its lock/unlock pair falls between glibc and
musl for the Zig build. These numbers do not measure contended locks;
separate smoke checks cover `F_TEST` and `F_TLOCK` against a child process.
