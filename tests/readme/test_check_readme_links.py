"""check-readme-links.py: full addresses in the README, anchors that are headings, pictures and files in the tree,
and the badge's workflow.

The tree as committed fails only on what is still open: the demo's and the video's addresses, and the pictures that
move from the README to the architecture page and the judges' guide. Each other test plants one fault.
"""

from readme_helpers import line_of, complete_tree, edit, fault_lines, run, tree  # noqa: F401 (tree and complete_tree are fixtures)

ARGS = ("README.md", "--also", "docs/JUDGES.md", "docs/JUDGES-STEPS.md", "docs/INSTALL.md", "docs/ARCHITECTURE.md", "docs/DEVELOPING.md",
        "--repo", "MxSalata/contrast", "--tree", ".")
GH = "https://github.com/MxSalata/contrast"
RAW = "https://raw.githubusercontent.com/MxSalata/contrast/main"


def check(root):
    return run("check-readme-links.py", *ARGS, cwd=root)


def fails_with(root, expected):
    code, out = check(root)
    assert code == 1, out
    assert expected in out, out


def test_the_tree_as_committed_passes(tree):
    code, out = check(tree)
    assert code == 0, out


def test_the_completed_tree_passes(complete_tree):
    code, out = check(complete_tree)
    assert code == 0, out


def test_a_relative_link_in_the_readme_fails(complete_tree):
    line = line_of(complete_tree, "README.md", "(%s/blob/main/docs/JUDGES.md)" % GH)
    edit(complete_tree / "README.md", "(%s/blob/main/docs/JUDGES.md)" % GH, "(docs/JUDGES.md)")
    fails_with(complete_tree, "README.md:%d: docs/JUDGES.md is not a full address" % line)


def test_a_bare_anchor_in_the_readme_fails(complete_tree):
    edit(complete_tree / "README.md", "(%s/blob/main/docs/JUDGES.md)" % GH, "(#for-judges-five-minutes)")
    fails_with(complete_tree, "#for-judges-five-minutes is not a full address")


def test_a_relative_picture_in_the_readme_fails(complete_tree):
    edit(complete_tree / "README.md", 'src="%s/docs/images/two-shipments-light.png#gh-light-mode-only"' % RAW,
         'src="docs/images/two-shipments-light.png#gh-light-mode-only"')
    fails_with(complete_tree, "docs/images/two-shipments-light.png#gh-light-mode-only is not a full address")


def test_a_picture_by_its_blob_address_fails(complete_tree):
    edit(complete_tree / "README.md", 'src="%s/docs/images/board-dark.png#gh-dark-mode-only"' % RAW,
         'src="%s/blob/main/docs/images/board-dark.png#gh-dark-mode-only"' % GH)
    fails_with(complete_tree, "is not a raw.githubusercontent.com address")


LIGHT = '%s/docs/images/two-shipments-light.png#gh-light-mode-only' % RAW
DARK = '%s/docs/images/two-shipments-dark.png#gh-dark-mode-only' % RAW


def summary(out):
    return next(line for line in out.splitlines() if line.startswith("checked "))


def test_each_themed_picture_of_the_readme_is_a_light_and_dark_pair(tree):
    """Five pictures have a light and a dark version: the mark, the two shipments, the moving picture, the board and
    the architecture. Each is a light img and, right beside it, its dark twin with hidden; no picture element is left."""
    text = (tree / "README.md").read_text(encoding="utf-8")
    assert "prefers-color-scheme" not in text and "<picture" not in text
    for name in ("contrast-mark", "two-shipments", "see-the-shortage", "board", "architecture"):
        extension = "gif" if name == "see-the-shortage" else "png"
        light = '<img src="%s/docs/images/%s-light.%s#gh-light-mode-only"' % (RAW, name, extension)
        dark = '<img src="%s/docs/images/%s-dark.%s#gh-dark-mode-only" hidden ' % (RAW, name, extension)
        assert text.count(light) == 1 and text.count(dark) == 1, name
        assert text.index(light) < text.index(dark), name


def test_a_pair_counts_as_one_picture(complete_tree):
    code, out = check(complete_tree)
    assert code == 0, out
    before = int(summary(out).split(" links and ")[1].split(" pictures")[0])
    readme = complete_tree / "README.md"
    kept = "\n".join(line for line in readme.read_text(encoding="utf-8").splitlines() if DARK not in line)
    readme.write_text(kept + "\n", encoding="utf-8")
    code, out = check(complete_tree)
    assert "has no dark twin" in out, out
    after = int(summary(out).split(" links and ")[1].split(" pictures")[0])
    assert after == before, (before, after)


def test_a_dark_twin_without_hidden_fails(complete_tree):
    line = line_of(complete_tree, "README.md", DARK)
    edit(complete_tree / "README.md", '"%s" hidden ' % DARK, '"%s" ' % DARK)
    fails_with(complete_tree, "README.md:%d: the dark picture %s does not carry the bare attribute hidden" % (line, DARK))


def test_a_dark_twin_with_a_valued_hidden_fails(complete_tree):
    edit(complete_tree / "README.md", '"%s" hidden ' % DARK, '"%s" hidden="false" ' % DARK)
    fails_with(complete_tree, "the dark picture %s does not carry the bare attribute hidden" % DARK)


def test_a_light_address_without_its_ending_fails(complete_tree):
    line = line_of(complete_tree, "README.md", LIGHT)
    bare = LIGHT.split("#")[0]
    edit(complete_tree / "README.md", '"%s"' % LIGHT, '"%s"' % bare)
    fails_with(complete_tree, "README.md:%d: the light picture %s does not end #gh-light-mode-only" % (line, bare))


def test_a_dark_address_without_its_ending_fails(complete_tree):
    line = line_of(complete_tree, "README.md", DARK)
    bare = DARK.split("#")[0]
    edit(complete_tree / "README.md", '"%s"' % DARK, '"%s"' % bare)
    fails_with(complete_tree, "README.md:%d: the dark picture %s does not end #gh-dark-mode-only" % (line, bare))


def test_a_light_picture_without_its_dark_twin_fails(complete_tree):
    readme = complete_tree / "README.md"
    kept = "\n".join(line for line in readme.read_text(encoding="utf-8").splitlines() if DARK not in line)
    readme.write_text(kept + "\n", encoding="utf-8")
    fails_with(complete_tree, "the light picture %s has no dark twin" % LIGHT)


def test_a_dark_twin_away_from_its_light_picture_fails(complete_tree):
    edit(complete_tree / "README.md", '\n  <img src="%s" hidden' % DARK, '\n\n  <img src="%s" hidden' % DARK)
    fails_with(complete_tree, "the dark picture %s has no light twin right before it" % DARK)


def test_twins_of_another_width_fail(complete_tree):
    gif = '%s/docs/images/see-the-shortage-dark.gif#gh-dark-mode-only" hidden width="896"' % RAW
    edit(complete_tree / "README.md", gif, gif.replace('"896"', '"640"'))
    fails_with(complete_tree, "has another width than the light one")


def test_a_picture_that_follows_the_device_colour_scheme_fails(complete_tree):
    edit(complete_tree / "README.md", '<p>\n  <img src="%s"' % LIGHT,
         '<picture>\n  <source media="(prefers-color-scheme: dark)" srcset="%s">\n  <img src="%s"'
         % (DARK.split("#")[0], LIGHT))
    fails_with(complete_tree, "a picture's dark version follows the device's colour scheme")


def test_an_anchor_that_is_no_heading_fails(complete_tree):
    edit(complete_tree / "README.md", "(%s/blob/main/docs/JUDGES.md)" % GH, "(%s#the-five-contest-tasks)" % GH)
    fails_with(complete_tree, "#the-five-contest-tasks matches no heading of README.md")


def test_a_renamed_heading_breaks_its_links(complete_tree):
    edit(complete_tree / "README.md", "## The four contest tasks\n", "## Contest tasks\n")
    fails_with(complete_tree, "#the-four-contest-tasks matches no heading of README.md")


def test_an_anchor_into_a_guide_that_is_no_heading_fails(complete_tree):
    edit(complete_tree / "docs/INSTALL.md", "## If it does not start\n", "## When it does not start\n")
    fails_with(complete_tree, "#if-it-does-not-start matches no heading of docs/INSTALL.md")


def test_a_link_to_a_file_not_in_the_tree_fails(complete_tree):
    (complete_tree / "docs/SETTINGS.md").unlink()
    fails_with(complete_tree, "docs/SETTINGS.md is not in the working tree")


def test_a_missing_picture_fails(complete_tree):
    (complete_tree / "docs/images/two-shipments-dark.png").unlink()
    line = line_of(complete_tree, "README.md", "docs/images/two-shipments-dark.png")
    fails_with(complete_tree, "README.md:%d: docs/images/two-shipments-dark.png is not in the working tree" % line)


def test_a_placeholder_target_fails(complete_tree):
    line = line_of(complete_tree, "docs/JUDGES.md", "such as `/contrast/` for the board;")
    edit(complete_tree / "docs/JUDGES.md", "such as `/contrast/` for the board;", "such as [the board](<VIDEO_URL>);")
    fails_with(complete_tree, "docs/JUDGES.md:%d: placeholder target <VIDEO_URL>" % line)


def test_a_relative_link_in_a_guide_is_checked(complete_tree):
    judges = complete_tree / "docs/JUDGES.md"
    judges.write_text(judges.read_text(encoding="utf-8") + "\n[settings](SETTINGS.md#nothing-here)\n", encoding="utf-8")
    fails_with(complete_tree, "#nothing-here matches no heading of docs/SETTINGS.md")


BADGE = ('<a href="%s/actions/workflows/instance.yml"><img src="%s/actions/workflows/instance.yml/badge.svg?branch=main" '
         'alt="Install and checks" /></a>' % (GH, GH))


def with_badge(root):
    readme = root / "README.md"
    readme.write_text(readme.read_text(encoding="utf-8") + "\n" + BADGE + "\n", encoding="utf-8")
    return len(readme.read_text(encoding="utf-8").splitlines())


def test_a_badge_whose_workflow_is_missing_fails(complete_tree):
    line = with_badge(complete_tree)
    (complete_tree / ".github/workflows/instance.yml").unlink()
    fails_with(complete_tree, "README.md:%d: .github/workflows/instance.yml is not in the working tree" % line)


def test_a_badge_that_does_not_read_as_its_workflow_fails(complete_tree):
    with_badge(complete_tree)
    (complete_tree / ".github/workflows/instance.yml").write_text("name: Instance\non: push\n", encoding="utf-8")
    fails_with(complete_tree, "the badge of instance.yml reads \"Install and checks\", but the workflow is named "
                              "\"Instance\"")


def test_links_in_comments_and_code_are_left_out(complete_tree):
    readme = complete_tree / "README.md"
    readme.write_text(readme.read_text(encoding="utf-8") + "\n`[x](nowhere.md)`\n\n```text\n[y](nowhere.md)\n```\n",
                      encoding="utf-8")
    code, out = check(complete_tree)
    assert code == 0, out


def test_empty_files_fail(complete_tree):
    for rel in ("README.md", "docs/JUDGES.md", "docs/JUDGES-STEPS.md", "docs/INSTALL.md"):
        (complete_tree / rel).write_text("", encoding="utf-8")
    code, out = check(complete_tree)
    assert code == 1, out
    for rel in ("README.md", "docs/JUDGES.md", "docs/JUDGES-STEPS.md", "docs/INSTALL.md"):
        assert "%s: no link and no picture found" % rel in out, out


def test_a_guide_cut_to_its_title_fails(complete_tree):
    (complete_tree / "docs" / "INSTALL.md").write_text("# Install\n", encoding="utf-8")
    fails_with(complete_tree, "docs/INSTALL.md: no link and no picture found")


def test_a_picture_the_readme_no_longer_shows_fails(complete_tree):
    readme = complete_tree / "README.md"
    text = readme.read_text(encoding="utf-8")
    kept = "\n".join(line for line in text.splitlines() if "board-" not in line)
    readme.write_text(kept + "\n", encoding="utf-8")
    code, out = check(complete_tree)
    assert code == 1, out
    assert "docs/images/board-dark.png: no file checked shows or links to this picture" in out, out



def test_a_named_anchor_of_the_readme_is_a_target(complete_tree):
    readme = complete_tree / "README.md"
    readme.write_text(readme.read_text(encoding="utf-8")
                      + '\n<a name="a-named-place"></a>**A named place.** Some words.\n', encoding="utf-8")
    install = complete_tree / "docs" / "INSTALL.md"
    install.write_text(install.read_text(encoding="utf-8") + "\n[The place](%s#a-named-place)\n" % GH, encoding="utf-8")
    code, out = check(complete_tree)
    assert "a-named-place" not in out, out
    edit(readme, '<a name="a-named-place"></a>', "")
    fails_with(complete_tree, "#a-named-place matches no heading of README.md")
