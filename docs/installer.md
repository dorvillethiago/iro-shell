# Installer

How `bootstrap.sh`, `install.sh` and `iros` work, for maintainers. The user-facing summary is in the [README](../README.md#-install).

## Entry points

| File | Role |
| :--- | :--- |
| `bootstrap.sh` | `curl … \| bash` target. Ensures git, clones `main` to `~/.iro` (or `git pull --ff-only` if it's already this repo; refuses a foreign `~/.iro`), then `exec`s `install.sh` with stdin from `/dev/tty` so prompts read the keyboard, not the piped script. All code runs from `main()` on the last line, so a truncated download can't run half a script. |
| `install.sh` | Guided installer. Plans every step, shows a summary, asks once, applies. |
| `iros/.local/bin/iros` | Installed command (stow package `iros`): `update`, `doctor [--no-session]`, `uninstall [--yes]`. `update` asks for the sudo password before it pulls: the repo is the running desktop, so a cancelled password must leave it as it was. |
| `iros/.local/bin/appimage` | Installed command (stow package `iros`): `install FILE [--name NAME]` moves an AppImage to `~/Applications`, makes it runnable and writes a launcher entry from the app's own one (icon to `~/.local/share/icons/appimage`); `list` (`--json` for Settings, with those in Downloads, none of which it runs); `open NAME`; `remove NAME [--yes]`. zsh has `appi` for `appimage install`. Tests: `tests/test_appimage.sh`, with fake AppImages. |

The repo **must** live at `~/.iro`: QuickShell and the theme scripts reference that path. `install.sh` refuses to run from anywhere else.

## Flags and exit codes

| Flag | Meaning |
| :--- | :--- |
| `--dry-run` | Plan and print the summary, change nothing (saved answers and the log go to a temp dir). |
| `--yes` | No questions: reuse saved answers, defaults for the rest. **Never** agrees to a new system-wide change. |
| `--accept-system` | Agree to system-wide changes (COPR repos, login shell) without asking. CI uses `--yes --accept-system`. |
| `--reconfigure` | Forget saved answers (keeps the record of linked packages) and ask again. |

**Installs from when Iro lived in `~/dotfiles`** (`lib/home.sh`): `install.sh`, started from there by `iros update` or `bootstrap.sh`, moves the repo to `~/.iro`, its choices to `~/.config/iro`, the log and the backups, points the links at the new place, and starts again from it. Nothing moves if something is in the way. The desktop runs from that folder meanwhile, so links stay at `~/dotfiles` and `~/.config/dotfiles`, and the first install or update after a restart removes them.

Exit codes: `0` done or nothing to do · `1` failed (the message names the step; details in `~/.cache/iro/install.log`) · `3` needs consent (`--yes` hit a system-wide change; the keys are listed).

## Steps

`install.sh` sources `lib/ui.sh`, `lib/common.sh`, `lib/browser.sh` and every `lib/steps/NN-name.sh`. Each step defines two functions:

- `plan_<name>`: read-only. Records intended changes with `plan_add <step> "<description>"`, asks any questions (via `ask_system` / `ui_choose`), returns non-zero only to abort the whole install.
- `apply_<name>`: idempotent. Re-checks the current state and only does what's still missing. Must be safe to run again after an interrupted run.

Order (`STEPS` in `install.sh`): `repos → packages → binaries → fonts → links → configure → optional → shell`. The browser is chosen before planning (`choose_browser`) so `repos` knows whether Zen needs its COPR.

| Step | What it does |
| :--- | :--- |
| `10-repos` | Enables COPR `lionheartp/Hyprland` (QuickShell, consent `copr_repos`, required: declining aborts) and, when Zen is picked, `sneexy/zen-browser` (consent `copr_zen`, declining just skips Zen). One question covers both, and Enter means yes; `ask_system_many` saves each answer separately. |
| `20-packages` | `dnf install` whatever in `packages/fedora.txt` isn't installed (`rpm -q`), without the terminal, launcher and bar that Fedora's niri recommends (Alacritty, fuzzel, Waybar), then starts PipeWire's user sockets: a PipeWire that is new would otherwise wait for the next login, and Iro started before that has no sound. |
| `30-binaries` | starship and Yazi (`yazi`, `ya`), from pinned release archives into `~/.local/bin` (neither is packaged in Fedora). |
| `40-fonts` | JetBrainsMono Nerd Font into `~/.local/share/fonts/JetBrainsMonoNF` (see [fonts-and-glyphs.md](fonts-and-glyphs.md)). |
| `50-links` | Stow packages `fastfetch gtk niri quickshell zsh iros` (of `niri` only the `display` command: its config is copied, in `65-compositor`), and with `--no-folding` `compositors` (`~/.config/iro/niri.kdl`, what Iro adds to niri), `kitty` (`kitten themes` writes into its folder), `cursors` (dark & light cursor themes), `apps` (which app opens which files; images open in Loupe, folders in Yazi; and a systemd setting that keeps KDE's Xwayland Video Bridge, a black window in niri, from starting there), `yazi` (`ya pkg` writes plugins into its folder), `nvim` (Neovim's color scheme, into `~/.local/share/nvim/site`, where Neovim also keeps parsers and plugins), `gh-dash` (only the `ghd` command) and `webapps` (`webapp` keeps its own files beside the link). Neovim, `gh` and gh-dash themselves aren't installed. |
| `60-configure` | Creates `~/.config/niri/local.kdl`, sets dark mode (`color-scheme=prefer-dark`, `gtk-theme=adw-gtk3-dark`), the Iro cursor theme (`Windows-11-Cursors-Concept-Dark`, switched to `-Light` by `theme/apply.py` on light themes) and `Papirus-Dark` icons via `gsettings`, runs `theme/apply.py`, copies the pictures in `theme/wallpapers/` to `~/Wallpapers` if that is empty, and writes `~/.config/btop/btop.conf` with `color_theme = "iro"` and `theme_background = false` if there is none, or once switches an existing one from btop's `Default` theme to `iro` (remembered in `~/.local/state/iro/btop-theme-switched`, so a later choice of Default is kept) (btop rewrites that file itself, so it isn't linked). |
| `65-compositor` | Makes niri's config use Iro. No config, or niri's own default: writes the starter, `niri/.config/niri/config.kdl`, as the user's own file. A link to the starter (installs from before this step): replaced by a copy, with everything that was in the folder. A config of the user's: gains Iro's line and the one for the monitors at its end, after a backup, and is put back if niri refuses the result; the summary lists the shortcuts that become Iro's. One that starts `qs` itself is left alone, with a warning. A config that uses Iro is never touched again. |
| `70-optional` | Asks for a web browser: keep the one there (offered and preselected when one is installed), Firefox (preselected otherwise), Zen Browser (`dnf`, from the COPR above) or none. The picked one becomes the default only when no default is set. Saved `opt_zen` answers carry over. Nothing is uninstalled when the answer changes. Runs `webapp sync` only for someone who already has web apps; Chromium comes with the packages, and no web app is made by default. `iros doctor` fails when Firefox or Zen was picked and there is no browser, and only warns otherwise. |
| `80-shell` | `chsh` to zsh (consent `chsh_zsh`). |

Without a login screen, the closing message names the command that starts Iro. New Fedora 45 installs use `kmscon` as their text console, and it keeps the graphics card: plain `niri-session` runs without a picture ("Device or resource busy"), so where `kmscon-launch-gui` exists the message puts it in front. Fedora 44 and some upgraded systems don't have it.

### Adding a step

1. Create `lib/steps/NN-name.sh` with `plan_name` and `apply_name`.
2. Add `name` to `STEPS` and `STEP_TITLES` in `install.sh`.
3. Add `tests/test_name.sh` using the stubs (below). Avoid `grep -q` at the end of a pipeline: under `pipefail` the producer gets SIGPIPE and a match reads as a failure. Use `grep … >/dev/null`.

## Saved answers

`~/.config/iro/choices`, `key=value` lines:

| Key | Values | Set by |
| :--- | :--- | :--- |
| `copr_repos`, `copr_zen`, `chsh_zsh` | `yes`/`no` | `ask_system` (system-wide; a saved `no` is respected until `--reconfigure`) |
| `opt_browser` | `keep`/`firefox`/`zen`/`none` | `choose_browser` |
| `stowed` | comma list | `50-links`; read by `iros doctor` / `iros uninstall` |

## Backups and uninstall

Before linking, anything in the way is moved to `~/.iro-backup/<YYYYmmdd-HHMMSS>/` (same relative path) and recorded in its `MANIFEST`:

- `moved<TAB>relpath`: a real file or a link to somewhere else, moved aside.
- `relinked<TAB>relpath<TAB>old-target`: a hand-made absolute link into this repo. Stow won't adopt absolute links, so it's replaced by a stow-owned relative one.

`iros uninstall` unstows the packages in `stowed`, then replays every `MANIFEST`, oldest first, skipping any path that exists again. If two backups hold the same path, the earlier file is restored and the later one stays in its backup folder. A replayed manifest is renamed to `MANIFEST.restored`, so a later uninstall ignores it; if something can't be put back, the manifest is kept and the command exits 1. Packages, fonts and COPRs stay; it prints the commands to remove them.

## Machine-local files

Files written at runtime inside stowed (folded) directories are gitignored, so `iros update`'s clean-tree check (tracked files only) never trips on them:

- `niri/.config/niri/local.kdl`: only in installs whose `~/.config/niri` was a link to this folder. `65-compositor` copies it and leaves the old one.
- `gtk/.config/gtk-3.0/bookmarks`: file-manager bookmarks.

## Tests

```bash
bash tests/run.sh          # all unit/integration tests (stubs, temp $HOME with a space in it)
tests/container.sh         # real install in a fresh Fedora container (podman or docker)
ruff check                 # Python lint (rules in ruff.toml)
bash tests/lint_qml.sh     # QML lint; needs qt6-qtdeclarative-devel and quickshell
python3 tests/qml/run.py   # QML behaviour tests, headless; needs quickshell, dbus-daemon, glib2
tests/check.sh             # all of these but the container install, at the same time; lint runs in docker
tests/lock_e2e.sh          # the lock screen on a real compositor with a real password, in docker
tests/vm.sh                # Iro in a virtual machine with a window, to try by hand; lists its commands
tests/break.py             # breaks a copy of the shell to prove that a test notices
```

`run.sh` and `run.py` run several suites at once, one per CPU, and print each suite's output whole, in order. `TEST_JOBS=1` runs them one after another, to tell a timing problem from a real one. Suites must not share files outside their own temp folders. `check.sh` builds its QML lint image first, on its own, because the QML tests time out beside a build; the image is rebuilt each week.

`tests/stubs/` fakes `sudo dnf rpm fc-list fc-cache chsh curl getent gio gsettings pkill systemctl`, logging calls to `$STUB_LOG`. Knobs: `STUB_RPM_INSTALLED` (file of installed package names), `STUB_COPR_ENABLED`, `STUB_DNF_EXIT`, `STUB_SYSTEMCTL_EXIT`, `STUB_FONTS`, `STUB_CURL_FILE` / `STUB_CURL_DIR` / `STUB_CURL_EXIT`, `STUB_GSETTINGS`, `STUB_LOGIN_SHELL`, `DOTS_APP_DIRS` (where browsers are looked for). `lib/common.sh` also reads `DOTS_OS_RELEASE`, `DOTS_OSTREE_MARKER`, `DOTS_EUID` and `DOTS_TTY` so tests can fake the system.

`tests/qml/run.py` runs each `case_*.qml` in its own QuickShell process, on a temporary copy of the shell with a temporary HOME, a private D-Bus and stand-ins for `niri`, `wpctl`, `webapp`, `display`, `python3`, `setpriv`, `qs`, `gio`, `busctl`, `systemctl`, `nautilus`, and `swaybg` that log how they were called. `Harness.qml` sends real clicks and keys and checks the result; a QML runtime error fails the suite too. `case_shell.qml` (what the shell does) and `case_island.qml` (the island's pages and motion) are each inserted into a copy of `shell.qml`, after the helpers they share (`shell_helpers.qml`), and `case_settings.qml` into a copy of `settings.qml`. Layer-shell windows become ordinary ones and audio devices are fakes, so blur, window placement, real Wayland focus and real PipeWire aren't covered. State what is *right* in a test, and break the code once to see it fail. If `run.py` itself is ended, even with SIGKILL, a watchdog beside each shell ends it and deletes its temporary folder (`tests/test_qml_runner.py`). One suite: `python3 tests/qml/run.py quickshell/.config/quickshell case_audio`.

`tests/vm.sh new` opens a clean Fedora cloud image in QEMU with this tree in `~/.iro`, for running the installer by hand; `new --installed` runs it with the default answers first. `sync` copies later edits in, and `reset` goes back to how `new` left it. It is kept in `~/.cache/iro-vm`. The image is pinned to a version and a SHA-256, at the top of the script. A file deleted here stays in the machine until `new`. Fedora 45's text console, `kmscon`, keeps the graphics card, so there the machine starts niri through `kmscon-launch-gui`.

CI (`.github/workflows/ci.yml`): shellcheck (`-S warning`) and ruff, the test suite in a Fedora container, qmllint (zero warnings; the script lists the categories that are off) and the QML behaviour tests, and `tests/container.sh`. Package installs time out after 5 minutes rather than wait on a stuck mirror, and a newer push to a branch cancels its older run. It also runs every Monday, because Fedora, QuickShell's COPR and the pinned downloads can break an install without a commit here, and by hand with `gh workflow run ci`. GitHub turns the schedule off after 60 days without activity in a public repo; `gh workflow enable ci` brings it back.

## Pinned downloads

Three things come from GitHub releases. Each is pinned to a version and a SHA-256, no remote install script is run, and a file that doesn't match is discarded and fails the step. Only x86_64 and aarch64 are covered for the binaries.

| What | Constants | File | Release assets |
|---|---|---|---|
| starship | `STARSHIP_VERSION`, `STARSHIP_SHA256_<arch>` | `lib/steps/30-binaries.sh` | `starship-<arch>-unknown-linux-musl.tar.gz` |
| Yazi | `YAZI_VERSION`, `YAZI_SHA256_<arch>` | `lib/steps/30-binaries.sh` | `yazi-<arch>-unknown-linux-musl.zip` (only `yazi` and `ya` are unpacked) |
| Nerd Font | `NERD_FONT_VERSION`, `NERD_FONT_SHA256` | `lib/steps/40-fonts.sh` | `JetBrainsMono.zip` |

To update one, print the digests GitHub publishes for a release, then change the version and checksums together:

```bash
gh api repos/starship/starship/releases/tags/v1.27.0 -q '.assets[] | .name + " " + .digest'
```

(`sxyazi/yazi` for Yazi, `ryanoasis/nerd-fonts` for the font.) `tests/container.sh`, which CI runs, downloads the real files, so a wrong pin fails there. Starship, Yazi and the font stay at the pinned version, and the installer skips them once present. The checksum variables accept an environment override for the tests.

## Package sources

Official Fedora repos first. Exceptions: QuickShell (COPR `lionheartp/Hyprland`, which sets the Fedora 44 minimum), starship and Yazi (pinned release archives, unpacked into `~/.local`), Zen Browser (COPR `sneexy/zen-browser`). `ffmpeg-free` is used, so RPM Fusion isn't needed.
