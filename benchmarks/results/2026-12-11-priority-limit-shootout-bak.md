# Priority and limit shootout (Bak, 2026-12-11)

The [CSV](2026-12-11-priority-limit-shootout-bak.csv) was produced with
`taskset -c 0 make priority-limit-shootout-matrix` as the unprivileged build
user in Bak's `nelibc-writ` container. Seven samples of 20,000 calls are
reduced to the median nanoseconds per call. `nice(0)` queries and reapplies
the current priority; `prlimit` reads `RLIMIT_NOFILE` without changing it.

| Case | glibc | Nelibc/GCC hybrid | Zig musl | Nelibc/Zig musl hybrid | Nelibc/GCC standalone | Nelibc/Zig standalone |
| --- | ---: | ---: | ---: | ---: | ---: | ---: |
| `getpriority` | 104.41 | 111.33 | 109.49 | 112.56 | 113.29 | 114.52 |
| `nice(0)` | 340.67 | 245.45 | 235.18 | 236.41 | 240.82 | 240.55 |
| `getrlimit` | 138.61 | 129.54 | 144.23 | 128.81 | 130.82 | 128.54 |
| `prlimit` | 139.42 | 147.04 | 145.00 | 146.55 | 146.74 | 145.84 |

Nelibc's `nice(0)` is close to Zig musl and 28% faster than glibc in this
one-machine read and reapply case. `prlimit` is within about 8 ns of both
host libc variants. These are syscall-dominated, read-only microbenchmarks;
they do not describe contention or cross-process updates.
