# Terminal window and process-group shootout (Bak, 2026-12-11)

The [summary CSV](2026-12-11-tty-window-shootout-bak.csv) contains medians of
three CPU-0 runs of each binary built by `tty-window-shootout-matrix` as the
unprivileged build user in Bak's `nelibc-writ` container. Each run reports the
median of seven samples of 100,000 calls. All 72 run medians are in the
[raw CSV](2026-12-11-tty-window-shootout-bak-raw.csv). Values are ns/call.

| Case | glibc | Nelibc/GCC hybrid | Zig musl | Nelibc/Zig musl hybrid | Nelibc/GCC standalone | Nelibc/Zig standalone |
| --- | ---: | ---: | ---: | ---: | ---: | ---: |
| get window, pseudo-terminal | 150.74 | 157.21 | 153.48 | 158.18 | 156.24 | 159.12 |
| set window, pseudo-terminal | 152.34 | 157.88 | 157.19 | 158.77 | 156.69 | 157.86 |
| `tcgetpgrp(-1)` | 111.95 | 116.01 | 113.02 | 114.93 | 116.09 | 116.02 |
| `tcsetpgrp(-1)` | 111.12 | 117.28 | 114.14 | 114.88 | 116.41 | 114.49 |

The glibc and musl window reference uses `ioctl(TIOCGWINSZ/TIOCSWINSZ)`;
Nelibc uses its named `tcgetwinsize` and `tcsetwinsize` entry points. The
process-group cases use each libc's named functions and intentionally exercise
the invalid-descriptor path. Nelibc trails glibc by roughly 4–6 ns in these
calls on this machine, while the Zig/musl differences are about 1–5 ns. The
test does not measure real terminal throughput or the cost of changing a
foreground process group.

`tools/tty_window_compare.c` separately checks invalid descriptors, window
read/write on a pseudo-terminal, process-group errors without a controlling
terminal, and successful `tcgetpgrp`/`tcsetpgrp` after the child acquires the
pseudo-terminal as its controlling terminal. Outputs matched the host GCC and
Zig/musl references in all four Nelibc build profiles on Bak.
