{
  description = "Nix Shared Library Cache Lookup PoC";

  inputs = {
    # staging-next, which has patchelf 0.19.3 from
    # https://github.com/NixOS/nixpkgs/pull/582116 and is in the binary cache.
    nixpkgs.url = "github:NixOS/nixpkgs/dd6af258c4466f729147bc7fb4d6600f49114e6a";

    nixpkgs-patcher.url = "github:gepbird/nixpkgs-patcher";
  };

  outputs =
    inputs:
    let
      forAllSystems =
        f:
        inputs.nixpkgs.lib.genAttrs [ "x86_64-linux" "aarch64-linux" ] (
          system: f inputs.nixpkgs.legacyPackages.${system} inputs.self.packages.${system}
        );
    in
    {
      packages = forAllSystems (
        pkgs: packages:
        let
          patchedNixpkgs = inputs.nixpkgs-patcher.lib.patchNixpkgs {
            inherit pkgs;
            inherit (inputs) nixpkgs;
            patches = [ ./patches/generate-ld-cache-hook.patch ];
          };
          pkgsPatched = import patchedNixpkgs { inherit (pkgs.stdenv.hostPlatform) system; };
        in
        {
          default = pkgs.callPackage ./package.nix { };

          hook = pkgs.callPackage ./hook.nix { plugin = packages.default; };

          bench = pkgs.callPackage ./bench.nix {
            plugin = packages.default;
            inherit (packages.hook) patchelf;
          };

          file = pkgsPatched.file;
          file-audit = pkgsPatched.file.overrideAttrs (old: {
            nativeBuildInputs = old.nativeBuildInputs ++ [ packages.hook ];
          });
          bat = pkgsPatched.bat;
          bat-audit = pkgsPatched.bat.overrideAttrs (old: {
            nativeBuildInputs = old.nativeBuildInputs ++ [ packages.hook ];
          });
          devenv = pkgsPatched.devenv;
          devenv-audit = pkgsPatched.devenv.overrideAttrs (old: {
            nativeBuildInputs = old.nativeBuildInputs ++ [ packages.hook ];
          });
        }
      );

      devShells = forAllSystems (
        pkgs: packages: {
          default = pkgs.mkShellNoCC {
            packages = [ packages.file-audit ];

            env.NIX_LD_CACHE_DEBUG = "1";
          };
        }
      );

      checks = forAllSystems (
        pkgs: packages: {
          default = pkgs.callPackage ./tests.nix {
            plugin = packages.default;
            inherit (packages.hook) patchelf;
          };
        }
      );
    };
}
