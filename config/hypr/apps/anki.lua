-- Anki (programs/anki.nix)

hl.window_rule({ match = { class = "anki" }, workspace = "5" })

-- Anki modal dialogs: float + centre
hl.window_rule({
	name = "anki",
	match = { class = "anki", title = "^(Options|Import).*$" },
	size = { 620, 620 },
	center = true,
})
