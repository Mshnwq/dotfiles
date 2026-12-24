# overlays/default.nix
inputs: [
  inputs.nixgl.overlay
  inputs.nur.overlays.default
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
