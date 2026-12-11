#ifndef NELIBC_SYS_MEMBARRIER_WRAPPER_H
#define NELIBC_SYS_MEMBARRIER_WRAPPER_H

#include <linux/membarrier.h>

int membarrier(int command, int flags);

#endif
