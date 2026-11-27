#!/usr/bin/env bash
# Regenerates theme/default-wallpaper.png: a soft radial gradient built from the
# default theme base in colors.json. It's the wallpaper shipped to new installs
# (anyone can redistribute it), used until the user adds their own to ~/Wallpapers.
set -euo pipefail
here="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
read -r bg mid < <(python3 - "$here/colors.json" <<'PY'
import json, sys
c = json.load(open(sys.argv[1]))
base = c["bases"][c["default"]["base"]]
print(base["background"].lstrip("#"), base["surface_variant"].lstrip("#"))
PY
)
# Neutral greys compress far better as a grayscale PNG (~2 MB vs ~5.5 MB).
fmt=rgb24
if [ "${bg:0:2}" = "${bg:2:2}" ] && [ "${bg:2:2}" = "${bg:4:2}" ] &&
   [ "${mid:0:2}" = "${mid:2:2}" ] && [ "${mid:2:2}" = "${mid:4:2}" ]; then
  fmt=gray
fi
# Light noise dithers away the banding rings an 8-bit dark gradient shows.
ffmpeg -hide_banner -loglevel error -y -f lavfi \
  -i "gradients=s=3840x2160:type=radial:n=2:c0=0x${mid}:c1=0x${bg}:x0=1920:y0=1080:x1=0:y1=0" \
  -frames:v 1 -vf "noise=alls=2:allf=u" -pix_fmt "$fmt" "$here/default-wallpaper.png"
echo "wrote $here/default-wallpaper.png"
