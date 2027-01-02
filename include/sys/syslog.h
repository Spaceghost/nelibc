#ifndef NELIBC_SYS_SYSLOG_WRAPPER_H
#define NELIBC_SYS_SYSLOG_WRAPPER_H

#ifdef NELIBC_STANDALONE
#include <syslog.h>
#else
#include_next <sys/syslog.h>
#endif
#endif
