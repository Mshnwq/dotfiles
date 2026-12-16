# programs/pywal.nix
{
  lib,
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

  walCache = "${cache}/wal";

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

    # 4. generate the colour cache. Every wal.targets copy (and the "off" links)
    #    starts from it; walTargetFiles seeds the copies on the next switch.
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

  # Cursor themes (wal.targets.cursor / wojak). The build tools are pinned to this
  # nixpkgs but kept out of the closure (inkscape alone is large): the builder
  # fetches them from cache.nixos.org on its first build, like qbit's rcc.
  lazy = p: builtins.unsafeDiscardStringContext "${p}";
  cursorTools = map lazy (
    with pkgs;
    [
      inkscape
      xcursorgen
      catppuccin-whiskers
      zip
      just
      python3
    ]
  );
  cursorPython = map lazy (
    with pkgs.python3Packages;
    [
      pyside6
      shiboken6
    ]
  );
  cursorStorePaths = cursorTools ++ cursorPython;
  # The cursor sources (github.com/mshnwq/cursors). The build copies them, so this
  # is the only source; bump rev + hash here to change them.
  cursorSrc = pkgs.fetchFromGitHub {
    owner = "mshnwq";
    repo = "cursors";
    rev = "6032da35971b9cbc2d478b5e4a95d2488a1529e0";
    hash = "sha256-/N4VGQzkr4rV6/C2Y3MPX3jqlNMUxdeBfpQNeH3p9E4=";
  };
  cursorBuild = pkgs.writeShellScript "wal-cursor-build" ''
    # usage: wal-cursor-build <default|soy> <#rrggbb>
    # Builds catppuccin-mocha-pywal-cursors for one colour into the wal cache (reused
    # on a hit; keyed by source rev too, so a bump rebuilds) and points the icon
    # theme at it. The sources come from the store and are copied, never edited.
    set -euo pipefail
    variant=$1 color=''${2#\#} repo=${cursorSrc}
    builds="${walCache}/cursors"
    out="$builds/$variant-$color-${builtins.substring 0 7 cursorSrc.rev}"
    link="${share}/icons/catppuccin-mocha-pywal-cursors"

    if [[ ! -d $out ]]; then
      [[ -f $repo/src/$variant.svg ]] || { echo "wal-cursor-build: no $repo/src/$variant.svg" >&2 && exit 1; }
      # Pinned tools, outside the closure: fetch whatever a GC removed.
      missing=()
      for p in ${lib.concatStringsSep " " cursorStorePaths}; do
        [[ -e $p ]] || missing+=("$p")
      done
      ((''${#missing[@]} == 0)) || nix-store --realise "''${missing[@]}" >/dev/null

      mkdir -p "$builds"
      tmp=$(mktemp -d "$builds/.build.XXXXXX")
      trap 'rm -rf "$tmp"' EXIT
      cp -r "$repo"/{build,justfile,scripts,src,AUTHORS,LICENSE} "$tmp"/
      chmod -R u+w "$tmp" # store copies are read-only
      cp "$tmp/src/$variant.svg" "$tmp/src/svgs/default.svg"
      sed -i -E 's|(replace\(from="FF0000", to=")[^"]*(")|\1'"$color"'\2|' "$tmp/src/templates/svgs.tera"
      (
        cd "$tmp"
        PATH="${
          lib.concatMapStringsSep ":" (p: "${p}/bin") cursorTools
        }:$PATH" PYTHONPATH="${
          lib.concatMapStringsSep ":" (
            p: "${p}/${pkgs.python3.sitePackages}"
          ) cursorPython
        }" just build mocha pywal
      )
      cp -r "$tmp/dist/catppuccin-mocha-pywal-cursors" "$tmp/out"
      mv "$tmp/out" "$out"
    fi

    mkdir -p "''${link%/*}"
    ln -sfn "$out" "$link"
  '';
  cursorHook = variant: ''
    [[ -n $color3 ]] || return 1
    ${cursorBuild} ${variant} "$color3"
    hyprctl setcursor 'Catppuccin Mocha Pywal' 18
  '';

in
{
  # pywal targets for the cursor theme (modules/wal.nix). wojak is the "soy" variant, picker only.
  imports = [
    (
      { config, ... }:
      {
        options.glow.wal.enable = lib.mkOption {
          type = lib.types.bool;
          default = true;
          description = "Recolour glow per wal run (wal.targets.glow, modules/wal.nix).";
        };
        # Files only: the app reads its theme when it starts. Disabled = "off": the
        # file links straight to the global ~/.cache/wal render.
        config.wal.targets.glow = {
          mode = lib.mkDefault (if config.glow.wal.enable then "auto" else "off");
          files."glow/pywal.json" = "custom-glow.json";
        };
      }
    )
    (
      { config, ... }:
      {
        options.cursor.wal.enable = lib.mkOption {
          type = lib.types.bool;
          default = true;
          description = "Rebuild the pywal cursor theme per wal run (wal.targets.cursor / wojak).";
        };
        config.wal.targets = lib.mkIf config.cursor.wal.enable {
          cursor = {
            mode = lib.mkDefault "auto";
            hook = lib.mkDefault (cursorHook "default");
            timeout = lib.mkDefault 600; # first build after a GC fetches inkscape & co.
          };
          wojak = {
            mode = lib.mkDefault "manual";
            hook = lib.mkDefault (cursorHook "soy");
            timeout = lib.mkDefault 600;
          };
        };
      }
    )
  ];

  home.packages =
    with pkgs;
    [
      vips
      xrandr
      pywal16
      highlight
      imagemagick
      noto-fonts # has the ancient texts
    ]
    ++ (with pkgs.nerd-fonts; [
      symbols-only
      jetbrains-mono
    ]);

  # Nix fonts (noto, nerd-fonts above): home-manager adds the profile's font
  # directories to fontconfig (conf.d/10-hm-fonts.conf). Replaces the linkFonts
  # activation that symlinked ~/.local/share/fonts to the profile.
  fonts.fontconfig.enable = true;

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
  home.file."${config.xdg.configHome}/fontconfig/conf.d/66-arabic-fallback.conf" =
    {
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

  # The OS image gives every /usr directory mtime 0, so fontconfig never sees that an
  # image update changed /usr/share/fonts and keeps its cache for it forever. Nix-built
  # apps (kitty, Firefox, zapzap) then pick fonts that no longer exist: Arabic resolved to
  # the removed google-noto-vf/NotoSansArabic[wght].ttf and fell back to boxes. This
  # rescans /usr/share/fonts once per login, only when its file list changed (~20 ms
  # check, ~2 s rescan).
  systemd.user.services.fontconfig-usr-refresh = {
    Unit.Description = "Rescan /usr/share/fonts after an OS image changed it";
    Service = {
      Type = "oneshot";
      ExecStart = toString (
        pkgs.writeShellScript "fontconfig-usr-refresh" ''
          set -eu
          stamp="${cache}/fontconfig/usr-fonts.stamp"
          sum=$(${pkgs.findutils}/bin/find /usr/share/fonts -type f -printf '%p %s\n' \
            | ${pkgs.coreutils}/bin/sort | ${pkgs.coreutils}/bin/md5sum)
          [ "$sum" = "$(cat "$stamp" 2>/dev/null)" ] && exit 0
          ${pkgs.fontconfig.bin}/bin/fc-cache -f /usr/share/fonts
          mkdir -p "''${stamp%/*}"
          echo "$sum" > "$stamp"
          echo "rescanned /usr/share/fonts"
        ''
      );
    };
    Install.WantedBy = [ "default.target" ];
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
    # The old linkFonts made ~/.local/share/fonts a link to the profile's fonts.
    # fonts.fontconfig now lists that directory itself; with both, every font is
    # indexed twice. Only that exact link is removed.
    fontsLinkMigrate = entryAfter ''
      if [ -L "${share}/fonts" ] && [ "$(readlink "${share}/fonts")" = "${state}/nix/profile/share/fonts" ]; then
        run rm "${share}/fonts"
      fi
    '';
    setupRice = entryAfter "$DRY_RUN_CMD ${setupRice}";
  };
}
# https://nix.catppuccin.com/getting-started/flakes/
