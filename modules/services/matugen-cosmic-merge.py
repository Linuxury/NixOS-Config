# Writes a COSMIC ThemeBuilder RON: the live builder's settings, with the colour
# fields taken from the matugen-rendered template.
# usage: matugen-cosmic-merge.py <rendered.ron> <builder-v2-dir> <Dark|Light> <out.ron>
import pathlib
import re
import sys

COLOURS = {"palette", "neutral_tint", "bg_color", "primary_container_bg",
           "secondary_container_bg", "text_tint", "accent", "success",
           "warning", "destructive"}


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
pathlib.Path(out).write_text("(\n" + "".join(f"{k}: {v},\n" for k, v in theme.items()) + ")\n")
