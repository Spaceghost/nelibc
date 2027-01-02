/* Entry point for statically linked AArch64 Linux programs. */
#include <asm/unistd.h>

.text
.globl _start
.type _start, %function
_start:
  mov x29, xzr
  mov x30, xzr
  ldr x0, [sp]                  // argc
  add x1, sp, #8                // argv
  add x2, x1, x0, lsl #3
  add x2, x2, #8                // envp follows the argv terminator
  bl nelibc_boot_linux_aarch64
  mov x8, #__NR_exit_group
  svc #0
  brk #0
.size _start, .-_start

/* The caller has copied the ELF TLS template and aligned its TCB. */
.globl nelibc_aarch64_set_tp
.type nelibc_aarch64_set_tp, %function
nelibc_aarch64_set_tp:
  msr tpidr_el0, x0
  ret
.size nelibc_aarch64_set_tp, .-nelibc_aarch64_set_tp

.section .note.GNU-stack,"",%progbits
