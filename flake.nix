# dotfiles/flake.nix
{
  description = "Reusable dotfiles configurations";

  inputs = {
    nixpkgs.url = "github:nixos/nixpkgs/nixos-unstable";
  };

  outputs =
    { ... }:
    {
      homeModules = builtins.listToAttrs (
        builtins.map
          (name: {
            inherit name;
            # These files are `args: settings: module`, for `(zsh { ... })` in user.nix. Importers
            # set the zsh.* / yazi.* / tmux.* options themselves, so pass no settings here.
            value =
              {
                config,
                lib,
                pkgs,
                options,
                ...
              }@args:
              import ./config/home-manager/programs/${name}/default.nix ({ inputs = { }; } // args) { };
          })
          [
            "zsh"
            "yazi"
            "tmux"
          ]
      );
    };
}
