# programs/nixpak/default.nix
#
# GUI apps from Nix, each in its own NixPak sandbox (packages: pkgs/nixpaks). user.nix
# passes the nixpak.* options:
#   (nixpak {
#     obs.enable = true;
#     telegram = { enable = true; wal.enable = false; };
#   })
# Every app is off unless enabled there. Disabling one keeps its data (~/.var/app/<app ID>;
# Signal and WeChat: see their files).
{ ... }:
settings: {
  imports = [
    ./ktailctl.nix
    ./obs.nix
    ./qbittorrent.nix
    ./signal.nix
    ./telegram.nix
    ./vesktop.nix
    ./wechat.nix
    { nixpak = settings; }
  ];
}
