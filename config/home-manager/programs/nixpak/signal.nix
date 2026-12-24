# programs/nixpak/signal.nix
#
# Signal in a NixPak sandbox; pkgs/nixpaks/signal.nix lists what it can reach.
# Uses the profile of the unsandboxed Signal, ~/.config/Signal: do not delete it, and do not
# run the one from ~/Desktop/WeChat at the same time.
{
  config,
  lib,
  pkgs,
  ...
}:
let
  # TODO: fix tray icon
  package = pkgs.signal-sandboxed;
in
{
  options.nixpak.signal.enable = lib.mkEnableOption "Signal, sandboxed";

  config = lib.mkIf config.nixpak.signal.enable {
    home.packages = [ package ];

    programs.which-key.entries = [
      {
        key = "s";
        desc = "Signal";
        cmd = lib.getExe package;
      }
    ];
  };
}
