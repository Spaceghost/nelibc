#ifndef NELIBC_SYS_SYSMACROS_WRAPPER_H
#define NELIBC_SYS_SYSMACROS_WRAPPER_H
#ifdef NELIBC_STANDALONE
#include <sys/types.h>

static inline unsigned int __nelibc_dev_major(dev_t device)
{
  return ((device >> 8) & 0xfffu) | ((device >> 32) & 0xfffff000u);
}

static inline unsigned int __nelibc_dev_minor(dev_t device)
{
  return (device & 0xffu) | ((device >> 12) & 0xffffff00u);
}

static inline dev_t __nelibc_make_device(unsigned int maj, unsigned int min)
{
  return (min & 0xffu) | ((dev_t)(maj & 0xfffu) << 8) |
         ((dev_t)(min & 0xffffff00u) << 12) | ((dev_t)(maj & 0xfffff000u) << 32);
}

#define major(device) __nelibc_dev_major(device)
#define minor(device) __nelibc_dev_minor(device)
#define makedev(maj, min) __nelibc_make_device((maj), (min))
#else
#include_next <sys/sysmacros.h>
#endif
#endif
