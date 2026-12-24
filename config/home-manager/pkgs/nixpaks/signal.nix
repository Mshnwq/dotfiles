# pkgs/nixpaks/signal.nix
#
# Signal in a bubblewrap sandbox built by NixPak. It can reach:
#   ~/.config/Signal                 its profile, where an unsandboxed Signal keeps it too
#   ~/.var/app/org.signal.Signal     cache
#   files picked in the file dialog, the network, GPU, sound, notifications, the tray
#
# The database key is in plain text in that profile (--password-store=basic), as there is
# no keyring on this desktop: treat the directory like a password.
#
# No webcam: for video calls add bubblewrap.bind.dev = [ "/dev/video0" "/dev/video1" ].
{
  lib,
  pkgs,
  nixpak,
  # For tests (`override { ... }`).
  extraModule ? { },
  package ? pkgs.signal-desktop,
}:
let
  appId = "org.signal.Signal";

  withFlags = pkgs.symlinkJoin {
    name = "signal-desktop-${package.version}";
    paths = [ package ];
    nativeBuildInputs = [ pkgs.makeWrapper ];
    postBuild = ''
      wrapProgram $out/bin/signal-desktop --add-flags "--password-store=basic --use-tray-icon"
    '';
    meta.mainProgram = "signal-desktop";
  };

  sandboxed =
    (import "${nixpak}/modules" { inherit lib pkgs; } {
      config =
        { sloth, ... }:
        let
          runtime = sloth.concat' sloth.runtimeDir;
        in
        {
          imports = [ extraModule ];

          app.package = withFlags;
          flatpak = {
            inherit appId;
            desktopFile = "signal.desktop";
          };

          dbus.policies = {
            ${appId} = "own";
            "org.freedesktop.DBus" = "talk";
            "org.freedesktop.portal.Desktop" = "talk";
            "org.freedesktop.portal.Documents" = "talk";
            "org.freedesktop.Notifications" = "talk";
            "org.kde.StatusNotifierWatcher" = "talk";
          };

          gpu = {
            enable = true;
            provider = "bundle";
            bundlePackage = pkgs.buildEnv {
              name = "signal-gpu-drivers";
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
            };

            bind.rw = [
              (sloth.mkdir sloth.appDir)
              (sloth.mkdir (sloth.concat' sloth.homeDir "/.config/Signal"))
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
            tmpfs = [ "/tmp" ];

            env = {
              HOME = sloth.homeDir;
              TMPDIR = runtime "/app/${appId}";
              XDG_RUNTIME_DIR = sloth.runtimeDir;
              XDG_CONFIG_HOME = sloth.concat' sloth.homeDir "/.config";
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
sandboxed.env.overrideAttrs { meta.mainProgram = "signal-desktop"; }
