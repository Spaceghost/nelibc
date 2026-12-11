# Access, lock, and wait shootout, Bak, 2026-12-11

The adjacent CSV records a seven-sample median from 20,000 calls per sample
in Bak's unprivileged Debian 12 `nelibc-writ` container. GCC 12.2 built the
glibc and standalone GCC rows; Zig 0.17 built the musl and standalone Zig
rows. `tools/access_lock_bench.c` is the reproducible driver. The measured
paths are `/dev/null` with `R_OK`, a lock and unlock pair on one temporary
file, and `wait3` with no children (`ECHILD`). Each row checked the return
value before timing.

On this host, Nelibc's `eaccess` and `euidaccess` were about 0.48–0.50 us,
similar to musl and about three times faster than glibc's 1.5 us. The
process had matching real and effective IDs; this run does not measure a
setuid case. `flock_lock_unlock` reports time for **two** calls per iteration.
Nelibc's GCC/glibc lock pair was around 18% slower than glibc's in this
sequential run, while the Zig/musl pair was close. The `wait3` no-child path
was around 181–200 ns across profiles. These small deltas need paired repeats
before they justify implementation changes.
