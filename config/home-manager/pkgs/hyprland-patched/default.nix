# pkgs/hyprland-patched/default.nix
# Hyprland on an Aquamarine without the max bpc request (see the patch and .claude/HYPR.md).
# Built in CI and served from mshnwq.cachix.org; listed in ../packages.nix. Keep it a
# function of inputs.hyprland and the patch only.
{ inputs, system }:
let
  aquamarine =
    inputs.hyprland.inputs.aquamarine.packages.${system}.aquamarine.overrideAttrs
      (old: {
        patches = (old.patches or [ ]) ++ [ ./aquamarine-keep-max-bpc.patch ];
      });
in
inputs.hyprland.packages.${system}.hyprland.override { inherit aquamarine; }
