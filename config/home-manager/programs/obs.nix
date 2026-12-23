# programs/obs.nix
#
# OBS Studio in a NixPak sandbox; pkgs/obs-sandboxed.nix lists what it can reach.
# Recordings go to ~/Videos/OBS, the only folder outside its own it can write.
# Its settings are in ~/.var/app/com.obsproject.Studio (the old Flatpak's).
{ pkgs, ... }:
{
  home.packages = [ pkgs.obs-sandboxed ];
}
