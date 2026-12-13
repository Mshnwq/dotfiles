# programs/mime.nix
{
  lib,
  pkgs,
  config,
  ...
}:
let
  # Launcher entries to hide (desktop-file ids, without ".desktop").
  # Replaces setup/desktops.sh + desktops.txt. Most of these are not on the
  # current image; they are kept so they stay hidden if they come back
  # (a flatpak, waydroid apps, a rebase).
  hiddenDesktopEntries = [
    # system
    "Alacritty"
    "btop"
    "rmpc"
    "kitty"
    "rofi"
    "rofi-theme-selector"
    # opened by keybinds / xdg-open instead of the menu
    # "firefox"
    # "mpv" # home-manager owns mpv.desktop; programs/mpv adds NoDisplay itself
    "vim"
    "nvim"
    "yazi"
    "org.pwmt.zathura"
    "org.kde.kwatchgnupg"
    "obsidian-nvim"
    # waydroid (written into ~/.local/share/applications by waydroid itself)
    "waydroid.com.android.calculator2"
    "waydroid.com.android.contacts"
    "waydroid.com.android.deskclock"
    "waydroid.com.android.documentsui"
    "waydroid.com.android.gallery3d"
    "waydroid.com.android.settings"
    "waydroid.com.android.vending"
    "waydroid.com.google.android.apps.messaging"
    "waydroid.com.google.android.contacts"
    "waydroid.org.lineageos.aperture" # Camera
    "waydroid.org.lineageos.eleven" # Music
    "waydroid.org.lineageos.etar" # Calendar
    "waydroid.org.lineageos.jelly" # Browser
    "waydroid.org.lineageos.recorder"
  ];

  # NoDisplay=true, NOT Hidden=true (which desktops.sh used): per the desktop
  # entry spec Hidden means "deleted", so the app also vanishes from mime /
  # xdg-open -- e.g. zathura (PDF default) and mpv (video default) would stop
  # opening files. NoDisplay only removes it from launchers (rofi drun, menus).
  #
  # Runs at activation like desktops.sh did, because the sources are partly
  # outside Nix (system, flatpak, waydroid). Idempotent:
  #  - copies from the first source dir into ~/.local/share/applications and
  #    adds NoDisplay; re-copied on every switch so it never goes stale
  #  - entries already living in ~/.local/share/applications (waydroid) are
  #    edited in place
  #  - home-manager-managed symlinks there (mpv.desktop) are left alone
  #  - every touched file carries a marker, so dropping an id from the list
  #    un-hides it on the next switch (copies removed, in-place edits undone)
  hideDesktopEntries = pkgs.writeShellScript "hide-desktop-entries" ''
    set -u
    apps="$HOME/.local/share/applications"
    mkdir -p "$apps"
    src_dirs=(
      "$HOME/.local/state/nix/profile/share/applications"
      "$HOME/.nix-profile/share/applications"
      "$HOME/.local/share/flatpak/exports/share/applications"
      "/var/lib/flatpak/exports/share/applications"
      "/usr/local/share/applications"
      "/usr/share/applications"
    )
    wanted=" ${lib.concatStringsSep " " hiddenDesktopEntries} "

    # add NoDisplay=true + marker right after the [Desktop Entry] header,
    # dropping any NoDisplay already in that group
    nodisplay() { # $1 file, $2 marker value
      ${pkgs.gawk}/bin/awk -v m="$2" '
        /^\[/ { grp = $0 }
        grp == "[Desktop Entry]" && /^(NoDisplay|X-HM-NoDisplay)=/ { next }
        { print }
        $0 == "[Desktop Entry]" { print "NoDisplay=true"; print "X-HM-NoDisplay=" m }
      ' "$1" > "$1.tmp" && mv "$1.tmp" "$1"
    }

    # 1. undo entries no longer listed
    for f in "$apps"/*.desktop; do
      [[ -f $f && ! -L $f ]] || continue
      id=''${f##*/}; id=''${id%.desktop}
      [[ $wanted == *" $id "* ]] && continue
      if grep -qx 'X-HM-NoDisplay=copy' "$f"; then
        rm -f "$f"
      elif grep -qx 'X-HM-NoDisplay=inplace' "$f"; then
        sed -i '/^NoDisplay=true$/d; /^X-HM-NoDisplay=inplace$/d' "$f"
      fi
    done

    # 2. hide the listed ones
    hidden=0
    for id in $wanted; do
      dest="$apps/$id.desktop"
      [[ -L $dest ]] && continue # managed by home-manager (e.g. mpv.desktop)
      if [[ -f $dest ]] && ! grep -qx 'X-HM-NoDisplay=copy' "$dest"; then
        nodisplay "$dest" inplace # lives here natively (waydroid)
        hidden=$((hidden + 1))
        continue
      fi
      for dir in "''${src_dirs[@]}"; do
        if [[ -f $dir/$id.desktop ]]; then
          cat "$dir/$id.desktop" > "$dest" # cat: follow store symlinks, write a real file
          chmod 644 "$dest"
          nodisplay "$dest" copy
          hidden=$((hidden + 1))
          break
        fi
      done
    done
    echo "hide-desktop-entries: $hidden entries hidden"
  '';

  flipAssocs =
    assocs:
    lib.pipe assocs [
      (lib.mapAttrsToList mapMimeListToXDGAttrs)
      lib.flatten
      lib.zipAttrs
    ];
  mapMimeListToXDGAttrs =
    prog:
    map (type: {
      "${type}" = "${prog}.desktop";
    });
in
{
  # xdg-open / xdg-mime. The OS image does not ship xdg-utils, and yazi's
  # "open" / "play" openers (programs/yazi/settings.nix) call xdg-open.
  home.packages = [ pkgs.xdg-utils ];

  home.activation.hideDesktopEntries =
    config.lib.dag.entryAfter [ "linkGeneration" ]
      ''
        run ${hideDesktopEntries}
      '';

  xdg.mimeApps =
    let
      associations = flipAssocs {
        ### TEXT EDITOR ###
        "obsidian-nvim" = [
          "text/markdown"
          "text/plain"
        ];

        ### FILE BROWSER ###
        "org.kde.dolphin" = [
          "x-directory/normal"
          "inode/directory"
        ];

        ### DOCUMENT VIEWER ###
        "org.pwmt.zathura" = builtins.map (s: "application/" + s) [
          "pdf"
          "epub"
          "mobi"
        ];

        ### IMAGE VIEWER ###
        "org.kde.gwenview" =
          builtins.map (s: "image/" + s) [
            "bmp"
            "gif"
            "jpeg"
            "jpg"
            "png"
            "tiff"
            "x-bmp"
            "x-pcx"
            "x-tga"
            "x-targa"
            "svg+xml"
            "svg-xml"
            "x-portable-pixmap"
            "x-portable-bitmap"
            "x-portable-greymap"
          ]
          ++ ([
            "application/pcx"
          ]);

        ### VIDEO / AUDIO ###
        # mpv.desktop resolves to ~/.local/share/applications/mpv.desktop (set in
        # programs/mpv), which runs the nixGL-wrapped ~/.local/bin/Mpv.
        "mpv" =
          builtins.map (s: "video/" + s) [
            "mp4"
            "x-matroska"
            "matroska"
            "webm"
            "quicktime"
            "x-msvideo"
            "mpeg"
            "ogg"
            "x-flv"
            "x-ms-wmv"
            "3gpp"
            "mp2t"
          ]
          ++ builtins.map (s: "audio/" + s) [
            "mpeg"
            "flac"
            "ogg"
            "opus"
            "wav"
            "x-wav"
            "aac"
            "mp4"
            "x-m4a"
            "webm"
            "x-opus+ogg"
          ];

        ## other ###
        "guitarpro" = builtins.map (s: "application/" + s) [
          "gpx"
          "x-gpx"
          "x-gpt"
          "x-gnuplot"
          "x-guitarpro"
          "x-guitar-pro"
        ];
      };
    in
    {
      enable = true;
      associations.added = associations;
      defaultApplications = associations;
    };
}
