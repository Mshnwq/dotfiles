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
{ config, lib, ... }:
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
