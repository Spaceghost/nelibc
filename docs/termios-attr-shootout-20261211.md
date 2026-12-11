# Termios attribute shootout

Median nanoseconds per call from five runs pinned to CPU 0 on Bak (Intel Core i5-10400, Linux 6.18.54-0-lts, GCC 12.2, Zig 0.17.0). Source: `tools/termios_attr_bench.c`; raw samples: `docs/termios-attr-shootout-20261211.csv`.

The ratio is Nelibc time divided by the matching host libc time; lower is faster. GCC/glibc is the reference for Nelibc GCC hybrid; Zig/musl is the reference for the Zig/musl hybrid and standalone profiles. Small speed helpers are close to loop and call overhead, so their ratios are directional rather than a claim of stable cross-machine speedup.

Run `make termios-attr-diff` for the behavior comparison and `make termios-attr-shootout` for fresh timings. Both are included in the repository smoke and shootout matrices, respectively.

| Function | Profile | Host ns | Nelibc ns | Ratio |
|---|---|---:|---:|---:|
| cfgetispeed | nelibc-gcc vs host-gcc | 2.27 | 2.28 | 1.00x |
| cfgetispeed | nelibc-musl vs host-musl | 2.05 | 1.78 | 0.87x |
| cfgetispeed | standalone-gcc vs host-musl | 2.05 | 2.46 | 1.20x |
| cfgetispeed | standalone-zig vs host-musl | 2.05 | 1.84 | 0.90x |
| cfgetospeed | nelibc-gcc vs host-gcc | 2.28 | 1.77 | 0.78x |
| cfgetospeed | nelibc-musl vs host-musl | 1.49 | 1.76 | 1.18x |
| cfgetospeed | standalone-gcc vs host-musl | 1.49 | 1.72 | 1.15x |
| cfgetospeed | standalone-zig vs host-musl | 1.49 | 1.51 | 1.02x |
| cfsetispeed | nelibc-gcc vs host-gcc | 3.14 | 2.02 | 0.64x |
| cfsetispeed | nelibc-musl vs host-musl | 1.99 | 2.20 | 1.11x |
| cfsetispeed | standalone-gcc vs host-musl | 1.99 | 1.98 | 1.00x |
| cfsetispeed | standalone-zig vs host-musl | 1.99 | 2.88 | 1.45x |
| cfsetospeed | nelibc-gcc vs host-gcc | 2.48 | 1.72 | 0.69x |
| cfsetospeed | nelibc-musl vs host-musl | 1.73 | 2.90 | 1.68x |
| cfsetospeed | standalone-gcc vs host-musl | 1.73 | 1.96 | 1.14x |
| cfsetospeed | standalone-zig vs host-musl | 1.73 | 2.48 | 1.44x |
| cfsetspeed | nelibc-gcc vs host-gcc | 12.61 | 2.01 | 0.16x |
| cfsetspeed | nelibc-musl vs host-musl | 1.78 | 1.97 | 1.11x |
| cfsetspeed | standalone-gcc vs host-musl | 1.78 | 1.97 | 1.11x |
| cfsetspeed | standalone-zig vs host-musl | 1.78 | 2.01 | 1.13x |
| tcgetattr | nelibc-gcc vs host-gcc | 192.44 | 209.83 | 1.09x |
| tcgetattr | nelibc-musl vs host-musl | 196.10 | 198.14 | 1.01x |
| tcgetattr | standalone-gcc vs host-musl | 196.10 | 196.76 | 1.00x |
| tcgetattr | standalone-zig vs host-musl | 196.10 | 199.63 | 1.02x |
| tcsetattr | nelibc-gcc vs host-gcc | 803.82 | 409.64 | 0.51x |
| tcsetattr | nelibc-musl vs host-musl | 404.12 | 403.58 | 1.00x |
| tcsetattr | standalone-gcc vs host-musl | 404.12 | 416.71 | 1.03x |
| tcsetattr | standalone-zig vs host-musl | 404.12 | 400.27 | 0.99x |
