# Ethernet text conversion shootout

Median nanoseconds per call from five runs pinned to CPU 0 on Bak
(Intel Core i5-10400, Linux 6.18.54-0-lts, GCC 12.2, Zig 0.17.0).
Each sample makes 200,000 calls on one valid six-octet address.
Host and Nelibc processes alternate for each sample to reduce timing drift.
Ratio is Nelibc time divided by the matching host library time; lower is faster.
glibc emits unpadded lowercase octets; musl and standalone emit padded uppercase octets.

Run `make ether-text-diff` for the six-profile behavior comparison and
`make ether-text-shootout` for fresh timings. Raw samples are in
`docs/ether-text-shootout-20261211.csv`.

| Function | Profile | Host ns | Nelibc ns | Ratio |
|---|---|---:|---:|---:|
| ether_aton_r | nelibc-gcc vs host-gcc | 17.11 | 12.23 | 0.71x |
| ether_aton_r | nelibc-musl vs host-musl | 47.78 | 35.90 | 0.75x |
| ether_aton_r | standalone-gcc vs host-musl | 47.78 | 26.64 | 0.56x |
| ether_aton_r | standalone-zig vs host-musl | 47.78 | 31.80 | 0.67x |
| ether_aton | nelibc-gcc vs host-gcc | 17.07 | 12.58 | 0.74x |
| ether_aton | nelibc-musl vs host-musl | 49.29 | 36.27 | 0.74x |
| ether_aton | standalone-gcc vs host-musl | 49.29 | 28.12 | 0.57x |
| ether_aton | standalone-zig vs host-musl | 49.29 | 32.91 | 0.67x |
| ether_ntoa_r | nelibc-gcc vs host-gcc | 144.75 | 9.00 | 0.06x |
| ether_ntoa_r | nelibc-musl vs host-musl | 489.01 | 8.27 | 0.02x |
| ether_ntoa_r | standalone-gcc vs host-musl | 489.01 | 9.23 | 0.02x |
| ether_ntoa_r | standalone-zig vs host-musl | 489.01 | 8.44 | 0.02x |
| ether_ntoa | nelibc-gcc vs host-gcc | 143.30 | 8.74 | 0.06x |
| ether_ntoa | nelibc-musl vs host-musl | 492.63 | 8.73 | 0.02x |
| ether_ntoa | standalone-gcc vs host-musl | 492.63 | 8.91 | 0.02x |
| ether_ntoa | standalone-zig vs host-musl | 492.63 | 8.89 | 0.02x |
