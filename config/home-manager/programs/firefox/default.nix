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
        cookies-txt
        (tampermonkey.override { meta.license.free = true; })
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
  };

  extensions = {
    rycee = pkgs.nur.repos.rycee.firefox-addons;
    custom = pkgs.callPackage ./addons.nix {
      inherit lib;
      inherit (inputs.firefox-addons.lib."x86_64-linux") buildFirefoxXpiAddon;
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
in
{
  sops.secrets = {
    browser-pinned.mode = "0400";
    tampermonkey = {
      mode = "0400";
      path = "${config.xdg.configHome}/tampermonkey.txt";
    };
    obsidian-web-clipper = {
      mode = "0400";
      path = "${config.xdg.configHome}/obsidian-web-clipper.json";
    };
  };

  xdg.desktopEntries.firefox = {
    name = "Firefox";
    exec = "Firefox %u";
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
  # home.packages = [ pkgs.firefoxpwa ];
  # programs.firefox.nativeMessagingHosts = [
  #   pkgs.firefoxpwa
  #   # pkgs.ff2mpv
  # ];

  programs.firefox.enable = true;
  programs.firefox.package = pkgs.firefox;
  programs.firefox.configPath = ".mozilla/firefox";

  imports =
    (lib.flatten (lib.mapAttrsToList (key: p: p.imports key) profiles))
    ++ [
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
          config.wal.targets.firefox = {
            mode = lib.mkDefault (if config.firefox.wal.enable then "auto" else "off");
            files."pywalfox/colors.json" = "colors.json";
            hook = lib.mkDefault "${pkgs.pywalfox-native}/bin/pywalfox update";
          };
        }
      )
      (lib.nixgl.mkNixGLWrapper {
        name = "Firefox";
        command = "firefox";
        nixGLVariant = "nixGLIntel";
        envVars = "LIBVA_DRIVER_NAME=\"iHD\" DISPLAY=\"\" MOZ_ENABLE_WAYLAND=1 MOZ_USE_XINPUT2=1";
      })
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
