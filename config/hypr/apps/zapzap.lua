-- WhatsApp (zapzap, programs/default.nix)
local S = require("configs.shared")

S.float("zap", "com.rtosta.zapzap")

-- Zap portal file-picker
hl.window_rule({
	name = "zap",
	match = { class = "com.rtosta.zapzap", title = "^Open$" },
	size = { 720, 480 },
	center = true,
})

-- ZapZap Download
hl.window_rule({
	name = "zapzap",
	match = { class = "com.rtosta.zapzap", title = "Download" },
	size = { 540, 360 },
	center = true,
})
