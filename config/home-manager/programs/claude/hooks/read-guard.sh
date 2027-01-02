# PreToolUse on Read (../hooks.nix): refuse a whole-file read of a large text
# file. Exit 2 blocks the call and hands the message to Claude. Anything
# unexpected lets the read through.
max=60000 # bytes, roughly 15-20k tokens; Claude Code itself pages at 25k

file=$(jq -r '.tool_input
  | if (.offset // .limit // .pages) != null or .allow_large == true then empty
    else .file_path // empty end' 2>/dev/null) || exit 0
[[ -f $file ]] || exit 0
# Read shows these as images, pages or cells, so their size says nothing.
case ${file,,} in
*.png | *.jpg | *.jpeg | *.gif | *.webp | *.pdf | *.ipynb) exit 0 ;;
esac

size=$(stat -Lc %s -- "$file") || exit 0
((size > max)) || exit 0
echo "$file is $((size / 1000)) KB ($(wc -l <"$file") lines). Search it with rg, or Read a part with offset and limit." >&2
exit 2
