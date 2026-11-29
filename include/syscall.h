#ifndef NELIBC_LEGACY_SYSCALL_WRAPPER_H
#define NELIBC_LEGACY_SYSCALL_WRAPPER_H

#ifdef NELIBC_STANDALONE
#include <sys/syscall.h>
#else
#include_next <syscall.h>
#endif

#endif
