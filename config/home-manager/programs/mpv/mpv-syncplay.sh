#!/usr/bin/env bash
# mpv-syncplay -- processes behind syncplay.lua (programs/mpv).
#
#   mpv-syncplay host DIR PID POS      start a server, join mpv PID to it at POS
#   mpv-syncplay join DIR PID          join mpv PID to the running server
#   mpv-syncplay open DIR POS FILE FLAGS
#                                      second mpv, FLAGS as typed in the prompt
#
# SYNCPLAY_PYTHON and SYNCPLAY_ATTACH are set in scripts.nix.
# DIR is the session: PID.sock (that mpv's IPC), PID.log, server.log, port.

set -o pipefail

die() {
	echo "mpv-syncplay: $*" >&2
	exit 1
}

listening() {
	(exec 3<> "/dev/tcp/127.0.0.1/$1") 2> /dev/null
}

# Every client holds a shared lock on DIR/lock, see host().
join() {
	local pid=$1 pos=$2 name=peer port status
	[[ -n $pos ]] && name=host
	port=$(< "$DIR/port") || die 'no server'
	exec 9> "$DIR/lock"
	flock -s 9
	PYTHONUNBUFFERED=1 "$SYNCPLAY_PYTHON" "$SYNCPLAY_ATTACH" \
		"$DIR/$pid.sock" "$pos" \
		--no-gui --no-store --language en --player-path "$(command -v mpv)" \
		--host "127.0.0.1:$port" --room mpv --name "$name" \
		< /dev/null &> "$DIR/$pid.log"
	status=$?
	exec 9>&-
	return "$status"
}

host() {
	local port=8999 server i status

	# For the prompt's history; mpv does not create it.
	mkdir -p "${XDG_STATE_HOME:-$HOME/.local/state}/mpv"
	while listening "$port"; do
		((port++))
	done
	# --disable-ready: space plays both at once, instead of marking one ready
	# pdeathsig: not even a killed helper leaves a server behind
	setpriv --pdeathsig TERM syncplay-server --port "$port" --disable-ready \
		--ipv4-only --interface-ipv4 127.0.0.1 \
		< /dev/null &> "$DIR/server.log" &
	server=$!
	for ((i = 0; i < 100; i++)); do
		listening "$port" && break
		sleep 0.1
	done
	echo "$port" > "$DIR/port"

	join "$@"
	status=$?

	# The server goes when the last window does, not when this one does.
	flock -x "$DIR/lock" true
	kill "$server"
	# After a failure DIR stays, for its logs (it is on tmpfs).
	((status == 0)) && rm -rf "$DIR"
}

open() {
	local pos=$1 file=$2 raw=$3 flags
	# xargs splits on spaces and quotes, without running anything
	readarray -t flags < <(xargs -r printf '%s\n' <<< "$raw")
	exec "${MPV_SYNCPLAY_MPV:-$HOME/.local/bin/Mpv}" --pause --start="$pos" \
		"${flags[@]}" --script-opts-append=syncplay-join="$DIR" -- "$file"
}

cmd=$1
DIR=$2
[[ -d $DIR ]] || die "no session directory: $DIR"
shift 2
case "$cmd" in
	host | join | open) "$cmd" "$@" ;;
	*) die "unknown command: $cmd" ;;
esac
