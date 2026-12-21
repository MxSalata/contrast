"""check-docs.py: the README's size and first screen, its two markers, and the judges' route of seven rows.

The tree as committed passes, and so does the tree with what is open filled in. Each other test plants one fault and
shows the check names it.
"""

from readme_helpers import complete_tree, edit, fault_lines, run, tree  # noqa: F401 (tree and complete_tree are fixtures)

ARGS = ("--root", "docs", "--readme", "README.md", "--repo", "MxSalata/contrast", "--no-modules")
END = "<!-- readme:first-screen-end -->"
FOLD = "<!-- readme:fold -->"


def check(root):
    return run("check-docs.py", *ARGS, cwd=root)


def fails_with(root, expected):
    code, out = check(root)
    assert code == 1, out
    assert expected in out, out


def test_the_tree_as_committed_passes(tree):
    code, out = check(tree)
    assert code == 0, out
    assert out.strip().endswith(": ok"), out


def test_the_completed_tree_passes(complete_tree):
    code, out = check(complete_tree)
    assert code == 0, out
    assert out.strip().endswith(": ok"), out


def test_a_missing_fold_marker_fails(complete_tree):
    edit(complete_tree / "README.md", FOLD + "\n", "\n")
    fails_with(complete_tree, "the marker <!-- readme:fold --> is on 0 lines of its own, not one")


def test_a_marker_twice_fails(complete_tree):
    edit(complete_tree / "README.md", END + "\n", END + "\n\n" + END + "\n")
    fails_with(complete_tree, "the marker <!-- readme:first-screen-end --> is on 2 lines of its own, not one")


def test_a_marker_sharing_a_line_fails(complete_tree):
    edit(complete_tree / "README.md", FOLD + "\n", "Some text " + FOLD + "\n")
    fails_with(complete_tree, "shares its line with other text")


def test_the_first_screen_ending_after_the_fold_fails(complete_tree):
    readme = complete_tree / "README.md"
    text = readme.read_text(encoding="utf-8")
    text = text.replace(END, "@END@").replace(FOLD, END).replace("@END@", FOLD)
    readme.write_text(text, encoding="utf-8")
    fails_with(complete_tree, "the first screen ends after the fold")


def test_a_route_of_six_rows_fails(complete_tree):
    readme = complete_tree / "README.md"
    lines = readme.read_text(encoding="utf-8").splitlines(True)
    readme.write_text("".join(l for l in lines if not l.startswith("| 7 |")), encoding="utf-8")
    fails_with(complete_tree, "the judges' route has rows numbered 1, 2, 3, 4, 5, 6, not 1 to 7 in order")


def test_rows_out_of_order_fail(complete_tree):
    edit(complete_tree / "README.md", "| 4 |", "| 5 |")
    fails_with(complete_tree, "rows numbered 1, 2, 3, 5, 5, 6")


def test_a_row_with_nothing_to_see_fails(complete_tree):
    readme = complete_tree / "README.md"
    lines = readme.read_text(encoding="utf-8").splitlines(True)
    lines = ["| 3 | **See the shortage** | |\n" if l.startswith("| 3 |") else l for l in lines]
    readme.write_text("".join(lines), encoding="utf-8")
    fails_with(complete_tree, "a row of the judges' route needs a step, what to click and what you will see")


def test_a_changed_start_line_fails(complete_tree):
    edit(complete_tree / "README.md", "docker compose up -d --wait\n# once", "docker compose up -d\n# once")
    fails_with(complete_tree, "the start block holds")


def test_a_fourth_start_line_fails(complete_tree):
    edit(complete_tree / "README.md", "cd contrast\n", "cd contrast\ncp .env.example .env\n")
    fails_with(complete_tree, "not the three lines git clone https://github.com/MxSalata/contrast.git / cd contrast")


def test_a_comment_line_after_the_three_start_lines_passes(complete_tree):
    edit(complete_tree / "README.md", "# once it ends on Healthy lines, open http://localhost:8080/contrast/\n", "# open\n# then\n")
    code, out = check(complete_tree)
    assert code == 0, out


def test_a_comment_line_before_the_three_start_lines_fails(complete_tree):
    edit(complete_tree / "README.md", "```shell\ngit clone", "```shell\n# first\ngit clone")
    fails_with(complete_tree, "the start block holds")


def test_a_comment_line_between_the_start_lines_fails(complete_tree):
    edit(complete_tree / "README.md", "cd contrast\n", "cd contrast\n# then\n")
    fails_with(complete_tree, "the start block holds")


def test_a_start_block_not_marked_shell_fails(complete_tree):
    edit(complete_tree / "README.md", "```shell\ngit clone", "```bash\ngit clone")
    fails_with(complete_tree, "the start block is marked bash, not shell")


def test_a_preflight_line_on_the_first_screen_fails(complete_tree):
    edit(complete_tree / "README.md", "No key or account.", "No key or account. Run `./scripts/preflight.sh` first.")
    fails_with(complete_tree, "./scripts/preflight.sh is on the first screen; it belongs to the install guide")


def test_the_preflight_bullet_without_its_words_fails(complete_tree):
    edit(complete_tree / "README.md", "`./scripts/preflight.sh`, which needs bash, ", "`./scripts/preflight.sh` ")
    fails_with(complete_tree, "./scripts/preflight.sh is on the first screen; it belongs to the install guide")


def test_what_a_start_needs_after_the_start_lines_fails(complete_tree):
    edit(complete_tree / "README.md", "Port 8080 taken?", "You need Git and Docker. Port 8080 taken?")
    fails_with(complete_tree, "what a start needs comes after the three start lines")


PLATFORM = ("Tested on x86-64; not yet run on a Mac ([supported platforms](https://github.com/MxSalata/contrast/blob/"
            "main/docs/INSTALL.md#supported-platforms)).")


def test_a_platform_below_the_line_after_the_address_fails(complete_tree):
    edit(complete_tree / "README.md", "Port 8080 taken?", "Not yet run on a Mac. Port 8080 taken?")
    fails_with(complete_tree, "the first screen names a platform (Mac) away from the line after the address")


def test_a_platform_above_the_start_lines_fails(complete_tree):
    edit(complete_tree / "README.md", '<a name="run-it-yourself"></a>',
         'Tested on arm64 under emulation.\n\n<a name="run-it-yourself"></a>')
    fails_with(complete_tree, "the first screen names a platform (arm64) away from the line after the address")


def test_a_platform_beside_what_a_start_needs_fails(complete_tree):
    edit(complete_tree / "README.md", " 2.24+; ", " 2.24+ (not yet run on a Mac); ")
    fails_with(complete_tree, "the first screen names a platform (Mac) away from the line after the address")


def test_no_word_of_what_a_start_needs_before_the_start_lines_fails(complete_tree):
    edit(complete_tree / "README.md", "**Run it yourself.** You need Git and Docker with Compose ", "**Run it yourself.** On Git and Docker with Compose ")
    fails_with(complete_tree, "the first screen does not say what a start needs (\"You need ...\") before the three start lines")


def test_the_line_after_the_address_without_its_platform_fails(complete_tree):
    edit(complete_tree / "README.md", PLATFORM, "")
    fails_with(complete_tree, "the line after the address does not say the platform a start was tested on")


def test_the_platform_without_its_link_fails(complete_tree):
    edit(complete_tree / "README.md", PLATFORM, "Tested on x86-64; not yet run on a Mac.")
    fails_with(complete_tree, "the line after the address does not say the platform a start was tested on")


def test_no_address_after_the_start_lines_fails(complete_tree):
    edit(complete_tree / "README.md", "Open <http://localhost:8080/contrast/> in a browser", "Open the board in a browser")
    fails_with(complete_tree, "the address to open, http://localhost:8080/contrast/, does not follow the start block")


def test_no_install_guide_after_the_start_lines_fails(complete_tree):
    edit(complete_tree / "README.md", "[the install guide](https://github.com/MxSalata/contrast/blob/main/docs/INSTALL.md#the-six-stages-of-the-first-start)",
         "the install guide")
    edit(complete_tree / "README.md", PLATFORM, "Tested on x86-64; not yet run on a Mac.")
    edit(complete_tree / "README.md", "[what changes](https://github.com/MxSalata/contrast/blob/main/docs/INSTALL.md#on-windows-on-docker-desktop-or-with-many-cpus)",
         "what changes")
    edit(complete_tree / "README.md", " ([remove everything](https://github.com/MxSalata/contrast/blob/main/docs/INSTALL.md#start-again-stop-update-remove))", "")
    edit(complete_tree / "README.md", " No python3? [Run it in a container](https://github.com/MxSalata/contrast/blob/main/docs/INSTALL.md#on-windows-on-docker-desktop-or-with-many-cpus).", "")
    fails_with(complete_tree, "no link to the install guide (docs/INSTALL.md) follows the start block")


def test_the_route_below_the_fold_fails(complete_tree):
    readme = complete_tree / "README.md"
    text = readme.read_text(encoding="utf-8")
    rows = [line for line in text.splitlines(True) if line.startswith("| ") or line.startswith("|---")]
    route = "".join(rows[:9])
    text = text.replace(route, "").replace(FOLD + "\n", FOLD + "\n\n" + route)
    readme.write_text(text, encoding="utf-8")
    fails_with(complete_tree, "no table of numbered steps (the judges' route) above the fold")


def test_a_first_screen_over_its_words_fails(complete_tree):
    edit(complete_tree / "README.md", END, ("More words here. " * 200) + "\n\n" + END)
    fails_with(complete_tree, "the first screen has")
    code, out = check(complete_tree)
    assert "over the budget of 750" in out, out


def test_a_readme_over_its_words_fails(complete_tree):
    edit(complete_tree / "README.md", "## Limits\n", "## Limits\n\n" + ("More words here. " * 200) + "\n")
    fails_with(complete_tree, "words in all, over the budget of 2750")


def test_a_whole_address_in_a_table_of_three_columns_fails(complete_tree):
    edit(complete_tree / "README.md", "`/contrast/api/v1/discovered/docs/` opens",
         "`http://localhost:8080/contrast/api/v1/discovered/docs/` opens")
    fails_with(complete_tree, "a table of 3 columns holds a piece of 54 characters without a space "
                              "(http://localhost:8080/contrast/api/v1/discovered/docs/), over the 40")


def test_a_table_of_proofs_out_of_the_organisers_form_fails(complete_tree):
    edit(complete_tree / "README.md", " | Proof | Added |", " | Proof | Where |")
    fails_with(complete_tree, "no one table of three columns headed ... | Proof | Added |, the organisers' form")


def test_a_row_of_proofs_without_its_plus_fails(complete_tree):
    edit(complete_tree / "README.md", "the report gives its steps to reproduce | + |\n| Build",
         "the report gives its steps to reproduce |  |\n| Build")
    fails_with(complete_tree, "a row of the organisers' table is not a title, a proof with its link and a +")


def test_a_missing_picture_fails(complete_tree):
    (complete_tree / "docs/images/board-light.png").unlink()
    fails_with(complete_tree, "image not in the working tree: https://raw.githubusercontent.com/MxSalata/contrast/main/"
                              "docs/images/board-light.png")


def test_a_dash_in_the_readme_fails(complete_tree):
    edit(complete_tree / "README.md", "Run it yourself", "Run it" + chr(0x2014) + "yourself")
    code, out = check(complete_tree)
    assert code == 1, out
    assert any(line.endswith(": em or en dash") and "README.md" in line for line in out.splitlines()), out


def test_a_dash_in_the_judges_guide_fails(complete_tree):
    edit(complete_tree / "docs" / "JUDGES.md", "Each step in full, with what to press", "Each step in full" + chr(0x2013) + "with what to press")
    code, out = check(complete_tree)
    assert code == 1, out
    assert any(line.endswith(": em or en dash") and "/JUDGES.md" in line for line in out.splitlines()), out


def test_a_dash_in_the_route_step_by_step_fails(complete_tree):
    edit(complete_tree / "docs" / "JUDGES-STEPS.md", "Each step starts with what to press", "Each step starts" + chr(0x2013) + "with what to press")
    code, out = check(complete_tree)
    assert code == 1, out
    assert any(line.endswith(": em or en dash") and "JUDGES-STEPS.md" in line for line in out.splitlines()), out
