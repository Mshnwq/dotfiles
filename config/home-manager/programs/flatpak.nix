# programs/flatpak.nix
#
# System-wide Flatpak apps, declared here. Replaces the image's
# `ujust install-custom-flatpaks` and its /etc/ublue-os/custom-flatpaks-*.list.
#
# Every `home-manager switch` runs the activation step below, which:
#   - adds the flathub remote if it is missing, and deletes the `fedora` and
#     `fedora-testing` remotes that flatpak-add-fedora-repos.service creates on
#     a fresh install (as the ujust recipe did). Both ask for a password: polkit
#     only lets wheel users install and uninstall without one;
#   - installs every app in `flatpak.apps` that is not installed;
#   - uninstalls an app that an earlier switch managed and that is no longer in
#     the list, then any runtime nothing uses any more. Apps never listed here
#     (installed by hand) are left alone. Data in ~/.var/app is kept.
# A failed install or uninstall only warns; the next switch tries again.
# Nothing is updated: `flatpak update` stays a manual step.
#
# The apps this module manages are listed in
# ~/.local/state/home-manager-flatpak/managed, one ref per line. Delete a line
# there to make it forget an app without uninstalling it.
{
  config,
  lib,
  pkgs,
  ...
}:
let
  remote = "flathub";
  remoteUrl = "https://flathub.org/repo/flathub.flatpakrepo";
  unwantedRemotes = [
    "fedora"
    "fedora-testing"
  ];
  stateFile = "${config.xdg.stateHome}/home-manager-flatpak/managed";

  # Qt 5 rcc for the qbit wal hook, pinned by exact store path but with the
  # string context dropped, so it is not in the home-manager closure (~130 MiB
  # of qtbase, gtk3, icu...). The hook fetches it from the binary cache when it
  # is missing, e.g. after a GC; like the old nix-shell, but pinned.
  qtbaseDev = builtins.unsafeDiscardStringContext "${pkgs.qt5.qtbase.dev}";
in
{
  options.flatpak.apps = lib.mkOption {
    type = lib.types.listOf lib.types.str;
    default = [ ];
    description = ''
      Flatpak refs to keep installed system-wide from ${remote}: an app ID, or
      ID/arch/branch to pin a branch. Other modules can add their own.
    '';
  };

  options.qbittorrent.wal.enable = lib.mkOption {
    type = lib.types.bool;
    default = true;
    description = "Theme qBittorrent from pywal (wal.targets.qbit, modules/wal.nix).";
  };

  options.telegram.wal.enable = lib.mkOption {
    type = lib.types.bool;
    default = true;
    description = "Theme Telegram from pywal (wal.targets.telegram, modules/wal.nix).";
  };

  config = {
    flatpak.apps = [
      "org.qbittorrent.qBittorrent"
      "org.telegram.desktop"
      # Dropped 2026-12-08, were in the ujust list; add back as needed:
      # "org.winehq.Wine/x86_64/stable-26.08"
      # "io.github.flattool.Warehouse"
      # "com.github.tchx84.Flatseal"
      # "com.ranfdev.DistroShelf"
      # "com.obsproject.Studio"
      # "org.fkoehler.KTailctl"
      # "com.freerdp.FreeRDP"   # what WinApps would use for RDP
      # "org.kde.kdenlive"
    ];

    programs.which-key = {
      entries = [
        {
          key = "t";
          desc = "Telegram";
          cmd = " flatpak run org.telegram.desktop";
        }
      ];
    };

    # qBittorrent's wal theme (modules/wal.nix). pywal renders the theme sources
    # from config/wal/templates/qbit into $WAL_CACHE/qbit; this compiles them
    # with a pinned Qt 5 rcc (catppuccin/qbittorrent's build refuses rcc >= 6),
    # so the catppuccin clone and its nix-shell are no longer needed. The output
    # goes to wal's per-target state; qBittorrent's CustomUIThemePath is pointed
    # there while qBittorrent is closed (it rewrites its conf on exit). The
    # flatpak has `host` filesystem access, so it can read ~/.local/state.
    wal.targets.qbit = lib.mkIf config.qbittorrent.wal.enable {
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
          --launch-cmd "gtk-launch org.qbittorrent.qBittorrent"
      '';
    };

    # Telegram's wal theme (modules/wal.nix), from pkgs/wal-telegram.nix.
    # In Telegram, pick ~/.cache/wal/wal.tdesktop-theme once.
    # Both are mkDefault, so a plain `wal.targets.telegram.hook = ...` (or mode)
    # in user.nix replaces them instead of being appended (hook is types.lines).
    wal.targets.telegram = lib.mkIf config.telegram.wal.enable {
      mode = lib.mkDefault "auto";
      hook = lib.mkDefault ''
        # https://legacy.imagemagick.org/Usage/blur/#blur_args.
        # Reads $XDG_CACHE_HOME/wal; $WAL_CACHE differs under --wallpaper.
        # The theme Telegram loads always lands in ~/.cache/wal.
        XDG_CACHE_HOME="''${WAL_CACHE%/wal}" \
          ${lib.getExe pkgs.wal-telegram} --wal -d "$HOME/.cache/wal" --gaussian-blur 8x8
        _relaunch \
          --kind class \
          --kill-cmd "pkill Telegram" \
          --window-filter "org.telegram.desktop" \
          --launch-cmd "flatpak run org.telegram.desktop"
      '';
      packages = [ pkgs.wal-telegram ];
    };

    home.activation.flatpaks = config.lib.dag.entryAfter [ "writeBoundary" ] ''
      _flatpakSync() {
        local flatpak
        flatpak=$(PATH="$PATH:/usr/bin" command -v flatpak || true)
        if [[ -z $flatpak ]]; then
          warnEcho "flatpak: not installed, skipping flatpak.apps"
          return 0
        fi

        local remote=${lib.escapeShellArg remote}
        local state=${lib.escapeShellArg stateFile}
        local -a apps=(${lib.escapeShellArgs (lib.unique config.flatpak.apps)})
        local -a previous=() keep=()
        if [[ -f $state ]]; then mapfile -t previous < "$state"; fi

        _flatpakListed() {
          local ref
          for ref in "''${apps[@]}"; do [[ $ref == "$1" ]] && return 0; done
          return 1
        }
        _flatpakInstalled() { "$flatpak" info --system "$1" > /dev/null 2>&1; }

        local remotes r
        remotes=$("$flatpak" remotes --system --columns=name 2> /dev/null || true)
        if ! grep -qx "$remote" <<< "$remotes"; then
          noteEcho "flatpak: adding the $remote remote"
          run "$flatpak" remote-add --system --if-not-exists "$remote" ${lib.escapeShellArg remoteUrl} \
            || warnEcho "flatpak: could not add the $remote remote"
        fi
        for r in ${lib.escapeShellArgs unwantedRemotes}; do
          if grep -qx "$r" <<< "$remotes"; then
            noteEcho "flatpak: deleting the $r remote"
            run "$flatpak" remote-delete --system "$r" \
              || warnEcho "flatpak: could not delete the $r remote"
          fi
        done

        local ref removed=""
        for ref in "''${previous[@]}"; do
          if [[ -z $ref ]] || _flatpakListed "$ref" || ! _flatpakInstalled "$ref"; then continue; fi
          noteEcho "flatpak: uninstalling $ref (no longer in flatpak.apps)"
          if run "$flatpak" uninstall --system -y --noninteractive "$ref"; then
            removed=1
          else
            warnEcho "flatpak: could not uninstall $ref, will try again on the next switch"
            keep+=("$ref")
          fi
        done
        if [[ -n $removed ]]; then
          run "$flatpak" uninstall --system --unused -y --noninteractive \
            || warnEcho "flatpak: could not remove unused runtimes"
        fi

        for ref in "''${apps[@]}"; do
          if _flatpakInstalled "$ref"; then continue; fi
          noteEcho "flatpak: installing $ref"
          run "$flatpak" install --system -y --noninteractive "$remote" "$ref" \
            || warnEcho "flatpak: could not install $ref, will try again on the next switch"
        done

        if [[ ! -v DRY_RUN ]]; then
          mkdir -p "$(dirname "$state")"
          printf '%s\n' "''${apps[@]}" "''${keep[@]}" | grep -v '^$' > "$state" || true
        fi
        return 0
      }
      _flatpakSync
    '';
  };
}
