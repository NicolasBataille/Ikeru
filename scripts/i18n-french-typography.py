#!/usr/bin/env python3
"""Apply French typography to the `fr` values of `Localizable.xcstrings`.

Rules (French values only, never keys, never English):
  - a non-breaking space (U+00A0) before `:` `;` `?` `!` (inserted when the
    mark touches the word, a plain space is turned into a non-breaking one);
  - non-breaking spaces inside guillemets: `« text »`;
  - three dots become the single character `…`;
  - the straight apostrophe between two letters becomes `’`.

What it leaves alone: format specifiers (`%@`, `%lld`, `%1$@`...), URLs
(`https://`), times (`9:30`), emoticons, `?` and `!` groups (`?!`), and any
mark that is not followed by a space, the end of the value, or a closing
character. Only `"value" : "..."` lines inside an `"fr"` block are touched, and
the file is edited as text so Xcode's own formatting survives.

Usage:
    python3 scripts/i18n-french-typography.py           # rewrite the catalogue
    python3 scripts/i18n-french-typography.py --check   # exit 1 if anything would change
    python3 scripts/i18n-french-typography.py --diff    # print every change
"""
from __future__ import annotations

import json
import re
import sys
from pathlib import Path

CATALOGUE = Path(__file__).resolve().parent.parent / "Ikeru" / "Localization" / "Localizable.xcstrings"
NBSP = "\u00a0"
CLOSERS = ")]}»\"'’”"

SPECIFIER = re.compile(r"%(?:\d+\$)?[-+ #0]*\d*(?:\.\d+)?(?:lld|ld|d|@|f|s|u|%)")
URL = re.compile(r"https?://\S+")


def protect(text: str) -> tuple[str, list[str]]:
    """Swap format specifiers and URLs for placeholders the rules cannot touch."""
    saved: list[str] = []

    def keep(match: re.Match[str]) -> str:
        saved.append(match.group(0))
        return f"\ue000{len(saved) - 1}\ue001"

    return SPECIFIER.sub(keep, URL.sub(keep, text)), saved


def restore(text: str, saved: list[str]) -> str:
    return re.sub("\ue000(\\d+)\ue001", lambda m: saved[int(m.group(1))], text)


def french(text: str) -> str:
    text, saved = protect(text)
    text = re.sub(r"(?<!\.)\.\.\.(?!\.)", "…", text)
    text = re.sub(r"(?<=[^\W\d_])'(?=[^\W\d_])", "’", text)
    text = re.sub(r"«[ \u00a0]*", "«" + NBSP, text)
    text = re.sub(r"[ \u00a0]*»", NBSP + "»", text)
    out: list[str] = []
    for index, char in enumerate(text):
        if char in ":;?!" and index > 0:
            nxt = text[index + 1] if index + 1 < len(text) else ""
            before = out[-1] if out else ""
            ends = nxt == "" or nxt == " " or nxt == NBSP or nxt in CLOSERS or (char in "?!" and nxt in "?!")
            if ends and before in " " + NBSP:
                out[-1] = NBSP
            elif ends and before and before not in ":;?!" and not before.isspace():
                out.append(NBSP)
        out.append(char)
    return restore("".join(out), saved)


def process(lines: list[str]) -> tuple[list[str], list[tuple[str, str]]]:
    out: list[str] = []
    changes: list[tuple[str, str]] = []
    fr_indent: str | None = None
    for line in lines:
        opening = re.match(r'^(\s*)"fr" : \{$', line)
        if opening:
            fr_indent = opening.group(1)
        elif fr_indent is not None and re.match("^" + fr_indent + r"\},?$", line):
            fr_indent = None
        elif fr_indent is not None:
            value = re.match(r'^(\s*"value" : )(".*")(,?)$', line)
            if value:
                old = json.loads(value.group(2))
                new = french(old)
                if new != old:
                    changes.append((old, new))
                    line = value.group(1) + json.dumps(new, ensure_ascii=False) + value.group(3)
        out.append(line)
    return out, changes


def main() -> int:
    text = CATALOGUE.read_text(encoding="utf-8")
    new_lines, changes = process(text.split("\n"))
    if "--diff" in sys.argv:
        for old, new in changes:
            print(f"- {old!r}\n+ {new!r}")
    if "--check" in sys.argv:
        print(f"{len(changes)} value(s) need French typography")
        return 1 if changes else 0
    CATALOGUE.write_text("\n".join(new_lines), encoding="utf-8")
    print(f"{len(changes)} value(s) corrected")
    return 0


if __name__ == "__main__":
    sys.exit(main())
