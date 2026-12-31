#define _GNU_SOURCE
#include <signal.h>
#include <unistd.h>
#include "profile_bench.h"

/* Keep the signal blocked throughout. Each timed wait must return exactly
 * the value from this iteration, with no signal left for the next one. */
static int round_trip(pid_t self, int signo, const sigset_t *set, int value)
{
  struct timespec poll = {0, 0};
  siginfo_t info;
  return !sigqueue(self, signo, (union sigval){.sival_int = value}) &&
         sigtimedwait(set, &info, &poll) == signo &&
         info.si_code == SI_QUEUE && info.si_pid == self &&
         info.si_value.sival_int == value;
}

int main(void)
{
  int signo = SIGRTMAX;
  pid_t self = getpid();
  sigset_t one, other, tmp, previous;
  if (sigemptyset(&one) || sigaddset(&one, signo) ||
      sigemptyset(&other) || sigaddset(&other, SIGUSR1) ||
      sigprocmask(SIG_BLOCK, &one, &previous)) return 1;
  SAMPLE("clear-check", 600000, !sigemptyset(&tmp) && sigisemptyset(&tmp));
  SAMPLE("union-member", 600000, !sigorset(&tmp, &one, &other) && sigismember(&tmp, signo) == 1);
  SAMPLE("mask-query", 40000, !sigprocmask(SIG_SETMASK, NULL, &tmp) && sigismember(&tmp, signo) == 1);
  SAMPLE("queue-wait", 6000, round_trip(self, signo, &one, i));
  return sigprocmask(SIG_SETMASK, &previous, NULL) != 0;
}
