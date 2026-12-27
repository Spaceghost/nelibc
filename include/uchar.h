#ifndef NELIBC_UCHAR_H
#define NELIBC_UCHAR_H

#ifndef NELIBC_STANDALONE
#include_next <uchar.h>
#else
#include <stddef.h>
#include <stdint.h>
#include "nelibc_mbstate.h"

#if !defined(__cplusplus) || __cplusplus < 201103L
typedef uint_least16_t char16_t;
typedef uint_least32_t char32_t;
#endif

#ifdef __cplusplus
extern "C" {
#endif
size_t mbrtoc16(char16_t *, const char *, size_t, mbstate_t *);
size_t c16rtomb(char *, char16_t, mbstate_t *);
size_t mbrtoc32(char32_t *, const char *, size_t, mbstate_t *);
size_t c32rtomb(char *, char32_t, mbstate_t *);
#ifdef __cplusplus
}
#endif
#endif
#endif
