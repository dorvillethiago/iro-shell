#!/usr/bin/env bash
# Iro in a virtual machine with a window, to try by hand what a new user gets: a clean Fedora,
# this tree's files (uncommitted ones too), and nothing else from this computer.
#   tests/vm.sh new      a clean Fedora in a window, where you run Iro's installer yourself
#   tests/vm.sh new --installed    the same with Iro already installed, every answer its default
#   tests/vm.sh start    open it again, as you left it (the user and the password are both iro)
#   tests/vm.sh reset    go back to how "new" left it, to install or try again
#   tests/vm.sh paste    type your clipboard's text into its window (plain text, US keyboard)
#   tests/vm.sh sync     copy this tree into the running machine; QuickShell reloads by itself
#   tests/vm.sh ssh [COMMAND]    a shell in it, or one command
#   tests/vm.sh stop     shut it down
#   tests/vm.sh delete   remove it, and the downloaded Fedora image
# It plays sound but hears nothing: VM_MIC=1 connects your microphone.
# VM_MEMORY (4G), VM_CPUS (4), VM_PORT (2222) and VM_DISPLAY (gtk,gl=on) change how it starts.
set -euo pipefail

FEDORA_IMAGE=https://dl.fedoraproject.org/pub/fedora/linux/releases/45/Cloud/x86_64/images/Fedora-Cloud-Base-Generic-45-1.4.x86_64.qcow2
FEDORA_SHA256=50bdc5e70f6a24f540932d15411c1c6ae9fcfa40fb990d876d83c5cc823b2ad0
# virtio-vga-gl needs virtio-gpu-gl but doesn't bring it: QEMU then crashes without a word.
PACKAGES=(qemu-system-x86-core qemu-img qemu-ui-gtk qemu-ui-opengl qemu-device-display-virtio-vga-gl
    qemu-device-display-virtio-gpu-gl qemu-audio-pipewire)

repo="$(cd "$(dirname "$0")/.." && pwd)"
dir="${XDG_CACHE_HOME:-$HOME/.cache}/iro-vm"
port="${VM_PORT:-2222}"
# base: Fedora as downloaded. saved: what "new" changed. disk: what you changed since.
base="$dir/base.qcow2" saved="$dir/saved.qcow2" disk="$dir/disk.qcow2"

die() { echo "$*" >&2; exit 1; }
say() { echo "==> $*"; }

running() { [ -S "$dir/qmp" ] && qmp query-status >/dev/null 2>&1; }

# One QEMU command.
qmp() {
    python3 - "$dir/qmp" "$1" <<'PY'
import json, socket, sys
s = socket.socket(socket.AF_UNIX); s.settimeout(10); s.connect(sys.argv[1]); f = s.makefile("rw")
f.readline()
for command in ("qmp_capabilities", sys.argv[2]):
    f.write(json.dumps({"execute": command}) + "\n"); f.flush()
    while True:
        answer = json.loads(f.readline())
        if "error" in answer: sys.exit(answer["error"]["desc"])
        if "return" in answer: break
PY
}

guest() { login iro "$@"; }
login() {   # login USER [COMMAND]
    local user="$1"; shift
    ssh -q -i "$dir/key" -p "$port" -o StrictHostKeyChecking=no -o UserKnownHostsFile=/dev/null \
        -o IdentitiesOnly=yes -o ConnectTimeout=5 "$user@127.0.0.1" "$@"
}

boot() {   # boot DISK [hidden]
    local audio=none sound=hda-output screen=(-device "virtio-vga-gl,xres=1600,yres=900" -display "${VM_DISPLAY:-gtk,gl=on}")
    [ "${2:-}" = hidden ] && screen=(-device virtio-vga -display none)
    [ -S "${XDG_RUNTIME_DIR:-/nonexistent}/pipewire-0" ] && audio=pipewire
    [ "${VM_MIC:-0}" = 1 ] && sound=hda-duplex
    rm -f "$dir/qmp"
    setsid qemu-system-x86_64 -name "Iro test" -machine q35,accel=kvm -cpu host \
        -smp "${VM_CPUS:-4}" -m "${VM_MEMORY:-4G}" \
        -drive "file=$1,if=virtio,discard=unmap" \
        -drive "driver=vvfat,dir=$dir/seed,label=CIDATA,read-only=on,if=virtio" \
        -nic "user,model=virtio-net-pci,hostfwd=tcp:127.0.0.1:$port-:22" \
        "${screen[@]}" \
        -device virtio-tablet-pci -device virtio-rng-pci \
        -audiodev "$audio,id=sound" -device ich9-intel-hda -device "$sound,audiodev=sound" \
        -serial "file:$dir/console.log" -qmp "unix:$dir/qmp,server=on,wait=off" \
        >"$dir/qemu.log" 2>&1 </dev/null &
    local pid=$!
    for _ in $(seq 50); do running && return; kill -0 "$pid" 2>/dev/null || break; sleep .2; done
    cat "$dir/qemu.log" >&2; die "the machine didn't start"
}

wait_ssh() {
    for _ in $(seq 60); do guest true 2>/dev/null && return; running || die "the machine stopped"; sleep 2; done
    die "the machine started but doesn't answer; its boot messages are in $dir/console.log"
}

stop() {
    running || return 0
    login root systemctl poweroff 2>/dev/null || qmp system_powerdown || true
    for _ in $(seq 60); do running || return 0; sleep 1; done
    die "it didn't shut down in a minute; close its window to turn it off"
}

copy_tree() {
    tar -C "$repo" --exclude-vcs-ignores --exclude=.git --exclude=.claude --exclude=.superpowers -cf - . |
        guest 'mkdir -p ~/dotfiles && tar -C ~/dotfiles -xf -'
}

fresh_disk() { rm -f "$disk"; qemu-img create -q -f qcow2 -b "$saved" -F qcow2 "$disk"; }

make_seed() {
    mkdir -p "$dir/seed"
    [ -f "$dir/key" ] || ssh-keygen -q -t ed25519 -N '' -C iro-vm -f "$dir/key"
    printf 'instance-id: iro-vm\nlocal-hostname: iro-vm\n' >"$dir/seed/meta-data"
    cat >"$dir/seed/user-data" <<SEED
#cloud-config
users:
  - name: iro
    groups: [wheel, video, input]
    shell: /bin/bash
    lock_passwd: false
    plain_text_passwd: iro
    ssh_authorized_keys: ["$(cat "$dir/key.pub")"]
  - name: root
    ssh_authorized_keys: ["$(cat "$dir/key.pub")"]
disable_root: false
write_files:
  - path: /etc/sudoers.d/iro-vm-install   # gone before you see it: sudo asks, as it does for users
    content: |
      Defaults:iro verifypw=any
      iro ALL=(ALL) NOPASSWD: ALL
  - path: /etc/issue.d/iro-vm.issue
    content: |

      Log in as iro, password iro (it stays hidden while you type).

  - path: /etc/profile.d/zz-iro-vm.sh
    content: |
      if [ "\$XDG_SEAT" = seat0 ] && [ -z "\$WAYLAND_DISPLAY" ] && ! command -v niri-session >/dev/null; then
        printf '\nA clean Fedora, with Iro in ~/dotfiles. Install it as a new user would:\n\n    ~/dotfiles/install.sh\n\n'
        printf 'It asks for your password: iro. Then do what it says at the end.\n\n'
      fi
      # Iro is there: start it if "new --installed" put it there, or else say how, as the installer did.
      # kmscon, Fedora 45's console, keeps the graphics card unless its own launcher starts the desktop.
      if [ "\$XDG_SEAT" = seat0 ] && [ -z "\$WAYLAND_DISPLAY" ] && command -v niri-session >/dev/null; then
        start=niri-session
        if command -v kmscon-launch-gui >/dev/null; then start="kmscon-launch-gui niri-session"; fi
        if [ -e /etc/iro-vm-autostart ]; then exec \$start -l; fi
        printf '\nIro is installed. Start it with:\n\n    %s\n\n' "\$start"
      fi
SEED
}

new() {   # new [--installed]
    case "${1:-}" in ''|--installed) ;; *) die "new takes only --installed" ;; esac
    if running; then die "it's open: tests/vm.sh stop first"; fi
    local making="$dir/making.qcow2"
    mkdir -p "$dir"
    if ! echo "$FEDORA_SHA256  $base" | sha256sum -c --status 2>/dev/null; then
        say "Downloading Fedora (580 MB, only this once)"
        curl -fL --progress-bar -o "$base.part" "$FEDORA_IMAGE"
        echo "$FEDORA_SHA256  $base.part" | sha256sum -c --status || { rm -f "$base.part"; die "the download doesn't match its checksum"; }
        mv "$base.part" "$base"
    fi
    make_seed
    rm -f "$disk" "$saved" "$making"
    qemu-img create -q -f qcow2 -b "$base" -F qcow2 "$making" 20G
    trap 'echo; qmp quit; die "Stopped. Start over with: tests/vm.sh new"' INT
    say "Preparing a clean Fedora: about a minute. Its window opens when it's ready"
    boot "$making" hidden
    work prepare
    if [ "${1:-}" = --installed ]; then
        say "Installing Iro with the default answers: 5 to 10 minutes"
        work install_iro
        login root touch /etc/iro-vm-autostart
    fi
    login root rm /etc/sudoers.d/iro-vm-install
    stop
    mv "$making" "$saved"
    fresh_disk
    trap - INT
    start
}

prepare() {
    wait_ssh
    login root cloud-init status --wait || true
    # What a desktop Fedora has and the cloud image doesn't.
    login root 'dnf install -y -q tar mesa-dri-drivers "kernel-modules-$(uname -r)"' && copy_tree
}

install_iro() { guest 'cd ~/dotfiles && ./install.sh --yes --accept-system'; }

# Runs a function with its output in a log and its progress on one line.
work() {
    "$1" >"$dir/work.log" 2>&1 &
    if ! progress $!; then
        tail -n 25 "$dir/work.log" >&2
        die "That failed. All of it is in $dir/work.log; tests/vm.sh ssh looks inside the machine."
    fi
}

# One line that keeps moving until PID ends: the installer's step, dnf's count, the time so far.
progress() {
    local pid="$1" began=$SECONDS step count line
    while kill -0 "$pid" 2>/dev/null; do
        if [ -t 1 ]; then
            step="$(sed -n 's/^━━ //p' "$dir/work.log" | tail -n 1)"
            line="${step:-Working}"
            if [ "$step" = Packages ]; then
                count="$(guest 'tail -c 2000 ~/.cache/dotfiles/install.log' 2>/dev/null | grep -aoE '^\[ *[0-9]+/[0-9]+\] [A-Z]?' | tail -n 1)" || true
                # dnf counts twice: first the downloads, then the installing.
                case "$count" in
                    '') ;;
                    *' '[IURPV]) line="Installing packages, ${count%]*}]" ;;
                    *) line="Downloading packages, ${count%]*}]" ;;
                esac
            fi
            printf '\r\e[K    %s · %d:%02d' "$line" $(((SECONDS - began) / 60)) $(((SECONDS - began) % 60))
        fi
        sleep 1
    done
    if [ -t 1 ]; then printf '\r\e[K'; fi
    wait "$pid"
}

start() {
    [ -f "$disk" ] || die "there is no machine yet: tests/vm.sh new"
    if running; then die "it's already open"; fi
    boot "$disk"
    say "Its window is open. Log in there as iro, password iro; it tells you what's next."
    say "Ctrl+Alt+G in the window gives it all your keys, Super too, and again takes them back."
}

# Types the clipboard's text into the machine, as its keyboard would: the text console has no clipboard.
paste() {
    local text; text="$(wl-paste --no-newline --type text)" || die "there is no text in your clipboard"
    PASTE="$text" python3 - "$dir/qmp" <<'PY'
import json, os, socket, string, sys, time
plain = {" ": "spc", "\n": "ret", "\t": "tab", "-": "minus", "=": "equal", "[": "bracket_left", "]": "bracket_right",
         ";": "semicolon", "'": "apostrophe", "`": "grave_accent", "\\": "backslash", ",": "comma", ".": "dot", "/": "slash"}
plain.update({c: c for c in string.ascii_lowercase + string.digits})
shifted = dict(zip('_+{}:"~|<>?)!@#$%^&*(', "-=[];'`\\,./0123456789"))
shifted.update(zip(string.ascii_uppercase, string.ascii_lowercase))
text = os.environ["PASTE"]
odd = sorted({c for c in text if c not in plain and c not in shifted})
if odd: sys.exit("can't type: " + " ".join(odd))
s = socket.socket(socket.AF_UNIX); s.settimeout(10); s.connect(sys.argv[1]); f = s.makefile("rw")
f.readline()
def send(command, **arguments):
    f.write(json.dumps({"execute": command, "arguments": arguments}) + "\n"); f.flush()
    while True:
        answer = json.loads(f.readline())
        if "error" in answer: sys.exit(answer["error"]["desc"])
        if "return" in answer: return
send("qmp_capabilities")
for c in text:
    keys = ["shift", plain[shifted[c]]] if c in shifted else [plain[c]]
    send("send-key", keys=[{"type": "qcode", "data": k} for k in keys], **{"hold-time": 10})
    time.sleep(.03)
PY
}

need() {
    local missing=() p
    for p in "${PACKAGES[@]}"; do rpm -q "$p" >/dev/null || missing+=("$p"); done
    [ ${#missing[@]} -eq 0 ] || die "QEMU isn't all there. Install it with: sudo dnf install ${missing[*]}"
    [ -w /dev/kvm ] || die "/dev/kvm isn't usable: turn on virtualization in the firmware settings"
}

case "${1:-}" in
    new)    need; new "${2:-}" ;;
    start)  need; start ;;
    paste)  running || die "it isn't running: tests/vm.sh start"; paste ;;
    sync)   running || die "it isn't running: tests/vm.sh start"; copy_tree; say "Copied" ;;
    reset)  need; [ -f "$saved" ] || die "there is no machine yet: tests/vm.sh new"
            stop; fresh_disk; say "Back to how \"new\" left it: tests/vm.sh start" ;;
    ssh)    shift; guest "$@" ;;
    stop)   stop ;;
    delete) stop; rm -rf -- "${dir:?}" ;;
    *)      sed -n '2,/^set /{/^set /d;s/^# \{0,1\}//;p}' "$0"; [ -z "${1:-}" ] || exit 1 ;;
esac
