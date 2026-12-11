/* syscall(2) for the standalone profile: a raw Linux x86-64 system call with
 * up to six word arguments; a result in [-4095, -1] becomes errno. Kept in
 * its own object so the host profile, which has no raw system calls, can
 * leave it out. */
#include <stdarg.h>
#include <stdint.h>
#include <errno.h>
#include <sys/epoll.h>
#include <sys/inotify.h>
#include <sys/socket.h>
#include <sys/statfs.h>
#include <sys/sysinfo.h>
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

int sysinfo(struct sysinfo *info)
{
	return (int)syscall_result(nelibc_sys3(NELIBC_SYS_SYSINFO, (uintptr_t)info, 0, 0));
}

int get_nprocs(void)
{
	return (int)sysconf(_SC_NPROCESSORS_ONLN);
}

int get_nprocs_conf(void)
{
	return (int)sysconf(_SC_NPROCESSORS_CONF);
}

long get_phys_pages(void)
{
	return sysconf(_SC_PHYS_PAGES);
}

long get_avphys_pages(void)
{
	return sysconf(_SC_AVPHYS_PAGES);
}

int getloadavg(double loadavg[], int nelem)
{
	struct sysinfo info;
	if (nelem <= 0) return 0;
	if (sysinfo(&info) < 0) return -1;
	if (nelem > 3) nelem = 3;
	for (int i = 0; i < nelem; ++i)
		loadavg[i] = (double)info.loads[i] / 65536.0;
	return nelem;
}

int statfs(const char *path, struct statfs *info)
{
	return (int)syscall_result(nelibc_sys3(NELIBC_SYS_STATFS,
	                                      (uintptr_t)path, (uintptr_t)info, 0));
}

int fstatfs(int fd, struct statfs *info)
{
	return (int)syscall_result(nelibc_sys3(NELIBC_SYS_FSTATFS,
	                                      (unsigned long)fd, (uintptr_t)info, 0));
}

int epoll_create(int size)
{
	if (size <= 0) return (int)syscall_result(-EINVAL);
	return epoll_create1(0);
}

int sched_getcpu(void)
{
	unsigned int cpu;
	long result = nelibc_sys3(NELIBC_SYS_GETCPU, (uintptr_t)&cpu, 0, 0);
	if (result < 0) return (int)syscall_result(result);
	return (int)cpu;
}
