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

## Benchmark

`nix run .#bench` times programs that need from 1 to 128 libraries, each
in its own run-path directory, with and without the plugin. It prints
how many libraries it takes before the plugin is faster:

- `plain`: no audit module, so the loader searches the run path
- `null`: an audit module that does nothing, so the cost of auditing alone
- `LD_AUDIT`, `DT_AUDIT`: the plugin, loaded either way
- `absolute`: every library by its absolute path, so nothing is searched

The `failed lookups` column comes from `LD_DEBUG=libs`. It's the number to
compare with real programs, since how many lookups fail depends on how
long the run path is, not only on the number of libraries:

```console
$ LD_DEBUG=libs some-program 2>&1 | awk '/trying file=/ { t++ } /find library=/ { f++ } END { print t - f }'
```
