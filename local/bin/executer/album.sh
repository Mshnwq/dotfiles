#!/usr/bin/env bash
# Album Wal: use the playing track's cover art as the wallpaper.
#
# A wallpaper source like WallSelect and MoonWall, not a wal target: it writes
# rices/.wall and hands over to `wal.sh --all --wait`. No --options, so the
# Executer menu runs it as-is ("album").
set -uo pipefail

WALL="$HOME/.config/dots/rices/.wall"
OUT_DIR="$HOME/.cache/wal/album"

_fail() {
  echo "album: $1" >&2
  dunstify "Album Wal" "$1"
  exit 1
}

track="$(MediaControl --file)"
[[ -n $track ]] || _fail "No track playing"
track_file="$HOME/Music/$track"
track_dir="${track_file%/*}"
mkdir -p "$OUT_DIR"

# 1. Folder art next to the audio file.
cover="" out=""
shopt -s nullglob
for f in "$track_dir"/{cover,front}.{jpg,png} "$track_dir"/AlbumArt*.{jpg,png}; do
  [[ -f $f ]] || continue
  cover="$f"
  out="$OUT_DIR/$(sha256sum <<<"$track_dir" | cut -d' ' -f1).png"
  break
done
shopt -u nullglob

# 2. Fallback: the cover embedded in the audio file.
if [[ -z $cover ]]; then
  track_hash=$(sha256sum <<<"$track" | cut -d' ' -f1)
  tmp_cover="$OUT_DIR/${track_hash}_embedded.png"
  if ffmpeg -y -v error -i "$track_file" -an -map 0:v:0 -frames:v 1 \
    "$tmp_cover" 2>/dev/null && [[ -s $tmp_cover ]]; then
    cover="$tmp_cover"
    out="$OUT_DIR/$track_hash.png"
  fi
fi
[[ -n $cover ]] || _fail "No cover art found"

magick "$cover" -resize '1920x1080!' "$out" || _fail "Could not resize $cover"
echo "$out" >"$WALL"
exec "${BASH_SOURCE[0]%/*}/wal.sh" --all --wait
