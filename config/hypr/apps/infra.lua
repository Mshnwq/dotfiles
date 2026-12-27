-- k9s and lazydocker (programs/infra.nix)
local S = require("configs.shared")
local M, open = S.M, S.open

hl.bind(M .. " + ALT + 9", hl.dsp.exec_cmd(open .. " --k9s"), { desc = "k9s" })
hl.bind(M .. " + ALT + l", hl.dsp.exec_cmd(open .. " --lazydocker"), { desc = "lazydocker" })

S.term("K9Term", S.large)
