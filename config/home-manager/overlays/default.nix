# overlays/default.nix
inputs: [
  inputs.nixgl.overlay
  # pkgs.nur, for rycee's Firefox add-ons (tack pin, group `firefox`)
  (_final: prev: {
    nur = import (import ../.tack { }).nur {
      nurpkgs = prev;
      pkgs = prev;
    };
  })
  # pkgs.claude-code and pkgs.skillshare, from the `ai` pins (.tack/pins.toml)
  (
    final: _prev:
    let
      pins = import ../.tack { };
    in
    {
      claude-code = final.callPackage "${pins.claude-code}/package.nix" { };
      skillshare = final.callPackage "${pins.skillshare}/nix/package.nix" { };
    }
  )
  # inputs.claude-desktop.overlays.default
  (import ./lmms.nix)
  (import ./yt-dlp.nix)
]
