{
  config,
  inputs,
  pkgs,
  lib,
  ...
}:
let
  builds = pkgs.callPackage ./builds.nix { inherit lib pkgs; };
  # hadolint is broken and uncached in nixos-unstable (its Haskell dep `spdx` fails a
  # Cabal-syntax constraint against GHC 9.12). Take it from nixpkgs-stable, where 2.14.0
  # is cached. Drop this once unstable's haskellPackages are fixed.
  pkgs-stable = import inputs.nixpkgs-stable {
    inherit (pkgs.stdenv.hostPlatform) system;
  };
  # add this patch to publicize codelens Provider
  patched-neovim =
    inputs.neovim.packages.${pkgs.stdenv.hostPlatform.system}.default.overrideAttrs
      (oa: {
        preConfigure = oa.preConfigure + ''
          substituteInPlace runtime/lua/vim/lsp/codelens.lua \
            --replace-fail 'return M' $'M._Provider = Provider\nreturn M'
        '';
      });
in
{
  imports = [ inputs.nix4nvchad.homeManagerModules.nvchad ];
  programs.nvchad = {
    enable = true;
    neovim = patched-neovim;
    # neovim = inputs.neovim.packages.${pkgs.stdenv.hostPlatform.system}.default;
    hm-activation = true;
    backup = false;
    extraPackages =
      with pkgs;
      [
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
      ]
      ++ [ pkgs-stable.hadolint ]
      ++ (with builds; [
        dclint
      ]);
  };
  home.activation.copyNvchadStyleToml =
    let
      stylua = ".stylua.toml";
      stylelua = "${config.xdg.configHome}/nvim/${stylua}";
    in
    inputs.home-manager.lib.hm.dag.entryAfter [ "copyNvChad" ] ''
      ${pkgs.coreutils}/bin/cp ${inputs.nvchad-starter}/${stylua} "${stylelua}"
      chmod 664 "${stylelua}"
    '';
}
