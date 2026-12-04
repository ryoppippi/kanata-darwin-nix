{
  description = "Development environment for kanata-overlay";

  nixConfig = {
    extra-substituters = [ "https://ryoppippi.cachix.org" ];
    extra-trusted-public-keys = [
      "ryoppippi.cachix.org-1:b2LbtWNvJeL/qb1B6TYOMK+apaCps4SCbzlPRfSQIms="
    ];
  };

  inputs = {
    nixpkgs.url = "github:NixOS/nixpkgs/nixpkgs-unstable";
    flake-parts.url = "github:hercules-ci/flake-parts";
    # NOTE(2026-12-04): Keep repo-hooks on its own nixpkgs. Its hk then matches the build on ryoppippi.cachix.org instead of compiling locally.
    repo-hooks.url = "github:x-ryoppippi/repo-hooks.nix";
    treefmt-nix.url = "github:numtide/treefmt-nix";
  };

  outputs =
    inputs@{
      flake-parts,
      treefmt-nix,
      ...
    }:
    flake-parts.lib.mkFlake { inherit inputs; } {
      imports = [ inputs.repo-hooks.flakeModules.default ];

      systems = [
        "x86_64-linux"
        "aarch64-linux"
        "x86_64-darwin"
        "aarch64-darwin"
      ];

      perSystem =
        {
          config,
          lib,
          pkgs,
          system,
          ...
        }:
        let
          treefmtEval = treefmt-nix.lib.evalModule pkgs {
            projectRootFile = "flake.nix";
            programs = {
              nixfmt.enable = true;
              deadnix.enable = true;
              statix.enable = true;
              typos.enable = true;
            };
            settings.formatter.oxfmt = {
              command = "${pkgs.oxfmt}/bin/oxfmt";
              includes = [
                "*.json"
                "*.yaml"
                "*.yml"
                "*.md"
                "*.ts"
                "*.js"
              ];
            };
          };
          treefmt = lib.getExe treefmtEval.config.build.wrapper;
          # repo-hooks builds hk only for the systems it publishes it for; elsewhere it would need
          # hk from this flake's nixpkgs, which has none, so x86_64-darwin gets no git hooks.
          hooksSupported = inputs.repo-hooks.packages ? ${system};
        in
        {
          formatter = treefmtEval.config.build.wrapper;

          repo-hooks = {
            check.enable = false;
            settings.hooks.pre-commit = {
              fix = true;
              stash = "git";
              steps.treefmt = {
                glob = "**/*";
                check = "${treefmt} --fail-on-change --no-cache {{files}}";
                fix = "${treefmt} {{files}}";
              };
            };
          };

          devShells.default = pkgs.mkShellNoCC (
            {
              packages = lib.optional hooksSupported config.repo-hooks.runner ++ [
                pkgs.typos
                pkgs.typos-lsp
              ];
            }
            // lib.optionalAttrs hooksSupported { inherit (config.repo-hooks) shellHook; }
          );
        };
    };
}
