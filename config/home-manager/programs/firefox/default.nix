# firefox/default.nix
{
  lib,
  pkgs,
  config,
  inputs,
  ...
}:
let
  user = config.home.username;
  profileId = key: "${user}.${key}";

  mkDefaultTheme =
    key:
    (import ./shyfox.nix) {
      profile = key;
      inherit extensions;
    };

  profiles = {
    default = {
      id = 0;
      extraSettings = {
        "browser.newtabpage.pinned" = browser-pinned;
      };
      extraExtensions = with extensions.rycee; [
        # bitwarden
        cookies-txt
      ];
      search = {
        force = true;
        default = "ddg";
        engines = import ./search-engines.nix { inherit lib; };
      };
      imports = key: [
        ((import ./blocking.nix) (profileId key))
        ((import ./youtube.nix) (profileId key))
        (mkDefaultTheme (profileId key))
      ];
    };
    dummy = {
      id = 1;
      imports = key: [
        (mkDefaultTheme (profileId key))
      ];
    };
    ict = {
      id = 2;
      imports = key: [
        (mkDefaultTheme (profileId key))
      ];
    };
  };

  commonSettings = {
    # https://github.com/nix-community/home-manager/pull/6389
    "extensions.webextensions.ExtensionStorageIDB.enabled" = false;
    # Do not require manual intervention to enable extensions.
    # This might be a security hole.
    "extensions.autoDisableScopes" = 0;
    # Hardware
    "gfx.webrender.all" = true;
    ### from Bazzite Repo ###
    "media.ffmpeg.vaapi.enabled" = true;

    # AV1 off, deliberately, and not as a workaround. This GPU is Gen9.5
    # (Comet Lake, UHD 620) and Intel AV1 hardware decode only starts at
    # Gen12, so an AV1 stream is decoded on the CPU however well VA-API is
    # set up. YouTube prefers AV1 when the browser accepts it; refusing it
    # makes YouTube serve VP9, which iHD decodes in hardware.
    #
    # Revisit on a Gen12-or-newer machine, where AV1 is the better codec and
    # this line becomes a pessimisation.
    "media.av1.enabled" = false;
    # not hw but bazzite still
    "media.webspeech.synth.enabled" = false;
    "reader.parse-on-load.enabled" = false;
    # remove machine learning
    "extensions.ml.enabled" = false;
    "browser.ml.chat.enabled" = false;
    # Don't show blue dot to notify about AI chat.
    "sidebar.notification.badge.aichat" = false;
    # No sponsored suggestions.
    "browser.urlbar.suggest.quicksuggest.sponsored" = false;
    # Allow playing DRM-controlled content.
    "media.eme.enabled" = true;
    # Tell websites not to sell or share my data.
    "privacy.globalprivacycontrol.enabled" = true;
    # Disable "Firefox Labs" because I'm afraid of it messing with extensions and user chrome.
    # Note that `enabled = false` is the correct value to disable, despite being named "opt-out".
    "app.shield.optoutstudies.enabled" = false;
    # <https://wiki.archlinux.org/title/Firefox#XDG_Desktop_Portal_integration>
    "widget.use-xdg-desktop-portal.file-picker" = 1;
    "widget.use-xdg-desktop-portal.mime-handler" = 1;
    "widget.use-xdg-desktop-portal.open-uri" = 1;
    # other
    "browser.shell.checkDefaultBrowser" = false;
    "browser.download.autohideButton" = false;
    "browser.tabs.inTitlebar" = 0;
    "browser.tabs.warnOnClose" = true;
    "browser.urlbar.placeholderName" = "DuckDuckGo";
    "browser.urlbar.placeholderName.private" = "DuckDuckGo";
    "datareporting.usage.uploadEnabled" = "false";
    "datareporting.healthreport.logging.consoleEnabled" = false;
    "datareporting.healthreport.service.enabled" = false;
    "datareporting.healthreport.service.firstRun" = false;
    "datareporting.healthreport.uploadEnabled" = false;
    "browser.urlbar.suggest.recentsearches" = false;
    "browser.urlbar.suggest.searches" = false;
    # Unload tabs idle for 90 minutes (off by default on Linux). The 100% threshold
    # is meant to count as "low memory" all the time, so they go without waiting for
    # a real shortage. Check with about:unloads; see .claude/BROWSER.md.
    "browser.tabs.unloadOnLowMemory" = true;
    "browser.low_commit_space_threshold_percent" = 100;
    "browser.tabs.min_inactive_duration_before_unload" = 5400000;
  };

  extensions = {
    rycee = pkgs.nur.repos.rycee.firefox-addons;
    custom = pkgs.callPackage ./addons.nix {
      inherit lib;
      inherit (pkgs.nur.repos.rycee.firefox-addons) buildFirefoxXpiAddon;
    };
  };
  baseExtensions = with extensions.rycee; [
    search-by-image
    clearurls
  ];
  # keepassxc-browser

  browser-pinned =
    if
      config.sops.secrets ? "browser-pinned"
      && builtins.pathExists config.sops.secrets."browser-pinned".path
    then
      builtins.readFile config.sops.secrets."browser-pinned".path
    else
      ''[{"url":"https://www.youtube.com/","baseDomain":"youtube.com"},{"url":"https://github.com/","baseDomain":"github.com"}]'';

  # Dark Reader's dark-scheme colours from wal, for every ShyFox profile.
  # Dark Reader reads storage.local (browser-extension-data/<id>/storage.js,
  # since ExtensionStorageIDB is off) only at startup and rewrites it on exit,
  # so this only writes while no Firefox runs; a running one gets the colours
  # at its next start. Not declared via extensions.settings: that would be a
  # read-only store link that can't follow wal. Colours come from
  # ~/.config/pywalfox/colors.json (the firefox wal target's copy), mapped as
  # pywalfox maps them for the browser (background color0, text color7), so
  # pages match the frame even if special.* differs. Lowercased:
  # Dark Reader rejects anything but #rrggbb.
  # syncSettings=false makes Dark Reader use storage.local only;
  # detectDarkTheme=false recolours already-dark sites too.
  walSync = pkgs.writeShellApplication {
    name = "firefox-wal-sync";
    runtimeInputs = with pkgs; [
      coreutils
      procps
      jq
    ];
    text = ''
      colors="${config.xdg.configHome}/pywalfox/colors.json"
      [[ -r $colors ]] || exit 0
      # comm of the main process is .firefox-wrapped (15-char cut); -x on comm
      # cannot match this script's own command line, unlike pgrep -f.
      if pgrep -u "$(id -u)" -x 'firefox|firefox-bin|\.firefox-wrappe' >/dev/null; then
        exit 0
      fi
      status=0
      for profile in ${lib.escapeShellArgs config.firefox.wal.darkreaderProfiles}; do
        dir="${config.home.homeDirectory}/${config.programs.firefox.profilesPath}/$profile/browser-extension-data/addon@darkreader.org"
        file="$dir/storage.js"
        mkdir -p "$dir"
        [[ -s $file ]] || echo '{}' >"$file"
        if jq --slurpfile wal "$colors" '
          ($wal[0].colors | map_values(ascii_downcase)) as $c
          | .schemeVersion = 2 | .syncSettings = false | .fetchNews = false
          | .detectDarkTheme = false
          | .theme = ((.theme // {}) + {
              darkSchemeBackgroundColor: $c.color0,
              darkSchemeTextColor: $c.color7,
              lightSchemeBackgroundColor: $c.color7,
              lightSchemeTextColor: $c.color0,
              selectionColor: $c.color4
            })' "$file" >"$file.tmp"; then
          mv -- "$file.tmp" "$file"
        else
          rm -f -- "$file.tmp"
          echo "firefox-wal-sync: $file not updated" >&2
          status=1
        fi
      done
      exit "$status"
    '';
  };
  # pkgs.firefox with bin/firefox replaced by a launcher, so every way of starting it
  # (PATH, $BROWSER, desktop entry) gets the same treatment: Dark Reader sync, its own
  # memory-capped scope (firefox.cgroup.enable) and nixGL.
  wrapFirefox =
    package:
    let
      # MemoryMax does not count swapped pages, hence the separate zram cap.
      scopeProperties = lib.optionals config.firefox.cgroup.enable [
        "MemoryHigh=5G"
        "MemoryMax=6G"
        "MemorySwapMax=3G"
        "ManagedOOMMemoryPressure=kill"
        "ManagedOOMMemoryPressureLimit=50%"
      ];
      # The shebang must stay `env bash`: that keeps the process name "bash". Named
      # "firefox", walSync's pgrep would take this script for a running Firefox.
      launcher = pkgs.writeScript "firefox-launcher" ''
        #!/usr/bin/env bash
        ${walSync}/bin/firefox-wal-sync || true
        scope=()
        # Without a reachable user manager Firefox still starts, just unscoped.
        if [[ -n "${
          toString (scopeProperties != [ ])
        }" && -S "''${XDG_RUNTIME_DIR:-}/systemd/private" ]]; then
          scope=(systemd-run --user --scope --quiet --collect --expand-environment=no
            --slice=app.slice ${
              lib.concatMapStringsSep " " (p: "-p ${lib.escapeShellArg p}") scopeProperties
            } --)
        fi
        exec "''${scope[@]}" env LIBVA_DRIVER_NAME=iHD DISPLAY= MOZ_ENABLE_WAYLAND=1 MOZ_USE_XINPUT2=1 \
          ${config.lib.nixGL.wrap package}/bin/firefox "$@"
      '';
    in
    pkgs.symlinkJoin {
      inherit (package) name meta;
      paths = [ package ];
      postBuild = "ln -sfn ${launcher} $out/bin/firefox";
    }
    // {
      inherit (package) version;
      # home-manager calls .override to add policies; wrap the result again.
      override = lib.setFunctionArgs (args: wrapFirefox (package.override args)) (
        lib.functionArgs package.override
      );
    };

in
# user.nix passes the firefox.* options: (firefox { ... })
settings: {
  sops.secrets = {
    browser-pinned.mode = "0400";
    obsidian-web-clipper = {
      mode = "0400";
      path = "${config.xdg.configHome}/obsidian-web-clipper.json";
    };
    vaultwarden-url.mode = "0400";
  };

  # Points Bitwarden at the self-hosted server: Firefox hands the plugin this file as
  # managed storage. Rendered at activation, so the address is in neither git nor the
  # store. ~/Desktop/Agent/Firefox copies it for its own Firefox.
  sops.templates.bitwarden-managed-storage =
    let
      id = "{446900e4-71c2-419f-a6a7-df9c091e268b}";
    in
    {
      path = "${config.home.homeDirectory}/.mozilla/managed-storage/${id}.json";
      content = builtins.toJSON {
        name = id;
        description = "Bitwarden server";
        type = "storage";
        data.environment.base = config.sops.placeholder.vaultwarden-url;
      };
    };

  xdg.desktopEntries.firefox = {
    name = "Firefox";
    # Absolute: the portal, which opens links for sandboxed apps, has its own PATH and
    # skips an entry whose program it cannot find.
    exec = "${config.programs.firefox.finalPackage}/bin/firefox %u";
    icon = "firefox";
    categories = [
      "Network"
      "WebBrowser"
    ];
    type = "Application";
    startupNotify = true;
    mimeType = [
      "text/html"
      "text/xml"
      "x-scheme-handler/http"
      "x-scheme-handler/https"
      "application/xhtml+xml"
      "application/xhtml_xml"
      "application/x-extension-htm"
      "application/x-extension-html"
      "application/x-extension-shtml"
      "application/x-extension-xhtml"
      "application/x-extension-xht"
    ];
  };
  home.sessionVariables.BROWSER = "firefox";
  home.packages = [ walSync ];
  # home.packages = [ pkgs.firefoxpwa ];
  # programs.firefox.nativeMessagingHosts = [
  #   pkgs.firefoxpwa
  #   # pkgs.ff2mpv
  # ];

  programs.firefox.enable = true;
  programs.firefox.package = wrapFirefox pkgs.firefox;
  programs.firefox.configPath = ".mozilla/firefox";

  imports =
    (lib.flatten (lib.mapAttrsToList (key: p: p.imports key) profiles))
    ++ [
      { firefox = settings; }
      # wal target (modules/wal.nix): tell the running pywalfox add-on to refetch
      # its colors.json (this target's copy; the native host is wrapped in
      # shyfox.nix to read it), as its Ctrl+Alt+F shortcut does. It talks to the
      # native host Firefox started (socket /tmp/pywalfox_socket_<uid>) and exits 0
      # when Firefox is closed.
      (
        { config, ... }:
        {
          options.firefox.wal.enable = lib.mkOption {
            type = lib.types.bool;
            default = true;
            description = "Re-theme Firefox (pywalfox) per wal run (wal.targets.firefox).";
          };
          options.firefox.wal.darkreaderProfiles = lib.mkOption {
            type = lib.types.listOf lib.types.str;
            default = [ ];
            description = "Profile dirs whose Dark Reader firefox-wal-sync recolours (set by shyfox.nix).";
          };
          options.firefox.cgroup.enable = lib.mkEnableOption "a memory-capped cgroup for Firefox, killed by oomd before it starves the desktop (.claude/OOMD.md)";
          # Websites (Dark Reader) recolour at the next Firefox start: the sync
          # skips while Firefox runs.
          config.wal.targets.firefox = {
            mode = lib.mkDefault (if config.firefox.wal.enable then "auto" else "off");
            files."pywalfox/colors.json" = "colors.json";
            hook = lib.mkDefault ''
              ${pkgs.pywalfox-native}/bin/pywalfox update
              ${walSync}/bin/firefox-wal-sync
            '';
          };
        }
      )
    ];

  programs.firefox.profiles = lib.mapAttrs' (
    key: p:
    lib.nameValuePair (profileId key) {
      isDefault = key == "default" && p.id == 0;
      id = p.id;
      name = key;
      search = p.search or { };
      settings = commonSettings // (p.extraSettings or { });
      extensions.packages = baseExtensions ++ (p.extraExtensions or [ ]);
      extensions.force = true;
    }
  ) profiles;
}
