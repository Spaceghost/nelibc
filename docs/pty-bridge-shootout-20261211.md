# Pseudo-terminal bridge shootout

Median nanoseconds per operation from five runs pinned to CPU 0 on Bak
(Intel Core i5-10400, Linux 6.18.54-0-lts, GCC 12.2, Zig 0.17.0).
Each ttyname_r sample makes 20,000 calls on a live slave descriptor.
Each openpty sample opens and closes both descriptors 3,000 times.
Lower is faster. Ratio = Nelibc profile time / host time; below 1x is faster.

Run `make pty-bridge-diff` for six-profile behavior comparison and
`make pty-bridge-shootout` for fresh timings. Raw samples are in
`docs/pty-bridge-shootout-20261211.csv`.

| Function | Profile | Host ns | Nelibc ns | Ratio |
|---|---|---:|---:|---:|
| ttyname_r | nelibc-gcc vs host-gcc | 2341.54 | 2428.92 | 1.04x |
| ttyname_r | nelibc-musl vs host-musl | 2276.52 | 2333.90 | 1.03x |
| ttyname_r | standalone-gcc vs host-musl | 2276.52 | 2384.01 | 1.05x |
| ttyname_r | standalone-zig vs host-musl | 2276.52 | 2375.70 | 1.04x |
| openpty | nelibc-gcc vs host-gcc | 16925.83 | 17062.83 | 1.01x |
| openpty | nelibc-musl vs host-musl | 17336.50 | 16426.33 | 0.95x |
| openpty | standalone-gcc vs host-musl | 17336.50 | 16690.11 | 0.96x |
| openpty | standalone-zig vs host-musl | 17336.50 | 16665.73 | 0.96x |
