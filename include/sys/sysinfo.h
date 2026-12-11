#ifndef NELIBC_SYS_SYSINFO_WRAPPER_H
#define NELIBC_SYS_SYSINFO_WRAPPER_H
#ifdef NELIBC_STANDALONE
#include <linux/sysinfo.h>
#ifdef __cplusplus
extern "C" {
#endif
int sysinfo(struct sysinfo *info);
int get_nprocs(void);
int get_nprocs_conf(void);
long get_phys_pages(void);
long get_avphys_pages(void);
#ifdef __cplusplus
}
#endif
#else
#include_next <sys/sysinfo.h>
#endif
#endif
