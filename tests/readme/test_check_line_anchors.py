"""check-line-anchors.py: a link to lines of a source file starts on the line that declares the member it names, and
its range lies inside the file.

The tree as committed passes. Each other test changes one thing in a copy: lines added above a linked method, a
link moved onto another method of the same sentence, a range past the end of the file, a link with no name near it,
a line link in a form the check cannot read (reference-style, an autolink, a query, lower case, http://), a line
link to another site, and a relative link from a guide and from a document the README links to, judged both ways.
"""

import re

import pytest

from readme_helpers import edit, fault_lines, run, tree  # noqa: F401 (tree is a fixture)

BLOB = "https://github.com/MxSalata/contrast/blob/main/"
GUIDE = "docs/JUDGES.md"
README_LINK = re.compile(r"\[`([\w.]+)`\]\((%s(src/[\w/.]+)#L(\d+)-L(\d+))\)" % re.escape(BLOB))


def check(root):
    return run("check-line-anchors.py", "--root", ".", cwd=root)


def readme_link(root, name):
    """The judges' guide's line link whose text is `name` (the technologies' proof in full, which the README links):
    (its line in the guide, the target, the file, first, last)."""
    for number, line in enumerate((root / GUIDE).read_text(encoding="utf-8").splitlines(), 1):
        for m in README_LINK.finditer(line):
            if m.group(1) == name:
                return number, m.group(2), m.group(3), int(m.group(4)), int(m.group(5))
    raise AssertionError("the judges' guide has no line link whose text is `%s`" % name)


def line_of(path, start):
    """The number of the first line of the file that starts with `start`."""
    for number, line in enumerate(path.read_text(encoding="utf-8").splitlines(), 1):
        if line.startswith(start):
            return number
    raise AssertionError("no line of %s starts with %r" % (path, start))


def test_the_tree_as_committed_passes(tree):
    code, out = check(tree)
    assert code == 0, out
    assert re.search(r"checked [1-9]\d* line anchors", out), out


def test_lines_added_above_a_linked_method_fail(tree):
    number, target, rel, first, _ = readme_link(tree, "Plan")
    engine = tree / rel
    assert line_of(engine, "ClassMethod Plan(") == first
    edit(engine, "ClassMethod Plan(", "/// A note added above the method.\n" * 8 + "ClassMethod Plan(")
    code, out = check(tree)
    assert code == 1, out
    prefix = "docs/JUDGES.md:%d: [`Plan`](%s) starts on line %d of %s, which reads " % (number, target, first, rel)
    faults = [line for line in fault_lines(out) if line.startswith(prefix)]
    assert len(faults) == 1, out
    assert "`Plan` on line %d" % (first + 8) in faults[0], out


def test_a_link_moved_onto_another_method_of_its_sentence_fails(tree):
    _, plan, rel, first, last = readme_link(tree, "Plan")
    _, call, _, call_first, call_last = readme_link(tree, "Call")
    moved = plan.replace("#L%d-L%d" % (first, last), "#L%d-L%d" % (call_first, call_last))
    edit(tree / GUIDE, "[`Plan`](%s)" % plan, "[`Plan`](%s)" % moved)
    code, out = check(tree)
    assert code == 1, out
    assert "[`Plan`](%s) starts on line %d of %s" % (moved, call_first, rel) in out, out


def test_a_range_past_the_end_of_the_file_fails(tree):
    _, target, rel, first, last = readme_link(tree, "Contrast.REST.ApiPage")
    total = len((tree / rel).read_text(encoding="utf-8").splitlines())
    edit(tree / GUIDE, target, target.replace("-L%d" % last, "-L%d" % (total + 1)))
    code, out = check(tree)
    assert code == 1, out
    assert "line %d is past the end of %s, which has %d lines" % (total + 1, rel, total) in out, out


def test_a_link_with_no_name_near_it_fails(tree):
    first = line_of(tree / "src/Contrast/Engine.cls", "ClassMethod Module(")
    guide = tree / "docs/DEVELOPING.md"
    guide.write_text(guide.read_text(encoding="utf-8") + "\nThe engine starts [here](../src/Contrast/Engine.cls#L%d)."
                     "\n" % first, encoding="utf-8")
    code, out = check(tree)
    assert code == 1, out
    assert "docs/DEVELOPING.md:" in out, out
    assert "[here](../src/Contrast/Engine.cls#L%d): no name near it" % first in out, out


LATE_FORMS = {
    "reference": ("[`Module`][module]", "\n[module]: {blob}#L{late}-L{last}\n"),
    "plain": ("[`Module`]({blob}?plain=1#L{late}-L{last})", ""),
    "lower": ("[`Module`]({blob}#l{late}-l{last})", ""),
    "http": ("[`Module`]({http}#L{late}-L{last})", ""),
    "autolink": ("`Module` <{blob}#L{late}-L{last}>", ""),
    "reference-column": ("[`Module`][module]", "\n[module]: {blob}#L{late}C1-L{last}C2\n"),
    "autolink-column": ("`Module` <{blob}#L{late}C1-L{last}C2>", ""),
}


@pytest.mark.parametrize("form", sorted(LATE_FORMS))
def test_a_line_link_the_check_cannot_read_fails(tree, form):
    _, target, rel, first, last = readme_link(tree, "Module")
    blob = BLOB + rel
    values = {"blob": blob, "http": blob.replace("https://", "http://"), "late": first + 1, "last": last}
    link, tail = (piece.format(**values) for piece in LATE_FORMS[form])
    counted = re.search(r"checked (\d+) line anchors", check(tree)[1]).group(1)
    readme = tree / GUIDE
    edit(readme, "[`Module`](%s)" % target, link)
    readme.write_text(readme.read_text(encoding="utf-8") + tail, encoding="utf-8")
    code, out = check(tree)
    assert code == 1, out
    faults = [line for line in fault_lines(out) if "a line anchor the check cannot read" in line]
    assert len(faults) == 1, out
    assert "#%s%d" % ("l" if form == "lower" else "L", first + 1) in faults[0], out
    assert "checked %s line anchors" % counted in out, out


def test_a_line_link_to_another_site_is_left_alone(tree):
    guide = tree / "docs/DEVELOPING.md"
    guide.write_text(guide.read_text(encoding="utf-8") + "\nThe idea came from [`Example`](https://example.org/"
                     "src/example.py#L12).\n", encoding="utf-8")
    code, out = check(tree)
    assert code == 0, out


def test_a_line_link_in_a_document_the_readme_links_to_is_judged(tree):
    first = line_of(tree / "src/Contrast/Engine.cls", "ClassMethod Module(")
    dataset = tree / "data/weather/DATASET.md"
    assert "data/weather/DATASET.md" in (tree / GUIDE).read_text(encoding="utf-8")
    text = dataset.read_text(encoding="utf-8")
    line = "\nThe method `Module` imports the engine: [its lines](../../src/Contrast/Engine.cls#L%d-L%d).\n"
    dataset.write_text(text + line % (first, first + 3), encoding="utf-8")
    code, out = check(tree)
    assert code == 0, out
    dataset.write_text(text + line % (first + 1, first + 3), encoding="utf-8")
    code, out = check(tree)
    assert code == 1, out
    assert "data/weather/DATASET.md:" in out, out
    assert "starts on line %d of src/Contrast/Engine.cls" % (first + 1) in out, out


def test_a_relative_link_named_in_its_sentence_is_judged(tree):
    first = line_of(tree / "src/Contrast/Engine.cls", "ClassMethod Module(")
    guide = tree / "docs/DEVELOPING.md"
    text = guide.read_text(encoding="utf-8")
    line = "\nThe method `Module` imports the engine: [its lines](../src/Contrast/Engine.cls#L%d-L%d).\n"
    guide.write_text(text + line % (first, first + 3), encoding="utf-8")
    code, out = check(tree)
    assert code == 0, out
    guide.write_text(text + line % (first + 1, first + 3), encoding="utf-8")
    code, out = check(tree)
    assert code == 1, out
    assert "starts on line %d of src/Contrast/Engine.cls" % (first + 1) in out, out
    assert "`Module` on line %d" % first in out, out
