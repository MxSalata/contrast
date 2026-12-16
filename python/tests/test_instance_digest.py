"""The instance test of the engine's wrapper holds the plan digest of the Friday snapshot.

The ObjectScript class Contrast.Test.Engine checks that the first base plan an instance publishes
has the plan digest that the engine gives here for F3, and it keeps that digest as the parameter
F3PLANDIGEST. This test reads the parameter from the class text and holds it to the engine's own
answer for the same input, so the two sides cannot drift apart unseen.
"""

import re

from conftest import ROOT, answer_result, plan_answer

ENGINE_TEST_CLASS = ROOT / "tests" / "instance" / "cls" / "Contrast" / "Test" / "Engine.cls"
# A declaration of the parameter, whatever follows its name on the line.
DECLARATION = re.compile(r"^[ \t]*Parameter[ \t]+F3PLANDIGEST\b(?P<rest>.*)$", re.MULTILINE)
# The rest of the line of a declaration that gives the value as a quoted string.
QUOTED_VALUE = re.compile(r"[ \t]*=[ \t]*\"(?P<value>[^\"]*)\"[ \t]*;[ \t]*")
# A whole SHA-256 digest in lower-case hex, never a shortened one.
FULL_DIGEST = re.compile(r"[0-9a-f]{64}")


def declared_digest():
    """The value of F3PLANDIGEST in the class text; the test fails with a plain line if it is not there once."""
    assert ENGINE_TEST_CLASS.is_file(), "the instance test class is missing: " + str(ENGINE_TEST_CLASS.relative_to(ROOT))
    text = ENGINE_TEST_CLASS.read_text(encoding="utf-8")
    declarations = DECLARATION.findall(text)
    assert declarations, ("the parameter F3PLANDIGEST is absent from "
                          + str(ENGINE_TEST_CLASS.relative_to(ROOT)) + ": the instance test holds no plan digest of F3")
    assert len(declarations) == 1, "F3PLANDIGEST is declared " + str(len(declarations)) + " times, not once"
    value = QUOTED_VALUE.fullmatch(declarations[0])
    assert value, "F3PLANDIGEST is not declared as one quoted string: " + declarations[0].strip()
    return value.group("value")


def test_the_instance_test_holds_the_plan_digest_of_f3(f3, plan_f3):
    declared = declared_digest()
    assert FULL_DIGEST.fullmatch(declared), ("F3PLANDIGEST is not a whole digest of 64 lower-case hex characters: "
                                             + repr(declared))
    engine = plan_f3["planDigest"]
    assert FULL_DIGEST.fullmatch(engine), "the engine's planDigest of F3 is not a whole digest: " + repr(engine)
    # The shared plan of F3 is the engine's answer for the fixture f3, computed again here.
    assert answer_result(plan_answer(f3))["planDigest"] == engine, "the engine gives F3 two plan digests"
    assert declared == engine, ("F3PLANDIGEST is " + declared + " but the engine's planDigest of F3 is " + engine)
