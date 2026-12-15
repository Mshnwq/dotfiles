# home-manager

This Nix flake builds this machine's user environment. That covers the packages, the generated
dotfiles (`.zshrc`, `mpv.conf`, `hyprland.lua`, `mimeapps.list` and others), and activation
hooks for things Nix can't own: Flatpak apps, pywal themes, fonts and Obsidian vaults. It's
**standalone home-manager on Fedora Atomic** (`targets.genericLinux`), not NixOS.

The [top-level README](../../README.md) covers installing on a new machine and day-to-day use.
This file explains how the flake works.

## Contents

1. [Quick reference](#1-quick-reference)
2. [How the flake works](#2-how-the-flake-works)
   1. [The big picture](#21-the-big-picture)
   2. [`inputs'`: flake inputs plus three switches](#22-inputs-flake-inputs-plus-three-switches)
   3. [Which nixpkgs each input builds against](#23-which-nixpkgs-each-input-builds-against)
   4. [`lib`](#24-lib)
   5. [`pkgs`: the overlay stack](#25-pkgs-the-overlay-stack)
   6. [How modules are found](#26-how-modules-are-found)
   7. [Module shapes and where their arguments come from](#27-module-shapes-and-where-their-arguments-come-from)
   8. [Profiles](#28-profiles)
   9. [Secrets](#29-secrets)
   10. [What evaluation reads from outside the flake](#210-what-evaluation-reads-from-outside-the-flake)
   11. [What a switch does](#211-what-a-switch-does)
   12. [Activation order](#212-activation-order)
   13. [Options shared between modules](#213-options-shared-between-modules)
   14. [Pywal themes: `wal.targets`](#214-pywal-themes-waltargets)
3. [Checking a change before switching](#3-checking-a-change-before-switching)
4. [Recipes](#4-recipes)
5. [Gotchas](#5-gotchas)
6. [Layout](#6-layout)
7. [Further reading](#7-further-reading)

---

## 1. Quick reference

| task | command |
|---|---|
| build and activate | `setup/hm.sh` (in the dotfiles root) |
| dry-run the activation | `setup/hm.sh -n` (builds, then prints what each step would do) |
| build only and diff against the live generation | see [§3](#3-checking-a-change-before-switching) |
| update Obsidian plugins | `programs/obsidian/update-plugins.py`, see [`OBSIDIAN.md`](OBSIDIAN.md) |
| roll back | `home-manager switch --rollback` |
| list generations | `home-manager generations` |

The flake reads three environment variables. **The flake's defaults and `hm.sh`'s defaults are
not the same:**

| variable | if unset | `hm.sh` sets | effect |
|---|---|---|---|
| `HM_PROFILE` | `full` | `full` | `minimal` or `full` module set ([§2.8](#28-profiles)) |
| `ENABLE_SOPS` | `false` | `true` | real secrets or the dummy set ([§2.9](#29-secrets)) |
| `ENABLE_NVIDIA` | `false` | `false` | adds the nixGL NVIDIA/PRIME wrappers and `nvidia-smi` |
| `NIXPKGS_ALLOW_UNFREE` | unfree refused | `1` | allows unfree packages. The only allow-list in the config (`infra.nix`) covers `veracrypt` and nothing else |

> [!WARNING]
> A bare `home-manager switch --impure` skips `hm.sh`'s defaults. Without `ENABLE_SOPS=true` it
> activates the **dummy** secrets, so files such as `~/.ssh/github` get placeholder contents.
> Use `hm.sh`, or set the variables yourself.

---

## 2. How the flake works

### 2.1 The big picture

`flake.nix` does three things. It extends the flake inputs with three switches read from the
environment, builds `lib` and `pkgs`, and passes all of it to `user.nix`, which picks the
modules. home-manager evaluates the modules and builds them into one store path, the
*generation*. Its `activate` script then updates `~`.

```mermaid
flowchart TD
  env["environment<br/>HM_PROFILE · ENABLE_SOPS · ENABLE_NVIDIA"]
  inputs["flake inputs<br/>nixpkgs, home-manager, hyprland, …"]
  inputs --> ip["inputs'<br/>inputs + hmProfile, useSops, hasNvidia"]
  env --> ip
  ip --> libd["lib/default.nix"] --> lib["self.lib<br/>nixpkgs.lib + importDir' + nixgl"]
  ip --> ovl["pkgs/overlays.nix<br/>overlays/default.nix"] --> pkgs["pkgs"]
  lib --> user["user.nix<br/>picks the modules for the profile"]
  pkgs --> user
  ip --> user
  user --> hmc["homeConfigurations.mshnwq<br/>home-manager.lib.homeManagerConfiguration"]
  pkgs --> hmc
  hmc --> gen["activationPackage<br/>/nix/store/…-home-manager-generation"]
  gen -->|"home-manager switch runs its activate script"| home["~<br/>profile, dotfile symlinks, hooks"]
```

The flake's outputs:

| output | what it is |
|---|---|
| `homeConfigurations."mshnwq"` | the configuration that `hm.sh` switches to |
| `lib` | `nixpkgs.lib` plus this repo's `lib/` ([§2.4](#24-lib)) |
| `home-manager.sharedModules` | lists sops-nix. Nothing reads it, because `user.nix` imports sops-nix itself |

`flake.nix` passes `user.nix` five arguments: `self`, `config`, `lib` (= `self.lib`), `pkgs`
and `inputs` (= `inputs'`). It also sets `extraSpecialArgs = { inherit inputs'; }`, so every
module that home-manager calls itself can ask for `inputs'` ([§2.7](#27-module-shapes-and-where-their-arguments-come-from)).

### 2.2 `inputs'`: flake inputs plus three switches

```nix
inputs' = inputs // {
  useSops   = builtins.getEnv "ENABLE_SOPS" == "true";
  hasNvidia = builtins.getEnv "ENABLE_NVIDIA" == "true";
  hmProfile = /* HM_PROFILE, default "full", anything else but "minimal" throws */;
};
```

Every file in this repo receives `inputs'` under the name **`inputs`**. So in a module,
`inputs.hyprland` is a flake input and `inputs.hmProfile` is a switch. `builtins.getEnv` returns
`""` in pure evaluation, so the switches need `--impure` (the other reasons are in
[§2.10](#210-what-evaluation-reads-from-outside-the-flake)).

`hasNvidia` is an explicit opt-in. It used to be detected from `/etc/bazzite/image_name`, but
that file survives a `bootc switch` to an image without the driver. The detection then
installed NVIDIA wrappers that couldn't work, and Hyprland failed to start.

### 2.3 Which nixpkgs each input builds against

Whether an input `follows` our nixpkgs decides whether it can be downloaded or has to be
compiled. Inputs with their own binary cache only get cache hits if they keep the nixpkgs they
were built against.

```mermaid
flowchart LR
  U["nixpkgs = nixpkgs-unstable<br/>nixos-unstable"]
  S["nixpkgs-stable<br/>nixos-26.11"]
  O["nixpkgs-old<br/>nixos-25.11 (unused)"]

  subgraph follows["follow our nixpkgs"]
    hm["home-manager"]
    nur["nur"]
    nixgl["nixgl"]
    n4n["nix4nvchad"]
  end
  U --> follows
  U --> main["pkgs: almost everything"]
  S --> st["kubectl (infra.nix)<br/>hadolint (neovim)"]

  subgraph own["bring their own nixpkgs"]
    hy["hyprland v0.57.2<br/>hyprland.cachix.org"]
    dv["devenv v2.3.1<br/>devenv.cachix.org"]
    yz["yazi v26.9.1<br/>yazi.cachix.org"]
    sn["sops-nix"]
    fa["firefox-addons"]
    cd["claude-desktop<br/>(only in comments)"]
  end
```

**Don't add `inputs.nixpkgs.follows` to hyprland, devenv or yazi.** For devenv that was
measured: following ours compiled 933 derivations, while its own nixpkgs needed no builds and
a 98 MiB download. The price is a few extra nixpkgs copies on disk (see `MODULE.md`).

The binary caches are declared in `flake.nix`'s `nixConfig`.

### 2.4 `lib`

`self.lib` is `nixpkgs.lib.extend`ed with the overlays in `lib/default.nix`. Everything is
stock nixpkgs `lib` except two additions:

| name | file | what it does |
|---|---|---|
| `lib.importDir' dir self` | `lib/import-dir.nix` | turns a directory into an attrset of imported `.nix` files ([§2.6](#26-how-modules-are-found)). Ported from `spikespaz/bird-nix-lib`, which is no longer an input |
| `lib.nixgl.mkNixGLWrapper { name, command, … }` | `lib/nixgl-wrapper.nix` | a module that writes `~/.local/bin/<name>`, a script that `exec`s the command under nixGL. Used for `Firefox`, `Mpv` and `Qemu` |

This `lib` has **no `lib.hm`**. That lives in home-manager's own `lib`, which modules called
through `programs/default.nix` never see ([§2.7](#27-module-shapes-and-where-their-arguments-come-from)).

nixGL is wired in two ways. `user.nix` sets up home-manager's `targets.genericLinux.nixGL`
(Mesa by default, plus PRIME offload when `ENABLE_NVIDIA=true`), and `hypr.nix` uses its
`config.lib.nixGL.wrap`. The capitalised launchers come from `lib.nixgl.mkNixGLWrapper`.

### 2.5 `pkgs`: the overlay stack

`flake.nix` imports `nixpkgs` (unstable) with these overlays, applied bottom to top. Each
overlay sees the results of the ones below it.

```mermaid
flowchart BT
  base["nixpkgs (nixos-unstable)"]
  base --> o1["pkgs/overlays.nix<br/>this repo's packages: shyfox, niflveil, mermaid-ascii,<br/>guitar, fff-mcp, guitarpro,<br/>wal-telegram"]
  o1 --> o2["inputs.nixgl.overlay<br/>adds pkgs.nixgl"]
  o2 --> o3["inputs.nur.overlays.default<br/>adds pkgs.nur (Firefox add-ons)"]
  o3 --> o4["overlays/lmms.nix"]
  o4 --> o5["overlays/yt-dlp.nix"]
  o5 --> final["pkgs<br/>what every module gets"]
```

- **New package:** `pkgs/<name>.nix` plus a `callPackage` line in `pkgs/overlays.nix`.
- **Patch an existing package:** an `overlays/<name>.nix` (`final: prev: { … }`) listed in
  `overlays/default.nix`.
- `guitarpro` needs the `erosanix` input, which is commented out. It only evaluates if
  something uses it (the disabled `wine` module).
- home-manager imports nixpkgs a second time, with the same five overlays plus any
  `nixpkgs.config` that a module sets, and modules get that copy as `pkgs`. So `nixpkgs.config`
  in a module does apply: `programs/infra.nix`'s `allowUnfreePredicate` lets `veracrypt`
  through. Every other unfree package needs `NIXPKGS_ALLOW_UNFREE=1`.

### 2.6 How modules are found

No registration list exists. `lib.importDir'` turns a directory into an attrset, and
`user.nix` picks names out of it.

```mermaid
flowchart LR
  subgraph disk["programs/ on disk"]
    a["hypr.nix"]
    b["mpv/default.nix<br/>+ scripts.nix, ondemand.lua"]
    c["keyboard.nix"]
    d["email/default.nix"]
    e["default.nix<br/>inline: default, vim, git, …"]
  end
  a & b & c & d -->|"lib.importDir' ./. &quot;default.nix&quot;"| raw["{ hypr = fn; mpv = fn;<br/>keyboard = fn; email = {…}; … }"]
  raw -->|"mapAttrs: call each function<br/>with user.nix's args"| progs["programs<br/>attrset of modules"]
  e -->|"merged in with //"| progs
  progs --> pick["user.nix<br/>minimalModules ++ fullModules"]
  pick --> imports["imports<br/>+ sops-nix + modules/which-key.nix"]
  imports --> hm["home-manager module system"]
```

The steps in order:

1. `user.nix` runs `lib.importDir' ./. "user.nix"` on the flake root and uses only
   `.programs` from it. Evaluation is lazy, so `flake.nix`, `pkgs/` and the rest are never
   imported this way.
2. `programs/default.nix` runs `lib.importDir' ./. "default.nix"` on `programs/`, calls every
   **top-level function** with `user.nix`'s arguments, and merges in the small modules defined
   inline (`default`, `vim`, `devenv`, `auto`, `git`, `zapzap`, `daw`).
3. `user.nix` lists the ones to use. A module that exists but isn't listed does nothing.

How `importDir'` maps the filesystem:

| on disk | becomes |
|---|---|
| `foo.nix` | `foo = import ./foo.nix` |
| `foo/default.nix` | `foo = import ./foo`. Its siblings (`scripts.nix`, `plugins.nix`, …) are helpers that `default.nix` imports itself |
| `foo/` with `.nix` files but no `default.nix` | `foo = { … }`, recursed |
| hidden entries (`.claude/`), symlinks, non-`.nix` files, the excluded name | skipped |

### 2.7 Module shapes and where their arguments come from

A module reaches home-manager by one of two paths, and the path decides which arguments it
gets:

```mermaid
flowchart TD
  ua["user.nix's args<br/>self · config · lib = self.lib · pkgs · inputs = inputs'"]
  ua -->|"programs/default.nix calls<br/>each top-level function"| p1["programs/hypr.nix, mpv/, flatpak.nix, zsh/, …<br/>lib has NO lib.hm<br/>only those five names exist"]
  hmargs["home-manager's module args<br/>config · lib (with lib.hm) · pkgs · options · inputs'"]
  hmargs -->|"home-manager calls the function itself"| p2["modules/which-key.nix<br/>email.aerc, email.thunderbird<br/>discord.stable, discord.canary<br/>sops-nix, nix4nvchad"]
```

| shape | example | how `user.nix` names it | called by |
|---|---|---|---|
| function returning a module | `hypr.nix`, `mpv/default.nix`, `flatpak.nix` | `hypr` | `programs/default.nix` |
| function returning variants | `keyboard.nix` → `{ vial; kmonad; }` | `keyboard.vial` | `programs/default.nix` |
| attrset of module functions | `email/default.nix`, `discord.nix` | `email.aerc` | home-manager |
| plain attrset | the inline ones in `programs/default.nix` | `git` | (nothing to call) |
| path | `./modules/which-key.nix` | listed directly in `imports` | home-manager |

What this means when you write a module:

- In a module called by `programs/default.nix`, `lib.hm` doesn't exist. For activation hooks
  use `config.lib.dag.entryAfter`, or the `inputs.home-manager.lib.hm.dag.entryAfter` that the
  older modules use.
- Such a module can only ask for `self`, `config`, `lib`, `pkgs` and `inputs`. Asking for
  `options` or `modulesPath` fails with a missing-argument error.
- A module that home-manager calls gets `inputs'`, **not** `inputs`.

### 2.8 Profiles

```mermaid
flowchart LR
  p{"HM_PROFILE"} -->|"minimal"| a["minimalModules"]
  p -->|"full (default)"| b["minimalModules ++ fullModules"]
  a --> c["+ sops-nix<br/>+ modules/which-key.nix"]
  b --> c
```

| profile | modules |
|---|---|
| `minimal` | `default` `pywal` `qt` `greetd` `hypr` `mime` `vim` `git` `zsh` `tmux` `yazi`: a working Hyprland and terminal desktop |
| `full` | adds `mpv` `daw` `news` `pass` `auto` `anki` `music` `infra` `zapzap` `claude` `neovim` `devenv` `firefox` `flatpak` `obsidian` |
| disabled (commented out in `user.nix`) | `virt` `wine` `email.aerc` `email.thunderbird` `keyboard.vial` `keyboard.kmonad` `discord.stable` |

`pywal` is not optional: it runs the first pywal render, which every themed file starts from
([§2.14](#214-pywal-themes-waltargets)). The
`{ nvim.enable; syncthing.enable; which-key.enable; }` block has to stay next to `obsidian`,
because `programs/obsidian/default.nix` is what declares those options.

`ujust install-home-manager` (on the image) runs the first switch with `minimal` and dummy
secrets. Once the age key is in place, `hm.sh` with its defaults moves the machine to `full`.

### 2.9 Secrets

```mermaid
flowchart LR
  es{"ENABLE_SOPS"}
  es -->|"true"| pr["secrets/primary.yaml<br/>key ~/.config/sops/age/keys.txt"]
  es -->|"unset or false"| du["secrets/dummy.yaml<br/>key ~/.config/sops/age/dummy.txt"]
  pr --> sn["sops-nix activation step<br/>decrypts every sops.secrets.&lt;name&gt;"]
  du --> sn
  sn --> files["files at each secret's path<br/>~/.ssh/*, ~/.config/mounts.conf, …"]
  files -.->|"read again at the NEXT evaluation"| mods["firefox, music, hypr, tmux<br/>pathExists + readFile"]
```

- `.sops.yaml` has two recipients: `primary` (the real key) encrypts `primary.yaml`, and
  `dummy` (committed) encrypts `dummy.yaml`. The dummy pair lets the flake evaluate and build
  on any machine.
- `user.nix` declares the SSH keys and `mounts.conf`. Every other module declares its own
  `sops.secrets.<name>`.
- **Every key in `primary.yaml` needs a matching key in `dummy.yaml`**, or dummy builds fail.
- Some modules `builtins.readFile` a *decrypted* secret during evaluation, guarded by
  `pathExists`. See the next section for what that implies.

### 2.10 What evaluation reads from outside the flake

`--impure` is needed for more than the environment variables. Several modules read files from
`~` while Nix is **evaluating**:

| read | by | if the file is missing |
|---|---|---|
| `HM_PROFILE`, `ENABLE_SOPS`, `ENABLE_NVIDIA` | `flake.nix` | defaults ([§1](#1-quick-reference)) |
| decrypted secrets (`browser-pinned`, `lastfm-key`, `discogs-key`, `keyboard-conf`, `tmuxp`) | firefox, music, hypr, tmux | placeholder values |
| Obsidian plugin settings | `programs/obsidian/plugins.nix` | defaults |

This has two consequences:

1. **These values are always one switch behind.** On a new machine the first switch uses the
   fallbacks, because sops-nix hasn't decrypted anything yet, and a second switch picks up the
   real values. (Pywal colours are no longer read this way: `wal.sh` applies them at run time,
   [§2.14](#214-pywal-themes-waltargets).)
2. **A value read this way is copied into `/nix/store`,** which every local user can read.
   Only read secrets this way if you don't mind that.

### 2.11 What a switch does

```mermaid
sequenceDiagram
  actor you as You
  participant sh as setup/hm.sh
  participant hm as home-manager
  participant nix as nix
  participant act as generation/activate
  you->>sh: run it (optionally with HM_PROFILE=… etc.)
  sh->>sh: export defaults: full, sops on, nvidia off, unfree allowed
  sh->>hm: home-manager switch --impure
  Note over hm: no --flake, so it uses ~/.config/home-manager,<br/>whose flake.nix is a stow symlink back to this repo
  hm->>nix: build homeConfigurations.mshnwq.activationPackage
  nix->>nix: evaluate (env vars, pywal cache, decrypted secrets)
  nix->>nix: substitute from the caches, build the rest
  nix-->>hm: /nix/store/…-home-manager-generation
  hm->>act: run activate
  act->>act: activation steps in DAG order (§2.12)
  act-->>you: the new generation is live
```

The flake is evaluated as a `git+file://` flake, so **Nix only sees files that git tracks or
has staged**. That rule has consequences of its own, covered in [§5](#5-gotchas).

### 2.12 Activation order

`home.activation.<name>` entries form a DAG. home-manager defines the fixed points, and every
hook says what it runs after:

```mermaid
flowchart LR
  clt["checkLinkTargets"] --> wb["writeBoundary"]
  wb --> lg["linkGeneration<br/>symlinks the new files into ~"]
  cfc["checkFilesChanged"] --> lg
  wb --> ip["installPackages<br/>updates the nix profile"]
  wb --> hooks["most hooks here<br/>entryAfter [ writeBoundary ]"]
  lg --> ofc["onFilesChange"]
  lg --> rs["reloadSystemd"]
  lg --> hde["hideDesktopEntries (mime.nix)<br/>entryAfter [ linkGeneration ]"]
```

**Steps with no constraint between them run in an order you can't rely on** (roughly
alphabetical, reshuffled by every constraint any module adds). This is the order of a recent
build, read from its `activate` script:

```text
backupNvChad  checkFilesChanged  checkLinkTargets  writeBoundary
linkGeneration                      <- the new ~/.config symlinks appear here
claudeCodeSettings  sops-nix  claudeCodeDenyRules  copyNvChad  installPackages  dconfSettings
extractTmuxp  flatpaks  hideDesktopEntries  installAnkiAddons
keepassxcConfig  obsidian  obsidianInit  onFilesChange
reloadSystemd  setupRice  terminalBrowserSkillChoice  walTargetFiles  wlrWhichKey  workmuxWal
```

In earlier generations `flatpaks` ran before `linkGeneration`; here it runs after. **A hook
that needs the new generation's files in `~` must say `entryAfter [ "linkGeneration" ]`.**
Don't rely on where its name happens to sort.

Where the hooks come from:

| module | hooks |
|---|---|
| `pywal` | `setupRice` (one-time rice setup) |
| `pass` | `keepassxcConfig`: merges the declared keys into `keepassxc.ini` with `crudini --merge`, keeping the keys KeePassXC writes (KeeShare keys, generator settings) |
| `qt` | `dconfSettings` comes from home-manager (GTK icon theme) |
| `wal` (`modules/wal.nix`) | `walTargetFiles`: creates missing per-target theme copies from `~/.cache/wal` ([§2.14](#214-pywal-themes-waltargets)) |
| `which-key` / `claude.workmux` | `wlrWhichKey` / `workmuxWal`: re-render the menu and the workmux config, keeping their current colours |
| `flatpak` | `flatpaks`: installs and removes the apps in `flatpak.apps` (see the header of `programs/flatpak.nix`) |
| `greetd` | `greetdTheme`: writes the login screen theme when it is missing ([§2.14](#214-pywal-themes-waltargets)) |
| `mime` | `hideDesktopEntries` |
| `neovim` | `copyNvchadStyleToml` (`backupNvChad` and `copyNvChad` come from nix4nvchad) |
| `obsidian` | `obsidianInit` (`obsidian` comes from home-manager's own module) |
| `tmux` | `extractTmuxp` (splits the `tmuxp` sops secret into session files) |
| `anki` | `installAnkiAddons` |
| sops-nix | `sops-nix` |

Inside a hook, run anything that changes the system through home-manager's `run` helper, so
that `-n` turns it into a print. Report with `noteEcho` and `warnEcho`. Activation runs under
`set -eu -o pipefail`, so a hook that can fail should catch the failure itself instead of
aborting the switch.

### 2.13 Options shared between modules

Some options are declared once and set from many modules. The module system merges the values.

```mermaid
flowchart LR
  u["user.nix<br/>t Telegram · x Executer"] --> e
  z["programs/default.nix<br/>z ZapZap"] --> e
  o["obsidian · anki · pass · claude"] --> e
  e["programs.which-key.entries<br/>one merged list"] --> w["modules/which-key.nix"]
  w --> y["~/.config/wlr-which-key/config.yaml<br/>the Super+W menu, coloured by wal.targets.wlr"]
```

| option | declared in | set by |
|---|---|---|
| `programs.which-key.entries` | `modules/which-key.nix` | any module that wants a launcher entry |
| `flatpak.apps` | `programs/flatpak.nix` | the list there. Another module can append its own app |
| `zsh.*`, `tmux.*`, `yazi.*` | their own modules | `user.nix`, next to the module name |
| `nvim.enable`, `syncthing.enable`, `which-key.enable` | `programs/obsidian/default.nix` | `user.nix`, next to `obsidian` |
| `wal.targets.<name>` | `modules/wal.nix` | the module of each themed app ([§2.14](#214-pywal-themes-waltargets)); `user.nix` can override any field |

### 2.14 Pywal themes: `wal.targets`

`local/bin/executer/wal.sh` applies a pywal palette to the desktop. WallSelect, MoonWall and the
Executer wal menu all call it. What it applies is mostly declared in Nix: a module that themes an
app sets `wal.targets.<name>` (option in `modules/wal.nix`) next to that app's own config.

```nix
wal.targets.yazi = {
  mode = lib.mkDefault "auto";                    # auto | manual | off
  files."yazi/theme.toml" = "custom-yazi.toml";   # path under ~/.config = output in ~/.cache/wal
  hook = lib.mkDefault "...";                     # bash, run inside wal.sh after the files
};
```

```mermaid
flowchart LR
  m["modules set<br/>wal.targets.&lt;name&gt;"] --> t["~/.config/wal/targets.sh<br/>_&lt;name&gt;() · wal_files · auto/manual"]
  t --> w["wal.sh"]
  p["palette: ~/.cache/wal,<br/>or a one-off/pinned render"] --> w
  w -- "1. copy files" --> s["~/.local/state/wal/targets/&lt;name&gt;/&lt;file&gt;"]
  c["~/.config/&lt;path&gt;"] -. "links to" .-> s
  w -- "2. run hook" --> a["the app reloads"]
```

- **What gets generated.** `~/.config/wal/targets.sh` holds one bash function `_<name>` per
  target, its `wal_files[<name>]` entry, and `auto+=( )` / `manual+=( )`. wal.sh sources it
  after its own lists. The build runs `bash -n` and shellcheck on it, so a broken hook fails
  the build, not the next wallpaper change.
- **`mode`.**
  - `auto`: run on every wallpaper change (`wal.sh --all`) and listed in the picker.
  - `manual`: picker only.
  - `off`: no function, and each `files` path links straight to `~/.cache/wal`, so the app keeps
    the global colours but nothing reloads it.
- **`files`.** Each path links to a per-target copy in `~/.local/state/wal/targets/<name>/`.
  Before the hook runs, wal.sh copies the current run's palette output into it. On a switch,
  activation creates any missing copy from the cache.
- **Hooks** run inside wal.sh, so they can use `_relaunch`, `log`, `warn`, `error`, `$CFG_HOME` (`~/.config`), `$color0`…`$color15`,
  `$WAL_CACHE`, `$WAL_STATE` and `$wallpaper_path`. A hook that reads a palette file must take it
  from `$WAL_CACHE`, not `~/.cache/wal`, or `--wallpaper` and `--pin` can't reach it. Escape
  bash `${…}` as `''${…}` inside Nix.
- **`listed`.** Whether `--get` (the Executer picker) shows the target. Defaults to `false`
  for files-only targets (no hook) and is set `false` for cava; they still run on every
  wallpaper change and still take `--theme <name>`, `--wallpaper` and `--pin`.
- **Turning one off.** Each module has a `<ns>.wal.enable` toggle (table below). Any field can
  also be set from `user.nix`, e.g. `wal.targets.workmux.mode = "manual";`.
- **Exported modules.** `zsh`, `tmux` and `yazi` are also exported by the repo's root flake,
  where `modules/wal.nix` may be missing. They declare their target only under
  `lib.optionalAttrs (options ? wal)`. That is why `flake.nix` passes `options` into `user.nix`.

| command | effect |
|---|---|
| `wal.sh --all [--wait]` | pywal on the current wallpaper, deletes pywal's unused built-in outputs (keeps `colors`, `colors.json`, `colors.sh`, `colors-alacritty.toml`, `colors-waybar.css`, `colors-zathura`; list `WAL_KEEP` in wal.sh), then every `auto` target in the background; a pinned target uses its pin |
| `wal.sh --get` | list targets for the picker: `auto`, `manual` and `hooks.d` scripts, minus `listed = false` ones |
| `wal.sh --theme <name>` | apply one target from the global palette |
| `wal.sh --theme <name> --wallpaper <img>` | one-off: that target only, from `<img>`; `~/.cache/wal` is untouched |
| `wal.sh --theme <name> --pin <img>` | the same, and later `--all` runs keep using `<img>` for that target |
| `wal.sh --theme <name> --unpin` | drop the pin and re-apply the global palette |
| `wal.sh --log [-f \| <name>]` | the newest run's timeline (`-f` follows it), or a target's own output from the newest run that has it |

**Logs.** Every `--all` / `--theme` run gets `~/.local/state/wal/logs/<date>_<time>-<pid>/`
(`latest` points at the newest; 20 are kept):

| file | contents |
|---|---|
| `run.log` | the timeline: pywal's output, each target's `OK` / `FAIL` / `TIME` line with its duration, every `log` / `warn` / `error` from a hook, and a `DONE` summary |
| `<name>.log` | everything that target printed, plus a `WARN` line for each command in its hook that failed (an ERR trap; the hook's result is still its last command) |
| `summary.tsv` | `name  status  rc  seconds`, one row per target |

Each target runs as its own background job and reports up a FIFO (`start`, log lines,
`done <rc>`); one loop in wal.sh (`_supervise`) is the only writer of `run.log` and
`summary.tsv`, enforces `wal.targets.<name>.timeout` (default 120 s; it kills the job's whole
process group), and returns the result in the exit code. Failures are reported in the logs
only: dunst says "All Themes Completed" after `--all --wait` either way. An app that isn't open
is not a failure; `_relaunch` logs a `WARN` and skips it. Apps restarted by
`_relaunch` are detached (`setsid`) and log to the journal: `journalctl --user -t wal-<name>`.

**Trying a hook without a switch.** While `~/.config/wal/hooks.d/<name>.sh` exists (stowed from
`config/wal/hooks.d`), wal.sh sources it instead of the Nix hook. A script with no matching
target is listed as `manual`. Move it into Nix once it works, then delete the file.

| target | module | toggle | files | hook |
|---|---|---|---|---|
| `aerc` | `programs/email/aerc.nix` | `aerc.wal.enable` | `aerc/stylesets/default` | none |
| `alacritty` | `programs/default.nix` | `alacritty.wal.enable` | `alacritty/colors-alacritty.toml` | none |
| `btop` | `programs/default.nix` | `btop.wal.enable` | `btop/themes/pywal.theme` | relaunch TopTerm |
| `cava` | `programs/music.nix` | `cava.wal.enable` | `cava/config` | `SIGUSR1` (re-reads its config) |
| `cursor`, `wojak` (manual) | `programs/pywal.nix` | `cursor.wal.enable` | — | `wal-cursor-build`: sources pinned with `fetchFromGitHub` (`mshnwq/cursors`), build tools fetched on first use, one build cached per colour and source rev in `~/.cache/wal/cursors`; `hyprctl setcursor` |
| `dunst` | `programs/default.nix` | `dunst.wal.enable` | `dunst/dunstrc` | icons into the rice's `assets/`, `dunstctl reload` |
| `firefox` | `programs/firefox/default.nix` | `firefox.wal.enable` | `pywalfox/colors.json` (the native host is wrapped to read it, `shyfox.nix`) | `pywalfox update` |
| `opencode` | `programs/claude/default.nix` | `opencode.wal.enable` | `opencode/themes/custom-opencode.json` | `SIGUSR2` to running TUIs: they re-read the theme in place |
| `glow` | `programs/pywal.nix` | `glow.wal.enable` | `glow/pywal.json` | none |
| `greetd` | `programs/greetd.nix` | `greetd.wal.enable` | — (writes `colors` and `wall.ppm` to `/var/lib/greetd-pywal`, outside `~` because the greeter runs before login) | `wal-greetd`: the palette plus the wallpaper at 480x270, dimmed; shown at the next logout. Does nothing without that directory, which the NixBootc image creates |
| `gtt` | `programs/anki.nix` | `gtt.wal.enable` | `gtt/theme.yaml` | none |
| `hyprland` | `programs/hypr.nix` | `hypr.wal.enable` | `hypr/pywal.lua` (read by `configs/general.lua`) | `hyprctl reload config-only` |
| `k9s` | `programs/infra.nix` | `k9s.wal.enable` | `k9s/skins/pywal.yaml` | none |
| `kde` | `programs/qt.nix` | `qt-theme.wal.enable` | — (`~/.config/kdeglobals` stays a normal file: KDE apps write to it) | merges `Plasma/color-scheme.colors` into kdeglobals key by key, sets `[Icons] Theme=Papirus-Pywal` and `[UiSettings] ColorScheme=Pywal` (without it KDE apps outside Plasma apply Breeze Light to their palette: dark text, white status bar in Dolphin); running KDE apps need a restart |
| `kitty` | `programs/default.nix` | `kitty.wal.enable` | `kitty/custom-kitty.conf` | `load-config` on every kitty socket |
| `kvantum` | `programs/qt.nix` | `qt-theme.wal.enable` | `Kvantum/Pywal/Pywal.{kvconfig,svg}`, `Kvantum/PywalNT/PywalNT.{kvconfig,svg}` | none (Qt apps read the style on start) |
| `mpv` | `programs/mpv/default.nix` | `mpv.wal.enable` | `mpv/themes/pywal.conf` | none |
| `obsidian` | `programs/obsidian/default.nix` | `obsidian.wal.enable` | `obsidian/pywal-theme.css` | re-create each vault's `theme.css` link (Obsidian then re-themes live); tasknotes priority colour |
| `p10k` | `programs/zsh/default.nix` | `zsh.wal.enable` | `zsh/p10k-pywal.zsh`, `zsh/fzf-pywal.sh` | none: each zsh re-sources them at its next prompt (`precmd`) |
| `papirus` | `programs/qt.nix` | `qt-theme.wal.enable` | — (icon theme `~/.local/share/icons/Papirus-Pywal`, its size dirs link to `~/.local/state/wal/targets/papirus/`) | `wal-papirus-apply`: copies the rendered folder SVGs under Papirus's own names plus its aliases (`inode-directory.svg -> folder.svg`, …); Papirus itself (nixpkgs) is never edited |
| `qbit` | `programs/flatpak.nix` | `qbittorrent.wal.enable` | — | `rcc` (fetched on first use) into `~/.local/state/wal/targets/qbit/`, points qBittorrent's `CustomUIThemePath` there while it is closed, relaunch |
| `rmpc` | `programs/music.nix` | `rmpc.wal.enable` | `rmpc/themes/pywal.ron` | `rmpc remote set theme`, per running PID |
| `rofi` | `programs/default.nix` | `rofi.wal.enable` | `rofi/shared.rasi` | none |
| `telegram` | `programs/flatpak.nix` | `telegram.wal.enable` | — | `wal-telegram` (`pkgs/`), relaunch |
| `tmux` | `programs/tmux/default.nix` | `tmux.wal.enable` | `tmux/pywal.conf` | `tmux source-file` |
| `waybar` | `programs/default.nix` | `waybar.wal.enable` | `waybar/colors-waybar.css`, `waybar/clock-date.jsonc` (an `include`) | `SIGUSR2` |
| `wlr` | `modules/which-key.nix` | `programs.which-key.wal.enable` | — (renders `config.yaml` itself) | `wlr-which-key-render` |
| `workmux` | `programs/claude/workmux.nix` | `claude.workmux.enable` | — (merges its theme into `config.yaml`) | `workmux-wal` |
| `yazi` | `programs/yazi/default.nix` | `yazi.wal.enable` | `yazi/theme.toml` | `ya emit-to 0 app:theme` (every running yazi, in place) |
| `zathura` | `programs/default.nix` | `zathura.wal.enable` | `zathura/zathurarc` | none (Ctrl+r in zathura) |

When a toggle is off, a target with `files` becomes `off` (its files link straight to
`~/.cache/wal`); one without `files` is removed. Still written in wal.sh itself, both archived
(commented out of `auto`): `anki` and `claude`. Album covers are a wallpaper source, not a target:
`executer/album.sh` (Executer → album) sets the cover as the wallpaper and runs
`wal.sh --all --wait`. Some configs still link straight to
`~/.cache/wal`, so `--wallpaper` and `--pin` don't reach them: serie (`programs/default.nix`) and anki's theme JSON. **none** in the hook column
means the app reads its theme when it starts; wal.sh only refreshes the copy (`hook` defaults
to empty).

Qt / KDE (`programs/qt.nix`, in the minimal profile; Dolphin with `qt-theme.dolphin.enable`, set
in the full one): Qt apps take Kvantum and the icon theme from `qt6ct.conf` and
`kvantum.kvconfig` (both declarative), and KDE apps take colours from kdeglobals. Nix Qt apps
only load plugins on their own `QT_PLUGIN_PATH`, and a global one would make Fedora's Qt load
Nix-built plugins, so only Dolphin's wrapper adds Kvantum and qt6ct. Its `FileManager1` D-Bus
service is removed so it doesn't take over "show in folder". `~/.config/menus/applications.menu`
gives KDE's "Open With" a menu outside Plasma.

---

## 3. Checking a change before switching

Build the new generation without activating it, then compare it with the live one:

```bash
cd "$(mktemp -d)"     # keeps the ./result link out of the repo
NIXPKGS_ALLOW_UNFREE=1 ENABLE_SOPS=true home-manager build --impure
nix store diff-closures ~/.local/state/nix/profiles/home-manager ./result
```

- Only a **real build** proves a change works. Evaluation and dry-runs miss build failures and
  fixed-output hashes that have drifted.
- When nothing should change, comparing `drvPath`s is the strongest proof: identical means
  byte-identical.
- To compare against the **lock file**, use a `path:` flake (it reads `flake.lock` and sees
  untracked files). For example: `nix eval --impure 'path:.#homeConfigurations.mshnwq.activationPackage.drvPath'`.
- `setup/hm.sh -n` runs the activation as a dry run, which shows what hooks such as `flatpaks`
  would install or remove.

---

## 4. Recipes

**Add a program.** Create `programs/<name>.nix` (or `programs/<name>/default.nix`):

```nix
# programs/foo.nix
{ config, lib, pkgs, inputs, ... }:
{
  home.packages = [ pkgs.foo ];
}
```

Then `git add` it (the flake can't see untracked files) and add `foo` to `minimalModules` or
`fullModules` in `user.nix`.

**Add a launcher to the Super+W menu.** In the module, add
`programs.which-key.entries = [ { key = "f"; desc = "Foo"; cmd = "foo"; } ];`.

**Add a Flatpak app.** Add its ID (or `ID/arch/branch`) to `flatpak.apps` in
`programs/flatpak.nix`. Removing it from the list uninstalls it on the next switch, along with
any runtime nothing else uses. Apps installed by hand are left alone.

**Add a secret.**

1. Run `sops secrets/primary.yaml` and add the key.
2. Add the same key to `secrets/dummy.yaml`, in the same order, with a placeholder value.
3. Declare `sops.secrets.<name>` in the module that uses it. Read it at runtime through its
   `path` where you can.

**Add a flake input.** Add it to `flake.nix`, then decide whether it follows our nixpkgs
([§2.3](#23-which-nixpkgs-each-input-builds-against)). Pin it with a tag or `rev` in the URL,
because the lock file isn't reliable ([§5](#5-gotchas)).

**Add an activation hook.**

```nix
home.activation.foo = config.lib.dag.entryAfter [ "writeBoundary" ] ''
  run mkdir -p "$HOME/.local/share/foo" || warnEcho "foo: could not create its directory"
'';
```

Use `[ "linkGeneration" ]` if the hook reads files that this generation links into `~`.

**Theme an app with pywal.**

1. Add a template, `config/wal/templates/custom-foo.conf`. pywal renders it into
   `~/.cache/wal/custom-foo.conf` on every run. Write colours as `{color4}`, `{background}` or
   `{cursor}`, and double any literal brace (`{{`, `}}`).
2. Try the reload command as `config/wal/hooks.d/foo.sh` and run `wal.sh --theme foo`; this
   needs no switch.
3. Declare the target in the app's module, then delete the `hooks.d` file:

   ```nix
   wal.targets.foo = {
     mode = lib.mkDefault "auto";
     files."foo/colors.conf" = "custom-foo.conf";
     hook = lib.mkDefault "foo --reload";
   };
   ```

---

## 5. Gotchas

- **`flake.lock` is gitignored** (`**/*.lock` in the dotfiles `.gitignore`). A `git+file://`
  flake only sees tracked files, so Nix ignores the lock and re-resolves every input on each
  switch. Inputs without a tag or `rev` in their URL (nixpkgs, home-manager, nur, nixgl,
  sops-nix, …) silently move forward. Two ways to fix it, and one rule:
  - `git add -f flake.lock`. Staging is enough, no commit needed.
  - Pin what must not move in `flake.nix`.
  - Never run `nix flake lock` or `nix flake update` on the git flake: it can't see the lock,
    so it rewrites every pin from scratch. Point them at `path:.` instead, for example
    `nix flake update <input> --flake 'path:.'`.
- **New files are invisible until `git add`ed.** "Path does not exist" for a file you just
  created usually means this.
- **`ENABLE_SOPS` defaults to `false` outside `hm.sh`**, which means the dummy secrets
  ([§1](#1-quick-reference)).
- **Values read at evaluation time lag a switch behind and end up in the store**
  ([§2.10](#210-what-evaluation-reads-from-outside-the-flake)).
- **Hooks with the same constraint run alphabetically**
  ([§2.12](#212-activation-order)).
- **No `lib.hm`, `options` or `inputs'` in modules called by `programs/default.nix`**
  ([§2.7](#27-module-shapes-and-where-their-arguments-come-from)).
- **Unfree packages need `NIXPKGS_ALLOW_UNFREE=1`.** The `allowUnfreePredicate` in
  `infra.nix` applies, but it only lists `veracrypt` ([§2.5](#25-pkgs-the-overlay-stack)).
- **Keep `targets.genericLinux.nixGL.packages = pkgs.nixgl // pkgs.nixgl.auto`.**
  home-manager looks up `nixGLNvidia` at the top level, but nixGL only exposes it under `auto`.
- **`wine` doesn't evaluate** without the `erosanix` input, which is commented out in `flake.nix`.

---

## 6. Layout

```text
home-manager/
├── flake.nix              inputs, inputs', lib, pkgs, homeConfigurations.mshnwq
├── user.nix               identity, nixGL, session vars, profiles, which-key root, sops
├── lib/
│   ├── default.nix        the lib overlay: importDir' + nixgl
│   ├── import-dir.nix     lib.importDir'
│   └── nixgl-wrapper.nix  lib.nixgl.mkNixGLWrapper
├── pkgs/                  this repo's packages, registered in pkgs/overlays.nix
│                          (wal-telegram, mermaid-ascii, …)
├── overlays/              patches to nixpkgs packages + the nixgl/nur overlays
├── modules/
│   ├── wal.nix            the wal.targets option: per-app pywal targets for wal.sh (§2.14)
│   └── which-key.nix      programs.which-key option (Super+W menu; colours via wal.targets.wlr)
├── programs/              one module per program, auto-discovered (§2.6)
│   ├── default.nix        importDir' + the small inline modules
│   ├── <name>.nix         single-file modules (hypr, mime, flatpak, pywal, qt, pass, …)
│   └── <name>/            bigger ones: default.nix + private helpers
│                          (mpv, neovim, obsidian, firefox, tmux, yazi, zsh, claude, email)
├── secrets/               primary.yaml (real) and dummy.yaml (placeholders)
├── .sops.yaml             age recipients for the two secret files
└── .stow-local-ignore     what stow must not link into ~/.config/home-manager
```

`~/.config/home-manager` is a stow-made directory of symlinks back into this one. Because
home-manager follows the `flake.nix` symlink, `hm.sh` doesn't need `--flake`.

---

## 7. Further reading

| file | topic |
|---|---|
| [`CLAUDE.md`](CLAUDE.md) | the architecture again, written for AI agents working in the repo |
| [`MODULE.md`](MODULE.md) | every module, what it does and how much disk it costs |
| [`MPV.md`](MPV.md) | why mpv overheated the laptop, and the fix |
| [`CAVA.md`](CAVA.md) | MusicTerm + cava: launcher script vs Hyprland, benchmarked |
| [`OBSIDIAN.md`](OBSIDIAN.md) | how Obsidian and its plugins are managed, and how to update the plugins |
| [`TASK.md`](TASK.md) | open work, in order, each task with how to do it and how to check it |
| [`TACK.md`](TACK.md) | plan: move the flake inputs to tack, with groups updated together (trial-tested, not done) |
| [`programs/flatpak.nix`](programs/flatpak.nix) | its header explains how Flatpak apps are synced |
| [`programs/waydroid.nix`](programs/waydroid.nix) | its header explains the split: Waydroid's root side is in the NixBootc image, the launchers are here |
| [`programs/distrobox.nix`](programs/distrobox.nix) | distrobox from Nix, driving the image's podman; why `pkgs.podman` is refused |
| [`programs/omarchy-vm.nix`](programs/omarchy-vm.nix) | an Omarchy VM on plain qemu (`omarchy-vm install`); how to keep its disk small, and why not microvm.nix or quickemu |
| [`programs/mpv/ondemand.lua`](programs/mpv/ondemand.lua) | how mpvacious and videoclip load on demand |
| [`../../README.md`](../../README.md) | the whole dotfiles repo: install, Hyprland, theming, keybindings |

---

You can search through these if it may help...
~/Documents/Obsidian/Dummy
~/Documents/Obsidian/Home/.obsidian/

Other folders inside ~/Documents/Obsidian/Home/ ARE STRICTLY OFF LIMITS TO SEARCH THROUGH
Also ~/Documents/Obsidian/Backup IS STRICTLY OFF LIMITS TO SEARCH THROUGH

Anywhere else in ~/Documents/Obsidian/ that you need to search for file like 
~/Documents/Obsidian/jupython 
~/Documents/Obsidian/Agent
Whatever wait for my approval for the command.

You are allowed to create a dummy vault that can test on it your work call it k
~/Documents/Obsidian/Test for example and like spin it up i so i can see it and it's ui and colors and whatever.
