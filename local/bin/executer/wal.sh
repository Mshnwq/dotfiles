#!/usr/bin/env bash
set -eo pipefail
export PATH="$HOME/.local/bin/executer:$HOME/.local/bin:$PATH"

# Logs: one directory per --all / --theme run under $LOG_ROOT (`latest` = newest):
#   run.log      the timeline: pywal, each target's result and log/warn/error lines
#   <name>.log   everything that target's job printed (hook, _install, _relaunch)
#   summary.tsv  name  status  rc  seconds
# Target jobs never write run.log or summary.tsv themselves. As in nightfall
# (github.com/bahamas10/nightfall-tui), they send one-line events up a FIFO on fd 3
# and one loop, _supervise, owns those files, the timeouts and the result.
LOG_ROOT="${XDG_STATE_HOME:-$HOME/.local/state}/wal/logs"
LOG_KEEP=20
# Config dir, also for the hooks in targets.sh and hooks.d.
CFG_HOME="${XDG_CONFIG_HOME:-$HOME/.config}"
# Seconds a target may run before it is killed; wal.targets.<name>.timeout
# (targets.sh) overrides it per target.
WAL_TIMEOUT=120
declare -A wal_timeout=()
RUN_DIR=""
WAL_TARGET=""
SUMMARY=""
# shellcheck disable=SC2034 # read by the kitty hook in targets.sh
KITTY_CONF="$CFG_HOME/kitty/kitty.conf"
# shellcheck disable=SC2034 # read by the kitty hook in targets.sh
TMUX_SOCKET="$XDG_RUNTIME_DIR/init-term-kitty.sock"
WALL="$CFG_HOME/dots/rices/.wall"
[[ -f $WALL ]] || exit 1

wallpaper_path="$(<"$WALL")"

# Where hooks read the palette from. --theme <name> --wallpaper <img> points it
# at a throwaway render instead (_isolate), so hooks should use $WAL_CACHE and
# $color*, not ~/.cache/wal, for anything they read.
WAL_CACHE="$HOME/.cache/wal"
GLOBAL_CACHE="$WAL_CACHE"

# Per-target state (modules/wal.nix uses the same path):
#   <name>/<file>     the copies apps read (wal.targets.<name>.files, by file name)
#   <name>/wallpaper  a pinned image (--theme <name> --pin <img>)
WAL_STATE="${XDG_STATE_HOME:-$HOME/.local/state}/wal/targets"
# Pins apply only to --all; --theme <name> reads the global cache unless told otherwise.
USE_PINS=""

COLORS="$WAL_CACHE/colors.sh"
# shellcheck disable=SC1091
# shellcheck source=$COLORS
[[ -f "$COLORS" ]] && source "$COLORS"

# _line LEVEL NAME MESSAGE...: format one log line into REPLY (no forks).
_line() {
  local s=${EPOCHREALTIME%[.,]*} us=${EPOCHREALTIME#*[.,]}
  printf -v REPLY '%(%T)T.%s %-5s %s: %s' "$s" "${us:0:3}" "$1" "$2" "${*:3}"
}

# _runlog LEVEL NAME MESSAGE...: append to run.log. Only the main process and
# _supervise call it; mirrored to stderr when a person is watching (or no run).
_runlog() {
  _line "$@"
  [[ -n $RUN_DIR ]] && printf '%s\n' "$REPLY" >>"$RUN_DIR/run.log"
  if [[ -t 2 || -z $RUN_DIR ]]; then
    printf '%s\n' "$REPLY" >&2
  fi
}

# log / warn / error, for hooks and wal.sh alike. Inside a target job the line
# goes to <name>.log and up the event pipe (one short write is atomic, so lines
# from concurrent jobs never interleave); anywhere else straight to run.log.
_say() {
  local level=$1 msg="${*:2}"
  if [[ -z $WAL_TARGET ]]; then
    _runlog "$level" wal "$msg"
    return
  fi
  _line "$level" "$WAL_TARGET" "$msg"
  # fd 4 is <name>.log. Not stdout: hooks call these inside $(...).
  printf '%s\n' "$REPLY" >&4
  msg=${msg//$'\n'/ }
  printf 'log %s %s %s\n' "$level" "$WAL_TARGET" "${msg:0:2000}" >&3
}
log() { _say INFO "$@"; }
warn() { _say WARN "$@"; }
error() { _say ERROR "$@"; }

_strip_ansi() { sed -u 's/\x1b\[[0-9;]*m//g'; }

# _to_runlog: stdin to run.log, and to stderr when a person is watching.
_to_runlog() {
  if [[ -t 2 ]]; then
    tee -a "$RUN_DIR/run.log" >&2
  else
    cat >>"$RUN_DIR/run.log"
  fi
}

# _start_run WHAT: create this run's log directory, point `latest` at it and
# keep only the newest $LOG_KEEP runs.
_start_run() {
  local tmp n
  local -a runs
  RUN_DIR="$LOG_ROOT/$(printf '%(%F_%H%M%S)T')-$$"
  mkdir -p "$RUN_DIR"
  tmp="$LOG_ROOT/.latest.$$"
  ln -sfn "${RUN_DIR##*/}" "$tmp" && mv -fT "$tmp" "$LOG_ROOT/latest"
  runs=("$LOG_ROOT"/2*/)
  n=$((${#runs[@]} - LOG_KEEP))
  if ((n > 0)); then
    rm -rf -- "${runs[@]:0:n}"
  fi
  _runlog INFO wal "$*"
}

# _secs START_US: seconds since START_US (an ${EPOCHREALTIME//[!0-9]/} value) into REPLY.
_secs() {
  local us=$((${EPOCHREALTIME//[!0-9]/} - $1))
  printf -v REPLY '%d.%02d' $((us / 1000000)) $((us % 1000000 / 10000))
}

# ERR trap of a target job: record a failing command without stopping the hook.
# A non-zero return also fires it again in every caller up to _job; those
# repeats are the target's result, which _job reports, so they are skipped.
_err_trap() {
  local rc=$?
  [[ ${FUNCNAME[1]:-} == @(_run|_job) ]] && return
  _line WARN "$WAL_TARGET" \
    "rc $rc from ${FUNCNAME[1]:-main}:${BASH_LINENO[0]}: $BASH_COMMAND"
  printf '%s\n' "$REPLY" >&4 # the trap also fires inside $(...): keep off stdout
}

# _job NAME: one target, a background job of _supervise. Its output goes to
# <name>.log; it reports `start`, any log lines and `done <rc>` up fd 3.
_job() {
  local name=$1 rc=0
  exec 4>"$RUN_DIR/$name.log" >&4 2>&1 </dev/null
  WAL_TARGET=$name
  printf 'start %s %s\n' "$name" "$BASHPID" >&3
  # set +e keeps the old rule (a hook's result is its last command); the ERR
  # trap logs every other failing command. Backgrounding + wait, not
  # `if _run`, is what keeps the trap alive: bash turns ERR off in conditions.
  (
    set +e -E
    trap _err_trap ERR
    _run "$name"
  ) &
  wait "$!" || rc=$?
  _line DONE "$name" "rc $rc"
  printf '%s\n' "$REPLY"
  printf 'done %s %s\n' "$name" "$rc" >&3
}

# _supervise NAME...: the one owner of run.log and summary.tsv for this run.
# Starts a _job per target, then reads their events until each has reported
# done or timed out. Sets SUMMARY; returns 1 if any target failed.
_supervise() {
  local fifo="$RUN_DIR/.events" ev a b c name tpid now limit start
  local -A pid=() t0=()
  local -a failed=()
  local ok=0 pending=$#
  mkfifo "$fifo"
  exec 3<>"$fifo"
  rm -f "$fifo"
  start=${EPOCHREALTIME//[!0-9]/}

  # Job control: each job leads its own process group, so a timeout can kill
  # the hook's children along with it.
  set -m
  for name in "$@"; do
    _job "$name" &
    pid[$name]=$!
    t0[$name]=${EPOCHREALTIME//[!0-9]/}
  done
  while sleep 1; do printf 'tick\n' >&3; done &
  tpid=$!
  set +m

  _finish() { # name status rc
    local name=$1 status=$2 rc=$3 level=OK
    _secs "${t0[$name]}"
    printf '%s\t%s\t%s\t%s\n' "$name" "$status" "$rc" "$REPLY" \
      >>"$RUN_DIR/summary.tsv"
    if [[ $status == ok ]]; then
      ok=$((ok + 1))
      _runlog OK "$name" "${REPLY}s"
    else
      level=FAIL
      [[ $status == timeout ]] && level=TIME
      failed+=("$name")
      _runlog "$level" "$name" "rc $rc after ${REPLY}s -> $name.log"
    fi
    unset 'pid[$name]'
    pending=$((pending - 1))
  }

  while ((pending > 0)) && read -r ev a b c <&3; do
    case $ev in
    log) _runlog "$a" "$b" "$c" ;;
    done)
      [[ -n ${pid[$a]:-} ]] || continue # already timed out
      if ((b == 0)); then _finish "$a" ok 0; else _finish "$a" fail "$b"; fi
      ;;
    tick)
      now=${EPOCHREALTIME//[!0-9]/}
      for name in "${!pid[@]}"; do
        limit=${wal_timeout[$name]:-$WAL_TIMEOUT}
        if ((now - t0[$name] > limit * 1000000)); then
          kill -TERM -- "-${pid[$name]}" 2>/dev/null || true
          _finish "$name" timeout 124
        fi
      done
      ;;
    esac
  done

  kill -- "-$tpid" 2>/dev/null || true
  exec 3>&-
  _secs "$start"
  SUMMARY="$ok ok, ${#failed[@]} failed${failed[*]:+ (${failed[*]})} in ${REPLY}s"
  _runlog DONE wal "$SUMMARY"
  ((${#failed[@]} == 0))
}

# TODO: handle not floated and hyprctl dispatch closewindow "address:$win_id"
_relaunch() {
  # returns 3 when the app simply has no window open
  save_state() {
    local kind="$1"
    local state="$2"
    local filter="$3" clients
    clients=$(hyprctl clients -j) || { error "hyprctl clients failed" && return 1; }

    jq -r \
      --arg kind "$kind" \
      --arg filter "$filter" \
      '.[] | select(.[$kind] == $filter) |
      {
        address: .address,
        class: .class,
        title: .title,
        workspace: .workspace.id,
        monitor: .monitor,
        floating: .floating,
        at: .at,
        size: .size
      }
    ' <<<"$clients" >"$state" || { error "could not read window state" && return 1; }

    [[ -s $state ]] && log "window state saved to $state" && return 0
    warn "no window with $kind '$filter': not active, nothing to relaunch"
    return 3
  }

  wait_for_window() {
    local kind="$1"
    local filter="$2"
    local win_id=""

    for _ in {1..3}; do
      sleep 1
      win_id=$(hyprctl clients -j | jq -r \
        --arg kind "$kind" \
        --arg filter "$filter" \
        '.[] | select(.[$kind] == $filter) | .address')
      [[ -n $win_id ]] && echo "$win_id" && return 0
    done

    error "window with $kind '$filter' did not come back" && return 1
  }

  restore_state() {
    local state="$1"
    local win_id="$2"
    [[ -z $win_id ]] && return 1

    # Read state from JSON
    local workspace floating
    readarray -t at < <(jq -r '.at[]' "$state")
    readarray -t size < <(jq -r '.size[]' "$state")
    workspace=$(jq -r '.workspace' "$state")
    floating=$(jq -r '.floating' "$state")

    # Apply saved state
    [[ $floating = "false" ]] && hyprctl dispatch togglefloating "address:$win_id"
    hyprctl dispatch focuswindow "address:$win_id"
    hyprctl dispatch movetoworkspacesilent "$workspace"
    hyprctl dispatch resizewindowpixel "exact ${size[0]} ${size[1]}", "address:$win_id"
    hyprctl dispatch movewindowpixel "exact ${at[0]} ${at[1]}", "address:$win_id"

    log "window restored" && return 0
  }
  local kind=""
  local state=""
  local filter=""
  local kill_cmd=""
  local launch_cmd=""

  while (($# > 0)); do
    case "$1" in
    --kind)
      kind="$2"
      shift 2
      ;;
    --window-filter)
      filter="$2"
      state="$XDG_RUNTIME_DIR/${2,,}_state.json"
      shift 2
      ;;
    --kill-cmd)
      kill_cmd="$2"
      shift 2
      ;;
    --launch-cmd)
      launch_cmd="$2"
      shift 2
      ;;
    *)
      error "_relaunch: unknown option: $1"
      return 2
      ;;
    esac
  done

  [[ -z $kind || -z $filter || -z $kill_cmd || -z $launch_cmd ]] && {
    error "_relaunch: needs --kind --window-filter --kill-cmd --launch-cmd"
    return 2
  }

  local rc=0
  save_state "$kind" "$state" "$filter" || rc=$?
  ((rc == 3)) && return 0
  ((rc == 0)) || return "$rc"
  # The app must not inherit this job's output (it would keep writing into
  # <name>.log long after the run) or its process group (a timeout would kill
  # it). Its own output goes to the journal: journalctl --user -t wal-<name>.
  {
    eval "$kill_cmd" &&
      setsid -f systemd-cat -t "wal-${WAL_TARGET:-app}" \
        bash -c "$launch_cmd" </dev/null
  } &
  restore_state "$state" "$(wait_for_window "$kind" "$filter")"
}

_anki() {
  _gradient() {
    local color="$1"
    local steps="$2"
    local increment="$3"

    # Hex to RGB
    local new_r new_g new_b
    local r=$((16#${color:0:2}))
    local g=$((16#${color:2:2}))
    local b=$((16#${color:4:2}))

    for ((i = 0; i < steps; i++)); do
      new_r=$((r + increment * i))
      new_g=$((g + increment * i))
      new_b=$((b + increment * i))
      ((new_r > 255)) && new_r=255
      ((new_g > 255)) && new_g=255
      ((new_b > 255)) && new_b=255
      printf "%02x%02x%02x\n" \
        "$new_r" "$new_g" "$new_b"
    done
  }

  _relaunch \
    --kind class \
    --window-filter "anki" \
    --kill-cmd "pkill -f anki -o" \
    --launch-cmd "gtk-launch anki"

  local win_title="Update Add-ons"
  sleep 5 && hyprctl clients -j |
    jq -e --arg title "$win_title" &&
    hyprctl dispatch closewindow "title:$win_title"
}

_kitten() { kitten @ --to unix:"$1" "${@:2}"; }
_kitty_sockets() {
  local callback="$1" cmd="$2"
  for socket in "$XDG_RUNTIME_DIR"/kitty_socket-*; do
    [[ -S $socket ]] && "$callback" "$socket" "$cmd"
  done
}

_claude() { python3 "$HOME/Documents/.dotfiles/config/home-manager/programs/claude/gen-theme.py" "$HOME/.cache/wal/colors.json" "$CFG_HOME/Claude/claude-desktop-bin.jsonc"; }

auto=(
  #"anki" # archived: its closewindow call needs porting to the Lua dispatcher
  #"claude"
)

manual=(
)

# wal_files[name]="<cache file>=<config path> ...", filled by targets.sh.
declare -A wal_files=()
# unlisted: targets hidden from --get (files-only), filled by targets.sh.
unlisted=()

# pywal renders all of its ~50 built-in templates (colors-rio.toml, colors-vscode.json,
# ...) on every run and has no switch to skip them. Keep the ones something reads and
# delete the rest; your own templates (~/.config/wal/templates) are never touched.
WAL_KEEP=(colors colors.json colors.sh colors-alacritty.toml colors-waybar.css colors-zathura)
_prune_builtin() {
  local dir="$1" wal_bin name
  local user_templates="$CFG_HOME/wal/templates"
  wal_bin=$(readlink -f "$(command -v wal)") || return 0
  for name in "${wal_bin%/bin/wal}"/lib/python3*/site-packages/pywal/templates/*; do
    name=${name##*/}
    [[ " ${WAL_KEEP[*]} " == *" $name "* || -e $user_templates/$name ]] && continue
    rm -f "$dir/$name"
  done
}

# TARGETS: modules/wal.nix generates this from the wal.targets option. It adds
# _<name> functions and appends to auto/manual (e.g. telegram, programs/nixpak/telegram.nix).
TARGETS="$CFG_HOME/wal/targets.sh"
# shellcheck source=/dev/null
[[ -f $TARGETS ]] && source "$TARGETS"

# HOOKS_D: stowed from config/wal/hooks.d, so edits are live with no switch.
# hooks.d/<name>.sh, when it exists, runs instead of _<name> (from wal.sh or
# targets.sh). It is sourced, so it sees _relaunch, log, $WAL_CACHE, $color*.
# A script with no matching target is listed as manual, to try new ones out.
HOOKS_D="$CFG_HOME/wal/hooks.d"
for hook in "$HOOKS_D"/*.sh; do
  [[ -f $hook ]] || continue
  name="${hook##*/}" && name="${name%.sh}"
  [[ $name =~ ^[a-z][a-z0-9_]*$ ]] || continue
  [[ " ${auto[*]} ${manual[*]} " == *" $name "* ]] || manual+=("$name")
done

# Copy this target's wal outputs from $WAL_CACHE into the files its app reads.
_install() {
  local name="$1" pair src dst
  local -a pairs
  read -ra pairs <<<"${wal_files[$name]:-}"
  for pair in "${pairs[@]}"; do
    src="$WAL_CACHE/${pair%%=*}"
    dst="$WAL_STATE/$name/${pair##*/}"
    [[ -f $src ]] || { error "$src missing" && return 1; }
    mkdir -p "${dst%/*}" && cp -f "$src" "$dst.tmp" && mv -f "$dst.tmp" "$dst" ||
      { error "could not write $dst" && return 1; }
  done
}

_run() {
  local name="$1" override="$HOOKS_D/$1.sh" pin="$WAL_STATE/$1/wallpaper" img
  # --all: a pinned wallpaper wins over the global one.
  if [[ -n $USE_PINS && $WAL_CACHE == "$GLOBAL_CACHE" && -f $pin ]]; then
    img=$(<"$pin")
    if [[ -f $img ]]; then
      log "pinned to $img"
      _isolate "$img" || return 1
    else
      error "pinned wallpaper $img is gone; using the global theme"
    fi
  fi
  _install "$name" || return 1
  if [[ -f $override ]]; then
    log "running $override"
    # shellcheck source=/dev/null
    source "$override"
  else
    "_$name"
  fi
}

# --wallpaper <img>: colors for one target from <img>, without touching the
# global theme. PYWAL_CACHE_DIR (not --out-dir, which still writes wal,
# sequences and last_used_theme to ~/.cache/wal) keeps pywal off the real cache.
_isolate() {
  local img tmp
  img=$(realpath -e "$1") || { error "wallpaper not found: $1" && return 1; }
  tmp=$(mktemp -d "${XDG_RUNTIME_DIR:-/tmp}/wal-theme.XXXXXX")
  # shellcheck disable=SC2064
  trap "rm -rf '$tmp'" EXIT
  WAL_CACHE="$tmp/wal"
  log "Isolated wal for $img in $WAL_CACHE"
  PYWAL_CACHE_DIR="$WAL_CACHE" wal -n -e -s -t -q -i "$img" 2>&1 | _strip_ansi ||
    { error "wal failed for $img" && return 1; }
  wallpaper_path="$img"
  # shellcheck source=/dev/null
  source "$WAL_CACHE/colors.sh"
}

# _supervise must not run inside `if`, `||` or `&&`: bash carries that
# condition context into every job and switches their ERR traps off. So it is
# called plainly, and its status comes back in SUPERVISE_RC.
SUPERVISE_RC=0
_supervised() {
  set +e
  _supervise "$@"
  SUPERVISE_RC=$?
  set -e
}

# What --theme <name> would run, for the Executer's fzf preview.
_show() {
  local name="$1" override="$HOOKS_D/$1.sh" mode=manual from=hook pair f last result=""
  local -a pairs
  [[ " ${auto[*]} " == *" $name "* ]] && mode=auto
  [[ -f $override ]] && from="hooks.d/$name.sh"
  {
    echo "# $name · $mode · $from"
    read -ra pairs <<<"${wal_files[$name]:-}"
    for pair in "${pairs[@]}"; do
      echo "# file: ${pair%%=*} -> ${pair#*=}"
    done
    [[ -f $WAL_STATE/$name/wallpaper ]] && echo "# pinned: $(<"$WAL_STATE/$name/wallpaper")"
    for f in "$LOG_ROOT"/2*/summary.tsv; do
      [[ -f $f ]] || continue
      last=$(awk -F'\t' -v n="$name" '$1 == n { print $2 ", " $4 "s" }' "$f")
      [[ -n $last ]] && result=$last
    done
    [[ -n $result ]] && echo "# last run: $result"
    echo
    if [[ -f $override ]]; then
      cat "$override"
    else
      declare -f "_$name" || echo "# no hook"
    fi
  } | highlight -O ansi --syntax=bash
}

case $1 in
--show)
  _show "$2"
  ;;
--get)
  # unlisted (files-only targets, from targets.sh) still run and take --theme
  for theme in "${auto[@]}" "${manual[@]}"; do
    [[ " ${unlisted[*]} " == *" $theme "* ]] || printf '%s ' "$theme"
  done
  echo
  ;;
--log)
  # --log: the newest run's timeline; --log -f: follow it; --log <name>:
  # that target's output from the newest run that has it.
  [[ -e $LOG_ROOT/latest ]] || { echo "no wal.sh runs logged yet" >&2 && exit 1; }
  case ${2:-} in
  "") cat "$LOG_ROOT/latest/run.log" ;;
  -f) tail -n +1 -F "$LOG_ROOT/latest/run.log" ;;
  *)
    runs=("$LOG_ROOT"/2*/)
    for ((i = ${#runs[@]} - 1; i >= 0; i--)); do
      f="${runs[i]}$2.log"
      [[ -f $f ]] || continue
      if [[ -t 1 ]]; then exec "${PAGER:-less}" "$f"; else exec cat "$f"; fi
    done
    echo "no log for $2" >&2 && exit 1
    ;;
  esac
  ;;
--theme)
  [[ $2 =~ ^($(printf '%s|' "${auto[@]}" "${manual[@]}"))$ ]] || {
    error "unknown theme: $2" && exit 2
  }
  case $3 in
  "" | --wallpaper | --pin | --unpin) ;;
  *) error "usage: $0 --theme <name> [--wallpaper <image> | --pin <image> | --unpin]" && exit 2 ;;
  esac
  _start_run "--theme ${*:2}"
  case $3 in
  --wallpaper) _isolate "$4" >>"$RUN_DIR/run.log" || exit 1 ;; # one-off: nothing is saved
  --pin)
    # Also used by later --all runs, until --unpin.
    img=$(realpath -e "$4") || { error "wallpaper not found: $4" && exit 1; }
    mkdir -p "$WAL_STATE/$2" && echo "$img" >"$WAL_STATE/$2/wallpaper"
    _runlog INFO "$2" "pinned $img"
    _isolate "$img" >>"$RUN_DIR/run.log" || exit 1
    ;;
  --unpin)
    rm -f "$WAL_STATE/$2/wallpaper" && _runlog INFO "$2" "unpinned, back to the global theme"
    ;;
  esac
  _supervised "$2"
  exit "$SUPERVISE_RC"
  ;;
--all)
  USE_PINS=1
  _start_run "--all $wallpaper_path"
  if wal -sti "$wallpaper_path" 2>&1 | _strip_ansi | _to_runlog; then
    _prune_builtin "$WAL_CACHE"
    log "pywal done"
  else
    error "pywal failed (exit: $?)"
    exit 1
  fi

  COLORS="$HOME/.cache/wal/colors.sh"
  # shellcheck disable=SC1091
  # shellcheck source=$COLORS
  [[ -f "$COLORS" ]] && source "$COLORS"

  # _supervise collects every result, so it also runs when nobody waits.
  # Failures are reported in the logs only, never in dunst.
  _all() {
    _supervised "${auto[@]}"
    if [[ $1 == --wait ]]; then
      dunstify "Wall Color" "All Themes Completed"
    fi
    return "$SUPERVISE_RC"
  }
  if [[ $2 == --wait ]]; then
    _all --wait
  else
    _all "" >>"$RUN_DIR/run.log" 2>&1 &
    disown
  fi
  ;;
esac
