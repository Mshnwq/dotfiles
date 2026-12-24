# pkgs/nixpaks/vesktop.nix
#
# Vesktop (Discord client with Vencord) in a bubblewrap sandbox built by NixPak. It can reach:
#   ~/.var/app/dev.vencord.Vesktop   settings, login, themes, cache
#   ~/Downloads/Discord              downloads
#   ~/.local/state/wal/targets/vesktop  its theme folder (read-only)
#   files picked in the file dialog, the network, GPU, sound, notifications, the tray
#   the PipeWire socket              screen-share audio; this also lets it record the
#                                    microphone and other apps' sound
#
# Vesktop downloads and updates Vencord itself, into its own data: not pinned by Nix.
# Left out on purpose: webcam, game activity status (arRPC), a global mute key.
{
  lib,
  pkgs,
  nixpak,
  # For tests (`override { ... }`).
  extraModule ? { },
  package ? pkgs.vesktop,
}:
let
  appId = "dev.vencord.Vesktop";

  sandboxed =
    (import "${nixpak}/modules" { inherit lib pkgs; } {
      config =
        { sloth, ... }:
        let
          runtime = sloth.concat' sloth.runtimeDir;
        in
        {
          imports = [ extraModule ];

          app.package = package;
          flatpak = {
            inherit appId;
            desktopFile = "vesktop.desktop";
          };

          dbus.policies = {
            ${appId} = "own";
            "org.freedesktop.DBus" = "talk";
            "org.freedesktop.portal.Desktop" = "talk";
            "org.freedesktop.portal.Documents" = "talk";
            "org.freedesktop.Notifications" = "talk";
            "org.kde.StatusNotifierWatcher" = "talk";
            # Its tray icon owns a name with its PID, always 2 in the sandbox.
            "org.kde.StatusNotifierItem-2-1" = "own";
          };

          gpu = {
            enable = true;
            provider = "bundle";
            bundlePackage = pkgs.buildEnv {
              name = "vesktop-gpu-drivers";
              paths = [
                pkgs.mesa
                pkgs.intel-media-driver
              ];
            };
          };

          etc.sslCertificates.enable = true;
          fonts = {
            enable = true;
            fonts = with pkgs; [
              noto-fonts
              noto-fonts-cjk-sans
              noto-fonts-color-emoji
              liberation_ttf
            ];
          };
          locale.enable = true;
          timeZone.enable = true;

          bubblewrap = {
            network = true;
            newSession = true;
            clearEnv = true;
            sockets = {
              wayland = true;
              pulse = true;
              pipewire = true;
            };

            bind.rw = [
              (sloth.mkdir sloth.appDir)
              (sloth.mkdir (sloth.concat' sloth.homeDir "/Downloads/Discord"))
              # TMPDIR, shared by every launch: Electron's single-instance socket is in
              # there. Without it a second launch opens the same database again.
              (sloth.mkdir (runtime "/app/${appId}"))
              [
                (runtime "/doc/by-app/${appId}")
                (runtime "/doc")
              ]
              # the path the portal returns for them
              [
                (runtime "/doc/by-app/${appId}")
                "/run/flatpak/doc"
              ]
            ];
            bind.ro = [
              # The theme folder is wal's output (programs/nixpak/vesktop.nix). A
              # directory, as the theme file is replaced on every wal run.
              [
                (sloth.mkdir (sloth.concat' sloth.homeDir "/.local/state/wal/targets/vesktop"))
                (sloth.concat' sloth.appConfigDir "/vesktop/themes")
              ]
              # Downloads land in the one folder it can write to.
              [
                "${pkgs.writeText "vesktop-user-dirs" ''
                  XDG_DOWNLOAD_DIR="$HOME/Downloads/Discord"
                ''}"
                (sloth.concat' sloth.appConfigDir "/user-dirs.dirs")
              ]
            ];
            tmpfs = [ "/tmp" ];

            env = {
              HOME = sloth.homeDir;
              TMPDIR = runtime "/app/${appId}";
              XDG_RUNTIME_DIR = sloth.runtimeDir;
              XDG_CONFIG_HOME = sloth.appConfigDir;
              XDG_DATA_HOME = sloth.appDataDir;
              XDG_CACHE_HOME = sloth.appCacheDir;
              XDG_CURRENT_DESKTOP = sloth.envOr "XDG_CURRENT_DESKTOP" "Hyprland";
              XDG_SESSION_TYPE = "wayland";
              XDG_DATA_DIRS = lib.makeSearchPath "share" [
                pkgs.adwaita-icon-theme
                pkgs.hicolor-icon-theme
                pkgs.shared-mime-info
              ];
              WAYLAND_DISPLAY = sloth.envOr "WAYLAND_DISPLAY" "wayland-0";
              ELECTRON_OZONE_PLATFORM_HINT = "wayland";
              NIXOS_OZONE_WL = "1";
              GTK_USE_PORTAL = "1";
              XCURSOR_PATH = "${pkgs.adwaita-icon-theme}/share/icons";
              XCURSOR_SIZE = sloth.envOr "XCURSOR_SIZE" "24";
              LANG = sloth.envOr "LANG" "C.UTF-8";
              # Links: xdg-open does not notice the sandbox by itself; this makes it ask the
              # portal, through gdbus.
              NIXOS_XDG_OPEN_USE_PORTAL = "1";
              PATH = lib.makeBinPath [
                pkgs.coreutils
                pkgs.xdg-utils
                pkgs.glib
              ];
            };
          };
        };
    }).config;
in
sandboxed.env.overrideAttrs { meta.mainProgram = "vesktop"; }
