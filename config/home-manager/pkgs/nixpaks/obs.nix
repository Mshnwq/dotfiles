# pkgs/nixpaks/obs.nix
#
# OBS Studio in a bubblewrap sandbox built by NixPak, installed by
# programs/nixpak/obs.nix. Same approach as pkgs/nixpaks/qbittorrent.nix.
#
# What it can reach, and nothing else in $HOME:
#   rw  ~/.var/app/com.obsproject.Studio   config, with the Flatpak's layout, so
#       scenes and profiles from the old Flatpak are picked up
#   rw  ~/Videos/OBS                       recordings, and the place for images
#       and clips used in scenes. Files elsewhere: pick them in the file dialog
#       (the portal grants that one file) or copy them here.
#   plus the network, Wayland, PulseAudio, the GPU and a filtered D-Bus.
# Screen and camera come through the portals, which ask; there is no /dev/video*
# and no PipeWire socket. Unlike the Flatpak it cannot run commands on the host
# (org.freedesktop.Flatpak), which only the virtual camera needs.
#
# RECORDING PATH. OBS defaults to $HOME, which in here is a tmpfs: a recording
# saved there is gone when OBS exits. So HOME is ~/Videos/OBS inside the sandbox,
# and the launcher moves old profiles that still record to the real $HOME.
#
# GPU. Mesa and Intel's VA-API driver are mounted at /run/opengl-driver, where
# nixpkgs' libraries look, so nixGL is not needed. Hardware encoding is VA-API
# (Settings > Output > Advanced); QSV and NVENC do not start in here.
#
# Plugins: app.package = pkgs.wrapOBS { plugins = with pkgs.obs-studio-plugins; [ ... ]; };
{
  lib,
  pkgs,
  nixpak,
  # Extra NixPak module, for tests (`override { extraModule = ...; }`).
  extraModule ? { },
}:
let
  appId = "com.obsproject.Studio";
  recordings = "/Videos/OBS";

  sandboxed =
    (import "${nixpak}/modules" { inherit lib pkgs; } {
      config =
        { sloth, ... }:
        let
          runtime = sloth.concat' sloth.runtimeDir;
          recordingsDir = sloth.concat' sloth.homeDir recordings;
        in
        {
          imports = [ extraModule ];

          app.package = pkgs.obs-studio;
          flatpak.appId = appId;

          dbus.policies = {
            "org.freedesktop.DBus" = "talk";
            "org.freedesktop.portal.*" = "talk";
            "org.freedesktop.Notifications" = "talk";
            "org.kde.StatusNotifierWatcher" = "talk";
          };

          gpu = {
            enable = true;
            provider = "bundle";
            bundlePackage = pkgs.buildEnv {
              name = "obs-gpu-drivers";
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
            network = true;
            newSession = true;
            clearEnv = true;
            sockets = {
              wayland = true;
              pulse = true;
            };

            bind.rw = [
              (sloth.mkdir sloth.appDir)
              (sloth.mkdir recordingsDir)
              # files picked in the portal's file chooser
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
              HOME = recordingsDir;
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

  launcher = pkgs.writeShellScript "obs" ''
    set -euo pipefail
    shopt -s nullglob
    for ini in "$HOME/.var/app/${appId}/config/obs-studio/basic/profiles/"*/basic.ini; do
      if ${lib.getExe pkgs.gnugrep} -qE "^(FilePath|RecFilePath|FFFilePath)=$HOME/?$" "$ini"; then
        ${lib.getExe pkgs.gnused} -i -E \
          "s|^(FilePath\|RecFilePath\|FFFilePath)=$HOME/?$|\1=$HOME${recordings}|" "$ini"
      fi
    done
    exec ${sandboxed.script}/bin/obs "$@"
  '';
in
pkgs.symlinkJoin {
  name = "obs-sandboxed-${pkgs.obs-studio.version}";
  paths = [ sandboxed.env ];
  postBuild = ''
    rm "$out/bin/obs"
    ln -s ${launcher} "$out/bin/obs"
  '';
  meta.mainProgram = "obs";
}
