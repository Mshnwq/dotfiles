# programs/hypr/default.nix
{
  inputs,
  config,
  pkgs,
  lib,
  ...
}:
let
  hyprPkgs = inputs.hyprland.packages.${pkgs.stdenv.hostPlatform.system};

  # Aquamarine without the max bpc request. Built in CI and fetched from
  # mshnwq.cachix.org, see pkgs/hyprland-patched and .claude/CI.md.
  hyprland = pkgs.hyprland-patched;
  hyprConfDir = "${config.xdg.configHome}/hypr/configs";

  availablePlugins = import ./plugins.nix { inherit pkgs; };
  apps = import ./apps.nix { inherit config lib; };

  # Queues the reads of a cold Hyprland start in one go; see the C file.
  hyprPreload = pkgs.writeCBin "hypr-preload" (
    builtins.readFile ./hypr-preload.c
  );
in
# user.nix passes the hypr.* options: (hypr { ... })
settings: {
  # pywal target for Hyprland (modules/wal.nix). The copy lives in ~/.config/hypr, a
  # real dir: ~/.config/hypr/configs is the stowed repo dir and must not get links.
  imports = [
    { hypr = settings; }
    # Hyprland plugins (plugins.nix). A fixed path, so a switch doesn't make the running
    # Hyprland swap in a plugin built for the next one; updates load at login.
    (
      { config, ... }:
      {
        options.hypr.plugins = lib.mapAttrs (_: plugin: {
          enable = lib.mkOption {
            type = lib.types.bool;
            default = plugin.defaultEnable;
            inherit (plugin) description;
          };
        }) availablePlugins;
        config.xdg.configFile = lib.mapAttrs' (
          name: plugin:
          lib.nameValuePair "hypr/plugins/${name}.so" {
            enable = config.hypr.plugins.${name}.enable;
            source = plugin.file;
          }
        ) availablePlugins;
      }
    )
    # Screen zoom and flashlight, on MOD+Z (config/hypr/apps/woomer.lua).
    (
      { config, ... }:
      {
        options.hypr.woomer.enable = lib.mkOption {
          type = lib.types.bool;
          default = false;
          description = "Zoom into a screenshot of the focused monitor (pkgs/woomer).";
        };
        config.home.packages = lib.mkIf config.hypr.woomer.enable [
          (config.lib.nixGL.wrap pkgs.woomer-scaled)
          # Plain `woomer` captures all monitors and opens on the first one. A second call closes it.
          (pkgs.writeShellScriptBin "woomer-focused" ''
            ${pkgs.procps}/bin/pkill -x woomer && exit
            monitor=$(hyprctl monitors -j | ${pkgs.jq}/bin/jq -r '.[] | select(.focused).name')
            exec woomer --monitor "$monitor" --output "$monitor" "$@"
          '')
        ];
      }
    )
    # Shows the pressed keys on screen. `kcaster --toggle-pause` hides them, e.g. for passwords.
    # Its settings go in ~/.config/kcaster/config, by hand.
    (
      { config, ... }:
      {
        options.hypr.kcaster.enable = lib.mkOption {
          type = lib.types.bool;
          default = false;
          description = "Keystroke overlay (kcaster, from the `nix-packages` pin).";
        };
        config.home.packages = lib.mkIf config.hypr.kcaster.enable [
          # built by CI from a private repo: the cache is the only way to get it
          pkgs.nix-packages.kcaster
        ];
      }
    )
    (
      { config, ... }:
      {
        options.hypr.wal.enable = lib.mkOption {
          type = lib.types.bool;
          default = true;
          description = "Border colours per wal run (wal.targets.hyprland).";
        };
        config.wal.targets.hyprland = {
          mode = lib.mkDefault (if config.hypr.wal.enable then "auto" else "off");
          # Loaded by config/hypr/configs/general.lua with dofile.
          files."hypr/pywal.lua" = "custom-hyprland.lua";
          # A reload starts a fresh Lua state, so general.lua re-reads the copy.
          hook = lib.mkDefault "hyprctl reload config-only";
        };
      }
    )
  ];

  inherit (apps) assertions;

  home.packages = with pkgs; [
    rofi
    awww
    grim
    slurp
    swappy
    niflveil # from /pkgs/
    hypridle
    hyprlock
    hyprsunset
    hyprpicker
    hyprshutdown
    # Moved from OS
    ydotool
    cliphist
    brightnessctl
    # start-hyprland runs Hyprland once to read its version, only to decide whether to
    # add nixGL. nixGL.wrap below already did, so skip that. hiPrio: shadows the
    # start-hyprland of the Hyprland package, which the OS session script looks up.
    (lib.hiPrio (
      writeShellScriptBin "start-hyprland" ''
        (${hyprPreload}/bin/hypr-preload $$ "$HOME/.cache/hypr-preload.ranges" < /dev/null > /dev/null 2>&1 &)
        exec ${config.wayland.windowManager.hyprland.finalPackage}/bin/start-hyprland --no-nixgl "$@"
      ''
    ))
  ];

  # ydotoold, supervised, as the user. Replaces the sudo launch in
  # Requires /dev/uinput to be writable by the `input` group, which comes from
  # the OS image (system_files/usr/lib/udev/rules.d/60-uinput.rules).
  # Without that rule this unit fails with a permission error on /dev/uinput
  systemd.user.services.ydotoold = {
    Unit = {
      Description = "ydotoold, the ydotool input daemon";
      Documentation = "man:ydotoold(8)";
      PartOf = [ "graphical-session.target" ];
      After = [ "graphical-session.target" ];
    };
    Service = {
      Type = "simple";
      # YDOTOOL_SOCKET in user.nix points at this same path,
      # so `ydotool` finds the socket with no argument.
      ExecStart = "${pkgs.ydotool}/bin/ydotoold --socket-path=%t/ydotool_socket";
      Restart = "on-failure";
      RestartSec = 2;
    };
    Install.WantedBy = [ "graphical-session.target" ];
  };

  # Screen sharing (OBS, Firefox). D-Bus finds the portal in the Nix profile and asks
  # systemd for its unit, but the user systemd does not search the profile, so the
  # portal never started and ScreenCast was missing in every app. Link the unit in.
  xdg.configFile."systemd/user/xdg-desktop-portal-hyprland.service".source =
    "${config.wayland.windowManager.hyprland.portalPackage}/share/systemd/user/xdg-desktop-portal-hyprland.service";

  # The portal's window picker draws with OpenGL and aborts without the GPU drivers.
  # systemd starts it outside the session's nixGL environment, so add it here.
  xdg.configFile."systemd/user/xdg-desktop-portal-hyprland.service.d/nixgl.conf".text = ''
    [Service]
    ExecStart=
    ExecStart=${lib.getExe' pkgs.nixgl.nixGLIntel "nixGLIntel"} ${config.wayland.windowManager.hyprland.portalPackage}/libexec/xdg-desktop-portal-hyprland
  '';

  wayland.windowManager.hyprland = {
    enable = true;
    package = config.lib.nixGL.wrap hyprland;
    # xdph 1.5.0 (hyprland 0.57.2) dropped its `hyprland` argument -- it is no longer in
    # buildInputs -- but home-manager's module still calls
    #   portalPackage.override { hyprland = finalPackage; }
    # unconditionally, which fails with "unexpected argument 'hyprland'".
    # Neutralise that override until home-manager makes it conditional.
    portalPackage =
      let
        p = hyprPkgs.xdg-desktop-portal-hyprland;
      in
      p // { override = _: p; };
    configType = "lua";
    extraConfig =
      let
        layoutConfigContent =
          if
            config.sops.secrets ? "keyboard-conf"
            && builtins.pathExists config.sops.secrets."keyboard-conf".path
          then
            builtins.readFile config.sops.secrets."keyboard-conf".path
          else
            ''
              US English=us
              AR ﺎﻠﻋﺮﺒﻳﺓ=ara
            '';
        # Parse lines and extract layout codes (values after =)
        parseLayouts =
          content:
          let
            lines = lib.splitString "\n" content;
            # Filter out empty lines and comments
            validLines = builtins.filter (
              line: line != "" && !(lib.hasPrefix "#" (lib.trim line))
            ) lines;
            # Extract the part after = and trim whitespace
            extractCode =
              line:
              let
                parts = lib.splitString "=" line;
              in
              if builtins.length parts >= 2 then lib.trim (builtins.elemAt parts 1) else "";
            codes = map extractCode validLines;
            # Filter out empty codes
            validCodes = builtins.filter (code: code != "") codes;
          in
          lib.concatStringsSep "," validCodes;
        kbLayouts = parseLayouts layoutConfigContent;
        confFiles =
          let
            dir = builtins.readDir hyprConfDir;
          in
          builtins.filter (
            file: dir.${file} == "regular" && builtins.match ".*\\.lua$" file != null
          ) (builtins.attrNames dir);
        confSources = lib.concatStringsSep "\n" (
          map (file: "require('configs.${lib.removeSuffix ".lua" file}')") confFiles
        );
        # After configs/: an app's rules come later than the catch-alls in rules.lua.
        appSources = lib.concatMapStringsSep "\n" (name: "require('apps.${name}')") apps.enabled;
      in
      ''
        hl.on("hyprland.start", function()
          hl.exec_cmd("dbus-update-activation-environment --systemd --all")
          hl.exec_cmd("/usr/bin/lxpolkit")
        end)
        ${confSources}
        ${appSources}
        hl.config({
          input = {
            kb_layout="${kbLayouts}",
          },
        })
      '';
  };

  sops.secrets = {
    keyboard-conf = {
      mode = "0400";
      path = "${config.xdg.configHome}/keyboard_layouts.conf";
    };
  };
}
