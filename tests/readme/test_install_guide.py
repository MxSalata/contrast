"""The install guide's package-manager route, in the order a reader runs it.

A reader runs the commands in the order they are printed. The section opens with the short way for a fresh container
of the product's image: every line in the order it is run, each with the copy's real path, the checksum run where the
install reads the installer, and the check last. On a fresh instance the install needs the option that lets it download
and load the contest's data, so the first install command of the steps carries it. The README prints that same line,
after it says what the route gives first (IPM and a copy the instance's user can write to), and both documents name the
same next step, the check.
"""

import re
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
GUIDE = (ROOT / "docs" / "INSTALL.md").read_text(encoding="utf-8")
README = (ROOT / "README.md").read_text(encoding="utf-8")
WHOLE = GUIDE[GUIDE.index("\n## With IPM, into an existing instance\n"):GUIDE.index("\n## If it does not start\n")]
SHORT = "**A fresh container of the product's image, the short way.**"
BOX = WHOLE[WHOLE.index(SHORT):WHOLE.index("Contrast calls the product's REST API")]
ROUTE = WHOLE.replace(BOX, "")
COPY = "/home/irisowner/contrast-main/"


LINK = "docs/INSTALL.md#with-ipm-into-an-existing-instance"


def loads(text):
    return re.findall(r'^zpm "load [^"]*"$', text, re.M)


def readme_section():
    start = README.index("\n## Install with IPM\n")
    return README[start:README.index("\n## ", start + 1)]


def test_the_first_install_command_loads_the_data():
    first = loads(ROUTE)[0]
    assert first.endswith(' -Dload=1"'), first
    assert loads(README) == [first], loads(README)
    section = readme_section()
    assert "```text\n" + first + "\n```" in section, section
    assert section.index(LINK) < section.index(first)


def test_no_line_to_paste_changes_the_package_registries():
    """`zpm "enable -community"` deletes every package registry an instance lists, so it is in no block of lines to
    paste, in the route or in the README; the route says how to tell that IPM is there, adds it from the repository's
    own installer, and says what that command does before it names it."""
    for text in (ROUTE, README):
        assert not re.search(r'^\s*zpm "enable -community"\s*$', text, re.M)
    assert re.search(r'^zpm "version"$', ROUTE, re.M)
    assert re.search(r'^zpm "enable -map -globally"$', ROUTE, re.M)
    assert ROUTE.index("repo -delete-all") < ROUTE.index("s version=")
    assert re.findall(r'^zpm "[^"]*"$', README, re.M) == loads(ROUTE)[:1] and LINK in README


def test_an_instance_with_ipm_in_sys_runs_the_mapping_line():
    """With IPM in `%SYS` only, `zpm "version"` already lists `SC` (`Installed In: %SYS`), and the install in `SC`
    stops with `User defined document 'contrast.ZPM' not supported` until `zpm "enable -map -globally"` has run. So
    the route never sends a reader past step 1 because `SC` is listed: an answer for `%SYS` leads to the mapping
    line."""
    step = ROUTE[ROUTE.index("**1. Add IPM**"):ROUTE.index("The lines below load the installer")]
    assert "skip this step" not in step
    assert "If `SC` is among them" not in step
    assert "If it answers for `%SYS`, IPM is there: run only the last line below, `zpm \"enable -map -globally\"`, in `%SYS`." in step
    assert "`SC` is listed with `Installed In: %SYS` even before that line" in step


def test_the_copy_comes_first_and_must_be_writable():
    """With -Dload=1 the install downloads the data files into the copy, so the route says before its first command
    that the instance's user must be able to write there, gives the copy line for the organisers' setup and for any
    other container, and the line that hands a copy made another way to that user."""
    copy = ROUTE.index("**First, put a copy of the repository where the instance's user can write.**")
    first_command = ROUTE.index('zpm "version"')
    assert copy < ROUTE.index("docker compose exec sco bash -c \"curl -sSL") < first_command
    assert copy < ROUTE.index("docker exec <container> bash -c \"curl -sSL") < first_command
    assert copy < ROUTE.index("docker cp contrast <container>:/home/irisowner/contrast-main\n") < first_command
    assert copy < ROUTE.index("docker exec -u root <container> chown -R irisowner /home/irisowner/contrast-main\n") < first_command
    assert "Keep the copy in place while Contrast is installed" in ROUTE[copy:first_command]


def test_the_short_way_comes_first_with_every_line_in_the_order_it_is_run():
    assert WHOLE.index(SHORT) < WHOLE.index("**What it changes in the product**") < WHOLE.index("**1. Add IPM**")
    order = ["docker exec <container> bash -c \"curl -sSL", "docker cp contrast <container>:" + COPY.rstrip("/"),
             "docker exec -u root <container> chown -R irisowner " + COPY.rstrip("/"),
             "docker exec <container> bash -c \"cd " + COPY + "vendor/ipm && sha256sum -c zpm-0.10.10.xml.sha256\"",
             "docker exec -it <container> iris session iris", 'zn "%SYS"',
             'do $system.OBJ.Load("' + COPY + 'vendor/ipm/zpm-0.10.10.xml","c-d")', 'zpm "enable -map -globally"', 'zn "SC"',
             'zpm "load ' + COPY + ' -Dload=1"', "do ##class(Contrast.Setup).Verify()", "Keep the copy in place"]
    at = [BOX.index(line) for line in order]
    assert at == sorted(at), order
    assert "/path/to/" not in BOX


def test_the_checksum_says_where_it_runs():
    step = ROUTE[ROUTE.index("Check the installer first"):ROUTE.index("Then, in an IRIS terminal")]
    assert "docker exec <container> bash -c \"cd " + COPY + "vendor/ipm && sha256sum -c zpm-0.10.10.xml.sha256\"" in step
    assert "In a clone on your machine, from the repository's folder" in step


def test_the_route_says_how_long_it_takes_and_where_readiness_is():
    assert "**How long it takes.**" in ROUTE
    assert "http://<host>:<port>/contrast/api/v1/health/ready" in ROUTE
    passwords = ROUTE[ROUTE.index("**The passwords of this route.**"):ROUTE.index("**To remove it**")]
    assert "On a fresh container of the product's image, `SuperUser` still has the image's public default password" in passwords
    assert "choose a new password at the first sign-in" in passwords


def test_the_check_is_the_next_step_in_both_documents():
    install = ROUTE.index("**2. Install Contrast**")
    check = ROUTE.index("do ##class(Contrast.Setup).Verify()")
    wait = ROUTE.index("do ##class(Contrast.Setup).Wait()")
    assert install < check < wait
    assert "do ##class(Contrast.Setup).Verify()" in README
    assert "Contrast.Setup).Wait()" not in README


def test_the_route_says_where_its_passwords_are():
    assert '$system.Util.ManagerDirectory()_"contrast/users.txt"' in ROUTE
    source = (ROOT / "src" / "Contrast" / "Stage" / "Code.cls").read_text(encoding="utf-8")
    assert 'NormalizeDirectory("contrast", $SYSTEM.Util.ManagerDirectory()) _ "users.txt"' in source


def test_the_guide_and_the_readme_say_what_the_start_command_ends_on():
    """`docker compose up -d --wait` ends on lines that read Healthy and prints no address; the address is in the
    start's log and in the documents."""
    docker = GUIDE[GUIDE.index("\n## With Docker\n"):GUIDE.index("\n### The six stages of the first start\n")]
    assert "The start command itself prints no address: it ends with lines that read `Healthy`" in docker
    assert "a line for each container that keeps running (`contrast-init`, which prepares the volumes and stops, reads `Exited`)" in docker
    assert "the last line of the start names the address" not in GUIDE
    ends = README.index("docker compose up -d --wait\n# once it ends on Healthy lines, open http://localhost:8080/contrast/\n```")
    opened = README.index("```\n\nOpen <http://localhost:8080/contrast/> in a browser.\n")
    quiet = README.index("\n- **A long build log, then quiet after the last `Waiting` line?** A minute or more with nothing new is normal. ")
    assert ends < opened < quiet
    # The README leaves the build's log and the line that prints the address to this guide.
    assert "it prints several hundred lines of the images' build, most of them starting `#`" in docker
    assert 'docker compose logs --follow --no-log-prefix contrast | grep "^contrast "' in docker
    windows = GUIDE[GUIDE.index("\n### On Windows, on Docker Desktop, or with many CPUs\n"):GUIDE.index("\n### The six stages of the first start\n")]
    for said in ("`$env:CONTRAST_WEB_PORT=8090; docker compose up -d --wait`", "`findstr /B /C:\"contrast \"` in place of `grep \"^contrast \"`",
                 "On Docker Desktop the start takes a few minutes.", "`COMPOSE_FILE=docker-compose.yml:docker-compose.cores.yml` in `.env`"):
        assert said in windows, said
    assert "After its last `Waiting` line it may print nothing for a minute or more; that is normal." in docker


def state_of(text, what):
    """The second cell of the one table row whose first cell is `what`."""
    rows = [line for line in text.splitlines() if line.startswith("| " + what + " |")]
    assert len(rows) == 1, (what, rows)
    return rows[0].split("|")[2].strip()


def test_the_table_of_claims_names_the_package_only_once_an_install_by_name_has_run():
    """The table of claims holds only what the tree it is pushed with has earned. The package's row asks for the
    package published to the community registry and one install by its name, so it stands only once the install guide
    and the judges' guide both record that install; until then the README gives the install from a copy of the
    repository. When the row stands, it links the module file, the README's section and the route, and names the
    install by name and what the check prints last, as the route does."""
    judges = (ROOT / "docs" / "JUDGES.md").read_text(encoding="utf-8")
    by_name = "install by name from the community package registry"
    has_run = (not state_of(GUIDE, "An " + by_name).startswith("Not ")
               and not state_of(judges, "The " + by_name).startswith("Not "))
    rows = [line for line in README.splitlines() if line.startswith("| IPM Package Deployment |")]
    assert len(rows) == (1 if has_run else 0), (has_run, [row[:60] for row in rows])
    for row in rows:
        for target in ("https://github.com/MxSalata/contrast/blob/main/module.xml",
                       "https://github.com/MxSalata/contrast#install-with-ipm",
                       "https://github.com/MxSalata/contrast/blob/main/" + LINK):
            assert "](" + target + ")" in row, target
        assert 'zpm "install contrast' in row
        assert "`Contrast is installed and ready`" in row and "Contrast is installed and ready" in ROUTE
    assert "\n## Install with IPM\n" in README and (ROOT / "module.xml").is_file()


BY_NAME = 'zpm "install contrast -Dload=1"'
FOLDER = "`ipm/contrast/<version>/` in the instance's data directory"


def test_the_install_by_name_is_recorded_as_run_with_its_command_in_both_guides():
    """The install by name from the community registry has run on a fresh container of the product's image, so the
    install guide's row of what was tested gives the command and what was seen, and the judges' guide's row gives the
    same command, then the check."""
    tested = [line for line in GUIDE.splitlines() if line.startswith("| An install by name from the community package registry |")]
    assert len(tested) == 1, tested
    cells = [cell.strip() for cell in tested[0].strip().strip("|").split(" | ")]
    assert cells[1].startswith("A fresh container of the product's image, ") and "`" + BY_NAME + "`" in cells[1], cells[1]
    assert "`Verify`" in cells[1] and '`zpm "test contrast -only"`' in cells[1] and cells[2] == "Ready", cells
    judges = (ROOT / "docs" / "JUDGES.md").read_text(encoding="utf-8")
    assert state_of(judges, "The install by name from the community package registry") == "Run on a real start"
    row = next(line for line in judges.splitlines() if line.startswith("| The install by name from the community package registry |"))
    assert "`" + BY_NAME + "`, then `Verify`" in row, row


def test_the_readme_gives_the_load_from_a_copy_and_its_table_the_install_by_name_then_the_check():
    """The README prints one line to paste, the load from a copy; the install by name, the same command the route gives
    on a line of its own, is in the IPM row of its table of technologies, before the check that it worked."""
    assert re.search("^" + re.escape(BY_NAME) + "$", ROUTE, re.M)
    section = readme_section()
    assert "```text\n" + loads(ROUTE)[0] + "\n```" in section, section
    row = next(line for line in README.splitlines() if line.startswith("| IPM Package Deployment |"))
    assert row.index("`" + BY_NAME + "`") < row.index("`do ##class(Contrast.Setup).Verify()`"), row


def by_name_step():
    """The paragraph right after the route's block for the install by name."""
    block = "```text\n" + BY_NAME + "\n```\n\n"
    start = ROUTE.index(block) + len(block)
    return ROUTE[start:ROUTE.index("\n\n", start)]


def test_the_install_by_name_says_it_needs_no_copy_and_where_its_folder_is():
    """The copy of the repository is the load's: an install by name reads the package IPM downloaded into its own
    folder, which also takes the data files and holds the engine's Python code, and that folder is what the unit tests
    load from and what stays after an uninstall."""
    step = by_name_step()
    assert "An install by name needs no copy of the repository: IPM downloads the package into a folder of its own, " + FOLDER in step, step
    assert "The contest's data files are downloaded into that folder's `data/dataset/`" in step, step
    assert "the allocation engine's Python code is read from its `python/`" in step, step
    tests = ROUTE[ROUTE.index('zpm "test contrast -only"'):]
    assert "loads the core suite (`tests/core/`) from your copy, or after an install by name from the package's own folder," in tests
    remove = ROUTE[ROUTE.index("**To remove it**"):]
    remove = remove[:remove.index("\n\n")]
    assert "After an install by name, the package's own folder stays as well, with the data files in it: " + FOLDER + "." in remove


def test_the_start_section_says_what_a_later_start_keeps_and_what_it_needs():
    """What a returning reader meets: the port typed before the start line lasts for that command, a second copy takes
    over the first unless it has a project name of its own, a ZIP starts as the clone does, a later start without
    internet needs a start that builds nothing, and the check after an update asks for Reset."""
    starts = GUIDE[GUIDE.index("\n### Start again, stop, update, remove\n"):GUIDE.index("\n## With IPM, into an existing instance\n")]
    fails = GUIDE[GUIDE.index("\n## If it does not start\n"):GUIDE.index("\n## Supported platforms\n")]
    platforms = GUIDE[GUIDE.index("\n## Supported platforms\n"):]
    assert "holds the port for that command alone" in fails
    assert "A line in `.env` keeps the port for every later start." in fails
    assert "`header key \"x-docker-expose-session-sharedkey\" contains value with non-printable ASCII characters`" in fails
    assert "Clone into a folder with a plain name" in fails
    assert "needs no internet access" not in GUIDE
    for said in ("`docker compose up -d --wait --no-build`", "`docker compose start`", "`failed to resolve source metadata`"):
        assert said in platforms, said
    assert "takes over the first copy's containers and data" in starts
    assert "CONTRAST_WEB_PORT=8090 docker compose -p contrast2 up -d --wait" in starts
    assert "give the same `-p` to every later command for that copy" in starts
    for said in ("`contrast-main`", "`bash scripts/preflight.sh`", "`bash scripts/verify.sh`", "`Permission denied`"):
        assert said in starts, said
    assert "`contrast stage code done 19s the build changed: application loaded again, data kept`" in starts
    assert "press **Reset this workspace**, then run it again" in starts
