# programs/mpv/default.nix
{
  lib,
  pkgs,
  config,
  ...
}:
let
  scripts = import ./scripts.nix {
    inherit pkgs lib;
    nixGL = config.lib.nixGL.wrap;
  };
in
{
  home.packages = with pkgs; [
    syncplay-nogui
  ];
  # https://wiki.archlinux.org/title/Mpv
  # https://home-manager.dev/manual/unstable/options.xhtml#opt-programs.mpv.enable
  programs.mpv = {
    enable = true;
    # nixGL-wrapped, so `mpv` is GPU-accelerated however it is started. The scripts
    # go into the package: programs.mpv.scripts cannot be combined with `package`.
    # Those listed are loaded at startup. mpvacious and videoclip are NOT: they are
    # off until their key or uosc button turns them on (onDemand in scripts.nix).
    package = config.lib.nixGL.wrap (
      pkgs.mpv.override {
        scripts = with pkgs.mpvScripts; [
          uosc
          thumbfast
          occivink.crop
          # https://github.com/occivink/mpv-image-viewer
          # mpv-image-viewer.image-positioning
          # mpv-image-viewer.freeze-window
          # mpv-image-viewer.detect-image
          # mpv-image-viewer.status-line
          # mpv-image-viewer.equalizer
          # mpv-image-viewer.minimap
          # mpv-image-viewer.ruler
        ];
      }
    );
    # No `includes = [ ... ]`: home-manager appends those after the last profile,
    # which put the pywal theme inside [transparent], so it only loaded on `P`.
    extraInput = ''
      alt+c script-message-to crop start-crop soft
    '';
    bindings = {
      "R" = "cycle_values video-rotate 90 180 270 0";
      "L" = "cycle-values loop-file \"inf\" \"no\"";
      "H" = "cycle-values hwdec \"vaapi\" \"no\"";
      # Per-video quality toggle: every video plays with mpv's `fast` renderer (see
      # PERFORMANCE below); this switches the current one to full quality.
      "alt+q" =
        ''script-message cycle-commands/osd "apply-profile high-quality" "apply-profile fast"'';
      "|" = "vf toggle vflip";
      # Transparency toggle, live. Audio and images open transparent (transparency.lua),
      # so the first press makes them opaque. Videos open opaque without alpha, so
      # nothing changes there.
      "P" =
        ''script-message cycle-commands/osd "apply-profile transparent restore" "apply-profile transparent"'';
    };
    # overrides profiles
    config = {
      # Images: mpv replaces qimgv as the image viewer. Default is 5s, after
      # which mpv advances or quits; "inf" makes a still image stay up until
      # closed, from every entry point (mpv.desktop, yazi, bare CLI). Applies
      # only to images, so video playback is unaffected.
      image-display-duration = "inf";
      osc = "no";
      osd-level = 0;
      # pywal theme (uosc, OSD, stats colours), top level so it applies to everything.
      include = "~~/themes/pywal.conf";
      # Frames with alpha (the visualizer, see visualizer-overlay.patch) blend with
      # the theme's background-color. The default, tiles, draws a checkerboard.
      background = "color";
      # Zero-copy VA-API (iHD from intel-media-driver, user.nix).
      # Was vaapi-copy, from the i965 days: it copies every decoded frame
      # GPU -> RAM -> GPU. Measured 2026-12-06 on a 4K60 H.264 clip: vaapi-copy
      # 115% CPU and 313 dropped frames in 23 s; vaapi 22% CPU.
      hwdec = "vaapi";
      title = "\${filename}";
      vo = "gpu"; # use gpu instead of gpu-next
      gpu-api = "opengl"; # skip vulkan entirely
    };
    defaultProfiles = [
      "fast" # see PERFORMANCE below: renderer AND opaque window, both at startup
    ];
    # https://github.com/mpv-player/mpv/issues/13257
    profiles = {
      # https://github.com/mpv-player/mpv/issues/6590
      # Applied before the window exists by transparency.lua (audio and images
      # only); `P` restores or re-applies it. profile-restore makes `restore` work.
      transparent = {
        background-color = "0/0";
        background = "none";
        profile-restore = "copy";
      };
      # Opaque + `fast` by default for GPU cost; rationale and numbers: .claude/MPV.md.
      # Images: high quality (drawn once, cost does not matter).
      # alt+q toggles high-quality for the current video by hand.
      hq-image = {
        profile-cond = ''get("current-tracks/video/image", false) == true'';
        profile-restore = "copy";
        profile = "high-quality";
      };
      # Loading mpvacious from a profile (input-commands=load-script ...) did not
      # work (https://github.com/mpv-player/mpv/issues/14475); it is loaded at
      # runtime by ondemand.lua instead, see onDemand in scripts.nix.
      # https://www.reddit.com/r/mpv/comments/1149cpm/recommended_profiles/
    };
  };

  imports = [
    (
      { config, ... }:
      {
        options.mpv.wal.enable = lib.mkOption {
          type = lib.types.bool;
          default = true;
          description = "Recolour mpv per wal run (wal.targets.mpv, modules/wal.nix).";
        };
        # Files only: the app reads its theme when it starts. Disabled = "off": the
        # file links straight to the global ~/.cache/wal render.
        config.wal.targets.mpv = {
          mode = lib.mkDefault (if config.mpv.wal.enable then "auto" else "off");
          files."mpv/themes/pywal.conf" = "custom-mpv.conf";
        };
      }
    )
  ];
  home.file = lib.mkMerge [
    scripts.files
    {
      ".local/share/applications/mpv.desktop" =
        let
          MPV = "${config.programs.mpv.finalPackage}/bin/mpv";
        in
        {
          force = true;
          text =
            builtins.replaceStrings
              # NoDisplay: opened via xdg-open / yazi, hidden from launchers
              # (see hiddenDesktopEntries in programs/mime.nix)
              # --idle=no: pseudo-gui implies idle=once, which leaves an empty window
              # after the last file ends. Images still stay (image-display-duration=inf).
              [
                "TryExec=mpv"
                "Exec=mpv"
                "--player-operation-mode=pseudo-gui"
                "[Desktop Entry]\n"
              ]
              [
                "TryExec=${MPV}"
                "Exec=${MPV}"
                "--player-operation-mode=pseudo-gui --idle=no"
                "[Desktop Entry]\nNoDisplay=true\n"
              ]
              (builtins.readFile "${pkgs.mpv-unwrapped}/share/applications/mpv.desktop");
        };
    }
  ];
}
