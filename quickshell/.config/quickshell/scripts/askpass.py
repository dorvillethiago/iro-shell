#!/usr/bin/env python3
"""sudo's askpass (SUDO_ASKPASS, `sudo -A`): asks for the password in the shell's own prompt.

sudo runs it once per try, with its prompt as the only argument, and reads the password from
its output. It listens on a socket of its own, in a folder only this user can open, and tells
the shell where (`qs ipc call passwords ask SOCKET COMMAND RETRY`). The shell connects and
answers with one line: "ok PASSWORD" or "cancel". The password never passes through a command
line or a file.

When the shell isn't there, doesn't connect, or goes away before answering, it asks in the
terminal instead, as sudo would. Cancelled, or with no terminal, it ends with status 1 and sudo
gives up.
"""

import getpass
import os
import shutil
import signal
import socket
import subprocess
import sys
import time

CONNECT_LIMIT = 5      # seconds for the shell to connect once asked
ANSWER_LIMIT = 300     # seconds for the person to answer
SEEN_LIMIT = 900       # a try of the same sudo after this long isn't a retry


def runtime_dir() -> str:
    return os.environ.get("XDG_RUNTIME_DIR") or f"/run/user/{os.getuid()}"


def private_dir() -> str:
    path = os.path.join(runtime_dir(), "iro-askpass")
    os.makedirs(path, mode=0o700, exist_ok=True)
    st = os.lstat(path)
    if not os.path.isdir(path) or os.path.islink(path) or st.st_uid != os.getuid() or st.st_mode & 0o077:
        raise OSError(f"{path} isn't a private folder")
    return path


def sudo_command(pid: int, proc: str = "/proc") -> str:
    """What the sudo that runs us was asked to run, without its options; "" if unknown."""
    try:
        with open(f"{proc}/{pid}/cmdline", "rb") as f:
            args = [a.decode(errors="replace") for a in f.read().split(b"\0") if a]
    except OSError:
        return ""
    if not args or os.path.basename(args[0]) not in ("sudo", "sudoedit"):
        return ""
    rest = args[1:]
    while rest and rest[0].startswith("-") and rest[0] != "--":
        rest = rest[1:]
    if rest and rest[0] == "--":
        rest = rest[1:]
    text = " ".join(" ".join(rest).split())      # one line
    return text[:200]


def start_time(pid: int) -> str:
    try:
        with open(f"/proc/{pid}/stat") as f:
            return f.read().rsplit(")", 1)[1].split()[19]
    except (OSError, IndexError):
        return ""


def is_retry(folder: str, pid: int) -> bool:
    """Whether this sudo asked before: then the last password was wrong. Forgets old ones."""
    now = time.time()
    for name in os.listdir(folder):
        if name.startswith("seen-"):
            path = os.path.join(folder, name)
            try:
                if now - os.lstat(path).st_mtime > SEEN_LIMIT:
                    os.unlink(path)
            except OSError:
                pass
    mark = os.path.join(folder, f"seen-{pid}")
    stamp = start_time(pid)
    try:
        with open(mark) as f:
            retry = f.read() == stamp
    except OSError:
        retry = False
    fd = os.open(mark, os.O_WRONLY | os.O_CREAT | os.O_TRUNC | os.O_NOFOLLOW, 0o600)
    with os.fdopen(fd, "w") as f:
        f.write(stamp)
    return retry


def ask_shell(folder: str, command: str, retry: bool) -> str | None:
    """The password from the shell; None when it can't ask. Exits on cancel."""
    qs = shutil.which("qs")
    if not qs or not (os.environ.get("WAYLAND_DISPLAY") or os.environ.get("NIRI_SOCKET")):
        return None
    path = os.path.join(folder, f"{os.getpid()}.sock")
    try:
        os.unlink(path)
    except FileNotFoundError:
        pass
    server = socket.socket(socket.AF_UNIX, socket.SOCK_STREAM)
    try:
        server.bind(path)
        os.chmod(path, 0o600)
        server.listen(1)
        asked = subprocess.run([qs, "ipc", "call", "passwords", "ask", path, command, "1" if retry else "0"],
                               stdin=subprocess.DEVNULL, stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL,
                               timeout=CONNECT_LIMIT, check=False)
        if asked.returncode != 0:
            return None
        server.settimeout(CONNECT_LIMIT)
        try:
            conn, _ = server.accept()
        except TimeoutError:
            return None
        with conn:
            conn.settimeout(ANSWER_LIMIT)
            data = b""
            try:
                while b"\n" not in data:
                    chunk = conn.recv(4096)
                    if not chunk:
                        return None         # the shell went away: the terminal asks
                    data += chunk
            except TimeoutError:
                sys.exit(1)
            line = data.split(b"\n", 1)[0].decode(errors="replace")
            if line.startswith("ok "):
                return line[3:]
            sys.exit(1)                     # cancelled
    except (OSError, subprocess.SubprocessError):
        return None
    finally:
        server.close()
        try:
            os.unlink(path)
        except OSError:
            pass


def main() -> None:
    # Stopped (Ctrl+C in the terminal, or sudo ending): through the cleanup, not around it
    for sig in (signal.SIGTERM, signal.SIGHUP):
        signal.signal(sig, lambda *_: sys.exit(1))
    prompt = sys.argv[1] if len(sys.argv) > 1 else "Password: "
    parent = os.getppid()
    try:
        folder = private_dir()
        retry = is_retry(folder, parent)
        password = ask_shell(folder, sudo_command(parent), retry)
    except OSError:
        password = None
    if password is None:
        try:
            password = getpass.getpass(prompt)
        except (OSError, EOFError, KeyboardInterrupt):
            sys.exit(1)
    sys.stdout.write(password + "\n")
    sys.stdout.flush()


if __name__ == "__main__":
    main()
