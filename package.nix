{
  lib,
  stdenv,
  meson,
  ninja,
}:
stdenv.mkDerivation {
  pname = "ld-audit-nix-cache-lookup";
  version = "0.2.0";

  src = ./src;

  strictDeps = true;
  nativeBuildInputs = [
    meson
    ninja
  ];

  # Must not depend on a specific glibc.
  allowedReferences = [ ];

  meta = {
    license = lib.licenses.mit;
    platforms = lib.platforms.linux;
  };
}
