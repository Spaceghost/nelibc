# FTLC and six compiler builds on bak

On 27 December 2026, the unprivileged `build` account ran these comparisons
in `nelibc-writ` on bak. The machine is an Intel Core i5-10400 with Debian
12.15 userspace and Linux 6.18.54-0-lts. The timing runs used logical CPU 0.
The source was [Nelibc 727de1f](https://github.com/Spaceghost/nelibc/commit/727de1f1bd82b3eef4b635830c3c4a64b6e551d4)
with [Spaceghost's Nelua fork at 3c6ac095](https://github.com/Spaceghost/nelua/commit/3c6ac0956149655597f67ecad17348a1ae6a1618).
The [manifest](manifest.json) records compiler, archive, source and data
hashes. The commands below use the same tool names as the
[comparison guide](../../comparison/README.md#ftlc-and-compiler-builds).

## What the FTLC archive supplies

FTLC 0.4.26 built all seven members. The [coverage list](coverage.json)
has **145 of 1,502** musl 1.2.5 names. Each had both an export declaration
and a compiler definition in the same translation unit. This does not
measure the number of names available from FTLC's runtime.

Both [consumer programs](checks.json) passed 1,995 checks. The FTLC-only
program was 86,336 bytes. The program linked with Nelibc was 92,544 bytes.
The linked listing retained `memcpy`, `strtol`, `strtok_r` and Nelibc's
decimal conversion helper. The smoke also checked shared `errno` and
the Nelibc tokenizer's thread-local cursor.

## Runtime results

```sh
make shootout-ftlc FTLC_BENCH_CPU=0
```

The [consumer](../../comparison/consumer.c) ran seven alternating pairs.
Of 57 cases, 24 took less time with Nelibc in every round, 21 took more
in every round and 12 had a ratio range that included 1. FTLC 0.4.26
does not accept `-fno-builtin`. Both builds used `-O3` with builtins
enabled. These measurements describe the hot loops in the two complete
programs, including their wrappers and checksums. They include calls into
the shared runtime.

| Input | FTLC ns/op | FTLC + Nelibc ns/op | Median speedup | Range |
| --- | ---: | ---: | ---: | ---: |
| `strlen`, 4 KiB | 106.13 | 21.30 | 5.01× | 4.74–5.12× |
| `memchr`, absent in 4 KiB | 119.62 | 33.54 | 3.60× | 3.42–4.24× |
| `memcpy`, 4 KiB | 42.13 | 38.56 | 1.09× | 1.01–1.19× |
| `memmove`, 4 KiB overlap | 36.25 | 43.55 | 0.85× | 0.76–0.89× |
| `strtol`, decimal | 17.35 | 8.64 | 2.01× | 1.89–2.41× |
| `strtod`, decimal | 18.64 | 147.72 | 0.13× | 0.12–0.15× |
| Record parser | 101.59 | 196.58 | 0.52× | 0.50–0.66× |

Speedup is the median of the seven paired ratios of FTLC time to time
with Nelibc. A ratio below one means linking Nelibc took longer.
See all [57 results](summary.csv), [machine-readable results](summary.json)
and [798 observations](raw.csv). Input size matters. At 8 bytes, for
example, the median `memcpy` ratio was 0.89×.

A separate [mixed-base integer run](integers.csv) alternated five
samples of one million calls per case. The driver checked matching
call counts and checksums. All six functions had lower median times
with Nelibc. For `strtol` the medians were 29.62 and 19.63 ns per call.

## Compiler builds

The [build driver](https://github.com/Spaceghost/nelibc/blob/c8228c1caa2c3bf8b80df1b71e1ab7be6b7d0eb7/benchmarks/comparison/build_times.py)
compiled and linked fresh copies of the same C program against the
prebuilt archives. It timed process creation through compiler exit and
checked the executable outside the timed region. TinyCC's time includes
its Zig cc link step. The driver used one warm-up round and then rotated
the six profiles through 12 rounds. All 78 invocations of `--check`
passed. The hashes of all six archives were unchanged across this run.

| Profile | Median ms | Range ms | Executable bytes |
| --- | ---: | ---: | ---: |
| GCC 12.2 / glibc | 169.95 | 166.18–180.73 | 693,872 |
| Zig 0.17.0 / glibc | 166.46 | 164.73–181.65 | 2,940,488 |
| TinyCC 0.9.28rc + Zig / glibc | 29.84 | 29.01–37.38 | 1,948,768 |
| Zig 0.17.0 / musl | 146.86 | 137.05–172.93 | 3,508,656–3,508,664 |
| Cosmopolitan / GCC 14.1 | 281.98 | 275.09–315.71 | 1,733,070 |
| FTLC 0.4.26 | 120.76 | 111.83–132.73 | 92,544 |

The [72 measured samples](builds.csv) include build order and file size
before any manual stripping. The glibc programs use shared libraries. The
other three are static. Compiler defaults, archive coverage, debug data
and runtimes differ. This is the cost of building one consumer on this
machine. It excludes Nelua translation and building the archives. We
discarded an earlier pilot whose subprocess timeout introduced polling
delays into the clock.

## Paired libc-test

The same FTLC headers, libc-test commit
`63e36e934e8f2bedf645303a90b64098e2af6c8f`, 100 KiB stack and five-second
supervisor timeout applied to both builds. The driver reports functional,
math and regression cases, without suppressing known failures. It excludes
the compile-only API catalogue. [All 343 individual outcomes](conformance.json)
matched between the two runs.

| Program | Pass | Build error | Link error | Runtime failure | Timeout |
| --- | ---: | ---: | ---: | ---: | ---: |
| FTLC alone | 290 | 25 | 1 | 25 | 2 |
| FTLC + Nelibc | 290 | 25 | 1 | 25 | 2 |

The link failure was `functional/tls_align`, which needs a shared object.
The two timeouts were the robust-thread tests. FTLC supplied math in both
runs. See the [profile guide](../../../docs/ftlc.md) for the scope and the
`long double` assembly limitation.

## Integration checks

All of the following checks used the Debian container on bak. The new
compiler remains opt-in. No FTLC toolchain is required for the default
build or the original matrices.

```sh
python3 -B benchmarks/comparison/test_ftlc.py
make -j3 -k smoke-matrix dogfood-matrix host-matrix \
  host-bend-hello-zig host-bend-parallel-zig host-snapshot-matrix sys-ops-check \
  smoke-cosmo dogfood-cosmo profile-shootout-check smoke-ftlc dogfood-ftlc \
  api-coverage strcmp-guard-gcc strcmp-guard-zig-musl strcmp-guard-cosmo
make JOBS=2 -k libc-test-gcc libc-test-zig \
  libc-test-standalone-gcc libc-test-standalone-zig
make -k shootout-matrix int-shootout-cosmo
```

- The three FTLC inventory tests passed. The main Make invocation
  completed in 315 seconds with exit status zero. Both Bend examples ran.
  The spawn RESETIDS namespace smoke was skipped because user namespace
  mapping was unavailable.
- All four libc-test targets met their expected lists in 368 seconds.
  The GCC and Zig hybrids had 28 and 32 expected failure entries,
  respectively. Each standalone runtime passed 339 of 343 tests with
  four expected failures. GCC and Zig had 11 and 15 expected API build
  failures out of 78 files. Each compiler accepted 103 isolated headers.
- The serial shootout matrix with the Cosmopolitan integer comparison
  returned zero in 1,013 seconds. All 260 CSVs were nonempty. The five
  sampled suites recorded 1,915 observations. The separate FTLC integer
  file added 60 more. The FTLC archive digest still matched the one used
  for the paired tests and timings. The full matrix ran while other
  checks used the machine. Its times are excluded from the tables above.
- FTLC also passed `smoke-ftlc` using the pinned Nelua `dabbd9ef`. A
  consumer object and the archive linked after the original build
  directory was moved. A GCC build of the FTLC adapter failed its
  compiler guard as intended. GNU assembler output matched the pre-change
  objects byte for byte with default flags and with AVX2 disabled.
- FTLC's default binary rejected the emulated Nehalem CPU. With
  `-march=x86-64` on all inputs, both smoke executables, memory guard
  checks and all 1,995 consumer checks passed on that CPU under QEMU.
  The C and Nelua examples in the setup guide also ran on bak.
