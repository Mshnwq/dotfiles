# pkgs/nixpaks/telegram.nix
#
# Telegram Desktop in a bubblewrap sandbox built by NixPak, installed by
# programs/nixpak/telegram.nix. Same approach as pkgs/nixpaks/qbittorrent.nix; the study
# behind it is .claude/FLATPAK.md.
#
# What it can reach, and nothing else in $HOME:
#   rw  ~/.var/app/org.telegram.desktop   login, chats and settings, where the Flatpak
#       keeps them. Never run both at once.
#   rw  ~/Downloads/Telegram Desktop      Telegram's default save folder
#   rw  files picked in the file dialog, and those picked earlier in the Flatpak (the wal
#       theme is one): the portal grants them to the app ID.
#   plus the network, Wayland, PulseAudio, the GPU and a filtered D-Bus. No X11.
# No webcam, as calls are not used here: for video calls and video messages add
# bubblewrap.bind.dev = [ "/dev/video0" "/dev/video1" ]. Voice messages work (PulseAudio).
{
  lib,
  pkgs,
  nixpak,
  # For tests (`override { ... }`).
  extraModule ? { },
  package ? pkgs.telegram-desktop,
}:
let
  appId = "org.telegram.desktop";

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
          flatpak.appId = appId;

          # The portals by name: `org.freedesktop.portal.*` would include Flatpak's own.
          dbus.policies = {
            ${appId} = "own";
            "org.freedesktop.DBus" = "talk";
            "org.freedesktop.portal.Desktop" = "talk";
            "org.freedesktop.portal.Documents" = "talk";
            "org.freedesktop.Notifications" = "talk";
            "org.gnome.Mutter.IdleMonitor" = "talk";
            "org.kde.StatusNotifierWatcher" = "talk";
          };

          # At /run/opengl-driver, where nixpkgs' libraries look; no nixGL needed. Without
          # Intel's VA-API driver videos are decoded on the CPU.
          gpu = {
            enable = true;
            provider = "bundle";
            bundlePackage = pkgs.buildEnv {
              name = "telegram-gpu-drivers";
              paths = [
                pkgs.mesa
                pkgs.intel-media-driver
              ];
            };
          };

          etc.sslCertificates.enable = true;
          fonts.enable = true;
          locale.enable = true;
          timeZone.enable = true;

          bubblewrap = {
            # Also needed for links: a second launch finds the first through an abstract
            # socket, which belongs to the network namespace.
            network = true;
            newSession = true;
            clearEnv = true;
            sockets = {
              wayland = true;
              pulse = true;
            };

            bind.rw = [
              (sloth.mkdir sloth.appDir)
              (sloth.mkdir (sloth.concat' sloth.homeDir "/Downloads/Telegram Desktop"))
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
            tmpfs = [ "/tmp" ];

            env = {
              FLATPAK_ID = appId; # Telegram takes its window class from it
              HOME = sloth.homeDir;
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
              QT_QPA_PLATFORM = "wayland";
              QT_QPA_PLATFORMTHEME = "xdgdesktopportal";
              XCURSOR_PATH = "${pkgs.adwaita-icon-theme}/share/icons";
              XCURSOR_SIZE = sloth.envOr "XCURSOR_SIZE" "24";
              LANG = sloth.envOr "LANG" "C.UTF-8";
              PATH = lib.makeBinPath [ pkgs.coreutils ];
            };
          };
        };
    }).config;
in
sandboxed.env.overrideAttrs { meta.mainProgram = "Telegram"; }
