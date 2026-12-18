{
  lib,
  stdenv,
}:
stdenv.mkDerivation {
  pname = "ld-audit-nix-cache-lookup";
  version = "0.2.0";

  src = ./src;

  strictDeps = true;

  buildPhase = ''
    runHook preBuild
    $CC -std=gnu11 -O2 -Wall -Wextra -fPIC -shared \
      -ffreestanding -fno-stack-protector -nostdlib -isystem nolibc \
      -Wl,--no-undefined -Wl,--version-script=nix_cache_lookup.map \
      -o libnix_cache_lookup.so nix_cache_lookup.c
    runHook postBuild
  '';

  installPhase = ''
    runHook preInstall
    install -Dm755 -t $out/lib libnix_cache_lookup.so
    runHook postInstall
  '';

  # Must not depend on a specific glibc.
  allowedReferences = [ ];

  meta = {
    license = lib.licenses.mit;
    platforms = lib.platforms.linux;
  };
}
