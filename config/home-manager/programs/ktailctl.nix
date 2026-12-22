# programs/ktailctl.nix
#
# KTailctl, a Tailscale GUI, in a NixPak sandbox; pkgs/ktailctl-sandboxed.nix lists what
# it can reach. tailscaled itself comes from the OS image. Once per machine, so that
# KTailctl can change settings without root:
#   sudo systemctl enable --now tailscaled
#   sudo tailscale up --operator=$USER
{ pkgs, ... }:
{
  home.packages = [ pkgs.ktailctl-sandboxed ];
}
