/* Static ET_EXEC, one thread, ARM EABI TLS variant I. */
#if !defined(__ARM_EABI__) || !defined(__ARM_PCS_VFP) || __ARM_ARCH < 7
#error "The ARMv7 Linux profile requires an armhf compiler targeting ARMv7-A or newer"
#endif

#include <asm/unistd.h>
#include <elf.h>
#include <errno.h>
#include <linux/mman.h>
#include <stdint.h>
#include <sys/auxv.h>

extern long nelibc_raw_syscall6(unsigned long, unsigned long, unsigned long,
    unsigned long, unsigned long, unsigned long, unsigned long);
extern int main(int, char **, char **);
char **environ;
static const Elf32_auxv_t *initial_auxv;
static unsigned char *tls_image;
static _Thread_local int thread_errno;

int *nelibc_errno_location(void) { return &thread_errno; }

unsigned long getauxval(unsigned long type) {
  for (const Elf32_auxv_t *p = initial_auxv; p->a_type != AT_NULL; ++p)
    if (p->a_type == type) return p->a_un.a_val;
  errno = ENOENT;
  return 0;
}

/* Static executables have a single TLS module. This also permits objects
 * whose general-dynamic relocations were not relaxed to local-exec. */
void *__tls_get_addr(const unsigned long index[2]) {
  return tls_image + index[1];
}

static int initialize_tls(void) {
  const Elf32_Phdr *ph = 0;
  unsigned count = 0, size = 0;
  for (const Elf32_auxv_t *p = initial_auxv; p->a_type != AT_NULL; ++p) {
    switch (p->a_type) {
      case AT_PHDR: ph = (const Elf32_Phdr *)p->a_un.a_val; break;
      case AT_PHNUM: count = p->a_un.a_val; break;
      case AT_PHENT: size = p->a_un.a_val; break;
    }
  }
  if (!ph || !count || size != sizeof *ph) return -1;
  const Elf32_Phdr *tls = 0;
  for (unsigned i = 0; i < count; ++i) {
    if (ph[i].p_type != PT_TLS) continue;
    if (tls) return -1;
    tls = &ph[i];
  }
  /* TP points at a two-word TCB. Keep the TLS template's alignment
   * residue when placing its initialized data after that header. */
  unsigned align = tls && tls->p_align ? tls->p_align : 1;
  unsigned init = tls ? tls->p_filesz : 0;
  unsigned total = tls ? tls->p_memsz : 0;
  uintptr_t address = tls ? tls->p_vaddr : 0;
  if ((align & (align - 1)) || init > total) return -1;
  unsigned offset = 8 + ((address - 8) & (align - 1));
  unsigned length;
  if (__builtin_add_overflow(offset, total, &length) ||
      __builtin_add_overflow(length, align - 1, &length)) return -1;
  unsigned long base = nelibc_raw_syscall6(__NR_mmap2, 0, length,
      PROT_READ | PROT_WRITE, MAP_PRIVATE | MAP_ANONYMOUS, -1UL, 0);
  if (base >= -4095UL) return -1;
  unsigned long tp = (base + align - 1) & ~(align - 1);
  tls_image = (unsigned char *)(tp + offset);
  const unsigned char *data = (const unsigned char *)address;
  /* The anonymous mapping already zeroes the TCB and .tbss. */
  for (unsigned i = 0; i < init; ++i) tls_image[i] = data[i];
  return nelibc_raw_syscall6(__ARM_NR_set_tls, tp, 0, 0, 0, 0, 0);
}

int nelibc_boot_linux_armv7(int argc, char **argv, char **envp) {
  environ = envp;
  char **end = envp;
  while (*end) ++end;
  initial_auxv = (const Elf32_auxv_t *)(end + 1);
  if (initialize_tls()) return 127;
  return main(argc, argv, envp);
}
