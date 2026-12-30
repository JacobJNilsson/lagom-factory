#!/usr/bin/env python3
"""Find the mechanical faults in prose: dashes, semicolons, curly quotes, long words, and long sentences.

Usage: prose_check.py [--max-words N] <file>...   (use - for standard input)

Prints one line per finding as `path:line: message`.
Code fences and inline code are skipped.
Exit code: 0 when clean, 1 when there are findings, 2 on a usage or read error.
The script cannot judge passive voice or tone. Read the text for those.
"""

import re
import sys

MAX_WORDS = 25

LONG_WORDS = re.compile(
    r"\b(?:prior to|subsequently|commence|ascertain|endeavou?r|aforementioned|seamless(?:ly)?|robust|holistic"
    r"|streamline|cutting-edge|deep dive|going forward|with regard to)\b",
    re.IGNORECASE,
)

CHAR_RULES = [
    ("em dash, use a period or a comma", "—"),
    ("en dash, use a period or a comma", "–"),
    ("spaced hyphen used as a dash, use a period or a comma", " - "),
    ("spaced double hyphen used as a dash, use a period or a comma", " -- "),
    ("semicolon, write two sentences", ";"),
    ("curly quote, use a straight quote", "‘"),
    ("curly quote, use a straight quote", "’"),
    ("curly quote, use a straight quote", "“"),
    ("curly quote, use a straight quote", "”"),
]

FENCE = re.compile(r"^\s*```")
INLINE_CODE = re.compile(r"`[^`\n]*`")
BLOCK_START = re.compile(r"^\s*(?:[-*+]\s|\d+[.)]\s|#{1,6}\s|>|\|)")
SENTENCE_END = re.compile(r"(?<=[.!?])\s+")


def prose_lines(text):
    """Yield (line number, text) for each line outside a code fence, with inline code blanked."""
    in_fence = False
    for number, line in enumerate(text.splitlines(), start=1):
        if FENCE.match(line):
            in_fence = not in_fence
            continue
        if not in_fence:
            yield number, INLINE_CODE.sub("code", line)


def blocks(lines):
    """Group prose lines into blocks. A blank line, a list item, or a heading starts a new block."""
    current = []
    for number, line in lines:
        if not line.strip():
            if current:
                yield current
            current = []
        elif BLOCK_START.match(line) and current:
            yield current
            current = [(number, line)]
        else:
            current.append((number, line))
    if current:
        yield current


def check_text(text, max_words=MAX_WORDS):
    """Return the findings of one text as (line, message) tuples, sorted by line."""
    findings = []
    lines = list(prose_lines(text))
    for number, line in lines:
        for message, char in CHAR_RULES:
            # A list marker at the start of the line is not a dash.
            if char in line.lstrip():
                findings.append((number, message))
        for hit in LONG_WORDS.finditer(line):
            findings.append((number, f"a plain word is shorter: {hit.group(0)!r}"))
    for block in blocks(lines):
        start = block[0][0]
        joined = " ".join(line.strip() for _, line in block)
        if joined.startswith("|"):
            # A table row: each cell is its own text, and a separator row has none.
            cells = [c for c in joined.strip("|").split("|") if c.strip(" :-")]
        else:
            cells = [joined]
        for sentence in (s for cell in cells for s in SENTENCE_END.split(cell)):
            words = len(sentence.split())
            if words > max_words:
                findings.append((start, f"sentence has {words} words, the limit is {max_words}: {sentence[:60]!r}"))
    return sorted(findings)


def format_finding(path, finding):
    line, message = finding
    return f"{path}:{line}: {message}"


def main(argv):
    max_words = MAX_WORDS
    args = list(argv)
    if args[:1] == ["--max-words"] and len(args) >= 2 and args[1].isdigit():
        max_words = int(args[1])
        args = args[2:]
    if not args or args[0].startswith("-") and args[0] != "-":
        print(__doc__.strip().splitlines()[0], file=sys.stderr)
        print("usage: prose_check.py [--max-words N] <file>...", file=sys.stderr)
        return 2
    total = 0
    for path in args:
        try:
            text = sys.stdin.read() if path == "-" else open(path, encoding="utf-8").read()
        except (OSError, UnicodeDecodeError) as error:
            print(f"prose_check: cannot read {path}: {error}", file=sys.stderr)
            return 2
        for finding in check_text(text, max_words):
            print(format_finding(path, finding))
            total += 1
    if total:
        print(f"{total} finding(s). Fix them, then run the script again.", file=sys.stderr)
        return 1
    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))