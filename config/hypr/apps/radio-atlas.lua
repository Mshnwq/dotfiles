-- Radio Atlas (programs/quickshell)
local S = require("configs.shared")
local M = S.M

hl.bind(M .. " + ALT + r", hl.dsp.exec_cmd("radio-atlas toggle"), { desc = "Radio Atlas" })
