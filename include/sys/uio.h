#ifndef NELIBC_SYS_UIO_WRAPPER_H
#define NELIBC_SYS_UIO_WRAPPER_H

#ifdef NELIBC_STANDALONE
#include <stddef.h>

#ifndef __iovec_defined
#define __iovec_defined 1
struct iovec {
  void *iov_base;
  size_t iov_len;
};
#endif
#else
#include_next <sys/uio.h>
#endif

/* Add Nelibc's Linux vectored-I/O declarations to the standard uio API. */
#include "nelibc_syscall.h"

#ifdef __cplusplus
extern "C" {
#endif
ssize_t process_vm_readv(pid_t pid, const struct iovec *local_iov,
                         unsigned long local_count, const struct iovec *remote_iov,
                         unsigned long remote_count, unsigned long flags);
ssize_t process_vm_writev(pid_t pid, const struct iovec *local_iov,
                          unsigned long local_count, const struct iovec *remote_iov,
                          unsigned long remote_count, unsigned long flags);
#ifdef __cplusplus
}
#endif

#endif
