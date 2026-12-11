#ifndef NELIBC_SYS_PERSONALITY_WRAPPER_H
#define NELIBC_SYS_PERSONALITY_WRAPPER_H

#ifdef NELIBC_STANDALONE
#define PER_LINUX 0
#else
#include_next <sys/personality.h>
#endif

int personality(unsigned long persona);

#endif
