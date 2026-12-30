#!/usr/bin/env bash
# The lock screen on a real compositor with a real password, in a container (docker): crashes,
# wrong passwords, monitors coming and going, idle and sleep. Run it for every change to locking.
#   tests/lock_e2e.sh [DIR]     DIR: a copy of the repo to test instead of this one
set -eu
repo="$(cd "${1:-$(dirname "$0")/..}" && pwd)"
work="$(mktemp -d)"
trap 'rm -rf -- "${work:?}"' EXIT
mkdir "$work/repo"; cp -R "$repo/quickshell" "$repo/settings" "$work/repo/"

cat >"$work/outside.sh" <<'O'
dnf -q -y install dnf5-plugins >/dev/null 2>&1; dnf -q -y copr enable lionheartp/Hyprland >/dev/null 2>&1
dnf -q -y install quickshell sway swayidle swaylock wtype grim util-linux procps-ng dbus-daemon python3 ImageMagick \
    google-noto-sans-cjk-vf-fonts jetbrains-mono-fonts passwd >/dev/null 2>&1 || { echo "FAIL installing packages"; exit 1; }
cp /usr/bin/sway /tmp/sway-nocap        # without the file capability, which a container can't give
useradd -m u; echo 'u:secret 1' | chpasswd 2>/dev/null
mkdir -p /tmp/rt /home/u/dotfiles /home/u/.cache/theme; cp -r /in/repo/. /home/u/dotfiles/
magick -size 320x180 gradient:'#301010-#102030' /home/u/.cache/theme/wallpaper_blur.jpg
echo '{"surface":"#0a0a0a","accent":"#d5b06f","container_radius":16,"outer_padding":14}' >/home/u/.cache/theme/theme.json
chown -R u /tmp/rt /home/u; chmod 700 /tmp/rt
su u -c "dbus-run-session -- bash /in/inside.sh"
O

cat >"$work/inside.sh" <<'I'
export XDG_RUNTIME_DIR=/tmp/rt WLR_BACKENDS=headless WLR_LIBINPUT_NO_DEVICES=1 WLR_RENDERER=pixman QT_QUICK_BACKEND=software LANG=C.UTF-8 HOME=/home/u
cd /home/u || exit 1
# The desktop is plain green, so any green on the screen means it shows.
printf 'output * bg #00ff00 solid_color\noutput HEADLESS-1 resolution 1920x1080\n' >/tmp/sc
/tmp/sway-nocap -c /tmp/sc >/tmp/sway.log 2>&1 & sleep 4
SWAYSOCK=$(ls /tmp/rt/sway-ipc.*); WAYLAND_DISPLAY=$(ls /tmp/rt | grep -E '^wayland-[0-9]+$'); export SWAYSOCK WAYLAND_DISPLAY QT_QPA_PLATFORM=wayland
C=/home/u/dotfiles/quickshell/.config/quickshell; L=$C/scripts/lock.sh; fails=0
green() { grim -t ppm /tmp/s.ppm 2>/dev/null && python3 -c "
d=open('/tmp/s.ppm','rb').read(); p=d.split(b'\n',3)[3]; n=sum(1 for i in range(0,len(p)-2,303) if p[i]<40 and p[i+1]>215 and p[i+2]<40); print(round(100*n/(len(p)/303)))"; }
state() { local g; g=$(green)
    if pgrep -x swaylock >/dev/null; then echo "swaylock, green $g"
    elif pgrep -f '^qs -p' >/dev/null; then echo "iro, green $g"
    else echo "unlocked, green $g"; fi; }
is() { local got; got=$(state); if [ "$got" = "$2" ]; then echo "ok   $1"; else echo "FAIL $1: expected $2, got $got"; fails=$((fails + 1)); fi; }
iro="iro, green 0"; sway="swaylock, green 0"; open="unlocked, green 100"
type() { wtype -k Shift_L -s 300 -k Escape -s 100 -d 30 "$1" -s 200 -k Return; sleep 4; }
lock() { timeout 20 "$L" || { echo "FAIL lock.sh failed"; fails=$((fails + 1)); }; sleep 1.2; }
out() { type "secret 1"; is "$1: the right password unlocks" "$open"; }

is "not locked at first" "$open"
lock; is "locks" "$iro"
lock; is "locking again changes nothing" "$iro"
type wrong; is "a wrong password" "$iro"
wtype -k Shift_L -s 300 -k Return; sleep 1; is "an empty password" "$iro"
out "after those"
lock; pkill -9 -f '^qs -p'; sleep .15; [ "$(green)" = 0 ] || { echo "FAIL killed: the desktop showed"; fails=$((fails + 1)); }
sleep 2; is "killed: swaylock takes over" "$sway"; type nope; is "killed: a wrong password" "$sway"; out killed
lock; pkill -TERM -f '^qs -p'; sleep 2; is "asked to end: swaylock takes over" "$sway"; out "asked to end"
lock; pkill -9 -f 'lock.sh --hold'; sleep 1; is "supervisor killed" "$iro"; out "supervisor killed"
cp $C/lock.qml /tmp/q; echo 'broken {' >>$C/lock.qml; lock; is "broken lock.qml: swaylock" "$sway"; out broken; cp /tmp/q $C/lock.qml
mv .cache/theme/theme.json /tmp/t; mv .cache/theme/wallpaper_blur.jpg /tmp/w; lock; is "no theme, no wallpaper" "$iro"; out "no theme"
mv /tmp/t .cache/theme/theme.json; mv /tmp/w .cache/theme/wallpaper_blur.jpg
ln -s gone .cache/theme/shown-wallpaper; lock; is "a tinted wallpaper that is gone" "$iro"; out "wallpaper gone"
rm .cache/theme/shown-wallpaper
lock; for _ in 1 2 3; do pkill -9 -f '^qs -p'; sleep .4; pkill -9 -x swaylock; sleep 1.2; done; is "both killed over and over" "$sway"; out "both killed"
swaymsg create_output >/dev/null; sleep 1; lock; is "two monitors" "$iro"
swaymsg create_output >/dev/null; sleep 1.5; is "a monitor plugged in" "$iro"
swaymsg output HEADLESS-2 unplug >/dev/null; sleep 1.5; is "a monitor unplugged" "$iro"; out monitors
setpriv --pdeathsig TERM swayidle -w timeout 2 "$L" before-sleep "$L --now" timeout 2 "touch /tmp/off" >/dev/null 2>&1 & sleep 5
is "idle" "$iro"; [ -e /tmp/off ] || { echo "FAIL idle: the screen wasn't turned off afterwards"; fails=$((fails + 1)); }
pkill -x swayidle; sleep 1; is "idle: swayidle ended" "$iro"; out idle
"$L" & sleep .25; timeout 20 "$L" --now || { echo "FAIL sleep during the fade"; fails=$((fails + 1)); }; is "sleep during the fade: locked when it returns" "$iro"; sleep 1; out "sleep during the fade"
timeout 20 "$L" --now; is "sleep" "$iro"; sleep 1; out sleep
mkdir -p /tmp/player; printf '#!/bin/sh\necho "$*" >>/tmp/played\nexec sleep 300\n' >/tmp/player/pw-play; chmod +x /tmp/player/pw-play
plain=$PATH; PATH=/tmp/player:$PATH
played() { if [ "$(grep -c unlock.flac /tmp/played 2>/dev/null)" = "$2" ]; then echo "ok   $1"; else echo "FAIL $1: $(cat /tmp/played 2>&1)"; fails=$((fails + 1)); fi; }
lock; type wrong; is "a sound player that hangs: still locked" "$iro"; [ ! -e /tmp/played ] || { echo "FAIL a sound while locked"; fails=$((fails + 1)); }
out "a sound player that hangs"; played "one sound for unlocking" 1
PATH=$plain
echo "== lock e2e failures: $fails"
[ "$fails" = 0 ]
I
docker run --rm --cap-add SYS_NICE -v "$work:/in:ro,z" registry.fedoraproject.org/fedora:latest sh /in/outside.sh
