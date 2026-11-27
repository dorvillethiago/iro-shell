# Public Installer Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** One-command, guided, re-runnable installer that puts this Niri + QuickShell desktop on any fresh dnf-based Fedora machine, plus a `dots` command to update, diagnose and uninstall — and migrate the owner's own machine onto it.

**Architecture:** Pure Bash. `install.sh` sources `lib/common.sh`, `lib/ui.sh` and every `lib/steps/*.sh`; each step exposes `plan_<name>` (read-only, records actions) and `apply_<name>` (idempotent). Plan → summary → confirm → apply. GNU Stow links packages. Machine-specific values move out of committed files into gitignored/generated ones.

**Tech Stack:** Bash 5, GNU Stow, dnf, Python 3 (existing scripts, stdlib `unittest` for their tests), Docker/Podman + `fedora:latest` for CI, shellcheck (run via container in CI).

**Spec:** `docs/superpowers/specs/2026-11-26-public-installer-design.md`

## Global Constraints

- Fedora dnf-based only; refuse Atomic (`/run/ostree-booted` exists) and non-Fedora (`ID=fedora` in `/etc/os-release`) with a clear message.
- Pure Bash + Stow for the installer; no gum, chezmoi, Ansible, bats. Tests use a small Bash harness (`tests/lib.sh`) and Python `unittest`.
- Never run as root; ask for sudo once, keep it alive for the run.
- Repo location is fixed: `DOTFILES_DIR="$HOME/dotfiles"` (tests may override via env).
- Every system-wide change asks first. `--yes` never consents to a *new* system-wide change; only saved "yes" answers or `--accept-system` do.
- Never touch the display manager. Never install/unstow/uninstall `claude` (owner-only). `.zed/` is never installed.
- Users track `main`; `main` must stay shippable.
- Choices file: `~/.config/dotfiles/choices`. Log: `~/.cache/dotfiles/install.log`. Backups: `~/.dotfiles-backup/<YYYYmmdd-HHMMSS>/` with `MANIFEST`.
- Package sources: official Fedora repos first; QuickShell from COPR `lionheartp/Hyprland` (asked); use `ffmpeg-free` (no RPM Fusion); `swww` and `starship` are not in Fedora repos — upstream binaries into `~/.local/bin`.
- **Owner git rule:** every "Commit" step below requires asking the owner first, stating the exact command. Never add Claude as co-author.

## Review Focus

1. **`curl … | bash` stdin is the script itself** — prompts must read from `/dev/tty`; with no TTY and no `--yes`, abort with "re-run with --yes or in a terminal". (Test in Task 6.)
2. **User already has real config dirs/files** (`~/.config/niri/config.kdl`, `~/.zshrc`, real `~/.config/alacritty/`) — back up files, never delete; stow must succeed after. (Test in Task 9.)
3. **Interrupted run** (Ctrl-C after backups, before stow) — re-running completes without duplicating backups or losing files. (Test in Task 9.)
4. **`$HOME` with a space / unusual username** — every path quoted. (Test fixture `HOME="$TMP/user name"` used in Tasks 9 and 11.)
5. **dnf failure mid-run** (offline, PackageKit lock) — plain-English error naming the step, log path, non-zero exit, nothing half-linked. (Test in Task 7.)

---

### Task 1: Repo hygiene and portable zsh

**Files:**
- Modify: `.gitignore`, `zsh/.zshrc`
- Remove from git (keep on disk): `gtk/.config/gtk-3.0/bookmarks`
- Delete: `niri/.local/bin/__pycache__/`, `theme/__pycache__/`
- Test: `tests/test_hygiene.sh`

- [ ] **Step 1: Write the failing test** `tests/test_hygiene.sh` (standalone for now; Task 5 folds it into the harness):
  - `git ls-files | grep -c __pycache__` equals `0`
  - `git ls-files gtk/.config/gtk-3.0/bookmarks` is empty, and `git check-ignore -q gtk/.config/gtk-3.0/bookmarks` succeeds
  - `git check-ignore -q niri/.config/niri/local.kdl` succeeds
  - `grep -c dorville zsh/.zshrc` equals `0`
  - `zsh -n zsh/.zshrc` succeeds
  - `zsh -c 'source zsh/.zshrc; whence -w fastfetch'` prints `fastfetch: function`
- [ ] **Step 2: Run** `bash tests/test_hygiene.sh` — expect FAIL.
- [ ] **Step 3: Implement.** `git rm -r --cached` the pycache dirs and bookmarks (bookmarks stays on disk — the owner's `~/.config/gtk-3.0` is a folded link into the repo). Add to `.gitignore`: `gtk/.config/gtk-3.0/bookmarks`, `niri/.config/niri/local.kdl`. In `.zshrc`: generic header comment; add `fastfetch() { if [ -f "${XDG_CACHE_HOME:-$HOME/.cache}/theme/fastfetch.jsonc" ]; then command fastfetch -c "${XDG_CACHE_HOME:-$HOME/.cache}/theme/fastfetch.jsonc" "$@"; else command fastfetch "$@"; fi }` before the launch-time `fastfetch` call (replaces the owner's hand-made `~/.local/bin/fastfetch` wrapper's job for everyone).
- [ ] **Step 4: Run** test — expect PASS. Confirm `~/.config/gtk-3.0/bookmarks` still exists.
- [ ] **Step 5: Commit** (ask first) `chore: untrack personal and generated files, portable zsh fastfetch`

### Task 2: Portable niri config (owner's outputs move to `local.kdl`)

**Files:**
- Create (owner machine only, gitignored): `~/.config/niri/local.kdl`
- Modify: `niri/.config/niri/config.kdl:7`, `:91-111`, `:176`
- Test: `tests/test_niri_config.sh`

- [ ] **Step 1: Write the failing test:**
  - `grep -c /home/ niri/.config/niri/config.kdl` equals `0`
  - `grep -cE '^output ' niri/.config/niri/config.kdl` equals `0`
  - `grep -q '^include "local.kdl"' …` and `grep -q '^include "~/.cache/theme/niri.kdl"' …`
  - In a temp `HOME` containing `.cache/theme/niri.kdl` (copy of the real generated one, or a minimal `layout {}`) and a copy of the niri dir with an empty `local.kdl`: `HOME=$tmp niri validate -c "$tmp/niri/config.kdl"` exits 0. Skip (print SKIP) if `niri` is not installed.
- [ ] **Step 2: Run** — expect FAIL.
- [ ] **Step 3: Owner data first:** write the current `output "DP-2" {…}` and `output "HDMI-A-1" {…}` blocks (lines 101-111, with their explanatory comments) into `~/.config/niri/local.kdl` **before** editing `config.kdl` (a missing included file makes niri reject the whole config — verified on niri 26.04).
- [ ] **Step 4: Implement:** theme include → `include "~/.cache/theme/niri.kdl"` (niri expands `~`, verified); replace the output blocks with a comment pointing at `local.kdl` and the Display settings page, then `include "local.kdl"` at the end of the file (relative includes resolve beside `config.kdl`, verified through a symlinked dir); wallpaper line → `spawn-sh-at-startup "$HOME/dotfiles/theme/wallpaper.py --start"`.
- [ ] **Step 5: Run** test — PASS; then `niri validate` on the live config and `niri msg action load-config-file`; confirm the owner's dual-monitor layout is unchanged (`niri msg outputs`).
- [ ] **Step 6: Commit** (ask first) `feat(niri): move machine-specific outputs to local.kdl`

### Task 3: Generalize the `display` script

**Files:**
- Modify: `niri/.local/bin/display`
- Test: `tests/test_display.py` (loads the extensionless script via `importlib.machinery.SourceFileLoader`)

**Interfaces:**
- Produces: `LOCAL_CONFIG_PATH = ~/.config/niri/local.kdl`; `ensure_local_config() -> str` (creates empty file + parent dirs if missing, returns path); `update_kdl_output_scale(content: str, name: str, scale: float) -> str` (no `physical_h` param); `restack_below(displays: list[dict], name: str, new_scale: float) -> list[tuple[str, int, int]]`.

- [ ] **Step 1: Write failing tests:**
  - `test_no_hardcoded_outputs`: script source contains neither `DP-2` nor `HDMI-A-1` nor `~/dotfiles`.
  - `test_persist_writes_local_only`: with `HOME` = temp dir, `apply_config` (with `run_niri_cmd` patched to return `""` / fake JSON) writes an `output "X"` block to `$HOME/.config/niri/local.kdl` and leaves a sentinel `config.kdl` byte-identical.
  - `test_ensure_local_config_creates_file`.
  - `test_restack_below_moves_flush_output`: displays A `{x:0,y:0,width:3840,height:2160,logical_height:1234,scale:1.75}` and B `{x:0,y:1234}`; `restack_below(displays,"A",1.5)` → `[("B",0,1440)]`.
  - `test_restack_below_ignores_non_adjacent`: B at `y=2000` → `[]`.
  - `test_update_scale_adds_block_when_missing` / `…replaces_existing`.
- [ ] **Step 2: Run** `python3 -m unittest tests/test_display.py -v` — expect FAIL.
- [ ] **Step 3: Implement.** Persist to `ensure_local_config()` instead of `get_config_file()` (delete `DOTFILES_CONFIG_PATH`/`get_config_file`). Replace both DP-2/HDMI-A-1 branches with `restack_below`: an output is "directly below" when `|other.y − (out.y + out.logical_height)| ≤ 1` and x-ranges overlap; new y = `out.y + round(out.height / new_scale)`. Skip outputs the caller positioned explicitly.
- [ ] **Step 4: Run** tests — PASS. Manually on owner machine: `display set-scale DP-2 1.5` then back to `1.75`; HDMI-A-1 follows; changes land in `local.kdl`; `git status` clean.
- [ ] **Step 5: Commit** (ask first) `refactor(display): persist to local.kdl, general restacking`

### Task 4: Shippable default wallpaper

**Files:**
- Create: `theme/make-default-wallpaper.sh`, `theme/default-wallpaper.png` (3840×2160)
- Modify: `theme/wallpaper.py:85-98`
- Test: `tests/test_wallpaper.py`

**Interfaces:** Produces `DEFAULT_WALLPAPER` (absolute path of `theme/default-wallpaper.png`, resolved from `__file__` via `os.path.realpath`).

- [ ] **Step 1: Failing tests** (set `HOME` to a temp dir before importing): empty `~/Wallpapers`, no active symlink → `get_active_wallpaper() == DEFAULT_WALLPAPER`; one file in `~/Wallpapers` → that file; source has no `Tree.mp4`; `DEFAULT_WALLPAPER` exists.
- [ ] **Step 2: Run** — FAIL.
- [ ] **Step 3: Implement.** Generator: ffmpeg `lavfi` `gradients` source (or `color` + `vignette`) from `colors.json` `bases.minimal.background` `#111111` to `surface_variant` `#222222`, 3840×2160, one frame, `-pix_fmt rgb24`. Run it, commit the PNG. Fallback order in `get_active_wallpaper`: active symlink → first of `list_available_files()` → `DEFAULT_WALLPAPER`.
- [ ] **Step 4: Run** — PASS. Owner's active wallpaper (Tree.mp4 via symlink) unchanged.
- [ ] **Step 5: Commit** (ask first) `feat(theme): ship generated default wallpaper, drop Tree.mp4 fallback`

### Task 5: Test harness and `lib/ui.sh`

**Files:**
- Create: `tests/lib.sh`, `tests/run.sh`, `tests/stubs/{sudo,dnf,rpm,fc-list,chsh,curl,getent}`, `lib/ui.sh`, `tests/test_ui.sh`
- Modify: move `tests/test_hygiene.sh`, `tests/test_niri_config.sh` onto the harness

**Interfaces:**
- `tests/lib.sh`: `assert_eq ACTUAL EXPECTED [MSG]`, `assert_contains HAYSTACK NEEDLE`, `assert_file PATH`, `assert_link PATH TARGET_SUBSTR`, `mk_home` (prints a fresh temp `HOME` path containing a space), `with_stubs` (prepends `tests/stubs` to `PATH`, sets `STUB_LOG`). `tests/run.sh` runs every `tests/test_*.sh` and `tests/test_*.py`, prints pass/fail counts, exits non-zero on any failure.
- Stubs log `"$(basename "$0") $*"` to `$STUB_LOG`. `rpm -q X` succeeds iff `X` is a line in `$STUB_RPM_INSTALLED`. `dnf` exits `$STUB_DNF_EXIT` (default 0). `sudo` execs its args (handles `-v`, `-n true`). `fc-list` prints `$STUB_FONTS`.
- `lib/ui.sh`: `ui_header TITLE`, `ui_info MSG`, `ui_ok MSG`, `ui_warn MSG`, `ui_error MSG`, `ui_confirm PROMPT DEFAULT(y|n)` → 0/1, `ui_checklist RESULT_ARRAY_NAME "key|label|default(on|off)"...`, `ui_spin MSG CMD...` (runs CMD with output to `$DOTS_LOG`; spinner only on TTY; returns CMD's status). Input from `${DOTS_TTY:-/dev/tty}`. Colors only if stdout is a TTY and `NO_COLOR` unset. Monochrome palette matching the rice (white/grey + one accent).

- [ ] **Step 1: Failing tests** `tests/test_ui.sh`: `ui_confirm` with `DOTS_TTY` = file containing `\n` returns default; containing `y` returns 0; `ui_checklist` with input `2\n\n` toggles item 2; `ui_spin "x" false` returns 1 and writes to `$DOTS_LOG`; no escape codes in output when piped.
- [ ] **Step 2: Run** `bash tests/run.sh` — FAIL.
- [ ] **Step 3: Implement** harness, stubs, `lib/ui.sh`.
- [ ] **Step 4: Run** — PASS.
- [ ] **Step 5: Commit** (ask first) `feat(installer): test harness and terminal UI library`

### Task 6: `lib/common.sh` — preflight, choices, logging, errors

**Files:** Create `lib/common.sh`, `tests/test_common.sh`

**Interfaces:**
- Vars: `DOTFILES_DIR` (default `$HOME/dotfiles`), `DOTS_STATE_DIR` (`$HOME/.config/dotfiles`), `DOTS_LOG`, `DOTS_OS_RELEASE` (default `/etc/os-release`), `DOTS_OSTREE_MARKER` (default `/run/ostree-booted`), `DOTS_ASSUME_DEFAULTS` (0/1, set by `--yes`), `DOTS_ACCEPT_SYSTEM` (0/1), `DOTS_DRY_RUN` (0/1), array `PLAN`.
- `preflight` → 0, or prints the reason via `ui_error` and returns 1. Order: root → OS → Atomic → no TTY and not `--yes` → network (`curl -fsS --max-time 5 https://copr.fedorainfracloud.org` ) → `sudo -v` + background keep-alive loop killed on EXIT.
- `choices_get KEY DEFAULT`, `choices_set KEY VALUE` (atomic write, `key=value` lines), `choices_has KEY`.
- `ask_user KEY PROMPT DEFAULT` → 0/1: saved answer if present; else default under `--yes`; else `ui_confirm`; saves answer.
- `ask_system KEY PROMPT` → 0/1/2: saved `yes` → 0; `--accept-system` → 0 (saves yes); `--yes` without it → 2 ("needs consent"); else `ui_confirm` (default n) and save.
- `plan_add STEP DESCRIPTION`; `on_error` ERR trap: `ui_error "Step '<current step>' failed. Details: $DOTS_LOG"`, exit 1. `CURRENT_STEP` var set by the runner.

- [ ] **Step 1: Failing tests:** root (`EUID` faked via `DOTS_EUID` override) refused; `ID=ubuntu` refused with "Fedora only"; marker present → "Atomic"; no TTY without `--yes` → message containing `--yes`; `ask_system` returns 2 under `--yes` with no saved answer and 0 after `choices_set copr_quickshell yes`; choices persist across subshells; `HOME` with space works.
- [ ] **Step 2: Run** — FAIL. **Step 3: Implement.** **Step 4: Run** — PASS.
- [ ] **Step 5: Commit** (ask first) `feat(installer): preflight, choices and error handling`

### Task 7: Steps — repos, packages, binaries

**Files:** Create `packages/fedora.txt`, `lib/steps/10-repos.sh`, `lib/steps/20-packages.sh`, `lib/steps/30-binaries.sh`, `tests/test_packages.sh`

**Interfaces:** `plan_repos`/`apply_repos`, `plan_packages`/`apply_packages`, `plan_binaries`/`apply_binaries`. `read_package_list FILE` → prints names (strips comments/blank lines).

- `packages/fedora.txt` (verify each with `dnf repoquery` on current Fedora): `niri quickshell alacritty stow python3 ffmpeg-free wireplumber playerctl brightnessctl fastfetch zsh zsh-autosuggestions zsh-syntax-highlighting xwayland-satellite swaylock nautilus google-noto-sans-cjk-vf-fonts git curl unzip fontconfig`. Comment marks `quickshell` as COPR.
- Repos: COPR `lionheartp/Hyprland` via `ask_system copr_quickshell`; declining → `ui_error` explaining QuickShell is required, exit 1. Already enabled (`dnf copr list`) → no plan entry. Ensure `dnf-plugins-core`.
- Packages: plan lists only names where `rpm -q` fails; apply one `sudo dnf install -y` via `ui_spin`.
- Binaries: `starship` (official installer `-b "$HOME/.local/bin" -y`), `swww` + `swww-daemon` (verify upstream ships prebuilt Linux binaries; if not, find a maintained COPR and gate it with `ask_system copr_swww`; record the choice in `docs/installer.md`). Skip any already on `PATH`.

- [ ] **Step 1: Failing tests** with stubs: all installed → `PLAN` empty for packages; two missing → one plan entry naming both and one `dnf install` call; `STUB_DNF_EXIT=1` → `apply_packages` returns non-zero and the runner prints the step name + log path (Review Focus 5); COPR declined → exit 1 with "QuickShell"; `swww` already on `PATH` → no binaries entry.
- [ ] **Step 2–4:** run FAIL → implement → run PASS.
- [ ] **Step 5: Commit** (ask first) `feat(installer): repo, package and binary steps`

### Task 8: Step — fonts

**Files:** Create `lib/steps/40-fonts.sh`, `tests/test_fonts.sh`

- Installs the Nerd Font named in `docs/fonts-and-glyphs.md` into `~/.local/share/fonts/<FontName>/` from the official nerd-fonts GitHub release zip, then `fc-cache -f`. Skip when `fc-list` already lists it.
- [ ] **Step 1: Failing tests:** `STUB_FONTS` containing the font → no plan entry; empty → one entry; apply downloads via `curl` stub (fixture zip in `tests/fixtures/`) and unpacks to the expected dir.
- [ ] **Step 2–4:** FAIL → implement → PASS.
- [ ] **Step 5: Commit** (ask first) `feat(installer): nerd font step`

### Task 9: Step — links (stow, backups, owner migration)

**Files:** Create `lib/steps/50-links.sh`, `tests/test_links.sh`, `dots/.local/bin/dots` (placeholder: prints "dots: not implemented yet", exit 1 — replaced in Task 13, so the `dots` package exists to stow)

**Interfaces:**
- `CORE_PACKAGES=(alacritty fastfetch gtk niri quickshell zsh dots)`; `OPTIONAL_PACKAGES=(webapps)` (stowed with `--no-folding`); `OWNER_ONLY=(claude)` — never referenced by any stow call.
- `classify_target PKG RELPATH` → prints one of `ok` (target or an ancestor is a link resolving into `$DOTFILES_DIR/$PKG`, relative), `relink` (resolves into the repo but via an absolute/hand-made link — e.g. owner's `~/.config/quickshell`, `~/.config/fastfetch`), `backup` (real file), `free`.
- `backup_path ABS_PATH` → moves into `$BACKUP_DIR/<relative to HOME>`, appends `moved\t<relpath>` to `$BACKUP_DIR/MANIFEST`; relinks append `relinked\t<relpath>\t<old target>` and just remove the link. `BACKUP_DIR` is created once per run, lazily.
- After handling, `stow -d "$DOTFILES_DIR" -t "$HOME" [--no-folding] PKG`; then `stow -n` again must report nothing (verify step).
- `stowed_packages` saved to choices (`stowed=alacritty,fastfetch,…`) for `dots`.

- [ ] **Step 1: Failing tests** (temp `HOME` with a space, a copy of the repo as `DOTFILES_DIR`):
  - fresh home → all packages linked, no backup dir created.
  - existing real `~/.zshrc` and real `~/.config/niri/config.kdl` → both in backup with MANIFEST lines, links correct (Review Focus 2).
  - absolute symlink `~/.config/quickshell -> $DOTFILES_DIR/quickshell/.config/quickshell` → classified `relink`, replaced by a stow-owned relative link.
  - run twice → second run plan empty, still one backup dir.
  - interrupted: run backups only (call `apply_links` with `DOTS_TEST_STOP_AFTER_BACKUP=1`), then full run → completes, files intact (Review Focus 3).
  - `claude` never appears in `$STUB_LOG` or link targets.
- [ ] **Step 2–4:** FAIL → implement → PASS.
- [ ] **Step 5: Commit** (ask first) `feat(installer): stow links with backups and migration`

### Task 10: Steps — configure, optional components, shell

**Files:** Create `lib/steps/60-configure.sh`, `lib/steps/70-optional.sh`, `lib/steps/80-shell.sh`, `tests/test_configure.sh`

- Configure: create empty `~/.config/niri/local.kdl` if missing (must precede first niri start); `python3 "$DOTFILES_DIR/theme/apply.py"`; if `~/Wallpapers` has no files, copy `theme/default-wallpaper.png` in.
- Optional (via `ui_checklist`, defaults off, saved as `opt_webapps`, `opt_zen`, `opt_zed`): webapps → stow `webapps --no-folding` + `webapp sync` (adds `chromium` to packages); Zen → `ask_system copr_zen` for COPR `sneexy/zen-browser` then `dnf install zen-browser`; Zed → upstream `curl -f https://zed.dev/install.sh | sh`. Under `--yes`, saved answers only.
- Shell: if login shell isn't zsh, `ask_system chsh_zsh "Make zsh your default shell?"` → `chsh -s "$(command -v zsh)"`.
- [ ] **Step 1: Failing tests:** `local.kdl` created only if missing (existing content preserved); wallpaper copied only into empty dir; optional choices remembered across runs under `--yes`; chsh never called under `--yes` without consent.
- [ ] **Step 2–4:** FAIL → implement → PASS.
- [ ] **Step 5: Commit** (ask first) `feat(installer): configure, optional components, shell`

### Task 11: `install.sh` — orchestration and screens

**Files:** Create `install.sh`, `tests/test_install.sh`

**Interfaces:** Flags `--dry-run`, `--yes`, `--accept-system`, `--help`. Runner: `STEPS=(repos packages binaries fonts links configure optional shell)`; for each, set `CURRENT_STEP`, call `plan_<s>`; render summary grouped by step with counts ("N packages, M configs linked, K files backed up"); `--dry-run` exits 0 here; confirm; apply each; final screen (what changed, backup dir, "Log out and choose **Niri** at your login screen", "Run `dots doctor` anytime"). If any `ask_system` returned 2: list every pending consent and exit 3 with "re-run interactively or add --accept-system".

- [ ] **Step 1: Failing end-to-end tests** (stubs, temp `HOME` with space, `DOTS_TTY` fixture): `--dry-run` makes zero changes (filesystem snapshot equal) and prints summary; `--yes --accept-system` full run → exit 0, links present, choices saved; second `--yes` run → "Nothing to do"; `--yes` alone on a fresh home → exit 3 listing `copr_quickshell` and `chsh_zsh`; non-TTY without `--yes` → exits with message (Review Focus 1).
- [ ] **Step 2–4:** FAIL → implement → PASS.
- [ ] **Step 5: Commit** (ask first) `feat(installer): install.sh orchestration`

### Task 12: `bootstrap.sh`

**Files:** Create `bootstrap.sh`, `tests/test_bootstrap.sh`

- `REPO_URL` constant (placeholder `https://github.com/OWNER/dotfiles.git` until the remote exists — see spec "Open before shipping"). Ensures `git` (asks to `sudo dnf install git` if missing). If `~/dotfiles` missing → `git clone --branch main`. If it exists and `git -C ~/dotfiles remote get-url origin` matches `REPO_URL` (normalize `.git`/ssh vs https) → `git pull --ff-only`. Otherwise → error "~/dotfiles already exists and isn't this repo; move it aside and re-run", exit 1. Then `exec bash ~/dotfiles/install.sh "$@" </dev/tty` (only when `/dev/tty` is readable; else pass through, and install.sh enforces `--yes`). Whole body wrapped in a `main` function called on the last line, so a truncated download can't run half a script.
- [ ] **Step 1: Failing tests** with a local bare repo as `REPO_URL`: fresh → clones; matching existing → pulls; foreign `~/dotfiles` → exit 1 with the message and directory untouched.
- [ ] **Step 2–4:** FAIL → implement → PASS.
- [ ] **Step 5: Commit** (ask first) `feat(installer): curl bootstrap`

### Task 13: `dots` command

**Files:** Create `dots/.local/bin/dots`, `tests/test_dots.sh`

- `dots update`: refuse if `git -C "$DOTFILES_DIR" status --porcelain --untracked-files=no` is non-empty; `git pull --ff-only`; `install.sh --yes` (stops and asks on new system-wide changes per Task 11 exit 3 → re-run interactively automatically when on a TTY).
- `dots doctor [--no-session]`: checks with ✓/✗ lines — `niri` session file in `/usr/share/wayland-sessions/`, `qs` on PATH, Nerd Font + Noto CJK in `fc-list`, every stowed package link correct (`stow -n` clean), `swww` on PATH, `local.kdl` exists, `niri validate` passes, keybind apps (`zen-browser`, `zed`, `nautilus`) present (warn only), `~/.local/bin/fastfetch` shadowing the system one (warn). `--no-session` skips checks needing a running compositor. Exit 1 if any ✗.
- `dots uninstall`: unstow packages listed in choices `stowed=` (never `claude`); restore latest backup per MANIFEST (`moved` → move back; `relinked` → recreate old link); print the `dnf remove` / font / binary removal commands without running them.
- [ ] **Step 1: Failing tests:** dirty tracked file → update refuses; untracked `local.kdl` doesn't count as dirty; doctor on a broken link reports ✗ and exits 1; install → uninstall round-trip restores the original `~/.zshrc` byte-identical and leaves no links into the repo.
- [ ] **Step 2–4:** FAIL → implement → PASS.
- [ ] **Step 5: Commit** (ask first) `feat(installer): dots update, doctor and uninstall`

### Task 14: CI and container test

**Files:** Create `tests/container.sh`, `.github/workflows/ci.yml`

- `tests/container.sh`: uses `podman` or `docker`; `fedora:latest`; creates non-root user `tester` with passwordless sudo; copies repo to `/home/tester/dotfiles`; runs `install.sh --yes --accept-system`, `dots doctor --no-session`, then `install.sh --yes` again and asserts "Nothing to do".
- `ci.yml` on push and PR: job `lint` (shellcheck via `koalaman/shellcheck` container on `bootstrap.sh install.sh lib/**/*.sh dots/.local/bin/dots tests/*.sh`), job `unit` (`bash tests/run.sh`), job `fedora` (`tests/container.sh`).
- [ ] **Step 1:** Run `tests/container.sh` locally (Docker is available on the owner machine) — expect it to surface real-package issues; fix in the owning step files.
- [ ] **Step 2:** Run shellcheck via container locally — zero warnings.
- [ ] **Step 3: Commit** (ask first) `ci: lint, unit and fedora container install`

### Task 15: Docs and owner acceptance

**Files:** Modify `README.md`, `docs/README.md`; Create `docs/installer.md`

- README: "Install" section first (one-liner, Fedora-only note with minimum release found in Task 7/14, what it changes, `--dry-run`); current stow commands → "Manual install"; System Overview's Ly line → "Owner's setup: Ly (not installed)"; mark `claude/` and `.zed/` as personal; all `file:///home/dorville/...` links → relative.
- `docs/installer.md`: architecture (step contract), choices keys, flags, exit codes (0/1/3), package sources and why, how to add a step, how `local.kdl` works.
- [ ] **Step 1:** `grep -rn 'file:///home' README.md docs/` → no matches.
- [ ] **Step 2: Owner acceptance (manual, on the owner machine):** `./install.sh --dry-run` shows the migration (quickshell/fastfetch relinks, no backups of correct links, nothing for `claude`); run `./install.sh`; `dots doctor` all ✓; dual-monitor layout, theme, wallpaper, launcher, webapps unchanged; `git status` clean.
- [ ] **Step 3: Commit** (ask first) `docs: installer guide and README install section`
