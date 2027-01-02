/* The callback host runs cooperative lanes on one x86-64 thread.
   No Linux operations belong here. The scheduler owns the thread pointer. */
.text
.globl host_lane_switch
.type host_lane_switch,@function
host_lane_switch:
  /* Save the SysV callee-saved registers and return on the next stack.
     A fresh stack is built in lanes.nelua with this exact layout. */
  pushq %rbp
  pushq %rbx
  pushq %r12
  pushq %r13
  pushq %r14
  pushq %r15
  movq %rsp,(%rdi)
  movq %rsi,%rsp
  popq %r15
  popq %r14
  popq %r13
  popq %r12
  popq %rbx
  popq %rbp
  ret
.size host_lane_switch,.-host_lane_switch

/* Call the fault handler trampoline on the alternate signal stack.
   Arguments are stack top, trampoline, and its argument. */
.globl nelibc_host_call_on_stack
.hidden nelibc_host_call_on_stack
.type nelibc_host_call_on_stack,@function
nelibc_host_call_on_stack:
  pushq %rbx
  movq %rsp,%rbx
  movq %rdi,%rsp
  andq $-16,%rsp
  movq %rdx,%rdi
  call *%rsi
  movq %rbx,%rsp
  popq %rbx
  ret
.size nelibc_host_call_on_stack,.-nelibc_host_call_on_stack
.section .note.GNU-stack,"",@progbits
