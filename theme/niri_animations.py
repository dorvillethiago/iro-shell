"""niri's animations block for each window animation style.

grow:   windows grow slightly as they fade in, and shrink as they fade out.
slide:  windows slide in from the side new columns open on, and resize without stretching.
ink:    windows spread out from their centre, tinted with the accent, and fade back into it.
bounce: like grow, with a small overshoot, and springs that bounce a little.

The speed multiplies every duration through niri's `slowdown`; 0 turns animations off.
"""

STYLES = ("grow", "slide", "ink", "bounce")
DEFAULT = "grow"


def _spring(damping: float, stiffness: int) -> str:
    return f"spring damping-ratio={damping} stiffness={stiffness} epsilon=0.0001"


# Each style: niri's spring for each movement, and the shader of open, close and resize.
_SPRINGS = {
    "grow":   {"workspace-switch": (1.0, 700), "horizontal-view-movement": (1.0, 600), "window-movement": (1.0, 600),
               "window-resize": (1.0, 600), "overview-open-close": (1.0, 600)},
    "slide":  {"workspace-switch": (1.0, 700), "horizontal-view-movement": (1.0, 450), "window-movement": (1.0, 550),
               "window-resize": (1.0, 550), "overview-open-close": (1.0, 600)},
    "bounce": {"workspace-switch": (0.85, 900), "horizontal-view-movement": (0.88, 700), "window-movement": (0.82, 700),
               "window-resize": (0.85, 700), "overview-open-close": (0.9, 700)},
}
_SPRINGS["ink"] = _SPRINGS["grow"]

# niri's picture of the window holds its shadow too, around the window: the picture's own edge,
# not the window's, is where nothing is, or the shadow would be missing until an animation ends.
_PIXEL_FN = """
        vec4 pixel(vec3 coords_geo) {
            vec3 t = niri_geo_to_tex * coords_geo;
            if (any(lessThan(t.xy, vec2(0.0))) || any(greaterThan(t.xy, vec2(1.0)))) return vec4(0.0);
            return texture2D(niri_tex, t.st);
        }"""
_PIXEL = "pixel(coords_geo)"

# The window scaled about its centre, shadow and all.
_SCALED = """
        vec4 scaled(vec3 coords_geo, float s) {
            coords_geo.xy = (coords_geo.xy - 0.5) / s + 0.5;
            return %s;
        }""" % _PIXEL


def _shader(name: str, body: str, helper: str = "") -> str:
    head = "open_color" if name == "open" else "close_color"
    return f"""r#"{_PIXEL_FN}{helper}
        vec4 {head}(vec3 coords_geo, vec3 size_geo) {{
            float p = niri_clamped_progress;
            {body}
        }}
        "#"""


# Crops the new size instead of stretching the old picture (from niri's wiki).
_CROP = """r#"
        vec4 resize_color(vec3 coords_curr_geo, vec3 size_curr_geo) {
            vec3 coords_next_geo = niri_curr_geo_to_next_geo * coords_curr_geo;
            vec3 coords_stretch = niri_geo_to_tex_next * coords_curr_geo;
            vec3 coords_crop = niri_geo_to_tex_next * coords_next_geo;
            bool crop_x = niri_curr_geo_to_next_geo[0][0] <= 1.0;
            bool crop_y = niri_curr_geo_to_next_geo[1][1] <= 1.0;
            vec3 coords = coords_stretch;
            if (crop_x) coords.x = coords_crop.x;
            if (crop_y) coords.y = coords_crop.y;
            vec4 color = texture2D(niri_tex_next, coords.st);
            if (crop_x && (coords_curr_geo.x < 0.0 || 1.0 < coords_curr_geo.x)) color = vec4(0.0);
            if (crop_y && (coords_curr_geo.y < 0.0 || 1.0 < coords_curr_geo.y)) color = vec4(0.0);
            return color;
        }
        "#"""


def _vec3(hex_color: str) -> str:
    h = hex_color.lstrip("#")
    r, g, b = (int(h[i:i + 2], 16) / 255 for i in (0, 2, 4))
    return f"vec3({r:.3f}, {g:.3f}, {b:.3f})"


def _open_close(style: str, accent: str) -> dict:
    """{"open": (ms, curve, shader), "close": (...)}"""
    if style == "slide":
        def slide(amount, alpha):
            return f"""coords_geo.x += {amount};
            return {_PIXEL} * {alpha};"""
        return {
            "open": (280, "ease-out-expo", _shader("open", slide("(1.0 - p) * min(0.3, 160.0 / size_geo.x)", "p"))),
            "close": (200, "ease-out-quad", _shader("close", slide("p * min(0.2, 120.0 / size_geo.x)", "(1.0 - p)"))),
        }
    if style == "ink":
        acc = _vec3(accent)
        return {
            "open": (340, "ease-out-cubic", _shader("open", f"""vec2 d = (coords_geo.xy - 0.5) * size_geo.xy / max(size_geo.x, size_geo.y);
            float edge = smoothstep(p * 0.85, p * 0.85 - 0.18, length(d));
            vec4 c = {_PIXEL};
            c.rgb = mix(c.rgb, {acc} * c.a, (1.0 - p) * 0.35);
            return c * edge;""")),
            "close": (240, "ease-out-quad", _shader("close", f"""vec4 c = {_PIXEL};
            c.rgb = mix(c.rgb, {acc} * c.a, min(1.0, p * 1.6) * 0.5);
            return c * (1.0 - p) * (1.0 - p);""")),
        }
    if style == "bounce":
        # Back easing with the overshoot of the shell's Motion.overshootSubtle (1.12).
        return {
            "open": (300, "linear", _shader("open", """float q = p - 1.0;
            float back = 1.0 + 2.12 * q * q * q + 1.12 * q * q;
            return scaled(coords_geo, 0.92 + 0.08 * back) * min(1.0, p * 2.5);""", _SCALED)),
            "close": (150, "ease-out-quad", _shader("close", "return scaled(coords_geo, mix(1.0, 0.94, p)) * (1.0 - p);", _SCALED)),
        }
    return {
        "open": (220, "ease-out-cubic", _shader("open", "return scaled(coords_geo, mix(0.96, 1.0, p)) * p;", _SCALED)),
        "close": (160, "ease-out-quad", _shader("close", "return scaled(coords_geo, mix(1.0, 0.97, p)) * (1.0 - p);", _SCALED)),
    }


def block(style: str, speed: float, accent: str) -> str:
    """The whole `animations { }` section for niri's config."""
    if speed == 0:
        return "animations {\n    off\n}"
    if style not in STYLES:
        style = DEFAULT
    lines = ["animations {"]
    if speed != 1.0:
        lines.append(f"    slowdown {speed:.1f}")
    for name, (damping, stiffness) in _SPRINGS[style].items():
        if name == "window-resize" and style == "slide":
            lines.append(f"    window-resize {{\n        {_spring(damping, stiffness)}\n        custom-shader {_CROP}\n    }}")
        else:
            lines.append(f"    {name} {{ {_spring(damping, stiffness)}; }}")
    for kind, (ms, curve, shader) in _open_close(style, accent).items():
        lines.append(f"    window-{kind} {{\n        duration-ms {ms}\n        curve \"{curve}\"\n        custom-shader {shader}\n    }}")
    lines.append("}")
    return "\n".join(lines)
