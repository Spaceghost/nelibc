# Resource query shootout, Bak, 2026-12-11

The CSV beside this file records seven-sample median time per call, with
40,000 calls per sample, from `make resource-shootout-matrix` in Bak's
unprivileged Debian 12 `nelibc-writ` container. The source was based on
Nelibc `05d5014` plus the resource benchmark in this release. GCC 12.2
compiled glibc and standalone Nelibc; Zig 0.17 compiled musl and standalone
Nelibc. `tools/resource_bench.c` is the reproducible driver.

The CPU count results have **different semantics** on this host: glibc reports
12 system CPUs while musl and Nelibc report the 8 CPUs in the process affinity
mask. The roughly 2.4 microsecond glibc count and roughly 0.2 microsecond
musl/Nelibc counts therefore must not be treated as a like-for-like speedup.
Page and load query timings are within a few percent of musl here; no resource
query optimization is justified by this run. Available pages and load values
change over time, and the four binaries ran sequentially.
