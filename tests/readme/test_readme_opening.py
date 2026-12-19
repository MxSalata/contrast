"""The README's opening: what Contrast is, then a short TL;DR with both shipments' figures, then the row of links.

A reader with a minute, and the Open Exchange listing, which starts with the same block, meet in this order: what
Contrast is, the TL;DR, the row of links, the picture of the two shipments, the words it uses right under that picture,
the moving picture, and then what is kept in the product and what in Contrast's own tables. The TL;DR's figures are held to
the reference by scripts/readme-figures.py; this file holds where each block sits and what it says.
"""

import json
import re
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
README = (ROOT / "README.md").read_text(encoding="utf-8")
FIRST_SCREEN = README.split("<!-- readme:first-screen-end -->", 1)[0]
LABEL = "**TL;DR:** "
WHAT_IT_IS = "**Contrast is a gift-basket packing planner built on InterSystems Supply Chain Orchestrator.**"
WORDS = "On the page, an order that can be packed today is **ready**, and an order whose ingredient runs out before its turn in the queue is **short**."
KEPT = "**Kept in Supply Chain Orchestrator:** "
CHECKS = "https://github.com/MxSalata/contrast/blob/main/docs/JUDGES.md#check-it-in-the-products-own-pages"
CAPTION = "*Watch: Sam presses **See the shortage**, compares two deliveries, opens **Show me one** and tries the late shipment's packs, before anything is recorded.*"
SAM = "Contrast answers the first question of Sam, the warehouse manager, on a December morning: "


def paragraphs(text):
    return [block.strip() for block in re.split(r"\n\s*\n", text) if block.strip()]


def sentences(text):
    return [s for s in re.split(r"(?<=[.?!])\s+(?=[A-Za-z])", text) if s]


def tldr():
    found = [block for block in paragraphs(FIRST_SCREEN) if block.startswith(LABEL)]
    assert len(found) == 1, found
    return found[0]


def link_row():
    rows = [block for block in paragraphs(FIRST_SCREEN) if block.startswith("[") and " · [" in block]
    assert len(rows) == 1, rows
    return rows[0]


def test_the_first_screen_opens_with_what_contrast_is_then_the_tldr_the_links_and_the_picture():
    blocks = paragraphs(FIRST_SCREEN)
    assert blocks[0].startswith("<h1"), blocks[0][:60]
    assert blocks[1].startswith('<p align="center"><strong>'), blocks[1][:60]
    assert blocks[2].startswith(WHAT_IT_IS + "\\\n"), blocks[2][:60]
    assert len(blocks[2].splitlines()) == 2, blocks[2]
    assert blocks[3] == tldr()
    assert blocks[4] == link_row()
    assert blocks[5].startswith("<p>") and blocks[5].endswith("</p>"), blocks[5][:60]
    assert "/docs/images/two-shipments-light.png#gh-light-mode-only" in blocks[5], blocks[5][:200]
    assert "/docs/images/two-shipments-dark.png#gh-dark-mode-only" in blocks[5], blocks[5][:200]
    assert blocks[6].startswith(WORDS), blocks[6][:60]
    assert blocks[7].startswith(SAM), blocks[7][:60]


def test_where_things_are_kept_comes_right_under_the_moving_picture():
    blocks = paragraphs(FIRST_SCREEN)
    gif = next(n for n, block in enumerate(blocks) if "see-the-shortage-light.gif" in block)
    assert blocks[gif + 1].startswith(KEPT) and "**Kept in Contrast's own tables:** " in blocks[gif + 1], blocks[gif + 1][:60]
    assert "](" + CHECKS + ")" in blocks[gif + 1], blocks[gif + 1]


def test_the_words_ready_and_short_are_said_right_under_the_picture_before_any_use_in_the_text_below_it():
    after = FIRST_SCREEN[FIRST_SCREEN.index(tldr()) + len(tldr()):]
    picture = after.index("<p>\n  <img ")
    above, below = after[:picture], after[after.index("</p>", picture) + len("</p>"):]
    assert not re.search(r"\b(?:ready|short)\b", above), above[:200]
    assert below.lstrip().startswith(WORDS), below[:200]
    first_ready = re.search(r"\bready\b", below).start()
    first_short = re.search(r"\bshort\b", below).start()
    assert below.index(WORDS) <= min(first_ready, first_short), below[:200]


def fact(name):
    return json.loads((ROOT / "docs" / "facts.json").read_text(encoding="utf-8"))["facts"][name]["stated"]


def test_the_tldr_leads_with_the_pack_where_the_cost_begins_then_gives_both_shipments_whole():
    """Plain words for a stranger: what a delivery costs (ready orders left short), then the result, the last pack of the
    late shipment that costs nothing and the first that costs an order, said of the packs and never of a named store;
    then what each whole shipment frees and costs, the late one first, so the TL;DR is read once."""
    text = tldr()[len(LABEL):]
    said = sentences(text)
    assert len(said) == 3, said
    assert '"' not in text and "\u201c" not in text, text
    assert said[0] == ("before a delivery is recorded, Contrast shows which orders it would let you pack and what it would cost: "
                       "the ready orders it would leave short."), said[0]
    safe, loss = fact("packs_last_safe"), fact("packs_first_loss")
    assert said[1].startswith("On the contest's own data, the first %d of the " % safe), said[1]
    assert said[1].endswith("cost nothing, and the %dth costs an order that is ready now." % loss), said[1]
    assert not re.search(r"Supermarket|Market|Pharmacy|Grocers|Online|Foods|store", said[1]), said[1]
    assert "of candy canes" in said[1] and "short of gingerbread cookies" in said[2], said
    figures = re.findall(r"\d+", said[2])
    assert len(figures) == 5, figures
    late, freed, cost = said[2].find("All "), said[2].find("more orders ready to pack"), said[2].find("ready orders short")
    today, none = said[2].find("expected today"), said[2].find("leave no ready order short")
    assert -1 < late < freed < cost < today < none, said[2]


def test_the_two_shipments_come_first_as_a_picture_then_the_moving_picture_with_its_caption():
    after_links = FIRST_SCREEN[FIRST_SCREEN.index(link_row()) + len(link_row()):]
    # A light and dark pair is one picture: its dark twin, which only GitHub's dark theme shows, is left out.
    pictures = re.findall(r'<img src="https://raw\.githubusercontent\.com/MxSalata/contrast/main/docs/images/([a-z-]+\.(?:png|gif))'
                          r'(?!#gh-dark-mode-only)[#"]', after_links)
    assert pictures[:2] == ["two-shipments-light.png", "see-the-shortage-light.gif"], pictures
    assert FIRST_SCREEN.index("two-shipments-light.png") < FIRST_SCREEN.index(CAPTION) < FIRST_SCREEN.index("see-the-shortage-light.gif")
    assert "Monday" not in FIRST_SCREEN and "on a December morning" in FIRST_SCREEN


def claims_table_anchor():
    """The anchor GitHub gives the heading over the table the organisers' form asks for (its head ends `| Proof | Added |`)."""
    lines = README.splitlines()
    head = next(n for n, line in enumerate(lines) if line.rstrip().endswith("| Proof | Added |"))
    heading = next(line for line in reversed(lines[:head]) if line.startswith("## "))
    return re.sub(r"[^a-z0-9 -]", "", heading[3:].strip().lower()).replace(" ", "-")


def test_the_row_of_links_reaches_the_route_and_the_table_of_claims():
    targets = re.findall(r"\]\(([^)]+)\)", link_row())
    assert targets[:2] == ["https://github.com/MxSalata/contrast/blob/main/docs/JUDGES.md",
                           "https://github.com/MxSalata/contrast#" + claims_table_anchor()], targets


TESTED = ("Tested on x86-64; not yet run on a Mac ([supported platforms](https://github.com/MxSalata/contrast/blob/main/"
          "docs/INSTALL.md#supported-platforms)). No key or account.")
TWO_LINES = 210  # characters as shown: two lines of the page's 830 px column, with room for wider fonts than the render's


def test_run_it_yourself_gives_the_cost_in_two_lines_at_most_then_the_three_lines_then_the_address_alone():
    start = FIRST_SCREEN.index('<a name="run-it-yourself"></a>**Run it yourself.** You need ')
    block = FIRST_SCREEN.index("```shell\n", start)
    cost = FIRST_SCREEN[start:block].strip()
    assert "\n" not in cost, cost
    shown = re.sub(r"<[^>]+>|\*\*", "", cost)
    assert len(shown) <= TWO_LINES, (len(shown), shown)
    for said in ("Docker with Compose", "GB of memory", "GB of disk", "are recommended", "GB download", "minutes at",
                 "minutes to start"):
        assert said in cost, said
    # What a start needs is no stricter than the guide: the sizes are recommended, and the platforms are the next line's.
    for elsewhere in ("Mac", "x86-64", "Tested", "No key"):
        assert elsewhere not in cost, elsewhere
    after = paragraphs(FIRST_SCREEN[FIRST_SCREEN.index("```\n", block + 1) + 4:])
    assert after[0].startswith("Open <http://localhost:8080/contrast/> in a browser; "), after[0]
    assert "`curl` needs `-L`" in after[0], after[0]
    assert after[1] == TESTED, after[1]
    # The block itself says where to look once the command returns: a juror who reads only the block knows.
    assert "\n# once it ends on Healthy lines, open http://localhost:8080/contrast/\n```" in FIRST_SCREEN
    # Right after what was tested: the folder the clone made, then how to stop and how to remove.
    assert after[2].startswith("`cd contrast` enters the folder the clone made. "), after[2]
    assert "`docker compose down`" in after[2] and "`docker compose down -v`" in after[2], after[2]
    # Windows, Docker Desktop and the CPUs are one link to the install guide, so a Linux reader passes one line.
    conditions = [block for block in after if block.startswith("Windows PowerShell, Docker Desktop, or more than ")]
    assert len(conditions) == 1 and "docs/INSTALL.md#on-windows-on-docker-desktop-or-with-many-cpus" in conditions[0]
    assert "$env:" not in FIRST_SCREEN and "cores.yml" not in FIRST_SCREEN
    assert "may print nothing for a minute or more; that is normal." in FIRST_SCREEN


DEMO = "https://contrast.mxsalata.com/contrast/"
PATH = "**One minute, in the browser:** "


def test_the_demo_comes_right_after_the_table_of_claims_in_the_row_of_links_and_has_its_own_row_there():
    targets = re.findall(r"\]\(([^)]+)\)", link_row())
    assert targets[2] == DEMO, targets
    assert "[**Try it in the browser**](" + DEMO + ")" in link_row(), link_row()
    route = next(line for line in README.splitlines() if line.startswith("| 1 | The board | "))
    assert "Open <http://localhost:8080/contrast/> or [the demo](" + DEMO + "): " in route, route
    lines = README.splitlines()
    head = next(n for n, line in enumerate(lines) if line.rstrip().endswith("| Proof | Added |"))
    rows = [line for line in lines[head + 2:] if line.startswith("|")]
    demo = [row for row in rows if row.startswith("| Online Demo | ")]
    assert len(demo) == 1, demo
    assert demo[0].split(" | ")[1].startswith("[contrast.mxsalata.com/contrast/](" + DEMO + ")"), demo[0]
    assert "**Check:** it opens on \"Due now: " in demo[0], demo[0]


def test_a_minute_on_the_demo_ends_on_the_packs_control_named_by_what_it_answers():
    """The one-minute path names the presses and the control's question, never how the control is drawn, so it stays
    true whether the quantities are a slider with named stops or a marked track."""
    found = [block for block in paragraphs(FIRST_SCREEN) if block.startswith(PATH)]
    assert len(found) == 1, found
    path = found[0]
    assert "](" + DEMO + ")" in path, path
    places = [path.index(said) for said in ("**See the shortage**", "**Compare ", "\"How many packs are enough?\"", "Enter")]
    assert places == sorted(places), path
    assert not re.search(r"\b(?:slider|track|thumb|drag)", path, re.I), path
    assert FIRST_SCREEN.index(SAM) < FIRST_SCREEN.index(PATH) < FIRST_SCREEN.index(CAPTION)


def test_the_code_read_says_what_verify_needs_and_links_the_line_that_runs_the_package_managers_tests():
    read = README[README.index("> **For InterSystems engineers: a three-minute code read.**"):]
    read = read[:read.index("\n\n", read.index("verify.sh"))]
    assert "`./scripts/verify.sh`, which needs python3, checks a running start" in read, read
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


def test_the_third_task_names_its_service_its_business_kpi_and_its_issue_and_links_the_organisers_answer():
    row = next(line for line in README.splitlines() if line.startswith("| **3. Humidity Alerts**"))
    for said in ("a business service of IRIS interoperability", "the Business KPI `ContrastDampSpell` raises one issue",
                 "[the organisers allow](https://community.intersystems.com/post/doubt-sco-workbench#comment-289008)"):
        assert said in row, said
    guide = (ROOT / "docs" / "JUDGES.md").read_text(encoding="utf-8")
    read = guide[guide.index("#### How Data Integration was read"):]
    read = read[:read.index("\n\n", read.index("\n\n") + 2)]
    assert "#comment-289008)" in read and "`ContrastDampSpell`" in read, read


def test_the_dataset_row_names_the_field_as_the_one_contrast_adds_to_the_products_locations():
    row = next(line for line in README.splitlines() if line.startswith("| Build Your Own Dataset |"))
    assert "), the field Contrast adds to the product's locations." in row, row
    assert "product field" not in row, row


ARTICLE = ("https://community.intersystems.com/post/"
           "issues-analysis-and-workflow-tasks-supply-chain-orchestrator-round-trip-and-traps-it")
ARTICLE_TITLE = "Issues, analysis and workflow tasks in Supply Chain Orchestrator: the round trip, and the traps in it"


def test_the_first_article_has_its_row_in_the_table_of_claims_and_a_link_in_the_row_of_links():
    """The article on the Developer Community is claimed by its own title, linked to its address, and the row of links
    at the top reaches the same address."""
    lines = README.splitlines()
    head = next(n for n, line in enumerate(lines) if line.rstrip().endswith("| Proof | Added |"))
    rows = [line for line in lines[head + 2:] if line.startswith("|")]
    article = [row for row in rows if row.startswith("| First Article on Developer Community | ")]
    assert article == ["| First Article on Developer Community | [" + ARTICLE_TITLE + "](" + ARTICLE + ") | + |"], article
    assert re.findall(r"\]\(([^)]+)\)", link_row()).count(ARTICLE) == 1, link_row()
