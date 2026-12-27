-- pulsemixer and qpwgraph (daw, programs/default.nix)
local S = require("configs.shared")
local M, open = S.M, S.open

hl.bind(M .. " + XF86AudioMute", hl.dsp.exec_cmd(open .. " --soundmixer"), { desc = "Sound mixer" })

S.term("SoundTerm", { 720, 480 })
S.float("qpwgraph-window", "org.rncbc.qpwgraph")
