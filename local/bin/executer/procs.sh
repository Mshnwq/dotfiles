#!/usr/bin/env bash
set -euo pipefail

# Wait only if there was something to stop; at login there is not.
_start() { ! pkill -f "$1" --older 1 &>/dev/null || sleep 0.5; }
_kill() { pkill -f "$1" --older 1 &>/dev/null || true; }
_status() { dunstify -u low "${1^} Status" "$(pgrep -f "$app" --older 1 &>/dev/null && echo "On" || echo "Off")"; }

actions=(
  "kill"
  "start"
  "status"
)

(($# == 0)) || [[ ! $2 =~ ^($(printf '%s|' "${actions[@]}"))$ ]] && exit 2
app="${1##--}" && action="$2"

case $1 in
--dunst)
  { "_$action" "$app"; }
  [[ $action == "${actions[1]}" ]] && {
    CONF="$HOME/.config/dunst/dunstrc"
    [[ -s $CONF ]] && nohup "$app" \
      -config "$CONF" &>/dev/null &
  }
  ;;
--ydotoold)
  { "_$action" "$app"; }
  [[ $action == "${actions[1]}" ]] && {
    systemctl --user start --no-block ydotoold.service
  }
  ;;
--kmonad)
  { "_$action" config.kbd; }
  [[ $action == "${actions[1]}" ]] && {
    CONF="$HOME/.config/kmonad/config.kbd"
    [[ -s $CONF ]] && "$app" "$CONF" &>/dev/null &
  }
  ;;
esac
