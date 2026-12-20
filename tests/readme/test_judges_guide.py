"""The judges' guide's checks in the product's own pages: where each is made and when it holds.

A judge who finishes the route and then runs a query reads other figures than one who stops after step 6, so the table
of claims gives the figures of the finished route (after step 7, or at any step), one moment a row, and says that the
reserved units read 836 once the receipt's lot is one of the product's lots; the figures between two steps are in the route's table, in a fourth column
whose every check says from when it holds, and in a fold under the table of claims; each step's own checks are in full
as that step's sub-step in the route step by step, a file of its own; and the README sends its reader here instead of
keeping a second copy. The guide's own page holds the route's table and the table of claims first, each step of the
route and the lead of each contest task is short enough to read at once (six lines of the page's column), the pages of
the product are paths after "your address", said once at the top, and the sign-in a check needs stands beside it. Its
command for the reference test runs on a fresh clone as written: the data files are fetched before the test.
"""

import json
import re
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
GUIDE = (ROOT / "docs" / "JUDGES.md").read_text(encoding="utf-8")
STEPS = (ROOT / "docs" / "JUDGES-STEPS.md").read_text(encoding="utf-8")
README = (ROOT / "README.md").read_text(encoding="utf-8")
HEADING = "\n## Check it in the product's own pages\n"
SECTION = GUIDE[GUIDE.index(HEADING):GUIDE.index("\n## ", GUIDE.index(HEADING) + 1)]
STEPS_LINK = "https://github.com/MxSalata/contrast/blob/main/docs/JUDGES-STEPS.md"
WHEN = re.compile(r"^\*\*(?:From the first minute after a start[^*]*|After step [3-7][^*]*|At any step):\*\* ")


def rows():
    table = [line for line in SECTION.splitlines() if line.startswith("| ")]
    assert table[0].startswith("| Claim | Where to check it | What you will see, and when |"), table[0]
    return [[cell.strip() for cell in line.strip().strip("|").split(" | ")] for line in table[1:]]


def test_every_claim_says_when_it_holds():
    claims = rows()
    assert len(claims) >= 7, len(claims)
    for cells in claims:
        assert len(cells) == 3, cells
        assert WHEN.match(cells[2]), cells[2][:80]


def test_the_figures_that_change_with_step_7_are_given_beside_those_before_it():
    by_claim = {cells[0].replace("&nbsp;", " "): cells[2] for cells in rows()}
    for claim in ("The shortage is an issue that the product's own Business KPI raised",
                  "The decision waits as a task in the product's workflow",
                  "A release opens a packing task in the product's worklist",
                  "The release reserves stock on the product's own lots",
                  "A recorded receipt is a lot of the product"):
        assert "**After step 7:** " in by_claim[claim], claim
    reserved = by_claim["The release reserves stock on the product's own lots"]
    assert reserved.startswith("**After step 7:** `24` and `836.00`"), reserved[:80]
    assert "the receipt's lot is one of the product's lots now" in reserved and "the last release's 8 packs of candy canes" in reserved, reserved
    lot = by_claim["A recorded receipt is a lot of the product"]
    assert lot.startswith("**After step 7:** one row: the receipt's 117 packs, expiring 31 Dec 2028, 8 reserved."), lot[:80]
    assert "After Reset this workspace: no row" in lot, lot
    for cells in rows():
        assert cells[2].count("**") == 2 and cells[2].startswith(("**After step 7:** ", "**At any step:** ")), cells[2][:80]
    fold = SECTION[SECTION.index("<details>"):]
    assert "**The reserved stock. After step 6, before step 7:** `23` and `813.00`" in fold, fold[:200]


def test_the_checks_of_a_step_are_that_steps_own_sub_step():
    steps = re.split(r"\n### (?=[1-7]\. )", STEPS[STEPS.index("\n## Step by step\n"):])[1:]
    assert len(steps) == 7
    for number, opening in ((3, "**3a. In the product, before you decide (optional):** "), (4, "**4a. In the product (optional):** "),
                            (6, "**6a. In the product, before step 7 (optional):** "), (7, "**7a. In the product (optional):** ")):
        step = steps[number - 1]
        assert step.index("**Look for:**") < step.index(opening) < step.index("\n#### More about this step\n"), number
    for step in steps:
        assert step.count("\n#### More about this step\n") == 1, step[:40]


def route_rows():
    start = GUIDE.index("\n## The route in seven steps\n")
    table = [line for line in GUIDE[start:GUIDE.index("\n## ", start + 1)].splitlines() if line.startswith("| ")]
    assert table[0] == "| Step | Press | Look for | Check in the product's own pages |", table[0]
    return [[cell.strip() for cell in line.strip().strip("|").split(" | ")] for line in table[1:]]


def test_the_guides_page_is_the_routes_table_with_its_checks_then_the_table_of_claims():
    headings = re.findall(r"^## (.+)$", GUIDE, re.M)
    assert headings[:2] == ["The route in seven steps", "Check it in the product's own pages"], headings
    assert "<details><summary>More about this step</summary>" not in GUIDE and "\n### " not in GUIDE
    rows = route_rows()
    assert [row[0][:2] for row in rows] == ["%d." % n for n in range(1, 8)], rows
    for row in rows:
        assert len(row) == 4 and row[3], row
    assert "`contrast_sam`" in rows[2][3] and "Visual Trace" in rows[3][3]
    assert "`23` and `813.00`" in rows[5][3] and "`24` and `836.00`" in rows[6][3]
    assert "](" + STEPS_LINK + ")" in GUIDE[:GUIDE.index(HEADING)]
    assert STEPS.startswith("# Contrast: the judges' route, step by step\n")


def test_the_first_claim_says_what_a_reset_workspace_shows_instead():
    fold = SECTION[SECTION.index("<details>"):SECTION.index("</details>")]
    assert fold.startswith("<details>\n<summary>What the same checks show before step 7, and on a workspace made by Reset"), fold[:120]
    assert "**On a workspace made by Reset this workspace:** the new issues read `API` and `externalEvent`" in fold, fold
    assert fold.index("From the first minute after a start until step 7:**") < fold.index("**On a workspace made by")


# The pytest the checks' own image installs, as docs/facts.json holds it to that image.
PYTEST = json.loads((ROOT / "docs" / "facts.json").read_text(encoding="utf-8"))["facts"]["pytest_version"]["stated"]


def test_the_reference_test_is_given_with_the_line_that_fetches_its_data_first():
    """On a fresh clone the reference test stops at once: the contest's data files are not in the repository. The
    guide's block runs, as written, the line the tests' shared file names, then the test."""
    conftest = (ROOT / "python" / "tests" / "conftest.py").read_text(encoding="utf-8")
    fetch = re.search(r'^FETCH = "([^"]+)"$', conftest, re.M).group(1)
    at = GUIDE.index("**Complexity:**")
    block = re.search(r"```shell\n(.*?)\n\s*```", GUIDE[at:], re.S).group(1)
    venv = ["python3 -m venv .venv", ". .venv/bin/activate", "pip install pytest==" + PYTEST]
    assert [line.strip() for line in block.splitlines()] == [fetch, *venv, "pytest -q python/tests/test_reference.py"], block
    assert "with Python 3.12 or newer and no Docker" in GUIDE[at:at + 1200]


def test_the_guide_names_the_store_box_and_the_second_sign_in():
    assert "type Giftly into the Store box" in GUIDE
    assert "the pages under `/contrast/bi/` ask for the sign-in once more" in SECTION


def test_the_guide_gives_the_products_own_kpi_call_with_its_answer():
    call = 'curl -u SuperUser "http://localhost:8080/api/SC/scbi/v1/kpi/values/ContrastSupplierOnTimeCommitted"'
    pasted = ('curl -u "SuperUser:$(' + PASSWORD.replace("exec contrast", "exec -T contrast") + ')" '
              '"http://localhost:8080/api/SC/scbi/v1/kpi/values/ContrastSupplierOnTimeCommitted"')
    # The form to copy and paste reads the password itself, and comes first; the form that asks for it, second.
    assert pasted in SECTION and call in SECTION and SECTION.index(pasted) < SECTION.index(call)
    assert '`"value":60`, with `"rawValue":994` and `"baseValue":1667`' in SECTION


def test_the_readme_sends_its_reader_to_the_table_and_keeps_no_copy():
    assert "docs/JUDGES.md#check-it-in-the-products-own-pages" in README
    assert "| Claim |" not in README
    assert "SC_Data.Issue" not in README
    assert "Workbench" not in README and "Workbench" not in GUIDE


TECHNOLOGIES = "\n## The technologies used, with their proof in full\n"


def test_each_technology_ends_its_proof_with_a_full_stop_and_starts_its_check_on_a_line_of_its_own():
    start = GUIDE.index(TECHNOLOGIES)
    section = GUIDE[start + len(TECHNOLOGIES):GUIDE.index("\n## ", start + 1)]
    intro, *rows = section.strip().split("\n\n")
    assert rows[0].startswith("<details>\n<summary>") and rows[-1] == "</details>", (rows[0][:40], rows[-1][:40])
    rows = rows[1:-1]
    assert "**Check:**" not in intro and len(rows) >= 7, len(rows)
    for row in rows:
        lines = row.splitlines()
        assert len(lines) == 2, row[:80]
        proof, check = lines
        assert proof.startswith("**") and proof.endswith(".\\"), proof[-80:]
        assert "**Check:**" not in proof, proof[:80]
        assert check.startswith("**Check:** ") and check.count("**Check:**") == 1, check[:80]


LINE = 130  # characters of shown text in a line of the page's column at 1280 px wide
MOMENT = re.compile(r"^\*\*(?:From (?:a minute after the start|now on)|Until step [2-7]):\*\* ")


def shown(text):
    """The text as the page shows it: a link's words without its address, no emphasis marks, one space between words."""
    text = re.sub(r"\[([^\]]*)\]\([^)]*\)", r"\1", text)
    return re.sub(r"\s+", " ", re.sub(r"\*\*|`|&nbsp;", " ", text)).strip()


def test_each_step_and_each_tasks_lead_is_six_lines_at_most():
    for row in route_rows():
        assert len(shown(" ".join(row))) <= 6 * LINE, (row[0], len(shown(" ".join(row))))
    for number in range(1, 5):
        start = GUIDE.index("**Task %d, " % number)
        lead = GUIDE[start:GUIDE.index("\n<details>", start)]
        assert len(shown(lead)) <= 6 * LINE, (number, len(shown(lead)))


def test_every_check_of_the_route_says_from_when_it_holds():
    for row in route_rows():
        assert row[3].startswith("None: ") or MOMENT.match(row[3]), row[3][:80]


def test_your_address_is_said_once_at_the_top_and_no_page_is_a_link_to_port_8080():
    head = GUIDE[:GUIDE.index("\n## ")]
    assert "**Your address** is `http://localhost:8080/` on a default start, with your own port" in head, head
    assert GUIDE.count("**Your address**") == 1
    prose = re.sub(r"```.*?```", "", GUIDE, flags=re.S)
    assert "localhost:8080" not in prose.replace("`http://localhost:8080/` on a default start", ""), \
        re.findall(r".{40}localhost:8080.{40}", prose)


PASSWORD = "docker compose exec contrast cat /durable/contrast/admin-password.txt"


def test_the_sign_in_a_check_needs_stands_beside_it():
    assert "Sign in as `SuperUser`; `" + PASSWORD + "` prints the password" in route_rows()[2][3]
    assert "with the same sign-in" in route_rows()[3][3]
    assert "```shell\n" + PASSWORD + "\n```" in SECTION
    task4 = GUIDE[GUIDE.index("**Task 4, "):]
    assert "`contrast_viewer`" in task4[:task4.index("\n<details>")]
    assert "**Show the sign-in**" in task4[:task4.index("\n<details>")]


def test_the_guide_opens_on_the_demo_as_the_way_without_an_install():
    head = GUIDE[:GUIDE.index("\n## ")]
    assert head.index("**Without an install**, [the online demo](https://contrast.mxsalata.com/contrast/)") \
        < head.index("To install, use the three lines"), head[:300]
    assert "The checks in the product's own pages, and the IRIS BI dashboard, need your own start." in head


def test_the_guide_says_when_the_demos_board_names_its_recommended_action():
    """On the demo a new workspace's shortage is analysed as the workspace is made, so the board's first card reads
    "Checking." for a few seconds before it names the action step 1 of the route quotes."""
    head = GUIDE[:GUIDE.index("\n## ")]
    assert "Ask the dock about today's " in STEPS
    assert ("On the demo, your practice workspace's shortage is analysed in Supply Chain Orchestrator as it opens: the first"
            " card usually reads \"Checking.\" for a few seconds, then names the action.") in head


def test_every_route_of_contrasts_api_is_written_with_its_full_path():
    """A reader at a terminal types what the guide says: `/calendar` alone answers 404 at the gateway."""
    named = re.findall(r"`(?:GET|POST) (/[^`]*)`", GUIDE)
    kept = {"/fixture.json", "/parts/{partId}/next-lot"}  # the weather container's own route, and the page's own label
    assert named and all(path.startswith("/contrast/api/v1/") or path in kept for path in named), named
    assert "`/lots/next`" not in GUIDE


def test_the_board_address_says_curl_follows_a_redirect_and_names_the_route_with_the_headlines_counts():
    head = GUIDE[:GUIDE.index("\n## ")]
    assert "add `-L` to follow it" in head, head
    block = re.search(r"```shell\n(curl -s \"http://localhost:8080/contrast/api/v1/board[^\n]*)\n```", head)
    assert block and "['summary']['dueNow']" in block.group(1), head


def test_the_package_managers_test_is_given_as_a_line_to_run_with_what_its_last_lines_mean():
    more = GUIDE[GUIDE.index("\n## What else to look at\n"):]
    line = "echo 'zpm \"test contrast -only\"' | docker compose exec -T contrast iris session IRIS -U SC"
    assert "```shell\n  " + line + "\n  ```" in more
    assert "&lt;ENDOFFILE&gt; and &lt;ERRTRAP&gt;: the terminal session closing at the end of its input, not an error" in more
    developing = (ROOT / "docs" / "DEVELOPING.md").read_text(encoding="utf-8")
    assert line in developing
    assert "http://localhost:8080/csp/sys/%25UnitTest.Portal.Indices.cls?Index=1&$NAMESPACE=SC" in developing


def test_the_verified_table_holds_the_tests_that_hold_a_recorded_receipt_to_its_preview():
    row = next(line for line in GUIDE.splitlines() if line.startswith("| Recording a receipt makes the plan its preview showed |"))
    assert row.split(" | ")[1] == "Held by a test", row
    for path, method in (("tests/instance/cls/Contrast/Test/Receipts.cls", "TestRecord"),
                         ("tests/instance/cls/Contrast/Test/ReceiptCases.cls", "TestLateShipment")):
        assert "(https://github.com/MxSalata/contrast/blob/main/" + path + ") (`" + method + "`)" in row, row
        source = (ROOT / path).read_text(encoding="utf-8")
        body = source[source.index("Method " + method + "()"):]
        body = body[:body.index("\n}\n")]
        assert '$$$AssertEquals(..Canonical(answer.change), ..Canonical(preview.change), "the change is the preview\'s")' in body
        assert "Do ..AssertAfter(" in body, method


def test_every_picture_with_a_dark_version_is_a_light_and_dark_pair_in_the_guides_too():
    for name in ("docs/JUDGES.md", "docs/ARCHITECTURE.md"):
        text = (ROOT / name).read_text(encoding="utf-8")
        assert "<picture>" not in text and "prefers-color-scheme" not in text, name
        lights = re.findall(r'<img src="([^"]+)-light\.png#gh-light-mode-only"([^>]*)>\n  <img src="([^"]+)-dark\.png'
                            r'#gh-dark-mode-only" hidden([^>]*)>', text)
        assert lights and all(light == dark and a == b for light, a, dark, b in lights), name
        assert text.count("-dark.png") == len(lights), name


def test_the_package_rows_proof_in_full_names_the_install_by_name_and_what_the_check_prints_last():
    """The README's row for the package deployment has its proof and check in full here, as the other technologies do:
    the module file, the registry the package is published to, both routes, and the commands in the order they run."""
    assert any(line.startswith("| IPM Package Deployment |") for line in README.splitlines())
    start = GUIDE.index(TECHNOLOGIES)
    section = GUIDE[start:GUIDE.index("\n## ", start + 1)]
    found = [row for row in section.split("\n\n") if row.startswith("**IPM Package Deployment.** ")]
    assert len(found) == 1, found
    proof, check = found[0].splitlines()
    for said in ("[module.xml](https://github.com/MxSalata/contrast/blob/main/module.xml)",
                 "published to the community package registry, `pm.community.intersystems.com`, as `contrast`",
                 "[Install with IPM](https://github.com/MxSalata/contrast#install-with-ipm)",
                 "[the route](https://github.com/MxSalata/contrast/blob/main/docs/INSTALL.md#with-ipm-into-an-existing-instance)"):
        assert said in proof, said
    order = ['`zpm "search contrast"`', '`zpm "install contrast -Dload=1"`', "`do ##class(Contrast.Setup).Verify()`",
             "`Contrast is installed and ready`", '`zpm "test contrast -only"`']
    places = [check.index(said) for said in order]
    assert places == sorted(places), check


CRITERIA = ("Complexity", "Clarity of Instructions", "Developer Experience", "Applicability", "Usability")


def test_the_guide_opens_on_where_to_look_for_each_of_the_contests_criteria():
    """The contest judges on five criteria; the guide's first table gives each one a row, in the contest's order, with
    where to look. Its rows are not numbered, so the route's table, whose rows are, stays the guide's numbered table."""
    head = GUIDE[:GUIDE.index("\n## ")]
    table = [line for line in head.splitlines() if line.startswith("| ")]
    assert table[0] == "| Criterion | Where to look |", table[:1]
    rows = [[cell.strip() for cell in line.strip().strip("|").split(" | ")] for line in table[1:]]
    assert [row[0] for row in rows] == list(CRITERIA), rows
    for row in rows:
        assert len(row) == 2 and row[1] and not re.match(r"\d", row[0]), row
    assert head.index("| Criterion | Where to look |") < head.index("**Without an install**")
