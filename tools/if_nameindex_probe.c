#define _GNU_SOURCE
#include <net/if.h>
#include <stdio.h>
#include <string.h>

int main(void)
{
  struct if_nameindex *list = if_nameindex();
  if (!list) return 1;
  unsigned count = 0;
  for (const struct if_nameindex *item = list; item->if_index; ++item) {
    char name[IF_NAMESIZE];
    if (++count > 65536 || !item->if_name ||
        if_nametoindex(item->if_name) != item->if_index ||
        if_indextoname(item->if_index, name) != name ||
        strcmp(name, item->if_name)) {
      if_freenameindex(list);
      return 2;
    }
    printf("%u,%s\n", item->if_index, item->if_name);
  }
  int terminated = list[count].if_index == 0 && list[count].if_name == NULL;
  if_freenameindex(list);
  return count && terminated ? 0 : 3;
}
