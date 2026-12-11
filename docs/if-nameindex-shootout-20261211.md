# Interface list shootout

Median nanoseconds per call from five runs pinned to CPU 0 on Bak
(Intel Core i5-10400, Linux 6.18.54-0-lts, GCC 12.2, Zig 0.17.0).
Each sample creates and frees 2,000 interface lists. Lower is faster.
List creation includes netlink I/O and allocation; freeing is timed separately.

Run `make if-nameindex-diff` for a six-profile behavior comparison and
`make if-nameindex-shootout` for fresh timings. Raw samples are in
`docs/if-nameindex-shootout-20261211.csv`.

| Function | Profile | Host ns | Nelibc ns | Ratio |
|---|---|---:|---:|---:|
| if_nameindex | nelibc-gcc vs host-gcc | 9417.38 | 10438.10 | 1.11x |
| if_nameindex | nelibc-musl vs host-musl | 11467.48 | 9879.48 | 0.86x |
| if_nameindex | standalone-gcc vs host-musl | 11467.48 | 11309.35 | 0.99x |
| if_nameindex | standalone-zig vs host-musl | 11467.48 | 11409.92 | 0.99x |
| if_freenameindex | nelibc-gcc vs host-gcc | 22.90 | 16.32 | 0.71x |
| if_freenameindex | nelibc-musl vs host-musl | 9.29 | 17.54 | 1.89x |
| if_freenameindex | standalone-gcc vs host-musl | 9.29 | 21.97 | 2.37x |
| if_freenameindex | standalone-zig vs host-musl | 9.29 | 20.57 | 2.21x |
