/// First-start stage <code>workspace</code>: creates the base workspace and publishes its first plan, so the board
/// opens on the Friday figures. <method>Run</method> is the stage's body and <method>Verify</method> its verify rule;
/// the stage runner in <class>Contrast.Setup</class> calls both and writes the stage's row. <method>Ready</method> is
/// the readiness check <code>plan</code>.
/// <p>A detail is what a person reads on the stage's progress line in the container's output: one plain phrase, with
/// no class name, no product status text and no id they could not act on.</p>
Class Contrast.Stage.Workspace [ Abstract ]
{

/// The workspace this stage creates.
Parameter WORKSPACE = "base";

/// How long a first start waits for the workspace lock in all, in seconds. Another start that holds it is creating
/// the same workspace, which takes longer than one request's lock wait.
Parameter HOLDSECONDS = 120;

/// The rule settings the figures of <method>Expected</method> assume: the defaults of the settings table.
Parameter DEFAULTS = "planningDate:2026-12-11,shelfLifeDays:21,shelfLifeLastDay:too_soon,priorityRule:committed_placed_id,overdueBasis:past_committed,timeZone:America/New_York";

/// Stage <code>workspace</code>'s body. It looks for the base workspace only under the workspace lock: another start
/// that is creating it holds the lock until its transaction ends, so a row read without the lock could be one whose plan
/// is not written yet. When the base workspace exists it creates nothing and returns the done detail of its current
/// plan. Otherwise, still under the lock, a rule setting the plan cannot use stops it, and in one transaction: the reservation mirror's switch,
/// the base workspace with its first plan, and the check of the first start's figures when every rule setting is at
/// its default and the data is the supplied snapshot. On success <var>detail</var> is
/// the done detail of the published plan; on a failure it names what failed and one thing to do. <var>mode</var> is not used.
/// <var>cid</var> is the correlation id every row and log line of this run carries, "" when the run stopped before it
/// made one, so a caller can tell this run's rows from those any other process writes for the base workspace.
/// <p>The done detail is <method>Present</method>'s, for example <code>504 open orders: 173 ready, 139 short, 192 whose
/// stock expires too soon</code>.</p>
ClassMethod Run(mode As %String = "", Output detail As %String, Output cid As %String) As %Status
{
	Set detail = "", sc = $$$OK, locked = 0, level = $TLevel, cid = "", inside = 0, step = ""
	Try {
		// The scenario workspace monday is not part of this build: a start that lists it stops before anything is made.
		If ..MondayListed() {
			Set detail = ##class(Contrast.Setup).BadSetting("CONTRAST_SCENARIOS", ##class(Contrast.Setup).Setting("CONTRAST_SCENARIOS"), "lists monday, which this build does not hold", "friday")
			Set sc = ..Refuse(detail)
			Quit
		}
		Set cid = ##class(Contrast.API.Errors).NewCid()
		Set locked = ..Hold()
		If 'locked {
			Set detail = "another start held the base workspace for "_..#HOLDSECONDS_" s, so it was not made: "_..Again()
			Set sc = ..Refuse(detail)
			Quit
		}
		// Under the lock a row is committed with its plan. Two first starts at once: the one that waited finds the
		// workspace the other made.
		If ##class(Contrast.Data.Workspace).KeyIdxExists(..#WORKSPACE) {
			Set sc = ..Present(.detail)
			Quit
		}
		// A rule setting the plan cannot use stops the stage before anything is made, naming the setting and its value.
		Set detail = ..BadRule()
		If detail '= "" {
			Set sc = ..Refuse(detail)
			Quit
		}
		Set settings = ..Settings()
		TStart
		Set inside = 1, step = "mirror"
		// The switch is written first, so no hand-off of the creation is queued against reservations we did not make.
		Set sc = ..Mirror()
		If $$$ISOK(sc) Set sc = ##class(Contrast.Workspace).Create(..#WORKSPACE, "base", "friday", settings, "", cid, "system", .planId, .step)
		If $$$ISOK(sc) Set step = "figures", sc = ..CheckFigures(planId, settings, .detail)
		If $$$ISERR(sc) Quit
		TCommit
		Set inside = 0, step = ""
		Set sc = ..Present(.detail)
	} Catch ex {
		Set sc = ex.AsStatus()
	}
	// The event log is a journaled table, so a rollback removes every line written inside the transaction: the lines
	// that explain a failure of the creation are written after it.
	While $TLevel > level { TRollback 1 }
	If locked Do ##class(Contrast.Workspace).Unlock(..#WORKSPACE)
	If $$$ISERR(sc) {
		If detail = "" {
			Set detail = ..Why(sc, step, cid)
		} ElseIf inside {
			Do ##class(Contrast.Log).Write("warn", "stage_workspace_refused", detail, cid, ..#WORKSPACE)
		}
	}
	Quit sc
}

/// Stage <code>workspace</code>'s verify rule, right after <method>Run</method> and at every later start: the base
/// workspace exists, its current plan exists and is of its current generation, and that plan was made by the version
/// of the engine module running now. It checks no figure. On a pass <var>detail</var> is
/// <code>base workspace present</code>; a later start's <code>skipped</code> line reads "already done, checked".
ClassMethod Verify(Output detail As %String) As %Status
{
	Set detail = ""
	Try {
		Set row = ##class(Contrast.Data.Workspace).KeyIdxOpen(..#WORKSPACE)
		If '$IsObject(row) {
			Set detail = "the base workspace is missing: "_..Again()
			Quit
		}
		Set plan = ..PlanRun(row.currentPlanId)
		If '$IsObject(plan) {
			Set detail = "the base workspace has no plan: "_##class(Contrast.Setup).FromClean()
			Quit
		}
		Set running = ##class(Contrast.Engine).Module().version()
		If plan.generation '= row.generation {
			Set detail = "the base workspace's plan is of generation "_plan.generation_", but the workspace is at "_row.generation_": "_##class(Contrast.Setup).FromClean()
		} ElseIf plan.engineVersion '= running {
			Set detail = "the base workspace's plan was made by allocation engine "_plan.engineVersion_", and this build runs "_running_": "_##class(Contrast.Setup).FromClean()
		} Else {
			Set detail = "base workspace present"
		}
	} Catch ex {
		Do ..Unexpected(ex.AsStatus())
		Set detail = ##class(Contrast.Setup).ReadWhy("the base workspace could not be checked")
	}
	If detail = "base workspace present" Quit $$$OK
	Quit $$$ERROR($$$GeneralError, detail)
}

/// Readiness check <code>plan</code>: the base workspace's current plan exists, is of its generation, was made by the
/// recorded engine version and matches the workspace's rule settings, and the open orders of the product's tables can
/// be counted by one SQL statement. <var>figures</var> holds <code>openOrders</code>, that count, whenever it could be
/// made, and <code>planOpenOrders</code>, the plan's own count, whenever the plan exists as well.
/// <p>A count that differs from the plan's is drift, not a failure: the orders moved in the product after the plan
/// was made (an order shipped, closed or added there), the plan still stands and the board keeps answering with it.
/// The check passes, both figures show the difference, and the detail says what changed and that
/// <code>POST /plan/refresh</code> plans the orders again.</p>
/// <p>A failing <var>detail</var> names what is wrong and the one thing to do, in the words of the stage's verify
/// where the two check the same part; a pass reads <code>Base plan &lt;id&gt; is current.</code>, and on drift
/// <code>Base plan &lt;id&gt; stands, but</code> the open orders have changed, with the two counts and the refresh. It never throws.</p>
ClassMethod Ready(Output detail As %String, Output figures As %DynamicObject) As %Boolean
{
	Set detail = "", figures = {}, ok = 0
	Try {
		Set row = ##class(Contrast.Data.Workspace).KeyIdxOpen(..#WORKSPACE)
		If '$IsObject(row) {
			Set detail = "the base workspace is missing: "_..Again()
			Quit
		}
		Set id = row.currentPlanId, counted = ..OpenOrders()
		If counted '= "" Do figures.%Set("openOrders", counted, "number")
		Set plan = ..PlanRun(id)
		If $IsObject(plan) && (counted '= "") Do figures.%Set("planOpenOrders", plan.openOrders, "number")
		Set recorded = $Get(^Contrast.Config("engineVersion"))
		If '$IsObject(plan) {
			Set detail = "the base workspace's plan "_id_" is missing: "_##class(Contrast.Setup).FromClean()
		} ElseIf plan.generation '= row.generation {
			Set detail = "the base workspace's plan "_id_" is of generation "_plan.generation_", but the workspace is at "_row.generation_": "_##class(Contrast.Setup).FromClean()
		} ElseIf plan.engineVersion '= recorded {
			Set detail = "the base workspace's plan "_id_" was made by allocation engine "_plan.engineVersion_", and the install recorded "_recorded_": "_##class(Contrast.Setup).FromClean()
		} ElseIf plan.rulesHash '= ##class(Contrast.Engine).RulesHash(..RowSettings(row)) {
			Set detail = "the base workspace's plan "_id_" was made with other rule settings than the workspace holds: "_##class(Contrast.Setup).FromClean()
		} ElseIf counted = "" {
			Set detail = ##class(Contrast.Setup).ReadWhy("the open orders in the product's tables could not be counted")
		} ElseIf plan.openOrders '= counted {
			// Drift: the plan stands and answers, so the check passes and says what changed and the one thing to do.
			Set detail = "Base plan "_id_" stands, but the open orders have changed since it was calculated ("_counted_" now, "_plan.openOrders_" in the plan): POST /plan/refresh, or ""Calculate the plan again"" on the page, plans them again.", ok = 1
		} Else {
			Set detail = "Base plan "_id_" is current.", ok = 1
		}
	} Catch ex {
		Do ..Unexpected(ex.AsStatus())
		Set detail = ##class(Contrast.Setup).ReadWhy("the base workspace's plan could not be checked"), ok = 0
	}
	// A readiness detail is one sentence with its full stop.
	If 'ok Set detail = detail_"."
	Quit ok
}

/// The open orders, counted by one SQL statement over the product's tables: an order with the status
/// <code>Open</code> or <code>PartialShip</code> (exactly) and at least one line whose quantity is above the sum of
/// the quantities of the shipment lines that name it, whatever the shipment's status. "" when the count fails.
ClassMethod OpenOrders() As %String
{
	Set sql = "SELECT COUNT(DISTINCT o.uid) AS n FROM SC_Data.SalesOrder o JOIN SC_Data.SalesOrderLine l ON l.salesOrderId = o.uid"
	Set sql = sql_" LEFT JOIN (SELECT salesOrderLineId, SUM(quantityShipped) AS shipped FROM SC_Data.SalesShipmentLine GROUP BY salesOrderLineId) s ON s.salesOrderLineId = l.uid"
	Set sql = sql_" WHERE %EXACT(o.orderStatus) IN ('Open', 'PartialShip') AND l.quantity > COALESCE(s.shipped, 0)"
	Set rs = ##class(%SQL.Statement).%ExecDirect(, sql)
	If rs.%SQLCODE < 0 {
		Do ..Unexpected($$$ERROR($$$SQLError, rs.%SQLCODE, rs.%Message))
		Quit ""
	}
	Quit $Select(rs.%Next(): +rs.%Get("n"), 1: "")
}

/// The first start's figures with every rule setting at its default (the figures of the supplied snapshot), in the
/// order they are checked: each entry is the figure's name as a person reads it and its value.
ClassMethod Expected() As %DynamicArray
{
	Quit [
		["open orders", 504], ["remaining baskets", 916], ["ready orders", 173], ["ready baskets", 231],
		["not ready orders", 331], ["not ready baskets", 685],
		["units on hand", 122783], ["units expired", 5091], ["units inside the window", 64569], ["units eligible", 53123],
		["window boundary", "2027-01-01"],
		["orders past their committed date", 82],
		["deliveries on time against requested", 1381], ["deliveries on time against committed", 994],
		["deliveries counted", 1667],
		["parts short", "PART001"], ["orders blocked by PART001", 249],
		["blockers taken by earlier orders of another part", 0], ["blockers of another cause", 0],
		["orders due now", 97], ["ready orders due now", 94],
		["the start-here order's position", 93], ["the start-here order's state", "short"],
		["the start-here order's committed date", "2026-12-11"],
		["engine version", "1.0.0"], ["recorded engine version", "1.0.0"], ["workspaces", 1]
	]
}

/// The same figures as <method>Expected</method>, read from the published plan <var>planId</var> of the base
/// workspace and the rows written with it, never worked out again: by name.
ClassMethod Measured(planId As %String) As %DynamicObject
{
	Set got = {}, ws = ..#WORKSPACE
	Set plan = ..PlanRun(planId)
	If '$IsObject(plan) Quit got
	Do got.%Set("open orders", plan.openOrders)
	Do got.%Set("remaining baskets", plan.remainingBaskets)
	Do got.%Set("ready orders", plan.readyOrders)
	Do got.%Set("ready baskets", plan.readyBaskets)
	Do got.%Set("not ready orders", plan.openOrders - plan.readyOrders)
	Do got.%Set("not ready baskets", plan.remainingBaskets - plan.readyBaskets)
	Do got.%Set("engine version", plan.engineVersion)
	Do got.%Set("recorded engine version", $Get(^Contrast.Config("engineVersion")))
	Set summary = {}.%FromJSON(plan.summary), stock = summary.stock
	If $IsObject(stock) {
		Do got.%Set("units on hand", stock.onHand)
		Do got.%Set("units expired", stock.expired)
		Do got.%Set("units inside the window", stock.insideWindow)
		Do got.%Set("units eligible", stock.eligible)
		Do got.%Set("window boundary", stock.boundaryDate)
	}
	Set short = "", iter = $Select($IsObject(summary.partsShort): summary.partsShort.%GetIterator(), 1: "")
	While $IsObject(iter) && iter.%GetNext(, .part) { Set short = short_$Select(short = "": "", 1: ",")_part }
	Do got.%Set("parts short", short)

	Set rs = ##class(%SQL.Statement).%ExecDirect(, "SELECT figureId, numerator, secondNumerator, denominator, value FROM Contrast_Data.BoardFigure WHERE workspaceId = ? AND planId = ?", ws, planId)
	While rs.%Next() {
		If rs.%Get("figureId") = "supplier_on_time" {
			Do got.%Set("deliveries on time against requested", rs.%Get("numerator"))
			Do got.%Set("deliveries on time against committed", rs.%Get("secondNumerator"))
			Do got.%Set("deliveries counted", rs.%Get("denominator"))
		} ElseIf rs.%Get("figureId") = "orders_past_committed" {
			Do got.%Set("orders past their committed date", rs.%Get("value"))
		}
	}
	Set rs = ##class(%SQL.Statement).%ExecDirect(, "SELECT SUM(CASE WHEN blockers [ '""partId"":""PART001""' THEN 1 ELSE 0 END) AS blocked, SUM(CASE WHEN dueGroup IN ('overdue', 'today') THEN 1 ELSE 0 END) AS due, SUM(CASE WHEN dueGroup IN ('overdue', 'today') AND state = 'ready' THEN 1 ELSE 0 END) AS dueReady FROM Contrast_Data.PlanLine WHERE workspaceId = ? AND planId = ?", ws, planId)
	If rs.%Next() {
		Do got.%Set("orders blocked by PART001", +rs.%Get("blocked"))
		Do got.%Set("orders due now", +rs.%Get("due"))
		Do got.%Set("ready orders due now", +rs.%Get("dueReady"))
	}
	// Every blocker is taken by earlier orders of PART001 or is one of shelf life.
	Set other = 0, notPart = 0
	Set rs = ##class(%SQL.Statement).%ExecDirect(, "SELECT blockers FROM Contrast_Data.PlanLine WHERE workspaceId = ? AND planId = ? AND blockers IS NOT NULL", ws, planId)
	While rs.%Next() {
		Set iter = {}.%FromJSON(rs.%Get("blockers")).%GetIterator()
		While iter.%GetNext(, .blocker) {
			If blocker.cause = "taken_by_earlier_orders" {
				If blocker.partId '= "PART001" Set notPart = notPart + 1
			} ElseIf blocker.cause '= "shelf_life" {
				Set other = other + 1
			}
		}
	}
	Do got.%Set("blockers taken by earlier orders of another part", notPart)
	Do got.%Set("blockers of another cause", other)
	Set rs = ##class(%SQL.Statement).%ExecDirect(, "SELECT position, state, committedShipDate FROM Contrast_Data.PlanLine WHERE workspaceId = ? AND planId = ? AND orderId %STARTSWITH 'ee05a91c-'", ws, planId)
	If rs.%Next() {
		Do got.%Set("the start-here order's position", rs.%Get("position"))
		Do got.%Set("the start-here order's state", rs.%Get("state"))
		Do got.%Set("the start-here order's committed date", $ZDate(rs.%Get("committedShipDate"), 3))
	}
	Set rs = ##class(%SQL.Statement).%ExecDirect(, "SELECT COUNT(*) AS n FROM Contrast_Data.Workspace")
	If rs.%Next() Do got.%Set("workspaces", +rs.%Get("n"))
	Quit got
}

/// The check of the first start's figures, on plan <var>planId</var> just published. It runs only when every rule
/// setting is at its default and stage <code>data</code>'s report says the data is the supplied snapshot, since other
/// settings or other data give other figures. The first figure that differs fails the stage, naming it. It writes no
/// log line: it runs inside the creation's transaction, and <method>Run</method> writes the line after the rollback.
ClassMethod CheckFigures(planId As %String, settings As %DynamicObject, Output detail As %String) As %Status
{
	Set detail = ""
	If '..AtDefaults(settings) || '..Snapshot() Quit $$$OK
	Set got = ..Measured(planId), iter = ..Expected().%GetIterator()
	While iter.%GetNext(, .pair) {
		Set name = pair.%Get(0), want = pair.%Get(1)
		Set value = $Select(got.%IsDefined(name): got.%Get(name), 1: "missing")
		If value '= want {
			Set detail = "the first plan has "_name_" "_value_", not "_want_", from the supplied files at the default settings: put python/contrast_engine back as the repository has it"_$Select($Get(^Contrast.Config("route")) = "docker": ", then run docker compose build", 1: "")
			Quit
		}
	}
	If detail = "" Quit $$$OK
	Quit $$$ERROR($$$GeneralError, detail)
}

/// Whether the rule settings <var>settings</var> are the defaults of <parameter>DEFAULTS</parameter>.
ClassMethod AtDefaults(settings As %DynamicObject) As %Boolean
{
	Set same = 1
	For i = 1:1:$Length(..#DEFAULTS, ",") {
		Set pair = $Piece(..#DEFAULTS, ",", i)
		If settings.%Get($Piece(pair, ":", 1)) '= $Piece(pair, ":", 2, *) Set same = 0
	}
	Quit same
}

/// Whether stage <code>data</code>'s stored report says the data matches the supplied snapshot.
ClassMethod Snapshot() As %Boolean
{
	If $$$ISERR(##class(Contrast.Stage.Data).Report(.report)) || '$IsObject(report) Quit 0
	Quit (report.%GetTypeOf("snapshotMatch") = "boolean") && report.snapshotMatch
}

/// The sentence for the first of the rule settings in force that the base workspace cannot take, or "" when
/// every one can: the planning date a calendar date written <code>YYYY-MM-DD</code>, the shelf life a whole number of
/// days from 0 to 365 written in digits, its last day, the priority rule and the overdue basis one of their two words, and the time
/// zone a name the time zone database holds, such as <code>America/New_York</code>. The value is checked as it is
/// written, so <code>14 days</code> is refused rather than read as 14.
ClassMethod BadRule() As %String
{
	Set name = "CONTRAST_PLANNING_DATE", value = ##class(Contrast.Setup).Setting(name)
	Set date = $Select(value ? 4N1"-"2N1"-"2N: $ZDateH(value, 3, , , , , , , ""), 1: "")
	If (date = "") || ($ZDate(date, 3) '= value) Quit ##class(Contrast.Setup).BadSetting(name, value, "is not a date written YYYY-MM-DD", "a date such as 2026-12-11")
	Set name = "CONTRAST_SHELF_LIFE_DAYS", value = ##class(Contrast.Setup).Setting(name)
	If '(value ? 1.3N) || (+value > 365) Quit ##class(Contrast.Setup).BadSetting(name, value, "is not a whole number of days from 0 to 365", "a number such as 21")
	Set name = "CONTRAST_SHELF_LIFE_LAST_DAY", value = ##class(Contrast.Setup).Setting(name)
	If (value '= "counts") && (value '= "too_soon") Quit ##class(Contrast.Setup).BadSetting(name, value, "is not a reading of the shelf life's last day", "counts or too_soon")
	Set name = "CONTRAST_PRIORITY_RULE", value = ##class(Contrast.Setup).Setting(name)
	If (value '= "committed_placed_id") && (value '= "requested_placed_id") Quit ##class(Contrast.Setup).BadSetting(name, value, "is not a priority rule", "committed_placed_id or requested_placed_id")
	Set name = "CONTRAST_OVERDUE_BASIS", value = ##class(Contrast.Setup).Setting(name)
	If (value '= "past_committed") && (value '= "past_eta") Quit ##class(Contrast.Setup).BadSetting(name, value, "is not an overdue basis", "past_committed or past_eta")
	Set name = "CONTRAST_TIME_ZONE", value = ##class(Contrast.Setup).Setting(name)
	If ($Length(value) > 64) || '..KnownZone(value) Quit ##class(Contrast.Setup).BadSetting(name, value, "is not a time zone name", "a name such as America/New_York or Europe/London")
	Quit ""
}

/// 1 when <var>zone</var> is a name the time zone database holds, as the plan and the page read it.
ClassMethod KnownZone(zone As %String) As %Boolean [ Language = python ]
{
    import zoneinfo
    try:
        zoneinfo.ZoneInfo(str(zone))
        return 1
    except Exception:
        return 0
}

/// The rule settings and <code>aiPreference</code> of a new workspace (the base one or a visitor's) and of one reset,
/// from the settings in force:
/// <code>aiPreference</code> is <code>live</code> in demo mode as on a local install, so the host decides whether a
/// model is asked: a provider, a priced model and a key switch it on, up to the day's budget, and
/// <code>CONTRAST_AI_MODE=rules</code> switches it off. The shelf life's last
/// day is given as <method>LastDay</method> reads it, the reading a workspace row holds, so a reset or a visitor's
/// workspace made after a start with any other value hashes the rules as its plan does; check <code>mode</code>
/// fails on such a value.
ClassMethod Settings() As %DynamicObject
{
	Set settings = {}
	Do settings.%Set("planningDate", ##class(Contrast.Setup).Setting("CONTRAST_PLANNING_DATE"))
	Do settings.%Set("shelfLifeDays", +##class(Contrast.Setup).Setting("CONTRAST_SHELF_LIFE_DAYS"), "number")
	Do settings.%Set("shelfLifeLastDay", ..LastDay(##class(Contrast.Setup).Setting("CONTRAST_SHELF_LIFE_LAST_DAY")))
	Do settings.%Set("priorityRule", ##class(Contrast.Setup).Setting("CONTRAST_PRIORITY_RULE"))
	Do settings.%Set("overdueBasis", ##class(Contrast.Setup).Setting("CONTRAST_OVERDUE_BASIS"))
	Do settings.%Set("timeZone", ##class(Contrast.Setup).Setting("CONTRAST_TIME_ZONE"))
	Do settings.%Set("aiPreference", "live")
	Quit settings
}

/// The rule settings stored on a workspace row, in the form the rules digest takes them. A row with no reading of the
/// shelf life's last day, made before that setting existed, reads as <code>counts</code>.
ClassMethod RowSettings(row As Contrast.Data.Workspace) As %DynamicObject
{
	Set settings = {"planningDate": ($ZDate(row.planningDate, 3)), "priorityRule": (row.priorityRule), "overdueBasis": (row.overdueBasis), "timeZone": (row.timeZone)}
	Do settings.%Set("shelfLifeDays", +row.shelfLifeDays, "number")
	Do settings.%Set("shelfLifeLastDay", ..LastDay(row.shelfLifeLastDay))
	Quit settings
}

/// The reading of the shelf life's last day a workspace row holds: <code>too_soon</code>, or <code>counts</code> for
/// any other value, an empty one included.
ClassMethod LastDay(value As %String) As %String
{
	Quit $Select(value = "too_soon": "too_soon", 1: "counts")
}

/// The reservation mirror's switch for this installation, decided once, at the base workspace's creation, by our own
/// query of the product's lots: when any lot already holds a reserved quantity other than null or 0, the mirror is
/// off, so nothing of ours ever writes over reservations we did not make. Written inside the caller's transaction.
ClassMethod Mirror() As %Status
{
	Set rs = ##class(%SQL.Statement).%ExecDirect(, "SELECT COUNT(*) AS n FROM SC_Data.ProductInventory WHERE quantityReserved IS NOT NULL AND quantityReserved <> 0 AND "_##class(Contrast.Handoff.ReceiptMirror).NotOurs())
	If rs.%SQLCODE < 0 Quit $$$ERROR($$$SQLError, rs.%SQLCODE, rs.%Message)
	Set reserved = $Select(rs.%Next(): +rs.%Get("n"), 1: 0)
	Set ^Contrast.Config("reservationMirrorOff") = (reserved > 0)
	Quit $$$OK
}

/// The done detail of the base workspace's current plan, in the words and with the split of the page's Orders line:
/// <code>&lt;n&gt; open orders: &lt;r&gt; ready, &lt;s&gt; short, &lt;l&gt; whose stock expires too soon</code>, with
/// <code>, &lt;d&gt; released</code> after it when any order of the plan is released.
ClassMethod Present(Output detail As %String) As %Status
{
	Set detail = ""
	Set row = ##class(Contrast.Data.Workspace).KeyIdxOpen(..#WORKSPACE)
	Set plan = $Select($IsObject(row): ..PlanRun(row.currentPlanId), 1: "")
	If '$IsObject(plan) {
		Set detail = "the base workspace has no plan: "_##class(Contrast.Setup).FromClean()
		Quit ..Refuse(detail)
	}
	Set detail = ..OrdersLine(row.currentPlanId)
	Quit $$$OK
}

/// The plan's orders by state, counted from its plan lines as the board's answer counts them for the page's Orders
/// line (the summary's <code>openOrders</code> and <code>byState.&lt;state&gt;.orders</code>), in that line's words.
ClassMethod OrdersLine(planId As %String) As %String
{
	For state = "ready", "short", "no_lasting_stock", "released" { Set n(state) = 0 }
	Set rs = ##class(%SQL.Statement).%ExecDirect(, "SELECT state, COUNT(*) AS orders FROM Contrast_Data.PlanLine WHERE workspaceId = ? AND planId = ? GROUP BY state", ..#WORKSPACE, planId)
	If rs.%SQLCODE < 0 $$$ThrowStatus($$$ERROR($$$SQLError, rs.%SQLCODE, rs.%Message))
	Set open = 0
	While rs.%Next() {
		Set n(rs.%Get("state")) = +rs.%Get("orders"), open = open + rs.%Get("orders")
	}
	Set line = open_" open orders: "_n("ready")_" ready, "_n("short")_" short, "_n("no_lasting_stock")_" whose stock expires too soon"
	Quit line_$Select(n("released"): ", "_n("released")_" released", 1: "")
}

/// The plan run <var>planId</var> of the base workspace as an object of its columns, or "" when there is none.
ClassMethod PlanRun(planId As %String) As %DynamicObject
{
	If planId = "" Quit ""
	Set rs = ##class(%SQL.Statement).%ExecDirect(, "SELECT generation, planRevision, rulesHash, engineVersion, openOrders, readyOrders, remainingBaskets, readyBaskets, summary FROM Contrast_Data.PlanRun WHERE workspaceId = ? AND id = ?", ..#WORKSPACE, planId)
	If rs.%SQLCODE < 0 $$$ThrowStatus($$$ERROR($$$SQLError, rs.%SQLCODE, rs.%Message))
	If 'rs.%Next() Quit ""
	Set plan = {}
	For column = "generation", "planRevision", "openOrders", "readyOrders", "remainingBaskets", "readyBaskets" {
		Do plan.%Set(column, +rs.%Get(column), "number")
	}
	For column = "rulesHash", "engineVersion", "summary" {
		Do plan.%Set(column, rs.%Get(column))
	}
	Quit plan
}

/// Takes the base workspace's lock, trying again for up to <parameter>HOLDSECONDS</parameter> in all. 1 when granted.
ClassMethod Hold() As %Boolean
{
	Set until = ..Seconds() + ..#HOLDSECONDS, granted = 0
	For {
		If ##class(Contrast.Workspace).Lock(..#WORKSPACE, .generation, .revision) {
			Set granted = 1
			Quit
		}
		If ..Seconds() >= until Quit
		// A lock wait of 0 would otherwise spin.
		Hang 1
	}
	Quit granted
}

/// Whether the settings in force ask for the scenario workspace <code>monday</code>: local mode with
/// <code>CONTRAST_SCENARIOS</code> listing it.
ClassMethod MondayListed() As %Boolean
{
	If ##class(Contrast.Setup).Setting("CONTRAST_DEMO") = "1" Quit 0
	Quit ("," _ $Translate(##class(Contrast.Setup).Setting("CONTRAST_SCENARIOS"), " ") _ ",") [ ",monday,"
}

/// The detail of a failed creation, from its status and the <var>step</var> under way: for data the engine refused,
/// how many rules it breaks and the first, with one error line of our log holding the first five; otherwise the
/// operation that failed, with the error's text in one error line of our log. Called after the rollback, so the lines
/// stay.
ClassMethod Why(sc As %Status, step As %String = "", cid As %String = "") As %String
{
	Set code = "server_error", details = ""
	Try {
		Set code = ##class(Contrast.Engine).ErrorCode(sc, .details)
	} Catch {
	}
	If (code = "data_error") && $IsObject(details) && $IsObject(details.errors) && details.errors.%Size() {
		Set n = details.errors.%Size(), first = details.errors.%Get(0), five = ""
		For i = 0:1:$Select(n > 5: 4, 1: n - 1) {
			Set e = details.errors.%Get(i)
			Set five = five_$Select(i: "; ", 1: "")_e.code_" in "_e.table_" "_e.id_$Select(e.field '= "": " field "_e.field, 1: "")
		}
		Do ##class(Contrast.Log).Write("error", "stage_workspace_data_error", "the data breaks "_n_" rule"_$Select(n = 1: "", 1: "s")_"; the first "_$Select(n > 5: 5, 1: n)_": "_five, cid, ..#WORKSPACE)
		Quit "the base workspace was not made: the product's data breaks "_n_" rule"_$Select(n = 1: "", 1: "s")_", first "_first.code_" in "_first.table_" "_first.id_": put those records right; the first five are in "_##class(Contrast.Log).WhereToLook()
	}
	Do ..Unexpected(sc, cid)
	Set what = $Case(step, "mirror": "the product's reservations could not be checked", "row": "the base workspace could not be saved", "audit": "the base workspace could not be recorded", "plan": "the base plan could not be made", "publication": "the base plan could not be published", "figures": "the base plan's figures could not be checked", : "the base workspace could not be made")
	Quit ##class(Contrast.Setup).ReadWhy(what)
}

/// What makes the stage run again, in the words of the install route in use: on the Docker route a new start, on
/// the IPM route the install.
ClassMethod Again() As %String
{
	If $Get(^Contrast.Config("route")) = "docker" Quit "start Contrast again, and the stage makes it again"
	Quit "run the install again, which makes it again"
}

/// A refusal: one warning line in our log, and the error status that carries <var>detail</var>.
ClassMethod Refuse(detail As %String) As %Status [ Private ]
{
	Do ##class(Contrast.Log).Write("warn", "stage_workspace_refused", detail)
	Quit $$$ERROR($$$GeneralError, detail)
}

/// An error nobody composed a sentence for: its own text goes to one error line of our log, never to a detail.
ClassMethod Unexpected(sc As %Status, cid As %String = "") [ Private ]
{
	Do ##class(Contrast.Log).Write("error", "stage_workspace_error", $Extract($System.Status.GetErrorText(sc), 1, 500), cid, ..#WORKSPACE)
}

/// The seconds since 31 Dec 1840, UTC, so a wait goes on across midnight.
ClassMethod Seconds() As %Integer [ Private ]
{
	Set now = $ZTimeStamp
	Quit ($Piece(now, ",", 1) * 86400) + $Piece(now, ",", 2)
}

}
