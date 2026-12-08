{
  inputs,
  pkgs,
  lib,
  ...
}:
let
  builds = pkgs.callPackage ./builds.nix { inherit lib pkgs; };
  # Official prebuilt Neovim release: downloaded + unpacked, never compiled.
  # (neovim-nightly-overlay's packages.default is not what its CI caches, so
  # it always compiled locally.) Bump: `version` + `hash` (the sha256 digest of
  # the asset on https://github.com/neovim/neovim/releases, as SRI).
  # Links against the host glibc: fine on Fedora, NixOS needs autoPatchelfHook.
  neovim-bin = pkgs.stdenvNoCC.mkDerivation rec {
    pname = "neovim-bin";
    version = "0.13.0";
    src = pkgs.fetchurl {
      url = "https://github.com/neovim/neovim/releases/download/v${version}/nvim-linux-x86_64.tar.gz";
      hash = "sha256-xXKfcvThkotamGI39rngdRRxckc0OJw9YRDauFeoBaA=";
    };
    dontConfigure = true;
    dontBuild = true;
    dontFixup = true; # keep the upstream binary byte-for-byte
    installPhase = ''
      cp -r . $out
    '';
  };
  # nvchad-starter minus repo-only files (devenv sandbox, Claude skills, docs):
  # they matter for developing the config, not in ~/.config/nvim.
  starterRepo = inputs.nixpkgs.lib.cleanSourceWith {
    src = inputs.nvchad-starter;
    filter =
      path: _:
      let
        name = baseNameOf path;
        inherit (inputs.nixpkgs.lib) hasPrefix hasSuffix;
      in
      !(hasPrefix "devenv" name || name == ".claude" || hasSuffix ".md" name);
  };
in
{
  # nix4nvchad's module, imported directly so it gets the filtered starterRepo
  # (homeManagerModules.nvchad hard-wires the unfiltered input)
  imports = [
    (import "${inputs.nix4nvchad}/nix/module.nix" { inherit starterRepo; })
  ];
  programs.nvchad = {
    enable = true;
    neovim = neovim-bin;
    hm-activation = true;
    backup = false;
    # nix4nvchad always writes this option to ~/.config/nvim/lazy-lock.json and
    # it defaults to "", which silently dropped the repo's plugin pins
    lazy-lock = builtins.readFile "${inputs.nvchad-starter}/lazy-lock.json";
    extraPackages =
      with pkgs;
      [
        # build tools for plugin build steps (LuaSnip: make install_jsregexp);
        # nix4nvchad already adds gcc, tree-sitter, nodejs, luarocks
        gnumake
        # Lua
        stylua
        luajitPackages.luacheck
        # Markdown
        harper # grammar
        markdown-oxide
        doctoc
        rumdl
        # Nix
        nil
        nixd
        nixfmt
        # Shell
        bash-language-server
        shellcheck-minimal
        shfmt
        # Python
        pyright
        ruff
        isort
        # DevOps
        tflint
        terraform-ls
        prettierd
        gitlab-ci-ls
        yaml-language-server
        kube-linter
        docker-compose-language-service
        dockerfile-language-server
        yamllint
        # kics
        # dockerfmt: was a local `go build` derivation in builds.nix, which needs network
        # inside the build sandbox and therefore fails on a clean machine. nixpkgs now ships
        # a properly vendored dockerfmt (1.0.0, cached), so use that instead.
        dockerfmt
        # unstable's hadolint is cached again (2.15.1, checked 2026-12-11), so
        # the nixpkgs-stable workaround is gone
        hadolint
      ]
      ++ (with builds; [
        dclint
      ]);
  };
}
