-- Values and helpers shared by configs/*.lua and apps/*.lua. Change them here only.
--   local S = require("configs.shared")
local S = {}

S.M = "SUPER" -- main modifier
S.home = os.getenv("HOME")
S.open = S.home .. "/.local/bin/OpenApps"
S.execute = S.home .. "/.local/bin/executer"
S.large = { 1080, 620 } -- usual size of a floating app

-- An app's main window: floating, S.large. `name` must be unique: Hyprland merges rules of one name.
function S.float(name, class)
	hl.window_rule({ name = name, match = { class = class }, float = true, size = S.large })
end

-- A terminal app opened by OpenApps (class FloaTerm, already floating). `extra`: more rule fields.
function S.term(title, size, extra)
	local rule = { match = { class = "FloaTerm", title = title }, size = size }
	for k, v in pairs(extra or {}) do
		rule[k] = v
	end
	hl.window_rule(rule)
end

return S
