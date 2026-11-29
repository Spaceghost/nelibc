/* syscall(2) for the standalone profile: a raw Linux x86-64 system call with
 * up to six word arguments; a result in [-4095, -1] becomes errno. Kept in
 * its own object so the host profile, which has no raw system calls, can
 * leave it out. */
#include <stdarg.h>
#include <stdint.h>
#include <sys/inotify.h>

#include "nelibc_sys.h"

extern long nelibc_raw_syscall6(unsigned long number, unsigned long a1, unsigned long a2,
	unsigned long a3, unsigned long a4, unsigned long a5, unsigned long a6);
extern int *nelibc_errno_location(void);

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

int inotify_init1(int flags)
{
	return (int)syscall_result(nelibc_sys3(NELIBC_SYS_INOTIFY_INIT1,
	                                      (unsigned long)flags, 0, 0));
}

int inotify_init(void)
{
	return inotify_init1(0);
}

int inotify_add_watch(int fd, const char *path, uint32_t mask)
{
	return (int)syscall_result(nelibc_sys3(NELIBC_SYS_INOTIFY_ADD_WATCH,
	                                      (unsigned long)fd, (uintptr_t)path, mask));
}

int inotify_rm_watch(int fd, int watch)
{
	return (int)syscall_result(nelibc_sys3(NELIBC_SYS_INOTIFY_RM_WATCH,
	                                      (unsigned long)fd, (unsigned long)watch, 0));
}
