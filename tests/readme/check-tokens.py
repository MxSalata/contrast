#!/usr/bin/env python3
"""check-tokens.py [--root DIR] [FILE ...]

Nothing unfinished in the README and the documents beside it (by default README.md, docs/JUDGES.md,
docs/JUDGES-STEPS.md, docs/INSTALL.md,
docs/ARCHITECTURE.md and docs/DEVELOPING.md, from the repository root or --root DIR). What is not known yet is written in the text as a visible token in angle brackets
and capitals, such as <DEMO_URL>, so an unfinished page never looks finished; this check fails while any remains. It
also fails on an HTML comment other than the README's two markers (`<!-- readme:first-screen-end -->` and
`<!-- readme:fold -->`), since a hidden note is the same gap out of sight.

Every token is printed with its file and line, wherever it stands (text, link target, code). Standard library only.
Exit 0 when none remains, 1 otherwise, 2 when a file cannot be read.
"""
import argparse
import os
import re
import sys

FILES = ("README.md", os.path.join("docs", "JUDGES.md"), os.path.join("docs", "JUDGES-STEPS.md"), os.path.join("docs", "INSTALL.md"),
         os.path.join("docs", "ARCHITECTURE.md"), os.path.join("docs", "DEVELOPING.md"))
MARKERS = ("<!-- readme:first-screen-end -->", "<!-- readme:fold -->")
TOKEN = re.compile(r"<[A-Z][A-Z0-9_]+>")
COMMENT = re.compile(r"<!--.*?-->", re.S)


def faults_in(rel, text):
    faults = []
    for m in COMMENT.finditer(text):
        number = text.count("\n", 0, m.start()) + 1
        if rel == "README.md" and m.group(0) in MARKERS:
            continue
        first = m.group(0).splitlines()[0]
        faults.append("%s:%d: hidden comment %s" % (rel, number, first if len(first) <= 90 else first[:87] + "..."))
    visible = COMMENT.sub(lambda m: re.sub(r"[^\n]", " ", m.group(0)), text)
    for number, line in enumerate(visible.splitlines(), 1):
        for token in TOKEN.findall(line):
            faults.append("%s:%d: token %s" % (rel, number, token))
    return faults


def main(argv=None):
    parser = argparse.ArgumentParser(description=__doc__.split("\n\n")[0])
    parser.add_argument("files", nargs="*", help="files relative to --root (default: the README and the four documents beside it)")
    parser.add_argument("--root", default=".", help="the repository's working tree (default: the current directory)")
    args = parser.parse_args(argv)
    faults = []
    files = args.files or list(FILES)
    for rel in files:
        try:
            with open(os.path.join(args.root, rel), encoding="utf-8") as handle:
                text = handle.read()
        except OSError as e:
            print("cannot read %s: %s" % (rel, e.strerror), file=sys.stderr)
            return 2
        faults += faults_in(rel.replace(os.sep, "/"), text)
    for fault in faults:
        print(fault)
    tokens = sum(1 for f in faults if ": token " in f)
    print("checked %d files: %s" % (len(files), "%d tokens and %d hidden comments remain" % (tokens, len(faults) - tokens)
                                      if faults else "ok"))
    return 1 if faults else 0


if __name__ == "__main__":
    sys.exit(main())
