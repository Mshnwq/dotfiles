# programs/nixpak/ktailctl.nix
#
# KTailctl, a Tailscale GUI, in a NixPak sandbox; pkgs/nixpaks/ktailctl.nix lists what
# it can reach. tailscaled itself comes from the OS image. Once per machine, so that
# KTailctl can change settings without root:
#   sudo systemctl enable --now tailscaled
#   sudo tailscale up --operator=$USER
{
  config,
  lib,
  pkgs,
  ...
}:
{
  options.nixpak.ktailctl.enable = lib.mkEnableOption "KTailctl, sandboxed";

  config = lib.mkIf config.nixpak.ktailctl.enable {
    home.packages = [ pkgs.ktailctl-sandboxed ];
  };
}
