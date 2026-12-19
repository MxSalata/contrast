<h1 align="center"><img src="https://raw.githubusercontent.com/MxSalata/contrast/main/docs/images/contrast-mark-light.png#gh-light-mode-only" width="40" height="40" align="top" alt="Contrast&#x27;s mark, an iris diaphragm of six orange blades"><img src="https://raw.githubusercontent.com/MxSalata/contrast/main/docs/images/contrast-mark-dark.png#gh-dark-mode-only" hidden width="40" height="40" align="top" alt="Contrast&#x27;s mark, an iris diaphragm of six orange blades"> Contrast</h1>

<p align="center"><strong>Which orders can we pack today, and will a delivery stop us packing others?</strong></p>

**Contrast is a gift-basket packing planner built on InterSystems Supply Chain Orchestrator.**\
See which orders have every ingredient they need, with enough shelf life left to ship.

**TL;DR:** before a delivery is recorded, Contrast shows which orders it would let you pack and what it would cost: the ready orders it would leave short. On the contest's own data, the first 119 of the 440 late packs of candy canes cost nothing, and the 120th costs an order that is ready now. All 440 make 104 more orders ready to pack but leave 9 ready orders short of gingerbread cookies, while the 117 packs expected today make 56 more ready and leave no ready order short.

[For judges: the route in seven steps](https://github.com/MxSalata/contrast/blob/main/docs/JUDGES.md) · [Bonus Table](https://github.com/MxSalata/contrast#bonus-table) · [**Try it in the browser**](https://contrast.mxsalata.com/contrast/) · [Install guide](https://github.com/MxSalata/contrast/blob/main/docs/INSTALL.md) · [Run it yourself](https://github.com/MxSalata/contrast#run-it-yourself) · [API](https://github.com/MxSalata/contrast/blob/main/docs/DEVELOPING.md#the-api-in-two-calls) · [Article](https://community.intersystems.com/post/issues-analysis-and-workflow-tasks-supply-chain-orchestrator-round-trip-and-traps-it)

<p>
  <img src="https://raw.githubusercontent.com/MxSalata/contrast/main/docs/images/two-shipments-light.png#gh-light-mode-only" alt="Two shipments of candy canes, each received alone, for the 3 orders due today that are short: the 117 packs expected today would make 56 more orders ready and no ready order would become short, while the 440 packs that are 2 days late would make 104 more ready and 9 ready orders would become short of gingerbread cookies. Contrast shows both the orders a fix frees and the ready orders it costs.">
  <img src="https://raw.githubusercontent.com/MxSalata/contrast/main/docs/images/two-shipments-dark.png#gh-dark-mode-only" hidden alt="Two shipments of candy canes, each received alone, for the 3 orders due today that are short: the 117 packs expected today would make 56 more orders ready and no ready order would become short, while the 440 packs that are 2 days late would make 104 more ready and 9 ready orders would become short of gingerbread cookies. Contrast shows both the orders a fix frees and the ready orders it costs.">
</p>

On the page, an order that can be packed today is **ready**, and an order whose ingredient runs out before its turn in the queue is **short**.

Contrast answers the first question of Sam, the warehouse manager, on a December morning: which orders can be packed today, and why not the rest.

**One minute, in the browser:** open [the demo](https://contrast.mxsalata.com/contrast/), press **See the shortage**, then **Compare 119 and 120 packs**. "How many packs are enough?" rests at 119, the last that costs nothing; press Enter for 120.

*Watch: Sam presses **See the shortage**, compares two deliveries, opens **Show me one** and tries the late shipment's packs, before anything is recorded.*

<img src="https://raw.githubusercontent.com/MxSalata/contrast/main/docs/images/see-the-shortage-light.gif#gh-light-mode-only" width="896" alt="The candy canes&#x27; shortage on Contrast&#x27;s page. The board&#x27;s headline reads &quot;Due now: 94 of 97 orders ready to pack, 3 short.&quot;; under it, &quot;Ask the dock about today&#x27;s 117 packs of candy canes. They clear all 3 orders due now.&quot;, the action in bold, and &quot;Today&#x27;s 117 packs free 56 orders, none lost. The late 440 free 104, but lose 9 ready orders.&quot;; the pointer presses See the shortage. The view opens on &quot;Candy canes: short. 3 orders due now blocked.&quot; and the question &quot;Ask the dock first: have Prairie Crunch Snacks&#x27; 117 packs of candy canes, expected today, arrived?&quot;, with rows of tiles. For today&#x27;s packs: &quot;Due now, ready 94 → 97&quot; and &quot;All dates +56 ready, none become short, net +56&quot;. For the late shipment from Cocoa Ridge Chocolatiers: &quot;Due now, ready 94 → 97&quot; and &quot;All dates +104 ready, 9 become short, net +95&quot;, with Show me one under it. The pointer presses Show me one, which opens a ready order that the late shipment would make short, and then Compare 119 and 120 packs. The page scrolls to &quot;How many packs are enough?&quot;, which rests at 119 of 440 packs: &quot;At 119 packs, 58 orders become ready, 3 of them due now, and no ready order becomes short; 1 pack more makes a ready order short.&quot; Enter moves it to the stop beside it, &quot;120: the first that makes a ready order short&quot;, where Become short reads 1. Under the control, the closed headings: &quot;Stock on hand and incoming deliveries&quot;, &quot;Every undelivered shipment of candy canes (10)&quot;, &quot;The shortage in figures&quot; and &quot;How the options were ranked&quot;. Nothing is decided and no receipt is recorded."><img src="https://raw.githubusercontent.com/MxSalata/contrast/main/docs/images/see-the-shortage-dark.gif#gh-dark-mode-only" hidden width="896" alt="The candy canes&#x27; shortage on Contrast&#x27;s page. The board&#x27;s headline reads &quot;Due now: 94 of 97 orders ready to pack, 3 short.&quot;; under it, &quot;Ask the dock about today&#x27;s 117 packs of candy canes. They clear all 3 orders due now.&quot;, the action in bold, and &quot;Today&#x27;s 117 packs free 56 orders, none lost. The late 440 free 104, but lose 9 ready orders.&quot;; the pointer presses See the shortage. The view opens on &quot;Candy canes: short. 3 orders due now blocked.&quot; and the question &quot;Ask the dock first: have Prairie Crunch Snacks&#x27; 117 packs of candy canes, expected today, arrived?&quot;, with rows of tiles. For today&#x27;s packs: &quot;Due now, ready 94 → 97&quot; and &quot;All dates +56 ready, none become short, net +56&quot;. For the late shipment from Cocoa Ridge Chocolatiers: &quot;Due now, ready 94 → 97&quot; and &quot;All dates +104 ready, 9 become short, net +95&quot;, with Show me one under it. The pointer presses Show me one, which opens a ready order that the late shipment would make short, and then Compare 119 and 120 packs. The page scrolls to &quot;How many packs are enough?&quot;, which rests at 119 of 440 packs: &quot;At 119 packs, 58 orders become ready, 3 of them due now, and no ready order becomes short; 1 pack more makes a ready order short.&quot; Enter moves it to the stop beside it, &quot;120: the first that makes a ready order short&quot;, where Become short reads 1. Under the control, the closed headings: &quot;Stock on hand and incoming deliveries&quot;, &quot;Every undelivered shipment of candy canes (10)&quot;, &quot;The shortage in figures&quot; and &quot;How the options were ranked&quot;. Nothing is decided and no receipt is recorded.">

**Kept in Supply Chain Orchestrator:** its Business KPIs, the shortage's issue and its analysis, the decision and packing tasks, and the stock a release reserves on its lots. **Kept in Contrast's own tables:** the plan, the releases and the receipts. [Check each in the product's own pages](https://github.com/MxSalata/contrast/blob/main/docs/JUDGES.md#check-it-in-the-products-own-pages).

<a name="run-it-yourself"></a>**Run it yourself.** You need Docker with Compose 2.24 or later; 4 GB of memory and 12 GB of disk are recommended. First run: a 1.8 GB download (3 minutes at 100 Mbit/s), then about two minutes to start on Linux:

```shell
git clone https://github.com/MxSalata/contrast.git
cd contrast
docker compose up -d --wait
# once it ends on Healthy lines, open http://localhost:8080/contrast/
```

Open <http://localhost:8080/contrast/> in a browser; a terminal's `curl` needs `-L` to follow its redirect.

Tested on x86-64; not yet run on a Mac ([supported platforms](https://github.com/MxSalata/contrast/blob/main/docs/INSTALL.md#supported-platforms)). No key or account.

`cd contrast` enters the folder the clone made. Stop with `docker compose down`; `docker compose down -v` also removes the data.

<p><a href="https://github.com/MxSalata/contrast/actions/workflows/pins.yml"><img src="https://github.com/MxSalata/contrast/actions/workflows/pins.yml/badge.svg?branch=main" alt="pins"></a> <a href="https://github.com/MxSalata/contrast/actions/workflows/reference.yml"><img src="https://github.com/MxSalata/contrast/actions/workflows/reference.yml/badge.svg?branch=main" alt="reference"></a> <a href="https://github.com/MxSalata/contrast/actions/workflows/secrets.yml"><img src="https://github.com/MxSalata/contrast/actions/workflows/secrets.yml/badge.svg?branch=main" alt="secrets"></a> <a href="https://github.com/MxSalata/contrast/actions/workflows/web.yml"><img src="https://github.com/MxSalata/contrast/actions/workflows/web.yml/badge.svg?branch=main" alt="web"></a></p>

Port 8080 taken (`port is already allocated`)? Start on another port, then open the page on it: `CONTRAST_WEB_PORT=8090 docker compose up -d --wait`

Windows PowerShell, Docker Desktop, or more than 20 CPUs in Docker: [what changes](https://github.com/MxSalata/contrast/blob/main/docs/INSTALL.md#on-windows-on-docker-desktop-or-with-many-cpus).

A start that failed: run `docker compose down`, then [the check before the first start](https://github.com/MxSalata/contrast/blob/main/docs/INSTALL.md#with-docker), then the start again.

After its last `Waiting` line the command may print nothing for a minute or more; that is normal. It prints no address: the start's own lines, read with `docker compose logs --no-log-prefix contrast | grep "^contrast "`, end with the address and the four contest tasks' answers, within seconds of the command's end:

```text
contrast ready: open http://localhost:8080/contrast/
contrast task 1, late deliveries by supplier: 40.4% late against the promised date (673 of 1,667 deliveries); most often late: North Pole Confections, 44.4% after its promise, 5.6% after our date
contrast task 2, next lot to use: for Gingerbread Cookies (10 ct), lot 7c6c1fec, which expires 4 Jan 2027
contrast task 3, humidity alerts: damp spell, 11 hours (replay)
contrast task 4, dashboard: 7 KPIs, http://localhost:8080/contrast/bi/_DeepSee.UserPortal.DashboardViewer.zen?DASHBOARD=Contrast/Warehouse.dashboard
```

The board for Fri 11 Dec 2026 opens on "Due now: 94 of 97 orders ready to pack, 3 short.". Its first line names the recommended action once Supply Chain Orchestrator has analysed the shortage, within about a minute of the start.

Watch it start: [the six stages](https://github.com/MxSalata/contrast/blob/main/docs/INSTALL.md#the-six-stages-of-the-first-start).

<!-- readme:first-screen-end -->

## For judges: the route

Seven steps on the board. Each step in full: [docs/JUDGES.md](https://github.com/MxSalata/contrast/blob/main/docs/JUDGES.md).

| Step | At this step | What you will see |
|---|---|---|
| 1 | The board | Open <http://localhost:8080/contrast/> or [the demo](https://contrast.mxsalata.com/contrast/): "Due now: 94 of 97 orders ready to pack, 3 short." "Start here" on Lakeview Supermarket's order opens its Why not? |
| 2 | What Lakeview Supermarket's order needs | **Why not?** on its row: "Needs 4 packs of candy canes, and none are left at position 93: earlier orders took all 70 usable packs by position 89." |
| 3 | The shortage and its options | **See the shortage**: "Ask the dock first" about the 117 packs expected today; then one table of both deliveries: today's 117, due now 94 → 97, +56 ready, none short, net +56; the late 440, 94 → 97, +104 ready, 9 short, net +95. Under the 9, **Show me one** opens one of those orders: ready now, short with all 440 received. **Compare 119 and 120 packs** sets them side by side: the first 119 of the late 440 cost no ready order; the 120th costs one ([held by a test](https://github.com/MxSalata/contrast/blob/main/python/tests/test_packs_stops.py)) |
| 4 | Choose **Ask the dock**, then **Decide** | "Decided", the time, then "ask the dock about Prairie Crunch Snacks' 117 packs of candy canes, promised Sun 13 Dec, expected Fri 11 Dec." The Released tab stays at 0 |
| 5 | **Review today's release (94 orders)** | four tiles: 94 orders, 116 baskets, 813 units to reserve, 23 lots, under "NOTHING IS RESERVED YET" |
| 6 | **Release these 94 orders** | "Due now: 94 of 97 orders released, 3 short." **Packing list** opens the list to print or to scan from |
| 7 | Record the 117 packs and release the last 3 | **See the shortage**, then **Record receipt** on the 117 packs' row, an expiry date, **See what this changes**: "Every order that is ready now stays ready."; **Record receipt**, **Back to the board**, **Review today's release (3 orders)**, **Release these 3 orders**: "Due now: 97 of 97 orders released. Today's release is done; 1 decision for later dates stays open." |

Choosing an option, or recording a receipt, releases nothing: a release is its own step.

- **Light or dark:** the switch beside **Limits**, kept on your device.
- **Never colour alone:** every state is a word and a mark.
- **Keyboard:** **Why not?**, the release review and the release need no mouse.

<!-- readme:fold -->

## The four contest tasks

Each task is one row of "Contest tasks" on the board.

| Task, and the features the contest names | Press | What you see |
|---|---|---|
| **1. Supplier Performance KPI**<br>Analytics Cube, Business KPI | **Late deliveries by supplier** | "40.4% of deliveries arrived after the supplier's promised date. Most often late: North Pole Confections, 44.4% after the date it promised, 5.6% after the date we asked for." Two Business KPIs on the product's supply shipment cube count on-time deliveries against two dates |
| **2. Next-Expiring Lot API**<br>SCO inventory data, IRIS REST API | **Next lot to use** | The lot that expires next and may still ship, and why each other lot was passed over; the API gives the same answer (below). A lot with exactly 21 days left is too soon by default and one setting accepts it; the page and API show both: 7c6c1fec, or d205327a under that setting ([how this was read](https://github.com/MxSalata/contrast/blob/main/docs/JUDGES.md#how-the-shelf-life-rule-was-read)). |
| **3. Humidity Alerts**<br>Data Integration, Business KPI, Issue Management | **Humidity alerts** | "Replay of recorded humidity (13 to 15 Nov 2026), shown as 9 to 11 Dec": a business service of IRIS interoperability, the layer the product's Data Integration is built on, reads the recording from the `weather` container every 10 minutes ([how this was read](https://github.com/MxSalata/contrast/blob/main/docs/JUDGES.md#how-data-integration-was-read)), integration code written by hand, as [the organisers allow](https://community.intersystems.com/post/doubt-sco-workbench#comment-289008). Three hours in a row at 80% humidity or more is a damp spell; the Business KPI `ContrastDampSpell` raises one issue for each, with an inspection decision in the product's Issue Management. |
| **4. Warehouse Dashboard**<br>Analytics Cube, Business KPI, Dashboard | **Dashboard** | On the board, four tiles in a strip under the table. **Dashboard** opens the IRIS BI dashboard `Contrast/Warehouse.dashboard`, with five pivots over the cubes, in a new tab under `/contrast/bi/` |

**For developers.** The instance serves the API's description, OpenAPI 3.1, 45 calls, at <http://localhost:8080/contrast/api/v1/openapi.json>, and a page that lists and sends them at <http://localhost:8080/contrast/api/v1/docs/>. The next-lot call for gingerbread cookies (`PART004`), whole:

```shell
curl "http://localhost:8080/contrast/api/v1/lots/next?part=PART004"
```

<p>
  <img src="https://raw.githubusercontent.com/MxSalata/contrast/main/docs/images/board-light.png#gh-light-mode-only" alt="Contrast&#x27;s board on the snapshot of Fri 11 Dec 2026. Nothing is pressed. In the header, the snapshot, the priority, the shelf life (&quot;Shelf life: 21 days, last day does not count&quot;) and the rules mode as quiet outlined text, the Workflow button with its count of open tasks, the humidity alert and Take the tour. Under the header: &quot;Demonstration on sample data. Nothing you press reaches a real warehouse. Reset puts it all back.&quot;, with Limits, Reset this workspace, How this was calculated and API. The first card opens on the headline &quot;Due now: 94 of 97 orders ready to pack, 3 short.&quot;, with &quot;Ask the dock about today&#x27;s 117 packs of candy canes. They clear all 3 orders due now.&quot;, the action first and in bold, and See the shortage beside it, the screen&#x27;s solid orange button; under it, &quot;Today&#x27;s 117 packs free 56 orders, none lost. The late 440 free 104, but lose 9 ready orders.&quot;, with its cost in bold, in the colour of Short. Under Orders, when the plan was calculated and &quot;All dates: 504 open orders: 173 ready, 139 short, 192 whose stock expires too soon, 0 released.&quot; The due boxes follow side by side, from today or overdue to later, each with its ready orders out of its open ones, the count it is out of in a lighter weight, a bar of the states&#x27; shares and a line of the other states and the baskets: green for ready, amber for short, and in the later box grey for orders whose stock expires too soon. Beside the tabs, a search box for a store and a filter by state. In the table, &quot;Positions 1 to 89: 89 ready orders&quot; with Show them, and &quot;Candy canes run out at position 89: the 70 usable packs are taken. Later orders that need them are short.&quot; Among the rows, Lakeview Supermarket&#x27;s row at position 93, marked Start here in an orange outline and Short, blocked by Candy Canes (12 ct), taken by earlier orders, highlighted, with Why not? filled beside its state, and a lighter Why not? on the other short rows. On the right, the Release box with Review today&#x27;s release (94 orders); Contest tasks, a row each for Late deliveries by supplier, Next lot to use, Humidity alerts and Dashboard, with &quot;IRIS BI dashboards · sign in as contrast_viewer&quot; and the sign-in itself folded behind Show the sign-in; In Supply Chain Orchestrator now; and &quot;Press Why not? on an order that is not ready, or a store&#x27;s name, to see why it can or cannot be packed today.&quot;">
  <img src="https://raw.githubusercontent.com/MxSalata/contrast/main/docs/images/board-dark.png#gh-dark-mode-only" hidden alt="Contrast&#x27;s board on the snapshot of Fri 11 Dec 2026. Nothing is pressed. In the header, the snapshot, the priority, the shelf life (&quot;Shelf life: 21 days, last day does not count&quot;) and the rules mode as quiet outlined text, the Workflow button with its count of open tasks, the humidity alert and Take the tour. Under the header: &quot;Demonstration on sample data. Nothing you press reaches a real warehouse. Reset puts it all back.&quot;, with Limits, Reset this workspace, How this was calculated and API. The first card opens on the headline &quot;Due now: 94 of 97 orders ready to pack, 3 short.&quot;, with &quot;Ask the dock about today&#x27;s 117 packs of candy canes. They clear all 3 orders due now.&quot;, the action first and in bold, and See the shortage beside it, the screen&#x27;s solid orange button; under it, &quot;Today&#x27;s 117 packs free 56 orders, none lost. The late 440 free 104, but lose 9 ready orders.&quot;, with its cost in bold, in the colour of Short. Under Orders, when the plan was calculated and &quot;All dates: 504 open orders: 173 ready, 139 short, 192 whose stock expires too soon, 0 released.&quot; The due boxes follow side by side, from today or overdue to later, each with its ready orders out of its open ones, the count it is out of in a lighter weight, a bar of the states&#x27; shares and a line of the other states and the baskets: green for ready, amber for short, and in the later box grey for orders whose stock expires too soon. Beside the tabs, a search box for a store and a filter by state. In the table, &quot;Positions 1 to 89: 89 ready orders&quot; with Show them, and &quot;Candy canes run out at position 89: the 70 usable packs are taken. Later orders that need them are short.&quot; Among the rows, Lakeview Supermarket&#x27;s row at position 93, marked Start here in an orange outline and Short, blocked by Candy Canes (12 ct), taken by earlier orders, highlighted, with Why not? filled beside its state, and a lighter Why not? on the other short rows. On the right, the Release box with Review today&#x27;s release (94 orders); Contest tasks, a row each for Late deliveries by supplier, Next lot to use, Humidity alerts and Dashboard, with &quot;IRIS BI dashboards · sign in as contrast_viewer&quot; and the sign-in itself folded behind Show the sign-in; In Supply Chain Orchestrator now; and &quot;Press Why not? on an order that is not ready, or a store&#x27;s name, to see why it can or cannot be packed today.&quot;">
</p>

*The board on a first start.*

## How it uses Supply Chain Orchestrator

Uses InterSystems Supply Chain Orchestrator's Issue Management, analysis framework, Workflow, Business KPI, Analytics Cube and data model.

<p>
  <img src="https://raw.githubusercontent.com/MxSalata/contrast/main/docs/images/architecture-light.png#gh-light-mode-only" alt="Where the parts sit. The board, React in the browser, reaches the web gateway, the only published port of a default start (8080 by default). Sam decides on the board. Docker keeps three containers running: the web gateway, the IRIS container and the weather container. The IRIS container is built on the Supply Chain Orchestrator community image, and the image build downloads the contest's 17 files into it. Inside it, Contrast's own band holds the REST API at /contrast/api/v1/, the board files, the ObjectScript classes (the only code that calls the product), the allocation engine (Embedded Python, no model) and Contrast's tables. The product's own band, used as shipped plus Contrast's cubes and 2 fields, holds issues and workflow (Business KPI, Issue, Workflow task, analysis framework), the data model (17 tables) and IRIS BI (5 cubes, 1 dashboard). The classes call the product's REST API and read its rows by SQL. Instead of the IRIS container, Contrast can install as an IPM package into an existing instance. The weather container serves the recorded humidity, which the IRIS container reads over HTTP. An optional language model, only with a key, is asked for a ranking.">
  <img src="https://raw.githubusercontent.com/MxSalata/contrast/main/docs/images/architecture-dark.png#gh-dark-mode-only" hidden alt="Where the parts sit. The board, React in the browser, reaches the web gateway, the only published port of a default start (8080 by default). Sam decides on the board. Docker keeps three containers running: the web gateway, the IRIS container and the weather container. The IRIS container is built on the Supply Chain Orchestrator community image, and the image build downloads the contest's 17 files into it. Inside it, Contrast's own band holds the REST API at /contrast/api/v1/, the board files, the ObjectScript classes (the only code that calls the product), the allocation engine (Embedded Python, no model) and Contrast's tables. The product's own band, used as shipped plus Contrast's cubes and 2 fields, holds issues and workflow (Business KPI, Issue, Workflow task, analysis framework), the data model (17 tables) and IRIS BI (5 cubes, 1 dashboard). The classes call the product's REST API and read its rows by SQL. Instead of the IRIS container, Contrast can install as an IPM package into an existing instance. The weather container serves the recorded humidity, which the IRIS container reads over HTTP. An optional language model, only with a key, is asked for a ranking.">
</p>

> **For InterSystems engineers: a three-minute code read.** One request, from the route to the reserved lot:
>
> - [`module.xml`](https://github.com/MxSalata/contrast/blob/main/module.xml): the package, its install hooks and the unit tests [`zpm "test contrast -only"`](https://github.com/MxSalata/contrast/blob/main/docs/DEVELOPING.md#the-core-suite-by-the-package-manager) runs
> - [`Contrast.API.Dispatch`](https://github.com/MxSalata/contrast/blob/main/src/Contrast/API/Dispatch.cls): the REST route table; [`Contrast.REST.ApiPage`](https://github.com/MxSalata/contrast/blob/main/src/Contrast/REST/ApiPage.cls) serves the API page
> - [`Contrast.Engine`](https://github.com/MxSalata/contrast/blob/main/src/Contrast/Engine.cls): Embedded Python, its self-test in XData held to a checksum
> - [`allocate.py`](https://github.com/MxSalata/contrast/blob/main/python/contrast_engine/allocate.py): the allocation, in queue order
> - [`Contrast.BP.ShortageAnalysis`](https://github.com/MxSalata/contrast/blob/main/src/Contrast/BP/ShortageAnalysis.cls): the process the product's issue analysis calls
> - [`Contrast.Release`](https://github.com/MxSalata/contrast/blob/main/src/Contrast/Release.cls): a release and its reservations, in one transaction
>
> Then `./scripts/verify.sh`, which needs python3, checks a running start against the reference and ends on PASS or FAIL.

Contrast is a package in the same IRIS instance as Supply Chain Orchestrator. No class of the product is changed: Contrast adds two custom fields, its KPI definitions and its own items to the product's production, sets the product's issue-analysis interval, writes the reserved quantity on the lots a release reserves, and adds each recorded receipt as a lot. It reads the product's tables by SQL; only its `Contrast.Product` classes call the product's REST API. Each part, its class and where to see it: [the architecture page](https://github.com/MxSalata/contrast/blob/main/docs/ARCHITECTURE.md).

**In Supply Chain Orchestrator now**, under the contest tasks on the board, reads the product's own KPIs, issues, workflow tasks and lots live, with no sign-in.

<img src="https://raw.githubusercontent.com/MxSalata/contrast/main/docs/images/native-trace.png" width="700" alt="Supply Chain Orchestrator&#x27;s own Visual Trace of the message session in which the candy canes&#x27; shortage was analysed. Its columns are the product&#x27;s service Queue Issue Analysis, the product&#x27;s process Run Issue Analysis, Contrast&#x27;s process Contrast.BP.ShortageAnalysis and the workflow operation ContrastDecisions. Queue Issue Analysis sends a RunIssueAnalysisRequest to Run Issue Analysis, which sends an IssueAnalysisRequest to Contrast.BP.ShortageAnalysis, which sends a workflow task request to ContrastDecisions; the task&#x27;s response comes back to Contrast&#x27;s process when the manager decides.">

*The product's own message trace of the shortage's analysis.*

## Install with IPM

Contrast also installs as an IPM package into a Supply Chain Orchestrator instance you already have. With IPM and a copy of this repository its user can write to ([the install guide](https://github.com/MxSalata/contrast/blob/main/docs/INSTALL.md#with-ipm-into-an-existing-instance) gives both), in namespace `SC`:

```text
zpm "load /path/to/contrast/ -Dload=1"
```

Once IPM lists the community package registry, `zpm "install contrast -Dload=1"` installs it by name. Then `do ##class(Contrast.Setup).Verify()` checks that it worked.

## Limits

- Ready means the order can take every ingredient it needs, at its turn in the queue, from lots that may still ship. It is not a capacity or delivery promise.
- The board uses the supplied snapshot for Friday 11 December 2026, whatever today's date is. The organisers confirmed that Friday as "today" for the contest's data, under [the contest's announcement](https://community.intersystems.com/post/intersystems-programming-contest-holiday-rush-supply-chain). Set `CONTRAST_PLANNING_DATE` before the first start to plan another day.
- Priority is committed ship date, then date placed. The start can set it to requested ship date, then date placed, instead ([settings](https://github.com/MxSalata/contrast/blob/main/docs/SETTINGS.md)). The tour and the judges' route are written for the default rule; under the requested ship date the order they follow, Lakeview Supermarket's, is ready, and the board's date column still shows the committed ship date.
- A shipment counts as stock only once it is received. Recording a receipt changes Contrast's plan and, on your own start, adds a lot to the product. A shortage that the new plan finds still goes to the product as an issue.
- Contrast releases whole orders only. Packing completion and stock use are not recorded.
- One inspection task is recorded per damp spell; findings and follow-up are not.
- By default the rules rank a shortage's options, and no language model is called. A language model can propose their order instead, with your own key for a provider and a model Contrast lists ([settings](https://github.com/MxSalata/contrast/blob/main/docs/SETTINGS.md#the-language-model)). Its answer is checked before it shows, and each call is recorded with its cost.
- What is and is not verified, and how each was checked: [the judges' guide](https://github.com/MxSalata/contrast/blob/main/docs/JUDGES.md#what-is-and-is-not-verified).

## Bonus Table

Each row in full: [the judges' guide](https://github.com/MxSalata/contrast/blob/main/docs/JUDGES.md#the-technologies-used-with-their-proof-in-full).

| Bonus Title | Proof | Added |
|---|---|---|
| Embedded Python | [`Contrast.Engine`](https://github.com/MxSalata/contrast/blob/main/src/Contrast/Engine.cls) runs the Python package [`contrast_engine`](https://github.com/MxSalata/contrast/tree/main/python/contrast_engine), the allocation engine, inside the IRIS process<br>**Check:** press **Next lot to use** on the board, or run the line under this table | + |
| Docker Container Usage | [docker-compose.yml](https://github.com/MxSalata/contrast/blob/main/docker-compose.yml) and the [Dockerfile](https://github.com/MxSalata/contrast/blob/main/Dockerfile) start Contrast on the product's community image<br>**Check:** the lines under [Run it yourself](https://github.com/MxSalata/contrast#run-it-yourself) open the board for [the judges' route](https://github.com/MxSalata/contrast/blob/main/docs/JUDGES.md) | + |
| Find a Bug in Supply Chain Orchestrator (first reproducible bug) | [sco-bug-reports #4](https://github.com/intersystems-community/sco-bug-reports/issues/4): a percentage KPI answers HTTP 500 when its denominator is zero. Filed 27 Nov 2026 by MxSalata on image 2026.1-1.7.3<br>**Check:** the report gives its steps to reproduce on a clean instance of the product's community image | + |
| Find a Bug in Supply Chain Orchestrator (second reproducible bug) | [sco-bug-reports #5](https://github.com/intersystems-community/sco-bug-reports/issues/5): date-time values in the documented ISO 8601 format never match in the data API's search. Filed 27 Nov 2026 by MxSalata on image 2026.1-1.7.3<br>**Check:** the report gives its steps to reproduce on a clean instance of the product's community image | + |
| Build Your Own Dataset | [data/weather/fixture.json](https://github.com/MxSalata/contrast/blob/main/data/weather/fixture.json) ([card](https://github.com/MxSalata/contrast/blob/main/data/weather/DATASET.md)): 48 hourly humidity readings from a public archive, re-dated to the contest's Friday, in Contrast's table [`Contrast.Data.WeatherObservation`](https://github.com/MxSalata/contrast/blob/main/src/Contrast/Data/WeatherObservation.cls), whose damp spells set [`contrastHumidityAlert`](https://github.com/MxSalata/contrast/blob/main/src/Contrast/Product/Attributes.cls), the field Contrast adds to the product's locations. [docs/samples/delivery-notes.csv](https://github.com/MxSalata/contrast/blob/main/docs/samples/delivery-notes.csv) ([card](https://github.com/MxSalata/contrast/blob/main/docs/samples/README.md)): ten authored delivery notes, for receipts in [`Contrast.Data.Receipt`](https://github.com/MxSalata/contrast/blob/main/src/Contrast/Data/Receipt.cls)<br>**Check:** **Humidity alerts** shows the spell; **Try the sample note** in **Record receipt** on the 117 packs' row fills the form | + |
| Business Intelligence Visualization | [docs/REPORT.md](https://github.com/MxSalata/contrast/blob/main/docs/REPORT.md#the-report-as-built): a Power BI Desktop report, Windows only, over two read-only SQL views: overdue shipments in red, and **Call first** names whom to call<br>**Check:** without Windows, its pictures, 30-second recording and the SQL query of [One result to check](https://github.com/MxSalata/contrast/blob/main/docs/REPORT.md#one-result-to-check) | + |
| Implement an InterSystems Community Idea | [DPI-I-767, Automatically Expose Interactive API Documentation](https://ideas.intersystems.com/ideas/DPI-I-767): [`Contrast.REST.ApiPage`](https://github.com/MxSalata/contrast/blob/main/src/Contrast/REST/ApiPage.cls): a REST dispatch class adds one `<Map>` line and a short subclass, no description file, for a page that lists its routes and sends their GET calls<br>**Check:** on [the demo](https://contrast.mxsalata.com/contrast/api/v1/discovered/docs/) or your install, `/contrast/api/v1/discovered/docs/` opens on `GET /parts/{partId}/next-lot`, Sam's question: which lot ships next | + |
| Online Demo | [contrast.mxsalata.com/contrast/](https://contrast.mxsalata.com/contrast/): no sign-in; each visitor gets a practice workspace<br>**Check:** it opens on "Due now: 94 of 97 orders ready to pack, 3 short."; [the judges' route](https://github.com/MxSalata/contrast/blob/main/docs/JUDGES.md) runs on it, and its checks in the product's own pages need your own start | + |
| IPM Package Deployment | [module.xml](https://github.com/MxSalata/contrast/blob/main/module.xml), published to the community package registry as `contrast` ([Install with IPM](https://github.com/MxSalata/contrast#install-with-ipm), [the route](https://github.com/MxSalata/contrast/blob/main/docs/INSTALL.md#with-ipm-into-an-existing-instance))<br>**Check:** in the namespace `SC`, `zpm "install contrast -Dload=1"`, then `do ##class(Contrast.Setup).Verify()`, whose last line starts `Contrast is installed and ready` | + |
| Complete the Survey | Completed on 8 Dec 2026: [the contest survey](https://forms.cloud.microsoft/r/AGuRKF5Jpn) | + |
| First Article on Developer Community | [Issues, analysis and workflow tasks in Supply Chain Orchestrator: the round trip, and the traps in it](https://community.intersystems.com/post/issues-analysis-and-workflow-tasks-supply-chain-orchestrator-round-trip-and-traps-it) | + |

The Embedded Python check, on the Docker start from the repository's folder, prints the engine's self-test as JSON:

```shell
echo 'do ##class(Contrast.Engine).Ready(.d,.f) write d,!,f.%ToJSON(),! halt' | docker compose exec -T contrast iris session IRIS -U SC
```

## Why I built it this way

In my day-to-day I solve problems and try to make users' lives easier, so I looked for the problem the four tasks were asking me to solve. I found that the four tasks shared a purpose, a question: "which orders can we pack today?" That gave me a way to decide what belonged on the board and what needed an explanation.

A fix can be right for the record you are looking at and still cost another one. In my integration work, correcting one patient's history once meant resending two bed transfers, and the first transfer kicked out the patient who was already in that bed, because the receiving system applies messages in the order they arrive, whatever date they carry. The contest's Friday has a fix with the same shape.

I kept the Friday snapshot as it is: only 3 of the 97 orders due or overdue are blocked. Receiving the 440 packs of candy canes in the late shipment would unblock those three, but the allocation would also leave 9 other orders short of gingerbread. I wanted the board to show that cost alongside the orders it makes ready.

I kept choosing a shortage option separate from approving a release because choosing what to try does not make stock available. A release needs its own approval and reserves stock once.

## Development

Contrast was built with agentic development under my direction: each feature was designed and reviewed before it was built, and every change passed an independent review and the full test suite before it was merged.

## More

- [How it uses Supply Chain Orchestrator](https://github.com/MxSalata/contrast/blob/main/docs/ARCHITECTURE.md): each product part Contrast uses, the allocation, and what is supplied data and what was added
- [Developing](https://github.com/MxSalata/contrast/blob/main/docs/DEVELOPING.md): the build, the tests, and the API's quick start
- [Install guide](https://github.com/MxSalata/contrast/blob/main/docs/INSTALL.md): the six stages, settings, stopping, updating and removing, the package-manager route, and what each line of a failed start means
- [Settings](https://github.com/MxSalata/contrast/blob/main/docs/SETTINGS.md): every setting and its default
- [Licence](https://github.com/MxSalata/contrast/blob/main/LICENSE): MIT
- Contest data: the organisers' [setup repository](https://github.com/isc-chlangle/sc-developer-contest-setup/tree/90f15b90705043aab2cd79092db925acc3604a62/dataset), MIT, downloaded by the build and not stored here
