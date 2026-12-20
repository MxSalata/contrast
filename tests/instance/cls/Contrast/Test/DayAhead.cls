/// Instance tests of <code>GET /days/next</code>, the next working day previewed: the planning date and the next
/// working day side by side with nothing received in between, worked out when asked and never kept. On the untouched
/// base workspace every figure is held to the reference's Friday and Monday (<code>extras.json</code>, copied into the
/// instance); on a workspace that released the orders due now, to the board and to the engine's own plan of the same
/// data on the next working day. Each test checks that asking changes nothing.
Class Contrast.Test.DayAhead Extends %UnitTest.TestCase
{

/// The workspace the tests read.
Parameter WS = "base";

/// The ingredient that stops the orders ready on Friday and short on Monday in the supplied data, with its name.
Parameter PART = "PART004:Gingerbread Cookies (10 ct)";

/// On the untouched base workspace the answer is the reference's: today the orders due on Friday, the next working day
/// Monday 14 December with its orders due, and the eleven orders ready on Friday and short on Monday, all stopped by
/// gingerbread cookies, in queue order. Today's figures are the board's. Asking twice gives the same answer and
/// writes nothing: the workspace's rows, its plan, its board figures and its record of events stay as they were, and
/// the board keeps its day.
Method TestUntouchedWorkspaceGivesTheReference()
{
	Set extras = ##class(Contrast.Test.Loop).Extras()
	If '$$$AssertTrue($IsObject(extras), "the reference's figures are copied into the instance") Quit
	If '$$$AssertEquals(..LastDay(), "too_soon", "the instance runs the reading the reference was worked out under (a precondition)") Quit
	If '..Get("/board", .board) Quit
	Set before = ..Rows(), boardBefore = board.context.%ToJSON()_board.summary.%ToJSON()
	Set started = $ZHorolog
	If '..Get("/days/next", .ahead) Quit
	Set ms = ($ZHorolog - started) * 1000 \ 1
	Do $$$LogMessage("GET /days/next answered in "_ms_" ms")
	Do $$$AssertTrue(ms < 5000, "the answer comes in under 5 seconds ("_ms_" ms)")
	If '..Get("/days/next", .again) Quit
	Do $$$AssertEquals(..Rows(), before, "the workspace's rows are as they were")
	If ..Get("/board", .board) Do $$$AssertEquals(board.context.%ToJSON()_board.summary.%ToJSON(), boardBefore, "GET /board answers the same context and summary")
	Do $$$AssertEquals(again.%ToJSON(), ahead.%ToJSON(), "asked twice, the same answer")
	Do $$$AssertEquals(ahead.%GetTypeOf("recorded")_" "_ahead.recorded, "boolean 0", "recorded is false")
	Do $$$AssertEquals(ahead.context.planId, board.context.planId, "the answer names the plan in force")

	// Today: the board's own counts, and the reference's Friday.
	Set now = board.summary.dueNow
	Do $$$AssertEquals(ahead.today.date, board.context.planningDate, "today is the planning date")
	Do $$$AssertEquals(..Day(ahead.today), now.orders_" "_now.ready.orders_" "_now.short.orders, "today's orders due, ready and short are the board's")
	Do $$$AssertEquals(..Day(ahead.today), ..Reference(extras.fridayStatesByDueGroup), "today's figures are the reference's Friday")
	Do $$$AssertEquals(ahead.today.date, extras.meta.planningDate, "the planning date is the reference's Friday")

	// The next working day: Monday, as the reference worked it out with nothing received.
	Set monday = extras.mondayNothingReceived
	Do $$$AssertEquals(ahead.next.date, extras.meta.mondayPlanningDate, "the next working day after Friday 11 December is Monday 14 December")
	Do $$$AssertEquals(..Day(ahead.next), ..Reference(monday.statesByDueGroup), "Monday's orders due, ready and short are the reference's")
	Do $$$AssertEquals(ahead.next.released_" "_ahead.today.released, "0 0", "nothing is released on either day")

	// The orders that are ready on Friday and short on Monday.
	Set want = "", iter = monday.againstFriday.orders.%GetIterator()
	While iter.%GetNext(, .order) {
		If (order.from = "ready") && (order.to = "short") Set ids(order.position) = order.orderId
	}
	Set position = ""
	For {
		Set position = $Order(ids(position), 1, id) Quit:position=""
		Set want = want_$Select(want = "": "", 1: ",")_id
	}
	Set got = "", iter = ahead.becomeShort.orderIds.%GetIterator()
	While iter.%GetNext(, .id) { Set got = got_$Select(got = "": "", 1: ",")_id }
	Do $$$AssertEquals(ahead.becomeShort.orders, monday.againstFriday.ordersChanged, "the orders ready on Friday and short on Monday, counted as the reference counts them")
	Do $$$AssertEquals(ahead.becomeShort.orders, 11, "eleven orders")
	Do $$$AssertEquals(got, want, "the same orders as the reference, in queue order")
	If $$$AssertEquals(ahead.becomeShort.parts.%Size(), 1, "one ingredient stops them") {
		Set part = ahead.becomeShort.parts.%Get(0)
		Do $$$AssertEquals(part.partId_":"_part.partName, ..#PART, "gingerbread cookies, by id and name")
		Do $$$AssertEquals(part.orders, 11, "it stops all eleven")
	}
}

/// On a workspace that released the orders due now, as the guide's sixth step does: today counts them released, as
/// the board does, and the next working day is what the engine plans for that day from the same data, releases
/// included, so the released orders stay released on it. Asking writes nothing.
Method TestReleasedWorkspaceGivesTheEnginesNextDay()
{
	Set status = ##class(Contrast.Test.Calendar).Post("/releases/preview", {"selection": "due_now"}, 0, .preview)
	If '$$$AssertEquals(status, 200, "the release preview answers 200") Quit
	Set status = ##class(Contrast.Test.Calendar).Post("/releases", {"previewToken": (preview.previewToken)}, 1, .release)
	If '$$$AssertEquals(status, 201, "the release answers 201") Quit
	// A release goes on writing after it answers (its packing task in the product, and their events): the rows are
	// read once they have stopped changing, so whatever changes after that is the look's.
	Set before = ..Settled()
	If '$$$AssertTrue(before '= "", "the workspace's rows stop changing after the release") Quit
	If '..Get("/board", .board) Quit
	If '..Get("/days/next", .ahead) Quit
	Set after = ..Rows()
	If '$$$AssertEquals(after, before, "the workspace's rows are as they were") Do $$$LogMessage("before: "_before_"; after: "_after)
	Do $$$AssertEquals(ahead.context.planId, board.context.planId, "the answer names the plan made by the release")
	Set now = board.summary.dueNow
	Do $$$AssertEquals(..Day(ahead.today), now.orders_" "_now.ready.orders_" "_now.short.orders, "today's orders due, ready and short are the board's")
	Do $$$AssertEquals(ahead.today.released, now.released.orders, "today's released orders are the board's")
	Do $$$AssertEquals(ahead.today.released, preview.totals.orders, "today counts every order the release holds")
	Do $$$AssertTrue(ahead.today.released > 0, "the release held orders ("_ahead.today.released_")")

	// The engine's own plan of the same data on the next working day.
	Set row = ##class(Contrast.Data.Workspace).KeyIdxOpen(..#WS)
	Set document = ##class(%DynamicObject).%FromJSON(##class(Contrast.Engine).BuildInput(row.id, row.generation, "full"))
	Do $$$AssertEquals(document.releases.%Size(), 1, "the input holds the release")
	Do document.settings.%Set("planningDate", ahead.next.date)
	Set sc = ##class(Contrast.Engine).Unwrap(##class(Contrast.Engine).Call("plan_json", document.%ToJSON()), .plan)
	If '$$$AssertStatusOK(sc, "the engine plans the next working day") Quit
	Set due = 0, ready = 0, short = 0, released = 0
	Set groups = plan.summary.byDueGroup.%GetIterator()
	While groups.%GetNext(, .group) {
		If (group.dueGroup '= "overdue") && (group.dueGroup '= "today") Continue
		Set cells = group.byState.%GetIterator()
		While cells.%GetNext(, .cell) {
			Set due = due + cell.orders
			If cell.state = "ready" Set ready = ready + cell.orders
			If cell.state = "short" Set short = short + cell.orders
			If cell.state = "released" Set released = released + cell.orders
		}
	}
	Do $$$AssertEquals(..Day(ahead.next), due_" "_ready_" "_short, "the next working day's orders due, ready and short are the engine's plan for that day")
	Do $$$AssertEquals(ahead.next.released, released, "and its released orders")
	Do $$$AssertEquals(ahead.next.released, ahead.today.released, "the released orders stay released on the next working day")
}

/// The reading of the shelf life's last day the base workspace holds.
Method LastDay() As %String
{
	Set row = ##class(Contrast.Data.Workspace).KeyIdxOpen(..#WS)
	If '$$$AssertTrue($IsObject(row), "the base workspace exists") Quit ""
	Quit ##class(Contrast.Stage.Workspace).LastDay(row.shelfLifeLastDay)
}

/// One day of the answer as "due ready short".
ClassMethod Day(day As %DynamicObject) As %String
{
	If '$IsObject(day) Quit ""
	Quit day.due_" "_day.ready_" "_day.short
}

/// The reference's table by due group as "due ready short": the orders overdue or due that day.
ClassMethod Reference(groups As %DynamicObject) As %String
{
	Set due = 0, ready = 0, short = 0
	For group = "overdue", "today" {
		For state = "ready", "short", "no_lasting_stock", "released" {
			Set orders = groups.%Get(group).%Get(state).orders
			Set due = due + orders
			If state = "ready" Set ready = ready + orders
			If state = "short" Set short = short + orders
		}
	}
	Quit due_" "_ready_" "_short
}

/// What the base workspace has written: its row's revision, plan revision, current plan, planning date and rules
/// digest, and its rows of plans, plan lines, board figures, lot eligibility and events.
Method Rows() As %String
{
	Set row = ##class(Contrast.Data.Workspace).KeyIdxOpen(..#WS)
	If '$IsObject(row) Quit ""
	Set out = row.revision_" "_row.planRevision_" "_row.currentPlanId_" "_row.planningDate_" "_row.rulesHash
	For table = "PlanRun", "PlanLine", "BoardFigure", "LotEligibility", "AuditEvent" {
		Set rs = ##class(%SQL.Statement).%ExecDirect(, "SELECT COUNT(*) FROM Contrast_Data."_table_" WHERE workspaceId = ?", row.id)
		Do rs.%Next()
		Set out = out_", "_table_" "_rs.%GetData(1)
	}
	Quit out
}

/// <method>Rows</method> once two readings three seconds apart agree, within a minute; "" when they never do.
Method Settled() As %String
{
	Set last = ..Rows(), settled = ""
	For i = 1:1:20 {
		Hang 3
		Set now = ..Rows()
		If now = last Set settled = now Quit
		Set last = now
	}
	Quit settled
}

/// Calls <code>GET</code> <var>path</var> through the gateway and asserts 200 and a JSON body.
Method Get(path As %String, Output body As %DynamicObject) As %Boolean
{
	Set body = ""
	Set sc = ##class(Contrast.Test.Board).Http(path, "", .status, .headers, .text)
	If '$$$AssertStatusOK(sc, "GET "_path) Quit 0
	If '$$$AssertEquals(status, 200, "GET "_path_": the status") Do $$$LogMessage($Extract(text, 1, 300)) Quit 0
	Try { Set body = ##class(%DynamicObject).%FromJSON(text) } Catch { Set body = "" }
	Quit $$$AssertTrue($IsObject(body), "GET "_path_" answers JSON")
}

}
