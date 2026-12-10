# programs/pywal.nix
{
  pkgs,
  config,
  inputs,
  ...
}:
let
  entryAfter = inputs.home-manager.lib.hm.dag.entryAfter [ "writeBoundary" ];

  share = config.xdg.dataHome;
  state = config.xdg.stateHome;
  cfg = config.xdg.configHome;
  cache = config.xdg.cacheHome;
  home = config.home.homeDirectory;

  # ~/.config/builddir lets the user point big theme-build clones (cursors,
  # qbittorrent) somewhere other than the default, e.g. a tmpfs. Fall back to
  # a sane default so the flake still evaluates on a machine that hasn't
  # created the file yet.
  builddirFile = "${cfg}/builddir";
  builddir =
    if builtins.pathExists builddirFile then
      builtins.replaceStrings [ "~" ] [ home ] (builtins.readFile builddirFile)
    else
      "${home}/Documents/.build";

  walCache = "${cache}/wal";
  walLinks = {
    "cava/config" = "${walCache}/custom-cava";
    "dunst/dunstrc" = "${walCache}/custom-dunstrc";
    "gtt/theme.yaml" = "${walCache}/custom-gtt.yaml";
    "yazi/theme.toml" = "${walCache}/custom-yazi.toml";
    "tmux/pywal.conf" = "${walCache}/custom-tmux.conf";
    "glow/pywal.json" = "${walCache}/custom-glow.json";
    "zathura/zathurarc" = "${walCache}/colors-zathura"; # Ctrl+r toggle recolor
    "rofi/shared.rasi" = "${walCache}/custom-rofi.rasi";
    "aerc/stylesets/default" = "${walCache}/custom-aerc";
    "k9s/skins/pywal.yaml" = "${walCache}/custom-k9s.yaml";
    "mpv/themes/pywal.conf" = "${walCache}/custom-mpv.conf";
    "rmpc/themes/pywal.ron" = "${walCache}/custom-rmpc.ron";
    "btop/themes/pywal.theme" = "${walCache}/custom-btop.theme";
    "kitty/custom-kitty.conf" = "${walCache}/custom-kitty.conf";
    "hypr/configs/pywal.lua" = "${walCache}/custom-hyprland.lua";
    "waybar/colors-waybar.css" = "${walCache}/colors-waybar.css";
    "alacritty/colors-alacritty.toml" = "${walCache}/colors-alacritty.toml";
  };

  # --- first-run rice setup -----------------------------------------------
  # Replaces `ujust install-rice` (setup/theme.sh). ~/.config/dots is stowed
  # from the dotfiles repo and ships rices/<name>/walls/; the themes repo
  # supplies everything else that lives beside it.
  dotsDir = "${cfg}/dots";
  riceName = "default";
  riceWall = "${dotsDir}/rices/${riceName}/walls/glacier.png";
  themesMarker = "${dotsDir}/rices/.themes-installed";

  setupRice = pkgs.writeShellScript "pywal-setup-rice" ''
    # Every step is guarded by the artefact it produces, so later switches are
    # a no-op and an interrupted first run is resumed rather than skipped.
    #
    # Nothing here aborts the activation. A step that fails leaves its guard
    # unsatisfied and is retried on the next switch, which matters because two
    # of them touch the network. Warnings go to stderr; the script always
    # exits 0.

    if [ ! -d "${dotsDir}/rices/${riceName}" ]; then
      echo "pywal: ${dotsDir}/rices/${riceName} is missing -" \
           "run install-dotfiles (stow) first; skipping rice setup" >&2
      exit 0
    fi

    # 1. which rice is active
    if [ ! -f "${dotsDir}/.rice" ]; then
      echo "${riceName}" > "${dotsDir}/.rice"
    fi

    # 2. which wallpaper within it
    if [ ! -f "${dotsDir}/rices/.wall" ]; then
      echo "${riceWall}" > "${dotsDir}/rices/.wall"
    fi

    # 3. the themes repo, flattened into rices/ the way theme.sh did. Cloned
    #    to a scratch path first so a half-finished clone can never be
    #    mistaken for a finished install.
    # On an established machine the themes are already in rices/ (installed by
    # an earlier run, by hand, or by stow). Record that and never clone: this
    # step is first-run/VM setup only, and activation should not touch the
    # network on a live system. "Already set up" = rices/ holds any theme
    # directory other than the stow-provided ${riceName}.
    if [ ! -f "${themesMarker}" ]; then
      for _d in "${dotsDir}/rices"/*/; do
        [ -d "$_d" ] || continue
        case "$(basename "$_d")" in
          ${riceName}) ;;
          *)
            echo "pywal: rices/ already populated ($(basename "$_d")); marking" \
                 "themes installed without cloning" >&2
            touch "${themesMarker}"
            break
            ;;
        esac
      done
    fi

    if [ ! -f "${themesMarker}" ]; then
      scratch="${dotsDir}/rices/.themes-clone"
      rm -rf "$scratch"
      cloned=0
      for _attempt in 1 2 3; do
        if ${pkgs.git}/bin/git clone --depth 1 \
             https://github.com/mshnwq/themes.git "$scratch"; then
          cloned=1
          break
        fi
        rm -rf "$scratch"
        sleep 3
      done
      if [ "$cloned" = 1 ]; then
        rm -rf "$scratch/.git"
        moved_ok=1
        for entry in "$scratch"/* "$scratch"/.[!.]*; do
          [ -e "$entry" ] || continue
          mv "$entry" "${dotsDir}/rices/" \
            || {
              moved_ok=0
              echo "pywal: could not move $(basename "$entry") into rices/" >&2
            }
        done
        rm -rf "$scratch"
        # Only claim success if everything actually landed, so a partial
        # install is retried instead of being marked done.
        [ "$moved_ok" = 1 ] && touch "${themesMarker}"
      else
        echo "pywal: could not clone the themes repo; retrying on next switch" >&2
      fi
    fi

    # 4. generate the colour cache. This is the step that makes every walLinks
    #    symlink above resolve - until wal has run once they all dangle.
    if [ ! -f "${walCache}/colors" ]; then
      wall=$(cat "${dotsDir}/rices/.wall")
      if [ -f "$wall" ]; then
        # Same flags theme.sh used: -s skip terminals, -t skip tty, -i image.
        # The wal wrapper already carries imagemagick, so no PATH work needed.
        ${pkgs.pywal16}/bin/wal -sti "$wall" \
          || echo "pywal: wal failed; retrying on next switch" >&2
      else
        echo "pywal: wallpaper $wall does not exist; skipping wal" >&2
      fi
    fi

    # install-rice also did this. rmdir only removes them when empty.
    rmdir "$HOME/Templates" "$HOME/Public" 2>/dev/null || true

    exit 0
  '';

  # pywalfox: theme.sh ran `pywalfox install` to write the browser's
  # native-messaging manifest. Not repeated here - programs/firefox/shyfox.nix
  # already installs that manifest declaratively, and thunderbird.nix sets
  # nativeMessagingHosts, so doing it imperatively would fight them.

  # The wallpaper can only be set from inside a running session. At
  # home-manager activation time we are in a TTY, where pywal refuses with
  # "Wallpaper setting not supported for 'tty' session type" -- which is why
  # setupRice above passes -n and generates colours only.
  #
  # hypr.nix runs `dbus-update-activation-environment --systemd --all`, so
  # WAYLAND_DISPLAY reaches the systemd user environment and a unit bound to
  # graphical-session.target can talk to the compositor. Doing it as a unit
  # rather than a hyprland `exec-once` keeps it in the journal, where a
  # failure is visible instead of silent.
  setWallpaper = pkgs.writeShellScript "pywal-set-wallpaper" ''
    set -eu
    ptr="${cfg}/dots/rices/.wall"
    if [ ! -f "$ptr" ]; then
      echo "no $ptr yet; nothing to set"
      exit 0
    fi
    wall=$(cat "$ptr")
    if [ ! -f "$wall" ]; then
      echo "wallpaper $wall does not exist"
      exit 0
    fi
    # awww-daemon is started by hyprland's own autostart, not by systemd, so
    # it may not be accepting clients yet when this unit runs.
    for _ in $(${pkgs.coreutils}/bin/seq 1 15); do
      if ${pkgs.awww}/bin/awww img "$wall"; then
        echo "wallpaper set: $wall"
        exit 0
      fi
      sleep 1
    done
    echo "awww-daemon did not accept a client within 15s" >&2
    exit 1
  '';

  # Shared by the cursor/qbittorrent setup scripts below.
  cloneIfMissingFn = ''
    clone_if_missing() {
      local url="$1" dest="$2"
      if [ ! -d "$dest" ]; then
        ${pkgs.git}/bin/git clone "$url" "$dest"
      fi
    }
  '';

  linkWalTheme = pkgs.writeShellScript "pywal-link-theme" ''
    ${builtins.concatStringsSep "\n" (
      builtins.map (
        target:
        let
          dir = builtins.dirOf "${cfg}/${target}";
        in
        ''
          mkdir -p "${dir}"
          ln -sf "${walLinks.${target}}" "${cfg}/${target}"
        ''
      ) (builtins.attrNames walLinks)
    )}

    # TODO: should be if guitar pro is enabled
    mkdir -p "$HOME/Documents/GP8"
  '';

  setupKvantumTheme = pkgs.writeShellScript "pywal-setup-kvantum" ''
    mkdir -p "${cfg}/Kvantum"
    mkdir -p "${cache}/wal/Plasma"/{Pywal,PywalNT}
    ln -sf "${cache}/wal/Plasma/Pywal" "${cfg}/Kvantum/Pywal"
    ln -sf "${cache}/wal/Plasma/PywalNT" "${cfg}/Kvantum/PywalNT"

    mkdir -p "${share}/color-schemes"
    ln -sf "${cache}/wal/Plasma/color-scheme.colors" "${share}/color-schemes/Pywal.colors"

    kvantum_file="${cfg}/Kvantum/kvantum.kvconfig"
    if [ ! -f "$kvantum_file" ]; then
      echo -e "[General]\ntheme=Pywal\n\n[Applications]\nPywalNT=gwenview, systemsettings" > "$kvantum_file"
    fi
  '';

  fetchWalTelegram = pkgs.writeShellScript "pywal-fetch-wal-telegram" ''
    if [ ! -x "$HOME/.local/bin/wal-telegram" ]; then
      ${pkgs.curl}/bin/curl -fsSL https://raw.githubusercontent.com/guillaumeboehm/wal-telegram/refs/heads/master/colors.wt-constants > "$HOME/.local/bin/colors.wt-constants"
      ${pkgs.curl}/bin/curl -fsSL https://raw.githubusercontent.com/guillaumeboehm/wal-telegram/refs/heads/master/wal-telegram > "$HOME/.local/bin/wal-telegram"
      chmod +x "$HOME/.local/bin/wal-telegram"
      # Dont forget to set in telegram app to ~/.cache/wal/wal.tdesktop-theme
    fi
  '';

  setupCursorTheme = pkgs.writeShellScript "pywal-setup-cursors" ''
    ${cloneIfMissingFn}
    BUILDDIR=${builddir}

    clone_if_missing https://github.com/mshnwq/cursors "$BUILDDIR/cursors"
    mkdir -p "$BUILDDIR/cursors/dist"
    mkdir -p "${share}/icons"
    ln -sf "$BUILDDIR/cursors/dist/catppuccin-mocha-pywal-cursors" \
        "${share}/icons/catppuccin-mocha-pywal-cursors"
    mkdir -p "${cache}/wal/cursors"
  '';

  setupKeepassxcConfig = pkgs.writeShellScript "pywal-setup-keepassxc" ''
    mkdir -p "${cfg}/keepassxc"
    keepass_file="${cfg}/keepassxc/keepassxc.ini"
    if [ ! -f "$keepass_file" ]; then
      cat > "$keepass_file" <<'EOF'
    [General]
    ConfigVersion=2

    [Browser]
    CustomProxyLocation=
    Enabled=true

    [GUI]
    TrayIconAppearance=monochrome-light
    ApplicationTheme=classic

    [PasswordGenerator]
    AdditionalChars=
    ExcludedChars=
    EOF
    fi
  '';

  setupQbittorrentTheme = pkgs.writeShellScript "pywal-setup-qbittorrent" ''
    ${cloneIfMissingFn}
    BUILDDIR=${builddir}

    if [ ! -d "$BUILDDIR/qbittorrent" ]; then
      clone_if_missing https://github.com/catppuccin/qbittorrent "$BUILDDIR/qbittorrent"
      sed -i -e :a -e '$d;N;2,3ba' -e 'P;D' "$BUILDDIR/qbittorrent/tools/build"
      echo 'rcc src/catppuccin-pywal/resources.qrc -o dist/catppuccin-pywal.qbtheme -binary' >> "$BUILDDIR/qbittorrent/tools/build"
    fi
    mkdir -p "${cache}/wal/qbit"/{icons/pywal,catppuccin-pywal}
    ln -sf "${cache}/wal/qbit/catppuccin-pywal" \
      "$BUILDDIR/qbittorrent/src/catppuccin-pywal"
    ln -sf "${cache}/wal/qbit/icons/pywal" \
      "$BUILDDIR/qbittorrent/src/icons/pywal"
  '';

  linkFonts = pkgs.writeShellScript "pywal-link-fonts" ''
    FONTS_DIR="$HOME/.local/share/fonts"
    if [ ! -d "$FONTS_DIR" ]; then
      ln -sf "${state}/nix/profile/share/fonts" "$FONTS_DIR"
    fi
  '';

  installPapirusIcons = pkgs.writeShellScript "pywal-install-papirus-icons" ''
    ICONS_DIR="$HOME/.local/share/icons"
    if [ ! -d "$ICONS_DIR/Papirus" ]; then
      ICONS_VERSION="20250501"
      mkdir -p "$ICONS_DIR"
      tmp=$(mktemp --suffix=.zip)
      ${pkgs.curl}/bin/curl -L --fail -o "$tmp" \
        https://github.com/PapirusDevelopmentTeam/papirus-icon-theme/archive/refs/tags/$ICONS_VERSION.zip
      ${pkgs.unzip}/bin/unzip "$tmp" -d "$ICONS_DIR"
      rm -f "$tmp"
      ZIPROOT="papirus-icon-theme-$ICONS_VERSION"
      mv "$ICONS_DIR/$ZIPROOT/Papirus" "$ICONS_DIR/"
      mv "$ICONS_DIR/$ZIPROOT/Papirus-Dark" "$ICONS_DIR/"
      mv "$ICONS_DIR/$ZIPROOT/Papirus-Light" "$ICONS_DIR/"
      rm -rf "$ICONS_DIR/$ZIPROOT"
    fi
  '';
in
{
  home.packages =
    with pkgs;
    [
      vips
      xrandr
      pywal16
      highlight
      imagemagick
      papirus-folders # cli tool
      kdePackages.qtstyleplugin-kvantum
      noto-fonts # has the ancient texts
    ]
    ++ (with pkgs.nerd-fonts; [
      symbols-only
      jetbrains-mono
    ]);

  # Arabic generic-family mapping.
  #
  # The OS image ships NO Arabic font at all -- /usr/share/fonts has zero
  # Arabic-capable faces -- so all six come from noto-fonts above. What the
  # image also stopped shipping is the fontconfig snippets that Fedora's
  # google-noto-*-arabic-fonts RPMs install, and those are what decide WHICH
  # face answers for a generic family. Without them fontconfig had no
  # preference and resolved sans-serif:lang=ar to Noto Kufi Arabic, a
  # geometric display face, which is why Arabic text changed appearance.
  #
  # Measured before / after:
  #   sans-serif:lang=ar   Noto Kufi Arabic  ->  Noto Sans Arabic
  #   serif:lang=ar        Noto Naskh Arabic (already correct, unchanged)
  #   monospace:lang=ar    Adwaita Mono      ->  Noto Sans Arabic
  #
  # Adwaita Mono carries no Arabic glyphs, so monospace Arabic has to land on
  # a proportional face either way; naming it beats letting fontconfig pick.
  home.file."${config.xdg.configHome}/fontconfig/conf.d/65-arabic.conf" = {
    force = true;
    text = ''
      <?xml version="1.0"?>
      <!DOCTYPE fontconfig SYSTEM "urn:fontconfig:fonts.dtd">
      <fontconfig>
        <match target="pattern">
          <test name="lang" compare="contains"><string>ar</string></test>
          <test name="family"><string>sans-serif</string></test>
          <edit name="family" mode="prepend" binding="strong"><string>Noto Sans Arabic</string></edit>
        </match>
        <match target="pattern">
          <test name="lang" compare="contains"><string>ar</string></test>
          <test name="family"><string>serif</string></test>
          <edit name="family" mode="prepend" binding="strong"><string>Noto Naskh Arabic</string></edit>
        </match>
        <match target="pattern">
          <test name="lang" compare="contains"><string>ar</string></test>
          <test name="family"><string>monospace</string></test>
          <edit name="family" mode="append" binding="strong"><string>Noto Sans Arabic</string></edit>
        </match>
      </fontconfig>
    '';
  };
  # Arabic CHARACTER fallback. 65-arabic.conf only fires when the request says
  # lang=ar. Chromium/QtWebEngine apps (zapzap, Electron) do not: they ask for
  # "a sans-serif that has U+0627" in the UI locale (lang=en), and fontconfig
  # answered Noto Kufi Arabic (sans), Noto Nastaliq Urdu (mono). Ranking the
  # Arabic face right after the Latin default in each generic family fixes the
  # character lookup without changing which font Latin text gets (verified with
  # fc-match: sans-serif / serif / monospace / Helvetica / Segoe UI unchanged).
  #   sans-serif:charset=0627  Noto Kufi Arabic    ->  Noto Sans Arabic
  #   monospace:charset=0627   Noto Nastaliq Urdu  ->  Noto Sans Arabic
  #   serif:charset=0627       Noto Naskh Arabic (already correct)
  home.file."${config.xdg.configHome}/fontconfig/conf.d/66-arabic-fallback.conf" = {
    force = true;
    text = ''
      <?xml version="1.0"?>
      <!DOCTYPE fontconfig SYSTEM "urn:fontconfig:fonts.dtd">
      <fontconfig>
        <alias binding="same">
          <family>sans-serif</family>
          <prefer><family>Noto Sans</family><family>Noto Sans Arabic</family></prefer>
        </alias>
        <alias binding="same">
          <family>serif</family>
          <prefer><family>Noto Serif</family><family>Noto Naskh Arabic</family></prefer>
        </alias>
        <alias binding="same">
          <family>monospace</family>
          <prefer><family>Adwaita Mono</family><family>Noto Sans Arabic</family></prefer>
        </alias>
      </fontconfig>
    '';
  };

  # https://github.com/charmbracelet/glamour/blob/master/styles/gallery/README.md
  home.file."${config.xdg.configHome}/glow/glow.yml" = {
    force = true;
    text = ''
      style: "${config.xdg.configHome}/glow/pywal.json"
      width: 80
    '';
  };

  systemd.user.services.pywal-wallpaper = {
    Unit = {
      Description = "Set the pywal rice wallpaper for this session";
      After = [ "graphical-session.target" ];
      PartOf = [ "graphical-session.target" ];
    };
    Service = {
      Type = "oneshot";
      RemainAfterExit = true;
      ExecStart = "${setWallpaper}";
    };
    Install.WantedBy = [ "graphical-session.target" ];
  };

  home.activation = {
    linkWalTheme = entryAfter "$DRY_RUN_CMD ${linkWalTheme}";
    setupKvantumTheme = entryAfter "$DRY_RUN_CMD ${setupKvantumTheme}";
    fetchWalTelegram = entryAfter "$DRY_RUN_CMD ${fetchWalTelegram}";
    setupCursorTheme = entryAfter "$DRY_RUN_CMD ${setupCursorTheme}";
    setupKeepassxcConfig = entryAfter "$DRY_RUN_CMD ${setupKeepassxcConfig}";
    setupQbittorrentTheme = entryAfter "$DRY_RUN_CMD ${setupQbittorrentTheme}";
    installPapirusIcons = entryAfter "$DRY_RUN_CMD ${installPapirusIcons}";
    linkFonts = entryAfter "$DRY_RUN_CMD ${linkFonts}";
    setupRice = entryAfter "$DRY_RUN_CMD ${setupRice}";
  };
}
# https://nix.catppuccin.com/getting-started/flakes/
