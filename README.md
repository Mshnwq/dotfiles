# dotfiles

A **Hyprland desktop on Fedora Atomic** (Bazzite / Fedora bootc), set up per user with
**home-manager + Nix** and **GNU Stow**. The OS image stays immutable; everything user-facing
(the compositor, terminals, editors, theming, apps) lives in this repo.

- **Compositor:** Hyprland 0.57 with a **Lua** config, plus waybar, rofi, dunst and wlr-which-key.
- **Theming:** pywal16. Colours come from the wallpaper and flow into almost every app; the
  wallpaper can follow the phase of the Moon.
- **Shell:** zsh + powerlevel10k (startup-optimised), tmux, yazi, NvChad.
- **Secrets:** sops-nix with age keys. A dummy key set lets the flake evaluate on any machine.
- **Profiles:** `minimal` (a working desktop) and `full` (everything).

---

## Contents

1. [Repository layout](#1-repository-layout)
2. [How it fits together](#2-how-it-fits-together)
3. [Installing on a new machine](#3-installing-on-a-new-machine)
4. [Day-to-day use](#4-day-to-day-use)
5. [home-manager configuration](#5-home-manager-configuration)
6. [Hyprland](#6-hyprland)
7. [Theming](#7-theming)
8. [Scripts (`local/bin`)](#8-scripts-localbin)
9. [Keybindings](#9-keybindings)
10. [Secrets](#10-secrets)
11. [Gotchas and known issues](#11-gotchas-and-known-issues)
12. [Further documentation](#12-further-documentation)
13. [Setup notes](#13-setup-notes)

---

## 1. Repository layout

```
.dotfiles/
├── flake.nix              # exports zsh / yazi / tmux as reusable homeModules
├── config/                # stowed into ~/.config/<name>/
│   ├── home-manager/      # the main Nix flake (see §5)
│   ├── hypr/              # Hyprland Lua config, hypridle, hyprlock
│   ├── waybar/            # bar config, CSS, scripts
│   ├── rofi/              # one .rasi theme per menu
│   ├── alacritty/ kitty/  # terminal configs
│   ├── zsh/               # extra *.zsh sourced by the generated .zshrc
│   ├── wal/               # pywal templates
│   ├── dots/              # rices (wallpapers + per-rice settings)
│   ├── aerc/ quickshell/  # mail client / future shell (TODO)
│   └── sops/              # age keys: copied, not stowed
├── local/bin/             # stowed into ~/.local/bin: launchers, menus, helpers
└── setup/                 # bootstrap scripts and setup notes
    ├── stow.sh            # links config/ and local/ into $HOME
    ├── hm.sh              # build + activate home-manager
    ├── winapps.sh         # WinApps (Windows apps over RDP), WIP
    └── tests/
```

The repo location is recorded in **`~/.config/dotdir`** (default `~/Documents/.dotfiles`);
scripts read it instead of hard-coding the path.

---

## 2. How it fits together

| layer | managed by | contents |
|---|---|---|
| OS (read-only `/usr`) | the bootc / Bazzite image | kernel, drivers, systemd, system services |
| packages + generated configs | **home-manager** (`config/home-manager`) | ~110 packages in `~/.local/state/nix/profile`, plus generated files such as `.zshrc`, `mpv.conf`, `hyprland.lua` (the entry point), `mimeapps.list` and fontconfig |
| hand-edited configs | **stow** (`config/*`, `local/*`) | Hyprland modules, waybar, rofi, scripts — symlinks back into this repo, so edits are live |

Nix-built GUI programs run through **nixGL** (Mesa by default, Intel for mpv; NVIDIA optional),
because this isn't NixOS.

---

## 3. Installing on a new machine

### Prerequisites

- **Fedora Atomic** (Bazzite or a bootc image) with **Nix** installed (multi-user, flakes enabled).
- `git` and `stow`.

### Steps

```bash
# 1. clone and record the location
git clone git@github.com:Mshnwq/dotfiles.git ~/Documents/.dotfiles
echo '~/Documents/.dotfiles' > ~/.config/dotdir

# 2. link configs and scripts into $HOME
~/Documents/.dotfiles/setup/stow.sh
(cd ~/Documents/.dotfiles && devenv shell -- true)  # installs git hooks: zsh .zwc, workflow lint

# 3. build + activate home-manager
#    first run: minimal profile with dummy secrets, no real key needed
HM_PROFILE=minimal ENABLE_SOPS=false ~/Documents/.dotfiles/setup/hm.sh
```

Once your real age key is in `~/.config/sops/age/`, switch to the full setup by running
`setup/hm.sh` with no variables (defaults: `full` profile, real secrets).

**On first activation**, `programs/pywal.nix` runs a one-time **rice setup**: it clones the themes
repo and picks the active rice and wallpaper. Each step is guarded by the file it
produces, so later switches skip it and an interrupted run resumes.

### `hm.sh` environment

| variable | default | meaning |
|---|---|---|
| `HM_PROFILE` | `full` | `minimal` or `full` (§5) |
| `ENABLE_SOPS` | `true` | `false` uses `secrets/dummy.yaml` and the dummy age key |
| `ENABLE_NVIDIA` | `false` | `true` adds nixGL NVIDIA/PRIME wrappers and `nvidia-smi` |
| `NIXPKGS_ALLOW_UNFREE` | `1` | |

`hm.sh` runs `home-manager switch --impure`; it falls back to `nix run home-manager` when
home-manager isn't installed yet.

---

## 4. Day-to-day use

| task | how |
|---|---|
| apply config changes | `setup/hm.sh`, or **Super+Alt+;** (opens a terminal and sends a dunst notification on success) |
| reload Hyprland after editing `config/hypr` | **Super+Ctrl+R** / `hyprctl reload` (no switch needed) |
| roll back | `home-manager switch --rollback` |
| list generations | `home-manager generations` |
| update one flake input | `cd config/home-manager && nix flake update <input>` |
| free space | `nix-collect-garbage -d` (removes old generations) |

> ⚠️ **`flake.lock` is gitignored.** Because the flake lives in a git repo that doesn't track the
> lock, **unpinned inputs (e.g. NUR) re-resolve on every switch.** Pin anything that must not
> drift with an explicit `rev` in `flake.nix`.

---

## 5. home-manager configuration

`config/home-manager` is a standalone flake with one output:
`homeConfigurations."mshnwq"` (`x86_64-linux`). Its own `CLAUDE.md` documents the architecture in
detail; the essentials:

- **Auto-discovery.** Every `programs/<name>.nix` or `programs/<name>/default.nix` becomes
  `programs.<name>` with no registration. It's only *active* when listed in `user.nix`.
- **Profiles** (in `user.nix`):
  - `minimal` — `default`, `pywal`, `qt`, `hypr`, `mime`, `vim`, `git`, `zsh`, `tmux`, `yazi`
  - `full` — adds `mpv`, `daw`, `news`, `pass`, `auto`, `anki`, `music`, `infra`, `claude`,
    `neovim`, `devenv`, `firefox`, `obsidian`
  - currently disabled — `virt`, `wine`, `zapzap`, `email.*`, `keyboard.*`, `discord.*`
- **Inputs.**
  - `nixpkgs` follows **nixos-unstable**.
  - `nixpkgs-stable` (**26.11**) is used only for `kubectl` and `hadolint`.
  - `nixpkgs-old` (25.11) is declared but currently unused.
  - Hyprland comes from its own flake input, so it downloads ready-made from cachix.
- **Custom packages** live in `pkgs/` (e.g. `shyfox`, `niflveil`, `mermaid-ascii`, `guitarpro`)
  and **patches** in `overlays/`.
- **`modules/which-key.nix`** — modules add their own launcher entries to the **Super+W** menu.

The reports in `config/home-manager/*.md` cover each module in depth: what it does and what it
costs on disk (`MODULE.md`, `SIZE.md`), plus investigations (`ZSH.md`, `RAM.md`, `MPV.md`,
`BINARIES.md`).

---

## 6. Hyprland

The entry point `~/.config/hypr/hyprland.lua` is generated by `programs/hypr/default.nix` and `require`s
the stowed modules in `config/hypr/configs/`:

| file | contents |
|---|---|
| `autostart.lua` | cliphist, awww wallpaper daemon, hyprsunset, hypridle, waybar, clean-mode, MoonWall |
| `env.lua` | session environment |
| `general.lua` | gaps, borders, decoration (blur), animations |
| `input.lua` | keyboard / touchpad, **gestures** (3-finger workspaces, 4-finger fullscreen / float) |
| `keybindings.lua` | all binds (§9) |
| `layouts.lua` / `monitors.lua` | layout options, outputs |
| `rules.lua` | window / layer rules: opacity, floating terminals (`FloaTerm` class + title), mpv video / image rules |

**Floating terminal convention.** Launchers open terminals with class `FloaTerm` and a title such
as `MusicTerm`, `TopTerm` or `FileTerm`; `rules.lua` gives each title its size and placement.

**MusicTerm + CavaTerm.** `OpenApps --music` starts a nearly transparent `cava` visualiser and the
rmpc `MusicTerm` at the same time; a `trap` kills cava when MusicTerm exits. A Hyprland-managed
alternative was benchmarked and rejected (see `CAVA.md`).

---

## 7. Theming

- **pywal16** generates the palette from the current wallpaper into `~/.cache/wal/`. Templates in
  `config/wal` feed waybar, rofi, dunst, kitty, btop, mpv, yazi, fzf, Obsidian, Firefox (ShyFox),
  Anki, k9s, Qt (Kvantum) and more.
- Each app's theme files and reload command are declared in its Nix module as
  `wal.targets.<name>` and applied by `wal.sh`; a wallpaper change needs no switch. See
  [`config/home-manager/README.md`](config/home-manager/README.md) §2.14.
- **Rices** live in `~/.config/dots/rices/<name>/` (wallpapers plus per-rice settings);
  `executer/wal.sh` switches them.
- **MoonWall** (`local/bin/MoonWall`) re-reads the sky hourly and swaps the wallpaper when the
  Moon's phase crosses into a new rule (`rices/<rice>/moon.conf`). Super+Alt+N forces it.
- **Fonts:** JetBrains Mono Nerd, Noto (incl. Arabic). Two fontconfig rules in `pywal.nix` make
  Arabic text use Noto Sans / Naskh Arabic, also in Chromium-based apps.

---

## 8. Scripts (`local/bin`)

| script | purpose |
|---|---|
| `OpenApps` | **central launcher** — every app keybind goes through it (`OpenApps --help` lists the ~40 targets: `--terminal`, `--yazi`, `--music`, `--firefox`, `--hm`, `--screenshot`, …) |
| `Executer` + `executer/` | rofi menu of helper scripts, with option and action pickers in a floating fzf terminal (`daemons`, `procs`, `clean`, `waybar`, `wal`, `sysd`, `vpn`, `ytdl`, …) |
| `MoonWall`, `MoonPhase` | Moon-driven wallpaper |
| `WallSelect` | rofi wallpaper picker |
| `ScreenShot` | grim / slurp / swappy screenshots |
| `PowerMenu`, `CpuPower`, `KeyBoardL` | rofi menus: power actions, CPU power profile, keyboard layout |
| `RofiBuku` | bookmarks (buku) in rofi |
| `MediaControl` | media keys / playerctl |
| `AndroidMount` | mount an Android phone |
| `InitYazi`, `disk` | yazi bootstrap; disk overview |
| `style.md` | the bash style guide these scripts follow |

`executer/clean.sh --on/--off` toggles **clean mode**: it stops or starts
ydotoold, dunst and the compositor effects, and kills KDE leftovers.

---

## 9. Keybindings

`SUPER` = Super key. Highlights only; the full list is in `config/hypr/configs/keybindings.lua`.

| keys | action |
|---|---|
| Super+Return / +Alt / +Ctrl | terminal / floating terminal / terminal with init |
| Super+E · Super+Alt+E | yazi · yazi in tmux |
| Super+B · Super+Alt+Y · Super+Alt+G | Firefox · YouTube · GitHub |
| Super+M | music (rmpc + cava) |
| Super+N · Super+L · Super+T | news · mail · translate |
| Super+P · Super+/ | system monitor · disk usage |
| Super+V | clipboard history |
| Super+W | **which-key launcher** |
| Super+Alt+X | **Executer** |
| Super+Alt+A | app menu |
| Super+Alt+W · Super+Alt+N | wallpaper picker · Moon wallpaper now |
| Super+Alt+S · Super+Print | screenshot (region / full) |
| Super+Alt+P · Super+Alt+K · Super+Alt+B | power menu · keyboard layout · bookmarks |
| Super+Alt+; | home-manager switch |
| Super+F2 · Super+F8 · Super+F9 | network · Bluetooth · sound |
| Super+Ctrl+W / Q | close / kill window |
| Super+Ctrl+F / T / S | fullscreen / float / pin |
| Super+Ctrl+H / U | minimise / restore (niflveil) |
| Super+Ctrl+R | reload Hyprland |
| Super+Scroll Lock | lock (hyprlock) |
| Super+KP_End / KP_Home | clean mode on / off |

**Touchpad:** 3-finger left/right switches workspace; 4-finger up toggles fullscreen and
4-finger down toggles float. 3-finger down minimises and 3-finger up restores (niflveil). All gestures are native Hyprland (`input.lua`).

---

## 10. Secrets

- `config/home-manager/.sops.yaml` defines two age recipients:
  - **`primary`** — the real key; encrypts `secrets/primary.yaml`.
  - **`dummy`** — committed; encrypts `secrets/dummy.yaml`, which has the same keys with
    placeholder values.
- `ENABLE_SOPS=false` selects the dummy pair, so the flake evaluates and builds anywhere.
- Modules declare their own secrets (keyboard device id, tmuxp sessions, yazi bookmarks, Obsidian
  notebook-navigator, mail) and guard reads with `pathExists`.
- **When adding a secret to `primary.yaml`, add the same key to `dummy.yaml`**, in the same order,
  or minimal / dummy builds fail.

---

## 11. Gotchas and known issues

- **nixGL:** keep `targets.genericLinux.nixGL.packages = pkgs.nixgl // pkgs.nixgl.auto` (the
  `.auto` merge is required). The input is upstream `nix-community/nixGL` again; the old pcre
  shim is gone.
- **Hyprland input must not `follow` nixpkgs.** Keeping it separate is what makes Hyprland a
  cachix download instead of a long compile.
- **Dry-runs prove little:** build failures and drifting fixed-output hashes only show up in a
  real build. Build before you switch.
- **yazi and devenv** don't follow your nixpkgs either, so each brings its own copy of nixpkgs
  (~2 GiB together; see `MODULE.md`).
- **`wine` module** doesn't evaluate: it needs the `erosanix` input, which is commented out.
- **`email.aerc`** reads its secret at evaluation time, so it errors while the module is disabled.
- **Keybinding clash:** **Super+Alt+C** is bound twice (`--caishen` and `--cpu`); the later one
  wins.
- **mpv** uses zero-copy VA-API and mpv's `fast` profile with an opaque window, tuned for the
  UHD 620 (see `MPV.md`). Alt+Q switches the current video to high quality.
- **Firefox 161** dropped `chromehidden=""`; ShyFox is patched for it in `pkgs/shyfox.nix`.

---

## 12. Further documentation

| file | topic |
|---|---|
| `config/home-manager/CLAUDE.md` | flake architecture in detail |
| `config/home-manager/MODULE.md` | every module, with size per module |
| `config/home-manager/SIZE.md` | disk usage analysis |
| `config/home-manager/BINARIES.md` | the ~385 installed commands, by package |
| `config/home-manager/ZSH.md` | zsh startup optimisation (≈220 → 41 ms) |
| `config/home-manager/RAM.md` | idle memory analysis |
| `config/home-manager/MPV.md` | mpv overheating investigation and fix |
| `config/home-manager/CAVA.md` | MusicTerm + cava: script vs Hyprland-managed, benchmarked |
| `local/bin/style.md` | bash style guide |

---

## 13. Setup notes

### Partitioning

<https://starbeamrainbowlabs.com/blog/article.php?article=posts%2F441-resize-luks-lvm.html>

```text
check notebook

- use custom option:
	- checkmark encrypt 
	- click auto generate
	# if it mount /boot/efi of another partition do not use
	# instead remove and an create new partition for it
	# in order to do that since auto generate filled all 
	# empty space must resize the btrf (/ /var /home) down
	# by ~1Gib use XXXGiB format. 
	# now create new partion /boot/efi ~1GiB type EFI !
	#
	# in the end three new partitions will be created.
	# XXXGiB BTRFS -> / /var /home
	#   1GiB fat   -> /boot
	#  ~1GiB efi   -> /boot/efi
	# 
	# after done old oses should be picked up by os-prober
	# of new os GRUB will be at the new efi partition
	# dont forget set BIOS boot order to it if old is pinned
```

### OS and home-manager versioning

to preview

```sudo bootc upgrade --check```

#### System Versioning using OSTree:

it only keeps 3 versions by default  
	- (staged)
	- (current)* 
	- (rollback) 

```
sudo rpm-ostree status
or
sudo ostree admin status
```

```sudo rpm-ostree rollback``` this is useless if i make sure to sign reboot every time

so best practice is it pin current signed version 
```sudo ostree admin pin 0```

then proceed with upgrade
```
sudo bootc switch ghcr.io/mshnwq/bazzite-hyprland-nix:latest
reboot
sudo bootc switch --enforce-container-sigpolicy ghcr.io/mshnwq/bazzite-hyprland-nix:latest
reboot
```

if issue is encounter in new upgrade revert to the pin

```sudo ostree admin deploy <CHECKSUM>``` of the pinned .0

to remove that pin
```sudo ostree admin pin --unpin 2```

#### User Versioning using Home Manager:
> TODO: could be better with symlinks

to see
```home-manage generations```

to rollback
```home-manage switch --rollback```

done

### Nix on Silverblue

<details>
<summary>What Nix adds to Silverblue</summary>

If you add **Nix** to Fedora Silverblue, you essentially graft part of NixOS’s *flexibility* onto Silverblue’s *immutable base*, and that gives you some interesting hybrid benefits.

Here’s what you gain — and what you don’t:

---

##### **✅ Benefits You Get**

###### 1. **Per-user packages without breaking immutability**

* Nix installs to `/nix/store` in your home or a dedicated partition — no changes to `/usr`.
* You can install dev tools, CLI utilities, and even GUI apps without touching the base image or using `rpm-ostree`.
* No need for constant reboots for small software changes.

---

###### 2. **Multiple versions & reproducibility**

* Install different versions of the same package side-by-side:

  ```bash
  nix-shell -p python310 python312
  ```
* Pin exact package versions in `shell.nix` or `flake.nix` for reproducible builds.
* Makes your dev environments portable — you can copy them to another machine and get the same setup.

---

###### 3. **Temporary or disposable environments**

* `nix-shell` or `nix develop` lets you drop into an isolated shell with specific dependencies without polluting the system.
* Example:

  ```bash
  nix-shell -p nodejs git
  ```

  → leaves no trace once you exit.

---

###### 4. **No dependency hell**

* Each package lives in a unique hash-based path, so no conflicts between versions.
* Much cleaner than installing stuff into `/usr` or `/opt` in mutable systems.

---

###### 5. **Declarative dev environments**

* You can define your **project dependencies in code** (`flake.nix`), so anyone cloning your repo gets the same tools, regardless of their host OS.
* Works great for container-based workflows without baking everything into an image.

---

###### 6. **Extra ecosystem**

* Access to 80k+ packages from Nixpkgs, many of which may be newer or patched compared to Fedora RPMs.
* Can even install stuff Fedora doesn’t package.

---

##### **⚠️ Things You Won’t Get**

* **Full system declarative config** — You won’t be managing your kernel, system services, or `/etc` via Nix like in NixOS.
* **Atomic rollbacks for Nix-installed software** — Nix has its own rollback, but it’s separate from rpm-ostree rollbacks.
* **Unified config management** — You’ll now have *two* package managers (Nix + rpm-ostree), which means two worlds to keep track of.

---

##### **💡 Why this combo works well**

Silverblue handles **stability & atomic updates** for the core OS.
Nix handles **flexible, reproducible, isolated environments** for your user-space needs.

It’s like having:

* **Silverblue** → Your "rock-solid base" that you rarely touch.
* **Nix** → Your "infinite playground" for dev tools and experiments.

---

If you want, I can write you a **minimal guide for integrating Nix into Silverblue cleanly** so it doesn’t interfere with rpm-ostree. That way you get the benefits without turning your OS into dependency spaghetti.

</details>

<details>
<summary>Benefits and trade-offs, with sources</summary>

Great question! Adding the **Nix package manager** to **Fedora Silverblue** combines the strengths of both worlds—here’s what you get:

---

#### Benefits of Nix on Silverblue

##### 1. Mutable Package Management on an Immutable Base

* **Install CLI tools easily** via Nix without layering them into the immutable OSTree image.
* **User-wide and system-wide installs** are possible—no `rpm-ostree install` needed for every little tool. As one user put it:

  > “it gives you a mutable environment while keeping the core system safe.” ([Reddit][1])

##### 2. Speedy, Isolated Execution

* Applications launched via Nix start faster than launching inside Podman containers.

  > “Applications with nix start way faster than starting a podman container.” ([Reddit][1])

##### 3. Proot Availability

* You can use `proot` system-wide with Nix—something not possible with Podman.

  > “proot isn’t available for fedora but it is available with nix so I can have proot system wide with nix…” ([Reddit][1])

##### 4. Declarative User Environments with Home Manager

* Define tool sets, dotfiles, and packages in a reproducible config (using [`home-manager`](https://github.com/nix-community/home-manager)).
* Activate changes atomically (`home-manager switch`), and keep your environment version-controlled and portable between machines. ([julianhofer.eu][2])

##### 5. Nix’s Superpower: Atomicity, Rollbacks & Isolation

* Nix’s purely functional model—installing packages in hashed directories—means upgrades are atomic, rollbacks are easy, and you can have multiple versions side-by-side. Much like OSTree, but at the package level. ([Wikipedia][3], [GitHub][4])

##### 6. Large Ecosystem & Dependency Management

* Access to over **120,000 packages** across multiple architectures, often more up-to-date than other repos. ([Wikipedia][3])
* Avoid dependency hell—even conflicting libraries can coexist.

---

#### What You Gain vs. NixOS

* **Reproducibility and declarativity**, but only in your user space—not the entire OS.

  > “you can install packages and configure them in home-manager. This gives a completely reproductible environment for packages.” ([Reddit][5])
* You don’t get to declare the entire system (like kernel, services, etc.), but Silverblue remains stable and container-friendly.
* **Less complexity** than switching fully to NixOS if you're comfortable with Fedora base.

  > Nix on Silverblue: easier to use, stays familiar. ([Reddit][6])

---

#### Trade-Offs & Caveats

* **SELinux adjustments**: You may need to set SELinux to permissive or tweak policies to make Nix work smoothly.

  > “only downside is that you need to set SELinux to permissive…” ([Reddit][1])
* **Compatibility can break** with new Silverblue versions (e.g., issues around Fedora 42 with composefs).

  > “after updating to Silverblue 42, nix does not work anymore…” ([NodeBB Community][7])
* Setup isn’t trivial—some manual tweaks and community guides (like Determinate Nix installer or other Github Gists) are needed. ([dvlv.co.uk][8], [julianhofer.eu][2])

---

#### Summary Table

| Benefit                         | Description                                                      |
| ------------------------------- | ---------------------------------------------------------------- |
| **Mutable CLI environment**     | Install tools without OS layering, in user space                 |
| **Fast application startup**    | Nix packages launch quicker than container-based tools           |
| **Proot & isolation**           | Proot available; strong sandboxing and version control           |
| **Declarative config**          | Home Manager gives reproducible, version-controlled environments |
| **Atomic installs + rollbacks** | Nix's functional model ensures safe upgrades and easy rollbacks  |
| **Massive package archive**     | Vast, often bleeding-edge, package repository                    |
| **Less OS rewrite than NixOS**  | Keeps Silverblue foundation while gaining Nix benefits           |
| **Tradeoffs**                   | Requires setup effort, SELinux tweaks, may break with updates    |

---

##### Final Take

If you're looking for the **best of both worlds**—a stable, polished Silverblue desktop with the flexibility, speed, and reproducibility of Nix—then integrating Nix (especially with Home Manager) is a powerful boost. You'll still enjoy atomic OS updates and container-friendly workflows, but gain a personal toolkit that's versionable, portable, and fast.

Let me know if you'd like help walking through the setup process or choosing Nix channels and packages!

[1]: https://www.reddit.com/r/Fedora/comments/10pcifp?utm_source=chatgpt.com "Does anyone else use the nix package manager on silverblue?"
[2]: https://julianhofer.eu/blog/01-silverblue-nix/?utm_source=chatgpt.com "How to install Nix on Fedora Silverblue"
[3]: https://en.wikipedia.org/wiki/Nix_%28package_manager%29?utm_source=chatgpt.com "Nix (package manager)"
[4]: https://github.com/fedora-silverblue/issue-tracker/issues/143?utm_source=chatgpt.com "What about Nix??? · Issue #143 · fedora-silverblue/issue-tracker · GitHub"
[5]: https://www.reddit.com/r/Fedora/comments/1bmgk5d?utm_source=chatgpt.com "Atomicity, Reproducibility, Declarative: Silverblue VS NixOS"
[6]: https://www.reddit.com/r/linuxquestions/comments/1aj384q?utm_source=chatgpt.com "NixOS or Fedora Silverblue?"
[7]: https://community.nodebb.org/topic/23590f4e-22aa-474a-bc39-613045fc2023/after-updating-to-fedora-silverblue-42-nix-does-not-work-anymore-obviously-due-to-an-issue-with-composefs.?utm_source=chatgpt.com "after updating to #Fedora #Silverblue 42 #nix does not work anymore, obviously due to an issue with composefs. | NodeBB Community"
[8]: https://www.dvlv.co.uk/pages/a-beginners-guide-to-fedora-silverblue.html?utm_source=chatgpt.com "A Beginner's Guide to Fedora Silverblue"

</details>
