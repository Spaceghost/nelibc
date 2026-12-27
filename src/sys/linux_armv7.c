/* Small single-threaded Linux ARM EABI consumer profile. */
#include <asm/sockios.h>
#include <asm/unistd.h>
#include <errno.h>
#include <stdlib.h>
#include <sys/socket.h>
#include <time.h>
#include <unistd.h>

extern long nelibc_raw_syscall6(unsigned long, unsigned long, unsigned long,
    unsigned long, unsigned long, unsigned long, unsigned long);
extern char **environ;

static long call6(unsigned long nr, unsigned long a, unsigned long b, unsigned long c,
                  unsigned long d, unsigned long e, unsigned long f) {
  long result = nelibc_raw_syscall6(nr, a, b, c, d, e, f);
  if ((unsigned long)result >= -4095UL) {
    errno = -result;
    return -1;
  }
  return result;
}

static long call(unsigned long nr, unsigned long a, unsigned long b,
                 unsigned long c, unsigned long d) {
  return call6(nr, a, b, c, d, 0, 0);
}

ssize_t read(int fd, void *buf, size_t n) {
  return call(__NR_read, fd, (unsigned long)buf, n, 0);
}

ssize_t write(int fd, const void *buf, size_t n) {
  return call(__NR_write, fd, (unsigned long)buf, n, 0);
}

int close(int fd) { return call(__NR_close, fd, 0, 0, 0); }

int socket(int domain, int type, int protocol) {
  return call(__NR_socket, domain, type, protocol, 0);
}

int socketpair(int domain, int type, int protocol, int sockets[2]) {
  return call(__NR_socketpair, domain, type, protocol, (unsigned long)sockets);
}

int bind(int fd, const struct sockaddr *address, socklen_t n) {
  return call(__NR_bind, fd, (unsigned long)address, n, 0);
}

int listen(int fd, int backlog) { return call(__NR_listen, fd, backlog, 0, 0); }

int accept(int fd, struct sockaddr *address, socklen_t *n) {
  return call(__NR_accept, fd, (unsigned long)address, (unsigned long)n, 0);
}

int accept4(int fd, struct sockaddr *address, socklen_t *n, int flags) {
  return call(__NR_accept4, fd, (unsigned long)address, (unsigned long)n, flags);
}

int connect(int fd, const struct sockaddr *address, socklen_t n) {
  return call(__NR_connect, fd, (unsigned long)address, n, 0);
}

ssize_t send(int fd, const void *buf, size_t n, int flags) {
  return call(__NR_send, fd, (unsigned long)buf, n, flags);
}

ssize_t recv(int fd, void *buf, size_t n, int flags) {
  return call(__NR_recv, fd, (unsigned long)buf, n, flags);
}

ssize_t sendto(int fd, const void *buf, size_t n, int flags,
               const struct sockaddr *address, socklen_t len) {
  return call6(__NR_sendto, fd, (unsigned long)buf, n, flags, (unsigned long)address, len);
}

ssize_t recvfrom(int fd, void *buf, size_t n, int flags,
                 struct sockaddr *address, socklen_t *len) {
  return call6(__NR_recvfrom, fd, (unsigned long)buf, n, flags,
               (unsigned long)address, (unsigned long)len);
}

ssize_t sendmsg(int fd, const struct msghdr *message, int flags) {
  return call(__NR_sendmsg, fd, (unsigned long)message, flags, 0);
}

ssize_t recvmsg(int fd, struct msghdr *message, int flags) {
  return call(__NR_recvmsg, fd, (unsigned long)message, flags, 0);
}

int sendmmsg(int fd, struct mmsghdr *messages, unsigned int count, int flags) {
  return call(__NR_sendmmsg, fd, (unsigned long)messages, count, flags);
}

int recvmmsg(int fd, struct mmsghdr *messages, unsigned int count, int flags,
             struct timespec *timeout) {
  return call6(__NR_recvmmsg, fd, (unsigned long)messages, count, flags, (unsigned long)timeout, 0);
}

int shutdown(int fd, int how) { return call(__NR_shutdown, fd, how, 0, 0); }

int getsockname(int fd, struct sockaddr *address, socklen_t *n) {
  return call(__NR_getsockname, fd, (unsigned long)address, (unsigned long)n, 0);
}

int getpeername(int fd, struct sockaddr *address, socklen_t *n) {
  return call(__NR_getpeername, fd, (unsigned long)address, (unsigned long)n, 0);
}

int setsockopt(int fd, int level, int name, const void *value, socklen_t len) {
  return call6(__NR_setsockopt, fd, level, name, (unsigned long)value, len, 0);
}

int getsockopt(int fd, int level, int name, void *value, socklen_t *len) {
  return call6(__NR_getsockopt, fd, level, name, (unsigned long)value, (unsigned long)len, 0);
}

int sockatmark(int fd) {
  int mark = 0;
  return call(__NR_ioctl, fd, SIOCATMARK, (unsigned long)&mark, 0) < 0 ? -1 : mark;
}

int clock_gettime(clockid_t id, struct timespec *ts) {
  _Static_assert(sizeof(*ts) == 8, "ARM EABI time32");
  return call(__NR_clock_gettime, id, (unsigned long)ts, 0, 0);
}

/* GCC's ARM division helper raises SIGFPE on a zero divisor. */
int raise(int sig) {
  long pid = call(__NR_getpid, 0, 0, 0, 0);
  if (pid <= 0) return -1;
  return call(__NR_kill, pid, sig, 0, 0);
}

char *getenv(const char *name) {
  if (!*name || !environ) return NULL;
  for (char **p = environ; *p; ++p) {
    size_t n = 0;
    while (name[n] && name[n] != '=' && name[n] == (*p)[n]) ++n;
    if (!name[n] && (*p)[n] == '=') return *p + n + 1;
  }
  return NULL;
}
