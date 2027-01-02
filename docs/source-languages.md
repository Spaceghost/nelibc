# Where the implementation lives

Nelibc implements a C library in [Nelua](https://github.com/Spaceghost/nelua).
Every file under [`src/`](../src/) is a Nelua module or a reviewed
assembly file. There are no handwritten C files, private headers or
embedded C function bodies in the runtime. The
[review register](../tools/native-sources.tsv) lists every assembly file.
Public headers contain declarations and macros. The source check rejects
inline C function bodies there too.

## Read the source check

`make source-check` reports the following inventory for the January 2
runtime migration. A zero is an explicit count, so it stays visible in
the JSON report and on the project page.

| Scope | Files | Physical lines |
| --- | ---: | ---: |
| Nelua under `src/` | 138 | 58,620 |
| Assembly under `src/` | 13 | 5,892 |
| C sources and private headers under `src/` | 0 | 0 |
| Public C headers under `include/` | 125 | 10,095 |

The assembly supplies processor instructions for startup, context switches,
system calls, floating-point operations and optimized memory routines.
For example, [the thread implementation](../src/thread.nelua) decides
when a detached thread can release its stack. [The x86-64 exit sequence](../src/sys/linux_x86_64.S)
releases it and exits without touching that stack again.

## Follow a call

| A C program calls | The Nelua implementation | What crosses the boundary |
| --- | --- | --- |
| `strtol` | [Integer conversion](../src/stdlib_int.nelua) | A pointer into the caller's string and a C `long` |
| `snprintf` | [Formatting](../src/stdio.nelua) and [floating-point fields](../src/long_double.nelua) | The compiler's variadic argument cursor |
| `popen` | [Process streams](../src/popen.nelua) and [spawn](../src/spawn_standalone.nelua) | Pipe descriptors, file actions and the child pid |
| `memchr` | [Memory search](../src/memory.nelua) | Some x86-64 paths use [vector instructions](../src/memory_x86_64.S) |

The Nelua compiler emits C during a build. A `cimport` gives Nelua a name
and a calling convention for a symbol. The symbol can come from another
Nelua module, the platform, the compiler or the host libc. Each build
profile selects which objects to link. The generated-C host snapshot
lets a consumer build without installing Nelua.

## What the inventory counts

Run `make source-check` to see file and physical line counts and exercise
the checks. For every file and its classification, run
`python3 -B tools/runtime_sources.py --json`.

- **Runtime** covers the complete `src/` tree across all architectures
  and profiles. A single executable uses a
  subset. Lines include comments and blank lines. These numbers say
  nothing about API coverage or how much time a program spends in a file.
- **Public headers** in `include/` describe the ABI a C compiler sees.
  Macros such as `CPU_COUNT_S`, `CMSG_NXTHDR` and `IN6_IS_ADDR_LOOPBACK`
  call [bitset](../src/bitsets.nelua), [control message](../src/cmsg.nelua)
  and [address](../src/inet_globals.nelua) helpers in the standalone archive.
  Use the headers and archive from the same checkout.
- **Consumers** in `tools/`, `examples/` and `benchmarks/` exercise C
  calling conventions, compare results and measure performance. The four
  [examples](../examples) are written in Nelua. Each compiler consumes
  the generated files under `build/examples/` with its own headers and
  link settings. The [comparison program](../benchmarks/comparison/consumer.nelua)
  uses the same scheme under `build/comparison/`. The checked timing
  programs share [a Nelua clock and checksum helper](../tools/profile_bench.nelua).
  Look in `build/callers/` for the generated inputs. A musl reference and
  a standalone build can select different cases. The
  [auxiliary vector](../tools/auxv_linux.h) and [AArch64 TLS](../tools/thread_linux_aarch64.h)
  declarations are private to those callers. Build
  tools, benchmark reports and compiler output are outside the runtime
  counts.

## Check the caller interface

`make standalone-headers-check` parses each header separately in C11 and
C++17 modes with `NELIBC_STANDALONE` defined. This catches missing types,
reserved words and conflicting declarations when a header comes first.
It checks syntax only. Test the specific functions a caller links against
when checking ABI compatibility. The regular smoke matrix runs the C11
half and exercises C callers without requiring a C++ compiler.

## Reviewing changes

Write library behavior in Nelua. When assembly changes, inspect its
callers and update the reviewed SHA-256 in the register
with `sha256sum path/to/file`. Remove the entry when the file goes away.
A register entry cannot authorize a C file in `src/`.

The smoke matrix and Fedora CI run this check. It scans the working tree
including untracked files under `src/` and `include/`. It rejects C inputs
and direct C emission under `examples/` and `benchmarks/`. It checks tracked
artifact names and looks for direct C emission, foreign compiler directives,
unreviewed ABI annotations and C source injection in Make recipes.
It recognizes literal system includes and the two modules that construct
families of ABI names for credentials and complex arithmetic.

This is a source review aid. It cannot prove what arbitrary metaprogramming,
external headers or a compiler will emit. The link, symbol and behavior
tests cover those boundaries separately.
