# Radix-64 conversion shootout, Bak, 2026-12-11

The adjacent CSV records seven-sample median nanoseconds per call from
500,000 calls per sample in Bak's unprivileged Debian 12 `nelibc-writ`
container. GCC 12.2 compiled the glibc and standalone GCC rows; Zig 0.17
compiled the musl and standalone Zig rows. The source is
`tools/radix64_bench.c`. Each benchmark calls through a volatile function
pointer and checks a positive-value round trip before timing.

For `a64l("zzzzzz")`, this host's glibc returns `4294967295`, while musl and
Nelibc return `-1`. The glibc six-digit row therefore has different output
semantics and is not a direct speed comparison. On this machine, Nelibc's
six-digit decoder took 8–12 ns versus musl's roughly 157 ns. The one-digit
decoder was 2–5 ns for Nelibc, about 3 ns for glibc, and roughly 26 ns for
musl. After replacing per-digit branches with a lookup string, Nelibc's
six-digit `l64a` took roughly 4 ns, close to glibc and musl. The figures are
single-machine measurements and not a general throughput guarantee.
