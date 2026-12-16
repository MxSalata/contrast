"""The README's count of the API's calls, held to the description.

The README says how many calls the instance's description lists and which OpenAPI version it is written in. Both are
read here from docs/api/openapi.yaml, so a call added to the description without the README fails.
"""

import json
import re
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
YAML = (ROOT / "docs" / "api" / "openapi.yaml").read_text(encoding="utf-8")
README = (ROOT / "README.md").read_text(encoding="utf-8")


def operations():
    """The operations under `paths:`: a path is indented two spaces and each of its methods four."""
    paths = YAML[YAML.index("\npaths:\n"):]
    following = re.search(r"\n[a-z]", paths[1:])
    paths = paths[:following.start() + 1] if following else paths
    return len(re.findall(r"^    (?:get|post|put|delete|patch):", paths, re.M))


def test_the_readme_counts_the_calls_of_the_description():
    count = operations()
    assert count > 0
    version = ".".join(re.search(r"^openapi: [\"']?(\d+\.\d+)", YAML, re.M).group(1).split(".")[:2])
    assert "the API's description, OpenAPI %s, %d calls" % (version, count) in README
    stated = json.loads((ROOT / "docs" / "facts.json").read_text(encoding="utf-8"))["facts"]["api_operations"]["stated"]
    assert stated == count
