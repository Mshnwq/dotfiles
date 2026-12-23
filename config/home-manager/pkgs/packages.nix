# pkgs/packages.nix
# Packages built only from flake inputs, never from our nixpkgs: their store paths don't
# drift with the gitignored flake.lock, so CI (.github/workflows/packages.yml) can build
# them and the laptop fetches the same paths from mshnwq.cachix.org.
# Exposed twice from here: flake.nix `packages.<system>` (what CI builds, no --impure)
# and pkgs/overlays.nix (`pkgs.<name>` for modules). Never callPackage these.
{ inputs, system }:
{
  hyprland-patched = import ./hyprland-patched { inherit inputs system; };
  hypr-swipe-live = import ./hypr-swipe-live { inherit inputs system; };
  ktailctl-latest = import ./ktailctl { inherit inputs system; };
  woomer-scaled = import ./woomer { inherit inputs system; };
  yazi-unwrapped-patched = import ./yazi-patched { inherit inputs system; };
}
