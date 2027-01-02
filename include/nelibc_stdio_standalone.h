#ifndef NELIBC_STDIO_STANDALONE_H
#define NELIBC_STDIO_STANDALONE_H

#include <stddef.h>
#include <stdarg.h>
#include <wchar.h>

#include <sys/types.h>
#include "nelibc_seek.h"

#define FILENAME_MAX 4096
#define FOPEN_MAX 16

struct nelibc_FILE {
  int fd;
  unsigned int flags;
  int pushback_value;
  int has_pushback;
  size_t read_position;
  size_t read_length;
  size_t write_length;
  int lock_word;
  int lock_owner;
  int lock_depth;
  int caller_locking;
  size_t buffer_size;
  unsigned char *user_buffer;
  struct nelibc_FILE *next;
  unsigned char buffer[4096];
  unsigned char **memstream_buffer;
  size_t *memstream_size;
  int orientation;
  unsigned long wide_read_state[16];
  unsigned long wide_write_state[16];
  int has_wide_pushback;
  int wide_pushback_value;
  unsigned char scan_pushback[8];
  int scan_pushback_length;
};

typedef long fpos_t;

extern FILE nelibc_stdin_FILE;
extern FILE nelibc_stdout_FILE;
extern FILE nelibc_stderr_FILE;

#define stdin (&nelibc_stdin_FILE)
#define stdout (&nelibc_stdout_FILE)
#define stderr (&nelibc_stderr_FILE)
#define EOF (-1)
#define NELIBC_FILE_EOF 1u
#define NELIBC_FILE_ERROR 2u
#define NELIBC_FILE_READABLE 4u
#define NELIBC_FILE_WRITABLE 8u
#define NELIBC_FILE_LINE_BUFFERED 16u
#define NELIBC_FILE_UNBUFFERED 32u
#define _IOFBF 0
#define _IOLBF 1
#define _IONBF 2
#define BUFSIZ 4096

int getchar(void);
int putchar(int character);
int puts(const char *string);
int printf(const char *__restrict format, ...);
int vprintf(const char *__restrict format, va_list arguments);
int snprintf(char *__restrict buffer, size_t size, const char *__restrict format, ...);
int vsnprintf(char *__restrict buffer, size_t size, const char *__restrict format, va_list arguments);
int asprintf(char **__restrict buffer, const char *__restrict format, ...);
int vasprintf(char **__restrict buffer, const char *__restrict format, va_list arguments);
int sprintf(char *__restrict buffer, const char *__restrict format, ...);
int vsprintf(char *__restrict buffer, const char *__restrict format, va_list arguments);
int dprintf(int fd, const char *__restrict format, ...);
int vdprintf(int fd, const char *__restrict format, va_list arguments);
int fgetc(FILE *stream);
int getc(FILE *stream);
int getchar_unlocked(void);
int putchar_unlocked(int character);
long getdelim(char **__restrict lineptr, size_t *__restrict capacity, int delimiter, FILE *__restrict stream);
long getline(char **__restrict lineptr, size_t *__restrict capacity, FILE *__restrict stream);
char *fgets(char *__restrict buffer, int count, FILE *__restrict stream);
char *fgets_unlocked(char *__restrict buffer, int count, FILE *__restrict stream);
int ungetc(int character, FILE *stream);
int fputc(int character, FILE *stream);
int putc(int character, FILE *stream);
int putc_unlocked(int character, FILE *stream);
int getc_unlocked(FILE *stream);
int fgetc_unlocked(FILE *stream);
int fputc_unlocked(int character, FILE *stream);
int fputs(const char *__restrict string, FILE *__restrict stream);
int fputs_unlocked(const char *__restrict string, FILE *__restrict stream);
int fprintf(FILE *__restrict stream, const char *__restrict format, ...);
int vfprintf(FILE *__restrict stream, const char *__restrict format, va_list arguments);
int fscanf(FILE *__restrict stream, const char *__restrict format, ...);
int vfscanf(FILE *__restrict stream, const char *__restrict format, va_list arguments);
int scanf(const char *__restrict format, ...);
int vscanf(const char *__restrict format, va_list arguments);
int sscanf(const char *__restrict input, const char *__restrict format, ...);
int vsscanf(const char *__restrict input, const char *__restrict format, va_list arguments);
size_t fread_unlocked(void *__restrict buffer, size_t size, size_t count, FILE *__restrict stream);
size_t fwrite_unlocked(const void *__restrict buffer, size_t size, size_t count, FILE *__restrict stream);
size_t fread(void *__restrict buffer, size_t size, size_t count, FILE *__restrict stream);
size_t fwrite(const void *__restrict buffer, size_t size, size_t count, FILE *__restrict stream);
int getw(FILE *stream);
int putw(int value, FILE *stream);
FILE *fopen(const char *__restrict path, const char *__restrict mode);
FILE *freopen(const char *__restrict path, const char *__restrict mode, FILE *__restrict stream);
FILE *fmemopen(void *__restrict buffer, size_t size, const char *__restrict mode);
FILE *open_memstream(char **__restrict buffer, size_t *__restrict size);
FILE *fdopen(int fd, const char *__restrict mode);
FILE *popen(const char *command, const char *mode);
int pclose(FILE *stream);
int fileno(FILE *stream);
int fileno_unlocked(FILE *stream);
FILE *tmpfile(void);
int remove(const char *path);
int rename(const char *old_path, const char *new_path);
int renameat(int old_dirfd, const char *old_path, int new_dirfd, const char *new_path);
#if defined(_GNU_SOURCE)
#define RENAME_NOREPLACE (1 << 0)
#define RENAME_EXCHANGE (1 << 1)
#define RENAME_WHITEOUT (1 << 2)
int renameat2(int old_dirfd, const char *old_path, int new_dirfd, const char *new_path, unsigned int flags);
#endif
int fclose(FILE *stream);
int fflush(FILE *stream);
int fflush_unlocked(FILE *stream);
int setvbuf(FILE *__restrict stream, char *__restrict buffer, int mode, size_t size);
void setbuf(FILE *__restrict stream, char *__restrict buffer);
void setbuffer(FILE *__restrict stream, char *__restrict buffer, size_t size);
void setlinebuf(FILE *stream);
int fseek(FILE *stream, long offset, int whence);
int fseeko(FILE *stream, long offset, int whence);
long ftell(FILE *stream);
long ftello(FILE *stream);
int fgetpos(FILE *__restrict stream, fpos_t *__restrict position);
int fsetpos(FILE *stream, const fpos_t *position);
void rewind(FILE *stream);
void flockfile(FILE *stream);
int ftrylockfile(FILE *stream);
void funlockfile(FILE *stream);
int feof(FILE *stream);
int ferror(FILE *stream);
void clearerr(FILE *stream);
int feof_unlocked(FILE *stream);
int ferror_unlocked(FILE *stream);
void clearerr_unlocked(FILE *stream);
void perror(const char *string);

#endif
