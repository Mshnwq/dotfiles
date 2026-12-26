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
    nixpkgs-stable.url = "github:nixos/nixpkgs/nixos-26.11";
    # Held at 2026-12-16: on the 2026-12-24 one anki, pywalfox-native, buku, devenv and
    # wechat fail to build (2026-12-26). To try again, drop the commit.
    nixpkgs-unstable.url = "github:nixos/nixpkgs/23bf3288d87fd6d46b0f2ef6e7050b770839f5d6";
    nixpkgs.follows = "nixpkgs-unstable";
    home-manager = {
      url = "github:nix-community/home-manager";
      inputs.nixpkgs.follows = "nixpkgs";
    };
    nixgl = {
      url = "github:nix-community/nixGL";
      inputs.nixpkgs.follows = "nixpkgs";
    };
    claude-desktop = {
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
      # hyprland and yazi are tack pins (.tack/pins.toml); the rest of the code reads them
      # as inputs, next to the flake's own.
      inherit (import ./.tack { }) hyprland yazi;
      inputs' =
        inputs
        // import ./lib/switches.nix
        // {
          inherit hyprland yazi;
        };
    in
    {
      lib = nixpkgs.lib.extend (
        nixpkgs.lib.composeManyExtensions (import ./lib/default.nix inputs')
      );
      # Input-only packages for CI and mshnwq.cachix.org; see pkgs/packages.nix.
      packages.x86_64-linux = import ./pkgs/packages.nix {
        inputs = inputs';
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
