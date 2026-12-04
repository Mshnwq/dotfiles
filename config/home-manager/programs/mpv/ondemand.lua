-- ondemand.lua -- mpv scripts that stay off until asked for (programs/mpv).
--
-- Some scripts are wanted now and then but cost something on every file
-- once loaded: mpvacious spawns two extra mpv processes and polls AnkiConnect
-- with curl; videoclip probes mpv, ffmpeg and xdg-user-dir. So they are not
-- given to mpv at startup. This script turns one on in the current window:
--
--   * its own menu key (from ondemand.json), e.g. `a` for mpvacious: the
--     first press turns it on, after that the key belongs to the script;
--   * the uosc controls button `toggle:<icon>:ondemand-<name>@ondemand`;
--   * `script-message-to ondemand load <name>` (input.conf, IPC).
--
-- mpv has no command to unload a script, so "on" lasts until the window
-- closes; every new window starts with them off.
--
-- Both scripts set themselves up on `file-loaded`, which has already fired
-- by the time anyone asks. So after loading one, the current file is opened
-- again at the same position, and the script sees that event.

local mp = require('mp')
local msg = require('mp.msg')
local utils = require('mp.utils')

-- { <name> = { path = <script file or dir>, key = <key or nil> } }
local scripts = {}
do
	local path = mp.find_config_file('script-opts/ondemand.json')
	local file = path and io.open(path)
	if not file then
		msg.error('script-opts/ondemand.json not found, nothing to load')
		return
	end
	scripts = utils.parse_json(file:read('*a')) or {}
	file:close()
end

local loaded = {}
local resume_at = nil

-- Level 0: shown even with osd-level=0, which mpv.conf sets.
local function osd(text) mp.commandv('show-text', text, '3000', '0') end

-- uosc draws the button as active when the value is "yes".
local function report(name)
	mp.commandv('script-message-to', 'uosc', 'set', 'ondemand-' .. name, loaded[name] and 'yes' or 'no')
end

-- Same playlist entry, same position. Idle mpv needs nothing: the next
-- file-loaded reaches the new script anyway.
local function reopen_current_file()
	if not mp.get_property('path') then return end
	resume_at = mp.get_property_number('time-pos')
	mp.commandv('playlist-play-index', 'current')
end

-- file-local, so the start position applies to the reopened file only.
mp.add_hook('on_load', 50, function()
	if resume_at then
		mp.set_property('file-local-options/start', tostring(resume_at))
		resume_at = nil
	end
end)

local bind

local function load(name)
	local script = scripts[name]
	if not script then
		msg.error('not an on-demand script: ' .. tostring(name))
		return
	end
	if loaded[name] then
		osd(name .. ' stays on until this window closes')
		report(name)
		return
	end
	-- Hand the key over: the script binds the same one for its menu.
	if script.key then mp.remove_key_binding('ondemand-' .. name) end
	local result, err = mp.command_native({ 'load-script', script.path })
	if not result then
		osd('could not load ' .. name .. ': ' .. tostring(err))
		bind(name)
		return
	end
	loaded[name] = true
	msg.info('loaded ' .. name)
	report(name)
	reopen_current_file()
	osd(name .. ' on' .. (script.key and (', ' .. script.key .. ' opens its menu') or ''))
end

bind = function(name)
	local key = scripts[name].key
	if key then mp.add_key_binding(key, 'ondemand-' .. name, function() load(name) end) end
end

for name in pairs(scripts) do bind(name) end

mp.register_script_message('load', load)

-- uosc toggle buttons owned by this script send `set ondemand-<name> yes|no`.
-- Either way the answer is to load it (or say it is already on).
mp.register_script_message('set', function(prop)
	local name = prop and prop:match('^ondemand%-(.+)$')
	if name then load(name) end
end)
