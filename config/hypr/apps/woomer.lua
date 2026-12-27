-- Screen zoom and flashlight (hypr.woomer.enable)
local S = require("configs.shared")
local M = S.M

hl.bind(M .. " + z", hl.dsp.exec_cmd("woomer-focused"), { desc = "Zoom / flashlight" })
