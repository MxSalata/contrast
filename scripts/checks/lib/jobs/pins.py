"""Job pins: every list of the settings agrees with docs/SETTINGS.md, and a release tag is pinned.

On every push:
  - .env.example lists every setting of docs/SETTINGS.md in the table's order, each commented out with its default and
    each secret with no value; below CONTRAST_AI_KEY it shows one example block for each provider and model that
    src/Contrast/AI/Budget.cls prices (the test double aside), in that order, each with an empty key;
  - the contrast service of docker-compose.yml passes every setting in the same order, each as ${NAME:-};
  - every default docker-compose.yml writes for a setting (${NAME:-default}) is the table's default, and every setting it
    names is in the table;
  - the settings of the table under the heading REPORT_HEADING are the report's own: docker-compose.yml names none of
    them, docker-compose.report.yml names every one, writes each default the table gives, passes the instance only
    settings of that table, each as ${NAME:-}, and names no other setting;
  - every image digest written in docker-compose.yml is a full SHA-256.
On a release tag, also:
  - both image references in docker-compose.yml carry a digest;
  - no tracked file holds an image digest placeholder;
  - the version in module.xml, and the API's version in docs/api/openapi.yaml, are the tag's.

The tag is GITHUB_REF_NAME when GITHUB_REF_TYPE is "tag", else CONTRAST_PINS_TAG when set, else a tag on HEAD.
Run from the repository root: python3 -I scripts/checks/lib/jobs/pins.py. Exit 0 when every check passes.
"""
import json
import os
import re
import subprocess
import sys

ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), "..", "..", "..", ".."))
SELF = os.path.relpath(os.path.abspath(__file__), ROOT)
IMAGE_SETTINGS = ("CONTRAST_IMAGE", "CONTRAST_GATEWAY_IMAGE")
BUDGET = "src/Contrast/AI/Budget.cls"
EXAMPLE_NAMES = ("CONTRAST_AI_PROVIDER", "CONTRAST_AI_MODEL", "CONTRAST_AI_KEY")
REPORT_HEADING = "## The SQL port for an external report"
REPORT_COMPOSE = "docker-compose.report.yml"
DIGEST = re.compile(r"@sha256:([0-9a-f]{64})(?![0-9a-zA-Z])")

failures = 0


def ok(text):
    print("ok    " + text)


def bad(text):
    global failures
    failures += 1
    print("FAIL  " + text)


def note(text):
    print("note  " + text)


def read(path):
    with open(os.path.join(ROOT, path), encoding="utf-8") as f:
        return f.read()


def settings_table():
    """The rows of docs/SETTINGS.md as (name, default with Docker, secret, report), in the table's order.

    A row may name several settings ("`A`, `B`"), with one default each ("`80`, `3`, `180`") or one for all ("empty").
    A default that differs by route ("`1` with Docker, `0` with IPM") gives the Docker one, the route of .env.example and
    docker-compose.yml. A row under the heading REPORT_HEADING is the report's own (report True).
    """
    rows = []
    report = False
    for line in read("docs/SETTINGS.md").splitlines():
        if line.startswith("## "):
            report = line.strip() == REPORT_HEADING
        cells = [c.strip() for c in line.strip().strip("|").split("|")]
        if len(cells) < 2 or not cells[0].startswith("`CONTRAST_"):
            continue
        secret = "(secret)" in cells[0]
        names = re.findall(r"`(CONTRAST_[A-Z0-9_]+)`", cells[0])
        cell = cells[1]
        if cell.startswith("empty"):
            defaults = [""] * len(names)
        elif " with Docker" in cell:
            defaults = re.findall(r"`([^`]*)` with Docker", cell)
        else:
            defaults = re.findall(r"`([^`]*)`", cell)
        if len(defaults) != len(names):
            bad("docs/SETTINGS.md: the row of %s gives %d defaults for %d settings" % (", ".join(names), len(defaults), len(names)))
            continue
        rows.extend((n, d, secret, report) for n, d in zip(names, defaults))
    return rows


def check_table(table):
    names = [n for n, _, _, _ in table]
    if not names:
        bad("docs/SETTINGS.md: no setting found in the table")
        return False
    dupes = sorted({n for n in names if names.count(n) > 1})
    if dupes:
        bad("docs/SETTINGS.md: named more than once: " + ", ".join(dupes))
    ok("docs/SETTINGS.md: %d settings, %d of them secret, %d of them the report's own"
       % (len(names), sum(1 for t in table if t[2]), sum(1 for t in table if t[3])))
    return not dupes


def env_example(table):
    path = ".env.example"
    if not os.path.isfile(os.path.join(ROOT, path)):
        bad(path + ": missing")
        return
    listed, examples = [], []
    in_example = False
    for number, raw in enumerate(read(path).splitlines(), 1):
        line = raw.strip()
        if not line:
            in_example = False
            continue
        if line.startswith("# Example:"):
            in_example = True
            examples.append({"at": len(listed), "lines": []})
            continue
        m = re.match(r"^(#\s*)?(CONTRAST_[A-Z0-9_]+)=(.*)$", line)
        if not m:
            continue
        if not m.group(1):
            bad("%s line %d: %s is set, not commented out" % (path, number, m.group(2)))
        entry = (m.group(2), m.group(3), number)
        (examples[-1]["lines"] if in_example else listed).append(entry)

    want = [n for n, _, _, _ in table]
    got = [n for n, _, _ in listed]
    if got == want:
        ok("%s: every setting, in the table's order" % path)
    else:
        missing = [n for n in want if n not in got]
        extra = [n for n in got if n not in want]
        if missing:
            bad("%s: missing %s" % (path, ", ".join(missing)))
        if extra:
            bad("%s: not in docs/SETTINGS.md: %s" % (path, ", ".join(extra)))
        if not missing and not extra:
            bad("%s: the order differs from the table's (first difference: %s)"
                % (path, next(g for g, w in zip(got, want) if g != w)))

    defaults = {n: (d, s) for n, d, s, _ in table}
    wrong = []
    for name, value, number in listed:
        if name not in defaults:
            continue
        default, secret = defaults[name]
        if secret and value:
            bad("%s line %d: the secret %s has a value" % (path, number, name))
        elif value != default:
            wrong.append("%s=%s (the table: %s)" % (name, value, default or "empty"))
    if wrong:
        bad("%s: defaults differ: %s" % (path, "; ".join(wrong)))
    else:
        ok("%s: every default as in the table, secrets with no value" % path)

    key_at = next((i + 1 for i, (n, _, _) in enumerate(listed) if n == "CONTRAST_AI_KEY"), None)
    providers = []
    for block in examples:
        names = tuple(n for n, _, _ in block["lines"])
        values = {n: v for n, v, _ in block["lines"]}
        first = block["lines"][0][2] if block["lines"] else "?"
        if names != EXAMPLE_NAMES:
            bad("%s line %s: an example block names %s, not %s" % (path, first, ", ".join(names) or "nothing", ", ".join(EXAMPLE_NAMES)))
            continue
        if block["at"] != key_at:
            bad("%s line %s: an example block is not directly below CONTRAST_AI_KEY" % (path, first))
        if values["CONTRAST_AI_KEY"]:
            bad("%s line %s: an example block holds a key" % (path, first))
        providers.append("%s/%s" % (values["CONTRAST_AI_PROVIDER"], values["CONTRAST_AI_MODEL"]))
    priced = priced_models()
    if priced is None:
        return
    if providers == priced:
        ok("%s: one example block for each model Contrast prices (%s), with no key" % (path, ", ".join(providers)))
    else:
        bad("%s: example blocks for %s, want the models Contrast prices: %s"
            % (path, ", ".join(providers) or "none", ", ".join(priced) or "none"))


def priced_models():
    """The provider/model pairs that the PRICES parameter of BUDGET lists, in its order, the test double aside: the
    only models a key can make Contrast ask, so the only ones an example may offer."""
    m = re.search(r'^Parameter PRICES = "(.*)";\s*$', read(BUDGET), re.M)
    if not m:
        bad("%s: no PRICES parameter" % BUDGET)
        return None
    try:
        prices = json.loads(m.group(1).replace('""', '"'))
    except ValueError as e:
        bad("%s: PRICES is not JSON: %s" % (BUDGET, e))
        return None
    return [k for k in prices if not k.startswith("stub/")]


def service_environment(text, service):
    """The environment lines of one service of docker-compose.yml, as (name, value), read by indentation."""
    lines = text.splitlines()
    out, state, svc_indent, env_indent = [], "find_services", None, None
    for raw in lines:
        if not raw.strip() or raw.lstrip().startswith("#"):
            continue
        indent = len(raw) - len(raw.lstrip())
        stripped = raw.strip()
        if state == "find_services":
            if indent == 0 and stripped == "services:":
                state = "find_service"
        elif state == "find_service":
            if indent == 0:
                break
            if stripped == service + ":":
                state, svc_indent = "in_service", indent
        elif state == "in_service":
            if indent <= svc_indent:
                break
            if stripped == "environment:":
                state, env_indent = "in_env", indent
        elif state == "in_env":
            if indent <= env_indent:
                if indent <= svc_indent:
                    break
                state = "in_service"
                continue
            m = re.match(r"^-?\s*([A-Za-z_][A-Za-z0-9_]*)\s*[:=]\s*(.*)$", stripped)
            if m:
                out.append((m.group(1), m.group(2).strip().strip("'\"")))
    return out


def compose(table, on_tag):
    path = "docker-compose.yml"
    if not os.path.isfile(os.path.join(ROOT, path)):
        bad(path + ": missing")
        return
    text = read(path)
    defaults = {n: d for n, d, _, report in table if not report}
    want = [n for n, _, _, report in table if not report]
    own = sorted({n for n, _, _, report in table if report} & set(re.findall(r"\$\{(CONTRAST_[A-Z0-9_]+)", text)))
    if own:
        bad("%s: names settings of the report's own file: %s" % (path, ", ".join(own)))

    env = [(n, v) for n, v in service_environment(text, "contrast") if n.startswith("CONTRAST_")]
    got = [n for n, _ in env]
    if got == want:
        ok("%s: service contrast passes every setting, in the table's order" % path)
    else:
        missing = [n for n in want if n not in got]
        extra = [n for n in got if n not in want]
        if missing:
            bad("%s: service contrast does not pass %s" % (path, ", ".join(missing)))
        if extra:
            bad("%s: service contrast passes settings not in docs/SETTINGS.md: %s" % (path, ", ".join(extra)))
        if not missing and not extra:
            bad("%s: service contrast passes the settings in another order than the table's" % path)
    not_plain = ["%s: %s" % (n, v) for n, v in env if v != "${%s:-}" % n]
    if not_plain:
        bad("%s: service contrast must pass each setting as ${NAME:-}: %s" % (path, "; ".join(not_plain)))
    else:
        ok("%s: service contrast passes each setting as ${NAME:-}, so an empty value means the default" % path)

    refs = re.findall(r"\$\{(CONTRAST_[A-Z0-9_]+)(:?-)?([^}]*)\}", text)
    unknown = sorted({n for n, _, _ in refs if n not in defaults})
    if unknown:
        bad("%s: names settings not in docs/SETTINGS.md: %s" % (path, ", ".join(unknown)))
    wrong, written = [], {}
    for name, sep, value in refs:
        if name not in defaults or not value:
            continue
        written.setdefault(name, []).append(value)
        # The table's default as written, or the table's tag with a digest added (an image pinned on a release tag).
        if value != defaults[name] and re.sub(r"@sha256:.*$", "", value) != defaults[name]:
            wrong.append("${%s%s%s} (the table: %s)" % (name, sep, value, defaults[name] or "empty"))
    if wrong:
        bad("%s: defaults differ from the table: %s" % (path, "; ".join(wrong)))
    elif not unknown:
        ok("%s: every default it writes is the table's (%d written)" % (path, sum(len(v) for v in written.values())))

    for m in re.finditer(r"@sha256:[^}\s]*", text):
        if not DIGEST.match(m.group(0)):
            (bad if on_tag else note)("%s: an image digest that is not a full SHA-256: %s" % (path, m.group(0)))
    for name in IMAGE_SETTINGS:
        values = written.get(name, [])
        if not values:
            bad("%s: no default written for %s" % (path, name))
            continue
        pinned = [v for v in values if DIGEST.search(v)]
        if on_tag and len(pinned) != len(values):
            bad("%s: on a release tag %s must carry a digest: %s" % (path, name, ", ".join(values)))
        elif pinned:
            ok("%s: %s pinned by digest %s" % (path, name, DIGEST.search(pinned[0]).group(1)[:12]))
        else:
            note("%s: %s is not pinned by digest; it must be on a release tag" % (path, name))


def report_compose(table):
    """docker-compose.report.yml against the table's report settings."""
    path = REPORT_COMPOSE
    report = [(n, d) for n, d, _, r in table if r]
    if not report:
        bad("docs/SETTINGS.md: no setting under the heading " + REPORT_HEADING)
        return
    if not os.path.isfile(os.path.join(ROOT, path)):
        bad(path + ": missing")
        return
    text = read(path)
    defaults = dict(report)
    refs = re.findall(r"\$\{(CONTRAST_[A-Z0-9_]+)(:?-)?([^}]*)\}", text)
    named = {n for n, _, _ in refs}
    other = sorted(named - set(defaults))
    if other:
        bad("%s: names settings that are not the report's own: %s" % (path, ", ".join(other)))
    missing = [n for n, _ in report if n not in named]
    if missing:
        bad("%s: does not name %s" % (path, ", ".join(missing)))
    wrong = ["${%s%s%s} (the table: %s)" % (n, sep, v, defaults[n] or "empty") for n, sep, v in refs
             if n in defaults and v and v != defaults[n]]
    if wrong:
        bad("%s: defaults differ from the table: %s" % (path, "; ".join(wrong)))
    env = [(n, v) for n, v in service_environment(text, "contrast") if n.startswith("CONTRAST_")]
    not_plain = ["%s: %s" % (n, v) for n, v in env if v != "${%s:-}" % n]
    if not_plain:
        bad("%s: service contrast must pass each setting as ${NAME:-}: %s" % (path, "; ".join(not_plain)))
    if not (other or missing or wrong or not_plain):
        ok("%s: names every setting of the report's own (%s), each default as in the table, and no other"
           % (path, ", ".join(n for n, _ in report)))


def placeholders():
    """Tracked files that hold an image digest placeholder (a digest that is not a full SHA-256)."""
    listed = git("ls-files", "-z")
    if listed is None:
        return None
    hits = []
    pattern = re.compile(r"@sha256:(?![0-9a-f]{64}(?![0-9a-zA-Z]))\S*|<DIGEST-[A-Z]+>")
    for name in (f for f in listed.split("\0") if f):
        if name == SELF or name.startswith("data/"):
            continue
        try:
            text = read(name)
        except (UnicodeDecodeError, FileNotFoundError, IsADirectoryError):
            continue
        for number, line in enumerate(text.splitlines(), 1):
            if pattern.search(line):
                hits.append("%s line %d" % (name, number))
    return hits


def git(*args):
    """The output of a git command in the tree, or None (and a failure) when it fails: a check that cannot read the
    tree's state must not pass as if the tree were not on a tag."""
    run = subprocess.run(["git", "-C", ROOT] + list(args), capture_output=True, text=True)
    if run.returncode != 0:
        bad("git %s failed: %s" % (" ".join(args), (run.stderr.strip().splitlines() or ["no message"])[0]))
        return None
    return run.stdout


def release_tag():
    if os.environ.get("GITHUB_REF_TYPE") == "tag":
        return os.environ.get("GITHUB_REF_NAME", "")
    if os.environ.get("CONTRAST_PINS_TAG"):
        return os.environ["CONTRAST_PINS_TAG"]
    tags = git("tag", "--points-at", "HEAD")
    if tags is None:
        return None
    tags = tags.split()
    return tags[0] if tags else ""


def versions(tag):
    want = tag[1:] if re.match(r"^v\d", tag) else tag
    try:
        m = re.search(r"<Version>\s*([^<\s]+)\s*</Version>", read("module.xml"))
    except FileNotFoundError:
        m = None
        bad("module.xml: missing")
    if m:
        (ok if m.group(1) == want else bad)("module.xml: version %s, the tag %s" % (m.group(1), tag))
    elif os.path.isfile(os.path.join(ROOT, "module.xml")):
        bad("module.xml: no <Version>")
    try:
        api = re.search(r"^info:\n(?:[ ]+.*\n)*?[ ]+version:\s*['\"]?([^'\"\s]+)", read("docs/api/openapi.yaml"), re.M)
    except FileNotFoundError:
        api = None
    if api:
        (ok if api.group(1) == want else bad)("docs/api/openapi.yaml: info.version %s, the tag %s" % (api.group(1), tag))
    else:
        bad("docs/api/openapi.yaml: no info.version")


def main():
    os.chdir(ROOT)
    tag = release_tag()
    if tag is None:
        print("pins: 1 failed")
        return 1
    print("pins: " + ("release tag " + tag if tag else "not a release tag"))
    table = settings_table()
    if check_table(table):
        env_example(table)
        compose(table, bool(tag))
        report_compose(table)
    if tag:
        hits = placeholders()
        if hits is None:
            pass
        elif hits:
            bad("image digest placeholders on a release tag: " + ", ".join(hits))
        else:
            ok("no tracked file holds an image digest placeholder")
        versions(tag)
    if failures:
        print("pins: %d failed" % failures)
        return 1
    print("pins: every check passed")
    return 0


if __name__ == "__main__":
    sys.exit(main())
