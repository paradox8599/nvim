{
  description = "astronvim config";

  inputs = {
    nixpkgs.url = "github:NixOS/nixpkgs/nixos-unstable";
    flake-utils.url = "github:numtide/flake-utils";
    rust-overlay.url = "github:oxalica/rust-overlay";
    rust-overlay.inputs.nixpkgs.follows = "nixpkgs";
  };

  outputs =
    {
      nixpkgs,
      rust-overlay,
      flake-utils,
      ...
    }:
    flake-utils.lib.eachDefaultSystem (
      system:
      let
        name = "paradox8599-astronvim";

        overlays = [ (import rust-overlay) ];
        pkgs = import nixpkgs { inherit system overlays; };

        nightly = true;
        extensions = [
          "clippy"
          "rustfmt"
          "rust-src"
          "rust-docs"
          "rust-analyzer"
        ];

        rustToolchain =
          if nightly then
            pkgs.rust-bin.selectLatestNightlyWith (
              toolchain: toolchain.default.override { inherit extensions; }
            )
          else
            pkgs.rust-bin.stable.latest.default.override {
              inherit extensions;
            };
      in
      {
        devShells.default = pkgs.mkShell {
          inherit name;
          buildInputs = [
            rustToolchain
            pkgs.pkg-config
          ];

          shellHook = '''';
        };
      }
    );
}
