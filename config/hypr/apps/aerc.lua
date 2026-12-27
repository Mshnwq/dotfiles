-- Mail (programs/email/aerc.nix)
local S = require("configs.shared")
local M, open = S.M, S.open

hl.bind(M .. " + l", hl.dsp.exec_cmd(open .. " --mail"), { desc = "Mail" })
