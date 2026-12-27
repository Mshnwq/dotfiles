-- ============================================================
-- Window Rules  (converted from hyprlang → Lua / Hyprland 0.55+)
-- https://wiki.hypr.land/Configuring/Basics/Workspace-Rules/
-- https://wiki.hypr.land/Configuring/Basics/Window-Rules/
-- ============================================================

local S = require("configs.shared")

-- ── Workspace layout rules ───────────────────────────────────
hl.workspace_rule({ workspace = "2", layout = "master" })
hl.workspace_rule({ workspace = "6", layout = "master" })

-- ── Opacity ─────────────────────────────────────────────────
-- active / inactive / fullscreen
for _, rule in ipairs({
	{ match = { class = ".*" }, opacity = "1 override 1 override 1 override" },
	{ match = { class = "org.pwmt.zathura" }, opacity = "0.9 override 0.95 override 1 override", float = true },
}) do
	hl.window_rule(rule)
end

-- ── Workspace assignments ─────────────────────────────────────
for _, rule in ipairs({
	{ match = { class = "InitTerm" }, workspace = "2" },
}) do
	hl.window_rule(rule)
end

-- ── Floating / size ───────────────────────────────────────────
-- "Desktop" apps: float with a comfortable default size
S.float("desktops", "org.pulseaudio.pavucontrol")
for _, rule in ipairs({
	-- XDG portal file-picker
	{
		name = "xdg-desktop-portal-gtk",
		match = { class = "xdg-desktop-portal-gtk" },
		size = { 720, 480 },
		float = true,
	},
	-- Screen-share picker of xdg-desktop-portal-hyprland (OBS, Firefox)
	{
		name = "hyprland-share-picker",
		match = { class = "^hyprland-share-picker$" },
		center = true,
		float = true,
	},
}) do
	hl.window_rule(rule)
end

-- ── Terminal / blur rules ────────────────────────────────────
-- kitty: never float when launched as the main terminal
hl.window_rule({ match = { class = "^kitty$", title = "^kitty$" }, float = false })
-- Keep blur on for named terminals, even without focus
for _, class in ipairs({ ".*Term", "kitty", "alacritty" }) do
	hl.window_rule({ match = { class = class }, no_blur = false, no_focus = false })
end
-- Disable blur on everything that currently lacks focus
-- hl.window_rule({ match = { focus = false }, no_blur = true })

-- ── FloaTerm windows ─────────────────────────────────────────
hl.window_rule({ match = { class = "FloaTerm" }, float = true })
S.term("FloaTerm", { 720, 480 })
S.term("ExecTerm", { 740, 480 })
S.term("DiskTerm", { 860, 215 })
S.term("FetchTerm", { 860, 600 })
S.term("TopTerm", S.large)
S.term("FileTerm", S.large, { workspace = "3" })

-- ── Layer rules ──────────────────────────────────────────────
hl.layer_rule({
	match = { namespace = "rofi" },
	dim_around = true,
})
hl.layer_rule({
	match = { namespace = "wlr_which_key" },
	dim_around = true,
})

-- ── Misc / global rules ──────────────────────────────────────
-- Suppress maximize requests from every app
hl.window_rule({
	name = "suppress-maximize-events",
	match = { class = ".*" },
	suppress_event = "maximize",
})

-- Fix XWayland drag-and-drop ghost windows
hl.window_rule({
	name = "fix-xwayland-drags",
	match = {
		fullscreen = false,
		xwayland = true,
		float = true,
		class = "^$",
		title = "^$",
		pin = false,
	},
	no_focus = true,
})

-- hyprland-run: pin to bottom-left corner
hl.window_rule({
	name = "move-hyprland-run",
	match = { class = "hyprland-run" },
	move = { 20, "monitor_h-120" },
	float = true,
})

-- WeChat (XWayland): the app declares tight X11 size hints -- the main window
-- is min 729x651 / max 1280x696, and the login window is a fixed 420x570.
-- Hyprland honours those, so the window cannot be tiled into any slot narrower
-- than 729px (half of a 1280 logical desktop is 640) and fullscreen is capped
-- at 696px tall. Drop both constraints so normal tiling/fullscreen works.
-- hl.window_rule({
-- 	name = "wechat-unlock-size",
-- 	match = { class = "^(wechat)$" },
-- 	no_max_size = true,
-- 	min_size = { 200, 200 },
-- })
