# pkgs/woomer/default.nix
# Screen zoom and flashlight (hypr.woomer.enable). nixpkgs has 0.2.0 as released; the
# documented keys (F, Q, 0, M) and --output only exist on main, so this builds a pinned main.
#
# fractional-scale.patch: on a monitor scaled to anything but 1, woomer drew a cropped image in
# a corner of the screen, because raylib works in logical and the framebuffer in physical pixels.
#
# Built in CI (a 4 min compile) and served from mshnwq.cachix.org; listed in ../packages.nix.
# It takes nixpkgs from the hyprland input, because ours drifts with the gitignored flake.lock.
{ inputs, system }:
let
  pkgs = inputs.hyprland.inputs.nixpkgs.legacyPackages.${system};
in
pkgs.woomer.overrideAttrs (_: rec {
  version = "0.2.0-unstable-2026-11-14";
  src = pkgs.fetchFromGitHub {
    owner = "coffeeispower";
    repo = "woomer";
    rev = "87b200cacd10c3a79b0405f09e174c0466f61253";
    hash = "sha256-n3jsgI4sfgjTUMQyeZxZ+lPdZwD8run+8D+LcHsD2Cw=";
  };
  patches = [ ./fractional-scale.patch ];
  cargoDeps = pkgs.rustPlatform.fetchCargoVendor {
    inherit src;
    name = "woomer-${version}";
    hash = "sha256-mSyTQU/PtibkepFrYh6nrRtnsd1jONaPXt9Y5SiE3/U=";
  };
})
