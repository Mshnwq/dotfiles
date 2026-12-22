# programs/nixpak/qbittorrent.nix
#
# qBittorrent from Nix in a NixPak sandbox; pkgs/nixpaks/qbittorrent.nix lists
# what it can reach. It replaced the Flatpak on 2026-12-23 and still uses the
# Flatpak's profile, ~/.var/app/org.qbittorrent.qBittorrent: do not delete that
# directory, and do not run both if the Flatpak is ever installed again.
{
  config,
  lib,
  pkgs,
  ...
}:
let
  cfg = config.nixpak.qbittorrent;
  package = pkgs.qbittorrent-sandboxed;

  # Qt 5 rcc for the qbit wal hook, pinned by exact store path but with the
  # string context dropped, so it is not in the home-manager closure (~130 MiB
  # of qtbase, gtk3, icu...). The hook fetches it from the binary cache when it
  # is missing, e.g. after a GC; like the old nix-shell, but pinned.
  qtbaseDev = builtins.unsafeDiscardStringContext "${pkgs.qt5.qtbase.dev}";
in
{
  options.nixpak.qbittorrent = {
    enable = lib.mkEnableOption "qBittorrent, sandboxed";
    wal.enable = lib.mkOption {
      type = lib.types.bool;
      default = true;
      description = "Theme qBittorrent from pywal (wal.targets.qbit, modules/wal.nix).";
    };
  };

  config = lib.mkIf cfg.enable {
    home.packages = [ package ];

    programs.which-key.entries = [
      {
        key = "q";
        desc = "qBit";
        cmd = lib.getExe package;
      }
    ];

    # qBittorrent's wal theme (modules/wal.nix). pywal renders the theme sources
    # from config/wal/templates/qbit into $WAL_CACHE/qbit; this compiles them
    # with a pinned Qt 5 rcc (catppuccin/qbittorrent's build refuses rcc >= 6),
    # so the catppuccin clone and its nix-shell are no longer needed. The output
    # goes to wal's per-target state; qBittorrent's CustomUIThemePath is pointed
    # there while qBittorrent is closed (it rewrites its conf on exit). The
    # sandbox sees that directory read-only.
    wal.targets.qbit = lib.mkIf cfg.wal.enable {
      mode = lib.mkDefault "auto";
      timeout = lib.mkDefault 300; # first run after a GC fetches Qt's rcc
      hook = lib.mkDefault ''
        rcc=${qtbaseDev}/bin/rcc
        [[ -x $rcc ]] || nix-store --realise ${qtbaseDev} >/dev/null
        local out="$WAL_STATE/qbit/catppuccin-pywal.qbtheme"
        mkdir -p "''${out%/*}"
        "$rcc" -binary \
          "$WAL_CACHE/qbit/catppuccin-pywal/resources.qrc" \
          -o "$out.tmp" && mv -f "$out.tmp" "$out" || return 1
        # shellcheck disable=SC2329 # called from --kill-cmd and below
        _qbit_theme_path() {
          local conf="$HOME/.var/app/org.qbittorrent.qBittorrent/config/qBittorrent/qBittorrent.conf"
          [[ -f $conf ]] && ! pgrep qbittorrent >/dev/null || return 0
          grep -qxF "General\CustomUIThemePath=$out" "$conf" && return 0
          if grep -q '^General\\CustomUIThemePath=' "$conf"; then
            sed -i "s|^General\\\\CustomUIThemePath=.*|General\\\\CustomUIThemePath=$out|" "$conf"
          else
            log "set Preferences > Behavior > custom UI theme to $out"
          fi
        }
        _qbit_theme_path
        _relaunch \
          --kind class \
          --kill-cmd "pkill qbittorrent; for _ in {1..50}; do pgrep qbittorrent >/dev/null || break; sleep 0.2; done; _qbit_theme_path" \
          --window-filter "org.qbittorrent.qBittorrent" \
          --launch-cmd "${lib.getExe package}"
      '';
    };
  };
}
