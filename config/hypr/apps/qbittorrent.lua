-- qBittorrent (nixpak.qbittorrent.enable)
local S = require("configs.shared")

S.float("qbittorrent-window", "org.qbittorrent.qBittorrent")

-- qBittorrent removal dialog
hl.window_rule({
	name = "qbittorrent",
	match = { class = "org.qbittorrent.qBittorrent", title = "^Remove.*$" },
	size = { 540, 360 },
	center = true,
})
