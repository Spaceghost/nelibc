#ifndef NELIBC_SETS_H
#define NELIBC_SETS_H

/* Shared by the fd_set and cpu_set_t macros in standalone builds. */
#include <stddef.h>

#ifdef __cplusplus
extern "C" {
#endif
void __nelibc_set_zero(void *set, size_t size);
void __nelibc_set_add(size_t bit, void *set, size_t size);
void __nelibc_set_remove(size_t bit, void *set, size_t size);
int __nelibc_set_contains(size_t bit, const void *set, size_t size);
int nelibc_cpu_count(const void *set, size_t size);
#ifdef __cplusplus
}
#endif
#endif
