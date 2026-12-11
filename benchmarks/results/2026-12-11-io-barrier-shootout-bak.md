# I/O barrier shootout (Bak, 2026-12-11)

The [CSV](2026-12-11-io-barrier-shootout-bak.csv) summarizes three pinned
CPU-0 runs of the built `io-barrier-shootout-matrix` binaries as the
unprivileged build user in Bak's `nelibc-writ` container. Each run takes seven
samples of 20,000 calls. The table shows the median of the three run medians;
all 54 run medians are in the [raw CSV](2026-12-11-io-barrier-shootout-bak-raw.csv).
`sync_file_range` uses an empty range on an
unlinked temporary file; `membarrier` uses its query command. The close case
includes a `dup` for every call, comparing host `close` with Nelibc
`posix_close(fd, 0)`; it is not an isolated close cost.

| Case | glibc | Nelibc/GCC hybrid | Zig musl | Nelibc/Zig musl hybrid | Nelibc/GCC standalone | Nelibc/Zig standalone |
| --- | ---: | ---: | ---: | ---: | ---: | ---: |
| Empty `sync_file_range` | 113.37 | 120.21 | 115.52 | 118.58 | 118.61 | 121.51 |
| `membarrier` query | 105.06 | 108.83 | 109.58 | 107.72 | 108.37 | 108.11 |
| `dup` + close | 255.79 | 274.08 | 255.59 | 272.02 | 284.71 | 282.45 |

These are syscall dominated, uncontended cases on one machine. Both host
`membarrier` rows call the raw syscall as the common comparator: glibc has no
wrapper, while musl's two-argument wrapper was not measured here. The close
row includes Nelibc's `dup`
as well as its `posix_close`; it does not isolate the new wrapper's overhead.
The GCC/glibc empty-range row varied from 111.66 to 132.95 ns across the
three runs, so differences of only a few nanoseconds should not be treated as
a stable ranking.
