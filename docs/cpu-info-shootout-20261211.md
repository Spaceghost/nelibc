# CPU and memory information shootout

Median nanoseconds per call from five runs pinned to CPU 0 on Bak (Intel Core i5-10400, Linux 6.18.54-0-lts, GCC 12.2, Zig 0.17.0). Raw samples: `docs/cpu-info-shootout-20261211.csv`.
The ratio is Nelibc time divided by the matching host libc time; lower is faster.
Each sample makes 100,000 calls. Host GCC uses glibc; Zig uses musl.
Hybrid `sched_getcpu` remains host delegated; standalone rows measure Nelibc's vDSO path.
The glibc CPU counts use the online/configured system count, while Nelibc and musl use the calling thread's affinity mask; their timing ratios compare different count semantics.

Run `make cpu-info-diff` for the six-profile behavior probe and `make cpu-info-shootout` for fresh timings. The targets are part of the smoke and shootout matrices. The standalone x86-64 vDSO implementation falls back to the syscall if the symbol is unavailable; the benchmark measured the vDSO path.

| Function | Profile | Host ns | Nelibc ns | Ratio |
|---|---|---:|---:|---:|
| get_nprocs | nelibc-gcc vs host-gcc | 2395.91 | 222.43 | 0.09x |
| get_nprocs | nelibc-musl vs host-musl | 221.71 | 241.72 | 1.09x |
| get_nprocs | standalone-gcc vs host-musl | 221.71 | 212.93 | 0.96x |
| get_nprocs | standalone-zig vs host-musl | 221.71 | 229.92 | 1.04x |
| get_nprocs_conf | nelibc-gcc vs host-gcc | 2392.04 | 221.34 | 0.09x |
| get_nprocs_conf | nelibc-musl vs host-musl | 230.15 | 237.62 | 1.03x |
| get_nprocs_conf | standalone-gcc vs host-musl | 230.15 | 210.59 | 0.92x |
| get_nprocs_conf | standalone-zig vs host-musl | 230.15 | 229.47 | 1.00x |
| get_phys_pages | nelibc-gcc vs host-gcc | 264.64 | 286.84 | 1.08x |
| get_phys_pages | nelibc-musl vs host-musl | 265.25 | 308.20 | 1.16x |
| get_phys_pages | standalone-gcc vs host-musl | 265.25 | 279.04 | 1.05x |
| get_phys_pages | standalone-zig vs host-musl | 265.25 | 276.67 | 1.04x |
| get_avphys_pages | nelibc-gcc vs host-gcc | 267.03 | 281.09 | 1.05x |
| get_avphys_pages | nelibc-musl vs host-musl | 269.39 | 276.03 | 1.02x |
| get_avphys_pages | standalone-gcc vs host-musl | 269.39 | 281.12 | 1.04x |
| get_avphys_pages | standalone-zig vs host-musl | 269.39 | 275.19 | 1.02x |
| getloadavg | nelibc-gcc vs host-gcc | 264.28 | 274.71 | 1.04x |
| getloadavg | nelibc-musl vs host-musl | 269.57 | 269.45 | 1.00x |
| getloadavg | standalone-gcc vs host-musl | 269.57 | 272.78 | 1.01x |
| getloadavg | standalone-zig vs host-musl | 269.57 | 272.42 | 1.01x |
| sched_getcpu | nelibc-gcc vs host-gcc | 1.71 | 1.96 | 1.14x |
| sched_getcpu | nelibc-musl vs host-musl | 12.48 | 12.49 | 1.00x |
| sched_getcpu | standalone-gcc vs host-musl | 12.48 | 10.90 | 0.87x |
| sched_getcpu | standalone-zig vs host-musl | 12.48 | 13.03 | 1.04x |
