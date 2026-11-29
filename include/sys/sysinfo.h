#ifndef NELIBC_SYS_SYSINFO_WRAPPER_H
#define NELIBC_SYS_SYSINFO_WRAPPER_H
#ifdef NELIBC_STANDALONE
#include <linux/sysinfo.h>
#ifdef __cplusplus
extern "C" {
#endif
int sysinfo(struct sysinfo *info);
#ifdef __cplusplus
}
#endif
#else
#include_next <sys/sysinfo.h>
#endif
#endif
