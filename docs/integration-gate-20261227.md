# Nelibc integration results for 2026-12-27 UTC

The runtime and build tests used [`1e2230b`](https://github.com/Spaceghost/nelibc/commit/1e2230b1644e0702543a215a76bbafe5a33e4217).
The baseline was [`6d7ed5b`](https://github.com/Spaceghost/nelibc/commit/6d7ed5b1e65826d129bdc597b873facd0232fb80),
after knewter's [auxiliary vector](https://github.com/Spaceghost/nelibc/pull/1)
and [ARMv7](https://github.com/Spaceghost/nelibc/pull/2) merges.

All manual runs used the unprivileged `build` account in `nelibc-writ` on bak.
The machine has an Intel Core i5-10400. The container ran Debian 12.15
with Linux 6.18.54-0-lts and glibc 2.36. A clean Git bundle clone let the
tests exercise the committed sources before pushing.

## Compilers and consumers

- The main suite used [Spaceghost/nelua at `3c6ac095`](https://github.com/Spaceghost/nelua/commit/3c6ac0956149655597f67ecad17348a1ae6a1618),
  GCC 12.2, Zig 0.17.0, [patched TinyCC 0.9.28rc](../tools/toolchains/README.md),
  the Cosmopolitan x86-64 wrapper reporting GCC 14.1 and Bend 2.0.39.
- A separate clean clone used CI's pinned Nelua `dabbd9ef`. The host
  checks, both Bend consumers, Zig standalone and freestanding smokes,
  `sys-ops-check` and the GCC and Zig snapshot checks passed in 104 s.
  This compatibility run used the same Debian container.
- [The Lua runtime build](../tools/build-nelua-runtime.sh) linked the
  fork's interpreter and built-in modules against standalone Zig. `nm -u`
  was empty. A Lua temporary file round-tripped through write, seek and
  read. This interpreter ran the fork's compiler, built `src/stdlib_int.nelua`
  with GCC and compiled and ran `tools/purity_order.nelua`. It also built
  a fresh Cosmopolitan profile that passed `smoke-cosmo` and `dogfood-cosmo`.

The compiler running on Nelibc then built `smoke-standalone-zig` and
`lib-standalone-zig` in a fresh tree. Both standalone archives exposed
the same 1,816 global names and kinds. The raw archive and interpreter
hashes differed. After `objcopy --strip-debug`, the two interpreters
were byte-identical with SHA-256
`5bcac1cfef5b9b6a9854b49724ce731654a4132cbd4a110a402df02f8df14baa`.
The second interpreter repeated the Lua I/O check, ran the Nelua test
program and compiled the three public readers in `src/dns_records.nelua`.

## Build and runtime checks

Times below are elapsed seconds for whole invocations. Some groups ran in
parallel. A zero exit from a conformance target means the failures stayed
within its expected set.

The main x86-64 invocation completed in 298 s with exit status 0.

```sh
make -j3 -k smoke-matrix dogfood-matrix host-matrix \
  host-bend-hello-zig host-bend-parallel-zig host-snapshot-matrix \
  sys-ops-check smoke-cosmo api-coverage wide-int-diff-matrix \
  pthread-standalone-matrix pthread-exit-standalone-matrix \
  multibyte-diff-matrix getopt-diff-zig getopt-long-diff-zig \
  host-exports-matrix purity-check strcmp-guard-gcc \
  strcmp-guard-zig-musl strcmp-guard-cosmo dogfood-cosmo \
  profile-shootout-check
```

Both Bend programs ran on the unmodified Bend 2.0.39 runtime. The worker
pool returned 65,536. The host reported three worker lanes and six lane
switches.
Each generated-C snapshot matched all 1,803 global symbol names and kinds
in the corresponding host archive. The spawn `RESETIDS` namespace smoke
was **skipped** because user namespace mapping was unavailable. The
assertion, `wordexp` and `perror` tests deliberately produced diagnostics.

### ARM under QEMU user emulation

The cross-builds used GCC 12.2 with the matching binutils and QEMU 7.2.22.
No physical ARM hardware was tested.

- [ARMv7-A hard float](linux-armv7.md) passed `smoke-standalone-armv7-gcc`
  in 4 s with `qemu-arm-static -cpu cortex-a7`. The five static programs
  exercised startup and TLS, integer conversions, DNS wire names, packet
  parsing and sockets. The archive is single-threaded.
- AArch64 passed 19 targets in 63 s with `qemu-aarch64-static`. The
  `smoke-*-aarch64-gcc` targets covered startup, auxv, dirent, fenv,
  freestanding, signals, pthreads, C11 threads, math primitives, integers,
  DNS names and packets, sockets, stdio extensions, temporary files,
  Unicode conversion and quick exit. `memory-diff-aarch64-gcc` and
  `diff-binary128-stdio-aarch64-gcc` compared the memory and binary128
  paths. QEMU returned `ENOSYS` for `epoll_pwait2`. The successful syscall
  path was unavailable. The math test compared 50,283 input pairs against libm.

### libc-test

The [conformance driver](libc-test.md) used libc-test
`63e36e934e8f2bedf645303a90b64098e2af6c8f`. All four Make targets met
their expected sets in a single 303 s run with exit status 0.

```sh
make JOBS=2 -k libc-test-gcc libc-test-zig \
  libc-test-standalone-gcc libc-test-standalone-zig
```

| Target | Observed | Expected failures |
| --- | --- | ---: |
| `libc-test-gcc` | 344 hybrid binaries, 28 failure entries | 28 |
| `libc-test-zig` | 344 hybrid binaries, 32 failure entries | 32 |
| `libc-test-standalone-gcc` | 339 of 343 runtime tests passed | 4 |
| `libc-test-standalone-zig` | 339 of 343 runtime tests passed | 4 |
| `libc-test-api-gcc` | 67 of 78 API files compiled | 11 |
| `libc-test-api-zig` | 63 of 78 API files compiled | 15 |

The standalone targets invoke the API checks automatically.
Hybrid failure entries include API build failures. Subtracting them from
the number of binaries would give a misleading pass count. Both standalone
compilers also accepted all 103 public headers in isolation. The four
standalone runtime failures require a dynamic loader. Three crashed and
one returned a failure. The new DNS helpers cleared two hybrid failures
per compiler. The GCC standalone driver now uses hosted C semantics for
returning from `main`, which cleared `functional/mntent`.

On the earlier `a576db2` candidate, `functional/iconv_open` timed out
in one concurrent GCC hybrid run. It passed 100 repetitions with the same
archive and passed in the full isolated GCC rerun. The expected lists
were unchanged for that investigation.

## Coverage with a common scanner

The [scanner fix at `2260271`](https://github.com/Spaceghost/nelibc/commit/226027115c4726b62dd659308e335ade396d10df)
changed only the scanner and its regression test. The original scanner
counted a return type as an API and missed three functions returning
pointers. The corrected scanner passed `make api-scanner-check`.
Using the same [musl 1.2.5 baseline](api-coverage.md) for both revisions
keeps the scanner changes out of the counts below. All eight builds
retained their existing exports in the comparison.

| x86-64 profile | `6d7ed5b` | `1e2230b` | Added |
| --- | ---: | ---: | ---: |
| Each standalone compiler | 1,263 | 1,362 | 99 |
| Each glibc hybrid | 913 | 925 | 12 |
| Zig/musl, including 26 linker wrappers | 913 | 925 | 12 |
| Cosmopolitan | 411 | 420 | 9 |

Additions include DNS compression and packet reading, terminal sessions,
the complete C11 threads API in standalone and nine narrow integer parsers
in the default Cosmopolitan archive. The pinned inventory has 1,502 rows
and 140 undeclared names. These figures count symbols. They say nothing
about the behavior of untested inputs.

## Performance

[The comparison and raw samples](../benchmarks/results/2026-12-27-bak/README.md)
cover the same 19 standalone operations on the merged baseline and the
tested revision. Results are specific to bak's i5-10400. The 15-sample
repeat found lower medians for all 19 cases with standalone GCC and Zig,
and for 17 with standalone TinyCC.

| Standalone GCC on bak | `6d7ed5b` | `1e2230b` | Host GCC/glibc |
| --- | ---: | ---: | ---: |
| `fgetc` | 414.50 ns | 21.99 ns | 2.16 ns |
| `pthread_getspecific` | 180.10 ns | 5.97 ns | 1.71 ns |
| `getauxval(AT_EXECFN)` | 26.91 ns | 1.72 ns | 10.97 ns |
| Decimal `strtol` | 18.99 ns | 12.52 ns | 23.43 ns |
| `dn_expand` on a 255-byte name | 379.63 ns | 17.71 ns | 238.40 ns |

The short compressed `dn_expand` and `dn_skipname` cases on standalone
TinyCC took 1.9% and 0.3% longer respectively in the repeat. Temporary
file timings varied considerably. The report includes both complete runs.

The full `make -k shootout-matrix int-shootout-cosmo` run finished in
845 s with exit status 0. The five [profile comparisons](../benchmarks/results/2026-12-27-bak/README.md#current-profiles-against-their-host-libraries)
yielded 1,915 checked samples. All six mixed-base integer cases had lower
medians with the Nelibc Cosmopolitan archive. On bak, `strtol` took 16.95 ns
with the archive and 21.98 ns with Cosmopolitan alone. The standalone GCC
C11 lock and unlock pair took 26.42 ns against 7.95 ns for GCC/glibc.
The [other suites](../benchmarks/results/2026-12-27-bak/README.md#other-suites-in-the-same-run)
include the three Zig/musl host IPv4 result differences and identify
untimed rows.

The two-revision comparisons used the archives from the parallel build
unchanged. After the serial matrix, five of the eight x86-64 archives
still matched their original SHA-256 digests. Both TinyCC archives and
Zig/musl had been rebuilt. Their archive member lists and global symbol
names and kinds were unchanged. Each rebuilt archive matched its earlier
version byte for byte after `objcopy --strip-debug`.
