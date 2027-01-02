/* FPCR and FPSR access, square roots and operations that must actually
 * execute even if the caller discards the numeric result. A call across
 * the first two symbols also keeps the input in its original precision. */
.text
.globl nelibc_fp_barrier_hw
.type nelibc_fp_barrier_hw, %function
nelibc_fp_barrier_hw:
  ret
.size nelibc_fp_barrier_hw, .-nelibc_fp_barrier_hw

.globl nelibc_fp_barrierf_hw
.type nelibc_fp_barrierf_hw, %function
nelibc_fp_barrierf_hw:
  ret
.size nelibc_fp_barrierf_hw, .-nelibc_fp_barrierf_hw

.globl nelibc_sqrt_hw
.type nelibc_sqrt_hw, %function
nelibc_sqrt_hw:
  fsqrt d0, d0
  ret
.size nelibc_sqrt_hw, .-nelibc_sqrt_hw

.globl nelibc_sqrtf_hw
.type nelibc_sqrtf_hw, %function
nelibc_sqrtf_hw:
  fsqrt s0, s0
  ret
.size nelibc_sqrtf_hw, .-nelibc_sqrtf_hw

.globl nelibc_divide_hw
.type nelibc_divide_hw, %function
nelibc_divide_hw:
  fdiv d0, d0, d1
  ret
.size nelibc_divide_hw, .-nelibc_divide_hw

.globl nelibc_dividef_hw
.type nelibc_dividef_hw, %function
nelibc_dividef_hw:
  fdiv s0, s0, s1
  ret
.size nelibc_dividef_hw, .-nelibc_dividef_hw

.globl nelibc_multiplyf_hw
.type nelibc_multiplyf_hw, %function
nelibc_multiplyf_hw:
  fmul s0, s0, s1
  ret
.size nelibc_multiplyf_hw, .-nelibc_multiplyf_hw

.globl nelibc_fpcr_read
.type nelibc_fpcr_read, %function
nelibc_fpcr_read:
  mrs x0, fpcr
  ret
.size nelibc_fpcr_read, .-nelibc_fpcr_read

.globl nelibc_fpsr_read
.type nelibc_fpsr_read, %function
nelibc_fpsr_read:
  mrs x0, fpsr
  ret
.size nelibc_fpsr_read, .-nelibc_fpsr_read

.globl nelibc_fpcr_write
.type nelibc_fpcr_write, %function
nelibc_fpcr_write:
  mov w0, w0
  msr fpcr, x0
  ret
.size nelibc_fpcr_write, .-nelibc_fpcr_write

.globl nelibc_fpsr_write
.type nelibc_fpsr_write, %function
nelibc_fpsr_write:
  mov w0, w0
  msr fpsr, x0
  ret
.size nelibc_fpsr_write, .-nelibc_fpsr_write

.section .note.GNU-stack,"",%progbits
