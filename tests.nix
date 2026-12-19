# The plugin must find the same libraries as the loader does without it.
{
  runCommandCC,
  patchelf,
  glibc,
  plugin,
}:
runCommandCC "nix-cache-lookup-tests" { nativeBuildInputs = [ patchelf ]; } ''
  plugin=${plugin}/lib/libnix_cache_lookup.so

  # outer/libouter.so needs inner/libinner.so
  mkdir inner outer override
  echo 'const char *inner(void) { return "inner"; }' > inner.c
  echo 'const char *inner(void); const char *outer(void) { return inner(); }' > outer.c
  echo 'const char *outer(void) { return "override"; }' > override.c
  $CC -shared -o inner/libinner.so inner.c
  $CC -shared -o outer/libouter.so outer.c -Linner -linner -Wl,-rpath,$PWD/inner
  $CC -shared -o override/libouter.so override.c
  patchelf --build-resolution-cache outer/libouter.so

  cat > main.c <<'END'
  #define _GNU_SOURCE
  #include <dlfcn.h>
  #include <stdio.h>
  const char *outer(void);
  int main(void) {
    Dl_info info;
    dladdr(dlsym(RTLD_DEFAULT, "outer"), &info);
    printf("%s from %s\n", outer(), info.dli_fname);
  }
  END

  # An audit plugin with a library that calls dlopen()
  echo '#include <dlfcn.h>
    int helper(void) { return dlopen("libinner.so", RTLD_NOW) != 0; }' > helper.c
  echo 'int helper(void);
    unsigned int la_version(unsigned int version) { return version; }
    void la_preinit(void *cookie) { if (!helper()) __builtin_trap(); }' > other.c
  $CC -shared -o libhelper.so helper.c -Wl,-rpath,$PWD/inner
  $CC -shared -o other.so other.c -L. -lhelper -Wl,-rpath,$PWD

  # Usage: check <expected log line or empty> <command...>
  check() {
    local log=$1
    shift
    echo "Checking: $*"
    env "$@" > expected
    env LD_AUDIT=''${audit:-$plugin} NIX_LD_CACHE_DEBUG=1 "$@" > actual 2> log
    cat actual log
    diff expected actual
    if [ -n "$log" ]; then grep -F "$log" log; else [ ! -s log ]; fi
  }

  for kind in pie no-pie; do
    $CC -$kind -o $kind main.c -Louter -louter -Wl,-rpath-link,inner \
      -Wl,-rpath,$PWD/hint:$PWD/outer
    patchelf --build-resolution-cache $kind

    check "libouter.so -> $PWD/outer/libouter.so" ./$kind
    check "libinner.so -> $PWD/inner/libinner.so" ./$kind

    check "libouter.so -> NOTFOUND" LD_LIBRARY_PATH=/missing:$PWD/override ./$kind
    check "libouter.so -> NOTFOUND" LD_LIBRARY_PATH='$ORIGIN/override' ./$kind
    (cd override; check "libouter.so -> NOTFOUND" LD_LIBRARY_PATH=: ../$kind)
    check "libouter.so -> $PWD/outer" LD_LIBRARY_PATH=/missing:$PWD/inner ./$kind
    check "" ${glibc}/lib/ld-linux-*.so.* --library-path override ./$kind

    audit=$plugin:$PWD/other.so check "libouter.so -> $PWD/outer" ./$kind
    audit=$PWD/other.so:$plugin check "libouter.so -> $PWD/outer" ./$kind

    # Created after the cache
    cp -r override hint
    check "libouter.so -> NOTFOUND" ./$kind
    rm -r hint
    mkdir -p hint/glibc-hwcaps
    check "libouter.so -> NOTFOUND" ./$kind
    rm -r hint

    # The cached path doesn't exist anymore
    mv outer moved
    check "libouter.so -> NOTFOUND" LD_LIBRARY_PATH=moved ./$kind
    mv moved outer

    # Programs can load the plugin through DT_AUDIT instead of LD_AUDIT
    $CC -$kind -o tagged-$kind main.c -Louter -louter -Wl,-rpath-link,inner -Wl,-rpath,$PWD/outer
    patchelf --set-audit $plugin --build-resolution-cache tagged-$kind
    ./$kind > expected
    NIX_LD_CACHE_DEBUG=1 ./tagged-$kind > actual 2> log
    cat actual log
    diff expected actual
    grep -F "libouter.so -> $PWD/outer/libouter.so" log
    check "libouter.so -> $PWD/outer/libouter.so" ./tagged-$kind
  done

  # The headers of based/libouter.so aren't at its load base
  mkdir based
  $CC -shared -o based/libouter.so outer.c -Linner -linner -Wl,-rpath,$PWD/inner \
    -Wl,-Ttext-segment=0x40000000
  patchelf --build-resolution-cache based/libouter.so
  $CC -o based-main main.c -Lbased -louter -Wl,-rpath-link,inner -Wl,-rpath,$PWD/based
  patchelf --build-resolution-cache based-main
  check "libinner.so -> $PWD/inner/libinner.so" ./based-main

  # Looked up in a different order than the cache is sorted
  for lib in zeta alpha mid; do
    mkdir -p many/$lib
    echo "int $lib(void) { return 0; }" > $lib.c
    $CC -shared -Wl,-soname,lib$lib.so -o many/$lib/lib$lib.so $lib.c
  done
  echo 'int zeta(void), alpha(void), mid(void);
    int main(void) { return zeta() + alpha() + mid(); }' > many.c
  $CC -o many-main many.c many/zeta/libzeta.so many/alpha/libalpha.so many/mid/libmid.so \
    -Wl,-rpath,$PWD/many/zeta:$PWD/many/alpha:$PWD/many/mid
  patchelf --build-resolution-cache many-main
  for lib in zeta alpha mid; do
    check "lib$lib.so -> $PWD/many/$lib/lib$lib.so" ./many-main
  done

  touch $out
''
