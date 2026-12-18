{
  makeSetupHook,
  replaceVars,
  fetchpatch2,
  patchelf,
  plugin,
}:
let
  patchelf' = patchelf.overrideAttrs (old: {
    patches = old.patches or [ ] ++ [
      (fetchpatch2 {
        name = "patchelf-set-audit.patch";
        url = "https://github.com/Skyb0rg007/patchelf/commit/8d9e63a85dcfbc2386c12c637e73c18f72f4a6da.patch?full_index=1";
        includes = [ "src/*" ];
        hash = "sha256-6iH0C1l1pYHTWVogSkOpRiZpXCfpuEARMBKRxHZ1RDQ=";
      })
    ];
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
