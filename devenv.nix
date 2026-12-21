# devenv.nix
# Repo dev shell. `devenv shell` installs these git hooks (prek) into .git/hooks:
#   zwc                  keep config/zsh/**/*.zsh committed with its compiled .zwc
#   actionlint, yamlfmt  GitHub Actions workflows
# Run them by hand with `prek run` (staged files) or `prek run -a`.
# core.hooksPath must stay unset: devenv installs into `git rev-parse --git-path hooks`.
{ pkgs, lib, ... }:
let
  # Keep single blank lines between sections; yamlfmt's default deletes them.
  yamlfmtConf = pkgs.writeText "yamlfmt.yaml" ''
    formatter:
      type: basic
      retain_line_breaks_single: true
  '';

  # Reads the staged diff itself instead of taking file names from prek, so a deleted
  # .zsh also drops its .zwc. `zsh` and `git` come from PATH on purpose: a .zwc only
  # loads in the zsh version that compiled it, so it must be the login shell's zsh.
  zwcHook = pkgs.writeShellApplication {
    name = "zwc-hook";
    text = ''
      cd "$(git rev-parse --show-toplevel)"
      while IFS= read -r -d "" f; do
        if ! git cat-file -e ":$f" 2>/dev/null; then # deleted
          git rm -q -f --ignore-unmatch -- "$f.zwc"
          continue
        fi
        if ! git diff --quiet --no-ext-diff -- "$f"; then
          echo "zwc: $f has unstaged changes, stage or stash them first" >&2
          exit 1
        fi
        rm -f -- "$f.zwc"
        zsh -fc 'zcompile -R -- "$1.zwc" "$1"' _ "$f" || {
          echo "zwc: $f does not compile" >&2
          exit 1
        }
        git add -- "$f.zwc"
      done < <(git diff --cached --name-only -z --no-renames -- ':(glob)config/zsh/**/*.zsh')
    '';
  };
in
{
  git-hooks.hooks = {
    zwc = {
      enable = true;
      name = "zsh .zwc";
      entry = lib.getExe zwcHook;
      pass_filenames = false;
      always_run = true;
      stages = [ "pre-commit" ];
    };
    # YAML GitHub can't parse (a run with no jobs and no log), bad expressions, and
    # shellcheck findings in `run:` scripts.
    # actionlint.enable = true;
    # yamlfmt = {
    #   enable = true;
    #   files = "^\\.github/.*\\.ya?ml$";
    #   settings = {
    #     configPath = "${yamlfmtConf}";
    #     lint-only = false;
    #   };
    # };
  };

  # devenv runs this (`prek run -a`) before enterTest, which `devenv shell` also reaches:
  # it would format files and stage .zwc on every shell entry. Hooks run at commit only.
  tasks."devenv:git-hooks:run".before = lib.mkForce [ ];
}
