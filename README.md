<div align="center">

# nelibc

### A C library, rebuilt piece by piece in [Nelua](https://nelua.io)

Replace selected libc functions with Nelua implementations. Resolve the rest from
Cosmopolitan libc in the default build, without a GNU libc dependency.
You can also keep glibc, musl or [FTLC's bundled runtime](docs/ftlc.md).

[Quickstart](docs/quickstart.md) ·
[API coverage](docs/musl-1.2.5-api-coverage.csv) ·
[Roadmap](docs/core-roadmap.md) ·
[Contributing](#contributing)

**Experimental** · **Linux x86-64** · **AArch64 and ARMv7 subsets**

</div>

## Try it

Install [Nelua](https://nelua.io) and the
[Cosmopolitan toolchain](docs/cosmopolitan.md#build), then run:

```sh
git clone https://github.com/Spaceghost/nelibc.git
cd nelibc
make dogfood-cosmo
```

This builds the library, links a C program against it, runs the program, and
checks that Nelibc's symbols made it into the executable.

To link your own C program:

```sh
make lib-cosmo
x86_64-unknown-cosmo-cc -fno-builtin app.c build/libnelibc-cosmo.a -o app
```

`-fno-builtin` directs calls to the library symbols under evaluation. The
[quickstart](docs/quickstart.md) includes GCC, musl and TinyCC setups.
Already using FTLC on x86-64 Linux? Run `make dogfood-ftlc` with Nelua and
FTLC on your path. The [FTLC guide](docs/ftlc.md) shows how to link C and
Nelua programs against the same archive.

## What works today

| Area | Hybrid builds | Standalone |
| --- | --- | --- |
| Memory, strings, conversions | Broad Nelua implementation | Broad and growing |
| Math | Broad real and complex coverage | Broad; edge cases remain |
| Stdio | Host streams with selected Nelua routines | Buffered and unlocked I/O, stream extensions, wide I/O |
| Files and directories | Host globbing and tree walks | Wildcard expansion, directory traversal, descriptor I/O |
| Processes and threads | Host and Nelua mix | Linux startup, pthreads, C11 threads, queued signals, pseudo-terminals |
| Locale, wide chars, networking | Host and Nelua mix | C and UTF-8 conversions, DNS, hosts and service lookup |

The [host profile](docs/host-profile.md) runs the standalone x86-64 core over
callbacks for memory, the console, clocks and process exit. It schedules
threads as cooperative lanes on one hardware thread. The consumer checks
include the unmodified [Bend](https://github.com/bendlang/bend) 2 runtime
used by [Writ](https://github.com/Spaceghost/writ).

The [musl 1.2.5 inventory](docs/musl-1.2.5-api-coverage.csv) lists 1,502
function names. The [December 31 run](docs/integration-gate-20261231.md)
found 16 new standalone exports across four path functions and twelve
signal functions. See the [quickstart examples](docs/quickstart.md#find-source-files-without-starting-a-shell)
for matching files, walking directories and receiving a queued value.

| Profile | Direct exports | Linker wrappers |
| --- | ---: | ---: |
| Cosmopolitan | 420 | 0 |
| [FTLC on Linux x86-64](docs/ftlc.md#coverage) | 145 | 0 |
| GCC, Zig or TinyCC with glibc | 925 | 0 |
| Zig with static musl | 899 | 26 |
| Standalone GCC, Zig or TinyCC | 1,378 | 0 |

The FTLC count requires a matching Nelua export and compiler definition in
the same archive member. These counts describe name availability. See the
[coverage notes](docs/api-coverage.md) for host delegation and the 124
undeclared names, and [libc-test](docs/libc-test.md) for runtime results.
The ARM subsets have separate consumer checks.

## Build profiles

The default `make` target runs the Cosmopolitan hybrid smoke checks.
[Cosmopolitan profile](docs/cosmopolitan.md) documents symbol ownership and
ABI requirements. Zig, GCC, and TinyCC remain comparison profiles for
glibc, musl, standalone, and host builds. The FTLC targets run separately
and use FTLC's own headers, compiler and static linker.

```sh
make dogfood-matrix
make smoke-matrix
```

TinyCC is optional. See the [quickstart](docs/quickstart.md) for requirements
and profile-specific commands. The 2026-11-17 integration compiler is pinned
with an x87 argument fix; see [the compiler patch and reproducer](tools/toolchains/README.md).

## Static Linux ARM programs

The experimental [ARMv7-A subset](docs/linux-armv7.md) starts single-threaded
static executables with their initial TLS image. It provides byte and string
routines, integer conversion, DNS packet and IP address helpers, environment
lookup, a clock and basic descriptor and socket I/O.
Run `make smoke-standalone-armv7-gcc ARMV7_RUN=qemu-arm-static` with an armhf
cross compiler and Nelua installed.

AArch64 targets default to native GCC. To cross-build and run the standalone
startup, auxiliary vector, directory, signal, integer and DNS checks on a Linux host, use

```sh
make smoke-startup-aarch64-gcc smoke-auxv-aarch64-gcc \
  smoke-paths-aarch64-gcc smoke-signal-api-aarch64-gcc \
  smoke-integer-aarch64-gcc smoke-dns-name-aarch64-gcc smoke-dns-packet-aarch64-gcc \
  AARCH64_CC=aarch64-linux-gnu-gcc AR=aarch64-linux-gnu-ar \
  NM=aarch64-linux-gnu-nm AARCH64_RUN=qemu-aarch64-static
```

## Build Nelua's Lua runtime against standalone Nelibc

Use a separate [Spaceghost Nelua](https://github.com/Spaceghost/nelua)
source checkout for `NELUA_SRC`. This command replaces that checkout’s
`nelua-lua` executable. First build the x86-64 standalone archive with
`make lib-standalone-zig`.

```sh
tools/build-nelua-runtime.sh "$ZIG" "$ZIG_LIB_DIR" "$NELUA_SRC" . \
  build/libnelibc-standalone-zig.a "$NELUA_SRC/nelua-lua"
"$NELUA_SRC/nelua-lua" -e 'print(_VERSION)'
"$NELUA_SRC/nelua" --version
```

`ZIG_LIB_DIR` is the Zig distribution's `lib` directory. The script uses
its compiler and Linux UAPI headers and links the interpreter directly
against the standalone Nelibc archive. The runtime enables Lua's POSIX
facilities and statically registered modules. Loading shared libraries
through Lua is unavailable. Nelua still needs its `lib` and `lualib`
trees alongside the interpreter and a C compiler to build native programs.
The [December 31 bootstrap](docs/integration-gate-20261231.md#nelua-bootstrap)
used this interpreter to rebuild the standalone archive and link a second
interpreter.

## Project guide

| Guide | What it covers |
| --- | --- |
| [Quickstart](docs/quickstart.md) | Build and link a C program |
| [Full integration gate](docs/integration-gate-20261231.md) | Compiler versions, ARM checks, known failures, skipped checks and shootout results |
| [Path, signal and socket shootouts](benchmarks/results/2026-12-31-bak/README.md) | Globbing, file tree walks, queued signals and UDP batches on bak |
| [December 27 shootouts](benchmarks/results/2026-12-27-bak/README.md) | Standalone comparisons with both revisions, host timings and raw samples |
| [API inventory](docs/musl-1.2.5-api-coverage.csv) | Function and symbol coverage |
| [Coverage notes](docs/api-coverage.md) | How coverage is measured |
| [Core roadmap](docs/core-roadmap.md) | Priorities and missing core pieces |
| [libc-test](docs/libc-test.md) | musl libc-test as a conformance gate for the hybrid and standalone archives; what fails and why |
| [Implementation catalog](docs/implementation-catalog.md) | Implementations and consumer checks |

Refresh local per-profile coverage with `make api-coverage`.

## Contributing

Pick a small API slice, implement it in Nelua, expose its C ABI, and add a C
consumer check. Record any host delegation in the coverage tracker. The
[implementation catalog](docs/implementation-catalog.md) shows existing
patterns.

## License

MIT. See [third-party notices](THIRD_PARTY_NOTICES.md) for fdlibm-derived math
code.
