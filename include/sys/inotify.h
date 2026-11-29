#ifndef NELIBC_SYS_INOTIFY_WRAPPER_H
#define NELIBC_SYS_INOTIFY_WRAPPER_H

#ifdef NELIBC_STANDALONE

#include <fcntl.h>
#include <stdint.h>

#define IN_CLOEXEC O_CLOEXEC
#define IN_NONBLOCK O_NONBLOCK

#define IN_ACCESS       0x00000001u
#define IN_MODIFY       0x00000002u
#define IN_ATTRIB       0x00000004u
#define IN_CLOSE_WRITE  0x00000008u
#define IN_CLOSE_NOWRITE 0x00000010u
#define IN_OPEN         0x00000020u
#define IN_MOVED_FROM   0x00000040u
#define IN_MOVED_TO     0x00000080u
#define IN_CREATE       0x00000100u
#define IN_DELETE       0x00000200u
#define IN_DELETE_SELF  0x00000400u
#define IN_MOVE_SELF    0x00000800u
#define IN_UNMOUNT      0x00002000u
#define IN_Q_OVERFLOW   0x00004000u
#define IN_IGNORED      0x00008000u
#define IN_ONLYDIR      0x01000000u
#define IN_DONT_FOLLOW  0x02000000u
#define IN_EXCL_UNLINK  0x04000000u
#define IN_MASK_CREATE  0x10000000u
#define IN_MASK_ADD     0x20000000u
#define IN_ISDIR        0x40000000u
#define IN_ONESHOT      0x80000000u

#define IN_CLOSE (IN_CLOSE_WRITE | IN_CLOSE_NOWRITE)
#define IN_MOVE (IN_MOVED_FROM | IN_MOVED_TO)
#define IN_ALL_EVENTS (IN_ACCESS | IN_MODIFY | IN_ATTRIB | IN_CLOSE | IN_OPEN | IN_MOVE | \
                       IN_CREATE | IN_DELETE | IN_DELETE_SELF | IN_MOVE_SELF)

struct inotify_event {
  int wd;
  uint32_t mask;
  uint32_t cookie;
  uint32_t len;
  char name[];
};

#ifdef __cplusplus
extern "C" {
#endif

int inotify_init(void);
int inotify_init1(int flags);
int inotify_add_watch(int fd, const char *path, uint32_t mask);
int inotify_rm_watch(int fd, int watch);

#ifdef __cplusplus
}
#endif

#else

#include_next <sys/inotify.h>

#endif

#endif
