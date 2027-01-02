# ARM, terminal rates and complex ABI · 2 January 2027

The integration candidate was [4c597fe](https://github.com/Spaceghost/nelibc/commit/4c597fea08436deb77e83de8a5a5692752907501).
The build used [Spaceghost’s Nelua](https://github.com/Spaceghost/nelua/commit/3c6ac0956149655597f67ecad17348a1ae6a1618)
as the unprivileged build user on both hosts. The source inventory for
this revision counted 125 Nelua modules, two handwritten C files,
13 assembly files and two private headers under `src/`.

## What ran

| Revision | Machine | Result |
| --- | --- | --- |
| 4c597fe | Fedora 44, GCC 16.2.1 | Smoke, dogfood, complex math, terminal attributes and speeds, host, host exports, host snapshots, allocator ownership, standalone pthread and thread exit, wide integers, multibyte, FTLC, source and syscall operation checks passed. |
| 4c597fe | bak, Debian 12, GCC 12.2 | The complete x86 group passed on retry, including all of the above, the Cosmopolitan smoke and link checks, ABI coverage, GNU catalogs, monetary formatting, guarded string comparisons and the benchmark profile check. |
| 04ef596 | bak, Debian 12 | All four libc-test comparisons, the API scan across eight profiles, ARMv7 and AArch64 checks under QEMU and the shootout matrix completed successfully. |

The first x86 group at [04ef596](https://github.com/Spaceghost/nelibc/commit/04ef596d1f2d807312921f5e34decadfb61f6e5a)
failed when the snapshot generator tried to copy the deleted
`src/complex_abi.c`. The only change in 4c597fe was to generate that
file from Nelua in `tools/host_snapshot.sh`. Both GCC and Zig rebuilt the
snapshot and passed the host smoke and export checks. The full bak x86
group then passed from a separate checkout. The other rows above identify
the exact revisions tested.

## Results and limits

- The standalone libc-test suites each passed 339 of 343 runtime tests.
  GCC passed 74 of 78 standalone API tests and Zig passed 73. The hybrid
  suites reported 28 expected failures for GCC and 32 for Zig, each
  from 344 binaries. No expected-failure list changed. The suite was
  pinned to `63e36e934e8f2bedf645303a90b64098e2af6c8f`.
- Under AArch64 emulation the new remainder primitives matched libm
  across 50,283 pairs. The three complex precisions retained all 66
  entry points. The standalone ARM startup tests exercise actual TLS
  layout on QEMU. Physical ARM hardware was not tested.
- On bak, the GCC, Zig and TinyCC glibc terminal-speed probes matched
  the host across 126 rows. The FTLC 0.6.2 consumer passed 1,995 checks.
  Shootouts ran on bak’s Core i5-10400. The CPU set changed during the
  run, so this record makes no cross-run speed claim.
- Bend was excluded. The separate hosted Fedora runner lost contact
  on the preceding 36f0283 push and its retry. The Fedora results here
  come from the dedicated manual QA guest.
