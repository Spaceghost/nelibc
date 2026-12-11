# Inotify and epoll shootout

Median nanoseconds per call from five runs pinned to CPU 0 on Bak (Intel Core i5-10400, Linux 6.18.54-0-lts, GCC 12.2, Zig 0.17.0). Source: `tools/inotify_epoll_bench.c`; raw samples: `docs/inotify-epoll-shootout-20261211.csv`.

The ratio is Nelibc time divided by the matching host libc time; lower is faster. GCC/glibc is the reference for Nelibc GCC hybrid; Zig/musl is the reference for Zig/musl hybrid and standalone.

Each sample times 400 batches of 64 calls. Descriptor creation, watch addition,
and watch removal are timed separately from their setup and cleanup.

Run `make inotify-epoll-diff` for the behavior comparison and
`make inotify-epoll-shootout` for fresh timings. Both targets are included in
the repository smoke and shootout matrices, respectively.

| Function | Profile | Host ns | Nelibc ns | Ratio |
|---|---|---:|---:|---:|
| epoll_create | nelibc-gcc vs host-gcc | 410.57 | 405.10 | 0.99x |
| epoll_create | nelibc-musl vs host-musl | 418.13 | 408.16 | 0.98x |
| epoll_create | standalone-gcc vs host-musl | 418.13 | 416.96 | 1.00x |
| epoll_create | standalone-zig vs host-musl | 418.13 | 408.22 | 0.98x |
| inotify_init | nelibc-gcc vs host-gcc | 494.71 | 502.06 | 1.01x |
| inotify_init | nelibc-musl vs host-musl | 498.39 | 503.98 | 1.01x |
| inotify_init | standalone-gcc vs host-musl | 498.39 | 511.79 | 1.03x |
| inotify_init | standalone-zig vs host-musl | 498.39 | 505.79 | 1.01x |
| inotify_init1 | nelibc-gcc vs host-gcc | 485.00 | 499.17 | 1.03x |
| inotify_init1 | nelibc-musl vs host-musl | 485.25 | 557.76 | 1.15x |
| inotify_init1 | standalone-gcc vs host-musl | 485.25 | 505.22 | 1.04x |
| inotify_init1 | standalone-zig vs host-musl | 485.25 | 499.92 | 1.03x |
| inotify_add_watch | nelibc-gcc vs host-gcc | 2113.39 | 2628.96 | 1.24x |
| inotify_add_watch | nelibc-musl vs host-musl | 2041.61 | 2577.97 | 1.26x |
| inotify_add_watch | standalone-gcc vs host-musl | 2041.61 | 2648.60 | 1.30x |
| inotify_add_watch | standalone-zig vs host-musl | 2041.61 | 2539.88 | 1.24x |
| inotify_rm_watch | nelibc-gcc vs host-gcc | 669.28 | 696.84 | 1.04x |
| inotify_rm_watch | nelibc-musl vs host-musl | 1094.08 | 750.65 | 0.69x |
| inotify_rm_watch | standalone-gcc vs host-musl | 1094.08 | 987.92 | 0.90x |
| inotify_rm_watch | standalone-zig vs host-musl | 1094.08 | 1090.52 | 1.00x |

`inotify_add_watch` varied substantially between samples. A reverse-order run,
saved in `docs/inotify-epoll-order-check-20261211.csv`, changed the ranking
for Zig/musl. The full-matrix rerun is in
`docs/inotify-epoll-matrix-run-20261211.csv`; it also varied. Treat the
single-run ratios as noisy; the data do not establish a consistent add-watch
slowdown.
