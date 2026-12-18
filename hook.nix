{
  makeSetupHook,
  replaceVars,
  patchelf,
  plugin,
}:
let
  patchelf' = patchelf.overrideAttrs (old: {
    patches = old.patches or [ ] ++ [ ./patches/patchelf-set-audit.patch ];
  });
in
makeSetupHook {
  name = "nix-ld-cache-audit-hook";
  passthru.patchelf = patchelf';
} (
  replaceVars ./setup-hook.sh {
    patchelf = "${patchelf'}/bin/patchelf";
    plugin = "${plugin}/lib/libnix_cache_lookup.so";
  }
)
