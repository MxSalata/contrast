#!/usr/bin/env python3
"""Check the documents in docs/.

Two checks, standard library only:

1. Relative links: every Markdown link `[text](path)` whose target is a relative path must point at a file or folder
   that exists, and a `#anchor` on a Markdown target must match one of its headings. Links to http(s), mailto, a
   bare `#anchor` in the same file, and `<PLACEHOLDER>` targets are skipped. Code fences and inline code are ignored.
2. Characters: no em dash or en dash anywhere under docs/, nor in the README --readme names.
3. The README's budget, when the README opts in by carrying the fold marker `<!-- readme:fold -->` (the README
   template does), or when --readme names it:
   - the text above the fold is at most --fold-bytes (15 KB) and the whole README at most --total-bytes (40 KB),
     HTML comments left out of both counts;
   - the first screen (above `<!-- readme:first-screen-end -->`, or above the first `##` heading without it) is at
     most --first-screen-words (750) and holds the problem in a bold sentence and an install block (a fenced code
     block), and the text above the fold holds a script of at least three numbered steps (a list or a table whose
     rows start 1, 2, 3).
   Deep sections move to docs/readme/<topic>.md with a link from the README.
4. Line links: a link to `file#L10` or `file#L10-L20` (relative, or with --repo a github.com blob address of this
   repository) must not run past the end of the file in the working tree.
5. Status words: in a table whose header has a Status column beside Effect, Expected or "Honest residual", every
   status is By design, Open, Measured or Untested (a `<PLACEHOLDER>` only under templates/).
6. Images, in every Markdown file under docs/ and in a README that opts in: each `![alt](src)` and `<img>` has alt
   text, and a picture of this repository (a relative path, or a raw.githubusercontent.com or github.com blob/raw
   address of it) exists in the working tree. `<PLACEHOLDER>` sources are skipped. A picture written as a light and
   dark pair counts once: the dark twin, whose address ends #gh-dark-mode-only, is checked but not counted.
7. The module READMEs, when the repository has a module catalogue (`modules/`, or --modules DIR; --no-modules skips
   it): checks 1, 2, 5 and 6 over every file under it and over `iris/README.md`, and for each descriptor
   (`modules/<id>/module.json`) its README (the descriptor's `docs`):
   - exists, and its title is `# <id>` (an annotation in brackets may follow);
   - has the fixed headings once each and in this order: Purpose, Requires, Interface, Settings, Routes and errors,
     Footprint, Data on removal, Tests alone, Remove, Not proven (other `##` headings may sit between them);
   - names, under Requires, every module of the descriptor's `requires` in backticks, and says Nothing or None when
     there is none;
   - names, under Settings, every setting the descriptor declares (`iris.settings` and `settings`) in backticks;
   - links another module's folder only when that module is in its own closure (its transitive `requires`), since a
     stamp that leaves a module out leaves its folder out too.
   A module section (`<!-- module: ID -->` to `<!-- end module: ID -->`, each on a line of its own), which a stamp
   without the module takes out, names a module of the catalogue and has its end marker, in every Markdown file of
   the repository.
   Standard library only; the descriptors are read as plain JSON.
8. Contrast's README shape, when --readme names it:
   - each of the two markers, `<!-- readme:first-screen-end -->` and `<!-- readme:fold -->`, is on one line of its own,
     once, and the first screen ends before the fold;
   - above the fold, the judges' route: a table whose rows are numbered 1 to --route-steps (7) in order, each
     row with something to click and something to see;
   - the first screen's first fenced block is marked `shell` and holds exactly the three start
     lines: `git clone https://github.com/<repo>.git`, `cd <repo name>`, `docker compose up -d --wait` (--repo gives
     the repository, MxSalata/contrast by default); a comment line (`#`) may follow them, such as where to look next,
     since a shell that runs the block passes over it;
   - after that block, still on the first screen, the address to open (`http://localhost:8080/contrast/`) and a link
     to the install guide (`docs/INSTALL.md`), where a start that stops is answered;
   - `./scripts/preflight.sh` is on the first screen once, on the start bullet after the three lines that opens
     `- **Before the start:** `./scripts/preflight.sh`, which needs bash, `, and nowhere else there: the port's setting
     and the limits it refuses under are the install guide's, so the first screen keeps to the three lines, where to
     look and one line naming the check;
   - what a start needs ("You need ...") is said before the three lines, not after them; the platform a start was
     or was not tested on (a Mac, arm64) is said once, on the line right after the address, with a link to the
     install guide's supported platforms, and nowhere else on the first screen is a platform named: a reader learns
     what a start costs before the three lines, and what it was tested on under the address;
   - the whole README is at most --total-words (2,750) words, counted as the first screen's are: what a reader checks
     step by step is in the guides the README links;
   - the table the organisers' form asks for, the one whose head ends `| Proof | Added |`, is there once, with three
     columns, and each row's Proof holds a link and its Added cell reads `+`;
   - in a table of three or more columns, no code span and no link text holds a piece without a space that is longer
     than --table-piece (40) characters: the page's column is 830 px wide, and in so many columns a longer piece,
     such as a whole address, pushes the last column off the page.

Usage: python3 tests/readme/check-docs.py [--root DOCS_DIR] [--readme README.md | --no-readme]
       [--modules DIR | --no-modules] [--repo OWNER/REPO] [--route-steps N]
Exit status 0 when every check passes, 1 otherwise.
"""
import argparse
import json
import os
import re
import sys

DASHES = (chr(0x2014), chr(0x2013))
TEXT_SUFFIXES = (".md", ".csv", ".txt", ".py", ".json")

LINK = re.compile(r"\[[^\]]*\]\(([^)\s]+)(?:\s+\"[^\"]*\")?\)")
FENCE = re.compile(r"^\s*(```|~~~)")
HEADING = re.compile(r"^(#{1,6})\s+(.*?)\s*#*\s*$")


def slug(heading):
    text = re.sub(r"`([^`]*)`", r"\1", heading).strip().lower()
    text = re.sub(r"[^\w\- ]", "", text)
    return text.replace(" ", "-")


def anchors(path, cache={}):
    if path not in cache:
        found = set()
        in_fence = False
        with open(path, encoding="utf-8") as handle:
            for line in handle:
                if FENCE.match(line):
                    in_fence = not in_fence
                    continue
                if not in_fence:
                    m = HEADING.match(line)
                    if m:
                        found.add(slug(m.group(2)))
        cache[path] = found
    return cache[path]


def walk(root):
    for folder, _dirs, files in os.walk(root):
        for name in sorted(files):
            if name.endswith(TEXT_SUFFIXES):
                yield os.path.join(folder, name)


LINE_ANCHOR = re.compile(r"^L(\d+)(?:-L(\d+))?$")
BLOB = re.compile(r"^https://github\.com/([^/]+/[^/]+)/blob/[^/]+/([^#?]+)#(L\d+(?:-L\d+)?)$")


def line_count(path, cache={}):
    if path not in cache:
        with open(path, encoding="utf-8", errors="replace") as handle:
            cache[path] = sum(1 for _ in handle)
    return cache[path]


def check_line_anchor(path, number, target, resolved, anchor, problems):
    m = LINE_ANCHOR.match(anchor)
    last = int(m.group(2) or m.group(1))
    if int(m.group(1)) < 1 or last < int(m.group(1)):
        problems.append("%s:%d: a line range that runs backwards: %s" % (path, number, target))
    elif os.path.isfile(resolved) and last > line_count(resolved):
        problems.append("%s:%d: links line %d, past the end of %s (%d lines)"
                        % (path, number, last, os.path.basename(resolved), line_count(resolved)))


def check_links(root, problems, repo=None, repo_root=None, extra=()):
    count = 0
    for path in list(walk(root)) + list(extra):
        if not path.endswith(".md"):
            continue
        in_fence = False
        with open(path, encoding="utf-8") as handle:
            for number, line in enumerate(handle, 1):
                if FENCE.match(line):
                    in_fence = not in_fence
                    continue
                if in_fence:
                    continue
                stripped = re.sub(r"`[^`]*`", "", line)
                for target in LINK.findall(stripped):
                    blob = BLOB.match(target)
                    if blob and repo and repo_root and blob.group(1).lower() == repo.lower():
                        count += 1
                        resolved = os.path.join(repo_root, blob.group(2))
                        if not os.path.exists(resolved):
                            problems.append("%s:%d: links a file not in the working tree: %s" % (path, number, target))
                        else:
                            check_line_anchor(path, number, target, resolved, blob.group(3), problems)
                        continue
                    if target.startswith(("http://", "https://", "mailto:", "<", "#")):
                        continue
                    count += 1
                    file_part, _, anchor = target.partition("#")
                    resolved = os.path.normpath(os.path.join(os.path.dirname(path), file_part))
                    if not os.path.exists(resolved):
                        problems.append("%s:%d: broken link to %s" % (path, number, target))
                    elif anchor and LINE_ANCHOR.match(anchor):
                        check_line_anchor(path, number, target, resolved, anchor, problems)
                    elif anchor and resolved.endswith(".md") and anchor not in anchors(resolved):
                        problems.append("%s:%d: no heading for anchor in %s" % (path, number, target))
    return count


def check_dashes(root, problems):
    count = 0
    for path in walk(root):
        count += 1
        check_file_dashes(path, problems)
    return count


def check_file_dashes(path, problems):
    with open(path, encoding="utf-8") as handle:
        for number, line in enumerate(handle, 1):
            if any(d in line for d in DASHES):
                problems.append("%s:%d: em or en dash" % (path, number))


FOLD = "<!-- readme:fold -->"
FIRST_SCREEN_END = "<!-- readme:first-screen-end -->"
COMMENT = re.compile(r"<!--.*?-->", re.S)
NUMBERED = re.compile(r"^\s*(?:(\d+)\.\s|\|\s*(\d+)\s*\|)")
BOLD_LEAD = re.compile(r"^\*\*[^*\s][^*]*\*\*")


def without_fences(lines):
    """Yield (line, in_fence) for each line, with the fence lines themselves marked as inside."""
    in_fence = False
    for line in lines:
        if FENCE.match(line):
            in_fence = not in_fence
            yield line, True
            continue
        yield line, in_fence


def first_screen(text):
    if FIRST_SCREEN_END in text:
        return text.split(FIRST_SCREEN_END, 1)[0]
    kept = []
    for line, in_fence in without_fences(text.splitlines(True)):
        if not in_fence and line.startswith("## "):
            break
        kept.append(line)
    return "".join(kept)


def words(text):
    text = COMMENT.sub(" ", text)
    text = re.sub(r"!\[([^\]]*)\]\([^)]*\)", " ", text)
    text = re.sub(r"\]\([^)]*\)", "] ", text)
    text = re.sub(r"<[^>\n]*>", " ", text)
    return [w for w in re.split(r"\s+", text) if re.search(r"\w", w)]


def has_steps(text):
    seen = set()
    for line, in_fence in without_fences(text.splitlines()):
        if in_fence:
            continue
        m = NUMBERED.match(line)
        if m:
            seen.add(int(m.group(1) or m.group(2)))
    return {1, 2, 3} <= seen


def has_install_block(text):
    body = []
    inside = False
    for line in text.splitlines():
        if FENCE.match(line):
            if inside and any(b.strip() for b in body):
                return True
            inside, body = not inside, []
            continue
        if inside:
            body.append(line)
    return False


def has_problem_sentence(text):
    for line, in_fence in without_fences(COMMENT.sub("", text).splitlines()):
        if not in_fence and BOLD_LEAD.match(line.strip()):
            return True
    return False


def check_readme(path, problems, fold_bytes, total_bytes, screen_words, required):
    """The README budget. Returns a one-line summary, or None when the README does not opt in."""
    with open(path, encoding="utf-8") as handle:
        text = handle.read()
    if not required and FOLD not in text:
        return None
    above = text.split(FOLD, 1)[0]
    size_above = len(COMMENT.sub("", above).encode("utf-8"))
    size_all = len(COMMENT.sub("", text).encode("utf-8"))
    screen = first_screen(text)
    count = len(words(screen))
    if size_above > fold_bytes:
        problems.append("%s: %d bytes above the fold, over the budget of %d; move deep sections to docs/readme/"
                        % (path, size_above, fold_bytes))
    if size_all > total_bytes:
        problems.append("%s: %d bytes in all, over the budget of %d" % (path, size_all, total_bytes))
    if count > screen_words:
        problems.append("%s: the first screen has %d words, over the budget of %d" % (path, count, screen_words))
    if not has_problem_sentence(screen):
        problems.append("%s: the first screen has no problem sentence (a paragraph that starts in bold)" % path)
    if not has_steps(above):
        problems.append("%s: no script of three numbered steps above the fold" % path)
    if not has_install_block(screen):
        problems.append("%s: the first screen has no install block (a fenced code block)" % path)
    return "README %d bytes above the fold, %d in all, first screen %d words" % (size_above, size_all, count)


DARK_TWIN = "#gh-dark-mode-only"
MD_IMAGE = re.compile(r"!\[([^\]]*)\]\(\s*(<[^>]*>|[^)\s]+)")
HTML_IMAGE = re.compile(r"""<img\b(?:"[^"]*"|'[^']*'|[^'">])*>""", re.I)
ATTR = re.compile(r"""\b(src|alt)\s*=\s*("[^"]*"|'[^']*')""", re.I)
REPO_URL = re.compile(r"^https://(?:raw\.githubusercontent\.com/[^/]+/[^/]+/[^/]+/|github\.com/[^/]+/[^/]+/(?:blob|raw)/[^/]+/)"
                      r"([^?#]+)")


def images_in(text):
    """Yield (line number, alt, src) for every image outside code."""
    for number, (line, in_fence) in enumerate(without_fences(text.splitlines()), 1):
        if in_fence:
            continue
        line = re.sub(r"`[^`]*`", "", line)
        for alt, src in MD_IMAGE.findall(line):
            yield number, alt.strip(), src
        for tag in HTML_IMAGE.findall(line):
            attrs = {k.lower(): v[1:-1] for k, v in ATTR.findall(tag)}
            yield number, attrs.get("alt", "").strip(), attrs.get("src", "")


def check_images(path, repo_root, problems, own_repo=None):
    count = 0
    with open(path, encoding="utf-8") as handle:
        text = COMMENT.sub(lambda m: "\n" * m.group(0).count("\n"), handle.read())
    for number, alt, src in images_in(text):
        count += 0 if src.endswith(DARK_TWIN) else 1
        if not alt:
            problems.append("%s:%d: image without alt text: %s" % (path, number, src or "(no src)"))
        if not src or src.startswith("<") or src.startswith("data:"):
            continue
        local = None
        m = REPO_URL.match(src)
        if m and (own_repo is None or own_repo in src):
            local = os.path.join(repo_root, m.group(1))
        elif not re.match(r"^[a-z]+:", src):
            local = os.path.join(os.path.dirname(path), src.split("#")[0].split("?")[0])
        if local and not os.path.exists(os.path.normpath(local)):
            problems.append("%s:%d: image not in the working tree: %s" % (path, number, src))
    return count


STATUS_WORDS = ("by design", "open", "measured", "untested")
STATUS_PEERS = ("effect", "expected")


def cells(line):
    return [c.strip() for c in line.strip().strip("|").split("|")]


def check_statuses(path, problems):
    """In a table whose header has Status beside Effect, Expected or an honest residual, every status is one of four."""
    count = 0
    template = os.sep + "templates" + os.sep in path
    column = None
    with open(path, encoding="utf-8") as handle:
        lines = COMMENT.sub(lambda m: "\n" * m.group(0).count("\n"), handle.read()).splitlines()
    for number, (line, in_fence) in enumerate(without_fences(lines), 1):
        if in_fence or not line.lstrip().startswith("|"):
            column = None
            continue
        row = cells(line)
        if column is None:
            names = [c.lower() for c in row]
            if "status" in names and any(n in STATUS_PEERS or n.startswith("honest residual") for n in names):
                column = names.index("status")
            else:
                column = -1
            continue
        if column < 0 or set("".join(row)) <= set("-: "):
            continue
        count += 1
        value = re.sub(r"[*_`]", "", row[column] if column < len(row) else "").strip()
        if value.startswith("<") and template:
            continue
        if not any(value.lower() == w or re.match(re.escape(w) + r"\b[ ,;:(.]", value.lower()) for w in STATUS_WORDS):
            problems.append("%s:%d: status \"%s\" is not one of By design, Open, Measured, Untested"
                            % (path, number, value))
    return count


MODULE_HEADINGS = ("Purpose", "Requires", "Interface", "Settings", "Routes and errors", "Footprint", "Data on removal",
                   "Tests alone", "Remove", "Not proven")
TITLE = re.compile(r"^# (\S+)(?: \(.*\))?\s*$")
MODULE_LINK = re.compile(r"(?:^|/)modules/([a-z][a-z0-9-]*)/")


def descriptors(modules_dir):
    """id -> descriptor, for each modules/<id>/module.json that reads as a JSON object with an id."""
    found = {}
    for name in sorted(os.listdir(modules_dir)):
        path = os.path.join(modules_dir, name, "module.json")
        if not os.path.isfile(path):
            continue
        try:
            with open(path, encoding="utf-8") as handle:
                data = json.load(handle)
        except ValueError:
            continue
        if isinstance(data, dict) and isinstance(data.get("id"), str):
            data["_folder"] = name
            found[data["id"]] = data
    return found


def closure(mods, mid):
    """mid and every module its requires reach."""
    seen, todo = set(), [mid]
    while todo:
        cur = todo.pop()
        if cur in seen:
            continue
        seen.add(cur)
        todo += [r for r in (mods.get(cur) or {}).get("requires", []) or [] if isinstance(r, str)]
    return seen


def sections(lines):
    """`## ` heading -> its lines (code fences left out), in order, and the headings as they come."""
    found, order, current = {}, [], None
    for line, in_fence in without_fences(lines):
        if not in_fence and line.startswith("## "):
            current = line[3:].strip()
            order.append(current)
            found.setdefault(current, [])
            continue
        if current is not None and not in_fence:
            found[current].append(line)
    return found, order


def declared_settings(m):
    names = []
    for s in ((m.get("iris") or {}).get("settings") or []) + (m.get("settings") or []):
        if isinstance(s, dict) and isinstance(s.get("name"), str):
            names.append(s["name"])
    return names


def check_module_readme(mods, mid, repo_root, problems):
    m = mods[mid]
    rel = m.get("docs") or "modules/%s/README.md" % m["_folder"]
    path = os.path.join(repo_root, rel)
    if not os.path.isfile(path):
        problems.append("%s: module %s has no README" % (rel, mid))
        return
    with open(path, encoding="utf-8") as handle:
        lines = COMMENT.sub(lambda c: "\n" * c.group(0).count("\n"), handle.read()).splitlines()
    title = TITLE.match(lines[0]) if lines else None
    if not title or title.group(1) != mid:
        problems.append("%s:1: the title is not \"# %s\"" % (rel, mid))
    found, order = sections(lines)
    for heading in MODULE_HEADINGS:
        count = order.count(heading)
        if count != 1:
            problems.append("%s: the heading \"## %s\" is %s" % (rel, heading, "missing" if not count else
                                                                 "there %d times" % count))
    fixed = [h for h in order if h in MODULE_HEADINGS]
    if fixed == list(dict.fromkeys(fixed)) and fixed != [h for h in MODULE_HEADINGS if h in fixed]:
        problems.append("%s: the fixed headings are out of order: %s" % (rel, ", ".join(fixed)))
    requires = [r for r in m.get("requires", []) or [] if isinstance(r, str)]
    text = "\n".join(found.get("Requires", []))
    for req in requires:
        if "`%s`" % req not in text:
            problems.append("%s: Requires does not name `%s`, which the descriptor requires" % (rel, req))
    if not requires and "Requires" in found and not re.search(r"\b(?:nothing|none)\b", text, re.I):
        problems.append("%s: Requires says nothing, but should say Nothing or None: the descriptor requires none" % rel)
    text = "\n".join(found.get("Settings", []))
    for name in declared_settings(m):
        if "`%s`" % name not in text:
            problems.append("%s: Settings does not name `%s`, which the descriptor declares" % (rel, name))
    reach = closure(mods, mid)
    stripped = [re.sub(r"`[^`]*`", "", line) for line, in_fence in without_fences(lines) if not in_fence]
    for number, line in enumerate(stripped, 1):
        for target in LINK.findall(line):
            if target.startswith(("http://", "https://", "mailto:", "<", "#")):
                continue
            resolved = os.path.relpath(os.path.normpath(os.path.join(os.path.dirname(path), target.split("#")[0])),
                                       repo_root).replace(os.sep, "/")
            hit = MODULE_LINK.match(resolved)
            folders = {mods[i]["_folder"]: i for i in mods}
            other = folders.get(hit.group(1)) if hit else None
            if other and other not in reach:
                problems.append("%s: links %s, a module outside its closure (a stamp without %s leaves the link "
                                "broken)" % (rel, target, other))


SECTION_START = re.compile(r"^<!-- module: (\S+) -->\s*$")
SECTION_END = re.compile(r"^<!-- end module: (\S+) -->\s*$")


def check_sections(path, known, problems):
    """Module sections: each start marker names a known module and is closed by its own end marker, unnested."""
    with open(path, encoding="utf-8") as handle:
        lines = handle.read().splitlines()
    open_at = None
    for number, line in enumerate(lines, 1):
        start, end = SECTION_START.match(line), SECTION_END.match(line)
        if start:
            if open_at:
                problems.append("%s:%d: a module section starts inside the section of %s (line %d)"
                                % (path, number, open_at[0], open_at[1]))
            if start.group(1) not in known:
                problems.append("%s:%d: the module section names %s, which is no module of the catalogue"
                                % (path, number, start.group(1)))
            open_at = (start.group(1), number)
        elif end:
            if not open_at or open_at[0] != end.group(1):
                problems.append("%s:%d: an end marker for %s with no section of it open" % (path, number, end.group(1)))
            open_at = None
    if open_at:
        problems.append("%s:%d: the module section of %s has no end marker" % (path, open_at[1], open_at[0]))


SKIP_DIRS = {".git", "node_modules", ".venv", "venv", "www", "dist", "__pycache__", ".cache", "test-results"}


def marked_markdown(repo_root):
    """Every Markdown file of the repository that holds a module section marker (dependency and build folders skipped)."""
    for folder, dirs, files in os.walk(repo_root):
        dirs[:] = sorted(d for d in dirs if d not in SKIP_DIRS)
        for name in sorted(files):
            if name.endswith(".md"):
                path = os.path.join(folder, name)
                with open(path, encoding="utf-8", errors="replace") as handle:
                    if "<!-- module: " in handle.read():
                        yield path


def check_modules(modules_dir, repo_root, problems, repo=None):
    """Check 7. Returns (files, links, readmes)."""
    iris_readme = os.path.join(repo_root, "iris", "README.md")
    extra = [iris_readme] if os.path.isfile(iris_readme) else []
    links = check_links(modules_dir, problems, repo, repo_root, extra=extra)
    files = check_dashes(modules_dir, problems)
    for path in extra:
        files += 1
        with open(path, encoding="utf-8") as handle:
            for number, line in enumerate(handle, 1):
                if any(d in line for d in DASHES):
                    problems.append("%s:%d: em or en dash" % (path, number))
    markdown = [p for p in walk(modules_dir) if p.endswith(".md")] + extra
    for path in markdown:
        check_images(path, repo_root, problems)
        check_statuses(path, problems)
    mods = descriptors(modules_dir)
    for mid in sorted(mods):
        check_module_readme(mods, mid, repo_root, problems)
    # With no descriptor (a tree whose catalogue is still empty) a section names nothing to check against.
    for path in sorted(set(markdown) | set(marked_markdown(repo_root))) if mods else []:
        check_sections(path, set(mods), problems)
    return files, links, len(mods)


START_LINES = ("git clone https://github.com/{repo}.git", "cd {name}", "docker compose up -d --wait")
PREFLIGHT = "./scripts/preflight.sh"
PREFLIGHT_BULLET = "- **Before the start:** `./scripts/preflight.sh`, which needs bash, "
OPEN_ADDRESS = "http://localhost:8080/contrast/"
INSTALL_GUIDE = "docs/INSTALL.md"
NEEDS = "You need "
SUPPORTED = "docs/INSTALL.md#supported-platforms"
PLATFORM_WORDS = re.compile(r"\b(?:arm64|Mac|macOS|Apple)\b")
ROW = re.compile(r"^\s*\|\s*(\d+)\s*\|")


def route_table(lines):
    """The first table whose body rows start with a number: (index of its last line, [(line index, cells)])."""
    rows = []
    for index, (line, in_fence) in enumerate(without_fences(lines)):
        if not in_fence and ROW.match(line):
            rows.append((index, cells(line)))
        elif rows:
            break
    return (rows[-1][0], rows) if rows else (None, [])


def first_block_after(lines, start):
    """The first fenced block at or after line index `start`: (label, body lines, index of its closing fence)."""
    inside, label, body = False, "", []
    for index in range(start, len(lines)):
        line = lines[index]
        m = FENCE.match(line)
        if m:
            if inside:
                return label, body, index
            inside, label, body = True, line.strip().lstrip("`~").strip().lower(), []
            continue
        if inside:
            body.append(line.rstrip())
    return None


WIDE_TABLE = 3
CODE_SPAN = re.compile(r"`([^`]+)`")
LINK_TEXT = re.compile(r"\[([^\]]+)\]\(")


def wide_table_pieces(text):
    """(line number, columns, piece) for every piece without a space in a code span or a link text of a table row of
    WIDE_TABLE columns or more. A bar inside a code span is written with a backslash and divides no cell."""
    found = []
    for number, (line, in_fence) in enumerate(without_fences(text.splitlines()), 1):
        if in_fence or not line.startswith("|"):
            continue
        columns = len(re.sub(r"\\\|", "", line).strip().strip("|").split("|"))
        if columns < WIDE_TABLE:
            continue
        for pattern in (CODE_SPAN, LINK_TEXT):
            for hit in pattern.finditer(line):
                found.extend((number, columns, piece) for piece in hit.group(1).replace("`", "").split())
    return found


def check_contrast_readme(path, problems, repo, steps, total_words=2750, table_piece=40):
    """Check 8: the two markers, the judges' route table above the fold, and on the first screen the three start lines,
    then the address and the install guide, with the preflight on its one start bullet alone."""
    with open(path, encoding="utf-8") as handle:
        text = handle.read()
    lines = text.splitlines()
    count = len(words(text))
    if count > total_words:
        problems.append("%s: %d words in all, over the budget of %d; move what a reader checks step by step to the "
                        "guides the README links" % (path, count, total_words))
    heads = [n for n, line in enumerate(lines) if line.strip().endswith("| Proof | Added |")]
    if len(heads) != 1 or len(lines[heads[0]].strip().strip("|").split(" | ")) != 3:
        problems.append("%s: no one table of three columns headed ... | Proof | Added |, the organisers' form" % path)
    else:
        n = heads[0] + 2
        while n < len(lines) and lines[n].strip().startswith("|"):
            cells = [c.strip() for c in lines[n].strip().strip("|").split(" | ")]
            if len(cells) != 3 or "](https://" not in cells[1] or cells[2] != "+":
                problems.append("%s:%d: a row of the organisers' table is not a title, a proof with its link and a +"
                                % (path, n + 1))
            n += 1
    for number, columns, piece in wide_table_pieces(text):
        if len(piece) > table_piece:
            problems.append("%s:%d: a table of %d columns holds a piece of %d characters without a space (%s), over "
                            "the %d that keep its last column on the page"
                            % (path, number, columns, len(piece), piece, table_piece))
    where = {}
    for marker in (FIRST_SCREEN_END, FOLD):
        own = [n for n, line in enumerate(lines, 1) if line.strip() == marker]
        inline = [n for n, line in enumerate(lines, 1) if marker in line and line.strip() != marker]
        for n in inline:
            problems.append("%s:%d: the marker %s shares its line with other text" % (path, n, marker))
        if len(own) != 1:
            problems.append("%s: the marker %s is on %d lines of its own, not one" % (path, marker, len(own)))
        else:
            where[marker] = own[0]
    if len(where) == 2 and where[FIRST_SCREEN_END] > where[FOLD]:
        problems.append("%s:%d: the first screen ends after the fold (line %d)"
                        % (path, where[FIRST_SCREEN_END], where[FOLD]))
    screen = first_screen(text).splitlines()
    _, rows = route_table(text.split(FOLD, 1)[0].splitlines())
    if not rows:
        problems.append("%s: no table of numbered steps (the judges' route) above the fold" % path)
        return
    numbers = [int(c[0]) for _, c in rows]
    if numbers != list(range(1, steps + 1)):
        problems.append("%s:%d: the judges' route has rows numbered %s, not 1 to %d in order"
                        % (path, rows[0][0] + 1, ", ".join(map(str, numbers)), steps))
    for index, row in rows:
        if len(row) != 3 or not all(row):
            problems.append("%s:%d: a row of the judges' route needs a step, what to click and what you will see"
                            % (path, index + 1))
    block = first_block_after(screen, 0)
    if block is None:
        problems.append("%s: the first screen has no fenced block (the three start lines)" % path)
        return
    label, body, closing = block
    opening = closing - len(body) - 1
    name = repo.split("/")[-1]
    wanted = [line.format(repo=repo, name=name) for line in START_LINES]
    lines = [b for b in body if b.strip()]
    while lines and lines[-1].lstrip().startswith("#"):
        lines.pop()
    if lines != wanted:
        problems.append("%s:%d: the start block holds %s, not the three lines %s"
                        % (path, closing - len(body), " / ".join(body) or "nothing", " / ".join(wanted)))
    if label != "shell":
        problems.append("%s:%d: the start block is marked %s, not shell" % (path, closing - len(body), label or "nothing"))
    after = screen[closing + 1:]
    address = next((index for index in range(closing + 1, len(screen)) if OPEN_ADDRESS in screen[index]), None)
    tested = None if address is None else next((index for index in range(address + 1, len(screen))
                                                if screen[index].strip()), None)
    if not any(OPEN_ADDRESS in line for line in after):
        problems.append("%s: the address to open, %s, does not follow the start block on the first screen"
                        % (path, OPEN_ADDRESS))
    if not any(INSTALL_GUIDE in line for line in after):
        problems.append("%s: no link to the install guide (%s) follows the start block on the first screen"
                        % (path, INSTALL_GUIDE))
    bullet = next((index for index in range(closing + 1, len(screen)) if screen[index].startswith(PREFLIGHT_BULLET)
                   and screen[index].count(PREFLIGHT) == 1), None)
    for index, line in enumerate(screen):
        if PREFLIGHT in line and index != bullet:
            problems.append("%s:%d: %s is on the first screen; it belongs to the install guide"
                            % (path, index + 1, PREFLIGHT))
        if NEEDS in line and index > opening:
            problems.append("%s:%d: what a start needs comes after the three start lines; put it before them"
                            % (path, index + 1))
        hit = PLATFORM_WORDS.search(COMMENT.sub("", line))
        if hit and index != tested:
            problems.append("%s:%d: the first screen names a platform (%s) away from the line after the address; say "
                            "what was tested once, on the line right after the address"
                            % (path, index + 1, hit.group(0)))
    if not any(NEEDS in line for line in screen[:opening]):
        problems.append("%s: the first screen does not say what a start needs (\"%s...\") before the three start lines"
                        % (path, NEEDS))
    said = "" if tested is None else COMMENT.sub("", screen[tested])
    if not (PLATFORM_WORDS.search(said) and SUPPORTED in said):
        problems.append("%s: the line after the address does not say the platform a start was tested on, with a link "
                        "to the install guide's supported platforms (%s)" % (path, SUPPORTED))


def main():
    here = os.path.dirname(os.path.abspath(__file__))
    parser = argparse.ArgumentParser(description=__doc__.split("\n")[0])
    parser.add_argument("--root", default=here, help="the docs folder (default: this script's folder)")
    parser.add_argument("--readme", help="the README to hold to the budget (default: ../README.md when it carries "
                        "the fold marker)")
    parser.add_argument("--repo", help="OWNER/REPO: this repository's GitHub addresses are looked up in the working "
                        "tree: images (default: any repository's), and blob links with a line anchor (#L10, #L10-L20), "
                        "in docs/ and in the README")
    parser.add_argument("--no-readme", action="store_true", help="skip the README budget")
    parser.add_argument("--modules", help="the module catalogue (default: ../modules when it exists)")
    parser.add_argument("--no-modules", action="store_true", help="skip the module READMEs")
    parser.add_argument("--fold-bytes", type=int, default=15 * 1024)
    parser.add_argument("--total-bytes", type=int, default=40 * 1024)
    parser.add_argument("--first-screen-words", type=int, default=750)
    parser.add_argument("--total-words", type=int, default=2750, help="the words of Contrast's whole README")
    parser.add_argument("--table-piece", type=int, default=40, help="the longest piece without a space in a code "
                        "span or a link text of a README table of three or more columns")
    parser.add_argument("--route-steps", type=int, default=7, help="the rows of the judges' route (default 7)")
    args = parser.parse_args()
    root = args.root
    problems = []
    repo_root = os.path.normpath(os.path.join(root, os.pardir))
    readme_path = args.readme or os.path.join(root, os.pardir, "README.md")
    links = check_links(root, problems, args.repo, repo_root,
                        extra=[readme_path] if args.repo and os.path.exists(readme_path) else [])
    files = check_dashes(root, problems)
    summary = None
    pictures = sum(check_images(path, repo_root, problems) for path in walk(root) if path.endswith(".md"))
    statuses = sum(check_statuses(path, problems) for path in walk(root) if path.endswith(".md"))
    if not args.no_readme:
        readme = args.readme or os.path.join(root, os.pardir, "README.md")
        if os.path.exists(readme):
            summary = check_readme(readme, problems, args.fold_bytes, args.total_bytes, args.first_screen_words,
                                   required=bool(args.readme))
            if summary:
                pictures += check_images(readme, os.path.dirname(os.path.abspath(readme)), problems,
                                         own_repo=args.repo)
            if args.readme:
                check_file_dashes(readme, problems)
                files += 1
                check_contrast_readme(readme, problems, args.repo or "MxSalata/contrast", args.route_steps,
                                      args.total_words, args.table_piece)
        elif args.readme:
            problems.append("%s: no such README" % args.readme)
    modules = None
    if not args.no_modules:
        modules_dir = args.modules or os.path.join(repo_root, "modules")
        if os.path.isdir(modules_dir):
            modules = check_modules(modules_dir, repo_root, problems, args.repo)
        elif args.modules:
            problems.append("%s: no such module catalogue" % args.modules)
    for problem in problems:
        print(problem)
    print("checked %d links, %d files for dashes, %d images and %d status rows%s%s: %s"
          % (links, files, pictures, statuses, "; " + summary if summary else "",
             "; modules: %d READMEs, %d files, %d links" % (modules[2], modules[0], modules[1]) if modules else "",
             "%d problems" % len(problems) if problems else "ok"))
    return 1 if problems else 0


if __name__ == "__main__":
    sys.exit(main())
