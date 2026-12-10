{
  description = "Deterministic Rust";

  inputs = {
    nixpkgs.url = "github:NixOS/nixpkgs/nixos-unstable";
    flake-parts.url = "github:hercules-ci/flake-parts";
    fenix = {
      url = "github:nix-community/fenix";
      inputs.nixpkgs.follows = "nixpkgs";
    };
  };

  outputs = inputs @ { flake-parts, ... }:
    flake-parts.lib.mkFlake { inherit inputs; } {
      systems = [ "x86_64-linux" "aarch64-linux" "aarch64-darwin" ];

      perSystem = { system, ... }: let
        pkgs = inputs.nixpkgs.legacyPackages.${system};

        # Stable toolchain for regular tests
        stableToolchain = inputs.fenix.packages.${system}.stable.withComponents [
          "cargo"
          "clippy"
          "rust-analyzer"
          "rust-src"
          "rust-std"
          "rustc"
          "rustfmt"
        ];

        # Toolchain of `rust-version` in Cargo.toml. Changing it requires to update sha256, which is
        # printed by the resulting hash mismatch
        msrvToolchain = (inputs.fenix.packages.${system}.toolchainOf {
          channel = (builtins.fromTOML (builtins.readFile ./Cargo.toml)).package.rust-version;
          sha256 = "0nmxqk40gn99i4r3n6gdnhgabflai461vjxsf8vydxzs4fbng5jm";
        }).minimalToolchain;

        # Nightly toolchain for Miri
        nightlyToolchain = inputs.fenix.packages.${system}.latest.withComponents [
          "cargo"
          "rustc"
          "rust-src"
          "miri"
        ];

        # Helper function to create shell scripts with error handling
        writeShellScriptWithError = name: script:
          toString (pkgs.writeShellScript name ''
            set -e
            export PATH="${pkgs.gcc}/bin:${pkgs.busybox}/bin"
            ${script}
          '');

        # Pure package for miri (built in sandbox)
        miriTestPure = pkgs.writeShellApplication {
          name = "miri-pure";
          runtimeInputs = [ nightlyToolchain pkgs.gcc ];

          text = ''
            # MIRI_SYSROOT needs to be writable - use a cache directory
            # cargo miri setup will create the sysroot here
            export MIRI_SYSROOT="''${MIRI_SYSROOT:-$HOME/.cache/miri}"
            mkdir -p "$MIRI_SYSROOT"
            cargo miri setup
            cargo miri test
          '';
        };
      in {
        devShells.default = pkgs.mkShell {
          buildInputs = [ stableToolchain pkgs.gcc ];
        };

        # Miri devShell with nightly
        devShells.miri = pkgs.mkShell {
          buildInputs = [ nightlyToolchain pkgs.gcc ];
        };

        # Apps for CI/local execution
        apps.test = {
          type = "app";
          program = writeShellScriptWithError "test" ''
            export PATH="${msrvToolchain}/bin:$PATH"
            cargo test
          '';
        };

        apps.test-all-features = {
          type = "app";
          program = writeShellScriptWithError "test-all-features" ''
            export PATH="${stableToolchain}/bin:$PATH"
            cargo test --all-features
          '';
        };

        # Publishes minfac to crates.io.
        # Extra arguments are passed to cargo, e.g. `nix run .#publish -- --dry-run`.
        # If RELEASE_TAG is set (CI), it must match the crate version, e.g. `v0.1.7`.
        apps.publish = {
          type = "app";
          program = writeShellScriptWithError "publish" ''
            set -o pipefail
            export PATH="${stableToolchain}/bin:${pkgs.jq}/bin:$PATH"
            # `cargo metadata --no-deps` works without Cargo.lock, which isn't committed
            version=$(cargo metadata --no-deps --format-version 1 | jq -r '.packages[] | select(.name == "minfac") | .version')
            if [ -z "$version" ]; then
              echo "Could not determine the crate version" >&2
              exit 1
            fi
            if [ -n "''${RELEASE_TAG:-}" ] && [ "$RELEASE_TAG" != "v$version" ]; then
              echo "Tag '$RELEASE_TAG' does not match crate version '$version'" >&2
              exit 1
            fi
            cargo publish "$@"
          '';
        };

        # Pure package for miri (built in sandbox)
        packages.miri-pure = miriTestPure;

        # App that uses the pure package (built in sandbox when run)
        # When you run `nix run .#miri`, it will build the pure package first
        apps.miri = {
          type = "app";
          program = "${miriTestPure}/bin/miri-pure";
        };
      };
    };
}
