-- newsboat (programs/news.nix)
local S = require("configs.shared")
local M, open = S.M, S.open

hl.bind(M .. " + n", hl.dsp.exec_cmd(open .. " --news"), { desc = "News" })
