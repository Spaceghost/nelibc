# Interface name conversion shootout

Median nanoseconds per call from five runs pinned to CPU 0 on Bak
(Intel Core i5-10400, Linux 6.18.54-0-lts, GCC 12.2, Zig 0.17.0).
Each sample makes 50,000 calls on the loopback interface. Lower is faster.
The benchmark includes socket creation, ioctl, and close where used.

Run `make netif-name-diff` to compare behavior and
`make netif-name-shootout` for fresh timings. Raw samples are in
`docs/netif-name-shootout-20261211.csv`.

| Function | Profile | Host ns | Nelibc ns | Ratio |
|---|---|---:|---:|---:|
| if_nametoindex | gcc | 1805.60 | 2003.54 | 1.11x |
| if_nametoindex | musl | 1835.11 | 2017.80 | 1.10x |
| if_indextoname | gcc | 1820.20 | 2014.23 | 1.11x |
| if_indextoname | musl | 1817.27 | 2001.87 | 1.10x |
