// Written by scripts/api-types.mjs from docs/api/openapi.yaml: edit the API description, then run npm run api:types.
/* eslint-disable */
export type paths = {
    "/health/live": {
        parameters: {
            query?: never;
            header?: never;
            path?: never;
            cookie?: never;
        };
        /**
         * Whether the API answers.
         * @description Says that the API is up. It comes back with state ok, the version of Contrast and what it was built from.
         *
         *     Rules: it needs no workspace and no sign-in, and reads nothing, so it answers even while Contrast is still starting.
         */
        get: operations["getLive"];
        put?: never;
        post?: never;
        delete?: never;
        options?: never;
        head?: never;
        patch?: never;
        trace?: never;
    };
    "/health/ready": {
        parameters: {
            query?: never;
            header?: never;
            path?: never;
            cookie?: never;
        };
        /**
         * Whether Contrast is ready, check by check.
         * @description Says whether Contrast can be used yet. It comes back with state ok or not_ready, what Contrast was built from, the stages of the start and seven checks, each with one sentence on what it found.
         *
         *     Rules: 200 when every check passes, otherwise 503 with the same body (not the error format). The answer is worked out at most once every 5 seconds. The checks: data (the supplied data is loaded and counted), python (the planning engine runs inside IRIS), plan (the base workspace has a current plan), bi (the cubes, KPIs and dashboard are built), production (Supply Chain Orchestrator's production and Contrast's fifteen items run), handoffs (no work for the product has failed or waits too long) and mode (the settings are valid). While a stage of the start is not done, the checks that depend on it say so; once that stage has failed, they say "stage <name> not done: " followed by the stage's own line. When the open orders in the product have changed since the plan was made, plan still passes and gives both counts; POST /plan/refresh plans them again. In demo mode the answer leaves out the figures that describe the host: the engine's file, the embedded Python's version, the licence units in use and the database's size.
         */
        get: operations["getReady"];
        put?: never;
        post?: never;
        delete?: never;
        options?: never;
        head?: never;
        patch?: never;
        trace?: never;
    };
    "/workspace": {
        parameters: {
            query?: never;
            header?: never;
            path?: never;
            cookie?: never;
        };
        /**
         * The workspace: its mode, rules, AI mode, humidity and links.
         * @description Says what this workspace is and how it is set up. It comes back with mode (local for an install of your own, demo for the public demo), the scenarios offered, the rules the plan is made with, who writes proposals, the humidity status, and the addresses the page links to.
         *
         *     Rules: ai.effectiveMode is rules unless a model is set up and switched on; a default start with no model answers effectiveMode rules, fallbackReason no_key. scenario=monday answers 404 not_found unless the install lists monday in CONTRAST_SCENARIOS. On a local install whose dashboard is linked, dashboardSignIn gives the dashboard's read-only sign-in, and where the worklist is linked, worklistSignIn gives the worklist's own; the demo never sends either. While the workspace is being reset (from another tab, say), the call waits for the new plan up to CONTRAST_LOCK_WAIT_SECONDS and then answers it; if the plan is still being made, it answers 503 workspace_busy.
         */
        get: operations["getWorkspace"];
        put?: never;
        /**
         * Get the caller's workspace, making it first on the demo.
         * @description Gives the workspace this caller works in. It comes back with the workspace's context: its id, plan and planning date.
         *
         *     Changes: on an install of your own, nothing: it answers 200 with the base workspace. On the public demo a first call starts a visit: it makes a workspace for the visitor, sets the cookie contrast_visitor and answers 201; later calls with that cookie answer 200.
         *
         *     Undo: none is needed. A visitor's workspace on the demo ends by itself 24 hours after it was made.
         *
         *     Rules: it takes no query parameter and no body other than {}; anything else answers 400 bad_request naming it. It takes no Idempotency-Key. On the demo, too many new visits answer 429 quota_exceeded.
         */
        post: operations["createWorkspace"];
        delete?: never;
        options?: never;
        head?: never;
        patch?: never;
        trace?: never;
    };
    "/workspace/reset": {
        parameters: {
            query?: never;
            header?: never;
            path?: never;
            cookie?: never;
        };
        get?: never;
        put?: never;
        /**
         * Reset the workspace to the first start.
         * @description Starts the workspace again from the supplied data. It comes back with the new context, the generation that ended, and an operation that tracks the clean-up in Supply Chain Orchestrator.
         *
         *     Changes: every release, decision and receipt of this workspace is gone, and the first plan is made again. The workspace's generation goes up by one, so the ids that begin with it change: plans (pl-2-1), shortages (se-2-PART001-1), decisions, releases and operations. What the old generation left in Supply Chain Orchestrator is undone in the background, which can take a minute or two; cleanupOperation says when that is finished. A damp spell still under way raises its decision again under the new generation as part of the reset; it can be decided as soon as Supply Chain Orchestrator has analysed it, within a minute of a reset.
         *
         *     Undo: none. A reset cannot be taken back.
         *
         *     Rules: the workspace is usable as soon as the call answers. A repeat with the same Idempotency-Key gets the first answer again, even when it still carries the old X-Contrast-Generation. Any other request that carries an ended generation answers 409 generation_ended.
         */
        post: operations["resetWorkspace"];
        delete?: never;
        options?: never;
        head?: never;
        patch?: never;
        trace?: never;
    };
    "/board": {
        parameters: {
            query?: never;
            header?: never;
            path?: never;
            cookie?: never;
        };
        /**
         * The board: counts, orders in queue order and the four figures.
         * @description Says which orders can be packed. It comes back with the plan's counts, one page of orders in queue order, each with its state and the first ingredient that stops it, and the four figures above the table.
         *
         *     Rules: tab chooses the orders listed (due_now by default); state and blockedBy narrow them; limit and cursor page through them. A cursor belongs to its plan: once the plan has changed it answers 409 plan_changed with details.currentPlanId, and the list is read again from its start.
         */
        get: operations["getBoard"];
        put?: never;
        post?: never;
        delete?: never;
        options?: never;
        head?: never;
        patch?: never;
        trace?: never;
    };
    "/calendar": {
        parameters: {
            query?: never;
            header?: never;
            path?: never;
            cookie?: never;
        };
        /**
         * The open orders by ship date, by store, and the shipments on their way by expected day.
         * @description Lays the board's orders out by day. It comes back with the plan's totals, the board's three date ranges, one entry per day of the window, one per store, and the shipments on their way by the day they are expected.
         *
         *     Rules: every count comes from the same plan as GET /board and adds up to the board's figure of the same name. orders and baskets always mean every open order, released ones included, and its remaining baskets; unreleased leaves the released ones out and is the number the board's tab shows. The window starts at the earlier of the first committed ship date and the planning date, runs for horizon days, and always reaches the planning date plus 7 days; beyond counts the orders after it. For each day, blockers counts each order once, under the ingredient that stops it first, and withPart counts the orders the ingredient named in part stops (null with no part). Each store's worstState is the worst state among its orders that day, in the order short, no_lasting_stock, ready, released. A shipment listed is one the data marks Shipped that has no receipt in this workspace; it is expected, not stock. A planId that is not the current plan answers 409 plan_changed with details.currentPlanId. 400 bad_request names horizon, part or planId; an ingredient the data does not hold answers 404 not_found.
         */
        get: operations["getCalendar"];
        put?: never;
        post?: never;
        delete?: never;
        options?: never;
        head?: never;
        patch?: never;
        trace?: never;
    };
    "/orders/{orderId}/evidence": {
        parameters: {
            query?: never;
            header?: never;
            path?: never;
            cookie?: never;
        };
        /**
         * Why one order can or cannot be packed.
         * @description Explains one order. It comes back with the order's lines, each ingredient it needs with its lots and what the plan did with them, the ingredients that stop it, and the shipments on their way that could lift each stop, each with what its receipt would change.
         *
         *     Rules: orderId is the orderId of a row of GET /board. An id that is not an open order of the current plan answers 404 not_found. When the plan changes while the answer is built it answers 409 plan_changed with details.currentPlanId; ask again.
         */
        get: operations["getOrderEvidence"];
        put?: never;
        post?: never;
        delete?: never;
        options?: never;
        head?: never;
        patch?: never;
        trace?: never;
    };
    "/orders/{orderId}/first": {
        parameters: {
            query?: never;
            header?: never;
            path?: never;
            cookie?: never;
        };
        /**
         * What if this order went first: who would be ready and who would pay, recording nothing.
         * @description Puts one order ahead of every other order in the queue, overdue ones included, works the plan out again and compares it with the current plan order by order. It comes back with the order as it is and as it would be, the orders that would become ready and the ready orders that would become short (who pays), with the net beside them, and the ready orders of both plans.
         *
         *     Rules: orderId is the orderId of a row of GET /board. The order keeps its ship date, so its shelf-life boundary is the plan's; only the order in which orders take stock changes. An order short only because earlier orders took an ingredient is ready first (helps true); one whose stock does not last long enough for its ship date, or that has too little free stock, is not (helps false), and the page shows no button for it. Nothing is recorded: no plan is published, no audit row is written, and the queue's rule stays as it is. An id that is not an open order of the current plan, or names an order already released, answers 404 not_found. When the plan changes while the look is worked out it answers 409 plan_changed with details.currentPlanId; ask again. On Friday's data a look takes well under a second.
         */
        get: operations["getOrderFirst"];
        put?: never;
        post?: never;
        delete?: never;
        options?: never;
        head?: never;
        patch?: never;
        trace?: never;
    };
    "/parts/{partId}": {
        parameters: {
            query?: never;
            header?: never;
            path?: never;
            cookie?: never;
        };
        /**
         * One ingredient: its stock, what the orders need of it and the orders it stops.
         * @description Explains one ingredient. It comes back with its stock lot by lot, what the open orders need of it, the orders it stops by due group, the shipments on their way that carry it, and its open shortage if it has one.
         *
         *     Rules: an id that is no ingredient of the data, a basket's id included, answers 404 not_found. When the plan changes while the answer is built it answers 409 plan_changed with details.currentPlanId; ask again.
         */
        get: operations["getPart"];
        put?: never;
        post?: never;
        delete?: never;
        options?: never;
        head?: never;
        patch?: never;
        trace?: never;
    };
    "/lots/next": {
        parameters: {
            query?: never;
            header?: never;
            path?: never;
            cookie?: never;
        };
        /**
         * Task 2: the in-stock lot that expires next.
         * @description Says which lot of an ingredient to ship next: the lot in stock that expires soonest and still lasts long enough. It comes back with that lot, the lots that together cover the quantity asked for, every lot that may ship and every lot passed over with the reason.
         *
         *     Rules: a lot may ship when its expiry date is more than shelfLifeDays (21 by default) after the ship date. Whether a lot that expires exactly that many days after it may ship too is the setting CONTRAST_SHELF_LIFE_LAST_DAY, given in shelfLifeLastDay: too_soon (the default) does not let that day ship, counts does; times of day are not compared. Where the other reading would take other lots, otherReading gives them with the reading they follow, so an answer worked out either way is found here; it is null where both readings take the same lots. A ship date before the planning date is raised to it. Each lot passed over says why in its status, tested in this order: expired, shelf_life_too_short, empty, fully_reserved. The free quantity of a lot is its quantity less what releases have reserved. result is covered when the lots in picks cover the quantity; not_enough when some stock may ship but less than asked for (lot is still the first lot to use, and picks is empty); none_free when no lot may ship. All three answer 200. An ingredient the data does not hold answers 404 not_found.
         */
        get: operations["getNextLot"];
        put?: never;
        post?: never;
        delete?: never;
        options?: never;
        head?: never;
        patch?: never;
        trace?: never;
    };
    "/parts/{partId}/next-lot": {
        parameters: {
            query?: never;
            header?: never;
            path?: never;
            cookie?: never;
        };
        /**
         * The lot of one ingredient to ship next, the part named in the path.
         * @description Asks the same question as GET /lots/next, with the ingredient in the path in place of the query. It comes back with the same answer.
         *
         *     Rules: quantity and shipDate are checked first, then the ingredient is looked up; one the data does not hold answers 404 not_found. A part in the query is not read.
         */
        get: operations["getPartNextLot"];
        put?: never;
        post?: never;
        delete?: never;
        options?: never;
        head?: never;
        patch?: never;
        trace?: never;
    };
    "/rules/last-day": {
        parameters: {
            query?: never;
            header?: never;
            path?: never;
            cookie?: never;
        };
        /**
         * The shelf life's last day read both ways.
         * @description Some read the rule so that a lot expiring exactly shelfLifeDays after the ship date may ship, and some so that it is too close to expiry. The start chooses one with the setting CONTRAST_SHELF_LIFE_LAST_DAY (too_soon, the default, or counts). This answers both side by side on the workspace's current data: for each reading, the open orders ready, short and with no stock that lasts, in orders and baskets; and the lots that expire on that last day for an order shipping on the planning date, each with the next lot of its ingredient under each reading.
         *
         *     Rules: the plan is worked out once under each reading when this is asked, from the same data, and nothing is kept: the plan in force, the board and the workspace stay as they are. The reading in force is the one in shelfLifeLastDay and in each reading's inForce, and its counts are the board's.
         */
        get: operations["getLastDayReadings"];
        put?: never;
        post?: never;
        delete?: never;
        options?: never;
        head?: never;
        patch?: never;
        trace?: never;
    };
    "/days/next": {
        parameters: {
            query?: never;
            header?: never;
            path?: never;
            cookie?: never;
        };
        /**
         * The next working day previewed, recording nothing.
         * @description What waiting a day costs. The plan is worked out for the planning date and for the next working day (the next day from Monday to Friday) from the same data, with nothing received in between, and the two are set side by side: for each day, the open orders due on it (overdue or due that day) and how many of them are ready, short, with no stock that lasts and released; then the orders ready on the planning date that would be short on the next working day, with the ingredients that stop them.
         *
         *     Rules: both plans are worked out when this is asked, and nothing is kept: the planning date, the plan in force, the board and the workspace stay as they are, and recorded is always false. The releases, receipts and settings of the workspace count on both days. The figures for the planning date are the board's.
         */
        get: operations["getDayAhead"];
        put?: never;
        post?: never;
        delete?: never;
        options?: never;
        head?: never;
        patch?: never;
        trace?: never;
    };
    "/plan/refresh": {
        parameters: {
            query?: never;
            header?: never;
            path?: never;
            cookie?: never;
        };
        get?: never;
        put?: never;
        /**
         * Make the plan again, and publish it if it changed.
         * @description Plans the open orders again from the data as it is now. It comes back with published (true when the new plan differs and replaced the current one) and the plan that was current before.
         *
         *     Changes: when the plan differs, a new plan becomes current, with a new planId; the board, the shortages and the calendar are then read from it. Releases, decisions and receipts are kept. When nothing differs, nothing changes.
         *
         *     Undo: none is needed: it only calculates again. To go back to the first start, POST /workspace/reset (returns the workspace to the first start; the ids of shortages, decisions, releases and plans change).
         *
         *     Rules: it takes no Idempotency-Key; a repeat only calculates again. While another refresh of the workspace runs, the call answers 202 with that refresh's operation, at once; while a release or receipt preview of the workspace is being worked out, it answers 503 workspace_busy at once and runs nothing. Data that breaks a rule the plan needs answers 422 data_error.
         */
        post: operations["refreshPlan"];
        delete?: never;
        options?: never;
        head?: never;
        patch?: never;
        trace?: never;
    };
    "/releases/preview": {
        parameters: {
            query?: never;
            header?: never;
            path?: never;
            cookie?: never;
        };
        get?: never;
        put?: never;
        /**
         * See what a release would hold, reserving nothing.
         * @description Shows what releasing a set of orders for packing would take. It comes back with a previewToken, the orders the release would hold with the lots to pick for each, the totals by ingredient, and the orders left out because they are not ready.
         *
         *     Changes: nothing in the plan or the stock. Only the preview itself is kept, until it expires.
         *
         *     Undo: none is needed.
         *
         *     Rules: send exactly one of selection or orderIds. The selection due_now is every order that is overdue or due on the planning date and not released. Orders that are not ready are left out and listed in excluded with their state and first stop. A selection with no ready order answers 409 invalid_state with details.state nothing_ready. Data that breaks a rule the plan needs answers 422 data_error. While a plan refresh or another preview of the workspace is still being worked out, the call waits for it up to half a second, then answers 503 workspace_busy and runs nothing.
         */
        post: operations["previewRelease"];
        delete?: never;
        options?: never;
        head?: never;
        patch?: never;
        trace?: never;
    };
    "/releases": {
        parameters: {
            query?: never;
            header?: never;
            path?: never;
            cookie?: never;
        };
        /**
         * The releases, newest first.
         * @description Lists the workspace's releases since its last reset. It comes back with one page of releases, each with its totals and packing task, without their orders.
         *
         *     Rules: state narrows the list; limit and cursor page through it. Each packing task carries the product's own task once Supply Chain Orchestrator has confirmed it. For a release's orders and picks, ask GET /releases/{releaseId}.
         */
        get: operations["listReleases"];
        put?: never;
        /**
         * Release the orders of a preview.
         * @description Releases the orders of a preview for packing. It comes back with the release and an operation that tracks the packing task on its way to Supply Chain Orchestrator.
         *
         *     Changes: the stock the preview picked is reserved for its orders, the orders read released on the board, and a release with a packing task is written. The packing task is then sent to Supply Chain Orchestrator's worklist.
         *
         *     Undo: POST /releases/{releaseId}/cancel, while packing has not started: the stock is free again. After that, only POST /workspace/reset (returns the workspace to the first start; the ids of shortages, decisions, releases and plans change).
         *
         *     Rules: send the previewToken of a preview that has not expired. The plan is made again first, and when what would be released no longer matches the preview the call answers 409 stale_preview with what changed; a token that is expired or unknown answers 409 preview_expired. Preview again, then release.
         */
        post: operations["approveRelease"];
        delete?: never;
        options?: never;
        head?: never;
        patch?: never;
        trace?: never;
    };
    "/releases/{releaseId}": {
        parameters: {
            query?: never;
            header?: never;
            path?: never;
            cookie?: never;
        };
        /**
         * One release with its orders, picks and packing task.
         * @description Gives one release in full. It comes back with its totals, each order with the lots to pick for it, and its packing task.
         *
         *     Rules: releaseId is the releaseId of POST /releases or of GET /releases. An id from before the last reset answers 409 generation_ended. The packing task carries the product's own task once Supply Chain Orchestrator has confirmed it; until then workflowTask is null.
         */
        get: operations["getRelease"];
        put?: never;
        post?: never;
        delete?: never;
        options?: never;
        head?: never;
        patch?: never;
        trace?: never;
    };
    "/releases/{releaseId}/cancel": {
        parameters: {
            query?: never;
            header?: never;
            path?: never;
            cookie?: never;
        };
        get?: never;
        put?: never;
        /**
         * Cancel a release before packing starts.
         * @description Takes a release back. It comes back with the release, now cancelled.
         *
         *     Changes: the release reads cancelled, the stock reserved for it is free again, its orders are back on the board as before, and its packing task is cancelled.
         *
         *     Undo: preview and release the same orders again, which makes a new release with a new id.
         *
         *     Rules: once packing has started the call answers 409 cancel_refused. The body may be left out, or carry a reason for the record.
         */
        post: operations["cancelRelease"];
        delete?: never;
        options?: never;
        head?: never;
        patch?: never;
        trace?: never;
    };
    "/releases/{releaseId}/packing/start": {
        parameters: {
            query?: never;
            header?: never;
            path?: never;
            cookie?: never;
        };
        get?: never;
        put?: never;
        /**
         * Mark packing started.
         * @description Says that the packers have begun on a release. It comes back with an operation that succeeds once the packing task reads started.
         *
         *     Changes: the release's packing task reads started, and its task in Supply Chain Orchestrator's worklist is completed with the action Started. From then on the release cannot be cancelled.
         *
         *     Undo: none short of POST /workspace/reset (returns the workspace to the first start; the ids of shortages, decisions, releases and plans change).
         *
         *     Rules: a packing task that could not be sent (state failed) answers 409 invalid_state; send it again first with POST /releases/{releaseId}/packing/send. When the product does not take the answer within 60 seconds the operation fails with product_call_failed, the task stays open and the call can be made again. While Supply Chain Orchestrator's production is stopped: 503 production_stopped.
         */
        post: operations["startPacking"];
        delete?: never;
        options?: never;
        head?: never;
        patch?: never;
        trace?: never;
    };
    "/releases/{releaseId}/packing/send": {
        parameters: {
            query?: never;
            header?: never;
            path?: never;
            cookie?: never;
        };
        get?: never;
        put?: never;
        /**
         * Send again a packing task that could not be sent.
         * @description Sends a release's packing task to Supply Chain Orchestrator once more, after it failed to arrive. It comes back with an operation that tracks the new attempt.
         *
         *     Changes: a packing task whose state is failed is queued to be sent again. When the product's worklist already holds the task, that task is recorded and nothing is sent twice. No release is made again.
         *
         *     Undo: none is needed.
         *
         *     Rules: a packing task in any state but failed answers 409 invalid_state, with details.state and details.allowed. The body is none or {}. While the production is stopped: 503 production_stopped.
         */
        post: operations["sendPacking"];
        delete?: never;
        options?: never;
        head?: never;
        patch?: never;
        trace?: never;
    };
    "/releases/{releaseId}/picks": {
        parameters: {
            query?: never;
            header?: never;
            path?: never;
            cookie?: never;
        };
        /**
         * The picks of one release, with what is left to pick.
         * @description Lists what has been picked from a release's packing list. It comes back with how many of the release's lines are picked, the same for each order in queue order, and every pick with its time, undone ones too. tryRefused names lots a scan of this list refuses, each with the code a scanner would send, so the refusals can be tried without a scanner.
         *
         *     Rules: a line is one lot for one order, as the release's orders list their picks. tryRefused holds at most two lots, none of them the release's: first a free lot that may ship but expires after the release's earliest lot of the same ingredient with a line left to pick (earlier_lot_first), then a lot the shelf-life rule passes over (may_not_ship), each where one is found; which lots they are can change with the reading of the shelf life's last day and as lines are picked. A cancelled release's picks are still read. An id from before the last reset answers 409 generation_ended.
         */
        get: operations["listPicks"];
        put?: never;
        /**
         * Record one scan of a packing list: a pick, or the reason it is refused.
         * @description Records that one line of a release's packing list was picked, from a scan or a typed lot. It comes back with the pick or the reason the scan is refused, and with how many lines of the order and of the release are picked.
         *
         *     Changes: one line of the list reads picked: the first line, in queue order, that takes from the lot scanned and is not picked yet. Stock, reservations and the plan do not change. The scan goes through Supply Chain Orchestrator's production, as a message from the business service Contrast.BS.PickScanner to the business operation Contrast.BO.PickRecorder, so each scan is a session of the product's message trace; trace names that session, with the address of its visual trace on a local install.
         *
         *     Undo: POST /releases/{releaseId}/picks/{pickId}/undo with the pickId of the answer.
         *
         *     Rules: code is the lot as the packing list prints it (its first 8 characters), the whole lot id, or the three words releaseId, partId and lotId separated by spaces. A refusal comes back with result refused and a reason, tested in this order: another_release (a three-word code of another release's list), unknown_code, ambiguous_code, already_picked (every line of that lot is picked), may_not_ship (the shelf-life rule passes the lot over for the ship date), earlier_lot_first (a lot of the same ingredient that expires earlier still has a line to pick: useLot names it), not_in_release, part_not_in_release. A cancelled release answers 409 invalid_state. While Supply Chain Orchestrator's production is stopped: 503 production_stopped.
         */
        post: operations["recordPick"];
        delete?: never;
        options?: never;
        head?: never;
        patch?: never;
        trace?: never;
    };
    "/releases/{releaseId}/picks/{pickId}/undo": {
        parameters: {
            query?: never;
            header?: never;
            path?: never;
            cookie?: never;
        };
        get?: never;
        put?: never;
        /**
         * Undo one pick.
         * @description Takes back one pick of a release's packing list, as when a scan ticked the wrong line. It comes back with the pick, now undone, and how many lines are picked.
         *
         *     Changes: the pick reads undone; it is kept, with the time it was undone. Stock, reservations and the plan do not change. The undo goes through the production as a scan does.
         *
         *     Undo: scan the same lot again with POST /releases/{releaseId}/picks; the same line is picked again when it is the first not picked.
         *
         *     Rules: the body is none or {}. A pick already undone comes back with result refused and reason not_picked. A pickId that is not this release's answers 404 not_found. While the production is stopped: 503 production_stopped.
         */
        post: operations["undoPick"];
        delete?: never;
        options?: never;
        head?: never;
        patch?: never;
        trace?: never;
    };
    "/shortages": {
        parameters: {
            query?: never;
            header?: never;
            path?: never;
            cookie?: never;
        };
        /**
         * The shortages.
         * @description Lists the ingredients that stop orders. It comes back with one page of shortages, each with the orders it stops by due group, the units missing, and its decision with the three choices.
         *
         *     Rules: the shortages come in ingredient order; state narrows the list; limit and cursor page through it. The episodeId of each is what the calls under /shortages/{episodeId} take.
         */
        get: operations["listShortages"];
        put?: never;
        post?: never;
        delete?: never;
        options?: never;
        head?: never;
        patch?: never;
        trace?: never;
    };
    "/shortages/{episodeId}": {
        parameters: {
            query?: never;
            header?: never;
            path?: never;
            cookie?: never;
        };
        /**
         * One shortage with its figures, choices, proposal and decision.
         * @description Gives one shortage with the evidence a choice rests on. It comes back with the shortage, the ingredient's lots, the shipments on their way with what a receipt of each would change, the choices, the proposal and the decision.
         *
         *     Rules: episodeId comes from GET /shortages; after a reset the ids change (se-1-PART001-1 becomes se-2-PART001-1). When evidence.evidenceChanged is true a choice is refused until POST /shortages/{episodeId}/analyse has run again. For a few seconds after a receipt, the effect of the other shipments is still being worked out: such a whatItFrees has computed false and calculating true, and a read a moment later gives it.
         */
        get: operations["getShortage"];
        put?: never;
        post?: never;
        delete?: never;
        options?: never;
        head?: never;
        patch?: never;
        trace?: never;
    };
    "/shortages/{episodeId}/analyse": {
        parameters: {
            query?: never;
            header?: never;
            path?: never;
            cookie?: never;
        };
        get?: never;
        put?: never;
        /**
         * Make sure a shortage has a decision ready for its current evidence.
         * @description Asks for a decision on a shortage to be prepared: the issue raised in Supply Chain Orchestrator and its analysis run. It comes back with an operation that succeeds when the decision waits for a choice (state awaiting_decision).
         *
         *     Changes: when the shortage has no decision for its current evidence, one is made: an issue is raised in Supply Chain Orchestrator and the product runs Contrast's analysis on it, which writes the proposal and opens the decision task. When a decision is already there, as on a first start, nothing new is made and the call answers with that decision's operation.
         *
         *     Undo: POST /workspace/reset (returns the workspace to the first start; the ids of shortages, decisions, releases and plans change).
         *
         *     Rules: calls made at the same time join one operation. The analysis has 120 seconds; past them the operation fails and the decision reads failed, which POST /shortages/{episodeId}/retry starts again. On the demo a visitor's limits answer 429 quota_exceeded with details.limit. While the production is stopped: 503 production_stopped.
         */
        post: operations["analyseShortage"];
        delete?: never;
        options?: never;
        head?: never;
        patch?: never;
        trace?: never;
    };
    "/shortages/{episodeId}/packs": {
        parameters: {
            query?: never;
            header?: never;
            path?: never;
            cookie?: never;
        };
        /**
         * How many packs of a shipment are enough: what each quantity would free and cost.
         * @description Works out what receiving a shipment of the shortage's ingredient would change at every whole quantity, from none to all of it, before anything is recorded. It comes back with the figures of every quantity, where the first ready order would become short, the fewest packs that make a named order ready, and, at one quantity, the orders made ready and those made short, each short one with the earlier orders that take what it needs.
         *
         *     Rules: shipmentId names a shipment on its way that carries the shortage's ingredient; its other lines count as received in full, so the full quantity gives the same figures as the shipment's whatItFrees. Each quantity is the plan run again with the shipment received as that many units, checked, with an expiry date that suits every order (basis verified_receipt_with_expiry); nothing is stored in the plan and nothing is recorded. at is worked out at quantity when it is given, else at packs that are the fewest that make orderId ready, else at the full quantity. Each new plan has every quantity of the open shortages' shipments worked out by the instance itself, one shipment after another, which took 8 to 19 seconds for the 440 packs where it was measured. A call for the shipment being worked out at that moment waits for it, 50 seconds at most; a call for a shipment not worked out yet works its quantities out itself. Once a shipment's quantities are worked out, the answer is kept until the plan changes and a call takes under a second. A plan that moves while the answer is worked out (a receipt, a release) is not an error: the answer is worked out again for the plan that holds, up to three times in all, and only a plan that moved each time answers 409 plan_changed. One workspace has one call working quantities out at a time: a call that would work a shipment out while another call works one out for the same workspace waits for it, up to 30 seconds with its wait for the same shipment counted in; only a call whose wait ran out, for the other call or for the same shipment after its 50 seconds, answers 503 workspace_busy with Retry-After and works nothing out. A shipment the data does not hold answers 404 not_found; one that is delivered, received, or carries none of the ingredient answers 400 bad_request (field shipmentId, reason out_of_range), and so does a quantity above the shipment's units of it (field quantity).
         */
        get: operations["getShortagePacks"];
        put?: never;
        post?: never;
        delete?: never;
        options?: never;
        head?: never;
        patch?: never;
        trace?: never;
    };
    "/shortages/{episodeId}/decide": {
        parameters: {
            query?: never;
            header?: never;
            path?: never;
            cookie?: never;
        };
        get?: never;
        put?: never;
        /**
         * Record the choice on a shortage.
         * @description Makes the choice on a shortage: ask the dock, chase the supplier, or hold the orders for review. It comes back with an operation that succeeds once Supply Chain Orchestrator has taken the answer.
         *
         *     Changes: the choice is recorded on the decision, the shortage reads action_outstanding, and the decision task in Supply Chain Orchestrator is answered with the choice's letter. Contrast contacts nobody: the call to the dock or the supplier is yours. A decision cannot be taken back.
         *
         *     Undo: only POST /workspace/reset (returns the workspace to the first start; the ids of shortages, decisions, releases and plans change).
         *
         *     Rules: send the decisionIssueId and evidenceRevision that GET /shortages/{episodeId} gives, and an optionId that is legal there. Checked in this order: the decision belongs to the shortage (404 not_found); the generation (409 generation_ended); the evidence revision (409 stale_evidence); the decision's state, where already made answers 409 already_decided and any state but awaiting_decision 409 invalid_state; the choice (409 option_not_legal). The product has 60 seconds to take the answer. While the production is stopped: 503 production_stopped.
         */
        post: operations["decideShortage"];
        delete?: never;
        options?: never;
        head?: never;
        patch?: never;
        trace?: never;
    };
    "/shortages/{episodeId}/retry": {
        parameters: {
            query?: never;
            header?: never;
            path?: never;
            cookie?: never;
        };
        get?: never;
        put?: never;
        /**
         * Try a failed decision again.
         * @description Starts a decision that failed once more. It comes back with a new operation, which ends succeeded with the decision waiting for a choice, or failed with a sentence saying what failed.
         *
         *     Changes: for a decision whose state is failed, Contrast looks at what Supply Chain Orchestrator holds and does the one thing that is missing: it takes up the decision task that is still open, asks for a new analysis of the same issue, raises the issue again, or raises a new issue in place of the old one. A failed decision that already holds a choice has that choice sent again.
         *
         *     Undo: POST /workspace/reset (returns the workspace to the first start; the ids of shortages, decisions, releases and plans change).
         *
         *     Rules: send the decision's decisionIssueId and evidenceRevision. A decision in any state but failed answers 409 invalid_state with details.state; newer evidence answers 409 stale_evidence. When the product does not answer the read that comes first, the call answers 502 product_call_failed and nothing is changed. On the demo a visitor's limits answer 429 quota_exceeded. While the production is stopped: 503 production_stopped.
         */
        post: operations["retryShortage"];
        delete?: never;
        options?: never;
        head?: never;
        patch?: never;
        trace?: never;
    };
    "/shortages/{episodeId}/product-record": {
        parameters: {
            query?: never;
            header?: never;
            path?: never;
            cookie?: never;
        };
        /**
         * The decision issue as Supply Chain Orchestrator holds it, read only.
         * @description Shows a shortage's decision as the product itself records it, so that what Contrast says can be checked against it. It comes back with the product's issue, its latest analysis and its decision task, their texts as the product stores them.
         *
         *     Rules: it reads the shortage's current decision, or the one decisionIssueId names. The read of the product waits 5 seconds at most; when the product does not answer in time the call still answers 200, with answered false and the last good read, if there is one (readAt says when it was made). A read within 5 seconds of the last is answered from it. A simulated issue is never read: simulated is true and the product's fields are null. A shortage with no decision, or a decision of another shortage, answers 404 not_found.
         */
        get: operations["getProductRecord"];
        put?: never;
        post?: never;
        delete?: never;
        options?: never;
        head?: never;
        patch?: never;
        trace?: never;
    };
    "/shortages/{episodeId}/sco-runs": {
        parameters: {
            query?: never;
            header?: never;
            path?: never;
            cookie?: never;
        };
        get?: never;
        put?: never;
        /**
         * Try the shown deliveries in Supply Chain Orchestrator's Scenario Analysis.
         * @description Asks Supply Chain Orchestrator to run the template ContrastDeliveries: it makes a snapshot per delivery named and one with neither, receives each delivery in a snapshot of its own, and runs Contrast's allocation rule in each; the product stores the figures and the changed orders. It comes back at once with the run as Contrast holds it, in the same form as GET .../sco-runs/latest.
         *
         *     Changes: Contrast records the run, and Supply Chain Orchestrator makes the run and its snapshots, writing the received deliveries into those snapshots and nowhere else. Your stock, your plan and the product's live data are not changed.
         *
         *     Undo: nothing in your stock or plan needs undoing. The run's snapshots are handed back to the product when the workspace starts its next run of the shortage, after a reset, and a day after the run; POST /workspace/reset (returns the workspace to the first start; the ids of shortages, decisions, releases and plans change) also starts the count of runs again.
         *
         *     Rules: one or two shipment ids, each a delivery on its way for this shortage. One run at a time per workspace (409 run_active). On the demo a workspace may start CONTRAST_MAX_SCO_RUNS_PER_GENERATION runs per reset (429 quota_exceeded, limit runs), and the demo holds at most CONTRAST_MAX_ACTIVE_SCO_RUNS runs at once (503 product_busy). When the template is not installed and checked, 503 not_ready names the check scenario_template. A replay with the same Idempotency-Key gives the answer as it was first given; GET .../sco-runs/latest gives the run as it is now. Your stock is not touched.
         */
        post: operations["startScoRun"];
        delete?: never;
        options?: never;
        head?: never;
        patch?: never;
        trace?: never;
    };
    "/shortages/{episodeId}/sco-runs/latest": {
        parameters: {
            query?: never;
            header?: never;
            path?: never;
            cookie?: never;
        };
        /**
         * The latest run of this shortage's deliveries in Supply Chain Orchestrator, read back.
         * @description Shows the newest run for this shortage as Contrast last read it from the product, beside Contrast's own figures for the same deliveries, and says per delivery whether they agree, order by order where the run stored its orders. The run's figures, orders and received lots are read from the product's run record and its notes; Contrast's are its plan's.
         *
         *     Rules: the product is read at most every 2 seconds, for 2 seconds at most; when it does not answer, productAnswered is false and the last stored figures stand. A run made before a reset, release or receipt is marked stale. State off means the feature is switched off on this instance.
         */
        get: operations["getLatestScoRun"];
        put?: never;
        post?: never;
        delete?: never;
        options?: never;
        head?: never;
        patch?: never;
        trace?: never;
    };
    "/operations/{operationId}": {
        parameters: {
            query?: never;
            header?: never;
            path?: never;
            cookie?: never;
        };
        /**
         * How far slow work has come.
         * @description Follows work that goes on after a call has answered, such as a decision on its way to Supply Chain Orchestrator. It comes back with the operation: its kind, its state and, once it has ended, its result or its error.
         *
         *     Rules: operationId comes from the answer of the call that started the work, or from its Location header. Ask again every pollAfterSeconds until state is succeeded or failed.
         */
        get: operations["getOperation"];
        put?: never;
        post?: never;
        delete?: never;
        options?: never;
        head?: never;
        patch?: never;
        trace?: never;
    };
    "/audit": {
        parameters: {
            query?: never;
            header?: never;
            path?: never;
            cookie?: never;
        };
        /**
         * The workspace's record of what was done, newest first.
         * @description Lists what happened in the workspace: plans published, orders released, decisions made, receipts recorded. It comes back with one page of lines, each with its time, who did it and what it was about.
         *
         *     Rules: type and subject narrow the list; limit and cursor page through it.
         */
        get: operations["listAudit"];
        put?: never;
        post?: never;
        delete?: never;
        options?: never;
        head?: never;
        patch?: never;
        trace?: never;
    };
    "/weather/status": {
        parameters: {
            query?: never;
            header?: never;
            path?: never;
            cookie?: never;
        };
        /**
         * Task 3: the warehouse's humidity, the damp spell under way and the decision it raised.
         * @description Says how damp the warehouse is and what was done about it. It comes back with where the readings come from, the latest one, the newest damp spell, the issue Supply Chain Orchestrator holds for it and the decision to inspect or dismiss.
         *
         *     Rules: the readings are the same for every workspace. Only the base workspace raises the humidity issue; any other workspace shows it read only. A default start plays back a recording of real readings (source fixture, freshness replay) and says so in label; the answer then also carries what the recording is expected to give.
         */
        get: operations["getWeatherStatus"];
        put?: never;
        post?: never;
        delete?: never;
        options?: never;
        head?: never;
        patch?: never;
        trace?: never;
    };
    "/weather/decisions/{decisionIssueId}/decide": {
        parameters: {
            query?: never;
            header?: never;
            path?: never;
            cookie?: never;
        };
        get?: never;
        put?: never;
        /**
         * Answer the humidity decision, inspect or dismiss.
         * @description Makes the choice on a damp spell: have the lots inspected, or dismiss it. It comes back with an operation that succeeds once Supply Chain Orchestrator reports the issue closed.
         *
         *     Changes: the choice is recorded on the humidity decision and the product's issue is closed with it. The choice to inspect leaves one inspection task in the product's worklist, for the role ContrastInspectors, answered with POST /tasks/{taskId}/inspected or in the product's Workflow inbox. A decision cannot be taken back.
         *
         *     Undo: none. POST /workspace/reset removes the decision with the rest of the workspace; a damp spell still under way raises a new one as part of the reset.
         *
         *     Rules: on an install of your own only; on the demo it answers 403 read_only. decisionIssueId is humidityDecision.decisionIssueId of GET /weather/status, a dh- id; any other id answers 400 bad_request. A decision already made answers 409 already_decided; any state but awaiting_decision answers 409 invalid_state. A choice made in the product's own worklist is accepted too. While the production is stopped: 503 production_stopped.
         */
        post: operations["decideHumidity"];
        delete?: never;
        options?: never;
        head?: never;
        patch?: never;
        trace?: never;
    };
    "/weather/decisions/{decisionIssueId}/retry": {
        parameters: {
            query?: never;
            header?: never;
            path?: never;
            cookie?: never;
        };
        get?: never;
        put?: never;
        /**
         * Try a failed humidity decision again.
         * @description Starts a humidity decision that failed once more, as POST /shortages/{episodeId}/retry does for a shortage. It comes back with a new operation, which ends succeeded with the decision waiting for a choice, or failed with a sentence saying what failed.
         *
         *     Changes: for a humidity decision whose state is failed, Contrast looks at what Supply Chain Orchestrator holds and does the one thing that is missing: it takes up the decision task that is still open, asks for a new analysis, raises the issue again, or raises a new issue in place of the old one. A failed decision that already holds a choice has that choice sent again.
         *
         *     Undo: POST /workspace/reset (returns the workspace to the first start; the ids of shortages, decisions, releases and plans change).
         *
         *     Rules: on an install of your own only; on the demo it answers 403 read_only. The body names the decision of the path, with evidenceRevision 1. A decision in any state but failed answers 409 invalid_state. When the product does not answer the read that comes first, the call answers 502 product_call_failed and nothing is changed. While the production is stopped: 503 production_stopped.
         */
        post: operations["retryHumidity"];
        delete?: never;
        options?: never;
        head?: never;
        patch?: never;
        trace?: never;
    };
    "/shipments/{shipmentId}": {
        parameters: {
            query?: never;
            header?: never;
            path?: never;
            cookie?: never;
        };
        /**
         * One shipment on its way, with what a receipt of it needs.
         * @description Gives one supply shipment as this workspace sees it. It comes back with the shipment, its lines with the quantity shipped, facts that help choose the expiry date to enter, and whether a receipt can be recorded now.
         *
         *     Rules: shipmentId is the shipmentId of a shipment on a shortage or an order's evidence. canRecord is false, with the reason in whyNot, when the workspace is read only, when the shipment was already received in this workspace, or when the data does not mark it Shipped. No date in the guide is a suggestion: each is a fact of the data or of the rules. An id that is not a shipment's answers 400 bad_request; a shipment the data does not hold answers 404 not_found.
         */
        get: operations["getShipment"];
        put?: never;
        post?: never;
        delete?: never;
        options?: never;
        head?: never;
        patch?: never;
        trace?: never;
    };
    "/receipts/preview": {
        parameters: {
            query?: never;
            header?: never;
            path?: never;
            cookie?: never;
        };
        get?: never;
        put?: never;
        /**
         * What recording this receipt would change, without recording it.
         * @description Shows what a receipt of a shipment would do to the plan. It comes back with the plan it was worked out on, each line with the waiting orders its expiry date suits, and the change order by order: the orders that become ready and the ready orders that become short.
         *
         *     Changes: nothing. No receipt and no plan is kept.
         *
         *     Undo: none is needed.
         *
         *     Rules: the body is the one POST /receipts takes. The first fault in it answers 400 bad_request with details.field naming the field (a line's as lines.0.quantity) and details.reason: unknown, missing, malformed or out_of_range. A shipment the data does not hold answers 404 not_found; one that is not on its way, or already received in this workspace, answers 409 invalid_state. Lines that do not match the shipment (an ingredient it does not carry, one sent twice, more units than shipped, a date not on the calendar) answer 422 data_error listing every fault. Send basis.planId back as basedOnPlanId when recording, so that a plan that changed in between is noticed. While a plan refresh or another preview of the workspace is still being worked out, the call waits for it up to half a second, then answers 503 workspace_busy and runs nothing.
         */
        post: operations["previewReceipt"];
        delete?: never;
        options?: never;
        head?: never;
        patch?: never;
        trace?: never;
    };
    "/receipts": {
        parameters: {
            query?: never;
            header?: never;
            path?: never;
            cookie?: never;
        };
        get?: never;
        put?: never;
        /**
         * Record a dock receipt and make the plan again.
         * @description Records that a shipment arrived and plans the orders again with it. It comes back with the receipt, the new plan's id and the change order by order, the same figures the preview gave.
         *
         *     Changes: the packs entered count as stock in this workspace's plan, a new plan becomes current, and the shortages are looked at again. Only this workspace's plan changes. In the warehouse's own workspace, with CONTRAST_RESERVATION_MIRROR on, each line is also added to Supply Chain Orchestrator's inventory as a lot whose uid starts contrast- (productWrite says so): the plan leaves those lots out, since it counts the receipt itself, and POST /workspace/reset takes them out again. In any other workspace the lots and shipments in Supply Chain Orchestrator stay as they are. A shipment is received once: a line recorded with less than its shipped quantity leaves the rest no longer expected in this workspace.
         *
         *     Undo: only POST /workspace/reset (returns the workspace to the first start; the ids of shortages, decisions, releases and plans change).
         *
         *     Rules: the body is checked as POST /receipts/preview checks it, with the same answers. basedOnPlanId, when sent, must name the current plan, else 409 plan_changed with details.currentPlanId and nothing is recorded; preview again. It releases nothing. For a few seconds afterwards the effects of the other shipments are worked out again; GET /shortages/{episodeId} marks them calculating meanwhile.
         */
        post: operations["recordReceipt"];
        delete?: never;
        options?: never;
        head?: never;
        patch?: never;
        trace?: never;
    };
    "/import/report": {
        parameters: {
            query?: never;
            header?: never;
            path?: never;
            cookie?: never;
        };
        /**
         * How the supplied data was loaded and checked.
         * @description Reports on the load of the supplied data. It comes back with each file with its hash and row counts, and each check of the data with what it expected and what it found.
         *
         *     Rules: 503 not_ready until the base workspace exists; after that 200, also when the load failed, so that the report can be read.
         */
        get: operations["getImportReport"];
        put?: never;
        post?: never;
        delete?: never;
        options?: never;
        head?: never;
        patch?: never;
        trace?: never;
    };
    "/openapi.json": {
        parameters: {
            query?: never;
            header?: never;
            path?: never;
            cookie?: never;
        };
        /**
         * This description, as JSON.
         * @description Gives this description of the API as OpenAPI 3.1, to import into any client or generator. It comes back with the whole description.
         *
         *     Rules: it needs no workspace and no sign-in, and answers on the demo and before Contrast is ready. Send the ETag of an earlier answer as If-None-Match to get 304 with no body while the description is the same. The page that renders it is at /contrast/api/v1/docs/.
         */
        get: operations["getOpenApi"];
        put?: never;
        post?: never;
        delete?: never;
        options?: never;
        head?: never;
        patch?: never;
        trace?: never;
    };
    "/tasks": {
        parameters: {
            query?: never;
            header?: never;
            path?: never;
            cookie?: never;
        };
        /**
         * The workflow tasks Supply Chain Orchestrator holds for this workspace.
         * @description Lists the tasks in the product's own worklist that belong to this workspace. It comes back with every open task and the tasks completed in the last 24 hours, each as the product records it: subject, message, state, actions and answer.
         *
         *     Rules: Contrast sends four kinds of task: the decision on a shortage, the decision on a damp spell, the packing task of a release (actions Started and Withdrawn) and the inspection task that follows the choice to inspect (actions Done and Withdrawn). Open tasks come decisions on shortages first, then decisions on damp spells, packing and inspections, the longest waiting first. A decision task has no actions of its own: the choice goes through POST /shortages/{episodeId}/decide, which completes it as the workflow user contrast_sam. readOnly is true where this caller cannot answer the task through the API: the base workspace on the demo, and a damp spell's decision or its inspection task on the demo or outside the base workspace; an inspection task is answered with POST /tasks/{taskId}/inspected or in the product's Workflow inbox. Another workspace's tasks are never listed. On the demo, a task's message gives the page's address as a path under the demo's own address (/contrast/#/shortages/{episodeId} for a shortage, /contrast/ for a damp spell, /contrast/#/releases/{releaseId}/packing for a packing list), never the address the instance is published at inside the demo's host.
         */
        get: operations["listTasks"];
        put?: never;
        post?: never;
        delete?: never;
        options?: never;
        head?: never;
        patch?: never;
        trace?: never;
    };
    "/tasks/{taskId}": {
        parameters: {
            query?: never;
            header?: never;
            path?: never;
            cookie?: never;
        };
        /**
         * One workflow task of this workspace, open or completed.
         * @description Gives one task of the product's worklist. It comes back with the task as GET /tasks lists it.
         *
         *     Rules: taskId is the taskId of a task of GET /tasks. A number that names no task, or a task of another workspace, answers 404 not_found.
         */
        get: operations["getTask"];
        put?: never;
        post?: never;
        delete?: never;
        options?: never;
        head?: never;
        patch?: never;
        trace?: never;
    };
    "/tasks/{taskId}/inspected": {
        parameters: {
            query?: never;
            header?: never;
            path?: never;
            cookie?: never;
        };
        get?: never;
        put?: never;
        /**
         * Mark an inspection task done in Supply Chain Orchestrator, as its own Workflow inbox does.
         * @description Answers the inspection task that follows the choice to inspect a damp spell's stock: the button Mark inspected on the task's page. It comes back with the task as Supply Chain Orchestrator now holds it, completed with the action Done and the workflow user contrast_sam.
         *
         *     Changes: the product completes the task with Done as contrast_sam. The process that sent it, which waits for its answer, then records it in Contrast: an audit row inspection_answered with the task, the answer and the user, and the time on the humidity decision. A member of the role ContrastInspectors answering the task in the product's own Workflow inbox (Accept, then Done or Withdrawn) is recorded the same way, with that member as the user.
         *
         *     Undo: none. POST /workspace/reset withdraws an inspection task still open, and the process records nothing for the ended workspace.
         *
         *     Rules: on an install of your own only, in the base workspace; on the demo it answers 403 read_only. taskId is the taskId of an inspection task of GET /tasks; any other number answers 404 not_found. A task already answered, or one nothing waits for (sent by an earlier version to the role ContrastInspection), answers 409 invalid_state. The call takes no body. When the product does not record the answer: 502 product_call_failed, and the task stays open. While the production is stopped: 503 production_stopped.
         */
        post: operations["markInspected"];
        delete?: never;
        options?: never;
        head?: never;
        patch?: never;
        trace?: never;
    };
    "/product-held/{group}": {
        parameters: {
            query?: never;
            header?: never;
            path?: never;
            cookie?: never;
        };
        /**
         * What Supply Chain Orchestrator holds now of this workspace's work, one group at a time, read only.
         * @description Reads, live from the product, one group of the records Contrast keeps there, so they can be seen without a sign-in to the product's own pages. kpis: the KPI definitions whose name starts Contrast, each with the value the product works out now and, for a percentage, the two counts it is worked out from. issues: this workspace's decision issues in its current generation, each read from the product's issue API with its status, what raised it, its latest analysis's status and its decision task. tasks: this workspace's tasks in the product's worklist, open and completed in the last 24 hours, each under its own subject there. lots: the lots this workspace's releases reserved in the product's inventory, their count and units, beside Contrast's own reservations on the product's lots.
         *
         *     Rules: each group is read only when asked, and nothing is written. readFrom names the product's own calls or tables the group was read from. The answer is 200 whatever the product did: failure is null when the group was read, no_answer when the product did not answer within 5 seconds (one product call that gets no answer ends the group's reads), refused when it answered with an error (httpStatus says which; for issues, refused when no issue's read gave its record and one was answered with an error; the product's 500 while it analyses a newly raised issue, and its 404 for an issue it does not hold yet, are not, and that issue reads with no record until a read a minute later), and not_read when the read failed in Contrast; the group's own member is then null, or holds what was read. Only the base workspace writes the product's reserved quantities, so lots reads mirrored false with why practice in a visitor's workspace, and why off on an install that writes none; receipts, the lots Contrast added for the workspace's receipts, reads the same way. A group that is not kpis, issues, tasks, lots or receipts answers 404 not_found.
         */
        get: operations["getProductHeld"];
        put?: never;
        post?: never;
        delete?: never;
        options?: never;
        head?: never;
        patch?: never;
        trace?: never;
    };
    "/suppliers/{supplierId}/deliveries": {
        parameters: {
            query?: never;
            header?: never;
            path?: never;
            cookie?: never;
        };
        /**
         * One supplier's shipments behind its row of late deliveries: each delivery against its two dates, and the overdue ones still on the way.
         * @description Shows the evidence behind one row of the list Late deliveries by supplier. It comes back with the supplier's row exactly as GET /board sends it in bySupplier, every delivered shipment that row counts, newest delivery first, and the shipments still on the way that are past the date the supplier promised, the longest overdue first.
         *
         *     Rules: every shipment comes from the product's supply shipment records by the rules the row counts by, so the deliveries listed number supplier.delivered, those with daysLateCommitted above 0 number supplier.lateCommitted.numerator, those with daysLateRequested above 0 number supplier.lateRequested.numerator, and the overdue ones number supplier.overdueShipments. A delivery is counted when it has the dates asked for, promised and delivered and was delivered on or before the planning date; a delivery on the target day itself is on time. An overdue shipment is one marked Shipped, with no receipt in this workspace, whose promised date is before the planning date. At most 400 deliveries are listed; deliveriesTotal counts them all. It reads only. An id that is no row of the current plan's list answers 404 not_found; when the plan changes twice while the answer is built it answers 409 plan_changed with details.currentPlanId.
         */
        get: operations["getSupplierDeliveries"];
        put?: never;
        post?: never;
        delete?: never;
        options?: never;
        head?: never;
        patch?: never;
        trace?: never;
    };
};
export type webhooks = Record<string, never>;
export type components = {
    schemas: {
        /** @description An empty JSON object, {}. The call takes no body; sending none is the same. */
        Empty: Record<string, never>;
        /** @description An id of the supplied data: 36 lower-case characters, such as ee05a91c-f442-4a86-847b-0d0cd7c277d9. */
        Uuid: string;
        /** @description An ingredient's id: PART and three digits, such as PART004 (gingerbread cookies). */
        PartId: string;
        /**
         * Format: date
         * @description A calendar date, written YYYY-MM-DD.
         */
        Date: string;
        /** @description A date and time as the warehouse wrote it in the supplied data, with no time zone and never shifted. */
        SuppliedDateTime: string;
        /** @description A moment in UTC, written by Contrast, such as 2026-12-11T14:05:02Z. */
        Instant: string;
        /** @description A SHA-256 hash, written as 64 lower-case hexadecimal characters. */
        Hex64: string;
        /**
         * @description What went wrong, as one word a program can test. The HTTP status and the code always go together.
         * @enum {string}
         */
        ErrorCode: "bad_request" | "idempotency_key_required" | "visitor_required" | "csrf" | "read_only" | "not_found" | "method_not_allowed" | "idempotency_conflict" | "stale_preview" | "preview_expired" | "already_released" | "stale_evidence" | "already_decided" | "option_not_legal" | "cancel_refused" | "invalid_state" | "generation_ended" | "plan_changed" | "run_active" | "workspace_expired" | "too_large" | "data_error" | "rate_limited" | "quota_exceeded" | "server_error" | "product_call_failed" | "workspace_busy" | "not_ready" | "production_stopped" | "product_busy";
        /** @description Every error answer. A program reads code; message is a sentence for a person. */
        Error: {
            /** @description What went wrong, as one word a program can test, such as not_found or bad_request. */
            code: components["schemas"]["ErrorCode"];
            /** @description One sentence for a person, saying what was wrong and, where it helps, what to send instead. */
            message: string;
            /** @description The id of this request, also in the answer's X-Correlation-Id header. The instance's log lines for the request carry it. */
            correlationId: string;
            /** @description Present on every 409. */
            currentRevision?: number;
            /** @description More about the error, for the codes that carry it: for bad_request the field at fault and the reason; for a 409 what is current now. */
            details?: Record<string, never>;
        };
        /**
         * @description Which rule of the data a row breaks, such as fractional_quantity or invalid_date.
         * @enum {string}
         */
        DataErrorCode: "fractional_quantity" | "negative_quantity" | "not_a_number" | "missing_quantity" | "invalid_date" | "missing_date" | "missing_bom" | "bad_bom_quantity" | "duplicate_bom_row" | "over_shipped" | "unknown_reference" | "duplicate_id" | "over_reserved" | "bad_reservation_quantity" | "duplicate_release" | "bad_receipt_quantity" | "duplicate_receipt_part";
        /** @description The engine's error item, unchanged. */
        DataErrorItem: {
            /** @description Which rule the row breaks. */
            code: components["schemas"]["DataErrorCode"];
            /** @description The table of the plan's input that holds the row, such as lots or receiptLines. */
            table: string;
            /** @description The id of the row at fault; null when the fault is not in one row. */
            id: string | null;
            /** @description The field at fault in that row; null when the fault is the row itself. */
            field: string | null;
            /** @description The offending value as text; null when missing. */
            value: string | null;
        };
        /** @description The error answer for data that breaks a rule the plan needs (code data_error), with every fault listed. */
        DataErrorBody: components["schemas"]["Error"] & {
            /** @description The faults found. */
            details: {
                /** @description One item for each fault found in the data. */
                errors: components["schemas"]["DataErrorItem"][];
            };
        };
        /** @description The error answer for too many requests (rate_limited) or a limit of the demo reached (quota_exceeded). */
        TooManyBody: components["schemas"]["Error"] & {
            /** @description Which limit was reached. */
            details: {
                /** @description An integer for rate_limited; one QuotaLimitName for quota_exceeded. */
                limit: number | components["schemas"]["QuotaLimitName"];
                /** @description For rate_limited, the length of the window the limit counts in, in seconds. */
                windowSeconds?: number;
                /** @description For quota_exceeded, the limit's value: how many are allowed. With scope address, how many one address is allowed. */
                value?: number;
                /**
                 * @description For quota_exceeded of open_issues, daily_issues or daily_tasks, which every visitor shares: address when the visitor's address holds its share (a quarter of the limit) and the demo as a whole is not full. Absent when the whole limit is reached.
                 * @enum {string}
                 */
                scope?: "address";
            };
        };
        /**
         * @description details.limit of quota_exceeded. Never a setting's name.
         * @enum {string}
         */
        QuotaLimitName: "visitors" | "new_visitors" | "issues" | "open_issues" | "daily_issues" | "analyses" | "events" | "releases" | "daily_tasks" | "resets" | "storage";
        /**
         * @description base: the installation's own workspace, on the supplied data. scenario: a second prepared workspace, such as monday. visitor: one visitor's own copy on the public demo.
         * @enum {string}
         */
        WorkspaceKind: "base" | "scenario" | "visitor";
        /**
         * @description Which prepared day the workspace shows: friday, the supplied data on its planning date, or monday, a second prepared day that an install offers only when it lists it.
         * @enum {string}
         */
        ScenarioId: "friday" | "monday";
        /**
         * @description active: in use. expired: a visitor's workspace past its time. purged: an expired workspace whose rows were removed.
         * @enum {string}
         */
        WorkspaceState: "active" | "expired" | "purged";
        /**
         * @description ready: every ingredient is in stock for it and it can be packed. short: an ingredient ran out before its turn in the queue. no_lasting_stock: there is stock, but none lasts long enough for its ship date. released: already released for packing.
         * @enum {string}
         */
        OrderState: "ready" | "short" | "no_lasting_stock" | "released";
        /**
         * @description When the order is due against the planning date: overdue (before it), today (on it), next_7_days, or later.
         * @enum {string}
         */
        DueGroup: "overdue" | "today" | "next_7_days" | "later";
        /**
         * @description no_free_stock shows on screen as No free stock, with the reserved quantity beside it.
         * @enum {string}
         */
        BlockerCause: "no_free_stock" | "shelf_life" | "taken_by_earlier_orders";
        /**
         * @description picked, candidate, or a lot skip reason, the skip reasons in the engine's test order; taken_by_earlier_orders in order evidence only.
         * @enum {string}
         */
        LotStatus: "picked" | "candidate" | "expired" | "no_expiry" | "shelf_life_too_short" | "empty" | "fully_reserved" | "taken_by_earlier_orders";
        /**
         * @description covered: the lots in picks cover the whole quantity. not_enough: some stock may ship, but less than the quantity asked for. none_free: no lot may ship at all.
         * @enum {string}
         */
        LotResult: "covered" | "not_enough" | "none_free";
        /**
         * @description A tab of the board: due_now (overdue and today), next_7_days, later, or released.
         * @enum {string}
         */
        BoardTab: "due_now" | "next_7_days" | "later" | "released";
        /**
         * @description What the board suggests for the order next, such as release_today for a ready order due now or decide_shortage for an order waiting on a shortage decision.
         * @enum {string}
         */
        NextAction: "release_today" | "ready_not_due" | "decide_shortage" | "action_outstanding" | "wait_for_lasting_stock" | "packing_pending" | "packing_open" | "packing_started";
        /**
         * @description decision_required: the shortage waits for a choice. action_outstanding: a choice was made and its action is not finished. resolved: the ingredient is no longer short.
         * @enum {string}
         */
        EpisodeState: "decision_required" | "action_outstanding" | "resolved";
        /**
         * @description Where the decision stands: raising and analysing while Supply Chain Orchestrator prepares it, awaiting_decision when a choice can be made, deciding and decided after it, superseded when newer evidence replaced it, cancelled, or failed.
         * @enum {string}
         */
        DecisionIssueState: "raising" | "analysing" | "awaiting_decision" | "deciding" | "decided" | "superseded" | "cancelled" | "failed";
        /**
         * @description What failed, as the audit line of the failure names it: deadline, the analysis did not finish in time; raise, the issue could not be raised in the product; decision, the choice could not be sent to the decision task; reported, the product's analysis reported a fault; evidence, the evidence for the decision could not be put together; analysis_refused and analysis_unanswered, a new analysis asked for by a retry was refused, or not answered; worklist, the decision task was answered in the product's worklist. With worklist the page says "The task was answered in Supply Chain Orchestrator's worklist. Decisions are made here: try again to open a new one."; with any other cause, the sentence it has for a failed decision. A failure whose audit line names no cause reads null.
         * @enum {string}
         */
        FailureCause: "deadline" | "raise" | "decision" | "reported" | "evidence" | "analysis_refused" | "analysis_unanswered" | "worklist";
        /**
         * @description A choice on a shortage: ask_dock (ask the dock whether a shipment has arrived), chase_supplier (ask the supplier for a firm date) or hold_review (hold the blocked orders until the next day's review).
         * @enum {string}
         */
        OptionId: "ask_dock" | "chase_supplier" | "hold_review";
        /**
         * @description released: in force, its stock reserved. cancelled: cancelled before packing started; its stock is free again.
         * @enum {string}
         */
        ReleaseState: "released" | "cancelled";
        /**
         * @description failed: The packing task's create hand-off failed for good: it was not sent to Supply Chain Orchestrator. POST /releases/{releaseId}/packing/send sends it again; it then reads pending.
         * @enum {string}
         */
        PackingState: "pending" | "open" | "started" | "cancelled" | "failed";
        /**
         * @description What the slow work is: plan_refresh, analysis (of a shortage), decision (sending a choice), handoff (sending a packing task) or reset.
         * @enum {string}
         */
        OperationKind: "plan_refresh" | "analysis" | "decision" | "handoff" | "reset";
        /**
         * @description pending: not started. running: under way. succeeded or failed: finished; stop asking.
         * @enum {string}
         */
        OperationState: "pending" | "running" | "succeeded" | "failed";
        /**
         * @description Who writes a proposal: rules (Contrast's own rules) or live (a language model, checked against the same rules).
         * @enum {string}
         */
        AiMode: "rules" | "live";
        /**
         * @description The model's provider; stub is the test double, refused unless CONTRAST_TEST_MODE=1.
         * @enum {string}
         */
        AiProvider: "openai" | "anthropic" | "stub";
        /**
         * @description Why the rules wrote the proposal when a model was preferred, such as no_key (no model is set up) or timeout.
         * @enum {string}
         */
        FallbackReason: "no_key" | "switched_off" | "budget_spent" | "timeout" | "provider_error" | "output_refused" | "model_not_priced";
        /**
         * @description Who did it: visitor (a visitor of the demo), local (the person at a local install), system (Contrast itself) or product (Supply Chain Orchestrator).
         * @enum {string}
         */
        Actor: "visitor" | "local" | "system" | "product";
        /**
         * @description What happened, as one word, such as release_approved or decision_recorded.
         * @enum {string}
         */
        AuditType: "import_completed" | "workspace_created" | "workspace_reset" | "workspace_expired" | "settings_changed" | "plan_published" | "release_approved" | "release_cancelled" | "packing_started" | "handoff_delivered" | "handoff_failed" | "shortage_opened" | "shortage_resolved" | "decision_issue_raised" | "analysis_completed" | "decision_recorded" | "decision_superseded" | "receipt_recorded" | "exposure_opened" | "exposure_ended" | "ai_called" | "ai_fallback" | "late_work_refused" | "inspection_answered";
        /** @description Which workspace and which plan the answer was read from. Every answer about a workspace carries it. */
        Context: {
            /** @description The workspace the answer is about: base on a local install, a visitor's own on the demo. */
            workspaceId: string;
            /** @description What sort of workspace it is. */
            kind: components["schemas"]["WorkspaceKind"];
            /** @description The prepared day the workspace shows. */
            scenario: components["schemas"]["ScenarioId"];
            /** @description Whether the workspace is in use. */
            state: components["schemas"]["WorkspaceState"];
            /** @description How many times the workspace has been started: 1 at the first start, one more after each reset. The ids of plans, shortages, decisions and releases begin with it. */
            generation: number;
            /** @description A counter that goes up by one with each change to the workspace: a release, a decision, a receipt. */
            revision: number;
            /** @description The plan the answer was read from, written pl-<generation>-<planRevision>. */
            planId: string;
            /** @description The number of the plan within this generation: 1 for the first, one more each time the plan is made again. */
            planRevision: number;
            /** @description The day the plan treats as today. On the supplied data it is Friday 2026-12-11. */
            planningDate: components["schemas"]["Date"];
            /** @description A hash of the rules in force, such as the priority rule and the shelf life. It changes when a rule changes. */
            rulesHash: components["schemas"]["Hex64"];
            /**
             * @description The name of the supplied data set.
             * @constant
             */
            snapshotId: "crunchco-2026-12-11";
            /** @description True when this caller may only read the workspace: the shared base workspace on the public demo. */
            readOnly: boolean;
            /** @description When a visitor's workspace on the demo ends; null on a local install. */
            expiresAt: components["schemas"]["Instant"] | null;
        };
        /** @description Where this page of a list stands. */
        Page: {
            /** @description The most items one page holds, as asked for or the default. */
            limit: number;
            /** @description Send it back as the cursor parameter to get the next page; null on the last page. */
            nextCursor: string | null;
            /** @description How many items the whole list holds, over every page. */
            total: number;
        };
        /** @description A count of orders and of the baskets still to ship on them. */
        Counts: {
            /** @description How many orders. */
            orders: number;
            /** @description How many baskets those orders still have to ship. */
            baskets: number;
        };
        /** @description Orders and baskets, counted by the state of the order. */
        StateCounts: {
            /** @description Orders that can be packed. */
            ready: components["schemas"]["Counts"];
            /** @description Orders an ingredient ran out for. */
            short: components["schemas"]["Counts"];
            /** @description Orders whose ingredients are in stock, but not in lots that last long enough. */
            no_lasting_stock: components["schemas"]["Counts"];
            /** @description Orders already released for packing. */
            released: components["schemas"]["Counts"];
        };
        /** @description One due group with its orders and baskets, in total and by state. */
        DueGroupSummary: components["schemas"]["StateCounts"] & {
            /** @description The due group counted. */
            group: components["schemas"]["DueGroup"];
            /** @description The open orders of the group, released ones included. */
            orders: number;
            /** @description The baskets those orders still have to ship. */
            baskets: number;
        };
        /** @description The orders due now, overdue and today together, in total and by state. */
        DueNowSummary: components["schemas"]["StateCounts"] & {
            /** @description The open orders due now, released ones included. */
            orders: number;
            /** @description The baskets those orders still have to ship. */
            baskets: number;
            /** @description The order value of the short orders due now: each order's whole value, since an order is packed whole. Null when none is short. */
            shortOrderValue?: components["schemas"]["OrderValueSum"] | null;
        };
        /** @description The board's counts of the whole plan. */
        BoardSummary: {
            /** @description Every open order of the plan, released ones included. */
            openOrders: number;
            /** @description The baskets those orders still have to ship. */
            openBaskets: number;
            /** @description The open orders by state. */
            byState: components["schemas"]["StateCounts"];
            /** @description The open orders by due group, each by state: overdue, today, next_7_days, later. */
            dueGroups: components["schemas"]["DueGroupSummary"][];
            /** @description The orders that are overdue or due on the planning date, by state. */
            dueNow: components["schemas"]["DueNowSummary"];
            /** @description The ready orders due now: what releasing today's orders would release. */
            todaysRelease: components["schemas"]["Counts"];
            /** @description The ingredients with a shortage that is not resolved. */
            partsShort: components["schemas"]["PartId"][];
        };
        /** @description One ingredient that stops an order, with the numbers behind it. */
        Blocker: {
            /** @description The ingredient that stops the order. */
            partId: components["schemas"]["PartId"];
            /** @description The ingredient's name. */
            partName: string;
            /** @description The units of it the order needs. */
            needed: number;
            /** @description The units of it that could still be used when the order's turn came in the queue. */
            availableAtTurn: number;
            /** @description How many units the order is short by: needed less availableAtTurn. */
            shortfall: number;
            /** @description Why: no_free_stock (none in stock that is not reserved), shelf_life (stock that does not last long enough) or taken_by_earlier_orders (orders earlier in the queue took it). */
            cause: components["schemas"]["BlockerCause"];
        };
        /** @description Units taken from one lot. */
        Pick: {
            /** @description The ingredient picked. */
            partId: components["schemas"]["PartId"];
            /** @description The lot the units come from. */
            lotId: string;
            /** @description How many units come from this lot. */
            quantity: number;
            /** @description When the lot expires, as the warehouse wrote it. */
            expiry: components["schemas"]["SuppliedDateTime"];
            /**
             * @description supplied: a lot of the supplied data. receipt: a lot made by a receipt recorded in this workspace.
             * @enum {string}
             */
            lotKind: "supplied" | "receipt";
        };
        /** @description One lot of an ingredient, with how much of it is free and what the answer does with it. */
        LotView: {
            /** @description The lot's id. */
            lotId: string;
            /** @description The ingredient the lot holds. */
            partId: components["schemas"]["PartId"];
            /** @description Null exactly when status is no_expiry. */
            expiry: components["schemas"]["SuppliedDateTime"] | null;
            /** @description The units the lot holds. */
            quantity: number;
            /** @description The units of the lot not reserved by a release: quantity less the active reservations. */
            freeQuantity: number;
            /**
             * @description The engine also has hypothetical, for the engine's conditional effects; a route never returns it.
             * @enum {string}
             */
            lotKind: "supplied" | "receipt";
            /** @description True for a lot that comes from a simulated event of the scenario, not from a receipt recorded at the dock. */
            simulated: boolean;
            /** @description What the answer does with the lot: picked or candidate when it may ship, otherwise the reason it was passed over, such as expired, shelf_life_too_short, empty or fully_reserved. */
            status: components["schemas"]["LotStatus"];
            /** @description The units the answer takes from this lot; null when it takes none. */
            pickedQuantity: number | null;
        };
        /** @description One order as the board shows it. */
        BoardRow: {
            /** @description The order's place in the queue, 1 first. Stock is given out in this order. */
            position: number;
            /** @description The order's id in the supplied data. */
            orderId: components["schemas"]["Uuid"];
            /** @description The store's id. */
            customerId: string;
            /** @description The store's name. */
            customerName: string;
            /** @description The baskets the order still has to ship. */
            remainingBaskets: number;
            /** @description The day the order was placed. */
            placedDate: components["schemas"]["Date"];
            /** @description The day the order was promised to ship. */
            committedShipDate: components["schemas"]["Date"];
            /** @description When the order is due against the planning date. */
            dueGroup: components["schemas"]["DueGroup"];
            /** @description Whether the order can be packed, and if not, which kind of stop it has. */
            state: components["schemas"]["OrderState"];
            /** @description The first ingredient that stops the order; null for an order that is ready or released. */
            primaryBlocker: components["schemas"]["Blocker"] | null;
            /** @description How many ingredients stop the order. */
            blockerCount: number;
            /** @description What the board suggests for the order next. */
            nextAction: components["schemas"]["NextAction"];
            /** @description The release that holds the order; null until it is released. */
            releaseId: string | null;
            /** @description Where the release's packing task stands; null until the order is released. */
            packingState: components["schemas"]["PackingState"] | null;
            /** @description The date the order's ingredients must keep until: its ship date for planning plus the shelf life. */
            expiryBoundary: components["schemas"]["Date"];
        };
        /** @description The next lot of the workspace's example ingredient, as the plan stored it when it was published. */
        BoardNextLot: {
            /** @description The ingredient links.lotApiExample names. */
            partId: components["schemas"]["PartId"];
            /** @description The ingredient's name. */
            partName: string;
            /** @description The lot to ship from first: the one that may ship and expires soonest; null when no lot of the ingredient may ship. */
            lotId: string | null;
            /** @description When that lot expires; null exactly when lotId is null. */
            expiry: components["schemas"]["SuppliedDateTime"] | null;
        };
        /** @description Where the usable units of one short part run out in the queue, as the plan stored it. */
        RunOut: {
            /** @description The short ingredient. */
            partId: components["schemas"]["PartId"];
            /** @description The ingredient's name. */
            partName: string;
            /** @description The largest queue position among the plan's orders that holds a pick of the part; null when no order picks it. */
            position: number | null;
            /** @description The part's units that could be picked when the plan began. */
            usableUnits: number | null;
        };
        /** @description A share as two whole numbers, with the percentage in tenths. */
        Percent: {
            /** @description The count that meets the condition. */
            numerator: number;
            /** @description The count it is taken out of. */
            denominator: number;
            /** @description (2000 × numerator + denominator) ÷ (2 × denominator), integer division; null when the denominator is 0. */
            tenths: number | null;
        };
        /** @description One of the four figures above the board's table. */
        Figure: {
            /**
             * @description Which figure: supplier_on_time, stock_inside_window, orders_past_committed or humidity.
             * @enum {string}
             */
            id: "supplier_on_time" | "stock_inside_window" | "orders_past_committed" | "humidity";
            /** @description The tile title shown on screen. */
            label: string;
            /** @description For a share, the count that meets the condition; null for a figure that is not a share. On stock_inside_window, the units inside the window, equal to value. */
            numerator: number | null;
            /** @description For a share, the count it is taken out of; null for a figure that is not a share. On stock_inside_window, every unit on hand: the units in all of the lots the plan counts, expired ones included. */
            denominator: number | null;
            /** @description For a share, the percentage in tenths (947 means 94.7%); null when there is none. */
            tenths: number | null;
            /** @description The figure as one number in its unit, for a figure that is not a share; null otherwise. On stock_inside_window, the units inside the window, as numerator. */
            value: number | null;
            /**
             * @description What the figure counts: percent, units, orders or hours.
             * @enum {string}
             */
            unit: "percent" | "units" | "orders" | "hours";
            /**
             * @description The figure id plus _v1.
             * @enum {string}
             */
            formulaId: "supplier_on_time_v1" | "stock_inside_window_v1" | "orders_past_committed_v1" | "humidity_v1";
            /** @description How the figure is calculated, in words. */
            formula: string;
            /** @description When the figure was calculated. */
            calculatedAt: components["schemas"]["Instant"];
            /** @description The plan the figure was calculated from; null for a figure that does not come from a plan. */
            planId: string | null;
            /**
             * @description ours: calculated by Contrast. product: read from Supply Chain Orchestrator.
             * @enum {string}
             */
            source: "ours" | "product";
            /** @description A second share shown under the figure, with its label; null when the figure has none. */
            secondary: null | {
                /** @description The words shown beside the second share. */
                label: string;
                /** @description The count that meets the condition. */
                numerator: number;
                /** @description The count it is taken out of. */
                denominator: number;
                /** @description The percentage in tenths; null when the denominator is 0. */
                tenths: number | null;
            };
            /** @description The list Late deliveries by supplier on supplier_on_time; null on the other three figures, and null until the list is built. */
            bySupplier: null | components["schemas"]["SupplierLateList"];
            /** @description On stock_inside_window, the lots expiring from the planning date to lotsExpireBy, as the plan stored them; null on the other three figures, and null on a plan stored before the count was kept. */
            lots: number | null;
            /** @description On stock_inside_window, the last day inside the window (the day before the planning date plus the shelf life, or that day itself when the workspace's shelfLifeLastDay is too_soon), so the tile reads <lots> lots expire by <lotsExpireBy>; null where lots is null. */
            lotsExpireBy: components["schemas"]["Date"] | null;
        };
        /** @description The board: the plan's counts, one page of orders in queue order, and the four figures. */
        BoardResponse: {
            context: components["schemas"]["Context"];
            /** @description The counts of the whole plan, whatever the tab and the filters. */
            summary: components["schemas"]["BoardSummary"];
            /** @description How many orders each tab of the board holds. */
            tabs: {
                /** @description Orders overdue or due on the planning date that are not released. */
                due_now: number;
                /** @description Orders due in the 7 days after the planning date that are not released. */
                next_7_days: number;
                /** @description Orders due after those 7 days that are not released. */
                later: number;
                /** @description Orders already released. */
                released: number;
            };
            /** @description The orders of the tab asked for, in queue order, one page of them. */
            items: components["schemas"]["BoardRow"][];
            /** @description Where this page stands in the tab's list. */
            page: components["schemas"]["Page"];
            /** @description The four figures above the table. */
            figures: components["schemas"]["Figure"][];
            /** @description Always sent: one item per short part, in part id order, or null until the plan stores it. */
            runOut: components["schemas"]["RunOut"][] | null;
            /** @description The lot GET /lots/next names first for one unit of the workspace's example ingredient (links.lotApiExample) on the planning date, under the reading in force, as the plan stored it; lotId and expiry null where no lot of it may ship; null where the data does not hold that ingredient or the plan was stored before it was kept. */
            nextLot: components["schemas"]["BoardNextLot"] | null;
        };
        /** @description The order value of a set of orders: the sum of each order's whole value as the product's sales order holds it (orderValue and orderCurrency, from the data's OrderValue and ValueCurrency), each rounded to two places, worked out with the answer and never stored. An order is packed whole, so this is the value of the orders, not of the stock they lack. Where an order of the set has no value or no currency, or the currencies differ, complete is false and amount and currency are null, so no partial sum is shown; a value of 0 is a value. */
        OrderValueSum: {
            /** @description The orders summed. */
            orders: number;
            /** @description The sum, a decimal with two places, as a string so that no amount is rounded in transit. Null when complete is false. */
            amount: string | null;
            /** @description The orders' one currency, as the data writes it (USD in the contest's data). Null when complete is false. */
            currency: string | null;
            /** @description True when every order of the set has a value and all share one currency. */
            complete: boolean;
        };
        /** @description What a checked receipt of one shipment would change in the plan. It is given for every shipment on its way. When one answer holds more than 12 shipments, 12 are calculated (the overdue ones first, then by promised date, then by id); the others have computed false and their counts null, and the page says "not calculated: more than 12 shipments". On a shortage's answer, an effect still being calculated after a receipt has calculating true instead. */
        ConditionalEffect: {
            /** @description True when the effect was calculated; false when it was not, and the counts are then null. */
            computed: boolean;
            /** @description The orders that would become ready. */
            ordersGained: number | null;
            /** @description Of ordersGained, the orders due now: overdue or due on the planning date, as the board's Due now counts them. Null when the effect was not calculated. */
            gainedDueNow: number | null;
            /** @description The baskets on those orders. */
            basketsGained: number | null;
            /** @description The orders that are ready now and would become short: the plan gives stock out again in queue order, and an order earlier in the queue may take what a later one had. */
            ordersLost: number | null;
            /** @description The baskets on those orders. */
            basketsLost: number | null;
            /** @description ordersGained less ordersLost. */
            netOrders: number | null;
            /** @description basketsGained less basketsLost. */
            netBaskets: number | null;
            /**
             * @description What the effect assumes: the shipment is received in full, checked, with an expiry date that suits every order.
             * @constant
             */
            basis: "verified_receipt_with_expiry";
            /** @description What the orders the effect costs become short of, one entry per ingredient that blocks at least one of them, most orders first, then by part id; an order blocked by two ingredients counts under each. Null when the effect was not calculated. Given on the order, part and shortage answers. */
            lostByPart?: components["schemas"]["LostByPart"][] | null;
            /** @description The orders the effect costs, by queue position, each with the ingredients that block it once the shipment is received. Given on the shortage's answer only, for every shipment there, and null there when the effect was not calculated. The orders the effect gains are not listed here; a receipt's preview lists both. */
            lostOrders?: components["schemas"]["OrderList"] | null;
            /** @description Given on the order's answer only, for every shipment there: true when a verified receipt of the shipment would make this order ready, false when it would not, read from the effect calculated for it (its orders gained). Null when the effect was not calculated. */
            freesThisOrder?: boolean | null;
            /** @description Given on the shortage's answer, for every shipment there, and on its options' effects: the order value of the orders that would become ready, each order's whole value. Null when the effect was not calculated or makes no order ready. */
            gainedOrderValue?: components["schemas"]["OrderValueSum"] | null;
            /** @description Given where gainedOrderValue is: the order value of the ready orders that would become short, each order's whole value, since an order is packed whole; it is the value of those orders, not of the stock they lack. Null when the effect was not calculated or makes no ready order short. */
            lostOrderValue?: components["schemas"]["OrderValueSum"] | null;
            /** @description Given on the shortage's answer only, for every shipment there. True while the effect is not calculated yet because a receipt's effects are still being computed (computed false, the counts, lostByPart and lostOrders null); a read a moment later gives it. False when the effect is calculated, or not calculated for good (more than 12 shipments). */
            calculating?: boolean;
        };
        /** @description The orders an effect costs, counted by the ingredient that then stops them. */
        LostByPart: {
            /** @description The ingredient those orders become short of. */
            partId: components["schemas"]["PartId"];
            /** @description The ingredient's name; null when the data gives none. */
            partName: string | null;
            /** @description How many orders. */
            orders: number;
            /** @description The baskets on those orders. */
            baskets: number;
        };
        /** @description How one supplier's delivered shipments compare with the dates asked for and promised. */
        SupplierRecord: {
            /** @description The supplier's id. */
            supplierId: string;
            /** @description The supplier's name. */
            supplierName: string;
            /** @description The delivered shipments counted. */
            delivered: number;
            /** @description The share delivered on or before the date asked for. */
            onTimeRequested: components["schemas"]["Percent"];
            /** @description The share delivered on or before the date the supplier promised. */
            onTimeCommitted: components["schemas"]["Percent"];
            /** @description The first and the last day of the deliveries counted. */
            dateRange: components["schemas"]["Date"][];
            /**
             * @description How on time is judged: a delivery on the target day itself counts as on time.
             * @constant
             */
            rule: "same_day_on_time";
        };
        /**
         * @description The list Late deliveries by supplier: one row per supplier with at least one delivered
         *     shipment, ranked by lateCommitted as an exact fraction, most often late first, ties by supplierId ascending; then
         *     all, over every delivered shipment. allLateInTen is the N of "N in 10 late" on all.lateCommitted: (20 × late + delivered) ÷ (2 × delivered), integer division.
         */
        SupplierLateList: {
            /**
             * @description How the rows are ordered: by the share of deliveries later than promised, the most often late first.
             * @constant
             */
            ranking: "late_committed_share";
            /** @description The first and the last day of the deliveries counted. */
            dateRange: components["schemas"]["Date"][];
            /**
             * @description How late is judged: a delivery on the target day itself counts as on time.
             * @constant
             */
            rule: "same_day_on_time";
            /** @description One row for each supplier with a delivered shipment. */
            rows: components["schemas"]["SupplierLate"][];
            /** @description Every supplier together. */
            all: components["schemas"]["SupplierLate"];
            /** @description Of every ten deliveries, how many came later than promised, as a whole number. */
            allLateInTen: number;
            /** @description The shipments still on the way, all.inTransit again: the count the list's foot names (110 on the snapshot). */
            inTransit: number;
        };
        /** @description One row of SupplierLateList. Each late figure's numerator is delivered minus the on-time count (delivered on or before the target date), its denominator delivered. */
        SupplierLate: {
            /** @description Null only in all. */
            rank: number | null;
            /** @description Null only in all. */
            supplierId: string | null;
            /** @description The supplier's name; in all, the words for every supplier together. */
            supplierName: string;
            /** @description The delivered shipments counted. */
            delivered: number;
            /** @description The share delivered after the date the supplier promised. */
            lateCommitted: components["schemas"]["Percent"];
            /** @description The share delivered after the date asked for. */
            lateRequested: components["schemas"]["Percent"];
            /** @description Shipments still on the way from this supplier: status Shipped and not received in this workspace. In all, every one of them, a shipment with no supplier included. */
            inTransit: number;
            /** @description Of inTransit, the shipments past their promised date: the date part of the committed time of arrival before the workspace's planning date, never a clock, whatever overdueBasis says; a shipment with no promised date is not counted. Never more than inTransit, and 0 for a supplier with none. In all, every one of them, a shipment with no supplier or no delivered shipment included, so the rows may add up to less. The same rule as the report's view Contrast_Report.Suppliers (overdueShipments) on the base workspace (22 on the snapshot, 8 of them from Cocoa Ridge Chocolatiers). */
            overdueShipments: number;
        };
        /** @description One supplier's record behind its row of the list Late deliveries by supplier: the row, its delivered shipments and its overdue shipments still on the way. */
        SupplierDeliveries: {
            context: components["schemas"]["Context"];
            /** @description The supplier's row of the list, exactly as GET /board sends it. */
            supplier: components["schemas"]["SupplierLate"];
            /** @description Its shipments still on the way past the promised date, the longest overdue first, then by shipment id; as many as supplier.overdueShipments. */
            overdue: components["schemas"]["SupplierShipment"][];
            /** @description Its delivered shipments the row counts, newest delivery first, then by shipment id; at most 400. */
            deliveries: components["schemas"]["SupplierShipment"][];
            /** @description Every delivered shipment the row counts, listed or not: supplier.delivered again. */
            deliveriesTotal: number;
            /**
             * @description How late is judged: a delivery on the target day itself counts as on time.
             * @constant
             */
            rule: "same_day_on_time";
        };
        /** @description One supply shipment of a supplier's record, with the dates as dates. */
        SupplierShipment: {
            /** @description The shipment's id in the product's supply shipment records. */
            shipmentId: string;
            /** @description What the shipment carried, by ingredient id, the quantities of one ingredient added together. */
            lines: {
                /** @description The ingredient carried. */
                partId: string;
                /** @description The ingredient's name; null when the data gives none. */
                partName: string | null;
                /** @description How many units of it. */
                quantity: number;
            }[];
            /** @description The date we asked the supplier to deliver. */
            requested: components["schemas"]["Date"];
            /** @description The date the supplier promised to deliver. */
            committed: components["schemas"]["Date"];
            /** @description The date it was delivered; null while it is still on the way. */
            delivered: components["schemas"]["Date"] | null;
            /** @description Days delivered after the date asked for, 0 when on time; null while it is still on the way. */
            daysLateRequested: number | null;
            /** @description Days delivered after the promised date, 0 when on time; null while it is still on the way. */
            daysLateCommitted: number | null;
            /** @description Still on the way: days from the promised date to the planning date. Null once delivered. */
            daysOverdue: number | null;
        };
        /** @description One shipment that is on its way and has no receipt in this workspace. It is expected, not stock. */
        InboundView: {
            /** @description The shipment's id in the supplied data. */
            shipmentId: components["schemas"]["Uuid"];
            /** @description The supplier's id. */
            supplierId: string;
            /** @description The supplier's name. */
            supplierName: string;
            /**
             * @description The shipment's status in the data: Shipped, on its way.
             * @constant
             */
            status: "Shipped";
            /** @description When the supplier sent it. */
            shipDate: components["schemas"]["SuppliedDateTime"];
            /** @description When it is expected to arrive. */
            eta: components["schemas"]["SuppliedDateTime"];
            /** @description The arrival that was asked for. */
            requested: components["schemas"]["SuppliedDateTime"];
            /** @description The arrival the supplier promised. */
            committed: components["schemas"]["SuppliedDateTime"];
            /** @description What the shipment carries. */
            lines: {
                /** @description The ingredient carried. */
                partId: components["schemas"]["PartId"];
                /** @description How many units of it. */
                quantity: number;
                /** @description The purchase order the line belongs to, as the product's own shipment line holds it (SC_Data.SupplyShipmentLine, purchaseOrderId); null where the data names none. Not a sales order: orderId across this API is a store's order. */
                purchaseOrderId: string | null;
            }[];
            /** @description True when the promised arrival is before the planning date and nothing was received. */
            pastCommitted: boolean;
            /** @description True when the expected arrival is before the planning date and nothing was received. */
            pastEta: boolean;
            /** @description True when the shipment is overdue by the workspace's rule (rules.overdueBasis): past its promised date, or past its expected one. */
            overdue: boolean;
            /**
             * @description A reminder for whoever shows it: an expected shipment is not stock.
             * @constant
             */
            label: "expected_not_stock";
            /** @description What a checked receipt of this shipment would change. */
            whatItFrees: components["schemas"]["ConditionalEffect"];
            /** @description How this supplier has delivered so far. */
            supplierRecord: components["schemas"]["SupplierRecord"];
            /** @description The id of this fact in the evidence, which a proposal's reasons cite. */
            factId: string;
        };
        /** @description Why one order can or cannot be packed: its lines, each ingredient with its lots, the stops, and the shipments that could lift them. */
        OrderEvidence: {
            context: components["schemas"]["Context"];
            /** @description The order as the board shows it, with a few more of its own facts. */
            order: components["schemas"]["BoardRow"] & {
                /**
                 * @description The order's status in Supply Chain Orchestrator: Open, or PartialShip when part of it has shipped.
                 * @enum {string}
                 */
                status: "Open" | "PartialShip";
                /** @description The ship date the store asked for. */
                requestedShipDate: components["schemas"]["Date"];
                /** @description The ship date the plan uses: the committed date, or the planning date when the committed date has passed. */
                shipDateForPlanning: components["schemas"]["Date"];
                /** @description The date the order's ingredients must keep until: the ship date for planning plus the shelf life. */
                boundary: components["schemas"]["Date"];
                /** @description The order's value as the data writes it; null when the data gives none. */
                value: string | null;
                /** @description The id of this fact in the evidence. */
                factId: string;
            };
            /** @description The order's lines, one per kind of basket. */
            lines: {
                /** @description The line's id in the supplied data. */
                lineId: string;
                /** @description The line's number on the order. */
                lineNumber: number;
                /** @description The basket ordered. */
                basketId: string;
                /** @description The basket's name. */
                basketName: string;
                /** @description The baskets ordered on the line. */
                ordered: number;
                /** @description The baskets already shipped. */
                shipped: number;
                /** @description The baskets still to ship: ordered less shipped. */
                remaining: number;
                /** @description The id of this fact in the evidence. */
                factId: string;
            }[];
            /** @description Each ingredient the order's remaining baskets need, with what the plan found for it. */
            parts: {
                /** @description The ingredient. */
                partId: components["schemas"]["PartId"];
                /** @description The ingredient's name. */
                partName: string;
                /** @description The units of it the order needs. */
                needed: number;
                /** @description The units of it that could still be used when the order's turn came. */
                availableAtTurn: number;
                /**
                 * @description picked: the plan found the units. short: it did not. not_attempted: the plan stopped looking, because an order is packed whole or not at all.
                 * @enum {string}
                 */
                result: "picked" | "short" | "not_attempted";
                /** @description The stop this ingredient causes; null when it causes none. */
                blocker: components["schemas"]["Blocker"] | null;
                /** @description The ingredient's lots, with what the plan did with each for this order. */
                lots: components["schemas"]["LotView"][];
                /** @description The id of this fact in the evidence. */
                factId: string;
                /** @description The usable units of the part free at the start of the plan. Null for a released order. */
                eligibleFreeAtStart?: number | null;
                /** @description Of those, the units the orders before it in the queue took. Null for a released order. */
                takenByEarlierOrders?: number | null;
                /** @description The queue position where the part's usable stock runs out, as the plan stored it; null for a part that is not short or that no order picks. */
                runOutPosition?: number | null;
            }[];
            /** @description The units the plan takes for this order, lot by lot; empty when the order cannot be packed. */
            picks: components["schemas"]["Pick"][];
            /** @description Every ingredient that stops the order; empty when none does. */
            blockers: components["schemas"]["Blocker"][];
            /** @description The shipments on their way that carry an ingredient that stops the order. */
            inbound: components["schemas"]["InboundView"][];
            /** @description The open shortages of the ingredients that stop the order. */
            shortages: {
                /** @description The shortage's id, for GET /shortages/{episodeId}. */
                episodeId: string;
                /** @description The short ingredient. */
                partId: components["schemas"]["PartId"];
                /** @description Where the shortage stands. */
                state: components["schemas"]["EpisodeState"];
            }[];
            /** @description The rules the plan was made with. */
            rulesInForce: {
                /**
                 * @description How the queue is ordered: committed_placed_id is by committed ship date, then the day placed, then the order id; requested_placed_id starts from the requested ship date.
                 * @enum {string}
                 */
                priorityRule: "committed_placed_id" | "requested_placed_id";
                /** @description How many days an ingredient must still keep after the ship date. */
                shelfLifeDays: number;
                /**
                 * @description When a shipment counts as overdue: past its promised date (past_committed) or past its expected one (past_eta).
                 * @enum {string}
                 */
                overdueBasis: "past_committed" | "past_eta";
                /** @description The day the plan treats as today. */
                planningDate: components["schemas"]["Date"];
                /**
                 * @description The workspace's reading of the shelf life's last day, as GET /workspace gives it in rules.shelfLifeLastDay. Its rule fact, rule:shelfLifeLastDay, is in factIds only when it is too_soon.
                 * @enum {string}
                 */
                shelfLifeLastDay: "counts" | "too_soon";
                /** @description The ids of the rules' facts in the evidence. */
                factIds: string[];
            };
            /**
             * @description Always true: an order is packed whole or not at all, so one short ingredient stops it.
             * @constant
             */
            allOrNothing: true;
        };
        /** @description A count of orders by due group. */
        GroupCounts: {
            /** @description Orders promised before the planning date. */
            overdue: number;
            /** @description Orders promised on the planning date. */
            today: number;
            /** @description Orders promised in the 7 days after it. */
            next_7_days: number;
            /** @description Orders promised after those 7 days. */
            later: number;
            /** @description All four together. */
            total: number;
        };
        /** @description One ingredient: its stock lot by lot, what the open orders need of it, the orders it stops and the shipments on their way. */
        PartEvidence: {
            context: components["schemas"]["Context"];
            /** @description The ingredient. */
            part: {
                /** @description The ingredient's id. */
                partId: components["schemas"]["PartId"];
                /** @description The ingredient's name. */
                name: string;
            };
            /** @description The ingredient's stock on the planning date, in units. */
            stock: {
                /** @description The units in all of the ingredient's lots. */
                onHand: number;
                /** @description Of those, the units in lots that have expired. */
                expired: number;
                /** @description Of those, the units in lots that are in date but expire inside the shelf-life window, so they may not ship. */
                insideWindow: number;
                /** @description Of those, the units in lots that last long enough to ship. */
                eligible: number;
                /** @description How many lots the ingredient has. */
                lots: number;
            };
            /** @description The ingredient's lots, the soonest to expire first. */
            lots: components["schemas"]["LotView"][];
            /** @description What the open orders need of the ingredient, in units. */
            demand: {
                /** @description The units every open order needs. */
                allOpen: number;
                /** @description Of those, the units the orders due now need. */
                committedOnOrBeforePlanningDate: number;
            };
            /** @description The orders this ingredient stops, by due group and by cause. */
            blockedOrders: {
                /** @description Orders stopped because the ingredient ran out. */
                shortageCause: components["schemas"]["GroupCounts"];
                /** @description Orders stopped because no stock of it lasts long enough. */
                shelfLife: components["schemas"]["GroupCounts"];
            };
            /** @description The shipments on their way that carry the ingredient. */
            inbound: components["schemas"]["InboundView"][];
            /** @description The ingredient's open shortage; null when it has none. */
            episode: null | {
                /** @description The shortage's id, for GET /shortages/{episodeId}. */
                episodeId: string;
                /** @description Where the shortage stands. */
                state: components["schemas"]["EpisodeState"];
            };
        };
        /** @description Which lot of an ingredient to ship next: the lot in stock that expires soonest and still lasts long enough. */
        NextLotResponse: {
            context: components["schemas"]["Context"];
            /** @description The ingredient asked about. */
            partId: components["schemas"]["PartId"];
            /** @description The ingredient's name. */
            partName: string;
            /** @description The units asked for. */
            quantity: number;
            /** @description The ship date asked for; the planning date when none was given. */
            shipDate: components["schemas"]["Date"];
            /** @description The ship date the answer uses: shipDate, or the planning date when shipDate is before it. */
            shipDateForPlanning: components["schemas"]["Date"];
            /** @description True when shipDate was before the planning date and the planning date was used instead. */
            shipDateRaised: boolean;
            /** @description The date a lot must keep until to ship: the ship date for planning plus shelfLifeDays. A lot that expires on or after it may ship. */
            boundary: components["schemas"]["Date"];
            /** @description How many days an ingredient must still keep after the ship date. */
            shelfLifeDays: number;
            /** @description The reading of the shelf life's last day this answer follows, the workspace's: counts lets a lot that expires on the boundary day ship, too_soon does not. */
            shelfLifeLastDay: components["schemas"]["LastDayReading"];
            /** @description Whether the quantity can be shipped from the lots that may ship. */
            result: components["schemas"]["LotResult"];
            /** @description The lot to ship from first: the one that may ship and expires soonest. It is named even when result is not_enough, since it is still the first lot to use. Null only when no lot may ship. */
            lot: components["schemas"]["LotView"] | null;
            /** @description The lots that together cover the quantity, the soonest to expire first, with the units from each. Empty unless result is covered. */
            picks: components["schemas"]["Pick"][];
            /** @description The units that may ship now, over every lot that lasts long enough, less what releases have reserved. */
            freeEligibleUnits: number;
            /** @description How many units are missing: the quantity less freeEligibleUnits, 0 when it is covered. */
            shortfall: number;
            /** @description Every lot that may ship, the soonest to expire first. */
            candidates: components["schemas"]["LotView"][];
            /** @description Every lot passed over, each with the reason in its status. */
            skipped: components["schemas"]["LotView"][];
            /** @description What the other reading of the shelf life's last day takes for the same request, from the same free quantities. Null when both readings give the same result, first lot, picks and free units, as for every request whose lots that may ship hold none that expires on the boundary day. */
            otherReading: components["schemas"]["OtherReadingLots"] | null;
        };
        /** @description Which orders to release: either the selection due_now or a list of order ids, never both. */
        PreviewRequest: {
            /**
             * @description due_now: every order that is overdue or due on the planning date and not released.
             * @constant
             */
            selection: "due_now";
        } | {
            /** @description The orders to release, by id. */
            orderIds: components["schemas"]["Uuid"][];
        };
        /** @description What a release takes of one ingredient. */
        PartTotal: {
            /** @description The ingredient. */
            partId: components["schemas"]["PartId"];
            /** @description The ingredient's name. */
            partName: string;
            /** @description The units of it the release takes. */
            units: number;
            /** @description How many lots they come from. */
            lots: number;
            /** @description How many of the release's orders need it. */
            orders: number;
        };
        /** @description The size of a release. */
        Totals: {
            /** @description The orders released. */
            orders: number;
            /** @description The baskets on them. */
            baskets: number;
            /** @description The units of every ingredient taken. */
            units: number;
            /** @description How many lots they come from. */
            lots: number;
        };
        /** @description One order of a release, with what to pick for it. */
        ManifestOrder: {
            /** @description The order's place in the queue. */
            position: number;
            /** @description The order's id. */
            orderId: components["schemas"]["Uuid"];
            /** @description The store's name. */
            customerName: string;
            /** @description The baskets to pack. */
            baskets: number;
            /** @description The units of every ingredient to pick. */
            units: number;
            /** @description How many lots they come from. */
            lots: number;
            /** @description What to pick, lot by lot. */
            picks: components["schemas"]["Pick"][];
            /** @description The baskets to pack: one line per basket kind of the order, in the order of its first order line of that kind, with what the order's lines of that kind still hold to pack when the answer is given (ordered less shipped). Every answer that carries the orders of a manifest gives it. On a preview the quantities add up to baskets. A release read later reads them again from the order's own lines, while baskets stays what the approval counted: a shipment posted for the order since the approval lowers them, and an order shipped in full has no line. The stored manifest does not hold them. */
            lines: components["schemas"]["ManifestLine"][];
        };
        /** @description One kind of basket to pack for an order. */
        ManifestLine: {
            /** @description The basket. */
            basketId: string;
            /** @description The product's name for the basket; its id when the product names none. */
            basketName: string;
            /** @description How many of it to pack. */
            quantity: number;
        };
        /** @description What a release would hold. Nothing is reserved yet. */
        PreviewResponse: {
            context: components["schemas"]["Context"];
            /** @description Send it to POST /releases to release exactly this preview's orders. */
            previewToken: string;
            /** @description When the preview stops being valid; after it, preview again. */
            expiresAt: components["schemas"]["Instant"];
            /** @description A hash of what the release would hold. The release makes the plan again and refuses when the hash no longer matches. */
            releaseDigest: components["schemas"]["Hex64"];
            /** @description The size of the release. */
            totals: components["schemas"]["Totals"];
            /** @description What the release takes of each ingredient. */
            perPart: components["schemas"]["PartTotal"][];
            /** @description The orders the release would hold, with what to pick for each. */
            orders: components["schemas"]["ManifestOrder"][];
            /** @description The orders of the selection that are left out because they are not ready. */
            excluded: {
                /** @description The order's place in the queue. */
                position: number;
                /** @description The order's id. */
                orderId: components["schemas"]["Uuid"];
                /** @description The store's name. */
                customerName: string;
                /** @description Why it is left out: short, or stock expires too soon. */
                state: components["schemas"]["OrderState"];
                /** @description The first ingredient that stops it. */
                primaryBlocker: components["schemas"]["Blocker"] | null;
            }[];
        };
        /** @description The preview to release. */
        ReleaseRequest: {
            /** @description The previewToken of a POST /releases/preview answer that has not expired. */
            previewToken: string;
        };
        /** @description Why the release is cancelled. The body may be left out. */
        CancelRequest: {
            /** @description A note for the record. */
            reason?: string;
        };
        /** @description The packing task of a release. */
        PackingTask: {
            /** @description Contrast's id of the packing task. */
            packingTaskId: string;
            /** @description Where the task stands: pending until Supply Chain Orchestrator holds it, open, started, cancelled, or failed when it could not be sent. */
            state: components["schemas"]["PackingState"];
            /** @description The task's id in Supply Chain Orchestrator's worklist; null until the product holds it. */
            workflowTaskId: string | null;
            /** @description The task's subject in the product's worklist. */
            subject: string;
            /**
             * @description The installation's packing route (CONTRAST_PACKING_ROUTE). workflow sends the packing task to Supply Chain Orchestrator's worklist; table keeps the packing list in Contrast with no product task, so only there is the list "kept by Contrast". On the workflow route an open packing task may still lack workflowTaskId for up to a minute while the worklist shows its task. Sent in every packingTask this build answers.
             * @enum {string}
             */
            route?: "workflow" | "table";
            /** @description The product's own task, once the product has confirmed it holds a task of workflowTaskId with this packing task's subject. Null while the task is being made (workflowTaskId null), on CONTRAST_PACKING_ROUTE=table, and when the product holds no such task. Sent in every packingTask this build answers. */
            workflowTask?: null | {
                /** @description The id of the product's task, the same as workflowTaskId. */
                taskId: string;
                /** @description The task's status as the product's worklist shows it, such as Unassigned, Assigned or Completed. */
                state: string;
                /** @description The workflow role that holds the task: ContrastPacking. */
                role: string;
                /** @description The release the packing task belongs to. */
                releaseId: string;
            };
        };
        /** @description One release: the orders released for packing, with the stock reserved for them. */
        Release: {
            /** @description The release's id, written rel-<generation>-<number>. */
            releaseId: string;
            /** @description released, or cancelled. */
            state: components["schemas"]["ReleaseState"];
            /** @description When it was made. */
            approvedAt: components["schemas"]["Instant"];
            /** @description Who made it. */
            approvedBy: components["schemas"]["Actor"];
            /** @description The planning date it was made on. */
            planningDate: components["schemas"]["Date"];
            /** @description The rules in force when it was made. */
            rulesHash: components["schemas"]["Hex64"];
            /** @description The hash of what it holds, as its preview gave it. */
            releaseDigest: components["schemas"]["Hex64"];
            /** @description The plan it was made on. */
            planId: string;
            /** @description The size of the release. */
            totals: components["schemas"]["Totals"];
            /** @description What the release takes of each ingredient. */
            perPart: components["schemas"]["PartTotal"][];
            /** @description The manifest. Left out in list items. */
            orders?: components["schemas"]["ManifestOrder"][];
            /** @description The release's packing task. */
            packingTask: components["schemas"]["PackingTask"];
            /** @description When packing started: always present, on every route that answers a release; null until packing starts. */
            packingStartedAt: components["schemas"]["Instant"] | null;
            /** @description When it was cancelled; null while it is in force. */
            cancelledAt: components["schemas"]["Instant"] | null;
            /** @description The correlation id of the request that made it. */
            correlationId: string;
        };
        /** @description One release, with the workspace it belongs to. */
        ReleaseEnvelope: {
            context: components["schemas"]["Context"];
            /** @description The release. */
            release: components["schemas"]["Release"];
        };
        /** @description One scan of a packing list. */
        PickScan: {
            /** @description The lot as the packing list prints it (its first 8 characters), the whole lot id, or releaseId, partId and lotId separated by spaces. */
            code: string;
            /**
             * @description page for the packing list's own scan bar; api, the default, for any other caller, such as a handheld scanner.
             * @enum {string}
             */
            source?: "page" | "api";
        };
        /** @description One line of a packing list scanned as picked, or a pick undone since. */
        PickRecord: {
            /** @description The pick's id, for its undo. */
            pickId: string;
            /** @description The order the line is for. */
            orderId: components["schemas"]["Uuid"];
            /** @description The order's place in the queue. */
            position: number | null;
            /** @description The store's name. */
            customerName: string | null;
            /** @description The lot the line takes from. */
            lotId: string;
            /** @description The ingredient. */
            partId: components["schemas"]["PartId"];
            /** @description The ingredient's name. */
            partName: string;
            /** @description The units of the line, as the release reserved them. */
            quantity: number;
            /**
             * @description picked, or undone once its undo was recorded.
             * @enum {string}
             */
            state: "picked" | "undone";
            /**
             * @description Where the scan came from.
             * @enum {string}
             */
            source: "page" | "api";
            /** @description When the line was last picked. */
            pickedAt: components["schemas"]["Instant"];
            /** @description When the pick was undone; null while it stands. */
            undoneAt: components["schemas"]["Instant"] | null;
        };
        /** @description How many lines are picked. */
        PickCount: {
            /** @description The lines: one per lot of each order. */
            lines: number;
            /** @description How many of them are picked now. */
            picked: number;
        };
        /** @description How many lines of one order are picked. */
        PickOrderCount: {
            /** @description The order. */
            orderId: components["schemas"]["Uuid"];
            /** @description The order's place in the queue. */
            position: number;
            /** @description The order's lines: one per lot. */
            lines: number;
            /** @description How many of them are picked now. */
            picked: number;
        };
        /** @description A lot a refused scan names. */
        PickLot: {
            /** @description The lot's whole id. */
            lotId: string;
            /** @description The ingredient the lot holds. */
            partId: components["schemas"]["PartId"];
            /** @description The ingredient's name. */
            partName: string;
            /** @description The day the lot expires; null where it was not read. */
            expiry: components["schemas"]["Date"] | null;
            /** @description What the next-lot rule does with the lot, as GET /parts/{partId}/next-lot gives it, such as candidate, expired or shelf_life_too_short; null where it was not asked. */
            status: string | null;
        };
        /** @description The answer to one scan or one undo. */
        PickAnswer: {
            context: components["schemas"]["Context"];
            /**
             * @description picked or undone when the scan or undo was recorded; refused when nothing was recorded.
             * @enum {string}
             */
            result: "picked" | "undone" | "refused";
            /**
             * @description Why nothing was recorded; null when something was.
             * @enum {string|null}
             */
            reason: "unknown_code" | "ambiguous_code" | "another_release" | "already_picked" | "may_not_ship" | "earlier_lot_first" | "not_in_release" | "part_not_in_release" | "not_picked" | null;
            /** @description The outcome in one or two sentences. */
            message: string;
            /** @description The pick recorded or undone, or the one refused as undone already; null for a refused scan. */
            pick: components["schemas"]["PickRecord"] | null;
            /** @description The pick's order and how many of its lines are picked; null with no pick. */
            order: components["schemas"]["PickOrderCount"] | null;
            /** @description How many of the release's lines are picked. */
            release: components["schemas"]["PickCount"];
            /** @description The lot a refused scan names; null for a code that names none and when something was recorded. */
            lot: components["schemas"]["PickLot"] | null;
            /** @description With earlier_lot_first: the release's lot of the same ingredient to pick first. Otherwise null. */
            useLot: components["schemas"]["PickLot"] | null;
            /** @description With may_not_ship and earlier_lot_first: the shelf-life rule the lot was read under. Otherwise null. */
            rule: {
                /** @description The ship date the lot is read for: the planning date. */
                shipDate: components["schemas"]["Date"];
                /** @description The date a lot must keep until to ship. */
                boundary: components["schemas"]["Date"];
                /** @description How many days an ingredient must still keep after the ship date. */
                shelfLifeDays: number;
                /** @description The reading of the shelf life's last day in force. */
                shelfLifeLastDay: components["schemas"]["LastDayReading"];
            } | null;
            /** @description The session of the product's message trace that carried this scan or undo. */
            trace: components["schemas"]["PickTrace"];
        };
        /** @description Where one scan or undo is found in Supply Chain Orchestrator's production. */
        PickTrace: {
            /** @description The session of the message trace: the request from Contrast.BS.PickScanner to Contrast.BO.PickRecorder and its response. */
            sessionId: number;
            /** @description The product's visual trace of that session on a local install (its Management Portal sign-in comes first), such as /csp/sc/EnsPortal.VisualTrace.zen?SESSIONID=295&$NAMESPACE=SC; null on the demo, where a visitor has no sign-in. */
            href: string | null;
        };
        /** @description A lot a scan of the list refuses, to try a refusal without a scanner. */
        PickTry: {
            /** @description The code a scanner sends for the lot: releaseId, partId and lotId separated by spaces. */
            code: string;
            /** @description The lot's whole id. */
            lotId: string;
            /** @description The ingredient the lot holds. */
            partId: components["schemas"]["PartId"];
            /** @description The ingredient's name. */
            partName: string;
            /** @description The day the lot expires. */
            expiry: components["schemas"]["Date"] | null;
            /**
             * @description The reason its scan is refused with.
             * @enum {string}
             */
            reason: "earlier_lot_first" | "may_not_ship";
        };
        /** @description The picks of one release. */
        Picks: {
            context: components["schemas"]["Context"];
            /** @description The release. */
            releaseId: string;
            /** @description The release's lines: one per lot of each order. */
            lines: number;
            /** @description How many of them are picked now. */
            picked: number;
            /** @description Each order of the release in queue order, with how many of its lines are picked. */
            orders: components["schemas"]["PickOrderCount"][];
            /** @description Every pick of the release, undone ones too, in the order they were first made. */
            picks: components["schemas"]["PickRecord"][];
            /** @description At most two lots outside the release whose scan is refused: a later lot first, then one that may not ship, each where one is found. */
            tryRefused: components["schemas"]["PickTry"][];
        };
        /** @description The release just made. */
        ReleaseCreated: {
            context: components["schemas"]["Context"];
            /** @description The release. */
            release: components["schemas"]["Release"];
            /** @description The work that sends the packing task to Supply Chain Orchestrator; poll it to see the task arrive. */
            handoffOperation: components["schemas"]["Operation"];
        };
        /** @description One page of the workspace's releases. */
        ReleaseList: {
            context: components["schemas"]["Context"];
            /** @description The releases, newest first, without their orders. */
            items: components["schemas"]["Release"][];
            /** @description Where this page stands in the list. */
            page: components["schemas"]["Page"];
        };
        /** @description One choice on a shortage. */
        Option: {
            /** @description The choice's id, which POST /shortages/{episodeId}/decide takes. */
            optionId: components["schemas"]["OptionId"];
            /**
             * @description The choice's letter in Supply Chain Orchestrator's task: A, B or C.
             * @enum {string}
             */
            letter: "A" | "B" | "C";
            /** @description True when the choice can be made now. */
            legal: boolean;
            /** @description What the choice means, in one sentence. */
            sentence: string;
            /** @description The shipment the choice is about; null for hold_review, and in the list of shortages also for a legal chase_supplier until the proposal is recorded. */
            shipmentId: components["schemas"]["Uuid"] | null;
            /** @description The facts of the evidence the choice rests on. */
            factIds: string[];
            /** @description What a verified receipt of the shipment the option names would change: that shipment's whatItFrees in the same answer's evidence, without lostOrders. Given on the shortage's own answer (GET /shortages/{episodeId}) for an option that names a shipment; null for an option that names none, and on every other answer, which reads no evidence. The rules' order of the options does not depend on it. */
            effect: components["schemas"]["ConditionalEffect"] | null;
        };
        /** @description One reason of a proposal, with the facts it cites. */
        ProposalLine: {
            /** @description One reason, as a sentence. */
            text: string;
            /** @description The facts of the evidence the reason cites. */
            factIds: string[];
        };
        /** @description Which choice is proposed for a shortage, and why. */
        Proposal: {
            /**
             * @description Who wrote it: model, or rules.
             * @enum {string}
             */
            source: "model" | "rules";
            /** @description The mode in force when it was written. */
            aiMode: components["schemas"]["AiMode"];
            /** @description Why the rules wrote it when a model was preferred; null otherwise. */
            fallbackReason: components["schemas"]["FallbackReason"] | null;
            /** @description The legal choices, the proposed one first. */
            ranking: components["schemas"]["OptionId"][];
            /** @description The facts of the evidence the proposal cites. */
            factIds: string[];
            /** @description The ids of the prepared sentences the reasons are made from. */
            sentenceIds: string[];
            /** @description The ids of the prepared questions the proposal raises; often none. */
            questionIds: string[];
            /** @description The reasons, as sentences to show. */
            rendered: string[];
            /** @description Each reason of rendered, in the same order, with the evidence facts it cites. Always present. */
            lines: components["schemas"]["ProposalLine"][];
            /** @description The id of the record kept of the model's call; null when no model was asked. */
            aiRecordId: string | null;
            /** @description The revision of the evidence the proposal was written on. */
            evidenceRevision: number;
            /** @description The provider that made the proposal (source model) or was asked for it and failed; null in Rules mode (no_key, switched_off, budget_spent or model_not_priced, found before asking). */
            provider: components["schemas"]["AiProvider"] | null;
            /** @description The model, as the price table spells it, under the same rule as provider. A proposal of source model is shown as "Model: <provider> <model>". */
            model: string | null;
        };
        /** @description The decision on a shortage, as Contrast and Supply Chain Orchestrator hold it. */
        DecisionIssue: {
            /** @description The decision's id, written di-<generation>-<part>-<number>-r<revision>. The decide call takes it. */
            decisionIssueId: string;
            /** @description The revision of the evidence the decision was raised on. The decide call must send the same number. */
            evidenceRevision: number;
            /** @description Where the decision stands; a choice can be made in awaiting_decision. */
            state: components["schemas"]["DecisionIssueState"];
            /**
             * @description In base chosen per row: a part's first decision issue on an installation is kpi with CONTRAST_ISSUE_ROUTE=kpi, every later one api. Scenario and visitor workspaces: always api.
             * @enum {string}
             */
            route: "kpi" | "api";
            /** @description The issue's id in the product: on route api the id Contrast gives the issue when it raises it, from the raise on; on route kpi the KPI issue's id once linked. Whether the product holds the issue is productSteps.raise (its issueUid is given only then). */
            productIssueUid: string | null;
            /** @description The decision task's id in the product's worklist; null until the product has made it. */
            workflowTaskId: string | null;
            /** @description The three choices, each with whether it can be made now. */
            options: components["schemas"]["Option"][];
            /** @description The choice made; null until one is. */
            chosen: null | {
                /** @description The choice. */
                optionId: components["schemas"]["OptionId"];
                /** @description The note sent with it. */
                comment: string;
                /** @description When it was made. */
                decidedAt: components["schemas"]["Instant"];
            };
            /** @description True for an issue the profile simulates (CONTRAST_VISITOR_ISSUES=simulated, a visitor's issue): it was never sent to the product, and productIssueUid and workflowTaskId are null. */
            simulated: boolean;
            /** @description How far the decision has come in Supply Chain Orchestrator. */
            productSteps: components["schemas"]["ProductSteps"];
            /** @description Why the decision failed, as the failure's audit line names it; null unless state is failed. */
            failureCause: components["schemas"]["FailureCause"] | null;
        };
        /**
         * @description done; in_progress for the step the issue stands at while it moves (for the task: waiting for the planner's choice); waiting for a later step while it moves; failed for the step it stood at when it failed; not_reached for a step an issue that ended (failed, superseded, cancelled) did not reach.
         * @enum {string}
         */
        ProductStepState: "waiting" | "in_progress" | "done" | "failed" | "not_reached";
        /** @description The decision issue's three steps in Supply Chain Orchestrator, read from Contrast's stored rows; a read never calls the product. */
        ProductSteps: {
            /** @description Step 1: the issue is raised in the product. */
            raise: {
                /** @description How far the step is. */
                state: components["schemas"]["ProductStepState"];
                /** @description When the product is first known to have held the issue: the earlier of its analysis process bringing the issue to Contrast and, on route api, the create call's hand-off delivered. A simulated issue: when it was made. Null until done. */
                at: components["schemas"]["Instant"] | null;
                /** @description The product's issue id once it holds the issue; null before, and for a simulated issue. */
                issueUid: string | null;
                /** @description The Business KPI that raises the issue on route kpi (ContrastDecisionRequired); null on route api and for a simulated issue. */
                kpiName: string | null;
            };
            /** @description Step 2: the product runs its analysis of the issue. */
            analyse: {
                /** @description How far the step is. */
                state: components["schemas"]["ProductStepState"];
                /** @description When the analysis completed, as audited; null until then (and null for a done step whose end was not audited). */
                at: components["schemas"]["Instant"] | null;
                /** @description The product's analysis process (Contrast.BP.ShortageAnalysis) once it has called Contrast; null before, and for a simulated issue. */
                processName: string | null;
            };
            /** @description Step 3: the decision task waits in the product's worklist and is answered. */
            task: {
                /** @description How far the step is. */
                state: components["schemas"]["ProductStepState"];
                /** @description When the choice was made; null until then. */
                at: components["schemas"]["Instant"] | null;
                /** @description The decision task's id in the product's worklist once the product gave it; null for a simulated issue. */
                workflowTaskId: string | null;
            };
        };
        /** @description One shortage: an ingredient that stops orders, from the plan that found it short to the plan that finds it no longer short. */
        Shortage: {
            /** @description The shortage's id, written se-<generation>-<part>-<number>. */
            episodeId: string;
            /** @description The short ingredient. */
            partId: components["schemas"]["PartId"];
            /** @description The ingredient's name. */
            partName: string;
            /** @description Where the shortage stands. */
            state: components["schemas"]["EpisodeState"];
            /** @description True while the shortage waits for a choice. */
            decisionRequired: boolean;
            /** @description When the plan first found the ingredient short. */
            openedAt: components["schemas"]["Instant"];
            /** @description When a plan found it no longer short; null until then. */
            resolvedAt: components["schemas"]["Instant"] | null;
            /** @description A counter of the evidence, one more each time it changes, as after a receipt. */
            evidenceRevision: number;
            /** @description The size of the shortage. */
            figures: {
                /** @description The orders the ingredient stops, by due group. */
                blockedOrders: components["schemas"]["GroupCounts"];
                /** @description How many units are missing over those orders. */
                unitsShort: number;
            };
            /** @description The decision for the current evidence; null until one is raised. */
            decisionIssue: components["schemas"]["DecisionIssue"] | null;
            /** @description The choice in force whose action is not finished; null when there is none. */
            actionOutstanding: null | {
                /** @description The choice. */
                optionId: components["schemas"]["OptionId"];
                /** @description When it was made. */
                decidedAt: components["schemas"]["Instant"];
                /** @description What is to be done, in one sentence. */
                sentence: string;
            };
            /**
             * @description Why the episode asks for a decision again after a choice (a receipt, the next day's review, or changed evidence); null unless it is decision_required after a re-review.
             * @enum {string|null}
             */
            lastTrigger: "receipt" | "next_day_review" | "evidence_changed" | null;
            /** @description The plan that found the part no longer short; null unless resolved. */
            resolvedPlanId: string | null;
            /** @description The choice in force before the re-review, null exactly when lastTrigger is null. */
            previousAction: null | {
                /** @description The choice. */
                optionId: components["schemas"]["OptionId"];
                /** @description When it was made. */
                decidedAt: components["schemas"]["Instant"];
                /** @description What was to be done, in one sentence. */
                sentence: string;
            };
        };
        /** @description One page of the workspace's shortages. */
        ShortageList: {
            context: components["schemas"]["Context"];
            /** @description The shortages, in ingredient order. */
            items: components["schemas"]["Shortage"][];
            /** @description Where this page stands in the list. */
            page: components["schemas"]["Page"];
        };
        /** @description One shortage with the evidence a choice rests on. */
        ShortageDetail: {
            context: components["schemas"]["Context"];
            /** @description The shortage. */
            shortage: components["schemas"]["Shortage"];
            /** @description The evidence: the ingredient's lots, the shipments on their way, the choices and the proposal. */
            evidence: {
                /** @description A hash of the evidence as it stands. */
                bundleHash: components["schemas"]["Hex64"];
                /** @description How many facts the evidence holds. */
                factCount: number;
                /** @description First 20 rows per due group. */
                blockedOrdersByGroup: {
                    [key: string]: components["schemas"]["BoardRow"][];
                };
                /** @description The ingredient's lots. */
                lots: components["schemas"]["LotView"][];
                /** @description The shipments on their way that carry the ingredient, each with what its receipt would change. */
                inbound: components["schemas"]["InboundView"][];
                /** @description This generation's receipts that hold a line of the part, in the order they were recorded. */
                receipts: components["schemas"]["ReceiptView"][];
                /** @description The choices that can be made now. */
                options: components["schemas"]["OptionId"][];
                /** @description The choice Contrast's rules put first. */
                rulesPick: components["schemas"]["OptionId"];
                /** @description The proposal for the current evidence; null until the analysis has written one. */
                proposal: components["schemas"]["Proposal"] | null;
                /** @description True when the evidence changed after the decision was raised. A choice is then refused until the shortage is analysed again. */
                evidenceChanged: boolean;
                /** @description What changed in the evidence since the decision was raised. */
                changes: Record<string, never>[];
            };
        };
        /** @description The choice to record. */
        DecideRequest: {
            /** @description The decision's id, from decisionIssue.decisionIssueId of GET /shortages/{episodeId}. */
            decisionIssueId: string;
            /** @description The decision's evidenceRevision, from the same answer. An older number answers 409 stale_evidence. */
            evidenceRevision: number;
            /** @description The choice: ask_dock, chase_supplier or hold_review. It must be legal now. */
            optionId: components["schemas"]["OptionId"];
            /** @description A note for the record, up to the length the shape gives. May be left out. */
            comment?: string;
        };
        /** @description The failed decision to try again. */
        RetryRequest: {
            /** @description The decision's id. */
            decisionIssueId: string;
            /** @description The decision's evidenceRevision. */
            evidenceRevision: number;
        };
        /** @description The humidity decision to try again, the dh- id of the path, and its evidence revision. evidenceRevision is always 1 for a humidity decision, which keeps its first. */
        HumidityRetryRequest: {
            /** @description The humidity decision's id, the same as in the path. */
            decisionIssueId: string;
            /**
             * @description Always 1.
             * @constant
             */
            evidenceRevision: 1;
        };
        /**
         * @description A choice on a damp spell: inspect (have the lots at the warehouse inspected) or dismiss.
         * @enum {string}
         */
        HumidityOptionId: "inspect" | "dismiss";
        /** @description No evidence revision (a humidity decision has none). */
        HumidityDecideRequest: {
            /** @description The choice: inspect or dismiss. */
            optionId: components["schemas"]["HumidityOptionId"];
            /** @description A note for the record. May be left out. */
            comment?: string;
        };
        /** @description The humidity decision issue of the base workspace for the newest episode. */
        HumidityDecision: {
            /** @description The humidity decision's id, written dh-<generation>-<damp spell>. */
            decisionIssueId: string;
            /**
             * @description Where the decision stands; a choice can be made in awaiting_decision.
             * @enum {string}
             */
            state: "raising" | "analysing" | "awaiting_decision" | "deciding" | "decided" | "cancelled" | "failed";
            /** @description The two choices. */
            options: {
                /** @description The choice's id. */
                optionId: components["schemas"]["HumidityOptionId"];
                /**
                 * @description The choice's letter in the product's task: A or B.
                 * @enum {string}
                 */
                letter: "A" | "B";
            }[];
            /** @description The choice made; null until one is. */
            chosen: null | {
                /** @description The choice. */
                optionId: components["schemas"]["HumidityOptionId"];
                /** @description The note sent with it; null when none was. */
                comment: string | null;
                /** @description When it was made. */
                decidedAt: components["schemas"]["Instant"];
                /**
                 * @description Where it was made: panel (on Contrast's page or through this API) or product_worklist (in Supply Chain Orchestrator).
                 * @enum {string}
                 */
                choiceSource: "panel" | "product_worklist";
            };
            /** @description True in demo mode and in every workspace but base. */
            readOnly: boolean;
            /**
             * @description How the product's issue was raised: by its damp-spell KPI, or through the issue API.
             * @enum {string}
             */
            route: "kpi" | "api";
            /** @description The decision task's id in the product's worklist once the product gave it, as a shortage's decision issue gives it; null until then. The humidity panel names the task by it. */
            workflowTaskId: string | null;
            /** @description Why the decision failed, as the failure's audit line names it; null unless state is failed. */
            failureCause: components["schemas"]["FailureCause"] | null;
        };
        /** @description What the recording of humidity readings is expected to give, as the recording itself states it. */
        FixtureExpected: {
            /** @description The settings the expected outcome holds for. */
            with: {
                /** @description The humidity threshold, in percent. */
                CONTRAST_HUMIDITY_THRESHOLD_PCT?: number;
                /** @description The hours in a row that make a damp spell. */
                CONTRAST_HUMIDITY_MIN_HOURS?: number;
            };
            /** @description The damp spells the recording should give. */
            exposureEpisodes: {
                /** @description The damp spell's id. */
                id: string;
                /** @description Its first hour. */
                firstHourAt: components["schemas"]["Instant"];
                /** @description Its last hour. */
                lastHourAt: components["schemas"]["Instant"];
                /** @description How many hours it lasts. */
                hours: number;
                /** @description Its highest humidity, in percent. */
                peakPct: number;
                /**
                 * @description active while it goes on at the last reading, else ended.
                 * @enum {string}
                 */
                state: "active" | "ended";
            }[];
            /** @description The decision the recording should end in. */
            decision: {
                /** @description How many issues it should raise. */
                issues: number;
                /** @description The choices it should offer. */
                options: components["schemas"]["HumidityOptionId"][];
                /** @description What the choice to inspect should leave behind. */
                afterInspect: string;
            };
        };
        /** @description Slow work that goes on after a call has answered. Ask for it again until its state is succeeded or failed. */
        Operation: {
            /** @description The operation's id, for GET /operations/{operationId}. */
            operationId: string;
            /** @description What the work is. */
            kind: components["schemas"]["OperationKind"];
            /** @description How far it is. */
            state: components["schemas"]["OperationState"];
            /** @description What the work is about. */
            subject: {
                /**
                 * @description The kind of thing: a shortage, a decision issue, a release, a packing task or the workspace.
                 * @enum {string}
                 */
                type: "shortage" | "decision_issue" | "release" | "packing_task" | "workspace";
                /** @description Its id. */
                id: string;
            };
            /** @description The step the work stands at, in a word; null when it has none. */
            step: string | null;
            /** @description When the work was asked for. */
            createdAt: components["schemas"]["Instant"];
            /** @description When it last moved. */
            updatedAt: components["schemas"]["Instant"];
            /** @description For a decision, null until the worker first claims its decision_complete hand-off, then firstAttemptAt plus 60 seconds. For a start of packing, null until the worker first claims its packing_task_start hand-off, then that claim plus 60 seconds; the other hand-off operations (the release's packing task, a packing task sent again) have none and read null. For an analysis, null while it is pending, then 120 seconds from the moment the product was asked; for a decision issue of route api the first attempt of its raise hand-off, for one of route kpi the delivery of the flag sync that set the flag. */
            deadlineAt: components["schemas"]["Instant"] | null;
            /** @description How long to wait before asking again. */
            pollAfterSeconds: number;
            /** @description What the work gave, once it has succeeded; null until then and when it gives nothing. */
            result: Record<string, never> | null;
            /** @description Why the work failed; null unless it has. */
            error: null | {
                /** @description What went wrong, as one word. */
                code: components["schemas"]["ErrorCode"];
                /** @description One sentence for a person. */
                message: string;
            };
            /** @description The correlation id of the request that started the work. */
            correlationId: string;
        };
        /** @description One operation, with the workspace it belongs to. */
        OperationEnvelope: {
            /** @description The operation. */
            operation: components["schemas"]["Operation"];
            context: components["schemas"]["Context"];
        };
        /** @description One line of the workspace's record. */
        AuditEvent: {
            /** @description The line's id. */
            auditId: string;
            /** @description What happened. */
            type: components["schemas"]["AuditType"];
            /** @description When. */
            at: components["schemas"]["Instant"];
            /** @description The planning date at the time. */
            planningDate: components["schemas"]["Date"];
            /** @description Who did it. */
            actor: components["schemas"]["Actor"];
            /** @description What it happened to. */
            subject: {
                /** @description The kind of thing, such as release or decision_issue. */
                type: string;
                /** @description Its id. */
                id: string;
            };
            /** @description The details of the event, different for each type. */
            summary: {
                [key: string]: string | number;
            };
            /** @description The correlation id of the request that caused it. */
            correlationId: string;
        };
        /** @description One page of the workspace's record. */
        AuditList: {
            context: components["schemas"]["Context"];
            /** @description The lines, newest first. */
            items: components["schemas"]["AuditEvent"][];
            /** @description Where this page stands in the list. */
            page: components["schemas"]["Page"];
        };
        /** @description The warehouse's humidity: where the readings come from, the latest one, the damp spell under way and the decision it raised. */
        WeatherStatus: {
            /**
             * @description Where the readings come from: live (a weather service), fixture (a recording played back) or off.
             * @enum {string}
             */
            source: "live" | "fixture" | "off";
            /**
             * @description How current the readings are: fresh, stale, replay (a recording) or none.
             * @enum {string}
             */
            freshness: "fresh" | "stale" | "replay" | "none";
            /** @description The relative humidity, in percent, from which an hour counts as damp. */
            threshold: number;
            /** @description How many damp hours in a row make a damp spell. */
            minHours: number;
            /** @description The newest reading; null when there is none. */
            latestReading: null | {
                /** @description The hour it was taken. */
                observedAt: components["schemas"]["Instant"];
                /** @description The relative humidity, in percent. */
                relativeHumidity: number;
            };
            /** @description The newest damp spell; null when there has been none. */
            episode: null | {
                /** @description The damp spell's id. */
                exposureEpisodeId: string;
                /**
                 * @description active while it goes on at the latest reading, else ended.
                 * @enum {string}
                 */
                state: "active" | "ended";
                /** @description Its first damp hour. */
                startedAt: components["schemas"]["Instant"];
                /** @description Its last damp hour; null while it goes on. */
                endedAt: components["schemas"]["Instant"] | null;
                /** @description How many hours it has lasted. */
                hours: number;
                /** @description Its highest humidity, in percent. */
                peak: number;
                /** @description The first hour of the spell at its peak; null when that hour is not among the readings. */
                peakAt: components["schemas"]["Instant"] | null;
            };
            /** @description The issue Supply Chain Orchestrator holds for the damp spell; null when it holds none. */
            humidityIssue: null | {
                /** @description The issue's id in the product. */
                uid: string;
                /**
                 * @description The issue's status in the product.
                 * @enum {string}
                 */
                status: "open" | "workflow" | "workflow action triggered" | "workflow action success" | "workflow action error" | "closed";
            };
            /** @description The decision the damp spell raised; null when there is none. */
            humidityDecision: components["schemas"]["HumidityDecision"] | null;
            /** @description The expected block of the package's own copy of the recording when source is fixture and a read of the replay is kept, else null. */
            expected: components["schemas"]["FixtureExpected"] | null;
            /** @description The recordedWindowUtc and shownAsUtc of the recording kept with the readings shown when source is fixture, else null. */
            fixtureWindow: null | {
                /** @description The first hour of the recording as it was taken. */
                recordedFirst: components["schemas"]["Instant"];
                /** @description The last hour of the recording as it was taken. */
                recordedLast: components["schemas"]["Instant"];
                /** @description The first hour as it is shown, moved to end on the planning date. */
                shownFirst: components["schemas"]["Instant"];
                /** @description The last hour as it is shown. */
                shownLast: components["schemas"]["Instant"];
            };
            /**
             * @description replay_labelled_fixture when the readings are a recording, so the page says so; null otherwise.
             * @enum {string|null}
             */
            label: "replay_labelled_fixture" | null;
            /** @description The readings of the window shown, oldest first. With the replay the fixture's 48; with live the last 48 hours up to latestReading; with off none. */
            readings: {
                /** @description The hour the reading was taken. */
                observedAt: components["schemas"]["Instant"];
                /** @description The relative humidity, in percent. */
                relativeHumidity: number;
            }[];
            /** @description Damp spells of the source in use whose hours overlap readings. */
            episodesInWindow: number;
            /** @description The warehouse, CONTRAST_LOCATION_ID, with the product's name, city and state for it (null when empty). */
            location: {
                /** @description The warehouse's id in Supply Chain Orchestrator. */
                locationId: string;
                /** @description Its name; null when the product gives none. */
                name: string | null;
                /** @description Its city; null when the product gives none. */
                city: string | null;
                /** @description Its state; null when the product gives none. */
                state: string | null;
            };
            /** @description Where the readings come from. With the replay, the recording's provider, measure and fetch day, from the recording kept with the readings shown (null until the first read of the replay is kept); with live, the live service; with off, null. */
            sourceFacts: null | {
                /** @description Who took the readings. */
                recordedBy: string;
                /** @description What was measured. */
                measure: string;
                /** @description True when the readings come from a weather model, not from a sensor. */
                modelled: boolean;
                /** @description The day the recording was fetched; null for live readings. */
                fetchedOn: components["schemas"]["Date"] | null;
                /** @description The credit the data's licence asks for, shown with the readings: with the replay the recording's own credit, with live Open-Meteo's (Weather data by Open-Meteo.com); null when the recording gives none. */
                credit: string | null;
                /** @description The address the readings shown were read from: with the replay the feed's, by default http://weather/fixture.json, the weather container on Contrast's own network; with live the service's. Null when the package's own copy of the recording was read, as with IPM by default. With live, null until a reading is fetched. */
                readFrom: string | null;
                /** @description When the readings shown were read: with the replay the pass that read the recording, with live the fetch of the newest reading. */
                readAt: components["schemas"]["Instant"] | null;
            };
            /** @description Why the source in use shows no new reading: the last failed read of the replay feed or the live service, in Contrast's own words; null once a read works again, and while the live readings are fresh. kind says what failed: connection (refused or no such host), timeout (no connection or no answer within the read's time), http (an answer other than 200) or content (an answer that is not hourly humidity). */
            fetchFailure: null | {
                /** @description One sentence saying what failed. */
                message: string;
                /**
                 * @description What failed: the connection, a timeout, the HTTP answer or its content.
                 * @enum {string}
                 */
                kind: "connection" | "timeout" | "http" | "content";
            };
        };
        /** @description The humidity status, with the workspace it was read for. */
        WeatherStatusEnvelope: components["schemas"]["WeatherStatus"] & {
            context: components["schemas"]["Context"];
        };
        /** @description The caller's workspace, made first when there was none. */
        WorkspaceCreated: {
            /** @description True when this call started a new visit on the demo; false when the workspace was already there, and always on a local install. */
            created: boolean;
            /** @description The visit's id on the demo; null on a local install. */
            visitorId?: string | null;
            context: components["schemas"]["Context"];
        };
        /** @description What this workspace is and the rules it runs with. */
        WorkspaceInfo: {
            context: components["schemas"]["Context"];
            /**
             * @description How Contrast is installed: local (an install of your own, with no sign-in) or demo (the public demo, where each visitor gets a workspace).
             * @enum {string}
             */
            mode: "demo" | "local";
            /** @description The enabled scenarios, CONTRAST_SCENARIOS in its order; friday is always one. */
            scenarios: components["schemas"]["ScenarioId"][];
            /** @description The rules the plan is made with. */
            rules: {
                /**
                 * @description How the queue is ordered: committed_placed_id is by committed ship date, then the day placed, then the order id.
                 * @enum {string}
                 */
                priorityRule: "committed_placed_id" | "requested_placed_id";
                /** @description How many days an ingredient must still keep after the ship date. */
                shelfLifeDays: number;
                /**
                 * @description Setting CONTRAST_SHELF_LIFE_LAST_DAY, as the workspace was made with it. counts: a lot may ship when its expiry date is on or after the ship date for planning plus shelfLifeDays. too_soon: only when its expiry date is after that day.
                 * @enum {string}
                 */
                shelfLifeLastDay: "counts" | "too_soon";
                /**
                 * @description When a shipment counts as overdue: past its promised date (past_committed) or past its expected one (past_eta).
                 * @enum {string}
                 */
                overdueBasis: "past_committed" | "past_eta";
                /** @description The warehouse's time zone. */
                timeZone: string;
                /** @description The date a lot must keep until to ship on the planning date: the planning date plus the shelf life. */
                boundaryForPlanningDate: components["schemas"]["Date"];
                /** @description The version of the engine that calculated the plan, as the installation recorded it, such as 1.0.0. */
                engineVersion: string;
            };
            /** @description The AI mode in force for this workspace, judged in this order: the installation's switch, then a missing provider, model or key, then the workspace's own preference, the day's budget and the model's price. */
            ai: {
                /** @description Who writes proposals now: rules or a model. */
                effectiveMode: components["schemas"]["AiMode"];
                /** @description Why the rules write them when a model was preferred; null when the preferred mode is in force. */
                fallbackReason: components["schemas"]["FallbackReason"] | null;
                /** @description The mode this workspace asks for. */
                preference: components["schemas"]["AiMode"];
            };
            /** @description null until the weather service has reported; the header then shows nothing for it. */
            humidity: components["schemas"]["WeatherStatus"] | null;
            /** @description The fallback switches away from their defaults, as the readiness check mode lists them, each with its value in force; empty at the defaults. The page says what each one changes and never names the setting. */
            switches: {
                /**
                 * @description The setting's name.
                 * @enum {string}
                 */
                name: "CONTRAST_ISSUE_ROUTE" | "CONTRAST_HUMIDITY_ROUTE" | "CONTRAST_VISITOR_ISSUES" | "CONTRAST_RESERVATION_MIRROR" | "CONTRAST_PACKING_ROUTE" | "CONTRAST_AI_MODE" | "CONTRAST_WEATHER_SOURCE";
                /** @description Its value on this install. */
                value: string;
            }[];
            /** @description The prepared receipts of a scenario, which no person recorded; none on friday. */
            simulatedEvents: {
                /** @description The receipt's id. */
                receiptId: string;
                /**
                 * @description simulated: a prepared event of the scenario.
                 * @enum {string}
                 */
                kind: "dock" | "simulated";
                /** @description The shipment received. */
                shipmentId: components["schemas"]["Uuid"];
                /** @description The day it was received. */
                receivedDate: components["schemas"]["Date"];
                /** @description What was received. */
                lines: {
                    /** @description The ingredient received. */
                    partId: components["schemas"]["PartId"];
                    /** @description How many units of it. */
                    quantity: number;
                    /** @description The expiry date entered for them. */
                    expiryDate: components["schemas"]["Date"];
                }[];
            }[];
            /** @description The order the page points a first-time reader to. */
            startOrderId: components["schemas"]["Uuid"];
            /** @description On a local install whose dashboard is linked (links.biDashboard), the sign-in of the dashboard's read-only account, contrast_viewer, with the password the first start generated for it, so the board can show it beside the link. Left out on the demo, always, and wherever the password cannot be read. The account holds the role Contrast_ViewerRole alone, made to read the dashboard at /contrast/bi/. */
            dashboardSignIn?: {
                /**
                 * @description The dashboard's read-only user.
                 * @constant
                 */
                userName: "contrast_viewer";
                /** @description That user's password on this install. */
                password: string;
            };
            /** @description On a local install whose worklist is linked (links.worklist), the sign-in of the worklist's own account, contrast_worklist, with the password the first start generated for it, so the board can show it beside the link. Left out on the demo, always, and wherever the password cannot be read. The account holds the role Contrast_WorklistRole alone, with the one resource %Ens_Portal:U: the worklist lists the open tasks, and a task's contents, the production, the messages and the SQL page refuse it. */
            worklistSignIn?: {
                /**
                 * @description The worklist's own user.
                 * @constant
                 */
                userName: "contrast_worklist";
                /** @description That user's password on this install. */
                password: string;
            };
            /** @description Addresses the page links to. */
            links: {
                /** @description A next-lot call that works on this install. */
                lotApiExample: string;
                /** @description The warehouse dashboard on a local install, given only when the last stored readiness answer's check bi passed (the route never runs the check); null otherwise and on the demo. */
                biDashboard: string | null;
                /** @description The product's worklist page on a local install (its Management Portal sign-in comes first), such as /csp/sc/EnsPortal.WFWorklist.zen?$NAMESPACE=SC; null on the demo, where a visitor has no sign-in. */
                worklist: string | null;
            };
            /** @description A visitor's workspace on the demo: the product issues it has raised in its current generation and the most it may (CONTRAST_MAX_ISSUES_PER_WORKSPACE). null for the base workspace and on a local install. */
            limits: null | {
                /** @description The issues this workspace has raised in Supply Chain Orchestrator. */
                issuesUsed: number;
                /** @description How many it may raise. */
                issuesAllowed: number;
            };
            /** @description Which standing notes the page shows, by id. */
            notices: ("friday_snapshot" | "material_ready_not_a_promise" | "expected_not_stock" | "priority_rule")[];
            /** @description The ingredients of the supplied data, by part id, each with its name as the product holds it. */
            parts: {
                partId: components["schemas"]["PartId"];
                /** @description The ingredient's name. */
                partName: string;
            }[];
        };
        /** @description The workspace after the reset. */
        ResetResponse: {
            context: components["schemas"]["Context"];
            /** @description The generation that ended. */
            previousGeneration: number;
            /** @description The work that undoes the old generation's records in Supply Chain Orchestrator. The workspace is already usable; poll it only to know when that work is done. */
            cleanupOperation: components["schemas"]["Operation"];
        };
        /** @description Whether a new plan was published. */
        RefreshResponse: {
            /** @description True when the plan made now differs from the current one and replaced it. */
            published: boolean;
            /** @description The plan that was current before; null when nothing was published. */
            previousPlanId: string | null;
            /** @description The operation that recorded this refresh, for GET /operations/{operationId}. */
            operationId: string;
            context: components["schemas"]["Context"];
        };
        /** @description The API answers. */
        Live: {
            /**
             * @description Always ok.
             * @constant
             */
            state: "ok";
            /** @description The version of Contrast that is installed. */
            version: string;
            build: components["schemas"]["Build"];
        };
        /** @description What this installation was built from, as its image's build recorded it: the commit and the tag, given to the build as CONTRAST_BUILD_COMMIT and CONTRAST_BUILD_TAG or read from the checkout's .git folder. Each is null when it was not recorded (a copy with no .git folder and no build arguments, or an install with IPM), never a guess. */
        Build: {
            /** @description The commit's id, in small letters; null when it was not recorded. */
            commit: string | null;
            /** @description The tag that names that commit; null when none was recorded. */
            tag: string | null;
            /** @description One sentence, as "How this was calculated" writes it: "Built from tag v1.0.0, commit 442ce0cb25a9.", "Built from commit 442ce0cb25a9.", "Built from tag v1.0.0, commit not recorded." or "Built from a copy that names no commit or tag." */
            summary: string;
        };
        /** @description One readiness check. */
        Check: {
            /**
             * @description Which check: data, python, plan, bi, production, handoffs or mode.
             * @enum {string}
             */
            id: "data" | "python" | "plan" | "bi" | "production" | "handoffs" | "mode";
            /**
             * @description pass or fail.
             * @enum {string}
             */
            state: "pass" | "fail";
            /** @description One sentence saying what the check found. */
            detail: string;
            /**
             * @description The figures the check read, each only when it could be read; {} when the check stopped with an error or was not called. Check data: the row count of each of the product's 17 tables, by table name (Location, Carrier, Product, Customer, Supplier, InventoryThreshold, ProductInventory, SalesOrder, SalesOrderLine, SalesShipment, SalesShipmentLine, PurchaseOrder, PurchaseOrderLine, SupplyShipment, SupplyShipmentLine, DemandPlan, BOM). The other checks' figures are named below. Every figure is a whole number except running on check production (true or false), analysisIntervalSeconds (null when it cannot be read) and engineVersion, selfTestDigest, pythonVersion and engineFile (text).
             * @example {
             *       "running": true,
             *       "itemsRunning": 12,
             *       "analysisIntervalSeconds": 2
             *     }
             */
            figures: {
                /** @description Check python: the engine's version(), such as 1.0.0, whenever the engine could be imported. */
                engineVersion?: string;
                /** @description Check python: how long the engine's self-test took, in milliseconds, once the engine's version matches the recorded one. */
                selfTestMs?: number;
                /** @description Check python: the digest of the plan the self-test calculated on its fixed input, once it answered; the check passes only when it is the expected one. */
                selfTestDigest?: string;
                /** @description Check python: the version of the Python embedded in IRIS that runs the engine, read inside the IRIS process (sys.version), such as 3.12.3, whenever the engine could be imported. Left out in demo mode. */
                pythonVersion?: string;
                /** @description Check python: the file the engine's package was imported from inside the IRIS process (contrast_engine.__file__), whenever the engine could be imported. Left out in demo mode. */
                engineFile?: string;
                /** @description Check plan: the open orders in the product's tables now, whenever they could be counted. */
                openOrders?: number;
                /** @description Check plan: the current plan's own count of open orders, whenever openOrders is given and the plan exists. A value other than openOrders means the orders have changed since the plan was calculated; the check still passes, and POST /plan/refresh plans them again. */
                planOpenOrders?: number;
                /** @description Check bi: the delivered shipments counted, whenever they could be read. */
                deliveredShipments?: number;
                /** @description Check bi: how many of Contrast's KPIs the check expects. */
                kpis?: number;
                /** @description Check production: true while Supply Chain Orchestrator's production runs, else false. Check handoffs: the hand-offs running over all workspaces, a whole number. */
                running?: boolean | number;
                /** @description Check production: how many of Contrast's fifteen production items are running. */
                itemsRunning?: number;
                /** @description Check production: the interval of the product's analysis queue, in seconds; null when it cannot be read. */
                analysisIntervalSeconds?: number | null;
                /** @description Check handoffs: the hand-offs queued over all workspaces. */
                queued?: number;
                /** @description Check handoffs: the hand-offs failed over all workspaces. */
                failed?: number;
                /** @description Check handoffs: the age in seconds of the oldest queued hand-off whose kind has a compiled handler; 0 when there is none. */
                oldestQueuedSeconds?: number;
                /** @description Check mode: the licence units in use, whenever they could be read. Left out in demo mode, and so is the sentence that warns of them. */
                licenceUnits?: number;
                /** @description Check mode: the size of the database that holds namespace SC, in MB, whenever it could be read. Left out in demo mode. */
                databaseMb?: number;
            } & {
                [key: string]: number | boolean | string | null;
            };
            /** @description Only on the mode check. It fails when an enumerated setting is outside its enumeration (CONTRAST_SCENARIOS without friday or with an id that is no scenario included) or CONTRAST_DEMO changed after stage workspace. Its figures are licenceUnits and databaseMb, outside demo mode; in demo mode it has none. */
            mode?: {
                /** @description True on the public demo, false on a local install. */
                demo?: boolean;
                /** @description Who writes proposals: rules or a model. */
                aiMode?: components["schemas"]["AiMode"];
                /** @description Why the rules write them when a model was preferred; null otherwise. */
                aiFallbackReason?: components["schemas"]["FallbackReason"] | null;
                /**
                 * @description How a shortage's issue is raised in Supply Chain Orchestrator: by its own KPI (kpi) or through its issue API (api).
                 * @enum {string}
                 */
                issueRoute?: "kpi" | "api";
                /**
                 * @description On the demo, whether a visitor's issue is raised in the product or simulated in Contrast.
                 * @enum {string}
                 */
                visitorIssues?: "product" | "simulated";
                /** @description Whether a release's reservations are also written on the product's lots. */
                reservationMirror?: boolean;
                /**
                 * @description Whether a release's packing task goes to the product's workflow or stays in a table of Contrast's.
                 * @enum {string}
                 */
                packingRoute?: "workflow" | "table";
                /** @description The scenarios this install offers. */
                scenarios?: components["schemas"]["ScenarioId"][];
                /** @description True only on an install started for tests. */
                testMode?: boolean;
                /** @description Names of the switches away from their defaults. */
                changedSwitches?: string[];
                /** @description Unknown CONTRAST_ names; reported, never a failure. */
                unknownSettings?: string[];
            };
        };
        /** @description How the supplied data was loaded and what its checks found. */
        ImportReportEnvelope: {
            context: components["schemas"]["Context"];
            /** @description The import's report. */
            report: {
                /** @description The name of the data set. */
                snapshotId: string;
                /**
                 * @description loaded: this start loaded the data. existing: the data was already in the instance.
                 * @enum {string}
                 */
                mode: "loaded" | "existing";
                /** @description When the data was loaded. */
                loadedAt: components["schemas"]["Instant"];
                /** @description The data's files, each with its hash and row counts. */
                files: {
                    /** @description The file's name. */
                    file: string;
                    /** @description The hash of the file that was read. */
                    sha256: components["schemas"]["Hex64"];
                    /** @description The hash the file should have. */
                    expectedSha256: components["schemas"]["Hex64"];
                    /** @description The rows in the file. */
                    dataRows: number;
                    /** @description The rows in the product's table after the load. */
                    tableRows: number;
                }[];
                /** @description The checks of the data, each with what it expected and what it found. */
                checks: {
                    /** @description The check's id, IC and a number. */
                    id: string;
                    /**
                     * @description How much a failure matters: error stops the start, warning and info do not.
                     * @enum {string}
                     */
                    severity: "error" | "warning" | "info";
                    /** @description What the check expects. */
                    expected: components["schemas"]["ImportCheckFigure"];
                    /** @description What it found. */
                    actual: components["schemas"]["ImportCheckFigure"];
                    /**
                     * @description passed, failed, or differs for a difference that is reported and allowed.
                     * @enum {string}
                     */
                    result: "passed" | "failed" | "differs";
                    /** @description Every entry is {id, reason}, id a full lot or row id and reason empty, zero, missing, or null when the example is none of the three. */
                    examples: {
                        /** @description A row the check points at. */
                        id: string;
                        /**
                         * @description Why it points at that row.
                         * @enum {string|null}
                         */
                        reason: "empty" | "zero" | "missing" | null;
                    }[];
                }[];
                /** @description How many checks of severity error failed. */
                errors: number;
                /** @description True when every file has the hash it should have. */
                snapshotMatch: boolean;
            };
        };
        /** @description The expected or actual value of an import check. A check with one figure carries a number; a check with several (IC-08, IC-10, IC-11, IC-13, IC-22 and any other) carries an object of named integers, the names fixed for each check. */
        ImportCheckFigure: number | {
            [key: string]: number;
        };
        /** @description Whether Contrast is ready, with every check behind the answer. */
        Ready: {
            /**
             * @description ok when every check passes, otherwise not_ready.
             * @enum {string}
             */
            state: "ok" | "not_ready";
            /** @description The version of Contrast that is installed. */
            version: string;
            build: components["schemas"]["Build"];
            /** @description When the checks were run. */
            checkedAt: components["schemas"]["Instant"];
            /** @description The stages of the start, in order, each with how far it got. */
            stages: {
                /**
                 * @description The stage's name.
                 * @enum {string}
                 */
                stage: "instance" | "ipm" | "code" | "data" | "workspace" | "product_loop";
                /**
                 * @description pending, running, done or failed.
                 * @enum {string}
                 */
                state: "pending" | "running" | "done" | "failed";
            }[];
            /** @description The readiness checks, each with what it found. */
            checks: components["schemas"]["Check"][];
        };
        /** @description The body of a receipt's preview and of its record. One line per ingredient received; an ingredient of the shipment left out, or a quantity below the shipped one, is no longer expected in this workspace once recorded, since a shipment is received once in a generation. */
        ReceiptRequest: {
            /** @description The shipment received, from GET /shipments/{shipmentId} or a shortage's undelivered shipments. */
            shipmentId: components["schemas"]["Uuid"];
            /** @description The preview's basis.planId. Optional for an API client; the page always sends it. Ignored by the preview. */
            basedOnPlanId?: string;
            /** @description What was received, one line per ingredient. */
            lines: {
                /** @description The ingredient received. It must be on the shipment. */
                partId: components["schemas"]["PartId"];
                /** @description At most the shipment's quantity of the part (else 422 data_error, bad_receipt_quantity). */
                quantity: number;
                /** @description The expiry date on the packs, written YYYY-MM-DD. */
                expiryDate: components["schemas"]["Date"];
            }[];
        };
        /** @description An ingredient, by id and name. */
        PartRef: {
            /** @description The ingredient's id. */
            partId: components["schemas"]["PartId"];
            /** @description The ingredient's name. */
            partName: string;
        };
        /** @description One order of a list of orders, as the current plan places it. */
        OrderRef: {
            /** @description The order's id. */
            orderId: components["schemas"]["Uuid"];
            /** @description The order's place in the queue. */
            position: number;
            /** @description The store's name. */
            customerName: string;
            /** @description The day the order was promised to ship. */
            committedShipDate: components["schemas"]["Date"];
            /** @description When the order is due against the planning date. */
            dueGroup: components["schemas"]["DueGroup"];
            /** @description The baskets the order still has to ship. */
            remainingBaskets: number;
            /** @description For an order the receipt costs, the ingredients that block it once the receipt is in; empty for an order it gains. */
            shortOf: components["schemas"]["PartRef"][];
        };
        /** @description At most 50 orders, by queue position, the gained ones due now first. more is total minus the orders listed; the page ends a cut list with "and <more> more", adding ", all due later" when none of them is due now. */
        OrderList: {
            /** @description How many orders there are in all. */
            total: number;
            /** @description How many of them are not listed here. */
            more: number;
            /** @description The orders listed, at most 50. */
            orders: components["schemas"]["OrderRef"][];
        };
        /** @description How many packs of a shipment are enough: the figures of every quantity, the named order, and one quantity's orders. */
        ShortagePacks: {
            context: components["schemas"]["Context"];
            packs: components["schemas"]["PacksSweep"];
            /** @description The order asked for with orderId; null when none was asked for. */
            order: components["schemas"]["PacksOrder"] | null;
            at: components["schemas"]["PacksAt"];
        };
        /** @description What receiving the shipment would change at every whole quantity of the ingredient, from 0 to fullQuantity, its other lines received in full. */
        PacksSweep: {
            /** @description The shipment weighed. */
            shipmentId: components["schemas"]["Uuid"];
            /** @description The shortage's ingredient. */
            partId: components["schemas"]["PartId"];
            /** @description The ingredient's name. */
            partName: string;
            /** @description The shipment's units of the ingredient, its lines of it summed. */
            fullQuantity: number;
            /** @description The shipment's other ingredients, counted as received in full at every quantity; empty when it carries only this one. */
            otherLines: {
                /** @description The ingredient. */
                partId: components["schemas"]["PartId"];
                /** @description Its name. */
                partName: string;
                /** @description Its units on the shipment. */
                quantity: number;
            }[];
            /**
             * @description What every quantity assumes, as whatItFrees does: the units are received, checked, with an expiry date that suits every order.
             * @constant
             */
            basis: "verified_receipt_with_expiry";
            /** @description Every quantity from 0 to fullQuantity, as runs of quantities with the same figures, in quantity order: the first starts at 0, each starts where the one before ended plus 1, and the last ends at fullQuantity. Two steps next to each other always differ in a figure. */
            steps: components["schemas"]["PacksStep"][];
            /** @description The smallest quantity at which a ready order becomes short; null when no quantity makes one short. */
            firstLoss: number | null;
            /** @description The smallest quantity from which every larger quantity makes a ready order short; null when the full quantity makes none short. It is later than firstLoss when the losses stop and start again. */
            lossAtEveryQuantityFrom: number | null;
            eachAlone: components["schemas"]["PacksEachAlone"];
        };
        /** @description A run of quantities, from `from` to `to`, that make the same orders ready and short in number: the orders made ready, the ready orders made short and the net, never one without the others. */
        PacksStep: {
            /** @description The first quantity of the run. */
            from: number;
            /** @description The last quantity of the run. */
            to: number;
            /** @description The orders that would become ready. */
            ordersGained: number;
            /** @description Of ordersGained, the orders due now: overdue or due on the planning date. */
            gainedDueNow: number;
            /** @description The baskets on the orders gained. */
            basketsGained: number;
            /** @description The orders that are ready now and would become short: an earlier order the receipt makes ready takes another ingredient they need. */
            ordersLost: number;
            /** @description The baskets on the orders lost. */
            basketsLost: number;
            /** @description ordersGained less ordersLost. */
            netOrders: number;
            /** @description basketsGained less basketsLost. */
            netBaskets: number;
        };
        /** @description The shipments of the ingredient on their way, each received alone and in full: the orders they make ready and short, each order counted once however many of them free it, beside the plain sums, which count an order once per shipment. */
        PacksEachAlone: {
            /** @description How many shipments of the ingredient are on their way, this one included. */
            shipments: number;
            /** @description The orders that at least one of them, received alone, would make ready, each counted once. */
            ordersGained: number;
            /** @description The sum of each shipment's own orders gained. */
            ordersGainedSum: number;
            /** @description The ready orders that at least one of them, received alone, would make short, each counted once. */
            ordersLost: number;
            /** @description The sum of each shipment's own orders lost. */
            ordersLostSum: number;
        };
        /** @description The fewest packs that make the order asked for ready. Its figures are null when no quantity makes it ready, as for an order that is ready already. */
        PacksOrder: {
            /** @description The order. */
            orderId: components["schemas"]["Uuid"];
            /** @description Its place in the queue; null when no quantity makes it ready. */
            position: number | null;
            /** @description The store's name; null when no quantity makes it ready. */
            customerName: string | null;
            /** @description The fewest units of the ingredient that make it ready. */
            fewest: number | null;
            /** @description The smallest quantity from which every larger quantity keeps it ready; null when the full quantity does not make it ready. It is later than fewest when a few more units make it short again before it stays ready. */
            readyFrom: number | null;
        };
        /** @description What one quantity would change, with the orders: the orders made ready, the ready orders made short and the net. */
        PacksAt: {
            /** @description The quantity worked out. */
            quantity: number;
            /** @description The orders that would become ready. */
            ordersGained: number;
            /** @description Of ordersGained, the orders due now. */
            gainedDueNow: number;
            /** @description The baskets on them. */
            basketsGained: number;
            /** @description The ready orders that would become short. */
            ordersLost: number;
            /** @description The baskets on them. */
            basketsLost: number;
            /** @description ordersGained less ordersLost. */
            netOrders: number;
            /** @description basketsGained less basketsLost. */
            netBaskets: number;
            /** @description What the orders lost become short of, one entry per ingredient, most orders first. */
            lostByPart: components["schemas"]["LostByPart"][];
            /** @description The orders made ready, those due now first, then by queue position. */
            gained: components["schemas"]["OrderList"];
            lost: components["schemas"]["PacksLostList"];
        };
        /** @description The ready orders made short, by queue position, at most 50, each with the earlier orders that take what it needs. */
        PacksLostList: {
            /** @description How many orders there are in all. */
            total: number;
            /** @description How many of them are not listed here. */
            more: number;
            /** @description The orders listed, at most 50. */
            orders: {
                /** @description The order's id. */
                orderId: components["schemas"]["Uuid"];
                /** @description The order's place in the queue. */
                position: number;
                /** @description The store's name. */
                customerName: string;
                /** @description The day the order was promised to ship. */
                committedShipDate: components["schemas"]["Date"];
                /** @description When the order is due against the planning date. */
                dueGroup: components["schemas"]["DueGroup"];
                /** @description The baskets the order still has to ship. */
                remainingBaskets: number;
                /** @description The ingredients that block it once the units are in, each with the orders that take it. */
                shortOf: {
                    /** @description The ingredient. */
                    partId: components["schemas"]["PartId"];
                    /** @description Its name. */
                    partName: string;
                    /** @description The units of it the order needs. */
                    needed: number;
                    /** @description The units of it left for the order when its turn comes in the queue, with the units received. */
                    availableAtTurn: number;
                    /** @description The units of it the order misses: needed less availableAtTurn. */
                    shortfall: number;
                    /** @description The orders the units make ready that come earlier in the queue and take this ingredient, nearest first, at most 50. */
                    takenBy: {
                        /** @description How many such orders there are. */
                        total: number;
                        /** @description How many of them are not listed here. */
                        more: number;
                        /** @description The orders listed, nearest the short order first. */
                        orders: {
                            /** @description The order's id. */
                            orderId: components["schemas"]["Uuid"];
                            /** @description Its place in the queue. */
                            position: number;
                            /** @description The store's name. */
                            customerName: string;
                        }[];
                    };
                }[];
            }[];
        };
        /** @description A receipt recorded in this workspace. label is "Simulated event" for a receipt of kind simulated and null for one of kind dock. */
        ReceiptView: {
            /** @description The receipt's id, written rc-<generation>-<number>. */
            receiptId: string;
            /**
             * @description dock: recorded by a person. simulated: a prepared event of a scenario.
             * @enum {string}
             */
            kind: "dock" | "simulated";
            /** @description The shipment received. */
            shipmentId: components["schemas"]["Uuid"];
            /** @description The supplier's name. */
            supplierName: string;
            /** @description The day it was received. */
            receivedDate: components["schemas"]["Date"];
            /** @description When the receipt was recorded. */
            recordedAt: components["schemas"]["Instant"];
            /**
             * @description Simulated event for a prepared event; null for a receipt a person recorded.
             * @enum {string|null}
             */
            label: "Simulated event" | null;
            /** @description What was received. */
            lines: {
                /** @description <receiptId>.<partId> */
                lotId: string;
                /** @description The ingredient received. */
                partId: components["schemas"]["PartId"];
                /** @description The ingredient's name. */
                partName: string;
                /** @description How many units of it. */
                quantity: number;
                /** @description The expiry date entered for them. */
                expiryDate: components["schemas"]["Date"];
            }[];
        };
        /** @description One shipment on its way, with what the receipt form needs. */
        ShipmentDetail: {
            context: components["schemas"]["Context"];
            /** @description The shipment. */
            shipment: {
                /** @description The shipment's id. */
                shipmentId: components["schemas"]["Uuid"];
                /** @description The supplier's id. */
                supplierId: string;
                /** @description The supplier's name. */
                supplierName: string;
                /** @description The shipment's status in the data, such as Shipped. */
                status: string;
                /** @description The arrival the supplier promised. */
                committed: components["schemas"]["SuppliedDateTime"];
                /** @description When it is expected to arrive. */
                eta: components["schemas"]["SuppliedDateTime"];
                /** @description This generation's receipt of the shipment, or null. */
                received: null | components["schemas"]["ReceiptView"];
            };
            /** @description What the shipment carries, one line per ingredient. */
            lines: {
                /** @description The ingredient carried. */
                partId: components["schemas"]["PartId"];
                /** @description The ingredient's name. */
                partName: string;
                /** @description The shipped quantity, which the form starts from. */
                quantity: number;
                /** @description Facts that help choose the expiry date to enter. */
                guide: components["schemas"]["ReceiptGuide"];
            }[];
            /** @description True when a receipt of this shipment can be recorded now. */
            canRecord: boolean;
            /**
             * @description Why canRecord is false; null when it is true.
             * @enum {string|null}
             */
            whyNot: "read_only" | "received" | "not_shipped" | null;
        };
        /** @description The facts the guide under a line's expiry date states, each a fact of the data or the rules and none a suggested date. */
        ReceiptGuide: {
            /** @description The part's lots in date on the planning date with a quantity above 0, receipt lots included. */
            stockLots: number;
            /** @description The part's lots with a quantity above 0 that expired before the planning date. */
            stockExpiredLots: number;
            /** @description The earliest expiry date of the lots in date; null when there is none. */
            stockEarliestExpiry: components["schemas"]["Date"] | null;
            /** @description The latest expiry date of the lots in date; null when there is none. */
            stockLatestExpiry: components["schemas"]["Date"] | null;
            /** @description The date packs must keep until to serve the orders due now: the planning date plus the shelf life. */
            dueNowFrom: components["schemas"]["Date"];
            /** @description The latest expiry boundary of the orders waiting for the part; null when none waits. */
            everyOrderFrom: components["schemas"]["Date"] | null;
            /** @description The orders of the current plan that this ingredient stops. */
            waitingOrders: number;
            /** @description Of those, the orders due now. */
            waitingDueNow: number;
        };
        /** @description What recording this receipt would change. Nothing is recorded. */
        ReceiptPreview: {
            context: components["schemas"]["Context"];
            /** @description The plan and revisions the preview ran on. */
            basis: {
                /** @description The plan the preview was made on. Send it as basedOnPlanId when recording. */
                planId: string;
                /** @description That plan's number. */
                planRevision: number;
                /** @description The workspace's revision at the time. */
                workspaceRevision: number;
            };
            /** @description The shipment the receipt is for. */
            shipment: {
                /** @description The shipment's id. */
                shipmentId: components["schemas"]["Uuid"];
                /** @description The supplier's name. */
                supplierName: string;
                /** @description The arrival the supplier promised. */
                committed: components["schemas"]["SuppliedDateTime"];
                /** @description When it is expected to arrive. */
                eta: components["schemas"]["SuppliedDateTime"];
            };
            /** @description Each line entered, with which waiting orders its expiry date suits. */
            lines: components["schemas"]["ReceiptPreviewLine"][];
            /** @description What the receipt changes in the plan, order by order. */
            change: components["schemas"]["ReceiptChange"];
            /** @description The effect cached for the basis plan, which assumes packs that keep long enough for every order; null when none is cached. Shown beside change only when the figures differ. */
            conditionalEffect: null | components["schemas"]["ConditionalEffect"];
            productWrite: components["schemas"]["ProductWrite"];
        };
        /** @description Whether recording this receipt also adds each line to Supply Chain Orchestrator's inventory as a lot. writes is true only in the warehouse's own workspace with CONTRAST_RESERVATION_MIRROR on; why is then null, else practice (any other workspace, whose receipts stay in Contrast) or off (the installation writes none). */
        ProductWrite: {
            /** @description True when the receipt's lots are added to the product's inventory. */
            writes: boolean;
            /** @description Why they are not: practice or off; null when they are. */
            why: null | ("practice" | "off");
        };
        /** @description One entered line with what its date suits. waitingOrders: the basis plan's orders with a blocker of the part; suitedOrders and suitedDueNow: of them, those whose expiry boundary is on or before expiryDate; gainedUsingLot: the orders gained whose picks take this line's lot; unitsPicked: the units of the lot the new plan picks; earliestBoundary and everyOrderFrom: the earliest and the latest expiry boundary of the waiting orders, null when none waits; expiredOnArrival: expiryDate is before the planning date, so no order can use the packs. */
        ReceiptPreviewLine: {
            /** @description The ingredient entered. */
            partId: components["schemas"]["PartId"];
            /** @description The ingredient's name. */
            partName: string;
            /** @description The units entered. */
            quantity: number;
            /** @description The units the shipment carries. */
            shipped: number;
            /** @description The expiry date entered. */
            expiryDate: components["schemas"]["Date"];
            /** @description The units of this receipt that the new plan gives to orders. */
            unitsPicked: number;
            /** @description The orders of the plan that this ingredient stops. */
            waitingOrders: number;
            /** @description Of those, the orders due now. */
            waitingDueNow: number;
            /** @description Of the waiting orders, those the entered expiry date is late enough for. */
            suitedOrders: number;
            /** @description Of those, the orders due now. */
            suitedDueNow: number;
            /** @description The orders that become ready and take units of this receipt. */
            gainedUsingLot: number;
            /** @description The earliest date any waiting order needs the packs to keep until; null when none waits. */
            earliestBoundary: components["schemas"]["Date"] | null;
            /** @description The expiry date from which the packs suit every waiting order; null when none waits. */
            everyOrderFrom: components["schemas"]["Date"] | null;
            /** @description True when the entered expiry date is before the planning date. */
            expiredOnArrival: boolean;
        };
        /** @description What the receipt changes, the plan without it against the plan with it, order by order. Due later on the page always means not due now. */
        ReceiptChange: {
            /** @description The orders that become ready. */
            ordersGained: number;
            /** @description The baskets on those orders. */
            basketsGained: number;
            /** @description The orders that are ready now and become short, because an order earlier in the queue takes stock they had. */
            ordersLost: number;
            /** @description The baskets on those orders. */
            basketsLost: number;
            /** @description ordersGained less ordersLost. */
            netOrders: number;
            /** @description basketsGained less basketsLost. */
            netBaskets: number;
            /** @description Of ordersGained, the orders due now. */
            gainedDueNow: number;
            /** @description The orders gained, by due group. */
            gainedByDueGroup: components["schemas"]["GroupCounts"];
            /** @description The orders lost, by due group. */
            lostByDueGroup: components["schemas"]["GroupCounts"];
            /** @description The orders lost, by the ingredient that then stops them. */
            lostByPart: components["schemas"]["LostByPart"][];
            /** @description Orders that move between the two states that are not ready: short, and "Stock expires too soon". */
            otherChanges: {
                /** @description Orders that go from short to "Stock expires too soon". */
                shortToNoLastingStock: number;
                /** @description Orders that go from "Stock expires too soon" to short. */
                noLastingStockToShort: number;
            };
            /** @description The orders gained, listed. */
            gained: components["schemas"]["OrderList"];
            /** @description The orders lost, listed. */
            lost: components["schemas"]["OrderList"];
            /** @description The plan's counts with the receipt. */
            after: {
                /** @description Orders ready with the receipt. */
                ready: components["schemas"]["Counts"];
                /** @description Orders short with the receipt. */
                short: components["schemas"]["Counts"];
                /** @description Orders whose stock expires too soon, with the receipt. */
                noLastingStock: components["schemas"]["Counts"];
                /** @description Orders released. */
                released: components["schemas"]["Counts"];
                /** @description The orders due now with the receipt, by state. */
                dueNow: {
                    /** @description The orders due now. */
                    orders: number;
                    /** @description Of them, ready. */
                    ready: number;
                    /** @description Of them, released. */
                    released: number;
                    /** @description Of them, short. */
                    short: number;
                    /** @description Of them, those whose stock expires too soon. */
                    noLastingStock: number;
                };
            };
            /** @description The parts short before and after the receipt, a part being short when at least one order is short of it. continuing were short before and stay short; opened were not short before; closed are short no more. */
            shortages: {
                /** @description Ingredients short before and after the receipt. */
                continuing: components["schemas"]["ReceiptShortPart"][];
                /** @description Ingredients that become short with the receipt. */
                opened: components["schemas"]["ReceiptShortPart"][];
                /** @description Ingredients no longer short with the receipt. */
                closed: components["schemas"]["PartRef"][];
            };
        };
        /** @description A short ingredient with the orders it stops. */
        ReceiptShortPart: {
            /** @description The ingredient. */
            partId: components["schemas"]["PartId"];
            /** @description The ingredient's name. */
            partName: string;
            /** @description The orders it stops. */
            ordersBlocked: number;
            /** @description Of those, the orders due now. */
            dueNowBlocked: number;
        };
        /** @description The recorded receipt and the plan made with it. planId is context.planId; change is the preview's function run on previousPlanId with this receipt's lines. */
        ReceiptEnvelope: {
            context: components["schemas"]["Context"];
            /** @description The receipt as recorded. */
            receipt: components["schemas"]["ReceiptView"];
            /** @description The plan made with the receipt, now current. */
            planId: string;
            /** @description The plan that was current before. */
            previousPlanId: string;
            /** @description What the receipt changes in the plan, order by order. */
            change: components["schemas"]["ReceiptChange"];
            productWrite: components["schemas"]["ProductWrite"];
        };
        /** @description The product's own record of a decision issue, read only: its issue, the issue's latest analysis and the decision task, with only the fields below copied and the product's texts as stored. Field names and values are the product's; a field the product does not give reads null. */
        ProductRecord: {
            context: components["schemas"]["Context"];
            /** @description The decision whose record this is. */
            decisionIssueId: string;
            /** @description Where the decision stands in Contrast. */
            state: components["schemas"]["DecisionIssueState"];
            /** @description True for a simulated issue: nothing was read, and issue, analysis and task are null. */
            simulated: boolean;
            /** @description The issue's id in the product, from the decision issue's own row; null while the product does not hold the issue, when nothing is read. */
            productIssueUid: string | null;
            /** @description True when the product answered this read within 5 seconds, with its record or without one, or when the last good read of the past 5 seconds answers it. False when the product did not answer in time, when Contrast's client made no call (logged as product_record_no_call), and when nothing is read (a simulated issue, or no productIssueUid). */
            answered: boolean;
            /** @description When the record shown was read: this read when it gave a record; the last good one when it answers a read within 5 seconds of it, when the product did not answer, and when the product answered without a record; this answer's time when the product answered without a record and none was ever kept (issue and analysis then null). Null when nothing is shown and the product did not answer, and when nothing is read. */
            readAt: components["schemas"]["Instant"] | null;
            /** @description When the product last answered a read of this issue; null when it never has. */
            lastAnsweredAt: components["schemas"]["Instant"] | null;
            /** @description The issue as the product holds it; null when it holds none or nothing was read. */
            issue: null | {
                /** @description The issue's id in the product. */
                uid: string;
                /** @description Such as open, workflow, workflow action triggered, workflow action error or closed. */
                status: string | null;
                /** @description Such as bpl, manual or noLongerValid. */
                resolutionType: string | null;
                /** @description The note the product keeps on how the issue was resolved. */
                resolutionNote: string | null;
                /** @description What raised the issue in the product: KPI, or API. */
                triggerType: string | null;
                /** @description The id of what raised it. */
                triggerObjectId: string | null;
                /** @description The kind of thing the issue is about, in the product's words. */
                impactedObjectType: string | null;
                /** @description The id of that thing. */
                impactedObjectId: string | null;
                /** @description The product's process that analyses the issue. */
                processName: string | null;
                /** @description The issue's severity, as the product numbers it. */
                severity: number | null;
                /** @description The issue's urgency, as the product numbers it. */
                urgency: number | null;
            };
            /** @description The issue's latest analysis: rootCause, impact and options are the product's rootCauseAnalysis, impactAnalysis and scenarios (optionNumber, optionName, description, recommended), workflowTaskId its workflowId. */
            analysis: null | {
                /** @description The analysis's status in the product. */
                status: string | null;
                /** @description The severity the analysis gave. */
                severity: number | null;
                /** @description The urgency the analysis gave. */
                urgency: number | null;
                /** @description The analysis's root cause, as stored. */
                rootCause: string | null;
                /** @description The analysis's impact, as stored. */
                impact: string | null;
                /** @description The analysis's recommendation, as stored. */
                recommendation: string | null;
                /** @description The choices the analysis offers, as the product holds them. */
                options: {
                    /** @description The choice's letter. */
                    letter: string;
                    /** @description The choice's name. */
                    name: string | null;
                    /** @description What the choice means. */
                    description: string | null;
                    /** @description True for the choice the analysis recommends. */
                    recommended: boolean;
                }[];
                /** @description The option's letter once the task was answered. */
                actionTaken: string | null;
                /** @description How the analysis ended, in the product's words. */
                resolution: string | null;
                /** @description The decision task the analysis made in the product's worklist. */
                workflowTaskId: string | null;
            };
            /** @description The decision task as the product's worklist holds it, read with no lock. */
            task: null | {
                /** @description The task's id in the product's worklist. */
                workflowTaskId: string;
                /** @description The task's own status, such as Unassigned, Assigned or Completed. */
                status: string | null;
                /** @description The workflow role the task was sent to. */
                role: string | null;
                /** @description The action the task was answered with; null while it is open. */
                action: string | null;
                /** @description When the task was read. */
                readAt: components["schemas"]["Instant"];
            };
        };
        /** @description The deliveries to try, as the shortage view's two-delivery table shows them, in its order. */
        ScoRunRequest: {
            /** @description One or two shipment ids, each a delivery on its way for this shortage; joined by commas they hold at most 128 characters. */
            shipmentIds: string[];
        };
        /** @description A shortage's newest run in Supply Chain Orchestrator's Scenario Analysis as Contrast holds it, with what the workspace may do next. */
        ScoRunAnswer: {
            context: components["schemas"]["Context"];
            /**
             * @description off: runs are switched off on this instance; idle: no run of this shortage yet; otherwise the run's state.
             * @enum {string}
             */
            state: "off" | "idle" | "requested" | "queued" | "running" | "complete" | "failed" | "retired";
            /** @description True when the run was made before the workspace's reset, or before its current plan (a release or a receipt since). */
            stale: boolean;
            /**
             * @description Why the run is stale; null when it is not.
             * @enum {string|null}
             */
            staleReason: "reset" | "plan_changed" | null;
            /** @description True while the workspace has changed nothing since it was made or reset (revision 0). */
            untouched: boolean;
            /** @description True when POST .../sco-runs would start a run now. */
            canStart: boolean;
            /**
             * @description Why a run cannot start now: off, a run of the workspace still going (active), the workspace's runs of this generation used up on the demo (quota), the demo holding all the runs it allows (busy), or the shared base workspace on the demo (read_only); null when one can.
             * @enum {string|null}
             */
            cannotStart: "off" | "active" | "quota" | "busy" | "read_only" | null;
            /** @description False when the product did not answer this read within 2 seconds; the run then stands as last read. */
            productAnswered: boolean;
            /** @description The run; null when there is none. */
            run: null | components["schemas"]["ScoRun"];
            /** @description The product's run for the untouched snapshot, made at start; null when none is offered. */
            baseRun: null | components["schemas"]["ScoRun"];
        };
        /** @description One run of template ContrastDeliveries: its fields, one receive row per delivery sent in the order sent, then one neither row. */
        ScoRun: {
            /** @description Contrast's id of the run. */
            runId: string;
            /** @description The run's uid in the product, which GET /api/SC/scsam/v1/scenarioanalysis/{uid} reads on a local start. */
            productRunUid: string;
            /**
             * @description The template the run ran.
             * @enum {string}
             */
            templateName: "ContrastDeliveries";
            /**
             * @description own: asked for in this workspace; base: made at start for the untouched snapshot.
             * @enum {string}
             */
            kind: "own" | "base";
            /**
             * @description requested: written, not yet taken by the product; queued and running as the product says; complete: the figures and notes are stored; failed and retired: see failure.
             * @enum {string}
             */
            state: "requested" | "queued" | "running" | "complete" | "failed" | "retired";
            /** @description The product's own word for the run's status as last read, such as Created, In Progress or Complete; null before it is read. */
            productStatus: string | null;
            requestedAt: components["schemas"]["Instant"];
            /** @description When the product started the run, from its record. */
            startedAt: components["schemas"]["Instant"] | null;
            /** @description When the run ended: the product's end time, or when Contrast marked it failed. */
            endedAt: components["schemas"]["Instant"] | null;
            /** @description When the product's record of the run was last read. */
            readAt: components["schemas"]["Instant"] | null;
            /** @description Seconds from the request to the end, or to now while the run is going. */
            elapsedSeconds: number;
            /** @description The workspace generation the run was asked in. */
            generation: number;
            /** @description The workspace's plan when the run was asked for. */
            planId: string;
            /** @description Why the run failed or was retired; null otherwise. */
            failure: null | components["schemas"]["ScoFailure"];
            /** @description One receive row per delivery sent, in the order sent, then the neither row. */
            rows: components["schemas"]["ScoRunRow"][];
            /**
             * @description differs when a delivery's row differs; same_orders when every delivery's row has the same orders; same_counts when every delivery's row agrees and one by its counts alone. Null until the run is complete, and when a delivery was not tried or not compared. The row of neither does not count.
             * @enum {string|null}
             */
            agreement: "same_orders" | "same_counts" | "differs" | null;
            /** @description The delivery whose snapshot the run recommends; null for none, or for the neither row (then its run.recommended is true). */
            recommendedShipmentId: string | null;
            /** @description True when the run noted its order ids for every receive row, so the rows compare orders as well as counts. */
            orderIdsCompared: boolean;
        };
        /** @description One row of a run: a delivery received alone, or neither, with the run's figures beside Contrast's plan. */
        ScoRunRow: {
            /**
             * @description receive: the delivery received in its own snapshot; neither: the snapshot that receives nothing.
             * @enum {string}
             */
            role: "receive" | "neither";
            /** @description The delivery; null for neither. */
            shipmentId: string | null;
            /** @description The product's snapshot of this option; null before the run is complete or when the option is missing. */
            snapshotId: string | null;
            /** @description Why the run has no option for this delivery: no_option (the product left it out of its report) or multi_part (the delivery carries more than one ingredient while runs try deliveries of one ingredient); null otherwise. */
            failure: null | components["schemas"]["ScoFailure"];
            /** @description The lots the run noted it received in this snapshot; empty for neither. */
            received: components["schemas"]["ScoReceivedLot"][];
            /** @description The run's stored figures, read from its record and notes; null before it is complete or when the option is missing. */
            run: null | components["schemas"]["ScoFigures"];
            /** @description Contrast's own figures for the same delivery under the run's plan (zero for neither); null when they cannot be read. */
            contrast: null | components["schemas"]["ScoFigures"];
            /**
             * @description same_orders: counts equal and the same order ids; same_counts: counts equal, the run noted no ids; differs: see difference. Null while there is nothing to compare.
             * @enum {string|null}
             */
            agreement: "same_orders" | "same_counts" | "differs" | null;
            /** @description How the row differs; null unless agreement is differs. */
            difference: null | components["schemas"]["ScoDifference"];
        };
        /** @description The orders receiving a delivery alone makes ready, and the ready orders it makes short, with their ids in queue order. */
        ScoFigures: {
            /** @description Orders made ready; null when the run stored no figure. */
            ordersMadeReady: number | null;
            /** @description Ready orders made short; null when the run stored no figure. */
            readyOrdersMadeShort: number | null;
            /** @description The ids of the orders made ready; null when the run noted none. */
            madeReadyOrderIds: string[] | null;
            /** @description The ids of the ready orders made short; null when the run noted none. */
            madeShortOrderIds: string[] | null;
            /** @description In the run's figures, not in Contrast's: whether the run recommends this option. */
            recommended?: boolean;
        };
        /** @description A lot the run received in a snapshot, as its rule noted it. */
        ScoReceivedLot: {
            /** @description The lot's uid in the snapshot, starting sam-. */
            lotUid: string;
            partId: components["schemas"]["PartId"];
            /** @description Its units. */
            quantity: number;
            /** @description Its expiry as written in the snapshot: one day after the latest lot of the ingredient held there. */
            expiry: string;
        };
        /** @description How a row of a run differs from Contrast's plan. */
        ScoDifference: {
            /**
             * @description counts: a count differs; orders: the counts agree and the ids differ; run_value_missing: the run stored no figure for this row.
             * @enum {string}
             */
            code: "counts" | "orders" | "run_value_missing";
            /** @description The first order, in Contrast's queue order then the run's, that is in one list and not the other; null when not known. */
            firstOrderId: string | null;
        };
        /** @description Why a run or one of its rows has no result, in Contrast's own words. */
        ScoFailure: {
            /**
             * @description start_refused: the run could not be started, whether the product refused it, did not answer or was never asked; product_failed: the product reported it failed; timeout: not complete within CONTRAST_SCO_RUN_TIMEOUT_SECONDS; no_option: no option stored; multi_part: a delivery of several ingredients while runs try deliveries of one ingredient; result_unreadable: the stored figures could not be read; reset and expired: the workspace was reset or expired while it ran.
             * @enum {string}
             */
            code: "start_refused" | "product_failed" | "timeout" | "no_option" | "multi_part" | "result_unreadable" | "reset" | "expired";
            /** @description One sentence for a person. */
            text: string;
        };
        /** @description One workflow task in Supply Chain Orchestrator's worklist that belongs to this workspace. */
        Task: {
            /** @description The task's number in the product, the id of its EnsLib.Workflow.TaskResponse; the product's issue names it as its workflowId. */
            taskId: string;
            /**
             * @description What the task is: a decision on a shortage, a decision on a damp spell, a packing task or an inspection.
             * @enum {string}
             */
            kind: "shortage_decision" | "humidity_decision" | "packing" | "inspection";
            /** @description Contrast's one line for the task, from its own rows, such as "Candy canes short: 3 due now blocked" or "Pack release rel-1-1: 94 orders, 116 baskets". */
            title: string;
            /** @description The task's subject as the product holds it: what the task asks, then its key in square brackets, <workspaceId>/<decisionIssueId> for a decision or an inspection and Contrast packing <workspaceId>/<packingTaskId> for packing, such as "Candy canes short: decide what to do [base/di-1-PART001-1-r1]". */
            subject: string;
            /** @description The task's message as the product holds it; its last line is the correlation id. */
            message: string;
            /** @description The workflow role the task was sent to: ContrastDecisions, ContrastInspection, ContrastInspectors or ContrastPacking. */
            role: string;
            /**
             * @description The role in plain words.
             * @enum {string}
             */
            roleLabel: "Warehouse manager" | "Packer";
            /** @description The task's own status in the product, such as Unassigned, Assigned or Completed. */
            state: string;
            /** @description False once the product marks the task complete or its status reads Completed or Discarded. */
            open: boolean;
            /** @description The task's own actions, as the product holds them; none on a decision task. */
            actions: string[];
            /** @description The action the product records as the task's answer, such as A or Started; null while it is open. */
            answer: string | null;
            /** @description The workflow user the product records on the task, such as contrast_packer once Contrast has answered a packing task; null when the product records none, as on a decision. It names a workflow user, never the person who chose. */
            userName: string | null;
            /** @description When the product made the task, in UTC. */
            createdAt: components["schemas"]["Instant"];
            /** @description When the product completed the task, in UTC; null while it is open. */
            completedAt: string | null;
            /** @description What the task belongs to, by Contrast's own ids, as the routes that answer it take them. */
            belongsTo: {
                /**
                 * @description What kind of thing the task belongs to.
                 * @constant
                 */
                type: "decision_issue";
                /** @description The decision the task asks for. */
                decisionIssueId: string;
                /** @description The shortage or the damp spell the decision is about. */
                episodeId: string;
                /** @description The revision of the evidence the decision was raised on. */
                evidenceRevision: number;
            } | {
                /**
                 * @description What kind of thing the task belongs to.
                 * @constant
                 */
                type: "humidity_decision";
                /** @description The decision the task asks for. */
                decisionIssueId: string;
                /** @description The shortage or the damp spell the decision is about. */
                episodeId: string;
            } | {
                /**
                 * @description What kind of thing the task belongs to.
                 * @constant
                 */
                type: "release";
                /** @description The release the task packs. */
                releaseId: string;
                /** @description Contrast's id of the packing task. */
                packingTaskId: string;
            };
            /** @description A decision's legal options in letter order, null for packing and inspection: the letter the product's issue takes, the optionId the decision's own route takes, and the name Contrast gave the product's analysis scenario. */
            choices: null | {
                /**
                 * @description The choice's letter in the product's task.
                 * @enum {string}
                 */
                letter: "A" | "B" | "C";
                /**
                 * @description The choice's id, which the decision's own call takes.
                 * @enum {string}
                 */
                optionId: "ask_dock" | "chase_supplier" | "hold_review" | "inspect" | "dismiss";
                /** @description The choice's name, as Contrast gave it to the product's analysis. */
                name: string;
            }[];
            /** @description True where the route that answers the task refuses, and on every inspection task, which no route answers. */
            readOnly: boolean;
        };
        /** @description The workflow tasks of the workspace: the open ones, and those completed in the last day. */
        TaskList: {
            /** @description Every open task, decisions first. */
            items: components["schemas"]["Task"][];
            /** @description The tasks completed in the last 24 hours, newest first, at most 20. */
            recent: components["schemas"]["Task"][];
            context: components["schemas"]["Context"];
        };
        /** @description One workflow task, with the workspace it belongs to. */
        TaskEnvelope: {
            /** @description The task. */
            task: components["schemas"]["Task"];
            context: components["schemas"]["Context"];
        };
        /**
         * @description A reading of the shelf life's last day, setting CONTRAST_SHELF_LIFE_LAST_DAY. counts: a lot may ship when its expiry date is on or after the ship date for planning plus shelfLifeDays. too_soon: only when its expiry date is after that day.
         * @enum {string}
         */
        LastDayReading: "counts" | "too_soon";
        /** @description The lots the other reading of the shelf life's last day takes for the same request, in the members of the answer they replace. */
        OtherReadingLots: {
            /** @description The reading these lots follow: the one the answer does not. */
            shelfLifeLastDay: components["schemas"]["LastDayReading"];
            /** @description Whether the quantity can be shipped under this reading. */
            result: components["schemas"]["LotResult"];
            /** @description The lot to ship from first under this reading. Null only when no lot may ship. */
            lot: components["schemas"]["LotView"] | null;
            /** @description The lots that together cover the quantity under this reading. Empty unless result is covered. */
            picks: components["schemas"]["Pick"][];
            /** @description The free units of the lots that may ship under this reading. */
            freeEligibleUnits: number;
            /** @description The quantity less freeEligibleUnits, 0 when it is covered. */
            shortfall: number;
        };
        /** @description A count of open orders and their baskets. */
        OrdersAndBaskets: {
            /** @description Open orders. */
            orders: number;
            /** @description Their baskets still to ship. */
            baskets: number;
        };
        /** @description The open orders by state under one reading of the shelf life's last day. */
        LastDayCounts: {
            /** @description The reading. */
            shelfLifeLastDay: components["schemas"]["LastDayReading"];
            /** @description True for the workspace's own reading, the one the board shows. */
            inForce: boolean;
            /** @description Every open order, under either reading. */
            openOrders: number;
            /** @description Orders whose every ingredient is in stock that lasts. */
            ready: components["schemas"]["OrdersAndBaskets"];
            /** @description Orders that lack stock which earlier orders take, or that is not there. */
            short: components["schemas"]["OrdersAndBaskets"];
            /** @description Orders whose stock expires too soon: state no_lasting_stock. */
            noLastingStock: components["schemas"]["OrdersAndBaskets"];
            /** @description Orders already released, the same under either reading. */
            released: components["schemas"]["OrdersAndBaskets"];
        };
        /** @description A lot that expires on the last day of the shelf life for an order shipping on the planning date. */
        LastDayLot: {
            /** @description Its ingredient. */
            partId: components["schemas"]["PartId"];
            /** @description The ingredient's name, or its id when the product names none. */
            partName: string;
            /** @description The lot. */
            lotId: string;
            /** @description Its units on the shelf. */
            quantity: number;
            /** @description When it expires, written YYYY-MM-DDThh:mm:ss. */
            expiry: string;
            /** @description The next lot of its ingredient for one unit shipping on the planning date, as GET /lots/next names it, under each reading: a lot id, or null where no lot may ship. */
            nextLot: {
                /** @description When the last day counts. */
                counts: string | null;
                /** @description When the last day is too soon. */
                too_soon: string | null;
            };
        };
        /** @description The shelf life's last day read both ways on the workspace's current data, worked out when asked and never kept. */
        LastDayReadingsResponse: {
            context: components["schemas"]["Context"];
            /** @description How many days an ingredient must still keep after the ship date. */
            shelfLifeDays: number;
            /** @description The last day of the shelf life for an order shipping on the planning date: the planning date plus shelfLifeDays. */
            boundary: components["schemas"]["Date"];
            /** @description The reading in force, the workspace's. */
            shelfLifeLastDay: components["schemas"]["LastDayReading"];
            /** @description Both readings, counts first, then too_soon. */
            readings: components["schemas"]["LastDayCounts"][];
            /** @description The lots that expire on the boundary day, by ingredient and lot id: the lots the two readings treat differently. */
            lotsOnTheLastDay: components["schemas"]["LastDayLot"][];
        };
        /** @description The planning date and the next working day side by side on the workspace's current data, worked out when asked and never kept. */
        DayAheadResponse: {
            context: components["schemas"]["Context"];
            /** @description The planning date, as the board counts it. */
            today: components["schemas"]["DayAheadDay"];
            /** @description The next working day, with nothing received in between. */
            next: components["schemas"]["DayAheadDay"];
            becomeShort: components["schemas"]["DayAheadShort"];
            /**
             * @description Always false: nothing is written.
             * @enum {boolean}
             */
            recorded: false;
        };
        /** @description The open orders due on one day: overdue or due that day, in orders. */
        DayAheadDay: {
            /** @description The day the plan is worked out for. */
            date: components["schemas"]["Date"];
            /** @description The open orders due on the day: overdue or due that day. */
            due: number;
            /** @description Of those, the orders ready. */
            ready: number;
            /** @description Of those, the orders short. */
            short: number;
            /** @description Of those, the orders whose stock expires too soon. */
            noLastingStock: number;
            /** @description Of those, the orders already released. */
            released: number;
        };
        /** @description The orders ready on the planning date that would be short on the next working day. */
        DayAheadShort: {
            /** @description How many orders. */
            orders: number;
            /** @description Their ids in queue order, at most 50. */
            orderIds: string[];
            /** @description The ingredients that stop them, most orders first, then by id; an order stopped by two counts under both. */
            parts: {
                /** @description The ingredient's id. */
                partId: string;
                /** @description The ingredient's name, or its id when the data holds none. */
                partName: string;
                /** @description The orders it stops. */
                orders: number;
            }[];
        };
        /** @description What putting one order first in the queue would change against the current plan: the orders made ready, the ready orders made short and the net, never one without the others. Nothing is recorded. */
        OrderFirst: {
            context: components["schemas"]["Context"];
            /** @description The rules the look used: the queue's rule (the order put first goes ahead of it), the shelf-life days, the planning date and the reading of the shelf life's last day. */
            rulesInForce: {
                /**
                 * @description How the rest of the queue is ordered.
                 * @enum {string}
                 */
                priorityRule: "committed_placed_id" | "requested_placed_id";
                /** @description The days a lot must last after an order's ship date. */
                shelfLifeDays: number;
                /** @description The day the plan is made for. */
                planningDate: components["schemas"]["Date"];
                /**
                 * @description counts: a lot that expires on the last day of the shelf life may ship; too_soon: it may not.
                 * @enum {string}
                 */
                shelfLifeLastDay: "counts" | "too_soon";
            };
            order: components["schemas"]["OrderFirstOrder"];
            /** @description The orders that would become ready, the order put first among them when it is helped. */
            ordersGained: number;
            /** @description Of ordersGained, the orders due now. */
            gainedDueNow: number;
            /** @description The baskets on them. */
            basketsGained: number;
            /** @description The ready orders that would become short: who pays. */
            ordersLost: number;
            /** @description Of ordersLost, the orders due now. */
            lostDueNow: number;
            /** @description The baskets on them. */
            basketsLost: number;
            /** @description ordersGained less ordersLost. */
            netOrders: number;
            /** @description basketsGained less basketsLost. */
            netBaskets: number;
            /** @description Orders not ready in either plan that would change between short and no lasting stock. */
            otherChanged: number;
            /** @description The current plan's ready orders. */
            readyBefore: components["schemas"]["ReadyCounts"];
            /** @description The ready orders with the order first. */
            readyAfter: components["schemas"]["ReadyCounts"];
            /** @description The orders made ready, those due now first, then by queue position. */
            gained: components["schemas"]["OrderList"];
            /** @description The ready orders made short, by queue position, each with what it would be short of. */
            lost: components["schemas"]["OrderList"];
            /**
             * @description Always false: a look records nothing.
             * @enum {boolean}
             */
            recorded: false;
        };
        /** @description The order put first, as the current plan has it and as it would be. */
        OrderFirstOrder: {
            /** @description The order's id. */
            orderId: components["schemas"]["Uuid"];
            /** @description The store's name. */
            customerName: string;
            /** @description The order's place in the current queue. */
            position: number;
            /** @description Its place when put first: 1. */
            positionFirst: number;
            /** @description The day the order was promised to ship. */
            committedShipDate: components["schemas"]["Date"];
            /** @description The ship date its shelf life is counted from: its committed ship date, or the planning date when that is earlier. It keeps it when put first. */
            shipDateForPlanning: components["schemas"]["Date"];
            /** @description The day a lot must last to; the same when put first. */
            boundary: components["schemas"]["Date"];
            /** @description When the order is due against the planning date. */
            dueGroup: components["schemas"]["DueGroup"];
            /** @description The baskets the order still has to ship. */
            remainingBaskets: number;
            /** @description Its state in the current plan. */
            state: components["schemas"]["OrderState"];
            /** @description Its state when put first. */
            stateFirst: components["schemas"]["OrderState"];
            /** @description Whether going first makes it ready: true exactly when it is not ready and every ingredient it is short of was taken by earlier orders. */
            helps: boolean;
            /** @description True when its ship date for planning is after the planning date: it keeps that date for the shelf-life check. */
            keepsShipDate: boolean;
            /** @description The ingredients it would still be short of when put first; empty when it would be ready. */
            shortOf: components["schemas"]["PartRef"][];
        };
        /** @description The ready orders of a plan, their baskets, and of the open orders due now that are not released, how many there are and how many are ready. */
        ReadyCounts: {
            /** @description The ready orders. */
            orders: number;
            /** @description The baskets on them. */
            baskets: number;
            /** @description The open orders due now that are not released. */
            dueNow: number;
            /** @description Of them, the ready ones. */
            dueNowReady: number;
        };
        /** @description One group of what Supply Chain Orchestrator holds now of the workspace's work, read live. */
        ProductHeld: {
            /**
             * @description The group read.
             * @enum {string}
             */
            group: "kpis" | "issues" | "tasks" | "lots" | "receipts";
            /** @description The product's own calls or tables the group was read from, in the product's spelling. */
            readFrom: string[];
            /**
             * Format: date-time
             * @description When the read ended, UTC.
             */
            readAt: string;
            /** @description Null when the group was read; otherwise why not. */
            failure: null | {
                /**
                 * @description no_answer: no answer within 5 seconds; refused: the product answered with an error; not_read: the read failed in Contrast.
                 * @enum {string}
                 */
                reason: "no_answer" | "refused" | "not_read";
                /** @description The product's HTTP status, for refused. */
                httpStatus: number | null;
            };
            /** @description The group kpis: the KPI definitions whose name starts Contrast, in the product's order. */
            kpis?: null | {
                /** @description One per KPI. */
                items: {
                    /** @description The KPI's name in the product. */
                    name: string;
                    /** @description Whether the KPI raises the product's issues. */
                    issueKpi: boolean | null;
                    /** @description The definition's own valueType: percentage or raw. */
                    valueType: string | null;
                    /** @description Whether the product gave the KPI's value. */
                    read: boolean;
                    /** @description The product's own value; for a percentage, its whole number. */
                    value: number | null;
                    /** @description The count the value is worked out from: for a percentage, the records that meet the KPI. */
                    rawValue: number | null;
                    /** @description For a percentage, the records it is counted out of. */
                    baseValue: number | null;
                }[];
            };
            /** @description The group issues: the workspace's decision issues of its current generation, newest first, at most 10. */
            issues?: null | {
                /** @description Decision issues not listed. */
                more: number;
                /** @description Simulated decision issues, which the product does not hold. */
                simulated: number;
                /** @description One per decision issue. */
                items: {
                    /** @description Contrast's id of the decision issue. */
                    decisionIssueId: string;
                    /**
                     * @description What the decision is about.
                     * @enum {string}
                     */
                    about: "shortage" | "humidity";
                    /** @description Contrast's state of the decision issue. */
                    state: string;
                    /** @description The issue's uid in the product; null while it is being raised. */
                    uid: string | null;
                    /** @description The product's status of the issue. */
                    status: string | null;
                    /** @description How the product closed the issue, once it is closed. */
                    resolutionType: string | null;
                    /** @description How the product says the issue was raised: KPI or API. */
                    triggerType: string | null;
                    /** @description The KPI that raised it, for KPI. */
                    triggerObjectId: string | null;
                    /** @description The kind of record the issue is about: Product or Location. */
                    impactedObjectType: string | null;
                    /** @description The record the issue is about, such as PART001. */
                    impactedObjectId: string | null;
                    /** @description The issue's analysis process. */
                    processName: string | null;
                    /** @description The status of the issue's latest analysis in the product. */
                    analysisStatus: string | null;
                    /** @description The decision task's number in the product's worklist. */
                    workflowTaskId: string | null;
                    /**
                     * Format: date-time
                     * @description When the record shown was read; older than the answer when the product did not answer.
                     */
                    readAt: string | null;
                    /** @description Whether this read gave the record shown. False when the product did not answer, or answered with an error, and a record kept from an earlier read is shown: readAt says when that read was made. */
                    answered: boolean;
                }[];
            };
            /** @description The group tasks: the workspace's tasks in the product's worklist, open first, then those completed in the last 24 hours. */
            tasks?: null | {
                /** @description One per task. */
                items: {
                    /** @description The task's number in the product's worklist. */
                    taskId: string;
                    /**
                     * @description What the task asks, as GET /tasks names it.
                     * @enum {string}
                     */
                    kind: "shortage_decision" | "humidity_decision" | "packing" | "inspection";
                    /** @description The task's subject as the product's worklist holds it (%Subject), without the key in brackets that Contrast writes at its end. */
                    title: string;
                    /** @description The product's own status of the task. */
                    state: string;
                    /** @description Whether the task still waits. */
                    open: boolean;
                    /** @description The workflow role that holds it. */
                    role: string;
                    /** @description The action it was answered with. */
                    answer: string | null;
                    /** @description The workflow user who answered it, where the product records one. */
                    userName: string | null;
                    /**
                     * Format: date-time
                     * @description When the product made the task, UTC.
                     */
                    createdAt: string;
                    /**
                     * Format: date-time
                     * @description When the product completed it, UTC.
                     */
                    completedAt: string | null;
                }[];
            };
            /** @description The group lots: the lots the workspace's releases reserved in the product's inventory. */
            lots?: null | {
                /** @description Whether this workspace's releases write the product's reserved quantities. */
                mirrored: boolean;
                /**
                 * @description Why not: practice for a visitor's workspace, off for an install that writes none.
                 * @enum {string|null}
                 */
                why: "practice" | "off" | null;
                /** @description The product's lots that hold a reserved quantity a release of this workspace wrote. */
                lots: number;
                /** @description The sum of their quantityReserved. */
                units: number;
                /** @description Lots not listed. */
                more: number;
                /** @description The lots, at most 100. */
                items: {
                    /** @description The lot's uid in the product. */
                    uid: string;
                    /** @description The ingredient the lot holds. */
                    productId: string;
                    /** @description The lot's quantity in the product. */
                    quantity: number;
                    /** @description Its reserved quantity in the product. */
                    quantityReserved: number;
                }[];
                /** @description Contrast's own active reservations in the current generation on lots the product holds: a supplied lot by its uid, a received lot once Contrast has added it to the product's inventory, by its product uid (contrast- and the lot id with a hyphen for its dot). */
                contrast: {
                    /** @description The lots Contrast's own reservations hold. */
                    lots: number;
                    /** @description The units they hold. */
                    units: number;
                };
            };
            /** @description The group receipts: the lots Contrast added to the product's inventory for the receipts recorded in the workspace, read from SC_Data.ProductInventory, with where each write stands from Contrast_Data.Handoff. */
            receipts?: null | {
                /** @description Whether this workspace's receipts are added to the product's inventory. */
                mirrored: boolean;
                /**
                 * @description Why not: practice for a visitor's workspace, off for an install that writes none.
                 * @enum {string|null}
                 */
                why: "practice" | "off" | null;
                /** @description The lots of this workspace's receipts the product holds now. */
                lots: number;
                /** @description The sum of their quantity. */
                units: number;
                /** @description Each lot the product holds or the current generation's receipts want. */
                items: {
                    /** @description The lot's uid in the product: contrast- and Contrast's lot id with a hyphen for its dot. */
                    uid: string;
                    /** @description The ingredient the lot holds. */
                    productId: string;
                    /** @description The ingredient's name in the product. */
                    partName: string;
                    /** @description The lot's quantity: the product's, or the receipt line's while it is being added. */
                    quantity: number;
                    /**
                     * Format: date
                     * @description The lot's expiry date.
                     */
                    expiryDate: string;
                    /** @description Its reserved quantity: the product's, or Contrast's while it is being added. */
                    reserved: number;
                    /**
                     * @description written: the product holds it as the receipt wants; adding: not yet; removing: a reset took the receipt out of the plan and the product still holds the lot; failed: the last write of a lot still to add failed.
                     * @enum {string}
                     */
                    state: "written" | "adding" | "removing" | "failed";
                    /** @description For failed, what the product or Contrast answered; null otherwise. */
                    message: string | null;
                    /** @description For failed, whether Contrast tries the write again; false otherwise. */
                    again: boolean;
                }[];
            };
            context: components["schemas"]["Context"];
        };
    };
    responses: {
        /** @description The call is taken and its work goes on. The answer holds the operation; ask GET /operations/{operationId}, the address in Location, until it has ended. */
        Accepted: {
            headers: {
                Location: components["headers"]["Location"];
                "X-Correlation-Id": components["headers"]["XCorrelationId"];
                "Idempotency-Replayed": components["headers"]["IdempotencyReplayed"];
                [name: string]: unknown;
            };
            content: {
                "application/json": components["schemas"]["OperationEnvelope"];
            };
        };
        /** @description Nothing has changed since the answer whose ETag was sent in If-None-Match. No body. */
        NotModified: {
            headers: {
                [name: string]: unknown;
            };
            content?: never;
        };
        /** @description The request is not valid. bad_request names the field at fault in details.field and why in details.reason. idempotency_key_required: the Idempotency-Key header is missing. */
        BadRequest: {
            headers: {
                [name: string]: unknown;
            };
            content: {
                "application/json": components["schemas"]["Error"];
            };
        };
        /** @description The request is not valid: bad_request, which names the parameter at fault in details.field and why in details.reason. */
        BadRequestRead: {
            headers: {
                [name: string]: unknown;
            };
            content: {
                /**
                 * @example {
                 *       "code": "bad_request",
                 *       "message": "The parameter quantity must be a whole number from 1 to 1000000.",
                 *       "correlationId": "c-3f9a0c1d2e4b5a6978123abc",
                 *       "details": {
                 *         "field": "quantity",
                 *         "reason": "out_of_range"
                 *       }
                 *     }
                 */
                "application/json": components["schemas"]["Error"];
            };
        };
        /** @description Only on the public demo: this browser has no visit yet, or its visit is no longer known. POST /workspace starts one. */
        VisitorRequired: {
            headers: {
                [name: string]: unknown;
            };
            content: {
                /**
                 * @example {
                 *       "code": "visitor_required",
                 *       "message": "Open the demo page first to get a workspace.",
                 *       "correlationId": "c-3f9a0c1d2e4b5a6978123abc"
                 *     }
                 */
                "application/json": components["schemas"]["Error"];
            };
        };
        /** @description csrf: the header X-Contrast-Request: 1 is missing. read_only: on the public demo, the shared base workspace cannot be changed, and the humidity decision belongs to the install. */
        Forbidden: {
            headers: {
                [name: string]: unknown;
            };
            content: {
                "application/json": components["schemas"]["Error"];
            };
        };
        /** @description Nothing by that name: an unknown address or id, an id of another workspace, or a scenario this install does not offer. */
        NotFound: {
            headers: {
                [name: string]: unknown;
            };
            content: {
                /**
                 * @example {
                 *       "code": "not_found",
                 *       "message": "No such order in this workspace.",
                 *       "correlationId": "c-3f9a0c1d2e4b5a6978123abc"
                 *     }
                 */
                "application/json": components["schemas"]["Error"];
            };
        };
        /** @description The request is well formed but does not fit the workspace as it is now. code says why, and currentRevision is the workspace's revision now. idempotency_conflict: this Idempotency-Key was already used for a different request. generation_ended: the workspace was reset since. plan_changed: the plan changed; read again. run_active: a run of this workspace in Supply Chain Orchestrator is still going; details.runId names it. The other codes belong to the call and are named in its rules. For stale_preview, each item of details.changes is {orderId, change, before, after}, change one of state_changed, picks_changed, no_longer_open and rules_changed; rules_changed has orderId null and the old and new rulesHash as before and after. */
        Conflict: {
            headers: {
                [name: string]: unknown;
            };
            content: {
                "application/json": components["schemas"]["Error"];
            };
        };
        /** @description The read no longer fits the workspace as it is now; currentRevision is the workspace's revision now. plan_changed: the plan changed while the answer was built, or the cursor or planId sent belongs to an earlier plan; details.currentPlanId names the current one, and the read is made again. generation_ended: the workspace was reset since; details.currentGeneration names the current generation. */
        ConflictRead: {
            headers: {
                [name: string]: unknown;
            };
            content: {
                "application/json": components["schemas"]["Error"];
            };
        };
        /** @description Only on the public demo: workspace_expired, the visitor's workspace has ended. POST /workspace starts a new visit. */
        Gone: {
            headers: {
                [name: string]: unknown;
            };
            content: {
                /**
                 * @example {
                 *       "code": "workspace_expired",
                 *       "message": "This demo workspace has expired; reload to start a new one.",
                 *       "correlationId": "c-3f9a0c1d2e4b5a6978123abc"
                 *     }
                 */
                "application/json": components["schemas"]["Error"];
            };
        };
        /** @description The body is larger than the install allows (65,536 bytes by default). */
        TooLarge: {
            headers: {
                [name: string]: unknown;
            };
            content: {
                "application/json": components["schemas"]["Error"];
            };
        };
        /** @description data_error: the data breaks a rule the plan needs. details.errors lists every fault, each with the table, the row's id, the field and the value at fault. */
        DataError: {
            headers: {
                [name: string]: unknown;
            };
            content: {
                "application/json": components["schemas"]["DataErrorBody"];
            };
        };
        /** @description Too many requests in a minute (rate_limited, with details.limit and details.windowSeconds) or a limit of the public demo reached (quota_exceeded, with the limit's name in details.limit and its value in details.value; at one address's share of a limit every visitor shares, details.scope is address and details.value the share). Retry-After says how long to wait. */
        TooMany: {
            headers: {
                "Retry-After": components["headers"]["RetryAfter"];
                "RateLimit-Limit": components["headers"]["RateLimitLimit"];
                "RateLimit-Remaining": components["headers"]["RateLimitRemaining"];
                "RateLimit-Reset": components["headers"]["RateLimitReset"];
                [name: string]: unknown;
            };
            content: {
                "application/json": components["schemas"]["TooManyBody"];
            };
        };
        /** @description server_error: something went wrong on the server. The message says no more; the instance's log has the cause under the correlationId. */
        ServerError: {
            headers: {
                [name: string]: unknown;
            };
            content: {
                "application/json": components["schemas"]["Error"];
            };
        };
        /** @description product_call_failed: Supply Chain Orchestrator did not answer, or answered with an error. Nothing was changed; try again. */
        BadGateway: {
            headers: {
                [name: string]: unknown;
            };
            content: {
                "application/json": components["schemas"]["Error"];
            };
        };
        /** @description Try again shortly; Retry-After says when. workspace_busy: another change to the workspace is under way. not_ready: Contrast is still starting or a readiness check fails (details.failedChecks). production_stopped: Supply Chain Orchestrator's production is stopped, which stops the calls that need it. product_busy: Supply Chain Orchestrator holds all the runs the instance allows at once (details.activeRuns and details.cap); Retry-After is 15. */
        Unavailable: {
            headers: {
                "Retry-After": components["headers"]["RetryAfter"];
                [name: string]: unknown;
            };
            content: {
                "application/json": components["schemas"]["Error"];
            };
        };
    };
    parameters: {
        /** @description Which prepared day to work on: friday (the default) or monday. monday answers 404 not_found unless the install offers it. base, the shared workspace of the public demo, cannot be changed: 403 read_only on the demo, 400 bad_request on an install of your own. */
        Scenario: "friday" | "monday" | "base";
        /** @description Which prepared day to read: friday (the default) or monday; on the public demo also base, the shared workspace. monday answers 404 not_found unless the install offers it; base on an install of your own answers 400 bad_request. */
        ScenarioGet: "friday" | "monday" | "base";
        /**
         * @description The humidity decision's id: humidityDecision.decisionIssueId of GET /weather/status. A shortage's di- id answers 400 bad_request.
         * @example dh-1-ex-fixture-2026121103
         */
        HumidityDecisionIssueId: string;
        /** @description Send the value 1 with every call that changes something. Without it the call answers 403 csrf. */
        ContrastRequest: "1";
        /** @description A new UUID (version 4, lower case) for each change. The same request sent again with the same key gets the first answer again and changes nothing twice; only a success is kept for its key. Without it the call answers 400 idempotency_key_required. */
        IdempotencyKey: string;
        /** @description An id of your own for this request: 8 to 64 letters, digits, dots, underscores or hyphens. The answer and the instance's log carry it; one is made when none is sent. */
        CorrelationId: string;
        /** @description The workspace's generation you believe current. When the workspace was reset since, the call answers 409 generation_ended, so a change is never made on a workspace other than the one you read. */
        Generation: number;
        /** @description The ETag of an earlier answer. While nothing has changed the call answers 304 with no body. */
        IfNoneMatch: string;
        /** @description The nextCursor of the page before, to get the page after it. */
        Cursor: string;
        /**
         * @description An order's id: the orderId of a row of GET /board.
         * @example ee05a91c-f442-4a86-847b-0d0cd7c277d9
         */
        OrderId: components["schemas"]["Uuid"];
        /**
         * @description A release's id, from POST /releases or GET /releases. There is none until orders are released; the first of a first start is rel-1-1.
         * @example rel-1-1
         */
        ReleaseId: string;
        /**
         * @description A shortage's id, from GET /shortages. Ids change at a reset: se-1-PART001-1 becomes se-2-PART001-1.
         * @example se-1-PART001-1
         */
        EpisodeId: string;
        /**
         * @description A shipment's id, from the shipments of GET /shortages/{episodeId} or of an order's evidence.
         * @example a91f55ee-528e-43a5-9dfc-97b445ea05e6
         */
        ShipmentId: components["schemas"]["Uuid"];
        /** @description Another decision of the same shortage, by its id; the shortage's current one when left out. */
        DecisionIssueIdQuery: string;
    };
    requestBodies: never;
    headers: {
        /** @description The request's correlation id, as sent or minted by the server; on every answer. */
        XCorrelationId: string;
        /** @description Quoted "<planId>.<revision>" of the workspace. */
        ETag: string;
        /** @description Quoted "<planId>.<revision>.<digest>", the workspace's current plan and revision and the first 16 hexadecimal characters of the SHA-256 of the body, the whole body on the board, an order's evidence, a part, the next lot and a shipment, and the body without its context on the workspace, the releases, the shortages, the audit trail and the workflow tasks. The body holds more than the plan (episodes, effects, product names, free quantities), which can change while the plan and the revision stay; the digest changes with it, so a matching If-None-Match means the body is the same. */
        ETagBody: string;
        Location: string;
        /** @description Whole seconds, set from the error code: 1 for workspace_busy, the seconds to the end of the UTC minute for rate_limited, 5 for not_ready and production_stopped, and for quota_exceeded by limit the seconds to the next 00:00 UTC, 3600 or 300. */
        RetryAfter: number;
        IdempotencyReplayed: "true";
        RateLimitLimit: number;
        RateLimitRemaining: number;
        RateLimitReset: number;
    };
    pathItems: never;
};
export type $defs = Record<string, never>;
export interface operations {
    getLive: {
        parameters: {
            query?: never;
            header?: never;
            path?: never;
            cookie?: never;
        };
        requestBody?: never;
        responses: {
            /** @description The API answers. */
            200: {
                headers: {
                    "X-Correlation-Id": components["headers"]["XCorrelationId"];
                    [name: string]: unknown;
                };
                content: {
                    /**
                     * @example {
                     *       "state": "ok",
                     *       "version": "1.0.0",
                     *       "build": {
                     *         "commit": "442ce0cb25a9a43fecf58c593fad82a0086a7901",
                     *         "tag": null,
                     *         "summary": "Built from commit 442ce0cb25a9."
                     *       }
                     *     }
                     */
                    "application/json": components["schemas"]["Live"];
                };
            };
        };
    };
    getReady: {
        parameters: {
            query?: never;
            header?: never;
            path?: never;
            cookie?: never;
        };
        requestBody?: never;
        responses: {
            /** @description Ready: every check passes. */
            200: {
                headers: {
                    "X-Correlation-Id": components["headers"]["XCorrelationId"];
                    [name: string]: unknown;
                };
                content: {
                    "application/json": components["schemas"]["Ready"];
                };
            };
            /** @description Not ready. The same body, with state not_ready and the failing checks. */
            503: {
                headers: {
                    [name: string]: unknown;
                };
                content: {
                    /**
                     * @example {
                     *       "state": "not_ready",
                     *       "version": "1.0.0",
                     *       "build": {
                     *         "commit": null,
                     *         "tag": null,
                     *         "summary": "Built from a copy that names no commit or tag."
                     *       },
                     *       "checkedAt": "2026-12-11T14:05:02Z",
                     *       "stages": [
                     *         {
                     *           "stage": "instance",
                     *           "state": "done"
                     *         },
                     *         {
                     *           "stage": "ipm",
                     *           "state": "done"
                     *         },
                     *         {
                     *           "stage": "code",
                     *           "state": "done"
                     *         },
                     *         {
                     *           "stage": "data",
                     *           "state": "done"
                     *         },
                     *         {
                     *           "stage": "workspace",
                     *           "state": "done"
                     *         },
                     *         {
                     *           "stage": "product_loop",
                     *           "state": "done"
                     *         }
                     *       ],
                     *       "checks": [
                     *         {
                     *           "id": "data",
                     *           "state": "pass",
                     *           "detail": "Snapshot loaded and counted.",
                     *           "figures": {
                     *             "Location": 17,
                     *             "Carrier": 3,
                     *             "Product": 24,
                     *             "Customer": 10,
                     *             "Supplier": 6,
                     *             "InventoryThreshold": 24,
                     *             "ProductInventory": 120,
                     *             "SalesOrder": 3620,
                     *             "SalesOrderLine": 7161,
                     *             "SalesShipment": 4204,
                     *             "SalesShipmentLine": 6625,
                     *             "PurchaseOrder": 1510,
                     *             "PurchaseOrderLine": 2974,
                     *             "SupplyShipment": 1777,
                     *             "SupplyShipmentLine": 2786,
                     *             "DemandPlan": 38,
                     *             "BOM": 39
                     *           }
                     *         },
                     *         {
                     *           "id": "python",
                     *           "state": "pass",
                     *           "detail": "Engine 1.0.0 self-test passed.",
                     *           "figures": {
                     *             "engineVersion": "1.0.0",
                     *             "selfTestMs": 41
                     *           }
                     *         },
                     *         {
                     *           "id": "plan",
                     *           "state": "pass",
                     *           "detail": "Base plan pl-1-1 is current.",
                     *           "figures": {
                     *             "openOrders": 504,
                     *             "planOpenOrders": 504
                     *           }
                     *         },
                     *         {
                     *           "id": "bi",
                     *           "state": "pass",
                     *           "detail": "Cubes, KPIs and dashboard present.",
                     *           "figures": {
                     *             "deliveredShipments": 1667,
                     *             "kpis": 7
                     *           }
                     *         },
                     *         {
                     *           "id": "production",
                     *           "state": "fail",
                     *           "detail": "Supply Chain Orchestrator's production SC.Core.BP.SCDefaultProduction is not running: start Contrast again, and the instance starts it.",
                     *           "figures": {
                     *             "running": false,
                     *             "itemsRunning": 0,
                     *             "analysisIntervalSeconds": 2
                     *           }
                     *         },
                     *         {
                     *           "id": "handoffs",
                     *           "state": "pass",
                     *           "detail": "No failed hand-offs.",
                     *           "figures": {
                     *             "queued": 0,
                     *             "running": 0,
                     *             "failed": 0,
                     *             "oldestQueuedSeconds": 0
                     *           }
                     *         },
                     *         {
                     *           "id": "mode",
                     *           "state": "pass",
                     *           "detail": "Demo mode, rules.",
                     *           "figures": {
                     *             "licenceUnits": 2,
                     *             "databaseMb": 102
                     *           },
                     *           "mode": {
                     *             "demo": true,
                     *             "aiMode": "rules",
                     *             "aiFallbackReason": "no_key",
                     *             "issueRoute": "kpi",
                     *             "visitorIssues": "product",
                     *             "reservationMirror": true,
                     *             "packingRoute": "workflow",
                     *             "scenarios": [
                     *               "friday"
                     *             ],
                     *             "testMode": false,
                     *             "changedSwitches": [],
                     *             "unknownSettings": []
                     *           }
                     *         }
                     *       ]
                     *     }
                     */
                    "application/json": components["schemas"]["Ready"];
                };
            };
        };
    };
    getWorkspace: {
        parameters: {
            query?: {
                /** @description Which prepared day to read: friday (the default) or monday; on the public demo also base, the shared workspace. monday answers 404 not_found unless the install offers it; base on an install of your own answers 400 bad_request. */
                scenario?: components["parameters"]["ScenarioGet"];
            };
            header?: {
                /** @description An id of your own for this request: 8 to 64 letters, digits, dots, underscores or hyphens. The answer and the instance's log carry it; one is made when none is sent. */
                "X-Correlation-Id"?: components["parameters"]["CorrelationId"];
                /** @description The ETag of an earlier answer. While nothing has changed the call answers 304 with no body. */
                "If-None-Match"?: components["parameters"]["IfNoneMatch"];
            };
            path?: never;
            cookie?: never;
        };
        requestBody?: never;
        responses: {
            /** @description The workspace. The example is a visitor's monday workspace on a demo that offers monday. */
            200: {
                headers: {
                    ETag: components["headers"]["ETagBody"];
                    "X-Correlation-Id": components["headers"]["XCorrelationId"];
                    [name: string]: unknown;
                };
                content: {
                    /**
                     * @example {
                     *       "context": {
                     *         "workspaceId": "v-5f0c9a1e77b2d340-monday",
                     *         "kind": "visitor",
                     *         "scenario": "monday",
                     *         "state": "active",
                     *         "generation": 1,
                     *         "revision": 1,
                     *         "planId": "pl-1-1",
                     *         "planRevision": 1,
                     *         "planningDate": "2026-12-14",
                     *         "rulesHash": "1a2b3c4d5e6f708192a3b4c5d6e7f8091a2b3c4d5e6f708192a3b4c5d6e7f809",
                     *         "snapshotId": "crunchco-2026-12-11",
                     *         "readOnly": false,
                     *         "expiresAt": "2026-12-12T10:00:00Z"
                     *       },
                     *       "mode": "demo",
                     *       "scenarios": [
                     *         "friday",
                     *         "monday"
                     *       ],
                     *       "rules": {
                     *         "priorityRule": "committed_placed_id",
                     *         "shelfLifeDays": 21,
                     *         "shelfLifeLastDay": "too_soon",
                     *         "overdueBasis": "past_committed",
                     *         "timeZone": "America/New_York",
                     *         "boundaryForPlanningDate": "2027-01-04",
                     *         "engineVersion": "1.0.0"
                     *       },
                     *       "ai": {
                     *         "effectiveMode": "rules",
                     *         "fallbackReason": "no_key",
                     *         "preference": "live"
                     *       },
                     *       "humidity": {
                     *         "source": "fixture",
                     *         "freshness": "replay",
                     *         "threshold": 80,
                     *         "minHours": 3,
                     *         "latestReading": {
                     *           "observedAt": "2026-12-11T13:00:00Z",
                     *           "relativeHumidity": 80
                     *         },
                     *         "episode": {
                     *           "exposureEpisodeId": "ex-fixture-2026121103",
                     *           "state": "active",
                     *           "startedAt": "2026-12-11T03:00:00Z",
                     *           "endedAt": null,
                     *           "hours": 11,
                     *           "peak": 86,
                     *           "peakAt": "2026-12-11T11:00:00Z"
                     *         },
                     *         "humidityIssue": {
                     *           "uid": "CONTRAST-H-7c1e04ab-1-ex-fixture-2026121103",
                     *           "status": "workflow"
                     *         },
                     *         "humidityDecision": {
                     *           "decisionIssueId": "dh-1-ex-fixture-2026121103",
                     *           "state": "awaiting_decision",
                     *           "options": [
                     *             {
                     *               "optionId": "inspect",
                     *               "letter": "A"
                     *             },
                     *             {
                     *               "optionId": "dismiss",
                     *               "letter": "B"
                     *             }
                     *           ],
                     *           "chosen": null,
                     *           "readOnly": true,
                     *           "route": "api",
                     *           "workflowTaskId": "83",
                     *           "failureCause": null
                     *         },
                     *         "expected": {
                     *           "with": {
                     *             "CONTRAST_HUMIDITY_THRESHOLD_PCT": 80,
                     *             "CONTRAST_HUMIDITY_MIN_HOURS": 3
                     *           },
                     *           "exposureEpisodes": [
                     *             {
                     *               "id": "ex-fixture-2026121103",
                     *               "firstHourAt": "2026-12-11T03:00:00Z",
                     *               "lastHourAt": "2026-12-11T13:00:00Z",
                     *               "hours": 11,
                     *               "peakPct": 86,
                     *               "state": "active"
                     *             }
                     *           ],
                     *           "decision": {
                     *             "issues": 1,
                     *             "options": [
                     *               "inspect",
                     *               "dismiss"
                     *             ],
                     *             "afterInspect": "one open task in the worklist of the role ContrastInspectors"
                     *           }
                     *         },
                     *         "fixtureWindow": {
                     *           "recordedFirst": "2026-11-13T14:00:00Z",
                     *           "recordedLast": "2026-11-15T13:00:00Z",
                     *           "shownFirst": "2026-12-09T14:00:00Z",
                     *           "shownLast": "2026-12-11T13:00:00Z"
                     *         },
                     *         "label": "replay_labelled_fixture",
                     *         "readings": [
                     *           {
                     *             "observedAt": "2026-12-09T14:00:00Z",
                     *             "relativeHumidity": 71
                     *           },
                     *           {
                     *             "observedAt": "2026-12-11T13:00:00Z",
                     *             "relativeHumidity": 80
                     *           }
                     *         ],
                     *         "episodesInWindow": 1,
                     *         "location": {
                     *           "locationId": "LOC-WARE-001",
                     *           "name": "CrunchCo Distribution Center",
                     *           "city": "Harrisburg",
                     *           "state": "PA"
                     *         },
                     *         "sourceFacts": {
                     *           "recordedBy": "Open-Meteo archive API",
                     *           "measure": "relative_humidity_2m",
                     *           "modelled": true,
                     *           "fetchedOn": "2026-11-27",
                     *           "credit": "Weather data by Open-Meteo.com",
                     *           "readFrom": "http://weather/fixture.json",
                     *           "readAt": "2026-12-11T09:41:00Z"
                     *         },
                     *         "fetchFailure": null
                     *       },
                     *       "switches": [],
                     *       "simulatedEvents": [
                     *         {
                     *           "receiptId": "rc-1-1",
                     *           "kind": "simulated",
                     *           "shipmentId": "d9882c88-e199-4d8b-a7c6-42243814230c",
                     *           "receivedDate": "2026-12-12",
                     *           "lines": [
                     *             {
                     *               "partId": "PART001",
                     *               "quantity": 440,
                     *               "expiryDate": "2028-12-31"
                     *             },
                     *             {
                     *               "partId": "PART002",
                     *               "quantity": 370,
                     *               "expiryDate": "2027-03-31"
                     *             },
                     *             {
                     *               "partId": "PART015",
                     *               "quantity": 60,
                     *               "expiryDate": "2027-03-31"
                     *             }
                     *           ]
                     *         }
                     *       ],
                     *       "startOrderId": "ee05a91c-f442-4a86-847b-0d0cd7c277d9",
                     *       "links": {
                     *         "lotApiExample": "/contrast/api/v1/lots/next?part=PART004&quantity=1",
                     *         "biDashboard": null,
                     *         "worklist": null
                     *       },
                     *       "limits": {
                     *         "issuesUsed": 0,
                     *         "issuesAllowed": 6
                     *       },
                     *       "notices": [
                     *         "friday_snapshot",
                     *         "material_ready_not_a_promise",
                     *         "expected_not_stock",
                     *         "priority_rule"
                     *       ],
                     *       "parts": [
                     *         {
                     *           "partId": "PART001",
                     *           "partName": "Candy Canes (12 ct)"
                     *         },
                     *         {
                     *           "partId": "PART002",
                     *           "partName": "Peppermint Bark (8 oz)"
                     *         },
                     *         {
                     *           "partId": "PART003",
                     *           "partName": "Butter Sugar Cookies (12 ct)"
                     *         },
                     *         {
                     *           "partId": "PART004",
                     *           "partName": "Gingerbread Cookies (10 ct)"
                     *         },
                     *         {
                     *           "partId": "PART005",
                     *           "partName": "Gingerbread House Kit"
                     *         },
                     *         {
                     *           "partId": "PART006",
                     *           "partName": "Shortbread Tin"
                     *         },
                     *         {
                     *           "partId": "PART007",
                     *           "partName": "Milk Chocolate Truffles (12 ct)"
                     *         },
                     *         {
                     *           "partId": "PART008",
                     *           "partName": "Dark Chocolate Santas"
                     *         },
                     *         {
                     *           "partId": "PART009",
                     *           "partName": "Hot Cocoa Mix (6 pk)"
                     *         },
                     *         {
                     *           "partId": "PART010",
                     *           "partName": "Roasted Cinnamon Almonds (8 oz)"
                     *         },
                     *         {
                     *           "partId": "PART011",
                     *           "partName": "Honey Roasted Cashews (8 oz)"
                     *         },
                     *         {
                     *           "partId": "PART012",
                     *           "partName": "Mixed Holiday Nuts (16 oz)"
                     *         },
                     *         {
                     *           "partId": "PART013",
                     *           "partName": "Caramel Popcorn Tin"
                     *         },
                     *         {
                     *           "partId": "PART014",
                     *           "partName": "Cranberry Granola Bars (6 ct)"
                     *         },
                     *         {
                     *           "partId": "PART015",
                     *           "partName": "Chocolate Covered Pretzels (8 oz)"
                     *         },
                     *         {
                     *           "partId": "PART016",
                     *           "partName": "Gift Basket & Wrap Set"
                     *         }
                     *       ]
                     *     }
                     */
                    "application/json": components["schemas"]["WorkspaceInfo"];
                };
            };
            304: components["responses"]["NotModified"];
            400: components["responses"]["BadRequestRead"];
            401: components["responses"]["VisitorRequired"];
            404: components["responses"]["NotFound"];
            410: components["responses"]["Gone"];
            429: components["responses"]["TooMany"];
            500: components["responses"]["ServerError"];
            503: components["responses"]["Unavailable"];
        };
    };
    createWorkspace: {
        parameters: {
            query?: never;
            header: {
                /** @description Send the value 1 with every call that changes something. Without it the call answers 403 csrf. */
                "X-Contrast-Request": components["parameters"]["ContrastRequest"];
                /** @description An id of your own for this request: 8 to 64 letters, digits, dots, underscores or hyphens. The answer and the instance's log carry it; one is made when none is sent. */
                "X-Correlation-Id"?: components["parameters"]["CorrelationId"];
            };
            path?: never;
            cookie?: never;
        };
        /** @description No body, or {}. */
        requestBody?: {
            content: {
                "application/json": components["schemas"]["Empty"];
            };
        };
        responses: {
            /** @description The workspace was already there: an earlier visit on the demo, or an install of your own. */
            200: {
                headers: {
                    [name: string]: unknown;
                };
                content: {
                    /**
                     * @example {
                     *       "created": false,
                     *       "visitorId": "5f0c9a1e77b2d340",
                     *       "context": {
                     *         "workspaceId": "v-5f0c9a1e77b2d340-friday",
                     *         "kind": "visitor",
                     *         "scenario": "friday",
                     *         "state": "active",
                     *         "generation": 1,
                     *         "revision": 2,
                     *         "planId": "pl-1-3",
                     *         "planRevision": 3,
                     *         "planningDate": "2026-12-11",
                     *         "rulesHash": "9f2c4a7e0b1d3c5f6a8e9d0c1b2a3f4e5d6c7b8a9f0e1d2c3b4a5f6e7d8c9b0a",
                     *         "snapshotId": "crunchco-2026-12-11",
                     *         "readOnly": false,
                     *         "expiresAt": "2026-12-12T10:04:00Z"
                     *       }
                     *     }
                     */
                    "application/json": components["schemas"]["WorkspaceCreated"];
                };
            };
            /** @description A visit was started on the demo, and its workspace made. */
            201: {
                headers: {
                    /** @description contrast_visitor=<43 base64url characters>; HttpOnly; SameSite=Strict; Path=/contrast/; Max-Age=604800; Secure exactly in demo mode (CONTRAST_DEMO=1) */
                    "Set-Cookie"?: string;
                    "X-Correlation-Id": components["headers"]["XCorrelationId"];
                    [name: string]: unknown;
                };
                content: {
                    /**
                     * @example {
                     *       "created": true,
                     *       "visitorId": "5f0c9a1e77b2d340",
                     *       "context": {
                     *         "workspaceId": "v-5f0c9a1e77b2d340-friday",
                     *         "kind": "visitor",
                     *         "scenario": "friday",
                     *         "state": "active",
                     *         "generation": 1,
                     *         "revision": 0,
                     *         "planId": "pl-1-1",
                     *         "planRevision": 1,
                     *         "planningDate": "2026-12-11",
                     *         "rulesHash": "9f2c4a7e0b1d3c5f6a8e9d0c1b2a3f4e5d6c7b8a9f0e1d2c3b4a5f6e7d8c9b0a",
                     *         "snapshotId": "crunchco-2026-12-11",
                     *         "readOnly": false,
                     *         "expiresAt": "2026-12-12T10:00:00Z"
                     *       }
                     *     }
                     */
                    "application/json": components["schemas"]["WorkspaceCreated"];
                };
            };
            400: components["responses"]["BadRequest"];
            403: components["responses"]["Forbidden"];
            413: components["responses"]["TooLarge"];
            /** @description The demo takes no new visit now: quota_exceeded, with details.limit visitors, new_visitors or storage. */
            429: {
                headers: {
                    "Retry-After": components["headers"]["RetryAfter"];
                    [name: string]: unknown;
                };
                content: {
                    "application/json": components["schemas"]["TooManyBody"];
                };
            };
            500: components["responses"]["ServerError"];
            503: components["responses"]["Unavailable"];
        };
    };
    resetWorkspace: {
        parameters: {
            query?: {
                /** @description Which prepared day to work on: friday (the default) or monday. monday answers 404 not_found unless the install offers it. base, the shared workspace of the public demo, cannot be changed: 403 read_only on the demo, 400 bad_request on an install of your own. */
                scenario?: components["parameters"]["Scenario"];
            };
            header: {
                /** @description Send the value 1 with every call that changes something. Without it the call answers 403 csrf. */
                "X-Contrast-Request": components["parameters"]["ContrastRequest"];
                /** @description A new UUID (version 4, lower case) for each change. The same request sent again with the same key gets the first answer again and changes nothing twice; only a success is kept for its key. Without it the call answers 400 idempotency_key_required. */
                "Idempotency-Key": components["parameters"]["IdempotencyKey"];
                /** @description The workspace's generation you believe current. When the workspace was reset since, the call answers 409 generation_ended, so a change is never made on a workspace other than the one you read. */
                "X-Contrast-Generation"?: components["parameters"]["Generation"];
                /** @description An id of your own for this request: 8 to 64 letters, digits, dots, underscores or hyphens. The answer and the instance's log carry it; one is made when none is sent. */
                "X-Correlation-Id"?: components["parameters"]["CorrelationId"];
            };
            path?: never;
            cookie?: never;
        };
        /** @description No body, or {}. */
        requestBody?: {
            content: {
                "application/json": components["schemas"]["Empty"];
            };
        };
        responses: {
            /** @description The workspace was reset. */
            200: {
                headers: {
                    "X-Correlation-Id": components["headers"]["XCorrelationId"];
                    "Idempotency-Replayed": components["headers"]["IdempotencyReplayed"];
                    [name: string]: unknown;
                };
                content: {
                    /**
                     * @example {
                     *       "context": {
                     *         "workspaceId": "v-5f0c9a1e77b2d340-friday",
                     *         "kind": "visitor",
                     *         "scenario": "friday",
                     *         "state": "active",
                     *         "generation": 2,
                     *         "revision": 0,
                     *         "planId": "pl-2-1",
                     *         "planRevision": 1,
                     *         "planningDate": "2026-12-11",
                     *         "rulesHash": "9f2c4a7e0b1d3c5f6a8e9d0c1b2a3f4e5d6c7b8a9f0e1d2c3b4a5f6e7d8c9b0a",
                     *         "snapshotId": "crunchco-2026-12-11",
                     *         "readOnly": false,
                     *         "expiresAt": "2026-12-12T10:00:00Z"
                     *       },
                     *       "previousGeneration": 1,
                     *       "cleanupOperation": {
                     *         "operationId": "op-2-1",
                     *         "kind": "reset",
                     *         "state": "running",
                     *         "subject": {
                     *           "type": "workspace",
                     *           "id": "v-5f0c9a1e77b2d340-friday"
                     *         },
                     *         "step": null,
                     *         "createdAt": "2026-12-11T14:10:00Z",
                     *         "updatedAt": "2026-12-11T14:10:00Z",
                     *         "deadlineAt": null,
                     *         "pollAfterSeconds": 1,
                     *         "result": null,
                     *         "error": null,
                     *         "correlationId": "c-3f9a0c1d2e4b5a6978123abc"
                     *       }
                     *     }
                     */
                    "application/json": components["schemas"]["ResetResponse"];
                };
            };
            400: components["responses"]["BadRequest"];
            401: components["responses"]["VisitorRequired"];
            403: components["responses"]["Forbidden"];
            404: components["responses"]["NotFound"];
            409: components["responses"]["Conflict"];
            410: components["responses"]["Gone"];
            413: components["responses"]["TooLarge"];
            429: components["responses"]["TooMany"];
            500: components["responses"]["ServerError"];
            503: components["responses"]["Unavailable"];
        };
    };
    getBoard: {
        parameters: {
            query?: {
                /** @description Which prepared day to read: friday (the default) or monday; on the public demo also base, the shared workspace. monday answers 404 not_found unless the install offers it; base on an install of your own answers 400 bad_request. */
                scenario?: components["parameters"]["ScenarioGet"];
                /** @description Which tab's orders to list; due_now when left out. */
                tab?: components["schemas"]["BoardTab"];
                /** @description Only the orders in this state. */
                state?: components["schemas"]["OrderState"];
                /** @description Only the orders this ingredient stops. */
                blockedBy?: components["schemas"]["PartId"];
                /** @description An order's id: the page that holds it is returned, starting two rows before it. Not together with cursor. */
                around?: components["schemas"]["Uuid"];
                /** @description How many orders one page holds. */
                limit?: number;
                /** @description The nextCursor of the page before, to get the page after it. */
                cursor?: components["parameters"]["Cursor"];
            };
            header?: {
                /** @description An id of your own for this request: 8 to 64 letters, digits, dots, underscores or hyphens. The answer and the instance's log carry it; one is made when none is sent. */
                "X-Correlation-Id"?: components["parameters"]["CorrelationId"];
                /** @description The ETag of an earlier answer. While nothing has changed the call answers 304 with no body. */
                "If-None-Match"?: components["parameters"]["IfNoneMatch"];
            };
            path?: never;
            cookie?: never;
        };
        requestBody?: never;
        responses: {
            /** @description The board, from the current plan. */
            200: {
                headers: {
                    ETag: components["headers"]["ETagBody"];
                    "X-Correlation-Id": components["headers"]["XCorrelationId"];
                    [name: string]: unknown;
                };
                content: {
                    /**
                     * @example {
                     *       "context": {
                     *         "workspaceId": "v-5f0c9a1e77b2d340-friday",
                     *         "kind": "visitor",
                     *         "scenario": "friday",
                     *         "state": "active",
                     *         "generation": 1,
                     *         "revision": 0,
                     *         "planId": "pl-1-1",
                     *         "planRevision": 1,
                     *         "planningDate": "2026-12-11",
                     *         "rulesHash": "9f2c4a7e0b1d3c5f6a8e9d0c1b2a3f4e5d6c7b8a9f0e1d2c3b4a5f6e7d8c9b0a",
                     *         "snapshotId": "crunchco-2026-12-11",
                     *         "readOnly": false,
                     *         "expiresAt": "2026-12-12T10:00:00Z"
                     *       },
                     *       "summary": {
                     *         "openOrders": 504,
                     *         "openBaskets": 916,
                     *         "byState": {
                     *           "ready": {
                     *             "orders": 173,
                     *             "baskets": 231
                     *           },
                     *           "short": {
                     *             "orders": 139,
                     *             "baskets": 305
                     *           },
                     *           "no_lasting_stock": {
                     *             "orders": 192,
                     *             "baskets": 380
                     *           },
                     *           "released": {
                     *             "orders": 0,
                     *             "baskets": 0
                     *           }
                     *         },
                     *         "dueGroups": [
                     *           {
                     *             "group": "overdue",
                     *             "orders": 82,
                     *             "baskets": 96,
                     *             "ready": {
                     *               "orders": 82,
                     *               "baskets": 96
                     *             },
                     *             "short": {
                     *               "orders": 0,
                     *               "baskets": 0
                     *             },
                     *             "no_lasting_stock": {
                     *               "orders": 0,
                     *               "baskets": 0
                     *             },
                     *             "released": {
                     *               "orders": 0,
                     *               "baskets": 0
                     *             }
                     *           },
                     *           {
                     *             "group": "today",
                     *             "orders": 15,
                     *             "baskets": 24,
                     *             "ready": {
                     *               "orders": 12,
                     *               "baskets": 20
                     *             },
                     *             "short": {
                     *               "orders": 3,
                     *               "baskets": 4
                     *             },
                     *             "no_lasting_stock": {
                     *               "orders": 0,
                     *               "baskets": 0
                     *             },
                     *             "released": {
                     *               "orders": 0,
                     *               "baskets": 0
                     *             }
                     *           },
                     *           {
                     *             "group": "next_7_days",
                     *             "orders": 84,
                     *             "baskets": 154,
                     *             "ready": {
                     *               "orders": 36,
                     *               "baskets": 51
                     *             },
                     *             "short": {
                     *               "orders": 48,
                     *               "baskets": 103
                     *             },
                     *             "no_lasting_stock": {
                     *               "orders": 0,
                     *               "baskets": 0
                     *             },
                     *             "released": {
                     *               "orders": 0,
                     *               "baskets": 0
                     *             }
                     *           },
                     *           {
                     *             "group": "later",
                     *             "orders": 323,
                     *             "baskets": 642,
                     *             "ready": {
                     *               "orders": 43,
                     *               "baskets": 64
                     *             },
                     *             "short": {
                     *               "orders": 88,
                     *               "baskets": 198
                     *             },
                     *             "no_lasting_stock": {
                     *               "orders": 192,
                     *               "baskets": 380
                     *             },
                     *             "released": {
                     *               "orders": 0,
                     *               "baskets": 0
                     *             }
                     *           }
                     *         ],
                     *         "dueNow": {
                     *           "orders": 97,
                     *           "baskets": 120,
                     *           "ready": {
                     *             "orders": 94,
                     *             "baskets": 116
                     *           },
                     *           "short": {
                     *             "orders": 3,
                     *             "baskets": 4
                     *           },
                     *           "no_lasting_stock": {
                     *             "orders": 0,
                     *             "baskets": 0
                     *           },
                     *           "released": {
                     *             "orders": 0,
                     *             "baskets": 0
                     *           },
                     *           "shortOrderValue": {
                     *             "orders": 3,
                     *             "amount": "399.92",
                     *             "currency": "USD",
                     *             "complete": true
                     *           }
                     *         },
                     *         "todaysRelease": {
                     *           "orders": 94,
                     *           "baskets": 116
                     *         },
                     *         "partsShort": [
                     *           "PART001"
                     *         ]
                     *       },
                     *       "tabs": {
                     *         "due_now": 97,
                     *         "next_7_days": 84,
                     *         "later": 323,
                     *         "released": 0
                     *       },
                     *       "items": [
                     *         {
                     *           "position": 91,
                     *           "orderId": "cdbf983d-9422-4594-b850-228bff369165",
                     *           "customerId": "CUST010",
                     *           "customerName": "Giftly Online",
                     *           "remainingBaskets": 1,
                     *           "placedDate": "2026-12-08",
                     *           "committedShipDate": "2026-12-11",
                     *           "dueGroup": "today",
                     *           "state": "ready",
                     *           "primaryBlocker": null,
                     *           "blockerCount": 0,
                     *           "nextAction": "release_today",
                     *           "releaseId": null,
                     *           "packingState": null,
                     *           "expiryBoundary": "2027-01-01"
                     *         },
                     *         {
                     *           "position": 92,
                     *           "orderId": "de9a5575-66ce-4c5f-ba9e-02d317e45ac9",
                     *           "customerId": "CUST001",
                     *           "customerName": "Main Street Market",
                     *           "remainingBaskets": 1,
                     *           "placedDate": "2026-12-08",
                     *           "committedShipDate": "2026-12-11",
                     *           "dueGroup": "today",
                     *           "state": "short",
                     *           "primaryBlocker": {
                     *             "partId": "PART001",
                     *             "partName": "Candy Canes (12 ct)",
                     *             "needed": 2,
                     *             "availableAtTurn": 0,
                     *             "shortfall": 2,
                     *             "cause": "taken_by_earlier_orders"
                     *           },
                     *           "blockerCount": 1,
                     *           "nextAction": "decide_shortage",
                     *           "releaseId": null,
                     *           "packingState": null,
                     *           "expiryBoundary": "2027-01-01"
                     *         },
                     *         {
                     *           "position": 93,
                     *           "orderId": "ee05a91c-f442-4a86-847b-0d0cd7c277d9",
                     *           "customerId": "CUST007",
                     *           "customerName": "Lakeview Supermarket",
                     *           "remainingBaskets": 2,
                     *           "placedDate": "2026-12-08",
                     *           "committedShipDate": "2026-12-11",
                     *           "dueGroup": "today",
                     *           "state": "short",
                     *           "primaryBlocker": {
                     *             "partId": "PART001",
                     *             "partName": "Candy Canes (12 ct)",
                     *             "needed": 4,
                     *             "availableAtTurn": 0,
                     *             "shortfall": 4,
                     *             "cause": "taken_by_earlier_orders"
                     *           },
                     *           "blockerCount": 1,
                     *           "nextAction": "decide_shortage",
                     *           "releaseId": null,
                     *           "packingState": null,
                     *           "expiryBoundary": "2027-01-01"
                     *         },
                     *         {
                     *           "position": 94,
                     *           "orderId": "3fe476cb-b029-4f23-83b2-dafe77035a08",
                     *           "customerId": "CUST001",
                     *           "customerName": "Main Street Market",
                     *           "remainingBaskets": 1,
                     *           "placedDate": "2026-12-09",
                     *           "committedShipDate": "2026-12-11",
                     *           "dueGroup": "today",
                     *           "state": "ready",
                     *           "primaryBlocker": null,
                     *           "blockerCount": 0,
                     *           "nextAction": "release_today",
                     *           "releaseId": null,
                     *           "packingState": null,
                     *           "expiryBoundary": "2027-01-01"
                     *         },
                     *         {
                     *           "position": 95,
                     *           "orderId": "f294c2d5-434b-457e-93dc-c4f3388fcf41",
                     *           "customerId": "CUST005",
                     *           "customerName": "Riverbend Pharmacy",
                     *           "remainingBaskets": 1,
                     *           "placedDate": "2026-12-09",
                     *           "committedShipDate": "2026-12-11",
                     *           "dueGroup": "today",
                     *           "state": "short",
                     *           "primaryBlocker": {
                     *             "partId": "PART001",
                     *             "partName": "Candy Canes (12 ct)",
                     *             "needed": 2,
                     *             "availableAtTurn": 0,
                     *             "shortfall": 2,
                     *             "cause": "taken_by_earlier_orders"
                     *           },
                     *           "blockerCount": 1,
                     *           "nextAction": "decide_shortage",
                     *           "releaseId": null,
                     *           "packingState": null,
                     *           "expiryBoundary": "2027-01-01"
                     *         }
                     *       ],
                     *       "page": {
                     *         "limit": 5,
                     *         "nextCursor": "eyJ3Ijoidi01ZjBjOWExZTc3YjJkMzQwLWZyaWRheSIsImciOjEsInAiOiJwbC0xLTEiLCJvIjo5Nn0",
                     *         "total": 97
                     *       },
                     *       "figures": [
                     *         {
                     *           "id": "supplier_on_time",
                     *           "label": "Suppliers on time",
                     *           "numerator": 1381,
                     *           "denominator": 1667,
                     *           "tenths": 828,
                     *           "value": null,
                     *           "unit": "percent",
                     *           "formulaId": "supplier_on_time_v1",
                     *           "formula": "Delivered shipments delivered on or before the requested date over delivered shipments",
                     *           "calculatedAt": "2026-12-11T14:00:00Z",
                     *           "planId": null,
                     *           "source": "ours",
                     *           "secondary": {
                     *             "label": "Supplier on time (promised date)",
                     *             "numerator": 994,
                     *             "denominator": 1667,
                     *             "tenths": 596
                     *           },
                     *           "bySupplier": {
                     *             "ranking": "late_committed_share",
                     *             "dateRange": [
                     *               "2026-11-20",
                     *               "2026-12-11"
                     *             ],
                     *             "rule": "same_day_on_time",
                     *             "rows": [
                     *               {
                     *                 "rank": 1,
                     *                 "supplierId": "SUP-0001",
                     *                 "supplierName": "North Pole Confections",
                     *                 "delivered": 304,
                     *                 "lateCommitted": {
                     *                   "numerator": 135,
                     *                   "denominator": 304,
                     *                   "tenths": 444
                     *                 },
                     *                 "lateRequested": {
                     *                   "numerator": 17,
                     *                   "denominator": 304,
                     *                   "tenths": 56
                     *                 },
                     *                 "inTransit": 13,
                     *                 "overdueShipments": 3
                     *               },
                     *               {
                     *                 "rank": 2,
                     *                 "supplierId": "SUP-0002",
                     *                 "supplierName": "Golden Oven Bakery",
                     *                 "delivered": 292,
                     *                 "lateCommitted": {
                     *                   "numerator": 127,
                     *                   "denominator": 292,
                     *                   "tenths": 435
                     *                 },
                     *                 "lateRequested": {
                     *                   "numerator": 106,
                     *                   "denominator": 292,
                     *                   "tenths": 363
                     *                 },
                     *                 "inTransit": 21,
                     *                 "overdueShipments": 3
                     *               },
                     *               {
                     *                 "rank": 3,
                     *                 "supplierId": "SUP-0005",
                     *                 "supplierName": "Prairie Crunch Snacks",
                     *                 "delivered": 267,
                     *                 "lateCommitted": {
                     *                   "numerator": 114,
                     *                   "denominator": 267,
                     *                   "tenths": 427
                     *                 },
                     *                 "lateRequested": {
                     *                   "numerator": 108,
                     *                   "denominator": 267,
                     *                   "tenths": 404
                     *                 },
                     *                 "inTransit": 18,
                     *                 "overdueShipments": 3
                     *               },
                     *               {
                     *                 "rank": 4,
                     *                 "supplierId": "SUP-0006",
                     *                 "supplierName": "Ribbon & Box Packaging",
                     *                 "delivered": 269,
                     *                 "lateCommitted": {
                     *                   "numerator": 107,
                     *                   "denominator": 269,
                     *                   "tenths": 398
                     *                 },
                     *                 "lateRequested": {
                     *                   "numerator": 7,
                     *                   "denominator": 269,
                     *                   "tenths": 26
                     *                 },
                     *                 "inTransit": 15,
                     *                 "overdueShipments": 1
                     *               },
                     *               {
                     *                 "rank": 5,
                     *                 "supplierId": "SUP-0004",
                     *                 "supplierName": "Harvest Hollow Nut Co.",
                     *                 "delivered": 259,
                     *                 "lateCommitted": {
                     *                   "numerator": 99,
                     *                   "denominator": 259,
                     *                   "tenths": 382
                     *                 },
                     *                 "lateRequested": {
                     *                   "numerator": 19,
                     *                   "denominator": 259,
                     *                   "tenths": 73
                     *                 },
                     *                 "inTransit": 23,
                     *                 "overdueShipments": 4
                     *               },
                     *               {
                     *                 "rank": 6,
                     *                 "supplierId": "SUP-0003",
                     *                 "supplierName": "Cocoa Ridge Chocolatiers",
                     *                 "delivered": 276,
                     *                 "lateCommitted": {
                     *                   "numerator": 91,
                     *                   "denominator": 276,
                     *                   "tenths": 330
                     *                 },
                     *                 "lateRequested": {
                     *                   "numerator": 29,
                     *                   "denominator": 276,
                     *                   "tenths": 105
                     *                 },
                     *                 "inTransit": 20,
                     *                 "overdueShipments": 8
                     *               }
                     *             ],
                     *             "all": {
                     *               "rank": null,
                     *               "supplierId": null,
                     *               "supplierName": "All suppliers",
                     *               "delivered": 1667,
                     *               "lateCommitted": {
                     *                 "numerator": 673,
                     *                 "denominator": 1667,
                     *                 "tenths": 404
                     *               },
                     *               "lateRequested": {
                     *                 "numerator": 286,
                     *                 "denominator": 1667,
                     *                 "tenths": 172
                     *               },
                     *               "inTransit": 110,
                     *               "overdueShipments": 22
                     *             },
                     *             "allLateInTen": 4,
                     *             "inTransit": 110
                     *           },
                     *           "lots": null,
                     *           "lotsExpireBy": null
                     *         },
                     *         {
                     *           "id": "stock_inside_window",
                     *           "label": "Stock too close to expiry to ship",
                     *           "numerator": 64569,
                     *           "denominator": 122783,
                     *           "tenths": 526,
                     *           "value": 64569,
                     *           "unit": "units",
                     *           "formulaId": "stock_inside_window_v1",
                     *           "formula": "Units expiring from the planning date to the planning date plus 21 days",
                     *           "calculatedAt": "2026-12-11T14:00:00Z",
                     *           "planId": "pl-1-1",
                     *           "source": "ours",
                     *           "secondary": null,
                     *           "bySupplier": null,
                     *           "lots": 54,
                     *           "lotsExpireBy": "2027-01-01"
                     *         },
                     *         {
                     *           "id": "orders_past_committed",
                     *           "label": "Orders past their ship date",
                     *           "numerator": null,
                     *           "denominator": null,
                     *           "tenths": null,
                     *           "value": 82,
                     *           "unit": "orders",
                     *           "formulaId": "orders_past_committed_v1",
                     *           "formula": "Open orders committed before the planning date",
                     *           "calculatedAt": "2026-12-11T14:00:00Z",
                     *           "planId": "pl-1-1",
                     *           "source": "ours",
                     *           "secondary": null,
                     *           "bySupplier": null,
                     *           "lots": null,
                     *           "lotsExpireBy": null
                     *         },
                     *         {
                     *           "id": "humidity",
                     *           "label": "Humidity",
                     *           "numerator": null,
                     *           "denominator": null,
                     *           "tenths": null,
                     *           "value": 11,
                     *           "unit": "hours",
                     *           "formulaId": "humidity_v1",
                     *           "formula": "Hours of the newest exposure episode",
                     *           "calculatedAt": "2026-12-11T14:00:00Z",
                     *           "planId": null,
                     *           "source": "ours",
                     *           "secondary": null,
                     *           "bySupplier": null,
                     *           "lots": null,
                     *           "lotsExpireBy": null
                     *         }
                     *       ],
                     *       "runOut": [
                     *         {
                     *           "partId": "PART001",
                     *           "partName": "Candy Canes (12 ct)",
                     *           "position": 89,
                     *           "usableUnits": 70
                     *         }
                     *       ],
                     *       "nextLot": {
                     *         "partId": "PART004",
                     *         "partName": "Gingerbread Cookies (10 ct)",
                     *         "lotId": "7c6c1fec-05e8-4c04-864c-c1be8d6d942e",
                     *         "expiry": "2027-01-04T16:46:00"
                     *       }
                     *     }
                     */
                    "application/json": components["schemas"]["BoardResponse"];
                };
            };
            304: components["responses"]["NotModified"];
            400: components["responses"]["BadRequestRead"];
            401: components["responses"]["VisitorRequired"];
            404: components["responses"]["NotFound"];
            409: components["responses"]["ConflictRead"];
            410: components["responses"]["Gone"];
            429: components["responses"]["TooMany"];
            500: components["responses"]["ServerError"];
            503: components["responses"]["Unavailable"];
        };
    };
    getCalendar: {
        parameters: {
            query?: {
                /** @description Which prepared day to read: friday (the default) or monday; on the public demo also base, the shared workspace. monday answers 404 not_found unless the install offers it; base on an install of your own answers 400 bad_request. */
                scenario?: components["parameters"]["ScenarioGet"];
                /** @description How many days the window spans from its first day. It always reaches the planning date plus 7 days. */
                horizon?: number;
                /** @description An ingredient's id: withPart, carriesPart and part then count for it. It removes nothing, so every sum stays the board's. */
                part?: components["schemas"]["PartId"];
                /** @description The plan the caller drew from, as context.planId gave it. Any plan but the current one answers 409 plan_changed. */
                planId?: string;
            };
            header?: {
                /** @description An id of your own for this request: 8 to 64 letters, digits, dots, underscores or hyphens. The answer and the instance's log carry it; one is made when none is sent. */
                "X-Correlation-Id"?: components["parameters"]["CorrelationId"];
                /** @description The ETag of an earlier answer. While nothing has changed the call answers 304 with no body. */
                "If-None-Match"?: components["parameters"]["IfNoneMatch"];
            };
            path?: never;
            cookie?: never;
        };
        requestBody?: never;
        responses: {
            /** @description The calendar, from the current plan. The example asks for part=PART001 and is cut to four days, one store and two shipments. */
            200: {
                headers: {
                    ETag: components["headers"]["ETagBody"];
                    "X-Correlation-Id": components["headers"]["XCorrelationId"];
                    [name: string]: unknown;
                };
                content: {
                    /**
                     * @example {
                     *       "context": {
                     *         "workspaceId": "base",
                     *         "kind": "base",
                     *         "scenario": "friday",
                     *         "state": "active",
                     *         "generation": 1,
                     *         "revision": 0,
                     *         "planId": "pl-1-1",
                     *         "planRevision": 1,
                     *         "planningDate": "2026-12-11",
                     *         "rulesHash": "772584cd6e547029976733b7e41e1bb0f3f9eca1f8ca4c28b8810fad5b4105c9",
                     *         "snapshotId": "crunchco-2026-12-11",
                     *         "readOnly": false,
                     *         "expiresAt": null
                     *       },
                     *       "planningDate": "2026-12-11",
                     *       "window": {
                     *         "from": "2026-12-05",
                     *         "to": "2027-01-03",
                     *         "days": 30,
                     *         "horizon": 30,
                     *         "firstOrderDate": "2026-12-05",
                     *         "lastOrderDate": "2027-01-25"
                     *       },
                     *       "totals": {
                     *         "orders": 504,
                     *         "baskets": 916,
                     *         "ready": {
                     *           "orders": 173,
                     *           "baskets": 231
                     *         },
                     *         "short": {
                     *           "orders": 139,
                     *           "baskets": 305
                     *         },
                     *         "no_lasting_stock": {
                     *           "orders": 192,
                     *           "baskets": 380
                     *         },
                     *         "released": {
                     *           "orders": 0,
                     *           "baskets": 0
                     *         }
                     *       },
                     *       "ranges": [
                     *         {
                     *           "tab": "due_now",
                     *           "from": "2026-12-05",
                     *           "to": "2026-12-11",
                     *           "orders": 97,
                     *           "baskets": 120,
                     *           "unreleased": {
                     *             "orders": 97,
                     *             "baskets": 120
                     *           },
                     *           "counts": {
                     *             "orders": 97,
                     *             "baskets": 120,
                     *             "ready": {
                     *               "orders": 94,
                     *               "baskets": 116
                     *             },
                     *             "short": {
                     *               "orders": 3,
                     *               "baskets": 4
                     *             },
                     *             "no_lasting_stock": {
                     *               "orders": 0,
                     *               "baskets": 0
                     *             },
                     *             "released": {
                     *               "orders": 0,
                     *               "baskets": 0
                     *             }
                     *           }
                     *         },
                     *         {
                     *           "tab": "next_7_days",
                     *           "from": "2026-12-12",
                     *           "to": "2026-12-18",
                     *           "orders": 84,
                     *           "baskets": 154,
                     *           "unreleased": {
                     *             "orders": 84,
                     *             "baskets": 154
                     *           },
                     *           "counts": {
                     *             "orders": 84,
                     *             "baskets": 154,
                     *             "ready": {
                     *               "orders": 36,
                     *               "baskets": 51
                     *             },
                     *             "short": {
                     *               "orders": 48,
                     *               "baskets": 103
                     *             },
                     *             "no_lasting_stock": {
                     *               "orders": 0,
                     *               "baskets": 0
                     *             },
                     *             "released": {
                     *               "orders": 0,
                     *               "baskets": 0
                     *             }
                     *           }
                     *         },
                     *         {
                     *           "tab": "later",
                     *           "from": "2026-12-19",
                     *           "to": "2027-01-25",
                     *           "orders": 323,
                     *           "baskets": 642,
                     *           "unreleased": {
                     *             "orders": 323,
                     *             "baskets": 642
                     *           },
                     *           "counts": {
                     *             "orders": 323,
                     *             "baskets": 642,
                     *             "ready": {
                     *               "orders": 43,
                     *               "baskets": 64
                     *             },
                     *             "short": {
                     *               "orders": 88,
                     *               "baskets": 198
                     *             },
                     *             "no_lasting_stock": {
                     *               "orders": 192,
                     *               "baskets": 380
                     *             },
                     *             "released": {
                     *               "orders": 0,
                     *               "baskets": 0
                     *             }
                     *           }
                     *         }
                     *       ],
                     *       "days": [
                     *         {
                     *           "date": "2026-12-05",
                     *           "dueGroup": "overdue",
                     *           "overdue": true,
                     *           "today": false,
                     *           "orders": 6,
                     *           "baskets": 6,
                     *           "counts": {
                     *             "orders": 6,
                     *             "baskets": 6,
                     *             "ready": {
                     *               "orders": 6,
                     *               "baskets": 6
                     *             },
                     *             "short": {
                     *               "orders": 0,
                     *               "baskets": 0
                     *             },
                     *             "no_lasting_stock": {
                     *               "orders": 0,
                     *               "baskets": 0
                     *             },
                     *             "released": {
                     *               "orders": 0,
                     *               "baskets": 0
                     *             }
                     *           },
                     *           "blockers": [],
                     *           "withPart": {
                     *             "orders": 0,
                     *             "baskets": 0
                     *           }
                     *         },
                     *         {
                     *           "date": "2026-12-10",
                     *           "dueGroup": "overdue",
                     *           "overdue": true,
                     *           "today": false,
                     *           "orders": 21,
                     *           "baskets": 27,
                     *           "counts": {
                     *             "orders": 21,
                     *             "baskets": 27,
                     *             "ready": {
                     *               "orders": 21,
                     *               "baskets": 27
                     *             },
                     *             "short": {
                     *               "orders": 0,
                     *               "baskets": 0
                     *             },
                     *             "no_lasting_stock": {
                     *               "orders": 0,
                     *               "baskets": 0
                     *             },
                     *             "released": {
                     *               "orders": 0,
                     *               "baskets": 0
                     *             }
                     *           },
                     *           "blockers": [],
                     *           "withPart": {
                     *             "orders": 0,
                     *             "baskets": 0
                     *           }
                     *         },
                     *         {
                     *           "date": "2026-12-11",
                     *           "dueGroup": "today",
                     *           "overdue": false,
                     *           "today": true,
                     *           "orders": 15,
                     *           "baskets": 24,
                     *           "counts": {
                     *             "orders": 15,
                     *             "baskets": 24,
                     *             "ready": {
                     *               "orders": 12,
                     *               "baskets": 20
                     *             },
                     *             "short": {
                     *               "orders": 3,
                     *               "baskets": 4
                     *             },
                     *             "no_lasting_stock": {
                     *               "orders": 0,
                     *               "baskets": 0
                     *             },
                     *             "released": {
                     *               "orders": 0,
                     *               "baskets": 0
                     *             }
                     *           },
                     *           "blockers": [
                     *             {
                     *               "partId": "PART001",
                     *               "partName": "Candy Canes (12 ct)",
                     *               "orders": 3,
                     *               "baskets": 4
                     *             }
                     *           ],
                     *           "withPart": {
                     *             "orders": 3,
                     *             "baskets": 4
                     *           }
                     *         },
                     *         {
                     *           "date": "2026-12-17",
                     *           "dueGroup": "next_7_days",
                     *           "overdue": false,
                     *           "today": false,
                     *           "orders": 13,
                     *           "baskets": 28,
                     *           "counts": {
                     *             "orders": 13,
                     *             "baskets": 28,
                     *             "ready": {
                     *               "orders": 0,
                     *               "baskets": 0
                     *             },
                     *             "short": {
                     *               "orders": 13,
                     *               "baskets": 28
                     *             },
                     *             "no_lasting_stock": {
                     *               "orders": 0,
                     *               "baskets": 0
                     *             },
                     *             "released": {
                     *               "orders": 0,
                     *               "baskets": 0
                     *             }
                     *           },
                     *           "blockers": [
                     *             {
                     *               "partId": "PART001",
                     *               "partName": "Candy Canes (12 ct)",
                     *               "orders": 13,
                     *               "baskets": 28
                     *             }
                     *           ],
                     *           "withPart": {
                     *             "orders": 13,
                     *             "baskets": 28
                     *           }
                     *         }
                     *       ],
                     *       "beyond": {
                     *         "from": "2027-01-04",
                     *         "to": "2027-01-25",
                     *         "firstOrderDate": "2027-01-04",
                     *         "orders": 145,
                     *         "baskets": 282,
                     *         "counts": {
                     *           "orders": 145,
                     *           "baskets": 282,
                     *           "ready": {
                     *             "orders": 3,
                     *             "baskets": 3
                     *           },
                     *           "short": {
                     *             "orders": 0,
                     *             "baskets": 0
                     *           },
                     *           "no_lasting_stock": {
                     *             "orders": 142,
                     *             "baskets": 279
                     *           },
                     *           "released": {
                     *             "orders": 0,
                     *             "baskets": 0
                     *           }
                     *         },
                     *         "blockers": [
                     *           {
                     *             "partId": "PART002",
                     *             "partName": "Peppermint Bark (8 oz)",
                     *             "orders": 62,
                     *             "baskets": 141
                     *           },
                     *           {
                     *             "partId": "PART003",
                     *             "partName": "Butter Sugar Cookies (12 ct)",
                     *             "orders": 56,
                     *             "baskets": 107
                     *           },
                     *           {
                     *             "partId": "PART004",
                     *             "partName": "Gingerbread Cookies (10 ct)",
                     *             "orders": 9,
                     *             "baskets": 12
                     *           },
                     *           {
                     *             "partId": "PART010",
                     *             "partName": "Roasted Cinnamon Almonds (8 oz)",
                     *             "orders": 8,
                     *             "baskets": 9
                     *           },
                     *           {
                     *             "partId": "PART009",
                     *             "partName": "Hot Cocoa Mix (6 pk)",
                     *             "orders": 4,
                     *             "baskets": 5
                     *           },
                     *           {
                     *             "partId": "PART005",
                     *             "partName": "Gingerbread House Kit",
                     *             "orders": 3,
                     *             "baskets": 5
                     *           }
                     *         ],
                     *         "withPart": {
                     *           "orders": 83,
                     *           "baskets": 184
                     *         }
                     *       },
                     *       "stores": [
                     *         {
                     *           "customerId": "CUST009",
                     *           "customerName": "Hilltop General Store",
                     *           "orders": 65,
                     *           "days": [
                     *             {
                     *               "date": "2026-12-17",
                     *               "orders": 1,
                     *               "worstState": "short",
                     *               "counts": {
                     *                 "ready": 0,
                     *                 "short": 1,
                     *                 "no_lasting_stock": 0,
                     *                 "released": 0
                     *               }
                     *             }
                     *           ],
                     *           "beyond": {
                     *             "from": "2027-01-04",
                     *             "orders": 23,
                     *             "worstState": "no_lasting_stock",
                     *             "counts": {
                     *               "ready": 0,
                     *               "short": 0,
                     *               "no_lasting_stock": 23,
                     *               "released": 0
                     *             }
                     *           }
                     *         }
                     *       ],
                     *       "shipments": [
                     *         {
                     *           "shipmentId": "5b2b1e26-e10d-48fc-90d2-22e30e4f4551",
                     *           "supplierId": "SUP-0004",
                     *           "supplierName": "Harvest Hollow Nut Co.",
                     *           "day": "2026-12-08",
                     *           "beforeWindow": false,
                     *           "eta": "2026-12-08T09:00:00",
                     *           "committed": "2026-12-16T09:00:00",
                     *           "requested": "2026-12-14T09:00:00",
                     *           "pastEta": true,
                     *           "pastCommitted": false,
                     *           "overdue": false,
                     *           "lines": [
                     *             {
                     *               "partId": "PART001",
                     *               "partName": "Candy Canes (12 ct)",
                     *               "quantity": 280,
                     *               "shortPart": true
                     *             },
                     *             {
                     *               "partId": "PART003",
                     *               "partName": "Butter Sugar Cookies (12 ct)",
                     *               "quantity": 270,
                     *               "shortPart": false
                     *             }
                     *           ],
                     *           "packs": 550,
                     *           "carriesShortPart": true,
                     *           "carriesPart": true
                     *         },
                     *         {
                     *           "shipmentId": "a91f55ee-528e-43a5-9dfc-97b445ea05e6",
                     *           "supplierId": "SUP-0005",
                     *           "supplierName": "Prairie Crunch Snacks",
                     *           "day": "2026-12-11",
                     *           "beforeWindow": false,
                     *           "eta": "2026-12-11T09:00:00",
                     *           "committed": "2026-12-13T09:00:00",
                     *           "requested": "2026-12-14T09:00:00",
                     *           "pastEta": false,
                     *           "pastCommitted": false,
                     *           "overdue": false,
                     *           "lines": [
                     *             {
                     *               "partId": "PART001",
                     *               "partName": "Candy Canes (12 ct)",
                     *               "quantity": 117,
                     *               "shortPart": true
                     *             }
                     *           ],
                     *           "packs": 117,
                     *           "carriesShortPart": true,
                     *           "carriesPart": true
                     *         }
                     *       ],
                     *       "part": {
                     *         "partId": "PART001",
                     *         "partName": "Candy Canes (12 ct)",
                     *         "shortageOpen": true,
                     *         "orders": 249,
                     *         "baskets": 552,
                     *         "shipments": 10,
                     *         "packs": 2448
                     *       },
                     *       "shortParts": [
                     *         {
                     *           "partId": "PART001",
                     *           "partName": "Candy Canes (12 ct)",
                     *           "ordersStoppedFirst": 139
                     *         }
                     *       ]
                     *     }
                     */
                    "application/json": {
                        context: components["schemas"]["Context"];
                        planningDate: components["schemas"]["Date"];
                        window: {
                            from: components["schemas"]["Date"];
                            to: components["schemas"]["Date"];
                            days: number;
                            horizon: number;
                            firstOrderDate: components["schemas"]["Date"] | null;
                            lastOrderDate: components["schemas"]["Date"] | null;
                        };
                        totals: {
                            orders: number;
                            baskets: number;
                            ready: components["schemas"]["Counts"];
                            short: components["schemas"]["Counts"];
                            no_lasting_stock: components["schemas"]["Counts"];
                            released: components["schemas"]["Counts"];
                        };
                        ranges: {
                            /** @enum {string} */
                            tab: "due_now" | "next_7_days" | "later";
                            from: components["schemas"]["Date"];
                            to: components["schemas"]["Date"] | null;
                            orders: number;
                            baskets: number;
                            unreleased: components["schemas"]["Counts"];
                            counts: {
                                orders: number;
                                baskets: number;
                                ready: components["schemas"]["Counts"];
                                short: components["schemas"]["Counts"];
                                no_lasting_stock: components["schemas"]["Counts"];
                                released: components["schemas"]["Counts"];
                            };
                        }[];
                        days: {
                            date: components["schemas"]["Date"];
                            dueGroup: components["schemas"]["DueGroup"];
                            overdue: boolean;
                            today: boolean;
                            orders: number;
                            baskets: number;
                            counts: {
                                orders: number;
                                baskets: number;
                                ready: components["schemas"]["Counts"];
                                short: components["schemas"]["Counts"];
                                no_lasting_stock: components["schemas"]["Counts"];
                                released: components["schemas"]["Counts"];
                            };
                            blockers: {
                                partId: components["schemas"]["PartId"];
                                partName: string;
                                orders: number;
                                baskets: number;
                            }[];
                            withPart: components["schemas"]["Counts"] | null;
                        }[];
                        beyond: {
                            from: components["schemas"]["Date"];
                            to: components["schemas"]["Date"];
                            firstOrderDate: components["schemas"]["Date"];
                            orders: number;
                            baskets: number;
                            counts: {
                                orders: number;
                                baskets: number;
                                ready: components["schemas"]["Counts"];
                                short: components["schemas"]["Counts"];
                                no_lasting_stock: components["schemas"]["Counts"];
                                released: components["schemas"]["Counts"];
                            };
                            blockers: {
                                partId: components["schemas"]["PartId"];
                                partName: string;
                                orders: number;
                                baskets: number;
                            }[];
                            withPart: components["schemas"]["Counts"] | null;
                        } | null;
                        stores: {
                            customerId: string;
                            customerName: string;
                            orders: number;
                            days: {
                                date: components["schemas"]["Date"];
                                orders: number;
                                worstState: components["schemas"]["OrderState"];
                                counts: {
                                    ready: number;
                                    short: number;
                                    no_lasting_stock: number;
                                    released: number;
                                };
                            }[];
                            beyond: {
                                from: components["schemas"]["Date"];
                                orders: number;
                                worstState: components["schemas"]["OrderState"];
                                counts: {
                                    ready: number;
                                    short: number;
                                    no_lasting_stock: number;
                                    released: number;
                                };
                            } | null;
                        }[];
                        shipments: {
                            shipmentId: components["schemas"]["Uuid"];
                            supplierId: string;
                            supplierName: string;
                            day: components["schemas"]["Date"] | null;
                            beforeWindow: boolean;
                            eta: components["schemas"]["SuppliedDateTime"] | null;
                            committed: components["schemas"]["SuppliedDateTime"] | null;
                            requested: components["schemas"]["SuppliedDateTime"] | null;
                            pastEta: boolean;
                            pastCommitted: boolean;
                            overdue: boolean;
                            lines: {
                                partId: components["schemas"]["PartId"];
                                partName: string;
                                quantity: number;
                                shortPart: boolean;
                            }[];
                            packs: number;
                            carriesShortPart: boolean;
                            carriesPart: boolean | null;
                        }[];
                        part: {
                            partId: components["schemas"]["PartId"];
                            partName: string;
                            shortageOpen: boolean;
                            orders: number;
                            baskets: number;
                            shipments: number;
                            packs: number;
                        } | null;
                        shortParts: {
                            partId: components["schemas"]["PartId"];
                            partName: string;
                            ordersStoppedFirst: number;
                        }[];
                    };
                };
            };
            304: components["responses"]["NotModified"];
            400: components["responses"]["BadRequestRead"];
            401: components["responses"]["VisitorRequired"];
            404: components["responses"]["NotFound"];
            409: components["responses"]["ConflictRead"];
            410: components["responses"]["Gone"];
            429: components["responses"]["TooMany"];
            500: components["responses"]["ServerError"];
            503: components["responses"]["Unavailable"];
        };
    };
    getOrderEvidence: {
        parameters: {
            query?: {
                /** @description Which prepared day to read: friday (the default) or monday; on the public demo also base, the shared workspace. monday answers 404 not_found unless the install offers it; base on an install of your own answers 400 bad_request. */
                scenario?: components["parameters"]["ScenarioGet"];
            };
            header?: {
                /** @description An id of your own for this request: 8 to 64 letters, digits, dots, underscores or hyphens. The answer and the instance's log carry it; one is made when none is sent. */
                "X-Correlation-Id"?: components["parameters"]["CorrelationId"];
                /** @description The ETag of an earlier answer. While nothing has changed the call answers 304 with no body. */
                "If-None-Match"?: components["parameters"]["IfNoneMatch"];
            };
            path: {
                /**
                 * @description An order's id: the orderId of a row of GET /board.
                 * @example ee05a91c-f442-4a86-847b-0d0cd7c277d9
                 */
                orderId: components["parameters"]["OrderId"];
            };
            cookie?: never;
        };
        requestBody?: never;
        responses: {
            /** @description The order's evidence. The example is Lakeview Supermarket's order, cut to two of its nine ingredients and one of its ten shipments. */
            200: {
                headers: {
                    ETag: components["headers"]["ETagBody"];
                    "X-Correlation-Id": components["headers"]["XCorrelationId"];
                    [name: string]: unknown;
                };
                content: {
                    /**
                     * @example {
                     *       "context": {
                     *         "workspaceId": "v-5f0c9a1e77b2d340-friday",
                     *         "kind": "visitor",
                     *         "scenario": "friday",
                     *         "state": "active",
                     *         "generation": 1,
                     *         "revision": 0,
                     *         "planId": "pl-1-1",
                     *         "planRevision": 1,
                     *         "planningDate": "2026-12-11",
                     *         "rulesHash": "9f2c4a7e0b1d3c5f6a8e9d0c1b2a3f4e5d6c7b8a9f0e1d2c3b4a5f6e7d8c9b0a",
                     *         "snapshotId": "crunchco-2026-12-11",
                     *         "readOnly": false,
                     *         "expiresAt": "2026-12-12T10:00:00Z"
                     *       },
                     *       "order": {
                     *         "position": 93,
                     *         "orderId": "ee05a91c-f442-4a86-847b-0d0cd7c277d9",
                     *         "customerId": "CUST007",
                     *         "customerName": "Lakeview Supermarket",
                     *         "remainingBaskets": 2,
                     *         "placedDate": "2026-12-08",
                     *         "committedShipDate": "2026-12-11",
                     *         "dueGroup": "today",
                     *         "state": "short",
                     *         "primaryBlocker": {
                     *           "partId": "PART001",
                     *           "partName": "Candy Canes (12 ct)",
                     *           "needed": 4,
                     *           "availableAtTurn": 0,
                     *           "shortfall": 4,
                     *           "cause": "taken_by_earlier_orders"
                     *         },
                     *         "blockerCount": 1,
                     *         "nextAction": "decide_shortage",
                     *         "releaseId": null,
                     *         "packingState": null,
                     *         "expiryBoundary": "2027-01-01",
                     *         "status": "Open",
                     *         "requestedShipDate": "2026-12-09",
                     *         "shipDateForPlanning": "2026-12-11",
                     *         "boundary": "2027-01-01",
                     *         "value": "124.98",
                     *         "factId": "order:ee05a91c-f442-4a86-847b-0d0cd7c277d9"
                     *       },
                     *       "lines": [
                     *         {
                     *           "lineId": "ee05a91c-f442-4a86-847b-0d0cd7c277d9-10",
                     *           "lineNumber": 10,
                     *           "basketId": "PROD007",
                     *           "basketName": "Winter Wonderland Grand Basket",
                     *           "ordered": 1,
                     *           "shipped": 0,
                     *           "remaining": 1,
                     *           "factId": "line:ee05a91c-f442-4a86-847b-0d0cd7c277d9-10"
                     *         },
                     *         {
                     *           "lineId": "ee05a91c-f442-4a86-847b-0d0cd7c277d9-20",
                     *           "lineNumber": 20,
                     *           "basketId": "PROD002",
                     *           "basketName": "Peppermint Lovers Basket",
                     *           "ordered": 1,
                     *           "shipped": 0,
                     *           "remaining": 1,
                     *           "factId": "line:ee05a91c-f442-4a86-847b-0d0cd7c277d9-20"
                     *         }
                     *       ],
                     *       "parts": [
                     *         {
                     *           "partId": "PART001",
                     *           "partName": "Candy Canes (12 ct)",
                     *           "needed": 4,
                     *           "availableAtTurn": 0,
                     *           "result": "short",
                     *           "blocker": {
                     *             "partId": "PART001",
                     *             "partName": "Candy Canes (12 ct)",
                     *             "needed": 4,
                     *             "availableAtTurn": 0,
                     *             "shortfall": 4,
                     *             "cause": "taken_by_earlier_orders"
                     *           },
                     *           "factId": "part:PART001",
                     *           "eligibleFreeAtStart": 70,
                     *           "takenByEarlierOrders": 70,
                     *           "runOutPosition": 89,
                     *           "lots": [
                     *             {
                     *               "lotId": "179458b8-4e8d-4c9a-9d5d-e45fe68c8012",
                     *               "partId": "PART001",
                     *               "expiry": "2028-01-14T14:42:00",
                     *               "quantity": 10,
                     *               "freeQuantity": 10,
                     *               "lotKind": "supplied",
                     *               "simulated": false,
                     *               "status": "taken_by_earlier_orders",
                     *               "pickedQuantity": null
                     *             },
                     *             {
                     *               "lotId": "3a96c0df-e41a-4aa3-a82c-c1aac5ea5f48",
                     *               "partId": "PART001",
                     *               "expiry": "2028-08-23T11:09:00",
                     *               "quantity": 0,
                     *               "freeQuantity": 0,
                     *               "lotKind": "supplied",
                     *               "simulated": false,
                     *               "status": "empty",
                     *               "pickedQuantity": null
                     *             }
                     *           ]
                     *         },
                     *         {
                     *           "partId": "PART016",
                     *           "partName": "Gift Basket & Wrap Set",
                     *           "needed": 2,
                     *           "availableAtTurn": 2177,
                     *           "result": "not_attempted",
                     *           "blocker": null,
                     *           "factId": "part:PART016",
                     *           "eligibleFreeAtStart": 2290,
                     *           "takenByEarlierOrders": 113,
                     *           "runOutPosition": null,
                     *           "lots": [
                     *             {
                     *               "lotId": "19c886cf-d4f4-49d1-9bdd-8bd3ce62d085",
                     *               "partId": "PART016",
                     *               "expiry": "2027-01-25T15:42:00",
                     *               "quantity": 1280,
                     *               "freeQuantity": 1280,
                     *               "lotKind": "supplied",
                     *               "simulated": false,
                     *               "status": "candidate",
                     *               "pickedQuantity": null
                     *             }
                     *           ]
                     *         }
                     *       ],
                     *       "picks": [],
                     *       "blockers": [
                     *         {
                     *           "partId": "PART001",
                     *           "partName": "Candy Canes (12 ct)",
                     *           "needed": 4,
                     *           "availableAtTurn": 0,
                     *           "shortfall": 4,
                     *           "cause": "taken_by_earlier_orders"
                     *         }
                     *       ],
                     *       "inbound": [
                     *         {
                     *           "shipmentId": "d9882c88-e199-4d8b-a7c6-42243814230c",
                     *           "supplierId": "SUP-0003",
                     *           "supplierName": "Cocoa Ridge Chocolatiers",
                     *           "status": "Shipped",
                     *           "shipDate": "2026-12-03T09:00:00",
                     *           "eta": "2026-12-08T09:00:00",
                     *           "requested": "2026-12-10T09:00:00",
                     *           "committed": "2026-12-09T09:00:00",
                     *           "lines": [
                     *             {
                     *               "partId": "PART001",
                     *               "quantity": 440,
                     *               "purchaseOrderId": "2f68421d-1b40-48d9-ad24-8b4606521a6e"
                     *             },
                     *             {
                     *               "partId": "PART002",
                     *               "quantity": 370,
                     *               "purchaseOrderId": "2f68421d-1b40-48d9-ad24-8b4606521a6e"
                     *             },
                     *             {
                     *               "partId": "PART015",
                     *               "quantity": 60,
                     *               "purchaseOrderId": "2f68421d-1b40-48d9-ad24-8b4606521a6e"
                     *             }
                     *           ],
                     *           "pastCommitted": true,
                     *           "pastEta": true,
                     *           "overdue": true,
                     *           "label": "expected_not_stock",
                     *           "whatItFrees": {
                     *             "computed": true,
                     *             "ordersGained": 104,
                     *             "gainedDueNow": 3,
                     *             "basketsGained": 225,
                     *             "ordersLost": 9,
                     *             "basketsLost": 15,
                     *             "netOrders": 95,
                     *             "netBaskets": 210,
                     *             "basis": "verified_receipt_with_expiry",
                     *             "lostByPart": [
                     *               {
                     *                 "partId": "PART004",
                     *                 "partName": "Gingerbread Cookies (10 ct)",
                     *                 "orders": 9,
                     *                 "baskets": 15
                     *               }
                     *             ],
                     *             "freesThisOrder": true
                     *           },
                     *           "supplierRecord": {
                     *             "supplierId": "SUP-0003",
                     *             "supplierName": "Cocoa Ridge Chocolatiers",
                     *             "delivered": 276,
                     *             "onTimeRequested": {
                     *               "numerator": 247,
                     *               "denominator": 276,
                     *               "tenths": 895
                     *             },
                     *             "onTimeCommitted": {
                     *               "numerator": 185,
                     *               "denominator": 276,
                     *               "tenths": 670
                     *             },
                     *             "dateRange": [
                     *               "2026-11-20",
                     *               "2026-12-11"
                     *             ],
                     *             "rule": "same_day_on_time"
                     *           },
                     *           "factId": "shipment:d9882c88-e199-4d8b-a7c6-42243814230c"
                     *         }
                     *       ],
                     *       "shortages": [
                     *         {
                     *           "episodeId": "se-1-PART001-1",
                     *           "partId": "PART001",
                     *           "state": "decision_required"
                     *         }
                     *       ],
                     *       "rulesInForce": {
                     *         "priorityRule": "committed_placed_id",
                     *         "shelfLifeDays": 21,
                     *         "overdueBasis": "past_committed",
                     *         "planningDate": "2026-12-11",
                     *         "shelfLifeLastDay": "too_soon",
                     *         "factIds": [
                     *           "rule:priorityRule",
                     *           "rule:shelfLifeDays",
                     *           "rule:overdueBasis",
                     *           "rule:planningDate"
                     *         ]
                     *       },
                     *       "allOrNothing": true
                     *     }
                     */
                    "application/json": components["schemas"]["OrderEvidence"];
                };
            };
            304: components["responses"]["NotModified"];
            400: components["responses"]["BadRequestRead"];
            401: components["responses"]["VisitorRequired"];
            404: components["responses"]["NotFound"];
            409: components["responses"]["ConflictRead"];
            410: components["responses"]["Gone"];
            422: components["responses"]["DataError"];
            429: components["responses"]["TooMany"];
            500: components["responses"]["ServerError"];
            503: components["responses"]["Unavailable"];
        };
    };
    getOrderFirst: {
        parameters: {
            query?: {
                /** @description How many of the orders made ready and made short are named, from 0 to 50 (50 when left out); the rest are counted in more. */
                listLimit?: number;
                /** @description Which prepared day to read: friday (the default) or monday; on the public demo also base, the shared workspace. monday answers 404 not_found unless the install offers it; base on an install of your own answers 400 bad_request. */
                scenario?: components["parameters"]["ScenarioGet"];
            };
            header?: {
                /** @description An id of your own for this request: 8 to 64 letters, digits, dots, underscores or hyphens. The answer and the instance's log carry it; one is made when none is sent. */
                "X-Correlation-Id"?: components["parameters"]["CorrelationId"];
                /** @description The ETag of an earlier answer. While nothing has changed the call answers 304 with no body. */
                "If-None-Match"?: components["parameters"]["IfNoneMatch"];
            };
            path: {
                /**
                 * @description An order's id: the orderId of a row of GET /board.
                 * @example ee05a91c-f442-4a86-847b-0d0cd7c277d9
                 */
                orderId: components["parameters"]["OrderId"];
            };
            cookie?: never;
        };
        requestBody?: never;
        responses: {
            /** @description What putting the order first would change. The example is Lakeview Supermarket's order, the one marked on the board, on a first start. */
            200: {
                headers: {
                    ETag: components["headers"]["ETagBody"];
                    "X-Correlation-Id": components["headers"]["XCorrelationId"];
                    [name: string]: unknown;
                };
                content: {
                    /**
                     * @example {
                     *       "context": {
                     *         "workspaceId": "base",
                     *         "kind": "base",
                     *         "scenario": "friday",
                     *         "state": "active",
                     *         "generation": 1,
                     *         "revision": 0,
                     *         "planId": "pl-1-1",
                     *         "planRevision": 1,
                     *         "planningDate": "2026-12-11",
                     *         "rulesHash": "1bcba1a1592577472425a05e4242ec85c0d7fd3e99d62fb7273ef6cb4292d16f",
                     *         "snapshotId": "crunchco-2026-12-11",
                     *         "readOnly": false,
                     *         "expiresAt": null
                     *       },
                     *       "rulesInForce": {
                     *         "priorityRule": "committed_placed_id",
                     *         "planningDate": "2026-12-11",
                     *         "shelfLifeDays": 21,
                     *         "shelfLifeLastDay": "too_soon"
                     *       },
                     *       "order": {
                     *         "boundary": "2027-01-01",
                     *         "committedShipDate": "2026-12-11",
                     *         "customerName": "Lakeview Supermarket",
                     *         "dueGroup": "today",
                     *         "helps": true,
                     *         "keepsShipDate": false,
                     *         "orderId": "ee05a91c-f442-4a86-847b-0d0cd7c277d9",
                     *         "position": 93,
                     *         "positionFirst": 1,
                     *         "remainingBaskets": 2,
                     *         "shipDateForPlanning": "2026-12-11",
                     *         "shortOf": [],
                     *         "state": "short",
                     *         "stateFirst": "ready"
                     *       },
                     *       "ordersGained": 1,
                     *       "gainedDueNow": 1,
                     *       "basketsGained": 2,
                     *       "ordersLost": 1,
                     *       "lostDueNow": 1,
                     *       "basketsLost": 3,
                     *       "netOrders": 0,
                     *       "netBaskets": -1,
                     *       "otherChanged": 0,
                     *       "readyBefore": {
                     *         "baskets": 231,
                     *         "dueNow": 97,
                     *         "dueNowReady": 94,
                     *         "orders": 173
                     *       },
                     *       "readyAfter": {
                     *         "baskets": 230,
                     *         "dueNow": 97,
                     *         "dueNowReady": 94,
                     *         "orders": 173
                     *       },
                     *       "gained": {
                     *         "more": 0,
                     *         "orders": [
                     *           {
                     *             "committedShipDate": "2026-12-11",
                     *             "customerName": "Lakeview Supermarket",
                     *             "dueGroup": "today",
                     *             "orderId": "ee05a91c-f442-4a86-847b-0d0cd7c277d9",
                     *             "position": 93,
                     *             "remainingBaskets": 2,
                     *             "shortOf": []
                     *           }
                     *         ],
                     *         "total": 1
                     *       },
                     *       "lost": {
                     *         "more": 0,
                     *         "orders": [
                     *           {
                     *             "committedShipDate": "2026-12-11",
                     *             "customerName": "Giftly Online",
                     *             "dueGroup": "today",
                     *             "orderId": "4a431035-2a40-4896-b4db-51237915f9fc",
                     *             "position": 87,
                     *             "remainingBaskets": 3,
                     *             "shortOf": [
                     *               {
                     *                 "partId": "PART001",
                     *                 "partName": "Candy Canes (12 ct)"
                     *               }
                     *             ]
                     *           }
                     *         ],
                     *         "total": 1
                     *       },
                     *       "recorded": false
                     *     }
                     */
                    "application/json": components["schemas"]["OrderFirst"];
                };
            };
            304: components["responses"]["NotModified"];
            400: components["responses"]["BadRequestRead"];
            401: components["responses"]["VisitorRequired"];
            404: components["responses"]["NotFound"];
            409: components["responses"]["ConflictRead"];
            410: components["responses"]["Gone"];
            422: components["responses"]["DataError"];
            429: components["responses"]["TooMany"];
            500: components["responses"]["ServerError"];
            503: components["responses"]["Unavailable"];
        };
    };
    getPart: {
        parameters: {
            query?: {
                /** @description Which prepared day to read: friday (the default) or monday; on the public demo also base, the shared workspace. monday answers 404 not_found unless the install offers it; base on an install of your own answers 400 bad_request. */
                scenario?: components["parameters"]["ScenarioGet"];
            };
            header?: {
                /** @description An id of your own for this request: 8 to 64 letters, digits, dots, underscores or hyphens. The answer and the instance's log carry it; one is made when none is sent. */
                "X-Correlation-Id"?: components["parameters"]["CorrelationId"];
                /** @description The ETag of an earlier answer. While nothing has changed the call answers 304 with no body. */
                "If-None-Match"?: components["parameters"]["IfNoneMatch"];
            };
            path: {
                /**
                 * @description An ingredient's id, such as PART001 (candy canes).
                 * @example PART001
                 */
                partId: components["schemas"]["PartId"];
            };
            cookie?: never;
        };
        requestBody?: never;
        responses: {
            /** @description The ingredient. The example is candy canes (PART001), cut to two of its eight lots and one of its ten shipments. */
            200: {
                headers: {
                    ETag: components["headers"]["ETagBody"];
                    "X-Correlation-Id": components["headers"]["XCorrelationId"];
                    [name: string]: unknown;
                };
                content: {
                    /**
                     * @example {
                     *       "context": {
                     *         "workspaceId": "v-5f0c9a1e77b2d340-friday",
                     *         "kind": "visitor",
                     *         "scenario": "friday",
                     *         "state": "active",
                     *         "generation": 1,
                     *         "revision": 0,
                     *         "planId": "pl-1-1",
                     *         "planRevision": 1,
                     *         "planningDate": "2026-12-11",
                     *         "rulesHash": "9f2c4a7e0b1d3c5f6a8e9d0c1b2a3f4e5d6c7b8a9f0e1d2c3b4a5f6e7d8c9b0a",
                     *         "snapshotId": "crunchco-2026-12-11",
                     *         "readOnly": false,
                     *         "expiresAt": "2026-12-12T10:00:00Z"
                     *       },
                     *       "part": {
                     *         "partId": "PART001",
                     *         "name": "Candy Canes (12 ct)"
                     *       },
                     *       "stock": {
                     *         "onHand": 70,
                     *         "expired": 0,
                     *         "insideWindow": 0,
                     *         "eligible": 70,
                     *         "lots": 8
                     *       },
                     *       "lots": [
                     *         {
                     *           "lotId": "179458b8-4e8d-4c9a-9d5d-e45fe68c8012",
                     *           "partId": "PART001",
                     *           "expiry": "2028-01-14T14:42:00",
                     *           "quantity": 10,
                     *           "freeQuantity": 10,
                     *           "lotKind": "supplied",
                     *           "simulated": false,
                     *           "status": "candidate",
                     *           "pickedQuantity": null
                     *         },
                     *         {
                     *           "lotId": "3a96c0df-e41a-4aa3-a82c-c1aac5ea5f48",
                     *           "partId": "PART001",
                     *           "expiry": "2028-08-23T11:09:00",
                     *           "quantity": 0,
                     *           "freeQuantity": 0,
                     *           "lotKind": "supplied",
                     *           "simulated": false,
                     *           "status": "empty",
                     *           "pickedQuantity": null
                     *         }
                     *       ],
                     *       "demand": {
                     *         "allOpen": 602,
                     *         "committedOnOrBeforePlanningDate": 78
                     *       },
                     *       "blockedOrders": {
                     *         "shortageCause": {
                     *           "overdue": 0,
                     *           "today": 3,
                     *           "next_7_days": 48,
                     *           "later": 198,
                     *           "total": 249
                     *         },
                     *         "shelfLife": {
                     *           "overdue": 0,
                     *           "today": 0,
                     *           "next_7_days": 0,
                     *           "later": 0,
                     *           "total": 0
                     *         }
                     *       },
                     *       "inbound": [
                     *         {
                     *           "shipmentId": "d9882c88-e199-4d8b-a7c6-42243814230c",
                     *           "supplierId": "SUP-0003",
                     *           "supplierName": "Cocoa Ridge Chocolatiers",
                     *           "status": "Shipped",
                     *           "shipDate": "2026-12-03T09:00:00",
                     *           "eta": "2026-12-08T09:00:00",
                     *           "requested": "2026-12-10T09:00:00",
                     *           "committed": "2026-12-09T09:00:00",
                     *           "lines": [
                     *             {
                     *               "partId": "PART001",
                     *               "quantity": 440,
                     *               "purchaseOrderId": "2f68421d-1b40-48d9-ad24-8b4606521a6e"
                     *             },
                     *             {
                     *               "partId": "PART002",
                     *               "quantity": 370,
                     *               "purchaseOrderId": "2f68421d-1b40-48d9-ad24-8b4606521a6e"
                     *             },
                     *             {
                     *               "partId": "PART015",
                     *               "quantity": 60,
                     *               "purchaseOrderId": "2f68421d-1b40-48d9-ad24-8b4606521a6e"
                     *             }
                     *           ],
                     *           "pastCommitted": true,
                     *           "pastEta": true,
                     *           "overdue": true,
                     *           "label": "expected_not_stock",
                     *           "whatItFrees": {
                     *             "computed": true,
                     *             "ordersGained": 104,
                     *             "gainedDueNow": 3,
                     *             "basketsGained": 225,
                     *             "ordersLost": 9,
                     *             "basketsLost": 15,
                     *             "netOrders": 95,
                     *             "netBaskets": 210,
                     *             "basis": "verified_receipt_with_expiry",
                     *             "lostByPart": [
                     *               {
                     *                 "partId": "PART004",
                     *                 "partName": "Gingerbread Cookies (10 ct)",
                     *                 "orders": 9,
                     *                 "baskets": 15
                     *               }
                     *             ]
                     *           },
                     *           "supplierRecord": {
                     *             "supplierId": "SUP-0003",
                     *             "supplierName": "Cocoa Ridge Chocolatiers",
                     *             "delivered": 276,
                     *             "onTimeRequested": {
                     *               "numerator": 247,
                     *               "denominator": 276,
                     *               "tenths": 895
                     *             },
                     *             "onTimeCommitted": {
                     *               "numerator": 185,
                     *               "denominator": 276,
                     *               "tenths": 670
                     *             },
                     *             "dateRange": [
                     *               "2026-11-20",
                     *               "2026-12-11"
                     *             ],
                     *             "rule": "same_day_on_time"
                     *           },
                     *           "factId": "shipment:d9882c88-e199-4d8b-a7c6-42243814230c"
                     *         }
                     *       ],
                     *       "episode": {
                     *         "episodeId": "se-1-PART001-1",
                     *         "state": "decision_required"
                     *       }
                     *     }
                     */
                    "application/json": components["schemas"]["PartEvidence"];
                };
            };
            304: components["responses"]["NotModified"];
            400: components["responses"]["BadRequestRead"];
            401: components["responses"]["VisitorRequired"];
            404: components["responses"]["NotFound"];
            409: components["responses"]["ConflictRead"];
            410: components["responses"]["Gone"];
            422: components["responses"]["DataError"];
            429: components["responses"]["TooMany"];
            500: components["responses"]["ServerError"];
            503: components["responses"]["Unavailable"];
        };
    };
    getNextLot: {
        parameters: {
            query: {
                /**
                 * @description An ingredient id. Missing or empty answers 400 (field part); an id the workspace's data holds no lot, bill of materials row or shipment line of answers 404. The query is checked in the order part, quantity, shipDate, before the part is looked up.
                 * @example PART004
                 */
                part: components["schemas"]["PartId"];
                /**
                 * @description A whole number from 1 to 1000000, leading zeros allowed (00000001 is 1); anything else answers 400 (field quantity).
                 * @example 1
                 */
                quantity?: number;
                /**
                 * @description Defaults to the planning date; an earlier date is raised to it. A value that is not a calendar date written YYYY-MM-DD answers 400 (field shipDate, reason malformed); a date more than 3650 days after the planning date answers 400 (field shipDate, reason out_of_range).
                 * @example 2026-12-11
                 */
                shipDate?: string;
                /** @description Which prepared day to read: friday (the default) or monday; on the public demo also base, the shared workspace. monday answers 404 not_found unless the install offers it; base on an install of your own answers 400 bad_request. */
                scenario?: components["parameters"]["ScenarioGet"];
            };
            header?: {
                /** @description An id of your own for this request: 8 to 64 letters, digits, dots, underscores or hyphens. The answer and the instance's log carry it; one is made when none is sent. */
                "X-Correlation-Id"?: components["parameters"]["CorrelationId"];
                /** @description The ETag of an earlier answer. While nothing has changed the call answers 304 with no body. */
                "If-None-Match"?: components["parameters"]["IfNoneMatch"];
            };
            path?: never;
            cookie?: never;
        };
        requestBody?: never;
        responses: {
            /** @description The answer, whatever the result. Three worked examples follow. */
            200: {
                headers: {
                    ETag: components["headers"]["ETagBody"];
                    "X-Correlation-Id": components["headers"]["XCorrelationId"];
                    [name: string]: unknown;
                };
                content: {
                    "application/json": components["schemas"]["NextLotResponse"];
                };
            };
            304: components["responses"]["NotModified"];
            400: components["responses"]["BadRequestRead"];
            401: components["responses"]["VisitorRequired"];
            404: components["responses"]["NotFound"];
            409: components["responses"]["ConflictRead"];
            410: components["responses"]["Gone"];
            422: components["responses"]["DataError"];
            429: components["responses"]["TooMany"];
            500: components["responses"]["ServerError"];
            503: components["responses"]["Unavailable"];
        };
    };
    getPartNextLot: {
        parameters: {
            query?: {
                /**
                 * @description A whole number from 1 to 1000000, leading zeros allowed (00000001 is 1); anything else answers 400 (field quantity).
                 * @example 1
                 */
                quantity?: number;
                /**
                 * @description Defaults to the planning date; an earlier date is raised to it. A value that is not a calendar date written YYYY-MM-DD answers 400 (field shipDate, reason malformed); a date more than 3650 days after the planning date answers 400 (field shipDate, reason out_of_range).
                 * @example 2026-12-11
                 */
                shipDate?: string;
                /** @description Which prepared day to read: friday (the default) or monday; on the public demo also base, the shared workspace. monday answers 404 not_found unless the install offers it; base on an install of your own answers 400 bad_request. */
                scenario?: components["parameters"]["ScenarioGet"];
            };
            header?: {
                /** @description An id of your own for this request: 8 to 64 letters, digits, dots, underscores or hyphens. The answer and the instance's log carry it; one is made when none is sent. */
                "X-Correlation-Id"?: components["parameters"]["CorrelationId"];
                /** @description The ETag of an earlier answer. While nothing has changed the call answers 304 with no body. */
                "If-None-Match"?: components["parameters"]["IfNoneMatch"];
            };
            path: {
                /**
                 * @description An ingredient's id, such as PART004 (gingerbread cookies).
                 * @example PART004
                 */
                partId: components["schemas"]["PartId"];
            };
            cookie?: never;
        };
        requestBody?: never;
        responses: {
            /** @description The answer of GET /lots/next for the ingredient, whatever the result. */
            200: {
                headers: {
                    ETag: components["headers"]["ETagBody"];
                    "X-Correlation-Id": components["headers"]["XCorrelationId"];
                    [name: string]: unknown;
                };
                content: {
                    "application/json": components["schemas"]["NextLotResponse"];
                };
            };
            304: components["responses"]["NotModified"];
            400: components["responses"]["BadRequestRead"];
            401: components["responses"]["VisitorRequired"];
            404: components["responses"]["NotFound"];
            409: components["responses"]["ConflictRead"];
            410: components["responses"]["Gone"];
            422: components["responses"]["DataError"];
            429: components["responses"]["TooMany"];
            500: components["responses"]["ServerError"];
            503: components["responses"]["Unavailable"];
        };
    };
    getLastDayReadings: {
        parameters: {
            query?: {
                /** @description Which prepared day to read: friday (the default) or monday; on the public demo also base, the shared workspace. monday answers 404 not_found unless the install offers it; base on an install of your own answers 400 bad_request. */
                scenario?: components["parameters"]["ScenarioGet"];
            };
            header?: {
                /** @description An id of your own for this request: 8 to 64 letters, digits, dots, underscores or hyphens. The answer and the instance's log carry it; one is made when none is sent. */
                "X-Correlation-Id"?: components["parameters"]["CorrelationId"];
                /** @description The ETag of an earlier answer. While nothing has changed the call answers 304 with no body. */
                "If-None-Match"?: components["parameters"]["IfNoneMatch"];
            };
            path?: never;
            cookie?: never;
        };
        requestBody?: never;
        responses: {
            /** @description Both readings, worked out now. */
            200: {
                headers: {
                    ETag: components["headers"]["ETagBody"];
                    "X-Correlation-Id": components["headers"]["XCorrelationId"];
                    [name: string]: unknown;
                };
                content: {
                    /**
                     * @example {
                     *       "context": {
                     *         "workspaceId": "v-5f0c9a1e77b2d340-friday",
                     *         "kind": "visitor",
                     *         "scenario": "friday",
                     *         "state": "active",
                     *         "generation": 1,
                     *         "revision": 0,
                     *         "planId": "pl-1-1",
                     *         "planRevision": 1,
                     *         "planningDate": "2026-12-11",
                     *         "rulesHash": "9f2c4a7e0b1d3c5f6a8e9d0c1b2a3f4e5d6c7b8a9f0e1d2c3b4a5f6e7d8c9b0a",
                     *         "snapshotId": "crunchco-2026-12-11",
                     *         "readOnly": false,
                     *         "expiresAt": "2026-12-12T10:00:00Z"
                     *       },
                     *       "shelfLifeDays": 21,
                     *       "boundary": "2027-01-01",
                     *       "shelfLifeLastDay": "too_soon",
                     *       "readings": [
                     *         {
                     *           "shelfLifeLastDay": "counts",
                     *           "inForce": false,
                     *           "openOrders": 504,
                     *           "ready": {
                     *             "orders": 178,
                     *             "baskets": 241
                     *           },
                     *           "short": {
                     *             "orders": 144,
                     *             "baskets": 314
                     *           },
                     *           "noLastingStock": {
                     *             "orders": 182,
                     *             "baskets": 361
                     *           },
                     *           "released": {
                     *             "orders": 0,
                     *             "baskets": 0
                     *           }
                     *         },
                     *         {
                     *           "shelfLifeLastDay": "too_soon",
                     *           "inForce": true,
                     *           "openOrders": 504,
                     *           "ready": {
                     *             "orders": 173,
                     *             "baskets": 231
                     *           },
                     *           "short": {
                     *             "orders": 139,
                     *             "baskets": 305
                     *           },
                     *           "noLastingStock": {
                     *             "orders": 192,
                     *             "baskets": 380
                     *           },
                     *           "released": {
                     *             "orders": 0,
                     *             "baskets": 0
                     *           }
                     *         }
                     *       ],
                     *       "lotsOnTheLastDay": [
                     *         {
                     *           "partId": "PART004",
                     *           "partName": "Gingerbread Cookies (10 ct)",
                     *           "lotId": "d205327a-20e4-4eb7-a7a7-1fb601614e7a",
                     *           "quantity": 70,
                     *           "expiry": "2027-01-01T11:05:00",
                     *           "nextLot": {
                     *             "counts": "d205327a-20e4-4eb7-a7a7-1fb601614e7a",
                     *             "too_soon": "7c6c1fec-05e8-4c04-864c-c1be8d6d942e"
                     *           }
                     *         },
                     *         {
                     *           "partId": "PART007",
                     *           "partName": "Milk Chocolate Truffles (12 ct)",
                     *           "lotId": "9127f772-062b-4f2c-a565-ae0f5d76edcf",
                     *           "quantity": 2900,
                     *           "expiry": "2027-01-01T13:11:00",
                     *           "nextLot": {
                     *             "counts": "9127f772-062b-4f2c-a565-ae0f5d76edcf",
                     *             "too_soon": "0ffff886-2f11-440c-838c-7936e1f4c0b0"
                     *           }
                     *         },
                     *         {
                     *           "partId": "PART011",
                     *           "partName": "Honey Roasted Cashews (8 oz)",
                     *           "lotId": "d087019c-c6c4-44d6-816a-ec3ab223000a",
                     *           "quantity": 410,
                     *           "expiry": "2027-01-01T08:47:00",
                     *           "nextLot": {
                     *             "counts": "d087019c-c6c4-44d6-816a-ec3ab223000a",
                     *             "too_soon": "d7fe2bac-d18e-4feb-a9cf-f26c2849e6ab"
                     *           }
                     *         }
                     *       ]
                     *     }
                     */
                    "application/json": components["schemas"]["LastDayReadingsResponse"];
                };
            };
            304: components["responses"]["NotModified"];
            401: components["responses"]["VisitorRequired"];
            404: components["responses"]["NotFound"];
            409: components["responses"]["ConflictRead"];
            410: components["responses"]["Gone"];
            422: components["responses"]["DataError"];
            429: components["responses"]["TooMany"];
            500: components["responses"]["ServerError"];
            503: components["responses"]["Unavailable"];
        };
    };
    getDayAhead: {
        parameters: {
            query?: {
                /** @description Which prepared day to read: friday (the default) or monday; on the public demo also base, the shared workspace. monday answers 404 not_found unless the install offers it; base on an install of your own answers 400 bad_request. */
                scenario?: components["parameters"]["ScenarioGet"];
            };
            header?: {
                /** @description An id of your own for this request: 8 to 64 letters, digits, dots, underscores or hyphens. The answer and the instance's log carry it; one is made when none is sent. */
                "X-Correlation-Id"?: components["parameters"]["CorrelationId"];
                /** @description The ETag of an earlier answer. While nothing has changed the call answers 304 with no body. */
                "If-None-Match"?: components["parameters"]["IfNoneMatch"];
            };
            path?: never;
            cookie?: never;
        };
        requestBody?: never;
        responses: {
            /** @description Both days, worked out now. */
            200: {
                headers: {
                    ETag: components["headers"]["ETagBody"];
                    "X-Correlation-Id": components["headers"]["XCorrelationId"];
                    [name: string]: unknown;
                };
                content: {
                    /**
                     * @example {
                     *       "context": {
                     *         "workspaceId": "v-5f0c9a1e77b2d340-friday",
                     *         "kind": "visitor",
                     *         "scenario": "friday",
                     *         "state": "active",
                     *         "generation": 1,
                     *         "revision": 0,
                     *         "planId": "pl-1-1",
                     *         "planRevision": 1,
                     *         "planningDate": "2026-12-11",
                     *         "rulesHash": "9f2c4a7e0b1d3c5f6a8e9d0c1b2a3f4e5d6c7b8a9f0e1d2c3b4a5f6e7d8c9b0a",
                     *         "snapshotId": "crunchco-2026-12-11",
                     *         "readOnly": false,
                     *         "expiresAt": "2026-12-12T10:00:00Z"
                     *       },
                     *       "today": {
                     *         "date": "2026-12-11",
                     *         "due": 97,
                     *         "ready": 94,
                     *         "short": 3,
                     *         "noLastingStock": 0,
                     *         "released": 0
                     *       },
                     *       "next": {
                     *         "date": "2026-12-14",
                     *         "due": 140,
                     *         "ready": 117,
                     *         "short": 23,
                     *         "noLastingStock": 0,
                     *         "released": 0
                     *       },
                     *       "becomeShort": {
                     *         "orders": 11,
                     *         "orderIds": [
                     *           "b8e0e0c0-f30e-404b-8a63-cf5e938ca4d3",
                     *           "e7ffbddd-8c73-447b-bf22-59daada08ebb",
                     *           "acae8c74-591d-42b8-9944-dbdf97470e04",
                     *           "72578952-4f23-415e-bcbc-4cef7f837de8",
                     *           "15de9d9c-1819-41fc-b581-713bf4e67bf8",
                     *           "1cda14d6-378b-4bcb-b798-6db10e03a302",
                     *           "53d7fca0-931f-4dcc-a48e-1daf6bafc25d",
                     *           "303deaa9-d47c-4c7c-8d10-b728d6e7ca4a",
                     *           "e832aa68-75e7-4d08-bd57-d95d3165bfe6",
                     *           "9b68eb0d-76a4-4415-98f7-c99cc63ff0d1",
                     *           "f24cc5c8-8484-40ce-9a83-07fe78b20833"
                     *         ],
                     *         "parts": [
                     *           {
                     *             "partId": "PART004",
                     *             "partName": "Gingerbread Cookies (10 ct)",
                     *             "orders": 11
                     *           }
                     *         ]
                     *       },
                     *       "recorded": false
                     *     }
                     */
                    "application/json": components["schemas"]["DayAheadResponse"];
                };
            };
            304: components["responses"]["NotModified"];
            400: components["responses"]["BadRequestRead"];
            401: components["responses"]["VisitorRequired"];
            404: components["responses"]["NotFound"];
            409: components["responses"]["ConflictRead"];
            410: components["responses"]["Gone"];
            422: components["responses"]["DataError"];
            429: components["responses"]["TooMany"];
            500: components["responses"]["ServerError"];
            503: components["responses"]["Unavailable"];
        };
    };
    refreshPlan: {
        parameters: {
            query?: {
                /** @description Which prepared day to work on: friday (the default) or monday. monday answers 404 not_found unless the install offers it. base, the shared workspace of the public demo, cannot be changed: 403 read_only on the demo, 400 bad_request on an install of your own. */
                scenario?: components["parameters"]["Scenario"];
            };
            header: {
                /** @description Send the value 1 with every call that changes something. Without it the call answers 403 csrf. */
                "X-Contrast-Request": components["parameters"]["ContrastRequest"];
                /** @description The workspace's generation you believe current. When the workspace was reset since, the call answers 409 generation_ended, so a change is never made on a workspace other than the one you read. */
                "X-Contrast-Generation"?: components["parameters"]["Generation"];
                /** @description An id of your own for this request: 8 to 64 letters, digits, dots, underscores or hyphens. The answer and the instance's log carry it; one is made when none is sent. */
                "X-Correlation-Id"?: components["parameters"]["CorrelationId"];
            };
            path?: never;
            cookie?: never;
        };
        /** @description No body, or {}. */
        requestBody?: {
            content: {
                "application/json": components["schemas"]["Empty"];
            };
        };
        responses: {
            /** @description The plan was made again. */
            200: {
                headers: {
                    "X-Correlation-Id": components["headers"]["XCorrelationId"];
                    [name: string]: unknown;
                };
                content: {
                    /**
                     * @example {
                     *       "published": false,
                     *       "previousPlanId": null,
                     *       "operationId": "op-1-2",
                     *       "context": {
                     *         "workspaceId": "v-5f0c9a1e77b2d340-friday",
                     *         "kind": "visitor",
                     *         "scenario": "friday",
                     *         "state": "active",
                     *         "generation": 1,
                     *         "revision": 0,
                     *         "planId": "pl-1-1",
                     *         "planRevision": 1,
                     *         "planningDate": "2026-12-11",
                     *         "rulesHash": "9f2c4a7e0b1d3c5f6a8e9d0c1b2a3f4e5d6c7b8a9f0e1d2c3b4a5f6e7d8c9b0a",
                     *         "snapshotId": "crunchco-2026-12-11",
                     *         "readOnly": false,
                     *         "expiresAt": "2026-12-12T10:00:00Z"
                     *       }
                     *     }
                     */
                    "application/json": components["schemas"]["RefreshResponse"];
                };
            };
            202: components["responses"]["Accepted"];
            400: components["responses"]["BadRequest"];
            401: components["responses"]["VisitorRequired"];
            403: components["responses"]["Forbidden"];
            404: components["responses"]["NotFound"];
            409: components["responses"]["Conflict"];
            410: components["responses"]["Gone"];
            413: components["responses"]["TooLarge"];
            422: components["responses"]["DataError"];
            429: components["responses"]["TooMany"];
            500: components["responses"]["ServerError"];
            503: components["responses"]["Unavailable"];
        };
    };
    previewRelease: {
        parameters: {
            query?: {
                /** @description Which prepared day to work on: friday (the default) or monday. monday answers 404 not_found unless the install offers it. base, the shared workspace of the public demo, cannot be changed: 403 read_only on the demo, 400 bad_request on an install of your own. */
                scenario?: components["parameters"]["Scenario"];
            };
            header: {
                /** @description Send the value 1 with every call that changes something. Without it the call answers 403 csrf. */
                "X-Contrast-Request": components["parameters"]["ContrastRequest"];
                /** @description The workspace's generation you believe current. When the workspace was reset since, the call answers 409 generation_ended, so a change is never made on a workspace other than the one you read. */
                "X-Contrast-Generation"?: components["parameters"]["Generation"];
                /** @description An id of your own for this request: 8 to 64 letters, digits, dots, underscores or hyphens. The answer and the instance's log carry it; one is made when none is sent. */
                "X-Correlation-Id"?: components["parameters"]["CorrelationId"];
            };
            path?: never;
            cookie?: never;
        };
        /** @description Which orders to release: the selection due_now for today's, or a list of order ids. */
        requestBody: {
            content: {
                "application/json": components["schemas"]["PreviewRequest"];
            };
        };
        responses: {
            /** @description The preview. The example, on the supplied data, selects 97 orders: 94 are in the release and 3 are left out. It is cut to one of 16 ingredients and three of the 94 orders, with picks for the first only. */
            200: {
                headers: {
                    "X-Correlation-Id": components["headers"]["XCorrelationId"];
                    [name: string]: unknown;
                };
                content: {
                    /**
                     * @example {
                     *       "context": {
                     *         "workspaceId": "v-5f0c9a1e77b2d340-friday",
                     *         "kind": "visitor",
                     *         "scenario": "friday",
                     *         "state": "active",
                     *         "generation": 1,
                     *         "revision": 0,
                     *         "planId": "pl-1-1",
                     *         "planRevision": 1,
                     *         "planningDate": "2026-12-11",
                     *         "rulesHash": "9f2c4a7e0b1d3c5f6a8e9d0c1b2a3f4e5d6c7b8a9f0e1d2c3b4a5f6e7d8c9b0a",
                     *         "snapshotId": "crunchco-2026-12-11",
                     *         "readOnly": false,
                     *         "expiresAt": "2026-12-12T10:00:00Z"
                     *       },
                     *       "previewToken": "pv-0b6e41d2c8a94f37b1e05d6a7c3f9e21",
                     *       "expiresAt": "2026-12-11T14:30:00Z",
                     *       "releaseDigest": "4c1d9e2f3a5b6c7d8e9f0a1b2c3d4e5f6a7b8c9d0e1f2a3b4c5d6e7f8a9b0c1d",
                     *       "totals": {
                     *         "orders": 94,
                     *         "baskets": 116,
                     *         "units": 813,
                     *         "lots": 23
                     *       },
                     *       "perPart": [
                     *         {
                     *           "partId": "PART001",
                     *           "partName": "Candy Canes (12 ct)",
                     *           "units": 70,
                     *           "lots": 7,
                     *           "orders": 36
                     *         }
                     *       ],
                     *       "orders": [
                     *         {
                     *           "position": 1,
                     *           "orderId": "6b5b39c2-515d-4611-a47b-e6fb13c4052d",
                     *           "customerName": "Hearthside Gifts",
                     *           "baskets": 1,
                     *           "units": 6,
                     *           "lots": 5,
                     *           "picks": [
                     *             {
                     *               "partId": "PART003",
                     *               "lotId": "111f92ef-a269-4ef6-8e60-475015b0d418",
                     *               "quantity": 2,
                     *               "expiry": "2027-01-11T14:26:00",
                     *               "lotKind": "supplied"
                     *             },
                     *             {
                     *               "partId": "PART004",
                     *               "lotId": "7c6c1fec-05e8-4c04-864c-c1be8d6d942e",
                     *               "quantity": 1,
                     *               "expiry": "2027-01-04T16:46:00",
                     *               "lotKind": "supplied"
                     *             },
                     *             {
                     *               "partId": "PART006",
                     *               "lotId": "ff7cdb7c-2da2-42eb-978b-c5a4f0ccee74",
                     *               "quantity": 1,
                     *               "expiry": "2027-01-10T12:46:00",
                     *               "lotKind": "supplied"
                     *             },
                     *             {
                     *               "partId": "PART009",
                     *               "lotId": "51ca52a8-a489-4d56-87fe-01083852c8cb",
                     *               "quantity": 1,
                     *               "expiry": "2027-01-24T11:05:00",
                     *               "lotKind": "supplied"
                     *             },
                     *             {
                     *               "partId": "PART016",
                     *               "lotId": "19c886cf-d4f4-49d1-9bdd-8bd3ce62d085",
                     *               "quantity": 1,
                     *               "expiry": "2027-01-25T15:42:00",
                     *               "lotKind": "supplied"
                     *             }
                     *           ],
                     *           "lines": [
                     *             {
                     *               "basketId": "PROD001",
                     *               "basketName": "Classic Holiday Cookie Basket",
                     *               "quantity": 1
                     *             }
                     *           ]
                     *         },
                     *         {
                     *           "position": 2,
                     *           "orderId": "ad061191-222e-43c2-9e75-a5d703dac452",
                     *           "customerName": "Evergreen Grocers",
                     *           "baskets": 1,
                     *           "units": 8,
                     *           "lots": 7,
                     *           "picks": [],
                     *           "lines": [
                     *             {
                     *               "basketId": "PROD007",
                     *               "basketName": "Winter Wonderland Grand Basket",
                     *               "quantity": 1
                     *             }
                     *           ]
                     *         },
                     *         {
                     *           "position": 3,
                     *           "orderId": "bd761a44-c58b-4fd0-9861-26de811d52f4",
                     *           "customerName": "Hilltop General Store",
                     *           "baskets": 1,
                     *           "units": 6,
                     *           "lots": 5,
                     *           "picks": [],
                     *           "lines": [
                     *             {
                     *               "basketId": "PROD006",
                     *               "basketName": "Fireside Snack Box",
                     *               "quantity": 1
                     *             }
                     *           ]
                     *         }
                     *       ],
                     *       "excluded": [
                     *         {
                     *           "position": 92,
                     *           "orderId": "de9a5575-66ce-4c5f-ba9e-02d317e45ac9",
                     *           "customerName": "Main Street Market",
                     *           "state": "short",
                     *           "primaryBlocker": {
                     *             "partId": "PART001",
                     *             "partName": "Candy Canes (12 ct)",
                     *             "needed": 2,
                     *             "availableAtTurn": 0,
                     *             "shortfall": 2,
                     *             "cause": "taken_by_earlier_orders"
                     *           }
                     *         },
                     *         {
                     *           "position": 93,
                     *           "orderId": "ee05a91c-f442-4a86-847b-0d0cd7c277d9",
                     *           "customerName": "Lakeview Supermarket",
                     *           "state": "short",
                     *           "primaryBlocker": {
                     *             "partId": "PART001",
                     *             "partName": "Candy Canes (12 ct)",
                     *             "needed": 4,
                     *             "availableAtTurn": 0,
                     *             "shortfall": 4,
                     *             "cause": "taken_by_earlier_orders"
                     *           }
                     *         },
                     *         {
                     *           "position": 95,
                     *           "orderId": "f294c2d5-434b-457e-93dc-c4f3388fcf41",
                     *           "customerName": "Riverbend Pharmacy",
                     *           "state": "short",
                     *           "primaryBlocker": {
                     *             "partId": "PART001",
                     *             "partName": "Candy Canes (12 ct)",
                     *             "needed": 2,
                     *             "availableAtTurn": 0,
                     *             "shortfall": 2,
                     *             "cause": "taken_by_earlier_orders"
                     *           }
                     *         }
                     *       ]
                     *     }
                     */
                    "application/json": components["schemas"]["PreviewResponse"];
                };
            };
            400: components["responses"]["BadRequest"];
            401: components["responses"]["VisitorRequired"];
            403: components["responses"]["Forbidden"];
            404: components["responses"]["NotFound"];
            409: components["responses"]["Conflict"];
            410: components["responses"]["Gone"];
            413: components["responses"]["TooLarge"];
            422: components["responses"]["DataError"];
            429: components["responses"]["TooMany"];
            500: components["responses"]["ServerError"];
            503: components["responses"]["Unavailable"];
        };
    };
    listReleases: {
        parameters: {
            query?: {
                /** @description Which prepared day to read: friday (the default) or monday; on the public demo also base, the shared workspace. monday answers 404 not_found unless the install offers it; base on an install of your own answers 400 bad_request. */
                scenario?: components["parameters"]["ScenarioGet"];
                /** @description Only the releases in this state. */
                state?: components["schemas"]["ReleaseState"];
                /** @description How many releases one page holds. */
                limit?: number;
                /** @description The nextCursor of the page before, to get the page after it. */
                cursor?: components["parameters"]["Cursor"];
            };
            header?: {
                /** @description An id of your own for this request: 8 to 64 letters, digits, dots, underscores or hyphens. The answer and the instance's log carry it; one is made when none is sent. */
                "X-Correlation-Id"?: components["parameters"]["CorrelationId"];
                /** @description The ETag of an earlier answer. While nothing has changed the call answers 304 with no body. */
                "If-None-Match"?: components["parameters"]["IfNoneMatch"];
            };
            path?: never;
            cookie?: never;
        };
        requestBody?: never;
        responses: {
            /** @description One page of releases; none on a first start. */
            200: {
                headers: {
                    ETag: components["headers"]["ETagBody"];
                    "X-Correlation-Id": components["headers"]["XCorrelationId"];
                    [name: string]: unknown;
                };
                content: {
                    "application/json": components["schemas"]["ReleaseList"];
                };
            };
            304: components["responses"]["NotModified"];
            400: components["responses"]["BadRequestRead"];
            401: components["responses"]["VisitorRequired"];
            404: components["responses"]["NotFound"];
            410: components["responses"]["Gone"];
            429: components["responses"]["TooMany"];
            500: components["responses"]["ServerError"];
            503: components["responses"]["Unavailable"];
        };
    };
    approveRelease: {
        parameters: {
            query?: {
                /** @description Which prepared day to work on: friday (the default) or monday. monday answers 404 not_found unless the install offers it. base, the shared workspace of the public demo, cannot be changed: 403 read_only on the demo, 400 bad_request on an install of your own. */
                scenario?: components["parameters"]["Scenario"];
            };
            header: {
                /** @description Send the value 1 with every call that changes something. Without it the call answers 403 csrf. */
                "X-Contrast-Request": components["parameters"]["ContrastRequest"];
                /** @description A new UUID (version 4, lower case) for each change. The same request sent again with the same key gets the first answer again and changes nothing twice; only a success is kept for its key. Without it the call answers 400 idempotency_key_required. */
                "Idempotency-Key": components["parameters"]["IdempotencyKey"];
                /** @description The workspace's generation you believe current. When the workspace was reset since, the call answers 409 generation_ended, so a change is never made on a workspace other than the one you read. */
                "X-Contrast-Generation"?: components["parameters"]["Generation"];
                /** @description An id of your own for this request: 8 to 64 letters, digits, dots, underscores or hyphens. The answer and the instance's log carry it; one is made when none is sent. */
                "X-Correlation-Id"?: components["parameters"]["CorrelationId"];
            };
            path?: never;
            cookie?: never;
        };
        /** @description The previewToken that POST /releases/preview answered. The token in this example is not a live one: preview first, then send the token you were given. */
        requestBody: {
            content: {
                /**
                 * @example {
                 *       "previewToken": "pv-0b6e41d2c8a94f37b1e05d6a7c3f9e21"
                 *     }
                 */
                "application/json": components["schemas"]["ReleaseRequest"];
            };
        };
        responses: {
            /** @description Released, with the packing task on its way. The example leaves out the release's orders and 15 of its 16 ingredients. */
            201: {
                headers: {
                    Location: components["headers"]["Location"];
                    "X-Correlation-Id": components["headers"]["XCorrelationId"];
                    "Idempotency-Replayed": components["headers"]["IdempotencyReplayed"];
                    [name: string]: unknown;
                };
                content: {
                    /**
                     * @example {
                     *       "context": {
                     *         "workspaceId": "v-5f0c9a1e77b2d340-friday",
                     *         "kind": "visitor",
                     *         "scenario": "friday",
                     *         "state": "active",
                     *         "generation": 1,
                     *         "revision": 1,
                     *         "planId": "pl-1-2",
                     *         "planRevision": 2,
                     *         "planningDate": "2026-12-11",
                     *         "rulesHash": "9f2c4a7e0b1d3c5f6a8e9d0c1b2a3f4e5d6c7b8a9f0e1d2c3b4a5f6e7d8c9b0a",
                     *         "snapshotId": "crunchco-2026-12-11",
                     *         "readOnly": false,
                     *         "expiresAt": "2026-12-12T10:00:00Z"
                     *       },
                     *       "release": {
                     *         "releaseId": "rel-1-1",
                     *         "state": "released",
                     *         "approvedAt": "2026-12-11T14:21:07Z",
                     *         "approvedBy": "visitor",
                     *         "planningDate": "2026-12-11",
                     *         "rulesHash": "9f2c4a7e0b1d3c5f6a8e9d0c1b2a3f4e5d6c7b8a9f0e1d2c3b4a5f6e7d8c9b0a",
                     *         "releaseDigest": "4c1d9e2f3a5b6c7d8e9f0a1b2c3d4e5f6a7b8c9d0e1f2a3b4c5d6e7f8a9b0c1d",
                     *         "planId": "pl-1-1",
                     *         "totals": {
                     *           "orders": 94,
                     *           "baskets": 116,
                     *           "units": 813,
                     *           "lots": 23
                     *         },
                     *         "perPart": [
                     *           {
                     *             "partId": "PART001",
                     *             "partName": "Candy Canes (12 ct)",
                     *             "units": 70,
                     *             "lots": 7,
                     *             "orders": 36
                     *           }
                     *         ],
                     *         "packingTask": {
                     *           "packingTaskId": "pk-1-1",
                     *           "state": "pending",
                     *           "workflowTaskId": null,
                     *           "subject": "v-5f0c9a1e77b2d340-friday/pk-1-1",
                     *           "route": "workflow",
                     *           "workflowTask": null
                     *         },
                     *         "packingStartedAt": null,
                     *         "cancelledAt": null,
                     *         "correlationId": "c-3f9a0c1d2e4b5a6978123abc"
                     *       },
                     *       "handoffOperation": {
                     *         "operationId": "op-1-3",
                     *         "kind": "handoff",
                     *         "state": "pending",
                     *         "subject": {
                     *           "type": "packing_task",
                     *           "id": "pk-1-1"
                     *         },
                     *         "step": "queued",
                     *         "createdAt": "2026-12-11T14:21:07Z",
                     *         "updatedAt": "2026-12-11T14:21:07Z",
                     *         "deadlineAt": null,
                     *         "pollAfterSeconds": 1,
                     *         "result": null,
                     *         "error": null,
                     *         "correlationId": "c-3f9a0c1d2e4b5a6978123abc"
                     *       }
                     *     }
                     */
                    "application/json": components["schemas"]["ReleaseCreated"];
                };
            };
            400: components["responses"]["BadRequest"];
            401: components["responses"]["VisitorRequired"];
            403: components["responses"]["Forbidden"];
            404: components["responses"]["NotFound"];
            409: components["responses"]["Conflict"];
            410: components["responses"]["Gone"];
            413: components["responses"]["TooLarge"];
            422: components["responses"]["DataError"];
            429: components["responses"]["TooMany"];
            500: components["responses"]["ServerError"];
            503: components["responses"]["Unavailable"];
        };
    };
    getRelease: {
        parameters: {
            query?: {
                /** @description Which prepared day to read: friday (the default) or monday; on the public demo also base, the shared workspace. monday answers 404 not_found unless the install offers it; base on an install of your own answers 400 bad_request. */
                scenario?: components["parameters"]["ScenarioGet"];
            };
            header?: {
                /** @description An id of your own for this request: 8 to 64 letters, digits, dots, underscores or hyphens. The answer and the instance's log carry it; one is made when none is sent. */
                "X-Correlation-Id"?: components["parameters"]["CorrelationId"];
                /** @description The ETag of an earlier answer. While nothing has changed the call answers 304 with no body. */
                "If-None-Match"?: components["parameters"]["IfNoneMatch"];
            };
            path: {
                /**
                 * @description A release's id, from POST /releases or GET /releases. There is none until orders are released; the first of a first start is rel-1-1.
                 * @example rel-1-1
                 */
                releaseId: components["parameters"]["ReleaseId"];
            };
            cookie?: never;
        };
        requestBody?: never;
        responses: {
            /** @description The release. */
            200: {
                headers: {
                    ETag: components["headers"]["ETagBody"];
                    "X-Correlation-Id": components["headers"]["XCorrelationId"];
                    [name: string]: unknown;
                };
                content: {
                    "application/json": components["schemas"]["ReleaseEnvelope"];
                };
            };
            304: components["responses"]["NotModified"];
            400: components["responses"]["BadRequestRead"];
            401: components["responses"]["VisitorRequired"];
            404: components["responses"]["NotFound"];
            409: components["responses"]["ConflictRead"];
            410: components["responses"]["Gone"];
            429: components["responses"]["TooMany"];
            500: components["responses"]["ServerError"];
            503: components["responses"]["Unavailable"];
        };
    };
    cancelRelease: {
        parameters: {
            query?: {
                /** @description Which prepared day to work on: friday (the default) or monday. monday answers 404 not_found unless the install offers it. base, the shared workspace of the public demo, cannot be changed: 403 read_only on the demo, 400 bad_request on an install of your own. */
                scenario?: components["parameters"]["Scenario"];
            };
            header: {
                /** @description Send the value 1 with every call that changes something. Without it the call answers 403 csrf. */
                "X-Contrast-Request": components["parameters"]["ContrastRequest"];
                /** @description A new UUID (version 4, lower case) for each change. The same request sent again with the same key gets the first answer again and changes nothing twice; only a success is kept for its key. Without it the call answers 400 idempotency_key_required. */
                "Idempotency-Key": components["parameters"]["IdempotencyKey"];
                /** @description The workspace's generation you believe current. When the workspace was reset since, the call answers 409 generation_ended, so a change is never made on a workspace other than the one you read. */
                "X-Contrast-Generation"?: components["parameters"]["Generation"];
                /** @description An id of your own for this request: 8 to 64 letters, digits, dots, underscores or hyphens. The answer and the instance's log carry it; one is made when none is sent. */
                "X-Correlation-Id"?: components["parameters"]["CorrelationId"];
            };
            path: {
                /**
                 * @description A release's id, from POST /releases or GET /releases. There is none until orders are released; the first of a first start is rel-1-1.
                 * @example rel-1-1
                 */
                releaseId: components["parameters"]["ReleaseId"];
            };
            cookie?: never;
        };
        /** @description May be left out, or carry a reason for the record. */
        requestBody?: {
            content: {
                "application/json": components["schemas"]["CancelRequest"];
            };
        };
        responses: {
            /** @description The release was cancelled. */
            200: {
                headers: {
                    "X-Correlation-Id": components["headers"]["XCorrelationId"];
                    "Idempotency-Replayed": components["headers"]["IdempotencyReplayed"];
                    [name: string]: unknown;
                };
                content: {
                    "application/json": components["schemas"]["ReleaseEnvelope"];
                };
            };
            400: components["responses"]["BadRequest"];
            401: components["responses"]["VisitorRequired"];
            403: components["responses"]["Forbidden"];
            404: components["responses"]["NotFound"];
            409: components["responses"]["Conflict"];
            410: components["responses"]["Gone"];
            413: components["responses"]["TooLarge"];
            429: components["responses"]["TooMany"];
            500: components["responses"]["ServerError"];
            503: components["responses"]["Unavailable"];
        };
    };
    startPacking: {
        parameters: {
            query?: {
                /** @description Which prepared day to work on: friday (the default) or monday. monday answers 404 not_found unless the install offers it. base, the shared workspace of the public demo, cannot be changed: 403 read_only on the demo, 400 bad_request on an install of your own. */
                scenario?: components["parameters"]["Scenario"];
            };
            header: {
                /** @description Send the value 1 with every call that changes something. Without it the call answers 403 csrf. */
                "X-Contrast-Request": components["parameters"]["ContrastRequest"];
                /** @description A new UUID (version 4, lower case) for each change. The same request sent again with the same key gets the first answer again and changes nothing twice; only a success is kept for its key. Without it the call answers 400 idempotency_key_required. */
                "Idempotency-Key": components["parameters"]["IdempotencyKey"];
                /** @description The workspace's generation you believe current. When the workspace was reset since, the call answers 409 generation_ended, so a change is never made on a workspace other than the one you read. */
                "X-Contrast-Generation"?: components["parameters"]["Generation"];
                /** @description An id of your own for this request: 8 to 64 letters, digits, dots, underscores or hyphens. The answer and the instance's log carry it; one is made when none is sent. */
                "X-Correlation-Id"?: components["parameters"]["CorrelationId"];
            };
            path: {
                /**
                 * @description A release's id, from POST /releases or GET /releases. There is none until orders are released; the first of a first start is rel-1-1.
                 * @example rel-1-1
                 */
                releaseId: components["parameters"]["ReleaseId"];
            };
            cookie?: never;
        };
        /** @description No body, or {}. */
        requestBody?: {
            content: {
                "application/json": components["schemas"]["Empty"];
            };
        };
        responses: {
            /** @description Only on an install whose packing tasks stay in Contrast's own table (CONTRAST_PACKING_ROUTE=table): the release, with packing started. */
            200: {
                headers: {
                    [name: string]: unknown;
                };
                content: {
                    "application/json": components["schemas"]["ReleaseEnvelope"];
                };
            };
            202: components["responses"]["Accepted"];
            400: components["responses"]["BadRequest"];
            401: components["responses"]["VisitorRequired"];
            403: components["responses"]["Forbidden"];
            404: components["responses"]["NotFound"];
            409: components["responses"]["Conflict"];
            410: components["responses"]["Gone"];
            429: components["responses"]["TooMany"];
            500: components["responses"]["ServerError"];
            503: components["responses"]["Unavailable"];
        };
    };
    sendPacking: {
        parameters: {
            query?: {
                /** @description Which prepared day to work on: friday (the default) or monday. monday answers 404 not_found unless the install offers it. base, the shared workspace of the public demo, cannot be changed: 403 read_only on the demo, 400 bad_request on an install of your own. */
                scenario?: components["parameters"]["Scenario"];
            };
            header: {
                /** @description Send the value 1 with every call that changes something. Without it the call answers 403 csrf. */
                "X-Contrast-Request": components["parameters"]["ContrastRequest"];
                /** @description A new UUID (version 4, lower case) for each change. The same request sent again with the same key gets the first answer again and changes nothing twice; only a success is kept for its key. Without it the call answers 400 idempotency_key_required. */
                "Idempotency-Key": components["parameters"]["IdempotencyKey"];
                /** @description The workspace's generation you believe current. When the workspace was reset since, the call answers 409 generation_ended, so a change is never made on a workspace other than the one you read. */
                "X-Contrast-Generation"?: components["parameters"]["Generation"];
                /** @description An id of your own for this request: 8 to 64 letters, digits, dots, underscores or hyphens. The answer and the instance's log carry it; one is made when none is sent. */
                "X-Correlation-Id"?: components["parameters"]["CorrelationId"];
            };
            path: {
                /**
                 * @description A release's id, from POST /releases or GET /releases. There is none until orders are released; the first of a first start is rel-1-1.
                 * @example rel-1-1
                 */
                releaseId: components["parameters"]["ReleaseId"];
            };
            cookie?: never;
        };
        /** @description No body, or {}. */
        requestBody?: {
            content: {
                "application/json": components["schemas"]["Empty"];
            };
        };
        responses: {
            202: components["responses"]["Accepted"];
            400: components["responses"]["BadRequest"];
            401: components["responses"]["VisitorRequired"];
            403: components["responses"]["Forbidden"];
            404: components["responses"]["NotFound"];
            409: components["responses"]["Conflict"];
            410: components["responses"]["Gone"];
            429: components["responses"]["TooMany"];
            500: components["responses"]["ServerError"];
            503: components["responses"]["Unavailable"];
        };
    };
    listPicks: {
        parameters: {
            query?: {
                /** @description Which prepared day to read: friday (the default) or monday; on the public demo also base, the shared workspace. monday answers 404 not_found unless the install offers it; base on an install of your own answers 400 bad_request. */
                scenario?: components["parameters"]["ScenarioGet"];
            };
            header?: {
                /** @description An id of your own for this request: 8 to 64 letters, digits, dots, underscores or hyphens. The answer and the instance's log carry it; one is made when none is sent. */
                "X-Correlation-Id"?: components["parameters"]["CorrelationId"];
                /** @description The ETag of an earlier answer. While nothing has changed the call answers 304 with no body. */
                "If-None-Match"?: components["parameters"]["IfNoneMatch"];
            };
            path: {
                /**
                 * @description A release's id, from POST /releases or GET /releases. There is none until orders are released; the first of a first start is rel-1-1.
                 * @example rel-1-1
                 */
                releaseId: components["parameters"]["ReleaseId"];
            };
            cookie?: never;
        };
        requestBody?: never;
        responses: {
            /** @description The picks. The example is the first release of a first start after one scan, cut to three of its 94 orders. */
            200: {
                headers: {
                    ETag: components["headers"]["ETagBody"];
                    "X-Correlation-Id": components["headers"]["XCorrelationId"];
                    [name: string]: unknown;
                };
                content: {
                    /**
                     * @example {
                     *       "context": {
                     *         "workspaceId": "base",
                     *         "kind": "base",
                     *         "scenario": "friday",
                     *         "state": "active",
                     *         "generation": 1,
                     *         "revision": 1,
                     *         "planId": "pl-1-2",
                     *         "planRevision": 2,
                     *         "planningDate": "2026-12-11",
                     *         "rulesHash": "9f2c4a7e0b1d3c5f6a8e9d0c1b2a3f4e5d6c7b8a9f0e1d2c3b4a5f6e7d8c9b0a",
                     *         "snapshotId": "crunchco-2026-12-11",
                     *         "readOnly": false,
                     *         "expiresAt": null
                     *       },
                     *       "releaseId": "rel-1-1",
                     *       "lines": 534,
                     *       "picked": 1,
                     *       "orders": [
                     *         {
                     *           "orderId": "6b5b39c2-515d-4611-a47b-e6fb13c4052d",
                     *           "position": 1,
                     *           "lines": 5,
                     *           "picked": 1
                     *         },
                     *         {
                     *           "orderId": "ad061191-222e-43c2-9e75-a5d703dac452",
                     *           "position": 2,
                     *           "lines": 7,
                     *           "picked": 0
                     *         },
                     *         {
                     *           "orderId": "bd761a44-c58b-4fd0-9861-26de811d52f4",
                     *           "position": 3,
                     *           "lines": 5,
                     *           "picked": 0
                     *         }
                     *       ],
                     *       "picks": [
                     *         {
                     *           "pickId": "pi-1",
                     *           "orderId": "6b5b39c2-515d-4611-a47b-e6fb13c4052d",
                     *           "position": 1,
                     *           "customerName": "Hearthside Gifts",
                     *           "lotId": "111f92ef-a269-4ef6-8e60-475015b0d418",
                     *           "partId": "PART003",
                     *           "partName": "Butter Sugar Cookies (12 ct)",
                     *           "quantity": 2,
                     *           "state": "picked",
                     *           "source": "api",
                     *           "pickedAt": "2026-12-18T19:00:00Z",
                     *           "undoneAt": null
                     *         }
                     *       ],
                     *       "tryRefused": [
                     *         {
                     *           "code": "rel-1-1 PART016 c6556972-5662-48dc-944a-6d19e3ad777a",
                     *           "lotId": "c6556972-5662-48dc-944a-6d19e3ad777a",
                     *           "partId": "PART016",
                     *           "partName": "Gift Basket & Wrap Set",
                     *           "expiry": "2027-01-29",
                     *           "reason": "earlier_lot_first"
                     *         },
                     *         {
                     *           "code": "rel-1-1 PART016 e8df585d-7a65-4cfa-8c0c-ad79a49d7bdd",
                     *           "lotId": "e8df585d-7a65-4cfa-8c0c-ad79a49d7bdd",
                     *           "partId": "PART016",
                     *           "partName": "Gift Basket & Wrap Set",
                     *           "expiry": "2026-11-30",
                     *           "reason": "may_not_ship"
                     *         }
                     *       ]
                     *     }
                     */
                    "application/json": components["schemas"]["Picks"];
                };
            };
            304: components["responses"]["NotModified"];
            400: components["responses"]["BadRequestRead"];
            401: components["responses"]["VisitorRequired"];
            404: components["responses"]["NotFound"];
            409: components["responses"]["ConflictRead"];
            410: components["responses"]["Gone"];
            429: components["responses"]["TooMany"];
            500: components["responses"]["ServerError"];
            503: components["responses"]["Unavailable"];
        };
    };
    recordPick: {
        parameters: {
            query?: {
                /** @description Which prepared day to work on: friday (the default) or monday. monday answers 404 not_found unless the install offers it. base, the shared workspace of the public demo, cannot be changed: 403 read_only on the demo, 400 bad_request on an install of your own. */
                scenario?: components["parameters"]["Scenario"];
            };
            header: {
                /** @description Send the value 1 with every call that changes something. Without it the call answers 403 csrf. */
                "X-Contrast-Request": components["parameters"]["ContrastRequest"];
                /** @description A new UUID (version 4, lower case) for each change. The same request sent again with the same key gets the first answer again and changes nothing twice; only a success is kept for its key. Without it the call answers 400 idempotency_key_required. */
                "Idempotency-Key": components["parameters"]["IdempotencyKey"];
                /** @description The workspace's generation you believe current. When the workspace was reset since, the call answers 409 generation_ended, so a change is never made on a workspace other than the one you read. */
                "X-Contrast-Generation"?: components["parameters"]["Generation"];
                /** @description An id of your own for this request: 8 to 64 letters, digits, dots, underscores or hyphens. The answer and the instance's log carry it; one is made when none is sent. */
                "X-Correlation-Id"?: components["parameters"]["CorrelationId"];
            };
            path: {
                /**
                 * @description A release's id, from POST /releases or GET /releases. There is none until orders are released; the first of a first start is rel-1-1.
                 * @example rel-1-1
                 */
                releaseId: components["parameters"]["ReleaseId"];
            };
            cookie?: never;
        };
        /** @description The code scanned or typed: the lot as the packing list's Lot column shows it, from GET /releases/{releaseId}. */
        requestBody: {
            content: {
                "application/json": components["schemas"]["PickScan"];
            };
        };
        responses: {
            /** @description The pick, or the reason the scan is refused. The example is the first line of the first release of a first start. */
            200: {
                headers: {
                    "X-Correlation-Id": components["headers"]["XCorrelationId"];
                    "Idempotency-Replayed": components["headers"]["IdempotencyReplayed"];
                    [name: string]: unknown;
                };
                content: {
                    /**
                     * @example {
                     *       "context": {
                     *         "workspaceId": "base",
                     *         "kind": "base",
                     *         "scenario": "friday",
                     *         "state": "active",
                     *         "generation": 1,
                     *         "revision": 1,
                     *         "planId": "pl-1-2",
                     *         "planRevision": 2,
                     *         "planningDate": "2026-12-11",
                     *         "rulesHash": "9f2c4a7e0b1d3c5f6a8e9d0c1b2a3f4e5d6c7b8a9f0e1d2c3b4a5f6e7d8c9b0a",
                     *         "snapshotId": "crunchco-2026-12-11",
                     *         "readOnly": false,
                     *         "expiresAt": null
                     *       },
                     *       "result": "picked",
                     *       "reason": null,
                     *       "message": "Picked 2 from lot 111f92ef: Butter Sugar Cookies (12 ct) for queue 1, Hearthside Gifts (1 of 5 lines).",
                     *       "pick": {
                     *         "pickId": "pi-1",
                     *         "orderId": "6b5b39c2-515d-4611-a47b-e6fb13c4052d",
                     *         "position": 1,
                     *         "customerName": "Hearthside Gifts",
                     *         "lotId": "111f92ef-a269-4ef6-8e60-475015b0d418",
                     *         "partId": "PART003",
                     *         "partName": "Butter Sugar Cookies (12 ct)",
                     *         "quantity": 2,
                     *         "state": "picked",
                     *         "source": "api",
                     *         "pickedAt": "2026-12-18T19:00:00Z",
                     *         "undoneAt": null
                     *       },
                     *       "order": {
                     *         "orderId": "6b5b39c2-515d-4611-a47b-e6fb13c4052d",
                     *         "position": 1,
                     *         "lines": 5,
                     *         "picked": 1
                     *       },
                     *       "release": {
                     *         "lines": 534,
                     *         "picked": 1
                     *       },
                     *       "lot": null,
                     *       "useLot": null,
                     *       "rule": null,
                     *       "trace": {
                     *         "sessionId": 295,
                     *         "href": "/csp/sc/EnsPortal.VisualTrace.zen?SESSIONID=295&$NAMESPACE=SC"
                     *       }
                     *     }
                     */
                    "application/json": components["schemas"]["PickAnswer"];
                };
            };
            400: components["responses"]["BadRequest"];
            401: components["responses"]["VisitorRequired"];
            403: components["responses"]["Forbidden"];
            404: components["responses"]["NotFound"];
            409: components["responses"]["Conflict"];
            410: components["responses"]["Gone"];
            413: components["responses"]["TooLarge"];
            429: components["responses"]["TooMany"];
            500: components["responses"]["ServerError"];
            503: components["responses"]["Unavailable"];
        };
    };
    undoPick: {
        parameters: {
            query?: {
                /** @description Which prepared day to work on: friday (the default) or monday. monday answers 404 not_found unless the install offers it. base, the shared workspace of the public demo, cannot be changed: 403 read_only on the demo, 400 bad_request on an install of your own. */
                scenario?: components["parameters"]["Scenario"];
            };
            header: {
                /** @description Send the value 1 with every call that changes something. Without it the call answers 403 csrf. */
                "X-Contrast-Request": components["parameters"]["ContrastRequest"];
                /** @description A new UUID (version 4, lower case) for each change. The same request sent again with the same key gets the first answer again and changes nothing twice; only a success is kept for its key. Without it the call answers 400 idempotency_key_required. */
                "Idempotency-Key": components["parameters"]["IdempotencyKey"];
                /** @description The workspace's generation you believe current. When the workspace was reset since, the call answers 409 generation_ended, so a change is never made on a workspace other than the one you read. */
                "X-Contrast-Generation"?: components["parameters"]["Generation"];
                /** @description An id of your own for this request: 8 to 64 letters, digits, dots, underscores or hyphens. The answer and the instance's log carry it; one is made when none is sent. */
                "X-Correlation-Id"?: components["parameters"]["CorrelationId"];
            };
            path: {
                /**
                 * @description A release's id, from POST /releases or GET /releases. There is none until orders are released; the first of a first start is rel-1-1.
                 * @example rel-1-1
                 */
                releaseId: components["parameters"]["ReleaseId"];
                /**
                 * @description A pick's id, from POST /releases/{releaseId}/picks or GET /releases/{releaseId}/picks.
                 * @example pi-1
                 */
                pickId: string;
            };
            cookie?: never;
        };
        /** @description No body, or {}. */
        requestBody?: {
            content: {
                "application/json": components["schemas"]["Empty"];
            };
        };
        responses: {
            /** @description The pick undone, or refused when it was undone already. */
            200: {
                headers: {
                    "X-Correlation-Id": components["headers"]["XCorrelationId"];
                    "Idempotency-Replayed": components["headers"]["IdempotencyReplayed"];
                    [name: string]: unknown;
                };
                content: {
                    "application/json": components["schemas"]["PickAnswer"];
                };
            };
            400: components["responses"]["BadRequest"];
            401: components["responses"]["VisitorRequired"];
            403: components["responses"]["Forbidden"];
            404: components["responses"]["NotFound"];
            409: components["responses"]["Conflict"];
            410: components["responses"]["Gone"];
            429: components["responses"]["TooMany"];
            500: components["responses"]["ServerError"];
            503: components["responses"]["Unavailable"];
        };
    };
    listShortages: {
        parameters: {
            query?: {
                /** @description Which prepared day to read: friday (the default) or monday; on the public demo also base, the shared workspace. monday answers 404 not_found unless the install offers it; base on an install of your own answers 400 bad_request. */
                scenario?: components["parameters"]["ScenarioGet"];
                /** @description Only the shortages in this state. */
                state?: components["schemas"]["EpisodeState"];
                /** @description How many shortages one page holds. */
                limit?: number;
                /** @description The nextCursor of the page before, to get the page after it. */
                cursor?: components["parameters"]["Cursor"];
            };
            header?: {
                /** @description An id of your own for this request: 8 to 64 letters, digits, dots, underscores or hyphens. The answer and the instance's log carry it; one is made when none is sent. */
                "X-Correlation-Id"?: components["parameters"]["CorrelationId"];
                /** @description The ETag of an earlier answer. While nothing has changed the call answers 304 with no body. */
                "If-None-Match"?: components["parameters"]["IfNoneMatch"];
            };
            path?: never;
            cookie?: never;
        };
        requestBody?: never;
        responses: {
            /** @description One page of shortages. On a first start there is one: candy canes, se-1-PART001-1. */
            200: {
                headers: {
                    ETag: components["headers"]["ETagBody"];
                    "X-Correlation-Id": components["headers"]["XCorrelationId"];
                    [name: string]: unknown;
                };
                content: {
                    /**
                     * @example {
                     *       "context": {
                     *         "workspaceId": "v-5f0c9a1e77b2d340-friday",
                     *         "kind": "visitor",
                     *         "scenario": "friday",
                     *         "state": "active",
                     *         "generation": 1,
                     *         "revision": 0,
                     *         "planId": "pl-1-1",
                     *         "planRevision": 1,
                     *         "planningDate": "2026-12-11",
                     *         "rulesHash": "9f2c4a7e0b1d3c5f6a8e9d0c1b2a3f4e5d6c7b8a9f0e1d2c3b4a5f6e7d8c9b0a",
                     *         "snapshotId": "crunchco-2026-12-11",
                     *         "readOnly": false,
                     *         "expiresAt": "2026-12-12T10:00:00Z"
                     *       },
                     *       "items": [
                     *         {
                     *           "episodeId": "se-1-PART001-1",
                     *           "partId": "PART001",
                     *           "partName": "Candy Canes (12 ct)",
                     *           "state": "decision_required",
                     *           "decisionRequired": true,
                     *           "openedAt": "2026-12-11T14:00:00Z",
                     *           "resolvedAt": null,
                     *           "evidenceRevision": 1,
                     *           "figures": {
                     *             "blockedOrders": {
                     *               "overdue": 0,
                     *               "today": 3,
                     *               "next_7_days": 48,
                     *               "later": 198,
                     *               "total": 249
                     *             },
                     *             "unitsShort": 532
                     *           },
                     *           "decisionIssue": null,
                     *           "actionOutstanding": null,
                     *           "lastTrigger": null,
                     *           "resolvedPlanId": null,
                     *           "previousAction": null
                     *         }
                     *       ],
                     *       "page": {
                     *         "limit": 50,
                     *         "nextCursor": null,
                     *         "total": 1
                     *       }
                     *     }
                     */
                    "application/json": components["schemas"]["ShortageList"];
                };
            };
            304: components["responses"]["NotModified"];
            400: components["responses"]["BadRequestRead"];
            401: components["responses"]["VisitorRequired"];
            404: components["responses"]["NotFound"];
            410: components["responses"]["Gone"];
            429: components["responses"]["TooMany"];
            500: components["responses"]["ServerError"];
            503: components["responses"]["Unavailable"];
        };
    };
    getShortage: {
        parameters: {
            query?: {
                /** @description Which prepared day to read: friday (the default) or monday; on the public demo also base, the shared workspace. monday answers 404 not_found unless the install offers it; base on an install of your own answers 400 bad_request. */
                scenario?: components["parameters"]["ScenarioGet"];
            };
            header?: {
                /** @description An id of your own for this request: 8 to 64 letters, digits, dots, underscores or hyphens. The answer and the instance's log carry it; one is made when none is sent. */
                "X-Correlation-Id"?: components["parameters"]["CorrelationId"];
                /** @description The ETag of an earlier answer. While nothing has changed the call answers 304 with no body. */
                "If-None-Match"?: components["parameters"]["IfNoneMatch"];
            };
            path: {
                /**
                 * @description A shortage's id, from GET /shortages. Ids change at a reset: se-1-PART001-1 becomes se-2-PART001-1.
                 * @example se-1-PART001-1
                 */
                episodeId: components["parameters"]["EpisodeId"];
            };
            cookie?: never;
        };
        requestBody?: never;
        responses: {
            /** @description The shortage. */
            200: {
                headers: {
                    ETag: components["headers"]["ETagBody"];
                    "X-Correlation-Id": components["headers"]["XCorrelationId"];
                    [name: string]: unknown;
                };
                content: {
                    /**
                     * @example {
                     *       "context": {
                     *         "workspaceId": "v-5f0c9a1e77b2d340-friday",
                     *         "kind": "visitor",
                     *         "scenario": "friday",
                     *         "state": "active",
                     *         "generation": 1,
                     *         "revision": 0,
                     *         "planId": "pl-1-1",
                     *         "planRevision": 1,
                     *         "planningDate": "2026-12-11",
                     *         "rulesHash": "9f2c4a7e0b1d3c5f6a8e9d0c1b2a3f4e5d6c7b8a9f0e1d2c3b4a5f6e7d8c9b0a",
                     *         "snapshotId": "crunchco-2026-12-11",
                     *         "readOnly": false,
                     *         "expiresAt": "2026-12-12T10:00:00Z"
                     *       },
                     *       "shortage": {
                     *         "episodeId": "se-1-PART001-1",
                     *         "partId": "PART001",
                     *         "partName": "Candy Canes (12 ct)",
                     *         "state": "decision_required",
                     *         "decisionRequired": true,
                     *         "openedAt": "2026-12-11T14:00:00Z",
                     *         "resolvedAt": null,
                     *         "evidenceRevision": 1,
                     *         "figures": {
                     *           "blockedOrders": {
                     *             "overdue": 0,
                     *             "today": 3,
                     *             "next_7_days": 48,
                     *             "later": 198,
                     *             "total": 249
                     *           },
                     *           "unitsShort": 532
                     *         },
                     *         "decisionIssue": {
                     *           "decisionIssueId": "di-1-PART001-1-r1",
                     *           "evidenceRevision": 1,
                     *           "state": "awaiting_decision",
                     *           "route": "api",
                     *           "productIssueUid": "CONTRAST-D-A033EBA5B9020AC0DA1AA9A5",
                     *           "workflowTaskId": "82",
                     *           "options": [
                     *             {
                     *               "optionId": "ask_dock",
                     *               "letter": "A",
                     *               "legal": true,
                     *               "sentence": "Ask the dock whether a shipment of the part has arrived. Asking commits to nothing; receiving it is a separate step.",
                     *               "shipmentId": "a91f55ee-528e-43a5-9dfc-97b445ea05e6",
                     *               "factIds": [
                     *                 "shipment:a91f55ee-528e-43a5-9dfc-97b445ea05e6",
                     *                 "option:ask_dock"
                     *               ],
                     *               "effect": {
                     *                 "computed": true,
                     *                 "ordersGained": 56,
                     *                 "gainedDueNow": 3,
                     *                 "basketsGained": 121,
                     *                 "ordersLost": 0,
                     *                 "basketsLost": 0,
                     *                 "netOrders": 56,
                     *                 "netBaskets": 121,
                     *                 "basis": "verified_receipt_with_expiry",
                     *                 "lostByPart": [],
                     *                 "calculating": false
                     *               }
                     *             },
                     *             {
                     *               "optionId": "chase_supplier",
                     *               "letter": "B",
                     *               "legal": true,
                     *               "sentence": "Ask the supplier for a firm date for a shipment of the part.",
                     *               "shipmentId": "d9882c88-e199-4d8b-a7c6-42243814230c",
                     *               "factIds": [
                     *                 "shipment:d9882c88-e199-4d8b-a7c6-42243814230c",
                     *                 "option:chase_supplier"
                     *               ],
                     *               "effect": {
                     *                 "computed": true,
                     *                 "ordersGained": 104,
                     *                 "gainedDueNow": 3,
                     *                 "basketsGained": 225,
                     *                 "ordersLost": 9,
                     *                 "basketsLost": 15,
                     *                 "netOrders": 95,
                     *                 "netBaskets": 210,
                     *                 "basis": "verified_receipt_with_expiry",
                     *                 "lostByPart": [
                     *                   {
                     *                     "partId": "PART004",
                     *                     "partName": "Gingerbread Cookies (10 ct)",
                     *                     "orders": 9,
                     *                     "baskets": 15
                     *                   }
                     *                 ],
                     *                 "calculating": false
                     *               }
                     *             },
                     *             {
                     *               "optionId": "hold_review",
                     *               "letter": "C",
                     *               "legal": true,
                     *               "sentence": "Hold the blocked orders until the next day's review.",
                     *               "shipmentId": null,
                     *               "factIds": [
                     *                 "option:hold_review"
                     *               ],
                     *               "effect": null
                     *             }
                     *           ],
                     *           "chosen": null,
                     *           "simulated": false,
                     *           "productSteps": {
                     *             "raise": {
                     *               "state": "done",
                     *               "at": "2026-12-11T14:00:04Z",
                     *               "issueUid": "CONTRAST-D-A033EBA5B9020AC0DA1AA9A5",
                     *               "kpiName": null
                     *             },
                     *             "analyse": {
                     *               "state": "done",
                     *               "at": "2026-12-11T14:00:09Z",
                     *               "processName": "Contrast.BP.ShortageAnalysis"
                     *             },
                     *             "task": {
                     *               "state": "in_progress",
                     *               "at": null,
                     *               "workflowTaskId": "82"
                     *             }
                     *           },
                     *           "failureCause": null
                     *         },
                     *         "actionOutstanding": null,
                     *         "lastTrigger": null,
                     *         "resolvedPlanId": null,
                     *         "previousAction": null
                     *       },
                     *       "evidence": {
                     *         "bundleHash": "7e3a1f0c2b4d6e8f9a0b1c2d3e4f5a6b7c8d9e0f1a2b3c4d5e6f7a8b9c0d1e2f",
                     *         "factCount": 100,
                     *         "blockedOrdersByGroup": {
                     *           "today": [
                     *             {
                     *               "position": 93,
                     *               "orderId": "ee05a91c-f442-4a86-847b-0d0cd7c277d9",
                     *               "customerId": "CUST007",
                     *               "customerName": "Lakeview Supermarket",
                     *               "remainingBaskets": 2,
                     *               "placedDate": "2026-12-08",
                     *               "committedShipDate": "2026-12-11",
                     *               "dueGroup": "today",
                     *               "state": "short",
                     *               "primaryBlocker": {
                     *                 "partId": "PART001",
                     *                 "partName": "Candy Canes (12 ct)",
                     *                 "needed": 4,
                     *                 "availableAtTurn": 0,
                     *                 "shortfall": 4,
                     *                 "cause": "taken_by_earlier_orders"
                     *               },
                     *               "blockerCount": 1,
                     *               "nextAction": "decide_shortage",
                     *               "releaseId": null,
                     *               "packingState": null,
                     *               "expiryBoundary": "2027-01-01"
                     *             }
                     *           ]
                     *         },
                     *         "lots": [],
                     *         "inbound": [],
                     *         "receipts": [],
                     *         "options": [
                     *           "ask_dock",
                     *           "chase_supplier",
                     *           "hold_review"
                     *         ],
                     *         "rulesPick": "ask_dock",
                     *         "proposal": {
                     *           "source": "rules",
                     *           "aiMode": "rules",
                     *           "fallbackReason": "no_key",
                     *           "ranking": [
                     *             "ask_dock",
                     *             "chase_supplier",
                     *             "hold_review"
                     *           ],
                     *           "factIds": [
                     *             "option:ask_dock",
                     *             "shipment:a91f55ee-528e-43a5-9dfc-97b445ea05e6",
                     *             "effect:a91f55ee-528e-43a5-9dfc-97b445ea05e6"
                     *           ],
                     *           "sentenceIds": [
                     *             "pick_ask_dock_frees_due_now",
                     *             "effect_net"
                     *           ],
                     *           "questionIds": [],
                     *           "rendered": [
                     *             "Shipment a91f55ee from Prairie Crunch Snacks (117 packs of candy canes), expected Fri 11 Dec, would make the 3 orders due now ready with none becoming short, so the dock is asked about it first.",
                     *             "If the Prairie Crunch Snacks shipment is received with an expiry date: 56 more orders ready, none become short; net 56 orders and 121 baskets."
                     *           ],
                     *           "lines": [
                     *             {
                     *               "text": "Shipment a91f55ee from Prairie Crunch Snacks (117 packs of candy canes), expected Fri 11 Dec, would make the 3 orders due now ready with none becoming short, so the dock is asked about it first.",
                     *               "factIds": [
                     *                 "shipment:a91f55ee-528e-43a5-9dfc-97b445ea05e6",
                     *                 "effect:a91f55ee-528e-43a5-9dfc-97b445ea05e6"
                     *               ]
                     *             },
                     *             {
                     *               "text": "If the Prairie Crunch Snacks shipment is received with an expiry date: 56 more orders ready, none become short; net 56 orders and 121 baskets.",
                     *               "factIds": [
                     *                 "effect:a91f55ee-528e-43a5-9dfc-97b445ea05e6"
                     *               ]
                     *             }
                     *           ],
                     *           "aiRecordId": "ai-1-1",
                     *           "evidenceRevision": 1,
                     *           "provider": null,
                     *           "model": null
                     *         },
                     *         "evidenceChanged": false,
                     *         "changes": []
                     *       }
                     *     }
                     */
                    "application/json": components["schemas"]["ShortageDetail"];
                };
            };
            304: components["responses"]["NotModified"];
            400: components["responses"]["BadRequestRead"];
            401: components["responses"]["VisitorRequired"];
            404: components["responses"]["NotFound"];
            409: components["responses"]["ConflictRead"];
            410: components["responses"]["Gone"];
            429: components["responses"]["TooMany"];
            500: components["responses"]["ServerError"];
            503: components["responses"]["Unavailable"];
        };
    };
    analyseShortage: {
        parameters: {
            query?: {
                /** @description Which prepared day to work on: friday (the default) or monday. monday answers 404 not_found unless the install offers it. base, the shared workspace of the public demo, cannot be changed: 403 read_only on the demo, 400 bad_request on an install of your own. */
                scenario?: components["parameters"]["Scenario"];
            };
            header: {
                /** @description Send the value 1 with every call that changes something. Without it the call answers 403 csrf. */
                "X-Contrast-Request": components["parameters"]["ContrastRequest"];
                /** @description A new UUID (version 4, lower case) for each change. The same request sent again with the same key gets the first answer again and changes nothing twice; only a success is kept for its key. Without it the call answers 400 idempotency_key_required. */
                "Idempotency-Key": components["parameters"]["IdempotencyKey"];
                /** @description The workspace's generation you believe current. When the workspace was reset since, the call answers 409 generation_ended, so a change is never made on a workspace other than the one you read. */
                "X-Contrast-Generation"?: components["parameters"]["Generation"];
                /** @description An id of your own for this request: 8 to 64 letters, digits, dots, underscores or hyphens. The answer and the instance's log carry it; one is made when none is sent. */
                "X-Correlation-Id"?: components["parameters"]["CorrelationId"];
            };
            path: {
                /**
                 * @description A shortage's id, from GET /shortages. Ids change at a reset: se-1-PART001-1 becomes se-2-PART001-1.
                 * @example se-1-PART001-1
                 */
                episodeId: components["parameters"]["EpisodeId"];
            };
            cookie?: never;
        };
        /** @description No body, or {}. */
        requestBody?: {
            content: {
                "application/json": components["schemas"]["Empty"];
            };
        };
        responses: {
            202: components["responses"]["Accepted"];
            400: components["responses"]["BadRequest"];
            401: components["responses"]["VisitorRequired"];
            403: components["responses"]["Forbidden"];
            404: components["responses"]["NotFound"];
            409: components["responses"]["Conflict"];
            410: components["responses"]["Gone"];
            429: components["responses"]["TooMany"];
            500: components["responses"]["ServerError"];
            502: components["responses"]["BadGateway"];
            503: components["responses"]["Unavailable"];
        };
    };
    getShortagePacks: {
        parameters: {
            query: {
                /**
                 * @description The shipment on its way whose quantities are weighed.
                 * @example d9882c88-e199-4d8b-a7c6-42243814230c
                 */
                shipmentId: components["schemas"]["Uuid"];
                /**
                 * @description An order to find the fewest packs for, such as the one marked on the board.
                 * @example ee05a91c-f442-4a86-847b-0d0cd7c277d9
                 */
                orderId?: components["schemas"]["Uuid"];
                /** @description The quantity at which at is worked out, from 0 to the shipment's units of the ingredient. A value that is not a whole number answers 400 (field quantity, reason malformed). */
                quantity?: number;
                /** @description Which prepared day to read: friday (the default) or monday; on the public demo also base, the shared workspace. monday answers 404 not_found unless the install offers it; base on an install of your own answers 400 bad_request. */
                scenario?: components["parameters"]["ScenarioGet"];
            };
            header?: {
                /** @description An id of your own for this request: 8 to 64 letters, digits, dots, underscores or hyphens. The answer and the instance's log carry it; one is made when none is sent. */
                "X-Correlation-Id"?: components["parameters"]["CorrelationId"];
                /** @description The ETag of an earlier answer. While nothing has changed the call answers 304 with no body. */
                "If-None-Match"?: components["parameters"]["IfNoneMatch"];
            };
            path: {
                /**
                 * @description A shortage's id, from GET /shortages. Ids change at a reset: se-1-PART001-1 becomes se-2-PART001-1.
                 * @example se-1-PART001-1
                 */
                episodeId: components["parameters"]["EpisodeId"];
            };
            cookie?: never;
        };
        requestBody?: never;
        responses: {
            /** @description What each quantity would change. The example is the late shipment of 440 packs of candy canes on a first start, asked about Lakeview Supermarket's order and 120 packs, the first quantity at which a ready order becomes short; its steps are cut to the first three and the last of those the answer gives, and its lists of orders to their first three. */
            200: {
                headers: {
                    ETag: components["headers"]["ETagBody"];
                    "X-Correlation-Id": components["headers"]["XCorrelationId"];
                    /** @description Where the answer's time went, in milliseconds: wait for the same shipment's quantities worked out by the instance's own work or another call, sweep for working them out in this call (0 when they were found kept under the plan), and at for the figures at one quantity. Example: wait;dur=0, sweep;dur=0, at;dur=41. */
                    "Server-Timing"?: string;
                    [name: string]: unknown;
                };
                content: {
                    /**
                     * @example {
                     *       "context": {
                     *         "workspaceId": "base",
                     *         "kind": "base",
                     *         "scenario": "friday",
                     *         "state": "active",
                     *         "generation": 1,
                     *         "revision": 0,
                     *         "planId": "pl-1-1",
                     *         "planRevision": 1,
                     *         "planningDate": "2026-12-11",
                     *         "rulesHash": "1bcba1a1592577472425a05e4242ec85c0d7fd3e99d62fb7273ef6cb4292d16f",
                     *         "snapshotId": "crunchco-2026-12-11",
                     *         "readOnly": false,
                     *         "expiresAt": null
                     *       },
                     *       "packs": {
                     *         "shipmentId": "d9882c88-e199-4d8b-a7c6-42243814230c",
                     *         "partId": "PART001",
                     *         "partName": "Candy Canes (12 ct)",
                     *         "fullQuantity": 440,
                     *         "otherLines": [
                     *           {
                     *             "partId": "PART002",
                     *             "partName": "Peppermint Bark (8 oz)",
                     *             "quantity": 370
                     *           },
                     *           {
                     *             "partId": "PART015",
                     *             "partName": "Chocolate Covered Pretzels (8 oz)",
                     *             "quantity": 60
                     *           }
                     *         ],
                     *         "basis": "verified_receipt_with_expiry",
                     *         "steps": [
                     *           {
                     *             "basketsGained": 0,
                     *             "basketsLost": 0,
                     *             "from": 0,
                     *             "gainedDueNow": 0,
                     *             "netBaskets": 0,
                     *             "netOrders": 0,
                     *             "ordersGained": 0,
                     *             "ordersLost": 0,
                     *             "to": 0
                     *           },
                     *           {
                     *             "basketsGained": 1,
                     *             "basketsLost": 0,
                     *             "from": 1,
                     *             "gainedDueNow": 0,
                     *             "netBaskets": 1,
                     *             "netOrders": 1,
                     *             "ordersGained": 1,
                     *             "ordersLost": 0,
                     *             "to": 1
                     *           },
                     *           {
                     *             "basketsGained": 1,
                     *             "basketsLost": 0,
                     *             "from": 2,
                     *             "gainedDueNow": 1,
                     *             "netBaskets": 1,
                     *             "netOrders": 1,
                     *             "ordersGained": 1,
                     *             "ordersLost": 0,
                     *             "to": 2
                     *           },
                     *           {
                     *             "basketsGained": 225,
                     *             "basketsLost": 15,
                     *             "from": 229,
                     *             "gainedDueNow": 3,
                     *             "netBaskets": 210,
                     *             "netOrders": 95,
                     *             "ordersGained": 104,
                     *             "ordersLost": 9,
                     *             "to": 440
                     *           }
                     *         ],
                     *         "firstLoss": 120,
                     *         "lossAtEveryQuantityFrom": 124,
                     *         "eachAlone": {
                     *           "ordersGained": 111,
                     *           "ordersGainedSum": 898,
                     *           "ordersLost": 9,
                     *           "ordersLostSum": 65,
                     *           "shipments": 10
                     *         }
                     *       },
                     *       "order": {
                     *         "customerName": "Lakeview Supermarket",
                     *         "fewest": 6,
                     *         "orderId": "ee05a91c-f442-4a86-847b-0d0cd7c277d9",
                     *         "position": 93,
                     *         "readyFrom": 6
                     *       },
                     *       "at": {
                     *         "basketsGained": 128,
                     *         "basketsLost": 1,
                     *         "gained": {
                     *           "more": 56,
                     *           "orders": [
                     *             {
                     *               "committedShipDate": "2026-12-11",
                     *               "customerName": "Main Street Market",
                     *               "dueGroup": "today",
                     *               "orderId": "de9a5575-66ce-4c5f-ba9e-02d317e45ac9",
                     *               "position": 92,
                     *               "remainingBaskets": 1,
                     *               "shortOf": []
                     *             },
                     *             {
                     *               "committedShipDate": "2026-12-11",
                     *               "customerName": "Lakeview Supermarket",
                     *               "dueGroup": "today",
                     *               "orderId": "ee05a91c-f442-4a86-847b-0d0cd7c277d9",
                     *               "position": 93,
                     *               "remainingBaskets": 2,
                     *               "shortOf": []
                     *             },
                     *             {
                     *               "committedShipDate": "2026-12-11",
                     *               "customerName": "Riverbend Pharmacy",
                     *               "dueGroup": "today",
                     *               "orderId": "f294c2d5-434b-457e-93dc-c4f3388fcf41",
                     *               "position": 95,
                     *               "remainingBaskets": 1,
                     *               "shortOf": []
                     *             }
                     *           ],
                     *           "total": 59
                     *         },
                     *         "gainedDueNow": 3,
                     *         "lost": {
                     *           "more": 0,
                     *           "orders": [
                     *             {
                     *               "committedShipDate": "2026-12-27",
                     *               "customerName": "Evergreen Grocers",
                     *               "dueGroup": "later",
                     *               "orderId": "f24cc5c8-8484-40ce-9a83-07fe78b20833",
                     *               "position": 287,
                     *               "remainingBaskets": 1,
                     *               "shortOf": [
                     *                 {
                     *                   "availableAtTurn": 2,
                     *                   "needed": 3,
                     *                   "partId": "PART004",
                     *                   "partName": "Gingerbread Cookies (10 ct)",
                     *                   "shortfall": 1,
                     *                   "takenBy": {
                     *                     "more": 33,
                     *                     "orders": [
                     *                       {
                     *                         "customerName": "Snowcap Outfitters",
                     *                         "orderId": "92082282-7185-46bf-9dea-4be668e45b66",
                     *                         "position": 195
                     *                       },
                     *                       {
                     *                         "customerName": "Main Street Market",
                     *                         "orderId": "846732b0-95a5-4b89-ad8b-8547934c195b",
                     *                         "position": 194
                     *                       },
                     *                       {
                     *                         "customerName": "Riverbend Pharmacy",
                     *                         "orderId": "b1a0589f-420d-4392-82d5-b8f90e1a63e5",
                     *                         "position": 192
                     *                       }
                     *                     ],
                     *                     "total": 36
                     *                   }
                     *                 }
                     *               ]
                     *             }
                     *           ],
                     *           "total": 1
                     *         },
                     *         "lostByPart": [
                     *           {
                     *             "baskets": 1,
                     *             "orders": 1,
                     *             "partId": "PART004",
                     *             "partName": "Gingerbread Cookies (10 ct)"
                     *           }
                     *         ],
                     *         "netBaskets": 127,
                     *         "netOrders": 58,
                     *         "ordersGained": 59,
                     *         "ordersLost": 1,
                     *         "quantity": 120
                     *       }
                     *     }
                     */
                    "application/json": components["schemas"]["ShortagePacks"];
                };
            };
            304: components["responses"]["NotModified"];
            400: components["responses"]["BadRequestRead"];
            401: components["responses"]["VisitorRequired"];
            404: components["responses"]["NotFound"];
            409: components["responses"]["ConflictRead"];
            410: components["responses"]["Gone"];
            429: components["responses"]["TooMany"];
            500: components["responses"]["ServerError"];
            503: components["responses"]["Unavailable"];
        };
    };
    decideShortage: {
        parameters: {
            query?: {
                /** @description Which prepared day to work on: friday (the default) or monday. monday answers 404 not_found unless the install offers it. base, the shared workspace of the public demo, cannot be changed: 403 read_only on the demo, 400 bad_request on an install of your own. */
                scenario?: components["parameters"]["Scenario"];
            };
            header: {
                /** @description Send the value 1 with every call that changes something. Without it the call answers 403 csrf. */
                "X-Contrast-Request": components["parameters"]["ContrastRequest"];
                /** @description A new UUID (version 4, lower case) for each change. The same request sent again with the same key gets the first answer again and changes nothing twice; only a success is kept for its key. Without it the call answers 400 idempotency_key_required. */
                "Idempotency-Key": components["parameters"]["IdempotencyKey"];
                /** @description The workspace's generation you believe current. When the workspace was reset since, the call answers 409 generation_ended, so a change is never made on a workspace other than the one you read. */
                "X-Contrast-Generation"?: components["parameters"]["Generation"];
                /** @description An id of your own for this request: 8 to 64 letters, digits, dots, underscores or hyphens. The answer and the instance's log carry it; one is made when none is sent. */
                "X-Correlation-Id"?: components["parameters"]["CorrelationId"];
            };
            path: {
                /**
                 * @description A shortage's id, from GET /shortages. Ids change at a reset: se-1-PART001-1 becomes se-2-PART001-1.
                 * @example se-1-PART001-1
                 */
                episodeId: components["parameters"]["EpisodeId"];
            };
            cookie?: never;
        };
        /** @description The values come from GET /shortages/{episodeId}: decisionIssue.decisionIssueId, decisionIssue.evidenceRevision and a choice that is legal there. The example's values fit a first start. */
        requestBody: {
            content: {
                /**
                 * @example {
                 *       "decisionIssueId": "di-1-PART001-1-r1",
                 *       "evidenceRevision": 1,
                 *       "optionId": "ask_dock",
                 *       "comment": "Asked the dock about a91f55ee."
                 *     }
                 */
                "application/json": components["schemas"]["DecideRequest"];
            };
        };
        responses: {
            /** @description The choice is recorded; the operation tracks the answer to the product's task. */
            202: {
                headers: {
                    Location: components["headers"]["Location"];
                    "X-Correlation-Id": components["headers"]["XCorrelationId"];
                    "Idempotency-Replayed": components["headers"]["IdempotencyReplayed"];
                    [name: string]: unknown;
                };
                content: {
                    /**
                     * @example {
                     *       "operation": {
                     *         "operationId": "op-1-5",
                     *         "kind": "decision",
                     *         "state": "pending",
                     *         "subject": {
                     *           "type": "decision_issue",
                     *           "id": "di-1-PART001-1-r1"
                     *         },
                     *         "step": "deciding",
                     *         "createdAt": "2026-12-11T14:32:00Z",
                     *         "updatedAt": "2026-12-11T14:32:00Z",
                     *         "deadlineAt": null,
                     *         "pollAfterSeconds": 1,
                     *         "result": null,
                     *         "error": null,
                     *         "correlationId": "c-3f9a0c1d2e4b5a6978123abc"
                     *       },
                     *       "context": {
                     *         "workspaceId": "v-5f0c9a1e77b2d340-friday",
                     *         "kind": "visitor",
                     *         "scenario": "friday",
                     *         "state": "active",
                     *         "generation": 1,
                     *         "revision": 1,
                     *         "planId": "pl-1-1",
                     *         "planRevision": 1,
                     *         "planningDate": "2026-12-11",
                     *         "rulesHash": "9f2c4a7e0b1d3c5f6a8e9d0c1b2a3f4e5d6c7b8a9f0e1d2c3b4a5f6e7d8c9b0a",
                     *         "snapshotId": "crunchco-2026-12-11",
                     *         "readOnly": false,
                     *         "expiresAt": "2026-12-12T10:00:00Z"
                     *       }
                     *     }
                     */
                    "application/json": components["schemas"]["OperationEnvelope"];
                };
            };
            400: components["responses"]["BadRequest"];
            401: components["responses"]["VisitorRequired"];
            403: components["responses"]["Forbidden"];
            404: components["responses"]["NotFound"];
            409: components["responses"]["Conflict"];
            410: components["responses"]["Gone"];
            413: components["responses"]["TooLarge"];
            429: components["responses"]["TooMany"];
            500: components["responses"]["ServerError"];
            503: components["responses"]["Unavailable"];
        };
    };
    retryShortage: {
        parameters: {
            query?: {
                /** @description Which prepared day to work on: friday (the default) or monday. monday answers 404 not_found unless the install offers it. base, the shared workspace of the public demo, cannot be changed: 403 read_only on the demo, 400 bad_request on an install of your own. */
                scenario?: components["parameters"]["Scenario"];
            };
            header: {
                /** @description Send the value 1 with every call that changes something. Without it the call answers 403 csrf. */
                "X-Contrast-Request": components["parameters"]["ContrastRequest"];
                /** @description A new UUID (version 4, lower case) for each change. The same request sent again with the same key gets the first answer again and changes nothing twice; only a success is kept for its key. Without it the call answers 400 idempotency_key_required. */
                "Idempotency-Key": components["parameters"]["IdempotencyKey"];
                /** @description The workspace's generation you believe current. When the workspace was reset since, the call answers 409 generation_ended, so a change is never made on a workspace other than the one you read. */
                "X-Contrast-Generation"?: components["parameters"]["Generation"];
                /** @description An id of your own for this request: 8 to 64 letters, digits, dots, underscores or hyphens. The answer and the instance's log carry it; one is made when none is sent. */
                "X-Correlation-Id"?: components["parameters"]["CorrelationId"];
            };
            path: {
                /**
                 * @description A shortage's id, from GET /shortages. Ids change at a reset: se-1-PART001-1 becomes se-2-PART001-1.
                 * @example se-1-PART001-1
                 */
                episodeId: components["parameters"]["EpisodeId"];
            };
            cookie?: never;
        };
        /** @description The failed decision's decisionIssueId and evidenceRevision, from GET /shortages/{episodeId}. */
        requestBody: {
            content: {
                /**
                 * @example {
                 *       "decisionIssueId": "di-1-PART001-1-r1",
                 *       "evidenceRevision": 1
                 *     }
                 */
                "application/json": components["schemas"]["RetryRequest"];
            };
        };
        responses: {
            /** @description The decision is being tried again; the operation tracks the new attempt. */
            202: {
                headers: {
                    Location: components["headers"]["Location"];
                    "X-Correlation-Id": components["headers"]["XCorrelationId"];
                    "Idempotency-Replayed": components["headers"]["IdempotencyReplayed"];
                    [name: string]: unknown;
                };
                content: {
                    /**
                     * @example {
                     *       "operation": {
                     *         "operationId": "op-1-5",
                     *         "kind": "analysis",
                     *         "state": "pending",
                     *         "subject": {
                     *           "type": "decision_issue",
                     *           "id": "di-1-PART001-1-r1"
                     *         },
                     *         "step": "raising",
                     *         "createdAt": "2026-12-11T14:32:00Z",
                     *         "updatedAt": "2026-12-11T14:32:00Z",
                     *         "deadlineAt": null,
                     *         "pollAfterSeconds": 1,
                     *         "result": null,
                     *         "error": null,
                     *         "correlationId": "c-3f9a0c1d2e4b5a6978123abc"
                     *       },
                     *       "context": {
                     *         "workspaceId": "base",
                     *         "kind": "base",
                     *         "scenario": "friday",
                     *         "state": "active",
                     *         "generation": 1,
                     *         "revision": 0,
                     *         "planId": "pl-1-1",
                     *         "planRevision": 1,
                     *         "planningDate": "2026-12-11",
                     *         "rulesHash": "9f2c4a7e0b1d3c5f6a8e9d0c1b2a3f4e5d6c7b8a9f0e1d2c3b4a5f6e7d8c9b0a",
                     *         "snapshotId": "crunchco-2026-12-11",
                     *         "readOnly": false,
                     *         "expiresAt": null
                     *       }
                     *     }
                     */
                    "application/json": components["schemas"]["OperationEnvelope"];
                };
            };
            400: components["responses"]["BadRequest"];
            401: components["responses"]["VisitorRequired"];
            403: components["responses"]["Forbidden"];
            404: components["responses"]["NotFound"];
            409: components["responses"]["Conflict"];
            410: components["responses"]["Gone"];
            413: components["responses"]["TooLarge"];
            429: components["responses"]["TooMany"];
            500: components["responses"]["ServerError"];
            502: components["responses"]["BadGateway"];
            503: components["responses"]["Unavailable"];
        };
    };
    getProductRecord: {
        parameters: {
            query?: {
                /** @description Another decision of the same shortage, by its id; the shortage's current one when left out. */
                decisionIssueId?: components["parameters"]["DecisionIssueIdQuery"];
                /** @description Which prepared day to read: friday (the default) or monday; on the public demo also base, the shared workspace. monday answers 404 not_found unless the install offers it; base on an install of your own answers 400 bad_request. */
                scenario?: components["parameters"]["ScenarioGet"];
            };
            header?: {
                /** @description An id of your own for this request: 8 to 64 letters, digits, dots, underscores or hyphens. The answer and the instance's log carry it; one is made when none is sent. */
                "X-Correlation-Id"?: components["parameters"]["CorrelationId"];
            };
            path: {
                /**
                 * @description A shortage's id, from GET /shortages. Ids change at a reset: se-1-PART001-1 becomes se-2-PART001-1.
                 * @example se-1-PART001-1
                 */
                episodeId: components["parameters"]["EpisodeId"];
            };
            cookie?: never;
        };
        requestBody?: never;
        responses: {
            /** @description The product's record, or what is known of it. The example is a local install with the candy canes' decision waiting for a choice. */
            200: {
                headers: {
                    "X-Correlation-Id": components["headers"]["XCorrelationId"];
                    [name: string]: unknown;
                };
                content: {
                    /**
                     * @example {
                     *       "context": {
                     *         "workspaceId": "base",
                     *         "kind": "base",
                     *         "scenario": "friday",
                     *         "state": "active",
                     *         "generation": 1,
                     *         "revision": 0,
                     *         "planId": "pl-1-1",
                     *         "planRevision": 1,
                     *         "planningDate": "2026-12-11",
                     *         "rulesHash": "9f2c4a7e0b1d3c5f6a8e9d0c1b2a3f4e5d6c7b8a9f0e1d2c3b4a5f6e7d8c9b0a",
                     *         "snapshotId": "crunchco-2026-12-11",
                     *         "readOnly": false,
                     *         "expiresAt": null
                     *       },
                     *       "decisionIssueId": "di-1-PART001-1-r1",
                     *       "state": "awaiting_decision",
                     *       "simulated": false,
                     *       "productIssueUid": "CONTRAST-D-A033EBA5B9020AC0DA1AA9A5",
                     *       "answered": true,
                     *       "readAt": "2026-12-11T15:41:07Z",
                     *       "lastAnsweredAt": "2026-12-11T15:41:07Z",
                     *       "issue": {
                     *         "uid": "CONTRAST-D-A033EBA5B9020AC0DA1AA9A5",
                     *         "status": "workflow",
                     *         "resolutionType": null,
                     *         "resolutionNote": null,
                     *         "triggerType": "KPI",
                     *         "triggerObjectId": null,
                     *         "impactedObjectType": "Product",
                     *         "impactedObjectId": "PART001",
                     *         "processName": "Contrast.BP.ShortageAnalysis",
                     *         "severity": 4,
                     *         "urgency": 4
                     *       },
                     *       "analysis": {
                     *         "status": "workflow",
                     *         "severity": 4,
                     *         "urgency": 4,
                     *         "rootCause": "Candy canes short: 3 due now blocked.",
                     *         "impact": "249 orders blocked; 532 packs of candy canes short.",
                     *         "recommendation": "Ask the dock",
                     *         "options": [
                     *           {
                     *             "letter": "A",
                     *             "name": "Ask the dock",
                     *             "description": "Ask the dock whether a shipment of the part has arrived. Asking commits to nothing; receiving it is a separate step.",
                     *             "recommended": true
                     *           },
                     *           {
                     *             "letter": "B",
                     *             "name": "Chase the supplier",
                     *             "description": "Ask the supplier for a firm date for a shipment of the part.",
                     *             "recommended": false
                     *           },
                     *           {
                     *             "letter": "C",
                     *             "name": "Hold and review tomorrow",
                     *             "description": "Hold the blocked orders until the next day's review.",
                     *             "recommended": false
                     *           }
                     *         ],
                     *         "actionTaken": null,
                     *         "resolution": null,
                     *         "workflowTaskId": "82"
                     *       },
                     *       "task": {
                     *         "workflowTaskId": "82",
                     *         "status": "Unassigned",
                     *         "role": "ContrastDecisions",
                     *         "action": null,
                     *         "readAt": "2026-12-11T15:41:07Z"
                     *       }
                     *     }
                     */
                    "application/json": components["schemas"]["ProductRecord"];
                };
            };
            400: components["responses"]["BadRequestRead"];
            401: components["responses"]["VisitorRequired"];
            404: components["responses"]["NotFound"];
            410: components["responses"]["Gone"];
            429: components["responses"]["TooMany"];
            500: components["responses"]["ServerError"];
            503: components["responses"]["Unavailable"];
        };
    };
    startScoRun: {
        parameters: {
            query?: {
                /** @description Which prepared day to work on: friday (the default) or monday. monday answers 404 not_found unless the install offers it. base, the shared workspace of the public demo, cannot be changed: 403 read_only on the demo, 400 bad_request on an install of your own. */
                scenario?: components["parameters"]["Scenario"];
            };
            header: {
                /** @description Send the value 1 with every call that changes something. Without it the call answers 403 csrf. */
                "X-Contrast-Request": components["parameters"]["ContrastRequest"];
                /** @description A new UUID (version 4, lower case) for each change. The same request sent again with the same key gets the first answer again and changes nothing twice; only a success is kept for its key. Without it the call answers 400 idempotency_key_required. */
                "Idempotency-Key": components["parameters"]["IdempotencyKey"];
                /** @description The workspace's generation you believe current. When the workspace was reset since, the call answers 409 generation_ended, so a change is never made on a workspace other than the one you read. */
                "X-Contrast-Generation"?: components["parameters"]["Generation"];
                /** @description An id of your own for this request: 8 to 64 letters, digits, dots, underscores or hyphens. The answer and the instance's log carry it; one is made when none is sent. */
                "X-Correlation-Id"?: components["parameters"]["CorrelationId"];
            };
            path: {
                /**
                 * @description A shortage's id, from GET /shortages. Ids change at a reset: se-1-PART001-1 becomes se-2-PART001-1.
                 * @example se-1-PART001-1
                 */
                episodeId: components["parameters"]["EpisodeId"];
            };
            cookie?: never;
        };
        /** @description The deliveries the shortage view's two-delivery table shows, in its order: the shipmentId of each, from GET /shortages/{episodeId} (evidence.inbound). The example is the candy canes' 117 packs expected today and 440 packs that are late. */
        requestBody: {
            content: {
                /**
                 * @example {
                 *       "shipmentIds": [
                 *         "a91f55ee-528e-43a5-9dfc-97b445ea05e6",
                 *         "d9882c88-e199-4d8b-a7c6-42243814230c"
                 *       ]
                 *     }
                 */
                "application/json": components["schemas"]["ScoRunRequest"];
            };
        };
        responses: {
            /** @description The run, as GET .../sco-runs/latest would give it now. */
            202: {
                headers: {
                    "X-Correlation-Id": components["headers"]["XCorrelationId"];
                    [name: string]: unknown;
                };
                content: {
                    /**
                     * @example {
                     *       "context": {
                     *         "workspaceId": "base",
                     *         "kind": "base",
                     *         "scenario": "friday",
                     *         "state": "active",
                     *         "generation": 1,
                     *         "revision": 0,
                     *         "planId": "pl-1-1",
                     *         "planRevision": 1,
                     *         "planningDate": "2026-12-11",
                     *         "rulesHash": "9f2c4a7e0b1d3c5f6a8e9d0c1b2a3f4e5d6c7b8a9f0e1d2c3b4a5f6e7d8c9b0a",
                     *         "snapshotId": "crunchco-2026-12-11",
                     *         "readOnly": false,
                     *         "expiresAt": null
                     *       },
                     *       "state": "requested",
                     *       "stale": false,
                     *       "staleReason": null,
                     *       "untouched": true,
                     *       "canStart": false,
                     *       "cannotStart": "active",
                     *       "productAnswered": true,
                     *       "run": {
                     *         "runId": "sr-1-4f0c2a9b7d1e",
                     *         "productRunUid": "308AA850-FC1B-11F1-8DC1-D267BE91B253",
                     *         "templateName": "ContrastDeliveries",
                     *         "kind": "own",
                     *         "state": "requested",
                     *         "productStatus": null,
                     *         "requestedAt": "2026-12-11T14:02:11Z",
                     *         "startedAt": null,
                     *         "endedAt": null,
                     *         "readAt": null,
                     *         "elapsedSeconds": 0,
                     *         "generation": 1,
                     *         "planId": "pl-1-1",
                     *         "failure": null,
                     *         "rows": [
                     *           {
                     *             "role": "receive",
                     *             "shipmentId": "a91f55ee-528e-43a5-9dfc-97b445ea05e6",
                     *             "snapshotId": null,
                     *             "failure": null,
                     *             "received": [],
                     *             "run": null,
                     *             "contrast": {
                     *               "ordersMadeReady": 56,
                     *               "readyOrdersMadeShort": 0,
                     *               "madeReadyOrderIds": [
                     *                 "ee05a91c-f442-4a86-847b-0d0cd7c277d9"
                     *               ],
                     *               "madeShortOrderIds": []
                     *             },
                     *             "agreement": null,
                     *             "difference": null
                     *           },
                     *           {
                     *             "role": "neither",
                     *             "shipmentId": null,
                     *             "snapshotId": null,
                     *             "failure": null,
                     *             "received": [],
                     *             "run": null,
                     *             "contrast": {
                     *               "ordersMadeReady": 0,
                     *               "readyOrdersMadeShort": 0,
                     *               "madeReadyOrderIds": [],
                     *               "madeShortOrderIds": []
                     *             },
                     *             "agreement": null,
                     *             "difference": null
                     *           }
                     *         ],
                     *         "agreement": null,
                     *         "recommendedShipmentId": null,
                     *         "orderIdsCompared": false
                     *       },
                     *       "baseRun": null
                     *     }
                     */
                    "application/json": components["schemas"]["ScoRunAnswer"];
                };
            };
            400: components["responses"]["BadRequest"];
            401: components["responses"]["VisitorRequired"];
            403: components["responses"]["Forbidden"];
            404: components["responses"]["NotFound"];
            409: components["responses"]["Conflict"];
            410: components["responses"]["Gone"];
            429: components["responses"]["TooMany"];
            500: components["responses"]["ServerError"];
            503: components["responses"]["Unavailable"];
        };
    };
    getLatestScoRun: {
        parameters: {
            query?: {
                /** @description Which prepared day to read: friday (the default) or monday; on the public demo also base, the shared workspace. monday answers 404 not_found unless the install offers it; base on an install of your own answers 400 bad_request. */
                scenario?: components["parameters"]["ScenarioGet"];
            };
            header?: {
                /** @description An id of your own for this request: 8 to 64 letters, digits, dots, underscores or hyphens. The answer and the instance's log carry it; one is made when none is sent. */
                "X-Correlation-Id"?: components["parameters"]["CorrelationId"];
            };
            path: {
                /**
                 * @description A shortage's id, from GET /shortages. Ids change at a reset: se-1-PART001-1 becomes se-2-PART001-1.
                 * @example se-1-PART001-1
                 */
                episodeId: components["parameters"]["EpisodeId"];
            };
            cookie?: never;
        };
        requestBody?: never;
        responses: {
            /** @description The latest run, or state idle or off. The example is a run of the candy canes' two deliveries, complete, with the same orders on both sides. */
            200: {
                headers: {
                    "X-Correlation-Id": components["headers"]["XCorrelationId"];
                    [name: string]: unknown;
                };
                content: {
                    /**
                     * @example {
                     *       "context": {
                     *         "workspaceId": "base",
                     *         "kind": "base",
                     *         "scenario": "friday",
                     *         "state": "active",
                     *         "generation": 1,
                     *         "revision": 0,
                     *         "planId": "pl-1-1",
                     *         "planRevision": 1,
                     *         "planningDate": "2026-12-11",
                     *         "rulesHash": "9f2c4a7e0b1d3c5f6a8e9d0c1b2a3f4e5d6c7b8a9f0e1d2c3b4a5f6e7d8c9b0a",
                     *         "snapshotId": "crunchco-2026-12-11",
                     *         "readOnly": false,
                     *         "expiresAt": null
                     *       },
                     *       "state": "complete",
                     *       "stale": false,
                     *       "staleReason": null,
                     *       "untouched": true,
                     *       "canStart": true,
                     *       "cannotStart": null,
                     *       "productAnswered": true,
                     *       "run": {
                     *         "runId": "sr-1-4f0c2a9b7d1e",
                     *         "productRunUid": "308AA850-FC1B-11F1-8DC1-D267BE91B253",
                     *         "templateName": "ContrastDeliveries",
                     *         "kind": "own",
                     *         "state": "complete",
                     *         "productStatus": "Complete",
                     *         "requestedAt": "2026-12-11T14:02:11Z",
                     *         "startedAt": "2026-12-11T14:02:13Z",
                     *         "endedAt": "2026-12-11T14:02:17Z",
                     *         "readAt": "2026-12-11T14:02:18Z",
                     *         "elapsedSeconds": 6,
                     *         "generation": 1,
                     *         "planId": "pl-1-1",
                     *         "failure": null,
                     *         "rows": [
                     *           {
                     *             "role": "receive",
                     *             "shipmentId": "a91f55ee-528e-43a5-9dfc-97b445ea05e6",
                     *             "snapshotId": "23863568-5D3C-4B2E-9A61-0F2E7C1B8A44",
                     *             "failure": null,
                     *             "received": [
                     *               {
                     *                 "lotUid": "sam-5f0c2a9b-7d1e-4c3a-8b2f-1e0d9c8b7a65",
                     *                 "partId": "PART001",
                     *                 "quantity": 117,
                     *                 "expiry": "2028-12-06 11:13:00"
                     *               }
                     *             ],
                     *             "run": {
                     *               "ordersMadeReady": 1,
                     *               "readyOrdersMadeShort": 0,
                     *               "madeReadyOrderIds": [
                     *                 "ee05a91c-f442-4a86-847b-0d0cd7c277d9"
                     *               ],
                     *               "madeShortOrderIds": [],
                     *               "recommended": true
                     *             },
                     *             "contrast": {
                     *               "ordersMadeReady": 1,
                     *               "readyOrdersMadeShort": 0,
                     *               "madeReadyOrderIds": [
                     *                 "ee05a91c-f442-4a86-847b-0d0cd7c277d9"
                     *               ],
                     *               "madeShortOrderIds": []
                     *             },
                     *             "agreement": "same_orders",
                     *             "difference": null
                     *           },
                     *           {
                     *             "role": "neither",
                     *             "shipmentId": null,
                     *             "snapshotId": "256536E2-1A7B-4C0D-8E3F-9B2A6D5C4E10",
                     *             "failure": null,
                     *             "received": [],
                     *             "run": {
                     *               "ordersMadeReady": 0,
                     *               "readyOrdersMadeShort": 0,
                     *               "madeReadyOrderIds": [],
                     *               "madeShortOrderIds": [],
                     *               "recommended": false
                     *             },
                     *             "contrast": {
                     *               "ordersMadeReady": 0,
                     *               "readyOrdersMadeShort": 0,
                     *               "madeReadyOrderIds": [],
                     *               "madeShortOrderIds": []
                     *             },
                     *             "agreement": "same_orders",
                     *             "difference": null
                     *           }
                     *         ],
                     *         "agreement": "same_orders",
                     *         "recommendedShipmentId": "a91f55ee-528e-43a5-9dfc-97b445ea05e6",
                     *         "orderIdsCompared": true
                     *       },
                     *       "baseRun": null
                     *     }
                     */
                    "application/json": components["schemas"]["ScoRunAnswer"];
                };
            };
            400: components["responses"]["BadRequestRead"];
            401: components["responses"]["VisitorRequired"];
            404: components["responses"]["NotFound"];
            410: components["responses"]["Gone"];
            429: components["responses"]["TooMany"];
            500: components["responses"]["ServerError"];
            503: components["responses"]["Unavailable"];
        };
    };
    getOperation: {
        parameters: {
            query?: {
                /** @description Which prepared day to read: friday (the default) or monday; on the public demo also base, the shared workspace. monday answers 404 not_found unless the install offers it; base on an install of your own answers 400 bad_request. */
                scenario?: components["parameters"]["ScenarioGet"];
            };
            header?: {
                /** @description An id of your own for this request: 8 to 64 letters, digits, dots, underscores or hyphens. The answer and the instance's log carry it; one is made when none is sent. */
                "X-Correlation-Id"?: components["parameters"]["CorrelationId"];
            };
            path: {
                /**
                 * @description An operation's id, from the answer of the call that started the work.
                 * @example op-1-1
                 */
                operationId: string;
            };
            cookie?: never;
        };
        requestBody?: never;
        responses: {
            /** @description The operation. */
            200: {
                headers: {
                    "X-Correlation-Id": components["headers"]["XCorrelationId"];
                    [name: string]: unknown;
                };
                content: {
                    /**
                     * @example {
                     *       "operation": {
                     *         "operationId": "op-1-4",
                     *         "kind": "analysis",
                     *         "state": "succeeded",
                     *         "subject": {
                     *           "type": "decision_issue",
                     *           "id": "di-1-PART001-1-r1"
                     *         },
                     *         "step": "awaiting_decision",
                     *         "createdAt": "2026-12-11T14:30:00Z",
                     *         "updatedAt": "2026-12-11T14:30:04Z",
                     *         "deadlineAt": "2026-12-11T14:32:00Z",
                     *         "pollAfterSeconds": 0,
                     *         "result": {
                     *           "decisionIssueId": "di-1-PART001-1-r1",
                     *           "state": "awaiting_decision",
                     *           "proposalSource": "rules"
                     *         },
                     *         "error": null,
                     *         "correlationId": "c-3f9a0c1d2e4b5a6978123abc"
                     *       },
                     *       "context": {
                     *         "workspaceId": "v-5f0c9a1e77b2d340-friday",
                     *         "kind": "visitor",
                     *         "scenario": "friday",
                     *         "state": "active",
                     *         "generation": 1,
                     *         "revision": 0,
                     *         "planId": "pl-1-1",
                     *         "planRevision": 1,
                     *         "planningDate": "2026-12-11",
                     *         "rulesHash": "9f2c4a7e0b1d3c5f6a8e9d0c1b2a3f4e5d6c7b8a9f0e1d2c3b4a5f6e7d8c9b0a",
                     *         "snapshotId": "crunchco-2026-12-11",
                     *         "readOnly": false,
                     *         "expiresAt": "2026-12-12T10:00:00Z"
                     *       }
                     *     }
                     */
                    "application/json": components["schemas"]["OperationEnvelope"];
                };
            };
            400: components["responses"]["BadRequestRead"];
            401: components["responses"]["VisitorRequired"];
            404: components["responses"]["NotFound"];
            409: components["responses"]["ConflictRead"];
            410: components["responses"]["Gone"];
            429: components["responses"]["TooMany"];
            500: components["responses"]["ServerError"];
            503: components["responses"]["Unavailable"];
        };
    };
    listAudit: {
        parameters: {
            query?: {
                /** @description Which prepared day to read: friday (the default) or monday; on the public demo also base, the shared workspace. monday answers 404 not_found unless the install offers it; base on an install of your own answers 400 bad_request. */
                scenario?: components["parameters"]["ScenarioGet"];
                /** @description Only the lines of this type. */
                type?: components["schemas"]["AuditType"];
                /** @description Only the lines about this thing, by its id, such as a release's or a decision's. */
                subject?: string;
                /** @description How many lines one page holds. */
                limit?: number;
                /** @description The nextCursor of the page before, to get the page after it. */
                cursor?: components["parameters"]["Cursor"];
            };
            header?: {
                /** @description An id of your own for this request: 8 to 64 letters, digits, dots, underscores or hyphens. The answer and the instance's log carry it; one is made when none is sent. */
                "X-Correlation-Id"?: components["parameters"]["CorrelationId"];
                /** @description The ETag of an earlier answer. While nothing has changed the call answers 304 with no body. */
                "If-None-Match"?: components["parameters"]["IfNoneMatch"];
            };
            path?: never;
            cookie?: never;
        };
        requestBody?: never;
        responses: {
            /** @description One page of the record. */
            200: {
                headers: {
                    ETag: components["headers"]["ETagBody"];
                    "X-Correlation-Id": components["headers"]["XCorrelationId"];
                    [name: string]: unknown;
                };
                content: {
                    /**
                     * @example {
                     *       "context": {
                     *         "workspaceId": "v-5f0c9a1e77b2d340-friday",
                     *         "kind": "visitor",
                     *         "scenario": "friday",
                     *         "state": "active",
                     *         "generation": 1,
                     *         "revision": 1,
                     *         "planId": "pl-1-2",
                     *         "planRevision": 2,
                     *         "planningDate": "2026-12-11",
                     *         "rulesHash": "9f2c4a7e0b1d3c5f6a8e9d0c1b2a3f4e5d6c7b8a9f0e1d2c3b4a5f6e7d8c9b0a",
                     *         "snapshotId": "crunchco-2026-12-11",
                     *         "readOnly": false,
                     *         "expiresAt": "2026-12-12T10:00:00Z"
                     *       },
                     *       "items": [
                     *         {
                     *           "auditId": "au-1-3",
                     *           "type": "release_approved",
                     *           "at": "2026-12-11T14:21:07Z",
                     *           "planningDate": "2026-12-11",
                     *           "actor": "visitor",
                     *           "subject": {
                     *             "type": "release",
                     *             "id": "rel-1-1"
                     *           },
                     *           "summary": {
                     *             "orders": 94,
                     *             "baskets": 116,
                     *             "units": 813,
                     *             "lots": 23
                     *           },
                     *           "correlationId": "c-3f9a0c1d2e4b5a6978123abc"
                     *         }
                     *       ],
                     *       "page": {
                     *         "limit": 50,
                     *         "nextCursor": null,
                     *         "total": 3
                     *       }
                     *     }
                     */
                    "application/json": components["schemas"]["AuditList"];
                };
            };
            304: components["responses"]["NotModified"];
            400: components["responses"]["BadRequestRead"];
            401: components["responses"]["VisitorRequired"];
            404: components["responses"]["NotFound"];
            410: components["responses"]["Gone"];
            429: components["responses"]["TooMany"];
            500: components["responses"]["ServerError"];
            503: components["responses"]["Unavailable"];
        };
    };
    getWeatherStatus: {
        parameters: {
            query?: {
                /** @description Which prepared day to read: friday (the default) or monday; on the public demo also base, the shared workspace. monday answers 404 not_found unless the install offers it; base on an install of your own answers 400 bad_request. */
                scenario?: components["parameters"]["ScenarioGet"];
            };
            header?: {
                /** @description An id of your own for this request: 8 to 64 letters, digits, dots, underscores or hyphens. The answer and the instance's log carry it; one is made when none is sent. */
                "X-Correlation-Id"?: components["parameters"]["CorrelationId"];
            };
            path?: never;
            cookie?: never;
        };
        requestBody?: never;
        responses: {
            /** @description The humidity status. The example is a local install after the recording has played and before a choice. */
            200: {
                headers: {
                    "X-Correlation-Id": components["headers"]["XCorrelationId"];
                    [name: string]: unknown;
                };
                content: {
                    /**
                     * @example {
                     *       "context": {
                     *         "workspaceId": "base",
                     *         "kind": "base",
                     *         "scenario": "friday",
                     *         "state": "active",
                     *         "generation": 1,
                     *         "revision": 0,
                     *         "planId": "pl-1-1",
                     *         "planRevision": 1,
                     *         "planningDate": "2026-12-11",
                     *         "rulesHash": "9f2c4a7e0b1d3c5f6a8e9d0c1b2a3f4e5d6c7b8a9f0e1d2c3b4a5f6e7d8c9b0a",
                     *         "snapshotId": "crunchco-2026-12-11",
                     *         "readOnly": false,
                     *         "expiresAt": null
                     *       },
                     *       "source": "fixture",
                     *       "freshness": "replay",
                     *       "threshold": 80,
                     *       "minHours": 3,
                     *       "latestReading": {
                     *         "observedAt": "2026-12-11T13:00:00Z",
                     *         "relativeHumidity": 80
                     *       },
                     *       "episode": {
                     *         "exposureEpisodeId": "ex-fixture-2026121103",
                     *         "state": "active",
                     *         "startedAt": "2026-12-11T03:00:00Z",
                     *         "endedAt": null,
                     *         "hours": 11,
                     *         "peak": 86,
                     *         "peakAt": "2026-12-11T11:00:00Z"
                     *       },
                     *       "humidityIssue": null,
                     *       "humidityDecision": {
                     *         "decisionIssueId": "dh-1-ex-fixture-2026121103",
                     *         "state": "awaiting_decision",
                     *         "options": [
                     *           {
                     *             "optionId": "inspect",
                     *             "letter": "A"
                     *           },
                     *           {
                     *             "optionId": "dismiss",
                     *             "letter": "B"
                     *           }
                     *         ],
                     *         "chosen": null,
                     *         "readOnly": false,
                     *         "route": "kpi",
                     *         "workflowTaskId": "8",
                     *         "failureCause": null
                     *       },
                     *       "expected": {
                     *         "with": {
                     *           "CONTRAST_HUMIDITY_THRESHOLD_PCT": 80,
                     *           "CONTRAST_HUMIDITY_MIN_HOURS": 3
                     *         },
                     *         "exposureEpisodes": [
                     *           {
                     *             "id": "ex-fixture-2026121103",
                     *             "firstHourAt": "2026-12-11T03:00:00Z",
                     *             "lastHourAt": "2026-12-11T13:00:00Z",
                     *             "hours": 11,
                     *             "peakPct": 86,
                     *             "state": "active"
                     *           }
                     *         ],
                     *         "decision": {
                     *           "issues": 1,
                     *           "options": [
                     *             "inspect",
                     *             "dismiss"
                     *           ],
                     *           "afterInspect": "one open task in the worklist of the role ContrastInspectors"
                     *         }
                     *       },
                     *       "fixtureWindow": {
                     *         "recordedFirst": "2026-11-13T14:00:00Z",
                     *         "recordedLast": "2026-11-15T13:00:00Z",
                     *         "shownFirst": "2026-12-09T14:00:00Z",
                     *         "shownLast": "2026-12-11T13:00:00Z"
                     *       },
                     *       "label": "replay_labelled_fixture",
                     *       "readings": [
                     *         {
                     *           "observedAt": "2026-12-09T14:00:00Z",
                     *           "relativeHumidity": 71
                     *         },
                     *         {
                     *           "observedAt": "2026-12-11T13:00:00Z",
                     *           "relativeHumidity": 80
                     *         }
                     *       ],
                     *       "episodesInWindow": 1,
                     *       "location": {
                     *         "locationId": "LOC-WARE-001",
                     *         "name": "CrunchCo Distribution Center",
                     *         "city": "Harrisburg",
                     *         "state": "PA"
                     *       },
                     *       "sourceFacts": {
                     *         "recordedBy": "Open-Meteo archive API",
                     *         "measure": "relative_humidity_2m",
                     *         "modelled": true,
                     *         "fetchedOn": "2026-11-27",
                     *         "credit": "Weather data by Open-Meteo.com",
                     *         "readFrom": "http://weather/fixture.json",
                     *         "readAt": "2026-12-11T09:41:00Z"
                     *       },
                     *       "fetchFailure": null
                     *     }
                     */
                    "application/json": components["schemas"]["WeatherStatusEnvelope"];
                };
            };
            400: components["responses"]["BadRequestRead"];
            401: components["responses"]["VisitorRequired"];
            404: components["responses"]["NotFound"];
            410: components["responses"]["Gone"];
            429: components["responses"]["TooMany"];
            500: components["responses"]["ServerError"];
            503: components["responses"]["Unavailable"];
        };
    };
    decideHumidity: {
        parameters: {
            query?: {
                /** @description Which prepared day to work on: friday (the default) or monday. monday answers 404 not_found unless the install offers it. base, the shared workspace of the public demo, cannot be changed: 403 read_only on the demo, 400 bad_request on an install of your own. */
                scenario?: components["parameters"]["Scenario"];
            };
            header: {
                /** @description Send the value 1 with every call that changes something. Without it the call answers 403 csrf. */
                "X-Contrast-Request": components["parameters"]["ContrastRequest"];
                /** @description A new UUID (version 4, lower case) for each change. The same request sent again with the same key gets the first answer again and changes nothing twice; only a success is kept for its key. Without it the call answers 400 idempotency_key_required. */
                "Idempotency-Key": components["parameters"]["IdempotencyKey"];
                /** @description The workspace's generation you believe current. When the workspace was reset since, the call answers 409 generation_ended, so a change is never made on a workspace other than the one you read. */
                "X-Contrast-Generation"?: components["parameters"]["Generation"];
                /** @description An id of your own for this request: 8 to 64 letters, digits, dots, underscores or hyphens. The answer and the instance's log carry it; one is made when none is sent. */
                "X-Correlation-Id"?: components["parameters"]["CorrelationId"];
            };
            path: {
                /**
                 * @description The humidity decision's id: humidityDecision.decisionIssueId of GET /weather/status. A shortage's di- id answers 400 bad_request.
                 * @example dh-1-ex-fixture-2026121103
                 */
                decisionIssueId: components["parameters"]["HumidityDecisionIssueId"];
            };
            cookie?: never;
        };
        /** @description The choice, inspect or dismiss, with a note if you wish. */
        requestBody: {
            content: {
                /**
                 * @example {
                 *       "optionId": "inspect",
                 *       "comment": "Check the lots at LOC-WARE-001."
                 *     }
                 */
                "application/json": components["schemas"]["HumidityDecideRequest"];
            };
        };
        responses: {
            /** @description The choice is recorded; the operation tracks the product closing the issue. */
            202: {
                headers: {
                    Location: components["headers"]["Location"];
                    "X-Correlation-Id": components["headers"]["XCorrelationId"];
                    "Idempotency-Replayed": components["headers"]["IdempotencyReplayed"];
                    [name: string]: unknown;
                };
                content: {
                    /**
                     * @example {
                     *       "operation": {
                     *         "operationId": "op-1-6",
                     *         "kind": "decision",
                     *         "state": "running",
                     *         "subject": {
                     *           "type": "decision_issue",
                     *           "id": "dh-1-ex-fixture-2026121103"
                     *         },
                     *         "step": "deciding",
                     *         "createdAt": "2026-12-11T14:40:00Z",
                     *         "updatedAt": "2026-12-11T14:40:00Z",
                     *         "deadlineAt": null,
                     *         "pollAfterSeconds": 1,
                     *         "result": null,
                     *         "error": null,
                     *         "correlationId": "c-3f9a0c1d2e4b5a6978123abc"
                     *       },
                     *       "context": {
                     *         "workspaceId": "base",
                     *         "kind": "base",
                     *         "scenario": "friday",
                     *         "state": "active",
                     *         "generation": 1,
                     *         "revision": 1,
                     *         "planId": "pl-1-1",
                     *         "planRevision": 1,
                     *         "planningDate": "2026-12-11",
                     *         "rulesHash": "9f2c4a7e0b1d3c5f6a8e9d0c1b2a3f4e5d6c7b8a9f0e1d2c3b4a5f6e7d8c9b0a",
                     *         "snapshotId": "crunchco-2026-12-11",
                     *         "readOnly": false,
                     *         "expiresAt": null
                     *       }
                     *     }
                     */
                    "application/json": components["schemas"]["OperationEnvelope"];
                };
            };
            400: components["responses"]["BadRequest"];
            403: components["responses"]["Forbidden"];
            404: components["responses"]["NotFound"];
            409: components["responses"]["Conflict"];
            413: components["responses"]["TooLarge"];
            500: components["responses"]["ServerError"];
            503: components["responses"]["Unavailable"];
        };
    };
    retryHumidity: {
        parameters: {
            query?: {
                /** @description Which prepared day to work on: friday (the default) or monday. monday answers 404 not_found unless the install offers it. base, the shared workspace of the public demo, cannot be changed: 403 read_only on the demo, 400 bad_request on an install of your own. */
                scenario?: components["parameters"]["Scenario"];
            };
            header: {
                /** @description Send the value 1 with every call that changes something. Without it the call answers 403 csrf. */
                "X-Contrast-Request": components["parameters"]["ContrastRequest"];
                /** @description A new UUID (version 4, lower case) for each change. The same request sent again with the same key gets the first answer again and changes nothing twice; only a success is kept for its key. Without it the call answers 400 idempotency_key_required. */
                "Idempotency-Key": components["parameters"]["IdempotencyKey"];
                /** @description The workspace's generation you believe current. When the workspace was reset since, the call answers 409 generation_ended, so a change is never made on a workspace other than the one you read. */
                "X-Contrast-Generation"?: components["parameters"]["Generation"];
                /** @description An id of your own for this request: 8 to 64 letters, digits, dots, underscores or hyphens. The answer and the instance's log carry it; one is made when none is sent. */
                "X-Correlation-Id"?: components["parameters"]["CorrelationId"];
            };
            path: {
                /**
                 * @description The humidity decision's id: humidityDecision.decisionIssueId of GET /weather/status. A shortage's di- id answers 400 bad_request.
                 * @example dh-1-ex-fixture-2026121103
                 */
                decisionIssueId: components["parameters"]["HumidityDecisionIssueId"];
            };
            cookie?: never;
        };
        /** @description The failed humidity decision's id, the same as in the path, with evidenceRevision 1. */
        requestBody: {
            content: {
                /**
                 * @example {
                 *       "decisionIssueId": "dh-1-ex-fixture-2026121103",
                 *       "evidenceRevision": 1
                 *     }
                 */
                "application/json": components["schemas"]["HumidityRetryRequest"];
            };
        };
        responses: {
            /** @description The decision is being tried again; the operation tracks the new attempt. */
            202: {
                headers: {
                    Location: components["headers"]["Location"];
                    "X-Correlation-Id": components["headers"]["XCorrelationId"];
                    "Idempotency-Replayed": components["headers"]["IdempotencyReplayed"];
                    [name: string]: unknown;
                };
                content: {
                    /**
                     * @example {
                     *       "operation": {
                     *         "operationId": "op-1-7",
                     *         "kind": "analysis",
                     *         "state": "pending",
                     *         "subject": {
                     *           "type": "decision_issue",
                     *           "id": "dh-1-ex-fixture-2026121103"
                     *         },
                     *         "step": "raising",
                     *         "createdAt": "2026-12-11T14:45:00Z",
                     *         "updatedAt": "2026-12-11T14:45:00Z",
                     *         "deadlineAt": null,
                     *         "pollAfterSeconds": 1,
                     *         "result": null,
                     *         "error": null,
                     *         "correlationId": "c-3f9a0c1d2e4b5a6978123abc"
                     *       },
                     *       "context": {
                     *         "workspaceId": "base",
                     *         "kind": "base",
                     *         "scenario": "friday",
                     *         "state": "active",
                     *         "generation": 1,
                     *         "revision": 1,
                     *         "planId": "pl-1-1",
                     *         "planRevision": 1,
                     *         "planningDate": "2026-12-11",
                     *         "rulesHash": "9f2c4a7e0b1d3c5f6a8e9d0c1b2a3f4e5d6c7b8a9f0e1d2c3b4a5f6e7d8c9b0a",
                     *         "snapshotId": "crunchco-2026-12-11",
                     *         "readOnly": false,
                     *         "expiresAt": null
                     *       }
                     *     }
                     */
                    "application/json": components["schemas"]["OperationEnvelope"];
                };
            };
            400: components["responses"]["BadRequest"];
            403: components["responses"]["Forbidden"];
            404: components["responses"]["NotFound"];
            409: components["responses"]["Conflict"];
            413: components["responses"]["TooLarge"];
            500: components["responses"]["ServerError"];
            502: components["responses"]["BadGateway"];
            503: components["responses"]["Unavailable"];
        };
    };
    getShipment: {
        parameters: {
            query?: {
                /** @description Which prepared day to read: friday (the default) or monday; on the public demo also base, the shared workspace. monday answers 404 not_found unless the install offers it; base on an install of your own answers 400 bad_request. */
                scenario?: components["parameters"]["ScenarioGet"];
            };
            header?: {
                /** @description An id of your own for this request: 8 to 64 letters, digits, dots, underscores or hyphens. The answer and the instance's log carry it; one is made when none is sent. */
                "X-Correlation-Id"?: components["parameters"]["CorrelationId"];
                /** @description The ETag of an earlier answer. While nothing has changed the call answers 304 with no body. */
                "If-None-Match"?: components["parameters"]["IfNoneMatch"];
            };
            path: {
                /**
                 * @description A shipment's id, from the shipments of GET /shortages/{episodeId} or of an order's evidence.
                 * @example a91f55ee-528e-43a5-9dfc-97b445ea05e6
                 */
                shipmentId: components["parameters"]["ShipmentId"];
            };
            cookie?: never;
        };
        requestBody?: never;
        responses: {
            /** @description The shipment, its lines and their guide. The example is the 117 packs of candy canes due on the planning date. */
            200: {
                headers: {
                    ETag: components["headers"]["ETagBody"];
                    "X-Correlation-Id": components["headers"]["XCorrelationId"];
                    [name: string]: unknown;
                };
                content: {
                    /**
                     * @example {
                     *       "context": {
                     *         "workspaceId": "v-5f0c9a1e77b2d340-friday",
                     *         "kind": "visitor",
                     *         "scenario": "friday",
                     *         "state": "active",
                     *         "generation": 1,
                     *         "revision": 0,
                     *         "planId": "pl-1-1",
                     *         "planRevision": 1,
                     *         "planningDate": "2026-12-11",
                     *         "rulesHash": "9f2c4a7e0b1d3c5f6a8e9d0c1b2a3f4e5d6c7b8a9f0e1d2c3b4a5f6e7d8c9b0a",
                     *         "snapshotId": "crunchco-2026-12-11",
                     *         "readOnly": false,
                     *         "expiresAt": "2026-12-12T10:00:00Z"
                     *       },
                     *       "shipment": {
                     *         "shipmentId": "a91f55ee-528e-43a5-9dfc-97b445ea05e6",
                     *         "supplierId": "SUP-0005",
                     *         "supplierName": "Prairie Crunch Snacks",
                     *         "status": "Shipped",
                     *         "committed": "2026-12-13T09:00:00",
                     *         "eta": "2026-12-11T09:00:00",
                     *         "received": null
                     *       },
                     *       "lines": [
                     *         {
                     *           "partId": "PART001",
                     *           "partName": "Candy Canes (12 ct)",
                     *           "quantity": 117,
                     *           "guide": {
                     *             "stockLots": 7,
                     *             "stockExpiredLots": 0,
                     *             "stockEarliestExpiry": "2028-01-14",
                     *             "stockLatestExpiry": "2028-12-05",
                     *             "dueNowFrom": "2027-01-02",
                     *             "everyOrderFrom": "2027-02-16",
                     *             "waitingOrders": 249,
                     *             "waitingDueNow": 3
                     *           }
                     *         }
                     *       ],
                     *       "canRecord": true,
                     *       "whyNot": null
                     *     }
                     */
                    "application/json": components["schemas"]["ShipmentDetail"];
                };
            };
            304: components["responses"]["NotModified"];
            400: components["responses"]["BadRequestRead"];
            401: components["responses"]["VisitorRequired"];
            404: components["responses"]["NotFound"];
            410: components["responses"]["Gone"];
            429: components["responses"]["TooMany"];
            500: components["responses"]["ServerError"];
            503: components["responses"]["Unavailable"];
        };
    };
    previewReceipt: {
        parameters: {
            query?: {
                /** @description Which prepared day to work on: friday (the default) or monday. monday answers 404 not_found unless the install offers it. base, the shared workspace of the public demo, cannot be changed: 403 read_only on the demo, 400 bad_request on an install of your own. */
                scenario?: components["parameters"]["Scenario"];
            };
            header: {
                /** @description Send the value 1 with every call that changes something. Without it the call answers 403 csrf. */
                "X-Contrast-Request": components["parameters"]["ContrastRequest"];
                /** @description The workspace's generation you believe current. When the workspace was reset since, the call answers 409 generation_ended, so a change is never made on a workspace other than the one you read. */
                "X-Contrast-Generation"?: components["parameters"]["Generation"];
                /** @description An id of your own for this request: 8 to 64 letters, digits, dots, underscores or hyphens. The answer and the instance's log carry it; one is made when none is sent. */
                "X-Correlation-Id"?: components["parameters"]["CorrelationId"];
            };
            path?: never;
            cookie?: never;
        };
        /** @description The shipment and what was received of it. The example is the 117 packs of candy canes of the supplied data, which are on their way at a first start. */
        requestBody: {
            content: {
                /**
                 * @example {
                 *       "shipmentId": "a91f55ee-528e-43a5-9dfc-97b445ea05e6",
                 *       "lines": [
                 *         {
                 *           "partId": "PART001",
                 *           "quantity": 117,
                 *           "expiryDate": "2028-12-31"
                 *         }
                 *       ]
                 *     }
                 */
                "application/json": components["schemas"]["ReceiptRequest"];
            };
        };
        responses: {
            /** @description The preview. The example is the 117 packs of candy canes with expiry 2028-12-31, after today's release of the 94 orders, cut to the first three of the 50 orders gained that the answer lists. */
            200: {
                headers: {
                    "X-Correlation-Id": components["headers"]["XCorrelationId"];
                    [name: string]: unknown;
                };
                content: {
                    /**
                     * @example {
                     *       "context": {
                     *         "workspaceId": "v-5f0c9a1e77b2d340-friday",
                     *         "kind": "visitor",
                     *         "scenario": "friday",
                     *         "state": "active",
                     *         "generation": 1,
                     *         "revision": 2,
                     *         "planId": "pl-1-2",
                     *         "planRevision": 2,
                     *         "planningDate": "2026-12-11",
                     *         "rulesHash": "9f2c4a7e0b1d3c5f6a8e9d0c1b2a3f4e5d6c7b8a9f0e1d2c3b4a5f6e7d8c9b0a",
                     *         "snapshotId": "crunchco-2026-12-11",
                     *         "readOnly": false,
                     *         "expiresAt": "2026-12-12T10:00:00Z"
                     *       },
                     *       "basis": {
                     *         "planId": "pl-1-2",
                     *         "planRevision": 2,
                     *         "workspaceRevision": 2
                     *       },
                     *       "shipment": {
                     *         "shipmentId": "a91f55ee-528e-43a5-9dfc-97b445ea05e6",
                     *         "supplierName": "Prairie Crunch Snacks",
                     *         "committed": "2026-12-13T09:00:00",
                     *         "eta": "2026-12-11T09:00:00"
                     *       },
                     *       "lines": [
                     *         {
                     *           "partId": "PART001",
                     *           "partName": "Candy Canes (12 ct)",
                     *           "quantity": 117,
                     *           "shipped": 117,
                     *           "expiryDate": "2028-12-31",
                     *           "unitsPicked": 117,
                     *           "waitingOrders": 249,
                     *           "waitingDueNow": 3,
                     *           "suitedOrders": 249,
                     *           "suitedDueNow": 3,
                     *           "gainedUsingLot": 56,
                     *           "earliestBoundary": "2027-01-01",
                     *           "everyOrderFrom": "2027-02-15",
                     *           "expiredOnArrival": false
                     *         }
                     *       ],
                     *       "change": {
                     *         "ordersGained": 56,
                     *         "basketsGained": 121,
                     *         "ordersLost": 0,
                     *         "basketsLost": 0,
                     *         "netOrders": 56,
                     *         "netBaskets": 121,
                     *         "gainedDueNow": 3,
                     *         "gainedByDueGroup": {
                     *           "overdue": 0,
                     *           "today": 3,
                     *           "next_7_days": 48,
                     *           "later": 5,
                     *           "total": 56
                     *         },
                     *         "lostByDueGroup": {
                     *           "overdue": 0,
                     *           "today": 0,
                     *           "next_7_days": 0,
                     *           "later": 0,
                     *           "total": 0
                     *         },
                     *         "lostByPart": [],
                     *         "otherChanges": {
                     *           "shortToNoLastingStock": 0,
                     *           "noLastingStockToShort": 0
                     *         },
                     *         "gained": {
                     *           "total": 56,
                     *           "more": 53,
                     *           "orders": [
                     *             {
                     *               "orderId": "de9a5575-66ce-4c5f-ba9e-02d317e45ac9",
                     *               "position": 92,
                     *               "customerName": "Main Street Market",
                     *               "committedShipDate": "2026-12-11",
                     *               "dueGroup": "today",
                     *               "remainingBaskets": 1,
                     *               "shortOf": []
                     *             },
                     *             {
                     *               "orderId": "ee05a91c-f442-4a86-847b-0d0cd7c277d9",
                     *               "position": 93,
                     *               "customerName": "Lakeview Supermarket",
                     *               "committedShipDate": "2026-12-11",
                     *               "dueGroup": "today",
                     *               "remainingBaskets": 2,
                     *               "shortOf": []
                     *             },
                     *             {
                     *               "orderId": "f294c2d5-434b-457e-93dc-c4f3388fcf41",
                     *               "position": 95,
                     *               "customerName": "Riverbend Pharmacy",
                     *               "committedShipDate": "2026-12-11",
                     *               "dueGroup": "today",
                     *               "remainingBaskets": 1,
                     *               "shortOf": []
                     *             }
                     *           ]
                     *         },
                     *         "lost": {
                     *           "total": 0,
                     *           "more": 0,
                     *           "orders": []
                     *         },
                     *         "after": {
                     *           "ready": {
                     *             "orders": 135,
                     *             "baskets": 236
                     *           },
                     *           "short": {
                     *             "orders": 83,
                     *             "baskets": 184
                     *           },
                     *           "noLastingStock": {
                     *             "orders": 192,
                     *             "baskets": 380
                     *           },
                     *           "released": {
                     *             "orders": 94,
                     *             "baskets": 116
                     *           },
                     *           "dueNow": {
                     *             "orders": 97,
                     *             "ready": 3,
                     *             "released": 94,
                     *             "short": 0,
                     *             "noLastingStock": 0
                     *           }
                     *         },
                     *         "shortages": {
                     *           "continuing": [
                     *             {
                     *               "partId": "PART001",
                     *               "partName": "Candy Canes (12 ct)",
                     *               "ordersBlocked": 193,
                     *               "dueNowBlocked": 0
                     *             }
                     *           ],
                     *           "opened": [],
                     *           "closed": []
                     *         }
                     *       },
                     *       "conditionalEffect": {
                     *         "computed": true,
                     *         "ordersGained": 56,
                     *         "basketsGained": 121,
                     *         "ordersLost": 0,
                     *         "basketsLost": 0,
                     *         "netOrders": 56,
                     *         "netBaskets": 121,
                     *         "basis": "verified_receipt_with_expiry",
                     *         "lostByPart": []
                     *       },
                     *       "productWrite": {
                     *         "writes": false,
                     *         "why": "practice"
                     *       }
                     *     }
                     */
                    "application/json": components["schemas"]["ReceiptPreview"];
                };
            };
            400: components["responses"]["BadRequest"];
            401: components["responses"]["VisitorRequired"];
            403: components["responses"]["Forbidden"];
            404: components["responses"]["NotFound"];
            409: components["responses"]["Conflict"];
            410: components["responses"]["Gone"];
            413: components["responses"]["TooLarge"];
            422: components["responses"]["DataError"];
            429: components["responses"]["TooMany"];
            500: components["responses"]["ServerError"];
            503: components["responses"]["Unavailable"];
        };
    };
    recordReceipt: {
        parameters: {
            query?: {
                /** @description Which prepared day to work on: friday (the default) or monday. monday answers 404 not_found unless the install offers it. base, the shared workspace of the public demo, cannot be changed: 403 read_only on the demo, 400 bad_request on an install of your own. */
                scenario?: components["parameters"]["Scenario"];
            };
            header: {
                /** @description Send the value 1 with every call that changes something. Without it the call answers 403 csrf. */
                "X-Contrast-Request": components["parameters"]["ContrastRequest"];
                /** @description A new UUID (version 4, lower case) for each change. The same request sent again with the same key gets the first answer again and changes nothing twice; only a success is kept for its key. Without it the call answers 400 idempotency_key_required. */
                "Idempotency-Key": components["parameters"]["IdempotencyKey"];
                /** @description The workspace's generation you believe current. When the workspace was reset since, the call answers 409 generation_ended, so a change is never made on a workspace other than the one you read. */
                "X-Contrast-Generation"?: components["parameters"]["Generation"];
                /** @description An id of your own for this request: 8 to 64 letters, digits, dots, underscores or hyphens. The answer and the instance's log carry it; one is made when none is sent. */
                "X-Correlation-Id"?: components["parameters"]["CorrelationId"];
            };
            path?: never;
            cookie?: never;
        };
        /** @description The shipment and what was received of it, as for the preview; basedOnPlanId is the preview's basis.planId. The example fits the state after today's release of the 94 orders, as the judges' guide reaches it. */
        requestBody: {
            content: {
                /**
                 * @example {
                 *       "shipmentId": "a91f55ee-528e-43a5-9dfc-97b445ea05e6",
                 *       "basedOnPlanId": "pl-1-2",
                 *       "lines": [
                 *         {
                 *           "partId": "PART001",
                 *           "quantity": 117,
                 *           "expiryDate": "2028-12-31"
                 *         }
                 *       ]
                 *     }
                 */
                "application/json": components["schemas"]["ReceiptRequest"];
            };
        };
        responses: {
            /** @description The receipt is recorded and the plan made again. The example follows today's release of the 94 orders and is cut to the first three of the 50 orders gained that the answer lists. */
            201: {
                headers: {
                    "X-Correlation-Id": components["headers"]["XCorrelationId"];
                    "Idempotency-Replayed": components["headers"]["IdempotencyReplayed"];
                    [name: string]: unknown;
                };
                content: {
                    /**
                     * @example {
                     *       "context": {
                     *         "workspaceId": "v-5f0c9a1e77b2d340-friday",
                     *         "kind": "visitor",
                     *         "scenario": "friday",
                     *         "state": "active",
                     *         "generation": 1,
                     *         "revision": 3,
                     *         "planId": "pl-1-3",
                     *         "planRevision": 3,
                     *         "planningDate": "2026-12-11",
                     *         "rulesHash": "9f2c4a7e0b1d3c5f6a8e9d0c1b2a3f4e5d6c7b8a9f0e1d2c3b4a5f6e7d8c9b0a",
                     *         "snapshotId": "crunchco-2026-12-11",
                     *         "readOnly": false,
                     *         "expiresAt": "2026-12-12T10:00:00Z"
                     *       },
                     *       "receipt": {
                     *         "receiptId": "rc-1-1",
                     *         "kind": "dock",
                     *         "shipmentId": "a91f55ee-528e-43a5-9dfc-97b445ea05e6",
                     *         "supplierName": "Prairie Crunch Snacks",
                     *         "receivedDate": "2026-12-11",
                     *         "recordedAt": "2026-12-11T15:42:00Z",
                     *         "label": null,
                     *         "lines": [
                     *           {
                     *             "lotId": "rc-1-1.PART001",
                     *             "partId": "PART001",
                     *             "partName": "Candy Canes (12 ct)",
                     *             "quantity": 117,
                     *             "expiryDate": "2028-12-31"
                     *           }
                     *         ]
                     *       },
                     *       "planId": "pl-1-3",
                     *       "previousPlanId": "pl-1-2",
                     *       "change": {
                     *         "ordersGained": 56,
                     *         "basketsGained": 121,
                     *         "ordersLost": 0,
                     *         "basketsLost": 0,
                     *         "netOrders": 56,
                     *         "netBaskets": 121,
                     *         "gainedDueNow": 3,
                     *         "gainedByDueGroup": {
                     *           "overdue": 0,
                     *           "today": 3,
                     *           "next_7_days": 48,
                     *           "later": 5,
                     *           "total": 56
                     *         },
                     *         "lostByDueGroup": {
                     *           "overdue": 0,
                     *           "today": 0,
                     *           "next_7_days": 0,
                     *           "later": 0,
                     *           "total": 0
                     *         },
                     *         "lostByPart": [],
                     *         "otherChanges": {
                     *           "shortToNoLastingStock": 0,
                     *           "noLastingStockToShort": 0
                     *         },
                     *         "gained": {
                     *           "total": 56,
                     *           "more": 53,
                     *           "orders": [
                     *             {
                     *               "orderId": "de9a5575-66ce-4c5f-ba9e-02d317e45ac9",
                     *               "position": 92,
                     *               "customerName": "Main Street Market",
                     *               "committedShipDate": "2026-12-11",
                     *               "dueGroup": "today",
                     *               "remainingBaskets": 1,
                     *               "shortOf": []
                     *             },
                     *             {
                     *               "orderId": "ee05a91c-f442-4a86-847b-0d0cd7c277d9",
                     *               "position": 93,
                     *               "customerName": "Lakeview Supermarket",
                     *               "committedShipDate": "2026-12-11",
                     *               "dueGroup": "today",
                     *               "remainingBaskets": 2,
                     *               "shortOf": []
                     *             },
                     *             {
                     *               "orderId": "f294c2d5-434b-457e-93dc-c4f3388fcf41",
                     *               "position": 95,
                     *               "customerName": "Riverbend Pharmacy",
                     *               "committedShipDate": "2026-12-11",
                     *               "dueGroup": "today",
                     *               "remainingBaskets": 1,
                     *               "shortOf": []
                     *             }
                     *           ]
                     *         },
                     *         "lost": {
                     *           "total": 0,
                     *           "more": 0,
                     *           "orders": []
                     *         },
                     *         "after": {
                     *           "ready": {
                     *             "orders": 135,
                     *             "baskets": 236
                     *           },
                     *           "short": {
                     *             "orders": 83,
                     *             "baskets": 184
                     *           },
                     *           "noLastingStock": {
                     *             "orders": 192,
                     *             "baskets": 380
                     *           },
                     *           "released": {
                     *             "orders": 94,
                     *             "baskets": 116
                     *           },
                     *           "dueNow": {
                     *             "orders": 97,
                     *             "ready": 3,
                     *             "released": 94,
                     *             "short": 0,
                     *             "noLastingStock": 0
                     *           }
                     *         },
                     *         "shortages": {
                     *           "continuing": [
                     *             {
                     *               "partId": "PART001",
                     *               "partName": "Candy Canes (12 ct)",
                     *               "ordersBlocked": 193,
                     *               "dueNowBlocked": 0
                     *             }
                     *           ],
                     *           "opened": [],
                     *           "closed": []
                     *         }
                     *       },
                     *       "productWrite": {
                     *         "writes": false,
                     *         "why": "practice"
                     *       }
                     *     }
                     */
                    "application/json": components["schemas"]["ReceiptEnvelope"];
                };
            };
            400: components["responses"]["BadRequest"];
            401: components["responses"]["VisitorRequired"];
            403: components["responses"]["Forbidden"];
            404: components["responses"]["NotFound"];
            409: components["responses"]["Conflict"];
            410: components["responses"]["Gone"];
            413: components["responses"]["TooLarge"];
            422: components["responses"]["DataError"];
            429: components["responses"]["TooMany"];
            500: components["responses"]["ServerError"];
            503: components["responses"]["Unavailable"];
        };
    };
    getImportReport: {
        parameters: {
            query?: {
                /** @description Which prepared day to read: friday (the default) or monday; on the public demo also base, the shared workspace. monday answers 404 not_found unless the install offers it; base on an install of your own answers 400 bad_request. */
                scenario?: components["parameters"]["ScenarioGet"];
            };
            header?: {
                /** @description An id of your own for this request: 8 to 64 letters, digits, dots, underscores or hyphens. The answer and the instance's log carry it; one is made when none is sent. */
                "X-Correlation-Id"?: components["parameters"]["CorrelationId"];
                /** @description The ETag of an earlier answer. While nothing has changed the call answers 304 with no body. */
                "If-None-Match"?: components["parameters"]["IfNoneMatch"];
            };
            path?: never;
            cookie?: never;
        };
        requestBody?: never;
        responses: {
            /** @description The report. */
            200: {
                headers: {
                    ETag: components["headers"]["ETag"];
                    "X-Correlation-Id": components["headers"]["XCorrelationId"];
                    [name: string]: unknown;
                };
                content: {
                    "application/json": components["schemas"]["ImportReportEnvelope"];
                };
            };
            304: components["responses"]["NotModified"];
            400: components["responses"]["BadRequestRead"];
            401: components["responses"]["VisitorRequired"];
            404: components["responses"]["NotFound"];
            410: components["responses"]["Gone"];
            429: components["responses"]["TooMany"];
            500: components["responses"]["ServerError"];
            /** @description Not ready yet: the base workspace does not exist. details.failedChecks lists the readiness checks that fail. */
            503: {
                headers: {
                    "X-Correlation-Id": components["headers"]["XCorrelationId"];
                    "Retry-After": components["headers"]["RetryAfter"];
                    [name: string]: unknown;
                };
                content: {
                    /**
                     * @example {
                     *       "code": "not_ready",
                     *       "message": "The application is not ready.",
                     *       "correlationId": "c-3f9a0c1d2e4b5a6978123abc",
                     *       "details": {
                     *         "failedChecks": [
                     *           "data"
                     *         ]
                     *       }
                     *     }
                     */
                    "application/json": components["schemas"]["Error"];
                };
            };
        };
    };
    getOpenApi: {
        parameters: {
            query?: never;
            header?: {
                /** @description An id of your own for this request: 8 to 64 letters, digits, dots, underscores or hyphens. The answer and the instance's log carry it; one is made when none is sent. */
                "X-Correlation-Id"?: components["parameters"]["CorrelationId"];
                /** @description The ETag of an earlier answer. While nothing has changed the call answers 304 with no body. */
                "If-None-Match"?: components["parameters"]["IfNoneMatch"];
            };
            path?: never;
            cookie?: never;
        };
        requestBody?: never;
        responses: {
            /** @description The description. The example is cut to one path. */
            200: {
                headers: {
                    /** @description Quoted first 16 hexadecimal characters of the SHA-256 of the JSON's UTF-8 bytes. */
                    ETag?: string;
                    "X-Correlation-Id": components["headers"]["XCorrelationId"];
                    [name: string]: unknown;
                };
                content: {
                    /**
                     * @example {
                     *       "openapi": "3.1.0",
                     *       "info": {
                     *         "title": "Contrast API",
                     *         "version": "1.0.0",
                     *         "summary": "The API of Contrast, which tells a warehouse which orders can be packed today and why not the rest."
                     *       },
                     *       "servers": [
                     *         {
                     *           "url": "/contrast/api/v1",
                     *           "description": "Same origin as the page. No other server."
                     *         }
                     *       ],
                     *       "paths": {
                     *         "/health/live": {
                     *           "get": {
                     *             "tags": [
                     *               "health"
                     *             ],
                     *             "operationId": "getLive",
                     *             "summary": "Whether the API answers."
                     *           }
                     *         }
                     *       }
                     *     }
                     */
                    "application/json": {
                        openapi: string;
                        info: {
                            [key: string]: unknown;
                        };
                        servers?: {
                            [key: string]: unknown;
                        }[];
                        paths: {
                            [key: string]: unknown;
                        };
                    };
                };
            };
            304: components["responses"]["NotModified"];
            404: components["responses"]["NotFound"];
            500: components["responses"]["ServerError"];
        };
    };
    listTasks: {
        parameters: {
            query?: {
                /** @description Which prepared day to read: friday (the default) or monday; on the public demo also base, the shared workspace. monday answers 404 not_found unless the install offers it; base on an install of your own answers 400 bad_request. */
                scenario?: components["parameters"]["ScenarioGet"];
            };
            header?: {
                /** @description An id of your own for this request: 8 to 64 letters, digits, dots, underscores or hyphens. The answer and the instance's log carry it; one is made when none is sent. */
                "X-Correlation-Id"?: components["parameters"]["CorrelationId"];
                /** @description The ETag of an earlier answer. While nothing has changed the call answers 304 with no body. */
                "If-None-Match"?: components["parameters"]["IfNoneMatch"];
            };
            path?: never;
            cookie?: never;
        };
        requestBody?: never;
        responses: {
            /** @description The open tasks and those completed in the last 24 hours. The example is a local install after a choice on the shortage, the choice to inspect and today's release, whose packing task waits in the worklist. */
            200: {
                headers: {
                    ETag: components["headers"]["ETagBody"];
                    "X-Correlation-Id": components["headers"]["XCorrelationId"];
                    [name: string]: unknown;
                };
                content: {
                    /**
                     * @example {
                     *       "items": [
                     *         {
                     *           "taskId": "14",
                     *           "kind": "packing",
                     *           "title": "Pack release rel-1-1: 94 orders, 116 baskets",
                     *           "subject": "Pack release rel-1-1: 94 orders, 116 baskets [Contrast packing base/pk-1-1]",
                     *           "message": "Release rel-1-1: 94 orders, 116 baskets, 813 units, 23 lots. Packing list: http://localhost:8080/contrast/#/releases/rel-1-1/packing\ncid c-76016df9e872807f6c9422fa",
                     *           "role": "ContrastPacking",
                     *           "roleLabel": "Packer",
                     *           "state": "Unassigned",
                     *           "open": true,
                     *           "actions": [
                     *             "Started",
                     *             "Withdrawn"
                     *           ],
                     *           "answer": null,
                     *           "userName": null,
                     *           "createdAt": "2026-12-14T12:51:56Z",
                     *           "completedAt": null,
                     *           "belongsTo": {
                     *             "type": "release",
                     *             "releaseId": "rel-1-1",
                     *             "packingTaskId": "pk-1-1"
                     *           },
                     *           "choices": null,
                     *           "readOnly": false
                     *         },
                     *         {
                     *           "taskId": "11",
                     *           "kind": "inspection",
                     *           "title": "Inspect the stock after the damp spell of 11 hours, peak 86%",
                     *           "subject": "Inspect stock at CrunchCo Distribution Center [base/dh-1-ex-fixture-2026121103]",
                     *           "message": "Inspect the stock at CrunchCo Distribution Center that may have been exposed: damp spell since 22:00 Thu 10 Dec, 11 hours, peak 86%. Mark Done when inspected.\ncid c-fb67feaea96b9cfcd112e39d",
                     *           "role": "ContrastInspectors",
                     *           "roleLabel": "Warehouse manager",
                     *           "state": "Unassigned",
                     *           "open": true,
                     *           "actions": [
                     *             "Done",
                     *             "Withdrawn"
                     *           ],
                     *           "answer": null,
                     *           "userName": null,
                     *           "createdAt": "2026-12-14T12:51:38Z",
                     *           "completedAt": null,
                     *           "belongsTo": {
                     *             "type": "humidity_decision",
                     *             "decisionIssueId": "dh-1-ex-fixture-2026121103",
                     *             "episodeId": "ex-fixture-2026121103"
                     *           },
                     *           "choices": null,
                     *           "readOnly": false
                     *         }
                     *       ],
                     *       "recent": [
                     *         {
                     *           "taskId": "8",
                     *           "kind": "humidity_decision",
                     *           "title": "Damp spell of 11 hours, peak 86%: inspect or dismiss",
                     *           "subject": "Damp spell: inspect the stock or dismiss [base/dh-1-ex-fixture-2026121103]",
                     *           "message": "Damp spell near CrunchCo Distribution Center since 22:00 Thu 10 Dec, 11 hours, peak 86%.\nDecide on Contrast's page whether the stock that may have been exposed is inspected: http://localhost:8080/contrast/ (the humidity alert on the board).\nThis task shows that a decision waits: Contrast completes it with the choice made on its page. An answer given here ends the task and records no decision.\ncid c-fb67feaea96b9cfcd112e39d",
                     *           "role": "ContrastInspection",
                     *           "roleLabel": "Warehouse manager",
                     *           "state": "Completed",
                     *           "open": false,
                     *           "actions": [],
                     *           "answer": "A",
                     *           "userName": "contrast_sam",
                     *           "createdAt": "2026-12-14T12:51:20Z",
                     *           "completedAt": "2026-12-14T12:51:38Z",
                     *           "belongsTo": {
                     *             "type": "humidity_decision",
                     *             "decisionIssueId": "dh-1-ex-fixture-2026121103",
                     *             "episodeId": "ex-fixture-2026121103"
                     *           },
                     *           "choices": [
                     *             {
                     *               "letter": "A",
                     *               "optionId": "inspect",
                     *               "name": "Inspect"
                     *             },
                     *             {
                     *               "letter": "B",
                     *               "optionId": "dismiss",
                     *               "name": "Dismiss"
                     *             }
                     *           ],
                     *           "readOnly": false
                     *         },
                     *         {
                     *           "taskId": "4",
                     *           "kind": "shortage_decision",
                     *           "title": "Candy canes short: 3 due now blocked",
                     *           "subject": "Candy canes short: decide what to do [base/di-1-PART001-1-r1]",
                     *           "message": "Decide on Contrast's page: http://localhost:8080/contrast/#/shortages/se-1-PART001-1\nThis task shows that a decision waits: Contrast completes it with the choice made on its page. An answer given here ends the task and records no decision.\nShipment a91f55ee from Prairie Crunch Snacks (117 packs of candy canes), expected Fri 11 Dec, would make the 3 orders due now ready with none becoming short, so the dock is asked about it first.\ncid c-52274ce43932e3756da8ef93",
                     *           "role": "ContrastDecisions",
                     *           "roleLabel": "Warehouse manager",
                     *           "state": "Completed",
                     *           "open": false,
                     *           "actions": [],
                     *           "answer": "A",
                     *           "userName": "contrast_sam",
                     *           "createdAt": "2026-12-14T12:51:19Z",
                     *           "completedAt": "2026-12-14T12:51:25Z",
                     *           "belongsTo": {
                     *             "type": "decision_issue",
                     *             "decisionIssueId": "di-1-PART001-1-r1",
                     *             "episodeId": "se-1-PART001-1",
                     *             "evidenceRevision": 1
                     *           },
                     *           "choices": [
                     *             {
                     *               "letter": "A",
                     *               "optionId": "ask_dock",
                     *               "name": "Ask the dock"
                     *             },
                     *             {
                     *               "letter": "B",
                     *               "optionId": "chase_supplier",
                     *               "name": "Chase the supplier"
                     *             },
                     *             {
                     *               "letter": "C",
                     *               "optionId": "hold_review",
                     *               "name": "Hold and review tomorrow"
                     *             }
                     *           ],
                     *           "readOnly": false
                     *         }
                     *       ],
                     *       "context": {
                     *         "workspaceId": "base",
                     *         "kind": "base",
                     *         "scenario": "friday",
                     *         "state": "active",
                     *         "generation": 1,
                     *         "revision": 3,
                     *         "planId": "pl-1-2",
                     *         "planRevision": 2,
                     *         "planningDate": "2026-12-11",
                     *         "rulesHash": "1bcba1a1592577472425a05e4242ec85c0d7fd3e99d62fb7273ef6cb4292d16f",
                     *         "snapshotId": "crunchco-2026-12-11",
                     *         "readOnly": false,
                     *         "expiresAt": null
                     *       }
                     *     }
                     */
                    "application/json": components["schemas"]["TaskList"];
                };
            };
            304: components["responses"]["NotModified"];
            400: components["responses"]["BadRequestRead"];
            401: components["responses"]["VisitorRequired"];
            404: components["responses"]["NotFound"];
            409: components["responses"]["ConflictRead"];
            410: components["responses"]["Gone"];
            429: components["responses"]["TooMany"];
            500: components["responses"]["ServerError"];
            503: components["responses"]["Unavailable"];
        };
    };
    getTask: {
        parameters: {
            query?: {
                /** @description Which prepared day to read: friday (the default) or monday; on the public demo also base, the shared workspace. monday answers 404 not_found unless the install offers it; base on an install of your own answers 400 bad_request. */
                scenario?: components["parameters"]["ScenarioGet"];
            };
            header?: {
                /** @description An id of your own for this request: 8 to 64 letters, digits, dots, underscores or hyphens. The answer and the instance's log carry it; one is made when none is sent. */
                "X-Correlation-Id"?: components["parameters"]["CorrelationId"];
                /** @description The ETag of an earlier answer. While nothing has changed the call answers 304 with no body. */
                "If-None-Match"?: components["parameters"]["IfNoneMatch"];
            };
            path: {
                /** @description A task's number in Supply Chain Orchestrator's worklist, from GET /tasks. The numbers are the product's own and differ from one start to the next. */
                taskId: string;
            };
            cookie?: never;
        };
        requestBody?: never;
        responses: {
            /** @description The task. */
            200: {
                headers: {
                    ETag: components["headers"]["ETagBody"];
                    "X-Correlation-Id": components["headers"]["XCorrelationId"];
                    [name: string]: unknown;
                };
                content: {
                    /**
                     * @example {
                     *       "task": {
                     *         "taskId": "14",
                     *         "kind": "packing",
                     *         "title": "Pack release rel-1-1: 94 orders, 116 baskets",
                     *         "subject": "Pack release rel-1-1: 94 orders, 116 baskets [Contrast packing base/pk-1-1]",
                     *         "message": "Release rel-1-1: 94 orders, 116 baskets, 813 units, 23 lots. Packing list: http://localhost:8080/contrast/#/releases/rel-1-1/packing\ncid c-76016df9e872807f6c9422fa",
                     *         "role": "ContrastPacking",
                     *         "roleLabel": "Packer",
                     *         "state": "Unassigned",
                     *         "open": true,
                     *         "actions": [
                     *           "Started",
                     *           "Withdrawn"
                     *         ],
                     *         "answer": null,
                     *         "userName": null,
                     *         "createdAt": "2026-12-14T12:51:56Z",
                     *         "completedAt": null,
                     *         "belongsTo": {
                     *           "type": "release",
                     *           "releaseId": "rel-1-1",
                     *           "packingTaskId": "pk-1-1"
                     *         },
                     *         "choices": null,
                     *         "readOnly": false
                     *       },
                     *       "context": {
                     *         "workspaceId": "base",
                     *         "kind": "base",
                     *         "scenario": "friday",
                     *         "state": "active",
                     *         "generation": 1,
                     *         "revision": 3,
                     *         "planId": "pl-1-2",
                     *         "planRevision": 2,
                     *         "planningDate": "2026-12-11",
                     *         "rulesHash": "1bcba1a1592577472425a05e4242ec85c0d7fd3e99d62fb7273ef6cb4292d16f",
                     *         "snapshotId": "crunchco-2026-12-11",
                     *         "readOnly": false,
                     *         "expiresAt": null
                     *       }
                     *     }
                     */
                    "application/json": components["schemas"]["TaskEnvelope"];
                };
            };
            304: components["responses"]["NotModified"];
            400: components["responses"]["BadRequestRead"];
            401: components["responses"]["VisitorRequired"];
            /** @description No task by that number in this workspace. */
            404: {
                headers: {
                    [name: string]: unknown;
                };
                content: {
                    /**
                     * @example {
                     *       "code": "not_found",
                     *       "message": "There is no workflow task by that number in this workspace.",
                     *       "correlationId": "c-649bfba4c4980405e9cde346"
                     *     }
                     */
                    "application/json": components["schemas"]["Error"];
                };
            };
            409: components["responses"]["ConflictRead"];
            410: components["responses"]["Gone"];
            429: components["responses"]["TooMany"];
            500: components["responses"]["ServerError"];
            503: components["responses"]["Unavailable"];
        };
    };
    markInspected: {
        parameters: {
            query?: {
                /** @description Which prepared day to work on: friday (the default) or monday. monday answers 404 not_found unless the install offers it. base, the shared workspace of the public demo, cannot be changed: 403 read_only on the demo, 400 bad_request on an install of your own. */
                scenario?: components["parameters"]["Scenario"];
            };
            header: {
                /** @description Send the value 1 with every call that changes something. Without it the call answers 403 csrf. */
                "X-Contrast-Request": components["parameters"]["ContrastRequest"];
                /** @description A new UUID (version 4, lower case) for each change. The same request sent again with the same key gets the first answer again and changes nothing twice; only a success is kept for its key. Without it the call answers 400 idempotency_key_required. */
                "Idempotency-Key": components["parameters"]["IdempotencyKey"];
                /** @description The workspace's generation you believe current. When the workspace was reset since, the call answers 409 generation_ended, so a change is never made on a workspace other than the one you read. */
                "X-Contrast-Generation"?: components["parameters"]["Generation"];
                /** @description An id of your own for this request: 8 to 64 letters, digits, dots, underscores or hyphens. The answer and the instance's log carry it; one is made when none is sent. */
                "X-Correlation-Id"?: components["parameters"]["CorrelationId"];
            };
            path: {
                /** @description An inspection task's number in Supply Chain Orchestrator's worklist, from GET /tasks. */
                taskId: string;
            };
            cookie?: never;
        };
        /** @description No body, or {}. */
        requestBody?: {
            content: {
                "application/json": components["schemas"]["Empty"];
            };
        };
        responses: {
            /** @description The task, completed with Done as contrast_sam. */
            200: {
                headers: {
                    "X-Correlation-Id": components["headers"]["XCorrelationId"];
                    "Idempotency-Replayed": components["headers"]["IdempotencyReplayed"];
                    [name: string]: unknown;
                };
                content: {
                    /**
                     * @example {
                     *       "task": {
                     *         "taskId": "25",
                     *         "kind": "inspection",
                     *         "title": "Inspect the stock after the damp spell of 11 hours, peak 86%",
                     *         "subject": "Inspect stock at CrunchCo Distribution Center [base/dh-1-ex-fixture-2026121103]",
                     *         "message": "Inspect the stock at CrunchCo Distribution Center that may have been exposed: damp spell since 22:00 Thu 10 Dec, 11 hours, peak 86%. Mark Done when inspected.\ncid c-74b6bd91b861bc12d80cabe4",
                     *         "role": "ContrastInspectors",
                     *         "roleLabel": "Warehouse manager",
                     *         "state": "Completed",
                     *         "open": false,
                     *         "actions": [
                     *           "Done",
                     *           "Withdrawn"
                     *         ],
                     *         "answer": "Done",
                     *         "userName": "contrast_sam",
                     *         "createdAt": "2026-12-02T00:30:56Z",
                     *         "completedAt": "2026-12-02T00:41:12Z",
                     *         "belongsTo": {
                     *           "type": "humidity_decision",
                     *           "decisionIssueId": "dh-1-ex-fixture-2026121103",
                     *           "episodeId": "ex-fixture-2026121103"
                     *         },
                     *         "choices": null,
                     *         "readOnly": false
                     *       },
                     *       "context": {
                     *         "workspaceId": "base",
                     *         "kind": "base",
                     *         "scenario": "friday",
                     *         "state": "active",
                     *         "generation": 1,
                     *         "revision": 3,
                     *         "planId": "pl-1-2",
                     *         "planRevision": 2,
                     *         "planningDate": "2026-12-11",
                     *         "rulesHash": "772584cd6e547029976733b7e41e1bb0f3f9eca1f8ca4c28b8810fad5b4105c9",
                     *         "snapshotId": "crunchco-2026-12-11",
                     *         "readOnly": false,
                     *         "expiresAt": null
                     *       }
                     *     }
                     */
                    "application/json": components["schemas"]["TaskEnvelope"];
                };
            };
            400: components["responses"]["BadRequest"];
            401: components["responses"]["VisitorRequired"];
            403: components["responses"]["Forbidden"];
            /** @description No inspection task by that number in this workspace. */
            404: {
                headers: {
                    [name: string]: unknown;
                };
                content: {
                    /**
                     * @example {
                     *       "code": "not_found",
                     *       "message": "There is no inspection task by that number in this workspace.",
                     *       "correlationId": "c-649bfba4c4980405e9cde346"
                     *     }
                     */
                    "application/json": components["schemas"]["Error"];
                };
            };
            409: components["responses"]["Conflict"];
            410: components["responses"]["Gone"];
            413: components["responses"]["TooLarge"];
            429: components["responses"]["TooMany"];
            500: components["responses"]["ServerError"];
            502: components["responses"]["BadGateway"];
            503: components["responses"]["Unavailable"];
        };
    };
    getProductHeld: {
        parameters: {
            query?: {
                /** @description Which prepared day to read: friday (the default) or monday; on the public demo also base, the shared workspace. monday answers 404 not_found unless the install offers it; base on an install of your own answers 400 bad_request. */
                scenario?: components["parameters"]["ScenarioGet"];
            };
            header?: {
                /** @description An id of your own for this request: 8 to 64 letters, digits, dots, underscores or hyphens. The answer and the instance's log carry it; one is made when none is sent. */
                "X-Correlation-Id"?: components["parameters"]["CorrelationId"];
            };
            path: {
                /**
                 * @description Which group, such as kpis: one of kpis, issues, tasks, lots and receipts.
                 * @example kpis
                 */
                group: "kpis" | "issues" | "tasks" | "lots" | "receipts";
            };
            cookie?: never;
        };
        requestBody?: never;
        responses: {
            /** @description The group as the product holds it now, or why it could not be read. The example is the KPIs on a local install. */
            200: {
                headers: {
                    "X-Correlation-Id": components["headers"]["XCorrelationId"];
                    [name: string]: unknown;
                };
                content: {
                    /**
                     * @example {
                     *       "group": "kpis",
                     *       "readFrom": [
                     *         "GET scbi/v1/kpi/definitions",
                     *         "GET scbi/v1/kpi/values/{name}"
                     *       ],
                     *       "readAt": "2026-12-11T15:41:07Z",
                     *       "failure": null,
                     *       "kpis": {
                     *         "items": [
                     *           {
                     *             "name": "ContrastSupplierOnTimeCommitted",
                     *             "issueKpi": false,
                     *             "valueType": "percentage",
                     *             "read": true,
                     *             "value": 60,
                     *             "rawValue": 994,
                     *             "baseValue": 1667
                     *           },
                     *           {
                     *             "name": "ContrastDecisionRequired",
                     *             "issueKpi": true,
                     *             "valueType": "raw",
                     *             "read": true,
                     *             "value": 1,
                     *             "rawValue": null,
                     *             "baseValue": null
                     *           }
                     *         ]
                     *       },
                     *       "context": {
                     *         "workspaceId": "base",
                     *         "kind": "base",
                     *         "scenario": "friday",
                     *         "state": "active",
                     *         "generation": 1,
                     *         "revision": 0,
                     *         "planId": "pl-1-1",
                     *         "planRevision": 1,
                     *         "planningDate": "2026-12-11",
                     *         "rulesHash": "9f2c4a7e0b1d3c5f6a8e9d0c1b2a3f4e5d6c7b8a9f0e1d2c3b4a5f6e7d8c9b0a",
                     *         "snapshotId": "crunchco-2026-12-11",
                     *         "readOnly": false,
                     *         "expiresAt": null
                     *       }
                     *     }
                     */
                    "application/json": components["schemas"]["ProductHeld"];
                };
            };
            400: components["responses"]["BadRequestRead"];
            401: components["responses"]["VisitorRequired"];
            /** @description No group by that name. */
            404: {
                headers: {
                    [name: string]: unknown;
                };
                content: {
                    /**
                     * @example {
                     *       "code": "not_found",
                     *       "message": "There is no group by that name: the groups are kpis, issues, tasks, lots and receipts.",
                     *       "correlationId": "c-649bfba4c4980405e9cde346"
                     *     }
                     */
                    "application/json": components["schemas"]["Error"];
                };
            };
            409: components["responses"]["ConflictRead"];
            410: components["responses"]["Gone"];
            429: components["responses"]["TooMany"];
            500: components["responses"]["ServerError"];
            503: components["responses"]["Unavailable"];
        };
    };
    getSupplierDeliveries: {
        parameters: {
            query?: {
                /** @description Which prepared day to read: friday (the default) or monday; on the public demo also base, the shared workspace. monday answers 404 not_found unless the install offers it; base on an install of your own answers 400 bad_request. */
                scenario?: components["parameters"]["ScenarioGet"];
            };
            header?: {
                /** @description An id of your own for this request: 8 to 64 letters, digits, dots, underscores or hyphens. The answer and the instance's log carry it; one is made when none is sent. */
                "X-Correlation-Id"?: components["parameters"]["CorrelationId"];
                /** @description The ETag of an earlier answer. While nothing has changed the call answers 304 with no body. */
                "If-None-Match"?: components["parameters"]["IfNoneMatch"];
            };
            path: {
                /**
                 * @description A supplier's id as its row of the list gives it, such as SUP-0001 (North Pole Confections).
                 * @example SUP-0001
                 */
                supplierId: string;
            };
            cookie?: never;
        };
        requestBody?: never;
        responses: {
            /** @description The supplier's record. The example is North Pole Confections (SUP-0001), cut to one of its three overdue shipments and two of its 304 deliveries. */
            200: {
                headers: {
                    ETag: components["headers"]["ETagBody"];
                    "X-Correlation-Id": components["headers"]["XCorrelationId"];
                    [name: string]: unknown;
                };
                content: {
                    /**
                     * @example {
                     *       "context": {
                     *         "workspaceId": "base",
                     *         "kind": "base",
                     *         "scenario": "friday",
                     *         "state": "active",
                     *         "generation": 1,
                     *         "revision": 0,
                     *         "planId": "pl-1-1",
                     *         "planRevision": 1,
                     *         "planningDate": "2026-12-11",
                     *         "rulesHash": "9f2c4a7e0b1d3c5f6a8e9d0c1b2a3f4e5d6c7b8a9f0e1d2c3b4a5f6e7d8c9b0a",
                     *         "snapshotId": "crunchco-2026-12-11",
                     *         "readOnly": false,
                     *         "expiresAt": null
                     *       },
                     *       "supplier": {
                     *         "rank": 1,
                     *         "supplierId": "SUP-0001",
                     *         "supplierName": "North Pole Confections",
                     *         "delivered": 304,
                     *         "lateCommitted": {
                     *           "numerator": 135,
                     *           "denominator": 304,
                     *           "tenths": 444
                     *         },
                     *         "lateRequested": {
                     *           "numerator": 17,
                     *           "denominator": 304,
                     *           "tenths": 56
                     *         },
                     *         "inTransit": 13,
                     *         "overdueShipments": 3
                     *       },
                     *       "overdue": [
                     *         {
                     *           "shipmentId": "43e9dae9-06d5-4746-b104-cbab2fdcd4ac",
                     *           "lines": [
                     *             {
                     *               "partId": "PART009",
                     *               "partName": "Hot Cocoa Mix (6 pk)",
                     *               "quantity": 260
                     *             },
                     *             {
                     *               "partId": "PART012",
                     *               "partName": "Mixed Holiday Nuts (16 oz)",
                     *               "quantity": 390
                     *             },
                     *             {
                     *               "partId": "PART015",
                     *               "partName": "Chocolate Covered Pretzels (8 oz)",
                     *               "quantity": 220
                     *             }
                     *           ],
                     *           "requested": "2026-12-05",
                     *           "committed": "2026-12-04",
                     *           "delivered": null,
                     *           "daysLateRequested": null,
                     *           "daysLateCommitted": null,
                     *           "daysOverdue": 7
                     *         }
                     *       ],
                     *       "deliveries": [
                     *         {
                     *           "shipmentId": "e94382bb-cdcb-46fe-ab63-e24b7e3311c1",
                     *           "lines": [
                     *             {
                     *               "partId": "PART004",
                     *               "partName": "Gingerbread Cookies (10 ct)",
                     *               "quantity": 200
                     *             }
                     *           ],
                     *           "requested": "2026-12-11",
                     *           "committed": "2026-12-05",
                     *           "delivered": "2026-12-11",
                     *           "daysLateRequested": 0,
                     *           "daysLateCommitted": 6,
                     *           "daysOverdue": null
                     *         },
                     *         {
                     *           "shipmentId": "b53def08-a1fd-45e7-80a7-554ea7dff0b3",
                     *           "lines": [
                     *             {
                     *               "partId": "PART007",
                     *               "partName": "Milk Chocolate Truffles (12 ct)",
                     *               "quantity": 440
                     *             }
                     *           ],
                     *           "requested": "2026-12-12",
                     *           "committed": "2026-12-04",
                     *           "delivered": "2026-12-10",
                     *           "daysLateRequested": 0,
                     *           "daysLateCommitted": 6,
                     *           "daysOverdue": null
                     *         }
                     *       ],
                     *       "deliveriesTotal": 304,
                     *       "rule": "same_day_on_time"
                     *     }
                     */
                    "application/json": components["schemas"]["SupplierDeliveries"];
                };
            };
            304: components["responses"]["NotModified"];
            400: components["responses"]["BadRequestRead"];
            401: components["responses"]["VisitorRequired"];
            404: components["responses"]["NotFound"];
            409: components["responses"]["ConflictRead"];
            410: components["responses"]["Gone"];
            429: components["responses"]["TooMany"];
            500: components["responses"]["ServerError"];
            503: components["responses"]["Unavailable"];
        };
    };
}
