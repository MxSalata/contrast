# Developing Contrast

How the repository is built, tested and changed, and a first call to the API. How the parts fit together is in [ARCHITECTURE.md](ARCHITECTURE.md).

## Before you start

You need Docker with Compose 2.24 or later. The tests also need Python 3.12 or later, and the page's checks Node 22 with npm 10.9.

From the repository's root, once:

```shell
python3 -I python/contrast_dataset/fetch.py data/dataset --route hand
python3 -m venv .venv
. .venv/bin/activate
pip install pytest==9.2.0
```

- The first line downloads the contest's 17 data files into `data/dataset/` and checks each against `data/dataset/SHA256SUMS`. Every suite but Documents reads them; without them the engine's tests stop at once, with a line that gives this command.
- The other lines put pytest 9.2.0, the version the checks use, in a folder of its own, `.venv/`, which git ignores. In a new terminal, run `. .venv/bin/activate` again before a test command.
- Node 22 comes from <https://nodejs.org/>. `nvm install` in `web/` takes the same version, from `web/.nvmrc`. Node's own installer brings npm 10.9. `npm ci` refuses an older npm, such as 9.2: run `npx -y npm@10.9 ci --no-audit --no-fund` in its place.
- With no Node installed, the page's commands run in the image the page's own checks use. These lines are for a Linux or macOS shell (`$(id -u)` and `$PWD` are not PowerShell's). From the repository's root, with the command of your choice at the end (here `npm ci --no-audit --no-fund`); what it writes belongs to you:

  ```shell
  docker run --rm --user "$(id -u):$(id -g)" -e HOME=/tmp -v "$PWD":/src -w /src/web node:22.23.4-bookworm-slim npm ci --no-audit --no-fund
  ```

  That line runs the page's checks and builds, but not the development server (`npm run dev`, under How a change reaches a running instance): its address would be inside the container. On Linux, the same image serves it on Docker's host network, at `http://localhost:5173/contrast/` (`npm run dev -- --port 5174` for another port); elsewhere, run it with Node on your machine:

  ```shell
  docker run --rm --network host --user "$(id -u):$(id -g)" -e HOME=/tmp -e CONTRAST_URL=http://localhost:8080 -v "$PWD":/src -w /src/web node:22.23.4-bookworm-slim npm run dev
  ```

The page and the curl lines below use port 8080. For another port, put a line such as `CONTRAST_WEB_PORT=8090` in a file named `.env` beside `docker-compose.yml` (the install guide's [Settings](https://github.com/MxSalata/contrast/blob/main/docs/INSTALL.md#settings)); the start's log then ends with a line that names the address (Build and start, below), and the curl lines take that port.

A second copy beside the first, such as a change you try while `main` keeps running in another folder, needs a name of its own as well as a port, both in its `.env`:

```text
COMPOSE_PROJECT_NAME=contrast2
CONTRAST_WEB_PORT=8090
```

It then has its own containers, volumes and network. Both copies build the same image names, `mxsalata/contrast` and the others, and every start builds its own tree first, so each copy runs its own code.

## Where things are

| Folder | What it holds |
|---|---|
| `src/Contrast/` | The ObjectScript classes, package `Contrast` (the IPM module's sources, `module.xml`) |
| `late/Contrast/Cube/` | The two cubes over product records, compiled once the custom attributes they read exist |
| `python/contrast_engine/` | The allocation engine, run inside IRIS through Embedded Python |
| `preload/Contrast/` | The check the package manager runs before an install, which refuses an instance Contrast cannot install on |
| `web/` | The React page; its build, `web/dist/`, is committed and served by IRIS. The words on the page are in `web/src/api/words.ts` and, for a panel's own, in the `words.ts` of its folder under `web/src/panels/` |
| `config/kpi/`, `config/gateway/` | The seven KPI definitions; the web gateway's configuration |
| `data/dataset/`, `data/weather/` | The checksums and licence notice of the contest's 17 files, with a note on downloading them (`python3 -I python/contrast_dataset/fetch.py data/dataset`); the humidity replay, served by the weather container (`config/weather/`) |
| `python/contrast_dataset/` | `fetch.py`, which downloads the contest's data files and checks them, for the image build and for you |
| `vendor/ipm/` | The package manager's installer that the first start loads, with its checksum |
| `docs/` | The guides, the API's description (`docs/api/openapi.yaml`), the pictures, and `facts.json`, which the documents' checks hold every figure of the guides to |
| `scripts/first-start.sh`, `scripts/stages/` | What the container runs at every start |
| `tests/` | `core/` (the unit tests the package manager's test command runs), `instance/` (unit tests run inside IRIS by the checks), `route/` (browser specs), `reference/` (a separate implementation in standard-library Python), `readme/` (the documents' checks) |
| `python/tests/` | The engine's tests |
| `scripts/checks/` | `run.sh`, the one command that runs any check |

## Build and start

From the repository's root, the start line builds the images and starts Contrast:

```shell
docker compose up -d --wait
```

The first start runs six stages (`instance`, `ipm`, `code`, `data`, `workspace`, `product_loop`), each printing one line that starts `contrast `, then a line that says Contrast is ready, with its address, and four lines that start `contrast task`, or a last line that says where it stopped and what to do. To read them:

```shell
docker compose logs --no-log-prefix contrast | grep "^contrast "
```

To stop, to start after a changed setting or a start that stopped, to update, to begin again from clean and to remove everything, use the commands of the install guide's [Start again, stop, update, remove](https://github.com/MxSalata/contrast/blob/main/docs/INSTALL.md#start-again-stop-update-remove).

### Inside the instance

The gateway serves the instance's Management Portal too, at <http://localhost:8080/csp/sys/UtilHome.csp>. Sign in as `SuperUser`, with the password this prints:

```shell
docker compose exec contrast cat /durable/contrast/admin-password.txt
```

An editor reaches the instance through the same port: the gateway passes `/api/atelier/`, the address the InterSystems ObjectScript extension for VS Code calls. Its server is host `localhost`, port 8080, namespace `SC`, user `SuperUser`.

An error's answer carries a `correlationId`. A server error (a 5xx) is logged with the same id as `cid` and what went wrong, in the Interoperability event log of namespace `SC` (Management Portal: Interoperability > View > Event Log) and in the instance's console log. A refused call (a 4xx) is logged at the default level by its `request` line, in the event log only (not the console log): its id as `cid`, the method, the path and the status, without its reason; `CONTRAST_LOG_LEVEL=debug` also gives a `request` line to every read answered without an error. This lists Contrast's error lines in the console log; the line of a server error carries the answer's id as `cid`:

```shell
docker compose exec contrast grep "Contrast: " /durable/iris/mgr/messages.log
```

## How a change reaches a running instance

The image copies the classes, the engine, `web/dist/`, the data and the KPI files into `/opt/contrast/app/`. The first start compiles the classes into the instance's database on the volume, and records each stage as done. A later start checks each done stage and skips it; when the build has changed, it loads the code again.

- **The page.** While you work on it, serve it from the sources. In `web/`, after `npm ci --no-audit --no-fund`, `CONTRAST_URL=http://localhost:8080 npm run dev` starts the development server against the running instance and prints its address, `http://localhost:5173/contrast/`; a saved change shows there within a second, with no build. When you are done, build the page in `web/` with `npm run build`, then run the start line, `docker compose up -d --wait`: IRIS serves the page from the image's `web/dist/` folder, so the start builds the image from the changed tree, and Compose makes the container again from it.
- **The engine.** It is imported from the folder the first start recorded in `^Contrast.Config("pythonPath")`, inside the image's application folder. After a change, run the start line: the start loads the code again, as for a class, and keeps your data.
- **A class.** After git pull, the same start line runs the new code: the start sees that the build changed, loads the code again in about 15 seconds and keeps your data. The same holds after a change of your own. To try a class without a new build, load its folder into the running instance, in under a second.

For a class under `src/Contrast/API/`, from the repository's root:

```shell
docker compose cp src/Contrast/API/. contrast:/tmp/contrast-src/
docker compose exec -T contrast iris session IRIS -U SC
```

and then, at the IRIS prompt:

```
set sc=$system.OBJ.LoadDir("/tmp/contrast-src/","ck-d",.err,1) write !,"LOADED ",+$system.Status.IsOK(sc),! if 'sc { do $system.Status.DisplayError(sc) } halt
```

`LOADED 1` says every class of the folder compiled; after `LOADED 0` the line prints the compile error. The copy line copies the folder's contents (the `/.` at its end), so it can be run again after every change. `iris session` signs in through the operating system as the container's user, with no password.

The checks load their tests, `tests/instance/cls/`, the same way, and copy the reference's figures beside them, which the tests read from `/tmp/contrast-reference/`:

```shell
docker compose cp tests/instance/cls/. contrast:/tmp/contrast-instance-tests/
docker compose cp tests/reference/. contrast:/tmp/contrast-reference/
docker compose exec -T contrast iris session IRIS -U SC
```

and then, at the IRIS prompt:

```
set sc=$system.OBJ.LoadDir("/tmp/contrast-instance-tests/","ck-d",.err,1) write !,"LOADED ",+$system.Status.IsOK(sc),! if 'sc { do $system.Status.DisplayError(sc) } halt
```

## The tests

| Suite | What it tests | The command |
|---|---|---|
| Engine | The allocation rules, the evidence, the effects, the next-lot answer | `pytest -p no:cacheprovider -q -rf python/tests` |
| Reference | The engine against the separate implementation in standard-library Python, on all 504 open orders | `pytest -q python/tests/test_reference.py` |
| Reviewed answers | The separate implementation, over `data/dataset/`, still gives the reviewed answers, and the dataset is unchanged; the job downloads the files first when they are missing | `bash scripts/checks/lib/jobs/reference.sh` |
| Documents | The checks on the README and `docs/` | `pytest -q tests/readme` |
| Page | Types, lint, format, unit tests, the API types, the build | in `web/`, below |
| Core suite | Unit tests inside IRIS, run by the package manager on any installed Contrast: the engine's self-test and the Friday's headline figures | `zpm "test contrast -only"`, [below](#the-core-suite-by-the-package-manager) |
| Running figures | The headline figures of a running Contrast, each beside the separate implementation's | `./scripts/verify.sh`, [below](#a-running-contrast-checked-against-the-reference) |
| Instance and route | Unit tests inside IRIS, and browser specs against a running stack | `./scripts/checks/run.sh`, below; by hand, [one instance test](#one-instance-test-by-hand) and [one browser spec](#one-browser-spec-by-hand) |

Among the documents' checks, `tests/readme/check-line-anchors.py` holds every link to lines of a source file, from the README, `docs/` or a Markdown file they link to, to the member the link names: the range starts on the line that declares it (or is the end of its documentation, just above that line) and lies inside the file. A line anchor it cannot read fails the check too: in a reference-style link or an autolink, in an address with a query, in lower case, or with a column, as in `#L12C1`.

The page's checks, in the order CI runs them, from `web/` (Node 22):

```shell
npm ci --no-audit --no-fund
npm run api:check
npm run brand:check
npm run format:check
npm run lint
npm test
npm run build
npm run check:dist
```

The mock and the page's tests read the contest's data files too (Before you start). `npm test` takes a few minutes.

`npm run dev:mock` serves the page at `/contrast/` on a mock of the API made from `tests/reference/`, with no instance. `CONTRAST_URL=http://localhost:8080 npm run dev` serves it from the sources with the API of a running instance.

### The core suite, by the package manager

`module.xml` declares a suite of native unit tests, `tests/core/`: the class `Contrast.Test.Core.Friday`, a `%UnitTest.TestCase`. It holds the engine's self-test through Embedded Python, the orders due now that are ready and short, what the recommended delivery and the late one would make ready and leave short, the first pack of the late delivery that costs a ready order, and the next lot of gingerbread cookies under both readings of the shelf life's last day. It needs nothing but an installed Contrast, under either value of `CONTRAST_SHELF_LIFE_LAST_DAY`. On the Docker start, from the repository's folder:

```shell
echo 'zpm "test contrast -only"' | docker compose exec -T contrast iris session IRIS -U SC
```

On an install with IPM, in an IRIS terminal in namespace `SC`:

```text
zpm "test contrast -only"
```

The package manager loads the suite from the module's folder and runs it with the instance's own `%UnitTest` manager, in a few seconds. It ends on these lines:

```text
Methods: 5 total, 5 passed, 0 failed
Assertions: 37 total, 37 passed, 0 failed
[SC|contrast]	Test SUCCESS
```

Piped into the terminal as above, the session then prints &lt;ENDOFFILE&gt; and &lt;ERRTRAP&gt;: it closes at the end of its input, and that is not an error. The unit test portal's address it prints is the container's own; on a default start, open `http://localhost:8080/csp/sys/%25UnitTest.Portal.Indices.cls?Index=1&$NAMESPACE=SC` instead and sign in as `SuperUser`.

`-only` runs the tests alone; without it the package manager installs the module again first, then runs them. An install or a start does not load the suite. Once run, its class stays in the instance until the uninstall, outside the package's own count of classes. The tests read the Friday as the start leaves it and change nothing: after a release or a receipt, those that read its figures are skipped with a line that says so, and **Reset this workspace** on the page brings the Friday back.

### A running Contrast, checked against the reference

`./scripts/verify.sh` holds the headline figures of a running Contrast to the separate implementation in `tests/reference/`: the orders due now that are ready and short, what the late delivery and the recommended delivery would make ready and leave short, the last pack of the late delivery that costs no ready order and the first that does, and the next lot of gingerbread cookies under both readings of the shelf life's last day. It reads them from the API (`./scripts/verify.sh http://localhost:8090` for another address), works each out again from the contest's data files under the reading the instance started with, and prints one line for each with PASS or FAIL, what was expected and what the instance answered, then a last line, PASS or FAIL; it exits 1 when a figure differs. It needs python3 and sends GET requests only. The figures are those of a workspace as the start leaves it: after a release or a receipt, **Reset this workspace** on the page first. `python/tests/test_verify.py` holds that a wrong figure fails it.

### The checks runner

`./scripts/checks/run.sh` runs any acceptance check by its id, or every check due by a date. It starts the stacks it needs on your Docker, runs the engine's tests in a pinned container (`contrast-checks-pytest:3.12.3-9.2.0`, built from `scripts/checks/lib/pytest/`) and the route specs in the official Playwright image, then removes its stacks.

```shell
./scripts/checks/run.sh AC-19
./scripts/checks/run.sh --due 2026-12-07
```

- An id is a row of `scripts/checks/ids.tsv`, which lists the tests each id runs: `AC-19` is the answer to **Why not?** for Lakeview Supermarket's order. `--due` runs every id due by that date.
- `--list` prints what would run and runs nothing; `--help` prints every option.
- `AC-19` takes a few minutes. The dated line above takes far longer, since it runs every id due by that date, 20 of them, many on stacks of their own: 33 minutes in one run and 56 in another, both on 12 cores.
- When it ends, a run removes the stacks it started.
- Each id ends `passing`, `failing` or `not built`. The exit status is 0 only when everything that ran passed.
- While it runs, it prints a line with the time as each fixture starts and another when the fixture is up, for example `run.sh: 13:03:27 AC-19: starting fixture F1`. A start takes a few minutes, the first longer, since it builds the images first.
- Each start builds the three images the Compose file names (`mxsalata/contrast`, `mxsalata/contrast-gateway` and `mxsalata/contrast-weather`) under those names, and the run leaves them there: a stack of yours that uses those names finds them, built from the tree the run checked. The run removes only the images it built under names of its own.
- **The records** go to `evidence/<id>/`, with the status of every id in `evidence/STATUS.md` and the integrity test's in `evidence/integrity/`. `evidence/` is not committed.
- `CONTRAST_CHECKS_PREFIX` and `CONTRAST_CHECKS_PORT` name the runner's stacks and their port, so a run does not meet a stack of yours.

### One instance test by hand

On a running instance with the tests loaded and the reference's figures copied (above), the runner runs one test method this way, in an `iris session` in namespace `SC`:

```
set d="/tmp/contrast-unit-root/" if '##class(%File).CreateDirectoryChain(d) { write !,"ROOT not made: ",d,! } set ^UnitTestRoot=d
do ##class(%UnitTest.Manager).DebugRunTestCase("","Contrast.Test.Evidence","/noload/nodelete","TestLakeviewBundle")
```

### One browser spec by hand

Against a running instance, on Linux, one spec of `tests/route/` runs in the image the runner uses, from the repository's root:

```shell
docker run --rm --ipc host --network host -e CONTRAST_WEB_PORT=8080 -v "$PWD/tests":/tests:ro mcr.microsoft.com/playwright:v1.65.1-noble sh -c 'cp -r /tests/route /work && cp -r /tests/reference /reference && cd /work && npm ci --silent --no-audit --no-fund && npx playwright test evidence.spec.ts -g lakeview'
```

It ends with a line that counts the tests passed. A spec that decides or releases changes the workspace: **Reset this workspace** on the page gives the supplied Friday back. The test "released" of `phone-board.spec.ts` reads a workspace whose orders due now are released: release them first. Each spec runs in Chromium at a desktop's size and a phone's; `first-screen.spec.ts`, `keys.spec.ts` and `packs.spec.ts` also run in Firefox and WebKit, `two-tabs.spec.ts` in WebKit and `phone-board.spec.ts` on a phone in WebKit, which the image holds too. `--project desktop` keeps a run to Chromium at a desktop's size.

## The API in two calls

Every route but the API's own address (`GET /`, which says where the description and its page are) and the two API pages' own (those under `/docs` and `/discovered`) is described, with examples on the Friday snapshot, in [api/openapi.yaml](api/openapi.yaml); a running instance serves the same description as JSON at <http://localhost:8080/contrast/api/v1/openapi.json>. In `web/`, `npm run api:types` regenerates the page's types from it and `npm run api:check` fails when they differ.

**A call that succeeds.** The lot of gingerbread cookies that expires next and may still ship (in PowerShell, type `curl.exe` where this guide says `curl`, since `curl` there names another command):

```shell
curl "http://localhost:8080/contrast/api/v1/lots/next?part=PART004&quantity=1&shipDate=2026-12-11"
```

The answer, `200`, shortened here (it also lists every candidate lot and every lot passed over, with the reason):

```json
{"partId": "PART004", "partName": "Gingerbread Cookies (10 ct)", "quantity": 1,
 "shipDate": "2026-12-11", "boundary": "2027-01-01", "shelfLifeDays": 21, "result": "covered",
 "lot": {"lotId": "7c6c1fec-05e8-4c04-864c-c1be8d6d942e", "expiry": "2027-01-04T16:46:00",
         "quantity": 93, "freeQuantity": 93, "status": "picked", "pickedQuantity": 1},
 "freeEligibleUnits": 233, "shortfall": 0}
```

**A call that is refused.** The same with a quantity of 0:

```shell
curl "http://localhost:8080/contrast/api/v1/lots/next?part=PART004&quantity=0&shipDate=2026-12-11"
```

The answer, `400`, with `Cache-Control: no-store` and the same id in the header `X-Correlation-Id`:

```json
{"code":"bad_request","message":"The parameter quantity must be a whole number from 1 to 1000000.","correlationId":"c-d7ae3387d3d3d372c4a52394","details":{"field":"quantity","reason":"out_of_range"}}
```

A program reads `code`. Every error has the same three fields, with `details` where the code has them.

### How a workspace is carried between calls

Every answer names its workspace in `context`. An installation has one workspace, `base`, and every call uses it: nothing needs to be carried. A request that changes something carries the header `X-Contrast-Request: 1`, or it is refused with `csrf`. This call answers `200` with `"created": false` and the base workspace's `context`:

```shell
curl -X POST "http://localhost:8080/contrast/api/v1/workspace" -H "X-Contrast-Request: 1" -H "Content-Type: application/json" -d "{}"
```

## When a hand-off failed

Work for the product goes through hand-off rows, which the worker tries up to 8 times. To queue a failed one again, in an `iris session` in namespace `SC`:

```
Set sc = ##class(Contrast.Operator).RetryHandoff("base", "ho-1-4") Write $Select(sc: "queued again", 1: $System.Status.GetErrorText(sc)), !
```
