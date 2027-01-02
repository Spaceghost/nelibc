# Formatting prices on two x86-64 machines

These are measurements of [`a6051ad`](https://github.com/Spaceghost/nelibc/commit/a6051adbff5d3f98466cab26d5cd50c846516596).
Each cell is the median **nanoseconds per checked call** from 15 samples.
Compare columns within a row. The two machines have different CPUs, compilers,
host libraries and background loads.

| Machine | C locale operation | Host glibc | Standalone GCC | Standalone Zig | Standalone TinyCC |
| --- | --- | ---: | ---: | ---: | ---: |
| Fedora | One amount | 317.22 | 92.25 | 116.21 | 449.48 |
| Fedora | Two amounts | 448.03 | 158.31 | 202.70 | 739.48 |
| Fedora | Padded field | 248.53 | 102.55 | 122.37 | 463.92 |
| bak | One amount | 289.09 | 89.25 | 100.86 | 401.88 |
| bak | Two amounts | 406.76 | 157.37 | 171.91 | 665.86 |
| bak | Padded field | 228.26 | 93.07 | 104.75 | 411.44 |

- [Fedora samples](monetary-fedora.csv) · Fedora 44 guest on an i7-9700K,
  CPU 4, GCC 16.2.1, glibc 2.43.
- [bak samples](monetary-bak.csv) · Debian 12 guest on an i5-10400,
  CPU 0, GCC 12.2.0, glibc 2.36.

GCC compiled the [consumer](https://github.com/Spaceghost/nelibc/blob/a6051adbff5d3f98466cab26d5cd50c846516596/tools/monetary_bench.c) for all four
builds. The archive labels identify the compiler used to build Nelibc.
The other compilers were Zig 0.17.0 and patched TinyCC 0.9.28rc. Both
machines used [Spaceghost's Nelua](https://github.com/Spaceghost/nelua/commit/3c6ac0956149655597f67ecad17348a1ae6a1618).
The [driver](../../../tools/profile_shootout.py) reverses program order
every second sample and checks the case names, call counts and checksums.

`money-amount` alternates 1234.50 and −123.25 with `%n`.
`money-receipt` uses one `strfmon_l` call to print two amounts, including
a negative in parentheses and a rounded integer. The locale handle is
created before timing. `money-padding` fills the left side with zeros
and reserves room for a sign. Each loop checks the result length and
the bytes through the terminating NUL. The times exclude translation
catalog lookup and terminal output. The German [example](../../../docs/quickstart.md#print-a-receipt-in-two-languages)
is a separate functional check.

## Repeat on an available CPU

Set the compilers as described in the [quickstart](../../../docs/quickstart.md).
Run from the repository root. The first target builds and checks the
benchmarks. The second command records 15 samples per case and build.

```sh
make monetary-shootout
python3 tools/profile_shootout.py --samples 15 --out build/monetary-15.csv \
  host-gcc=build/checks/monetary_bench-host-gcc \
  standalone-gcc=build/checks/monetary_bench-standalone-gcc \
  standalone-zig=build/checks/monetary_bench-standalone-zig \
  standalone-tcc=build/checks/monetary_bench-standalone-tcc
```

The driver defaults to the first available CPU. Use `--cpu N` to select
another CPU inside the process's affinity mask. See the
[integration record](../../../docs/integration-gate-20270102-locales.md)
for compatibility results.
