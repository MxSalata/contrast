#!/usr/bin/env python3
"""check-readme-links.py README.md [--also FILE ...] [--repo MxSalata/contrast] [--tree DIR]

Without --also, the documents beside the README are read with it: docs/JUDGES.md, docs/JUDGES-STEPS.md,
docs/INSTALL.md, docs/ARCHITECTURE.md and docs/DEVELOPING.md.

The link and picture check job `readme` runs beside check-docs.py, which skips https links and placeholder targets.
The README is read as the Open Exchange listing shows it, away from the repository, so for the README (the first
argument) it fails (exit 1), one line per fault, on:
  - a link or picture target that is not a full address: a relative path or a bare #anchor;
  - a picture of this repository that is not a raw.githubusercontent.com address;
  - a target that is still a placeholder in angle brackets, such as <DEMO_URL>;
  - a picture with a light and a dark version that is not written as a pair: the listing's page is always white,
    so a picture element whose dark source follows the device's colour scheme (`<source media="(prefers-color-scheme:
    dark)">`) shows a dark picture there on a dark device. A pair is two img side by side in one wrapper, the light
    one first with its address ending #gh-light-mode-only, then its dark twin (the same name with -dark for -light)
    with its address ending #gh-dark-mode-only and the bare attribute hidden, both with the same alt text, width,
    height and alignment. GitHub shows each only in its own theme; a page without themes keeps hidden and shows
    the light one. A pair counts as one picture.
For the README and for each --also file (the guides and the two pages beside them, where relative links are allowed):
  - a link to https://github.com/<repo>#anchor whose anchor is no heading of the README (GitHub's anchor rule) and
    no anchor it names itself (`<a name="...">`);
  - a link into the repository (blob, tree or raw address, or a relative path) whose file is not in the working tree
    (--tree DIR, default the current directory), or whose #anchor is no heading of that Markdown file;
  - a link to one of the repository's workflows (actions/workflows/FILE) whose file is not in .github/workflows/, and
    a badge of a workflow whose alt text is not the workflow's own name: line.
And, so that an emptied or cut file does not pass for want of links to check:
  - a named file in which no link and no picture is found;
  - a picture in docs/images (PNG, JPEG, GIF or WebP) that none of the named files shows or links to.
A `<source>` of a picture element is another version of its picture and is not counted as a picture of its own.
HTML comments, fenced blocks and inline code are left out. Standard library only. Exit 2 when a file cannot be read.
"""
import argparse
import os
import re
import sys

COMMENT = re.compile(r"<!--.*?-->", re.S)
FENCE = re.compile(r"^\s*(```|~~~)")
MD_TARGET = re.compile(r"\]\(\s*(<[^>]*>|[^)\s]+)")
HTML_TARGET = re.compile(r"""\b(href|src|srcset)\s*=\s*("[^"]*"|'[^']*')""", re.I)
HTML_IMAGE = re.compile(r"""<img\b(?:"[^"]*"|'[^']*'|[^'">])*>""", re.I)
MD_IMAGE = re.compile(r"!\[[^\]]*\]\(\s*(<[^>]*>|[^)\s]+)")
BADGE = re.compile(r"""<a\s[^>]*href\s*=\s*"([^"]+)"[^>]*>\s*(<img\b(?:"[^"]*"|'[^']*'|[^'">])*>)\s*</a>""", re.I)
PICTURES = (".png", ".jpg", ".jpeg", ".gif", ".webp")
ALSO = ("docs/JUDGES.md", "docs/JUDGES-STEPS.md", "docs/INSTALL.md", "docs/ARCHITECTURE.md", "docs/DEVELOPING.md")
ALT = re.compile(r"""\balt\s*=\s*("[^"]*"|'[^']*')""", re.I)
PLACEHOLDER = re.compile(r"^<[A-Z][A-Z0-9_]*>$")
HEADING = re.compile(r"^(#{1,6})\s+(.*?)\s*#*\s*$")
HTML_HEADING = re.compile(r"<h[1-6][^>]*>(.*?)</h[1-6]>", re.I)
NAMED_ANCHOR = re.compile(r"""<a\s+name\s*=\s*["']([^"']+)["']""", re.I)
THEMED = re.compile(r"-(light|dark)\.(?:png|jpe?g|gif|webp)$", re.I)
ENDING = {"light": "#gh-light-mode-only", "dark": "#gh-dark-mode-only"}
SOURCE = re.compile(r"""<source\b(?:"[^"]*"|'[^']*'|[^'">])*>""", re.I)
ATTRIBUTE = re.compile(r"""\s([a-zA-Z][\w:-]*)(?:\s*=\s*("[^"]*"|'[^']*'|[^\s"'>]+))?""")
TWINNED = ("alt", "width", "height", "align")


def attributes(tag):
    """The attributes of an HTML tag by lower-case name, quotes taken off; a bare attribute, such as hidden, is None."""
    found = {}
    for m in ATTRIBUTE.finditer(tag[tag.index(" "):-1] if " " in tag else ""):
        value = m.group(2)
        if value is not None and value[:1] in "\"'":
            value = value[1:-1]
        found[m.group(1).lower()] = value
    return found


def twin(src):
    """The address of a light picture's dark version: -light becomes -dark in its file name, the ending left off."""
    base = src.split("#")[0]
    at = base.lower().rfind("-light.")
    return None if at < 0 else base[:at] + "-dark" + base[at + len("-light"):]


def beside(between):
    """Whether the text between two img is only white space within one block (no empty line), so both sit in one
    wrapper."""
    return between is not None and not between.strip() and not re.search(r"\n[ \t]*\n", between)


def theme_of(src):
    """light or dark for a picture with both versions, by its file name (or, failing that, its address's ending), else None."""
    m = THEMED.search(src.split("#")[0].split("?")[0])
    if m:
        return m.group(1).lower()
    return next((theme for theme, ending in ENDING.items() if src.endswith(ending)), None)


def slug(heading):
    """GitHub's anchor for a heading: links and tags reduced to their text, lower case, punctuation dropped (hyphens
    and underscores kept), each space a hyphen."""
    text = re.sub(r"!?\[([^\]]*)\]\([^)]*\)", r"\1", heading)
    text = re.sub(r"<[^>]+>", "", text).strip().lower()
    text = re.sub(r"[^\w\- ]", "", text)
    return text.replace(" ", "-")


def visible_lines(text):
    """(line number, line) outside comments and fenced blocks, with inline code taken out."""
    text = COMMENT.sub(lambda m: "\n" * m.group(0).count("\n"), text)
    in_fence = False
    for number, line in enumerate(text.splitlines(), 1):
        if FENCE.match(line):
            in_fence = not in_fence
            continue
        if not in_fence:
            yield number, re.sub(r"`[^`]*`", "", line)


def anchors(path, cache={}):
    """Every anchor GitHub gives the headings of a Markdown file (a repeated heading gains -1, -2, ...), and every
    named anchor (`<a name="...">`) the file sets itself, as a section labelled in bold within a paragraph has."""
    if path not in cache:
        seen, found = {}, set()
        with open(path, encoding="utf-8") as handle:
            text = handle.read()
        for _, line in visible_lines(text):
            m = HEADING.match(line)
            headings = [m.group(2)] if m else HTML_HEADING.findall(line)
            for heading in headings:
                base = slug(heading)
                count = seen.get(base, 0)
                found.add(base if count == 0 else "%s-%d" % (base, count))
                seen[base] = count + 1
            found.update(NAMED_ANCHOR.findall(line))
        cache[path] = found
    return cache[path]


def workflow_name(path):
    with open(path, encoding="utf-8") as handle:
        for line in handle:
            m = re.match(r"^name:\s*(.*?)\s*$", line)
            if m:
                return m.group(1).strip("'\"")
    return None


class Checker:
    def __init__(self, repo, tree, readme):
        self.repo, self.tree, self.readme = repo, tree, readme
        base = re.escape(repo)
        self.self_anchor = re.compile(r"^https://github\.com/%s/?#(.+)$" % base, re.I)
        self.in_repo = re.compile(r"^https://github\.com/%s/(?:blob|tree|raw)/[^/]+/([^?#]+)(?:#(.*))?$" % base, re.I)
        self.raw = re.compile(r"^https://raw\.githubusercontent\.com/%s/[^/]+/([^?#]+)" % base, re.I)
        self.own = re.compile(r"^https://(?:github\.com|raw\.githubusercontent\.com)/%s(?:[/#?]|$)" % base, re.I)
        self.workflow = re.compile(r"^https://github\.com/%s/actions/workflows/([^/?#]+)" % base, re.I)
        self.faults, self.links, self.pictures = [], 0, 0
        self.targets, self.reached = {}, set()

    def fault(self, path, number, what):
        line = "%s:%d: %s" % (path, number, what) if number else "%s: %s" % (path, what)
        if line not in self.faults:
            self.faults.append(line)

    def in_tree(self, path, number, rel, anchor):
        local = os.path.normpath(os.path.join(self.tree, rel))
        self.reached.add(local)
        if not os.path.exists(local):
            self.fault(path, number, "%s is not in the working tree" % rel)
        elif anchor and local.endswith(".md") and anchor not in anchors(local):
            self.fault(path, number, "#%s matches no heading of %s" % (anchor, rel))

    def target(self, path, number, target, full, picture, counted=True):
        self.targets[path] = self.targets.get(path, 0) + 1
        if picture:
            self.pictures += 1 if counted else 0
        else:
            self.links += 1
        if target.startswith("<") and target.endswith(">"):
            inner = target[1:-1]
            if PLACEHOLDER.match(target) or not inner:
                self.fault(path, number, "placeholder target %s" % target)
                return
            target = inner
        if target.startswith(("mailto:", "data:")):
            return
        if not re.match(r"^[a-z][a-z0-9+.-]*:", target, re.I):
            if full:
                self.fault(path, number, "%s is not a full address (the listing shows this file away from the "
                                         "repository)" % target)
                return
            file_part, _, anchor = target.partition("#")
            if not file_part:
                if anchor not in anchors(path):
                    self.fault(path, number, "#%s matches no heading of this file" % anchor)
                return
            rel = os.path.relpath(os.path.join(os.path.dirname(os.path.abspath(path)), file_part), self.tree)
            self.in_tree(path, number, rel, anchor)
            return
        m = self.workflow.match(target)
        if m:
            self.in_tree(path, number, os.path.join(".github", "workflows", m.group(1)), None)
            return
        if picture and full and self.own.match(target) and not self.raw.match(target):
            self.fault(path, number, "picture %s is not a raw.githubusercontent.com address" % target)
            return
        m = self.self_anchor.match(target)
        if m:
            if m.group(1) not in anchors(self.readme):
                self.fault(path, number, "#%s matches no heading of %s" % (m.group(1), os.path.basename(self.readme)))
            return
        m = self.in_repo.match(target) or self.raw.match(target)
        if m:
            anchor = m.group(2) if m.re is self.in_repo else None
            self.in_tree(path, number, m.group(1), anchor)

    def badges(self, path, number, line):
        for href, img in BADGE.findall(line):
            m = self.workflow.match(href)
            if not m:
                continue
            local = os.path.join(self.tree, ".github", "workflows", m.group(1))
            alt = ALT.search(img)
            alt = alt.group(1)[1:-1] if alt else ""
            if os.path.isfile(local):
                name = workflow_name(local)
                if name != alt:
                    self.fault(path, number, "the badge of %s reads \"%s\", but the workflow is named \"%s\""
                               % (m.group(1), alt, name if name is not None else "(no name: line)"))

    def check(self, path, full):
        with open(path, encoding="utf-8") as handle:
            text = handle.read()
        for number, line in visible_lines(text):
            pictures = set()
            for m in MD_IMAGE.finditer(line):
                pictures.add(m.start(1))
                self.target(path, number, m.group(1), full, True)
            for m in MD_TARGET.finditer(line):
                if m.start(1) not in pictures:
                    self.target(path, number, m.group(1), full, False)
            for tag in re.finditer(r"""<(img|source|a)\b(?:"[^"]*"|'[^']*'|[^'">])*>""", line, re.I):
                kind = tag.group(1).lower()
                for name, value in HTML_TARGET.findall(tag.group(0)):
                    value = value[1:-1].strip()
                    for one in ([v.strip().split()[0] for v in value.split(",") if v.strip()]
                                if name.lower() == "srcset" else [value]):
                        # A pair, or a picture element's source, is one picture: only its light img is counted.
                        counted = kind == "img" and not one.endswith(ENDING["dark"])
                        self.target(path, number, one, full, kind != "a", counted)
            self.badges(path, number, line)
        if full:
            self.themed_pictures(path, text)
        if not self.targets.get(path):
            self.fault(path, 0, "no link and no picture found: is the file empty or cut short?")

    def themed_pictures(self, path, text):
        """Each picture with a light and a dark version is a pair of img side by side: the light one first, ending
        #gh-light-mode-only, then its dark twin, ending #gh-dark-mode-only and hidden, with the same alt text, width,
        height and alignment; no picture element's source follows the device's colour scheme."""
        images, since = [], None  # since: the text since the end of the last img, None before the first
        for number, line in visible_lines(text):
            for m in (m for m in SOURCE.finditer(line) if "prefers-color-scheme" in m.group(0).lower()):
                self.fault(path, number, "a picture's dark version follows the device's colour scheme (<source media=... "
                           "prefers-color-scheme...>), so a dark device shows it on the listing's white page: write a "
                           "light img ending %s and its dark twin ending %s with hidden" % (ENDING["light"], ENDING["dark"]))
            if since is not None:
                since += "\n"
            at = 0
            for m in HTML_IMAGE.finditer(line):
                images.append((number, attributes(m.group(0)), None if since is None else since + line[at:m.start()]))
                since, at = "", m.end()
            if since is not None:
                since += line[at:]
        for index, (number, attrs, between) in enumerate(images):
            src = attrs.get("src") or ""
            theme = theme_of(src)
            if theme is None:
                continue
            if not src.endswith(ENDING[theme]):
                self.fault(path, number, "the %s picture %s does not end %s, so GitHub shows it in both themes"
                           % (theme, src, ENDING[theme]))
            if theme == "dark":
                if attrs.get("hidden", "") is not None:
                    self.fault(path, number, "the dark picture %s does not carry the bare attribute hidden, so a page "
                               "without GitHub's themes shows it beside its light twin" % src)
                light = images[index - 1][1].get("src") or "" if index else ""
                if not (beside(between) and theme_of(light) == "light" and twin(light) == src.split("#")[0]):
                    self.fault(path, number, "the dark picture %s has no light twin right before it" % src)
                continue
            if "hidden" in attrs:
                self.fault(path, number, "the light picture %s carries hidden, so a page without GitHub's themes shows "
                           "nothing" % src)
            following = images[index + 1] if index + 1 < len(images) else None
            if following is None or not beside(following[2]) or (following[1].get("src") or "").split("#")[0] != twin(src):
                self.fault(path, number, "the light picture %s has no dark twin, %s, right beside it" % (src, twin(src)))
                continue
            for name in TWINNED:
                if attrs.get(name) != following[1].get(name):
                    self.fault(path, following[0], "the dark twin of %s has another %s than the light one" % (src, name))

    def unshown_pictures(self):
        folder = os.path.join(self.tree, "docs", "images")
        if not os.path.isdir(folder):
            return
        for name in sorted(os.listdir(folder)):
            local = os.path.normpath(os.path.join(folder, name))
            if name.lower().endswith(PICTURES) and local not in self.reached:
                self.fault(os.path.join("docs", "images", name), 0, "no file checked shows or links to this picture")


def main(argv=None):
    parser = argparse.ArgumentParser(description=__doc__.split("\n\n")[0])
    parser.add_argument("readme")
    parser.add_argument("--also", nargs="*", default=list(ALSO),
                        help="more Markdown files; relative links allowed (default: the four documents beside the README)")
    parser.add_argument("--repo", default="MxSalata/contrast")
    parser.add_argument("--tree", default=".", help="the repository's working tree (default: the current directory)")
    args = parser.parse_args(argv)
    for path in [args.readme] + args.also:
        if not os.path.isfile(path):
            print("cannot read %s" % path, file=sys.stderr)
            return 2
    checker = Checker(args.repo, os.path.abspath(args.tree), args.readme)
    checker.check(args.readme, full=True)
    for path in args.also:
        checker.check(path, full=False)
    checker.unshown_pictures()
    for fault in checker.faults:
        print(fault)
    print("checked %d links and %d pictures in %d files: %s"
          % (checker.links, checker.pictures, 1 + len(args.also),
             "%d faults" % len(checker.faults) if checker.faults else "ok"))
    return 1 if checker.faults else 0


if __name__ == "__main__":
    sys.exit(main())
