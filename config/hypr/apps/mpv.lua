-- mpv (programs/mpv)
local S = require("configs.shared")

for _, rule in ipairs({
	{ center = true, float = true },
	{ name = "mpv-video", match = { title = ".*\\.(mkv|mp4|m4v|wmv|avi|mov|webm)$" }, size = S.large },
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
