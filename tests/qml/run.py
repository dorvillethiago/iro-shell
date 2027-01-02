#!/usr/bin/env python3
"""Behaviour tests for the shell, run headless. See docs/installer.md ("Tests").

Every case_*.qml runs in its own QuickShell process, on a copy of the shell, with a
temporary HOME and stand-ins for the commands it calls, several at a time; each case's
output is printed whole, in order. Usage: run.py [CONFIG_DIR [CASE...]]
TEST_JOBS=N sets how many run at once (default: one per CPU).
"""
import concurrent.futures
import http.server
import json
import os
import pathlib
import re
import shutil
import signal
import subprocess
import sys
import tempfile
import threading

HERE = pathlib.Path(__file__).resolve().parent
CONFIG = HERE.parent.parent / "quickshell/.config/quickshell"
TIMEOUT = 150
RUNTIME_ERROR = re.compile(r"ReferenceError|TypeError|is not defined|is not a type|Failed to load|Unable to assign|caused by")

# The shell has a session of its own, so nothing ends it with this runner. This waits for the
# runner's end of a pipe to close, which even SIGKILL does, then ends the group and its folder.
# It keeps no output open: the runner reads that to its end. Full paths: PATH starts with stand-ins.
WATCHED = r"""exec 3<&0 </dev/null
tmp="$1"; shift
( /usr/bin/cat <&3; exec /usr/bin/setsid /bin/sh -c 'kill -KILL -- "-$1"; exec /usr/bin/rm -rf -- "$2"' _ "$$" "$tmp" ) >/dev/null 2>&1 &
exec "$@" 3<&-"""

STUBS = {
    "pkill": "log",   # never the real one: it would reach the desktop's programs
    "pw-play": "log",   # nor this: tests are silent
    "niri": r"""case "$*" in "msg --json event-stream") ;; "msg action quit"*) log; exit 0 ;; *) exit 0 ;; esac
log
if [ -e "$HOME/stop-niri" ]; then
  echo '{"WorkspacesChanged":{"workspaces":[{"id":1,"idx":1,"output":"","is_active":true,"is_focused":true,"is_urgent":false,"active_window_id":7},{"id":2,"idx":2,"output":"","is_active":false,"is_focused":false,"is_urgent":false,"active_window_id":null},{"id":3,"idx":3,"output":"","is_active":false,"is_focused":false,"is_urgent":false,"active_window_id":null}]}}'
  exec sleep 100
fi
echo '{"WorkspacesChanged":{"workspaces":[{"id":1,"idx":1,"output":"","is_active":true,"is_focused":true,"is_urgent":false,"active_window_id":7},{"id":2,"idx":2,"output":"","is_active":false,"is_focused":false,"is_urgent":false,"active_window_id":null}]}}'
sleep 0.3
echo '{"WorkspaceUrgencyChanged":{"id":2,"urgent":true}}'
while [ ! -e "$HOME/stop-niri" ]; do sleep 0.05; done""",
    "python3": r"""log
case "$*" in
  *pick-file.py*)
    while [ -e "$HOME/pick.wait" ]; do sleep 0.05; done
    [ -e "$HOME/pick.fail" ] && { echo "couldn't pick a file: no portal" >&2; exit 1; }
    cat "$HOME/pick.path" 2>/dev/null; exit 0 ;;
  *audio-spectrum*) [ -e "$HOME/spectrum.live" ] || exit 1; echo "0.12000 0.05000 0.01000"; exec sleep 100 ;;
  *"brightness.py list"*)
    [ -e "$HOME/brightness.slow" ] && sleep 0.8
    if [ -e "$HOME/brightness.json" ]; then cat "$HOME/brightness.json"; else echo '[{"id":"ddc:4:100","output":"HDMI-A-1","value":40},{"id":"panel:x","output":"","value":80}]'; fi ;;
  *"brightness.py set"*) sleep 0.3; if [ -e "$HOME/brightness.fail" ]; then echo "Error: DDC failed" >&2; exit 1; fi ;;
  *"wallpaper.py --list"*) sleep 0.1; [ -e "$HOME/list.json" ] && cat "$HOME/list.json" ;;
  # Wallhaven: canned answers, never the network. One page per file: wallhaven-pageN.json.
  *"wallhaven.py search"*)
    sleep 0.1
    page=$(echo "$*" | sed -n 's/.*--page \([0-9]*\).*/\1/p')
    if [ -e "$HOME/wallhaven.error" ]; then echo '{"error": "Couldn'"'"'t reach Wallhaven: check the connection"}'
    else cat "$HOME/wallhaven-page$page.json" 2>/dev/null || echo '{"items": [], "page": 1, "last_page": 1, "total": 0}'; fi ;;
  *"wallhaven.py download"*)
    sleep 0.2
    [ -e "$HOME/wallhaven.fail" ] && { echo "Couldn't reach Wallhaven: check the connection" >&2; exit 1; }
    try="$HOME/.cache/theme/wallhaven-try"; f="$HOME/Wallpapers/wallhaven-$3.jpg"
    if [ "$4" = --try ]; then mkdir -p "$try"; f="$try/wallhaven-$3.jpg"; else rm -f "$try/wallhaven-$3.jpg"; fi
    : >"$f"; echo "$f" ;;
  *"shared.py use"*) [ -e "$HOME/share.fail" ] && { echo "Error: couldn't make a folder there" >&2; exit 1; }
    mkdir -p "$HOME/.cache/theme"; echo '{"state": "new"}' >"$HOME/.cache/theme/wallpaper-folder.json"; echo "$3" ;;
  *"shared.py trash"*) rm -f "$3" ;;
  *"shared.py sync"*) while [ -e "$HOME/share.wait" ]; do sleep 0.05; done; cat "$HOME/share.says" 2>/dev/null ;;
  # Bing: canned days from bing.json, never the network.
  *"bing.py list"*)
    sleep 0.1
    if [ -e "$HOME/bing.error" ]; then echo '{"error": "Couldn'"'"'t reach Bing: check the connection"}'
    else cat "$HOME/bing.json" 2>/dev/null || echo '{"items": []}'; fi ;;
  *"bing.py download"*)
    sleep 0.2
    try="$HOME/.cache/theme/wallhaven-try"; f="$HOME/Wallpapers/$3.jpg"
    if [ "$4" = --try ]; then mkdir -p "$try"; f="$try/$3.jpg"; else rm -f "$try/$3.jpg"; fi
    : >"$f"; echo "$f" ;;
  *"default-apps.py list"*)
    cat "$HOME/default-apps.json" >"$HOME/default-apps.out.$$"
    [ -e "$HOME/default-apps.slow" ] && sleep 0.8
    cat "$HOME/default-apps.out.$$" ;;
  *"default-apps.py set"*)
    sleep 0.2
    [ "$4" = fail.desktop ] && { echo "Error: another file decides this one" >&2; exit 1; }
    /usr/bin/python3 -c 'import json, sys
f, kind, app = sys.argv[1:]
d = json.load(open(f))
next(k for k in d if k["kind"] == kind)["current"] = app
json.dump(d, open(f, "w"))
print(json.dumps(d))' "$HOME/default-apps.json" "$3" "$4" ;;
  */settings.py*)  # the real one, with the stand-in niri
    case "$2" in set|reset)
      sleep 0.2
      [ -e "$HOME/settings.fail" ] && { echo "Error: niri rejects the new configuration" >&2; exit 1; } ;;
    esac
    shift; exec /usr/bin/python3 -B "$SETTINGS_PY" "$@" ;;
  *--fail*) printf 'Traceback\nValueError: bad theme\n' >&2; exit 1 ;;
  *"apply.py --theme slow-"*) trap 'echo "killed $args" >>"$HOME/calls.log"; exit 143' TERM; sleep 0.4 & wait; echo "applied $args" >>"$HOME/calls.log" ;;
  *"apply.py --slow"*) trap 'echo "killed $args" >>"$HOME/calls.log"; exit 143' TERM; sleep 0.4 & wait; echo "applied $args" >>"$HOME/calls.log" ;;
  *fail.png*) echo "daemon unreachable" >&2; exit 1 ;;
  *slow.png*) trap 'exit 143' TERM; i=0; while [ $i -lt 30 ]; do sleep 0.1; i=$((i+1)); done ;;
esac""",
    # Lists what $HOME/appimages.json says; what it does is only logged
    "appimage": r"""log
case "$*" in
  "list --json") if [ -e "$HOME/appimages.json" ]; then cat "$HOME/appimages.json"; else echo '{"folder": "/nowhere", "installed": [{"path": "/a/One.AppImage", "file": "One.AppImage", "title": "One", "size": 5000000, "launcher": true, "icon": ""}], "downloads": []}'; fi ;;
  "install "*Taken*) echo "appimage: /x/Taken.AppImage already exists: remove it first, or rename the new file" >&2; exit 1 ;;
  "install "*) while [ -e "$HOME/appimage.wait" ]; do sleep 0.05; done; [ -e "$HOME/appimages.next" ] && mv "$HOME/appimages.next" "$HOME/appimages.json"; exit 0 ;;
esac""",
    "webapp": r"""log
case "$1 $2" in
  "list "*) cat "$HOME/apps.json" ;;
  "add https://fail.example.com") echo "webapp: couldn't reach https://fail.example.com (retry with --icon PATH|URL)" >&2; exit 1 ;;
  "add https://slow.example.com") sleep 0.6; echo "webapp-finished slow" >>"$HOME/calls.log"; echo "added example-slow: https://slow.example.com" ;;
  "add "*) echo "added made-by-webapp: $2" ;;
  "sync "*) sleep 0.6; echo "webapp-finished sync" >>"$HOME/calls.log" ;;
  "remove missing") echo "webapp: unknown web app 'missing'" >&2; exit 1 ;;
esac""",
    "display": r"""log
if [ "$1" = list ]; then cat "$HOME/displays.json"
elif [ "$1" = try ]; then echo '{"confirm": 15}'; read -r answer; echo "display answer $answer" >>"$HOME/calls.log"
  if [ "$answer" = keep ]; then echo '{"success": true}'; else echo '{"success": true, "reverted": true}'; fi
else cat "$HOME/display.reply"; exit "$(cat "$HOME/display.code")"; fi""",
    "setpriv": r"""log
[ "$3" = qs ] && { shift 3; exec qs "$@"; }   # Settings: the stand-in qs below
case "$3" in swayidle|wlsunset)
  [ -e "$HOME/$3.code" ] && exit "$(cat "$HOME/$3.code")"
  trap 'echo "ended $args" >>"$HOME/calls.log"; exit 0' TERM
  while [ ! -e "$HOME/stop-$3" ]; do sleep 0.05; done
  exit 1 ;;
esac
case "$*" in *bluetooth-agent*)
  [ -e "$HOME/agent.fail" ] && exit 1
  echo '{"id":0,"kind":"ready","device":"","code":""}'
  while read -r line; do echo "agent-answer $line" >>"$HOME/calls.log"; done; exit 0 ;;
esac
[ -e "$HOME/loopback.code" ] && exit "$(cat "$HOME/loopback.code")"
while [ ! -e "$HOME/stop-loopback" ]; do sleep 0.05; done""",
    # Settings as its own process (settings.qml), started through setpriv: logged with what it
    # was started with, listening on its socket (unless settings.nosocket) and logging what
    # comes, and running until the shell asks it to close. `qs ipc` is logged; other uses are the real qs.
    "qs": r"""case "$1" in
  -p) case "$2" in */settings.qml)
        echo "settings-app tab=$IRO_SETTINGS_TAB screen=$IRO_SETTINGS_SCREEN webapp=$IRO_SETTINGS_WEBAPP standby=$IRO_SETTINGS_STANDBY" >>"$HOME/calls.log"
        echo "settings-areas $IRO_SETTINGS_AREAS" >>"$HOME/calls.log"
        listener=""
        if [ -n "$IRO_SETTINGS_SOCKET" ] && [ ! -e "$HOME/settings.nosocket" ]; then
          /usr/bin/python3 -c '
import json, os, socket, sys
path, log = sys.argv[1], os.environ["HOME"] + "/calls.log"
try:
    os.unlink(path)
except OSError:
    pass
server = socket.socket(socket.AF_UNIX)
server.bind(path)
server.listen()
open(log, "a").write("settings-socket-ready\n")
while True:
    conn, _ = server.accept()
    for line in conn.makefile():
        m = json.loads(line)
        open(log, "a").write("settings-socket " + " ".join(str(v) for v in m) + "\n")
        if m[0] == "close":
            open(os.environ["HOME"] + "/settings.closed", "a").close()
' "$IRO_SETTINGS_SOCKET" & listener=$!
        fi
        while [ ! -e "$HOME/settings.closed" ]; do sleep 0.1; done   # also if asked before it got here
        rm -f "$HOME/settings.closed"; [ -n "$listener" ] && kill "$listener"; exit 0 ;; esac ;;
  ipc) log
       case "$*" in *" call settings close") : >"$HOME/settings.closed" ;;
                    *" call services error") cat "$HOME/services.error" 2>/dev/null ;; esac
       exit 0 ;;
esac
exec /usr/bin/qs "$@"
""",
    # The wallpaper gallery's trash: logged; gio.fail makes it fail.
    "gio": r"""log
[ -e "$HOME/gio.fail" ] && { echo "gio: Unable to trash: Permission denied" >&2; exit 1; }
[ "$1" = trash ] && rm -f "$3"
exit 0""",
    "busctl": r"""for v in br pc105 "" ""; do echo "{\"type\":\"s\",\"data\":\"$v\"}"; done""",
    **{name: "log" for name in ("wpctl", "systemctl", "nautilus", "swaybg", "xdg-open")},
}


def windows_to_plain(root):
    """Layer-shell windows need a compositor; ordinary windows don't. Test copies only."""
    for p in root.rglob("*.qml"):
        s = p.read_text()
        if "PanelWindow" not in s and "WlrLayershell" not in s:
            continue
        tall = re.search(r"^PanelWindow \{.*?^    implicitHeight:", s, re.M | re.S)   # sets its own height
        out, stack, skip = [], [], 0
        for line in re.sub(r"\bPanelWindow\b(?=\s*\{)", "FloatingWindow", s).split("\n"):
            t = line.strip()
            if skip > 0:
                skip += line.count("{") - line.count("}")
                continue
            in_window = bool(stack) and stack[-1]
            if (re.match(r"(WlrLayershell\.|exclusiveZone\b|exclusionMode\b)", t)
                    or (in_window and re.match(r"(anchors|margins)\s*[.{:]", t))):
                skip = line.count("{") - line.count("}")
                continue
            code = re.sub(r'"(\\.|[^"\\])*"|//.*', "", line)
            sized = "component" not in code and re.search(r"\bFloatingWindow \{", code)
            for ch in code:
                if ch == "{":
                    stack.append(bool(re.search(r"\b(FloatingWindow|Spacer)\b", code.split("{")[0])))
                elif ch == "}" and stack:
                    stack.pop()
            out.append(line)
            if sized:
                out.append("implicitWidth: 1100" if tall else "implicitWidth: 1100; implicitHeight: 800")
        p.write_text("\n".join(out))


def replace_once(path, pattern, new):
    text, n = re.subn(pattern, lambda m: new, path.read_text(), flags=re.M | re.S)
    if n != 1:
        sys.exit(f"tests/qml/run.py: expected one match for {pattern!r} in {path.name}, found {n}")
    path.write_text(text)


def settable_audio(root):
    """Lets a test hand in fake audio devices instead of Pipewire's. Test copies only."""
    p = root / "components/pages/SoundPage.qml"
    replace_once(p, r"^    readonly property PwNode sink: [^\n]*$", "    property var sink: null")
    replace_once(p, r"^    PwObjectTracker \{.*?^    \}\n", "")
    p = root / "components/AudioState.qml"
    replace_once(p, r"^    property PwNode sink: [^\n]*$", "    property var sink: null")
    replace_once(p, r"^    PwObjectTracker \{.*?^    \}\n", "")
    p = root / "components/MicMonitor.qml"
    replace_once(p, r"^    readonly property PwNode node: [^\n]*$", "    property var node: null")
    replace_once(p, r"^    PwObjectTracker \{.*?^    \}\n", "")
    p = root / "components/pages/SoundPage.qml"
    replace_once(p, r"^    readonly property PwNode source: [^\n]*$", "    property var source: null")
    replace_once(p, r"^    readonly property var sinks: [^\n]*$", "    property var sinks: []")
    replace_once(p, r"^    readonly property var sources: [^\n]*$", "    property var sources: []")


def fake_pam(root):
    """Replaces PAM, which would check this user's real password. Test copies only."""
    p = root / "components/lock/LockAuth.qml"
    replace_once(p, r"^import Quickshell\.Services\.Pam\n", "")
    replace_once(p, r"^    PamContext \{", """    property alias pam: pam
    enum Result { Success, Failed, MaxTries }
    component PamContext: QtObject {
        property string config
        property string message
        property bool responseRequired
        property bool starts: true
        property var answers: []
        property int started: 0
        signal pamMessage()
        signal completed(int result)
        signal error()
        function start(): bool { started++; return starts; }
        function respond(text): void { answers.push(text); }
        function say(text, ask): void { message = text; responseRequired = ask; pamMessage(); }
    }
    PamContext {""")
    p.write_text(p.read_text().replace("PamResult.", "LockAuth."))


def make_home(home, url):
    for d in (".cache/theme", ".local/bin", ".local/share/applications", "Wallpapers", "bin", "run"):
        (home / d).mkdir(parents=True)
    (home / "run").chmod(0o700)
    for name, body in STUBS.items():
        f = home / (".local/bin" if name in ("webapp", "appimage", "display") else "bin") / name
        f.write_text(f"#!/bin/sh\nlog() {{ echo \"{name} $args\" >>\"$HOME/calls.log\"; }}\nargs=\"$*\"\n{body}\n")
        f.chmod(0o755)
    lock = home / "dotfiles/quickshell/.config/quickshell/scripts/lock.sh"
    lock.parent.mkdir(parents=True)
    lock.write_text('#!/bin/sh\necho "lock $*" >>"$HOME/calls.log"\n')
    lock.chmod(0o755)
    (home / ".cache/theme/theme.json").write_text('{"accent":"#000001"}')
    (home / ".cache/theme/state.json").write_text("{}")
    walls = [{"name": n, "filename": f"{n}.png", "path": f"{home}/Wallpapers/{n}.png", "type": "image", "format": "PNG",
              "thumb": "", "active": n == "red"} for n in ("red", "blue", "fail", "slow")]
    (home / ".cache/theme/wallpapers.json").write_text(json.dumps({"active": walls[0]["path"], "wallpapers": walls}))
    screen = {"width": 1920, "height": 1080, "refresh_rate": 60.0, "logical_width": 1280, "logical_height": 720, "x": 0,
              "physical_width_mm": 600, "physical_height_mm": 340, "available_scales": [1.0, 1.25, 1.5, 1.75, 2.0]}
    (home / "displays.json").write_text(json.dumps([
        {**screen, "name": "A", "friendly_name": "Main", "is_focused": True, "scale": 1.5, "y": 0,
         "mode": "1920x1080@60.000", "modes": [{"mode": f"{w}x{h}@{r}.000", "width": w, "height": h, "refresh_rate": r} for w, h, r in
                                               ((1920, 1080, 120), (1920, 1080, 60), (1280, 720, 120), (1280, 720, 50), (640, 480, 60))]},
        {**screen, "name": "B", "friendly_name": "Other", "is_focused": False, "scale": 1.0, "y": 720}]))
    app = {"icon": "", "source": "user", "running": False, "isolated": False}
    (home / "apps.json").write_text(json.dumps([
        {**app, "name": "chat", "title": "Chat", "url": "https://chat.example.com", "running": True},
        {**app, "name": "notes", "title": "My <b>Notes</b>", "url": "https://notes.example.com/a", "isolated": True},
        *({**app, "name": f"app-{i}", "title": f"App {i}", "url": f"https://{i}.example.com"} for i in range(8))]))
    choice = lambda i, n: {"id": f"{i}.desktop", "name": n, "icon": ""}  # noqa: E731
    (home / "default-apps.json").write_text(json.dumps([
        {"kind": "browser", "title": "Web browser", "current": "firefox.desktop", "apps": [choice("firefox", "Firefox"), choice("zen", "Zen")]},
        {"kind": "mail", "title": "Email", "current": "", "apps": []},
        {"kind": "files", "title": "Files", "current": "", "apps": []},
        {"kind": "terminal", "title": "Terminal", "current": "term.desktop", "apps": [choice("term", "<b>Term</b>")]},
        {"kind": "text", "title": "Text", "current": "", "apps": [choice("edit", "Editor")]}]))
    # Icons as web apps give them: a file named after the site
    icons = {"Editor": "/nowhere/webapps/icons/iro-site.png", "Terminal": "/nowhere/webapps/icons/iro-none.png"}
    for name in ("Files", "Terminal", "Editor"):
        icon = f"Icon={icons[name]}\n" if name in icons else ""
        (home / f".local/share/applications/{name}.desktop").write_text(f"[Desktop Entry]\nType=Application\nName={name}\nExec=true\n{icon}")
    for f in ("calls.log", "http.log"):
        (home / f).touch()
    return {"HOME": str(home), "PATH": f"{home}/bin:/usr/bin:/bin", "HTTP": url, "SETTINGS_PY": str(HERE.parent.parent / "settings/settings.py"), "IRO_COLORS_JSON": str(HERE.parent.parent / "theme/colors.json"), "IRO_MOTION_SPEED": "0", "XDG_RUNTIME_DIR": f"{home}/run",
            "XDG_DATA_HOME": f"{home}/.local/share", "XDG_DATA_DIRS": f"{home}/.local/share", "LANG": "C.UTF-8",
            "QT_QPA_PLATFORM": "offscreen", "QT_QUICK_BACKEND": "software", "QML_XHR_ALLOW_FILE_READ": "1",
            "DBUS_SYSTEM_BUS_ADDRESS": "disabled:",  # the real Bluetooth adapter is on it
            "QS_DISABLE_CRASH_HANDLER": "1"}  # its reporter outlives a crash and keeps the output open


def start(command, env, tmp):
    """Starts command in a process group of its own, which ends, and tmp with it, if this process does."""
    return subprocess.Popen(["/bin/sh", "-c", WATCHED, "sh", str(tmp), *command], env=env, stdin=subprocess.PIPE,
                            stdout=subprocess.PIPE, stderr=subprocess.STDOUT, text=True, errors="replace", start_new_session=True)


def run_case(case, config):
    out = []  # printed whole by main(), so cases running side by side don't mix
    say = out.append
    with tempfile.TemporaryDirectory(prefix="qml", ignore_cleanup_errors=True) as tmp:
        home, root = pathlib.Path(tmp, "h"), pathlib.Path(tmp, "c")

        class Log(http.server.BaseHTTPRequestHandler):
            def do_GET(self):
                with open(home / "http.log", "a") as f:
                    f.write(self.path + "\n")
                self.send_error(404)

            def log_message(self, *args):
                pass

        server = http.server.ThreadingHTTPServer(("127.0.0.1", 0), Log)
        threading.Thread(target=server.serve_forever, daemon=True).start()
        env = make_home(home, f"http://127.0.0.1:{server.server_port}")
        shutil.copytree(config, root)
        windows_to_plain(root)
        shutil.copy(HERE / "Harness.qml", root)
        entry = root / "shell.qml"
        if case.stem in ("case_shell", "case_island", "case_settings"):
            # Inserted into a copy of the entry file. Not named settings.qml: the stand-in qs
            # plays the Settings app for that name.
            app = case.stem == "case_settings"
            s = (root / ("settings.qml" if app else "shell.qml")).read_text()
            end = s.rindex("}")
            entry = root / ("settings-test.qml" if app else "shell.qml")
            helpers = "" if app else (HERE / "shell_helpers.qml").read_text()
            entry.write_text(s[:end] + helpers + case.read_text() + s[end:])
            if app:
                env["IRO_SETTINGS_TAB"] = "general"
        else:
            entry = root / case.name
            shutil.copy(case, entry)
        if case.stem == "case_audio":
            settable_audio(root)
        if case.stem == "case_lock":
            fake_pam(root)
        proc = start(["dbus-run-session", "--", "qs", "-p", str(entry)], env, tmp)
        timer = threading.Timer(TIMEOUT, lambda: os.killpg(proc.pid, signal.SIGKILL))
        timer.start()
        passed, problems, done, log = 0, [], False, []
        for raw in proc.stdout:
            line = re.sub(r"\x1b\[[0-9;]*m", "", raw).rstrip()
            log.append(line)
            if m := re.search(r"@@(PASS|FAIL) (.*)", line):
                say(f"{'ok  ' if m[1] == 'PASS' else 'FAIL'} {m[2]}")
                passed += m[1] == "PASS"
                if m[1] == "FAIL":
                    problems.append(m[2])
            elif "@@DONE" in line:
                done = True
                break
            elif RUNTIME_ERROR.search(line):
                problems.append(line)
                say(f"FAIL runtime error: {line}")
        timer.cancel()
        try:
            os.killpg(proc.pid, signal.SIGKILL)
        except ProcessLookupError:
            pass
        proc.wait()
        proc.stdin.close()
        server.shutdown()
        server.server_close()
        if done and not passed and not problems:
            problems.append("no cases")
            say("FAIL no case ran")
        if not done:
            problems.append("did not finish")
            say("FAIL did not finish; last output:\n    " + "\n    ".join(log[-15:]))
        say(f"# {case.name}: {passed} passed, {len(problems)} problems")
        return not problems, "\n".join(out)


def main():
    config = pathlib.Path(sys.argv[1]) if len(sys.argv) > 1 else CONFIG
    for tool in ("qs", "dbus-run-session", "gdbus"):
        if not shutil.which(tool):
            sys.exit(f"{tool} not found (needs quickshell, dbus-daemon and glib2)")
    wanted = sys.argv[2:]
    cases = [c for c in sorted(HERE.glob("case_*.qml")) if not wanted or c.stem in wanted]
    jobs = int(os.environ.get("TEST_JOBS") or os.cpu_count() or 1)
    results = []
    with concurrent.futures.ThreadPoolExecutor(max(1, jobs)) as pool:
        for ok, text in pool.map(lambda c: run_case(c, config), cases):
            print(text, flush=True)
            results.append(ok)
    print(f"== QML suites passed: {sum(results)}, failed: {len(results) - sum(results)}")
    sys.exit(0 if results and all(results) else 1)


if __name__ == "__main__":
    main()
