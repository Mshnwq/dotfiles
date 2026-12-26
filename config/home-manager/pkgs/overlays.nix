# pkgs/overlays.nix
{ lib, inputs }:
final: _prev:
{
  niflveil = final.callPackage ./niflveil.nix { };
  shyfox = final.callPackage ./shyfox.nix { };
  guitar = final.callPackage ./guitar.nix { };
  fff-mcp = final.callPackage ./fff-mcp.nix { };
  terminal-browser = final.callPackage ./terminal-browser.nix { };
  agenttrail = final.callPackage ./agenttrail.nix { };
  workmux = final.callPackage ./workmux.nix { };
  wal-telegram = final.callPackage ./wal-telegram.nix { };
  guitarpro = final.callPackage ./guitarpro.nix {
    wine = final.wineWowPackages.stableFull;
    makeDesktopItem = final.makeDesktopItem;
    copyDesktopItems = final.copyDesktopItems;
    makeDesktopIcon = inputs.erosanix.lib.${final.system}.makeDesktopIcon;
    copyDesktopIcons = inputs.erosanix.lib.${final.system}.copyDesktopIcons;
    mkWindowsAppNoCC = inputs.erosanix.lib.${final.system}.mkWindowsAppNoCC;
  };
}
# Sandboxed GUI apps: pkgs.<name>-sandboxed.
// import ./nixpaks {
  inherit lib;
  inherit (import ../.tack { }) nixpak;
} final
# Built by the nix-packages repo's CI (mshnwq.cachix.org). Pinned with tack, not flake.nix:
# `tack update nix-packages` (.claude/TACK.md). Don't make it follow our nixpkgs: the store
# path would change and compile locally.
# All of its packages are under pkgs.nix-packages, so none is named here.
// {
  nix-packages = (import ../.tack { }).nix-packages.packages.${final.stdenv.hostPlatform.system};
}
# Input-only packages (CI-built, mshnwq.cachix.org): plain import, see packages.nix.
// import ./packages.nix {
  inherit inputs;
  system = final.stdenv.hostPlatform.system;
}
