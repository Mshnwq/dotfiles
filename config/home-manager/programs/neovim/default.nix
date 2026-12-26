{
  inputs,
  pkgs,
  lib,
  ...
}:
let
  # The `ide` pins (.tack/pins.toml).
  pins = import ../../.tack { };
  neovim-lock = (lib.importJSON ../../.tack/pins.lock.json).neovim;
  # Official prebuilt Neovim release: downloaded + unpacked, never compiled.
  # (neovim-nightly-overlay's packages.default is not what its CI caches, so
  # it always compiled locally.) Bump: `tack update neovim` (or `ide`); the
  # version, URL and hash come from the lock.
  # Links against the host glibc: fine on Fedora, NixOS needs autoPatchelfHook.
  neovim-bin = pkgs.stdenvNoCC.mkDerivation rec {
    pname = "neovim-bin";
    inherit (neovim-lock) version;
    src = pkgs.fetchurl {
      inherit (neovim-lock) url;
      hash = neovim-lock.sha256;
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
    src = "${pins.nvchad-starter}";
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
    (import "${pins.nix4nvchad}/nix/module.nix" { inherit starterRepo; })
  ];
  programs.nvchad = {
    enable = true;
    neovim = neovim-bin;
    hm-activation = true;
    backup = false;
    # nix4nvchad always writes this option to ~/.config/nvim/lazy-lock.json and
    # it defaults to "", which silently dropped the repo's plugin pins
    lazy-lock = builtins.readFile "${pins.nvchad-starter}/lazy-lock.json";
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
      ++ [
        # built by CI (the `nix-packages` pin, .tack/pins.toml)
        pins.nix-packages.packages.${pkgs.stdenv.hostPlatform.system}.dclint
      ];
  };
}
