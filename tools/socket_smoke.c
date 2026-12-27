/* Exercise network byte order, the Linux socket ABI and the urgent mark.
 * All endpoints are local. The kernel chooses free loopback ports. */
#define _GNU_SOURCE
#include <arpa/inet.h>
#include <errno.h>
#include <netinet/in.h>
#include <string.h>
#include <sys/socket.h>
#include <sys/time.h>
#include <sys/uio.h>
#include <unistd.h>

#define CHECK(expr) do { if (!(expr)) return __LINE__; } while (0)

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
  int rc = datagrams();
  return rc ? rc : streams();
}
