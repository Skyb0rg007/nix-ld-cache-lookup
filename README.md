# Nix Dynamic Loader Cache Lookup via `LD_AUDIT`

This is a proof-of-concept of using an `LD_AUDIT` plugin to parse the
[dynamic linker cache](https://github.com/NixOS/nixpkgs/pull/535735)
that [`patchelf`](https://github.com/nixos/patchelf) can create.

## Unfinished Parts

- Programs with only a few libraries start slightly slower
- 32-bit programs print a warning when they are tagged with the 64-bit plugin
- Barely tested on anything but x86_64

## How to Try

```console
$ nix develop

$ file --version
... you will see debug output from the LD_AUDIT plugin ...
```

Unset `NIX_LD_CACHE_DEBUG` to disable the debug output.

## Using It in a Package

Add `packages.hook` to `nativeBuildInputs`. It sets `DT_AUDIT` on every
executable in the outputs, so they load the plugin without `LD_AUDIT`.
To tag only some executables, set `dontNixLdCacheAudit = true` and call
`nixLdCacheAudit $out/bin/foo` in `postFixup`.

Other programs with the cache note can load the plugin through
`LD_AUDIT`:

```console
$ plugin=$(nix build --no-link --print-out-paths)/lib/libnix_cache_lookup.so
$ LD_AUDIT=$plugin $(nix build --no-link --print-out-paths .#file.out)/bin/file --version
```

Run the tests with `nix flake check`.
