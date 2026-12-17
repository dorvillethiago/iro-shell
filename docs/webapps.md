# Web Apps (`webapp`)

`webapp` runs websites such as WhatsApp Web as standalone desktop apps, in windows with no tabs and no URL bar, listed in the **QuickShell App Launcher** like any installed application. Each app runs on one of two engines (`"engine"` in its entry):

- **`chromium`** (the default for `add`): a Chromium `--app` window. All such apps share **one Chromium profile and process** by default; an app can opt into its own isolated profile. Chromium can't draw a see-through window, so these are opaque.
- **`firefox`** (WhatsApp and Notion in the defaults): Firefox in the app's own profile, `~/.local/share/webapps/firefox/NAME/`, with its own window class `webapp-NAME`. Its toolbars are hidden and its window is glass like the terminal's: see "Firefox apps" below.

- **Script:** `webapps/.local/bin/webapp` (Python 3, stdlib only) → stowed to `~/.local/bin/webapp`
- **Defaults:** `webapps/.config/webapps/defaults.json` → stowed to `~/.config/webapps/defaults.json`
- **Engines:** Chromium (`chromium-browser`, installed with the web apps option) and Firefox (`firefox`, installed with Iro; or `WEBAPP_FIREFOX`). Your default browser remains the everyday one.

> [!IMPORTANT]
> Stow this package with **`--no-folding`**:
> ```bash
> stow --no-folding --target=$HOME webapps
> ```
> Without it, Stow links the whole `~/.config/webapps/` *directory* into the repo, and anything written there would land in git. With it, `~/.config/webapps/` is a real directory that contains only the `defaults.json` symlink.

---

## Usage

```bash
webapp add web.whatsapp.com                          # named from the site: whatsapp
webapp add mail.google.com --title Gmail             # named from the title: gmail; https:// is implied
webapp add whatsapp https://web.whatsapp.com          # or give the name yourself
webapp add notion notion.so --icon ~/Pictures/n.png   # custom icon (file or URL)

webapp open whatsapp          # focus its window if open, otherwise launch it
webapp open whatsapp --new    # force a second window

webapp list                   # ● marks running apps
webapp list --json            # machine-readable (QuickShell integration)

webapp icon whatsapp          # re-fetch icon
webapp icon whatsapp ~/x.svg  # replace icon

webapp add work-slack slack.com --isolated   # own profile: e.g. a 2nd account on a site
webapp add chat chat.example.com --engine firefox   # glass window, own profile

webapp remove gmail           # remove launcher, keep login data
webapp remove gmail --purge   # isolated app: delete its profile; shared: see "Profiles"

webapp sync                   # regenerate all launchers from the registry
```

Names must be lowercase letters, digits and dashes (`whatsapp`, `google-chat`). Without one, `add` makes it from `--title`, or else from the site (`mail.google.com` is `google-mail`), adds `-2`, `-3`… when it's taken, and prints it (`added NAME: URL`).

After `add`, the app is immediately searchable in the App Launcher (`Super`) by its title.

---

## Firefox apps

On each `open`, `webapp` writes the profile's `user.js` (see-through window, `userChrome.css` read, no first-run pages or prompts, links to new windows). The theme engine writes the CSS to `~/.cache/theme/webapps/` (`theme/webapps.py`), and it reaches the app one of two ways:

- **Live** (the installer's way, with web apps picked): two files in Firefox's own folder, `iro-webapps.cfg` (`theme/firefox/iro.cfg`, the same script Zen gets) and `defaults/pref/iro-webapps.js`. Firefox runs the script at startup; in a profile under `~/.local/share/webapps/firefox/` it loads both sheets and looks at them once a second, so a new theme reaches a running app within a second; in any other profile it does nothing. Firefox runs one such script only: if another is set up (`general.config.filename`), the installer leaves Iro's out and says so. The profiles then link no CSS (Firefox would load it after the live sheets, and it would win); `webapp sync` takes out the links of profiles made before.
- **On restart**, when those files are missing: `webapp` links `chrome/userChrome.css` and `chrome/userContent.css` to the theme engine's files. Links, not `@import`: Firefox ignores a `file:` import in `userContent.css`.

- `userChrome.css` hides the toolbars and paints the window with the theme's base at the terminal's opacity, on `body`, where Firefox paints its backdrop since version 153. niri's blur does the rest.
- `userContent.css` has one block per site (`@-moz-document domain(...)`). WhatsApp: the rail, chat list and conversation are cleared to the glass, its wallpaper is hidden, received messages take the theme's surface and sent ones the base tinted toward the accent, and the message box is a veil of the text color. Archived, Calls, Status and settings open in a panel laid over the chat list, so the list fades out while that panel is open instead of showing through it. Notion: the sidebar, page and tables are cleared to the glass. Rules use the sites' color variables, ids, `data-testid` and named classes, never hashed class names.

A site's redesign can bring back an opaque panel; the rules then need a look.

Fedora's Firefox accepts only signed extensions, so nothing here is an extension.


```mermaid
flowchart LR
    Defaults["~/.config/webapps/defaults.json\n(git-tracked defaults, read-only)"]
    State["~/.local/share/webapps/apps.json\n(runtime: add/remove/icon)"]
    Script["webapp"]
    Desktop["~/.local/share/applications/\nwebapp-NAME.desktop"]
    Profiles["~/.local/share/webapps/profiles/\nshared/ (default) or NAME/ (--isolated)"]
    Icons["~/.local/share/webapps/icons/"]
    Launcher["QuickShell App Launcher"]
    QS["QuickShell (Sidebar / Launcher)"]
    Niri["niri msg (focus / detect)"]
    Chromium["chromium --app=URL"]

    Defaults --> Script
    State <--> Script
    Script --> Desktop --> Launcher -->|Exec: webapp open NAME| Script
    Script --> Icons
    Script <--> Niri
    Script --> Chromium --> Profiles
    QS -->|webapp list --json / open| Script
```

### Two-layer registry (zero git pollution)

Following [agent-rules.md](agent-rules.md#2-zero-runtime-git-pollution-git-working-tree-hygiene), the script **never writes into the repo**:

| File | Tracked | Written by | Purpose |
| :--- | :---: | :--- | :--- |
| `~/.config/webapps/defaults.json` | ✅ | you, by hand | Apps that should exist on every machine |
| `~/.local/share/webapps/apps.json` | ❌ | `webapp` | Apps added on demand, icon paths, removals. Changed under `apps.json.lock`, which is not held during icon downloads |

The two are merged, user state wins. Removing a **default** app writes a tombstone (`{"removed": true}`) into the user state instead of editing the tracked file. `webapp add` with the same name clears it again.

To make an on-demand app permanent, copy its `title`/`url` into the tracked `defaults.json`.

### Everything else is runtime state

| Path | Contents |
| :--- | :--- |
| `~/.local/share/webapps/profiles/shared/` | Shared Chromium profile for all web apps: cookies, logins, cache |
| `~/.local/share/webapps/profiles/NAME/` | Own profile, only for apps added with `--isolated` |
| `~/.local/share/webapps/icons/NAME.{png,svg}` | App icon |
| `~/.local/share/applications/webapp-NAME.desktop` | Launcher picked up by App Launcher |

### What lives where

```text
~/dotfiles/webapps/                      ← repo (read-only at runtime)
├── .config/webapps/defaults.json        → ~/.config/webapps/defaults.json (file symlink)
└── .local/bin/webapp                    → ~/.local/bin/webapp (file symlink)

~/.local/share/webapps/                  ← runtime, never in git
├── apps.json                            apps you added, icon paths, removed defaults
├── icons/NAME.{svg,png}
└── profiles/shared/                     Chromium login data (all apps)
    └── (profiles/NAME/ for --isolated apps)

~/.local/share/applications/
└── webapp-NAME.desktop                  generated launchers
```

Launchers are fully regenerated by `webapp sync`. On a fresh machine, stow the package and run `webapp sync` (or simply `webapp open whatsapp`, which self-heals a missing launcher).

---

## Profiles: shared by default, isolated on request

By default every web app uses **one** `--user-data-dir` (`profiles/shared/`). When Chromium is already running for that profile, `webapp open` hands the URL to it and Chromium just opens another `--app` window. **One browser instance serves all web apps.**

| | Shared (default) | `--isolated` |
| :--- | :--- | :--- |
| Chromium instances | one for all apps | one per isolated app |
| Memory overhead | paid once | ~400–500 MB baseline per app (browser, GPU, network, storage, zygotes) |
| Logins | per *site* (WhatsApp and Notion never mix) | fully separate, e.g. a second account on the same site |
| Crash blast radius | all shared apps close together | only that app |

As an example: WhatsApp + Notion went from two instances (~2.4 GB, ~20 processes) to one (~1.5 GB, 10 processes).

**`remove --purge`:**
- isolated app: deletes `profiles/NAME/`;
- shared app: deletes `profiles/shared/` only when no shared app remains. Otherwise it prints a `chrome://settings/content/all?searchSubpage=<host>` command to clear just that site's data.

**`list --json`** includes `profile` and `isolated` per app.

> [!NOTE]
> Chromium only honours launch flags from the *first* launch of a profile. Later launches are forwarded to the running instance, which ignores flags like `--no-first-run`. `--app=URL` is forwarded correctly.

### Migration (done 2026-11-20)

Before this change, every app had its own `profiles/NAME/`. Logins can't be merged between Chromium profiles (each profile's cookie store is encrypted separately), so the migration was: close all web-app windows, `mv profiles/whatsapp profiles/shared` (WhatsApp keeps its session), delete `profiles/notion`, then log in to Notion once.

---

## Wayland app-id (for Niri rules)

Chromium **ignores `--class` on Wayland**. An `--app` window's app-id is derived from the URL:

```text
chrome-<host>_<path with "/" → "_">-<profile>
```

Every `--user-data-dir` (shared or isolated) only uses its `Default` profile, so the suffix is always `-Default`:

| URL | app-id |
| :--- | :--- |
| `https://web.whatsapp.com` | `chrome-web.whatsapp.com__-Default` |
| `https://mail.google.com` | `chrome-mail.google.com__-Default` |
| `https://example.com/app/x` | `chrome-example.com__app_x-Default` |

`webapp add` prints the app-id, and `webapp list --json` includes it. The script uses it to:

- detect a running window (`niri msg --json windows`) and focus it instead of opening a duplicate;
- set `StartupWMClass=` in the `.desktop` file so the icon matches the window.

Example Niri rule in `niri/.config/niri/config.kdl`:

```kdl
window-rule {
    match app-id=r#"^chrome-web\.whatsapp\.com__-Default$"#
    open-on-output "HDMI-A-1"
    default-column-width { proportion 0.33333; }
}
```

Example keybind:

```kdl
Mod+W hotkey-overlay-title="WhatsApp" { spawn "webapp" "open" "whatsapp"; }
```

> [!NOTE]
> Two apps with the same host **and** path share an app-id, so focus detection can't tell them apart. `webapp add` warns about this.

---

## Icon resolution

`add`, and `sync` for apps without an icon, try these in order and keep the first **PNG or SVG**:

1. Web manifest icons ≥128px, then `apple-touch-icon` and `<link rel="icon">` from the page HTML
2. `/apple-touch-icon.png` and `/favicon.ico` (PNG frames are extracted from `.ico`)
3. Google's favicon service (`google.com/s2/favicons`) for the host, then each parent domain. This sends the domain to Google; `--no-icon` (`add`) and `--no-icons` (`sync`) skip all of these requests for that command only

WebP and BMP-only `.ico` icons are skipped. If nothing works, the launcher uses the generic `web-browser` icon. Fix it with `webapp icon NAME <file|url>`.

> [!IMPORTANT]
> Some sites (WhatsApp) return **HTTP 400** to non-browser requests. The fetcher sends browser-like headers (`User-Agent`, `Accept`, `Sec-Fetch-*`) to get the real HTML.

---

## QuickShell integration (planned)

QuickShell should treat `webapp` as its only interface and never touch the registry files directly:

```bash
webapp list --json
```

```json
[
  {
    "name": "whatsapp",
    "title": "WhatsApp",
    "url": "https://web.whatsapp.com",
    "icon": "/home/<user>/.local/share/webapps/icons/whatsapp.svg",
    "app_id": "chrome-web.whatsapp.com__-Default",
    "desktop": "/home/<user>/.local/share/applications/webapp-whatsapp.desktop",
    "source": "default+user",
    "running": true,
    "window_id": 20
  }
]
```

- Read it with a `Process` + `StdioCollector`, `JSON.parse` the output.
- Launch or focus with `Process { command: ["webapp", "open", name] }`.
- `running` is a snapshot. To keep it live, re-run `list` on Niri's `WindowOpenedOrChanged` / `WindowClosed` events instead of polling (see [agent-rules.md §5](agent-rules.md#5-wayland--quickshell-process-management)).

---

## Gotchas

| Symptom | Cause / Fix |
| :--- | :--- |
| Launcher does nothing from App Launcher | `Exec=` uses the absolute path `~/.local/bin/webapp`, because Niri's spawn `PATH` may not include `~/.local/bin`. Run `webapp sync` if the script moved. |
| Links in a web app open in Chromium, not your default browser | Chromium app windows open external links in that profile's normal Chromium window. Known limitation. |
| App asks to log in again | You ran `remove --purge`, the profile directory was deleted, or you switched it between shared and `--isolated` (logins don't move between profiles). |
| Second window appears instead of focusing | Not running under Niri (`$NIRI_SOCKET` unset), or the app-id changed because the URL changed. |
| Use another Chromium-based browser | `WEBAPP_BROWSER=brave-browser webapp open NAME` (auto-detects `chromium-browser`, `chromium`, `google-chrome*`, `brave-browser`). |
| `__pycache__` in the repo | Don't `py_compile` or import the script from inside `~/dotfiles`. Verify with `python3 -I -c "import ast,sys; ast.parse(open(sys.argv[1]).read())" ~/dotfiles/webapps/.local/bin/webapp`. |
