# Contracts

This is Contrast's design in one place. The order and stock figures are from the contest's snapshot of Friday 11 December 2026, and a required test holds the engine that produces them to an independent reference calculation. The README says what Contrast does for Sam; this file says how.

Every setting is in [docs/SETTINGS.md](https://github.com/MxSalata/contrast/blob/main/docs/SETTINGS.md) and every route but the two API pages' own (those under `/docs` and `/discovered`) in [docs/api/openapi.yaml](https://github.com/MxSalata/contrast/blob/main/docs/api/openapi.yaml).

## Names and ids

Contrast is the package `Contrast` in namespace `SC`, beside Supply Chain Orchestrator's own classes. It adds no class to `SC.*` and changes none. Its tables are in the SQL schema `Contrast_Data`, its globals start with `^Contrast.`, and only `Contrast.Product.*` calls the product.

| Part | Name |
|---|---|
| Allocation engine | Python package `contrast_engine` (the image's Embedded Python, 3.12), called only through `Contrast.Engine` |
| REST API | `/contrast/api/v1/`, class `Contrast.API.Dispatch` |
| Processes and services | `Contrast.BP.*` (shortage and humidity analysis, packing), `Contrast.BS.*` (hand-off worker, housekeeping, weather) |
| KPIs | `ContrastDecisionRequired`, `ContrastDampSpell` (issue KPIs); `ContrastSupplierOnTimeRequested`, `ContrastSupplierOnTimeCommitted` |
| Dashboard | `Contrast/Warehouse.dashboard`, five pivots |

Supplied records keep their ids: a lower-case UUID for an order, lot or shipment, a code for a basket, part or supplier (`PROD007`, `PART001`, `SUP-0003`). The API takes and returns full ids only. Ids that Contrast mints carry the generation they belong to, so a row of an earlier generation is never mistaken for a current one:

| Record | Form | Example |
|---|---|---|
| Plan | `pl-<generation>-<planRevision>` | `pl-1-3` |
| Shortage episode | `se-<generation>-<partId>-<n>` | `se-1-PART001-1` |
| Decision issue | `di-<generation>-<partId>-<n>-r<evidenceRevision>` | `di-1-PART001-1-r2` |
| Release, packing task | `rel-<generation>-<n>`, `pk-<generation>-<n>` | `rel-1-1`, `pk-1-1` |
| Workspace | `base`, or `v-<visitorId>-<scenario>` on the demo | `v-5f0c9a1e77b2d340-friday` |

## The data

The snapshot is the contest's 17 files in the product's `SC_Data` tables. Contrast reads eleven of them and changes none, with four exceptions, all in the base workspace of an installation: two custom Boolean attributes, `contrastDecisionRequired` on `Product` and `contrastHumidityAlert` on `Location`, which drive the issue KPIs, the lot's `quantityReserved`, which mirrors Contrast's reservations, and a lot for each recorded receipt, whose uid starts `contrast-`, which the plan leaves out because it counts the receipt itself. What Contrast decides lives in its own 23 tables.

A **workspace** is a set of events laid over the snapshot. Only five events change one: `release`, `cancel`, `receipt`, `decision` and `settings`. Each adds 1 to the workspace revision, and each but a decision publishes a new plan in its own transaction. A reset starts a new generation; rows of an earlier one are never read again. An installation has one workspace, `base`. The public demo gives each visitor their own, reached only through the `HttpOnly` cookie `contrast_visitor`, so visitors never touch each other's data.

The import runs 31 checks over the 17 files, and `GET /import/report` returns them. Quantities are whole numbers: `480.0` is read as 480, and a fraction, a negative value or a missing BOM row stops the calculation with `data_error` rather than giving a wrong answer. No floating-point arithmetic touches a quantity.

## The allocation rules

Contrast puts the open orders in a queue and gives each its turn at the stock. The engine is pure Python with no clock, file, network or random read, so the same rows give byte-identical plans inside IRIS and under `pytest`.

1. **Open orders.** Status `Open` or `PartialShip`, with a line still to ship: ordered quantity less every sales shipment line against it. The snapshot has 504 (400 `Open`, 104 `PartialShip`), 916 baskets in all.
2. **The queue.** Committed ship date, then date placed, then order id as a string. The planning date is not in the key, so moving it moves no order.
3. **The need.** Remaining baskets times each basket's recipe, per part.
4. **Shelf life.** An order ships on the later of its committed ship date and the planning date. A lot may be used when it expires after that date plus 21 days (`CONTRAST_SHELF_LIFE_DAYS`). The last day is too soon (the default; `CONTRAST_SHELF_LIFE_LAST_DAY=counts` lets that day ship): on Friday the boundary is 1 January 2027, so lot `d205327a`, expiring at 11:05 that day, does not qualify.
5. **First to expire.** Eligible lots with free stock are taken by expiry date and time, then lot id.
6. **All or nothing.** If any part cannot be met in full, the order takes nothing and the stock passes on.

An order that gets everything is `ready`. Otherwise it has a blocker per missing part, with `needed`, `availableAtTurn` and `shortfall`, and one cause, tested in this order:

| Cause | When | Order state |
|---|---|---|
| `no_free_stock` | Unexpired free stock of the part is below the need | `short` |
| `shelf_life` | Otherwise, stock lasting long enough for this order is below the need | `no_lasting_stock` |
| `taken_by_earlier_orders` | Otherwise: there was enough, and earlier orders took it | `short` |

An order with any `shelf_life` blocker is `no_lasting_stock` ("Stock expires too soon") and never counts as a shortage. On Friday: 173 ready (231 baskets), 139 short (305), 192 whose stock expires too soon (380). Of the 97 due today or overdue, 94 are ready and 3 short. Candy canes (`PART001`) are the only short part: 249 orders, 532 units, all `taken_by_earlier_orders`.

The tests also name what a near miss gives: counting the boundary day gives 178 ready; counting inbound shipments as stock gives more than 173.

### One order: Lakeview Supermarket

Order `ee05a91c-f442-4a86-847b-0d0cd7c277d9`: one `PROD007` and one `PROD002`, due Friday 11 December.

| Step | On the snapshot |
|---|---|
| Queue | 82 orders committed earlier, 6 committed that day and placed earlier, 4 with the same dates and a smaller id: position 93 of 504 |
| Need | `PART001` 4, `PART016` 2, and 1 each of seven other parts |
| Shelf life | Ships 11 December, so lots expiring after 1 January 2027 qualify. All 70 packs of candy canes do |
| First to expire | 36 orders ahead of it take all 70; they run out at position 89. At its turn, 0 are free |
| All or nothing | Short by 4 packs, so it takes nothing, not even the eight parts that were there |

Its state is `short`: blocker `PART001`, needed 4, available 0, shortfall 4, cause `taken_by_earlier_orders`. Its evidence lists the cane lots earlier orders emptied and the ten cane shipments on the way, each "Expected, not stock".

### What a fix would change

The conditional effect asks "what if this shipment arrived?". The engine reruns with the shipment's lines as lots eligible for every order and taken last. For `d9882c88-e199-4d8b-a7c6-42243814230c` (440 packs of candy canes, 370 of `PART002`, 60 of `PART015`, promised for 9 December): 104 orders become ready (225 baskets), Lakeview among them, and 9 become short (15 baskets), net +95. The 9 are all due after 18 December: with more orders ready ahead of them in the queue, the gingerbread that keeps long enough for those 9 is used up before their turn. Each of the 110 undelivered shipments has one; a panel needing more than 12 marks the rest "not calculated" rather than dropping them.

Task 2 uses the same lot function as the plan, so they cannot disagree: `GET /contrast/api/v1/lots/next?part=PART004` returns `7c6c1fec`.

## A shortage, from plan to decision

A part is short when an open order has a blocker for it with a shortage cause. Every plan publication runs the shortage step in its own transaction, keeping one episode per short part:

| From | Event | To |
|---|---|---|
| (none) | A plan shows the part short | `decision_required`, evidence revision 1 |
| `decision_required` | Sam decides on the current evidence | `action_outstanding` |
| `decision_required` | The evidence changes | `decision_required`, revision + 1; the open decision is superseded |
| `action_outstanding` | A receipt of the part, the planning date moving on, or the evidence changing | `decision_required` |
| either | A plan shows the part not short | `resolved` (a later shortage is a new episode) |

The revision moves only when `decisionDigest` changes: a SHA-256 over the part, the rules, the blocked orders with their need and shortfall, the part's undelivered shipments and its receipts. Releasing today's 94 orders turns every cane blocker's cause into `no_free_stock` but changes no need or shortfall, so the digest, the revision and Sam's decision stand.

For each revision that needs a decision, Contrast raises one issue in Supply Chain Orchestrator. On an installation a part's first issue comes from the Business KPI; later ones, and a visitor's, go through the issue API, because once a KPI's issue for a record is closed the KPI raises no new one for it ([sco-bug-reports #9](https://github.com/intersystems-community/sco-bug-reports/issues/9)). `Contrast.BP.ShortageAnalysis` runs in the product's analysis framework and creates the decision task.

| Option | Letter | Legal when |
|---|---|---|
| `ask_dock`, "Ask the dock" | `A` | A shipment's receipt would make orders due now ready with no ready order becoming short, or a shipment of the part is overdue |
| `chase_supplier`, "Chase the supplier" | `B` | A shipment of the part is on its way |
| `hold_review`, "Hold and review tomorrow" | `C` | Always |

The rules' pick is the first legal option. A language model, when switched on with a key, may only rank legal options, citing facts from the evidence it was given; without one the page says "Ranked by rules, no language model". The decision issue goes `raising`, `analysing`, `awaiting_decision`, `deciding`, `decided`, or ends `superseded`, `cancelled` or `failed`. A decision names its evidence revision: a stale one answers `stale_evidence`, a second one `already_decided`. A choice is a record: it sends no task and releases nothing.

## A release, from preview to packing

A release is a separate step, and the only thing that reserves stock.

1. **Preview.** `POST /releases/preview` with order ids, or `{"selection": "due_now"}` for "Review today's release". Under the workspace lock the engine returns the picks (part, lot, quantity), the orders left out and why, and a token tied to a `releaseDigest` of the rules and picks. It holds for 900 seconds (`CONTRAST_PREVIEW_TTL_SECONDS`).
2. **Release.** `POST /releases` with the token and an `Idempotency-Key`. Under the lock the engine runs again; only if every order is still ready and the digest is equal does one transaction write the release, one `active` reservation per pick, the packing task and the new plan. Otherwise: `stale_preview`, with what changed.
3. **Pack.** After the commit a worker creates the packing task in the product's workflow.

On Friday today's release is 94 orders, 116 baskets, 813 units from 23 lots, all 70 usable packs of candy canes among them; the 3 short orders are listed as not in it.

| Object | States |
|---|---|
| Release | `released`; `cancelled` if cancelled before packing starts |
| Reservation | `active` (counts against the lot), `released` |
| Preview | `valid`, `used`, `expired` |
| Packing task | `pending`, `open`, `started`, `cancelled` |

After packing starts, a cancel answers `cancel_refused`. A double click or a second tab cannot reserve twice: the same key replays the first answer, and a used preview answers `stale_preview`.

No product call happens inside a Contrast transaction: product work is written there as a hand-off row, which `Contrast.BS.HandoffWorker` carries out after the commit, checking first whether it is done, in up to 8 attempts.

## The API

All routes are under `/contrast/api/v1/`. All answer JSON but the two API pages' own, which answer the page and its files.

| Group | Routes |
|---|---|
| Health | `GET /health/live`, `GET /health/ready` |
| Workspace | `POST /workspace`, `GET /workspace`, `POST /workspace/reset`, `GET /operations/{operationId}`, `GET /audit` |
| Board | `GET /board`, `GET /calendar`, `GET /orders/{orderId}/evidence`, `GET /orders/{orderId}/first`, `GET /parts/{partId}`, `GET /lots/next`, `GET /parts/{partId}/next-lot`, `GET /rules/last-day`, `GET /days/next`, `POST /plan/refresh`, `GET /import/report` |
| Releases | `POST /releases/preview`, `POST /releases`, `GET /releases`, `GET /releases/{releaseId}`, `POST /releases/{releaseId}/cancel`, `POST /releases/{releaseId}/packing/start`, `POST /releases/{releaseId}/packing/send` |
| Shortages | `GET /shortages`, `GET /shortages/{episodeId}`, `POST /shortages/{episodeId}/analyse`, `GET /shortages/{episodeId}/packs`, `POST /shortages/{episodeId}/decide`, `POST /shortages/{episodeId}/retry`, `GET /shortages/{episodeId}/product-record` |
| Receipts | `GET /shipments/{shipmentId}`, `POST /receipts/preview`, `POST /receipts` |
| Humidity | `GET /weather/status`, `POST /weather/decisions/{decisionIssueId}/decide`, `POST /weather/decisions/{decisionIssueId}/retry` |
| Workflow tasks | `GET /tasks`, `GET /tasks/{taskId}`, `POST /tasks/{taskId}/inspected` |
| Supply Chain Orchestrator now | `GET /product-held/{group}` |
| Description | `GET /`, `GET /openapi.json`, `GET /docs/`, `GET /discovered/openapi.json`, `GET /discovered/docs/` |

- **Changes** carry `X-Contrast-Request: 1` or are refused with `csrf`. Making or cancelling a release, starting packing, a reset, an analysis, a decision and recording a receipt also carry an `Idempotency-Key`. A success is stored with its key in the same transaction as its effect and replayed with `Idempotency-Replayed: true`; a refusal is not stored, so a retry checks again.
- **Slow work** (a call to the product's workflow or issue API, or to a model) answers `202` with an operation to follow at `GET /operations/{operationId}`. An analysis not done in 120 seconds, or a decision not confirmed in 60, is marked `failed`.
- **Errors** are `{"code", "message", "correlationId"}`, with `details` where the code has them; a program reads `code`. The `X-Correlation-Id` of a request is stored on every plan, release, hand-off, issue and audit event it causes, so one id follows the work into the product and back.

On the public demo the edge forwards only `/contrast/` and `/contrast/api/v1/` and sends the bare address to `/contrast/`; every other path, the Management Portal and `/contrast/bi/` included, answers `404`. The edge also limits, per address, the routes that work a plan out (`GET /shortages/{episodeId}/packs`, `POST /plan/refresh`, `POST /releases/preview`, `POST /receipts/preview`: 30 a minute, 10 more at once) and, more strictly, making a workspace (`POST /workspace`: 10 a minute, 10 more at once); a request over a limit answers `429`.

## Install and settings

Compose runs `contrast`, built on `containers.intersystems.com/intersystems/supplychainorchestrator-community:2026.1-1.7.3`, after a one-shot `contrast-init` prepares the volume, and beside it `gateway`, the web gateway, and `weather`, which serves the recorded humidity. On a default start only the gateway publishes a port (`127.0.0.1:8080` by default; the report's opt-in Compose file adds the instance's SQL port), and state lives on one named volume, `contrast-durable`, with no bind mount. The page is `http://localhost:8080/contrast/`. The first start runs six stages, each printing one line that starts `contrast `:

| Stage | What it does |
|---|---|
| `instance` | Replaces the image's expired default passwords with a generated one |
| `ipm` | Installs IPM 0.10.10 from `vendor/ipm`, after checking its SHA-256 |
| `code` | Loads the `contrast` package, the two custom attributes and the two cubes that read them |
| `data` | Loads the 17 files into empty tables and runs the 31 checks |
| `workspace` | Publishes the first plan: `504 open orders: 173 ready, 139 short, 192 whose stock expires too soon` |
| `product_loop` | Registers fifteen production items in the product's production, the call action of the Scenario Analysis runs, the packing sender and the pick scanner and recorder among them, builds the cubes, starts the services |

A finished stage is skipped at the next start. The last line says Contrast is ready, with its address, or at which stage it stopped and what to do. `GET /health/ready` answers `200` only when its seven checks pass (`data`, `python`, `plan`, `bi`, `production`, `handoffs`, `mode`). `--wait` returns once the start has printed its last line and, after a ready line, once four of them pass (`data`, `python`, `production`, `mode`): `plan`, `bi` and `handoffs` may still be failing then.

With IPM, the same package loads into an existing Supply Chain Orchestrator instance with `zpm "load <folder>"`. It loads no business data unless asked: `-Dload=1` loads the 17 files into empty tables, `-Dload=bom` only the recipes. The page is then `/contrast/index.html`. `zpm "uninstall contrast"` removes it: it prints a line for each of its steps and ends with `contrast uninstalled; left: the custom attributes contrastDecisionRequired and contrastHumidityAlert (false now), the closed issues Contrast raised and the product's business data, the loaded snapshot included, the runs' snapshots`.

No setting is needed. Each is an environment variable (with Docker, a line in `.env`), read through one method, `Contrast.Setup.Setting`. The rules a plan depends on (planning date `2026-12-11`, shelf life `21` days, priority `committed_placed_id`, overdue basis `past_committed`, time zone `America/New_York`) are hashed into each plan as `rulesHash`. Five switches choose how Contrast uses the product, not what it decides:

| Switch | Default | Other value |
|---|---|---|
| `CONTRAST_ISSUE_ROUTE` | `kpi` | `api`: every issue through the issue API |
| `CONTRAST_HUMIDITY_ROUTE` | `kpi` | `api` |
| `CONTRAST_VISITOR_ISSUES` | `product` | `simulated`: visitors' decisions recorded by Contrast only |
| `CONTRAST_RESERVATION_MIRROR` | `1` | `0`: reservations in Contrast's ledger only |
| `CONTRAST_PACKING_ROUTE` | `workflow` | `table`: a packing list with no workflow task |

With `CONTRAST_AI_MODE=rules` no model is ever called, even with a key.
