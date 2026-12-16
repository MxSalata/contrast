"""check-tokens.py: no visible token in angle brackets and capitals, and no hidden comment, in the README, the two
guides, the architecture page and the development guide.

The tree contains no tokens and no hidden comment but the README's two markers; it passes. Each other test plants one.
"""

import re

from readme_helpers import line_of, ROOT, complete_tree, edit, fault_lines, run, tree  # noqa: F401 (tree and complete_tree are fixtures)

FILES = ("README.md", "docs/JUDGES.md", "docs/JUDGES-STEPS.md", "docs/INSTALL.md", "docs/ARCHITECTURE.md", "docs/DEVELOPING.md")


def check(root, *args):
    return run("check-tokens.py", *args, cwd=root)


def test_the_tree_as_committed_names_every_token_with_its_line(tree):
    code, out = check(tree)
    assert code == 0, out
    expected = []
    for rel in FILES:
        for number, line in enumerate((ROOT / rel).read_text(encoding="utf-8").splitlines(), 1):
            if "<!--" not in line:
                expected += ["%s:%d: token %s" % (rel, number, t) for t in re.findall(r"<[A-Z][A-Z0-9_]+>", line)]
    tokens = [f for f in fault_lines(out) if ": token " in f]
    assert expected == tokens == [], out
    others = [f for f in fault_lines(out) if ": token " not in f]
    assert others == [], out
    assert out.strip() == "checked 6 files: ok", out


def test_the_completed_tree_passes(complete_tree):
    code, out = check(complete_tree)
    assert code == 0, out
    assert out.strip() == "checked 6 files: ok", out


def test_a_token_in_a_guide_fails(complete_tree):
    edit(complete_tree / "docs/INSTALL.md", "## If it does not start\n", "## If it does not start\n\n<MORE_LINES>\n")
    code, out = check(complete_tree)
    assert code == 1, out
    line = line_of(complete_tree, "docs/INSTALL.md", "## If it does not start", after=2)
    assert "docs/INSTALL.md:%d: token <MORE_LINES>" % line in out, out


def test_a_token_inside_a_link_target_fails(complete_tree):
    line = line_of(complete_tree, "README.md", "(%sJUDGES.md) ·" % "https://github.com/MxSalata/contrast/blob/main/docs/")
    edit(complete_tree / "README.md", "(%sJUDGES.md) ·" % "https://github.com/MxSalata/contrast/blob/main/docs/", "(<JUDGES_URL>) ·")
    code, out = check(complete_tree)
    assert code == 1 and "README.md:%d: token <JUDGES_URL>" % line in out, out


def test_a_hidden_comment_fails(complete_tree):
    line = line_of(complete_tree, "README.md", '<a name="run-it-yourself"></a>')
    edit(complete_tree / "README.md", '<a name="run-it-yourself"></a>',
         '<!-- to fill: the download size -->\n\n<a name="run-it-yourself"></a>')
    code, out = check(complete_tree)
    assert code == 1, out
    assert "README.md:%d: hidden comment <!-- to fill: the download size -->" % line in out, out


def test_a_marker_outside_the_readme_fails(complete_tree):
    line = line_of(complete_tree, "docs/JUDGES.md", "## The route in seven steps")
    edit(complete_tree / "docs/JUDGES.md", "## The route in seven steps\n",
         "<!-- readme:fold -->\n\n## The route in seven steps\n")
    code, out = check(complete_tree)
    assert code == 1 and "docs/JUDGES.md:%d: hidden comment <!-- readme:fold -->" % line in out, out


def test_a_hidden_comment_in_the_route_step_by_step_fails(complete_tree):
    line = line_of(complete_tree, "docs/JUDGES-STEPS.md", "## Step by step")
    edit(complete_tree / "docs/JUDGES-STEPS.md", "## Step by step\n", "<!-- to fill -->\n\n## Step by step\n")
    code, out = check(complete_tree)
    assert code == 1 and "docs/JUDGES-STEPS.md:%d: hidden comment <!-- to fill -->" % line in out, out


def test_lower_case_words_in_brackets_are_not_tokens(complete_tree):
    edit(complete_tree / "docs/INSTALL.md", "## If it does not start\n",
         "## If it does not start\n\nOpen `http://<host>:<port>/`, then <http://localhost:8080/contrast/>.\n")
    code, out = check(complete_tree)
    assert code == 0, out


def test_a_file_that_cannot_be_read_is_a_usage_error(complete_tree):
    code, out = check(complete_tree, "docs/NOTHING.md")
    assert code == 2 and "cannot read docs/NOTHING.md" in out, out
