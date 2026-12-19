# Programs that need 1 to N libraries, each library in its own run-path
# directory, to find how many libraries it takes for the plugin to pay off.
{
  lib,
  runCommandCC,
  patchelf,
  python3,
  plugin,
  counts ? [
    1
    2
    4
    6
    8
    12
    16
    24
    32
    48
    64
    96
    128
  ],
}:
runCommandCC "nix-cache-lookup-bench"
  {
    nativeBuildInputs = [ patchelf ];
    meta.mainProgram = "nix-cache-lookup-bench";
  }
  ''
    share=$out/share/nix-cache-lookup-bench
    mkdir -p $out/bin $share/lib

    ln -s ${plugin}/lib/libnix_cache_lookup.so $share/plugin.so

    # Does nothing, to measure what auditing costs by itself
    cat > null.c <<'END'
    unsigned int la_version(unsigned int v) { return v; }
    unsigned int la_objopen(void *map, long lmid, unsigned long *cookie) { return 0; }
    char *la_objsearch(const char *name, unsigned long *cookie, unsigned int flag) {
      return (char *)name;
    }
    END
    $CC -O2 -shared -nostdlib -o $share/null.so null.c

    for i in $(seq ${toString (lib.foldl' lib.max 0 counts)}); do
      mkdir $share/lib/$i
      echo "int f$i(void) { return $i; }" > f.c
      $CC -O2 -shared -Wl,-soname,libf$i.so -o $share/lib/$i/libf$i.so f.c
    done

    for n in ${toString counts}; do
      dir=$share/programs/$n
      mkdir -p $dir
      rpath=
      libs=
      {
        for i in $(seq $n); do
          rpath+=:$share/lib/$i
          libs+=" $share/lib/$i/libf$i.so"
          echo "int f$i(void);"
        done
        echo "int main(void) { int s = 0;"
        for i in $(seq $n); do echo "s += f$i();"; done
        echo "return s == 0; }"
      } > main.c
      $CC -O2 -o main main.c $libs -Wl,--enable-new-dtags,-rpath,''${rpath#:}

      cp main $dir/plain
      patchelf --build-resolution-cache $dir/plain

      cp main $dir/tagged
      patchelf --set-audit ${plugin}/lib/libnix_cache_lookup.so --build-resolution-cache $dir/tagged

      # Every library by its absolute path, so the loader never searches
      cp main $dir/absolute
      args=()
      for needed in $(patchelf --print-needed main); do
        for d in $(patchelf --print-rpath main | tr : ' '); do
          if [ -e $d/$needed ]; then
            args+=(--replace-needed $needed $d/$needed)
            break
          fi
        done
      done
      patchelf "''${args[@]}" $dir/absolute
    done

    { echo "#!${python3.interpreter} -I"; cat ${./bench.py}; } > $out/bin/nix-cache-lookup-bench
    chmod +x $out/bin/nix-cache-lookup-bench
  ''
