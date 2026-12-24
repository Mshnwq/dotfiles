# pkgs/nixpaks/wechat.nix
#
# WeChat (proprietary, repackaged from Tencent's .deb) in a bubblewrap sandbox built by
# NixPak. It can reach:
#   ~/.xwechat, ~/Documents/xwechat_files   its profile, chats and received files, where
#                                           an unsandboxed WeChat keeps them too
#   ~/Downloads/WeChat                      to exchange files with it
#   the network, GPU, sound, notifications, the tray
# It runs on Wayland, without X11, where it could read every other X11 window and key press.
#
# No webcam: for video calls add bubblewrap.bind.dev = [ "/dev/video0" "/dev/video1" ].
{
  lib,
  pkgs,
  nixpak,
  # For tests (`override { ... }`).
  extraModule ? { },
  package ? pkgs.wechat,
}:
let
  appId = "com.tencent.WeChat";

  # Its second desktop entry starts the mini-app runtime from the store, outside the sandbox.
  oneEntry = pkgs.symlinkJoin {
    name = "wechat-${package.version}";
    paths = [ package ];
    postBuild = ''
      rm -f $out/share/applications/com.tencent.wechatappex.desktop
    '';
    meta.mainProgram = "wechat";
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

          app.package = oneEntry;
          flatpak = {
            inherit appId;
            desktopFile = "wechat.desktop";
          };

          dbus.policies = {
            ${appId} = "own";
            "org.freedesktop.DBus" = "talk";
            "org.freedesktop.portal.Desktop" = "talk";
            "org.freedesktop.portal.Documents" = "talk";
            "org.freedesktop.Notifications" = "talk";
            "org.kde.StatusNotifierWatcher" = "talk";
          }
          # Its tray icon owns org.kde.StatusNotifierItem-<PID>-<n>: the PID is always 2 in the
          # sandbox, and n goes up each time the icon is recreated (at login, for one). D-Bus
          # policies have no wildcard for this.
          // lib.listToAttrs (
            map (n: lib.nameValuePair "org.kde.StatusNotifierItem-2-${toString n}" "own") (lib.range 1 16)
          );

          gpu = {
            enable = true;
            provider = "bundle";
            bundlePackage = pkgs.buildEnv {
              name = "wechat-gpu-drivers";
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
              (sloth.mkdir (sloth.concat' sloth.homeDir "/.xwechat"))
              (sloth.mkdir (sloth.concat' sloth.homeDir "/Documents/xwechat_files"))
              (sloth.mkdir (sloth.concat' sloth.homeDir "/Downloads/WeChat"))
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
            # A made-up machine ID: WeChat may recognise the device by it, so it has to stay the
            # same, but it does not need the real one.
            bind.ro = [
              [
                "${pkgs.writeText "wechat-machine-id" "${builtins.hashString "md5" appId}\n"}"
                "/etc/machine-id"
              ]
              # WeChat puts xwechat_files in the Documents folder, and in $HOME if it is not
              # told where that is. $HOME here is a tmpfs: chats and the login were lost at
              # every exit.
              [
                "${pkgs.writeText "wechat-user-dirs" ''
                  XDG_DOCUMENTS_DIR="$HOME/Documents"
                ''}"
                (sloth.concat' sloth.appConfigDir "/user-dirs.dirs")
              ]
            ];
            tmpfs = [ "/tmp" ];

            env = {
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
              LC_NUMERIC = "C"; # as Flathub: other locales break its layout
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

  # A second launch only finds the profile locked and exits, leaving a hidden window hidden.
  # So if this sandbox already has a tray icon, "click" it instead. Other sandboxes use the
  # same icon names (their PID is 2 too): the name's owner, its D-Bus proxy, tells which.
  launcher = pkgs.writeShellScript "wechat" ''
    PATH=${
      lib.makeBinPath [
        pkgs.coreutils
        pkgs.gnugrep
        pkgs.gnused
        pkgs.systemd
      ]
    }:$PATH
    for name in $(busctl --user --acquired --no-legend list |
      grep -o '^org\.kde\.StatusNotifierItem-2-[0-9]*'); do
      pid=$(busctl --user status "$name" | sed -n 's/^PID=//p')
      tr '\0' '\n' <"/proc/$pid/cmdline" | grep -qxF -- '--own=${appId}' || continue
      busctl --user call "$name" /StatusNotifierItem org.kde.StatusNotifierItem Activate ii 0 0 &&
        exit 0
    done
    exec ${sandboxed.script}/bin/wechat "$@"
  '';
in
pkgs.symlinkJoin {
  name = "wechat-sandboxed-${package.version}";
  paths = [ sandboxed.env ];
  postBuild = ''
    rm "$out/bin/wechat"
    ln -s ${launcher} "$out/bin/wechat"
  '';
  meta.mainProgram = "wechat";
}
