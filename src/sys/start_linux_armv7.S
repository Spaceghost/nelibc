/* Linux ARM EABI startup. No host crt, dynamic loader or libc. */
#include <asm/unistd.h>
.syntax unified
.arm
.section .text._start,"ax",%progbits
.global _start
.type _start,%function
_start:
  mov r11, #0
  ldr r0, [sp]
  add r1, sp, #4
  add r2, r1, r0, lsl #2
  add r2, r2, #4
  bic sp, sp, #7
  bl nelibc_boot_linux_armv7
  mov r7, #__NR_exit_group
  svc #0
  udf #0
.size _start, .-_start

/* AAPCS puts number,a,b,c in r0-r3, then d,e,f on the stack.
 * Linux wants r7=number, r0-r5=arguments. Preserve r4, r5 and r7. */
.section .text.nelibc_raw_syscall6,"ax",%progbits
.global nelibc_raw_syscall6
.type nelibc_raw_syscall6,%function
nelibc_raw_syscall6:
  push {r4, r5, r7, lr}
  mov r7, r0
  mov r0, r1
  mov r1, r2
  mov r2, r3
  add ip, sp, #16
  ldm ip, {r3, r4, r5}
  svc #0
  pop {r4, r5, r7, pc}
.size nelibc_raw_syscall6, .-nelibc_raw_syscall6
.section .note.GNU-stack,"",%progbits
