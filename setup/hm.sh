#!/usr/bin/env bash
# Build and activate the home-manager generation.
#
# Every variable below is an override point: set it in the environment and
# this script leaves it alone. `ujust install-home-manager` does exactly
# that, with different defaults -- minimal profile, no sops -- because a
# fresh machine is not yet yours. The defaults here are for a machine that
# is: the full module set, and real sops keys in ~/.config/sops/age.
set -eu

export NIXPKGS_ALLOW_UNFREE="${NIXPKGS_ALLOW_UNFREE:-1}"
export ENABLE_SOPS="${ENABLE_SOPS:-true}"
export HM_PROFILE="${HM_PROFILE:-full}"
# If the machine currently runs the proprietary NVIDIA driver (bazzite-nvidia).
# Set this to false after rebasing onto an image that does not ship it --
# fedora-bootc has no NVIDIA driver, only nvidia-gpu-firmware.
export ENABLE_NVIDIA="${ENABLE_NVIDIA:-false}"

# The input-only packages (config/home-manager/pkgs/packages.nix: patched Hyprland, Yazi)
# are built by CI and served from mshnwq.cachix.org. Refuse to switch rather than compile one
# here (Yazi is a long Rust build) while CI hasn't pushed it yet. ALLOW_LOCAL_BUILD=1 skips this.
# A fresh machine (no nix/cachix yet) skips it too: the cache can't be checked there.
# narinfo-cache-negative-ttl 0: a "missing" answer from before CI pushed must not be remembered.
if [ "${ALLOW_LOCAL_BUILD:-0}" != 1 ] && command -v nix >/dev/null 2>&1; then
  flake="$(sed "s|^~|$HOME|" "$HOME/.config/dotdir")/config/home-manager"
  for pkg in $(nix eval --raw "$flake#packages.x86_64-linux" \
    --apply 'p: builtins.concatStringsSep " " (builtins.attrNames p)' 2>/dev/null); do
    out="$(nix eval --raw "$flake#packages.x86_64-linux.$pkg.outPath" 2>/dev/null)" || continue
    if [ ! -e "$out" ] && ! nix path-info --option narinfo-cache-negative-ttl 0 --store https://mshnwq.cachix.org "$out" >/dev/null 2>&1; then
      echo ":: $pkg is not in mshnwq.cachix.org yet ($out)" >&2
      echo ":: wait for the CI run (gh run list -R Mshnwq/dotfiles), or ALLOW_LOCAL_BUILD=1" >&2
      exit 1
    fi
  done
fi

# `home-manager` is itself installed by a generation, so it is absent on a
# machine that has never switched. Fall back to running it from the flake.
if command -v home-manager >/dev/null 2>&1; then
  exec home-manager switch --impure "$@"
fi

echo ":: home-manager is not on PATH yet -- running it from the flake"
exec nix run home-manager -- switch --impure "$@"
