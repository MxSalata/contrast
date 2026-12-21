"""check-sentences.py: the sentences the README owes, the profile's sentences, the route said three times, and the
preflight lines the guides quote.

The tree as committed passes, and skips the tour's titles while their file is not in the tree. With the tour's file
added, it passes without the skip. Each other test plants one fault.
"""

import json

from readme_helpers import TOUR, complete_tree, edit, fault_lines, line_of, run, tree  # noqa: F401 (tree and complete_tree are fixtures)

TITLES = "web/src/tour-titles.json"


def check(root, *args):
    return run("check-sentences.py", *args, cwd=root)


def fails_with(root, expected, *args):
    code, out = check(root, *args)
    assert code == 1, out
    assert expected in out, out


def write_tour(root, titles):
    (root / TITLES).write_text(json.dumps(titles), encoding="utf-8")


def test_the_tree_as_committed_passes_while_it_skips_the_tour(tree):
    code, out = check(tree)
    assert code == 0, out
    assert "skipped: web/src/tour-titles.json is not in the tree yet" in out, out
    assert fault_lines(out) == [], out


def test_the_completed_tree_passes(complete_tree):
    code, out = check(complete_tree)
    assert code == 0, out
    assert "skipped" not in out, out
    assert "web/src/tour-titles.json (7)" in out, out


def test_a_sentence_changed_by_one_word_fails(complete_tree):
    edit(complete_tree / "README.md", "use are not recorded.", "use are not kept.")
    fails_with(complete_tree, "does not say \"Contrast releases whole orders only. Packing completion and stock use are not "
                              "recorded.\"")


def test_a_sentence_split_over_lines_still_counts(complete_tree):
    edit(complete_tree / "README.md", "Packing completion and stock use", "Packing completion\nand stock use")
    code, out = check(complete_tree)
    assert code == 0, out


def test_a_flipped_switch_needs_its_sentence(complete_tree):
    profiles = complete_tree / "scripts/checks/lib/profiles.tsv"
    profiles.write_text(profiles.read_text(encoding="utf-8") + "submission\tCONTRAST_VISITOR_ISSUES=simulated\n",
                        encoding="utf-8")
    fails_with(complete_tree, "the profile flips CONTRAST_VISITOR_ISSUES=simulated", "--profile", "submission")
    code, out = check(complete_tree)
    assert code == 0, out
    readme = complete_tree / "README.md"
    readme.write_text(readme.read_text(encoding="utf-8") + "\nOn the public demo, visitors' decisions are simulated; "
                      "the product's own issue loop runs in the shared read-only view.\n", encoding="utf-8")
    code, out = check(complete_tree, "--profile", "submission")
    assert code == 0, out


def test_an_unknown_profile_is_a_usage_error(complete_tree):
    code, out = check(complete_tree, "--profile", "nowhere")
    assert code == 2 and "no profile named nowhere" in out, out


def test_a_readme_step_title_that_differs_fails(complete_tree):
    readme = line_of(complete_tree, "README.md", "| 3 | The shortage and its options |")
    judges = line_of(complete_tree, "docs/JUDGES.md", "| 3. The shortage and its options |")
    edit(complete_tree / "README.md", "| 3 | The shortage and its options |", "| 3 | The shortage and what to do |")
    fails_with(complete_tree, "step 3: README.md:%d \"The shortage and what to do\" and docs/JUDGES.md:%d \"The shortage and its options\" differ"
               % (readme, judges))


def test_a_judges_step_without_its_opening_fails(complete_tree):
    edit(complete_tree / "docs/JUDGES-STEPS.md", "**Do this:** press **Release these 94 orders**. **Look for:**",
         "Press **Release these 94 orders**. Then look for:")
    fails_with(complete_tree, "step \"Release these 94 orders\" does not open with **Do this:** and **Look for:**")


def test_a_judges_step_title_that_differs_fails(complete_tree):
    edit(complete_tree / "docs/JUDGES-STEPS.md", "### 4. Choose Ask the dock, then Decide", "### 4. Ask the dock")
    fails_with(complete_tree, "step 4: README.md")
    fails_with(complete_tree, "\"Choose Ask the dock, then Decide\" and docs/JUDGES-STEPS.md:")


def test_a_title_in_the_judges_route_table_that_differs_fails(complete_tree):
    line = line_of(complete_tree, "docs/JUDGES.md", "| 4. Choose Ask the dock, then Decide |")
    edit(complete_tree / "docs/JUDGES.md", "| 4. Choose Ask the dock, then Decide |", "| 4. Ask the dock |")
    fails_with(complete_tree, "step 4: docs/JUDGES.md:%d reads \"Ask the dock\", not \"Choose Ask the dock, then Decide\"" % line)


def test_a_tour_title_that_differs_fails(complete_tree):
    write_tour(complete_tree, TOUR[:5] + ["Release those 94 orders"] + TOUR[6:])
    readme = line_of(complete_tree, "README.md", "| 6 | **Release these 94 orders** |")
    fails_with(complete_tree, "step 6: README.md:%d \"Release these 94 orders\" and web/src/tour-titles.json:6 "
                              "\"Release those 94 orders\" differ" % readme)


def test_the_tours_first_step_is_the_routes(complete_tree):
    code, out = check(complete_tree)
    assert code == 0, out
    write_tour(complete_tree, ["The board, today"] + TOUR[1:])
    fails_with(complete_tree, "step 1: web/src/tour-titles.json:1 reads \"The board, today\", not \"The board\"")


def test_the_count_is_set_aside_but_never_typed_into_the_tour(complete_tree):
    edit(complete_tree / "README.md", "Review today's release (94 orders)", "Review today's release (95 orders)")
    code, out = check(complete_tree)
    assert code == 0, out
    write_tour(complete_tree, TOUR[:4] + ["Review today's release (94 orders)"] + TOUR[5:])
    fails_with(complete_tree, "title 5, \"Review today's release (94 orders)\", carries a count")


def test_a_route_of_six_steps_fails(complete_tree):
    write_tour(complete_tree, TOUR[:6])
    fails_with(complete_tree, "web/src/tour-titles.json: the route has 6 steps, not 7")


def test_a_tour_file_that_is_not_a_list_fails(complete_tree):
    (complete_tree / TITLES).write_text('{"titles": []}', encoding="utf-8")
    fails_with(complete_tree, "web/src/tour-titles.json: not a list of strings")


def test_a_quoted_preflight_line_that_differs_fails(complete_tree):
    line = line_of(complete_tree, "docs/INSTALL.md", "`Docker is not running: ...`")
    edit(complete_tree / "docs/INSTALL.md", "`Docker is not running: ...`", "`Docker is not started: ...`")
    fails_with(complete_tree, "docs/INSTALL.md:%d: quotes \"Docker is not started: ...\", which is no line "
                              "scripts/preflight.sh prints" % line)


def test_a_changed_amount_in_a_quoted_line_fails(complete_tree):
    edit(complete_tree / "docs/INSTALL.md", "is too old: install v2.24 or later`", "is too old: install v2.20 or later`")
    fails_with(complete_tree, "is too old: install v2.20 or later")


def test_a_line_the_guide_does_not_list_fails(complete_tree):
    edit(complete_tree / "scripts/preflight.sh", 'echo "preflight passed:',
         'echo "preflight: disk is low"\necho "preflight passed:')
    fails_with(complete_tree, "prints \"preflight: disk is low\", which docs/INSTALL.md does not list")


def test_a_changed_line_in_the_script_fails_both_ways(complete_tree):
    edit(complete_tree / "scripts/preflight.sh", "Docker is not running: start Docker Desktop",
         "Docker does not answer: start Docker Desktop")
    code, out = check(complete_tree)
    assert code == 1, out
    assert "quotes \"Docker is not running: ...\"" in out, out
    assert "prints \"preflight: Docker does not answer: start Docker Desktop" in out, out


def test_a_preflight_line_quoted_in_the_readme_is_held_too(complete_tree):
    edit(complete_tree / "README.md", "## Limits\n",
         "## Limits\n\n- It may print `preflight: Docker is not runing: start it`.\n")
    fails_with(complete_tree, "quotes \"preflight: Docker is not runing: start it\"")


def test_both_lists_changed_alike_fail_while_the_tour_is_missing(tree):
    readme = line_of(tree, "README.md", "| 3 | The shortage and its options |")
    judges = line_of(tree, "docs/JUDGES-STEPS.md", "### 3. The shortage and its options")
    edit(tree / "README.md", "| 3 | The shortage and its options |", "| 3 | A shortage and its options |")
    edit(tree / "docs" / "JUDGES-STEPS.md", "### 3. The shortage and its options", "### 3. A shortage and its options")
    code, out = check(tree)
    assert code == 1, out
    assert "step 3: README.md:%d reads \"A shortage and its options\", not \"The shortage and its options\"" % readme in out, out
    assert "step 3: docs/JUDGES-STEPS.md:%d reads \"A shortage and its options\", not \"The shortage and its options\"" % judges in out, out


def test_the_first_step_is_held_to_its_fixed_title(complete_tree):
    edit(complete_tree / "README.md", "| 1 | The board |", "| 1 | Visit the board |")
    edit(complete_tree / "docs" / "JUDGES-STEPS.md", "### 1. The board", "### 1. Visit the board")
    fails_with(complete_tree, "step 1: README.md:")
    fails_with(complete_tree, "not \"The board\"")


def test_step_one_is_held_to_its_exact_words_in_both_files(complete_tree):
    readme, judges = complete_tree / "README.md", complete_tree / "docs" / "JUDGES-STEPS.md"
    plants = (("| 1 | The board |", "| 1 | The board (2 minutes) |",
               "### 1. The board\n", "### 1. The board (2 minutes)\n", "The board (2 minutes)"),
              ("| 1 | The board |", "| 1 | A board |",
               "### 1. The board\n", "### 1. A board\n", "A board"))
    readme_line = line_of(complete_tree, "README.md", "| 1 | The board |")
    judges_line = line_of(complete_tree, "docs/JUDGES-STEPS.md", "### 1. The board")
    for readme_old, readme_new, judges_old, judges_new, said in plants:
        edit(readme, readme_old, readme_new)
        edit(judges, judges_old, judges_new)
        code, out = check(complete_tree)
        assert code == 1, out
        assert "step 1: README.md:%d reads \"%s\", not \"The board\"" % (readme_line, said) in out, out
        assert "step 1: docs/JUDGES-STEPS.md:%d reads \"%s\", not \"The board\"" % (judges_line, said) in out, out
        edit(readme, readme_new, readme_old)
        edit(judges, judges_new, judges_old)
    code, out = check(complete_tree)
    assert code == 0, out


def test_a_missing_tour_file_fails_when_it_is_required(complete_tree):
    (complete_tree / TITLES).unlink()
    code, out = check(complete_tree)
    assert code == 0, out
    fails_with(complete_tree, "web/src/tour-titles.json: not in the tree", "--require-tour")


def test_a_tour_changed_with_both_lists_still_fails(complete_tree):
    edit(complete_tree / "README.md", "Choose **Ask the dock**, then **Decide**", "**Ask the dock**")
    edit(complete_tree / "docs" / "JUDGES-STEPS.md", "### 4. Choose Ask the dock, then Decide", "### 4. Ask the dock")
    edit(complete_tree / "docs" / "JUDGES.md", "| 4. Choose Ask the dock, then Decide |", "| 4. Ask the dock |")
    write_tour(complete_tree, [t.replace("Choose Ask the dock, then Decide", "Ask the dock") for t in TOUR])
    fails_with(complete_tree, "step 4: web/src/tour-titles.json:4 reads \"Ask the dock\", not \"Choose Ask the dock, then Decide\"")


def test_a_sentence_of_a_switch_the_profile_does_not_flip_fails(complete_tree):
    readme = complete_tree / "README.md"
    sentence = "The damp-spell issue is raised by our code through the issue API."
    readme.write_text(readme.read_text(encoding="utf-8") + "\n" + sentence + "\n", encoding="utf-8")
    fails_with(complete_tree, "README.md: says \"%s\", but the profile does not flip CONTRAST_HUMIDITY_ROUTE=api"
               % sentence)


def test_the_rest_of_a_line_quoted_by_its_start_is_held_to_what_it_means(complete_tree):
    edit(complete_tree / "scripts" / "preflight.sh", "start Docker Desktop or the Docker service, then run this again",
         "reboot, then run this again")
    line = line_of(complete_tree, "docs/INSTALL.md", "`Docker is not running: ...`")
    fails_with(complete_tree, "docs/INSTALL.md:%d: says the line \"Docker is not running: ...\" means \"Start Docker "
               "Desktop or the Docker service; in WSL, with Docker Desktop running, switch on its WSL integration for "
               "this distribution (Settings, Resources, WSL integration)\", but scripts/preflight.sh's line does not "
               "say: start, service" % line)


def test_what_a_line_means_is_held_to_the_script(complete_tree):
    edit(complete_tree / "docs" / "INSTALL.md", "| Install Docker Desktop or Docker Engine |",
         "| Install Podman |")
    fails_with(complete_tree, "means \"Install Podman\", but scripts/preflight.sh's line does not say: podman")
