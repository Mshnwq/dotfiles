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
  # pkgs.claude-code, from the `ai` pin (.tack/pins.toml)
  (
    final: _prev:
    let
      pins = import ../.tack { };
    in
    {
      inherit (pins.llm-agents.packages.${final.stdenv.hostPlatform.system}) claude-code;
    }
  )
  (import ./lmms.nix)
  (import ./yt-dlp.nix)
  (import ./fixes.nix)
]
