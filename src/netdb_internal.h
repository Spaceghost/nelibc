#ifndef NELIBC_NETDB_INTERNAL_H
#define NELIBC_NETDB_INTERNAL_H

#include <stddef.h>
#include <stdio.h>

enum { NETDB_NAME_SIZE = 254, NETDB_ADDRESS_LIMIT = 48 };

struct nelibc_address {
  int family;
  unsigned int scope;
  unsigned char bytes[16];
};

struct nelibc_host_result {
  struct nelibc_address addresses[NETDB_ADDRESS_LIMIT];
  size_t count;
  char canonical[NETDB_NAME_SIZE];
};

int nelibc_address_parse(const char *text, struct nelibc_address *address);
int nelibc_dns_lookup(const char *name, int family, struct nelibc_host_result *result);
int nelibc_dns_reverse(const char *name, char canonical[NETDB_NAME_SIZE]);

/* Discard the remainder of an overlong line before parsing the next record. */
int nelibc_netdb_line(FILE *file, char *line, size_t size);

#endif
