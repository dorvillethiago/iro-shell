"""Every QML text takes its font from the Type singleton. Usage: qml_fonts.py CONFIG_DIR"""

import pathlib
import re
import sys

FROM_TYPE = re.compile(r"Type\.(sans|mono|glyphs|family\(.*\))")
HEAVY = re.compile(r"font\.bold\b|Font\.(Bold|ExtraBold|Black)\b|font\.weight:\s*[789]\d\d\b")
# The 色 is a CJK character and has its own font.
OWN_FONT = {("KanjiLauncher.qml", "kanjiRoot.fontFamily"), ("KanjiMark.qml", "family")}


def without_strings_and_comments(text):
    """Blanks them out, keeping every position and line number."""
    pattern = r'"(?:\\.|[^"\\\n])*"|\'(?:\\.|[^\'\\\n])*\'|`(?:\\.|[^`\\])*`|//[^\n]*|/\*.*?\*/'
    return re.sub(pattern, lambda m: re.sub(r"[^\n]", "_" if m[0][0] in "\"'`" else " ", m[0]), text, flags=re.S)


def block(text, start):
    """The text between the brace at `start` and the one that closes it."""
    depth = 0
    for i in range(start, len(text)):
        depth += {"{": 1, "}": -1}.get(text[i], 0)
        if depth == 0:
            return text[start + 1 : i]
    return text[start + 1 :]


def own_lines(body):
    """Drops child elements, whose fonts are checked on their own."""
    while child := re.search(r"\b[A-Z][\w.]*(?: on [\w.]+)?\s*\{", body):
        inner = block(body, child.end() - 1)
        body = body[: child.start()] + body[child.end() + len(inner) + 1 :]
    return body


def problems(path):
    source = path.read_text(encoding="utf-8")
    text = without_strings_and_comments(source)
    for m in re.finditer(r"\bfont\s*\{|\bQt\.font\(", text):
        yield m.start(), "write font.family, font.pixelSize and so on, one property each"
    for m in re.finditer(r"font\.family:\s*([^;\n}]+)", text):
        family = m[1].strip()
        if not FROM_TYPE.fullmatch(family) and (path.name, family) not in OWN_FONT:
            yield m.start(), f"font.family is {source[m.start(1) : m.end(1)].strip()}, not one from Type"
    for m in re.finditer(r"(?<![\w.])(Text|TextInput|TextEdit|TextField|TextArea|Label)\s*\{", text):
        kind, own = m[1], own_lines(block(text, m.end() - 1))
        family = re.search(r"font\.family:\s*([^;\n}]+)", own)
        inherits = re.search(r"\bfont:\s*\w+\.font\b", own)
        if kind != "Label" and not family and not inherits:
            yield m.start(), f"{kind} has no font.family"
        # Full bold is fine in mono text and icons, and too heavy in sans.
        other_face = family and re.match(r"Type\.(mono|glyphs)\b", family[1])
        if HEAVY.search(own) and not other_face:
            yield m.start(), f"{kind} uses full bold; use font.weight: Type.strong"


def main(root):
    files = sorted(p for p in pathlib.Path(root).rglob("*.qml") if p.name != "Type.qml")
    found = 0
    for path in files:
        source = path.read_text(encoding="utf-8")
        for position, message in problems(path):
            found += 1
            print(f"{path}:{source.count(chr(10), 0, position) + 1}: {message}")
    if not files:
        print(f"no QML files in {root}")
    return 1 if found or not files else 0


if __name__ == "__main__":
    sys.exit(main(sys.argv[1]))
