# programs/nixpak/telegram.nix
#
# Telegram from Nix in a NixPak sandbox; pkgs/nixpaks/telegram.nix lists what it can
# reach. Uses the Flatpak's profile, ~/.var/app/org.telegram.desktop: do not delete it.
# It replaced the Flatpak on 2026-12-23.
{
  config,
  lib,
  pkgs,
  ...
}:
let
  cfg = config.nixpak.telegram;
  package = pkgs.telegram-sandboxed;
in
{
  options.nixpak.telegram = {
    enable = lib.mkEnableOption "Telegram, sandboxed";
    wal.enable = lib.mkOption {
      type = lib.types.bool;
      default = true;
      description = "Theme Telegram from pywal (wal.targets.telegram, modules/wal.nix).";
    };
  };

  config = lib.mkIf cfg.enable {
    home.packages = [ package ];

    programs.which-key.entries = [
      {
        key = "t";
        desc = "Telegram";
        cmd = lib.getExe package;
      }
    ];

    # Telegram's wal theme (modules/wal.nix), from pkgs/wal-telegram.nix.
    # In Telegram, pick ~/.cache/wal/wal.tdesktop-theme once.
    # Both are mkDefault, so a plain `wal.targets.telegram.hook = ...` (or mode)
    # in user.nix replaces them instead of being appended (hook is types.lines).
    wal.targets.telegram = lib.mkIf cfg.wal.enable {
      mode = lib.mkDefault "auto";
      hook = lib.mkDefault ''
        # https://legacy.imagemagick.org/Usage/blur/#blur_args.
        # Reads $XDG_CACHE_HOME/wal; $WAL_CACHE differs under --wallpaper.
        # The theme Telegram loads always lands in ~/.cache/wal.
        XDG_CACHE_HOME="''${WAL_CACHE%/wal}" \
          ${lib.getExe pkgs.wal-telegram} --wal -d "$HOME/.cache/wal" --gaussian-blur 8x8
        # Wait for the old one: a launch while it is closing would only be handed to it.
        _relaunch \
          --kind class \
          --kill-cmd "pkill Telegram; for _ in {1..50}; do pgrep Telegram >/dev/null || break; sleep 0.2; done" \
          --window-filter "org.telegram.desktop" \
          --launch-cmd "${lib.getExe package}"
      '';
      packages = [ pkgs.wal-telegram ];
    };
  };
}
