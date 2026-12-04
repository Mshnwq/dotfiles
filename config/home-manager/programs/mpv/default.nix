# programs/mpv/default.nix
{
  lib,
  pkgs,
  config,
  ...
}:
let
  scripts = import ./scripts.nix { inherit pkgs lib; };
in
{
  # https://wiki.archlinux.org/title/Mpv
  # https://home-manager.dev/manual/unstable/options.xhtml#opt-programs.mpv.enable
  programs.mpv = {
    enable = true;
    # Loaded at startup. mpvacious and videoclip are NOT here: they are off
    # until their key or uosc button turns them on (onDemand in scripts.nix).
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
    includes = [
      "~~/themes/pywal.conf"
    ];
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
      "P" =
        ''script-message cycle-commands/osd "apply-profile transparent" "apply-profile default"'';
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
      # Zero-copy VA-API (iHD from intel-media-driver, programs/hypr.nix).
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
      transparent = {
        background-color = "0/0";
        background = "none";
      };
      # PERFORMANCE (measured 2026-12-06, 3 videos at once incl. a 4K60 clip):
      #   before (vaapi-copy, default HQ renderer, transparent): 174% CPU,
      #          GPU 98% busy @1148 MHz (its max), 341 dropped frames, 88 C
      #   after  (vaapi, `fast`, opaque):                          45% CPU,
      #          GPU 81% busy @ 718 MHz, 0 dropped frames, 77 C
      # Two things matter, and both must be decided at STARTUP:
      #  1. mpv's default high-quality scalers are more than the UHD 620 can do
      #     for 4K60 or several videos -> `fast` in defaultProfiles.
      #  2. A transparent window (background=none) makes mpv create an alpha
      #     surface that Hyprland must blend every frame. Switching to opaque
      #     later (auto-profile) does not undo it: measured ~1130 vs ~720 MHz.
      #     So the window is opaque by default and only images go transparent.
      # Images: high quality + transparent (drawn once, cost does not matter).
      # Audio-only files are opaque now; `P` still toggles `transparent`.
      # alt+q toggles high-quality for the current video by hand.
      # Profile names sort BEFORE `transparent`: home-manager appends `include=`
      # after the last profile, and the pywal theme include must stay under it.
      hq-image = {
        profile-cond = ''get("current-tracks/video/image", false) == true'';
        profile-restore = "copy";
        profile = "high-quality";
        background = "none";
        background-color = "0/0";
      };
      # Loading mpvacious from a profile (input-commands=load-script ...) did not
      # work (https://github.com/mpv-player/mpv/issues/14475); it is loaded at
      # runtime by ondemand.lua instead, see onDemand in scripts.nix.
      # https://www.reddit.com/r/mpv/comments/1149cpm/recommended_profiles/
    };
  };

  imports = [
    (lib.nixgl.mkNixGLWrapper {
      name = "Mpv";
      command = "mpv";
      nixGLVariant = "nixGLIntel";
      # envVars = "LIBVA_DRIVER_NAME=\"i965\"";
    })
  ];
  home.file = lib.mkMerge [
    scripts.files
    {
      ".local/share/applications/mpv.desktop" =
        let
          MPV = "${config.home.homeDirectory}/.local/bin/Mpv";
        in
        {
          force = true;
          text =
            builtins.replaceStrings
              # NoDisplay: opened via xdg-open / yazi, hidden from launchers
              # (see hiddenDesktopEntries in programs/mime.nix)
              [ "TryExec=mpv" "Exec=mpv" "[Desktop Entry]\n" ]
              [ "TryExec=${MPV}" "Exec=${MPV}" "[Desktop Entry]\nNoDisplay=true\n" ]
              (builtins.readFile "${pkgs.mpv-unwrapped}/share/applications/mpv.desktop");
        };
    }
  ];
}
