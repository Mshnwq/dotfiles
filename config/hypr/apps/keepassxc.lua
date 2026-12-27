-- KeePassXC (programs/pass.nix)
local S = require("configs.shared")

S.float("keepassxc-window", "org.keepassxc.KeePassXC")

-- KeePassXC password generator
hl.window_rule({
	name = "keepass",
	match = { class = "org.keepassxc.KeePassXC", title = "^Generate Password$" },
	size = { 540, 360 },
	center = true,
})
