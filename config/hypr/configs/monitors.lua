hl.monitor({
	output = "eDP-1",
	mode = "preferred", -- was 1920x1080@60; the panel's real mode is 60.06 Hz (startup timing test)
	position = "auto",
	scale = "auto",
})

-- eDP-1 is 1920x1080 at scale 1.5, so the logical desktop is 1280x720.
-- By default XWayland apps render at 1280x720 and Hyprland upscales the result
-- 1.5x to fill the panel -- that upscale is what makes X11 apps look blurry.
-- force_zero_scaling makes them render at native 1920x1080 instead (sharp).
-- Trade-off: apps that are not DPI-aware will draw their UI at ~67% size.
hl.config({
	xwayland = {
		force_zero_scaling = true,
	},
})
