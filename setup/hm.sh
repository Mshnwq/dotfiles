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
#
# Evaluating the two packages takes ~15 s, so a passed check is remembered in $stamp: a hash of
# the files that decide them, then their store paths. It is repeated when one of those files
# changes or a path is gone (garbage collection). Their sources are frozen tack pins (.tack/pins.toml).
if [ "${ALLOW_LOCAL_BUILD:-0}" != 1 ] && command -v nix >/dev/null 2>&1; then
  flake="$(sed "s|^~|$HOME|" "$HOME/.config/dotdir")/config/home-manager"
  stamp="${XDG_STATE_HOME:-$HOME/.local/state}/hm-sh/cachix-ok"
  key="$(cd "$flake" && find flake.nix .tack/pins.lock.json .tack/default.nix pkgs/packages.nix pkgs/hyprland-patched \
    pkgs/hypr-swipe-live pkgs/woomer pkgs/yazi-patched \
    -type f -print0 | LC_ALL=C sort -z | xargs -0 sha256sum | sha256sum | cut -d' ' -f1)"

  _checked() {
    local old paths
    { read -r old && read -r paths; } 2>/dev/null <"$stamp" || return 1
    [ "$old" = "$key" ] || return 1
    for out in $paths; do [ -e "$out" ] || return 1; done
  }

  if ! _checked; then
    paths=""
    complete=1
    for pkg in $(nix eval --raw "$flake#packages.x86_64-linux" \
      --apply 'p: builtins.concatStringsSep " " (builtins.attrNames p)' 2>/dev/null); do
      out="$(nix eval --raw "$flake#packages.x86_64-linux.$pkg.outPath" 2>/dev/null)" || {
        complete=0
        continue
      }
      if [ ! -e "$out" ] && ! nix path-info --option narinfo-cache-negative-ttl 0 --store https://mshnwq.cachix.org "$out" >/dev/null 2>&1; then
        echo ":: $pkg is not in mshnwq.cachix.org yet ($out)" >&2
        echo ":: wait for the CI run (gh run list -R Mshnwq/dotfiles), or ALLOW_LOCAL_BUILD=1" >&2
        exit 1
      fi
      paths="$paths $out"
    done
    # Not remembered when an evaluation failed: nothing was proven.
    if [ "$complete" = 1 ] && [ -n "$paths" ]; then
      mkdir -p "${stamp%/*}"
      printf '%s\n%s\n' "$key" "${paths# }" >"$stamp"
    fi
  fi
fi

# The three steps of `home-manager switch`, without its fourth: it also builds the news data,
# which evaluates the whole configuration a second time (~30 s) even with
# news.display = "silent". Extra arguments, or no home-manager profile yet (the first switch
# creates it), take the normal way below. If a home-manager update changes how `switch` calls
# `activate` (--driver-version), follow it here. See config/home-manager/.claude/SPEED.md.
profile="${XDG_STATE_HOME:-$HOME/.local/state}/nix/profiles/home-manager"
if [ $# -eq 0 ] && [ -e "$profile" ]; then
  flake="$(sed "s|^~|$HOME|" "$HOME/.config/dotdir")/config/home-manager"
  tmp="$(mktemp -d)"
  trap 'rm -rf "$tmp"' EXIT
  # The out-link keeps a garbage collection from removing the generation before it is active.
  nix build --impure --out-link "$tmp/generation" \
    "$flake#homeConfigurations.\"$USER\".activationPackage"
  nix-env --profile "$profile" --set "$(readlink -f "$tmp/generation")"
  "$tmp/generation/activate" --driver-version 1
  exit
fi

# `home-manager` is itself installed by a generation, so it is absent on a
# machine that has never switched. Fall back to running it from the flake.
if command -v home-manager >/dev/null 2>&1; then
  exec home-manager switch --impure "$@"
fi

echo ":: home-manager is not on PATH yet -- running it from the flake"
exec nix run home-manager -- switch --impure "$@"
