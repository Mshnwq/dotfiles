# pkgs/overlays.nix
{ lib, inputs }:
final: prev: {
  mermaid-ascii = final.callPackage ./mermaid-ascii.nix { };
  niflveil = final.callPackage ./niflveil.nix { };
  shyfox = final.callPackage ./shyfox.nix { };
  guitar = final.callPackage ./guitar.nix { };
  fff-mcp = final.callPackage ./fff-mcp.nix { };
  wal-telegram = final.callPackage ./wal-telegram.nix { };
  ini-merge = final.callPackage ./ini-merge.nix { };
  guitarpro = final.callPackage ./guitarpro.nix {
    wine = final.wineWowPackages.stableFull;
    makeDesktopItem = final.makeDesktopItem;
    copyDesktopItems = final.copyDesktopItems;
    makeDesktopIcon = inputs.erosanix.lib.${final.system}.makeDesktopIcon;
    copyDesktopIcons = inputs.erosanix.lib.${final.system}.copyDesktopIcons;
    mkWindowsAppNoCC = inputs.erosanix.lib.${final.system}.mkWindowsAppNoCC;
  };
}
