# programs/greetd.nix
#
# Login screen theme. The greeter itself (greetd, kmscon, the patched tuigreet)
# is in the NixBootc image; this only writes the two files its wrapper reads,
# /usr/libexec/mshnwq-os/greetd-wrapper.sh:
#   /var/lib/greetd-pywal/colors    the palette, 16 lines of #rrggbb
#   /var/lib/greetd-pywal/wall.ppm  the wallpaper, 480x270 and dimmed
# The greeter runs before login and cannot read ~, hence a directory in /var,
# which the image creates and gives to this user. Where it does not exist (any
# other OS, or an older image) nothing is written. The wrapper validates both
# files and shows plain tuigreet when one is missing or wrong.
#
# To see a change: log out, or `journalctl -b -t greetd-wrapper` for why the
# greeter is plain.
{
  config,
  lib,
  pkgs,
  ...
}:
let
  wal-greetd = pkgs.writeShellApplication {
    name = "wal-greetd";
    runtimeInputs = with pkgs; [
      coreutils
      gnugrep
      imagemagick
    ];
    text = ''
      # usage: wal-greetd [--missing] <palette file> <wallpaper>
      # --missing: do nothing when the greeter already has both files.
      dir=/var/lib/greetd-pywal
      if [[ ''${1:-} == --missing ]]; then
        shift
        [[ -s $dir/colors && -s $dir/wall.ppm ]] && exit 0
      fi
      colors=''${1:?palette file} wall=''${2:?wallpaper}

      if [[ ! -w $dir ]]; then
        echo "wal-greetd: no writable $dir, this image has no themed greeter"
        exit 0
      fi
      if [[ $(grep -cxE '#[0-9a-fA-F]{6}' "$colors") != 16 || $(wc -l <"$colors") -gt 16 ]]; then
        echo "wal-greetd: $colors is not 16 lines of #rrggbb" >&2
        exit 1
      fi

      # Written next to the target, then renamed: the greeter never sees half a file.
      tmp=$(mktemp -d "$dir/.new.XXXXXX")
      trap 'rm -rf "$tmp"' EXIT
      # -strip: a comment in the image would end up in the PPM header, which the
      # tuigreet patch does not parse. [0]: the first frame of an animation.
      magick "''${wall}[0]" -strip -background black -alpha remove \
        -resize '480x270^' -gravity center -extent 480x270 \
        -evaluate multiply 0.35 -depth 8 "ppm:$tmp/wall.ppm"
      cp "$colors" "$tmp/colors"
      chmod 644 "$tmp/wall.ppm" "$tmp/colors"
      mv -f "$tmp/wall.ppm" "$tmp/colors" "$dir/"
    '';
  };
in
{
  options.greetd.wal.enable = lib.mkOption {
    type = lib.types.bool;
    default = true;
    description = "Theme the NixBootc login screen per wal run (wal.targets.greetd, modules/wal.nix).";
  };

  config = lib.mkIf config.greetd.wal.enable {
    wal.targets.greetd = {
      mode = lib.mkDefault "auto";
      hook = lib.mkDefault ''${lib.getExe wal-greetd} "$WAL_CACHE/colors" "$wallpaper_path"'';
    };

    # A new machine has a palette (setupRice, pywal.nix) before anything runs
    # `wal.sh --all`, so write the first theme here. Never fails the switch.
    home.activation.greetdTheme = config.lib.dag.entryAfter [ "setupRice" ] ''
      wallFile="${config.xdg.configHome}/dots/rices/.wall"
      if [ -f "${config.xdg.cacheHome}/wal/colors" ] && [ -f "$wallFile" ]; then
        run ${lib.getExe wal-greetd} --missing \
          "${config.xdg.cacheHome}/wal/colors" "$(cat "$wallFile")" \
          || warnEcho "greetd: could not write the login screen theme"
      fi
    '';
  };
}
