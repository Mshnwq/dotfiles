-- Translator (programs/anki.nix)
local S = require("configs.shared")
local M, open, execute = S.M, S.open, S.execute

hl.bind(M .. " + t", hl.dsp.exec_cmd(open .. " --translate"), { desc = "Translate" })
hl.bind(M .. " + ALT + t", hl.dsp.exec_cmd(execute .. "/.gtt.sh --select"), { desc = "Translate: choose languages" })
hl.bind(M .. " + SHIFT + t", hl.dsp.exec_cmd(execute .. "/.gtt.sh --extract"), { desc = "Translate text from the screen" })

S.term("TranTerm", S.large)
