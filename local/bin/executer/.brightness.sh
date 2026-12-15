#!/usr/bin/env bash
set -euo pipefail

MAX=$(brightnessctl max)
current=$(brightnessctl get)
rice=$(<"$HOME/.config/dots/.rice")
assets_dir="$HOME/.config/dots/rices/$rice/assets"

brightness() {
  local direction value
  direction=$1 && value=$2
  if [[ $direction == "up" ]]; then
    [[ $current == "$MAX" ]] || brightnessctl -e4 -n2 set "$value%+"
  else
    [[ current -lt "300" ]] || brightnessctl -e4 -n2 set "$value%-"
  fi
  # brightnessctl has no -P: `get` returns the raw value and there is no flag
  # for a percentage. The dunstify call below wants a percentage, so read the
  # machine-readable line and take its 4th field:
  #   intel_backlight,backlight,19548,81%,24000
  # This line used to be `brightnessctl get -P`, which exits 1 on an invalid
  # option -- and with `set -e` that killed the script here, AFTER the
  # brightness had already changed and BEFORE dunstify ran. Hence working
  # brightness keys with no notification, since 2025-12-23.
  # -e4 matters here, not just on the `set` above: with the exponential curve
  # brightnessctl reports 97% where the linear scale says 89%. Reading without
  # it makes the notification's bar move in uneven jumps relative to the
  # keypresses, since each press is a fixed step on the *exponential* scale.
  new_current=$(brightnessctl -e4 -m info | cut -d, -f4 | tr -d '%')
  dunstify -p -a "brightness" \
    -r 12345 -h int:value:"$new_current" \
    "$new_current%" --icon="$assets_dir/brightness.png"
}

(($# > 0)) || exit 1
value=${2:-5} && ((value > 0)) || exit 1

case $1 in
--up) brightness up $((value)) ;;
--down) brightness down $((value)) ;;
--help) echo "Usage: ${0##*/} --up|--down percentage" ;;
*) $0 --help >&2 && exit 1 ;;
esac
