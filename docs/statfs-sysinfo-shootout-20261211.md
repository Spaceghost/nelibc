# Filesystem and system-information shootout

Median nanoseconds per call from five runs pinned to CPU 0 on Bak (Intel Core i5-10400, Linux 6.18.54-0-lts, GCC 12.2, Zig 0.17.0). Source: `tools/statfs_sysinfo_bench.c`; raw samples: `docs/statfs-sysinfo-shootout-20261211.csv`.

The ratio is Nelibc time divided by the matching host libc time; lower is faster. GCC/glibc is the reference for Nelibc GCC hybrid; Zig/musl is the reference for Zig/musl hybrid and standalone.

Each sample makes 250,000 calls on `/proc` or its open descriptor.

Run `make statfs-sysinfo-diff` for the behavior comparison and `make statfs-sysinfo-shootout` for fresh timings. Both targets are included in the repository smoke and shootout matrices, respectively.

| Function | Profile | Host ns | Nelibc ns | Ratio |
|---|---|---:|---:|---:|
| statfs | nelibc-gcc vs host-gcc | 489.94 | 493.73 | 1.01x |
| statfs | nelibc-musl vs host-musl | 490.11 | 493.55 | 1.01x |
| statfs | standalone-gcc vs host-musl | 490.11 | 503.13 | 1.03x |
| statfs | standalone-zig vs host-musl | 490.11 | 497.05 | 1.01x |
| fstatfs | nelibc-gcc vs host-gcc | 160.23 | 171.11 | 1.07x |
| fstatfs | nelibc-musl vs host-musl | 165.13 | 177.05 | 1.07x |
| fstatfs | standalone-gcc vs host-musl | 165.13 | 168.81 | 1.02x |
| fstatfs | standalone-zig vs host-musl | 165.13 | 170.38 | 1.03x |
| sysinfo | nelibc-gcc vs host-gcc | 248.93 | 261.81 | 1.05x |
| sysinfo | nelibc-musl vs host-musl | 261.15 | 263.64 | 1.01x |
| sysinfo | standalone-gcc vs host-musl | 261.15 | 260.62 | 1.00x |
| sysinfo | standalone-zig vs host-musl | 261.15 | 258.53 | 0.99x |
