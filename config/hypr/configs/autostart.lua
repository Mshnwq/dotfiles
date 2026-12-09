-- https://wiki.hypr.land/Configuring/Basics/Autostart/
local home = os.getenv("HOME")
local exec = home .. "/.local/bin/executer/"
hl.on("hyprland.start", function()
	hl.exec_cmd("cliphist wipe; wl-paste --watch cliphist store")
	for _, daemon in ipairs({
		"awww-daemon",
		"hyprsunset",
		"hypridle",
	}) do
		hl.exec_cmd(daemon)
	end
	for _, cmd in ipairs({
		"waybar.sh --bluetooth stop",
		"daemons.sh --syncthing stop",
		"clean.sh --off",
	}) do
		hl.exec_cmd(exec .. cmd)
	end
	-- Wallpaper follows the Moon: re-reads the sky hourly and only touches
	-- anything when the phase crosses into a different rule.  Rules live in
	-- ~/.config/dots/rices/<rice>/moon.conf; see `MoonWall --help`.
	-- hl.exec_cmd(home .. "/.local/bin/MoonWall --watch")
end)
