/*
 * This plugin is loaded into programs that use arbitrary glibc versions, so it
 * can't link against libc. Use nolibc instead.
 */
#include "nolibc.h"

#include <linux/auxvec.h>

#include "rtld_audit.h"

#define MAX_PHDRS 64

#define NOTE_NAME "NixOS"
#define NOTE_TYPE 0x63a86cb6U

/* glibc initializes cookies to a pointer, so mark the ones we have set. */
#define COOKIE_HAS_CACHE ((uintptr_t)1)

#define ALIGN_UP(x, align) (((x) + (align) - 1) & ~((uint64_t)(align) - 1))

static bool debug;
static bool enabled;
static const ElfW(Phdr) *main_phdr;
static size_t main_phnum;
static char *library_path;

static size_t length_until(const char *s, const char *separators) {
  size_t len = 0;

  while (s[len] && !strchr(separators, s[len]))
    len++;
  return len;
}

static void log_lookup(const char *name, const char *result) {
  const char *parts[] = {"nix-ld-cache: ", name, " -> ",
                         result ? result : "NOTFOUND", "\n"};

  if (!debug)
    return;

  for (size_t i = 0; i < sizeof(parts) / sizeof(parts[0]); i++)
    write(STDERR_FILENO, parts[i], strlen(parts[i]));
}

static bool is_mapped(const ElfW(Phdr) *phdr, size_t phnum,
                      const ElfW(Phdr) *segment) {
  for (size_t i = 0; i < phnum; i++) {
    if (phdr[i].p_type == PT_LOAD && phdr[i].p_vaddr <= segment->p_vaddr &&
        segment->p_vaddr + segment->p_memsz <=
            phdr[i].p_vaddr + phdr[i].p_memsz)
      return true;
  }
  return false;
}

static const char *find_cache_in_notes(const char *notes, size_t size,
                                       size_t align) {
  uint64_t pos = 0;

  while (pos + sizeof(ElfW(Nhdr)) <= size) {
    const ElfW(Nhdr) *note = (const void *)(notes + pos);
    const char *name = (const char *)(note + 1);
    uint64_t desc = ALIGN_UP(pos + sizeof(*note) + note->n_namesz, align);
    uint64_t end = desc + note->n_descsz;

    if (end > size)
      return NULL;

    if (note->n_type == NOTE_TYPE && note->n_namesz == sizeof(NOTE_NAME) &&
        memcmp(name, NOTE_NAME, sizeof(NOTE_NAME)) == 0) {
      /* The parser relies on the terminating empty string. */
      if (note->n_descsz > 2 && !notes[end - 1] && !notes[end - 2])
        return notes + desc;
      return NULL;
    }

    pos = ALIGN_UP(end, align);
  }
  return NULL;
}

static const char *find_cache(ElfW(Addr) load_base, const ElfW(Phdr) *phdr,
                              size_t phnum) {
  for (size_t i = 0; i < phnum; i++) {
    if (phdr[i].p_type != PT_NOTE || !is_mapped(phdr, phnum, &phdr[i]))
      continue;

    const char *cache =
        find_cache_in_notes((const char *)(load_base + phdr[i].p_vaddr),
                            phdr[i].p_memsz, phdr[i].p_align == 8 ? 8 : 4);
    if (cache)
      return cache;
  }
  return NULL;
}

/* patchelf may move the program headers, so they can't be found in memory. */
static size_t read_phdrs(const char *path, ElfW(Phdr) *phdr) {
  ElfW(Ehdr) ehdr;
  size_t phnum = 0;
  int fd = open(path, O_RDONLY | O_CLOEXEC);

  if (fd < 0)
    return 0;

  if (pread(fd, &ehdr, sizeof(ehdr), 0) == sizeof(ehdr) &&
      ehdr.e_phnum <= MAX_PHDRS) {
    ssize_t size = ehdr.e_phnum * sizeof(*phdr);

    if (pread(fd, phdr, size, ehdr.e_phoff) == size)
      phnum = ehdr.e_phnum;
  }

  close(fd);
  return phnum;
}

static bool has_run_path(const struct link_map *map) {
  for (const ElfW(Dyn) *dyn = map->l_ld; dyn && dyn->d_tag != DT_NULL; dyn++) {
    if (dyn->d_tag == DT_RUNPATH || dyn->d_tag == DT_RPATH)
      return true;
  }
  return false;
}

static bool may_exist(const char *dir, size_t dir_len, const char *name) {
  char path[PATH_MAX];
  size_t name_len = strlen(name);

  if (dir_len + 1 + name_len >= sizeof(path))
    return true;

  memcpy(path, dir, dir_len);
  path[dir_len] = '/';
  memcpy(path + dir_len + 1, name, name_len + 1);

  int err = _sys_faccessat(AT_FDCWD, path, R_OK, 0);
  return err != -ENOENT && err != -ENOTDIR;
}

/* If in doubt, this returns true and we let the loader search. */
static bool may_contain(const char *dir, size_t dir_len, const char *name) {
  /* The loader would have to expand $ORIGIN. */
  if (memchr(dir, '$', dir_len))
    return true;

  if (dir_len == 0) {
    dir = ".";
    dir_len = 1;
  }

  return may_exist(dir, dir_len, name) ||
         may_exist(dir, dir_len, "glibc-hwcaps");
}

static bool library_path_may_contain(const char *name) {
  const char *dir = library_path;

  while (dir) {
    size_t len = length_until(dir, ":;");

    if (may_contain(dir, len, name))
      return true;
    dir = dir[len] ? dir + len + 1 : NULL;
  }
  return false;
}

/*
 * The cache is a sequence of NUL-terminated (needed, path-list) string pairs,
 * followed by an empty string.
 */
static const char *find_path_list(const char *cache, const char *name) {
  while (*cache) {
    const char *paths = cache + strlen(cache) + 1;

    if (!*paths)
      return NULL;
    if (strcmp(cache, name) == 0)
      return paths;
    cache = paths + strlen(paths) + 1;
  }
  return NULL;
}

/*
 * Path-list elements are either =<absolute-path> for a resolved library or
 * ?<dir> for a directory that has to be searched at runtime.
 */
static const char *resolve(const char *paths, const char *name) {
  /* The loader copies this and doesn't call us concurrently. */
  static char result[PATH_MAX];

  while (paths) {
    size_t len = length_until(paths, ":");

    if (paths[0] == '=' && len <= sizeof(result)) {
      memcpy(result, paths + 1, len - 1);
      result[len - 1] = '\0';
      if (access(result, R_OK) == 0)
        return result;
    } else if (paths[0] != '?' || may_contain(paths + 1, len - 1, name)) {
      return NULL;
    }

    paths = paths[len] ? paths + len + 1 : NULL;
  }
  return NULL;
}

__attribute__((constructor)) static void init(int argc, char **argv,
                                              char **envp) {
  const char *env_library_path = "";
  bool has_interpreter = false;
  bool secure = false;

  (void)argc;
  (void)argv;

  for (; *envp; envp++) {
    if (strncmp(*envp, "LD_LIBRARY_PATH=", 16) == 0)
      env_library_path = *envp + 16;
    if (strncmp(*envp, "NIX_LD_CACHE_DEBUG=", 19) == 0)
      debug = true;
  }

  /* The auxiliary vector follows the environment. */
  for (unsigned long *aux = (unsigned long *)(envp + 1); aux[0] != AT_NULL;
       aux += 2) {
    switch (aux[0]) {
    case AT_PHDR:
      main_phdr = (const void *)aux[1];
      break;
    case AT_PHNUM:
      main_phnum = aux[1];
      break;
    case AT_BASE:
      has_interpreter = aux[1] != 0;
      break;
    case AT_SECURE:
      secure = aux[1] != 0;
      break;
    }
  }

  /* We can't see the options of `ld.so --library-path ... program`. */
  enabled = main_phdr && has_interpreter && !secure;

  /* Programs may overwrite their environment, so we need a copy. */
  if (*env_library_path) {
    size_t size = strlen(env_library_path) + 1;

    library_path = mmap(NULL, size, PROT_READ | PROT_WRITE,
                        MAP_PRIVATE | MAP_ANONYMOUS, -1, 0);
    if (library_path == MAP_FAILED)
      enabled = false;
    else
      memcpy(library_path, env_library_path, size);
  }
}

unsigned int la_version(unsigned int version) {
  /* Some architectures only accept the exact version of the loader. */
  return enabled ? version : 0;
}

unsigned int la_objopen(struct link_map *map, Lmid_t lmid, uintptr_t *cookie) {
  const char *cache = NULL;

  if (has_run_path(map)) {
    if (lmid == LM_ID_BASE && !map->l_prev) {
      cache = find_cache(map->l_addr, main_phdr, main_phnum);
    } else {
      ElfW(Phdr) phdr[MAX_PHDRS];
      size_t phnum = read_phdrs(map->l_name, phdr);

      cache = find_cache(map->l_addr, phdr, phnum);
    }
  }

  *cookie = cache ? (uintptr_t)cache | COOKIE_HAS_CACHE : 0;
  return 0;
}

char *la_objsearch(const char *name, uintptr_t *cookie, unsigned int flag) {
  if (flag != LA_SER_ORIG || !(*cookie & COOKIE_HAS_CACHE) || strchr(name, '/'))
    return (char *)name;

  const char *cache = (const char *)(*cookie & ~COOKIE_HAS_CACHE);
  const char *paths = find_path_list(cache, name);
  const char *result = NULL;

  /* We are called before the loader searches LD_LIBRARY_PATH. */
  if (paths && !library_path_may_contain(name))
    result = resolve(paths, name);

  log_lookup(name, result);
  return (char *)(result ? result : name);
}
