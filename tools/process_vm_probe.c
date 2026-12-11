#define _GNU_SOURCE
#include <errno.h>
#include <stdio.h>
#include <string.h>
#include <sys/uio.h>
#include <sys/wait.h>
#include <unistd.h>

static void report_error(const char *name, ssize_t result)
{
  printf("%s,%ld,%d\n", name, (long)result, errno);
}

int main(void)
{
  char source[32] = "process-vm-read-and-write-data";
  char target[32] = {0};
  struct iovec local[2] = {{target, 16}, {target + 16, 16}};
  struct iovec remote[2] = {{source, 10}, {source + 10, 22}};
  pid_t self = getpid();

  ssize_t result = process_vm_readv(self, local, 2, remote, 2, 0);
  printf("read-self,%ld,%d\n", (long)result, memcmp(source, target, 32) == 0);
  if (result != 32 || memcmp(source, target, 32) != 0) return 1;

  memset(source, 0, sizeof source);
  result = process_vm_writev(self, local, 2, remote, 2, 0);
  printf("write-self,%ld,%d\n", (long)result, memcmp(source, target, 32) == 0);
  if (result != 32 || memcmp(source, target, 32) != 0) return 2;

  errno = 0;
  result = process_vm_readv(self, local, 2, remote, 2, 1);
  report_error("read-invalid-flags", result);
  errno = 0;
  result = process_vm_writev(self, local, 2, remote, 2, 1);
  report_error("write-invalid-flags", result);
  errno = 0;
  result = process_vm_readv(-1, local, 2, remote, 2, 0);
  report_error("read-invalid-pid", result);
  errno = 0;
  result = process_vm_writev(-1, local, 2, remote, 2, 0);
  report_error("write-invalid-pid", result);

  errno = 0;
  result = process_vm_readv(self, local, 0, remote, 0, 0);
  report_error("read-empty", result);
  errno = 0;
  result = process_vm_writev(self, local, 0, remote, 0, 0);
  report_error("write-empty", result);

  struct iovec partial_remote[2] = {{source, 16}, {(void *)1, 16}};
  errno = 0;
  result = process_vm_readv(self, local, 2, partial_remote, 2, 0);
  report_error("read-partial", result);
  errno = 0;
  result = process_vm_writev(self, local, 2, partial_remote, 2, 0);
  report_error("write-partial", result);

  char child_data[32] = "child-initial";
  char child_copy[32] = {0};
  char replacement[32] = "parent-wrote";
  int ready_pipe[2], done_pipe[2];
  if (pipe(ready_pipe) || pipe(done_pipe)) return 3;
  pid_t child = fork();
  if (child < 0) return 4;
  if (child == 0) {
    char token;
    close(ready_pipe[0]);
    close(done_pipe[1]);
    if (write(ready_pipe[1], "R", 1) != 1 ||
        read(done_pipe[0], &token, 1) != 1) _exit(5);
    volatile char *observed = child_data;
    int equal = 1;
    for (unsigned i = 0; i < sizeof child_data; ++i)
      if (observed[i] != replacement[i]) equal = 0;
    _exit(equal ? 0 : 6);
  }
  close(ready_pipe[1]);
  close(done_pipe[0]);
  char token;
  if (read(ready_pipe[0], &token, 1) != 1) return 5;
  struct iovec child_local = {child_copy, sizeof child_copy};
  struct iovec child_remote = {child_data, sizeof child_data};
  result = process_vm_readv(child, &child_local, 1, &child_remote, 1, 0);
  int child_read_ok = result == (ssize_t)sizeof child_copy &&
                      memcmp(child_copy, child_data, sizeof child_copy) == 0;
  printf("child-read,%d\n", child_read_ok);
  child_local.iov_base = replacement;
  result = process_vm_writev(child, &child_local, 1, &child_remote, 1, 0);
  int child_write_ok = result == (ssize_t)sizeof replacement;
  if (write(done_pipe[1], "D", 1) != 1) return 6;
  int status = 0;
  if (waitpid(child, &status, 0) != child) return 7;
  child_write_ok = child_write_ok && WIFEXITED(status) && WEXITSTATUS(status) == 0;
  printf("child-write,%d\n", child_write_ok);
  if (!child_read_ok || !child_write_ok) return 8;
  return 0;
}
