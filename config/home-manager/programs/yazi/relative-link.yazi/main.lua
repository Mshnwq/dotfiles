--- @since 26.5.6
-- `link --relative` that resolves the source's folder as well as the destination's.
-- Yazi only resolves the destination folder, so with /home -> /var/home it writes
-- ../../../../home/... instead of ../file. Like `link`, it ignores a cut (`x`) yank,
-- keeps the yank, and picks a free name (file_1.ext) on a clash.

local get = ya.sync(function()
	local yanked = cx.yanked
	local from = {}
	if not yanked.is_cut then
		for _, url in pairs(yanked) do
			from[#from + 1] = tostring(url.path or url)
		end
	end
	local cwd = cx.active.current.cwd
	return from, tostring(cwd.path or cwd)
end)

-- $1: source, $2: destination folder. Resolves the source's folder, not the source itself,
-- so a link to a symlink still points at that symlink.
local script = [[
src="$(realpath -- "$(dirname -- "$1")")/$(basename -- "$1")" || exit 1
dir="$(realpath -- "$2")" || exit 1
name="$(basename -- "$1")"
case "$name" in
?*.*) stem="${name%.*}" ext=".${name##*.}" ;;
*) stem="$name" ext="" ;;
esac
n=0
while [ -e "$dir/$name" ] || [ -L "$dir/$name" ]; do
	n=$((n + 1))
	name="${stem}_$n$ext"
done
ln -sT -- "$(realpath -s --relative-to="$dir" -- "$src")" "$dir/$name"
]]

return {
	entry = function()
		local from, cwd = get()
		for _, src in ipairs(from) do
			local out, err = Command("sh"):arg({ "-c", script, "sh", src, cwd }):output()
			if err or not out.status.success then
				ya.notify({
					title = "Relative link",
					content = tostring(err or out.stderr),
					timeout = 5,
					level = "error",
				})
			end
		end
	end,
}
