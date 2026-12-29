#!/usr/bin/env bash
set -euo pipefail

_stop() { _action "stop" "$1"; }
_start() { _action "start" "$1"; }
_action() { sudo systemctl "$1" "$2.service"; }
_status() { dunstify -u low "${1^} status" "$(systemctl is-active "$1".service)"; }

actions=(
  "stop"
  "start"
  "status"
)

(($# == 0)) || [[ ! $2 =~ ^($(printf '%s|' "${actions[@]}"))$ ]] && exit 2
app="${1##--}" && action="$2"

case $1 in
--tailscaled | --bluetooth)
  { "_$action" "$app"; }
  ;;
esac
