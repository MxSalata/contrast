"""The README's opening: what Contrast is, then a short TL;DR with both shipments' figures, then the row of links.

A reader with a minute, and the Open Exchange listing, which starts with the same block, meet in this order: what
Contrast is, the TL;DR, the row of links, the picture of the two shipments, the words it uses right under that picture,
the moving picture, and then what is kept in the product and what in Contrast's own tables. The TL;DR's figures are held to
the reference by scripts/readme-figures.py; this file holds where each block sits and what it says.
"""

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


def test_the_tldr_is_two_short_sentences_with_the_late_shipment_first_then_todays():
    """Plain words for a stranger: what the packs are (candy canes) and what a delivery costs (ready orders left short,
    and of what), so the TL;DR is read once."""
    text = tldr()[len(LABEL):]
    said = sentences(text)
    assert len(said) == 2, said
    assert '"' not in text and "“" not in text, text
    assert said[0] == ("before a delivery is recorded, Contrast shows which orders it would let you pack and what it would cost: "
                       "the ready orders it would leave short."), said[0]
    assert "of candy canes" in said[1] and "short of gingerbread cookies" in said[1], said[1]
    figures = re.findall(r"\d+", said[1])
    assert len(figures) == 5, figures
    late, freed, cost = said[1].find("late packs"), said[1].find("more orders ready to pack"), said[1].find("ready orders short")
    today, none = said[1].find("expected today"), said[1].find("leave no ready order short")
    assert -1 < late < freed < cost < today < none, said[1]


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
    assert after[0] == "Open <http://localhost:8080/contrast/>", after[0]
    assert after[1] == TESTED, after[1]
