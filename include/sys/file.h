#ifndef NELIBC_SYS_FILE_WRAPPER_H
#define NELIBC_SYS_FILE_WRAPPER_H

#ifdef NELIBC_STANDALONE
#define LOCK_SH 1
#define LOCK_EX 2
#define LOCK_NB 4
#define LOCK_UN 8
#else
#include_next <sys/file.h>
#endif

int flock(int fd, int operation);

#endif
