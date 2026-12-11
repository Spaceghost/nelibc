#ifndef NELIBC_SYS_FSUID_WRAPPER_H
#define NELIBC_SYS_FSUID_WRAPPER_H

#ifdef NELIBC_STANDALONE
#include <sys/types.h>
#else
#include_next <sys/fsuid.h>
#endif

int setfsuid(uid_t uid);
int setfsgid(gid_t gid);

#endif
