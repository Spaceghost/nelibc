# Standalone headers and source index · 2 January 2027

We tested [fc40fdc](https://github.com/Spaceghost/nelibc/commit/fc40fdcc267e6c5e4568eaa8cf4494a8e9b9e61b)
in clean checkouts as the unprivileged build user, using
[Spaceghost's Nelua](https://github.com/Spaceghost/nelua/commit/3c6ac0956149655597f67ecad17348a1ae6a1618),
Zig 0.17.0 and patched TinyCC 0.9.28rc. Bend was excluded.

## Source and caller checks

- The runtime contains 138 Nelua modules (58,620 lines) and 13 reviewed
  assembly files (5,892 lines). The 125 public headers contain no inline
  C function bodies. This count excludes test programs, benchmarks,
  compiler output and examples. At this revision 174 C files remain
  outside the runtime.
- GCC and G++ parsed every header separately in C11 and C++17 modes on
  both machines. These checks cover declarations. They do not establish
  full C++ link compatibility. The smoke callers check short CPU masks,
  adjacent bytes, argument evaluation, timer aliasing and message bounds.
- Both machines generated identical `api-sources.json` files with 1,480
  names, 1,562 line references and 83 module references. Every referenced
  line was compared with the named export or assembly label. The only
  other name in the seven-archive CSV was TinyCC's `alloca` helper.
  The 66 complex exports and eight credential adapters now have source
  entries. No profile gained coverage merely by finding a source path.
- The FTLC job in the previous website refresh looked for a combined C
  unit that no longer exists. The [updated harness](https://github.com/Spaceghost/libcBench/commit/86499777393bf25e5c764e0e49530451d7b9e5a7)
  uses the assembly member from the archive when present. Its compatibility
  checks used separate builds. On bak the old and new layouts passed
  41/41 required checks with FTLC 0.6.2. Fedora's portable FTLC 0.4.26
  build also passed 41/41. An informational overlapping `memcpy` case on
  bak failed for the separate assembly layout. Use `memmove` for overlap.

## Native and cross builds

| Machine | Checks at fc40fdc |
| --- | --- |
| Fedora 44 · Core i7-9700K · GCC 16.2.1 | Native group passed, including FTLC 0.4.26. |
| bak · Debian 12 · Core i5-10400 · GCC 12.2 | Native group passed, including FTLC 0.6.2, Cosmopolitan and the eight-profile musl API audit. |

Both native groups ran `smoke-matrix`, `dogfood-matrix`, `host-matrix`,
`host-exports-matrix`, `host-snapshot-matrix`, `sys-ops-check`,
`source-check`, `api-scanner-check`, `api-coverage` and
`standalone-headers-check`. They also covered terminal settings and speeds, complex math, catalogs, monetary formatting, allocator
ownership, wide integers, thread exit, multibyte conversion and optimized
callers. The Zig/musl consumer emitted shell diagnostics for the malformed
quote case and exited successfully.

The bak guest ran the ARMv7-A hard-float smoke group and 25 AArch64
targets under QEMU, plus the catalog fixture. AArch64 remainder functions
matched the system math library on 50,283 input pairs. No physical ARM
hardware was tested. The musl 1.2.5 audit found 1,396 direct names on
each standalone x86-64 profile out of 1,502 reference names.

## libc-test

The same libc-test checkout
at `63e36e934e8f2bedf645303a90b64098e2af6c8f` ran on both machines. Each
entry is the number of failing cases, including expected failures.

| Profile | Total | bak | Fedora |
| --- | ---: | ---: | ---: |
| Hybrid GCC | 344 | 28 | 23 |
| Hybrid Zig | 344 | 32 | 27 |
| Standalone GCC | 343 | 4 | 5 |
| Standalone Zig | 343 | 4 | 5 |
| Standalone API GCC | 78 | 4 | 4 |
| Standalone API Zig | 78 | 5 | 5 |

All four targets passed the expected-failure comparison on bak.
All four returned an error on Fedora for one additional case,
`regression/statvfs`. The test requires a positive inode count at
`/`. The Fedora guest's Btrfs root reports zero. Rebuilding just that
test for all four profiles and for system glibc reproduced the failure
in all five executables. With a tmpfs root, the exact same five binaries
passed as the same unprivileged user. No expected-failure list changed.

## Timing

On bak’s Core i5-10400, `make -k shootout-matrix` returned 2. The
guest lost access to CPU 0 during `inotify-epoll-shootout`. That was
the only failure. Repeating the complete target on CPU 5 passed all six
profiles. The other matrix targets and the additional Cosmopolitan
integer, paths, signal, diagnostics, catalog and monetary shootouts
completed in the original run.

The GCC/glibc integer run recorded a median of 17.96 ns per `strtol`
call for Nelibc and 25.14 ns for glibc over 1,000,000 calls per
implementation. These figures describe this run only.
