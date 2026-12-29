# CLAUDE.md

This file provides guidance to Claude Code (claude.ai/code) when working with code in this repository.

## What this repo is

A Nix flake providing a single [home-manager](https://home-manager.dev) configuration (`homeConfigurations."mshnwq"`, `x86_64-linux`) for user `mshnwq`. `targets.genericLinux.enable = true` in `user.nix` means it's designed to also run on non-NixOS distros (standalone home-manager), not just NixOS.

This directory is `config/home-manager` inside a larger dotfiles repo whose parent is managed with GNU Stow (see `.stow-local-ignore`), but this directory is also a fully self-contained flake on its own.

## Architecture

### Entry point and lib extension

`flake.nix` builds `pkgs` with two overlay layers (in order): `pkgs/overlays.nix` (registers this repo's custom packages from `pkgs/*.nix`, e.g. `mermaid-ascii`, `niflveil`, `shyfox`, `guitar`) then `overlays/default.nix` (pulls in overlays from flake inputs like `nixgl` and the NUR tack pin, plus local package patches such as `overlays/lmms.nix`, `overlays/yt-dlp.nix`).

`self.lib` extends `nixpkgs.lib` via `lib/default.nix`, which adds `lib.importDir'` (`lib/import-dir.nix` — the auto-discovery helper described below, ported from `spikespaz/bird-nix-lib`, which is no longer an input) plus a custom `nixgl` lib helper (`lib/nixgl-wrapper.nix`). Everything else in `lib` is stock nixpkgs (e.g. `lib.trim`).

All flake inputs are threaded through as `inputs'` = the flake inputs plus the switches of `lib/switches.nix` (`useSops`, see Secrets) and the `hyprland` and `yazi` tack pins, and this augmented set — not the raw flake `inputs` — is what gets passed into `lib/default.nix`, `overlays/default.nix`, `pkgs/overlays.nix`, and ultimately `user.nix`.

### Auto-discovery via `lib.importDir'`

This repo avoids manually wiring up an import list per file. `lib.importDir' <dir> <selfFilename>` (`lib/import-dir.nix`) scans a directory, imports every `.nix` file/subdirectory except the one named `selfFilename` (to avoid self-import), and returns an attrset keyed by filename/dirname. A subdirectory with `default.nix` is imported as one value; one without is recursed into as a nested attrset (that is how `user.modules.which-key` and `user.pkgs.*` appear). Hidden entries and symlinks are skipped.

This is used at two levels:

1. **`user.nix`** calls `lib.importDir' ./. "user.nix"` to pick up top-level dirs, then does `user.programs args` to get at `programs/default.nix`'s exports.
2. **`programs/default.nix`** calls `lib.importDir' ./. "default.nix"` over the `programs/` dir, then `lib.mapAttrs` applies `args` (`{self, config, lib, pkgs, inputs, ...}`) to any exported value that is a function. The result is merged with a few home-manager modules defined inline in `programs/default.nix` itself (`default`, `vim`, `devenv`, `auto`, `git`, `daw`).

**Practical consequence:** to add a new managed program, drop a new `programs/<name>.nix` (or `programs/<name>/default.nix`) file — it is picked up automatically as `programs.<name>` with no registration elsewhere. It must still be referenced by name in `user.nix`'s `imports` list to actually be activated.

### Program module shapes

Files under `programs/` follow one of four shapes:

- **Plain attrset** — a ready-made home-manager module, e.g. `vim`, `git`, `daw`, `auto`, `devenv` (all defined directly inside `programs/default.nix`).
- **Function returning a single module** — `{config, lib, pkgs, inputs, ...}: {...}`, used directly as one `imports` entry, e.g. `programs/neovim/default.nix`, `programs/infra.nix`, `programs/mime.nix`.
- **Function returning a module that takes its options** — `{config, lib, ...}: settings: {...}`, called in `imports` as `(obsidian { nvim.enable = true; })`. Used by `zsh`, `tmux`, `yazi`, `hypr` and `obsidian`.
- **Function/attrset returning *nested variants*** — keyed by sub-name, referenced in `user.nix` as `programs.<name>.<variant>`. Example: `keyboard.vial` / `keyboard.kmonad` (`programs/keyboard.nix`).

Larger programs live in their own subdirectory (`neovim/`, `obsidian/`, `firefox/`, `tmux/`, `yazi/`) split into `default.nix` (the module home-manager sees) plus plain helper files it `import`s directly (e.g. `obsidian/plugins.nix`, `obsidian/hotkeys.nix`, `obsidian/snippets.nix`, `yazi/keymap.nix`, `yazi/settings.nix`, `tmux/config.nix`, `tmux/plugins.nix`). Only the subdirectory's `default.nix` is auto-discovered as a program; the sibling files are implementation detail, not separately registered.

### `modules/which-key.nix`

A standalone custom home-manager module (not under `programs/`, so not auto-discovered — it's imported explicitly in `user.nix`). It defines the `programs.which-key` option (a list of `{key, desc, cmd, submenu}` entries). The menu body is a store file; `~/.config/wlr-which-key/config.yaml` links to `~/.local/state/wal/targets/wlr/config.yaml`, which `wlr-which-key-render` writes as a 3-line colour header plus that body (from the `wlr` wal target, and on every switch keeping the current header). Individual program modules (e.g. `programs/nixpak/vesktop.nix`, `programs/obsidian/default.nix`) contribute their own launcher entries by setting `programs.which-key.entries` themselves; these get merged together (`lib.mkMerge`) rather than declared in one central place.

### Pywal theming: `wal.targets` (`modules/wal.nix`)

`local/bin/executer/wal.sh` (stowed) runs pywal and then applies the palette per app. The apps are declared in Nix: a module sets `wal.targets.<name> = { mode = auto|manual|off; files."<path under ~/.config>" = "<output in ~/.cache/wal>"; hook = "<bash>"; }` next to the app's config, usually behind its own `<ns>.wal.enable` toggle. `modules/wal.nix` (imported explicitly in `user.nix`) generates `~/.config/wal/targets.sh` (`_<name>` functions, `wal_files`, `auto+=`/`manual+=`; checked with `bash -n` + shellcheck at build time), which wal.sh sources.

- Each `files` path links to a per-target copy in `~/.local/state/wal/targets/<name>/`; wal.sh fills it from the run's palette right before the hook, which is what lets `wal.sh --theme <name> --wallpaper <img>` (one-off) and `--pin <img>` / `--unpin` theme one app without touching `~/.cache/wal`. With `mode = "off"` the path links straight to `~/.cache/wal`.
- Hooks run inside wal.sh, each as a background job whose output goes to `~/.local/state/wal/logs/<run>/<name>.log`: they can use `_relaunch`, `log`/`warn`/`error` (also reach the run's `run.log` through the event FIFO), `$colorN`, `$CFG_HOME` (the config dir), and must read palette files from `$WAL_CACHE`, never `~/.cache/wal`. `wal.targets.<name>.timeout` (default 120 s) bounds a hook; `_supervise` must be called plainly (via `_supervised`), never inside `if`/`||`, or bash turns the jobs' ERR traps off. Pinned tools that are only needed by a hook (Qt `rcc`, the cursor build tools) are referenced without closure context and fetched on first use with `nix-store --realise`.
- `~/.config/wal/hooks.d/<name>.sh`, when present, replaces the Nix hook (live, no switch).
- Modules also exported by the root flake (`zsh`, `tmux`, `yazi`) set their target under `lib.optionalAttrs (options ? wal)`; `flake.nix` passes `options` into `user.nix` for this.
- `listed` (default: `hook != ""`) hides a target from `wal.sh --get` / the Executer picker without stopping it. `hook` defaults to empty: a target can be files only (rofi, glow, gtt, k9s, mpv, zathura, alacritty, aerc read their theme on start). Still linked straight to `~/.cache/wal` (not reached by `--wallpaper`/`--pin`): serie, anki's theme JSON. Still written in wal.sh, archived (commented out of `auto`): `anki`, `claude`. Album covers are a wallpaper source (`local/bin/executer/album.sh`), not a target.
- Qt / KDE theming is `programs/qt.nix`: one target `desktop` (Papirus-Pywal icons, Kvantum, kdeglobals merge, gtk.css for GTK 3/4, then a portal restart; `wal.sh --theme desktop`); `qt6ct.conf` / `kvantum.kvconfig` are declarative. Only Dolphin's wrapper puts Kvantum and qt6ct on `QT_PLUGIN_PATH`; never set it globally (Fedora's Qt would load Nix plugins).

README §2.14 has the full table of targets and the recipe for theming a new app. `.claude/PYWAL.md` is the migration log; its §0 has the current pipeline, file layout and diagrams (`mermaid-ascii -x 3 -y 2` renders, mermaid source under each).

### Secrets (sops-nix)

`sops.age.keyFile` and `sops.defaultSopsFile` in `user.nix` switch between two pairs based on `inputs.useSops` (set in `lib/switches.nix` from `builtins.getEnv "ENABLE_SOPS" == "true"`):

- unset/false (default): `secrets/dummy.yaml`, encrypted with the `dummy` age key in `.sops.yaml` — safe placeholder values, lets the flake evaluate/build without the real key.
- `ENABLE_SOPS=true`: `secrets/primary.yaml`, encrypted with the `primary` age key — the real secrets, requires the actual age key file on disk.

**Add, change or remove entries only through `sops`** (`sops secrets/primary.yaml`, and the same key in `secrets/dummy.yaml`). Deleting lines in a plain editor breaks the file's MAC: the build still passes, but `sops-nix` fails at activation and the switch stops before installing packages. If it happened, re-seal it after checking that the diff holds only the change you meant (`sops rotate` cannot: it has no `--ignore-mac`): `sops -d --ignore-mac <file> | sops -e --filename-override <file> --input-type yaml --output-type yaml /dev/stdin > <file>.new && mv <file>.new <file>`, with `set -o pipefail` and `SOPS_AGE_KEY_FILE` set to that file's key.

Individual modules declare their own `sops.secrets.<name>` (e.g. `programs/hypr/default.nix` for keyboard layout config, `programs/keyboard.nix` for the kmonad device id, `programs/obsidian/default.nix` for the notebook-navigator config) and read them back via `config.sops.secrets.<name>.path`, generally guarding with `builtins.pathExists` for the dummy-secrets case where a file may not actually exist yet.

## Open work (`TASK.md`)

`TASK.md` lists open tasks in order, each with a permanent ID (`T1`, `T2`, …) and Why / Do / Check parts. When asked to "do T<n>", follow that entry and the rules at the top of the file, run its Check, then move it to the Done table with the date.
