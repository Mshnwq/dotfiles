# Body of `claude-box` (box.nix): Claude Code that can only reach the project it
# is started in. landrun sets the limits and the kernel enforces them on Claude
# and everything it starts. Why each path is open: .claude/LANDLOCK.md
# extra: folders from claude.folders.allow, set by box.nix
die() {
  echo "claude-box: $*" >&2
  exit 1
}

home=$(readlink -f "$HOME")
project=$(git rev-parse --show-toplevel 2>/dev/null || pwd -P)
project=$(readlink -f "$project")
[[ $home/ != "${project%/}"/* ]] || die "start it in a project, not in $project"
case ${project#"$home"/} in
Desktop | Documents | Downloads | Pictures | Videos | Music | .config | .local | .local/share | .ssh)
  die "start it in a project, not in all of $project" ;;
esac

# Its own config folder, so nothing in the box can add a hook to plain `claude`.
# The settings are copied afresh each time; skills and prompts are only linked.
main=${CLAUDE_CONFIG_DIR:-$HOME/.claude}
config=${XDG_STATE_HOME:-$HOME/.local/state}/claude-box
[[ $main != "$config" ]] || die "already in a box"
mkdir -p "$config"
chmod 700 "$config"
rm -f "$config/settings.json"
[[ ! -f $main/settings.json ]] || install -m 600 "$main/settings.json" "$config/settings.json"

tmp=$(mktemp -d "${TMPDIR:-/tmp}/claude-box.XXXXXX")
trap 'rm -rf "$tmp"' EXIT

args=(
  --ignore-missing
  --rox /nix/store --rox /usr
  --ro /etc --ro /proc --ro /sys --ro "$HOME/.config/git"
  --unix /run/systemd/resolve # DNS
  --rwx "$project" --rwx "$tmp"
  --rwx "$config" # x: Claude Code keeps its own rm guard script there
  --connect-tcp 443 --connect-udp 53
)
for dev in null zero full random urandom tty ptmx pts shm; do args+=(--rw "/dev/$dev"); done
for dir in "${extra[@]}"; do args+=(--rwx "$dir"); done
for item in CLAUDE.md agents commands rules skills themes; do
  rm -rf "${config:?}/$item"
  [[ -e $main/$item ]] || continue
  ln -s "$main/$item" "$config/$item"
  args+=(--ro "$main/$item")
done
# A worktree keeps its git data in the main checkout.
if common=$(git -C "$project" rev-parse --path-format=absolute --git-common-dir 2>/dev/null); then
  args+=(--rwx "$common")
fi

# landrun passes no variables by itself: all but secrets and the ways out.
while IFS= read -r -d '' name; do
  name=${name%%=*}
  case ${name^^} in
  _ | *%* | *TOKEN* | *SECRET* | *PASSW* | *CREDENTIAL* | *_KEY) ;;
  TMUX* | DBUS_* | SSH_* | GPG_* | TMPDIR | CLAUDE_CONFIG_DIR) ;;
  *) args+=(--env "$name") ;;
  esac
done < <(env -0) # not compgen: Nix's bash for scripts lacks it
args+=(--env "TMPDIR=$tmp" --env "CLAUDE_CODE_TMPDIR=$tmp" --env "CLAUDE_CONFIG_DIR=$config")

landrun "${args[@]}" -- claude "$@"
