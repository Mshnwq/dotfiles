# overlays/default.nix
inputs: [
  inputs.nixgl.overlay
  inputs.nur.overlays.default
  inputs.skillshare.overlays.default # pkgs.skillshare
  # inputs.claude-code.overlays.default
  # inputs.claude-desktop.overlays.default
  (import ./lmms.nix)
  (import ./yt-dlp.nix)
]
