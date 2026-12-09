-- https://wiki.hypr.land/Configuring/Advanced-and-Cool/Environment-variables/
for k, v in pairs({
	XCURSOR_THEME = "Catppuccin Mocha Pywal",
	XCURSOR_SIZE = 18,
	HYPRCURSOR_THEME = "Catppuccin Mocha Pywal",
	HYPRCURSOR_SIZE = 18,
	QT_QPA_PLATFORMTHEME = "qt6ct",
	QT_STYLE_OVERRIDE = "kvantum",
	XDG_SESSION_TYPE = "wayland",
	XDG_CURRENT_DESKTOP = "Hyprland",
	-- No accessibility bus: stops GTK3 (atk-bridge) and GTK4 apps from
	-- D-Bus-activating at-spi-bus-launcher + at-spi2-registryd. Remove these
	-- two if a screen reader or other assistive tech is ever needed.
	NO_AT_BRIDGE = 1,
	GTK_A11Y = "none",
}) do
	hl.env(k, v)
end
