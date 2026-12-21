"""The README's opening: the question, what Contrast is and for whom, the row of links, a TL;DR of four labelled
lines with the action second, the picture, what ready and short mean, the one-minute route, the moving picture, what is
kept where and the other links; then the start, its six short answers, and what Contrast does, for a glance.

A reader with a minute, and the Open Exchange listing, which starts with the same block, meet them in that order. Each
sentence with a figure is a statement of docs/facts.json, which holds its figures to the reference; this file finds
each statement by its id and holds where it sits. So a sentence of the opening is reworded in docs/facts.json and in
the README alone. In the contest's voting week a link to the film, with its running time, may lead the row of links
or follow the demo's link, and a row may join the table of claims, with no change here.
"""

import importlib.util
import json
import re
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
README = (ROOT / "README.md").read_text(encoding="utf-8")
FIRST_SCREEN = README.split("<!-- readme:first-screen-end -->", 1)[0]
LABEL = "**TL;DR:** "
DEMO = "https://contrast.mxsalata.com/contrast/"
TRY = "**Try it in the browser (no sign-in)**"
JUDGES = "https://github.com/MxSalata/contrast/blob/main/docs/JUDGES.md"
CHECKS = JUDGES + "#check-it-in-the-products-own-pages"
KEPT = "**Kept in Supply Chain Orchestrator:** "
MORE = "**More:** "
MINUTE = "**One minute, in the browser:** on the demo, "
ARTICLE = ("https://community.intersystems.com/post/"
           "issues-analysis-and-workflow-tasks-supply-chain-orchestrator-round-trip-and-traps-it")
ARTICLE_TITLE = "Issues, analysis and workflow tasks in Supply Chain Orchestrator: the round trip, and the traps in it"
SECOND = "https://community.intersystems.com/post/120th-pack-where-late-delivery-starts-cost-orders-already-ready"
SECOND_TITLE = "The 120th pack: where a late delivery starts to cost the orders already ready"
RUN = '<a name="run-it-yourself"></a>**Run it yourself.** You need '
INSTALL = (ROOT / "docs" / "INSTALL.md").read_text(encoding="utf-8")
TLDR_LINES = (("first_today", "Today:"), ("first_do", "Do now:"), ("first_cost", "The cost:"),
              ("first_checked", "Checked in the product:"))
FILM = re.compile(r"(?:\*\*)?Watch the film \(\d+:\d\d\)(?:\*\*)?")


def load_figures():
    spec = importlib.util.spec_from_file_location("readme_figures", ROOT / "scripts" / "readme-figures.py")
    module = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(module)
    return module


FIGURES = load_figures()


def load_docs_check():
    spec = importlib.util.spec_from_file_location("check_docs", ROOT / "tests" / "readme" / "check-docs.py")
    module = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(module)
    return module


DOCS = load_docs_check()
FACTS = json.loads((ROOT / "docs" / "facts.json").read_text(encoding="utf-8"))


def said(statement_id):
    """The README's statement of that id, as the reader meets it, with its figures from docs/facts.json."""
    found = [s for s in FACTS["statements"] if s.get("id") == statement_id]
    assert len(found) == 1 and "README.md" in found[0]["in"], (statement_id, found)
    return FIGURES.normalise(FIGURES.Render(FACTS["facts"]).format(found[0]["say"])).strip()


def fact(name):
    entry = FACTS["facts"][name]
    return entry["value"] if entry.get("tie", "key") in ("key", "setting") else entry["stated"]


def paragraphs(text):
    return [block.strip() for block in re.split(r"\n\s*\n", text) if block.strip()]


def plain(block):
    return FIGURES.normalise(block).strip()


def sentences(text):
    return [s for s in re.split(r"(?<=[.?!])\s+(?=[A-Za-z])", text) if s]


BLOCKS = paragraphs(FIRST_SCREEN)


def picture():
    found = [n for n, block in enumerate(BLOCKS) if block.startswith("<p>") and "/docs/images/two-shipments-light.png" in block]
    assert len(found) == 1, found
    return found[0]


def link_row():
    found = [n for n, block in enumerate(BLOCKS) if block.startswith("[") and " · [" in block]
    assert len(found) == 1, [BLOCKS[n][:60] for n in found]
    return found[0]


def tldr():
    found = [n for n, block in enumerate(BLOCKS) if block.startswith(LABEL)]
    assert len(found) == 1, found
    return found[0]


def links(block):
    """(text, target) of each link of a block, in order."""
    return re.findall(r"\[((?:[^\[\]]|\*\*)+)\]\(([^)]+)\)", block)


def block_starting(prefix):
    found = [n for n, block in enumerate(BLOCKS) if block.startswith(prefix)]
    assert len(found) == 1, (prefix, found)
    return found[0]


def test_the_first_screen_opens_with_the_question_then_what_contrast_is_for_sam_and_what_it_shows():
    assert BLOCKS[0].startswith("<h1"), BLOCKS[0][:60]
    assert BLOCKS[1] == '<p align="center"><strong>' + said("first_question") + "</strong></p>", BLOCKS[1][:80]
    lines = BLOCKS[2].splitlines()
    assert len(lines) == 2 and lines[0] == "**" + said("first_what") + "**\\", BLOCKS[2][:120]
    # The contest's warehouse manager is named once, in the first line a reader meets.
    assert said("first_what").startswith("Contrast is a one-screen board for Sam, the warehouse manager, "), said("first_what")
    assert plain(lines[1]) == said("first_lead"), lines[1]
    assert len(sentences(said("first_lead"))) == 1, said("first_lead")
    # The second line answers what Sam meets in December: what to pack, what to ask, what a late delivery costs.
    for words in ("On a December morning", "which orders to pack", "what to ask the dock", "what a late delivery would cost",
                  "one pack at a time", "before anyone decides"):
        assert words in said("first_lead"), (words, said("first_lead"))
    # The board is the snapshot of Fri 11 Dec, so no other weekday is named for the data.
    assert "Monday" not in FIRST_SCREEN, "Monday"


def test_the_tldr_is_four_labelled_lines_with_the_action_second():
    assert tldr() == 4, tldr()
    text = BLOCKS[tldr()]
    assert plain(text) == plain(LABEL) + " " + said("first_tldr"), text
    assert said("first_tldr") == "on the contest's data for Friday 11 December, with nothing on hold:", said("first_tldr")
    assert FIRST_SCREEN.count("with nothing on hold") == 1
    items = BLOCKS[tldr() + 1].splitlines()
    assert [plain(item) for item in items] == ["- " + said(name) for name, _ in TLDR_LINES], items
    for (name, label) in TLDR_LINES:
        assert said(name).startswith("**" + label + "** "), (label, said(name))
    assert said("first_today").startswith("**Today:** %d of the %d orders due now are ready to pack; %d are short of candy canes"
                                          % (fact("ready_due"), fact("due_now"), fact("short_due"))), said("first_today")
    assert said("first_do").startswith("**Do now:** ask the dock about the %d packs of candy canes expected today. They make %d "
                                       "orders ready, all %d orders due now among them"
                                       % (fact("early_qty"), fact("early_gained"), fact("early_today"))), said("first_do")
    cost = said("first_cost")
    assert cost.startswith("**The cost:** the late %d packs make %d orders ready" % (fact("late_qty"), fact("gained"))), cost
    assert "ready on today's shelf short of gingerbread cookies" in cost, cost
    assert ("The first %d cost no ready order; the %dth of the late %d packs costs "
            % (fact("packs_last_safe"), fact("packs_first_loss"), fact("late_qty"))) in cost, cost
    checked = said("first_checked")
    assert "Scenario Analysis" in checked and ("the same %d orders short for the late %d packs"
                                               % (fact("run_late_lost"), fact("late_qty"))) in checked, checked
    for item in items:
        assert '"' not in item and "\u201c" not in item, item


def test_the_late_deliverys_cost_is_said_of_todays_shelf_and_never_as_a_missed_date():
    """The engine counts only stock on the shelf: the 9 are ready now and would become short with the late delivery
    received alone, and gingerbread is on its way to them, so no sentence says they will miss their dates."""
    late = said("first_cost") + " " + said("first_do")
    for figure in (fact("late_qty"), fact("lost"), fact("gained"), fact("early_qty"), fact("early_gained")):
        assert re.search(r"(?<![\d,])%s(?![\d,])" % figure, late), (figure, late)
    assert not re.search(r"\bwill miss\b|\bmiss(?:es)? (?:its|their) dates?\b", README, re.I)


def test_the_row_of_links_follows_what_contrast_is_then_the_tldr_and_its_lines_then_the_picture():
    items = BLOCKS[5].splitlines()
    assert len(items) == len(TLDR_LINES) and all(item.startswith("- **") and item.endswith(".") for item in items), items
    assert link_row() == 3 and tldr() == 4 and picture() == 6, (link_row(), tldr(), picture())
    assert "/docs/images/two-shipments-dark.png#gh-dark-mode-only" in BLOCKS[picture()], BLOCKS[picture()][:200]


def test_what_ready_and_short_mean_and_the_one_minute_route_follow_the_picture():
    assert plain(BLOCKS[7]) == said("first_terms"), BLOCKS[7]
    # Said once, where the picture raises the question: each word in bold here and nowhere else on the first screen.
    assert said("first_terms").startswith("An order is **ready** when, at its turn in the queue, "), said("first_terms")
    for word in ("**ready**", "**short**"):
        assert FIRST_SCREEN.count(word) == 1, word
    assert ("The %d orders are due later in December" % fact("lost")) in said("first_terms"), said("first_terms")
    minute = block_starting(MINUTE)
    assert minute == 8 and said("first_minute") in plain(BLOCKS[minute]), BLOCKS[minute]
    route = plain(BLOCKS[minute])
    assert route.index("**See the shortage**") < route.index("**Compare ") < route.index("**Take the tour**"), route
    assert "see-the-shortage-light.gif" in BLOCKS[9], BLOCKS[9][:80]


def test_what_is_kept_where_then_the_other_links_come_before_run_it_yourself():
    kept, more = block_starting(KEPT), block_starting(MORE)
    run = block_starting(RUN)
    assert 9 < kept < more < run, (kept, more, run)
    assert "**Kept in Contrast's own tables:** " in BLOCKS[kept] and "](" + CHECKS + ")" in BLOCKS[kept], BLOCKS[kept]
    assert "On the demo a release reserves nothing in the product and receipts stay in Contrast" in BLOCKS[kept]
    targets = [u for _, u in links(BLOCKS[more])]
    assert targets[0] == "https://github.com/MxSalata/contrast/blob/main/docs/INSTALL.md", targets
    assert "https://github.com/MxSalata/contrast#" + claims_table_anchor() not in targets, targets
    assert ARTICLE in targets and SECOND in targets, targets


def test_the_row_of_links_holds_the_demo_the_route_run_it_yourself_and_the_table_of_claims():
    """The demo leads the row, then the judges' route, Run it yourself and the table of claims by its heading's name; in
    the voting week a link to the film with its running time may lead the row or follow the demo, and nothing else
    changes."""
    row = links(BLOCKS[link_row()])
    films = [n for n, (text, _) in enumerate(row) if "Watch the film" in text]
    assert len(films) <= 1 and all(n in (0, 1) for n in films), row
    for n in films:
        assert FILM.fullmatch(row[n][0]) and row[n][1].startswith("https://"), row[n]
    rest = [link for n, link in enumerate(row) if n not in films]
    heading = claims_table_anchor()
    table = next(line[3:].strip() for line in README.splitlines() if line.startswith("## ")
                 and re.sub(r"[^a-z0-9 -]", "", line[3:].strip().lower()).replace(" ", "-") == heading)
    assert rest == [(TRY, DEMO), ("For judges: the route", JUDGES),
                    ("Run it yourself", "https://github.com/MxSalata/contrast#run-it-yourself"),
                    (table, "https://github.com/MxSalata/contrast#" + heading)], rest


def test_what_contrast_does_comes_right_after_the_first_screen_as_eight_to_twelve_short_lines():
    rest = README.split("<!-- readme:first-screen-end -->", 1)[1]
    assert rest.lstrip().startswith("## What Contrast does\n"), rest[:60]
    section = rest[rest.index("## What Contrast does\n"):rest.index("\n## ", rest.index("## What Contrast does\n") + 1)]
    lines = [line for line in section.splitlines() if line.startswith("- ")]
    assert 8 <= len(lines) <= 12, len(lines)
    for line in lines:
        assert len(DOCS.words(line)) <= 22, (len(DOCS.words(line)), line)
        assert line.endswith((".", "?**", ")).")), line
        assert not re.search(r"\b(?:only|first)\b", line, re.I), line
    # The large feature, once it is in the tree, is the second line, right after where the cost begins.
    if "**Try both deliveries in Supply Chain Orchestrator**" in README:
        assert lines[1].startswith("- **Try both deliveries in Supply Chain Orchestrator**"), lines[1]


def claims_table_anchor():
    """The anchor GitHub gives the heading over the table the organisers' form asks for (its head ends `| Proof | Added |`)."""
    lines = README.splitlines()
    head = next(n for n, line in enumerate(lines) if line.rstrip().endswith("| Proof | Added |"))
    heading = next(line for line in reversed(lines[:head]) if line.startswith("## "))
    return re.sub(r"[^a-z0-9 -]", "", heading[3:].strip().lower()).replace(" ", "-")


def claims_rows():
    lines = README.splitlines()
    head = next(n for n, line in enumerate(lines) if line.rstrip().endswith("| Proof | Added |"))
    rows = []
    for line in lines[head + 2:]:
        if not line.startswith("|"):
            break
        rows.append(line)
    return rows


TESTED = ("Tested on x86-64; not yet run on a Mac ([supported platforms](https://github.com/MxSalata/contrast/blob/main/"
          "docs/INSTALL.md#supported-platforms)). No key or account.")
TWO_LINES = 210  # characters as shown: two lines of the page's 830 px column, with room for wider fonts than the render's


def test_run_it_yourself_gives_the_cost_then_the_three_lines_the_address_the_platform_and_six_short_answers():
    start = FIRST_SCREEN.index(RUN)
    block = FIRST_SCREEN.index("```shell\n", start)
    cost = FIRST_SCREEN[start:block].strip()
    assert "\n" not in cost, cost
    shown = re.sub(r"<[^>]+>|\*\*", "", cost)
    assert len(shown) <= TWO_LINES, (len(shown), shown)
    for words in ("Docker with Compose", "GB of memory", "GB of disk", "are recommended", "GB download", "minutes at",
                  "minutes to start"):
        assert words in cost, words
    # What a start needs is no stricter than the guide: the sizes are recommended, and the platforms are the next line's.
    for elsewhere in ("Mac", "x86-64", "Tested", "No key"):
        assert elsewhere not in cost, elsewhere
    after = paragraphs(FIRST_SCREEN[FIRST_SCREEN.index("```\n", block + 1) + 4:])
    # Right under the block, the address to open, then the platform it was tested on.
    assert after[0] == "Open <http://localhost:8080/contrast/> in a browser.", after[0]
    assert after[1] == TESTED, after[1]
    # The block itself says where to look once the command returns: a juror who reads only the block knows.
    assert "\n# once it ends on Healthy lines, open http://localhost:8080/contrast/\n```" in FIRST_SCREEN
    # Then one list of short answers, each opened by the reader's question or its subject in bold, in this order.
    items = after[2].splitlines()
    assert len(items) == len(ANSWERS), items
    for item, (lead, said_there) in zip(items, ANSWERS):
        assert item.startswith("- **" + lead) and item.endswith("."), (lead, item)
        for words in said_there:
            assert words in item, (words, item)
        shown = re.sub(r"\*\*|`|\[|\]", "", re.sub(r"\]\([^)]*\)", "]", item[2:]))
        assert len(shown) <= TWO_LINES, (len(shown), shown)
    # The badges and what each checks close the first screen.
    assert after[3].startswith('<p><a href="https://github.com/MxSalata/contrast/actions/'), after[3][:80]
    assert after[4].startswith("What each badge checks: ") and len(after) == 5, after[4:]
    assert "$env:" not in FIRST_SCREEN and "cores.yml" not in FIRST_SCREEN
    # What the first screen leaves out is in the install guide, word for word.
    for words in GUIDE_HOLDS:
        assert words in INSTALL, words


ANSWERS = (
    ("Before the start:** ", ("`./scripts/preflight.sh`", "needs bash", "Docker, Compose, memory, disk, the port and the CPUs")),
    ("Check it:** ", ("`./scripts/verify.sh`, which needs python3", "no browser", "ends on PASS",
                      "No python3? [Run it in a container](https://github.com/MxSalata/contrast/blob/main/docs/INSTALL.md"
                      "#on-windows-on-docker-desktop-or-with-many-cpus)")),
    ("A long build log, then quiet after the last `Waiting` line?** ", ("A minute or more", "is normal",
                                                                       "(https://github.com/MxSalata/contrast/blob/main/docs/INSTALL.md#the-six-stages-of-the-first-start)")),
    ("Port 8080 taken?** ", ("`CONTRAST_WEB_PORT=8090 docker compose up -d --wait`", "`./scripts/verify.sh http://localhost:8090`",
                           "keep the port in `.env`")),
    ("Docker on another machine?** ", ("`ssh -L 8080:localhost:8080 <host>`", "the same address")),
    ("Stop:** ", ("`docker compose down`", "`-v`", "removes the data",
                  "(https://github.com/MxSalata/contrast/blob/main/docs/INSTALL.md#start-again-stop-update-remove)")),
    ("Windows PowerShell, Docker Desktop, or more than ",
     ("(https://github.com/MxSalata/contrast/blob/main/docs/INSTALL.md#on-windows-on-docker-desktop-or-with-many-cpus)",)),
)
GUIDE_HOLDS = (
    "it prints several hundred lines of the images' build",
    "After its last `Waiting` line it may print nothing for a minute or more; that is normal.",
    'docker compose logs --follow --no-log-prefix contrast | grep "^contrast "',
    "the line that says Contrast is ready and the four task lines after it",
    "docker compose down -v --rmi all",
    "build cache",
    "A terminal's `curl` needs `-L` and shows nothing but the loading screen",
    "with no desktop, check the start with `./scripts/verify.sh`",
)


def test_the_demo_has_its_own_row_in_the_table_of_claims_and_the_route_opens_on_it():
    route = next(line for line in README.splitlines() if line.startswith("| 1 | The board | "))
    assert "Open <http://localhost:8080/contrast/> or [the demo](" + DEMO + "): " in route, route
    demo = [row for row in claims_rows() if row.startswith("| Online Demo | ")]
    assert len(demo) == 1, demo
    assert demo[0].split(" | ")[1].startswith("[contrast.mxsalata.com/contrast/](" + DEMO + ")"), demo[0]
    assert "**Check:** it opens on \"Due now: " in demo[0], demo[0]


def test_the_table_of_claims_takes_a_later_row_as_any_other():
    """A claim added in the contest's voting week, such as the film or a second article, is one more row of the same
    form: a title, a proof that links it, and a +. No row is fixed by its place."""
    rows = claims_rows()
    assert len(rows) >= 11, len(rows)
    for row in rows:
        cells = [c.strip() for c in row.strip().strip("|").split(" | ")]
        assert len(cells) == 3 and "](https://" in cells[1] and cells[2] == "+", row[:80]


def test_the_code_read_sends_to_the_check_under_run_it_yourself_and_links_the_line_that_runs_the_package_managers_tests():
    read = README[README.index("> **For InterSystems engineers: a three-minute code read.**"):]
    read = read[:read.index("\n\n", read.index("verify.sh"))]
    assert "`./scripts/verify.sh` ([Run it yourself](https://github.com/MxSalata/contrast#run-it-yourself))" in read, read
    assert ("[`zpm \"test contrast -only\"`](https://github.com/MxSalata/contrast/blob/main/docs/DEVELOPING.md"
            "#the-core-suite-by-the-package-manager)") in read, read


WORKFLOWS = ROOT / ".github" / "workflows"


def test_each_public_workflow_has_its_badge_by_the_start_linked_to_its_runs():
    names = sorted(path.name for path in WORKFLOWS.glob("*.yml"))
    assert names, names
    start = FIRST_SCREEN.index('<a name="run-it-yourself"></a>')
    badges = re.findall(r'<a href="https://github\.com/MxSalata/contrast/actions/workflows/([a-z-]+\.yml)"><img '
                        r'src="https://github\.com/MxSalata/contrast/actions/workflows/\1/badge\.svg\?branch=main" '
                        r'alt="([^"]+)"></a>', FIRST_SCREEN[start:])
    assert sorted(name for name, _ in badges) == names, badges
    for name, alt in badges:
        declared = re.search(r"^name: (.+)$", (WORKFLOWS / name).read_text(encoding="utf-8"), re.M).group(1).strip()
        assert alt == declared, (name, alt, declared)
    # The line right under the row says what each check proves, by the badge's own name.
    row = next(n for n, block in enumerate(BLOCKS) if block.startswith("<p><a href=\"https://github.com/MxSalata/contrast/actions/"))
    legend = BLOCKS[row + 1]
    assert legend.startswith("What each badge checks: "), legend
    for _, alt in badges:
        assert "`" + alt + "`, " in legend, (alt, legend)


def test_the_third_task_names_its_service_its_business_kpi_and_its_issue_and_links_the_organisers_answer():
    row = next(line for line in README.splitlines() if line.startswith("| **3. Humidity Alerts**"))
    for words in ("a business service of IRIS interoperability", "the Business KPI `ContrastDampSpell` raises one issue",
                  "[the organisers allow](https://community.intersystems.com/post/doubt-sco-workbench#comment-289008)"):
        assert words in row, words
    guide = (ROOT / "docs" / "JUDGES.md").read_text(encoding="utf-8")
    read = guide[guide.index("#### How Data Integration was read"):]
    read = read[:read.index("\n\n", read.index("\n\n") + 2)]
    assert "#comment-289008)" in read and "`ContrastDampSpell`" in read, read


def test_the_dataset_row_names_the_field_as_the_one_contrast_adds_to_the_products_locations():
    row = next(line for line in README.splitlines() if line.startswith("| Build Your Own Dataset |"))
    assert "), the field Contrast adds to the product's locations." in row, row
    assert "product field" not in row, row


def test_the_first_article_has_its_row_in_the_table_of_claims_and_a_link_on_the_first_screen():
    """The article on the Developer Community is claimed by its own title, linked to its address, and the first screen
    reaches the same address once."""
    article = [row for row in claims_rows() if row.startswith("| First Article on Developer Community | ")]
    assert article == ["| First Article on Developer Community | [" + ARTICLE_TITLE + "](" + ARTICLE + ") | + |"], article
    assert FIRST_SCREEN.count("](" + ARTICLE + ")") == 1, FIRST_SCREEN.count(ARTICLE)


def test_the_second_article_has_its_row_in_the_table_of_claims_and_a_link_on_the_first_screen():
    """The second article is claimed by its published title; the first screen's link to it says the pack in the
    words of the page."""
    article = [row for row in claims_rows() if row.startswith("| Second Article on Developer Community | ")]
    assert article == ["| Second Article on Developer Community | [" + SECOND_TITLE + "](" + SECOND + ") | + |"], article
    assert FIRST_SCREEN.count("](" + SECOND + ")") == 1, FIRST_SCREEN.count(SECOND)


def test_the_changelogs_newest_heading_is_the_modules_version():
    """The listing's release and the package carry one version, and the changelog's newest section is headed by it."""
    changelog = (ROOT / "CHANGELOG.md").read_text(encoding="utf-8")
    version = re.search(r"<Version>([^<]+)</Version>", (ROOT / "module.xml").read_text(encoding="utf-8")).group(1)
    headings = re.findall(r"^## (.+)$", changelog, re.M)
    assert headings[0] == version and "Unreleased" not in headings, headings
