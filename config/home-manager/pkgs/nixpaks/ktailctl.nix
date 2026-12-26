# pkgs/nixpaks/ktailctl.nix
#
# KTailctl (Tailscale GUI) in a bubblewrap sandbox built by NixPak, installed by
# programs/nixpak/ktailctl.nix. Same approach as pkgs/nixpaks/qbittorrent.nix.
#
# What it can reach, and nothing else in $HOME:
#   rw  ~/.var/app/org.fkoehler.KTailctl   settings, with the old Flatpak's layout
#   ro  the pywal theme Dolphin uses too (programs/qt.nix): ~/.config/kdeglobals,
#       ~/.config/{Kvantum,qt6ct} and ~/.local/state/wal/targets/desktop
#   ro  /run/tailscale                     tailscaled's socket. This is full control of
#       Tailscale for the operator user; the sandbox protects files, not the VPN.
#   plus the network, Wayland, the GPU (Qt Quick draws with OpenGL) and a filtered D-Bus.
#
# tailscaled removes /run/tailscale when it stops, so it has to run before KTailctl
# starts, and KTailctl has to be reopened after tailscaled restarts.
{
  lib,
  pkgs,
  nixpak,
  # For tests (`override { ... }`).
  extraModule ? { },
  package ? pkgs.nix-packages.ktailctl,
  # From the nixpkgs the package was built with, not ours.
  mesa ? package.mesa,
  kdePackages ? package.kdePackages,
  socketDir ? "/run/tailscale",
}:
let
  appId = "org.fkoehler.KTailctl";

  # KTailctl switches to the icon theme "breeze" or "breeze-dark" when it sees
  # /.flatpak-info, which NixPak provides for the portals. Papirus-Dark under those names
  # keeps it like the other apps.
  icons = pkgs.linkFarm "ktailctl-icons" (
    map
      (name: {
        name = "share/icons/${name}";
        path = "${pkgs.papirus-icon-theme}/share/icons/Papirus-Dark";
      })
      [
        "breeze"
        "breeze-dark"
      ]
  );

  sandboxed =
    (import "${nixpak}/modules" { inherit lib pkgs; } {
      config =
        { sloth, ... }:
        let
          home = sloth.concat' sloth.homeDir;
          # Same file in the app's own XDG_CONFIG_HOME.
          config = name: [
            (home "/.config/${name}")
            (sloth.concat' sloth.appConfigDir "/${name}")
          ];
        in
        {
          imports = [ extraModule ];

          app.package = package;
          flatpak.appId = appId;

          dbus.policies = {
            # Its single-instance check: without the name it exits at once.
            ${appId} = "own";
            "org.freedesktop.DBus" = "talk";
            "org.freedesktop.portal.*" = "talk";
            "org.freedesktop.Notifications" = "talk";
            "org.kde.StatusNotifierWatcher" = "talk";
          };

          # Mesa from the nixpkgs KTailctl was built with, at /run/opengl-driver.
          gpu = {
            enable = true;
            provider = "bundle";
            bundlePackage = mesa;
          };

          etc.sslCertificates.enable = true;
          fonts.enable = true;
          locale.enable = true;
          timeZone.enable = true;

          bubblewrap = {
            network = true;
            newSession = true;
            clearEnv = true;
            sockets.wayland = true;

            bind.rw = [ (sloth.mkdir sloth.appDir) ];
            bind.ro = [
              (config "kdeglobals")
              (config "Kvantum")
              (config "qt6ct")
              (home "/.local/state/wal/targets/desktop") # Kvantum/Pywal links here
              # The app looks in /var/run, which is a link to /run outside.
              [
                socketDir
                "/var/run/tailscale"
              ]
            ];
            tmpfs = [ "/tmp" ];

            env = {
              HOME = sloth.homeDir;
              USER = sloth.env "USER"; # shown in its "tailscale login --operator=" hint
              XDG_RUNTIME_DIR = sloth.runtimeDir;
              XDG_CONFIG_HOME = sloth.appConfigDir;
              XDG_DATA_HOME = sloth.appDataDir;
              XDG_CACHE_HOME = sloth.appCacheDir;
              XDG_CURRENT_DESKTOP = sloth.envOr "XDG_CURRENT_DESKTOP" "Hyprland";
              XDG_SESSION_TYPE = "wayland";
              XDG_DATA_DIRS = lib.makeSearchPath "share" [
                icons
                pkgs.papirus-icon-theme
                pkgs.adwaita-icon-theme
                pkgs.hicolor-icon-theme
                pkgs.shared-mime-info
              ];
              WAYLAND_DISPLAY = sloth.envOr "WAYLAND_DISPLAY" "wayland-0";
              QT_QPA_PLATFORM = "wayland";
              QT_QPA_PLATFORMTHEME = "qt6ct";
              # Not QT_STYLE_OVERRIDE=kvantum: Qt Quick would look for a QML style of that
              # name and the window would not load. qt6ct.conf selects Kvantum.
              QT_QUICK_CONTROLS_STYLE = "org.kde.desktop";
              QT_PLUGIN_PATH = lib.makeSearchPath "lib/qt-6/plugins" [
                kdePackages.qtstyleplugin-kvantum
                kdePackages.qt6ct
              ];
              XCURSOR_PATH = "${pkgs.adwaita-icon-theme}/share/icons";
              XCURSOR_SIZE = sloth.envOr "XCURSOR_SIZE" "24";
              LANG = sloth.envOr "LANG" "C.UTF-8";
              PATH = lib.makeBinPath [ pkgs.coreutils ];
            };
          };
        };
    }).config;

  launcher = pkgs.writeShellScript "ktailctl" ''
    if [[ ! -S ${socketDir}/tailscaled.sock ]]; then
      msg="tailscaled is not running. Start it (sudo systemctl start tailscaled), then open KTailctl again."
      echo "$msg" >&2
      ${lib.getExe pkgs.libnotify} -a KTailctl KTailctl "$msg" || true
      exit 1
    fi
    exec ${sandboxed.script}/bin/ktailctl "$@"
  '';
in
pkgs.symlinkJoin {
  name = "ktailctl-sandboxed-${package.version}";
  paths = [ sandboxed.env ];
  postBuild = ''
    rm "$out/bin/ktailctl"
    ln -s ${launcher} "$out/bin/ktailctl"
  '';
  meta.mainProgram = "ktailctl";
}
