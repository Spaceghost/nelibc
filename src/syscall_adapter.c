/* syscall(2) for the standalone profile: a raw Linux x86-64 system call with
 * up to six word arguments; a result in [-4095, -1] becomes errno. Kept in
 * its own object so the host profile, which has no raw system calls, can
 * leave it out. */
#include <stdarg.h>
#include <stdint.h>
#include <elf.h>
#include <errno.h>
#include <string.h>
#include <sched.h>
#include <sys/auxv.h>
#include <sys/socket.h>
#include <unistd.h>

#include "nelibc_sys.h"

extern long nelibc_raw_syscall6(unsigned long number, unsigned long a1, unsigned long a2,
	unsigned long a3, unsigned long a4, unsigned long a5, unsigned long a6);
extern int *nelibc_errno_location(void);
extern long nelibc_cancellable_sys6(unsigned long operation, unsigned long a1,
                                    unsigned long a2, unsigned long a3,
                                    unsigned long a4, unsigned long a5,
                                    unsigned long a6);

static long syscall_result(long result)
{
	if (result < 0 && result >= -4095) {
		*nelibc_errno_location() = (int)-result;
		return -1;
	}
	return result;
}

long syscall(long n, ...)
{
	va_list ap;
	unsigned long a, b, c, d, e, f;
	va_start(ap, n);
	a = va_arg(ap, unsigned long);
	b = va_arg(ap, unsigned long);
	c = va_arg(ap, unsigned long);
	d = va_arg(ap, unsigned long);
	e = va_arg(ap, unsigned long);
	f = va_arg(ap, unsigned long);
	va_end(ap);
	return syscall_result(nelibc_raw_syscall6((unsigned long)n, a, b, c, d, e, f));
}

/* Linux's variadic prctl ABI passes all option words in registers on both
 * supported architectures. The kernel consumes only the words for its option. */
int prctl_words(int option, unsigned long a2, unsigned long a3,
                unsigned long a4, unsigned long a5) __asm__("prctl");

int prctl_words(int option, unsigned long a2, unsigned long a3,
                unsigned long a4, unsigned long a5)
{
	return (int)syscall_result(nelibc_sys6(NELIBC_SYS_PRCTL,
	                                      (unsigned long)option, a2, a3, a4, a5, 0));
}

int sendmmsg(int fd, struct mmsghdr *messages, unsigned int count, int flags)
{
	return (int)syscall_result(nelibc_cancellable_sys6(NELIBC_SYS_SENDMMSG,
	                          (unsigned long)fd, (uintptr_t)messages, count,
	                          (unsigned long)flags, 0, 0));
}

int recvmmsg(int fd, struct mmsghdr *messages, unsigned int count, int flags,
             struct timespec *timeout)
{
	return (int)syscall_result(nelibc_cancellable_sys6(NELIBC_SYS_RECVMMSG,
	                          (unsigned long)fd, (uintptr_t)messages, count,
	                          (unsigned long)flags, (uintptr_t)timeout, 0));
}

/* The initial stack retains auxv even if setenv later replaces environ. */
#ifdef __aarch64__
extern const Elf64_auxv_t *nelibc_initial_auxv;
#else
const Elf64_auxv_t *nelibc_initial_auxv;
#endif

static const Elf64_auxv_t *find_auxv(unsigned long type)
{
	const Elf64_auxv_t *entry = nelibc_initial_auxv;
	if (entry == NULL) return NULL;
	for (; entry->a_type != AT_NULL; ++entry)
		if (entry->a_type == type) return entry;
	return NULL;
}

unsigned long getauxval(unsigned long type)
{
	const Elf64_auxv_t *entry = find_auxv(type);
	if (entry != NULL) return entry->a_un.a_val;
	errno = ENOENT;
	return 0;
}

#ifndef __TINYC__
typedef int (*nelibc_vdso_getcpu_fn)(unsigned *, unsigned *, void *);
static uintptr_t nelibc_vdso_getcpu_address;

static uintptr_t vdso_pointer(uintptr_t base, Elf64_Addr value)
{
	return value < base ? base + value : value;
}

static uintptr_t find_vdso_getcpu(void)
{
#ifdef __x86_64__
	const Elf64_auxv_t *entry = find_auxv(AT_SYSINFO_EHDR);
	uintptr_t base = entry != NULL ? entry->a_un.a_val : 0;
	if (!base) return 0;
	const Elf64_Ehdr *eh = (const Elf64_Ehdr *)base;
	if (memcmp(eh->e_ident, ELFMAG, SELFMAG) != 0 ||
	    eh->e_ident[EI_CLASS] != ELFCLASS64 || eh->e_phentsize != sizeof(Elf64_Phdr))
		return 0;
	const Elf64_Phdr *ph = (const Elf64_Phdr *)(base + eh->e_phoff);
	const Elf64_Dyn *dynamic = NULL;
	size_t dynamic_count = 0;
	for (unsigned i = 0; i < eh->e_phnum; ++i) {
		if (ph[i].p_type == PT_DYNAMIC) {
			dynamic = (const Elf64_Dyn *)(base + ph[i].p_vaddr);
			dynamic_count = ph[i].p_memsz / sizeof(Elf64_Dyn);
			break;
		}
	}
	if (dynamic == NULL) return 0;
	const Elf64_Sym *symtab = NULL;
	const char *strtab = NULL;
	const uint32_t *hash = NULL;
	size_t strsz = 0;
	for (size_t i = 0; i < dynamic_count && dynamic[i].d_tag != DT_NULL; ++i) {
		switch (dynamic[i].d_tag) {
		case DT_SYMTAB: symtab = (const Elf64_Sym *)vdso_pointer(base, dynamic[i].d_un.d_ptr); break;
		case DT_STRTAB: strtab = (const char *)vdso_pointer(base, dynamic[i].d_un.d_ptr); break;
		case DT_HASH: hash = (const uint32_t *)vdso_pointer(base, dynamic[i].d_un.d_ptr); break;
		case DT_STRSZ: strsz = dynamic[i].d_un.d_val; break;
		default: break;
		}
	}
	if (symtab == NULL || strtab == NULL || hash == NULL) return 0;
	for (uint32_t i = 0; i < hash[1]; ++i) {
		if (symtab[i].st_shndx != SHN_UNDEF && symtab[i].st_name < strsz &&
		    strcmp(strtab + symtab[i].st_name, "__vdso_getcpu") == 0)
			return base + symtab[i].st_value;
	}
#endif
	return 0;
}
#endif

int sched_getcpu(void)
{
	unsigned int cpu;
#ifndef __TINYC__
	uintptr_t address = __atomic_load_n(&nelibc_vdso_getcpu_address, __ATOMIC_ACQUIRE);
	if (address == 0) {
		uintptr_t found = find_vdso_getcpu();
		if (!found) found = 1; /* No vDSO symbol; use the syscall. */
		__atomic_compare_exchange_n(&nelibc_vdso_getcpu_address, &address,
		                            found, 0, __ATOMIC_RELEASE, __ATOMIC_ACQUIRE);
		address = __atomic_load_n(&nelibc_vdso_getcpu_address, __ATOMIC_ACQUIRE);
	}
	if (address > 1) {
		int result = ((nelibc_vdso_getcpu_fn)address)(&cpu, NULL, NULL);
		if (result == 0) return (int)cpu;
		if (result != -38) return (int)syscall_result(result); /* ENOSYS */
	}
#endif
	long result = nelibc_sys3(NELIBC_SYS_GETCPU, (uintptr_t)&cpu, 0, 0);
	if (result < 0) return (int)syscall_result(result);
	return (int)cpu;
}
