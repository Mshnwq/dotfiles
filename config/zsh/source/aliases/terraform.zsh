# $_tf_via is empty, except inside tm: there it runs the command in every stack
tf() {
  if command -v tofu &>/dev/null; then
    $_tf_via tofu "$@"
  elif command -v terraform &>/dev/null; then
    $_tf_via terraform "$@"
  else
    echo "Neither tofu nor terraform found" >&2
    return 1
  fi
}

_tfsum() {
  awk '
    { print; fflush()
      line = $0
      gsub(/\x1b\[[0-9;]*m/, "", line)
      if (line !~ /^ *# /) next
      name = line; sub(/^ *# /, "", name)
      if (line ~ /will be created/)                                          created[++c] = name
      else if (line ~ /will be updated/)                                     updated[++u] = name
      else if (line ~ /will be destroyed|must be replaced|will be replaced/) destroyed[++d] = name
    }
    END {
      if (c || u || d) print ""
      if (c) { print "\n✅ New resources:";        for (i=1; i<=c; i++) printf "  \033[38;2;124;179;66m+\033[0m %s\n", created[i] }
      if (u) { print "\n🔄 Resources to update:";  for (i=1; i<=u; i++) printf "  \033[38;2;140;175;191m~\033[0m %s\n", updated[i] }
      if (d) { print "\n❌ Resources to destroy:"; for (i=1; i<=d; i++) printf "  \033[38;2;244;67;54m-\033[0m %s\n", destroyed[i] }
    }'
}

# in a stack folder
tfpl() {
  tf plan "$@" | _tfsum
  return $pipestatus[1] # of the plan, not of the summary
}

alias tfin='tf init'
alias tfap='tf apply'
alias tfds='tf destroy'
alias tfrf='tf refresh'
alias tfvd='tf validate'
alias tfmt='tf fmt'
alias tfst='tf state'
alias tfstls='tf state list'

alias tmgn='terramate generate'
alias tmrn='terramate run'

# Terramate with the tf aliases:
#   tm run -t jellyfin tfap                  terramate run --tags jellyfin -- tofu apply
#   tm run -t media tfpl                     every tf alias and function works, and does the same as in a stack folder
#   tmpl media, tmap jellyfin, ...           the same, shorter: tm + the end of the tf name, then the tags
#   tm run -t radarr,bazarr -j 3 tfap -auto-approve
#   tm ls -t media                           the stacks, in the order they would run
#   tm gen                                   terramate generate
# Tags: a,b = either, a:b = both. -T leaves tags out, -j runs in parallel, -k goes on after an error, -r reverses the order.
# Everything else goes to terramate as it is. (Hides the script `tm` of fzf-zsh-plugin: `command tm`.)
tm() {
  emulate -L zsh
  local sub=$1 parallel=1 _tf_via=
  local -a opts
  (( $# )) && shift
  case $sub in
    run) ;;
    ls) opts=(--run-order) ;;
    gen) terramate generate "$@"; return ;;
    *) terramate $sub "$@"; return ;;
  esac

  while (( $# )); do
    case $1 in
      -t|-T|-j|-C|-B|--tags|--no-tags|--parallel|--chdir)
        (( $# > 1 )) || { print -ru2 -- "tm: $1 needs a value"; return 2 } ;;
    esac
    case $1 in
      -t|--tags) opts+=(--tags $2); shift 2 ;;
      -T|--no-tags) opts+=(--no-tags $2); shift 2 ;;
      -j|--parallel) parallel=$2; opts+=(--parallel $2); shift 2 ;;
      -j<->|--parallel=<->) parallel=${1##*[^0-9]}; opts+=(--parallel $parallel); shift ;;
      -C|-B|--chdir) opts+=($1 $2); shift 2 ;;
      -k) opts+=(--continue-on-error); shift ;;
      -r) opts+=(--reverse); shift ;;
      --) shift; break ;;
      -*) opts+=($1); shift ;; # other options with a value: --option=value
      *) break ;;
    esac
  done
  if [[ $sub == ls ]]; then terramate list $opts "$@"; return; fi
  (( $# )) || { print -ru2 -- "usage: tm run [-t TAGS] [-T TAGS] [-j N] [-k] [-r] tfpl|tfap|COMMAND [ARGS]"; return 2 }

  # a tf alias or function: run it as it is, its `tf` goes through _tmrun
  if [[ $1 == tf* ]] && (( $+aliases[$1] || $+functions[$1] )); then
    local -a cmd=(${(z)aliases[$1]:-$1}); shift
    _tf_via=_tmrun
    "${cmd[@]}" "$@"
  else
    _tmrun "$@"
  fi
}

_tmrun() { # uses $opts and $parallel of tm
  # in a parallel run every stack reads from the same keyboard, so a typed "yes" is split between them
  if (( parallel != 1 )) && [[ $1 == (tofu|terraform) && $2 == (apply|destroy) && -z ${(M)@:#-auto-approve*} ]]; then
    print -ru2 -- "tm: $2 can't ask you in a parallel run. Look at the plan first, then add -auto-approve, or leave out -j."
    return 2
  fi
  terramate run $opts -- "$@"
}

# tmpl TAGS [ARGS] = tm run -t TAGS tfpl [ARGS], and the same for every tf alias above: tmap, tmds, tmin, tmst, ...
() {
  local name
  for name in tfpl ${(k)aliases[(I)tf*]}; do
    functions[tm${name#tf}]="
      [[ -n \$1 && \$1 != -* ]] || { print -ru2 -- 'usage: tm${name#tf} TAGS [ARGS]   ($name in the stacks with these tags)'; return 2 }
      tm run -t \"\$1\" $name \"\${@:2}\""
    (( ! $+functions[compdef] )) || compdef _tm tm${name#tf}
  done
}

_tm() {
  if [[ $words[1] != tm ]] && (( CURRENT == 2 )) || [[ $words[CURRENT-1] == (-t|-T|--tags|--no-tags) ]]; then
    local -aU tags=($(command grep -rhoE --include=stack.tm.hcl --exclude-dir='.?*' '^ *tags *=.*' . 2>/dev/null | command grep -oE '"[^"]+"' | tr -d '"'))
    compset -P '*[,:]'
    compadd -qS , -- $tags
  elif [[ $words[1] == tm ]] && (( CURRENT == 2 )); then
    compadd run ls gen fmt list version
  elif [[ $words[2] == run ]]; then
    compadd tfpl ${(k)aliases[(I)tf*]}
  fi
}
(( ! $+functions[compdef] )) || compdef _tm tm

