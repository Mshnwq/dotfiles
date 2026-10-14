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
    scripts = with pkgs.mpvScripts; [
      uosc
      thumbfast
      mpvacious
      videoclip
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
      "H" = "cycle-values hwdec \"auto\" \"no\"";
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
      # vaapi with i965 too hot
      hwdec = "vaapi-copy"; # i hate you
      title = "\${filename}";
      vo = "gpu"; # use gpu instead of gpu-next
      gpu-api = "opengl"; # skip vulkan entirely
    };
    defaultProfiles = [
      "transparent"
    ];
    # https://github.com/mpv-player/mpv/issues/13257
    profiles = {
      # https://github.com/mpv-player/mpv/issues/6590
      transparent = {
        background-color = "0/0";
        background = "none";
      };
      # NOT POSSIBLE i guess make a seperat script of Mpv-Anki?
      # https://github.com/mpv-player/mpv/issues/14475
      # anki = {
      #   "input-commands" =
      #     "load-script '${pkgs.mpvScripts.mpvacious}/share/mpv/scripts/mpvacious'";
      # };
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
              [ "TryExec=mpv" "Exec=mpv" ]
              [ "TryExec=${MPV}" "Exec=${MPV}" ]
              (builtins.readFile "${pkgs.mpv-unwrapped}/share/applications/mpv.desktop");
        };
    }
  ];
}
