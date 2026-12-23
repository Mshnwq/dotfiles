# pkgs/overlays.nix
{ lib, inputs }:
final: prev: {
  mermaid-ascii = final.callPackage ./mermaid-ascii.nix { };
  niflveil = final.callPackage ./niflveil.nix { };
  shyfox = final.callPackage ./shyfox.nix { };
  guitar = final.callPackage ./guitar.nix { };
  fff-mcp = final.callPackage ./fff-mcp.nix { };
  terminal-browser = final.callPackage ./terminal-browser.nix { };
  agenttrail = final.callPackage ./agenttrail.nix { };
  workmux = final.callPackage ./workmux.nix { };
  wal-telegram = final.callPackage ./wal-telegram.nix { };
  ktailctl-sandboxed = final.callPackage ./ktailctl-sandboxed.nix {
    inherit (inputs) nixpak;
  };
  obs-sandboxed = final.callPackage ./obs-sandboxed.nix {
    inherit (inputs) nixpak;
  };
  qbittorrent-sandboxed = final.callPackage ./qbittorrent-sandboxed.nix {
    inherit (inputs) nixpak;
  };
  guitarpro = final.callPackage ./guitarpro.nix {
    wine = final.wineWowPackages.stableFull;
    makeDesktopItem = final.makeDesktopItem;
    copyDesktopItems = final.copyDesktopItems;
    makeDesktopIcon = inputs.erosanix.lib.${final.system}.makeDesktopIcon;
    copyDesktopIcons = inputs.erosanix.lib.${final.system}.copyDesktopIcons;
    mkWindowsAppNoCC = inputs.erosanix.lib.${final.system}.mkWindowsAppNoCC;
  };
}
# Input-only packages (CI-built, mshnwq.cachix.org): plain import, see packages.nix.
// import ./packages.nix {
  inherit inputs;
  system = final.stdenv.hostPlatform.system;
}
