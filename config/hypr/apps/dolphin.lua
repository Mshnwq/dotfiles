-- File manager (qt-theme.dolphin.enable)
local S = require("configs.shared")
local M, open = S.M, S.open

hl.bind(M .. " + SHIFT + e", hl.dsp.exec_cmd(open .. " --files"), { desc = "File manager" })
