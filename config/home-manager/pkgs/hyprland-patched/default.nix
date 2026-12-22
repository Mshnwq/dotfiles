# pkgs/hyprland-patched/default.nix
# Hyprland on an Aquamarine without the max bpc request (see the patch and .claude/HYPR.md).
# Built in CI and served from mshnwq.cachix.org; listed in ../packages.nix. Keep it a
# function of inputs.hyprland and the patch only.
#
# Hyprland itself is not recompiled: the patch only changes src/backend/drm/impl/Atomic.cpp
# inside libaquamarine.so (headers, so the ABI, unchanged). replaceDependencies takes the
# upstream Hyprland from hyprland.cachix and rewrites its references from the upstream
# Aquamarine to the patched one, so only Aquamarine compiles. It uses import-from-derivation.
{ inputs, system }:
let
  pkgs = inputs.hyprland.inputs.nixpkgs.legacyPackages.${system};
  inherit (pkgs) lib;
  hyprland = inputs.hyprland.packages.${system}.hyprland;
  aquamarine = inputs.hyprland.inputs.aquamarine.packages.${system}.aquamarine;
  aquamarinePatched = aquamarine.overrideAttrs (old: {
    patches = (old.patches or [ ]) ++ [ ./aquamarine-keep-max-bpc.patch ];
  });

  patch =
    drv:
    pkgs.replaceDependencies {
      inherit drv;
      replacements = [
        {
          oldDependency = aquamarine;
          newDependency = aquamarinePatched;
        }
      ];
    }
    // {
      # home-manager's hyprland module calls package.override { enableXWayland = …; }
      # (forwarded through nixGL.wrap): override upstream, then patch again. With the
      # default arguments that is still the cached upstream build.
      override = lib.setFunctionArgs (args: patch (drv.override args)) (lib.functionArgs drv.override);
      inherit (drv) version;
      passthru = drv.passthru or { };
      # Upstream's outputsToInstall is [ "out" "man" ]; the rewritten derivation only has
      # `out`, and `nix build .#…` builds outputsToInstall (CI failed on the missing `man`).
      meta = (drv.meta or { }) // {
        outputsToInstall = [ "out" ];
      };
    };
in
patch hyprland
