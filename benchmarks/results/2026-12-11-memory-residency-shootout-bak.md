# Memory residency shootout (Bak, 2026-12-11)

The [CSV](2026-12-11-memory-residency-shootout-bak.csv) comes from
`taskset -c 0 make page-advice-shootout-matrix` in the unprivileged Bak
`nelibc-writ` container. Seven samples of 20,000 calls are reduced to the
median nanoseconds per call. One anonymous 4 KiB mapping is used for each
residency operation; the lock cases include both the lock and unlock calls.

| Case | glibc | Nelibc/GCC hybrid | Zig musl | Nelibc/Zig musl hybrid | Nelibc/GCC standalone | Nelibc/Zig standalone |
| --- | ---: | ---: | ---: | ---: | ---: | ---: |
| `mincore` resident page | 435 | 433 | 415 | 430 | 426 | 447 |
| `mlock` + `munlock` | 1,953 | 1,968 | 1,128 | 1,935 | 2,008 | 1,943 |
| `mlock2(ONFAULT)` + `munlock` | 1,848 | 1,862 | 1,057 | 1,769 | 1,799 | 1,823 |

`mincore` is near host libc on the pinned run. An earlier unpinned GCC hybrid
run measured 1,785 ns for `mincore`, but a direct pinned rerun measured 422 ns
and the pinned matrix measured 433 ns, so that outlier is not evidence of a
stable implementation regression.

Zig's host musl build is about 1.6–1.8 times faster than Nelibc on the two
lock/unlock cycles in this setup. Both implementations issue the Linux
syscalls; the available measurements do not isolate whether the difference
comes from wrapper code, mapping state, or kernel behavior. The CSV includes
the previous page advice and allocation cases for context.
