#ifndef NELIBC_AUXV_LINUX_H
#define NELIBC_AUXV_LINUX_H

#include <elf.h>

#ifdef __arm__
typedef Elf32_auxv_t nelibc_auxv_t;
#else
typedef Elf64_auxv_t nelibc_auxv_t;
#endif

void nelibc_init_auxv(const nelibc_auxv_t *vector);
void nelibc_init_process(const nelibc_auxv_t *vector, char *argv0);
const nelibc_auxv_t *nelibc_find_auxv(unsigned long type);

#endif
