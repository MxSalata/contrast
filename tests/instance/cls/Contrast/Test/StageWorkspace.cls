/// Instance tests of stage <code>workspace</code>, of the base workspace's creation and context, and of check
/// <code>plan</code>. The tests that create the base workspace run only on an instance where it does not exist yet,
/// and remove every row of it they made on every path. Reference figures are read by key from the copied
/// <code>extras.json</code>.
/// <p>The production keeps running while they do: the hand-off worker and the product's issues may write a row for the
/// base workspace at any moment, even between one test's clean-up and the next. So a test that asserts its run left
/// nothing counts only the rows that run could have made: rows that were not there when it took its mark
/// (<method>Mark</method>) and, in a table with a correlation id, carry the run's own.</p>
Class Contrast.Test.StageWorkspace Extends %UnitTest.TestCase
{

/// Where the harness copies <code>tests/reference/extras.json</code> inside the instance's container.
Parameter EXTRAS = "/tmp/contrast-reference/extras.json";

/// How long the test of two first runs at once waits for both, in seconds.
Parameter BOTHSECONDS = 300;

/// The first run creates the base workspace with its first plan and the done detail of that plan; a second run
/// creates nothing and gives the same detail; the verify rule passes with its own detail. The audit rows of the four
/// kinds the stage writes are, in their order: <code>workspace_created</code>, <code>import_completed</code>,
/// <code>plan_published</code> and <code>shortage_opened</code> (the first plan's shortage), once each, whatever row
/// the running production writes there meanwhile; <code>context</code> and the import
/// report read as the first start leaves them; check <code>plan</code> passes with the SQL count of open orders; and
/// the reservation mirror stays on, since no supplied lot holds a reservation.
/// <p>The hand-off worker's item is held from before the first run until the rows are removed, since on an instance
/// whose production runs the worker would claim the hand-offs the runs write; the hold is what keeps them queued.
/// Whatever is thrown meanwhile, the rows are removed and the worker released.</p>
Method TestRunCreatesOnce()
{
	Set extras = ..Extras()
	If '$$$AssertTrue($IsObject(extras), "the reference extras.json is readable in the instance") Quit
	If '..Absent() Quit
	Do $$$AssertNotTrue(##class(Contrast.Stage.Workspace).Ready(.detail), "check plan fails before the base workspace exists")
	Do $$$AssertEquals(detail, "the base workspace is missing: "_##class(Contrast.Stage.Workspace).Again()_".", "check plan says there is no base workspace yet, and what makes it")
	Set saved = ..Save()
	Set held = ##class(Contrast.Test.Worker).HoldWorker()
	// From the hold on, everything is in one protected block: whatever is thrown there is a failure with its text, and
	// after it every row of the base workspace is removed and the worker released in every path.
	Try {
		Set want = ..DoneDetail(extras)
		Set sc = ##class(Contrast.Stage.Workspace).Run("", .detail)
		If '$$$AssertStatusOK(sc, "the first run succeeds: "_detail) Quit
		Do $$$AssertEquals(detail, want, "the first run's detail")
		Do $$$AssertTrue($Length(detail) <= 80, "the detail is at most 80 characters")
		Set sc = ##class(Contrast.Stage.Workspace).Run("", .again)
		Do $$$AssertStatusOK(sc, "a second run succeeds")
		Do $$$AssertEquals(again, want, "a second run gives the same detail")
		Set sc = ##class(Contrast.Stage.Workspace).Verify(.checked)
		Do $$$AssertStatusOK(sc, "the verify rule passes")
		Do $$$AssertEquals(checked, "base workspace present", "the verify rule's detail")
		Do $$$AssertEquals(..Count("Workspace", "id = 'base'"), 1, "one base workspace")
		Do $$$AssertEquals(..Count("PlanRun", "workspaceId = 'base'"), 1, "one plan")
		Do $$$AssertEquals(..Count("AuditEvent", "workspaceId = 'base' AND type = 'workspace_created'"), 1, "one workspace_created row")
		Do $$$AssertEquals(..Count("AuditEvent", "workspaceId = 'base' AND type = 'import_completed'"), 1, "one import_completed row")
		Do $$$AssertEquals(..Count("AuditEvent", "workspaceId = 'base' AND type = 'plan_published'"), 1, "one plan_published row")
		// The production keeps running: an issue of the product's KPI linked to a decision issue of the first plan, or a
		// humidity alert, writes its own row into the new workspace whenever it comes. Those rows are not the stage's, so
		// the order is judged over the four kinds the stage writes, and the message names every row there is.
		Set rs = ##class(%SQL.Statement).%ExecDirect(, "SELECT type FROM Contrast_Data.AuditEvent WHERE workspaceId = 'base' ORDER BY seq")
		Set order = "", all = ""
		While rs.%Next() {
			Set type = rs.%Get("type"), all = all_$Select(all = "": "", 1: ",")_type
			If ",workspace_created,import_completed,plan_published,shortage_opened," [ (","_type_",") Set order = order_$Select(order = "": "", 1: ",")_type
		}
		Do $$$AssertEquals(order, "workspace_created,import_completed,plan_published,shortage_opened", "the stage's audit rows in seq order, once each (every row of the workspace: "_all_")")
		Do $$$AssertEquals(..Count("Handoff", "workspaceId = 'base' AND state <> 'queued'"), 0, "every hand-off written stays queued")
		Do $$$AssertEquals($Get(^Contrast.Config("reservationMirrorOff")), 0, "the mirror stays on: no supplied lot holds a reservation")
		Do ..CheckContext(extras)
		Set sc = ##class(Contrast.Stage.Data).Report(.report)
		Do $$$AssertStatusOK(sc, "stage data's report is read")
		Do $$$AssertTrue($IsObject(report) && (report.errors = 0) && report.snapshotMatch, "the report has no failed error check and matches the snapshot")
		Set ok = ##class(Contrast.Stage.Workspace).Ready(.detail, .figures)
		Do $$$AssertTrue(ok, "check plan passes: "_detail)
		Do $$$AssertEquals(detail, "Base plan pl-1-1 is current.", "check plan's pass detail")
		Do $$$AssertEquals(figures.openOrders, ..Open(extras), "check plan's figure is the SQL count of open orders")
		Do $$$AssertEquals(figures.%GetTypeOf("planOpenOrders")_" "_figures.planOpenOrders, "number "_..Open(extras), "check plan's figure planOpenOrders is the plan's own count, the same")
		Do $$$AssertEquals(##class(Contrast.Stage.Workspace).OpenOrders(), ..Open(extras), "the SQL count of open orders is the reference's")
	} Catch ex {
		Do $$$AssertFailure("TestRunCreatesOnce raised "_ex.DisplayString())
	}
	// The rows go before the worker is released, so it never claims one of them.
	Try {
		Do ..Remove(saved)
	} Catch ex {
		Do $$$AssertFailure("removing the base workspace's rows raised "_ex.DisplayString())
	}
	Do ##class(Contrast.Test.Worker).ReleaseWorker(held)
}

/// Two first runs started at once give one base workspace, one first plan and one import audit row: the run that
/// waited for the lock finds the workspace the other made, and both succeed with the same detail.
Method TestTwoRunsAtOnce()
{
	Set extras = ..Extras()
	If '$$$AssertTrue($IsObject(extras), "the reference extras.json is readable in the instance") Quit
	If '..Absent() Quit
	Set saved = ..Save()
	Try {
		Kill ^Contrast.TestRuns
		For n = 1, 2 {
			Job ##class(Contrast.Test.StageWorkspace).RunInJob(n)::10
			If '$$$AssertTrue($Test, "run "_n_" started") Quit
		}
		Set ^Contrast.TestRuns("go") = 1
		For i = 1:1:..#BOTHSECONDS {
			If $Data(^Contrast.TestRuns(1)) && $Data(^Contrast.TestRuns(2)) Quit
			Hang 1
		}
		Set want = ..DoneDetail(extras)
		For n = 1, 2 {
			Set result = $Get(^Contrast.TestRuns(n))
			If '$$$AssertTrue(result '= "", "run "_n_" ended") Continue
			Do $$$AssertEquals($ListGet(result, 1), 1, "run "_n_" succeeds: "_$ListGet(result, 2))
			Do $$$AssertEquals($ListGet(result, 2), want, "run "_n_"'s detail")
		}
		Do $$$AssertEquals(..Count("Workspace", "id = 'base'"), 1, "one base workspace")
		Do $$$AssertEquals(..Count("PlanRun", "workspaceId = 'base'"), 1, "one first plan")
		Do $$$AssertEquals(..Count("PlanRun", "workspaceId = 'base' AND id = 'pl-1-1'"), 1, "the plan is pl-1-1")
		Do $$$AssertEquals(..Count("AuditEvent", "workspaceId = 'base' AND type = 'import_completed'"), 1, "one import audit row")
	} Catch ex {
		Do $$$AssertStatusOK(ex.AsStatus(), "no error")
	}
	Kill ^Contrast.TestRuns
	Do ..Remove(saved)
}

/// A run whose plan the engine refuses leaves nothing: no row of the base workspace in any of our tables and no
/// switch of the reservation mirror. Its detail says how many rules the data breaks and the first. The data is made
/// to break one rule by giving one lot a quantity with a fraction, inside a transaction that is rolled back, and the
/// quantity is also put back afterwards. The event log holds the line the detail points at, written after the rollback.
Method TestFailedPlanLeavesNoRow()
{
	If '..Absent() Quit
	Set saved = ..Save(), lot = "", quantity = "", last = ..LastLog()
	Do ..Mark(.mark)
	Try {
		TStart
		Set rs = ##class(%SQL.Statement).%ExecDirect(, "SELECT TOP 1 uid, quantity FROM SC_Data.ProductInventory WHERE quantity > 1 ORDER BY uid")
		If '$$$AssertTrue(rs.%Next(), "a lot is found to change") Quit
		Set lot = rs.%Get("uid"), quantity = rs.%Get("quantity")
		Set rs = ##class(%SQL.Statement).%ExecDirect(, "UPDATE SC_Data.ProductInventory SET quantity = 12.5 WHERE uid = ?", lot)
		If '$$$AssertEquals(rs.%SQLCODE, 0, "the lot's quantity is set to 12.5") Quit
		Set sc = ##class(Contrast.Stage.Workspace).Run("", .detail, .cid)
		Do $$$AssertStatusNotOK(sc, "the run fails")
		Set start = "the base workspace was not made: the product's data breaks 1 rule, first "
		Do $$$AssertEquals($Extract(detail, 1, $Length(start)), start, "the detail names the data's broken rule: "_detail)
		Do $$$AssertTrue(detail [ lot, "the detail names the lot")
		Do $$$AssertTrue(detail [ ": put those records right; the first five are in ", "the detail says what to change and where the first five are")
		Do $$$AssertEquals(..Logged(last, "stage_workspace_data_error", lot), 1, "the event log holds one line of the data's broken rules, naming the lot")
		Do $$$AssertEquals(..Logged(last, "stage_workspace_data_error", ..CidText(cid)), 1, "that line carries the correlation id the run gives")
		Do ..AssertNothing(.mark, cid)
	} Catch ex {
		Do $$$AssertStatusOK(ex.AsStatus(), "no error")
	}
	While $TLevel > 0 { TRollback 1 }
	If lot '= "" {
		Set rs = ##class(%SQL.Statement).%ExecDirect(, "UPDATE SC_Data.ProductInventory SET quantity = ? WHERE uid = ?", quantity, lot)
		Do $$$AssertEquals(rs.%SQLCODE, 0, "the lot's quantity is put back")
	}
	Do ..Remove(saved)
}

/// At the default settings on the snapshot, a first start's figure that differs fails the run and leaves nothing;
/// the detail names the figure, its value and the value expected, and the event log holds it. One open order is made
/// closed for the run inside a transaction that is rolled back, and is also put back afterwards.
Method TestFigureDiffers()
{
	Set extras = ..Extras()
	If '$$$AssertTrue($IsObject(extras), "the reference extras.json is readable in the instance") Quit
	If '..Absent() Quit
	Set saved = ..Save(), order = "", status = "", last = ..LastLog()
	Do ..Mark(.mark)
	Try {
		TStart
		Set rs = ##class(%SQL.Statement).%ExecDirect(, "SELECT TOP 1 uid, orderStatus FROM SC_Data.SalesOrder WHERE %EXACT(orderStatus) = 'Open' ORDER BY uid")
		If '$$$AssertTrue(rs.%Next(), "an open order is found to change") Quit
		Set order = rs.%Get("uid"), status = rs.%Get("orderStatus")
		Set rs = ##class(%SQL.Statement).%ExecDirect(, "UPDATE SC_Data.SalesOrder SET orderStatus = 'Closed' WHERE uid = ?", order)
		If '$$$AssertEquals(rs.%SQLCODE, 0, "the order is closed for the run") Quit
		Set sc = ##class(Contrast.Stage.Workspace).Run("", .detail, .cid)
		Do $$$AssertStatusNotOK(sc, "the run fails")
		Set open = ..Open(extras)
		Do $$$AssertEquals(detail, "the first plan has open orders "_(open - 1)_", not "_open_", from the supplied files at the default settings: put python/contrast_engine back as the repository has it"_$Select($Get(^Contrast.Config("route")) = "docker": ", then run docker compose build", 1: ""), "the detail names the figure that differs")
		Do $$$AssertEquals(..Logged(last, "stage_workspace_refused", "open orders "_(open - 1)_", not "), 1, "the event log holds the figure's line")
		Do $$$AssertEquals(..Logged(last, "stage_workspace_refused", ..CidText(cid)), 1, "that line carries the correlation id the run gives")
		Do ..AssertNothing(.mark, cid)
	} Catch ex {
		Do $$$AssertStatusOK(ex.AsStatus(), "no error")
	}
	While $TLevel > 0 { TRollback 1 }
	If order '= "" {
		Set rs = ##class(%SQL.Statement).%ExecDirect(, "UPDATE SC_Data.SalesOrder SET orderStatus = ? WHERE uid = ?", status, order)
		Do $$$AssertEquals(rs.%SQLCODE, 0, "the order's status is put back")
	}
	Do ..Remove(saved)
}

/// Each figure of the first start's check is compared, not only the first: after a successful run, a figure late in
/// the list is changed inside a transaction that is rolled back, and the check names it.
Method TestLateFigureDiffers()
{
	Set extras = ..Extras()
	If '$$$AssertTrue($IsObject(extras), "the reference extras.json is readable in the instance") Quit
	If '..Absent() Quit
	Set saved = ..Save(), engine = $Get(^Contrast.Config("engineVersion"))
	Try {
		TStart
		Set sc = ##class(Contrast.Stage.Workspace).Run("", .detail)
		If '$$$AssertStatusOK(sc, "the base workspace is created: "_detail) Quit
		Set settings = ##class(Contrast.Stage.Workspace).Settings()
		Set sc = ##class(Contrast.Stage.Workspace).CheckFigures("pl-1-1", settings, .detail)
		Do $$$AssertStatusOK(sc, "every figure holds before a change: "_detail)
		Set ready = extras.fridayStatesByDueGroup.all.ready.baskets
		Do ..Figure("UPDATE Contrast_Data.PlanRun SET readyBaskets = readyBaskets + 1 WHERE workspaceId = 'base' AND id = 'pl-1-1'", "ready baskets "_(ready + 1)_", not "_ready_",")
		Do ..Figure("UPDATE Contrast_Data.BoardFigure SET value = value + 1 WHERE workspaceId = 'base' AND planId = 'pl-1-1' AND figureId = 'orders_past_committed'", "orders past their committed date ")
		Do ..Figure("UPDATE Contrast_Data.PlanLine SET position = 9999 WHERE workspaceId = 'base' AND planId = 'pl-1-1' AND orderId %STARTSWITH 'ee05a91c-'", "the start-here order's position 9999, not 93,")
		TStart
		Set ^Contrast.Config("engineVersion") = "9.9.9"
		Set sc = ##class(Contrast.Stage.Workspace).CheckFigures("pl-1-1", settings, .detail)
		TRollback 1
		Set ^Contrast.Config("engineVersion") = engine
		Do $$$AssertTrue(detail [ "recorded engine version 9.9.9, not 1.0.0,", "the check names the recorded engine version: "_detail)
	} Catch ex {
		Do $$$AssertStatusOK(ex.AsStatus(), "no error")
	}
	While $TLevel > 0 { TRollback 1 }
	Set ^Contrast.Config("engineVersion") = engine
	Do ..Remove(saved)
}

/// The figure check runs only at the default rule settings on the snapshot's data. Each of the five rule settings off
/// its default makes the settings not the defaults; a run with the shelf life off its default succeeds with the done
/// detail of its own plan; and a run on data stage data did not find to be the snapshot succeeds although a figure
/// differs. Each run is inside a transaction that is rolled back.
Method TestCheckOnlyAtDefaults()
{
	If '..Absent() Quit
	Set settings = ##class(Contrast.Stage.Workspace).Settings()
	Do $$$AssertTrue(##class(Contrast.Stage.Workspace).AtDefaults(settings), "the settings in force are the defaults")
	For pair = $ListBuild("planningDate", "2026-12-12"), $ListBuild("shelfLifeDays", 22), $ListBuild("shelfLifeLastDay", "counts"), $ListBuild("priorityRule", "placed_id"), $ListBuild("overdueBasis", "past_requested"), $ListBuild("timeZone", "Europe/London") {
		Set changed = {}.%FromJSON(settings.%ToJSON())
		Do changed.%Set($ListGet(pair, 1), $ListGet(pair, 2))
		Do $$$AssertNotTrue(##class(Contrast.Stage.Workspace).AtDefaults(changed), $ListGet(pair, 1)_" off its default: not the defaults")
	}
	Set saved = ..Save(), had = $Data(^Contrast.Config("setting", "CONTRAST_SHELF_LIFE_DAYS"), stored)
	Try {
		TStart
		Set ^Contrast.Config("setting", "CONTRAST_SHELF_LIFE_DAYS") = 22
		Set sc = ##class(Contrast.Stage.Workspace).Run("", .detail)
		Do $$$AssertStatusOK(sc, "a run with the shelf life at 22 days succeeds: "_detail)
		Do $$$AssertEquals(detail, ..PlanDetail(), "its detail is that of its own plan")
		Do $$$AssertEquals(..Count("Workspace", "id = 'base' AND shelfLifeDays = 22"), 1, "the workspace keeps the shelf life of 22 days")
	} Catch ex {
		Do $$$AssertStatusOK(ex.AsStatus(), "no error")
	}
	While $TLevel > 0 { TRollback 1 }
	If had # 2 {
		Set ^Contrast.Config("setting", "CONTRAST_SHELF_LIFE_DAYS") = stored
	} Else {
		Kill ^Contrast.Config("setting", "CONTRAST_SHELF_LIFE_DAYS")
	}
	Do ..Remove(saved)
	If '..Absent() Quit
	Set saved = ..Save(), order = "", status = "", text = ""
	Try {
		Set row = ##class(Contrast.Data.InstallStage).KeyIdxOpen("data")
		If '$$$AssertTrue($IsObject(row), "stage data has its row") Quit
		Do row.detail.Rewind()
		Set text = row.detail.Read(1000000)
		TStart
		Set report = {}.%FromJSON(text)
		Do report.%Set("snapshotMatch", 0, "boolean")
		Do row.detail.Clear(), row.detail.Write(report.%ToJSON())
		If '$$$AssertStatusOK(row.%Save(), "stage data's report is stored as not the snapshot") Quit
		Do $$$AssertNotTrue(##class(Contrast.Stage.Workspace).Snapshot(), "the report reads as not the snapshot")
		Set rs = ##class(%SQL.Statement).%ExecDirect(, "SELECT TOP 1 uid, orderStatus FROM SC_Data.SalesOrder WHERE %EXACT(orderStatus) = 'Open' ORDER BY uid")
		If '$$$AssertTrue(rs.%Next(), "an open order is found to change") Quit
		Set order = rs.%Get("uid"), status = rs.%Get("orderStatus")
		Set rs = ##class(%SQL.Statement).%ExecDirect(, "UPDATE SC_Data.SalesOrder SET orderStatus = 'Closed' WHERE uid = ?", order)
		If '$$$AssertEquals(rs.%SQLCODE, 0, "the order is closed for the run") Quit
		Set sc = ##class(Contrast.Stage.Workspace).Run("", .detail)
		Do $$$AssertStatusOK(sc, "a run on data that is not the snapshot succeeds although a figure differs: "_detail)
		Do $$$AssertEquals(detail, ..PlanDetail(), "its detail is that of its own plan")
	} Catch ex {
		Do $$$AssertStatusOK(ex.AsStatus(), "no error")
	}
	While $TLevel > 0 { TRollback 1 }
	If order '= "" {
		Set rs = ##class(%SQL.Statement).%ExecDirect(, "UPDATE SC_Data.SalesOrder SET orderStatus = ? WHERE uid = ?", status, order)
		Do $$$AssertEquals(rs.%SQLCODE, 0, "the order's status is put back")
	}
	If text '= "" {
		Set row = ##class(Contrast.Data.InstallStage).KeyIdxOpen("data")
		Do row.detail.Rewind()
		If row.detail.Read(1000000) '= text {
			Do row.detail.Clear(), row.detail.Write(text)
			Do $$$AssertStatusOK(row.%Save(), "stage data's report is put back")
		}
	}
	Do $$$AssertTrue(##class(Contrast.Stage.Workspace).Snapshot(), "the report reads as the snapshot again")
	Do ..Remove(saved)
}

/// A lot that already holds a reserved quantity at the base workspace's creation turns the reservation mirror off,
/// and the creation writes no reservation_mirror hand-off. Inside a transaction that is rolled back, and the lot is
/// also put back afterwards.
Method TestReservedLotTurnsMirrorOff()
{
	If '..Absent() Quit
	Set saved = ..Save(), lot = "", reserved = ""
	Try {
		TStart
		Set rs = ##class(%SQL.Statement).%ExecDirect(, "SELECT TOP 1 uid, quantityReserved FROM SC_Data.ProductInventory WHERE quantity > 1 AND (quantityReserved IS NULL OR quantityReserved = 0) ORDER BY uid")
		If '$$$AssertTrue(rs.%Next(), "a lot is found to change") Quit
		Set lot = rs.%Get("uid"), reserved = rs.%Get("quantityReserved")
		Set rs = ##class(%SQL.Statement).%ExecDirect(, "UPDATE SC_Data.ProductInventory SET quantityReserved = 1 WHERE uid = ?", lot)
		If '$$$AssertEquals(rs.%SQLCODE, 0, "the lot holds a reserved quantity of 1") Quit
		Set sc = ##class(Contrast.Stage.Workspace).Run("", .detail, .cid)
		If '$$$AssertStatusOK(sc, "the run succeeds: "_detail) Quit
		Do $$$AssertEquals($Get(^Contrast.Config("reservationMirrorOff")), 1, "the mirror is off: a lot holds a reservation we did not make")
		Do $$$AssertTrue(cid '= "", "the run gives its correlation id")
		Do $$$AssertEquals(..Count("Handoff", "workspaceId = 'base' AND kind = 'reservation_mirror' AND correlationId = '"_cid_"'"), 0, "the creation wrote no reservation_mirror hand-off")
	} Catch ex {
		Do $$$AssertStatusOK(ex.AsStatus(), "no error")
	}
	While $TLevel > 0 { TRollback 1 }
	If lot '= "" {
		Set rs = ##class(%SQL.Statement).%ExecDirect(, "UPDATE SC_Data.ProductInventory SET quantityReserved = ? WHERE uid = ?", reserved, lot)
		Do $$$AssertEquals(rs.%SQLCODE, 0, "the lot's reserved quantity is put back")
	}
	Do ..Remove(saved)
	Do $$$AssertEquals($Data(^Contrast.Config("reservationMirrorOff")), 0, "no switch is left")
}

/// Check <code>plan</code> and the verify rule fail, each with its own words and the one thing to do, on a missing plan, a plan of another
/// generation, an engine version other than the recorded one and a rules digest off the row's settings. An open-order
/// count off SQL's is drift: the check passes, carries both counts and says that the refresh plans the orders again.
/// Each case is made inside a transaction that is rolled back.
Method TestReadyAndVerifyFail()
{
	Set extras = ..Extras()
	If '$$$AssertTrue($IsObject(extras), "the reference extras.json is readable in the instance") Quit
	If '..Absent() Quit
	Set saved = ..Save(), engine = $Get(^Contrast.Config("engineVersion"))
	Try {
		Set sc = ##class(Contrast.Stage.Workspace).Run("", .detail)
		If '$$$AssertStatusOK(sc, "the base workspace is created: "_detail) Quit
		Set open = ..Open(extras)

		Do ..Within("UPDATE Contrast_Data.Workspace SET currentPlanId = 'pl-1-9' WHERE id = 'base'", .ready, .verify)
		Set clean = ##class(Contrast.Setup).FromClean()
		Do $$$AssertEquals(ready, "the base workspace's plan pl-1-9 is missing: "_clean_".", "check plan: a missing plan")
		Do $$$AssertEquals(verify, "the base workspace has no plan: "_##class(Contrast.Setup).FromClean(), "verify: a missing plan")

		Do ..Within("UPDATE Contrast_Data.Workspace SET generation = 2 WHERE id = 'base'", .ready, .verify)
		Do $$$AssertEquals(ready, "the base workspace's plan pl-1-1 is of generation 1, but the workspace is at 2: "_clean_".", "check plan: a plan of another generation")
		Do $$$AssertEquals(verify, "the base workspace's plan is of generation 1, but the workspace is at 2: "_##class(Contrast.Setup).FromClean(), "verify: a plan of another generation")

		Do ..Within("UPDATE Contrast_Data.Workspace SET shelfLifeDays = shelfLifeDays + 1 WHERE id = 'base'", .ready, .verify)
		Do $$$AssertEquals(ready, "the base workspace's plan pl-1-1 was made with other rule settings than the workspace holds: "_clean_".", "check plan: a rules digest off the row's settings")
		Do $$$AssertEquals(verify, "", "verify checks no rule setting")

		Do ..Within("UPDATE Contrast_Data.PlanRun SET openOrders = openOrders + 1 WHERE workspaceId = 'base' AND id = 'pl-1-1'", .ready, .verify)
		Do $$$AssertEquals(ready, "", "check plan passes on an open-order count off SQL's")
		Do $$$AssertEquals(verify, "", "verify checks no figure")
		TStart
		Set rs = ##class(%SQL.Statement).%ExecDirect(, "UPDATE Contrast_Data.PlanRun SET openOrders = openOrders + 1 WHERE workspaceId = 'base' AND id = 'pl-1-1'")
		Set ok = ##class(Contrast.Stage.Workspace).Ready(.detail, .figures)
		TRollback 1
		Do $$$AssertTrue(ok, "check plan passes on drift: "_detail)
		Do $$$AssertEquals(detail, "Base plan pl-1-1 stands, but the open orders have changed since it was calculated ("_open_" now, "_(open + 1)_" in the plan): POST /plan/refresh, or ""Calculate the plan again"" on the page, plans them again.", "check plan's drift detail: what changed and the one thing to do")
		Do $$$AssertEquals(figures.openOrders_" "_figures.planOpenOrders, open_" "_(open + 1), "check plan carries both counts on drift")

		Set ^Contrast.Config("engineVersion") = "9.9.9"
		Do ..Within("", .ready, .verify)
		Set ^Contrast.Config("engineVersion") = engine
		Do $$$AssertEquals(ready, "the base workspace's plan pl-1-1 was made by allocation engine "_engine_", and the install recorded 9.9.9: "_clean_".", "check plan: another recorded engine version")
		Do $$$AssertEquals(verify, "", "verify reads the running engine's version, not the recorded one")

		Set running = ##class(Contrast.Engine).Module().version()
		Do ..Within("UPDATE Contrast_Data.PlanRun SET engineVersion = '9.9.9' WHERE workspaceId = 'base' AND id = 'pl-1-1'", .ready, .verify)
		Do $$$AssertEquals(ready, "the base workspace's plan pl-1-1 was made by allocation engine 9.9.9, and the install recorded "_engine_": "_clean_".", "check plan: a plan made by another engine version")
		Do $$$AssertEquals(verify, "the base workspace's plan was made by allocation engine 9.9.9, and this build runs "_running_": "_##class(Contrast.Setup).FromClean(), "verify: a plan made by another engine version than the running one")

		Do ..Within("", .ready, .verify)
		Do $$$AssertEquals(ready, "", "check plan passes again once each case is rolled back")
		Do $$$AssertEquals(verify, "", "verify passes again once each case is rolled back")
	} Catch ex {
		Do $$$AssertStatusOK(ex.AsStatus(), "no error")
	}
	Set ^Contrast.Config("engineVersion") = engine
	Do ..Remove(saved)
}

/// Creation refuses a call outside a transaction, a call without the workspace's lock, a kind this build does not
/// create, and a workspace that exists already; none of them writes a row.
Method TestCreateRefuses()
{
	If '..Absent() Quit
	Set saved = ..Save()
	Do ..Mark(.mark)
	Try {
		Set settings = ##class(Contrast.Stage.Workspace).Settings(), cid = ##class(Contrast.API.Errors).NewCid()
		If '$$$AssertTrue(##class(Contrast.Workspace).Lock("base"), "the base workspace's lock is granted") Quit
		Set sc = ##class(Contrast.Workspace).Create("base", "base", "friday", settings, "", cid, "system", .planId)
		Do $$$AssertStatusNotOK(sc, "creation outside a transaction is refused")
		Do ##class(Contrast.Workspace).Unlock("base")
		TStart
		Set sc = ##class(Contrast.Workspace).Create("base", "base", "friday", settings, "", cid, "system", .planId)
		Do $$$AssertStatusNotOK(sc, "creation without the workspace's lock is refused")
		TRollback
		Do ##class(Contrast.Workspace).Lock("v-test-friday")
		TStart
		Set sc = ##class(Contrast.Workspace).Create("v-test-friday", "visitor", "friday", settings, "", cid, "visitor", .planId)
		Do $$$AssertStatusNotOK(sc, "creation of a visitor workspace is not built")
		TRollback
		Do ##class(Contrast.Workspace).Unlock("v-test-friday")
		Do ..AssertNothing(.mark, cid)
		Do $$$AssertEquals(..Count("Workspace", "id = 'v-test-friday'"), 0, "no visitor workspace row")
		Set sc = ##class(Contrast.Stage.Workspace).Run("", .detail)
		If '$$$AssertStatusOK(sc, "the base workspace is created: "_detail) Quit
		Do ##class(Contrast.Workspace).Lock("base")
		TStart
		Set sc = ##class(Contrast.Workspace).Create("base", "base", "friday", settings, "", cid, "system", .planId)
		Do $$$AssertStatusNotOK(sc, "creation of a workspace that exists is refused")
		TRollback
		Do ##class(Contrast.Workspace).Unlock("base")
		Do $$$AssertEquals(..Count("PlanRun", "workspaceId = 'base'"), 1, "still one plan")
	} Catch ex {
		Do $$$AssertStatusOK(ex.AsStatus(), "no error")
	}
	While $TLevel > 0 { TRollback 1 }
	Do ##class(Contrast.Workspace).Unlock("base")
	Do ##class(Contrast.Workspace).Unlock("v-test-friday")
	Do ..Remove(saved)
}

/// A start that lists the scenario workspace <code>monday</code> in local mode stops as not built, before anything is
/// made, and says what to do.
Method TestMondayNotBuilt()
{
	If '..Absent() Quit
	Set saved = ..Save(), had = $Data(^Contrast.Config("setting", "CONTRAST_SCENARIOS"), stored)
	Do ..Mark(.mark)
	Try {
		Set ^Contrast.Config("setting", "CONTRAST_SCENARIOS") = "friday,monday"
		Set sc = ##class(Contrast.Stage.Workspace).Run("", .detail, .cid)
		Do $$$AssertStatusNotOK(sc, "the run fails")
		Do $$$AssertEquals(detail, "CONTRAST_SCENARIOS=friday,monday lists monday, which this build does not hold: "_##class(Contrast.Setup).SettingFix("CONTRAST_SCENARIOS", "friday"), "the detail names the setting, its value and what to change")
		Do ..AssertNothing(.mark, cid, 1)
	} Catch ex {
		Do $$$AssertStatusOK(ex.AsStatus(), "no error")
	}
	If had # 2 {
		Set ^Contrast.Config("setting", "CONTRAST_SCENARIOS") = stored
	} Else {
		Kill ^Contrast.Config("setting", "CONTRAST_SCENARIOS")
	}
	Do ..Remove(saved)
}

/// Each rule setting the base workspace cannot take is refused before anything is made, with a sentence that names the
/// setting, its value and what to change: a planning date that is not a calendar date, a shelf life that is not a
/// whole number from 0 to 365 (<code>abc</code>, <code>14 days</code>, <code>-1</code>, <code>366</code>), a reading of
/// its last day other than <code>counts</code> and <code>too_soon</code>, a priority
/// rule or an overdue basis that is not one of its two words, and a time zone the database does not hold. The values
/// at their edges pass. Where the base workspace does not exist yet, the stage's run is refused with the same sentence
/// and leaves nothing behind.
Method TestBadRuleSettings()
{
	Set names = $ListBuild("CONTRAST_PLANNING_DATE", "CONTRAST_SHELF_LIFE_DAYS", "CONTRAST_SHELF_LIFE_LAST_DAY", "CONTRAST_PRIORITY_RULE", "CONTRAST_OVERDUE_BASIS", "CONTRAST_TIME_ZONE")
	Set defaults = $ListBuild("2026-12-11", "21", "too_soon", "committed_placed_id", "past_committed", "America/New_York")
	For i = 1:1:$ListLength(names) {
		Set name = $List(names, i), had(name) = $Data(^Contrast.Config("setting", name), stored), stored(name) = $Get(stored)
		Set default(name) = $List(defaults, i), ^Contrast.Config("setting", name) = default(name)
	}
	Set saved = ..Save(), absent = (..Count("Workspace", "id = 'base'") = 0)
	Do ..Mark(.mark)
	Try {
		Do $$$AssertEquals(##class(Contrast.Stage.Workspace).BadRule(), "", "the defaults are taken")
		Set cases = $ListBuild(
			$ListBuild("CONTRAST_PLANNING_DATE", "2026-02-30", "is not a date written YYYY-MM-DD", "a date such as 2026-12-11"),
			$ListBuild("CONTRAST_PLANNING_DATE", "11/12/2026", "is not a date written YYYY-MM-DD", "a date such as 2026-12-11"),
			$ListBuild("CONTRAST_SHELF_LIFE_DAYS", "abc", "is not a whole number of days from 0 to 365", "a number such as 21"),
			$ListBuild("CONTRAST_SHELF_LIFE_DAYS", "14 days", "is not a whole number of days from 0 to 365", "a number such as 21"),
			$ListBuild("CONTRAST_SHELF_LIFE_DAYS", "-1", "is not a whole number of days from 0 to 365", "a number such as 21"),
			$ListBuild("CONTRAST_SHELF_LIFE_DAYS", "366", "is not a whole number of days from 0 to 365", "a number such as 21"),
			$ListBuild("CONTRAST_SHELF_LIFE_DAYS", "2.5", "is not a whole number of days from 0 to 365", "a number such as 21"),
			$ListBuild("CONTRAST_SHELF_LIFE_LAST_DAY", "too-soon", "is not a reading of the shelf life's last day", "counts or too_soon"),
			$ListBuild("CONTRAST_SHELF_LIFE_LAST_DAY", "Counts", "is not a reading of the shelf life's last day", "counts or too_soon"),
			$ListBuild("CONTRAST_PRIORITY_RULE", "foo", "is not a priority rule", "committed_placed_id or requested_placed_id"),
			$ListBuild("CONTRAST_OVERDUE_BASIS", "past_due", "is not an overdue basis", "past_committed or past_eta"),
			$ListBuild("CONTRAST_TIME_ZONE", "Mars/Olympus", "is not a time zone name", "a name such as America/New_York or Europe/London"))
		Set p = 0
		While $ListNext(cases, p, case) {
			Set name = $List(case, 1), value = $List(case, 2)
			Set ^Contrast.Config("setting", name) = value
			Set want = name _ "=" _ value _ " " _ $List(case, 3) _ ": " _ ##class(Contrast.Setup).SettingFix(name, $List(case, 4))
			Do $$$AssertEquals(##class(Contrast.Stage.Workspace).BadRule(), want, name _ "=" _ value _ " is refused, naming the setting, its value and what to change")
			If absent {
				Set sc = ##class(Contrast.Stage.Workspace).Run("", .detail, .cid)
				Do $$$AssertStatusNotOK(sc, "the stage's run fails with " _ name _ "=" _ value)
				Do $$$AssertEquals(detail, want, "with the same sentence")
				Do ..AssertNothing(.mark, cid)
			}
			Set ^Contrast.Config("setting", name) = default(name)
		}
		For edge = "CONTRAST_SHELF_LIFE_DAYS:0", "CONTRAST_SHELF_LIFE_DAYS:365", "CONTRAST_SHELF_LIFE_LAST_DAY:counts", "CONTRAST_PLANNING_DATE:2028-02-29", "CONTRAST_PRIORITY_RULE:requested_placed_id", "CONTRAST_OVERDUE_BASIS:past_eta", "CONTRAST_TIME_ZONE:Europe/London" {
			Set name = $Piece(edge, ":"), ^Contrast.Config("setting", name) = $Piece(edge, ":", 2)
			Do $$$AssertEquals(##class(Contrast.Stage.Workspace).BadRule(), "", $Translate(edge, ":", "=") _ " is taken")
			Set ^Contrast.Config("setting", name) = default(name)
		}
	} Catch ex {
		Do $$$AssertStatusOK(ex.AsStatus(), "no error")
	}
	For i = 1:1:$ListLength(names) {
		Set name = $List(names, i)
		If had(name) # 2 { Set ^Contrast.Config("setting", name) = stored(name) } Else { Kill ^Contrast.Config("setting", name) }
	}
	Do:absent ..Remove(saved)
}

/// While <code>^Contrast.Config("reservationMirrorOff")</code> is 1, a <code>reservation_mirror</code> hand-off writes
/// no row and returns ""; with 0 it writes its row. Inside a transaction that is rolled back.
Method TestMirrorOffWritesNoRow()
{
	Set had = $Data(^Contrast.Config("reservationMirrorOff"), stored), ws = "test-mirror"
	Try {
		TStart
		Set ^Contrast.Config("reservationMirrorOff") = 1
		Set id = ##class(Contrast.Handoff).Enqueue(ws, 1, "reservation_mirror", "product_lot", "lot-1", {}, "c-000000000000000000000001")
		Do $$$AssertEquals(id, "", "with the mirror off no id is returned")
		Do $$$AssertEquals(..Count("Handoff", "workspaceId = '"_ws_"'"), 0, "with the mirror off no row is written")
		Set id = ##class(Contrast.Handoff).Enqueue(ws, 1, "packing_task_create", "packing_task", "pt-1", {}, "c-000000000000000000000001")
		Do $$$AssertTrue((id '= "") || (##class(Contrast.Setup).Setting("CONTRAST_PACKING_ROUTE") = "table"), "the switch leaves other kinds alone")
		Set ^Contrast.Config("reservationMirrorOff") = 0
		Set id = ##class(Contrast.Handoff).Enqueue(ws, 1, "reservation_mirror", "product_lot", "lot-1", {}, "c-000000000000000000000001")
		Do $$$AssertTrue(id '= "", "with the mirror on an id is returned")
		Do $$$AssertEquals(..Count("Handoff", "workspaceId = '"_ws_"' AND kind = 'reservation_mirror'"), 1, "with the mirror on the row is written")
	} Catch ex {
		Do $$$AssertStatusOK(ex.AsStatus(), "no error")
	}
	While $TLevel > 0 { TRollback 1 }
	Kill ^Contrast.Seq(ws)
	If had # 2 {
		Set ^Contrast.Config("reservationMirrorOff") = stored
	} Else {
		Kill ^Contrast.Config("reservationMirrorOff")
	}
}

/// The body of one of the two runs of <method>TestTwoRunsAtOnce</method>, in a process of its own: it waits for the
/// start signal, runs the stage and records its status and detail.
ClassMethod RunInJob(n As %Integer)
{
	For i = 1:1:60 {
		If $Get(^Contrast.TestRuns("go")) Quit
		Hang 0.2
	}
	Set sc = ##class(Contrast.Stage.Workspace).Run("", .detail)
	Set ^Contrast.TestRuns(n) = $ListBuild($$$ISOK(sc), detail)
}

/// The context of the base workspace as the first start leaves it, through <method>Context</method>.
Method CheckContext(extras As %DynamicObject)
{
	Set context = ##class(Contrast.Workspace).Context("base")
	If '$$$AssertTrue($IsObject(context), "the base workspace has a context") Quit
	Set rs = ##class(%SQL.Statement).%ExecDirect(, "SELECT rulesHash FROM Contrast_Data.PlanRun WHERE workspaceId = 'base' AND id = 'pl-1-1'")
	Set rulesHash = $Select(rs.%Next(): rs.%Get("rulesHash"), 1: "")
	Do $$$AssertEquals(##class(Contrast.Test.Import).Keys(context), "expiresAt,generation,kind,planId,planRevision,planningDate,readOnly,revision,rulesHash,scenario,snapshotId,state,workspaceId", "context has every key")
	Do $$$AssertEquals(context.workspaceId_" "_context.kind_" "_context.scenario_" "_context.state, "base base friday active", "context: base, kind base, friday, active")
	Do $$$AssertEquals(context.%GetTypeOf("generation")_" "_context.generation, "number 1", "context: generation 1")
	Do $$$AssertEquals(context.%GetTypeOf("revision")_" "_context.revision, "number 0", "context: revision 0")
	Do $$$AssertEquals(context.planId, "pl-1-1", "context: plan pl-1-1")
	Do $$$AssertEquals(context.%GetTypeOf("planRevision")_" "_context.planRevision, "number 1", "context: plan revision 1")
	Do $$$AssertEquals(context.planningDate, extras.fridayStrip.planningDate, "context: the reference's planning date")
	Do $$$AssertTrue((rulesHash '= "") && (context.rulesHash = rulesHash), "context: the plan's rules digest")
	Do $$$AssertEquals(context.snapshotId, "crunchco-2026-12-11", "context: the snapshot")
	Do $$$AssertEquals(context.%GetTypeOf("readOnly")_" "_context.readOnly, "boolean 0", "context: not read-only in local mode")
	Do $$$AssertEquals(context.%GetTypeOf("expiresAt"), "null", "context: no expiry")
	Do $$$AssertEquals(##class(Contrast.Workspace).Context("nothing-here"), "", "no row: no context")
}

/// Runs <var>sql</var> inside a transaction, reads check <code>plan</code>'s detail on a failure ("" on a pass) and
/// the verify rule's on a failure ("" on a pass), and rolls the transaction back.
Method Within(sql As %String, Output ready As %String, Output verify As %String)
{
	Set ready = "", verify = ""
	TStart
	Try {
		If sql '= "" {
			Set rs = ##class(%SQL.Statement).%ExecDirect(, sql)
			Do $$$AssertEquals(rs.%SQLCODE, 0, "the case is made: "_sql)
		}
		If '##class(Contrast.Stage.Workspace).Ready(.ready) {
		} Else {
			Set ready = ""
		}
		If $$$ISERR(##class(Contrast.Stage.Workspace).Verify(.verify)) {
		} Else {
			Set verify = ""
		}
	} Catch ex {
		Do $$$AssertStatusOK(ex.AsStatus(), "no error in the case")
	}
	TRollback
}

/// Runs <var>sql</var> inside a transaction, calls the figure check on the base plan and rolls back; the check must
/// fail with a detail that holds <var>want</var>.
Method Figure(sql As %String, want As %String)
{
	TStart
	Try {
		Set rs = ##class(%SQL.Statement).%ExecDirect(, sql)
		Do $$$AssertEquals(rs.%SQLCODE, 0, "the case is made: "_sql)
		Set sc = ##class(Contrast.Stage.Workspace).CheckFigures("pl-1-1", ##class(Contrast.Stage.Workspace).Settings(), .detail)
		Do $$$AssertStatusNotOK(sc, "the check fails")
		Do $$$AssertTrue(detail [ want, "the check names the figure: "_detail)
	} Catch ex {
		Do $$$AssertStatusOK(ex.AsStatus(), "no error in the case")
	}
	TRollback 1
}

/// The done detail read from the counts the engine recorded for the base workspace's plan pl-1-1.
ClassMethod PlanDetail() As %String
{
	Set rs = ##class(%SQL.Statement).%ExecDirect(, "SELECT openOrders, readyOrders, shortOrders, noLastingStockOrders, releasedOrders FROM Contrast_Data.PlanRun WHERE workspaceId = 'base' AND id = 'pl-1-1'")
	If 'rs.%Next() Quit "no plan pl-1-1"
	Set line = rs.%Get("openOrders")_" open orders: "_rs.%Get("readyOrders")_" ready, "_rs.%Get("shortOrders")_" short, "_rs.%Get("noLastingStockOrders")_" whose stock expires too soon"
	Quit line_$Select(+rs.%Get("releasedOrders"): ", "_rs.%Get("releasedOrders")_" released", 1: "")
}

/// The id of the event log's last line, so a test can read only the lines written after it.
ClassMethod LastLog() As %Integer
{
	Set rs = ##class(%SQL.Statement).%ExecDirect(, "SELECT MAX(ID) AS n FROM Ens_Util.Log")
	Quit $Select(rs.%Next(): +rs.%Get("n"), 1: 0)
}

/// The lines of the event log after line <var>last</var> whose event is <var>event</var> and whose text holds
/// <var>text</var>.
ClassMethod Logged(last As %Integer, event As %String, text As %String) As %Integer
{
	Set rs = ##class(%SQL.Statement).%ExecDirect(, "SELECT COUNT(*) AS n FROM Ens_Util.Log WHERE ID > ? AND SourceMethod = ? AND Text [ ?", last, event, text)
	Quit $Select(rs.%SQLCODE < 0: -1, rs.%Next(): +rs.%Get("n"), 1: -1)
}

/// Whether the base workspace is absent, as the tests that create it need; when it exists the test fails and touches
/// nothing.
Method Absent() As %Boolean
{
	Quit $$$AssertEquals(..Count("Workspace", "id = 'base'"), 0, "the base workspace does not exist yet, as this test needs")
}

/// Nothing of the run whose correlation id is <var>cid</var>: in none of our tables a row of the base workspace that
/// was not there at <var>mark</var> (<method>Mark</method>) and, where the table has a correlation id, carries
/// <var>cid</var> (no correlation id at all when <var>cid</var> is "", a run that stopped before it made one); no base
/// workspace row; and no switch of the reservation mirror. A row another process writes for the base workspace carries
/// its own correlation id, and a row it wrote before the mark is in the mark, so neither is counted.
/// <p>Since the rows are told apart by <var>cid</var>, the id itself is pinned first: a run that goes past the point
/// where it makes its correlation id must give one, so an empty <var>cid</var> fails unless <var>before</var> says the
/// run stopped before that point, where it must be empty. A caller that can, also checks that the run's own log line
/// carries the same id (<method>CidText</method>), so a run that hands back another id is caught too.</p>
/// <p>What this does not cover: in a table without a correlation id (the plan's lines and figures, the shortage, lot
/// and reservation tables, previews, request keys), a row another process writes for the base workspace after the mark
/// is still counted. Only a plan publication or a route writes those tables, and neither runs while these tests do on
/// the fixtures they use; the rows the running production writes for the base workspace on its own are in tables that
/// carry one (audit events, decision issues, hand-offs and operations).</p>
Method AssertNothing(ByRef mark, cid As %String, before As %Boolean = 0)
{
	If before {
		Do $$$AssertEquals(cid, "", "the run stopped before it made a correlation id")
	} Else {
		Do $$$AssertTrue(cid '= "", "the run gives the correlation id its rows carry")
	}
	Set rs = ..Tables()
	While rs.%Next() {
		Set table = rs.%Get("TABLE_NAME"), sql = "SELECT %ID AS rid FROM Contrast_Data."_table_" WHERE workspaceId = 'base'"
		If ..HasColumn(table, "correlationId") {
			Set sql = sql_$Select(cid = "": " AND (correlationId IS NULL OR correlationId = '')", 1: " AND correlationId = '"_cid_"'")
		}
		Set rows = ##class(%SQL.Statement).%ExecDirect(, sql), made = 0, first = ""
		If rows.%SQLCODE < 0 { Do $$$AssertFailure("the rows of "_table_" could not be read: SQLCODE "_rows.%SQLCODE) Continue }
		While rows.%Next() {
			Set rid = rows.%Get("rid")
			If '$Data(mark(table, rid)) Set made = made + 1 Set:first="" first = rid
		}
		Do $$$AssertEquals(made, 0, "no row of the base workspace the run made in "_table_$Select(first '= "": " (row "_first_")", 1: ""))
	}
	Do $$$AssertEquals(..Count("Workspace", "id = 'base'"), 0, "no base workspace row")
	Do $$$AssertEquals($Data(^Contrast.Config("reservationMirrorOff")), 0, "no switch of the reservation mirror")
}

/// The mark a test takes before it acts: <var>mark(table, rowId)</var> for every row of the base workspace in each of
/// our tables now, so <method>AssertNothing</method> counts none of them.
ClassMethod Mark(Output mark)
{
	Kill mark
	Set rs = ..Tables()
	While rs.%Next() {
		Set table = rs.%Get("TABLE_NAME")
		Set rows = ##class(%SQL.Statement).%ExecDirect(, "SELECT %ID AS rid FROM Contrast_Data."_table_" WHERE workspaceId = 'base'")
		While rows.%Next() { Set mark(table, rows.%Get("rid")) = "" }
	}
}

/// Whether our table <var>table</var> has the column <var>column</var>.
ClassMethod HasColumn(table As %String, column As %String) As %Boolean
{
	Set rs = ##class(%SQL.Statement).%ExecDirect(, "SELECT COUNT(*) AS n FROM INFORMATION_SCHEMA.COLUMNS WHERE TABLE_SCHEMA = 'Contrast_Data' AND TABLE_NAME = ? AND COLUMN_NAME = ?", table, column)
	Quit rs.%Next() && (rs.%Get("n") > 0)
}

/// The text a line of our event log holds for the correlation id <var>cid</var>, to find the run's own line by.
ClassMethod CidText(cid As %String) As %String
{
	Quit """cid"":"""_cid_""""
}

/// The global values a creation changes, kept so <method>Remove</method> can put them back.
ClassMethod Save() As %List
{
	Quit $ListBuild($Data(^Contrast.Config("reservationMirrorOff"), mirror), $Get(mirror), $Data(^Contrast.CubeDirty), $Get(^Contrast.CubeDirty))
}

/// Removes every row of the base workspace from our tables, its sequences, and puts back the values
/// <method>Save</method> kept.
ClassMethod Remove(saved As %List)
{
	While $TLevel > 0 { TRollback 1 }
	Set rs = ..Tables()
	While rs.%Next() {
		Do ##class(%SQL.Statement).%ExecDirect(, "DELETE FROM Contrast_Data."_rs.%Get("TABLE_NAME")_" WHERE workspaceId = 'base'")
	}
	Do ##class(%SQL.Statement).%ExecDirect(, "DELETE FROM Contrast_Data.Workspace WHERE id = 'base'")
	Kill ^Contrast.Seq("base")
	If $ListGet(saved, 1) # 2 {
		Set ^Contrast.Config("reservationMirrorOff") = $ListGet(saved, 2)
	} Else {
		Kill ^Contrast.Config("reservationMirrorOff")
	}
	If $ListGet(saved, 3) # 2 {
		Set ^Contrast.CubeDirty = $ListGet(saved, 4)
	} Else {
		Kill ^Contrast.CubeDirty
	}
}

/// Our tables that have a <code>workspaceId</code> column.
ClassMethod Tables() As %SQL.StatementResult
{
	Quit ##class(%SQL.Statement).%ExecDirect(, "SELECT TABLE_NAME FROM INFORMATION_SCHEMA.COLUMNS WHERE TABLE_SCHEMA = 'Contrast_Data' AND COLUMN_NAME = 'workspaceId' ORDER BY TABLE_NAME")
}

/// The rows of our table <var>table</var> that meet <var>where</var>.
ClassMethod Count(table As %String, where As %String) As %Integer
{
	Set rs = ##class(%SQL.Statement).%ExecDirect(, "SELECT COUNT(*) AS n FROM Contrast_Data."_table_" WHERE "_where)
	Quit $Select(rs.%SQLCODE < 0: -1, rs.%Next(): +rs.%Get("n"), 1: -1)
}

/// The open orders of the Friday reference: every order of every state.
ClassMethod Open(extras As %DynamicObject) As %Integer
{
	Set all = extras.fridayStatesByDueGroup.all, open = 0, iter = all.%GetIterator()
	While iter.%GetNext(, .state) { Set open = open + state.orders }
	Quit open
}

/// The done detail of the first start, from the Friday reference.
ClassMethod DoneDetail(extras As %DynamicObject) As %String
{
	Set all = extras.fridayStatesByDueGroup.all
	Quit ..Open(extras)_" open orders: "_all.ready.orders_" ready, "_all.short.orders_" short, "_all."no_lasting_stock".orders_" whose stock expires too soon"
}

/// The reference figures of <code>tests/reference/extras.json</code>, parsed, or "" when the file is missing or does
/// not parse.
ClassMethod Extras() As %DynamicObject
{
	Set extras = ""
	Try {
		Set stream = ##class(%Stream.FileCharacter).%New()
		Set stream.TranslateTable = "UTF8"
		If $$$ISERR(stream.LinkToFile(..#EXTRAS)) || 'stream.Size Quit
		Set extras = {}.%FromJSON(stream)
	} Catch {
		Set extras = ""
	}
	Quit extras
}

}
