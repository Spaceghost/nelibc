#ifndef NELIBC_MBSTATE_H
#define NELIBC_MBSTATE_H

typedef union {
    unsigned int __nelibc_state;
    unsigned long __nelibc_align;
    unsigned char __nelibc_storage[128];
} mbstate_t;

#endif
