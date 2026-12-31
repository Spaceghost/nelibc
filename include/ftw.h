#ifndef NELIBC_FTW_WRAPPER_H
#define NELIBC_FTW_WRAPPER_H

#ifdef NELIBC_STANDALONE
#include <sys/stat.h>

#ifdef __cplusplus
extern "C" {
#endif

#define FTW_F   1
#define FTW_D   2
#define FTW_DNR 3
#define FTW_NS  4
#define FTW_SL  5
#define FTW_DP  6
#define FTW_SLN 7

#define FTW_PHYS  1
#define FTW_MOUNT 2
#define FTW_CHDIR 4
#define FTW_DEPTH 8

struct FTW {
  int base;
  int level;
};

int ftw(const char *path, int (*visit)(const char *, const struct stat *, int),
        int fd_limit);
int nftw(const char *path,
         int (*visit)(const char *, const struct stat *, int, struct FTW *),
         int fd_limit, int flags);

#ifdef _LARGEFILE64_SOURCE
#define ftw64 ftw
#define nftw64 nftw
#endif

#ifdef __cplusplus
}
#endif
#else
#include_next <ftw.h>
#endif
#endif
