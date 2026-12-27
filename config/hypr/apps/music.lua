-- rmpc, cava and mpd (programs/music.nix)
local S = require("configs.shared")
local M, open, execute = S.M, S.open, S.execute

hl.bind(M .. " + m", hl.dsp.exec_cmd(open .. " --music"), { desc = "Music" })
hl.bind(M .. " + ALT + m", hl.dsp.exec_cmd(execute .. "/.mpd.sh"), { desc = "Music source (mpd)" })

S.term("MusicTerm", { 920, 540 })
S.term("CavaTerm", { 920, 480 }, { border_size = 0 })
