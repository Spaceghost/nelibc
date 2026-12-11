# Page alignment and memory advice shootout (Bak, 2026-12-11)

Run `make page-advice-shootout-matrix` in the isolated Bak build container to
regenerate the [CSV](2026-12-11-page-advice-shootout-bak.csv). The benchmark
uses seven samples of 20,000 calls and reports the median nanoseconds per call.
It compares host glibc (GCC), Zig's musl, Nelibc hybrid on each host, and
Nelibc standalone built with GCC and Zig cc. The page advice calls operate on
one mapped 4 KiB page. The allocation case includes both `valloc(128)` and
`free`.

| Case | glibc | Nelibc/GCC hybrid | musl | Nelibc/Zig hybrid | Nelibc/GCC standalone | Nelibc/Zig standalone |
| --- | ---: | ---: | ---: | ---: | ---: | ---: |
| `posix_madvise(NORMAL)` | 204.56 | 222.70 | 208.62 | 208.57 | 212.00 | 214.43 |
| `posix_madvise(DONTNEED)` | 1.72 | 1.47 | 1.47 | 1.48 | 1.48 | 1.48 |
| `valloc(128)` + `free` | 51.45 | 20.54 | 17.69 | 22.82 | 54.54 | 53.67 |

`NORMAL` crosses the kernel boundary, so its timing is sensitive to scheduling
and kernel state. `DONTNEED` is a required non-destructive no-op and measures
the call path. For `valloc`, Nelibc hybrid beats glibc here but trails musl;
standalone is slower than both hybrid implementations, plausibly because its
allocator wrapper checks for user replacements. These are one-machine
observations, not universal throughput claims.
