# Nelibc integration run on bak, January 2, 2027 UTC

A static Linux tool can [print a translated warning](quickstart.md#print-a-message-in-another-language)
or send a record to the system log. These changes add **16 functions**
from the musl 1.2.5 list since December 31. Together with file traversal and
signals, that puts **32 more names** in each standalone archive than on
December 27. The [coverage explorer](https://nelua.tech/nelibc/#changes)
lists the additions and the 108 remaining names.

| x86-64 standalone | [December 31](integration-gate-20261231.md) | Diagnostics | Catalogs and signal fix |
| --- | ---: | ---: | ---: |
| Exports per archive, out of 1,502 | 1,378 | 1,391 | 1,394 |
| GCC API probes, out of 78 | 71 | 72 | 73 |
| Zig API probes, out of 78 | 70 | 71 | 72 |
| Headers compiled in isolation with each compiler | 105 | 108 | 109 |
| GCC and Zig runtime passes per compiler, out of 343 | 339 | 339 | 339 |

The [inventory](api-coverage.md) counts exported names. The [API probes](libc-test.md#current-results)
compile small programs against the headers. The runtime tests check behavior.
Adding a catalog reader made `api/nl_types` compile without changing the
number of runtime tests that passed.

## Environment and source

All manual builds and measurements ran as the unprivileged `build` user
in the Debian 12.15 Incus guest `nelibc-writ` on bak, an Intel Core
i5-10400 at 2.90 GHz running Linux 6.18.54-0-lts. Each gate started from
a new clone. Both used [Spaceghost's Nelua fork at `3c6ac095`](https://github.com/Spaceghost/nelua/commit/3c6ac0956149655597f67ecad17348a1ae6a1618),
GCC 12.2, Zig 0.17.0, the patched mob TinyCC 0.9.28rc, Cosmopolitan
4.0.2, FTLC 0.4.26 and Bend 2.0.39.

| Gate | Nelibc revision |
| --- | --- |
| Diagnostics and bounded formatting | [`0ae0047dd08ba9a03b3abbe791fc52d22f18b157`](https://github.com/Spaceghost/nelibc/commit/0ae0047dd08ba9a03b3abbe791fc52d22f18b157) |
| Message catalogs, including the [signal fix](https://github.com/Spaceghost/nelibc/commit/2422181080d4058bb3fb86196059f407f9052272) | [`6138a501110859166af571f349f3aa043da7944b`](https://github.com/Spaceghost/nelibc/commit/6138a501110859166af571f349f3aa043da7944b) |

## Gate

Every invocation below exited successfully on its applicable revision.
Times are elapsed seconds including compilation and depend on cache state. Each libc-test target checks results against
its own list of expected failures.

| Revision | x86-64 | libc-test | musl audit | AArch64 | ARMv7 | Shootouts |
| --- | ---: | ---: | ---: | ---: | ---: | ---: |
| `0ae0047` | 284 | 335 | 2 | 38 | 3 | 907 |
| `6138a50` | 294 | 315 | 8 | 48 | 8 | 832 |

```sh
make -j3 -k smoke-matrix smoke-catalog-gnu dogfood-matrix host-matrix \
  host-bend-hello-zig host-bend-parallel-zig host-snapshot-matrix \
  sys-ops-check smoke-cosmo dogfood-cosmo lib-cosmo api-coverage \
  api-scanner-check host-exports-matrix wide-int-diff-matrix \
  pthread-standalone-matrix pthread-exit-standalone-matrix \
  multibyte-diff-matrix getopt-diff-zig getopt-long-diff-zig \
  purity-check strcmp-guard-gcc strcmp-guard-zig-musl \
  strcmp-guard-cosmo profile-shootout-check smoke-ftlc dogfood-ftlc
make JOBS=2 -k libc-test-gcc libc-test-zig \
  libc-test-standalone-gcc libc-test-standalone-zig
make -k shootout-matrix int-shootout-cosmo paths-shootout \
  signal-shootout diagnostics-shootout catalog-shootout
```

The first revision predates the catalog targets. The final
[musl audit](api-coverage.md#pinned-musl-api-comparison) reproduced
the committed CSV byte for byte across the eight archive profiles.
The spawn `RESETIDS` check **skipped** the user namespace mapping that
the guest could not provide. The word expansion test intentionally
passes an unterminated quote to the shell.

### Diagnostics and formatting

The logger tests redirect `/dev/log` and `/dev/console` to private test
endpoints. They check both Unix socket types, reconnection, priority
filtering, formatted messages beyond the stack buffer, `errno`, thread
serialization and the child PID after a fork. The warning tests check
the actual standard error bytes, exit status and exit handlers.
The [example](https://github.com/Spaceghost/nelibc/blob/6138a501110859166af571f349f3aa043da7944b/examples/report.c) linked against each of the three
standalone archives from `6138a50`. Each executable had no interpreter
or unresolved symbols. All produced English without a catalog or with
an absent file, German with the generated catalog and exit status 2
with an extra argument.

The formatting smoke checks bounded reads next to a protected page,
invalid input, output truncation and widths up to `INT_MAX`. A separate
sweep compared one- through four-byte UTF-8 characters, positive and
negative widths and precision boundaries over 18,135 calls per build.
All three final standalone x86-64 archives and the two reference runtimes
passed the sweep. The expanded [regression test](../tools/format_bounds_smoke.c)
then passed `make smoke-format-bounds` on all seven x86-64 profiles and
`make smoke-format-bounds-aarch64-gcc` under QEMU. The system glibc
comparison for the separate guard-page case stopped at the protected
page. That run is excluded from the passing profiles.

### Host profile and compiler compatibility

The host smoke delivered warnings and the `LOG_PERROR` copy to the
callback console. An earlier development build failed to link the program
name in the host profile. The callback runtime now supplies it too.
On `6138a50`, the generated C snapshots and original host archives agreed
on **1,842** global symbol names and kinds for both GCC and Zig.
The unmodified Bend hello program ran. Its worker pool returned 65,536
with three lanes and six lane switches.

### Conformance

Both gates used [libc-test at `63e36e9`](https://repo.or.cz/libc-test.git/tree/63e36e934e8f2bedf645303a90b64098e2af6c8f).
Each hybrid built 344 binaries, with 28 expected failure entries for
GCC and 32 for Zig. These totals include API build failures. Both
standalone compilers reported the same four loader-dependent cases.
`functional/tls_align_dlopen` failed. `functional/dlopen`,
`functional/tls_init_dlopen` and `regression/tls_get_new-dtv` crashed.
Static Nelibc has no dynamic loader.

The first public realtime signal on the Zig/musl hybrid is 35.
Before the fix, `regression/sigprocmask-internal` reported that signal
34 could be blocked. The direct test passed with the corrected mask.
Signal action validation and realtime descriptions use the same boundary.
Standalone x86-64 and AArch64 retain 34 as the first public realtime signal.

### Paired runtime tests

A second run of [the comparison driver](../benchmarks/comparison/README.md)
kept the runtime's own headers and built the same 343 programs twice.
One link used only the reference runtime, the other added Nelibc.
A new pass means a case that failed to build, link or run on the
reference and passed with the archive. A lost pass is the reverse.

| Runtime | Reference passes | With Nelibc | New passes | Lost passes |
| --- | ---: | ---: | ---: | ---: |
| GCC with glibc | 301 | 327 | 26 | 0 |
| Zig with musl | 327 | 334 | 7 | 0 |
| Cosmopolitan | 279 | 302 | 23 | 0 |
| FTLC | 290 | 290 | 0 | 0 |

Both glibc builds timed out in `regression/setvbuf-unget`. The
Zig/musl programs both passed `regression/sigprocmask-internal`.
The FTLC pair each had 25 build failures, one link failure, 25 runtime
failures and two timeouts. Its archive covers a smaller set of functions.
The [interactive report](https://nelua.tech/nelibc/#conformance)
shows the individual changes. The [three reference pairs](https://nelua.tech/assets/comparison-20270102/conformance.json)
and the [FTLC pair](https://nelua.tech/assets/ftlc-20270102/conformance.json)
include the outcome of every test.

### ARM targets

These are cross-builds run under QEMU user emulation. No physical ARM
hardware was used. The AArch64 run passed 24 targets, plus a second
catalog invocation on a GNU-generated file. The earlier revision ran
the same targets except for the catalog. The ARMv7 hard-float subset ran
five static programs under QEMU's Cortex-A7 model.

```bash
make -j3 -k AR=aarch64-linux-gnu-ar NM=aarch64-linux-gnu-nm \
  smoke-{startup,auxv,catalog,diagnostics,format-bounds,dirent,paths}-aarch64-gcc \
  smoke-{fenv,freestanding,signal,signal-api,pthread,threads}-aarch64-gcc \
  smoke-{math-primitives,integer,dns-name,dns-packet,socket}-aarch64-gcc \
  smoke-{stdio-ext,tmpfile,uchar,quick-exit}-aarch64-gcc \
  memory-diff-aarch64-gcc diff-binary128-stdio-aarch64-gcc
$AARCH64_RUN build/catalog-aarch64-gcc build/checks/messages.cat
make -j2 -k smoke-standalone-armv7-gcc
```

The AArch64 `fmod`, `remainder` and `remquo` comparison matched the
system libm across 50,283 input pairs. Binary128 formatting and scanning
matched the reference output. QEMU returned `ENOSYS` for `epoll_pwait2`,
so the success path remains unverified on this target.

### Compiler pinned for CI

A separate clean clone of `6138a50` used Nelua `dabbd9ef` with its
own compiler cache for these compatibility checks. They exited
successfully in 205 seconds on bak.

```sh
make -j2 -k NELUA="$PINNED" host-matrix host-bend-hello-zig \
  host-bend-parallel-zig host-snapshot-matrix host-exports-matrix \
  sys-ops-check api-scanner-check smoke-standalone-zig \
  smoke-freestanding-zig smoke-diagnostics smoke-format-bounds \
  smoke-catalog-gnu smoke-catalog lib-consumer-zig-musl
```

### Nelua bootstrap

We linked Lua 5.4 from the [compiler fork](https://github.com/Spaceghost/nelua/commit/3c6ac0956149655597f67ecad17348a1ae6a1618)
against the standalone Zig archive from `6138a50` using the
[bootstrap procedure](../README.md#what-can-i-build). That interpreter
ran the compiler to rebuild Nelibc from a second clean checkout with a
fresh cache. The standalone smoke and the paths, signal API, socket,
catalog, bounded formatting and diagnostics checks passed on the rebuild.

Both archives exported the same 1,853 global symbol names and kinds,
including symbols outside the musl list. We linked a second interpreter
from the rebuilt archive. Both interpreters had no undefined symbols.
Each completed a file round trip and ran the compiler on the integer,
purity-order and glob cases. After `objcopy --strip-debug`, `cmp` found
the interpreters byte-identical. Their SHA-256 was
`2daa1fd5c8e5e9fb99e8e5345b7211b81115e2090e5bc7c6fac62868e53e88fd`.

### Measurements

See the [standalone samples](../benchmarks/results/2027-01-02-bak/README.md)
for paths, signals, warning and log formatting and catalog lookups.
The [paired runtime measurements](https://nelua.tech/nelibc/#performance)
use the same C program with and without each hybrid archive. Each of
the four comparisons covers 57 cases across seven alternating pairs.
The [FTLC inventory tests](../benchmarks/comparison/test_ftlc.py)
passed. The reader found 162 exports, including 145 names in the
reference list. [Compiler timings](https://nelua.tech/assets/ftlc-20270102/builds.csv)
measure 12 rounds of building the consumer with prebuilt archives.
