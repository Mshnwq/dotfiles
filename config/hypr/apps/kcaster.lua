-- Keystroke overlay (hypr.kcaster.enable). It shows everything typed, so pause it for passwords.
local S = require("configs.shared")
local M = S.M

hl.bind(M .. " + CTRL + k", hl.dsp.exec_cmd("pkill -x kcaster || kcaster"), { desc = "Show pressed keys on / off" })
hl.bind(M .. " + CTRL + SHIFT + k", hl.dsp.exec_cmd("kcaster --toggle-pause"), { desc = "Pause / resume showing keys" })

hl.layer_rule({
	match = { namespace = "kcaster" },
	blur = true,
})
