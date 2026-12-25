"""Find where a model number is restated by hand.

Usage: python find_number.py 108 "32 из 32" 161.2

A value with a decimal point or comma is searched in both spellings.
"""
import re
import subprocess
import sys
import zipfile
from pathlib import Path

ROOT = Path(subprocess.check_output(["git", "rev-parse", "--show-toplevel"], text=True).strip())
TEXTS = ["README.md", "PLAN.md", "TECH.md", "presentation/Speech.md", "presentation/Speech.html",
         "sim/presentation.gd", "strength_template.html"]
DECK = "presentation/Birch-Speech.pptx"
WIDTH = 70
EMBEDDED = re.compile(r"data:[\w/+.-]+;base64,[A-Za-z0-9+/=]+")


def pattern(value):
    spellings = {value, value.replace(".", ","), value.replace(",", ".")}
    body = "|".join(re.escape(s) for s in sorted(spellings))
    return re.compile(rf"(?<![\d.,])(?:{body})(?![.,]?\d)")


def report(where, text, found):
    for match in found.finditer(text):
        start = max(0, match.start() - WIDTH)
        snippet = " ".join(text[start:match.end() + WIDTH].split())
        print(f"{where}: {snippet}")


def deck_parts(path):
    with zipfile.ZipFile(path) as deck:
        for name in sorted(deck.namelist()):
            kind = re.match(r"ppt/(slides|notesSlides)/\w+?(\d+)\.xml$", name)
            if not kind:
                continue
            xml = deck.read(name).decode("utf-8")
            paragraphs = re.findall(r"<a:p>.*?</a:p>|<a:p\b[^>]*>.*?</a:p>", xml, re.S)
            text = "\n".join("".join(re.findall(r"<a:t>([^<]*)</a:t>", p)) for p in paragraphs)
            label = "notes" if kind.group(1) == "notesSlides" else "slide"
            yield f"{DECK} {label} {kind.group(2)}", text


def main():
    values = sys.argv[1:]
    if not values:
        sys.exit(__doc__)
    sys.stdout.reconfigure(encoding="utf-8")
    files = [ROOT / name for name in TEXTS] + sorted(ROOT.glob("test_*.gd"))
    for value in values:
        found = pattern(value)
        print(f"== {value}")
        for path in files:
            if not path.exists():
                print(f"{path.relative_to(ROOT).as_posix()}: missing, not searched")
                continue
            for number, line in enumerate(path.read_text(encoding="utf-8-sig").splitlines(), 1):
                line = EMBEDDED.sub("", line)
                report(f"{path.relative_to(ROOT).as_posix()}:{number}", line, found)
        deck = ROOT / DECK
        if deck.exists():
            for where, text in deck_parts(deck):
                report(where, text, found)
        else:
            print(f"{DECK}: missing, not searched")


if __name__ == "__main__":
    main()
