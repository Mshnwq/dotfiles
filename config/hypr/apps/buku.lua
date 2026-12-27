-- Bookmarks (auto, programs/default.nix)
local S = require("configs.shared")
local M, open = S.M, S.open

hl.bind(M .. " + ALT + b", hl.dsp.exec_cmd(open .. " --buku"), { desc = "Bookmarks" })
