#!/usr/bin/env python3
"""check-sentences.py [--root DIR] [--profile NAME] [--require-tour]

The words the README and the guides promise, held to what fixes them. From the repository root (or --root DIR):

1. The product's limits: each sentence of LIMITS appears in README.md word for word (HTML comments
   left out, spaces and line breaks collapsed, bold and code marks ignored).
2. The profile: for each fallback switch the profile flips (scripts/checks/lib/profiles.tsv; --profile NAME, by
   default the file's "default" line), the README carries that switch's sentence of PROFILE_SENTENCES word for word;
   a sentence of a switch the profile does not flip is not in the README, since it would say what the build does not do.
3. The route, said four times: the README's numbered table (its second column), the first column of the route's
   table in docs/JUDGES.md (`N. Title`), the numbered `### N. Title` steps of docs/JUDGES-STEPS.md, the route step by
   step, and the tour's titles in TOUR_TITLES (a JSON list of strings) agree by position. Each has seven steps, and
   the four agree on every step. Before
   comparing, link and bold marks are taken off and a bracketed count at the end of a title, such as "(94 orders)",
   is set aside, since the page adds it from its answer. Each list is also held to the seven fixed titles of ROUTE,
   whatever the state of the others: all three open with "The board", in exactly those words with nothing set
   aside. While TOUR_TITLES is not in the tree, its part is skipped with a line that says so, and the other two lists
   are still compared and held to ROUTE; with --require-tour its absence is a fault. Each numbered step of
   docs/JUDGES-STEPS.md opens with what to do and what to look for: the first paragraph under its heading starts
   "**Do this:**" and holds "**Look for:**", so a judge reads the action and its result before the details.
4. The preflight lines: each line README.md or docs/INSTALL.md quotes from the check (a table row under the heading
   "If it does not start" whose first cell is one code span, and any code span that starts "preflight:") is a line
   scripts/preflight.sh prints, and docs/INSTALL.md quotes every line the script can print. Amounts are patterns: a
   shell variable in the script, and an <word> in the guide, stand for any text; a guide line that ends "..." stands
   for the start of the script's line. The "preflight: " the script puts before a failure may be left out. Where a
   table row quotes only the start of a line, its second cell ("What it means") says what the rest of the line says:
   each of its words, other than the small words of SMALL_WORDS, is a word of the script's line.

Standard library only. Exit 0 when all agree, 1 on any fault (one line each), 2 when a file cannot be read or the
profile is unknown.
"""
import argparse
import json
import os
import re
import sys

README = "README.md"
JUDGES = os.path.join("docs", "JUDGES.md")
JUDGES_STEPS = os.path.join("docs", "JUDGES-STEPS.md")
INSTALL = os.path.join("docs", "INSTALL.md")
PREFLIGHT = os.path.join("scripts", "preflight.sh")
PROFILES = os.path.join("scripts", "checks", "lib", "profiles.tsv")
TOUR_TITLES = os.path.join("web", "src", "tour-titles.json")
ROUTE_STEPS = 7
ROUTE = ("The board", "What Lakeview Supermarket's order needs", "The shortage and its options",
         "Choose Ask the dock, then Decide",
         "Review today's release", "Release these 94 orders", "Record the 117 packs and release the last 3")
SMALL_WORDS = frozenset(("a", "an", "and", "as", "in", "it", "of", "or", "such", "the", "then", "to", "your"))
NOT_STARTING = "If it does not start"

LIMITS = (
    "Contrast releases whole orders only. Packing completion and stock use are not recorded.",
    "Priority is committed ship date, then date placed. The start can set it to requested ship date, then date placed, instead",
    "The tour and the judges' route are written for the default rule; under the requested ship date the order they follow, Lakeview Supermarket's, is ready, and the board's date column still shows the committed ship date.",
    "One inspection task is recorded per damp spell; findings and follow-up are not.",
)

PROFILE_SENTENCES = {
    "CONTRAST_PACKING_ROUTE=table": "Packing tasks are kept in Contrast; they are not product workflow tasks.",
    "CONTRAST_VISITOR_ISSUES=simulated": "On the public demo, visitors' decisions are simulated; the product's own "
                                         "issue loop runs in the shared read-only view.",
    "CONTRAST_ISSUE_ROUTE=api": "Contrast raises its issues through the product's issue API; the trigger from the KPI "
                                "is our code, not the product's.",
    "CONTRAST_HUMIDITY_ROUTE=api": "The damp-spell issue is raised by our code through the issue API.",
    "CONTRAST_RESERVATION_MIRROR=0": "Reservations are held in Contrast's own ledger; the product's reserved quantity "
                                     "is not written.",
}

COMMENT = re.compile(r"<!--.*?-->", re.S)
FENCE = re.compile(r"^\s*(```|~~~)")
ROW = re.compile(r"^\s*\|\s*(\d+)\s*\|")
STEP_HEADING = re.compile(r"^###\s+(\d+)\.\s+(.*?)\s*$")
TABLE_STEP = re.compile(r"^\|\s*(\d+)\.\s+([^|]*?)\s*\|")
COUNT = re.compile(r"\s*\(\s*\d[^()]*\)\s*$")


class Fault(Exception):
    pass


def read(root, rel):
    try:
        with open(os.path.join(root, rel), encoding="utf-8") as handle:
            return handle.read()
    except OSError as e:
        raise Fault("cannot read %s: %s" % (rel, e.strerror))


def flat(text):
    """Text as a reader meets it: comments out, bold and code marks off, spaces and line breaks collapsed."""
    text = COMMENT.sub(" ", text)
    text = re.sub(r"\*\*|__|`", "", text)
    return re.sub(r"\s+", " ", text)


def plain(cell):
    """A title without its Markdown: links reduced to their text, bold and code marks off."""
    cell = re.sub(r"!?\[([^\]]*)\]\([^)]*\)", r"\1", cell)
    cell = re.sub(r"\*\*|__|`", "", cell)
    return re.sub(r"\s+", " ", cell).strip()


def outside_fences(text):
    in_fence = False
    for number, line in enumerate(COMMENT.sub(lambda m: "\n" * m.group(0).count("\n"), text).splitlines(), 1):
        if FENCE.match(line):
            in_fence = not in_fence
            continue
        if not in_fence:
            yield number, line


def readme_route(text):
    rows = []
    for number, line in outside_fences(text):
        if ROW.match(line):
            cells = [c.strip() for c in line.strip().strip("|").split("|")]
            rows.append((number, plain(cells[1]) if len(cells) > 1 else ""))
        elif rows:
            break
    return rows


def judges_route(text):
    rows = []
    for number, line in outside_fences(text):
        m = STEP_HEADING.match(line)
        if m:
            rows.append((number, plain(m.group(2))))
    return rows


def judges_table_route(text):
    """The first column of the judges' guide's route table, `| N. Title |`, title by title."""
    rows = []
    for number, line in outside_fences(text):
        m = TABLE_STEP.match(line)
        if m:
            rows.append((number, plain(m.group(2))))
        elif rows:
            break
    return rows


def step_openings(text):
    """(line of the heading, title, first paragraph under it) for each numbered step of the judges' guide."""
    lines = list(outside_fences(text))
    openings = []
    for at, (number, line) in enumerate(lines):
        m = STEP_HEADING.match(line)
        if not m:
            continue
        paragraph = []
        for _, below in lines[at + 1:]:
            if below.strip():
                paragraph.append(below.strip())
            elif paragraph:
                break
        openings.append((number, plain(m.group(2)), " ".join(paragraph)))
    return openings


def check_openings(text, faults):
    for number, title, paragraph in step_openings(text):
        if not paragraph.startswith("**Do this:**") or "**Look for:**" not in paragraph:
            faults.append("%s:%d: step \"%s\" does not open with **Do this:** and **Look for:**" % (JUDGES_STEPS, number, title))


def check_route(root, faults, notes, require_tour=False):
    lists = {README: readme_route(read(root, README)), JUDGES: judges_table_route(read(root, JUDGES)),
             JUDGES_STEPS: judges_route(read(root, JUDGES_STEPS))}
    check_openings(read(root, JUDGES_STEPS), faults)
    tour_path = os.path.join(root, TOUR_TITLES)
    if os.path.exists(tour_path):
        try:
            with open(tour_path, encoding="utf-8") as handle:
                titles = json.load(handle)
        except ValueError as e:
            faults.append("%s: not JSON (%s)" % (TOUR_TITLES, e))
            titles = None
        if titles is not None:
            if not isinstance(titles, list) or not all(isinstance(t, str) for t in titles):
                faults.append("%s: not a list of strings" % TOUR_TITLES)
            else:
                lists[TOUR_TITLES] = [(i, t.strip()) for i, t in enumerate(titles, 1)]
                for i, t in lists[TOUR_TITLES]:
                    if COUNT.search(t):
                        faults.append("%s: title %d, \"%s\", carries a count, which only the page adds" % (TOUR_TITLES, i, t))
    elif require_tour:
        faults.append("%s: not in the tree, so the tour's titles cannot be held to the route" % TOUR_TITLES)
    else:
        notes.append("skipped: %s is not in the tree yet, so the tour's titles are not compared; the README's and "
                     "the judges' guide's are" % TOUR_TITLES)
    for name, rows in lists.items():
        for step, (line, title) in enumerate(rows[:ROUTE_STEPS]):
            held = title if step == 0 and name != TOUR_TITLES else COUNT.sub("", title)
            if held != ROUTE[step]:
                faults.append("step %d: %s:%s reads \"%s\", not \"%s\"" % (step + 1, name, line, title, ROUTE[step]))
    for name, rows in lists.items():
        if len(rows) != ROUTE_STEPS:
            faults.append("%s: the route has %d steps, not %d" % (name, len(rows), ROUTE_STEPS))
    names = list(lists)
    for step in range(ROUTE_STEPS):
        for a in range(len(names)):
            for b in range(a + 1, len(names)):
                first, second = names[a], names[b]
                if step >= len(lists[first]) or step >= len(lists[second]):
                    continue
                (la, ta), (lb, tb) = lists[first][step], lists[second][step]
                if COUNT.sub("", ta) != COUNT.sub("", tb):
                    faults.append("step %d: %s:%s \"%s\" and %s:%s \"%s\" differ"
                                  % (step + 1, first, la, ta, second, lb, tb))
    return {name: len(rows) for name, rows in lists.items()}


def check_limits(root, faults, profile):
    text = flat(read(root, README))
    for sentence in LIMITS:
        if flat(sentence) not in text:
            faults.append("%s: does not say \"%s\"" % (README, sentence))
    for switch in profile:
        sentence = PROFILE_SENTENCES.get(switch)
        if sentence and flat(sentence) not in text:
            faults.append("%s: the profile flips %s, but the README does not say \"%s\"" % (README, switch, sentence))
    for switch, sentence in sorted(PROFILE_SENTENCES.items()):
        if switch not in profile and flat(sentence) in text:
            faults.append("%s: says \"%s\", but the profile does not flip %s" % (README, sentence, switch))


def profile_switches(root, name):
    lines = [l.rstrip("\n").split("\t") for l in read(root, PROFILES).splitlines() if l.strip() and not l.startswith("#")]
    if name is None:
        name = next((l[1] for l in lines if l[0] == "default" and len(l) > 1), None)
    for line in lines:
        if line[0] == name and line[0] != "default":
            return name, [s for s in line[1:] if s]
    raise Fault("%s: no profile named %s" % (PROFILES, name))


def script_lines(text):
    """(line number, text) of every line preflight.sh prints: its failures (with "preflight: " before them) and its echoes."""
    out = []
    for number, line in enumerate(text.splitlines(), 1):
        if line.lstrip().startswith("#"):
            continue
        for word, body in re.findall(r"\b(fail|echo)\s+\"((?:[^\"\\]|\\.)*)\"", line):
            if word == "echo" and "$1" in body:
                continue
            out.append((number, ("preflight: " if word == "fail" else "") + body))
    return out


def script_parts(body):
    """A script string as (literal text with each variable as a NUL, regular expression with each variable as .+)."""
    text, pattern, at = "", "", 0
    while at < len(body):
        if body[at] == "\\" and at + 1 < len(body):
            text += body[at + 1]
            pattern += re.escape(body[at + 1])
            at += 2
            continue
        m = re.match(r"\$(\{[^}]*\}|[A-Za-z_][A-Za-z0-9_]*)", body[at:])
        if m:
            text += "\0"
            pattern += ".+?"
            at += len(m.group(0))
            continue
        text += body[at]
        pattern += re.escape(body[at])
        at += 1
    return text, pattern


def quoted_lines(text):
    """(line number, quoted text, the row's second cell or None) of each preflight line a guide quotes."""
    out, in_section = [], False
    for number, line in outside_fences(text):
        heading = re.match(r"^(#{1,6})\s+(.*?)\s*$", line)
        if heading:
            in_section = heading.group(2).strip() == NOT_STARTING
            continue
        spans = re.findall(r"`([^`]+)`", line)
        cell = re.match(r"^\s*\|\s*`([^`]+)`\s*\|", line)
        if in_section and cell:
            cells = [c.strip() for c in line.strip().strip("|").split("|")]
            out.append((number, cell.group(1), cells[1] if len(cells) > 1 else None))
        out += [(number, s, None) for s in spans if s.startswith("preflight: ") and not (cell and s == cell.group(1))]
    return out


def agrees(quote, body):
    quote = quote[len("preflight: "):] if quote.startswith("preflight: ") else quote
    body = body[len("preflight: "):] if body.startswith("preflight: ") else body
    prefix = quote.endswith("...")
    if prefix:
        quote = quote[:-3].rstrip()
    text, pattern = script_parts(body)
    quote_pattern = "".join(".+?" if re.fullmatch(r"<[^<>\s]+>", p) else re.escape(p)
                            for p in re.split(r"(<[^<>\s]+>)", quote))
    if prefix:
        return re.match(quote_pattern, text) is not None
    quote_text = re.sub(r"<[^<>\s]+>", "\0", quote)
    return re.fullmatch(quote_pattern, text) is not None or re.fullmatch(pattern, quote_text) is not None


def words(text):
    """The words of a line, in lower case, with Markdown's code marks and a word's closing punctuation taken off."""
    text = text.replace("`", " ").replace("\\$", "$")
    return [w.rstrip(".,:;()").lstrip("(").lower() for w in re.findall(r"[^\s]+", text) if w.rstrip(".,:;()").lstrip("(")]


def unsaid(meaning, body):
    """The words of a row's "What it means" cell that the script's line does not say."""
    said = set(words(body))
    return [w for w in words(meaning) if w not in SMALL_WORDS and w not in said]


def check_preflight(root, faults):
    printed = script_lines(read(root, PREFLIGHT))
    if not printed:
        faults.append("%s: no line it prints was found" % PREFLIGHT)
    quotes = {}
    for rel in (README, INSTALL):
        quotes[rel] = quoted_lines(read(root, rel))
        for number, quote, meaning in quotes[rel]:
            bodies = [body for _, body in printed if agrees(quote, body)]
            if not bodies:
                faults.append("%s:%d: quotes \"%s\", which is no line %s prints" % (rel, number, quote, PREFLIGHT))
            elif meaning and quote.endswith("..."):
                missing = min((unsaid(meaning, body) for body in bodies), key=len)
                if missing:
                    faults.append("%s:%d: says the line \"%s\" means \"%s\", but %s's line does not say: %s"
                                  % (rel, number, quote, meaning, PREFLIGHT, ", ".join(missing)))
    for number, body in printed:
        if not any(agrees(quote, body) for _, quote, _ in quotes[INSTALL]):
            faults.append("%s:%d: prints \"%s\", which %s does not list" % (PREFLIGHT, number, body, INSTALL))
    return len(printed), sum(len(q) for q in quotes.values())


def main(argv=None):
    parser = argparse.ArgumentParser(description=__doc__.split("\n\n")[0])
    parser.add_argument("--root", default=".", help="the repository's working tree (default: the current directory)")
    parser.add_argument("--profile", help="the profile whose switches the README must explain (default: the "
                        "profiles file's default)")
    parser.add_argument("--require-tour", action="store_true", help="fail, rather than skip, while the tour's "
                        "titles file is not in the tree")
    args = parser.parse_args(argv)
    faults, notes = [], []
    try:
        name, switches = profile_switches(args.root, args.profile)
        check_limits(args.root, faults, switches)
        counts = check_route(args.root, faults, notes, args.require_tour)
        printed, quoted = check_preflight(args.root, faults)
    except Fault as e:
        print(e, file=sys.stderr)
        return 2
    for line in notes + faults:
        print(line)
    print("checked %d sentences, profile %s (%d switches), the route in %s, %d preflight lines against %d quotes: %s"
          % (len(LIMITS), name, len(switches), ", ".join("%s (%d)" % kv for kv in counts.items()), printed,
             quoted, "%d faults" % len(faults) if faults else "ok"))
    return 1 if faults else 0


if __name__ == "__main__":
    sys.exit(main())
