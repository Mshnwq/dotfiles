#!/usr/bin/env bash

CONF="$HOME/.config/kitty/kitty.conf"
THEME="$HOME/.config/kitty/theme.conf"

case $1 in
--on) sed -i "s/background_opacity .*/background_opacity 0.6/" "$THEME" ;;
--off) sed -i "s/background_opacity .*/background_opacity 1/" "$THEME" ;;
--dec | --inc)
  # only the terminal this was launched from (the keys.conf overlay inherits
  # KITTY_WINDOW_ID and KITTY_LISTEN_ON), not theme.conf or other instances
  [[ -n ${KITTY_WINDOW_ID:-} ]] || exit 1
  match="id:$KITTY_WINDOW_ID"
  current=$(kitten @ ls --match "$match" | jq '.[0].background_opacity')
  step=0.05
  [[ $1 == --dec ]] && step=-0.05
  new=$(awk -v val="$current" -v step="$step" 'BEGIN { val+=step; if(val < 0.05) val=0.05; if(val > 1) val=1; printf "%.2f", val }')
  kitten @ set-background-opacity --match "$match" "$new"
  exit
  ;;
*) exit 1 ;;
esac

for socket in "$XDG_RUNTIME_DIR"/kitty_socket-*; do
  kitten @ --to unix:"$socket" load-config "$CONF"
done

SOCKET_FILE="$XDG_RUNTIME_DIR/init-term-kitty.sock"
[[ -S $SOCKET_FILE ]] && kitten @ --to unix:"$SOCKET_FILE" load-config "$CONF"
