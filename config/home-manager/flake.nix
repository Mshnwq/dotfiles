# flake.nix
{
  description = "Mshnwq Home Manager configuration";
  nixConfig = {
    extra-substituters = [
      "https://hyprland.cachix.org"
      "https://devenv.cachix.org"
      "https://yazi.cachix.org"
      "https://nix-community.cachix.org"
    ];
    extra-trusted-substituters = [
      "https://hyprland.cachix.org"
      "https://devenv.cachix.org"
      "https://yazi.cachix.org"
      "https://nix-community.cachix.org"
    ];
    extra-trusted-public-keys = [
      "hyprland.cachix.org-1:a7pgxzMz7+chwVL3/pzj6jIBMioiJM7ypFP8PwtkuGc="
      "devenv.cachix.org-1:w1cLUi8dv3hnoSPGAuibQv+f9TZLr6cv/Hm9XgU50cw="
      "yazi.cachix.org-1:Dcdz63NZKfvUCbDGngQDAZq6kOroIrFoyO064uvLh8k="
      "nix-community.cachix.org-1:mB9FSh9qf2dCimDSUo8Zy7bkq5CX+/rkCWyvRCYg3Fs="
    ];
    trusted-users = [
      "root"
      "@wheel"
    ];
    allowed-users = [ "@wheel" ];
  };

  inputs = {
    nixpkgs-old.url = "github:nixos/nixpkgs/nixos-25.11";
    nixpkgs-stable.url = "github:nixos/nixpkgs/nixos-26.05";
    nixpkgs-unstable.url = "github:nixos/nixpkgs/nixos-unstable";
    # nixpkgs-fork.url = "github:mshnwq/nixpkgs/66595d469ee964a75e30a08eb9abcaaab4d30a5e";
    nixpkgs.follows = "nixpkgs-unstable";
    # r-ryantm's auto-update branch — thunderbird 153 bin
    # nixpkgs-tb = {
    #   url = "github:r-ryantm/nixpkgs/e3b7e02870930bf7f34e6e105e6c27f4a8942350";
    # };
    home-manager = {
      url = "github:nix-community/home-manager";
      inputs.nixpkgs.follows = "nixpkgs";
    };
    nur = {
      url = "github:nix-community/NUR";
      inputs.nixpkgs.follows = "nixpkgs";
    };
    nixgl = {
      # url = "github:nix-community/nixGL";
      # https://github.com/nix-community/nixGL/issues/220
      # https://github.com/nix-community/nixGL/commit/5a49a7b7e4263b621d001519187ce4d23462b72c
      # https://github.com/nix-community/nixGL/commit/894cbfcdfcb969a5ec18dea5dbe37df16fe93346
      # guibou/nixGL passes `kernel` to nixpkgs' nvidia-x11 generic.nix, which no longer
      # accepts it -> "unexpected argument 'kernel'". The fork below is the fix for that.
      # url = "github:guibou/nixGL";
      url = "github:KeeTraxx/nixgl/fix-nvidia-kernel-param";
      inputs.nixpkgs.follows = "nixpkgs";
    };
    hyprland = {
      url = "github:hyprwm/hyprland/v0.57.2";
    };
    firefox-addons = {
      url = "gitlab:rycee/nur-expressions?dir=pkgs/firefox-addons";
    };
    bird-nix-lib = {
      url = "github:spikespaz/bird-nix-lib";
    };
    # for mkWine
    # erosanix = {
    #   url = "github:emmanuelrosa/erosanix";
    #   inputs.nixpkgs.follows = "nixpkgs";
    # };
    devenv = {
      # url = "github:cachix/devenv/v2.1.2";
      url = "github:ruslanSorokin/devenv/backport/v2.1.2/feat/add-status-line-visibility-option";
      #   inputs.nixpkgs.follows = "nixpkgs";
    };
    yazi = {
      # TODO: url = "github:sxyazi/yazi/v26.9.1";
      url = "github:sxyazi/yazi/v26.1.4";
    };
    # dupes = {
    #   url = "git+ssh://git@github.com/mshnwq/dupes-dev.yazi.git?rev=f46e4a7114434be93183a0d37cee865b512a3b73";
    # };
    # waifu-cursors.url = "github:maotseantonio/waifu-cursors";
    neovim = {
      url = "github:nix-community/neovim-nightly-overlay/28962d1"; # v0.12 - 563f9ef
      inputs.nixpkgs.follows = "nixpkgs-old";
    };
    nvchad-starter = {
      url = "github:Mshnwq/nvchad/20ee5e4";
      flake = false;
    };
    nix4nvchad = {
      url = "github:nix-community/nix4nvchad";
      inputs.nixpkgs.follows = "nixpkgs";
      inputs.nvchad-starter.follows = "nvchad-starter";
    };
    # https://github.com/dryvist/nix-claude-code/
    # https://github.com/sadjow/claude-code-nix
    # claude-code = {
    #   url = "github:sadjow/claude-code-nix?ref=v2.1.215";
    #   inputs.nixpkgs.follows = "nixpkgs";
    # };
    claude-desktop = {
      # url = "github:aaddrick/claude-desktop-debian";
      url = "github:patrickjaja/claude-desktop-bin";
    };
    sops-nix = {
      url = "github:mic92/sops-nix";
    };
  };

  outputs =
    inputs@{
      self,
      nixpkgs,
      home-manager,
      ...
    }:
    let
      inherit (self) lib;
      inputs' = inputs // {
        useSops = builtins.getEnv "ENABLE_SOPS" == "true";
        # Whether this machine has a working proprietary NVIDIA driver.
        #
        # This was detected by reading /etc/bazzite/image_name, which is wrong
        # twice over: it reads runtime state at evaluation time, and that file
        # is a LOCAL /etc file, so it survives a `bootc switch`. On a machine
        # rebased off Bazzite it still reads "bazzite-nvidia" while the driver
        # is gone -- nixGL then installs nvidiaPrime/nixGLNvidia wrappers that
        # cannot work, and the Hyprland session fails to start.
        #
        # Explicit opt-in instead, the same shape as ENABLE_SOPS. Default
        # false, because a machine without the driver is the safe assumption:
        # a missing wrapper is a much easier failure to read than a broken one.
        hasNvidia = builtins.getEnv "ENABLE_NVIDIA" == "true";
        # Which module set user.nix imports: "full" (default) or "minimal".
        # Set with HM_PROFILE=minimal. Needs --impure
        hmProfile =
          let
            raw = builtins.getEnv "HM_PROFILE";
            value = if raw == "" then "full" else raw;
          in
          if
            builtins.elem value [
              "minimal"
              "full"
            ]
          then
            value
          else
            throw "HM_PROFILE must be \"minimal\" or \"full\", got \"${value}\"";
      };
    in
    {
      lib = nixpkgs.lib.extend (
        nixpkgs.lib.composeManyExtensions (import ./lib/default.nix inputs')
      );
      home-manager.sharedModules = [
        inputs.sops-nix.homeManagerModules.sops
      ];
      homeConfigurations."mshnwq" = home-manager.lib.homeManagerConfiguration {
        pkgs = import nixpkgs {
          system = "x86_64-linux";
          overlays = [
            (import ./pkgs/overlays.nix {
              lib = lib;
              inputs = inputs';
            })
          ]
          ++ (import ./overlays/default.nix inputs');
        };
        modules = [
          (
            {
              config,
              pkgs,
              ...
            }:
            {
              imports = [
                (import ./user.nix {
                  inherit
                    self
                    config
                    lib
                    pkgs
                    ;
                  inputs = inputs';
                })
              ];
            }
          )
        ];
        extraSpecialArgs = { inherit inputs'; };
      };
    };
}
