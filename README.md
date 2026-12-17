# Nix Dynamic Loader Cache Lookup via `LD_AUDIT`

This is a proof-of-concept of using an `LD_AUDIT` plugin to parse the
[dynamic linker cache](https://github.com/NixOS/nixpkgs/pull/535735)
that [`patchelf`](https://github.com/nixos/patchelf) can create.

## Unfinished Parts

- Programs with only a few libraries start slightly slower
- 32-bit programs print a warning, because they can't load the 64-bit plugin
- Barely tested on anything but x86_64

## How to Try

```console
$ nix develop

$ file --version
... you will see debug output from the LD_AUDIT plugin ...
```

Unset `NIX_LD_CACHE_DEBUG` to disable the debug output.

Run the tests with `nix flake check`.
