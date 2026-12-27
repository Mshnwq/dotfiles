-- Firefox (programs/firefox)
local S = require("configs.shared")
local M, open = S.M, S.open

hl.bind(M .. " + b", hl.dsp.exec_cmd(open .. " --firefox"), { desc = "Firefox" })
hl.bind(M .. " + ALT + y", hl.dsp.exec_cmd(open .. " --firefox 'https://www.youtube.com/'"), { desc = "YouTube" })
hl.bind(M .. " + ALT + g", hl.dsp.exec_cmd(open .. " --github"), { desc = "GitHub" })
-- hl.bind(M .. " + ALT + c", hl.dsp.exec_cmd(open .. " --caishen"))

hl.window_rule({ match = { class = "firefox", title = "^Mozilla Firefox$" }, opacity = "0.8 override 0.9 override 1 override" })
