# Pseudo-terminal helper shootout

Median nanoseconds per call from five runs pinned to CPU 0 on Bak
(Intel Core i5-10400, Linux 6.18.54-0-lts, GCC 12.2, Zig 0.17.0).
Each sample makes 50,000 calls per function. The posix_openpt case
includes close on each returned descriptor. Lower is faster.
Ratio = Nelibc profile time / host time; below 1x is faster.

Run `make pty-helper-diff` for a six-profile behavior comparison and
`make pty-helper-shootout` for fresh timings. Raw samples are in
`docs/pty-helper-shootout-20261211.csv`.

| Function | Profile | Host ns | Nelibc ns | Ratio |
|---|---|---:|---:|---:|
| posix_openpt | nelibc-gcc vs host-gcc | 14459.35 | 14725.39 | 1.02x |
| posix_openpt | nelibc-musl vs host-musl | 14416.24 | 14465.69 | 1.00x |
| posix_openpt | standalone-gcc vs host-musl | 14416.24 | 14801.51 | 1.03x |
| posix_openpt | standalone-zig vs host-musl | 14416.24 | 14598.03 | 1.01x |
| grantpt | nelibc-gcc vs host-gcc | 148.16 | 151.65 | 1.02x |
| grantpt | nelibc-musl vs host-musl | 1.71 | 1.76 | 1.03x |
| grantpt | standalone-gcc vs host-musl | 1.71 | 1.72 | 1.00x |
| grantpt | standalone-zig vs host-musl | 1.71 | 1.72 | 1.00x |
| unlockpt | nelibc-gcc vs host-gcc | 149.61 | 152.14 | 1.02x |
| unlockpt | nelibc-musl vs host-musl | 154.03 | 161.02 | 1.05x |
| unlockpt | standalone-gcc vs host-musl | 154.03 | 156.87 | 1.02x |
| unlockpt | standalone-zig vs host-musl | 154.03 | 155.62 | 1.01x |
| ptsname_r | nelibc-gcc vs host-gcc | 156.00 | 159.72 | 1.02x |
| ptsname_r | nelibc-musl vs host-musl | 244.39 | 158.78 | 0.65x |
| ptsname_r | standalone-gcc vs host-musl | 244.39 | 157.28 | 0.64x |
| ptsname_r | standalone-zig vs host-musl | 244.39 | 155.63 | 0.64x |
| ptsname | nelibc-gcc vs host-gcc | 153.97 | 158.21 | 1.03x |
| ptsname | nelibc-musl vs host-musl | 243.13 | 157.15 | 0.65x |
| ptsname | standalone-gcc vs host-musl | 243.13 | 158.82 | 0.65x |
| ptsname | standalone-zig vs host-musl | 243.13 | 154.50 | 0.64x |
