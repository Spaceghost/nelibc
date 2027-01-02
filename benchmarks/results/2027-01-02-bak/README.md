# Formatting, catalogs, paths and signals on bak, January 2, 2027 UTC

We measured [Nelibc `6138a50`](https://github.com/Spaceghost/nelibc/commit/6138a501110859166af571f349f3aa043da7944b)
on logical CPU 0 of an Intel Core i5-10400 in the Debian 12
`nelibc-writ` guest on bak. Each cell is the **median nanoseconds per
operation** across alternating samples, including the indicated checks.
The machine was shared. See the [integration run](../../../docs/integration-gate-20270102.md)
for the toolchains, other tests and limitations.

## Formatting before and after

[Raw samples](format-15.csv) · [Interactive chart](https://nelua.tech/nelibc/#formatting)
· [C consumer](https://github.com/Spaceghost/nelibc/blob/6138a501110859166af571f349f3aa043da7944b/tools/diagnostics_bench.c)

GCC 12.2 compiled the same caller for both archive revisions. The
column headings identify the standalone archive compiler. The values
show [`99e8fd2`](https://github.com/Spaceghost/nelibc/commit/99e8fd299d1ddf8f70f96c20b1fabdceffb9c526)
→ `6138a50`. The two reference columns use GCC with glibc and Zig cc
with its bundled musl. Each combination ran 15 times.

| Operation | GCC standalone | Zig standalone | TinyCC standalone | GCC/glibc | Zig/musl |
| --- | ---: | ---: | ---: | ---: | ---: |
| Short message | 110.92 → 51.15 | 129.39 → 56.34 | 329.37 → 175.95 | 64.17 | 101.27 |
| Truncated padding | 1,899.22 → 29.53 | 2,332.28 → 32.33 | 5,110.86 → 111.78 | 2,378.25 | 101.16 |

A short message formats `7` as `request 007` in an 80-byte buffer. The
caller checks all 11 bytes and the terminator. The other case
right-aligns `ok` in a field 1,024 bytes wide with an eight-byte output
buffer. It checks seven spaces, a terminator and a return value of 1,024.

For the GCC standalone archive, the short-message median fell by
54% and the truncated field took about 1/64 of its earlier time.
The slowest new sample was below the fastest old sample for each
case on that archive.

The new formatter initializes only the stream fields needed for a
bounded destination. It fills the part of a padded field that fits
and counts the rest. The timing change includes all differences
between revisions. These cases exercise short integer output and heavy
truncation. Other formats and buffer sizes can have different costs.

## Diagnostics

[Raw samples](diagnostics-13.csv) · [C consumer](https://github.com/Spaceghost/nelibc/blob/6138a501110859166af571f349f3aa043da7944b/tools/diagnostics_bench.c)

| Operation | GCC standalone | Zig standalone | TinyCC standalone | GCC/glibc | Zig/musl |
| --- | ---: | ---: | ---: | ---: | ---: |
| Read log mask | 1.97 | 2.11 | 4.30 | 10.80 | 5.48 |
| Filtered debug record | 5.02 | 5.18 | 12.76 | 17.73 | 4.27 |
| Short message | 50.15 | 56.99 | 177.86 | 64.56 | 97.63 |
| Truncated padding | 29.44 | 32.11 | 110.56 | 2,388.92 | 100.25 |
| Message with `%m` | 120.60 | 120.84 | 352.03 | 151.58 | 185.18 |

The 13-sample run includes the priority mask query and a filtered debug
record. The debug call checks that a masked message never evaluates the
format's `%n` conversion. Neither case sends a message to a daemon.
The `%m` case formats the caller's `EINVAL` and checks the resulting
bytes. The two formatting rows here use a different link setup from
the comparison above. For this and the remaining tables GCC built the
GCC/glibc and GCC standalone consumers. Zig cc built the other consumers.
The standalone executables link the whole archive.

## Message catalogs

[Raw samples](catalog-13.csv) · [C consumer](https://github.com/Spaceghost/nelibc/blob/6138a501110859166af571f349f3aa043da7944b/tools/catalog_bench.c)
· [Catalog source](../../../tools/catalog_messages.msg)

| Operation | GCC standalone | Zig standalone | TinyCC standalone | GCC/glibc |
| --- | ---: | ---: | ---: | ---: |
| Message in the first slot | 10.27 | 9.81 | 17.23 | 9.91 |
| Message after a collision | 11.14 | 7.75 | 21.04 | 11.52 |
| Missing message | 10.87 | 5.69 | 17.18 | 10.04 |

Each of 13 samples looks up each message 500,000 times in an already
open GNU catalog. The two hits check the returned text. The miss checks
that the program receives its own fallback pointer. The timings exclude
reading the file and closing the catalog. Only glibc was used as a
reference for this format.

## Directory operations

[Raw samples](paths-11.csv) · [C consumer](https://github.com/Spaceghost/nelibc/blob/6138a501110859166af571f349f3aa043da7944b/tools/paths_bench.c)

| Operation | GCC standalone | Zig standalone | TinyCC standalone | GCC/glibc | Zig/musl |
| --- | ---: | ---: | ---: | ---: | ---: |
| Literal name | 808.60 | 787.29 | 982.70 | 806.80 | 783.16 |
| Single directory glob | 5,321.23 | 5,617.58 | 8,161.39 | 5,158.18 | 4,835.75 |
| Nested glob | 48,051.37 | 50,011.37 | 71,434.84 | 49,079.19 | 45,139.20 |
| Nested glob without sorting | 43,794.91 | 45,662.25 | 55,952.31 | 46,781.30 | 41,392.78 |
| Physical `nftw`, one descriptor | 107,745.22 | 109,188.94 | 117,496.74 | 104,255.49 | — |
| Physical `nftw`, eight descriptors | 107,341.12 | 106,657.70 | 117,211.93 | 111,631.46 | 110,299.74 |

The fixture contains eight directories with eight C files and two headers
each. Each of 11 samples checks counts and disposes of the results.
A nested glob returns 64 names. A physical tree walk checks 80 files and
nine directories. The one-descriptor walk is excluded for Zig's musl
reference after the [earlier incomplete traversal](../2026-12-31-bak/README.md#directory-operations).

## Signals

[Raw samples](signals-11.csv) · [C consumer](https://github.com/Spaceghost/nelibc/blob/6138a501110859166af571f349f3aa043da7944b/tools/signal_bench.c)

| Operation | GCC standalone | Zig standalone | TinyCC standalone | GCC/glibc | Zig/musl |
| --- | ---: | ---: | ---: | ---: | ---: |
| Empty and check a signal set | 2.49 | 3.00 | 11.47 | 2.70 | 2.01 |
| Union and membership | 4.41 | 3.43 | 15.94 | 3.19 | 2.45 |
| Read the mask and check membership | 128.37 | 127.81 | 137.92 | 120.81 | 124.34 |
| Queue and wait | 810.35 | 811.92 | 829.91 | 762.71 | 1,059.63 |

The 11-sample run measures signal set operations and synchronous delivery.
The sender queues a value to itself with `SIGRTMAX` blocked. The waiter
checks the signal, sender PID, payload and `SI_QUEUE` on each iteration.
The round trip includes both system calls.

## Reproduction

Start with a checkout for each revision. Use identical compiler versions,
set `NELUA`, `ZIG`, `TCC` and `TCC_LIBTCC1` as in the
[quickstart](../../../docs/quickstart.md), and build the three archives
in each checkout. Use an available logical CPU throughout.

```sh
make lib-standalone-gcc lib-standalone-zig lib-standalone-tcc
```

For the comparison, set `BEFORE` to the earlier checkout and run the
following in Bash at `6138a50`. The runner reverses executable order
every other sample and rejects changes in checksums or iteration counts.

```bash
set -e
flags=(-O2 -fno-builtin -DNELIBC_FORMAT_ONLY)
static=(-Iinclude -DNELIBC_STANDALONE -ffreestanding -fno-stack-protector
  -fno-pie -nostdlib -static -no-pie -Wl,-e,_start,-z,noexecstack)
gcc "${flags[@]}" tools/diagnostics_bench.c -o build/format-glibc
"$ZIG" cc -mcpu=x86_64 -target x86_64-linux-musl -static "${flags[@]}" \
  -fno-sanitize=all tools/diagnostics_bench.c -o build/format-musl
bins=(host-gcc=build/format-glibc host-musl=build/format-musl)
for cc in gcc zig tcc; do
  for revision in before after; do
    lib="build/libnelibc-standalone-$cc.a"
    if [ "$revision" = before ]; then lib="$BEFORE/$lib"; fi
    exe="build/format-$revision-$cc"
    gcc "${flags[@]}" "${static[@]}" tools/diagnostics_bench.c "$lib" -o "$exe"
    test -z "$(nm -u "$exe")"
    bins+=("$revision-$cc=$exe")
  done
done
python3 tools/profile_shootout.py --cpu 0 --samples 15 \
  --out build/format-15.csv "${bins[@]}"
```

For the individual operations use the binaries made by the Makefile and
set the desired sample count explicitly.

```bash
make paths-shootout signal-shootout diagnostics-shootout catalog-shootout
function repeat_profile_benchmark() {
  local name=$1 samples=$2 output=$3 profile
  shift 3
  local programs=()
  for profile in "$@"; do
    programs+=("$profile=build/checks/${name}_bench-$profile")
  done
  python3 tools/profile_shootout.py --cpu 0 --samples "$samples" \
    --out "build/$output" "${programs[@]}"
}
sa=(standalone-gcc standalone-zig standalone-tcc)
repeat_profile_benchmark paths 11 paths-11.csv host-gcc host-musl "${sa[@]}"
repeat_profile_benchmark signal 11 signals-11.csv host-gcc host-musl "${sa[@]}"
repeat_profile_benchmark diagnostics 13 diagnostics-13.csv host-gcc host-musl "${sa[@]}"
export NELIBC_CATALOG=build/checks/messages.cat
repeat_profile_benchmark catalog 13 catalog-13.csv host-gcc "${sa[@]}"
```
