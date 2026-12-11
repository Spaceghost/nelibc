# Legacy IPv4 shootout, Bak, 2026-12-11 UTC

- Source: `3bf44d9c5f5520fd9241fd921f96f385ee09afe3` (the benchmark source and Nelibc implementation in this repository).
- Machine: Bak, Intel Core i5-10400, Linux `6.18.54-0-lts`, Incus `nelibc-writ` container, unprivileged `build` user.
- Compilers: GCC 12.2.0; Zig 0.17.0 targeting bundled musl for the musl rows.
- Command: `make inet-legacy-shootout-matrix NELUA='/opt/nelua-dabbd9ef/nelua --cache-dir /work/nelibc-sysinfo-cache/nelua' ZIG=/opt/zig/zig`.
- Measurement: seven samples of one million calls per function and implementation, with the median reported in [the CSV](2026-12-11-inet-legacy-shootout-bak.csv). Calls use volatile function pointers to keep the call in the timed loop. The CSV includes each returned value and whether it matches the class C reference case.

The glibc host and Nelibc rows agree on the reference case. The Zig/musl host rows for `inet_makeaddr`, `inet_netof`, and `inet_lnaof` differ in the returned value, so their timings are comparisons of ABI-compatible calls with different observed behavior. The benchmark retains those rows to make the difference visible.
