# Static Linux ARMv7-A subset

`lib-standalone-armv7-gcc` builds a separate archive for small, single-threaded
Linux armhf programs. It targets little-endian ARMv7-A, EABI hard float and
32-bit pointers and longs. Its intended consumers own their heap and can use
the Linux kernel directly through a small set of libc calls.

## Build and verify

Supply Nelua, an ARM hard-float GCC with Linux UAPI headers, binutils and
either a native ARM system or QEMU user emulation. This example cross-builds
and runs the test on a Cortex-A7 model.

```sh
make smoke-standalone-armv7-gcc \
  ARMV7_CC=arm-linux-gnueabihf-gcc \
  AR=arm-linux-gnueabihf-ar NM=arm-linux-gnueabihf-nm \
  ARMV7_RUN='qemu-arm-static -cpu cortex-a7'
```

For native builds set `ARMV7_CC=gcc` and omit `ARMV7_RUN`. The smoke target
rejects undefined symbols before execution. It checks argument and environment
handoff, initialized and zero-initialized TLS, 64-byte alignment, the auxiliary
vector, errno, byte copies, strings, the monotonic clock, descriptor I/O and a
Unix socket pair. To build only the archive use `make lib-standalone-armv7-gcc`.

## Link a consumer

```sh
arm-linux-gnueabihf-gcc -O2 -DNELIBC_STANDALONE -Iinclude \
  -ffreestanding -fno-builtin -fno-stack-protector -fno-pie \
  -static -nostdlib -no-pie -Wl,-u,_start,-e,_start,--gc-sections \
  app.c build/libnelibc-standalone-armv7-gcc.a -lgcc -o app
```

Use the standalone headers for every C object. The compiler support archive
supplies arithmetic helpers. Keep section garbage collection enabled so the
linker can discard unrelated functions with dependencies outside this subset.

## Boundaries

- The ELF32 entry initializes one TLS module, calls `main` and passes the
  returned status to `exit_group`. No dynamic loader, constructors, destructors,
  exit handlers or additional threads are supported.
- `src/memory.nelua` and `src/string.nelua` supply byte and string primitives.
  Functions that need heap allocation, locale or wide-character services are
  outside this profile. There is no general allocator or stdio implementation.
- The ARM adapters supply `getauxval`, `getenv`, thread-local errno, `read`,
  `write`, `close`, `socket`, `socketpair`, `connect`, `send`, `recv`, `raise`
  for GCC's divide-by-zero helper, and `clock_gettime`. The clock uses the
  kernel time32 ABI. Dates past January 2038 need a time64 port.
- This is a Linux ABI. It does not provide an Android native library or
  general compatibility with the x86-64 standalone headers. In particular,
  do not assume other POSIX structure layouts or constants are correct on ARM.
