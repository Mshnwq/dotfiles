#!/usr/bin/env bash
export PATH="$HOME/.local/bin/executer:$PATH"

_procs() {
  for app in "${@:2}"; do
    procs.sh "--$app" "$1"
  done
}

apps=(
  "ydotoold"
)

case $1 in
--on)
  _procs kill "${apps[@]}"
  compositor.sh --off
  ;;
--off)
  apps+=("dunst")
  _procs start "${apps[@]}"
  compositor.sh --on
  ;;
--status)
  apps+=("dunst")
  _procs status "${apps[@]}"
  ;;
esac
