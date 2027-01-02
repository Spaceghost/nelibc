<div align="center">

# Nelibc

**A C library written in [Nelua](https://github.com/Spaceghost/nelua).**

[![Nelibc CI](https://github.com/Spaceghost/nelibc/actions/workflows/host.yml/badge.svg?branch=main)](https://github.com/Spaceghost/nelibc/actions/workflows/host.yml)
[![License: MIT](https://img.shields.io/badge/license-MIT-2364d2)](LICENSE)

[Try it](#try-it) · [Choose a build](#choose-a-build) · [Source languages](docs/source-languages.md) · [Coverage](#coverage) · [Benchmarks](#benchmarks) · [Project site ↗](https://nelua.tech/nelibc/)

</div>

Keep your C source and change what it links to. Try Nelibc's
[`strtol`](src/stdlib_int.nelua#L163) while glibc still handles process startup.
Or build a static Linux executable with Nelibc's own startup code, allocator,
threads and I/O.

The runtime in [`src/`](src/) consists of Nelua and reviewed assembly.
Nelua generates C at build time. C callers use the public headers in
[`include/`](include/). Run `make source-check` to verify a checkout or
[follow a call into the library](docs/source-languages.md).

> [!NOTE]
> **Experimental.** Linux x86-64 has the widest coverage. AArch64 and ARMv7
> support smaller sets of features. Standalone programs cannot load shared
> libraries at runtime.

## Try it

On **Linux x86-64 with glibc**, install [Spaceghost's Nelua fork](https://github.com/Spaceghost/nelua),
GCC, GNU Make, binutils and Git. Put `nelua` on your `PATH`.

```sh
git clone https://github.com/Spaceghost/nelibc.git
cd nelibc
make dogfood-gcc
```

This builds the archive and [a Nelua caller](examples/incremental.nelua).
GCC compiles the generated C against the public headers. The target runs
the program and checks the symbols in the executable. Look for
`nelua-libc:42 -> 42` in the output.

### Trace one C call into Nelua

Save this as `parse.c` in the repository root.

```c
#include <stdio.h>
#include <stdlib.h>

int main(void) {
    char *unit;
    long value = strtol("42ms", &unit, 10);
    printf("%ld %s\n", value, unit);
    return 0;
}
```

Link it against the archive you just built, then inspect the executable.

```sh
gcc -O2 -fno-builtin parse.c build/libnelibc-gcc.a -o build/parse
./build/parse
nm --defined-only build/parse | grep ' T strtol$'
```

The program prints **`42 ms`**. The second line ends in **`T strtol`**, which
means the executable contains the function's code. The linker found Nelibc's
definition in the archive before searching glibc. `-fno-builtin` keeps the
compiler from substituting its own implementation.

[See the Nelua implementation](src/stdlib_int.nelua#L163) ·
[More C examples](docs/quickstart.md#build-and-run-a-real-c-consumer)

## Choose a build

| I want to… | Run | What supplies the rest |
| --- | --- | --- |
| Try the **default** build | `make dogfood-cosmo` | [Cosmopolitan](docs/cosmopolitan.md#build) |
| Keep my Linux toolchain | `make dogfood-gcc` or `make dogfood-zig` | glibc |
| Link a static musl application | `make dogfood-zig-musl` | [Zig's musl and linker wrappers](docs/api-coverage.md) |
| Use FTLC's compiler and linker | `make dogfood-ftlc` | [FTLC's bundled runtime](docs/ftlc.md) |
| Build without a second libc | `make smoke-standalone-gcc` | [Nelibc and Linux](docs/quickstart.md#find-source-files-without-starting-a-shell) |
| Supply my own operating system services | `make host-smoke-zig` | [Host callbacks](docs/host-profile.md#contract) |

The first four rows are **hybrid** builds. Each pairs a Nelibc archive with
a specific runtime. Use the headers and link flags for that pairing.

<details>
<summary><strong>Cosmopolitan</strong> · Link your own C program</summary>

Plain `make` runs the Cosmopolitan smoke checks. Install the
[Cosmopolitan compiler wrapper](docs/cosmopolitan.md#build) and use its
headers. Leave `-Iinclude` out of this command.

```sh
make lib-cosmo
x86_64-unknown-cosmo-cc -fno-builtin parse.c build/libnelibc-cosmo.a -o build/parse-cosmo
./build/parse-cosmo
```

</details>

<details>
<summary><strong>Standalone</strong> · Build the same program as a static Linux executable</summary>

Use Nelibc's headers, startup code and archive together.

```sh
make lib-standalone-gcc
gcc -O2 -DNELIBC_STANDALONE -Iinclude -ffreestanding -fno-builtin \
  -fno-stack-protector -fno-pie -nostdlib -static -no-pie -Wl,-e,_start \
  parse.c build/libnelibc-standalone-gcc.a -o build/parse-static
./build/parse-static
```

The output is still `42 ms`. This executable starts without glibc or a dynamic loader.

</details>

<details>
<summary><strong>TinyCC and FTLC</strong> · Check compiler requirements</summary>

- **TinyCC** needs the [patched mob build](tools/toolchains/README.md),
  its matching `libtcc1.a` and Zig for final linking. Debian 12's packaged
  TinyCC 0.9.27 lacks required features. Run `make dogfood-tcc`.
- **FTLC** uses its own headers and static linker. FTLC 0.4.26 defaults to
  Haswell. See [CPU targets and link commands](docs/ftlc.md) for older systems.

</details>

<details>
<summary><strong>AArch64 and ARMv7</strong> · Cross-compile and run under QEMU</summary>

AArch64 defaults to native GCC. On a Linux cross-build host with the
AArch64 GNU toolchain and QEMU user emulation, run

```sh
make smoke-startup-aarch64-gcc smoke-auxv-aarch64-gcc \
  smoke-paths-aarch64-gcc smoke-signal-api-aarch64-gcc \
  smoke-integer-aarch64-gcc smoke-dns-name-aarch64-gcc smoke-dns-packet-aarch64-gcc \
  AARCH64_CC=aarch64-linux-gnu-gcc AR=aarch64-linux-gnu-ar \
  NM=aarch64-linux-gnu-nm AARCH64_RUN=qemu-aarch64-static
```

The [ARMv7-A hard-float subset](docs/linux-armv7.md) starts single-threaded
static programs with initial TLS, basic file and socket I/O, strings,
integer parsing and DNS packet helpers. With an armhf cross compiler, run

```sh
make smoke-standalone-armv7-gcc ARMV7_RUN=qemu-arm-static
```

</details>

## What can I build?

| Task | Start here |
| --- | --- |
| Search a source tree without a shell | [Match names with `glob` and visit files with `nftw`](docs/quickstart.md#find-source-files-without-starting-a-shell) |
| Show a warning in the user's language | [Run the same program with and without a message catalog](docs/quickstart.md#print-a-message-in-another-language) · [Nelua source](examples/report.nelua) |
| Print a price and translate the label | [Build a receipt in English and German](docs/quickstart.md#print-a-receipt-in-two-languages) · [Nelua source](examples/receipt.nelua) |
| Start a child process and receive a signal payload | [Launch with `posix_spawnp`](docs/quickstart.md#start-a-child-with-posix_spawnp) · [Send and receive a queued value](docs/quickstart.md#send-a-queued-signal-with-a-value) |
| Write a network client | [Resolve a hostname](docs/quickstart.md#resolve-a-hostname-with-standalone-nelibc) · [Parse a DNS reply](docs/quickstart.md#read-an-existing-dns-reply) |
| Run a threaded runtime on your own kernel | [Provide memory, clock and console callbacks](docs/host-profile.md) · [Inspect the C interface](include/nelibc_host.h) |

The host profile runs cooperative threads on a single hardware thread.
Use [the host checks](docs/host-profile.md#build-and-check) to test the
callback interface and rebuild the generated C snapshot with GCC and Zig.

<details>
<summary><strong>Bootstrap Nelua</strong> · Rebuild Nelibc with a compiler running on Nelibc</summary>

The [January 2 bootstrap](docs/integration-gate-20270102.md#nelua-bootstrap)
linked Nelua's Lua interpreter against standalone Nelibc, used that interpreter
to rebuild the archive, then linked a second interpreter. The two interpreter
files were byte-identical after stripping debug information.

Use a **separate [Nelua checkout](https://github.com/Spaceghost/nelua)**.
The script replaces its `nelua-lua` executable. Set `NELUA_SRC` to that checkout,
`ZIG` to the Zig executable and `ZIG_LIB_DIR` to the Zig distribution's `lib` directory.

```sh
make lib-standalone-zig
tools/build-nelua-runtime.sh "$ZIG" "$ZIG_LIB_DIR" "$NELUA_SRC" . \
  build/libnelibc-standalone-zig.a "$NELUA_SRC/nelua-lua"
"$NELUA_SRC/nelua-lua" -e 'print(_VERSION)'
"$NELUA_SRC/nelua" --version
```

Keep the fork's `lib` and `lualib` trees and a C compiler available. This
interpreter supports statically registered modules and Lua's POSIX facilities.

</details>

## Coverage

**Linux x86-64 on bak · [January 2, 2027](docs/integration-gate-20270102-locales.md)** · [Explore the functions](https://nelua.tech/nelibc/#coverage)

| Standalone check | Result | What it measures |
| --- | ---: | --- |
| [Function names](docs/musl-1.2.5-api-coverage.csv) | **1,396 / 1,502** | Symbols from the musl 1.2.5 reference inventory |
| [Runtime tests](docs/libc-test.md#current-results) | **339 / 343** | Functional, regression and math cases with each of GCC and Zig |
| [Header probes](docs/libc-test.md#current-results) | **74 / 78** GCC · **73 / 78** Zig | Whether programs using each API compile |
| Public headers | **110 / 110** | Whether GCC and Zig accept each header in isolation |

The four remaining runtime cases require dynamic loading. On Fedora, one
additional test expects a nonzero file count on a Btrfs mount that reports
zero. See the [two machines and the ARM checks under QEMU](docs/integration-gate-20270102-locales.md).

<details>
<summary><strong>Compare builds</strong> · Which function names does Nelibc supply?</summary>

| Profile | Direct exports | Linker wrappers | Total of 1,502 |
| --- | ---: | ---: | ---: |
| Standalone GCC, Zig or TinyCC | 1,396 | 0 | 1,396 |
| GCC, Zig or TinyCC with glibc | 925 | 0 | 925 |
| Zig with static musl | 899 | 26 | 925 |
| Cosmopolitan | 420 | 0 | 420 |
| [FTLC](docs/ftlc.md#coverage) | 145 | 0 | 145 |

A hybrid program can also call functions supplied by its runtime. FTLC's
archive reader matches Nelua exports to compiler definitions in the same
archive member. [How we count functions](docs/api-coverage.md)

</details>

## Benchmarks

How much work does `snprintf` do when only part of the output fits?
On the standalone GCC build, formatting `request 007` fell from **110.92
to 51.15 ns** per call. Padding `ok` to 1,024 bytes in an eight-byte
buffer fell from **1,899.22 to 29.53 ns**. The formatter writes the
spaces that fit and counts the rest.

These are medians from 15 alternating samples per revision on CPU 0
of the Intel Core i5-10400 in `nelibc-writ` on bak, January 2, 2027.
[See the chart](https://nelua.tech/nelibc/#formatting)
· [Raw samples and reproduction](benchmarks/results/2027-01-02-bak/README.md)
· [Compare runtime pairs](https://nelua.tech/nelibc/#performance)
· [libcBench by CPU](https://nelua.tech/nelibc/performance/)

<details>
<summary>Directory traversal and sorting on December 31</summary>

How much does sorting cost when matching files? The [directory fixture](https://github.com/Spaceghost/nelibc/blob/99e8fd299d1ddf8f70f96c20b1fabdceffb9c526/tools/paths_bench.c)
returns 64 C filenames across eight directories. Skipping the sort saves work
if your program can process the results in any order.

| Nested `glob` | Nelibc standalone · GCC | glibc · GCC | musl · Zig |
| --- | ---: | ---: | ---: |
| Sorted | 48.66 µs | 49.74 µs | 45.58 µs |
| Unsorted | 44.27 µs | 47.26 µs | 41.65 µs |

Median per operation, including cleanup, across 11 samples on CPU 0 of an
Intel Core i5-10400 in the `nelibc-writ` guest on bak, December 31, 2026.
[Raw samples and reproduction](benchmarks/results/2026-12-31-bak/README.md#directory-operations)
· [Signals and UDP](benchmarks/results/2026-12-31-bak/README.md#signals)
· [Earlier compiler comparisons](benchmarks/results/2026-12-27-bak/README.md)

</details>

## Contributing

1. Pick a function from the [roadmap](docs/core-roadmap.md) or [API inventory](docs/api-coverage.md).
2. Follow the [implementation catalog](docs/implementation-catalog.md) to expose a Nelua function through the C ABI. Record any delegation to the host.
3. Add a Nelua caller that checks the result through the public headers. Follow the [build and test guide](AGENTS.md) for the full gate.

For a focused check, run `make sys-ops-check api-scanner-check`. With all
required toolchains installed, `make dogfood-matrix` links the example with four archives,
`make smoke-matrix` exercises the profiles and `make api-coverage` refreshes
the local inventory.

[MIT license](LICENSE) · [Third-party notices](THIRD_PARTY_NOTICES.md)
