# Locale and Fedora integration · 2 January 2027

The [receipt](quickstart.md#print-a-receipt-in-two-languages) uses one
static executable. A catalog translates the label and `strfmon_l` formats
the price. Running it on both machines produced `Total 1234.50` in C,
`Summe 1.234,50 €` in German, `Summe 1234.50` with only the messages
category set to German, and `Total 1.234,50 €` without the German catalog.
An unsupported locale failed with status 1. The GCC executable had no
undefined symbols or ELF interpreter.

## Source and machines

The full manual gate ran on bak for both [the Fedora fixes](https://github.com/Spaceghost/nelibc/commit/ec848e73fa20cb82f704519af9b6e6b11025f3cd)
and [the locale changes](https://github.com/Spaceghost/nelibc/commit/a6051adbff5d3f98466cab26d5cd50c846516596).
The latter tree, `b75b2f34234a268745e5c5f4843fea1d3a360274`, is the source
for the results below. The subsequent inventory and example use those
same archives. Both guests ran as the unprivileged `build` user with
[Spaceghost's Nelua fork](https://github.com/Spaceghost/nelua/commit/3c6ac0956149655597f67ecad17348a1ae6a1618)
and libc-test `63e36e934e8f2bedf645303a90b64098e2af6c8f`.

| Environment | Host tools | Shared tools |
| --- | --- | --- |
| Fedora 44 guest · i7-9700K | GCC 16.2.1, glibc 2.43, Bash 5.3 | Zig 0.17.0, patched TinyCC 0.9.28rc |
| bak · Debian 12 nelibc-writ · i5-10400 | GCC 12.2.0, glibc 2.36, Bash 5.2 | Zig 0.17.0, patched TinyCC 0.9.28rc |

## Standalone results

| Check | Fedora GCC | Fedora Zig | bak GCC | bak Zig |
| --- | ---: | ---: | ---: | ---: |
| libc-test runtime passes | 338 / 343 | 338 / 343 | 339 / 343 | 339 / 343 |
| API files compiled | 74 / 78 | 73 / 78 | 74 / 78 | 73 / 78 |
| Headers compiled in isolation | 110 / 110 | 110 / 110 | 110 / 110 | 110 / 110 |

Both compilers now build `api/monetary`. The four common runtime failures
require a dynamic loader. The four bak libc-test targets passed their
expected lists. The hybrid GCC and Zig targets reported 28 and 32 expected
failures, respectively, among 344 binaries each.

**Fedora's four libc-test targets exited with an error.** Each reported
one unexpected failure, `regression/statvfs`, which requires a nonzero
`f_files` for `/`. The Fedora hybrids had 23 and 27 total failures for
GCC and Zig respectively. The Btrfs root returned zero through
`statfs`, `statvfs` and `fstatvfs` in glibc and all three standalone
builds. The same probes agreed on nonzero counts on the tmpfs mounts
at `/tmp` and `/dev/shm`. The runtime expectations remain unchanged.

## Formatting and language selection

- `make smoke-locale smoke-monetary smoke-catalog-gnu` passed on GCC,
  Zig and TinyCC standalone on both machines. The locale test walks all
  96 category combinations. The catalog test checks simultaneous
  thread-local selections and GNU `gencat` files.
- `make diff-monetary` compared 1,014 finite cases per standalone build
  with glibc in C on both machines. On Fedora, repeating with
  `MONETARY_LOCALE=de_DE.UTF-8` gave another 1,014 byte-for-byte matches
  per build. The [formatting notes](implementation-catalog.md#monetary-formatting)
  explain the separate sign, alignment and long-double checks.
- A C consumer called both functions with the GCC/glibc, Zig/glibc,
  Zig/musl and TinyCC/glibc hybrid archives on each machine. The host
  provides those definitions. The [inventory](musl-1.2.5-api-coverage.csv)
  changed only for `strfmon` and `strfmon_l`. All three x86-64 standalone
  builds define 1,396 of 1,502 names. There are 925 names supplied by at
  least one hybrid, 471 more in standalone and 106 undeclared.

## Build and consumer checks

| Target on bak | Result |
| --- | --- |
| `smoke-matrix`, `dogfood-matrix` | Passed hybrid, standalone, freestanding, consumer and differential checks. The spawn RESETIDS namespace case skipped an unavailable user mapping. |
| `host-matrix`, `host-exports-matrix`, `host-snapshot-matrix` | Passed. The generated-C and native host archives matched all 1,842 global symbol names and kinds with GCC and Zig. |
| `host-bend-hello-zig`, `host-bend-parallel-zig` | Passed with Bend 2.0.39. The worker pool returned 65,536. |
| `sys-ops-check`, `api-scanner-check`, `api-coverage` | Passed. The scanner found 1,479 declarations and one internal export. |
| `smoke-cosmo`, `dogfood-cosmo`, `smoke-ftlc`, `dogfood-ftlc` | Passed. This gate used FTLC 0.4.26. |
| `shootout-matrix`, `int-shootout-cosmo` and the path, signal, diagnostic, catalog and monetary shootouts | Passed. See the [two-machine monetary measurements and raw samples](../benchmarks/results/2027-01-02-locales/README.md). |

Fedora also passed the GCC, Zig and TinyCC standalone smokes and consumers,
the host and snapshot matrices and the FTLC 0.6.2 static and experimental
loader checks. The Fedora fixes cover quoted shell expansion, nested
expressions under `WRDE_NOCMD` and C23 math definitions supplied by GCC.
On both machines the rebuild check forced a compiler failure and retried,
then deleted and rebuilt each of the 20 hybrid stdio objects individually.
The rebuilt objects matched their originals.

## ARM targets

On bak, QEMU user mode ran 26 AArch64 GCC targets. These covered startup,
auxiliary vectors, catalogs, locales, money, diagnostics, bounded formatting,
directories, paths, floating-point state, freestanding code, signals, signal
APIs, pthreads, C11 threads, math primitives, integers, DNS names and packets,
sockets, stdio extensions, temporary files, Unicode, quick exit, memory
and binary128 I/O. The GNU message catalog also passed separately.
QEMU returned `ENOSYS` for `epoll_pwait2`, so only its unavailable path
ran. The ARMv7 hard-float subset passed five programs for startup, integers,
DNS names, DNS packets and sockets. These checks used emulation.

See the [earlier interpreter bootstrap](integration-gate-20270102.md#nelua-bootstrap)
for a separate run that built Nelua using a Lua interpreter linked with
standalone Nelibc.
