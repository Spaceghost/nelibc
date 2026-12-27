#ifndef NELIBC_CPIO_WRAPPER_H
#define NELIBC_CPIO_WRAPPER_H

#ifdef NELIBC_STANDALONE
/* Portable character format and its mode bits. */
#define MAGIC "070707"
#define C_ISFIFO 0010000
#define C_ISCHR  0020000
#define C_ISDIR  0040000
#define C_ISBLK  0060000
#define C_ISREG  0100000
#define C_ISCTG  0110000
#define C_ISLNK  0120000
#define C_ISSOCK 0140000

#define C_ISUID 04000
#define C_ISGID 02000
#define C_ISVTX 01000
#define C_IRUSR 00400
#define C_IWUSR 00200
#define C_IXUSR 00100
#define C_IRGRP 00040
#define C_IWGRP 00020
#define C_IXGRP 00010
#define C_IROTH 00004
#define C_IWOTH 00002
#define C_IXOTH 00001
#else
#include_next <cpio.h>
#endif

#endif
