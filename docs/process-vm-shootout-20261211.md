# Cross-process memory shootout

Median nanoseconds per call from five runs pinned to CPU 0 on Bak (Intel Core i5-10400, Linux 6.18.54-0-lts, GCC 12.2, Zig 0.17.0). Raw samples: `docs/process-vm-shootout-20261211.csv`.
Each sample copies between two buffers in the same process using 20,000 calls.
The ratio is Nelibc time divided by the matching host libc time; lower is faster. GCC/glibc is the reference for Nelibc GCC hybrid; Zig/musl is the reference for Zig/musl hybrid and standalone.

Run `make process-vm-diff` for the six-profile behavior comparison and `make process-vm-shootout` for fresh timings. Both targets are part of the repository smoke and shootout matrices. The timed workload copies memory within one process; the behavior probe also exercises parent-to-child transfers.

| Function | Bytes | Profile | Host ns | Nelibc ns | Ratio |
|---|---:|---|---:|---:|---:|
| process_vm_readv | 64 | nelibc-gcc vs host-gcc | 405.63 | 400.37 | 0.99x |
| process_vm_readv | 64 | nelibc-musl vs host-musl | 381.80 | 384.82 | 1.01x |
| process_vm_readv | 64 | standalone-gcc vs host-musl | 381.80 | 402.46 | 1.05x |
| process_vm_readv | 64 | standalone-zig vs host-musl | 381.80 | 396.58 | 1.04x |
| process_vm_readv | 4096 | nelibc-gcc vs host-gcc | 554.23 | 546.13 | 0.99x |
| process_vm_readv | 4096 | nelibc-musl vs host-musl | 501.75 | 509.36 | 1.02x |
| process_vm_readv | 4096 | standalone-gcc vs host-musl | 501.75 | 542.25 | 1.08x |
| process_vm_readv | 4096 | standalone-zig vs host-musl | 501.75 | 520.90 | 1.04x |
| process_vm_readv | 65536 | nelibc-gcc vs host-gcc | 2773.99 | 2639.91 | 0.95x |
| process_vm_readv | 65536 | nelibc-musl vs host-musl | 2560.11 | 2704.93 | 1.06x |
| process_vm_readv | 65536 | standalone-gcc vs host-musl | 2560.11 | 2646.34 | 1.03x |
| process_vm_readv | 65536 | standalone-zig vs host-musl | 2560.11 | 2627.01 | 1.03x |
| process_vm_writev | 64 | nelibc-gcc vs host-gcc | 406.57 | 401.05 | 0.99x |
| process_vm_writev | 64 | nelibc-musl vs host-musl | 404.16 | 398.65 | 0.99x |
| process_vm_writev | 64 | standalone-gcc vs host-musl | 404.16 | 398.99 | 0.99x |
| process_vm_writev | 64 | standalone-zig vs host-musl | 404.16 | 399.38 | 0.99x |
| process_vm_writev | 4096 | nelibc-gcc vs host-gcc | 564.78 | 567.36 | 1.00x |
| process_vm_writev | 4096 | nelibc-musl vs host-musl | 536.12 | 547.17 | 1.02x |
| process_vm_writev | 4096 | standalone-gcc vs host-musl | 536.12 | 558.44 | 1.04x |
| process_vm_writev | 4096 | standalone-zig vs host-musl | 536.12 | 548.61 | 1.02x |
| process_vm_writev | 65536 | nelibc-gcc vs host-gcc | 3096.41 | 3029.05 | 0.98x |
| process_vm_writev | 65536 | nelibc-musl vs host-musl | 2970.34 | 2972.43 | 1.00x |
| process_vm_writev | 65536 | standalone-gcc vs host-musl | 2970.34 | 3019.15 | 1.02x |
| process_vm_writev | 65536 | standalone-zig vs host-musl | 2970.34 | 2954.94 | 0.99x |
