#!/usr/bin/env python3
"""Take the fenced commands from a README's install sections, so a check can run them word for word.

    python3 tests/readme/readme-commands.py list FILE ... [--section RE ... | --all] [--kind KIND ...] [--json]
    python3 tests/readme/readme-commands.py iris FILE ... --section RE [--replace OLD=NEW ...]
    python3 tests/readme/readme-commands.py shell FILE ... --section RE [--replace OLD=NEW ...]
    python3 tests/readme/readme-commands.py powershell FILE ... --section RE [--replace OLD=NEW ...]

This script runs nothing: it prints what the command test runs.

A section is a heading and everything under it up to the next heading of the same level or higher. A paragraph that
starts with a named anchor and a bold label, such as `<a name="run-it-yourself"></a>**Run it yourself.**`, opens a
section below the last heading, named by the label without its full stop, that runs to the next such label or
heading. --section is a regular expression matched against the heading's text, case ignored, and may be given more
than once. Without
--section, `list` reads the sections whose heading says install, IPM, zpm or "try it".

Each fenced block is one of four kinds:
- shell: a block marked bash, sh, shell, console or zsh. A leading "$ " is taken off each line.
- powershell: a block marked powershell, pwsh, ps1 or ps, for the Windows lines. A leading "PS> " or "PS C:\\...> "
  prompt is taken off each line.
- iris: a block marked objectscript, cos or iris, or an unmarked or "text" block whose every line is an IRIS terminal
  command (zpm "...", or a line that starts with a prompt such as USER> or %SYS>, or with Do, Set, Write or zn). A
  leading NAMESPACE> prompt is taken off each line.
- other: anything else (output, configuration, a file's contents). It is listed and never run.

`list` prints every block with its file, line number, kind, label and section; --all lists every section's blocks,
--kind keeps only blocks of that kind (repeatable), and --json prints one JSON object per block with its lines, for a
test that runs them. `powershell` prints the powershell blocks' lines, each block preceded by a comment that names
where it came from. `iris` prints the iris blocks' lines, one terminal
command per line, to type into an IRIS terminal. `shell` prints a bash script of the shell blocks, each preceded by
a line that names where it came from. The three stop with status 1 when the sections hold no block of that kind, so a
README that lost its commands fails the check. --replace changes a literal string (a placeholder path, say) and is
printed to standard error each time it applies, so a run says what was not word for word. Comment lines (// or # at
the start) are kept in shell output and dropped from iris output. Standard library only.
"""
import argparse
import json
import re
import sys

DEFAULT_SECTIONS = [r"install", r"\bipm\b", r"\bzpm\b", r"try it"]
SHELL_LANGS = {"bash", "sh", "shell", "console", "zsh"}
POWERSHELL_LANGS = {"powershell", "pwsh", "ps1", "ps"}
PS_PROMPT = re.compile(r"^PS(?: [^>]*)?> ?")
IRIS_LANGS = {"objectscript", "cos", "iris"}
PROMPT = re.compile(r"^\s*%?[A-Z][A-Z0-9%-]*>\s?")
IRIS_LINE = re.compile(r"^\s*(zpm\s+\"|(do|d|set|s|write|w|zn|zw|halt|h)\s)", re.IGNORECASE)
HEADING = re.compile(r"^(#{1,6})\s+(.*?)\s*#*\s*$")
RUN_IN = re.compile(r"""^<a\s+name\s*=\s*["'][^"']+["']\s*>\s*</a>\s*\*\*([^*]+?)\.?\*\*""", re.I)
FENCE = re.compile(r"^(\s*)(`{3,}|~{3,})\s*([A-Za-z0-9_+-]*)")


def blocks(text):
    """Every fenced block as a dict: line (1-based, of the opening fence), lang, section (heading path), lines."""
    out, stack, fence = [], [], None
    for number, line in enumerate(text.splitlines(), 1):
        if fence is None:
            m = HEADING.match(line)
            if m:
                level = len(m.group(1))
                stack = [s for s in stack if s[0] < level] + [(level, m.group(2))]
                continue
            m = RUN_IN.match(line)
            if m:
                stack = [s for s in stack if s[0] < 7] + [(7, m.group(1).strip())]
                continue
            m = FENCE.match(line)
            if m:
                fence = {"marker": m.group(2), "indent": len(m.group(1)), "lang": m.group(3).lower(), "line": number,
                         "section": [s[1] for s in stack], "lines": []}
            continue
        stripped = line.strip()
        if stripped.startswith(fence["marker"][0] * len(fence["marker"])) and set(stripped) <= {fence["marker"][0]}:
            out.append({k: fence[k] for k in ("line", "lang", "section", "lines")})
            fence = None
            continue
        fence["lines"].append(line[fence["indent"]:] if line[:fence["indent"]].strip() == "" else line)
    return out


def kind(block):
    if block["lang"] in SHELL_LANGS:
        return "shell"
    if block["lang"] in IRIS_LANGS:
        return "iris"
    if block["lang"] in POWERSHELL_LANGS:
        return "powershell"
    if block["lang"] in ("", "text", "txt"):
        body = [l for l in block["lines"] if l.strip() and not l.strip().startswith("//")]
        if body and all(PROMPT.match(l) or IRIS_LINE.match(l) for l in body):
            return "iris"
    return "other"


def in_sections(block, patterns):
    return any(re.search(p, heading, re.IGNORECASE) for p in patterns for heading in block["section"])


def replaced(line, pairs, where):
    for old, new in pairs:
        if old in line:
            line = line.replace(old, new)
            print(f"replaced {old!r} with {new!r} at {where}", file=sys.stderr)
    return line


def iris_lines(chosen, pairs):
    out = []
    for b in chosen:
        for i, line in enumerate(b["lines"]):
            text = PROMPT.sub("", line, count=1).rstrip()
            if not text.strip() or text.strip().startswith("//") or text.strip().startswith(";"):
                continue
            out.append(replaced(text, pairs, f"line {b['line'] + 1 + i}"))
    return out


def shell_script(chosen, pairs):
    out = ["set -euo pipefail"]
    for b in chosen:
        out.append(f"echo '>>> {b['file']} line {b['line']}: {' / '.join(b['section']).replace(chr(39), '')}'")
        for i, line in enumerate(b["lines"]):
            text = line[2:] if line.startswith("$ ") else line
            out.append(replaced(text.rstrip(), pairs, f"{b['file']} line {b['line'] + 1 + i}"))
    return out


def powershell_lines(chosen, pairs):
    out = []
    for b in chosen:
        out.append(f"# {b['file']} line {b['line']}: {' / '.join(b['section'])}")
        for i, line in enumerate(b["lines"]):
            out.append(replaced(PS_PROMPT.sub("", line, count=1).rstrip(), pairs, f"{b['file']} line {b['line'] + 1 + i}"))
    return out


def pair(value):
    if "=" not in value:
        raise argparse.ArgumentTypeError("--replace takes OLD=NEW")
    old, new = value.split("=", 1)
    if not old:
        raise argparse.ArgumentTypeError("--replace needs a non-empty OLD")
    return old, new


def main(argv=None):
    parser = argparse.ArgumentParser(description=__doc__.split("\n\n")[0])
    parser.add_argument("mode", choices=["list", "iris", "shell", "powershell"])
    parser.add_argument("files", nargs="+", metavar="FILE")
    parser.add_argument("--section", action="append", default=[], help="heading regular expression (repeatable)")
    parser.add_argument("--all", action="store_true", help="list: every section's blocks")
    parser.add_argument("--kind", action="append", default=[], choices=["shell", "powershell", "iris", "other"],
                        help="list: only blocks of this kind (repeatable)")
    parser.add_argument("--json", action="store_true", help="list: one JSON object per block, with its lines")
    parser.add_argument("--replace", action="append", default=[], type=pair, metavar="OLD=NEW")
    args = parser.parse_args(argv)
    if args.mode != "list" and not args.section:
        parser.error(f"{args.mode} needs --section")
    if args.mode != "list" and (args.all or args.kind or args.json):
        parser.error("--all, --kind and --json go with list")
    found = []
    for path in args.files:
        try:
            with open(path, encoding="utf-8") as f:
                text = f.read()
        except OSError as e:
            print(f"cannot read {path}: {e.strerror}", file=sys.stderr)
            return 2
        for b in blocks(text):
            b["file"] = path
            found.append(b)
    chosen = [b for b in found if args.all or in_sections(b, args.section or DEFAULT_SECTIONS)]
    if args.mode == "list":
        chosen = [b for b in chosen if not args.kind or kind(b) in args.kind]
        for b in chosen:
            if args.json:
                print(json.dumps({"file": b["file"], "line": b["line"], "kind": kind(b), "lang": b["lang"],
                                  "section": b["section"], "lines": b["lines"]}, ensure_ascii=False))
            else:
                print(f"{b['file']}\t{b['line']}\t{kind(b)}\t{b['lang'] or '-'}\t{' / '.join(b['section'])}")
        return 0 if chosen else 1
    chosen = [b for b in chosen if kind(b) == args.mode]
    if not chosen:
        print(f"no {args.mode} block under a heading matching {args.section}", file=sys.stderr)
        return 1
    if args.mode == "iris":
        lines = iris_lines(chosen, args.replace)
    elif args.mode == "shell":
        lines = shell_script(chosen, args.replace)
    else:
        lines = powershell_lines(chosen, args.replace)
    print("\n".join(lines))
    return 0


if __name__ == "__main__":
    sys.exit(main())
