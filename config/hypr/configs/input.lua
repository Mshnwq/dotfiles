-- https://wiki.hypr.land/Configuring/Basics/Variables/#input
hl.config({
	input = {
		kb_options = "caps:swapescape", -- grp:alt_caps_toggle # idk this broke my kitty
		numlock_by_default = true,
		follow_mouse = 1,
		sensitivity = 0.175, -- -1.0 - 1.0, 0 means no modification.
		touchpad = {
			natural_scroll = true,
		},
	},
})

-- https://wiki.hypr.land/Configuring/Basics/Variables/#gestures
-- gestures {
--     workspace_swipe_use_r = true
-- }
-- 3-finger workspace swipe: the swipe-live plugin (config/home-manager/pkgs/hypr-swipe-live)
-- keeps the previewed workspace live and wraps between the first and last one. Without it
-- (not switched yet, or built for another Hyprland) this is the built-in swipe.
local function register_workspace_swipe()
	local path = (os.getenv("XDG_CONFIG_HOME") or os.getenv("HOME") .. "/.config") .. "/hypr/plugins/swipe-live.so"
	local file = io.open(path, "r")
	if file then
		file:close()
		hl.plugin.load(path)
		-- The first pass only queues the load; Hyprland then reloads the config with it present.
		if hl.plugin.swipe_live and hl.plugin.swipe_live.enable(3) then
			return
		end
	end
	hl.gesture({ fingers = 3, direction = "horizontal", action = "workspace" })
end
register_workspace_swipe()

local function register_gestures()
  -- stylua: ignore start
	local gestures = {
    -- 3-finger up/down: niflveil restore / minimise. These used to come from the
    -- libinput-gestures daemon (a Python process + a raw libinput reader, ~13 MB);
    -- Hyprland's native gestures do the same with no extra process.
		{ 3, "up", function() hl.dispatch(hl.dsp.exec_cmd("niflveil restore-last")) end },
		{ 3, "down", function() hl.dispatch(hl.dsp.exec_cmd("niflveil minimize")) end },
		{ 4, "up", function() hl.dispatch(hl.dsp.window.fullscreen({ action = "toggle" })) end },
		{ 4, "down", function() hl.dispatch(hl.dsp.window.float({ action = "toggle" })) end },
	}
	-- stylua: ignore end
	for _, g in ipairs(gestures) do
		hl.gesture({ fingers = g[1], direction = g[2], action = g[3] })
	end
end
register_gestures()

-- https://wiki.hypr.land/Configuring/Advanced-and-Cool/Devices/
hl.device({
	name = "at-translated-set-2-keyboard",
	resolve_binds_by_sym = 0,
})
