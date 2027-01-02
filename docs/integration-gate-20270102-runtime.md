# Nelibc runtime source review · 2 January 2027

[Library b8096bd](https://github.com/Spaceghost/nelibc/commit/b8096bdd6c0b41a09e7fc4b1f58acf9c9b11142d)
was built from a clean checkout as `build` with
[Spaceghost's Nelua fork](https://github.com/Spaceghost/nelua/commit/3c6ac0956149655597f67ecad17348a1ae6a1618).
Both guests used Zig 0.17.0, patched TinyCC 0.9.28rc and libc-test
`63e36e934e8f2bedf645303a90b64098e2af6c8f`. The previous library revision
was [4cea1be](https://github.com/Spaceghost/nelibc/commit/4cea1be5f9d1d01b82de9bf2b534563d31cf0252).

## Runtime inventory

| Source under `src/` | Earlier files | Earlier lines | Current files | Current lines |
| --- | ---: | ---: | ---: | ---: |
| Nelua | 70 | 50,389 | 116 | 56,303 |
| Assembly | 11 | 5,717 | 12 | 5,764 |
| C | 45 | 8,658 | 11 | 2,533 |
| Private headers | 5 | 1,108 | 2 | 40 |

The [source check](source-languages.md) counts physical lines, including blank
lines, comments and generated constants. Of 64,600 implementation lines,
56,303 (87.2%) are Nelua. This figure excludes headers and test programs.
The 124 public headers include six with registered inline helpers. The
native register covers the remaining C, assembly and private headers.

The syscall map now uses Nelua on both 64-bit Linux targets. The host
dispatcher uses the named operation for `arch_prctl`. The compiler still
generates C as part of a normal build. The review removed inline C emission
from the runtime and a tracked Python cache file from the repository.

## Memory search

[The memchr change](https://github.com/Spaceghost/nelibc/commit/feb9f6fa25720756654f49ed94359505ed1fa5eb)
stops a first-byte hit from reading through a page boundary. With the
first matching byte immediately before a protected page, the original
GCC/glibc implementation on bak exited with status 139. The fixed version
and the glibc control returned the matching pointer.

Median ns per call for 1 KiB, GCC/glibc hybrid, nine rounds per machine.
The before and after numbers use the memory sources from `4cea1be` and
`feb9f6f` respectively. These are separate from the final archive shootout.

| Guest · processor · compiler | Case | Earlier | Fixed | glibc |
| --- | --- | ---: | ---: | ---: |
| Fedora 44 · Core i7-9700K · GCC 16.2.1 · CPU 2 | First byte | 4.46 | 1.95 | 3.07 |
| Fedora 44 · Core i7-9700K · GCC 16.2.1 · CPU 2 | Absent | 11.99 | 12.55 | 11.43 |
| bak Debian 12 · Core i5-10400 · GCC 12.2 · CPU 0 | First byte | 4.01 | 2.01 | 1.63 |
| bak Debian 12 · Core i5-10400 · GCC 12.2 · CPU 0 | Absent | 10.78 | 11.28 | 9.46 |

Each [Fedora](https://nelua.tech/assets/memchr-20270102/fedora.csv) and
[bak](https://nelua.tech/assets/memchr-20270102/bak.csv) file contains
648 measurements. The faster early return cost some time on full scans.
At 4 KiB with no match, Fedora went from 36.33 to 44.01 ns per call.

## Integration checks

On **bak**, the Debian 12 `nelibc-writ` guest ran the manual gate.
The first parallel smoke run hit the five-second alarm in the GCC and
TinyCC standalone cancellation probes. All three binaries then passed
four repeats each. The clean two-job repeat of the x86 checks passed.
One spawn RESETIDS check skipped because the guest had no namespace mapping.
The optional Bend consumers were not run.

| Check on bak | Result |
| --- | --- |
| `smoke-matrix`, `dogfood-matrix`, compiler and consumer checks | Passed on the clean repeat |
| `host-matrix`, `host-exports-matrix`, `host-snapshot-matrix` | GCC and Zig passed |
| `sys-ops-check`, `source-check`, `purity-check`, API scanner | Passed |
| Cosmopolitan and FTLC 0.6.2 | Smokes and C consumers passed |
| Hybrid libc-test | GCC 28 and Zig 32 failures in 344 tests each, all expected |
| Standalone libc-test | GCC and Zig each passed 339 of 343, all four failures expected |
| Standalone API test | GCC 74, Zig 73 of 78 files compiled. Each compiled 110 headers in isolation |
| AArch64 under QEMU | Startup, signals, sockets, resolver, threads, replacement allocator, math and stdio checks passed. `epoll_pwait2` reported ENOSYS |
| ARMv7-A under QEMU | Startup, integer, DNS names, DNS packets and sockets passed |

The musl 1.2.5 audit matched the [published inventory](musl-1.2.5-api-coverage.csv)
across all eight archives. The standalone archives each supplied 1,396 of
1,502 names. Exporting a name alone does not establish correct behavior.

On **Fedora**, `termios-attr-diff` found a mismatch with the numeric
speed fields in glibc 2.43. The four libc-test targets reported
`regression/statvfs`. The Btrfs root reports zero file nodes, which the test
rejects. Both standalone compilers passed 338 of 343. Both hybrids also
timed out on `regression/iconv-roundtrips` under load. Rebuilding just
that case against the same archives and running it five times per
compiler passed. The full run remains recorded as a failure. The
expected-failure lists are unchanged.

## Shootout

The `make -k shootout-matrix` run on bak completed all but
`cpu-info-shootout`. The guest's CPU set changed during the run, so
`taskset` could no longer select CPU 0. A repeat of `cpu-info-diff` and
`cpu-info-shootout` with `NELIBC_BENCH_CPU=10` passed and recorded 180
measurements across six implementations. The additional Cosmopolitan
integer, paths, signals, diagnostics, catalog and monetary targets ran
in the same gate. No results from an interrupted timing series are used.
