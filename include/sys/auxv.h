#ifndef NELIBC_SYS_AUXV_WRAPPER_H
#define NELIBC_SYS_AUXV_WRAPPER_H

#ifdef NELIBC_STANDALONE

/* Public AT_* constants only require the Linux UAPI. */
#include <linux/auxvec.h>

#ifdef __cplusplus
extern "C" {
#endif

unsigned long getauxval(unsigned long type);

#ifdef __cplusplus
}
#endif

#else

#include_next <sys/auxv.h>

#endif

#endif
