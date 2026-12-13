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

# `home-manager` is itself installed by a generation, so it is absent on a
# machine that has never switched. Fall back to running it from the flake.
if command -v home-manager >/dev/null 2>&1; then
  exec home-manager switch --impure "$@"
fi

echo ":: home-manager is not on PATH yet -- running it from the flake"
exec nix run home-manager -- switch --impure "$@"
