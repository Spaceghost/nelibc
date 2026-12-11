# Terminal helper shootout (Bak, 2026-12-11)

The [summary CSV](2026-12-11-termios-helper-shootout-bak.csv) contains medians
of three CPU-0 runs of each binary built by `termios-helper-shootout-matrix`
as the unprivileged build user in Bak's `nelibc-writ` container. Each binary
records the median of seven samples, each of 100,000 calls. The
[raw CSV](2026-12-11-termios-helper-shootout-bak-raw.csv) keeps all 90 run
medians. Values below are nanoseconds per call.

| Case | glibc | Nelibc/GCC hybrid | Zig musl | Nelibc/Zig musl hybrid | Nelibc/GCC standalone | Nelibc/Zig standalone |
| --- | ---: | ---: | ---: | ---: | ---: | ---: |
| `cfmakeraw` | 3.26 | 3.26 | 2.35 | 2.33 | 3.26 | 2.32 |
| `tcflow(-1)` | 112.51 | 116.16 | 118.26 | 116.99 | 117.98 | 117.04 |
| `tcflush(-1)` | 109.98 | 116.62 | 116.48 | 114.83 | 115.80 | 117.02 |
| `tcsendbreak(-1)` | 110.00 | 116.06 | 114.49 | 116.03 | 115.70 | 115.43 |
| `tcgetsid(-1)` | 110.33 | 117.30 | 114.51 | 116.54 | 115.36 | 114.96 |

`cfmakeraw` is effectively even on this input. The ioctl cases measure an
invalid descriptor, so they show syscall and error-path overhead, not terminal
throughput or real-device latency. Nelibc trails glibc by roughly 4–7 ns in
those GCC cases; Zig/musl differences are within a few nanoseconds and change
direction across cases. The comparison probe in
`tools/termios_helpers_compare.c` separately checks output and errno for
invalid descriptors and a pseudo-terminal. Its glibc and musl comparisons
passed on this machine.
