# DNS integer field shootout

Median nanoseconds per call from five runs pinned to CPU 0 on Bak
(Intel Core i5-10400, Linux 6.18.54-0-lts, GCC 12.2, Zig 0.17.0).
Each sample makes 5,000,000 direct function calls on an unaligned byte buffer.
Host and Nelibc processes alternate for each sample to reduce timing drift.
Ratio is Nelibc time divided by the matching host library time; lower is faster.
The GCC host calls glibc's libresolv; the Zig/musl host calls musl libc.

Run `make nameser-integer-diff` for the six-profile behavior comparison and
`make nameser-integer-shootout` for fresh timings. Raw samples are in
`docs/nameser-integer-shootout-20261211.csv`.

| Function | Profile | Host ns | Nelibc ns | Ratio |
|---|---|---:|---:|---:|
| ns_get16 | nelibc-gcc vs host-gcc | 1.53 | 1.27 | 0.83x |
| ns_get16 | nelibc-musl vs host-musl | 1.55 | 1.26 | 0.81x |
| ns_get16 | standalone-gcc vs host-musl | 1.55 | 1.26 | 0.81x |
| ns_get16 | standalone-zig vs host-musl | 1.55 | 1.51 | 0.98x |
| ns_get32 | nelibc-gcc vs host-gcc | 2.53 | 1.52 | 0.60x |
| ns_get32 | nelibc-musl vs host-musl | 1.26 | 1.27 | 1.01x |
| ns_get32 | standalone-gcc vs host-musl | 1.26 | 1.51 | 1.20x |
| ns_get32 | standalone-zig vs host-musl | 1.26 | 1.28 | 1.02x |
| ns_put16 | nelibc-gcc vs host-gcc | 2.52 | 2.02 | 0.80x |
| ns_put16 | nelibc-musl vs host-musl | 1.78 | 1.76 | 0.99x |
| ns_put16 | standalone-gcc vs host-musl | 1.78 | 1.76 | 0.99x |
| ns_put16 | standalone-zig vs host-musl | 1.78 | 1.76 | 0.99x |
| ns_put32 | nelibc-gcc vs host-gcc | 1.76 | 1.26 | 0.72x |
| ns_put32 | nelibc-musl vs host-musl | 1.51 | 1.76 | 1.16x |
| ns_put32 | standalone-gcc vs host-musl | 1.51 | 1.25 | 0.83x |
| ns_put32 | standalone-zig vs host-musl | 1.51 | 1.51 | 1.00x |
