# Interface snapshot shootout

Median nanoseconds per call from five runs pinned to CPU 0 on Bak
(Intel Core i5-10400, Linux 6.18.54-0-lts, GCC 12.2, Zig 0.17.0).
Each sample takes and frees 2,000 loopback/network interface snapshots.
The getifaddrs cost includes netlink I/O and allocation; lower is faster.

Run `make ifaddrs-diff` for a normalized behavior comparison and
`make ifaddrs-shootout` for fresh timings. Raw samples are in
`docs/ifaddrs-shootout-20261211.csv`.

| Function | Profile | Host ns | Nelibc ns | Ratio |
|---|---|---:|---:|---:|
| getifaddrs | gcc | 13646.06 | 14887.50 | 1.09x |
| getifaddrs | musl | 12947.45 | 14781.82 | 1.14x |
| freeifaddrs | gcc | 13.63 | 43.04 | 3.16x |
| freeifaddrs | musl | 51.11 | 50.95 | 1.00x |
