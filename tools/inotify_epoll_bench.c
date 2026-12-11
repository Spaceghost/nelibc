#define _GNU_SOURCE
#include <fcntl.h>
#include <stdio.h>
#include <stdlib.h>
#include <sys/epoll.h>
#include <sys/inotify.h>
#include <time.h>
#include <unistd.h>

#define BATCH 64
#define BATCHES 400

static unsigned long long now_ns(void)
{
  struct timespec t;
  if (clock_gettime(CLOCK_MONOTONIC, &t)) return 0;
  return (unsigned long long)t.tv_sec * 1000000000ull + (unsigned long long)t.tv_nsec;
}

int main(int argc, char **argv)
{
  if (argc != 2) return 2;
  const char *scratch = getenv("TMPDIR");
  if (!scratch) scratch = "/tmp";
  char paths[BATCH][512];
  int fds[BATCH];
  for (int i = 0; i < BATCH; i++) {
    if (snprintf(paths[i], sizeof paths[i], "%s/inotify-bench-%d-XXXXXX",
                 scratch, i) >= (int)sizeof paths[i]) return 3;
    int file = mkstemp(paths[i]);
    if (file < 0 || close(file)) return 4;
  }

  const char *names[] = {"epoll_create", "inotify_init", "inotify_init1",
                         "inotify_add_watch", "inotify_rm_watch"};
  for (int kind = 0; kind < 5; kind++) {
    for (int sample = 0; sample < 5; sample++) {
      unsigned long long elapsed = 0;
      for (int batch = 0; batch < BATCHES; batch++) {
        int inotify = -1;
        if (kind >= 3) {
          inotify = inotify_init1(0);
          if (inotify < 0) return 5;
          if (kind == 4)
            for (int i = 0; i < BATCH; i++) {
              fds[i] = inotify_add_watch(inotify, paths[i], IN_MODIFY);
              if (fds[i] < 0) return 6;
            }
        }
        unsigned long long start = now_ns();
        for (int i = 0; i < BATCH; i++) {
          switch (kind) {
          case 0: fds[i] = epoll_create(1); break;
          case 1: fds[i] = inotify_init(); break;
          case 2: fds[i] = inotify_init1(IN_CLOEXEC | IN_NONBLOCK); break;
          case 3: fds[i] = inotify_add_watch(inotify, paths[i], IN_MODIFY); break;
          case 4: fds[i] = inotify_rm_watch(inotify, fds[i]); break;
          }
          if (fds[i] < 0) return 7;
        }
        elapsed += now_ns() - start;
        if (kind < 3)
          for (int i = 0; i < BATCH; i++) if (close(fds[i])) return 8;
        if (inotify >= 0 && close(inotify)) return 9;
      }
      printf("%s,%s,%d,%.3f\n", argv[1], names[kind], sample + 1,
             (double)elapsed / (BATCH * BATCHES));
    }
  }
  for (int i = 0; i < BATCH; i++) if (unlink(paths[i])) return 10;
  return 0;
}
