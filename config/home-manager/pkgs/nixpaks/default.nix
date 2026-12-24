# pkgs/nixpaks/default.nix
#
# GUI apps in bubblewrap sandboxes built by NixPak: <name>.nix here becomes
# pkgs.<name>-sandboxed. Installed by programs/nixpak. What they have in common, and the
# traps, are in .claude/FLATPAK.md §5; how to add one, §7.
#
# To add one: copy the closest file, add its name to the list.
{ lib, nixpak }:
final:
lib.listToAttrs (
  map
    (name: {
      name = "${name}-sandboxed";
      value = final.callPackage (./. + "/${name}.nix") { inherit nixpak; };
    })
    [
      "ktailctl"
      "obs"
      "qbittorrent"
      "signal"
      "telegram"
      "vesktop"
      "wechat"
    ]
)
