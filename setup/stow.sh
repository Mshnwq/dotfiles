#!/usr/bin/env bash
# Link config/<name> into ~/.config/<name> and local/<name> into ~/.local/<name>.
# A package that conflicts is reported at the end and the script exits 1; the others
# are still linked.
set -euo pipefail

# old:
# DOTDIR="$(<"$HOME/.config/dotdir")"
# DOTDIR="${DOTDIR/#\~/$HOME}" # glob to work
#
# for dir in "$DOTDIR"/config/*; do
#   name="${dir##*/}"
#   mkdir -p "$HOME/.config/$name"
#   if [[ $name = "sops" ]]; then
#     mkdir -p "$HOME/.config/$name"
#     cp -r "$dir/age" "$HOME/.config/$name"
#     continue
#   fi
#   if [[ $name = "dots" ]]; then
#     mkdir -p "$HOME/.config/$name/rices"
#     cp -r "$dir/rices/default" "$HOME/.config/$name/rices"
#     cd "$dir" && stow --target="$HOME/.config/$name" .
#     continue
#   fi
#   cd "$dir" && stow --target="$HOME/.config/$name" .
# done
#
# for dir in "$DOTDIR"/local/*; do
#   name="${dir##*/}"
#   mkdir -p "$HOME/.local/$name"
#   cd "$dir" && stow --target="$HOME/.local/$name" .
# done

DOTDIR="$(<"$HOME/.config/dotdir")"
DOTDIR="${DOTDIR/#\~/$HOME}" # glob to work
[[ -d $DOTDIR/config && -d $DOTDIR/local ]] || {
  echo "stow.sh: '$DOTDIR' is not the dotfiles repo (see ~/.config/dotdir)" >&2
  exit 1
}

failed=()
# -R re-stows, so scripts renamed or deleted in the repo lose their old link.
_stow() { (cd "$1" && stow -R --target="$2" .) || failed+=("${1##*/}"); }

for dir in "$DOTDIR"/config/*; do
  name="${dir##*/}"
  target="$HOME/.config/$name"
  mkdir -p "$target"
  if [[ $name = "sops" ]]; then
    # copied, never overwritten: the real keys live next to the dummy one
    for f in "$dir"/age/*; do
      mkdir -p "$target/age"
      [[ -e $target/age/${f##*/} ]] || cp "$f" "$target/age/"
    done
    continue
  fi
  if [[ $name = "dots" ]]; then
    # the default rice is copied once, so local changes to it survive
    mkdir -p "$target/rices"
    [[ -d $target/rices/default ]] || cp -r "$dir/rices/default" "$target/rices/"
  fi
  _stow "$dir" "$target"
done

for dir in "$DOTDIR"/local/*; do
  name="${dir##*/}"
  mkdir -p "$HOME/.local/$name"
  _stow "$dir" "$HOME/.local/$name"
done

if ((${#failed[@]})); then
  echo "stow.sh: conflicts in: ${failed[*]}" >&2
  exit 1
fi
