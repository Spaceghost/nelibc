# Runtime migration · 2 January 2027

Two clean checkouts of [7e42a13](https://github.com/Spaceghost/nelibc/commit/7e42a1300a31bd589b7188eafb9d4574746a15e0)
used [Spaceghost's Nelua](https://github.com/Spaceghost/nelua/commit/3c6ac0956149655597f67ecad17348a1ae6a1618)
as the unprivileged build user. Both used Zig 0.17.0 and the patched
TinyCC 0.9.28rc. Bend was excluded. The hosted Fedora runner lost contact
on the previous push at 4c597fe. The Fedora results below come from a
separate manual QA guest.

## What changed

- `src/` contains 135 Nelua modules and 13 assembly files. The 45 C
  files and five private headers present at 4cea1be are gone. Six of
  the 124 public headers still contain inline functions in this revision.
- `clock_nanosleep` used a raw syscall number where dispatch expected
  a platform operation. The routing probe failed against 4c597fe with
  GCC. The named operation passed the GCC, Zig and TinyCC checks.
- FTLC 0.6.2 compiles the x86-64 assembly directly. FTLC 0.4.26 uses
  portable Nelua memory and string routines to support precompiled
  callers. Both versions passed the static link, guard-page and 1,995
  consumer checks. Each archive had 168 confirmed Nelua exports.

## Native and cross builds

| Machine | Checks at 7e42a13 |
| --- | --- |
| Fedora 44 · Core i7-9700K · GCC 16.2.1 | Native group passed, including FTLC 0.4.26. |
| bak · Debian 12 · Core i5-10400 · GCC 12.2 | Native group passed, including FTLC 0.6.2, Cosmopolitan and the eight-profile musl API audit. |

Both native groups ran `smoke-matrix`, `dogfood-matrix`, `host-matrix`,
`host-exports-matrix`, `host-snapshot-matrix`, `sys-ops-check`,
`source-check` and `api-scanner-check`. They also covered terminal
settings and speeds, complex math, catalogs, monetary formatting, allocator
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

On bak’s Core i5-10400, `make shootout-matrix` completed along with
`int-shootout-cosmo` and the paths, signal, diagnostics, catalog and
monetary shootouts. The GCC/glibc integer run recorded a median of
17.74 ns per `strtol` call for Nelibc and 25.77 ns for glibc over
1,000,000 calls per implementation. The set of CPUs available to the
guest changed during the matrix. These figures describe this run only.
