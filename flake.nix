{
  description = "Nix Shared Library Cache Lookup PoC";

  inputs = {
    # Merge of https://github.com/NixOS/nixpkgs/pull/582116 (patchelf 0.19.3)
    # into staging. The toolchain is in the binary cache.
    nixpkgs.url = "github:NixOS/nixpkgs/34a330d911c886a9dc03e604025079859aedcf8c";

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
            inherit (inputs) nixpkgs;
            # bat is not in the binary cache and only prints failed patches.
            pkgs = pkgs // {
              bat = pkgs.writeShellScriptBin "bat" ''cat "''${@: -1}"'';
            };
            patches = [ ./patches/generate-ld-cache-hook.patch ];
          };
          pkgsPatched = import patchedNixpkgs { inherit (pkgs.stdenv.hostPlatform) system; };
        in
        {
          default = pkgs.callPackage ./package.nix { };

          hook = pkgs.callPackage ./hook.nix { plugin = packages.default; };

          file = pkgsPatched.file;
          file-audit = pkgsPatched.file.overrideAttrs (old: {
            nativeBuildInputs = old.nativeBuildInputs ++ [ packages.hook ];
          });
          bat = pkgsPatched.bat;
          bat-audit = pkgsPatched.bat.overrideAttrs (old: {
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
