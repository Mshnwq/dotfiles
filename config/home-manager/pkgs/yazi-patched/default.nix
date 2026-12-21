# pkgs/yazi-patched/default.nix
# yazi-unwrapped (the compiled part) with Obsidian vault dirs hidden: `_attachments/` and
# `_templates/` count as hidden files, but only next to a `.obsidian/` directory (see the
# patch). Built in CI and served from mshnwq.cachix.org; listed in ../packages.nix. Keep it a
# function of inputs.yazi and the patch only, so CI and the laptop name the same store path.
#
# Only the unwrapped binary comes from here: programs/yazi wraps it with our nixpkgs'
# `yazi` wrapper, whose runtime tools (ffmpeg, …) match our glibc under nixGL.
{ inputs, system }:
inputs.yazi.packages.${system}.yazi-unwrapped.overrideAttrs (old: {
  patches = (old.patches or [ ]) ++ [ ./hide-obsidian-vault-dirs.patch ];
})
