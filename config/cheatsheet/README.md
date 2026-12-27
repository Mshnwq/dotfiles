# CheatSheet

A searchable rofi popup of the shortcuts that work in the focused window.
Covers yazi, zsh, tmux, kitty and Hyprland.

| Key | Shows |
|---|---|
| `Super+K` | the focused app, then what it runs in (yazi > tmux > kitty > Hyprland) |
| `Super+Shift+K` | every app |

In the popup:

- Type to filter. Words match in any order: `tmux split`, `ctrl+shift tab`.
- `★` is a custom bind, listed first. `(was: …)` is the default it replaced.
- `Alt+Delete` hides the selected row for good.
- `Esc` closes. `Enter` also just closes: it does not run the shortcut.

## Files

| File | Role |
|---|---|
| `local/bin/CheatSheet` | the script |
| `config/cheatsheet/labels.toml` | fallback names, for defaults and plugin binds |
| `config/cheatsheet/hidden.tsv` | rows hidden with `Alt+Delete` |
| `config/rofi/CheatSheet.rasi` | the popup theme |
| `config/hypr/configs/keybindings.lua`, `config/hypr/apps/*.lua` | the two binds, and the `desc` of every Hyprland bind |
| `local/bin/OpenApps` | `--cheatsheet`, which the binds call |

All of them are stowed, so edits are live without a Home Manager switch.

## Where the rows come from

No shortcut is listed by hand. Each time it opens, the script asks every app for
its live binds and for its defaults. A bind that differs from the default gets
the `★`.

| App | Live binds | Defaults |
|---|---|---|
| yazi | `~/.config/yazi/keymap.toml` | the keymap embedded in the yazi binary |
| zsh | `bindkey -L` in `zsh -ic` | `bindkey -L` in `zsh -f` |
| tmux | `tmux list-keys` | `list-keys` on a throwaway server without a config |
| kitty | `kitty.conf`, loaded by kitty itself | kitty's own defaults |
| Hyprland | `hyprctl binds -j` | none, so no `★` |

A bind with the same description as the default counts as native, even if its
command is written differently (`arrow -1` and `arrow prev` in yazi).

## Everyday changes

**Name a bind**

- Hyprland: `desc` in `keybindings.lua` or `apps/<name>.lua`, as in `hl.bind(…, { desc = "Terminal" })`.
- yazi: `desc` in `config/home-manager/programs/yazi/keymap.nix`.
- tmux, kitty, zsh: a `#:` comment on the line right above the bind:

  ```tmux
  #: Split left/right, same directory
  bind-key "|" split-window -h -c "#{pane_current_path}"
  ```

  Plain `#` comments are ignored, so headings stay headings. It also works above a
  plugin option that sets a key, such as `set -g @floax-bind '-n M-p'`.

  The script reads these from the repo (`~/.config/dotdir`), so a new text shows
  at once, without a switch. It looks in `config/kitty/*.conf`,
  `config/home-manager/programs/**/*.nix` and, for zsh, `config/zsh/**/*.zsh`.

- Defaults and binds made by plugins have no line to comment. Name those in
  `labels.toml`. The left side is the action, not the key, and `*` matches
  anything:

  ```toml
  [tmux]
  "run-shell *tmux-fzf/main.sh*" = "fzf menu for sessions, windows and panes"
  ```

Without either, the popup shows the command itself.

**Bring a hidden row back**

Delete its line in `hidden.tsv`. The columns are app, mode, key, and `custom` or
`native`, separated by tabs. A hidden native key shows up again if you remap it.

**Add an app**

In `local/bin/CheatSheet`:

1. Write a function that returns two lists of `Bind(mode, key, action, desc)`:
   the live binds and the defaults (`[]` if there are none).
2. Add it to `SOURCES`.
3. Return its name from `focused_apps()` when it has the focus. Until then it only
   shows with `Super+Shift+K`.

## Command line

```sh
CheatSheet --print               # rows for the focused window, to stdout
CheatSheet --all --print         # every app
CheatSheet --app yazi tmux       # popup with these apps only
```

## Limits

- tmux mouse binds are left out: most are whole context menus.
- Only the copy-mode table in use is listed (`mode-keys`, vi here).
- With several kitty tabs and no tmux, it guesses the tab that was typed in last.
- kitty is read from `kitty.conf`, not from the `-c` file a window was started
  with. The show and hide variants share the same keys, so this makes no
  difference today.
- An app that cannot be read shows one `!` row with the error. The others still
  work.
