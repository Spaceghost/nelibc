# Linear search and queue shootout

Median nanoseconds per operation from five runs pinned to CPU 0 on Bak
(Intel Core i5-10400, Linux 6.18.54-0-lts, GCC 12.2, Zig 0.17.0).
Each sample makes 200,000 calls; searches use 32 integers, with a hit at index 20.
`lsearch-append` resets the count to 32 before each call, so the same spare slot is reused.
The queue case times two `insque` calls and one `remque` call together.
Ratio is Nelibc time divided by the matching host libc time; lower is faster.

Run `make search-linear-diff` for the six-profile behavior comparison and
`make search-linear-shootout` for fresh timings. Both targets are part of the
repository smoke and shootout matrices. Raw samples are in
`docs/search-linear-shootout-20261211.csv`.

| Case | Profile | Host ns | Nelibc ns | Ratio |
|---|---|---:|---:|---:|
| lfind-hit | nelibc-gcc vs host-gcc | 36.52 | 33.67 | 0.92x |
| lfind-hit | nelibc-musl vs host-musl | 28.35 | 28.56 | 1.01x |
| lfind-hit | standalone-gcc vs host-musl | 28.35 | 33.48 | 1.18x |
| lfind-hit | standalone-zig vs host-musl | 28.35 | 29.47 | 1.04x |
| lfind-miss | nelibc-gcc vs host-gcc | 60.86 | 56.16 | 0.92x |
| lfind-miss | nelibc-musl vs host-musl | 41.28 | 46.75 | 1.13x |
| lfind-miss | standalone-gcc vs host-musl | 41.28 | 56.35 | 1.36x |
| lfind-miss | standalone-zig vs host-musl | 41.28 | 48.21 | 1.17x |
| lsearch-hit | nelibc-gcc vs host-gcc | 29.63 | 33.54 | 1.13x |
| lsearch-hit | nelibc-musl vs host-musl | 29.49 | 29.41 | 1.00x |
| lsearch-hit | standalone-gcc vs host-musl | 29.49 | 30.21 | 1.02x |
| lsearch-hit | standalone-zig vs host-musl | 29.49 | 28.66 | 0.97x |
| lsearch-append | nelibc-gcc vs host-gcc | 52.08 | 57.75 | 1.11x |
| lsearch-append | nelibc-musl vs host-musl | 44.70 | 48.35 | 1.08x |
| lsearch-append | standalone-gcc vs host-musl | 44.70 | 48.51 | 1.09x |
| lsearch-append | standalone-zig vs host-musl | 44.70 | 48.08 | 1.08x |
| insque-remque | nelibc-gcc vs host-gcc | 6.63 | 5.41 | 0.82x |
| insque-remque | nelibc-musl vs host-musl | 7.11 | 6.80 | 0.96x |
| insque-remque | standalone-gcc vs host-musl | 7.11 | 5.23 | 0.74x |
| insque-remque | standalone-zig vs host-musl | 7.11 | 6.47 | 0.91x |
