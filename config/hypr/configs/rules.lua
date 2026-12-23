-- ============================================================
-- Window Rules  (converted from hyprlang → Lua / Hyprland 0.55+)
-- https://wiki.hypr.land/Configuring/Basics/Workspace-Rules/
-- https://wiki.hypr.land/Configuring/Basics/Window-Rules/
-- ============================================================

-- ── Workspace layout rules ───────────────────────────────────
hl.workspace_rule({ workspace = "2", layout = "master" })
hl.workspace_rule({ workspace = "6", layout = "master" })

-- ── Opacity ─────────────────────────────────────────────────
-- active / inactive / fullscreen
for _, rule in ipairs({
	{ match = { class = ".*" }, opacity = "1 override 1 override 1 override" },
	{ match = { class = "firefox", title = "^Mozilla Firefox$" }, opacity = "0.8 override 0.9 override 1 override" },
	{ match = { class = "org.pwmt.zathura" }, opacity = "0.9 override 0.95 override 1 override", float = true },
}) do
	hl.window_rule(rule)
end

-- ── Workspace assignments ─────────────────────────────────────
for _, rule in ipairs({
	{ match = { class = "InitTerm" }, workspace = "2" },
	{ match = { class = "discord" }, workspace = "4" },
	{ match = { class = "anki" }, workspace = "5" },
	{ match = { class = "md.obsidian.Obsidian", title = ".*Obsidian.*" }, workspace = "6" },
}) do
	hl.window_rule(rule)
end

-- ── Floating / size ───────────────────────────────────────────
-- "Desktop" apps: float with a comfortable default size
hl.window_rule({
	name = "desktops",
	match = {
		class = "org.(fkoehler.KTailctl|telegram.desktop|pulseaudio.pavucontrol|qbittorrent.qBittorrent|rncbc.qpwgraph|keepassxc.KeePassXC)",
	},
	float = true,
	size = { 1080, 620 },
})
hl.window_rule({
	name = "zap",
	match = {
		class = "com.rtosta.zapzap",
	},
	float = true,
	size = { 1080, 620 },
})
for _, rule in ipairs({
	-- KeePassXC password generator
	{
		name = "keepass",
		match = { class = "org.keepassxc.KeePassXC", title = "^Generate Password$" },
		size = { 540, 360 },
		center = true,
	},
	-- Zap portal file-picker
	{
		name = "zap",
		match = { class = "com.rtosta.zapzap", title = "^Open$" },
		size = { 720, 480 },
		center = true,
	},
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
	-- qBittorrent removal dialog
	{
		name = "qbittorrent",
		match = { class = "org.qbittorrent.qBittorrent", title = "^Remove.*$" },
		size = { 540, 360 },
		center = true,
	},
	-- Anki modal dialogs: float + centre
	{
		name = "anki",
		match = { class = "anki", title = "^(Options|Import).*$" },
		size = { 620, 620 },
		center = true,
	},
	--LMMS settings
	{
		match = { class = "lmms", title = "Settings" },
		size = { 640, 570 },
		float = true,
	},
	-- Obsidian settings window ("Settings - <vault> - Obsidian 1.15.1")
	{
		name = "obsidian-settings",
		match = { class = "^md\\.obsidian\\.Obsidian$", title = "^Settings - .+ - Obsidian [0-9.]+$" },
		size = { 1080, 620 },
		center = true,
		float = true,
	},
	-- ZapZap Download
	{
		name = "zapzap",
		match = { class = "com.rtosta.zapzap", title = "Download" },
		size = { 540, 360 },
		center = true,
	},
}) do
	hl.window_rule(rule)
end

-- ── mpv ─────────────────────────────────────────────────────
for _, rule in ipairs({
	{ center = true, float = true },
	{ name = "mpv-video", match = { title = ".*\\.(mkv|mp4|m4v|wmv|avi|mov|webm)$" }, size = { 1080, 620 } },
	{ name = "mpv-audio", match = { title = ".*\\.(m4a|mp3|aac)$" }, size = { 480, 480 } },
	-- Overrides the catch-all { float = true } above for image titles only.
	{
		name = "mpv-image",
		match = {
			title = ".*\\.([jJ][pP][eE]?[gG]|[pP][nN][gG]|[gG][iI][fF]|[wW][eE][bB][pP]|[bB][mM][pP]|[tT][iI][fF][fF]?|[aA][vV][iI][fF]|[jJ][xX][lL])$",
		},
		float = false,
		tile = true,
		center = false,
	},
}) do
	rule.match = rule.match or {}
	rule.match.class = "mpv"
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
for _, t in ipairs({
	{ "FloaTerm", { 720, 480 } },
	{ "ExecTerm", { 740, 480 } },
	{ "MusicTerm", { 920, 540 } },
	{ "SoundTerm", { 720, 480 } },
	{ "DiskTerm", { 860, 215 } },
	{ "FetchTerm", { 860, 600 } },
	{ "TopTerm", { 1080, 620 } },
	{ "K9Term", { 1080, 620 } },
	{ "TranTerm", { 1080, 620 } },
	{ "FileTerm", { 1080, 620 } },
	{ "CavaTerm", { 920, 480 } },
}) do
	local rule = { match = { class = "FloaTerm", title = t[1] }, size = t[2] }
	if t[1] == "FileTerm" then
		rule.workspace = "3"
	end
	if t[1] == "CavaTerm" then
		rule.border_size = 0
	end
	hl.window_rule(rule)
end

-- ── Layer rules ──────────────────────────────────────────────
hl.layer_rule({
	match = { namespace = "rofi" },
	dim_around = true,
})
hl.layer_rule({
	match = { namespace = "wlr_which_key" },
	dim_around = true,
})
hl.layer_rule({
	match = { namespace = "kcaster" },
	blur = true,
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
