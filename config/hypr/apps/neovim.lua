-- Neovim (programs/neovim.nix)
local S = require("configs.shared")
local M, open = S.M, S.open

hl.bind(M .. " + ALT + v", hl.dsp.exec_cmd(open .. " --nvim"), { desc = "Neovim" })
