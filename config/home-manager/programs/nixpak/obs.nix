# programs/nixpak/obs.nix
#
# OBS Studio in a NixPak sandbox; pkgs/nixpaks/obs.nix lists what it can reach.
# Recordings go to ~/Videos/OBS, the only folder outside its own it can write.
# Its settings are in ~/.var/app/com.obsproject.Studio (the old Flatpak's).
{
  config,
  lib,
  pkgs,
  ...
}:
{
  options.nixpak.obs.enable = lib.mkEnableOption "OBS Studio, sandboxed";

  config = lib.mkIf config.nixpak.obs.enable {
    home.packages = [ pkgs.obs-sandboxed ];
  };
}
