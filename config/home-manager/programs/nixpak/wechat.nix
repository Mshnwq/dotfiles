# programs/nixpak/wechat.nix
#
# WeChat in a NixPak sandbox; pkgs/nixpaks/wechat.nix lists what it can reach.
# Uses the profile of the unsandboxed WeChat, ~/.xwechat and ~/Documents/xwechat_files: do
# not delete them, and do not run the one from ~/Desktop/WeChat at the same time.
{
  config,
  lib,
  pkgs,
  ...
}:
let
  package = pkgs.wechat-sandboxed;
in
{
  options.nixpak.wechat.enable = lib.mkEnableOption "WeChat, sandboxed";

  config = lib.mkIf config.nixpak.wechat.enable {
    home.packages = [ package ];

    programs.which-key.entries = [
      {
        key = "W";
        desc = "WeChat";
        cmd = lib.getExe package;
      }
    ];
  };
}
