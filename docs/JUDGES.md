# Contrast: the judges' route

**Where to look, by the contest's criteria.**

| Criterion | Where to look |
|---|---|
| Complexity | [Check it in the product's own pages](#check-it-in-the-products-own-pages): the product's issue, its analysis framework running Contrast's process and the Workflow task, and on your own start the lots a release reserves and the lot a receipt adds. The allocation runs in Embedded Python, held order by order to a second implementation of its rules ([what is and is not verified](#what-is-and-is-not-verified)); [the architecture page](ARCHITECTURE.md#supplied-data-and-what-contrast-adds) draws which records are the product's and which are Contrast's. **On the route:** step 4, the analysis in the product's Visual Trace; step 6, the lots the release reserves |
| Clarity of Instructions | The README's [Run it yourself](https://github.com/MxSalata/contrast#run-it-yourself), the route below with what to press and what to look for at each step, and [the install guide](INSTALL.md) for a start that stops or an install with IPM. **On the route:** step 1, the board of a fresh start, with no setting, key or sign-in |
| Developer Experience | [The development guide](DEVELOPING.md): the build, the tests and the API. **For developers: API** at the foot of the board opens the API page, and `scripts/verify.sh` checks a running start against the reference. **On the route:** after step 6, the next-lot call of task 2, below |
| Applicability | Sam's question on the contest's own data, which orders can be packed today and what a delivery would cost, then the contest's tasks below, each with its check; [before using it in a real warehouse](ARCHITECTURE.md#before-using-this-in-a-real-warehouse) says what it does not do yet. **On the route:** step 3, the gain and the cost of each delivery; then step 6, the packing list |
| Usability | The route below, or **Take the tour** on the page; the demo with no sign-in; light and dark, the keyboard, and a phone. **On the route:** step 2, **Why not?** in plain words |

**Since 28 December 2026** the online demo is a copy of Contrast that runs in your browser on recorded answers, with no Supply Chain Orchestrator behind it. Where this guide says the demo does something in the product, the copy replays what the live demo recorded and says so on the page; an installation does each of them in the product.

**Without an install**, [the online demo](https://contrast.mxsalata.com/contrast/) runs this route on the board, with no sign-in: each visitor gets a practice workspace of their own. On the demo, your practice workspace's shortage is analysed in Supply Chain Orchestrator as it opens: the first card usually reads "Checking." for a few seconds, then names the action. The checks in the product's own pages, and the IRIS BI dashboard, need your own start.

**The demo's limits.** A practice workspace ranks the options by the rules alone; its releases reserve nothing in Supply Chain Orchestrator, and its receipts stay in Contrast.
What else differs there, and the demo's quotas, are in the fold below.

**In Supply Chain Orchestrator's own pages**, on your own start, check that:

- the shortage is an issue that the product's own Business KPI raised, in `SC_Data.Issue`;
- the product's own `Run Issue Analysis` calls Contrast's process, `Contrast.BP.ShortageAnalysis`, in its Visual Trace;
- after step 6, the release's reservations stand on the product's own lots, under `quantityReserved` in `SC_Data.ProductInventory`.

Each with its query, its sign-in and what you will see: [Check it in the product's own pages](#check-it-in-the-products-own-pages).

**More:** [the technologies used, with their proof](#the-technologies-used-with-their-proof-in-full); [what is and is not verified](#what-is-and-is-not-verified); [the route step by step](https://github.com/MxSalata/contrast/blob/main/docs/JUDGES-STEPS.md).

<details>
<summary>Before the route: the demo in full, installing, your address, the API at a terminal, and what the counts include</summary>

> **On the demo**, a practice workspace differs from your own start: the rules alone rank the options; the row **Dashboard** reads "On your own start it opens the IRIS BI dashboard"; releases reserve nothing in Supply Chain Orchestrator and receipts stay in Contrast, so the 813 and 836 units of the product's checks are an installation's; the candy canes' issue reads "raised by API". Reloading the page, as step 4 asks, is safe there. The demo holds 400 visitors, 240 requests a minute each, 240 open visitor issues, 2,000 visitor issues and 2,000 visitor tasks a day; each address takes at most a quarter of each issue limit.

To install, use the three lines of the README's [Run it yourself](https://github.com/MxSalata/contrast#run-it-yourself); for a start that stops, a busy port and everything else about installing, see [the install guide](https://github.com/MxSalata/contrast/blob/main/docs/INSTALL.md). The first time, the start prints several hundred lines of the images' build, then lines that read `Waiting` while the instance goes through its six stages, often a minute or more with nothing new; it is done when it returns on lines that read `Healthy`.

**Your address** is `http://localhost:8080/` on a default start, with your own port if you started on another. Every page below is given as a path after your address, such as `/contrast/` for the board; every command below uses port 8080: put your port in its place. Docker on a server or a virtual machine? From another computer the page does not answer, so from your own computer open a tunnel first and use the same address there, or see [the install guide](https://github.com/MxSalata/contrast/blob/main/docs/INSTALL.md#with-docker) for the setting that opens it to your network:

```shell
ssh -L 8080:localhost:8080 <user>@<server>
```

At a terminal, `curl` of `/contrast/` answers with a redirect to `/contrast/index.html`, which is normal: add `-L` to follow it. The page is drawn in the browser, so the board's headline is not in that answer; the API gives its counts, from the repository's folder:

```shell
curl -s "http://localhost:8080/contrast/api/v1/board?limit=1" | python3 -c "import json, sys; print(json.load(sys.stdin)['summary']['dueNow'])"
```

Under `orders`, `ready` and `short` it gives the headline's 97, 94 and 3.

**What the counts include.** The 504 open orders are the 400 orders whose status is Open and the 104 partly shipped orders that still have baskets to pack; the other 16 partly shipped orders have nothing left to pack and are not counted. The 97 due now are those of the 504 whose committed ship date is Friday 11 December or earlier, 82 overdue and 15 due that day, and orders due the same day are served by date placed. The same data counted in other ways gives other totals: 400, the orders whose status is Open alone; 520, those 400 and all 120 partly shipped orders, the 16 with nothing left among them; 109 and 93, the orders of those 520 whose committed ship date is on or before, or before, 11 December; 140, the orders of the 504 due by Monday 14 December.

</details>

On this route you will see why one order cannot be packed, weigh a fix, record a decision, release the 94 orders due now that are ready, then record the 117 packs of candy canes expected today and release the last 3. The contest data is a snapshot of Friday 11 December 2026, so the board shows that Friday whatever today's date is. The times of your own actions, such as the time after "Decided", are today's real time on the warehouse's clock (EST); the plan stays on that Friday. Every figure below holds on a fresh Friday workspace with default settings: to get back to one, press **Reset this workspace** at the top right of the page.

## The route in seven steps

From this table, the route takes about three minutes once Contrast runs, with reading (walked on a real start: its 18 presses, 10 of them in step 7, and the page's own waits, about 20 seconds in all, with the table and each step's words read at 240 words a minute and 2 to 5 seconds to find each press); allow longer to read each screen in full and to check what you see. **Take the tour**, at the top right of the page, walks the same seven steps on the page itself, with the same figures. Next makes three of the presses, and at three steps the press is yours. Each step points at what it names, shows each press Next makes before making it, and says under the hood what runs it, in Contrast and in Supply Chain Orchestrator. The last column is optional, and each of its checks says from when it holds; you can also leave them all to the route's end and make [the checks of the finished route](https://github.com/MxSalata/contrast/blob/main/docs/JUDGES.md#check-it-in-the-products-own-pages) instead.

| Step | Press | Look for | Check in the product's own pages |
|---|---|---|---|
| 1. The board | Open `/contrast/` | "Due now: 94 of 97 orders ready to pack, 3 short." | **From a minute after the start:** the shortage is already an issue in the product, as the [first claim](https://github.com/MxSalata/contrast/blob/main/docs/JUDGES.md#check-it-in-the-products-own-pages) says |
| 2. What Lakeview Supermarket's order needs | **Why not?** on the row marked "Start here" | "Needs 4 packs of candy canes, and none are left at position 93: earlier orders took all 70 usable packs by position 89." | None: the answer is Contrast's own plan |
| 3. The shortage and its options | **See the shortage** | On the late 440's row of the table, due now 94 → 97, +104 ready, 9 short, net +95 | **Until step 4:** the decision waits as a task for `contrast_sam`, role `ContrastDecisions`, in the product's worklist, `/csp/sc/EnsPortal.WFWorklist.zen?$NAMESPACE=SC`. Sign in as `SuperUser`; `docker compose exec contrast cat /durable/contrast/admin-password.txt` prints the password |
| 4. Choose Ask the dock, then Decide | Card **A Ask the dock**, then **Decide: ask the dock** under the cards, once they can be chosen: on a first start, under a minute after the start | "Decided", the warehouse time (EST), then "ask the dock about Prairie Crunch Snacks' 117 packs of candy canes, promised Sun 13 Dec, expected Fri 11 Dec.": the date the supplier promised, then the arrival the supplied data expects. A decision cannot be taken back; **Reset this workspace** puts everything back. | **From now on:** the Visual Trace of the analysis, `/csp/sc/EnsPortal.VisualTrace.zen?SESSIONID=5&$NAMESPACE=SC`, with the same sign-in: the product's `Run Issue Analysis` calls `Contrast.BP.ShortageAnalysis`, and the task's answer comes back |
| 5. Review today's release | **Back to the board**, then **Review today's release (94 orders)** | four tiles: 94 orders, 116 baskets, 813 units to reserve, 23 lots | None: nothing is reserved yet |
| 6. Release these 94 orders | **Release these 94 orders** | "Due now: 94 of 97 orders released, 3 short." | **Until step 7:** in the SQL page, the stock query of [the claims](https://github.com/MxSalata/contrast/blob/main/docs/JUDGES.md#check-it-in-the-products-own-pages) returns `23` and `813.00`; the worklist lists the packing task, for `contrast_packer` |
| 7. Record the 117 packs and release the last 3 | **See the shortage**; **Record receipt of today's 117 packs**, under the decision, which opens the receipt of Prairie Crunch Snacks' 117, "Expected today"; **Expiry date** 31 Dec 2028 (the data gives none); **See what this changes**; **Record receipt**; **Back to the board**; **Review today's release (3 orders)**; **Release these 3 orders** | "Due now: 97 of 97 orders released. Today's release is done; 1 decision for later dates stays open." | **From now on:** the stock query returns `24` and `836.00`: the receipt is a lot of the product now ([the claims](https://github.com/MxSalata/contrast/blob/main/docs/JUDGES.md#check-it-in-the-products-own-pages)). The product now holds 3 issues and, within two minutes of the receipt, 5 workflow tasks. |

In **See the shortage**, every figure of a shipment counts its packs as keeping long enough for every order: the data gives a shipment on its way no expiry date.

Each step in full, with what to press, everything the screen shows on the way and why each figure is what it is: [the route step by step](https://github.com/MxSalata/contrast/blob/main/docs/JUDGES-STEPS.md).

- **Light or dark:** press **Dark** beside **Limits**. Your choice is kept on this device; until you choose, the page follows your device's setting. It always follows your device's request for more contrast.
- **Never colour alone:** every state on the board is a word and a mark as well as a colour.
- **Without a mouse:** tick a ready order with Space, open the release review from the bar with Enter, leave it with Escape, then press **Clear**: nothing is reserved. Every step of a release, to the packing list, works the same way.

## Check it in the product's own pages

When the route is done, what Contrast says it does through Supply Chain Orchestrator is in the product's own records: its issues, its workflow tasks, its lots and its KPI definitions. Each row below says when it holds: after step 7, or at any step. Sign in as `SuperUser`, with the password this line prints from the repository's folder (signed in to the worklist as `contrast_worklist`, press **Logout** at the top of the worklist first); the pages under `/contrast/bi/` ask for the sign-in once more:

```shell
docker compose exec contrast cat /durable/contrast/admin-password.txt
```

On an install with IPM, the password is your instance's own; in Git Bash, see [the administrator password](https://github.com/MxSalata/contrast/blob/main/docs/INSTALL.md#the-administrator-password). A query goes into the Management Portal's SQL page in namespace `SC`, `/csp/sys/exp/%25CSP.UI.Portal.SQL.Home.zen?$NAMESPACE=SC`: paste it into the box under **Execute Query** and press **Execute**. The product's pages show times in UTC; Contrast's page shows the warehouse's time (EST), five hours earlier. Without a sign-in, **In Supply Chain Orchestrator now**, under the contest tasks on the board, reads the same records live through Contrast's route `GET /contrast/api/v1/product-held/{group}`.

| Claim | Where to check it | What you will see, and when |
|---|---|---|
| The shortage is an&nbsp;issue that the&nbsp;product's own Business&nbsp;KPI raised | Query: `SELECT uid, triggerType, triggerObjectId, status, processName FROM SC_Data.Issue` | **After step 7:** 3 issues: the candy canes' first decision, raised by `ContrastDecisionRequired`, and the damp spell, raised by `ContrastDampSpell`, both with `KPI` under `triggerType` ([picture](https://github.com/MxSalata/contrast/blob/main/docs/images/native-issues.png)); then the candy canes' next decision, which the receipt opened and which reads `API` under `triggerType` |
| It is analysed in the&nbsp;product's analysis framework | The Visual Trace of the analysis session, `/csp/sc/EnsPortal.VisualTrace.zen?SESSIONID=5&$NAMESPACE=SC`; the fold below has the query that gives the session's number | **After step 7:** the product's `Queue Issue Analysis` and `Run Issue Analysis` call `Contrast.BP.ShortageAnalysis`, which sends the decision task, and the task's answer has come back to it ([picture](https://github.com/MxSalata/contrast/blob/main/docs/images/native-trace.png)) |
| The decision waits as a&nbsp;task in the&nbsp;product's workflow | The product's worklist, `/csp/sc/EnsPortal.WFWorklist.zen?$NAMESPACE=SC`, and the query `SELECT ID, TaskStatus_RoleName, %Actions, %Action, %UserName, TaskStatus_IsComplete FROM EnsLib_Workflow.TaskResponse` | **After step 7:** within two minutes of the receipt, 5 tasks. The candy canes' first decision shows `A` under `%Action` and `contrast_sam` under `%UserName`: Sam's decision completes the task in the product as `contrast_sam`, the workflow user Contrast answers for ([picture](https://github.com/MxSalata/contrast/blob/main/docs/images/native-tasks.png)). The candy canes' next decision is open. The task offers no actions in the product's own inbox: decisions are answered on Contrast's page |
| A release opens a&nbsp;packing&nbsp;task in the&nbsp;product's worklist | The same worklist and query | **After step 7:** the packing task of step 6, for `contrast_packer`, role `ContrastPacking`, and a second packing task, for the last 3 orders; the query shows the actions each offers, `Started,Withdrawn` |
| The release reserves stock on the&nbsp;product's own&nbsp;lots | Query: `SELECT COUNT(*) AS lots, SUM(quantityReserved) AS units FROM SC_Data.ProductInventory WHERE quantityReserved > 0` | **After step 7:** `24` and `836.00`, within a minute of the last release: the receipt's lot is one of the product's lots now, and holds the last release's 8 packs of candy canes |
| A recorded receipt is a&nbsp;lot of the&nbsp;product | Query: `SELECT uid, productId, quantity, expirationDate, quantityReserved FROM SC_Data.ProductInventory WHERE uid %STARTSWITH 'contrast-'` | **After step 7:** one row: the receipt's 117 packs, expiring 31 Dec 2028, 8 reserved. After Reset this workspace: no row, within a minute |
| A scan of a&nbsp;packing list is a&nbsp;message in the&nbsp;product's trace | Query: `SELECT SessionId, SourceConfigName, TargetConfigName FROM Ens.MessageHeader WHERE SourceConfigName = 'Contrast.BS.PickScanner'` | **After step 7:** if you scanned a lot at step 6, a session for each scan, from `Contrast.BS.PickScanner` to `Contrast.BO.PickRecorder`; the scan's Message link on the packing list opens it |
| Business&nbsp;KPIs are defined in the&nbsp;product, and two&nbsp;of&nbsp;them raise its&nbsp;issues | Query: `SELECT name, type, baseObject, issueKpi, analysisService, status FROM SC_Core_Analytics_KPI.KpiDefinition WHERE name %STARTSWITH 'Contrast'` | **At any step:** Seven KPI definitions; the two issue KPIs carry `1` under `issueKpi` and name their analysis process ([picture](https://github.com/MxSalata/contrast/blob/main/docs/images/native-kpis.png)) |
| The product itself works out a&nbsp;KPI's value | In a terminal, the product's KPI call printed under this table | **At any step:** `"value":60`, with `"rawValue":994` and `"baseValue":1667`: the product's own whole number for the 59.6% on time by the promised date of the board's tile "Suppliers on time": the product rounds up to a whole number |
| The suppliers are scored on the&nbsp;product's own shipment&nbsp;cube | The pivot in the Analyzer, `/contrast/bi/_DeepSee.UI.Analyzer.zen?PIVOT=Contrast/SupplierOnTimeCommitted.pivot` | **At any step:** the pivot sits on `SupplyShipmentCube`, the product's cube of supply shipments ([picture](https://github.com/MxSalata/contrast/blob/main/docs/images/native-pivot.png)) |
| Both deliveries of the&nbsp;shortage are tried in the&nbsp;product's Scenario&nbsp;Analysis | On the shortage view, **Try both deliveries in Supply Chain Orchestrator**, under the options, makes Contrast's calls: `POST /contrast/api/v1/shortages/{episodeId}/sco-runs` starts the run and answers at once with the run as Contrast holds it, state `requested`; `GET /contrast/api/v1/shortages/{episodeId}/sco-runs/latest`, which the page asks until the run ends, answers with the run as read back from the product, its figures for each delivery beside Contrast's plan. **Inspect the run** names the run; with curl, `/api/SC/scsam/v1/scenarioanalysis/<uid>` after your address gives the product's own record of it ([how it runs](https://github.com/MxSalata/contrast/blob/main/docs/ARCHITECTURE.md#the-deliveries-tried-in-scenario-analysis)) | **At any step:** a run tries the deliveries on your workspace as it is when you press; a release or a receipt recorded after it marks it as made before them. On a fresh workspace: `complete`, and in both columns today's 117 packs +56 ready, none short, the late 440 +104 ready, 9 short, the same 9 orders, Neither no change, with Contrast's plan counting the packs as lasting long enough for every order and the run dating each lot it receives one day after the latest lot of that ingredient in its snapshot; the record reads `Complete`, with an option for each delivery and an option for neither, each holding `ContrastOrdersMadeReady` and `ContrastReadyOrdersMadeShort`, and its `recommendation` is the snapshot of today's 117 |

The product's KPI call, in a terminal, from the repository's folder; it reads the administrator password from the container. In PowerShell, type `curl.exe` where this guide's commands say `curl`, since `curl` there names another command:

```shell
curl -u "SuperUser:$(docker compose exec -T contrast cat /durable/contrast/admin-password.txt)" "http://localhost:8080/api/SC/scbi/v1/kpi/values/ContrastSupplierOnTimeCommitted"
```

Or type the password when it asks for it:

```shell
curl -u SuperUser "http://localhost:8080/api/SC/scbi/v1/kpi/values/ContrastSupplierOnTimeCommitted"
```

It answers `{"kpiName":"ContrastSupplierOnTimeCommitted","values":[{"label":"kpi","value":60,"details":{"rawValue":994,"baseValue":1667}}]}`.

A part's first shortage issue is raised by the product's own Business KPI. Every later issue of that part Contrast raises through the product's issue API, which is why the candy canes' next decision reads `API` after step 7 ([the architecture page](https://github.com/MxSalata/contrast/blob/main/docs/ARCHITECTURE.md) says how). Either way the issue is analysed by Contrast's process in the product's framework and waits as a task in the product's workflow: `processName` reads `Contrast.BP.ShortageAnalysis` for each.

What is not the product's: the plan, the allocation, the releases and the receipts are Contrast's own records, in the SQL schema `Contrast_Data`. Stock and orders are read from the product's tables by SQL, which no page of the product can show. A decision is made on Contrast's page, never in the product's inbox.

<details>
<summary>What the same checks show before step 7, and on a workspace made by Reset this workspace</summary>

**The shortage's issue. From the first minute after a start until step 7:** Two issues, both with `KPI` under `triggerType`: the candy canes' decision, raised by `ContrastDecisionRequired`, and the damp spell, raised by `ContrastDampSpell`. **On a workspace made by Reset this workspace:** the new issues read `API` and `externalEvent` under `triggerType`: Contrast raised them through the product's issue API; for the rows with `KPI`, use [a start from clean](https://github.com/MxSalata/contrast/blob/main/docs/INSTALL.md#start-again-stop-update-remove).

**The analysis. From the first minute after a start:** the product's `Queue Issue Analysis` and `Run Issue Analysis` call `Contrast.BP.ShortageAnalysis`, which sends the decision task. **After step 4:** the task's answer has come back to it.

**The decision task. After step 3, before step 4:** a task for `contrast_sam`, role `ContrastDecisions`, not complete. **After step 4:** the query shows `A` under `%Action` and `contrast_sam` under `%UserName`.

**The packing task. After step 6, before step 7:** a task for `contrast_packer`, role `ContrastPacking`; the query shows the actions it offers, `Started,Withdrawn`.

**The reserved stock. After step 6, before step 7:** `23` and `813.00`: the lots and the units of the release review ([picture](https://github.com/MxSalata/contrast/blob/main/docs/images/native-reserved.png)), within a minute of the release, usually a few seconds, as Contrast writes the lots in turn.

On a first start, after step 6 and before step 7, each of the queries in the fold below about an issue or a task returns a single row. After step 7, the workflow task's query also lists the candy canes' next decision task, `Candy canes short: decide what to do [base/di-1-PART001-1-r2]`, open.

To get back to a fresh Friday workspace, press **Reset this workspace** at the top right of the page: it gives back the supplied Friday, and Supply Chain Orchestrator keeps its records of the earlier workspace, such as its issues and workflow tasks. On your own install, [a start from clean](https://github.com/MxSalata/contrast/blob/main/docs/INSTALL.md#start-again-stop-update-remove) also gives one, without those records.

</details>

<details>
<summary>The queries, and the row each returns</summary>

The shortage's issue, raised by Contrast's issue KPI on the candy canes, analysed by Contrast's process in the product's production and closed once the decision is recorded on its task:

```sql
SELECT uid, status, processName, resolutionType FROM SC_Data.Issue WHERE triggerObjectId = 'ContrastDecisionRequired' AND impactedObjectId = 'PART001'
```

The issue's id, then `closed`, `Contrast.BP.ShortageAnalysis` and `bpl`.

Its workflow task, which the shortage view's "Decision task" link opens:

```sql
SELECT ID, %Subject, TaskStatus_RoleName, %Action, TaskStatus_IsComplete FROM EnsLib_Workflow.TaskResponse WHERE %Subject LIKE '%PART001%'
```

The task's number, as the link shows it, then `Candy canes short: decide what to do [base/di-1-PART001-1-r1]`, `ContrastDecisions`, `A` (Ask the dock) and `1` (done).

The humidity issue, raised by Contrast's issue KPI on the warehouse's location; its inspection decision waits in the worklist:

```sql
SELECT uid, status, processName, impactedObjectId FROM SC_Data.Issue WHERE triggerObjectId = 'ContrastDampSpell'
```

The issue's id, then `workflow` (`closed` once Inspect or Dismiss is chosen), `Contrast.BP.HumidityAnalysis` and `LOC-WARE-001`.

Choosing Inspect sends an inspection task, to a role of its own, `ContrastInspectors`; **Mark inspected**, on the task's page, answers it, and so does the product's own Workflow inbox, signed in as SuperUser (**Accept**, then **Done**):

```sql
SELECT ID, TaskStatus_RoleName, %Action, %UserName, TaskStatus_IsComplete FROM EnsLib_Workflow.TaskResponse WHERE TaskStatus_RoleName = 'ContrastInspectors'
```

The task's number, then `ContrastInspectors`, `Done`, `contrast_sam` and `1` (done); answered in the product's inbox, it names `SuperUser` instead of `contrast_sam`.

The KPI definitions Contrast adds to the product, a row each:

```sql
SELECT name, type, baseObject, issueKpi, analysisService, status FROM SC_Core_Analytics_KPI.KpiDefinition WHERE name %STARTSWITH 'Contrast'
```

7 rows: `ContrastSupplierOnTimeRequested`, `ContrastSupplierOnTimeCommitted`, `ContrastPartsShort`, `ContrastStockInsideWindow`, `ContrastDampHours`, `ContrastDecisionRequired` and `ContrastDampSpell`. The last 2 are the issue KPIs: each has `1` under `issueKpi` and its analysis process beside it, `Contrast.BP.ShortageAnalysis` and `Contrast.BP.HumidityAnalysis`.

The session of the shortage's analysis in the product's message trace (step 4):

```sql
SELECT MIN(SessionId) AS session FROM Ens.MessageHeader WHERE TargetConfigName = 'Contrast.BP.ShortageAnalysis'
```

Its number, which goes after `SESSIONID=` in the Visual Trace's address.

What the release of step 6 reserved, on the product's own lots:

```sql
SELECT COUNT(*) AS lots, SUM(quantityReserved) AS units FROM SC_Data.ProductInventory WHERE quantityReserved > 0
```

`23` and `813.00`: the lots and the units of the release review, within a minute of the release, usually a few seconds, as Contrast writes the lots in turn. After step 7: `24` and `836.00`.

After **Reset this workspace**, the product keeps the earlier rows and closes those still open: the earlier humidity issue then reads `closed`, beside the new issue that the reset raises, and the workflow task's query also lists the next workspace's tasks, such as `Candy canes short: decide what to do [base/di-2-PART001-1-r1]`. A [start from clean](https://github.com/MxSalata/contrast/blob/main/docs/INSTALL.md#start-again-stop-update-remove) gives the rows above again.

</details>

## The four contest tasks, one check each

The README's table, [The four contest tasks](https://github.com/MxSalata/contrast#the-four-contest-tasks), names the product features each task uses. On the board, the block "Contest tasks", in the right-hand column under the Release box, has one row for each. Here is what each row opens, and a command to run where there is one, with the state it starts from: only task 2 depends on the route.

<details>
<summary>What the rows read before you open them</summary>

Each row gives an answer or what the task answers: "Late deliveries by supplier", "40.4% late against the promised date"; "Next lot to use", "Gingerbread Cookies (10 ct)" with "Lot 7c6c1fec" and "expires 4 Jan 2027" (under `CONTRAST_SHELF_LIFE_LAST_DAY=counts`, "Lot d205327a" and "expires 1 Jan 2027"); "Humidity alerts", "damp spell, 11 hours (replay)"; and "Dashboard", "IRIS BI dashboards · sign in as contrast_viewer" on a local install ("IRIS BI, opens a sign-in page" where the workspace does not give the sign-in). The four rows are there from the first moment; a row with nothing to open yet says why, as plain text: "no readings yet" under "Humidity alerts" until the weather replay has given a reading, and "ready in a minute" under "Dashboard" until the dashboard is ready. "Next lot to use" reads "first to expire that may still ship" until the board has answered.

</details>

**Task 1, Supplier Performance KPI.** Starting state: any. The row "Late deliveries by supplier" opens the list over the board, and its first line reads "40.4% of deliveries arrived after the supplier's promised date. Most often late: North Pole Confections, 44.4% after the date it promised, 5.6% after the date we asked for." The second share is the list's column "Late against the date we asked for": 17 of 304.

<details>
<summary>Task 1 in full: the list, the tile and the product's own value</summary>

On the board, the tile "Suppliers on time" reads 59.6% by the promised date (994) and 82.8% by the date we asked (1,381), of 1,667 deliveries, with "4 in 10 arrived late", which explains itself as "4 in 10 late against the promised date" (on a screen 1920 wide or more: "North Pole Confections: 44.4% after its promise · 5.6% after our date"); its link **Late deliveries by supplier** opens the same list. The list, for delivered shipments from Fri 20 Nov 2026 to Fri 11 Dec 2026, most often late first; each percentage is of the row's Delivered figure:

| Rank | Supplier | Delivered | Late against the promised date | Late against the date we asked for |
|---|---|---|---|---|
| 1 | North Pole Confections | 304 | 135 (44.4%) | 17 (5.6%) |
| 2 | Golden Oven Bakery | 292 | 127 (43.5%) | 106 (36.3%) |
| 3 | Prairie Crunch Snacks | 267 | 114 (42.7%) | 108 (40.4%) |
| 4 | Ribbon & Box Packaging | 269 | 107 (39.8%) | 7 (2.6%) |
| 5 | Harvest Hollow Nut Co. | 259 | 99 (38.2%) | 19 (7.3%) |
| 6 | Cocoa Ridge Chocolatiers | 276 | 91 (33.0%) | 29 (10.5%) |
| | All suppliers | 1,667 | 673 (40.4%), 4 in 10 late | 286 (17.2%) |

Contrast shows a KPI's own counts to one decimal: for Cocoa Ridge Chocolatiers, 185 of 276 on time by the promised date, 67.0%. The product's own value for that KPI is a whole number, rounded up: 68. For all suppliers together it is 60, for 994 of 1,667: the call that returns it is under [Check it in the product's own pages](https://github.com/MxSalata/contrast/blob/main/docs/JUDGES.md#check-it-in-the-products-own-pages).

On the page the list has a sixth column, "Overdue, not yet delivered", which counts the shipments still on the way that are past the date the supplier promised: on the contest's data Cocoa Ridge Chocolatiers, ranked last, has 8 of the 22, the late candy canes among them.

Each supplier's name in the list opens its record in the same window, the shipments behind its row: for North Pole Confections its 3 overdue shipments still on the way, the longest 7 days past the promised date, then its 304 deliveries newest first, each on time or days late against the date we asked for and the date promised, 135 of them late against the promised date and 17 against the date we asked for.

</details>

**Task 2, Next-Expiring Lot API.** Starting state: the board after the release of step 6, before step 7. The row "Next lot to use" opens the view "Next lot to use" over the board on the request of the command below, and the API gives the same answer. Run this command, or open the address inside the quotes in your browser. It asks for the next lot of gingerbread cookies (`PART004`), for one unit, for an order shipping on 11 December:

```shell
curl "http://localhost:8080/contrast/api/v1/lots/next?part=PART004&quantity=1&shipDate=2026-12-11"
```

The answer has `"result": "covered"` and the lot `7c6c1fec-05e8-4c04-864c-c1be8d6d942e` (gingerbread cookies, expiring `2027-01-04T16:46:00`), with `"freeEligibleUnits": 169` and five lots under `skipped`: one `expired` and four `shelf_life_too_short`.

<details>
<summary>Task 2 in full: the view, and the API page</summary>

The row on the board names the same lot as the start's task 2 line and the call: 7c6c1fec, expiring 4 Jan 2027; under `CONTRAST_SHELF_LIFE_LAST_DAY=counts` it names d205327a.

Before the release the same call answers `"freeEligibleUnits": 233`: the release reserved 64 units from that lot. If you run this task before step 6, the free units quoted here read 233 in place of 169. The view opens on the request of the call above, Gingerbread Cookies (10 ct), one unit, the planning date: its answer begins "Use lot 7c6c1fec next: expires 4 Jan 2027", then reads "First to expire among the lots that last past 1 Jan 2027 (Shelf life: 21 days, last day does not count). Those lots hold 169 units free in all." Under it, "Each reading of the 21st day" puts each reading's lot on its own row and marks the setting in force "in force": "Last day counts" with lot d205327a, marked "expires on the 21st day", and "Last day does not count" with lot 7c6c1fec, which expires 4 Jan 2027. Under "Lots passed over", the lots that expire too soon, each "Too close to expiry to ship". **Close** returns to the board. With the default settings, for a shipment on 11 December, a lot expiring after 1 January is eligible; a lot expiring on 1 January is not. Under "Another request", set the Ingredient to Peppermint Bark (8 oz): the answer begins "Use lot 1c9129bd next: expires 2 Jan 2027", and no table of the two readings follows, as both take the same lot. Before the release, for an ingredient that an open shortage names, such as Candy Canes (12 ct), a line under the answer says how its free figure agrees with the board: "Free means not reserved by a release. Today's plan uses all 70 usable candy canes by queue position 89; later orders that need them are short."

**For developers: API** at the foot of the board opens the instance's API page in a new tab, `/contrast/api/v1/docs/`, which lists every call in the instance's description. **Try this first** fills in a next-lot request for `PART004`, quantity 1, ship date 2026-12-11; one press of **Send** shows the instance's own answer. The page sends GET requests only; every call, of any method, comes with a curl command to copy. **API** at the end of the header's second line opens it too, and the view **Next lot to use** has **Open in the API page** beside its address, which opens the page at that call with the view's own request and shows this instance's answer to it at once, under "Answer from this instance", above the description's example.

</details>

#### How the shelf-life rule was read

The contest's task asks to skip "lots expiring too soon to ship (i.e. within the next 3 weeks)". Contrast reads the three weeks as including the 21st day, so a lot that expires exactly 21 days after the ship date is too soon to ship. Of the lots that last past 1 January 2027, 21 days after the ship date, lot `7c6c1fec` is the first to expire. A warehouse that accepts a lot with exactly 21 days left changes one setting, `CONTRAST_SHELF_LIFE_LAST_DAY=counts`, and the answer for PART004 is then lot `d205327a`. The contest's organisers accept either reading ([their answer](https://community.intersystems.com/post/intersystems-programming-contest-holiday-rush-supply-chain#comment-289096)). In the board's answer from the API (`GET /contrast/api/v1/board`, its `summary.byState`), 178 orders are then ready with 241 baskets, 144 short and 182 whose stock expires too soon, where the default gives 173 ready with 231 baskets, 139 short and 192. The page and the API show both answers: `shelfLifeLastDay` names the reading the answer follows, and `otherReading` gives the lot the other reading takes where they differ; in the view, the table "Each reading of the 21st day" gives each reading its own row, "Last day counts" with lot d205327a, marked "expires on the 21st day", and "Last day does not count" with lot 7c6c1fec, which expires 4 Jan 2027; the reading in force is marked "in force". In the header, **Shelf life: 21 days, last day does not count** opens both readings side by side, worked out when opened; `GET /contrast/api/v1/rules/last-day` gives the same.

**Task 3, Humidity Alerts.** Starting state: any; after **Reset this workspace**, the cards and the **Decide** button are back within a minute. The row "Humidity alerts" opens the panel "Humidity alerts" over the board; **Close** or Escape returns. The replay holds one damp spell: three or more hourly readings in a row at 80% humidity or more. The same facts come from the API:

```shell
curl "http://localhost:8080/contrast/api/v1/weather/status"
```

It answers with `"freshness": "replay"` and the episode `ex-fixture-2026121103`, 11 hours, peak 86.

<details>
<summary>Task 3 in full: the panel and the tile</summary>

It opens with a sentence on what the alert is and what **Inspect** and **Dismiss** do: "This is a practice alert from recorded weather, replayed as this week's: long damp spells can soften biscuits and sweets in their packs, so Inspect asks for a check of the stock and Dismiss decides that none is needed." Under it comes "Humidity alert: estimated outdoor humidity near CrunchCo Distribution Center has been at or above 80% for 11 hours, peak 86%.", with "(replay)" and "Last reading 08:00 Fri 11 Dec, warehouse time (EST)." beside it. On the board, the tile "Humidity" reads "Replay of recorded humidity (13 to 15 Nov 2026), shown as 9 to 11 Dec" and "1 damp spell, 11 h, peak 86%", and its link **Humidity alerts** opens the same panel. The panel gives the options as cards, "Inspect", "Ask for an inspection of the stock at CrunchCo Distribution Center.", and "Dismiss", and a **Decide** button under them: a press on a card chooses it, and **Decide: inspect** decides. Under them it shows the 48 hourly readings as a chart and the spell: 11 consecutive hourly readings, Thu 22:00 to Fri 08:00; and under those, "The recorded weather is meant to raise one inspection decision; this workspace has one."

</details>

#### How Data Integration was read

The readings come from outside IRIS: the `weather` container serves the recording over HTTP, and Contrast's weather service in the product's production reads it every 10 minutes. That weather service is a business service of IRIS interoperability (`Ens.BusinessService`), the layer the product's Data Integration is built on; Contrast makes no Data Integration record in the product. The organisers accept data integration code written by hand in place of the product's generator ([their answer](https://community.intersystems.com/post/doubt-sco-workbench#comment-289008)). Each damp spell then raises an issue through the Business KPI `ContrastDampSpell`, with its inspection decision in the product's workflow. `docker compose ps` lists weather, and `docker compose logs weather` shows the reads of `GET /fixture.json` answered 200. The replay is Contrast's own dataset, added to the contest's: 48 hourly readings for the warehouse from the Open-Meteo archive (CC BY 4.0) and the inspection decision they must raise; the data card, `data/weather/DATASET.md`, says where each value comes from.

<p>
  <img src="https://raw.githubusercontent.com/MxSalata/contrast/main/docs/images/damp-spell-light.png#gh-light-mode-only" alt="The humidity alert: one damp spell. Three hours in a row at 80% humidity or more is a damp spell. A line chart shows 48 hourly humidity readings, from Wednesday 09:00 to Friday 08:00, against a teal 80% threshold. For most of the two days they sit well below it. From Thursday 22:00 to Friday 08:00 every reading is at or above 80%: those 11 hourly readings are shaded red and labelled as the damp spell, with the peak, 86%, circled. Under the chart, a replay label: recorded 13 to 15 Nov 2026, shown as 9 to 11 Dec; modelled outside air, so it shows exposure, not damage. On the right, an arrow from the spell leads down three cards. Supply Chain Orchestrator: one inspection decision, which the Business KPI raises as an issue. Sam chooses: Inspect, for stock that may have been exposed, or Dismiss, no inspection needed. Contrast: after Inspect, one inspection task; Dismiss creates none.">
  <img src="https://raw.githubusercontent.com/MxSalata/contrast/main/docs/images/damp-spell-dark.png#gh-dark-mode-only" hidden alt="The humidity alert: one damp spell. Three hours in a row at 80% humidity or more is a damp spell. A line chart shows 48 hourly humidity readings, from Wednesday 09:00 to Friday 08:00, against a teal 80% threshold. For most of the two days they sit well below it. From Thursday 22:00 to Friday 08:00 every reading is at or above 80%: those 11 hourly readings are shaded red and labelled as the damp spell, with the peak, 86%, circled. Under the chart, a replay label: recorded 13 to 15 Nov 2026, shown as 9 to 11 Dec; modelled outside air, so it shows exposure, not damage. On the right, an arrow from the spell leads down three cards. Supply Chain Orchestrator: one inspection decision, which the Business KPI raises as an issue. Sam chooses: Inspect, for stock that may have been exposed, or Dismiss, no inspection needed. Contrast: after Inspect, one inspection task; Dismiss creates none.">
</p>

*The 48-hour humidity replay holds one damp spell and raises one inspection decision.*

**Task 4, Warehouse Dashboard.** Starting state: any. The strip of four tiles under the table on the board: "Suppliers on time", "Stock too close to expiry to ship" (64,569 units not yet expired but expiring on or before 1 January 2027; 54 lots expire by 1 Jan), "Orders past their ship date" (82, committed before 11 December, released orders included) and "Humidity". The row "Dashboard", "IRIS BI dashboards · sign in as contrast_viewer", and the link **Dashboard** under the tiles each open `Contrast/Warehouse.dashboard` under `/contrast/bi/` in a new tab. Under the row, press **Show the sign-in** for the password of the read-only user `contrast_viewer`; press **Show** to read it or **Copy** to copy it, then sign in with them in the new tab.

<details>
<summary>Task 4 in full: the dashboard's pivots and cube</summary>

The link under the tiles says where the password is. The dashboard opens with the late deliveries by supplier as bars. The same sign-in opens any of its pivots in the Analyzer, such as `/contrast/bi/_DeepSee.UI.Analyzer.zen?PIVOT=Contrast/SupplierOnTimeCommitted.pivot`, which sits on the product's own `SupplyShipmentCube`.

To see the cube under one of the dashboard's pivots, open the pivot in the Analyzer, signed in as `SuperUser`: `/contrast/bi/_DeepSee.UI.Analyzer.zen?PIVOT=Contrast/SupplierOnTimeCommitted.pivot`. Its top left names the cube, `SupplyShipmentCube`, the product's own cube of supply shipments.

</details>

## The technologies used, with their proof in full

The README's table of the technologies the entry uses gives a line of proof and a line of check for each. Here is each row in full, with every file it rests on.

<details>
<summary>Each technology's proof and check, with every file it rests on</summary>

**Embedded Python.** [`Contrast.Engine`](https://github.com/MxSalata/contrast/blob/main/src/Contrast/Engine.cls): [`Module`](https://github.com/MxSalata/contrast/blob/main/src/Contrast/Engine.cls#L64-L74) imports the Python package [`contrast_engine`](https://github.com/MxSalata/contrast/tree/main/python/contrast_engine) and [`Call`](https://github.com/MxSalata/contrast/blob/main/src/Contrast/Engine.cls#L370-L400) runs it inside the IRIS process; [`NextLots`](https://github.com/MxSalata/contrast/blob/main/src/Contrast/Engine.cls#L1077-L1088) and [`Plan`](https://github.com/MxSalata/contrast/blob/main/src/Contrast/Engine.cls#L533-L539) call it.\
**Check:** The engine decides which orders can be packed today and which lot to ship next: run the next-lot call above, or press **Next lot to use** on the board. On your install, `/contrast/api/v1/health/ready` lists the check `python`, a self-test of the engine through Embedded Python at every start. On the Docker start, from the repository's folder, `echo 'do ##class(Contrast.Engine).Ready(.d,.f) write d,!,f.%ToJSON(),! halt' | docker compose exec -T contrast iris session IRIS -U SC` calls the engine through the instance's own Python and prints its self-test as JSON.

**Docker Container Usage.** [docker-compose.yml](https://github.com/MxSalata/contrast/blob/main/docker-compose.yml), [Dockerfile](https://github.com/MxSalata/contrast/blob/main/Dockerfile), [Run it yourself](https://github.com/MxSalata/contrast#run-it-yourself), [the judges' route](https://github.com/MxSalata/contrast/blob/main/docs/JUDGES.md).\
**Check:** The three lines under Run it yourself start Contrast on the product's community image and open the board. The judges' route is the warehouse's task: see why an order cannot be packed, decide on the shortage, release today's ready orders and print the packing list.

**Find a Bug in Supply Chain Orchestrator (first reproducible bug).** [sco-bug-reports #4](https://github.com/intersystems-community/sco-bug-reports/issues/4): a percentage KPI answers HTTP 500 with a divide error when its denominator is zero.\
**Check:** The report gives its steps to reproduce on a clean instance of the product's community image.

**Find a Bug in Supply Chain Orchestrator (second reproducible bug).** [sco-bug-reports #5](https://github.com/intersystems-community/sco-bug-reports/issues/5): in the data API's search, date-time values in the documented ISO 8601 format never match, and date ranges are compared as text.\
**Check:** The report gives its steps to reproduce on a clean instance of the product's community image.

**Build Your Own Dataset.** The humidity replay, [data/weather/fixture.json](https://github.com/MxSalata/contrast/blob/main/data/weather/fixture.json) and its data card, [data/weather/DATASET.md](https://github.com/MxSalata/contrast/blob/main/data/weather/DATASET.md); [scripts/data/humidity.py](https://github.com/MxSalata/contrast/blob/main/scripts/data/humidity.py) checks it and makes it again. [`Contrast.BS.WeatherService`](https://github.com/MxSalata/contrast/blob/main/src/Contrast/BS/WeatherService.cls) reads it into a table Contrast adds, [`Contrast.Data.WeatherObservation`](https://github.com/MxSalata/contrast/blob/main/src/Contrast/Data/WeatherObservation.cls), and Contrast finds the damp spells by reading the readings back from that table ([`Contrast.Weather.Episodes`](https://github.com/MxSalata/contrast/blob/main/src/Contrast/Weather/Episodes.cls)). While the issue a damp spell raises is neither decided nor cancelled, Contrast sets [`contrastHumidityAlert`](https://github.com/MxSalata/contrast/blob/main/src/Contrast/Product/Attributes.cls), a field it adds to the product's own Location records, and the product's Business KPI for damp spells reads that field through the cube [`Contrast.Cube.HumidityLocation`](https://github.com/MxSalata/contrast/blob/main/late/Contrast/Cube/HumidityLocation.cls). And [docs/samples/delivery-notes.csv](https://github.com/MxSalata/contrast/blob/main/docs/samples/delivery-notes.csv): ten synthetic delivery notes authored for Contrast, one for each undelivered shipment that carries candy canes, with its data card, [docs/samples/README.md](https://github.com/MxSalata/contrast/blob/main/docs/samples/README.md); [web/scripts/delivery-notes.mjs](https://github.com/MxSalata/contrast/blob/main/web/scripts/delivery-notes.mjs) makes it again from the contest's data. A note fills in the receipt's form; a receipt that is recorded goes into the tables Contrast adds, [`Contrast.Data.Receipt`](https://github.com/MxSalata/contrast/blob/main/src/Contrast/Data/Receipt.cls) and [`Contrast.Data.ReceiptLine`](https://github.com/MxSalata/contrast/blob/main/src/Contrast/Data/ReceiptLine.cls), and the plan reads them back ([`Contrast.Engine`](https://github.com/MxSalata/contrast/blob/main/src/Contrast/Engine.cls)).\
**Check:** The data card says which values come from a public weather archive and which were authored, and that the readings were not taken on the dates shown. On the board, **Humidity alerts** shows the replay's damp spell and the inspection decision it raises; `docker compose logs weather` shows Contrast's reads of the file. For the delivery notes, on the shortage view press **Record receipt** on the 117 packs' row, then **Read a delivery note** and **Try the sample note**: the note fills in the form for you to review, and nothing is recorded.

**Business Intelligence Visualization.** [docs/REPORT.md](https://github.com/MxSalata/contrast/blob/main/docs/REPORT.md#the-report-as-built): a Power BI Desktop report, [docs/report/contrast-suppliers.pbix](https://github.com/MxSalata/contrast/blob/main/docs/report/contrast-suppliers.pbix), that reads in DirectQuery the read-only SQL views Contrast keeps over the product's supply shipments and suppliers.\
**Check:** Open the page: its pictures and its recording show a supplier picked, that supplier's outstanding shipments with the overdue ones in red, and the card under **Call first** that names the supplier to call first and why. The report itself opens only in Power BI Desktop on Windows, with the InterSystems IRIS ODBC driver; the file holds no rows and no password. Without Windows, [One result to check](https://github.com/MxSalata/contrast/blob/main/docs/REPORT.md#one-result-to-check) gives a query for the Management Portal's SQL page that prints the same supplier's figures.

**Implement an InterSystems Community Idea.** [DPI-I-767, Automatically Expose Interactive API Documentation](https://ideas.intersystems.com/ideas/DPI-I-767); the class [`Contrast.REST.ApiPage`](https://github.com/MxSalata/contrast/blob/main/src/Contrast/REST/ApiPage.cls#L19-L26) and its subclass on Contrast's own route map, [`Contrast.API.Discovered`](https://github.com/MxSalata/contrast/blob/main/src/Contrast/API/Discovered.cls); on your install, `/contrast/api/v1/discovered/docs/`.\
**Check:** A REST dispatch class adds one `<Map>` line and a short subclass of Contrast's API page class, with no description file. Its page then lists the routes the instance itself discovers from that class's route map and runs their GET calls from the browser. Open the address: the page opens on `GET /parts/{partId}/next-lot` under "Try this first"; enter a part, as the page suggests, and **Send** answers Sam's question, which lot to ship next. A discovered page does not carry query parameters or the shapes of answers, which a route map does not hold.

**IPM Package Deployment.** [module.xml](https://github.com/MxSalata/contrast/blob/main/module.xml) declares the package `contrast`, its install hooks and its unit tests; the package is published to the community package registry, `pm.community.intersystems.com`, as `contrast`. [Install with IPM](https://github.com/MxSalata/contrast#install-with-ipm) and [the route](https://github.com/MxSalata/contrast/blob/main/docs/INSTALL.md#with-ipm-into-an-existing-instance) give the install by name and the install from a copy of the repository.\
**Check:** On a fresh container of the product's image, once IPM lists the community package registry, in namespace `SC`: `zpm "search contrast"` lists the package, `zpm "install contrast -Dload=1"` installs it, and `do ##class(Contrast.Setup).Verify()` ends on a line that starts `Contrast is installed and ready`. Then `zpm "test contrast -only"` runs the package's own unit tests.

</details>

## If something looks wrong

**No Decide row in step 4.** The row appears once Supply Chain Orchestrator has raised the shortage as an issue and analysed it; until then the view says "Supply Chain Orchestrator is raising the issue." or "Analysing in Supply Chain Orchestrator.". If the analysis did not finish, it says "The analysis did not finish in Supply Chain Orchestrator. No decision has been made." with **Try again**. Where the rules had ranked the options before the analysis stopped, the proposal keeps their ranking, marked "Ranked by rules"; where they had not, it reads "Not analysed". Press **Try again**, and the row appears once the new analysis is done. Steps 5 and 6 do not depend on it: press **Back to the board** and go on.

**"Packing task not sent" in step 6.** The banner reads "Packing task not sent: Supply Chain Orchestrator did not accept it." when the product has refused the packing task. **Send again**, on the banner or on the release's packing list, sends it once more; the release and the stock it reserved stay as they are.

## What else to look at

<details>
<summary>More to try, by the contest's criteria</summary>

- **Complexity:** [tests/reference/allocation.py](https://github.com/MxSalata/contrast/blob/main/tests/reference/allocation.py) is a separate implementation in standard-library Python of the rules that decide which orders are ready on the contest's data. The reference test, [python/tests/test_reference.py](https://github.com/MxSalata/contrast/blob/main/python/tests/test_reference.py), holds the allocation engine to it on all 504 open orders. From the repository's root, with Python 3.12 or newer and no Docker, the first line downloads the contest's data files, which the repository does not hold, and checks each; the lines after it put pytest in a folder of its own, `.venv/`, which git ignores, and run the test:

  ```shell
  python3 -I python/contrast_dataset/fetch.py data/dataset --route hand
  python3 -m venv .venv
  . .venv/bin/activate
  pip install pytest==9.2.0
  pytest -q python/tests/test_reference.py
  ```

  The test takes a few seconds and ends with a line that counts the tests passed, with none failed.

- **Check the figures of your own start:** from the repository's folder, `./scripts/verify.sh` reads the headline figures from the API of the running Contrast and sets each beside the figure that same separate implementation works out from the contest's data: the orders due now that are ready and short, what the late delivery and the recommended one would make ready and leave short, the last pack of the late delivery that costs no ready order and the first that does, and the next lot of gingerbread cookies under both readings of the shelf life's last day. Each line says PASS or FAIL, what was expected and what the instance answered; the last line is PASS or FAIL. It needs python3, sends GET requests only, and takes the address when it is not the default: `./scripts/verify.sh http://localhost:8090`.

- **The package's own unit tests, by the package manager:** on a Docker start, from the repository's folder:

  ```shell
  echo 'zpm "test contrast -only"' | docker compose exec -T contrast iris session IRIS -U SC
  ```

  It ends on `Test SUCCESS`, then &lt;ENDOFFILE&gt; and &lt;ERRTRAP&gt;: the terminal session closing at the end of its input, not an error. The address it prints for the unit test portal is the container's own; [the developer guide](https://github.com/MxSalata/contrast/blob/main/docs/DEVELOPING.md#the-core-suite-by-the-package-manager) gives the address to open.

- **Clarity of Instructions:** a fresh start. On a machine that has never run Contrast, or after [a start from clean](https://github.com/MxSalata/contrast/blob/main/docs/INSTALL.md#start-again-stop-update-remove), the README's three lines end on the board for Fri 11 Dec 2026, with no setting, key or sign-in.
- **Which version you are looking at:** **How this was calculated**, at the right of the line under the header, ends its first section with "Built from commit" and the start of the commit your start was built from. A copy without Git that recorded neither commit nor tag says "Built from a copy that names no commit or tag." `/contrast/api/v1/health/live` gives the same under `build`.
- **Developer Experience:** [docs/api/openapi.yaml](https://github.com/MxSalata/contrast/blob/main/docs/api/openapi.yaml) describes every route of Contrast's REST API but its own address and the two API pages' own addresses, with worked examples on the Friday snapshot; your own install serves the same description as JSON at `/contrast/api/v1/openapi.json`, ready to import into an OpenAPI client. Copy the request of task 2 above: its answer before the release, lot `7c6c1fec` with 233 free units, is the first example for `/contrast/api/v1/lots/next`. `GET /contrast/api/v1/calendar` gives the open orders by committed ship date; its counts add up to the board's three tabs state by state on the same plan.
- **Applicability:** step 3's decision and step 6's list. Before anyone acts, the manager sees the gain and the cost of the late canes, 104 of the 504 open orders ready and 9 others short, net +95, with the packs counted as keeping long enough for every order; the release ends in a packing list to pick from, lot by lot.
- **Applicability, the queue:** on Lakeview Supermarket's **Why not?**, **What if this order went first?** names who would become ready and who would pay, and records nothing ([the route step by step](https://github.com/MxSalata/contrast/blob/main/docs/JUDGES-STEPS.md)).
- **Usability:** **Why not?** on an order with a different reason: Giftly Online's order at queue position 459 on the Later tab: type Giftly into the Store box to find it (3 baskets, committed ship date Fri 15 Jan 2027; its id starts `908585fa`). Its row reads "Stock expires too soon". Its panel, in the same plain words as Lakeview's, names the ingredients with no lot that lasts past Fri 5 Feb 2027, its ship date plus 21 days, and the candy canes taken by earlier orders. It has no **What if this order went first?**: the panel says that going first would not help. **How this was calculated**, at the top right of the page, gives the page's words (ready, short, released, lot, shelf life, queue, at its turn) a line each, and says how each headline figure is counted.
- **The product's data drives the plan:** each time the plan is calculated it reads Supply Chain Orchestrator's lots and undelivered shipments again. On a fresh start, paste into the SQL page (namespace `SC`, as above) `UPDATE SC_Data.ProductInventory SET quantity = 0 WHERE uid = '72d267dd-ac27-45aa-816b-e8d34cc4c56d'`, which empties a lot of honey roasted cashews; then, before opening anything else, press **How this was calculated** at the top right and **Calculate the plan again**. It says "A new plan was published", the line "All dates:" counts fewer orders ready and more whose stock expires too soon, and on the Later tab Northpoint Foods' order at queue 219 reads "Stock expires too soon", blocked by the honey roasted cashews; the orders due now do not change. Put the lot back with `UPDATE SC_Data.ProductInventory SET quantity = 160 WHERE uid = '72d267dd-ac27-45aa-816b-e8d34cc4c56d'` and calculate the plan again: the board counts the orders as before.
- A shipment's dates are read the same way: `UPDATE SC_Data.SupplyShipment SET estimatedTimeOfArrival = '2026-12-15 09:00:00' WHERE uid = 'd9882c88-e199-4d8b-a7c6-42243814230c'` moves the late candy canes' expected date from Tue 8 Dec to Tue 15 Dec. **Calculate the plan again** says "Nothing changed: the plan stands.", as no order changes, but the calendar's mark for that shipment moves from above Tue 8 Dec to above Tue 15 Dec, and the candy canes' shortage view lists it as expected Tue 15 Dec. Put it back with `UPDATE SC_Data.SupplyShipment SET estimatedTimeOfArrival = '2026-12-08 09:00:00' WHERE uid = 'd9882c88-e199-4d8b-a7c6-42243814230c'` before the next step.

</details>

## What is and is not verified

Each row is a kind of claim this guide and the README make, with how it was checked. **Run on a real start** means seen on a started instance of the contest's data; **held by a test** means a test fails when it stops being true; **measured** means timed or counted on a real run; **estimated** means worked out from measured parts; **not run** means nobody has run it yet.

<details>
<summary>The table: each kind of claim, and how it was checked</summary>

| What | State | Basis |
|---|---|---|
| The start as the README gives it, default settings | Run on a real start | Linux, a fresh volume, the images built from this repository: [supported platforms](https://github.com/MxSalata/contrast/blob/main/docs/INSTALL.md#supported-platforms) |
| The route, step by step, with what this guide says you will see | Run on a real start | Walked with this guide on a fresh Friday workspace; the words in quotes are read from the built page |
| The checks in the product's own pages | Run on a real start | Each query and call of [Check it in the product's own pages](https://github.com/MxSalata/contrast/blob/main/docs/JUDGES.md#check-it-in-the-products-own-pages), run before and after the route's last step |
| Which orders are ready, short or have stock that expires too soon, over all open orders | Held by a test | A second implementation of the rules, [tests/reference/allocation.py](https://github.com/MxSalata/contrast/blob/main/tests/reference/allocation.py), and the engine must agree on every order: [python/tests/test_reference.py](https://github.com/MxSalata/contrast/blob/main/python/tests/test_reference.py) |
| The headline figures of a running start, against the second implementation | Run on a real start | `./scripts/verify.sh` on a Docker start under both readings of the last day and on an install with IPM; [python/tests/test_verify.py](https://github.com/MxSalata/contrast/blob/main/python/tests/test_verify.py) holds that a wrong figure fails it |
| The package's own unit tests, by the package manager's test command | Run on a real start | `zpm "test contrast -only"` on a fresh container of the product's image after the install with IPM, and on a Docker start: [tests/core/](https://github.com/MxSalata/contrast/tree/main/tests/core) |
| What receiving a shipment would gain and cost | Held by a test | Every undelivered shipment's effect, held to the same second implementation: [python/tests/test_effects.py](https://github.com/MxSalata/contrast/blob/main/python/tests/test_effects.py) |
| Recording a receipt makes the plan its preview showed | Held by a test | The instance tests record the packs expected today and the late shipment, and hold the recorded change, and the new plan order by order, to the preview's: [Receipts.cls](https://github.com/MxSalata/contrast/blob/main/tests/instance/cls/Contrast/Test/Receipts.cls) (`TestRecord`) and [ReceiptCases.cls](https://github.com/MxSalata/contrast/blob/main/tests/instance/cls/Contrast/Test/ReceiptCases.cls) (`TestLateShipment`) |
| What going first would change | Held by a test | Each order going first, alone, and the short orders due now together, held to the same second implementation under both readings of the last day: [python/tests/test_order_first.py](https://github.com/MxSalata/contrast/blob/main/python/tests/test_order_first.py) |
| How many packs are enough: 8 packs free all 3 orders due now, up to 119 cost no ready order, the 120th makes one short, for the same net as 119, and all 440 free 104 and leave 9 short | Held by a test | Each of those quantities under both readings of the last day, held to the same second implementation: [python/tests/test_packs_stops.py](https://github.com/MxSalata/contrast/blob/main/python/tests/test_packs_stops.py) |
| The figures of the shelf life's last day read the other way | Held by a test | The engine with that setting, on the contest's data: [python/tests/test_last_day.py](https://github.com/MxSalata/contrast/blob/main/python/tests/test_last_day.py) |
| Every figure in the README and the guides | Held by a test | `scripts/readme-figures.py` holds each figure to its source, the second implementation's answers or a setting's default ([docs/facts.json](https://github.com/MxSalata/contrast/blob/main/docs/facts.json)) |
| The time the route takes from its table | Estimated | A walk of the route on a real start: its 18 presses and the page's own waits, measured; the table and each step's words read at 240 words a minute, and 2 to 5 s to find each press |
| The time of a first start once the images are downloaded | Measured | The seconds of each stage in [the install guide's Docker start](https://github.com/MxSalata/contrast/blob/main/docs/INSTALL.md#with-docker) come from a real first start on a fresh volume |
| The lowest Docker Compose version, memory and disk a start needs | Measured | First starts with default settings, the memory read through the judges' route; the disk, the download and the Compose versions in a fresh Docker with no image: [supported platforms](https://github.com/MxSalata/contrast/blob/main/docs/INSTALL.md#supported-platforms) |
| The install with IPM into an existing instance | Run on a real start | Fresh containers of the product's image and of the organisers' setup example, and an install from a private copy of the package registry: [supported platforms](https://github.com/MxSalata/contrast/blob/main/docs/INSTALL.md#supported-platforms) |
| The install by name from the community package registry | Run on a real start | A fresh container of the product's image: `zpm "install contrast -Dload=1"`, then `Verify`: [supported platforms](https://github.com/MxSalata/contrast/blob/main/docs/INSTALL.md#supported-platforms) |
| A start where Docker has more than 20 CPUs | Run on a real start | A Linux virtual machine where Docker had 24: refused as it is, with `Too many Cores (24)` in the instance's log; ready with `docker-compose.cores.yml` in `COMPOSE_FILE`, the instance seeing 20: [supported platforms](https://github.com/MxSalata/contrast/blob/main/docs/INSTALL.md#supported-platforms) |
| A start on ARM processors | Run under emulation only | A whole start of the instance and the gateway under emulation on Linux: [supported platforms](https://github.com/MxSalata/contrast/blob/main/docs/INSTALL.md#supported-platforms) |
| A start on a Mac, on Apple hardware or Docker Desktop | Not run on a Mac | [supported platforms](https://github.com/MxSalata/contrast/blob/main/docs/INSTALL.md#supported-platforms) |
| The start's lines in Windows PowerShell | Run on a real start | Windows with Docker Desktop, in Windows PowerShell, cmd and Git Bash: ready, and the check ended on PASS: [supported platforms](https://github.com/MxSalata/contrast/blob/main/docs/INSTALL.md#supported-platforms) |
| A language model's ranking | Held by a test; run against real providers on earlier builds | The test double of `CONTRAST_TEST_MODE`; the calls made, with their tokens and cost: [settings](https://github.com/MxSalata/contrast/blob/main/docs/SETTINGS.md#the-language-model). By default no model is called |
| The Power BI report | Run in Power BI Desktop on Windows | Its pictures and recording: [docs/REPORT.md](https://github.com/MxSalata/contrast/blob/main/docs/REPORT.md#the-report-as-built) |
| The humidity replay and its damp spell | Run on a real start; held by a test | The panel and `docker compose logs weather` of the third task above; `scripts/data/humidity.py` checks the recording |

</details>
