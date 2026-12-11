#define _GNU_SOURCE
#include <errno.h>
#include <fcntl.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <unistd.h>

int main(void)
{
  int fd = posix_openpt(O_RDWR | O_NOCTTY);
  if (fd < 0) return 1;
  errno = 0;
  int result = grantpt(fd);
  printf("grant-valid,%d,%d\n", result, errno);
  if (result) return 2;
  errno = 0;
  result = unlockpt(fd);
  printf("unlock-valid,%d,%d\n", result, errno);
  if (result) return 3;
  char name[64];
  errno = 0;
  result = ptsname_r(fd, name, sizeof name);
  printf("name-r-valid,%d,%d,%d\n", result, errno,
         result == 0 && strncmp(name, "/dev/pts/", 9) == 0);
  if (result) return 4;
  errno = 0;
  char *shared = ptsname(fd);
  printf("name-valid,%d,%d,%d\n", shared != NULL, errno,
         shared && strcmp(shared, name) == 0);
  if (!shared) return 5;
  char small[2] = {(char)0xa5, (char)0xa5};
  errno = 0;
  result = ptsname_r(fd, small, 1);
  printf("name-r-small,%d,%d,%u,%u\n", result, errno,
         (unsigned char)small[0], (unsigned char)small[1]);
  close(fd);

  errno = 0;
  result = grantpt(-1);
  printf("grant-bad,%d,%d\n", result, errno);
  int ordinary = open("/dev/null", O_RDONLY);
  if (ordinary < 0) return 6;
  errno = 0;
  result = grantpt(ordinary);
  printf("grant-ordinary,%d,%d\n", result, errno);
  errno = 0;
  result = ptsname_r(ordinary, name, sizeof name);
  printf("name-r-ordinary,%d,%d\n", result, errno);
  close(ordinary);
  errno = 0;
  result = unlockpt(-1);
  printf("unlock-bad,%d,%d\n", result, errno);
  errno = 0;
  result = ptsname_r(-1, name, sizeof name);
  printf("name-r-bad,%d,%d\n", result, errno);
  errno = 0;
  shared = ptsname(-1);
  printf("name-bad,%d,%d\n", shared != NULL, errno);
  errno = 0;
  result = posix_openpt(-1);
  printf("open-bad,%d,%d\n", result < 0, errno);
  if (result >= 0) close(result);
  return 0;
}
