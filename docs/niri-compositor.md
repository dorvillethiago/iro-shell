# Niri Compositor & Multi-Monitor Configuration

[Niri](https://github.com/YaLTeR/niri) is a scrollable-tiling Wayland compositor inspired by PaperWM. Windows tile in columns along an infinite horizontal ribbon.

---

## 1. Multi-Monitor Topology & Scaling

The physical workstation setup consists of two stacked displays:
1. **Top Monitor:** 4K TV mounted above desk.
2. **Bottom Monitor:** 2560x1080 Ultrawide positioned at eye level.

```
══════════════════════════════════════════════════════════════════════════
 📺 TOP DISPLAY: 4K TV (DP-2)
 • Native: 3840 × 2160 @ 60Hz
 • Scale: 1.50 (150% fractional scaling)
 • Logical Canvas: 2560 × 1440
 • Position: x=0, y=0
══════════════════════════════════════════════════════════════════════════
 🖥️ BOTTOM DISPLAY: ULTRAWIDE (HDMI-A-1)
 • Native: 2560 × 1080 @ 60Hz
 • Scale: 1.00 (Integer 1:1 scaling)
 • Logical Canvas: 2560 × 1080
 • Position: x=0, y=1440 (placed directly underneath DP-2)
══════════════════════════════════════════════════════════════════════════
```

> [!TIP]
> **Key Architectural Symmetry:**
> Because DP-2 at scale 1.50 has a logical width of $\frac{3840}{1.50} = 2560\text{px}$, and HDMI-A-1 has a native width of $2560\text{px}$, **both displays share identical logical widths**. Mouse cursor movement transitioning vertically between screens is perfectly continuous with zero horizontal offset.

Configured in [config.kdl](file:///home/dorville/dotfiles/niri/.config/niri/config.kdl#L97-L107):
```kdl
output "DP-2" {
    mode "3840x2160@60.000"
    scale 1.50
    position x=0 y=0
}

output "HDMI-A-1" {
    mode "2560x1080"
    scale 1.0
    position x=0 y=1440
}
```

---

## 2. Dynamic Theme Integration

Niri does not require restarting when changing colors or border radius. It sources dynamic tokens from `~/.cache/theme/niri.kdl`:

```kdl
include "/home/dorville/.cache/theme/niri.kdl"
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

- **`gaps 16`:** Clean separation between columns and windows.
- **`center-focused-column "never"`:** Prevents window columns from jumping to the center of the display when cycling focus.
- **Preset Column Widths:** `0.33333` (1/3), `0.5` (1/2), `0.66667` (2/3). Toggled via `Mod+R`.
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
niri msg action focus-monitor "HDMI-A-1" && niri msg action focus-workspace 2
```

### Hot Reloading:
Niri watches `config.kdl` and included `.kdl` files automatically. When `apply.py` writes to `~/.cache/theme/niri.kdl`, Niri reloads window decoration rules instantly.
