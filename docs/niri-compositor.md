# Niri Compositor & Multi-Monitor Configuration

[Niri](https://github.com/YaLTeR/niri) is a scrollable-tiling Wayland compositor inspired by PaperWM. Windows tile in columns along an infinite horizontal ribbon.

Iro is a guest in niri's config: the config is the user's, and uses Iro through one line near its end.

```kdl
include optional=true "~/.config/iro/niri.kdl"
```

The repo has both parts:
- **`compositors/.config/iro/niri.kdl`** is Iro's, and linked to `~/.config/iro`: it starts the shell, and holds its shortcuts, the look of windows and the choices made in Settings.
- **`niri/.config/niri/config.kdl`** is the starter: how windows are moved and sized, and the mouse and keyboard. The installer copies it where there is no config yet, and never changes the copy afterwards (`docs/installer.md`, step `65-compositor`). What every install needs therefore goes in Iro's part: a change to the starter only reaches new installs.

niri lets what comes later win, so Iro's part comes after the starter's input and layout sections (or Settings would change nothing), and only `local.kdl` comes after it. niri adds up the startup commands of every file: `qs` is started in Iro's part only, or two shells open.

---

## 1. Monitors & Scaling

`config.kdl` has no `output` blocks: niri arranges the screens itself. What is changed in Settings → Display is saved in `~/.config/niri/local.kdl`, which `config.kdl` includes.

> [!TIP]
> For stacked monitors, pick scales that give both the same **logical width** (native width divided by scale). The cursor then crosses between them without a sideways jump.

For example, a 3840-pixel-wide screen at 1.5 is as wide as a 2560-pixel one at 1.0:
```kdl
output "DP-1" {
    mode "3840x2160"
    scale 1.5
    position x=0 y=0
}

output "DP-3" {
    mode "2560x1440"
    scale 1.0
    position x=0 y=1440    // 2160 / 1.5: right below the first
}
```

---

## 2. Dynamic Theme Integration

Niri does not require restarting when changing colors or border radius. `compositors/.config/iro/niri.kdl` includes dynamic tokens from `~/.cache/theme/niri.kdl`:

```kdl
include "~/.cache/theme/niri.kdl"
```

The generated file dynamically supplies:
- **`focus-ring` & `border`:** Width and active/inactive accent colors.
- **`shadow`:** Softness, spread, and offset.
- **`geometry-corner-radius`:** Matches the global theme radius:
  ```kdl
  window-rule {
      geometry-corner-radius 16
      clip-to-geometry true
  }
  ```

---

## 3. Window Layout & Exclusive Zones

- **`gaps 22`:** Clean separation between columns and windows; fixed, with no setting (the shell's layouts line up with it through `Defaults.windowGaps`).
- **`center-focused-column "on-overflow"`:** A focused column is centered when it doesn't fit on the screen together with the one focused before it. Settings > Windows can change it (`center`).
- **`always-center-single-column`:** A window alone on a workspace sits in the middle instead of at the left edge. Settings > Windows can turn it off (`center_single`).
- **Preset Column Widths:** `0.33333` (1/3), `0.5` (1/2), `0.66667` (2/3), `0.8665` (wide). `Mod+Shift+R` goes through all of them, from wide to narrow. `Mod+R` switches between wide and half: niri has one preset list for every key, so it runs `scripts/column-width.py`, which makes a wide column half and any other wide.
- **No Struts:** As documented in the QuickShell guide, static struts are omitted so Niri respects QuickShell's dynamic layer-shell exclusive zones.

---

## 4. Key IPC Commands & Automation

Niri provides a rich JSON IPC protocol:

### Querying Outputs & Workspaces:
```bash
# List connected monitors and scaling geometry
niri msg --json outputs

# List all open windows and workspaces
niri msg --json workspaces
```

### Focusing Monitors and Workspaces from Scripts/QML:
```bash
# Switch to workspace 2 on specific monitor
niri msg action focus-monitor "DP-1" && niri msg action focus-workspace 2
```

### Hot Reloading:
Niri watches `config.kdl` and included `.kdl` files automatically. When `apply.py` writes to `~/.cache/theme/niri.kdl`, Niri reloads window decoration rules instantly.
