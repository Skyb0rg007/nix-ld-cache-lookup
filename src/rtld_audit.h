/* The parts of glibc's <link.h> that we need, as it conflicts with nolibc. */
#pragma once

#include <linux/elf.h>
#include <stdint.h>

#if __SIZEOF_POINTER__ == 8
#define ElfW(type) Elf64_##type
#else
#define ElfW(type) Elf32_##type
#endif

#ifndef DT_RUNPATH
#define DT_RUNPATH 29
#endif

#define LM_ID_BASE 0
#define LA_SER_ORIG 1

typedef long Lmid_t;

struct link_map {
  ElfW(Addr) l_addr;
  char *l_name;
  ElfW(Dyn) *l_ld;
  struct link_map *l_next, *l_prev;
};

unsigned int la_version(unsigned int version);
unsigned int la_objopen(struct link_map *map, Lmid_t lmid, uintptr_t *cookie);
char *la_objsearch(const char *name, uintptr_t *cookie, unsigned int flag);
