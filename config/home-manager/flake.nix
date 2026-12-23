# flake.nix
{
  description = "Mshnwq Home Manager configuration";
  nixConfig = {
    extra-substituters = [
      "https://hyprland.cachix.org"
      "https://devenv.cachix.org"
      "https://yazi.cachix.org"
      "https://nix-community.cachix.org"
      "https://mshnwq.cachix.org"
    ];
    extra-trusted-substituters = [
      "https://hyprland.cachix.org"
      "https://devenv.cachix.org"
      "https://yazi.cachix.org"
      "https://nix-community.cachix.org"
      "https://mshnwq.cachix.org"
    ];
    extra-trusted-public-keys = [
      "hyprland.cachix.org-1:a7pgxzMz7+chwVL3/pzj6jIBMioiJM7ypFP8PwtkuGc="
      "devenv.cachix.org-1:w1cLUi8dv3hnoSPGAuibQv+f9TZLr6cv/Hm9XgU50cw="
      "yazi.cachix.org-1:Dcdz63NZKfvUCbDGngQDAZq6kOroIrFoyO064uvLh8k="
      "nix-community.cachix.org-1:mB9FSh9qf2dCimDSUo8Zy7bkq5CX+/rkCWyvRCYg3Fs="
      "mshnwq.cachix.org-1:+7Aj6+Qohs0uH/I+Y+5YSZXqYLdEqHceWuRuvNPTNHM="
    ];
    trusted-users = [
      "root"
      "@wheel"
    ];
    allowed-users = [ "@wheel" ];
  };

  inputs = {
    nixpkgs-old.url = "github:nixos/nixpkgs/nixos-25.11";
    nixpkgs-stable.url = "github:nixos/nixpkgs/nixos-26.11";
    nixpkgs-unstable.url = "github:nixos/nixpkgs/nixos-unstable";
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
      url = "github:nix-community/nixGL";
      inputs.nixpkgs.follows = "nixpkgs";
    };
    hyprland = {
      url = "github:hyprwm/hyprland/v0.57.2";
    };
    firefox-addons = {
      url = "gitlab:rycee/nur-expressions?dir=pkgs/firefox-addons";
    };
    # for mkWine
    # erosanix = {
    #   url = "github:emmanuelrosa/erosanix";
    #   inputs.nixpkgs.follows = "nixpkgs";
    # };
    yazi = {
      url = "github:sxyazi/yazi/v26.9.1";
    };
    # waifu-cursors.url = "github:maotseantonio/waifu-cursors";
    nvchad-starter = {
      url = "github:Mshnwq/nvchad/3864b5f";
      flake = false;
    };
    nix4nvchad = {
      url = "github:nix-community/nix4nvchad";
      inputs.nixpkgs.follows = "nixpkgs";
      inputs.nvchad-starter.follows = "nvchad-starter";
    };
    # skillshare CLI (tb-window's `skills` dashboard in programs/claude/agentic.nix).
    # Pinned to a release tag: flake.lock
    # is gitignored. Built from source (Go); its package.nix carries vendorHash.
    skillshare = {
      url = "github:runkids/skillshare/v0.38.6";
      inputs.nixpkgs.follows = "nixpkgs";
    };
    claude-code = {
      url = "github:sadjow/claude-code-nix?ref=v2.1.355";
      inputs.nixpkgs.follows = "nixpkgs";
    };
    claude-desktop = {
      # url = "github:aaddrick/claude-desktop-debian";
      url = "github:patrickjaja/claude-desktop-bin";
    };
    # Sandboxes for GUI apps (pkgs/qbittorrent-sandboxed.nix). Only its modules/
    # are imported, against our pkgs, so its own flake inputs are not fetched.
    nixpak = {
      url = "github:nixpak/nixpak/376c73874660103037949f72718a0aa0b66c9eaf";
      flake = false;
    };
    # Toolchain and Qt/KDE libraries for pkgs/ktailctl, which CI builds. Pinned, so CI and
    # the laptop compute the same store path; don't make it follow nixpkgs.
    nixpkgs-ktailctl.url = "github:nixos/nixpkgs/23bf3288d87fd6d46b0f2ef6e7050b770839f5d6";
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
      # Input-only packages for CI and mshnwq.cachix.org; see pkgs/packages.nix.
      packages.x86_64-linux = import ./pkgs/packages.nix {
        inherit inputs;
        system = "x86_64-linux";
      };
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
              options,
              pkgs,
              ...
            }:
            {
              imports = [
                (import ./user.nix {
                  inherit
                    self
                    config
                    options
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
