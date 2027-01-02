# programs/claude/workmux.nix
# workmux (workmux.dev): `workmux add <branch> -p "<task>"` makes a git
# worktree and a tmux window running an agent in it; `workmux merge` merges it
# back and cleans up.
# Enable with `(claude { workmux.enable = true; })` in user.nix.
#
# What it adds, everything `workmux setup` would otherwise write, declared at
# the paths workmux checks, so its first-run wizard finds nothing to install:
# - pkgs.workmux (pkgs/workmux.nix): `update` refused, status hooks tmux-only
# - ~/.config/workmux/config.yaml from claude.workmux.settings, plus the
#   dashboard theme from pywal (workmux-wal, below)
# - Claude: the workmux-status hooks (window icons: working / waiting / done)
#   and the bundled skills. Four are user-invoked only; `workmux` and
#   `coordinator` are model-invocable, so their descriptions load every session.
# - tmux keys: prefix+a dashboard, prefix+e sidebar, prefix+Tab last agent
{
  config,
  lib,
  pkgs,
  ...
}:
let
  cfg = config.claude.workmux;
  inherit (pkgs.workmux) repo;
  yaml = pkgs.formats.yaml { };
  base = yaml.generate "workmux-config.yaml" cfg.settings;

  # workmux has no include, so the config is not a store link: this writes
  # base (claude.workmux.settings) plus the `theme` that pywal rendered from
  # config/wal/templates/custom-workmux.yaml into ~/.config/workmux/config.yaml.
  # Runs from wal.sh as wal.targets.workmux, reading the theme from $WAL_CACHE
  # (so --wallpaper / --pin reach it), and on every switch with --keep, which
  # keeps the theme already in the file (a pinned one, or one `T` in the
  # dashboard saved) and only refreshes the base. Without any theme the file is
  # just the base. The next wal run replaces a dashboard-saved scheme.
  workmux-wal = pkgs.writeShellScriptBin "workmux-wal" ''
    set -euo pipefail
    PATH=${pkgs.coreutils}/bin:$PATH
    cfg="''${XDG_CONFIG_HOME:-$HOME/.config}/workmux/config.yaml"
    theme="''${WAL_CACHE:-''${XDG_CACHE_HOME:-$HOME/.cache}/wal}/custom-workmux.yaml"
    jaq=${lib.getExe pkgs.jaq}
    if [[ ''${1:-} == --keep && -s $cfg ]] && "$jaq" --from yaml -e '.theme' "$cfg" >/dev/null 2>&1; then
      theme=$cfg
    fi
    mkdir -p "$(dirname "$cfg")"
    tmp=$(mktemp "$cfg.wal.XXXXXX")
    trap 'rm -f "$tmp" "$tmp.json"' EXIT
    if [[ -s $theme ]]; then
      "$jaq" --from yaml -c . "$theme" > "$tmp.json"
      "$jaq" --from yaml --to yaml --slurpfile t "$tmp.json" '.theme = $t[0].theme' ${base} \
        | sed '/^\(---\|\.\.\.\)$/d' > "$tmp"
    else
      sed '/^\(%YAML.*\|---\)$/d' ${base} > "$tmp"
    fi
    chmod 644 "$tmp"
    mv -f "$tmp" "$cfg"
  '';

  skills = [
    "workmux"
    "merge"
    "rebase"
    "worktree"
    "coordinator"
    "open-pr"
  ];

  # the plugin's hooks, commands as upstream writes them: workmux compares
  # them verbatim to decide whether status tracking is installed
  claudeHooks = (lib.importJSON "${repo}/.claude-plugin/plugin.json").hooks;
in
{
  options.claude.workmux = {
    enable = lib.mkEnableOption "workmux: git worktrees + tmux windows for parallel agents";
    settings = lib.mkOption {
      inherit (yaml) type;
      default = { };
      description = "~/.config/workmux/config.yaml. See workmux.dev/guide/configuration.";
    };
  };

  config = lib.mkIf cfg.enable {
    home.packages = [
      pkgs.workmux
      workmux-wal
    ];

    # After linkGeneration, so the old read-only link is gone before this
    # writes the real file.
    home.activation.workmuxWal = lib.hm.dag.entryAfter [ "linkGeneration" ] ''
      run ${lib.getExe workmux-wal} --keep
    '';

    wal.targets.workmux = {
      mode = lib.mkDefault "auto";
      hook = lib.mkDefault ''WAL_CACHE="$WAL_CACHE" ${lib.getExe workmux-wal}'';
    };

    claude.workmux.settings = {
      nerdfont = lib.mkDefault true; # also skips the first-run nerdfont prompt
      auto_update_check = false; # the store copy can't update itself
      agent = lib.mkDefault "claude";
      # new branches start from main whichever branch is checked out;
      # `workmux merge` rebases first, so main only fast-forwards
      base_branch = lib.mkDefault "auto";
      merge_strategy = lib.mkDefault "rebase";
    };

    # Lists concatenate with the rtk hook (mutableSettings merges
    # them into the writable settings.json).
    programs.claude-code.settings.hooks = claudeHooks;

    programs.claude-code.skills = lib.genAttrs skills (s: "${repo}/skills/${s}");

    # Popup dashboard and sidebar (README "tmux keybindings"); prefix is
    # C-Space. `a` was display-panes, dropped in programs/tmux/config.nix.
    programs.tmux.extraConfig = lib.mkAfter ''
      #: workmux: dashboard
      bind a display-popup -h 30 -w 100 -E "workmux dashboard"
      #: workmux: sidebar
      bind e run-shell "workmux sidebar"
      #: workmux: jump to the last agent
      bind Tab run-shell "workmux last-agent"
    '';
  };
}
