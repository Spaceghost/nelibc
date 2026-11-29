#ifndef NELIBC_SYS_STATFS_WRAPPER_H
#define NELIBC_SYS_STATFS_WRAPPER_H
#ifdef NELIBC_STANDALONE
#include <asm/statfs.h>
#ifdef __cplusplus
extern "C" {
#endif
int statfs(const char *path, struct statfs *info);
int fstatfs(int fd, struct statfs *info);
#ifdef __cplusplus
}
#endif
#else
#include_next <sys/statfs.h>
#endif
#endif
