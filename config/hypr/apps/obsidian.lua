-- Obsidian (programs/obsidian)
local S = require("configs.shared")

hl.window_rule({ match = { class = "md.obsidian.Obsidian", title = ".*Obsidian.*" }, workspace = "6" })

-- Obsidian settings window ("Settings - <vault> - Obsidian 1.15.1")
hl.window_rule({
	name = "obsidian-settings",
	match = { class = "^md\\.obsidian\\.Obsidian$", title = "^Settings - .+ - Obsidian [0-9.]+$" },
	size = S.large,
	center = true,
	float = true,
})
