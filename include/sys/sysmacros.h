#ifndef NELIBC_SYS_SYSMACROS_WRAPPER_H
#define NELIBC_SYS_SYSMACROS_WRAPPER_H
#ifdef NELIBC_STANDALONE
#include <sys/types.h>

#ifdef __cplusplus
extern "C" {
#endif
unsigned int __nelibc_dev_major(dev_t device);
unsigned int __nelibc_dev_minor(dev_t device);
dev_t __nelibc_make_device(unsigned int maj, unsigned int min);
#ifdef __cplusplus
}
#endif

#define major(device) __nelibc_dev_major(device)
#define minor(device) __nelibc_dev_minor(device)
#define makedev(maj, min) __nelibc_make_device((maj), (min))
#else
#include_next <sys/sysmacros.h>
#endif
#endif
