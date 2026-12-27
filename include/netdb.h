#ifndef NELIBC_NETDB_WRAPPER_H
#define NELIBC_NETDB_WRAPPER_H

#ifdef NELIBC_STANDALONE

#include <netinet/in.h>
#include <sys/socket.h>

#ifdef __cplusplus
extern "C" {
#endif

struct hostent {
  char *h_name;
  char **h_aliases;
  int h_addrtype;
  int h_length;
  char **h_addr_list;
};
#define h_addr h_addr_list[0]

struct netent {
  char *n_name;
  char **n_aliases;
  int n_addrtype;
  uint32_t n_net;
};

struct protoent {
  char *p_name;
  char **p_aliases;
  int p_proto;
};

struct servent {
  char *s_name;
  char **s_aliases;
  int s_port;
  char *s_proto;
};

struct addrinfo {
  int ai_flags;
  int ai_family;
  int ai_socktype;
  int ai_protocol;
  socklen_t ai_addrlen;
  struct sockaddr *ai_addr;
  char *ai_canonname;
  struct addrinfo *ai_next;
};

#define AI_PASSIVE 0x01
#define AI_CANONNAME 0x02
#define AI_NUMERICHOST 0x04
#define AI_V4MAPPED 0x08
#define AI_ALL 0x10
#define AI_ADDRCONFIG 0x20
#define AI_NUMERICSERV 0x400

#define EAI_BADFLAGS (-1)
#define EAI_NONAME (-2)
#define EAI_AGAIN (-3)
#define EAI_FAIL (-4)
#define EAI_NODATA (-5)
#define EAI_FAMILY (-6)
#define EAI_SOCKTYPE (-7)
#define EAI_SERVICE (-8)
#define EAI_MEMORY (-10)
#define EAI_SYSTEM (-11)
#define EAI_OVERFLOW (-12)

#define NI_NUMERICHOST 1
#define NI_NUMERICSERV 2
#define NI_NOFQDN 4
#define NI_NAMEREQD 8
#define NI_DGRAM 16
#define NI_NUMERICSCOPE 0x100
#define NI_MAXHOST 1025
#define NI_MAXSERV 32

#define NETDB_INTERNAL (-1)
#define NETDB_SUCCESS 0
#define HOST_NOT_FOUND 1
#define TRY_AGAIN 2
#define NO_RECOVERY 3
#define NO_DATA 4
#define NO_ADDRESS NO_DATA
int *__h_errno_location(void);
#define h_errno (*__h_errno_location())
const char *hstrerror(int error);
void herror(const char *prefix);

void sethostent(int stayopen);
void endhostent(void);
struct hostent *gethostent(void);
struct hostent *gethostbyname(const char *name);
struct hostent *gethostbyname2(const char *name, int family);
struct hostent *gethostbyaddr(const void *addr, socklen_t length, int family);
int gethostent_r(struct hostent *entry, char *buffer, size_t size,
                 struct hostent **result, int *error);
int gethostbyname_r(const char *name, struct hostent *entry, char *buffer,
                    size_t size, struct hostent **result, int *error);
int gethostbyname2_r(const char *name, int family, struct hostent *entry,
                     char *buffer, size_t size, struct hostent **result, int *error);
int gethostbyaddr_r(const void *addr, socklen_t length, int family,
                    struct hostent *entry, char *buffer, size_t size,
                    struct hostent **result, int *error);

void setnetent(int stayopen);
void endnetent(void);
struct netent *getnetent(void);
struct netent *getnetbyname(const char *name);
struct netent *getnetbyaddr(uint32_t net, int family);
int getnetent_r(struct netent *entry, char *buffer, size_t size,
                struct netent **result, int *error);
int getnetbyname_r(const char *name, struct netent *entry, char *buffer,
                   size_t size, struct netent **result, int *error);
int getnetbyaddr_r(uint32_t net, int family, struct netent *entry, char *buffer,
                   size_t size, struct netent **result, int *error);

void setprotoent(int stayopen);
void endprotoent(void);
struct protoent *getprotoent(void);
struct protoent *getprotobyname(const char *name);
struct protoent *getprotobynumber(int number);
int getprotoent_r(struct protoent *entry, char *buffer, size_t size, struct protoent **result);
int getprotobyname_r(const char *name, struct protoent *entry, char *buffer,
                     size_t size, struct protoent **result);
int getprotobynumber_r(int number, struct protoent *entry, char *buffer,
                       size_t size, struct protoent **result);

void setservent(int stayopen);
void endservent(void);
struct servent *getservent(void);
struct servent *getservbyname(const char *name, const char *proto);
struct servent *getservbyport(int port, const char *proto);
int getservent_r(struct servent *entry, char *buffer, size_t size, struct servent **result);
int getservbyname_r(const char *name, const char *proto, struct servent *entry,
                    char *buffer, size_t size, struct servent **result);
int getservbyport_r(int port, const char *proto, struct servent *entry,
                    char *buffer, size_t size, struct servent **result);

int getaddrinfo(const char *node, const char *service, const struct addrinfo *hints,
                struct addrinfo **result);
void freeaddrinfo(struct addrinfo *result);
const char *gai_strerror(int error);
int getnameinfo(const struct sockaddr *address, socklen_t length,
                char *host, socklen_t host_length, char *service,
                socklen_t service_length, int flags);

#ifdef __cplusplus
}
#endif

#else

#include_next <netdb.h>

#endif

#endif
