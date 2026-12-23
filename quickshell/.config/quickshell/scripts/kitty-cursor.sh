#!/bin/sh
# kitty's cursor stays solid on a laptop's battery, and fades again on the charger (kitty.conf).
#   kitty-cursor.sh solid|fade
# kitty reads its settings again only when this changes something: that also puts back the
# text size of a window that was zoomed.
file="$HOME/.cache/theme/kitty-cursor.conf"
case "${1:-}" in
    solid) want="cursor_blink_interval 0" ;;
    fade)  want="# On the charger: as in kitty.conf" ;;
    *) echo "usage: kitty-cursor.sh solid|fade" >&2; exit 2 ;;
esac
if [ -f "$file" ]; then [ "$(cat "$file")" = "$want" ] && exit 0
elif [ "$1" = fade ]; then exit 0; fi
mkdir -p "${file%/*}" && printf '%s\n' "$want" >"$file.tmp" && mv "$file.tmp" "$file" || exit 1
pkill -USR1 -x -u "$(id -u)" kitty
exit 0
