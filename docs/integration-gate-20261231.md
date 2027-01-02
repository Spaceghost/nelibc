# Nelibc integration run on bak, December 31, 2026 UTC

Standalone x86-64 gained **16 exports** from the musl 1.2.5 inventory.
Applications can expand wildcard patterns, walk a tree with one open
descriptor, and deliver a signal with a typed payload. The standalone
socket interface now uses POSIX length types while retaining the Linux
field offsets.

| Standalone check | [Previous run](integration-gate-20261227.md) | Paths `e4d7b85` | Signals `4d1a0b2` | Sockets `99e8fd2` |
| --- | ---: | ---: | ---: | ---: |
| Direct exports per x86-64 archive out of 1,502 | 1,362 | 1,366 | 1,378 | 1,378 |
| GCC API probes out of 78 | 67 | 69 | 70 | 71 |
| Zig API probes out of 78 | 63 | 68 | 69 | 70 |
| Public headers compiled in isolation, each compiler | 103 | 105 | 105 | 105 |
| GCC and Zig runtime passes, each out of 343 | 339 | 339 | 339 | 339 |

[Name coverage](api-coverage.md) counts symbols. The [runtime tests](libc-test.md)
and [consumer checks](implementation-catalog.md#pathname-expansion-and-tree-walks)
exercise behavior separately. In particular, the new socket tests pass
a live file descriptor and use it on the receiving end.

## Environment and source

All builds ran as the unprivileged `build` user in the Debian 12 Incus
guest `nelibc-writ` on bak. The CPU was an Intel Core i5-10400 at
2.90 GHz, and the kernel was Linux 6.18.54-0-lts. Each candidate was
built in a new clone of its Git bundle. All three used
[Spaceghost's Nelua fork at `3c6ac095`](https://github.com/Spaceghost/nelua/commit/3c6ac0956149655597f67ecad17348a1ae6a1618),
GCC 12.2, Zig 0.17.0, the patched mob TinyCC 0.9.28rc, Bend 2.0.39
and FTLC 0.4.26. The FTLC archive is a separate x86-64 hybrid with
[its own measurement method](ftlc.md#coverage).

| Candidate | Revision |
| --- | --- |
| Path matching and tree traversal | `e4d7b85d412516ff68c9b4938cee50fbafa94c95` |
| Signals and masks | `4d1a0b2efe8490604fc0b1435cd029ae2c1a8bf8` |
| Socket lengths and batch calls | `99e8fd299d1ddf8f70f96c20b1fabdceffb9c526` |

## Gate

Every invocation exited with status zero. Entries are elapsed seconds. A zero exit for
libc-test means all failures matched its checked-in expectations.

| Candidate | x86-64 | libc-test | musl audit | AArch64 | ARMv7 | Shootouts |
| --- | ---: | ---: | ---: | ---: | ---: | ---: |
| Paths | 277 | 326 | 7 | 37 | 7 | 870 |
| Signals | 239 | 320 | 3 | 38 | 4 | 848 |
| Sockets | 234 | 355 | 2 | 38 | 6 | 846 |

```sh
make -j3 -k smoke-matrix dogfood-matrix host-matrix \
  host-bend-hello-zig host-bend-parallel-zig host-snapshot-matrix \
  sys-ops-check smoke-cosmo dogfood-cosmo lib-cosmo api-coverage \
  api-scanner-check host-exports-matrix wide-int-diff-matrix \
  pthread-standalone-matrix pthread-exit-standalone-matrix \
  multibyte-diff-matrix getopt-diff-zig getopt-long-diff-zig \
  purity-check strcmp-guard-gcc strcmp-guard-zig-musl \
  strcmp-guard-cosmo profile-shootout-check smoke-ftlc dogfood-ftlc
make JOBS=2 -k libc-test-gcc libc-test-zig \
  libc-test-standalone-gcc libc-test-standalone-zig
make -k shootout-matrix int-shootout-cosmo paths-shootout signal-shootout
```

The first candidate predates `signal-shootout`. The
[musl audit command](api-coverage.md#pinned-musl-api-comparison)
uses both the reference libc and libm archives. The [checked samples and
per-profile medians](../benchmarks/results/2026-12-31-bak/README.md) include
a separate 11-sample repeat of both new benchmarks.

The spawn `RESETIDS` namespace smoke was **skipped** because the guest
could not map user namespaces. The assertion, `perror` and `wordexp`
tests intentionally print diagnostics.

### Host profile and compiler compatibility

On `99e8fd2`, both generated-C snapshots matched all 1,821 global symbol
names and kinds in their corresponding host archives. The Bend worker
pool returned 65,536 with three worker lanes and six lane switches.

A separate clean clone of `99e8fd2` also ran with CI's pinned Nelua
`dabbd9ef`. In 176 seconds, the host matrix, both Bend consumers,
the generated-C snapshots and export comparisons, `sys-ops-check`,
`smoke-standalone-zig` and `smoke-freestanding-zig` all passed. This
compatibility run shared the Debian guest with part of the conformance
run. The shootouts followed both.

### Conformance

All runs used libc-test `63e36e934e8f2bedf645303a90b64098e2af6c8f`.
The hybrid GCC and Zig runs built 344 binaries each, with 28 and 32
expected failure entries respectively. Those entries include header
build failures. Both standalone compilers failed the same four dynamic
loading cases. `functional/tls_align_dlopen` returned a failure.
`functional/dlopen`, `functional/tls_init_dlopen` and
`regression/tls_get_new-dtv` crashed. Static Nelibc has no dynamic loader.
The [remaining API gaps](libc-test.md#current-results) are tracked separately.

### ARM targets

Cross-compiled programs ran under QEMU user emulation 7.2.22. Physical
ARM hardware was not tested. The ARMv7 hard-float subset ran the five
programs in `smoke-standalone-armv7-gcc`. The signal and socket revisions
ran 21 AArch64 targets. The path revision ran the same targets except for
`smoke-signal-api-aarch64-gcc`.

```bash
make -j3 -k AR=aarch64-linux-gnu-ar NM=aarch64-linux-gnu-nm \
  smoke-{startup,auxv,dirent,paths,fenv,freestanding,signal,signal-api}-aarch64-gcc \
  smoke-{pthread,threads,math-primitives,integer,dns-name,dns-packet}-aarch64-gcc \
  smoke-{socket,stdio-ext,tmpfile,uchar,quick-exit}-aarch64-gcc \
  memory-diff-aarch64-gcc diff-binary128-stdio-aarch64-gcc
make -j2 -k smoke-standalone-armv7-gcc
```

The AArch64 math comparison checked 50,283 input pairs against libm.
QEMU returned `ENOSYS` for `epoll_pwait2`, so the success path remained
untested there.

### Archive inventory

The FTLC reader passed all four of its tests. It found 162 exports in
the FTLC archive, including 145 of the 1,502 musl names. The standalone
and hybrid ELF archives were measured separately with `nm`.

Rechecking the same archives with the corrected scanner at `1e6bc4f`
removed one false positive from the local inventory. The parser had
mistaken a nested alignment attribute on `struct cmsghdr` for a function.
All 1,461 public declarations have standalone exports. The remaining
row is internal (`__execvpe`). The musl CSV was byte-for-byte unchanged.

### Nelua bootstrap

On December 31 the [runtime builder](../tools/build-nelua-runtime.sh)
linked the fork's Lua 5.4 interpreter to the standalone Zig archive from
`99e8fd2`. Running on this interpreter, Nelua rebuilt the archive in a
second clean checkout. The rebuilt static binary passed the standalone
smoke. Separate path, signal and socket consumers passed too. Both
archives had the same 1,832 unique global symbol names and kinds.

Linking a second interpreter with the rebuilt archive closed the loop.
Both interpreters had no undefined symbols, passed a temporary file
write, seek and read check, ran Nelua's version command and the purity
probe, and compiled `stdlib_int.nelua` and `glob.nelua` with GCC. After
`objcopy --strip-debug` the interpreter files were identical. Their
SHA-256 was `7fe2b1e02ccc16b61f0a01b77932f4e1e856d4fef7eebca1d683e6602bd47146`.

### Quickstart consumers

The [file search](quickstart.md#find-source-files-without-starting-a-shell)
counted 62 direct matches and 65 regular Nelua files in the tree.
The [signal example](quickstart.md#send-a-queued-signal-with-a-value)
printed `Received 42`. Both examples ran against the three standalone
x86-64 archives with a GCC consumer and the AArch64 GCC archive under
QEMU. GNU ld warned about missing `.note.GNU-stack` sections in TinyCC
objects. Both TinyCC examples also passed a January 2 recheck with
`-Wl,-z,noexecstack` and a read/write-only `GNU_STACK` segment.
