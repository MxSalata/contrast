"""What the README and the judges' guide both say where a reader weighs a figure.

The figures themselves are held to the reference by scripts/readme-figures.py; this file holds where they are said:
the README gives each contest task in two sentences and links the guide for how it was read, straight to the heading over
the paragraph that gives that reading; the guide reads the shelf life's last day both ways and says how the humidity
readings come in.
"""

import re
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
README = (ROOT / "README.md").read_text(encoding="utf-8")
GUIDE = (ROOT / "docs" / "JUDGES.md").read_text(encoding="utf-8")
STEPS = (ROOT / "docs" / "JUDGES-STEPS.md").read_text(encoding="utf-8")
HOW_READ = {2: "([how this was read](https://github.com/MxSalata/contrast/blob/main/docs/JUDGES.md#how-the-shelf-life-rule-was-read))",
            3: "([how this was read](https://github.com/MxSalata/contrast/blob/main/docs/JUDGES.md#how-data-integration-was-read))"}
OTHER_READING = re.compile(r"(\d+) orders are (?:then )?ready with (\d+) baskets, (\d+) short and (\d+) whose stock "
                           r"expires too soon")
SETTING = "`CONTRAST_SHELF_LIFE_LAST_DAY=counts`"
WHERE_WE_STAND = "Contrast reads the three weeks as including the 21st day"


def readme_task(number):
    rows = [line for line in README.splitlines() if line.startswith("| **%d. " % number)]
    assert len(rows) == 1, rows
    return rows[0]


def guide_task(number):
    start = GUIDE.index("**Task %d, " % number)
    return GUIDE[start:GUIDE.index("**Task %d, " % (number + 1), start)]


def what_you_see(row):
    """The last cell of a row of the README's table of contest tasks, split into its sentences."""
    cell = row.strip().strip("|").split(" | ")[-1].strip()
    return [s for s in re.split(r"(?<=[.?!])\)?\s+(?=[A-Z\"])", cell) if s]


def test_the_readmes_tasks_two_and_three_are_two_sentences_each_and_link_how_they_were_read():
    for number in (2, 3):
        said = what_you_see(readme_task(number))
        assert len(said) == 2, said
        assert readme_task(number).count(HOW_READ[number]) == 1, number
        assert readme_task(number).count("[how this was read](") == 1, number


def test_the_last_day_is_read_both_ways_in_the_guide_and_in_one_sentence_in_the_readme():
    text = guide_task(2)
    assert "exactly 21 days" in text, text[:80]
    assert SETTING in text, text[:80]
    assert OTHER_READING.search(text), text[:80]
    assert WHERE_WE_STAND in text, text[:80]
    assert "`7c6c1fec`" in text, text[:80]
    rule = [s for s in what_you_see(readme_task(2)) if "21 days" in s]
    assert len(rule) == 1 and "exactly 21 days" in rule[0] and HOW_READ[2] in rule[0], rule
    for said in (SETTING, WHERE_WE_STAND, "`7c6c1fec`"):
        assert said not in readme_task(2), said
    assert not OTHER_READING.search(readme_task(2))


EFFECT = re.compile(r"\+104 ready|\b104 more|\b56 more|\b104 of the 504")
ASSUMED = ("long enough for every order", "keep long enough for all")


def test_the_guide_says_what_expiry_a_receipt_is_planned_with_beside_each_effect():
    """The data gives an undelivered shipment no expiry date: an effect counts its packs as lasting for every order,
    and a recorded receipt is planned with the date recorded on it. Each line of the guide that gives an effect says
    which, so a reader never weighs the gain and the cost without the assumption under them. The route's table says
    only what is on the page, so the sentence under the table says it for the table's rows."""
    start = GUIDE.index("| Step | Press | Look for | Check in the product's own pages |")
    end = GUIDE.index("\n\n", start)
    table = GUIDE[start:end].splitlines()
    under = GUIDE[end:].strip().split("\n\n", 1)[0]
    lines = [line for text in (GUIDE, STEPS) for line in text.splitlines() if EFFECT.search(line) and line not in table]
    assert len(lines) >= 5, lines
    for line in lines:
        assert any(words in line for words in ASSUMED), line[:120]
    assert any(EFFECT.search(row) for row in table), table
    assert any(words in under for words in ASSUMED), under[:120]


INTEROPERABILITY = ("That weather service is a business service of IRIS interoperability (`Ens.BusinessService`), the layer "
                    "the product's Data Integration is built on; Contrast makes no Data Integration record in the product.")


def test_the_third_task_says_how_its_readings_come_in_and_no_more_than_the_tree_holds():
    assert INTEROPERABILITY in guide_task(3)
    said = [s for s in what_you_see(readme_task(3)) if "interoperability" in s]
    assert len(said) == 1, said
    assert ("a business service of IRIS interoperability, the layer the product's Data Integration is built on, reads the "
            "recording from the `weather` container every 10 minutes " + HOW_READ[3]) in said[0], said[0]
    assert "Data Integration record" not in readme_task(3)
    service = (ROOT / "src" / "Contrast" / "BS" / "WeatherService.cls").read_text(encoding="utf-8")
    assert "Class Contrast.BS.WeatherService Extends Ens.BusinessService" in service
    assert "Parameter EVERYSECONDS = 600;" in service
    assert not [path.name for path in (ROOT / "src").rglob("*.cls") if "DataIntegration" in path.read_text(encoding="utf-8")]


def anchor(heading):
    """The anchor GitHub gives a heading: lower case, punctuation dropped (hyphens kept), spaces made hyphens."""
    return re.sub(r"[^a-z0-9 -]", "", heading.strip().lower()).replace(" ", "-")


def test_how_each_task_was_read_lands_on_the_heading_over_the_paragraph_that_gives_the_reading():
    for number, opening, holds in ((2, "The contest's task asks to skip \"lots expiring too soon to ship (i.e. within the next 3 weeks)\". ",
                                    ("exactly 21 days", SETTING, WHERE_WE_STAND, "`7c6c1fec`")),
                                   (3, "The readings come from outside IRIS: ", (INTEROPERABILITY,))):
        wanted = HOW_READ[number].split("#", 1)[1].rstrip(")")
        headings = [h for h in re.findall(r"^#{1,6} (.+)$", GUIDE, re.M) if anchor(h) == wanted]
        assert len(headings) == 1, (number, headings)
        heading = re.search(r"^(#{1,6}) " + re.escape(headings[0]) + "$", GUIDE, re.M)
        assert heading.group(1) == "####", heading.group(0)
        assert heading.group(0) in guide_task(number), number
        under = GUIDE[heading.end():].strip().split("\n\n", 1)[0]
        assert under.startswith(opening), under[:80]
        for said in holds:
            assert said in under, (number, said)
        if number == 2:
            assert OTHER_READING.search(under), under[:80]


STATES = ("Run on a real start", "Run under emulation only", "Run in Power BI Desktop on Windows", "Held by a test",
          "Measured", "Estimated", "Not measured", "Not run on a Mac", "Not run")


def verified_rows():
    start = GUIDE.index("\n## What is and is not verified\n")
    end = GUIDE.find("\n## ", start + 1)
    section = GUIDE[start:] if end < 0 else GUIDE[start:end]
    table = [line for line in section.splitlines() if line.startswith("| ")]
    assert table[0] == "| What | State | Basis |", table[0]
    return [[cell.strip() for cell in line.strip().strip("|").split(" | ")] for line in table[1:]]


def test_the_guide_says_what_is_and_is_not_verified_and_the_readmes_limits_link_it():
    rows = verified_rows()
    for what, state, basis in rows:
        assert state.startswith(STATES), (what, state)
        assert basis, what
    states = " ".join(state for _, state, _ in rows)
    for kind in ("Run on a real start", "Held by a test", "Measured", "Not run on a Mac", "Not run"):
        assert kind in states, kind
    limits = README[README.index("\n## Limits\n"):README.index("\n## ", README.index("\n## Limits\n") + 1)]
    assert "](https://github.com/MxSalata/contrast/blob/main/docs/JUDGES.md#what-is-and-is-not-verified)" in limits


def test_the_readmes_step_7_starts_where_the_guides_does_with_see_the_shortage_before_record_receipt():
    readme = [line for line in README.splitlines() if line.startswith("| 7 | ")]
    assert len(readme) == 1, readme
    presses = readme[0].strip().strip("|").split(" | ")[2]
    assert presses.startswith("**See the shortage**, then **Record receipt** on the 117 packs' row, "), presses[:80]
    start = GUIDE.index("| Step | Press | Look for | Check in the product's own pages |")
    guide = [line for line in GUIDE[start:].splitlines() if line.startswith("| 7. ")][0].split(" | ")[1]
    assert guide.index("**See the shortage**") < guide.index("**Record receipt**"), guide[:120]
