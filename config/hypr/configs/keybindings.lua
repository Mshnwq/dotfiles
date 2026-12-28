-- keybindings.lua
-- Full keybindings config — Hyprland 0.55+ Lua API
-- See https://wiki.hypr.land/Configuring/Basics/Binds/

local home = os.getenv("HOME")
local open = home .. "/.local/bin/OpenApps"
local media = home .. "/.local/bin/MediaControl"
local moon = home .. "/.local/bin/MoonWall"
local waybar = home .. "/.config/quickshell/bar/scripts"
local execute = home .. "/.local/bin/executer"
local window = home .. "/.config/hypr/scripts/window.sh"
local M = "SUPER"

-- ─────────────────────────────────────────────
-- Terminals
-- ─────────────────────────────────────────────
hl.bind(M .. " + return", hl.dsp.exec_cmd(open .. " --terminal"), { desc = "Terminal" })
hl.bind(M .. " + ALT + return", hl.dsp.exec_cmd(open .. " --terminal-float"), { desc = "Floating terminal" })
hl.bind(M .. " + CTRL + return", hl.dsp.exec_cmd(open .. " --terminal-init"), { desc = "Kill tmux, open the init terminal" })

-- ─────────────────────────────────────────────
-- Terminal apps
-- ─────────────────────────────────────────────
hl.bind(M .. " + e", hl.dsp.exec_cmd(open .. " --yazi"), { desc = "yazi" })
hl.bind(M .. " + ALT + e", hl.dsp.exec_cmd(open .. " --yazi-tmux"), { desc = "yazi in tmux" })
hl.bind(M .. " + l", hl.dsp.exec_cmd(open .. " --mail"), { desc = "Mail" })
hl.bind(M .. " + n", hl.dsp.exec_cmd(open .. " --news"), { desc = "News" })
hl.bind(M .. " + m", hl.dsp.exec_cmd(open .. " --music"), { desc = "Music" })
hl.bind(M .. " + t", hl.dsp.exec_cmd(open .. " --translate"), { desc = "Translate" })
hl.bind(M .. " + p", hl.dsp.exec_cmd(open .. " --top"), { desc = "btop" })
hl.bind(M .. " + slash", hl.dsp.exec_cmd(open .. " --disk"), { desc = "Disk usage" })
hl.bind(M .. " + ALT + v", hl.dsp.exec_cmd(open .. " --nvim"), { desc = "Neovim" })
hl.bind(M .. " + ALT + 9", hl.dsp.exec_cmd(open .. " --k9s"), { desc = "k9s" })
hl.bind(M .. " + ALT + o", hl.dsp.exec_cmd(open .. " --fetch"), { desc = "fastfetch" })
hl.bind(M .. " + ALT + l", hl.dsp.exec_cmd(open .. " --lazydocker"), { desc = "lazydocker" })
hl.bind(M .. " + ALT + semicolon", hl.dsp.exec_cmd(open .. " --hm"), { desc = "Home Manager switch" })

-- ─────────────────────────────────────────────
-- Web
-- ─────────────────────────────────────────────
hl.bind(M .. " + b", hl.dsp.exec_cmd(open .. " --firefox"), { desc = "Firefox" })
hl.bind(M .. " + ALT + y", hl.dsp.exec_cmd(open .. " --firefox 'https://www.youtube.com/'"), { desc = "YouTube" })
hl.bind(M .. " + ALT + g", hl.dsp.exec_cmd(open .. " --github"), { desc = "GitHub" })
-- hl.bind(M .. " + ALT + c", hl.dsp.exec_cmd(open .. " --caishen"))

-- ─────────────────────────────────────────────
-- Desktop Apps
-- ─────────────────────────────────────────────
hl.bind(M .. " + SHIFT + e", hl.dsp.exec_cmd(open .. " --files"), { desc = "File manager" })

-- ─────────────────────────────────────────────
-- Applets
-- ─────────────────────────────────────────────
hl.bind(M .. " + w", hl.dsp.exec_cmd("wlr-which-key"), { desc = "which-key menu" })
hl.bind(M .. " + ALT + r", hl.dsp.exec_cmd("radio-atlas toggle"), { desc = "Radio Atlas" })
hl.bind(M .. " + k", hl.dsp.exec_cmd(open .. " --cheatsheet"), { desc = "Shortcuts of the focused app" })
hl.bind(M .. " + SHIFT + k", hl.dsp.exec_cmd(open .. " --cheatsheet --all"), { desc = "Shortcuts of every app" })
hl.bind(M .. " + ALT + a", hl.dsp.exec_cmd(open .. " --menu"), { desc = "App launcher" })
hl.bind(M .. " + ALT + w", hl.dsp.exec_cmd(open .. " --wall"), { desc = "Choose a wallpaper" })
hl.bind(M .. " + ALT + n", hl.dsp.exec_cmd(moon .. " --force"), { desc = "Wallpaper for tonight's Moon" }) -- wallpaper for tonight's Moon
hl.bind(M .. " + ALT + x", hl.dsp.exec_cmd(open .. " --execute"), { desc = "Executer" })
hl.bind(M .. " + ALT + d", hl.dsp.exec_cmd(open .. " --android"), { desc = "Mount an Android device" })
hl.bind(M .. " + v", hl.dsp.exec_cmd(open .. " --clipboard"), { desc = "Clipboard history" })
hl.bind(M .. " + F8", hl.dsp.exec_cmd(open .. " --bluetooth"), { desc = "Bluetooth" })
hl.bind(M .. " + F2", hl.dsp.exec_cmd(open .. " --netmanager"), { desc = "Network manager" })
hl.bind(M .. " + ALT + slash", hl.dsp.exec_cmd(execute .. "/.mnts.sh"), { desc = "Mounts" })
hl.bind(M .. " + ALT + m", hl.dsp.exec_cmd(execute .. "/.mpd.sh"), { desc = "Music source (mpd)" })
hl.bind(M .. " + ALT + t", hl.dsp.exec_cmd(execute .. "/.gtt.sh --select"), { desc = "Translate: choose languages" })
hl.bind(M .. " + ALT + b", hl.dsp.exec_cmd(open .. " --buku"), { desc = "Bookmarks" })
hl.bind(M .. " + ALT + c", hl.dsp.exec_cmd(open .. " --cpu"), { desc = "CPU power profile" })
hl.bind(M .. " + ALT + k", hl.dsp.exec_cmd(open .. " --keyboard"), { desc = "Keyboard layout" })
hl.bind(M .. " + ALT + p", hl.dsp.exec_cmd(open .. " --powermenu"), { desc = "Power menu" })
hl.bind(M .. " + ALT + s", hl.dsp.exec_cmd(open .. " --screenshot"), { desc = "Screenshot" })
hl.bind(M .. " + Print", hl.dsp.exec_cmd(open .. " --screenshot --override full"), { desc = "Screenshot, full screen" })

-- ─────────────────────────────────────────────
-- Environment
-- ─────────────────────────────────────────────
-- ignore_mods: the lock being toggled is already in the modifier mask when binds are matched
hl.bind("Caps_Lock", hl.dsp.exec_cmd(execute .. "/.lock.sh --caps"), { ignore_mods = true, desc = "Caps Lock indicator" })
hl.bind("Num_Lock", hl.dsp.exec_cmd(execute .. "/.lock.sh --num"), { ignore_mods = true, desc = "Num Lock indicator" })
hl.bind(M .. " + Scroll_Lock", hl.dsp.exec_cmd("hyprlock"), { desc = "Lock the screen" })
hl.bind(M .. " + KP_Home", hl.dsp.exec_cmd(execute .. "/clean.sh --off"), { desc = "Clean mode off: effects back" })
hl.bind(M .. " + KP_End", hl.dsp.exec_cmd(execute .. "/clean.sh --on"), { desc = "Clean mode on: no effects" })
-- hl.bind(M .. " + ALT + h", hl.dsp.exec_cmd(execute .. "/waybar.sh --kill"), { desc = "Hide waybar" })
hl.bind(M .. " + ALT + h", hl.dsp.exec_cmd(execute .. "/waybar.sh --kill"), { desc = "Hide bar" })
-- hl.bind(M .. " + ALT + u", hl.dsp.exec_cmd(execute .. "/waybar.sh --start"), { desc = "Start waybar" })
hl.bind(M .. " + ALT + u", hl.dsp.exec_cmd(execute .. "/waybar.sh --start"), { desc = "Start bar" })
hl.bind(M .. " + SHIFT + t", hl.dsp.exec_cmd(execute .. "/.gtt.sh --extract"), { desc = "Translate text from the screen" })

-- ─────────────────────────────────────────────
-- Multimedia / Brightness  { locked = true } keeps them active on lockscreen
-- ─────────────────────────────────────────────
hl.bind(
	"XF86AudioRaiseVolume",
	hl.dsp.exec_cmd(waybar .. "/volume-control.sh --inc"),
	{ locked = true, repeating = true, desc = "Volume up" }
)
hl.bind(
	"XF86AudioLowerVolume",
	hl.dsp.exec_cmd(waybar .. "/volume-control.sh --dec"),
	{ locked = true, repeating = true, desc = "Volume down" }
)
hl.bind("XF86AudioMute", hl.dsp.exec_cmd(waybar .. "/volume-control.sh --mute"), { locked = true, repeating = true, desc = "Mute" })

hl.bind("XF86MonBrightnessUp", hl.dsp.exec_cmd(execute .. "/.brightness.sh --up"), { locked = true, repeating = true, desc = "Brightness up" })
hl.bind(
	"XF86MonBrightnessDown",
	hl.dsp.exec_cmd(execute .. "/.brightness.sh --down"),
	{ locked = true, repeating = true, desc = "Brightness down" }
)

hl.bind("F3", hl.dsp.exec_cmd("hyprctl hyprsunset temperature -500"), { repeating = true, desc = "Warmer screen" })
hl.bind("F4", hl.dsp.exec_cmd("hyprctl hyprsunset temperature +500"), { repeating = true, desc = "Cooler screen" })
hl.bind("F5", hl.dsp.exec_cmd("hyprctl hyprsunset identity"), { desc = "Reset the screen temperature" })

hl.bind(M .. " + F7", hl.dsp.exec_cmd("hyprpicker | wl-copy"), { desc = "Pick a colour" })
hl.bind(M .. " + z", hl.dsp.exec_cmd("woomer-focused"), { desc = "Zoom / flashlight" }) -- zoom / flashlight (hypr.woomer.enable)
-- kcaster, the keystroke overlay (hypr.kcaster.enable). It shows everything typed, so pause it for passwords.
hl.bind(M .. " + CTRL + k", hl.dsp.exec_cmd("pkill -x kcaster || kcaster"), { desc = "Show pressed keys on / off" })
hl.bind(M .. " + CTRL + SHIFT + k", hl.dsp.exec_cmd("kcaster --toggle-pause"), { desc = "Pause / resume showing keys" })
hl.bind(M .. " + XF86AudioMute", hl.dsp.exec_cmd(open .. " --soundmixer"), { desc = "Sound mixer" })
hl.bind(M .. " + F9", hl.dsp.exec_cmd(open .. " --soundcontrol"), { desc = "Sound control" })

hl.bind("XF86AudioPlay", hl.dsp.exec_cmd(media .. " --toggle"), { locked = true, desc = "Play / pause" })
hl.bind("XF86AudioStop", hl.dsp.exec_cmd(media .. " --stop"), { locked = true, desc = "Stop" })
hl.bind("XF86AudioNext", hl.dsp.exec_cmd(media .. " --next"), { locked = true, desc = "Next track" })
hl.bind("XF86AudioPrev", hl.dsp.exec_cmd(media .. " --previous"), { locked = true, desc = "Previous track" })

-- ─────────────────────────────────────────────
-- WM — window control
-- ─────────────────────────────────────────────
hl.bind(M .. " + CTRL + q", hl.dsp.window.kill(), { desc = "Kill the window" })
hl.bind(M .. " + CTRL + w", hl.dsp.window.close(), { desc = "Close the window" })
hl.bind(M .. " + CTRL + r", hl.dsp.exec_cmd("hyprctl reload"), { desc = "Reload Hyprland" })

-- Node states
hl.bind(M .. " + CTRL + f", hl.dsp.window.fullscreen(), { desc = "Fullscreen" })
hl.bind(M .. " + CTRL + t", hl.dsp.window.float({ action = "toggle" }), { desc = "Toggle floating" })
hl.bind(M .. " + CTRL + p", hl.dsp.window.pseudo(), { desc = "Pseudo-tile" })
hl.bind(M .. " + CTRL + l", hl.dsp.layout("togglesplit"), { desc = "Toggle the split direction" }) -- dwindle

-- Node flags
hl.bind(M .. " + CTRL + s", hl.dsp.window.pin(), { desc = "Pin (sticky)" }) -- sticky

-- Looks
hl.bind(M .. " + CTRL + y", hl.dsp.exec_cmd(window .. " --copy-size"), { desc = "Copy a window's size to another" }) -- click source, then target (floating)
hl.bind(M .. " + CTRL + b", hl.dsp.exec_cmd(window .. " --border"), { desc = "Toggle the window border" }) -- active window
hl.bind(M .. " + CTRL + g", hl.dsp.exec_cmd(window .. " --gaps"), { desc = "Toggle the workspace gaps" }) -- active workspace

--Hide / restore (niflveil plugin)
hl.bind(M .. " + CTRL + h", hl.dsp.exec_cmd("niflveil minimize"), { desc = "Hide the window" })
hl.bind(M .. " + CTRL + u", hl.dsp.exec_cmd("niflveil restore-last"), { desc = "Restore the last hidden window" })

-- ─────────────────────────────────────────────
-- Focus / Swap
-- ─────────────────────────────────────────────
hl.bind(M .. " + left", hl.dsp.focus({ direction = "left" }), { desc = "Focus left" })
hl.bind(M .. " + right", hl.dsp.focus({ direction = "right" }), { desc = "Focus right" })
hl.bind(M .. " + up", hl.dsp.focus({ direction = "up" }), { desc = "Focus up" })
hl.bind(M .. " + down", hl.dsp.focus({ direction = "down" }), { desc = "Focus down" })

hl.bind(M .. " + CTRL + left", hl.dsp.window.swap({ direction = "left" }), { desc = "Swap left" })
hl.bind(M .. " + CTRL + right", hl.dsp.window.swap({ direction = "right" }), { desc = "Swap right" })
hl.bind(M .. " + CTRL + up", hl.dsp.window.swap({ direction = "up" }), { desc = "Swap up" })
hl.bind(M .. " + CTRL + down", hl.dsp.window.swap({ direction = "down" }), { desc = "Swap down" })

-- Cycles
hl.bind(M .. " + Tab", hl.dsp.window.cycle_next(), { desc = "Next window" })
hl.bind(M .. " + SHIFT + Tab", hl.dsp.window.cycle_next({ next = false }), { desc = "Previous window" })
hl.bind(M .. " + CTRL + Tab", hl.dsp.window.swap({ next = true }), { desc = "Swap with the next window" })
hl.bind(M .. " + CTRL + SHIFT + Tab", hl.dsp.window.swap({ prev = true }), { desc = "Swap with the previous window" })

-- ─────────────────────────────────────────────
-- Workspaces
-- ─────────────────────────────────────────────
-- Switch last
hl.bind(M .. " + space", hl.dsp.focus({ workspace = "previous" }), { desc = "Last workspace" })

-- Directional
hl.bind(M .. " + comma", hl.dsp.focus({ workspace = "r-1" }), { desc = "Previous workspace" })
hl.bind(M .. " + period", hl.dsp.focus({ workspace = "r+1" }), { desc = "Next workspace" })
hl.bind(M .. " + ALT + comma", hl.dsp.focus({ workspace = "e-1" }), { desc = "Previous open workspace" })
hl.bind(M .. " + ALT + period", hl.dsp.focus({ workspace = "e+1" }), { desc = "Next open workspace" })
hl.bind(M .. " + SHIFT + comma", hl.dsp.window.move({ workspace = "r-1" }), { desc = "Move the window to the previous workspace" })
hl.bind(M .. " + SHIFT + period", hl.dsp.window.move({ workspace = "r+1" }), { desc = "Move the window to the next workspace" })

-- Switch + move to numbered workspaces 1-9
for i = 1, 9 do
	hl.bind(M .. " + " .. i, hl.dsp.focus({ workspace = i }), { desc = "Workspace " .. i })
	hl.bind(M .. " + CTRL + " .. i, hl.dsp.window.move({ workspace = i }), { desc = "Move the window to workspace " .. i })
end

-- ─────────────────────────────────────────────
-- Mouse — move / resize windows
-- ─────────────────────────────────────────────
hl.bind(M .. " + mouse:272", hl.dsp.window.drag(), { mouse = true, desc = "Move the window" })
hl.bind(M .. " + mouse:273", hl.dsp.window.resize(), { mouse = true, desc = "Resize the window" })
