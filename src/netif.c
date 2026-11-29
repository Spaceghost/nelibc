#include <errno.h>
#include <limits.h>
#include <linux/sockios.h>
#include <net/if.h>
#include <string.h>
#include <sys/ioctl.h>
#include <sys/socket.h>
#include <unistd.h>

static int interface_request(unsigned long operation, struct ifreq *request)
{
  int fd = socket(AF_INET, SOCK_DGRAM | SOCK_CLOEXEC, 0);
  if (fd < 0) return -1;
  int status = ioctl(fd, operation, request);
  int error = errno;
  close(fd);
  if (status < 0) errno = error;
  return status;
}

unsigned int if_nametoindex(const char *name)
{
  size_t length = strnlen(name, IF_NAMESIZE);
  if (!length || length == IF_NAMESIZE) {
    errno = ENODEV;
    return 0;
  }
  struct ifreq request = {0};
  memcpy(request.ifr_name, name, length + 1);
  if (interface_request(SIOCGIFINDEX, &request) < 0) return 0;
  return request.ifr_ifindex;
}

char *if_indextoname(unsigned int index, char *name)
{
  if (!index || index > INT_MAX) {
    errno = ENXIO;
    return NULL;
  }
  struct ifreq request = {.ifr_ifindex = index};
  if (interface_request(SIOCGIFNAME, &request) < 0) {
    if (errno == ENODEV) errno = ENXIO;
    return NULL;
  }
  size_t length = strnlen(request.ifr_name, IF_NAMESIZE - 1);
  memcpy(name, request.ifr_name, length);
  name[length] = 0;
  return name;
}
