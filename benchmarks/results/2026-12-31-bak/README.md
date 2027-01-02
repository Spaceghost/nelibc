# Path, signal and socket timings on bak, December 31, 2026 UTC

These are measurements of `99e8fd2` on an Intel Core i5-10400 in the
`nelibc-writ` guest. The [integration report](../../../docs/integration-gate-20261231.md)
lists compilers and checks. [The runner](../../../tools/profile_shootout.py)
pinned the consumers to CPU 0, reversed the order on alternate samples and
checked iteration counts and checksums. The machine was shared. No other
Nelibc build or test ran during these measurements.

Each path and signal cell is a median in **nanoseconds per operation across 11 samples**.
GCC compiled the standalone GCC and glibc consumers. Zig cc compiled the
standalone Zig, standalone TinyCC and static musl consumers. All used
`-O2 -fno-builtin`.

## Directory operations

[Raw path samples](paths-11.csv) include result disposal. The
[fixture](https://github.com/Spaceghost/nelibc/blob/99e8fd299d1ddf8f70f96c20b1fabdceffb9c526/tools/paths_bench.c) creates eight directories with
eight C files and two headers each. Nested globbing returns 64 names.
The tree walk checks all 80 files and nine directories, including the root.

| Operation | GCC standalone | Zig standalone | TinyCC standalone | GCC/glibc | Zig/musl |
| --- | ---: | ---: | ---: | ---: | ---: |
| Literal lookup | 810.29 | 801.69 | 985.73 | 819.93 | 787.91 |
| Single directory glob | 5,366.25 | 5,685.96 | 7,910.88 | 5,169.46 | 4,807.85 |
| Nested glob | 48,659.43 | 50,771.11 | 71,916.69 | 49,740.53 | 45,584.60 |
| Nested glob without sorting | 44,265.01 | 46,054.32 | 56,657.39 | 47,263.45 | 41,646.36 |
| Physical `nftw`, one descriptor | 107,837.82 | 108,295.13 | 118,416.70 | 103,762.00 | — |
| Physical `nftw`, eight descriptors | 107,930.96 | 106,846.21 | 118,131.26 | 112,160.73 | 110,363.91 |

Zig's bundled musl skipped nested files with a descriptor limit of one
in the reference check. That case is excluded from its timings. The
eight-descriptor case checked the full count in all five profiles.

## Signals

[Raw signal samples](signals-11.csv) come from
[one consumer](https://github.com/Spaceghost/nelibc/blob/99e8fd299d1ddf8f70f96c20b1fabdceffb9c526/tools/signal_bench.c). The round trip blocks
`SIGRTMAX`, queues an integer to the same process and checks the
payload, sender, signal and `SI_QUEUE` in a zero-timeout `sigtimedwait`.
It measures synchronous receipt without handler dispatch.

| Operation | GCC standalone | Zig standalone | TinyCC standalone | GCC/glibc | Zig/musl |
| --- | ---: | ---: | ---: | ---: | ---: |
| Empty a set and check it | 2.58 | 2.96 | 11.71 | 2.77 | 2.02 |
| Union and membership | 4.53 | 3.44 | 16.63 | 3.24 | 2.48 |
| Query mask and check membership | 129.03 | 126.44 | 137.35 | 121.15 | 121.91 |
| Queue and wait | 804.01 | 805.74 | 824.84 | 789.51 | 1,047.04 |

### Clearing unused words

A [separate 13-sample experiment](signal-unroll.csv) compared two
implementations during development. Each cleared the full public mask.
The `-loop` binaries used a runtime loop for words 1 through 15.
The other binaries expanded those stores at Nelua compile time, as in
`4d1a0b2`. The same CPU, compiler versions and consumer were used.
These figures compare development builds of the same feature.

| Standalone profile | Clear and check, loop → expanded (ns) | Union and membership, loop → expanded (ns) | Change in `unistd` object text |
| --- | ---: | ---: | ---: |
| GCC | 9.98 → 2.50 | 8.93 → 4.58 | +632 bytes |
| Zig | 3.04 → 3.05 | 3.52 → 3.44 | 0 bytes |
| TinyCC | 24.77 → 11.61 | 31.80 → 16.64 | +131 bytes |

GCC emitted eight vector stores for `sigemptyset` after expansion.
Zig already emitted vector stores. The optimization mainly affected the
short operations. Queue and wait times changed by less than 2 ns per
round trip in each profile.

## UDP batches

The [loopback consumer](https://github.com/Spaceghost/nelibc/blob/99e8fd299d1ddf8f70f96c20b1fabdceffb9c526/tools/socket_batch_bench.c) sends and
receives 64-byte datagrams. GCC compiled every consumer at `-O2 -fno-builtin`.
The [runner](../../../tools/socket_batch_shootout.py) warmed each case
and shuffled all 21 cases in each of 31 rounds on CPU 0. The table gives
median **nanoseconds per datagram** across at least 8,192 datagrams per
observation. The arrows compare `4d1a0b2` (the `-before` rows) to `99e8fd2`
after the socket length and padding changes.

| Runtime | Batch of 1 | Batch of 8 | Batch of 32 |
| --- | ---: | ---: | ---: |
| GCC standalone | 1,688.74 → 1,666.89 | 1,268.84 → 1,268.68 | 1,234.98 → 1,236.28 |
| Zig standalone | 1,630.96 → 1,646.49 | 1,276.46 → 1,274.65 | 1,226.88 → 1,241.72 |
| TinyCC standalone | 1,653.76 → 1,660.28 | 1,270.43 → 1,281.12 | 1,244.95 → 1,234.99 |
| GCC/glibc | 1,540.93 | 1,268.44 | 1,235.20 |

The [interquartile ranges](socket-medians.csv) overlap for every pair
of standalone revisions. The [651 observations](socket-batches.csv)
give no clear speed advantage to either revision.

## Other profiles

The [matrix summaries](matrix/) preserve the per-profile output from
`make shootout-matrix`. The [Cosmopolitan integer results](int-shootout-cosmo.csv)
come from `make int-shootout-cosmo`. Those suites have their own case and
sampling conventions.

## Reproduce the checked samples

With the toolchains from the integration report configured, run

```sh
make paths-shootout signal-shootout
for suite in paths signals; do
  case "$suite" in
    paths) binary=build/checks/paths_bench ;;
    signals) binary=build/checks/signal_bench ;;
  esac
  python3 tools/profile_shootout.py --cpu 0 --samples 11 --out "build/$suite-11.csv" \
    host-gcc="$binary-host-gcc" host-musl="$binary-host-musl" \
    standalone-gcc="$binary-standalone-gcc" standalone-zig="$binary-standalone-zig" \
    standalone-tcc="$binary-standalone-tcc"
done
```

For the UDP comparison, put the standalone archives from `4d1a0b2` and
`99e8fd2` in two built checkouts named `signals` and `sockets` under the
same directory. Run this from that directory in Bash.

```bash
gcc -O2 -fno-builtin sockets/tools/socket_batch_bench.c -o udp-glibc
bins=(glibc=./udp-glibc)
for tree in signals sockets; do
  suffix=
  if [ "$tree" = signals ]; then suffix=-before; fi
  for cc in gcc zig tcc; do
    bin="udp-$cc$suffix"
    gcc -O2 -fno-builtin -DNELIBC_STANDALONE -ffreestanding -fno-stack-protector \
      -fno-pie -nostdlib -static -no-pie -Wl,-e,_start -I"$tree/include" \
      "$tree/tools/socket_batch_bench.c" "$tree/build/libnelibc-standalone-$cc.a" -o "$bin"
    bins+=("$cc$suffix=./$bin")
  done
done
python3 sockets/tools/socket_batch_shootout.py --cpu 0 --rounds 31 \
  socket-batches.csv "${bins[@]}" >socket-medians.csv
```
