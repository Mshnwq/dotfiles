# programs/zsh/config.nix
{
  config,
  pkgs,
  lib,
  ...
}:
# https://nix-community.github.io/home-manager/options.xhtml#opt-programs.zsh.initContent
let
  # PERF step 07: p10k finds its internals via ${(%):-%x}:A:h, and :A resolves
  # symlinks -- so with the old ~/.cache/p10k copy (store symlinks) it still
  # sourced internal/p10k.zsh (347 KB) from the store, where no .zwc exists; the
  # cache's .zwc files were never used. Compile at build time instead: Nix gives
  # source and .zwc the same mtime, and zsh uses a .zwc that is not older than
  # its source (verified). The file list is exactly what p10k itself compiles
  # when its root dir is writable. Full tree, so `p10k configure` still works.
  p10kCompiled =
    pkgs.runCommand "powerlevel10k-zcompiled-${pkgs.zsh-powerlevel10k.version}"
      {
        nativeBuildInputs = [ pkgs.zsh ];
      }
      ''
        cp -rL ${pkgs.zsh-powerlevel10k}/share/zsh/themes/powerlevel10k $out
        chmod -R u+w $out
        cd $out
        for f in powerlevel9k.zsh-theme powerlevel10k.zsh-theme \
                 internal/{p10k,icons,configure,worker,parser}.zsh \
                 gitstatus/gitstatus.plugin.zsh gitstatus/install; do
          zsh -fc "zcompile -R -- $f.zwc $f"
        done
      '';
  zshConfigDebug = lib.mkBefore ''
    # https://kev.inburke.com/kevin/profiling-zsh-startup-time/
    # https://esham.io/2018/02/zsh-profiling
    if [[ $ZPROF == true ]]; then
      zmodload zsh/zprof
    fi
    if [[ $ZDEBUG == true ]]; then
      zmodload zsh/datetime
      setopt PROMPT_SUBST
      PS4='+$EPOCHREALTIME %N:%i> '
      exec 3>&2 2>$ZDOTDIR/zdebug
      setopt XTRACE
    fi
  '';
  # https://github.com/romkatv/zsh-bench?tab=readme-ov-file#instant-prompt
  # PERF step 03: by default zsh-autosuggestions re-wraps EVERY zle widget on
  # every prompt (~18 ms of command_lag). With manual rebind it binds once, at
  # the first prompt. Safe here: every custom widget (zle -N ...) is defined in
  # .zshrc, i.e. before that first prompt. If a widget is ever created later at
  # runtime, call `_zsh_autosuggest_bind_widgets` after creating it.
  # Must be set before the plugin is sourced (plugins load at order ~600-900).
  zshConfigAutosuggest = lib.mkOrder 540 ''
    typeset -g ZSH_AUTOSUGGEST_MANUAL_REBIND=1
  '';
  zshConfigBefore = lib.mkOrder 550 ''
    if [[ -r "${config.xdg.cacheHome}/p10k-instant-prompt-''${(%):-%n}.zsh" ]]; then
      source "${config.xdg.cacheHome}/p10k-instant-prompt-''${(%):-%n}.zsh"
    fi
  '';
  zshConfigAfter = lib.mkAfter ''
    export HISTORY_IGNORE="(ls|cd|pwd|exit|sudo reboot|history|cd -|cd ..)"
    # PERF step 05: was `$(echo "$PATH" | tr | grep -v linuxbrew | paste -sd:)`,
    # 4 processes per shell. Same result (verified incl. empty components).
    path=("''${(@)path:#*linuxbrew*}")

    for file in "$HOME/.config/zsh/source"/**/*.zsh(N); do
      source "$file"
    done

    source ${p10kCompiled}/powerlevel10k.zsh-theme
    source $ZDOTDIR/.p10k.zsh
    # fzf colours: the wal.targets.p10k copy when present, else the global wal render.
    for f in $ZDOTDIR/fzf-pywal.sh ${config.xdg.cacheHome}/wal/custom-fzf.sh; do
      [[ -r $f ]] && { source $f; break; }
    done
    unset f

    # pywal: when wal.sh refreshes the prompt colours (wal.targets.p10k), re-source
    # them and the fzf colours before the next prompt. One builtin stat per prompt;
    # nothing is typed into terminals. Runs before p10k's own precmd.
    zmodload -F zsh/stat b:zstat
    typeset -gi _wal_colours_mtime=0
    function _wal_colours_refresh {
      local -a m
      zstat -A m +mtime -- $ZDOTDIR/p10k-pywal.zsh 2>/dev/null || return 0
      (( m[1] == _wal_colours_mtime )) && return 0
      if (( _wal_colours_mtime )); then
        [[ -r $ZDOTDIR/fzf-pywal.sh ]] && source $ZDOTDIR/fzf-pywal.sh
        source $ZDOTDIR/.p10k.zsh
      fi
      _wal_colours_mtime=$m[1]
    }
    precmd_functions=(_wal_colours_refresh $precmd_functions)

    # Replicates what /etc/zshrc gave non-login shells (skipped via NO_GLOBAL_RCS,
    # see default.nix). Verified by diffing exports/aliases/functions/bindkeys
    # with and without it: no exported env differed, only these.
    if [[ ! -o login ]]; then
      export GPG_TTY=$TTY                  # gnupg2.sh used $(tty): same value, no fork
      alias egrep='grep -E --color=auto' fgrep='grep -F --color=auto'
      alias zgrep='zgrep --color=auto' zegrep='zegrep --color=auto' zfgrep='zfgrep --color=auto'
      alias xzgrep='xzgrep --color=auto' xzegrep='xzegrep --color=auto' xzfgrep='xzfgrep --color=auto'
      alias l.='ls -d .* --color=auto'
      [[ -r /etc/profile.d/gawk.sh ]] && emulate ksh -c '. /etc/profile.d/gawk.sh'  # gawkpath_* helpers
      # deliberately NOT replicated: alias which='alias | /usr/bin/which ...' (a
      # bash-ism that shadows zsh's own, better, `which` builtin)
    fi

    # Keybindings
    #: Space, expanding !history
    bindkey ' ' magic-space   # was set by /etc/zshrc
    bindkey '^A' beginning-of-line
    bindkey -r '^E'
    bindkey -r '^S'
    bindkey '^S' end-of-line

    # ZLE functions
    function zle_eval { echo -en "\e[2K\r"; eval "$@"; zle redisplay }
    function zle_refresh_p10k { zle_eval "_wal_colours_mtime=-1; _wal_colours_refresh; clear" }
    function zle_get_cwd { zle_eval "pwd | wl-copy" }
    function zle_wl_copy { echo -n "$BUFFER" | wl-copy; }
    function zle_append_wl_copy { BUFFER="$BUFFER | wl-copy"; zle end-of-line }
    function zle_append_stdout { BUFFER="$BUFFER 2>&1"; zle end-of-line }

    #: Clear and reload the prompt colours
    zle -N zle_refresh_p10k; bindkey "^E" zle_refresh_p10k
    #: Copy the current directory
    zle -N zle_get_cwd; bindkey "^P" zle_get_cwd
    #: Copy the command line
    zle -N zle_wl_copy; bindkey "^Y" zle_wl_copy
    #: Append | wl-copy
    zle -N zle_append_wl_copy; bindkey '^\' zle_append_wl_copy
    #: Append 2>&1
    zle -N zle_append_stdout; bindkey '^]' zle_append_stdout
    autoload -Uz edit-command-line
    #: Edit the command line in the editor
    zle -N edit-command-line; bindkey '^_' edit-command-line

    # Plugins & Optionals
    ${lib.optionalString (config.zsh.pluginSettings.history-substring-search.enable or false) ''
      #: Previous command containing what is typed
      bindkey '^[[A' history-substring-search-up
      #: Next command containing what is typed
      bindkey '^[[B' history-substring-search-down
    ''}
    ${lib.optionalString (config.zsh.pluginSettings.fzf.enable or false) ''
      zstyle ':fzf-tab:*' use-fzf-default-opts yes
      zstyle ':fzf-tab:*' switch-group '<' '>'
      #: fzf: search the history
      bindkey '^R' fzf-history-widget
    ''}
    ${lib.optionalString (config.zsh.devenv.enable) ''
      # Devenv hook >=v2.1
      export DEVENV_STATUS_LINE=false # fork
      # PERF step 02a: `devenv hook zsh` prints a script baked into the binary at
      # build time, so cache it keyed on the binary's resolved store path instead
      # of forking devenv (~30 ms) on every shell start. Regenerates automatically
      # when devenv is upgraded (store path changes).
      () {
        local dv=''${commands[devenv]:A}
        [[ -n $dv ]] || return
        local cache=${config.xdg.cacheHome}/zsh/devenv-hook.zsh
        if [[ ! -r $cache || ! -r $cache.key || "$(<$cache.key)" != "$dv" ]]; then
          mkdir -p ''${cache:h}
          command devenv hook zsh >| $cache && print -r -- $dv >| $cache.key
        fi
        source $cache
      }
      if (( ''${+functions[_devenv_hook]} )); then
        # Silence only the "<dir> is not allowed. Run 'devenv allow'" nag, and only
        # for the hook's own trust probe. (The previous wrapper redirected stderr of
        # the WHOLE hook -- including the interactive `devenv shell` it spawns --
        # into a temp file, and ran grep + rm on every single prompt.)
        devenv() {
          if [[ $1 == hook-should-activate ]]; then
            local err rc
            { err=$(command devenv "$@" 2>&1 >&3 3>&-) } 3>&1
            rc=$?
            local -a lines=("''${(@f)err}")
            lines=(''${lines:#*(is not allowed|devenv allow)*})
            (( ''${#lines} )) && print -ru2 -- "''${(@F)lines}"
            return $rc
          fi
          # HISTFILE: `devenv shell` goes through an interactive bash, which saves its own lines to
          # ~/.bash_history before exec'ing zsh
          # --no-reload: with auto-reload devenv re-draws the shell through its own terminal emulator, which
          # drops kitty graphics (serie, yazi previews): cachix/devenv#3130
          [[ $1 == shell ]] && set -- shell --no-reload "''${@:2}"
          HISTFILE=/dev/null command devenv --nix-option always-allow-substitutes false "$@"
        }
        # PERF step 02b: devenv only treats a directory as a project when it or an
        # ancestor contains devenv.yaml (verified against devenv 2.1.2: devenv.nix,
        # devenv.lock, .devenv/, flake.nix, .envrc alone are NOT projects). Outside
        # a project, skip `devenv hook-should-activate` (~35 ms per cd) and record
        # exactly the state the hook itself records for "no project".
        functions[_devenv_hook_orig]=$functions[_devenv_hook]
        _devenv_hook() {
          local rc=$?
          if [[ $_DEVENV_HOOK_PWD != $PWD && -z ''${_DEVENV_HOOK_DIR:-} ]]; then
            local d=$PWD
            until [[ -e $d/devenv.yaml ]]; do
              if [[ $d == / ]]; then
                _DEVENV_HOOK_PWD=$PWD; _DEVENV_HOOK_UNTRUSTED=""
                return $rc
              fi
              d=''${d:h}
            done
          fi
          () { return $1 } $rc
          _devenv_hook_orig
        }
      fi
      # in a devenv shell HISTFILE comes in exported (above); keep it out of child shells
      typeset +x HISTFILE
      # devenv: also switch between a project and one inside it (Infrastructure: root > 3.Cluster > an app).
      # Without this the hook does nothing while a devenv shell is active. Goes after the other devenv lines.
      if (( ''${+functions[_devenv_hook]} )); then
        functions[_devenv_hook_single]=$functions[_devenv_hook]
        _devenv_hook() {
          local rc=$? d=$PWD before
          # a shell that the hook itself started, and this folder belongs to a deeper project: leave it, the outer shell follows
          if (( ''${+functions[__devenv_exit_on_cd_out]} )) && [[ -n $DEVENV_ROOT && $PWD == $DEVENV_ROOT/* ]]; then
            until [[ $d == $DEVENV_ROOT || -e $d/devenv.yaml ]]; do d=''${d:h}; done
            if [[ $d != $DEVENV_ROOT ]]; then
              print -rn -- $PWD > $DEVENV_ROOT/.devenv/exit-dir
              exit $rc
            fi
          fi
          # the inner shell ended in another folder: start that one's shell now, not at the next prompt
          while [[ $before != $PWD ]]; do
            before=$PWD
            () { return $1 } $rc
            _devenv_hook_single
          done
        }
      fi
    ''}
    ${lib.optionalString (config.zsh.debug.enable) ''
      _zprof() {
        cd $ZDOTDIR && rm ./zprof
        ZPROF=true /bin/zsh -i --login -c exit && cat zprof | less
      }
      if [[ $ZPROF == true ]]; then
        zprof > $ZDOTDIR/zprof
      fi
      _zdebug() {
        cd $ZDOTDIR && rm ./zdebug
        ZDEBUG=true /bin/zsh -i --login -c exit && \
        grep -F .zshrc: zdebug | awk -f .zdebug.awk | sort -nr | less
      }
      if [[ $ZDEBUG == true ]]; then
        unsetopt XTRACE
        exec 2>&3 3>&-
      fi
    ''}
  '';
in
{
  config = lib.mkMerge [
    (lib.mkIf (config.zsh.debug.enable) zshConfigDebug)
    (lib.mkIf (config.zsh.pluginSettings.autosuggestions.enable or false
    ) zshConfigAutosuggest)
    zshConfigBefore
    zshConfigAfter
  ];
}
