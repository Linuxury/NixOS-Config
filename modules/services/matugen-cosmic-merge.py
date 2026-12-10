# Writes a COSMIC ThemeBuilder RON: the live builder's settings, with the colour
# fields taken from the matugen-rendered template, and the Tela icon variant
# whose folder colour is closest to the accent.
# usage: matugen-cosmic-merge.py <rendered.ron> <builder-v2-dir> <Dark|Light> <out.ron>
import colorsys
import pathlib
import re
import sys

COLOURS = {"palette", "neutral_tint", "bg_color", "primary_container_bg",
           "secondary_container_bg", "text_tint", "accent", "success",
           "warning", "destructive"}


# Folder colour of each Tela variant ("" is the standard blue).
TELA = {"": "5294e2", "-blue": "5677fc", "-green": "66bb6a", "-manjaro": "16a085",
        "-yellow": "ffca28", "-orange": "ff9800",
        "-red": "ef5350", "-pink": "f06292", "-purple": "7e57c2"}


def tela(accent, mode):
    """Closest Tela variant by hue; grey when the accent has no real colour."""
    rgb = [float(re.search(rf"{c}:\s*([0-9.]+)", accent)[1]) for c in ("red", "green", "blue")]
    hue, _, sat = colorsys.rgb_to_hls(*rgb)

    def distance(name):
        other = colorsys.rgb_to_hls(*(b / 255 for b in bytes.fromhex(TELA[name])))[0]
        return min(abs(hue - other), 1 - abs(hue - other))

    name = "-grey" if sat < 0.15 else min(TELA, key=distance)
    return f"Tela{name}-{mode.lower()}"


def fields(ron):
    """Top-level `name: value` pairs of a RON struct."""
    body = ron.strip()[1:-1]
    out, depth, start = {}, 0, 0
    for i, c in enumerate(body + ","):
        depth += c in "([{"
        depth -= c in ")]}"
        if c == "," and depth == 0:
            name, sep, value = body[start:i].partition(":")
            if sep:
                out[name.strip()] = value.strip()
            start = i + 1
    return out


rendered, builder, mode, out = sys.argv[1:]
new = fields(pathlib.Path(rendered).read_text())
theme = {f.name: f.read_text() for f in pathlib.Path(builder).iterdir() if f.is_file()}
theme.update({k: v for k, v in new.items() if k in COLOURS})
palette = re.sub(r"^\s*(Dark|Light)\b", mode, theme["palette"])
theme["palette"] = re.sub(r'name:\s*"[^"]*"', f'name: "Matugen {mode}"', palette, count=1)
theme["bg_color"] = re.sub(r"alpha:\s*0\.6\b", "alpha: 0.85", theme["bg_color"])
theme["icon_theme"] = f'"{tela(new["accent"], mode)}"'
pathlib.Path(out).write_text("(\n" + "".join(f"{k}: {v},\n" for k, v in theme.items()) + ")\n")
