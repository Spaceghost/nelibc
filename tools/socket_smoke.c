/* Exercise network byte order, the Linux socket ABI and the urgent mark.
 * All endpoints are local. The kernel chooses free loopback ports. */
#define _GNU_SOURCE
#include <arpa/inet.h>
#include <errno.h>
#include <netinet/in.h>
#include <stddef.h>
#include <string.h>
#include <sys/socket.h>
#include <sys/time.h>
#include <sys/uio.h>
#include <unistd.h>

#define CHECK(expr) do { if (!(expr)) return __LINE__; } while (0)

#ifdef NELIBC_STANDALONE
_Static_assert(_Generic(((struct msghdr *)0)->msg_iovlen, int: 1, default: 0), "POSIX iov count");
_Static_assert(_Generic(((struct msghdr *)0)->msg_controllen, socklen_t: 1, default: 0), "POSIX control size");
_Static_assert(_Generic(((struct cmsghdr *)0)->cmsg_len, socklen_t: 1, default: 0), "POSIX control length");
_Static_assert(sizeof(struct msghdr) == 7 * sizeof(size_t), "Linux msghdr");
_Static_assert(sizeof(struct mmsghdr) == 8 * sizeof(size_t), "Linux mmsghdr");
_Static_assert(offsetof(struct msghdr, msg_flags) == 6 * sizeof(size_t), "Linux message flags");
_Static_assert(offsetof(struct cmsghdr, cmsg_level) == sizeof(size_t), "Linux control level");
_Static_assert(sizeof(struct cmsghdr) == sizeof(size_t) + 8, "Linux cmsghdr");

/* Fill every public member without relying on the caller to clear unused
 * high words in a 64-bit kernel message. */
static void message(struct msghdr *m, struct iovec *iov, void *control, socklen_t size)
{
  memset(m, 0xa5, sizeof *m);
  m->msg_name = NULL;
  m->msg_namelen = 0;
  m->msg_iov = iov;
  m->msg_iovlen = 1;
  m->msg_control = control;
  m->msg_controllen = size;
  m->msg_flags = 0;
}

static int rights(void)
{
  int pair[2];
  CHECK(!socketpair(AF_UNIX, SOCK_DGRAM, 0, pair));
  char input = 0, output = 'x';
  struct iovec tx = {&output, 1}, rx = {&input, 1};
  union {
    struct cmsghdr alignment;
    unsigned char bytes[CMSG_SPACE(sizeof(int))];
  } outgoing = {0}, incoming = {0};
  struct msghdr sent, received;
  message(&sent, &tx, outgoing.bytes, sizeof outgoing.bytes);
  message(&received, &rx, incoming.bytes, sizeof incoming.bytes);
  struct cmsghdr *c = CMSG_FIRSTHDR(&sent);
  CHECK(c);
  c->cmsg_len = (socklen_t)-1;
  CHECK(!CMSG_NXTHDR(&sent, c));
  c->cmsg_len = CMSG_LEN(0) - 1;
  CHECK(!CMSG_NXTHDR(&sent, c));
  c->cmsg_len = CMSG_LEN(sizeof(int));
  c->cmsg_level = SOL_SOCKET;
  c->cmsg_type = SCM_RIGHTS;
  memcpy(CMSG_DATA(c), &pair[0], sizeof(int));
  unsigned char before[sizeof sent];
  memcpy(before, &sent, sizeof sent);
  CHECK(sendmsg(pair[0], &sent, 0) == 1);
  CHECK(!memcmp(before, &sent, sizeof sent));
  CHECK(recvmsg(pair[1], &received, MSG_DONTWAIT | MSG_CMSG_CLOEXEC) == 1);
  CHECK(input == output && !(received.msg_flags & MSG_CTRUNC));
  c = CMSG_FIRSTHDR(&received);
  CHECK(c && c->cmsg_type == SCM_RIGHTS && c->cmsg_level == SOL_SOCKET);
  CHECK(c->cmsg_len == CMSG_LEN(sizeof(int)) && !CMSG_NXTHDR(&received, c));
  int fd;
  memcpy(&fd, CMSG_DATA(c), sizeof fd);
  CHECK(send(fd, "z", 1, 0) == 1);
  CHECK(recv(pair[1], &input, 1, MSG_DONTWAIT) == 1 && input == 'z');
  CHECK(!close(fd));

  /* The kernel must see an oversized vector count even on LP64. */
  sent.msg_iovlen = -1;
  CHECK(sendmsg(pair[0], &sent, 0) == -1 && errno == EMSGSIZE);

  struct mmsghdr batch[2], replies[2];
  char values[2] = {0};
  struct iovec data[] = {{values, 1}, {values + 1, 1}};
  for (int i = 0; i < 2; ++i) {
    message(&batch[i].msg_hdr, &tx, NULL, 0);
    message(&replies[i].msg_hdr, &data[i], NULL, 0);
  }
  CHECK(sendmmsg(pair[0], batch, 2, 0) == 2);
  CHECK(recvmmsg(pair[1], replies, 2, MSG_DONTWAIT, NULL) == 2);
  for (int i = 0; i < 2; ++i)
    CHECK(batch[i].msg_len == 1 && replies[i].msg_len == 1 && values[i] == output);
  CHECK(!close(pair[0]) && !close(pair[1]));
  return 0;
}
#endif

static int bind_local(int fd, struct sockaddr_in *address)
{
  *address = (struct sockaddr_in){.sin_family = AF_INET};
  address->sin_addr.s_addr = htonl(INADDR_LOOPBACK);
  socklen_t size = sizeof *address;
  return !bind(fd, (struct sockaddr *)address, size) &&
         !getsockname(fd, (struct sockaddr *)address, &size) &&
         size == sizeof *address && address->sin_port &&
         address->sin_addr.s_addr == htonl(INADDR_LOOPBACK);
}

static int bound_wait(int fd)
{
  struct timeval timeout = {.tv_sec = 3};
  return !setsockopt(fd, SOL_SOCKET, SO_RCVTIMEO, &timeout, sizeof timeout);
}

static int streams(void)
{
  struct sockaddr_in bound, peer;
  int server = socket(AF_INET, SOCK_STREAM, 0);
  CHECK(server >= 0 && bind_local(server, &bound) && !listen(server, 1) && bound_wait(server));
  for (int i = 0; i < 2; ++i) {
    int fd = socket(AF_INET, SOCK_STREAM, 0);
    CHECK(fd >= 0 && !connect(fd, (struct sockaddr *)&bound, sizeof bound));
    socklen_t length = sizeof peer;
    CHECK(!getpeername(fd, (struct sockaddr *)&peer, &length));
    CHECK(length == sizeof peer && peer.sin_port == bound.sin_port);
    int other = i ? accept4(server, NULL, NULL, SOCK_CLOEXEC)
                  : accept(server, (struct sockaddr *)&peer, &length);
    CHECK(other >= 0 && bound_wait(other));
    int type = 0, yes = 1;
    length = sizeof type;
    CHECK(!getsockopt(other, SOL_SOCKET, SO_TYPE, &type, &length));
    CHECK(length == sizeof type && type == SOCK_STREAM);
    CHECK(!setsockopt(other, SOL_SOCKET, SO_OOBINLINE, &yes, sizeof yes));
    CHECK(sockatmark(other) == 0);
    CHECK(send(fd, "a!", 2, MSG_OOB | MSG_NOSIGNAL) == 2);
    CHECK(send(fd, "b", 1, MSG_NOSIGNAL) == 1);
    CHECK(!shutdown(fd, SHUT_WR));
    char ch = 0;
    CHECK(recv(other, &ch, 1, 0) == 1 && ch == 'a');
    CHECK(recv(other, &ch, 1, MSG_PEEK) == 1 && ch == '!');
    CHECK(sockatmark(other) == 1);
    CHECK(recv(other, &ch, 1, 0) == 1 && ch == '!');
    CHECK(sockatmark(other) == 0);
    CHECK(recv(other, &ch, 1, 0) == 1 && ch == 'b');
    CHECK(recv(other, &ch, 1, 0) == 0);
    CHECK(!close(fd) && !close(other));
  }
  CHECK(!close(server));
  return 0;
}

static int datagrams(void)
{
  struct sockaddr_in dest, src, returned;
  int tx = socket(AF_INET, SOCK_DGRAM, 0), rx = socket(AF_INET, SOCK_DGRAM, 0);
  CHECK(tx >= 0 && rx >= 0 && bind_local(tx, &src) && bind_local(rx, &dest) && bound_wait(rx));
  CHECK(sendto(tx, "udp", 3, 0, (struct sockaddr *)&dest, sizeof dest) == 3);
  char buf[8];
  socklen_t size = sizeof returned;
  CHECK(recvfrom(rx, buf, sizeof buf, 0, (struct sockaddr *)&returned, &size) == 3);
  CHECK(!memcmp(buf, "udp", 3) && size == sizeof src && returned.sin_port == src.sin_port);
  CHECK(returned.sin_addr.s_addr == src.sin_addr.s_addr && returned.sin_family == AF_INET);

  struct iovec parts[] = {{"he", 2}, {"llo", 3}}, data[] = {{buf, 1}, {buf + 1, 7}};
  struct msghdr out = {.msg_name = &dest, .msg_namelen = sizeof dest,
                       .msg_iov = parts, .msg_iovlen = 2};
  struct msghdr in = {.msg_iov = data, .msg_iovlen = 2};
  CHECK(sendmsg(tx, &out, 0) == 5);
  CHECK(recvmsg(rx, &in, 0) == 5 && !memcmp(buf, "hello", 5) && !in.msg_flags);
  memset(buf, 0, sizeof buf);
  struct mmsghdr send_batch = {.msg_hdr = out}, recv_batch = {.msg_hdr = in};
  CHECK(sendmmsg(tx, &send_batch, 1, 0) == 1 && send_batch.msg_len == 5);
  CHECK(recvmmsg(rx, &recv_batch, 1, 0, NULL) == 1 && recv_batch.msg_len == 5);
  CHECK(!memcmp(buf, "hello", 5));
  CHECK(!close(tx) && !close(rx));
  return 0;
}

int main(void)
{
  errno = 0;
  CHECK(sockatmark(-1) == -1 && errno == EBADF);
#ifdef NELIBC_STANDALONE
  int result = rights();
  if (result) return result;
#endif
  int rc = datagrams();
  return rc ? rc : streams();
}
