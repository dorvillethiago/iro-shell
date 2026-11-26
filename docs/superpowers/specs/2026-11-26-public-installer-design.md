# Public Installer — Design

Date: 2026-11-26 · Branch: `feat/public-installer` (from `main`)

## Intent

Anyone — literally anyone who finds this repo — should be able to take a fresh
Fedora machine, run one command, and end up with this desktop (Niri + QuickShell +
Alacritty + theme engine), adapted to *their* username and monitors. The repo
stays the owner's daily driver: the owner keeps using it exactly as today, and
their machine-specific setup must survive.

Quality bar: the best install experience we can build — clear, guided, honest
about what it changes, safe to re-run, easy to update and undo.

## Goals

- One-line bootstrap (`curl -fsSL <raw url>/bootstrap.sh | bash`) that clones the
  repo to `~/dotfiles` and runs `install.sh`.
- Guided terminal UI in **pure Bash** (no gum, no Python TUI): styled headers,
  y/n prompts, a checkbox-style menu for optional parts, spinners, a final
  "what's next" screen (log out, pick the Niri session at the login screen).
- Plan-then-apply: compute everything that would change, show a summary
  ("N packages, M configs linked, K existing files backed up"), confirm, then act.
  `--dry-run` stops after the summary.
- Robust: `set -euo pipefail`, an `ERR` trap that prints a plain-English failure
  and the log path (`~/.cache/dotfiles/install.log`), every step idempotent
  (check before act), re-running is always safe and resumes cleanly.
- A `dots` command installed to `~/.local/bin`: `dots update`, `dots doctor`,
  `dots uninstall`.
- Works on any monitor setup out of the box.
- CI: shellcheck on all shell, plus a full non-interactive install into a fresh
  Fedora container on every push.

## Non-goals

- Other distros. Fedora only. Non-Fedora exits early with a clear "Fedora only
  for now" message listing what would be needed manually. (Arch may come later;
  nothing here should make that harder, but don't build for it.)
- Replacing chezmoi/Ansible-style features (templating engine, remote state).
- Managing the login screen / display manager.

## Anti-goals (failure even if it "works")

- Silently changing system-wide things. Every system-wide change asks first.
- Overwriting or deleting a user's existing files without a backup.
- Touching the display manager in any way. (Ly is the owner's personal choice;
  there is no DM code in the repo and none will be added. README's "Display
  Manager: Ly" line gets reworded as the owner's own setup.)
- Shipping the owner's personal config or non-redistributable assets to users.
- Committed config files getting rewritten at runtime (dirty git tree → broken
  `dots update` for users).

## Constraints

- Pure Bash + GNU Stow. Stow stays (Fedora repo, existing docs and layout are
  built on it). No other tooling required beyond what fresh Fedora + dnf provide.
- Must not run as root; asks for sudo once and keeps it alive for the run.
- Preflight guards: Fedora (`/etc/os-release`), not root, network reachable,
  sudo works.
- Existing user owner workflow (`stow ...` from README) keeps working.

## Approaches considered

| Approach | Trade-off | Verdict |
|---|---|---|
| **Bash + Stow** | Full control of UX; zero bootstrap deps; robustness depends on discipline (idempotent steps, strict mode, CI) | **Chosen** |
| chezmoi | Best-in-class templating for per-machine differences; but migrates the whole repo off Stow, rewrites docs, users learn chezmoi commands, UX looks like chezmoi not like this rice | Rejected — machine-specific surface is ~5 lines |
| Ansible playbook | Strongest system-state idempotency; but needs Ansible bootstrapped on a fresh box, noisy output, poor fit for a friendly installer | Rejected |

Owner picked Bash, explicitly without gum ("robust without those tools").

## Decisions made with the owner

1. **Audience:** the public.
2. **Distro:** Fedora only.
3. **Display manager:** not touched. Users log in via whatever they have
   (GDM/SDDM/…) and pick the Niri session.
4. **Wallpaper:** `Tree.mp4` is not the owner's and is **not** shipped. It stays
   in the owner's local `~/Wallpapers`.
5. **Tooling:** pure Bash + Stow.
6. **Base branch:** `main` (repo has no `development` branch and no remote yet).
7. **Owner dogfoods the installer:** the owner's own machine is migrated onto
   `install.sh` / `dots update` (see "Owner migration").
8. **Users track `main`:** `bootstrap.sh` clones `main`, `dots update` pulls
   `main`. No tags or release step. Consequence: `main` must always be
   shippable — owner work happens on feature branches (already the owner's git
   workflow), and CI must pass on every push to `main`.

## The design

### Repo additions

```
bootstrap.sh            # curl target: checks git, clones to ~/dotfiles (or pulls), execs install.sh
install.sh              # entry point; flags: --dry-run, --yes (non-interactive, defaults), --help
lib/ui.sh               # colors, headers, prompts, checkbox menu, spinner (ANSI + read)
lib/steps/*.sh          # one file per step; each exposes plan_<step> and apply_<step>
packages/fedora.txt     # dnf packages (core), one per line, comments allowed
dots/.local/bin/dots    # post-install command (stow package "dots")
.github/workflows/ci.yml
```

Each step is a pair: `plan_*` (read-only, records intended actions) and
`apply_*` (idempotent: checks current state, acts only if needed). The summary
screen is built from the plan output.

### Install flow

1. Preflight guards (Fedora, non-root, network, sudo).
2. Welcome screen: what this is, what it will do.
3. Choices:
   - **Required (asks, because system-wide):** enable the QuickShell COPR —
     declining aborts with an explanation (QuickShell is mandatory).
   - **Optional (asks):** make zsh the default shell (`chsh`).
   - **Optional components (checkbox menu, default off):** web apps
     (`webapps` package + `webapp sync`), extra apps referenced by keybinds
     (Zen Browser, Zed). `claude/` and `.zed/` are never offered — owner-only.
4. Plan → summary → confirm (or stop here on `--dry-run`).
5. Apply, in order: packages (dnf, COPR) → Nerd Fonts into `~/.local/share/fonts`
   (per `docs/fonts-and-glyphs.md`; skip if `fc-list` already has them) →
   backups → stow packages → create local override files → `theme/apply.py` →
   seed default wallpaper → optional components → chsh.
6. Final screen: what changed, where backups are, "log out and choose Niri",
   pointer to `dots doctor`.

### Conflicting files

Before stowing, any real file (not a correct symlink) at a target path is moved
to `~/.dotfiles-backup/<timestamp>/<same relative path>`, and a manifest is
written there. `dots uninstall` uses it to restore.

### Machine-specific values (the generalization work)

- **Paths:** remove every `/home/dorville` from shipped files.
  - `niri/config.kdl`: `include "/home/dorville/.cache/theme/niri.kdl"` and
    `spawn-at-startup "/home/dorville/dotfiles/theme/wallpaper.py"` → home-relative
    (verify which forms niri accepts: `~` in include / spawn; otherwise
    `spawn-sh-at-startup` with `$HOME`, and for include, the generated path
    strategy the builder verifies works).
  - `gtk-3.0/bookmarks`: removed from the shipped package (owner-personal).
  - `niri/.local/bin/display`: drop the hard-coded `~/dotfiles/...` fallback path.
- **Monitors:** the shipped `config.kdl` has **no `output` blocks**; niri
  auto-arranges. `config.kdl` gains `include "<home>/.config/niri/local.kdl"`;
  the installer creates an empty `local.kdl` if missing (untracked, not stowed).
  The `display` script and `DisplayPage.qml` are generalized: no `DP-2` /
  `HDMI-A-1` special cases, and persisted output settings are written to
  `local.kdl`, **never** to the stowed, committed `config.kdl`. The owner's
  current `DP-2`/`HDMI-A-1` blocks move into their own `local.kdl`.
  The owner's "re-position HDMI-A-1 when DP-2 scale changes" behavior becomes a
  general rule (if stacked outputs exist, keep the lower one flush under the
  upper one after a scale change) — or is dropped if it can't be made general;
  builder's call, flag it in the PR.
- **Wallpaper:** a generated still image (derived from `theme/colors.json`
  default base + accent) is shipped in the repo as the default; the installer
  copies it into `~/Wallpapers` if that directory has no wallpapers.
  `wallpaper.py` falls back to that image instead of `Tree.mp4`.

### Owner migration

The owner runs the same installer. Their machine differs from a fresh install,
so `install.sh` must recognize and convert these states (plan shows them,
apply converts them, with backups like any other conflict):

- `~/.config/quickshell` is a hand-made absolute symlink into the repo →
  replaced by the stow-managed link.
- Hand-installed binaries in `~/.local/bin` (`swww`, `starship`, `zed`, a real
  `fastfetch` file) → if the installer provides the same tool another way,
  back up and replace; otherwise leave in place and report in the summary.
- Folded stow links (`~/.config/niri`, `~/.config/alacritty`) → left as-is if
  they already point at the right place (correct links are not conflicts).
- `DP-2` / `HDMI-A-1` output blocks → moved out of `config.kdl` into the
  owner's `~/.config/niri/local.kdl` (one-time, done by the builder as part of
  this work, before the blocks are removed from the shipped config).
- `gtk-3.0/bookmarks` leaving the package → the owner's link would break;
  convert it to a real file with the same contents before unstowing.
- Owner-only packages (`claude`) are never touched by `install.sh`,
  `dots update` or `dots uninstall`; the owner keeps stowing them manually.

Acceptance: running `install.sh` on the owner's machine, then
`dots doctor`, reports all green and the desktop looks and behaves as before
(including the dual-monitor layout).

### Repo hygiene

- Remove committed `niri/.local/bin/__pycache__/` and `theme/__pycache__/`
  (already ignored going forward).
- `claude/`, `.zed/`: stay in the repo, never installed by the installer;
  README marks them as the owner's personal packages.
- README: new "Install" section at the top with the one-liner; the current Stow
  instructions become "Manual install"; System Overview's Ly line reworded as
  the owner's personal setup; `file:///home/dorville/...` doc links → relative links.

### `dots` command

- `dots update` — `git pull --ff-only` in `~/dotfiles`, re-run `install.sh --yes`
  (idempotent, picks up new packages/configs), re-apply theme. Refuses with a
  clear message if the working tree is dirty.
- `dots doctor` — checks and reports: niri session file present, `qs` runnable,
  Nerd Font + CJK fonts in `fc-list`, all stow links correct, swww present,
  `local.kdl` exists, keybind apps installed (warn only).
- `dots uninstall` — unstow all packages, restore backups from the latest
  manifest, leave packages installed (prints the dnf command to remove them).

### Dependencies (to be verified per package by the builder)

Referenced by the configs/scripts: niri, quickshell (COPR), alacritty, stow,
python3, swww, ffmpeg, wpctl (wireplumber), playerctl, brightnessctl, fastfetch,
starship, zsh, zsh-autosuggestions, zsh-syntax-highlighting, xwayland-satellite,
swaylock, nautilus, chromium (webapps only), Nerd Fonts, Noto CJK.
Some (e.g. swww, starship) may not be in Fedora's main repos — the builder
verifies the source for each and prefers official Fedora repos, then a
well-known COPR (asked for, like QuickShell), then upstream release binaries
into `~/.local/bin`.

### CI

GitHub Actions: `shellcheck` on `bootstrap.sh`, `install.sh`, `lib/**`, `dots`;
a job that runs `install.sh --yes` inside a `fedora:latest` container as a
non-root user with passwordless sudo, then `dots doctor --no-session` (skip
checks that need a running compositor), then runs `install.sh --yes` a second
time to prove idempotency.

## Calls made by Claude (after builder review — owner to check)

- **Existing `~/dotfiles` that isn't this repo:** `bootstrap.sh` aborts with a
  clear message (move it aside, then re-run). No relocatable install dir —
  `$HOME/dotfiles` is referenced in `theme/apply.py`, several QML files,
  `display`, and `config.kdl`; making it relocatable is out of scope. If
  `~/dotfiles` *is* this repo (matching remote URL), it pulls instead.
- **Consent and remembered choices:** answers are saved to
  `~/.config/dotfiles/choices` and reused on later runs. `--yes` means "reuse
  saved answers, take defaults for anything unanswered" — it never consents to a
  *new* system-wide change. A separate `--accept-system` flag consents to
  COPR/chsh non-interactively (CI uses it). If `dots update` finds a new
  system-wide change (e.g. a new COPR), it stops and asks.
- **Where `local.kdl` lives:** written at `~/.config/niri/local.kdl`. Because
  stow may fold `~/.config/niri` into a repo symlink, that path can resolve
  inside the repo, so `niri/.config/niri/local.kdl` is added to `.gitignore`.
  `dots update`'s dirty check counts tracked changes only. Same rule for any
  other runtime-written file under a stowed directory.
- **Fedora variants:** Workstation and spins (dnf-based) only. Atomic variants
  (`/run/ostree-booted` present) are refused in preflight with a message.
  Minimum release = oldest release where niri, xwayland-satellite and the
  QuickShell COPR are all available (builder verifies, records it in README).
  CI runs on `fedora:latest`.
- **Uninstall scope:** `dots uninstall` only unstows packages the installer
  stowed (read from the choices file), never `claude`. Fonts and binaries it
  installed are listed with removal commands, not deleted.

## Left to the builder

- Exact UI look of `lib/ui.sh` (keep it restrained, match the rice's monochrome
  aesthetic).
- Package sources per dependency (see above).
- How the default wallpaper is generated (script in `theme/` vs. one-off,
  committed PNG — committed PNG is required either way).
- Whether the stacked-monitor auto-position rule is kept general or dropped.
- Log format and verbosity flags.

## Open before shipping (not blocking the build)

- The repo has no remote; the bootstrap URL needs the public GitHub location.
