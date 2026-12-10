-- Open audio and images with a transparent window; videos stay opaque.
--
-- mpv decides when it creates the window whether it has an alpha channel, and
-- only a window that started with one can be made transparent later. A
-- profile-cond auto-profile is applied too late for that (tested: the window
-- still opened opaque), so this runs in on_preloaded, before the video output
-- exists. Afterwards `P` toggles live: apply-profile transparent [restore].
local function has_real_video()
    for _, track in ipairs(mp.get_property_native("track-list", {})) do
        if track.type == "video" and not track.albumart and not track.image then
            return true
        end
    end
    return false
end

mp.add_hook("on_preloaded", 40, function()
    local transparent = mp.get_property("background") == "none"
    if has_real_video() then
        if transparent then
            mp.commandv("apply-profile", "transparent", "restore")
        end
    elseif not transparent then
        mp.commandv("apply-profile", "transparent")
    end
end)
