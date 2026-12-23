-- syncplay.lua -- watch the current file in two synced mpv windows (programs/mpv).
--
-- `y`, the uosc button, or `script-message-to syncplay start`:
--   1. starts a local syncplay server and joins this window to it, as it is:
--      same file, same position, paused;
--   2. asks for extra mpv flags for the second window. Enter opens it (empty is
--      fine), Esc leaves it. Pressing again asks again.
--
-- The processes are in mpv-syncplay.sh; this side attaches the window to them.

local mp = require('mp')
local input = require('mp.input')
local utils = require('mp.utils')

-- join: session directory, set by mpv-syncplay for the second window
local opts = { helper = 'mpv-syncplay', key = 'y', join = '' }
require('mp.options').read_options(opts, 'syncplay')

local pid = tostring(utils.getpid())
local state = 'off' -- off, starting, on
local dir

-- Level 0: shown even with osd-level=0, which mpv.conf sets.
local function osd(text) mp.commandv('show-text', text, '4000', '0') end

local function report()
	mp.commandv('script-message-to', 'uosc', 'set', 'session', state == 'off' and 'no' or 'yes')
end

local function helper(...)
	mp.command_native_async({
		name = 'subprocess',
		args = { opts.helper, ... },
		playback_only = false,
		detach = true,
	}, function() end)
end

local function current_file()
	local path = mp.get_property('path')
	if not path or path:find('^%a[%w+.-]*://') then return path end
	return mp.command_native({ 'normalize-path', path })
end

local function ask()
	input.get({
		prompt = 'Second mpv, extra flags (Enter opens it, Esc cancels):',
		history_path = mp.command_native({ 'expand-path', '~~state/syncplay-flags' }),
		submit = function(flags)
			input.terminate()
			helper('open', dir, tostring(mp.get_property_number('time-pos', 0)), current_file(), flags)
			osd('opening the second mpv')
		end,
	})
end

-- syncplay-attach.py says this once the window is in the room.
mp.register_script_message('joined', function()
	state = 'on'
	report()
	-- After syncplay has set up its chat, which binds Enter as well.
	if opts.join == '' then mp.add_timeout(0.5, ask) end
end)

-- how: 'host' (new session) or 'join' (second window)
local function connect(how)
	state = 'starting'
	report()
	mp.set_property_bool('pause', true)
	mp.set_property('input-ipc-server', utils.join_path(dir, pid .. '.sock'))
	helper(how, dir, pid, how == 'host' and tostring(mp.get_property_number('time-pos', 0)) or nil)
	mp.add_timeout(20, function()
		if state ~= 'starting' then return end
		state = 'off'
		report()
		osd('syncplay: no answer, see ' .. dir)
	end)
end

local function start()
	if state == 'on' then return ask() end
	if state == 'starting' then return end
	if not current_file() then return osd('syncplay: nothing is playing') end

	local result = mp.command_native({
		name = 'subprocess',
		args = { 'mktemp', '-d', '--tmpdir=' .. (os.getenv('XDG_RUNTIME_DIR') or '/tmp'), 'mpv-syncplay.XXXXXX' },
		capture_stdout = true,
		playback_only = false,
	})
	if result.status ~= 0 then return osd('syncplay: no session directory') end
	dir = result.stdout:gsub('%s+$', '')
	osd('starting syncplay')
	connect('host')
end

if opts.join ~= '' then
	dir = opts.join
	local function once()
		mp.unregister_event(once)
		connect('join')
	end
	mp.register_event('file-loaded', once)
end

mp.add_key_binding(opts.key, 'start', start)
mp.register_script_message('start', start)
-- uosc toggle button (`toggle:group:session@syncplay`)
mp.register_script_message('set', start)
