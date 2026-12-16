#!/usr/bin/env python3
"""check-line-anchors.py [--root DIR] [--repo MxSalata/contrast]

A link to lines of a source file has to keep pointing at what it names when code is added above it. From the
repository root (or --root DIR), every link from README.md, a Markdown file under docs/, or a Markdown file of the
tree that one of those links to (and so on down) to a file of this repository with a line anchor (#L12 or #L12-L20), as a github.com blob address of the repository (--repo, by default
MxSalata/contrast) or as a relative path, is held to the member it names:

  - the name: a name the file declares that stands in the link's own text (a code span or a bare name); when the
    link's text names nothing the file declares, a code span of the same sentence (in a table, the link's own cell);
  - the start: the anchor's first line is the line that declares that member: an ObjectScript class, method,
    property, parameter, query, index or XData block; a Python def or class; a JavaScript or TypeScript function,
    class, interface, type, enum, const, let or var. A range that is the end of the member's documentation also
    holds: it starts in the comment lines that run unbroken down to the declaration and ends on the line just above
    it;
  - the range: its first line is not after its last, and its last line is inside the file.

A link the check cannot judge is a fault too, to be fixed in the document: a file that is not in the tree, an anchor
it cannot read, or no name near the link that the file declares. So is a line anchor (#L or #l and a number, with a column or without) outside
the links it judges, such as a reference-style link, an autolink, an anchor in lower case, or an address of this
repository with a query or http://; a line anchor of another site's file is left alone. Each fault is one line: the document and its line,
the link, and the line of the source file the anchor starts on. Markdown files are not source files here (a line
anchor does not apply to a rendered page). HTML comments and fenced blocks are left out. Standard library only.
Exit 0 when every link holds, 1 on a fault, 2 when a file cannot be read.
"""
import argparse
import os
import re
import sys

COMMENT = re.compile(r"<!--.*?-->", re.S)
FENCE = re.compile(r"^\s*(```|~~~)")
MD_LINK = re.compile(r"(?<!!)\[((?:[^\[\]]|\[[^\]]*\])*)\]\(\s*<?([^)\s>]+)>?(?:\s+\"[^\"]*\")?\s*\)")
HTML_LINK = re.compile(r"""<a\s[^>]*?href\s*=\s*["']([^"']+)["'][^>]*>(.*?)</a>""", re.I)
REFERENCE = re.compile(r"(?:^| )\[[^\]]+\]:\s*<?([^\s>]+)>?")
CODE = re.compile(r"`([^`]+)`")
LINE_ANCHOR = re.compile(r"^L(\d+)(?:-L(\d+))?$")
LOOSE_ANCHOR = re.compile(r"#[Ll]\d+(?:[Cc]\d+)?(?!\w)")
NAME = re.compile(r"[A-Za-z_%][\w%]*(?:\.[A-Za-z_%][\w%]*)*")
BLOCK_START = re.compile(r"^\s*(?:\||#{1,6}\s|[-*+]\s|\d+\.\s|>)")
COMMENT_LINE = re.compile(r"^\s*(?:///|//|#|/\*|\*|@)")
SENTENCE_END = re.compile(r"(?<=[.!?])\s+(?=[A-Z\[`*\"'(])")
DECLARES = (r"^\s*(?:(?:export|default|async|public|private|protected|static|abstract|declare)\s+)*"
            r"(?:ClassMethod|Method|Property|Parameter|Query|Index|XData|Trigger|ForeignKey|Relationship|Projection"
            r"|Class|def|class|function|interface|type|enum|const|let|var)\s+\*?")


def blocks(text):
    """Paragraphs, list items and table rows outside comments and fenced blocks: (first line number, the lines'
    numbers, the block's text with its lines joined by one space)."""
    text = COMMENT.sub(lambda m: "\n" * m.group(0).count("\n"), text)
    current, in_fence = [], False
    for number, line in enumerate(text.splitlines(), 1):
        if FENCE.match(line):
            in_fence = not in_fence
            if current:
                yield current
            current = []
            continue
        if in_fence:
            continue
        after_row = current and current[-1][1].lstrip().startswith(("|", "#"))
        if not line.strip() or BLOCK_START.match(line) or after_row:
            if current:
                yield current
            current = []
        if line.strip():
            current.append((number, line))
    if current:
        yield current


def joined(block):
    """The block's text and, for each line, the offset at which it starts in that text."""
    text, starts = "", []
    for number, line in block:
        if text:
            text += " "
        starts.append((len(text), number))
        text += line.strip()
    return text, starts


def line_at(starts, offset):
    number = starts[0][1]
    for start, line in starts:
        if start <= offset:
            number = line
    return number


def masked(text):
    """The text with code spans and link targets blanked out, so that their dots and bars split nothing."""
    out = CODE.sub(lambda m: "`" + "x" * (len(m.group(0)) - 2) + "`", text)
    return re.sub(r"\]\(([^)]*)\)", lambda m: "](" + "x" * len(m.group(1)) + ")", out)


def sentence(text, offset):
    """The sentence of `text` around `offset`: in a table row, the link's cell, then the sentence within it."""
    mask = masked(text)
    start, end = 0, len(text)
    if text.startswith("|"):
        for m in re.finditer(r"\|", mask):
            if m.start() < offset:
                start = m.end()
            elif m.start() >= offset:
                end = m.start()
                break
    cell = mask[start:end]
    first, last = start, end
    for m in SENTENCE_END.finditer(cell):
        if start + m.start() < offset:
            first = start + m.end()
        else:
            last = start + m.start()
            break
    return text[first:last]


def candidates(text):
    """The names a piece of text may name: each code span's name (and its last dotted step), or, with no code span,
    each bare name and its last dotted step."""
    spans = CODE.findall(text)
    found = []
    for piece in (spans if spans else [re.sub(r"<[^>]+>", " ", text)]):
        for name in NAME.findall(piece):
            for one in (name, name.split(".")[-1]):
                if one and one not in found:
                    found.append(one)
    return found


def code_names(text):
    found = []
    for span in CODE.findall(text):
        for name in NAME.findall(span):
            for one in (name, name.split(".")[-1]):
                if one and one not in found:
                    found.append(one)
    return found


class Source:
    def __init__(self, path):
        with open(path, encoding="utf-8", errors="replace") as handle:
            self.lines = handle.read().splitlines()
        self.cache = {}

    def declared(self, name):
        """The line numbers that declare `name`."""
        if name not in self.cache:
            pattern = re.compile(DECLARES + re.escape(name) + r"(?![\w%.])")
            self.cache[name] = [n for n, line in enumerate(self.lines, 1) if pattern.match(line)]
        return self.cache[name]

    def documentation(self, declaration):
        """The comment lines that run unbroken down to the line `declaration`."""
        found, n = [], declaration - 1
        while n >= 1 and self.lines[n - 1].strip() and COMMENT_LINE.match(self.lines[n - 1]):
            found.append(n)
            n -= 1
        return found


class Checker:
    def __init__(self, root, repo):
        self.root = root
        self.repo = repo
        self.blob = re.compile(r"^https://github\.com/%s/blob/[^/]+/([^?#]+)#(.*)$" % re.escape(repo), re.I)
        self.ours = re.compile(r"github\.com/%s/" % re.escape(repo), re.I)
        self.faults, self.anchors, self.sources = [], 0, {}

    def fault(self, doc, number, what):
        line = "%s:%d: %s" % (doc, number, what)
        if line not in self.faults:
            self.faults.append(line)

    def resolve(self, doc, target):
        """The repository path and anchor of a link to a line of a file, or None for any other link."""
        m = self.blob.match(target)
        if m:
            rel, anchor = m.group(1), m.group(2)
        elif re.match(r"^[a-z][a-z0-9+.-]*:", target, re.I) or target.startswith("#") or "#" not in target:
            return None
        else:
            file_part, _, anchor = target.partition("#")
            local = os.path.normpath(os.path.join(os.path.dirname(os.path.join(self.root, doc)), file_part))
            rel = os.path.relpath(local, self.root)
        if not re.match(r"^L\d", anchor) or rel.lower().endswith(".md"):
            return None
        return rel.replace(os.sep, "/"), anchor

    def source(self, rel):
        if rel not in self.sources:
            path = os.path.join(self.root, rel)
            self.sources[rel] = Source(path) if os.path.isfile(path) else None
        return self.sources[rel]

    def judge(self, doc, number, link, text, around, rel, anchor):
        self.anchors += 1
        m = LINE_ANCHOR.match(anchor)
        if not m:
            self.fault(doc, number, "%s: the anchor #%s is not #L<first> or #L<first>-L<last>" % (link, anchor))
            return
        src = self.source(rel)
        if src is None:
            self.fault(doc, number, "%s: %s is not in the tree" % (link, rel))
            return
        first = int(m.group(1))
        last = int(m.group(2)) if m.group(2) else first
        total = len(src.lines)
        if first < 1 or last < first:
            self.fault(doc, number, "%s: the range L%d-L%d ends before it starts" % (link, first, last))
            return
        if last > total:
            self.fault(doc, number, "%s: line %d is past the end of %s, which has %d lines" % (link, last, rel, total))
            return
        named = {n: src.declared(n) for n in candidates(text) if src.declared(n)}
        if not named:
            named = {n: src.declared(n) for n in code_names(around) if src.declared(n)}
        found = src.lines[first - 1].strip()
        if len(found) > 90:
            found = found[:87] + "..."
        if not named:
            self.fault(doc, number, "%s: no name near it that %s declares, so what it points at cannot be judged; "
                                    "name the member in the link's text or in a code span of its sentence (line %d "
                                    "reads \"%s\")" % (link, rel, first, found))
            return
        for lines in named.values():
            for declaration in lines:
                if first == declaration:
                    return
                if first in src.documentation(declaration) and last == declaration - 1:
                    return
        where = "; ".join("`%s` on line %s" % (n, ", ".join(map(str, lines))) for n, lines in named.items())
        self.fault(doc, number, "%s starts on line %d of %s, which reads \"%s\", not on the line that declares "
                                "what the link names (%s)" % (link, first, rel, found, where))

    def check(self, doc):
        with open(os.path.join(self.root, doc), encoding="utf-8") as handle:
            text = handle.read()
        for block in blocks(text):
            joined_text, starts = joined(block)
            links = [(m.start(), m.group(0), m.group(1), m.group(2)) for m in MD_LINK.finditer(joined_text)]
            links += [(m.start(), m.group(0), m.group(2), m.group(1)) for m in HTML_LINK.finditer(joined_text)]
            judged = []
            for offset, link, label, target in links:
                resolved = self.resolve(doc, target)
                if resolved:
                    judged.append((offset, offset + len(link)))
                    self.judge(doc, line_at(starts, offset), link, label, sentence(joined_text, offset), *resolved)
            self.unread(doc, joined_text, starts, judged)

    def unread(self, doc, text, starts, judged):
        """A line anchor outside the links judged above (and outside code spans) is one the check cannot read: a
        reference-style link or an autolink, an anchor in lower case, an address with a query or http://. A line
        anchor of another site's file is left alone, since this tree cannot hold it."""
        plain = CODE.sub(lambda m: " " * len(m.group(0)), text)
        for m in LOOSE_ANCHOR.finditer(plain):
            if any(start <= m.start() < end for start, end in judged):
                continue
            token = re.split(r"[\s(<\"'\[\]]", plain[:m.start()])[-1] + m.group(0)
            if re.match(r"^[a-z][a-z0-9+.-]*:", token, re.I) and not self.ours.search(token):
                continue
            self.anchors += 1
            self.fault(doc, line_at(starts, m.start()), "%s: a line anchor the check cannot read; write it as an "
                                                         "inline link, [name](https://github.com/%s/blob/main/<path>"
                                                         "#L<first>-L<last>) or a relative path, with the anchor in "
                                                         "capitals and no query" % (token, self.repo))


def documents(root, repo):
    """README.md, the Markdown files under docs/, and every Markdown file of the tree that one of them links to (as a
    github.com address of the repository or a relative path), and so on down."""
    found = ["README.md"] if os.path.isfile(os.path.join(root, "README.md")) else []
    for folder, dirs, files in os.walk(os.path.join(root, "docs")):
        dirs.sort()
        for name in sorted(files):
            if name.endswith(".md"):
                found.append(os.path.relpath(os.path.join(folder, name), root).replace(os.sep, "/"))
    ours = re.compile(r"^https?://github\.com/%s/(?:blob|tree)/[^/]+/([^?#]+)" % re.escape(repo), re.I)
    queue = list(found)
    while queue:
        doc = queue.pop(0)
        try:
            with open(os.path.join(root, doc), encoding="utf-8") as handle:
                text = handle.read()
        except OSError:
            continue
        for block in blocks(text):
            joined_text = joined(block)[0]
            targets = [m.group(2) for m in MD_LINK.finditer(joined_text)]
            targets += [m.group(1) for m in HTML_LINK.finditer(joined_text)] + REFERENCE.findall(joined_text)
            for target in targets:
                m = ours.match(target)
                if m:
                    rel = m.group(1)
                elif re.match(r"^[a-z][a-z0-9+.-]*:", target, re.I) or target.startswith("#"):
                    continue
                else:
                    local = os.path.join(os.path.dirname(os.path.join(root, doc)), re.split(r"[?#]", target)[0])
                    rel = os.path.relpath(os.path.normpath(local), root)
                rel = rel.replace(os.sep, "/")
                if (rel.lower().endswith(".md") and not rel.startswith("../") and rel not in found
                        and os.path.isfile(os.path.join(root, rel))):
                    found.append(rel)
                    queue.append(rel)
    return found


def main(argv=None):
    parser = argparse.ArgumentParser(description=__doc__.split("\n\n")[0])
    parser.add_argument("--root", default=".", help="the repository's working tree (default: the current directory)")
    parser.add_argument("--repo", default="MxSalata/contrast")
    args = parser.parse_args(argv)
    root = os.path.abspath(args.root)
    docs = documents(root, args.repo)
    if not docs:
        print("cannot read README.md or docs/ under %s" % root, file=sys.stderr)
        return 2
    checker = Checker(root, args.repo)
    for doc in docs:
        try:
            checker.check(doc)
        except OSError as error:
            print("cannot read %s: %s" % (doc, error), file=sys.stderr)
            return 2
    for fault in checker.faults:
        print(fault)
    print("checked %d line anchors in %d files: %s" % (checker.anchors, len(docs),
                                                       "%d faults" % len(checker.faults) if checker.faults else "ok"))
    return 1 if checker.faults else 0


if __name__ == "__main__":
    sys.exit(main())
