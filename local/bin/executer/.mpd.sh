#!/usr/bin/env bash
set -uo pipefail

readonly REMOTE_HOST_FILE="$HOME/.config/mpd_remote_host"
readonly REMOTE_HOST_FILE_VPN="$HOME/.config/mpd_remote_host_vpn"
readonly MEDIA_CONTROL="$HOME/.local/bin/MediaControl"
readonly WAYBAR="$HOME/.local/bin/executer/waybar.sh"
ROFI_THEME="$HOME/.config/rofi/Selector.rasi"
DOTS_DIR="$HOME/.config/dots"
OPTIONS=(
  "Local"
  "Remote"
  "VPN"
)

STATUS_FILE="$DOTS_DIR/.mpd_status"
[[ -f $STATUS_FILE ]] || : >"$STATUS_FILE"
HOST_FILE="$DOTS_DIR/.mpd_host"
[[ -f $HOST_FILE ]] || : >"$HOST_FILE"
CONF_FILE="$HOME/.config/pipewire/pipewire-pulse.conf.d/mpd-tcp.conf"
[[ -d ${CONF_FILE%/*} ]] || mkdir -p "${CONF_FILE%/*}"
# Playback buffer for the remote MPD's stream (see Infrastructure docs/MPD.md). MPD only asks pulse for 250 ms,
# which stutters over a network; a pipewire-pulse rule raises it. Bigger rides out longer network spikes (mobile
# routers hit 2-7 s), smaller starts and skips faster (playback starts at 2/3 of the buffer).
# Picked at each Remote/VPN start with a zenity slider; MPD_BUFFER_MS=<ms> skips it: MPD_BUFFER_MS=1500 .mpd.sh
BUFFER_CONF="$HOME/.config/pipewire/pipewire-pulse.conf.d/mpd-remote-buffer.conf"
BUFFER_MIN_MS=400 BUFFER_MAX_MS=3000 BUFFER_STEP_MS=100 BUFFER_DEFAULT_MS=3000 # the slider
BUFFER_ENV_MAX_MS=10000                                                        # MPD_BUFFER_MS may go past it

_notify_daemon() {
  local host="$1"
  setsid bash &>/dev/null <<-NOTIFY_DAEMON &
	LAST_TITLE=""
	while mpc --host "$host" --port 6600 idle player &>/dev/null; do
	  TITLE=\$("$MEDIA_CONTROL" --title 2>/dev/null)
	  pgrep -x rmpc >/dev/null && continue
	  [[ \$TITLE == "Play Something" || -z \$TITLE ]] && continue
	  [[ \$TITLE != "\$LAST_TITLE" ]] && {
	    "$MEDIA_CONTROL" --notify
	    LAST_TITLE="\$TITLE"
	  }
	done
	NOTIFY_DAEMON
}

_firewall() {
  # firewalld is no longer installed here: pulse's own listen address + auth-ip-acl are the allow list now.
  # Kept for machines that still run firewalld.
  command -v firewall-cmd >/dev/null && systemctl is-active -q firewalld || return 0
  sudo firewall-cmd --zone=public "--${1}-rich-rule=rule family='ipv4' source address='$2' port protocol='tcp' port='4713' accept" 2>/dev/null || true
}

_zenity() {
  if command -v zenity >/dev/null; then zenity "$@"; else nix run --quiet nixpkgs#zenity -- "$@"; fi
}

# Buffer in ms on stdout: $MPD_BUFFER_MS if set and valid, else a zenity slider that starts on the default.
# Returns 1 when the slider is cancelled.
_pick_buffer() {
  if [[ -n ${MPD_BUFFER_MS:-} ]]; then
    if [[ $MPD_BUFFER_MS =~ ^[0-9]+$ ]] && ((MPD_BUFFER_MS >= BUFFER_MIN_MS && MPD_BUFFER_MS <= BUFFER_ENV_MAX_MS)); then
      echo "$MPD_BUFFER_MS"
      return 0
    fi
    dunstify -u critical "MPD" "MPD_BUFFER_MS=$MPD_BUFFER_MS ignored (allowed $BUFFER_MIN_MS-$BUFFER_ENV_MAX_MS ms)"
  fi
  local ms
  ms=$(_zenity --scale --title "MPD" --width 420 \
    --text "Playback buffer (ms)"$'\n'"smaller: starts and skips faster · bigger: rides out network spikes" \
    --min-value "$BUFFER_MIN_MS" --max-value "$BUFFER_MAX_MS" --step "$BUFFER_STEP_MS" \
    --value "$BUFFER_DEFAULT_MS" 2>/dev/null) || return 1
  [[ $ms =~ ^[0-9]+$ ]] || return 1
  echo "$ms"
}

_buffer_conf() {
  # $1 = buffer in ms. pipewire-pulse grows MPD's buffer to 3x pulse.min.req and starts playing at 2x.
  # Only MPDs on other hosts match, so the local mpd and other apps keep their latency.
  cat >"$BUFFER_CONF" <<-EOF
# written by .mpd.sh (removed on stop): $1 ms playback buffer for MPD on remote hosts
pulse.rules = [
  {
    matches = [ { application.name = "Music Player Daemon"  application.process.host = "!${HOSTNAME:-$(uname -n)}" } ]
    actions = { update-props = { pulse.min.req = $(($1 * 16))/48000 } } # 1/3 of $1 ms
  }
]
EOF
  dunstify -r 1002 "MPD" "Buffer $1 ms"
}

_stop() {
  local host
  "$MEDIA_CONTROL" --stop

  echo "Stopping $1"
  case $1 in
  "local") systemctl --user stop mpd.service ;;
  "remote")
    host="$(<"$REMOTE_HOST_FILE")"
    { _firewall remove "$host"; }
    rm -f "$CONF_FILE" "$BUFFER_CONF"
    systemctl --user restart pipewire-pulse
    ;;
  "vpn")
    host="$(<"$REMOTE_HOST_FILE_VPN")"
    { _firewall remove "$host"; }
    rm -f "$CONF_FILE" "$BUFFER_CONF"
    systemctl --user restart pipewire-pulse
    ;;
  esac

  : | tee "$STATUS_FILE" "$HOST_FILE" >/dev/null
  pkill -f "mpc.*idle player" 2>/dev/null || true
}

_start() {
  local mode status host
  mode="$1" && status=$(<"$STATUS_FILE")
  # Check if another mode is already running
  if [[ -n $status && $status != "$mode" ]]; then
    for opt in "${OPTIONS[@]}"; do
      if [[ ${opt,,} == "$status" ]]; then
        echo "Stop $status MPD First" >&2
        dunstify -u critical "Error" "Stop $status MPD First"
        exit 1
      fi
    done
  fi

  echo "Starting $mode"
  case $mode in
  "local") systemctl --user start mpd.service ;;
  "remote")
    host="$(<"$REMOTE_HOST_FILE")"
    local buf
    buf=$(_pick_buffer) || { dunstify -r 1001 "MPC" "Canceled"; exit 0; }
    cat >"$CONF_FILE" <<-EOF
pulse.cmd = [
  { cmd = "load-module" args = "module-native-protocol-tcp auth-ip-acl=$host auth-anonymous=1" }
]
EOF
    _buffer_conf "$buf"
    { _firewall add "$host"; }
    systemctl --user restart pipewire-pulse
    ;;
  "vpn")
    host="$(<"$REMOTE_HOST_FILE_VPN")"
    # listen only on this laptop's tailnet address, accept only the MPD server's
    local ts_ip
    ts_ip="$(tailscale ip -4 2>/dev/null | head -1)"
    [[ -n $ts_ip ]] || { dunstify -u critical "MPD" "Tailscale is not up"; exit 1; }
    local buf
    buf=$(_pick_buffer) || { dunstify -r 1001 "MPC" "Canceled"; exit 0; }
    cat >"$CONF_FILE" <<-EOF
pulse.cmd = [
  { cmd = "load-module" args = "module-native-protocol-tcp listen=$ts_ip auth-ip-acl=$host auth-anonymous=1" }
]
EOF
    _buffer_conf "$buf"
    { _firewall add "$host"; }
    systemctl --user restart pipewire-pulse
    ;;
  esac

  echo "$mode" >"$STATUS_FILE"
  echo "${host:-127.0.0.1}" >"$HOST_FILE"
}

if [[ -s $STATUS_FILE ]]; then
  _stop "$(<"$STATUS_FILE")" && "$WAYBAR" --mpd
else
  dunstify -r 1001 "MPC" "Starting MPC"
  choice=$(
    printf '%s\n' "${OPTIONS[@]}" |
      rofi -dmenu -no-custom -selected-row 0 \
        -p "Host" -mesg "[ Select MPD Host ]" -theme "$ROFI_THEME" \
        -theme-str "listview { columns: 1; lines: ${#OPTIONS[@]}; }"
  )
  [[ -n $choice ]] && {
    dunstify -r 1001 "MPC" "Starting $choice"
    _start "${choice,,}" && sleep 1
    host="$(<"$HOST_FILE")"
    "$WAYBAR" --mpd "$host"
    _notify_daemon "$host"
  } || dunstify -r 1001 "MPC" "Canceled" && exit 0
  # TODO: find music icon
fi
