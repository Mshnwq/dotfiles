# CLAUDE.md

Dotfiles for a Hyprland desktop on Fedora Atomic (Bazzite / bootc). The OS image is immutable.
User-facing config is managed by two tools:

- **home-manager** (`config/home-manager/`, a standalone flake, not NixOS) generates packages and
  configs. Its own `CLAUDE.md` covers the flake architecture.
- **GNU Stow** symlinks `config/<name>/` into `~/.config/<name>/` and `local/<name>/` into
  `~/.local/<name>/` (`setup/stow.sh`). Edits there are live, with no switch needed.
  `config/sops` is copied, not stowed.

The repo path is read from `~/.config/dotdir`. Scripts must not hard-code it.

## Commands

- Build and activate: `setup/hm.sh`. It runs `home-manager switch --impure` with
  `ENABLE_SOPS=true` and `NIXPKGS_ALLOW_UNFREE=1`. `HM_PROFILE=minimal|full` and
  `ENABLE_SOPS=false` select the dummy secrets.
- Build without switching:
  `systemd-run --user --scope -p MemoryMax=6G -E NIXPKGS_ALLOW_UNFREE=1 -E ENABLE_SOPS=true home-manager build --impure --flake ~/Documents/.dotfiles/config/home-manager#mshnwq`
- Reload Hyprland after editing `config/hypr`: `hyprctl reload`.

## Hard rules

- **Build before switch, and don't switch uninvited.** Dry-runs miss build failures. Diff the
  new generation against the active one (`nix store diff-closures`) and change one thing at a
  time.
- **Cap full evaluations** with `systemd-run … MemoryMax`. On this 11 GiB machine an uncapped
  eval running next to another one froze the desktop. Check `pgrep -af opencode` first.
- **The flake is a git flake.** A new `.nix` file is invisible to it until it is tracked:
  `git add -N <file>`.
- **`flake.lock` is gitignored**, so unpinned inputs re-resolve on every switch. Pin anything
  that must not drift with an explicit `rev`.
- **Secrets:** every key added to `secrets/primary.yaml` must also be added to
  `secrets/dummy.yaml`, or dummy and minimal builds fail.
- Don't make the `hyprland`, `devenv` or `yazi` inputs follow nixpkgs. Keeping them unfollowed
  is what lets them download from cachix instead of compiling.
- Keep `targets.genericLinux.nixGL.packages = pkgs.nixgl // pkgs.nixgl.auto`.
- Bash scripts in `local/bin` follow `local/bin/style.md`.
- Git hooks are devenv `git-hooks.*` in the root `devenv.nix` (prek, installed into
  `.git/hooks` by `devenv shell`): `zwc` keeps `config/zsh/**/*.zsh` committed with its
  `.zwc`, actionlint + yamlfmt check `.github/`. Keep `core.hooksPath` unset: devenv installs
  into whatever it points to.
- Input-only packages (`config/home-manager/pkgs/packages.nix`: patched Hyprland, patched
  `yazi-unwrapped`) are built by `.github/workflows/packages.yml` and pulled from
  mshnwq.cachix.org. Never build them locally; `setup/hm.sh` refuses to switch while one is
  missing from the cache (`ALLOW_LOCAL_BUILD=1` overrides).
- `**/.claude/` is gitignored. Reports and the task list live in `config/home-manager/.claude/`.
