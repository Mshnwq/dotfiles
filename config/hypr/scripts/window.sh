#!/usr/bin/env bash
# Window helpers bound in configs/keybindings.lua.
#   --copy-size  click a floating window, then another: the second one
#                gets the size of the first (Esc / right click cancels)
#   --border     toggle the border of the active window
#   --gaps       toggle the gaps of the active workspace
# Border and gap toggles last until the next `hyprctl reload`.

prog=${0##*/}

# hyprctl exits 0 on Lua errors and prints them instead of "ok"
_run() {
	local out
	out=$(hyprctl "$@")
	[[ $out == ok ]] && return
	echo "$prog: $out" >&2
	notify-send "$prog" "$out"
	return 1
}

# "x,y wxh address" of the floating windows on screen, minus address $1
_floating() {
	local shown
	shown=$(hyprctl monitors -j |
		jq -c '[.[] | .activeWorkspace.id, .specialWorkspace.id]')
	hyprctl clients -j | jq -r --arg skip "$1" --argjson shown "$shown" '
		.[]
		| select(.floating and .mapped and (.hidden | not))
		| select(.address != $skip)
		| select(.pinned or (.workspace.id | IN($shown[])))
		| "\(.at[0]),\(.at[1]) \(.size[0])x\(.size[1]) \(.address)"'
}

# slurp restricted to the boxes in $1, prints "w h address"
_pick() { slurp -r -f '%w %h %l' <<< "$1"; }

_copy_size() {
	local boxes w h src dst
	boxes=$(_floating '')
	if [[ $boxes != *$'\n'* ]]; then
		notify-send 'Copy size' 'Needs two floating windows on screen'
		return 1
	fi
	read -r w h src < <(_pick "$boxes")
	[[ -n $src ]] || return 0
	read -r _ _ dst < <(_pick "$(_floating "$src")")
	[[ -n $dst ]] || return 0
	_run dispatch "hl.dsp.window.resize({ x = $w, y = $h,
		window = 'address:$dst' })"
}

_border() {
	local addr size
	addr=$(hyprctl activewindow -j | jq -r '.address // empty')
	[[ -n $addr ]] || return 0
	size=$(hyprctl getprop "address:$addr" border_size -j |
		jq '.border_size')
	if ((size > 0)); then
		size=0
	else
		size=$(hyprctl getoption general:border_size -j | jq '.int')
	fi
	_run dispatch "hl.dsp.window.set_prop({ prop = 'border_size',
		value = '$size', window = 'address:$addr' })"
}

# general:$1 as a Lua gap table
_gap() {
	hyprctl getoption "general:$1" -j | jq -r '.css | split(" ")
		| "{ top = \(.[0]), right = \(.[1]), bottom = \(.[2]), left = \(.[3]) }"'
}

_gaps() {
	local ws off in=0 out=0
	# a visible special workspace covers the regular one
	ws=$(hyprctl monitors -j | jq -r '.[] | select(.focused)
		| if .specialWorkspace.name != "" then .specialWorkspace.name
		elif .activeWorkspace.id > 0 then .activeWorkspace.id
		else "name:" + .activeWorkspace.name end')
	off=$(hyprctl workspacerules -j | jq --arg ws "$ws" 'any(.[];
		.workspaceString == $ws and .gapsOut == [0, 0, 0, 0])')
	if [[ $off == true ]]; then
		in=$(_gap gaps_in)
		out=$(_gap gaps_out)
	fi
	_run eval "hl.workspace_rule({ workspace = '$ws',
		gaps_in = $in, gaps_out = $out })"
}

case $1 in
--copy-size) _copy_size ;;
--border) _border ;;
--gaps) _gaps ;;
*)
	echo "usage: $prog --copy-size | --border | --gaps" >&2
	exit 2
	;;
esac
