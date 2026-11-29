#define _GNU_SOURCE
#include <arpa/inet.h>
#include <netinet/in.h>
#include <stdint.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <sys/socket.h>
#include <time.h>
#include <unistd.h>

enum { MAX_BATCH = 32, PAYLOAD = 64, MIN_PACKETS = 8192 };

static uint64_t nanoseconds(void)
{
  struct timespec now;
  if (clock_gettime(CLOCK_MONOTONIC, &now)) exit(1);
  return (uint64_t)now.tv_sec * 1000000000u + now.tv_nsec;
}

int main(int argc, char **argv)
{
  if (argc != 2) return 2;
  char *end;
  long batch = strtol(argv[1], &end, 10);
  if (*end || batch < 1 || batch > MAX_BATCH) return 2;
  int sender = socket(AF_INET, SOCK_DGRAM | SOCK_CLOEXEC, 0);
  int receiver = socket(AF_INET, SOCK_DGRAM | SOCK_CLOEXEC, 0);
  struct sockaddr_in address = {.sin_family = AF_INET,
                                .sin_addr = {.s_addr = htonl(INADDR_LOOPBACK)}};
  socklen_t length = sizeof address;
  if (sender < 0 || receiver < 0 ||
      bind(receiver, (struct sockaddr *)&address, length) ||
      getsockname(receiver, (struct sockaddr *)&address, &length) ||
      connect(sender, (struct sockaddr *)&address, length)) return 3;

  unsigned char sent[MAX_BATCH][PAYLOAD], received[MAX_BATCH][PAYLOAD] = {{0}};
  struct iovec send_iov[MAX_BATCH], receive_iov[MAX_BATCH];
  struct mmsghdr sends[MAX_BATCH] = {0}, receives[MAX_BATCH] = {0};
  for (long i = 0; i < batch; ++i) {
    memset(sent[i], i + 1, PAYLOAD);
    send_iov[i] = (struct iovec){sent[i], PAYLOAD};
    receive_iov[i] = (struct iovec){received[i], PAYLOAD};
    sends[i].msg_hdr.msg_iov = &send_iov[i];
    sends[i].msg_hdr.msg_iovlen = 1;
    receives[i].msg_hdr.msg_iov = &receive_iov[i];
    receives[i].msg_hdr.msg_iovlen = 1;
  }

  int iterations = (MIN_PACKETS + batch - 1) / batch;
  uint64_t start = nanoseconds();
  for (int i = 0; i < iterations; ++i) {
    if (sendmmsg(sender, sends, batch, 0) != batch ||
        recvmmsg(receiver, receives, batch, MSG_DONTWAIT, NULL) != batch) return 4;
  }
  uint64_t duration = nanoseconds() - start;
  for (long i = 0; i < batch; ++i) {
    if (sends[i].msg_len != PAYLOAD || receives[i].msg_len != PAYLOAD ||
        memcmp(sent[i], received[i], PAYLOAD)) return 5;
  }
  if (close(sender) || close(receiver)) return 6;
  printf("%llu,%lu\n", (unsigned long long)duration, (unsigned long)iterations * batch);
  return 0;
}
