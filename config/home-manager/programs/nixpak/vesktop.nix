# programs/nixpak/vesktop.nix
#
# Vesktop (Discord) in a NixPak sandbox; pkgs/nixpaks/vesktop.nix lists what it can reach.
{
  config,
  lib,
  pkgs,
  ...
}:
let
  cfg = config.nixpak.vesktop;
  package = pkgs.vesktop-sandboxed;
in
{
  options.nixpak.vesktop = {
    enable = lib.mkEnableOption "Vesktop (Discord), sandboxed";
    wal.enable = lib.mkOption {
      type = lib.types.bool;
      default = true;
      description = "Theme Vesktop from pywal (wal.targets.vesktop, modules/wal.nix).";
    };
  };

  config = lib.mkIf cfg.enable {
    home.packages = [ package ];

    programs.which-key.entries = [
      {
        key = "d";
        desc = "Discord";
        cmd = lib.getExe package;
      }
    ];

    # Vesktop's wal theme, from config/wal/templates/custom-vesktop.theme.css. The sandbox
    # sees this directory as its theme folder; pick "Pywal" there once. Vencord reloads it
    # on change, so no restart. The wallpaper goes in as a data URI: the page may not load
    # local files.
    wal.targets.vesktop = lib.mkIf cfg.wal.enable {
      mode = lib.mkDefault "auto";
      hook = lib.mkDefault ''
        local dir="$WAL_STATE/vesktop" tmp
        mkdir -p "$dir"
        tmp=$(mktemp "$dir/.theme.XXXXXX")
        {
          cat "$WAL_CACHE/custom-vesktop.theme.css"
          printf ':root { --wal-wallpaper: url("data:image/jpeg;base64,'
          magick "''${wallpaper_path}[0]" -resize '1920x1080^' -quality 70 jpg:- | base64 -w0
          printf '"); }\n'
        } >"$tmp" && mv -f "$tmp" "$dir/wal.theme.css"
      '';
      packages = [ pkgs.imagemagick ];
    };
  };
}
