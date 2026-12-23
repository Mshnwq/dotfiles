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

  options.telegram.wal.enable = lib.mkOption {
    type = lib.types.bool;
    default = true;
    description = "Theme Telegram from pywal (wal.targets.telegram, modules/wal.nix).";
  };

  config = {
    flatpak.apps = [
      "org.telegram.desktop"
      # From Nix instead: qBittorrent and OBS, sandboxed (programs/qbittorrent.nix,
      # programs/obs.nix), and DistroShelf (programs/distrobox.nix).
      # Dropped 2026-12-08, were in the ujust list; add back as needed:
      # "org.winehq.Wine/x86_64/stable-26.08"
      # "io.github.flattool.Warehouse"
      # "com.github.tchx84.Flatseal"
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
