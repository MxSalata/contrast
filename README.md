<h1 align="center"><img src="https://raw.githubusercontent.com/MxSalata/contrast/main/docs/images/contrast-mark-light.png#gh-light-mode-only" width="40" height="40" align="top" alt="Contrast's mark: six orange blades forming an iris diaphragm."><img src="https://raw.githubusercontent.com/MxSalata/contrast/main/docs/images/contrast-mark-dark.png#gh-dark-mode-only" hidden width="40" height="40" align="top" alt="Contrast's mark: six orange blades forming an iris diaphragm."> Contrast</h1>

**TL;DR:** Chasing a late delivery looks like the answer. It can quietly take stock from orders that are fine now. Contrast, a board on InterSystems Supply Chain Orchestrator (SCO) for Sam, the warehouse manager, shows where that starts. **94 of the 97 orders due now are ready to pack.** To clear the other 3, Sam asks the dock first: **"Have today's 117 packs of candy canes arrived?"** Either delivery of candy canes would clear them. **The late 440 packs would also leave 9 orders that are ready on today's shelf short of gingerbread cookies.**

Those 9 ship from Thu 24 to Sun 27 December, and more gingerbread cookies are expected before then: Contrast counts a delivery as stock once it is received, not before, so Sam sees the cost while there is time to act. SCO's own Scenario Analysis tries each delivery in a snapshot of its own, runs Contrast's allocation rule there and stores the same 9 orders as short. The rule is Contrast's; the snapshots, the run and its stored figures are SCO's.

[**Try it in the browser (no sign-in)**](https://contrast.mxsalata.com/contrast/) · [Watch the film (4:15, narrated by the author; the board at 0:11, Scenario Analysis at 1:22)](https://youtu.be/N21g0hR8QCM) · [For judges: the route](https://github.com/MxSalata/contrast/blob/main/docs/JUDGES.md) · [Run it yourself](https://github.com/MxSalata/contrast#run-it-yourself) · [Bonus Table](https://github.com/MxSalata/contrast#bonus-table)

**Install:** [three commands with Docker](https://github.com/MxSalata/contrast#run-it-yourself), or [`zpm "install contrast -Dload=1"` with IPM](https://github.com/MxSalata/contrast#install-with-ipm) in an existing SCO instance. The instance serves an [interactive page for all 49 API calls](https://contrast.mxsalata.com/contrast/api/v1/docs/).

### What can Sam pack today, and which delivery should he check first?

**Sam's morning in three steps:** release the 94 orders that are ready; ask the dock about today's 117 packs; see what the late 440 would change before recording anything.

<p>
  <img src="https://raw.githubusercontent.com/MxSalata/contrast/main/docs/images/board-top-light.png#gh-light-mode-only" width="872" alt="The top of the board on Friday 11 December 2026: Due now, 94 of 97 orders ready to pack, 3 short, with the advice to ask the dock about today's 117 packs of candy canes. Under it, the orders in three groups by ship date.">
  <img src="https://raw.githubusercontent.com/MxSalata/contrast/main/docs/images/board-top-dark.png#gh-dark-mode-only" hidden width="872" alt="The top of the board on Friday 11 December 2026: Due now, 94 of 97 orders ready to pack, 3 short, with the advice to ask the dock about today's 117 packs of candy canes. Under it, the orders in three groups by ship date.">
</p>

On the contest's data for Friday 11 December 2026, with nothing on hold, **94 of the 97 orders due now are ready to pack. Sam can release them without waiting for either delivery.** The other 3 need candy canes. Due now means a committed ship date of Friday 11 December or earlier; 140 of the 504 open orders are due by Monday 14 December.

A delivery counts as stock once it is received. Either delivery clears the 3, so the rules ask first about the one that leaves no ready order short. Across all 504 open orders, including those 3:

- **117 packs expected today:** 56 more orders become ready, among them all 48 short orders due in the next 7 days (103 baskets), Monday's included. Every ready order stays ready.
- **440 packs already late:** 104 more orders become ready, but 9 ready orders (15 baskets) become short of gingerbread cookies.

<p>
  <img src="https://raw.githubusercontent.com/MxSalata/contrast/main/docs/images/two-shipments-light.png#gh-light-mode-only" alt="Each delivery of candy canes received alone: today's 117 packs make 56 orders ready and leave no ready order short. The 440 packs that are 2 days late make 104 orders ready but leave 9 ready orders short of gingerbread cookies.">
  <img src="https://raw.githubusercontent.com/MxSalata/contrast/main/docs/images/two-shipments-dark.png#gh-dark-mode-only" hidden alt="Each delivery of candy canes received alone: today's 117 packs make 56 orders ready and leave no ready order short. The 440 packs that are 2 days late make 104 orders ready but leave 9 ready orders short of gingerbread cookies.">
</p>

**Why would more candy canes leave orders short of gingerbread?** Orders take stock in queue order: committed ship date, then date placed. Nothing is reserved for an order until it is released. More candy canes make more orders ahead of those 9 ready, and they take the gingerbread cookies first. By the time those 9 orders come up, there aren't enough gingerbread cookies that keep long enough to ship.

**One minute in [the demo](https://contrast.mxsalata.com/contrast/):**

1. Press **See the shortage**, then **Why this order?** and **All 9** to see the stores and ship dates.
2. Press **Compare 119 and 120 packs** to see, one pack at a time, where the late delivery starts to cost a ready order. At 119 packs, 58 orders become ready and none become short. At 120, 59 become ready and one becomes short. **The count Sam can pack stays the same. Which orders he can pack changes.**
3. Press **Try both deliveries in Supply Chain Orchestrator**. SCO's own Scenario Analysis runs the same allocation rule and stores the same 9 orders as short. The demo, now a copy that runs in your browser, replays a recorded run and says so; an installation runs it in SCO. The rule itself is held to a second, separately written implementation on every open order. **Inspect the run** shows the run name.

Or press **Take the tour**. It makes three presses for you, showing each one first. You make every press that records a change.

<img src="https://raw.githubusercontent.com/MxSalata/contrast/main/docs/images/see-the-shortage-light.gif#gh-light-mode-only" width="896" alt="The board opens on 94 of 97 orders due now ready to pack and 3 short, then compares the two deliveries. Moving from 119 to 120 packs of the late delivery changes Become short from 0 to 1, without recording a decision or receipt."><img src="https://raw.githubusercontent.com/MxSalata/contrast/main/docs/images/see-the-shortage-dark.gif#gh-dark-mode-only" hidden width="896" alt="The board opens on 94 of 97 orders due now ready to pack and 3 short, then compares the two deliveries. Moving from 119 to 120 packs of the late delivery changes Become short from 0 to 1, without recording a decision or receipt.">

**The demo**, since 28 December 2026, is a copy of Contrast that runs in your browser on recorded answers. Nothing is sent anywhere and no SCO stands behind it, so what it shows of SCO is replayed and marked as such. [What differs on the demo](https://github.com/MxSalata/contrast/blob/main/docs/JUDGES.md).

**On your own installation**, a Business KPI raises the shortage as an issue. SCO's analysis framework runs Contrast's process, **Decide** completes the Workflow task and a release reserves stock on SCO's lots. [Check each step in SCO's own pages](https://github.com/MxSalata/contrast/blob/main/docs/JUDGES.md#check-it-in-the-products-own-pages).

<a name="run-it-yourself"></a>**Run it yourself.** You need Git and Docker with Compose 2.24+. I recommend 4 GB of memory and 12 GB of disk space. The first run downloads 1.8 GB (3 minutes at 100 Mbit/s), then takes about two minutes to start on Linux.

```shell
git clone https://github.com/MxSalata/contrast.git
cd contrast
docker compose up -d --wait
```

When Compose finishes on `Healthy` lines, open <http://localhost:8080/contrast/>. No key or account needed.

Tested on x86-64 Linux (Ubuntu, Fedora with SELinux enforcing, and rootless Docker on Ubuntu) and Windows 11 with Docker Desktop (PowerShell, cmd and Git Bash). On arm64 Linux under emulation, the instance was ready after one recreate. Not tested on Apple hardware; on a Mac, [the demo](https://contrast.mxsalata.com/contrast/) runs the judges' route with no install. [Supported platforms](https://github.com/MxSalata/contrast/blob/main/docs/INSTALL.md#supported-platforms).

- **Before you start:** `./scripts/preflight.sh` checks Docker, Compose, memory, disk space, the port and the CPUs. Requires Bash (on Windows, Git Bash); the start works without it.
- **Check your installation:** `./scripts/verify.sh` compares the running instance with the reference and ends on `PASS`. Requires Python 3, no browser. [Run the same check in a container](https://github.com/MxSalata/contrast/blob/main/docs/INSTALL.md#on-windows-on-docker-desktop-or-with-many-cpus) if you don't have Python 3.

<!-- readme:first-screen-end -->

- **Still at `Waiting`?** A minute or more of silence is normal. [Start-up stages and troubleshooting](https://github.com/MxSalata/contrast/blob/main/docs/INSTALL.md#the-six-stages-of-the-first-start).
- **Port 8080 taken?** Run `CONTRAST_WEB_PORT=8090 docker compose up -d --wait` and check with `./scripts/verify.sh http://localhost:8090`. For a permanent change, put `CONTRAST_WEB_PORT=8090` in `.env`.
- **Remote Docker:** `ssh -L 8080:localhost:8080 <host>`.
- **Stop:** `docker compose down`. Add `-v` to [remove the data too](https://github.com/MxSalata/contrast/blob/main/docs/INSTALL.md#start-again-stop-update-remove).
- [Windows PowerShell, Docker Desktop or more than 20 CPUs in Docker](https://github.com/MxSalata/contrast/blob/main/docs/INSTALL.md#on-windows-on-docker-desktop-or-with-many-cpus).

[Install guide](https://github.com/MxSalata/contrast/blob/main/docs/INSTALL.md) · [Why I built it this way](https://github.com/MxSalata/contrast#why-i-built-it-this-way) · Articles: [Issues, analysis and workflow tasks in SCO](https://community.intersystems.com/post/issues-analysis-and-workflow-tasks-supply-chain-orchestrator-round-trip-and-traps-it) · [The 120th pack](https://community.intersystems.com/post/120th-pack-where-late-delivery-starts-cost-orders-already-ready)

## For judges: the route

Start with the default settings and an empty Released tab.

[The route in brief](https://github.com/MxSalata/contrast/blob/main/docs/JUDGES.md) · [Each step in full](https://github.com/MxSalata/contrast/blob/main/docs/JUDGES-STEPS.md)

| Step | What to do | What to look for |
|---|---|---|
| 1 | Open [the demo](https://contrast.mxsalata.com/contrast/) or <http://localhost:8080/contrast/> | "Due now: 94 of 97 orders ready to pack, 3 short." Find **Start here** on Lakeview Supermarket's order. |
| 2 | Press **Why not?** on Lakeview's row | "Needs 4 packs of candy canes, and none are left at position 93: earlier orders took all 70 usable packs by position 89." |
| 3 | Press **See the shortage** | "Ask the dock first" about the 117 packs expected today. Compare both deliveries. [Test for the 119th and 120th packs](https://github.com/MxSalata/contrast/blob/main/python/tests/test_packs_stops.py). |
| 4 | Choose **Ask the dock**, then **Decide** | "Decided", the warehouse time (EST), then "ask the dock about Prairie Crunch Snacks' 117 packs of candy canes, promised Sun 13 Dec, expected Fri 11 Dec." The supplier promised the packs for Sunday; the data expects them today, two days early. The decision stands until **Reset this workspace**. Released stays at 0. |
| 5 | Press **Review today's release (94 orders)** | "NOTHING IS RESERVED YET". Four tiles show 94 orders, 116 baskets, 813 units to reserve and 23 lots. |
| 6 | Press **Release these 94 orders** | "Due now: 94 of 97 orders released, 3 short." Open **Packing list** to print it or scan from it. |
| 7 | Record the 117 packs and release the last 3 orders | **See the shortage** → **Record receipt** on the 117 packs' row → enter an expiry date → **See what this changes**. Check "Every order that is ready now stays ready." Then **Record receipt** → **Back to the board** → **Review today's release (3 orders)** → **Release these 3 orders**. The board reads "Due now: 97 of 97 orders released. Today's release is done; 1 decision for later dates stays open." |

<!-- readme:fold -->

## Why I built it this way

I once had to resend two bed transfers to correct a patient's history. The receiving system applies messages in the order they arrive, whatever date they carry.

The first transfer displaced the patient already recorded in that bed. A queue of orders works the same way: making one order ready can leave another that was fine short.

I built the board around one question: **which orders can we pack today?** The bed transfers gave me a second: **if we fix this order, what happens to the others?**

I kept the decision separate from the release. Asking the dock about a delivery doesn't put stock on the shelf. A release needs its own approval and reserves stock once.

## What else can Sam check?

- **What if today's 117 packs don't arrive?** 8 packs of the late delivery free all 3 orders due now, and up to 119 packs no ready order becomes short.
- **What if both deliveries arrive?** The same 9 orders become short. Today's 117 free the 3 orders due now without waiting for the late delivery; they do not protect the 9.
- **Does each extra pack leave more orders short?** No. At 122 and 123 packs, no ready orders become short. At every count from 124, some do. ([why](https://community.intersystems.com/post/120th-pack-where-late-delivery-starts-cost-orders-already-ready))
- **What if this order went first?** **Why not?** shows what's available at its turn and what moving it to the front would cost.
- **What would a receipt change?** **See what this changes** previews it. On your own installation, recording it creates the lot in SCO.
- **What if we wait?** **See Monday** shows the cost of one working day with nothing received or recorded.
- **Does SCO agree?** **In Supply Chain Orchestrator now** compares the board with SCO's live KPIs, issues, tasks and lots (on the demo it is named **In Supply Chain Orchestrator, replayed**). On your own installation, **Show the product's record** opens the shortage's issue and analysis.

## The four contest tasks

On the board, **Contest tasks** has one row for each task. Here's where to look and what runs behind it.

| Contest task and required features | On the board | What to check |
|---|---|---|
| **1. Supplier Performance KPI**<br>Analytics Cube, Business KPI | **Late deliveries by supplier** | Two Business KPIs on SCO's supply shipment cube measure on-time delivery against promised and requested dates. Overall, 40.4% arrived after the promised date. North Pole Confections was late most often: 44.4% against its promise, 5.6% against the requested date. |
| **2. Next-Expiring Lot API**<br>SCO inventory data, IRIS REST API | **Next lot to use** | See which eligible lot expires next and why others were passed over. The board and API return `7c6c1fec` by default. Include lots with exactly 21 days left and both return `d205327a`. [How I read the shelf-life rule](https://github.com/MxSalata/contrast/blob/main/docs/JUDGES.md#how-the-shelf-life-rule-was-read). |
| **3. Humidity Alerts**<br>Data Integration, Business KPI, Issue Management | **Humidity alerts** | Recorded humidity from 13 to 15 November 2026 is replayed as 9 to 11 December. An IRIS interoperability business service reads the recording from the `weather` container every 10 minutes. Three consecutive hours at 80% humidity or more constitute a damp spell. The Business KPI `ContrastDampSpell` raises one issue per spell, with an inspection decision in SCO's Issue Management. Read-only on the demo. [How I read Data Integration](https://github.com/MxSalata/contrast/blob/main/docs/JUDGES.md#how-data-integration-was-read). |
| **4. Warehouse Dashboard**<br>Analytics Cube, Business KPI, Dashboard | **Dashboard** | Four tiles sit below the orders. On your own installation, **Dashboard** opens `Contrast/Warehouse.dashboard` in IRIS BI under `/contrast/bi/`, with five pivots over the cubes. |

For the humidity feed, I wrote the integration code by hand, as [the organisers allow](https://community.intersystems.com/post/doubt-sco-workbench#comment-289008). It uses IRIS interoperability, the layer on which SCO's Data Integration is built.

### Try the next-lot API

For gingerbread cookies (`PART004`):

```shell
curl "http://localhost:8080/contrast/api/v1/lots/next?part=PART004"
```

In Windows PowerShell, use `curl.exe` instead of `curl`.

All 49 calls: [Try them in the browser](http://localhost:8080/contrast/api/v1/docs/) · [OpenAPI 3.1 definition](http://localhost:8080/contrast/api/v1/openapi.json)

<p>
  <img src="https://raw.githubusercontent.com/MxSalata/contrast/main/docs/images/board-light.png#gh-light-mode-only" alt="On Friday 11 December 2026, the board shows 94 of 97 orders due now ready to pack, 3 short, and an instruction to ask the dock about the 117 packs expected today. Candy canes run out at position 89 in the queue; alongside the orders are the release controls, four contest tasks, In Supply Chain Orchestrator now and See Monday.">
  <img src="https://raw.githubusercontent.com/MxSalata/contrast/main/docs/images/board-dark.png#gh-dark-mode-only" hidden alt="On Friday 11 December 2026, the board shows 94 of 97 orders due now ready to pack, 3 short, and an instruction to ask the dock about the 117 packs expected today. Candy canes run out at position 89 in the queue; alongside the orders are the release controls, four contest tasks, In Supply Chain Orchestrator now and See Monday.">
</p>

## How it uses Supply Chain Orchestrator

Contrast runs as a package in the same IRIS instance as SCO. It adds two custom fields, its Business KPI definitions and its own items to SCO's production. It changes no SCO class.

**Follow the candy cane shortage through SCO's Visual Trace:**

1. SCO's **Queue Issue Analysis** sends a request to **Run Issue Analysis**.
2. **Run Issue Analysis** calls `Contrast.BP.ShortageAnalysis`.
3. Contrast's process sends a Workflow task request to `ContrastDecisions`.
4. When Sam decides, the task's response returns to Contrast's process.

<img src="https://raw.githubusercontent.com/MxSalata/contrast/main/docs/images/native-trace.png" width="700" alt="SCO's Visual Trace of the candy cane shortage: Queue Issue Analysis calls Run Issue Analysis, which calls Contrast.BP.ShortageAnalysis. The process sends a Workflow task to ContrastDecisions and receives the response when Sam decides.">

### Where the data lives

Contrast reads SCO's tables by SQL. Its `Contrast.Product` classes make the calls to SCO's REST API. SCO holds the Business KPIs, issues, analyses, Workflow tasks and lot reservations. Contrast's own tables hold the plan, releases and receipts.

<p>
  <img src="https://raw.githubusercontent.com/MxSalata/contrast/main/docs/images/architecture-light.png#gh-light-mode-only" alt="The browser reaches IRIS through a web gateway; inside the SCO community image, Contrast's REST API, ObjectScript classes, Embedded Python allocation engine and tables sit alongside SCO's issues, Workflow and 17 data tables, with 5 cubes and 1 dashboard in IRIS BI. Contrast uses SCO's REST API and SQL, reads recorded humidity from the weather container and can also be installed by IPM in an existing instance.">
  <img src="https://raw.githubusercontent.com/MxSalata/contrast/main/docs/images/architecture-dark.png#gh-dark-mode-only" hidden alt="The browser reaches IRIS through a web gateway; inside the SCO community image, Contrast's REST API, ObjectScript classes, Embedded Python allocation engine and tables sit alongside SCO's issues, Workflow and 17 data tables, with 5 cubes and 1 dashboard in IRIS BI. Contrast uses SCO's REST API and SQL, reads recorded humidity from the weather container and can also be installed by IPM in an existing instance.">
</p>

### For InterSystems engineers: a three-minute code read

- **Installation:** [`module.xml`](https://github.com/MxSalata/contrast/blob/main/module.xml) defines the package, install hooks and tests. [Start an instance](https://github.com/MxSalata/contrast#run-it-yourself) and run [`zpm "test contrast -only"`](https://github.com/MxSalata/contrast/blob/main/docs/DEVELOPING.md#the-core-suite-by-the-package-manager).
- **REST:** [`Contrast.API.Dispatch`](https://github.com/MxSalata/contrast/blob/main/src/Contrast/API/Dispatch.cls) maps the routes. [`Contrast.REST.ApiPage`](https://github.com/MxSalata/contrast/blob/main/src/Contrast/REST/ApiPage.cls) serves the API page.
- **Embedded Python:** [`Contrast.Engine`](https://github.com/MxSalata/contrast/blob/main/src/Contrast/Engine.cls) runs the allocation engine and holds its checksum-verified self-test in XData.
- **Allocation:** [`allocate.py`](https://github.com/MxSalata/contrast/blob/main/python/contrast_engine/allocate.py) assigns ingredients in queue order.
- **Issue Management:** SCO calls [`Contrast.BP.ShortageAnalysis`](https://github.com/MxSalata/contrast/blob/main/src/Contrast/BP/ShortageAnalysis.cls) to analyse the shortage.
- **Release:** [`Contrast.Release`](https://github.com/MxSalata/contrast/blob/main/src/Contrast/Release.cls) records the release and reservations in one transaction.

### Checks

<p><a href="https://github.com/MxSalata/contrast/actions/workflows/instance.yml"><img src="https://github.com/MxSalata/contrast/actions/workflows/instance.yml/badge.svg?branch=main" alt="Install and checks"></a> <a href="https://github.com/MxSalata/contrast/actions/workflows/pins.yml"><img src="https://github.com/MxSalata/contrast/actions/workflows/pins.yml/badge.svg?branch=main" alt="pins"></a> <a href="https://github.com/MxSalata/contrast/actions/workflows/reference.yml"><img src="https://github.com/MxSalata/contrast/actions/workflows/reference.yml/badge.svg?branch=main" alt="reference"></a> <a href="https://github.com/MxSalata/contrast/actions/workflows/secrets.yml"><img src="https://github.com/MxSalata/contrast/actions/workflows/secrets.yml/badge.svg?branch=main" alt="secrets"></a> <a href="https://github.com/MxSalata/contrast/actions/workflows/web.yml"><img src="https://github.com/MxSalata/contrast/actions/workflows/web.yml/badge.svg?branch=main" alt="web"></a></p>

| Check | What it tests |
|---|---|
| Install and checks | Three-command installation and checks on a clean machine. |
| pins | Settings and versions agree. |
| reference | Recalculation reproduces the reference figures. |
| secrets | No secrets in the repository, images or start-up logs. |
| web | The page builds from source. |

## Install with IPM

If you already have a Supply Chain Orchestrator instance with IPM, work in namespace `SC`.

**From the community package registry:**

```text
zpm "install contrast -Dload=1"
```

**From a local copy of this repository** that the instance's user can write to:

```text
zpm "load /path/to/contrast/ -Dload=1"
```

**Check the installation:**

```text
do ##class(Contrast.Setup).Verify()
```

The last line starts with `Contrast is installed and ready`.

[Installation instructions for an existing instance](https://github.com/MxSalata/contrast/blob/main/docs/INSTALL.md#with-ipm-into-an-existing-instance).

## Limits

- **Ready to pack:** at its turn, an order can take all its ingredients from lots that may still ship. This says nothing about packing capacity or delivery.
- **Planning date:** Friday 11 December 2026, the contest's "today", as the organisers confirmed under [the contest announcement](https://community.intersystems.com/post/intersystems-programming-contest-holiday-rush-supply-chain). To change it, set `CONTRAST_PLANNING_DATE` before the first start.
- **Order priority:** committed ship date, then date placed. The tour and judges' route use this default. [Switch to requested ship date](https://github.com/MxSalata/contrast/blob/main/docs/SETTINGS.md), still breaking ties by date placed, and Lakeview Supermarket's order is ready. The board still displays committed ship dates.
- **Incoming stock:** a shipment counts as stock once it is received.
- **Releases:** Contrast releases whole orders. It does not record packing completion or stock use.
- **Humidity:** Contrast records one inspection task per damp spell, not the findings or follow-up.
- **Ranking options:** the default rules rank the options without calling a language model. With your own key for a supported provider and model, a language model can propose their order instead. [Language model settings](https://github.com/MxSalata/contrast/blob/main/docs/SETTINGS.md#the-language-model).
- **Verification:** [what the checks cover and what they don't](https://github.com/MxSalata/contrast/blob/main/docs/JUDGES.md#what-is-and-is-not-verified).

## Bonus Table

[Full evidence and verification instructions for each row](https://github.com/MxSalata/contrast/blob/main/docs/JUDGES.md#the-technologies-used-with-their-proof-in-full).

| Bonus Title | Proof | Added |
|---|---|---|
| Embedded Python | [`Contrast.Engine`](https://github.com/MxSalata/contrast/blob/main/src/Contrast/Engine.cls) runs the Python package [`contrast_engine`](https://github.com/MxSalata/contrast/tree/main/python/contrast_engine), the allocation engine, inside the IRIS process<br>**Check:** press **Next lot to use** on the board | + |
| Docker Container Usage | [docker-compose.yml](https://github.com/MxSalata/contrast/blob/main/docker-compose.yml) and the [Dockerfile](https://github.com/MxSalata/contrast/blob/main/Dockerfile) start Contrast on the product's community image<br>**Check:** the lines under [Run it yourself](https://github.com/MxSalata/contrast#run-it-yourself) open the board for [the judges' route](https://github.com/MxSalata/contrast/blob/main/docs/JUDGES.md) | + |
| Find a Bug in Supply Chain Orchestrator (first reproducible bug) | [sco-bug-reports #4](https://github.com/intersystems-community/sco-bug-reports/issues/4): a percentage KPI answers HTTP 500 when its denominator is zero. Filed 27 Nov 2026 by MxSalata on image 2026.1-1.7.3<br>**Check:** the report gives its steps to reproduce | + |
| Find a Bug in Supply Chain Orchestrator (second reproducible bug) | [sco-bug-reports #5](https://github.com/intersystems-community/sco-bug-reports/issues/5): date-time values in the documented ISO 8601 format never match in the data API's search. Filed 27 Nov 2026 by MxSalata on image 2026.1-1.7.3<br>**Check:** the report gives its steps to reproduce | + |
| Build Your Own Dataset | [data/weather/fixture.json](https://github.com/MxSalata/contrast/blob/main/data/weather/fixture.json) ([card](https://github.com/MxSalata/contrast/blob/main/data/weather/DATASET.md)): 48 hourly humidity readings from a public archive, re-dated to the contest's Friday, in Contrast's table [`Contrast.Data.WeatherObservation`](https://github.com/MxSalata/contrast/blob/main/src/Contrast/Data/WeatherObservation.cls), whose damp spells set [`contrastHumidityAlert`](https://github.com/MxSalata/contrast/blob/main/src/Contrast/Product/Attributes.cls), the field Contrast adds to the product's locations. [docs/samples/delivery-notes.csv](https://github.com/MxSalata/contrast/blob/main/docs/samples/delivery-notes.csv) ([card](https://github.com/MxSalata/contrast/blob/main/docs/samples/README.md)): ten authored delivery notes, for receipts in [`Contrast.Data.Receipt`](https://github.com/MxSalata/contrast/blob/main/src/Contrast/Data/Receipt.cls)<br>**Check:** **Humidity alerts** shows the spell; **Try the sample note** in **Record receipt** on the 117 packs' row fills the form | + |
| Business Intelligence Visualization | [docs/REPORT.md](https://github.com/MxSalata/contrast/blob/main/docs/REPORT.md#the-report-as-built): a Power BI Desktop report, Windows only, over two read-only SQL views: overdue shipments in red, and **Call first** names whom to call<br>**Check:** without Windows, its pictures, 30-second recording and the SQL query of [One result to check](https://github.com/MxSalata/contrast/blob/main/docs/REPORT.md#one-result-to-check) | + |
| Implement an InterSystems Community Idea | [DPI-I-767, Automatically Expose Interactive API Documentation](https://ideas.intersystems.com/ideas/DPI-I-767): [`Contrast.REST.ApiPage`](https://github.com/MxSalata/contrast/blob/main/src/Contrast/REST/ApiPage.cls): a REST dispatch class adds one `<Map>` line and a short subclass, no description file, for a page that lists its routes and sends their GET calls<br>**Check:** on [the demo](https://contrast.mxsalata.com/contrast/api/v1/discovered/docs/) or your install, `/contrast/api/v1/discovered/docs/` opens on `GET /parts/{partId}/next-lot`, which lot ships next | + |
| Online Demo | [contrast.mxsalata.com/contrast/](https://contrast.mxsalata.com/contrast/): no sign-in; each visitor gets a practice workspace; since 28 December 2026 a copy that runs in the browser on recorded answers<br>**Check:** it opens on "Due now: 94 of 97 orders ready to pack, 3 short."; [the judges' route](https://github.com/MxSalata/contrast/blob/main/docs/JUDGES.md) runs on it | + |
| IPM Package Deployment | [module.xml](https://github.com/MxSalata/contrast/blob/main/module.xml), published to the community package registry as `contrast` ([Install with IPM](https://github.com/MxSalata/contrast#install-with-ipm), [the route](https://github.com/MxSalata/contrast/blob/main/docs/INSTALL.md#with-ipm-into-an-existing-instance))<br>**Check:** in the namespace `SC`, `zpm "install contrast -Dload=1"`, then `do ##class(Contrast.Setup).Verify()`, whose last line starts `Contrast is installed and ready` | + |
| Complete the Survey | Completed on 8 Dec 2026: [the contest survey](https://forms.cloud.microsoft/r/AGuRKF5Jpn) | + |
| First Article on Developer Community | [Issues, analysis and workflow tasks in Supply Chain Orchestrator: the round trip, and the traps in it](https://community.intersystems.com/post/issues-analysis-and-workflow-tasks-supply-chain-orchestrator-round-trip-and-traps-it) | + |
| Second Article on Developer Community | [The 120th pack: where a late delivery starts to cost the orders already ready](https://community.intersystems.com/post/120th-pack-where-late-delivery-starts-cost-orders-already-ready) | + |
| Video | [Contrast: what can we pack today? (InterSystems Supply Chain Orchestrator)](https://youtu.be/N21g0hR8QCM): 4:15, narrated by the author on camera: Sam's morning on the contest's data, from the board through both deliveries, the Scenario Analysis run, the decision, release, packing and the receipt; Scenario Analysis is at 1:22 and the decision is at 2:24<br>**Check:** it plays signed out | + |

## Development

Contrast was built with agentic development under my direction: each feature was designed and reviewed before it was built, and every change passed an independent review and the full test suite before it was merged.

## More

[How it uses Supply Chain Orchestrator](https://github.com/MxSalata/contrast/blob/main/docs/ARCHITECTURE.md) · [Developing](https://github.com/MxSalata/contrast/blob/main/docs/DEVELOPING.md) · [Settings](https://github.com/MxSalata/contrast/blob/main/docs/SETTINGS.md) · [Licence](https://github.com/MxSalata/contrast/blob/main/LICENSE): MIT

- Contest data: the organisers' [setup repository](https://github.com/isc-chlangle/sc-developer-contest-setup/tree/90f15b90705043aab2cd79092db925acc3604a62/dataset), MIT, downloaded by the build and not stored here
