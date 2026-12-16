/// <p><b>In short.</b> Proves the hand-off worker's pass: the claim, the order of one object's rows, the handler run
/// outside any transaction and lock, the record of each answer, the back-off, a busy workspace lock and two passes at
/// once. <code>scripts/checks/run.sh</code> runs each test method on the fixture its row of the id table names. It
/// never waits for time (a test sets a row's times back instead), and its rows never name a shortage decision
/// issue.</p>
/// Tests of the hand-off worker's pass: the claim, the order of one object's rows, the handler run outside any
/// transaction and lock, the record of each answer, the back-off and the attempt count, the generation checks, a busy
/// workspace lock, two passes at once, the failure points a row failed for good tells, and the cube sync at the end of
/// a pass.
/// <p>The tests compile a handler of their own for six kinds and take it away afterwards. A handler class the
/// installation ships for one of those kinds is saved first, in <code>^Contrast.Test.WorkerSaved</code>, and loaded and
/// compiled again when the tests end, or at the next run's start if a run ended before it could. Each test handler
/// answers what its row's payload names, and notes each call in a temporary global. The tests' rows name objects whose
/// ids start with <code>dt-</code>, never <code>di-</code>, so a row failed for good tells no shortage decision issue.
/// Every test writes its own workspace rows and removes them. Time is never waited for: a test sets a row's next
/// attempt, first attempt or first "not yet" back instead.</p>
Class Contrast.Test.Worker Extends %UnitTest.TestCase
{

/// The kinds the tests compile a handler for.
Parameter KINDS = "decision_issue_raise,decision_flag_sync,decision_task_cancel,decision_complete,humidity_flag_sync,packing_task_create";

/// The class of the humidity decision's failure points, which a test compiles a stand-in of where none exists.
Parameter WEATHER = "Contrast.Weather.Callbacks";

Parameter CID = "c-worker-test-0000000000000001";

/// The description of every handler class the tests compile, by which a test handler is told from a shipped one.
Parameter STANDIN = "A handler compiled by Contrast.Test.Worker for its tests and removed after them.";

/// The next attempt a parked row is given while the tests run.
Parameter PARKED = "2999-12-31 00:00:00";

/// The table, the cube class and the cube that <method>TestCubeSyncKeepsNewMark</method> compiles and removes.
Parameter SYNCROW = "Contrast.Test.WorkerSyncRow";

Parameter SYNCCLASS = "Contrast.Test.WorkerSyncCube";

Parameter SYNCCUBE = "ContrastTestSync";

/// 1 when <method>OnBeforeAllTests</method> disabled the worker's production item, so it is enabled again afterwards.
Property WorkerHeld As %Boolean [ InitialExpression = 0 ];

/// The worker's production item would claim the tests' rows between their own passes, so it is held for the whole
/// class before any handler is compiled. The queued rows of the tests' kinds that other workspaces already hold, the
/// base workspace's among them, are parked first, so the tests' passes neither claim them nor count them.
Method OnBeforeAllTests() As %Status
{
	Do ..Unpark()
	Kill ^IRIS.Temp.ContrastWorkerTest
	Set ..WorkerHeld = ..HoldWorker()
	Do ..Park()
	Set sc = $$$OK
	For i = 1:1:$Length(..#KINDS, ",") {
		// A shipped class still saved by a run that ended early goes back first, so it is the one saved again.
		If $Data(^Contrast.Test.WorkerSaved(##class(Contrast.BS.HandoffWorker).HandlerClass($Piece(..#KINDS, ",", i)))) {
			Do ..RemoveHandler($Piece(..#KINDS, ",", i))
		}
		Set sc = ..CompileHandler($Piece(..#KINDS, ",", i))
		If $$$ISERR(sc) Quit
	}
	Quit sc
}

Method OnAfterAllTests() As %Status
{
	For i = 1:1:$Length(..#KINDS, ",") {
		Do ..RemoveHandler($Piece(..#KINDS, ",", i))
	}
	Do ..RemoveWeather()
	Kill ^IRIS.Temp.ContrastWorkerTest
	Do ..Unpark()
	Do ..ReleaseWorker(..WorkerHeld)
	Set ..WorkerHeld = 0
	Quit $$$OK
}

/// Gives every queued row of the tests' kinds outside the tests' own workspaces a next attempt no pass reaches, and
/// keeps its own next attempt in ^Contrast.Test.WorkerParked so <method>Unpark</method> puts it back.
ClassMethod Park()
{
	Set rs = ##class(%SQL.Statement).%ExecDirect(, "SELECT %ID AS rid, workspaceId, kind, nextAttemptAt FROM Contrast_Data.Handoff WHERE state = 'queued'")
	If rs.%SQLCODE < 0 Throw ##class(%Exception.SQL).CreateFromSQLCODE(rs.%SQLCODE, rs.%Message)
	While rs.%Next() {
		Continue:($Extract(rs.workspaceId, 1, 5) = "t-wk-")
		Continue:'$ListFind($ListFromString(..#KINDS), rs.kind)
		Set ^Contrast.Test.WorkerParked(rs.rid) = rs.nextAttemptAt
		Do ##class(%SQL.Statement).%ExecDirect(, "UPDATE Contrast_Data.Handoff SET nextAttemptAt = ? WHERE %ID = ?", ..#PARKED, rs.rid)
	}
}

/// Puts back the next attempt of each row <method>Park</method> parked, unless something else has changed it since.
ClassMethod Unpark()
{
	Set rid = ""
	For {
		Set rid = $Order(^Contrast.Test.WorkerParked(rid), 1, at)
		Quit:rid=""
		Do ##class(%SQL.Statement).%ExecDirect(, "UPDATE Contrast_Data.Handoff SET nextAttemptAt = ? WHERE %ID = ? AND nextAttemptAt = ?", at, rid, ..#PARKED)
	}
	Kill ^Contrast.Test.WorkerParked
}

/// Holds the hand-off worker by the release tests' hold, <method>Contrast.Test.Release.HoldWorker</method>:
/// it returns once the item's job has stopped, and says so in the test's output when it did not. Returns 1 when it
/// disabled the item, so that <method>ReleaseWorker</method> enables it again.
ClassMethod HoldWorker() As %Boolean
{
	Quit ##class(Contrast.Test.Release).HoldWorker()
}

/// Enables the worker's item again when <method>HoldWorker</method> disabled it.
ClassMethod ReleaseWorker(held As %Boolean)
{
	Do ##class(Contrast.Test.Release).ReleaseWorker(held)
}

/// The rule from kind to handler class, which kinds count as compiled, and that the handler package compiles and runs
/// beside the class Contrast.Handoff, whose name is the package's name.
Method TestHandlerNames()
{
	Set ws = "t-wk-names-"_$Job
	Try {
		Set expect = "packing_task_create:PackingTaskCreate,packing_task_start:PackingTaskStart,packing_task_cancel:PackingTaskCancel,reservation_mirror:ReservationMirror,decision_flag_sync:DecisionFlagSync,decision_issue_raise:DecisionIssueRaise,decision_complete:DecisionComplete,decision_task_cancel:DecisionTaskCancel,humidity_flag_sync:HumidityFlagSync,humidity_issue_raise:HumidityIssueRaise"
		For i = 1:1:$Length(expect, ",") {
			Set pair = $Piece(expect, ",", i)
			Do $$$AssertEquals(##class(Contrast.BS.HandoffWorker).HandlerClass($Piece(pair, ":")), "Contrast.Handoff."_$Piece(pair, ":", 2), "the handler class of "_$Piece(pair, ":"))
		}
		Do $$$AssertEquals(##class(Contrast.BS.HandoffWorker).HandlerClass("no_such_kind")_"|"_##class(Contrast.BS.HandoffWorker).HandlerClass(""), "|", "a string that is no kind has no handler class")
		Do $$$AssertEquals(##class(Contrast.BS.HandoffWorker).HandlerCompiled("decision_issue_raise")_##class(Contrast.BS.HandoffWorker).HandlerCompiled("humidity_issue_raise")_##class(Contrast.BS.HandoffWorker).HandlerCompiled("no_such_kind"), "110", "compiled for a kind with a compiled class only")

		// Both classes compile together, and each runs: Enqueue in Contrast.Handoff, Run in its subclass package.
		Set sc = $System.OBJ.Compile("Contrast.Handoff,Contrast.Handoff.DecisionIssueRaise", "ck-d")
		Do $$$AssertStatusOK(sc, "Contrast.Handoff and Contrast.Handoff.DecisionIssueRaise compile side by side")
		Do $$$AssertTrue(##class(%Dictionary.CompiledClass).%ExistsId("Contrast.Handoff") && ##class(%Dictionary.CompiledClass).%ExistsId("Contrast.Handoff.DecisionIssueRaise"), "both are compiled")
		Do ##class(Contrast.Test.API).MakeWorkspace(ws, 1, 1)
		Set id = ..Queue(ws, 1, "decision_issue_raise", "dt-1-1", "done")
		Set handoff = ##class(Contrast.Data.Handoff).KeyIdxOpen(ws, id)
		Set answer = ##class(Contrast.Handoff.DecisionIssueRaise).Run(handoff, .ref, .message)
		Do $$$AssertEquals(id_" "_answer_" "_ref, "ho-1-1 done p-ho-1-1", "Enqueue of the class and Run of the package both run")
	} Catch ex {
		Do $$$AssertFailure("TestHandlerNames raised "_ex.DisplayString())
	}
	Do ..Clean(ws)
}

/// The pass refuses to run inside a transaction, and changes nothing.
Method TestRefusesInTransaction()
{
	Set ws = "t-wk-tlevel-"_$Job
	Try {
		Do ##class(Contrast.Test.API).MakeWorkspace(ws, 1, 1)
		Set id = ..Queue(ws, 1, "decision_issue_raise", "dt-1-1", "done")
		TStart
		Set sc = ##class(Contrast.BS.HandoffWorker).Pass(, .handled)
		Do $$$AssertTrue($$$ISERR(sc), "the pass answers an error status at $TLEVEL 1")
		Do $$$AssertTrue($System.Status.GetErrorText(sc) [ "transaction", "the error says why ("_$System.Status.GetErrorText(sc)_")")
		Do $$$AssertEquals($TLevel_" "_handled, "1 0", "the caller's transaction is left open and no row is handled")
		TRollback 1
		Do $$$AssertEquals(..Col(ws, id, "state")_" "_..Col(ws, id, "attempts")_" "_..Calls(ws, id), "queued 0 0", "the row is untouched and its handler not called")
		Set sc = ##class(Contrast.BS.HandoffWorker).Pass(, .handled)
		Do $$$AssertStatusOK(sc, "outside a transaction the pass runs")
		Do $$$AssertEquals(..Col(ws, id, "state")_" "_handled, "delivered 1", "and delivers the row")
	} Catch ex {
		Do $$$AssertFailure("TestRefusesInTransaction raised "_ex.DisplayString())
	}
	While $TLevel > 0 { TRollback 1 }
	Do ..Clean(ws)
}

/// The production item's call does nothing while the triggers are off, and makes one pass once they are on.
Method TestTriggers()
{
	Set ws = "t-wk-triggers-"_$Job
	Set had = $Data(^Contrast.Config("triggers"), was) # 2
	Try {
		Do ##class(Contrast.Test.API).MakeWorkspace(ws, 1, 1)
		Set id = ..Queue(ws, 1, "decision_issue_raise", "dt-1-1", "done")
		Set service = ##class(Contrast.BS.HandoffWorker).%New("Contrast.BS.HandoffWorker")
		Set ^Contrast.Config("triggers") = 0
		Set sc = service.OnProcessInput("", .out)
		Do $$$AssertStatusOK(sc, "with triggers 0 the call answers OK")
		Do $$$AssertEquals(..Col(ws, id, "state")_" "_..Calls(ws, id), "queued 0", "and does nothing")
		Kill ^Contrast.Config("triggers")
		Do service.OnProcessInput("", .out)
		Do $$$AssertEquals(..Col(ws, id, "state")_" "_..Calls(ws, id), "queued 0", "with no triggers entry it does nothing either")
		Set ^Contrast.Config("triggers") = 1
		Set sc = service.OnProcessInput("", .out)
		Do $$$AssertStatusOK(sc, "with triggers 1 the call answers OK")
		Do $$$AssertEquals(..Col(ws, id, "state")_" "_..Calls(ws, id), "delivered 1", "and makes a pass")
	} Catch ex {
		Do $$$AssertFailure("TestTriggers raised "_ex.DisplayString())
	}
	If had { Set ^Contrast.Config("triggers") = was } Else { Kill ^Contrast.Config("triggers") }
	Do ..Clean(ws)
}

/// A row whose handler answers done: delivered, its product id and delivery time, one audit row and one log line,
/// both with the row's correlation id; the handler ran with no transaction and no workspace lock held.
Method TestDelivered()
{
	Set ws = "t-wk-done-"_$Job
	Try {
		Do ##class(Contrast.Test.API).MakeWorkspace(ws, 1, 1)
		Set id = ..Queue(ws, 1, "decision_issue_raise", "dt-1-1", "done")
		Set log = ##class(Contrast.Test.API).LastLogId(), before = $ZDateTime($ZTimeStamp, 3, 1, 0)
		Set sc = ##class(Contrast.BS.HandoffWorker).Pass(, .handled)
		Set after = $ZDateTime($ZTimeStamp, 3, 1, 0)
		Do $$$AssertStatusOK(sc, "the pass answers OK")
		Do $$$AssertEquals(handled, 1, "one row handled")
		Do $$$AssertEquals(..Col(ws, id, "state")_" "_..Col(ws, id, "attempts")_" "_..Col(ws, id, "productRef"), "delivered 1 p-"_id, "delivered, one attempt, the product id recorded")
		Set at = ..Col(ws, id, "deliveredAt")
		Do $$$AssertTrue((at ']] after) && (before ']] at), "deliveredAt is the record's instant in UTC ("_at_")")
		// Where the instance's local time is UTC, as in the container, a local time stamp would pass the check above
		// too; the two can be told apart only where the clocks differ.
		Set local = $ZDateTime($Horolog, 3, 1, 0)
		If $Extract(local, 1, 16) '= $Extract(after, 1, 16) {
			Do $$$AssertTrue($Extract(at, 1, 16) '= $Extract(local, 1, 16), "deliveredAt is not local time ("_local_")")
		} Else {
			Do $$$LogMessage("local time is UTC here, so this run cannot tell a UTC deliveredAt from a local one")
		}
		Do $$$AssertEquals(..Col(ws, id, "firstAttemptAt"), ..Col(ws, id, "claimedAt"), "the first attempt is the claim")
		Set seen = ..Seen(ws, 1)
		Do $$$AssertEquals($List(seen, 3)_" """_$List(seen, 4)_"""", "0 """"", "the handler ran at $TLEVEL 0, holding no workspace lock")
		Do $$$AssertEquals(..Audits(ws), "handoff_delivered 1 system handoff "_id_" "_..#CID_" {""attempts"":1,""kind"":""decision_issue_raise""}", "one handoff_delivered audit row with the row's correlation id")
		Do $$$AssertEquals(..LogCids(log, "handoff_delivered", ws), ..#CID, "one handoff_delivered log line with the row's correlation id")
	} Catch ex {
		Do $$$AssertFailure("TestDelivered raised "_ex.DisplayString())
	}
	Do ..Clean(ws)
}

/// A handler that keeps failing: attempts 1 to 8, each next attempt 2, 4, 8, 16, 32, 64 and 128 seconds after the
/// attempt before it, then failed at attempt 8, with the product's message and one handoff_failed audit row;
/// firstAttemptAt is written by the first claim only. The test sets each next attempt back to now between passes
/// instead of waiting.
Method TestBackoff()
{
	Set ws = "t-wk-backoff-"_$Job
	Set saved = ##class(Contrast.Test.API).SaveSettings("CONTRAST_HANDOFF_MAX_ATTEMPTS")
	Try {
		Kill ^Contrast.Config("setting", "CONTRAST_HANDOFF_MAX_ATTEMPTS")
		Do $$$AssertEquals(##class(Contrast.Setup).Setting("CONTRAST_HANDOFF_MAX_ATTEMPTS"), 8, "the default maximum is 8")
		Do ##class(Contrast.Test.API).MakeWorkspace(ws, 1, 1)
		Set id = ..Queue(ws, 1, "decision_flag_sync", "part-1", "failed")
		Set waits = "", first = "", kept = 1
		For k = 1:1:7 {
			Do ..Due(ws)
			Do ##class(Contrast.BS.HandoffWorker).Pass()
			// The first claim writes firstAttemptAt; it is then moved 100 seconds back, as if that much time had passed,
			// so that a later claim writing its own time would be seen.
			If k = 1 {
				If ..Col(ws, id, "firstAttemptAt") '= ..Col(ws, id, "claimedAt") Set kept = 0
				Do ..Shift(ws, id, "firstAttemptAt", 100)
				Set first = ..Col(ws, id, "firstAttemptAt")
			}
			If ..Col(ws, id, "firstAttemptAt") '= first Set kept = 0
			Set wait = ..Gap(..Col(ws, id, "claimedAt"), ..Col(ws, id, "nextAttemptAt"))
			Do $$$AssertEquals(..Col(ws, id, "state")_" "_..Col(ws, id, "attempts"), "queued "_k, "attempt "_k_" failed and the row waits")
			// The record may fall in the second after the claim.
			Set waits = waits_$Select(waits = "": "", 1: " ")_$Select(wait - (2 ** k) = 1: 2 ** k, 1: wait)
		}
		Do $$$AssertEquals(waits, "2 4 8 16 32 64 128", "the waits after attempts 1 to 7")
		Do $$$AssertEquals(..Col(ws, id, "lastError"), "502 the test product refused", "lastError is the product's message")
		Do $$$AssertEquals(..Audits(ws), "", "no audit row while the row is retried")
		Do ..Due(ws)
		Do ##class(Contrast.BS.HandoffWorker).Pass()
		Do $$$AssertEquals(..Col(ws, id, "state")_" "_..Col(ws, id, "attempts"), "failed 8", "failed at attempt 8")
		If ..Col(ws, id, "firstAttemptAt") '= first Set kept = 0
		Do $$$AssertTrue((first '= "") && kept, "firstAttemptAt is written by the first claim and kept by the seven claims after it ("_first_")")
		Do $$$AssertEquals(..Audits(ws), "handoff_failed 1 system handoff "_id_" "_..#CID_" {""attempts"":8,""kind"":""decision_flag_sync""}", "one handoff_failed audit row")
		Do ..Due(ws)
		Do ##class(Contrast.BS.HandoffWorker).Pass(, .handled)
		Do $$$AssertEquals(handled_" "_..Calls(ws, id), "0 8", "a failed row is never claimed again")
		Set list = ""
		For n = 1:1:10 { Set list = list_" "_##class(Contrast.BS.HandoffWorker).Backoff(n) }
		Do $$$AssertEquals(list, " 2 4 8 16 32 64 128 256 300 300", "the wait doubles and stops at 300 seconds")
	} Catch ex {
		Do $$$AssertFailure("TestBackoff raised "_ex.DisplayString())
	}
	Do ##class(Contrast.Test.API).RestoreSettings(saved)
	Do ..Clean(ws)
}

/// "Not yet": queued again in two seconds with the attempt not counted, the first one noted in firstNotYetAt and never
/// moved by a later one. The five kinds with a window of 120 seconds (the two raise kinds, the decision's task cancel
/// and flag sync, and the humidity flag sync) fail at the first "not yet" past it; any other kind is counted once 60
/// seconds have passed since the first one, and fails at the maximum.
Method TestNotYet()
{
	Set ws = "t-wk-notyet-"_$Job
	Try {
		Do ##class(Contrast.Test.API).MakeWorkspace(ws, 1, 1)
		Set bounded = $ListBuild(..Queue(ws, 1, "decision_issue_raise", "dt-1-1", "not_yet"), ..Queue(ws, 1, "decision_task_cancel", "dt-1-2", "not_yet"), ..Queue(ws, 1, "decision_flag_sync", "part-1", "not_yet"), ..Queue(ws, 1, "humidity_flag_sync", "loc-1", "not_yet"))
		Set other = ..Queue(ws, 1, "decision_complete", "dt-1-3", "not_yet")
		Set all = bounded_$ListBuild(other)
		Do ##class(Contrast.BS.HandoffWorker).Pass()
		For i = 1:1:5 {
			Set id = $List(all, i)
			Do $$$AssertEquals(..Col(ws, id, "state")_" "_..Col(ws, id, "attempts"), "queued 0", id_": queued, the attempt not counted")
			Do $$$AssertEquals(..Col(ws, id, "firstNotYetAt"), ..Col(ws, id, "claimedAt"), id_": the first not yet is noted")
			Set gap = ..Gap(..Col(ws, id, "claimedAt"), ..Col(ws, id, "nextAttemptAt"))
			Do $$$AssertTrue((gap >= 2) && (gap <= 3), id_": the next attempt in 2 seconds ("_gap_")")
		}
		Do $$$AssertEquals(..Audits(ws), "", "no audit row")

		// Inside each window: nothing counted, and the first time stays as it is.
		For i = 1:1:4 { Do ..Back(ws, $List(bounded, i), "firstNotYetAt", 110) }
		Do ..Back(ws, other, "firstNotYetAt", 50)
		For i = 1:1:5 { Set first($List(all, i)) = ..Col(ws, $List(all, i), "firstNotYetAt") }
		Do ..Due(ws)
		Do ##class(Contrast.BS.HandoffWorker).Pass()
		Set counts = "", kept = 1
		For i = 1:1:5 {
			Set id = $List(all, i), counts = counts_..Col(ws, id, "state")_" "_..Col(ws, id, "attempts")_","
			If ..Col(ws, id, "firstNotYetAt") '= first(id) Set kept = 0
		}
		Do $$$AssertEquals(counts, "queued 0,queued 0,queued 0,queued 0,queued 0,", "110 seconds for the bounded kinds and 50 for the other: still not counted")
		Do $$$AssertTrue(kept, "a later not yet leaves firstNotYetAt as it is")

		// Past each window: the bounded kinds fail at once, the other is counted.
		For i = 1:1:4 { Do ..Back(ws, $List(bounded, i), "firstNotYetAt", 125) }
		Do ..Back(ws, other, "firstNotYetAt", 70)
		For i = 1:1:5 { Set first($List(all, i)) = ..Col(ws, $List(all, i), "firstNotYetAt") }
		Do ..Due(ws)
		Do ##class(Contrast.BS.HandoffWorker).Pass()
		For i = 1:1:4 {
			Set id = $List(bounded, i), kind = ..Col(ws, id, "kind")
			Do $$$AssertEquals(..Col(ws, id, "state")_" "_..Col(ws, id, "attempts")_" "_..Col(ws, id, "lastError"), "failed 1 not ready 120 seconds after the first not yet", kind_": failed at the first not yet past 120 seconds, and says why")
			Do $$$AssertEquals(..Col(ws, id, "firstNotYetAt"), first(id), kind_": firstNotYetAt kept by the failure")
		}
		Do $$$AssertEquals(..AuditCount(ws, "handoff_failed"), 4, "four handoff_failed audit rows")
		Do $$$AssertEquals(..Col(ws, other, "state")_" "_..Col(ws, other, "attempts"), "queued 1", "70 seconds for the other kind: counted, and queued again")
		Set gap = ..Gap(..Col(ws, other, "claimedAt"), ..Col(ws, other, "nextAttemptAt"))
		Do $$$AssertTrue((gap >= 2) && (gap <= 3), "a counted not yet still waits 2 seconds ("_gap_")")

		Do ..SetCol(ws, other, "attempts", 7)
		Do ..Due(ws)
		Do ##class(Contrast.BS.HandoffWorker).Pass()
		Do $$$AssertEquals(..Col(ws, other, "state")_" "_..Col(ws, other, "attempts")_" "_..Col(ws, other, "lastError"), "failed 8 not ready after 8 attempts", "the other kind, counted at the maximum: failed, and says why")
		Do $$$AssertEquals(..AuditCount(ws, "handoff_failed"), 5, "its handoff_failed audit row")
	} Catch ex {
		Do $$$AssertFailure("TestNotYet raised "_ex.DisplayString())
	}
	Do ..Clean(ws)
}

/// Failed attempts that are not the handler's own "failed": a thrown error, an answer that is none of the six, a
/// "raised" from a kind that raises nothing, and a handler that leaves a transaction open. Each is one counted
/// attempt with the reason in lastError.
Method TestHandlerErrors()
{
	Set ws = "t-wk-errors-"_$Job
	Try {
		Do ##class(Contrast.Test.API).MakeWorkspace(ws, 1, 1)
		Set thrown = ..Queue(ws, 1, "decision_flag_sync", "part-1", "throw")
		Set other = ..Queue(ws, 1, "decision_flag_sync", "part-2", "maybe")
		Set raised = ..Queue(ws, 1, "decision_flag_sync", "part-3", "raised")
		Set open = ..Queue(ws, 1, "decision_flag_sync", "part-4", "open_tx")
		Set sc = ##class(Contrast.BS.HandoffWorker).Pass(, .handled)
		Do $$$AssertStatusOK(sc, "the pass answers OK whatever the rows' results")
		Do $$$AssertEquals(handled_" "_$TLevel, "4 0", "four rows handled, and no transaction is left open")
		For id = thrown, other, raised, open {
			Do $$$AssertEquals(..Col(ws, id, "state")_" "_..Col(ws, id, "attempts"), "queued 1", id_": a counted attempt, queued again")
		}
		Do $$$AssertTrue(..Col(ws, thrown, "lastError") [ "the test handler threw", "a thrown error's text ("_..Col(ws, thrown, "lastError")_")")
		Do $$$AssertEquals(..Col(ws, other, "lastError"), "handler returned maybe", "an unknown answer")
		Do $$$AssertEquals(..Col(ws, raised, "lastError"), "handler returned raised", "raised from a kind that raises no issue")
		Do $$$AssertEquals(..Col(ws, open, "lastError"), "handler left a transaction open", "a transaction left open is rolled back and is a failed attempt")
		Do $$$AssertEquals(..IssuesRaised(ws), 0, "nothing counted in issuesRaised")
	} Catch ex {
		Do $$$AssertFailure("TestHandlerErrors raised "_ex.DisplayString())
	}
	While $TLevel > 0 { TRollback 1 }
	Do ..Clean(ws)
}

/// Late work is refused: a row of an ended generation, a row of an expired workspace (but a cancel kind of its current
/// generation, which still runs), and a generation that ends between the handler's call and the record. Each refused
/// row is cancelled with one late_work_refused audit row in the workspace's current generation.
Method TestLateWork()
{
	Set ended = "t-wk-ended-"_$Job, expired = "t-wk-expired-"_$Job, between = "t-wk-between-"_$Job, gone = "t-wk-gone-"_$Job
	Try {
		Do ##class(Contrast.Test.API).MakeWorkspace(ended, 1, 1)
		Set old = ..Queue(ended, 1, "decision_issue_raise", "dt-1-1", "done")
		Do ..Workspace(ended, "generation", 2)
		Do ##class(Contrast.BS.HandoffWorker).Pass()
		Do $$$AssertEquals(..Col(ended, old, "state")_" "_..Calls(ended, old), "cancelled 0", "an ended generation: cancelled, the handler never called")
		Do $$$AssertEquals(..Audits(ended), "late_work_refused 2 system handoff "_old_" "_..#CID_" {""generation"":1,""kind"":""decision_issue_raise""}", "late_work_refused in the current generation, naming the row's")

		Do ##class(Contrast.Test.API).MakeWorkspace(expired, 1, 1)
		Set work = ..Queue(expired, 1, "decision_flag_sync", "part-1", "done")
		Set cancel = ..Queue(expired, 1, "decision_task_cancel", "dt-1-1", "done")
		Do ..Workspace(expired, "state", "expired")
		Do ##class(Contrast.BS.HandoffWorker).Pass()
		Do $$$AssertEquals(..Col(expired, work, "state")_" "_..Calls(expired, work), "cancelled 0", "an expired workspace: the work is cancelled")
		Do $$$AssertEquals(..Col(expired, cancel, "state")_" "_..Calls(expired, cancel), "delivered 1", "but its cancel kind runs")
		Do $$$AssertEquals(..AuditTypes(expired), "handoff_delivered late_work_refused", "one row of each")

		Do ##class(Contrast.Test.API).MakeWorkspace(between, 1, 1)
		Set late = ..Queue(between, 1, "decision_issue_raise", "dt-1-1", "end_generation")
		Do ##class(Contrast.BS.HandoffWorker).Pass()
		Do $$$AssertEquals(..Col(between, late, "state")_" "_..Calls(between, late), "cancelled 1", "a generation ended between the call and the record: cancelled")
		Do $$$AssertEquals(..Col(between, late, "productRef")_..Col(between, late, "deliveredAt"), "", "nothing of the delivery is recorded")
		Do $$$AssertEquals($Piece(..Audits(between), " ", 1, 2), "late_work_refused 2", "late_work_refused in the new generation")
		Do $$$AssertEquals(..IssuesRaised(between), 0, "nothing counted")

		// A row whose workspace row is gone is cancelled too; with no workspace there is no generation to audit in.
		Do ##class(Contrast.Test.API).MakeWorkspace(gone, 1, 1)
		Set orphan = ..Queue(gone, 1, "decision_flag_sync", "part-1", "done")
		Do ##class(Contrast.Test.API).RemoveWorkspace(gone)
		Do ##class(Contrast.BS.HandoffWorker).Pass()
		Do $$$AssertEquals(..Col(gone, orphan, "state")_" "_..Calls(gone, orphan), "cancelled 0", "a row whose workspace is gone: cancelled, the handler never called")
		Do $$$AssertEquals(..AuditCount(gone), 0, "and no audit row")
	} Catch ex {
		Do $$$AssertFailure("TestLateWork raised "_ex.DisplayString())
	}
	Do ..Clean(ended), ..Clean(expired), ..Clean(between), ..Clean(gone)
}

/// One object's rows run one at a time in id order, compared as numbers (ho-1-2 before ho-1-10) when written in the
/// same second; an earlier row waiting for its next attempt, or a row of the object that is running, holds back the
/// later ones of its object only; the same object id in another workspace is another object.
Method TestOrder()
{
	Set ws = "t-wk-order-"_$Job, other = "t-wk-order2-"_$Job
	Try {
		Do ##class(Contrast.Test.API).MakeWorkspace(ws, 1, 1), ##class(Contrast.Test.API).MakeWorkspace(other, 1, 1)
		For n = 1:1:11 { Set ids(n) = ..Queue(ws, 1, "decision_issue_raise", "dt-1-1", "done") }
		Set elsewhere = ..Queue(other, 1, "decision_issue_raise", "dt-1-1", "done")
		Do ..SameSecond(ws)
		Do ##class(Contrast.BS.HandoffWorker).Pass(, .handled)
		Do $$$AssertEquals(handled, 12, "every row handled in one pass")
		Set order = ""
		For n = 1:1:11 { Set order = order_" "_$List(..Seen(ws, n), 1) }
		Do $$$AssertEquals(order, " ho-1-1 ho-1-2 ho-1-3 ho-1-4 ho-1-5 ho-1-6 ho-1-7 ho-1-8 ho-1-9 ho-1-10 ho-1-11", "in id order, by number")
		Do $$$AssertEquals(..Col(other, elsewhere, "state"), "delivered", "the row of the other workspace too")

		Set first = ..Queue(ws, 1, "decision_issue_raise", "dt-1-2", "failed")
		Set second = ..Queue(ws, 1, "decision_issue_raise", "dt-1-2", "done")
		Set third = ..Queue(ws, 1, "decision_issue_raise", "dt-1-3", "done")
		Do ##class(Contrast.BS.HandoffWorker).Pass(, .handled)
		Do $$$AssertEquals(..Col(ws, first, "state")_" "_..Col(ws, first, "attempts"), "queued 1", "the first row failed and waits")
		Do $$$AssertEquals(..Col(ws, second, "state")_" "_..Calls(ws, second), "queued 0", "the later row of its object waits behind it")
		Do $$$AssertEquals(..Col(ws, third, "state"), "delivered", "another object's row is not held back")
		Do ..SetCol(ws, first, "answer", "done")
		Do ..Due(ws)
		Do ##class(Contrast.BS.HandoffWorker).Pass()
		Do $$$AssertEquals(..Col(ws, first, "state")_" "_..Col(ws, second, "state"), "delivered delivered", "then both run, in order")
		Set n = $Get(^IRIS.Temp.ContrastWorkerTest("seen", ws))
		Do $$$AssertEquals($List(..Seen(ws, n - 1), 1)_" "_$List(..Seen(ws, n), 1), first_" "_second, "the first before the second")

		// A row of an object that another pass is running holds back every other row of its object, an earlier one
		// too, and only those.
		Set before = ..Queue(ws, 1, "decision_issue_raise", "dt-1-4", "done")
		Set busy = ..Queue(ws, 1, "decision_issue_raise", "dt-1-4", "done")
		Set behind = ..Queue(ws, 1, "decision_issue_raise", "dt-1-4", "done")
		Set free = ..Queue(ws, 1, "decision_issue_raise", "dt-1-5", "done")
		Do ..SetCol(ws, busy, "state", "running"), ..SetCol(ws, busy, "attempts", 1), ..SetCol(ws, busy, "claimedAt", ..Now())
		Do ##class(Contrast.BS.HandoffWorker).Pass(, .handled)
		Do $$$AssertEquals(handled_" "_..Col(ws, before, "state")_" "_..Calls(ws, before)_" "_..Col(ws, behind, "state")_" "_..Calls(ws, behind), "1 queued 0 queued 0", "while a row of the object runs, neither the row before it nor the row behind it is claimed")
		Do $$$AssertEquals(..Col(ws, free, "state"), "delivered", "another object's row is")
		Do ..SetCol(ws, busy, "state", "delivered")
		Do ##class(Contrast.BS.HandoffWorker).Pass()
		Do $$$AssertEquals(..Col(ws, before, "state")_" "_..Col(ws, behind, "state"), "delivered delivered", "once the running row has ended, both run")
		Set n = $Get(^IRIS.Temp.ContrastWorkerTest("seen", ws))
		Do $$$AssertEquals($List(..Seen(ws, n - 1), 1)_" "_$List(..Seen(ws, n), 1), before_" "_behind, "in id order")
	} Catch ex {
		Do $$$AssertFailure("TestOrder raised "_ex.DisplayString())
	}
	Do ..Clean(ws), ..Clean(other)
}

/// The workspace lock not granted at the record: the row goes back to queued in two seconds with its attempt not
/// counted, and nothing is recorded. The next pass runs the handler again and records it; a raised issue is not
/// counted in issuesRaised at its delivery, then or later.
Method TestLockBusyAndIssuesRaised()
{
	Set ws = "t-wk-lock-"_$Job
	Set saved = ##class(Contrast.Test.API).SaveSettings("CONTRAST_LOCK_WAIT_SECONDS")
	Try {
		Do ##class(Contrast.Test.API).PutSetting("CONTRAST_LOCK_WAIT_SECONDS", "1")
		Do ##class(Contrast.Test.API).MakeWorkspace(ws, 1, 1)
		Set id = ..Queue(ws, 1, "decision_issue_raise", "dt-1-1", "raised")
		Do $System.Event.Clear($Job)
		Job ##class(Contrast.Test.API).HoldLock(ws, 4, $Job)
		Do $$$AssertEquals($System.Event.Wait("", 20), 1, "another process holds the workspace lock")
		Do ##class(Contrast.BS.HandoffWorker).Pass(, .handled)
		Do $$$AssertEquals(handled_" "_..Calls(ws, id), "1 1", "the handler ran")
		Do $$$AssertEquals(..Col(ws, id, "state")_" "_..Col(ws, id, "attempts")_" "_..IssuesRaised(ws), "queued 0 0", "lock busy: queued, the attempt not counted, nothing counted")
		Set gap = ..Gap(..Now(), ..Col(ws, id, "nextAttemptAt"))
		Do $$$AssertTrue((gap >= 1) && (gap <= 2), "due again about 2 seconds after the record ("_gap_")")
		Do $$$AssertEquals(..Audits(ws), "", "no audit row")
		Do $$$AssertEquals($System.Event.Wait("", 20), 1, "the other process let the lock go")
		Do ..Due(ws)
		Do ##class(Contrast.BS.HandoffWorker).Pass()
		Do $$$AssertEquals(..Col(ws, id, "state")_" "_..Col(ws, id, "attempts")_" "_..Calls(ws, id), "delivered 1 2", "the next pass runs the handler again and records it")
		Do $$$AssertEquals(..IssuesRaised(ws), 0, "the raised issue is not counted at its delivery")
		Do $$$AssertEquals(..AuditTypes(ws), "handoff_delivered", "one delivery audited")
		Do ..Due(ws)
		Do ##class(Contrast.BS.HandoffWorker).Pass(, .handled)
		Do $$$AssertEquals(handled_" "_..IssuesRaised(ws), "0 0", "nor on a later pass")
		Set done = ..Queue(ws, 1, "decision_issue_raise", "dt-1-2", "done")
		Do ##class(Contrast.BS.HandoffWorker).Pass()
		Do $$$AssertEquals(..Col(ws, done, "state")_" "_..IssuesRaised(ws), "delivered 0", "a raise row that answers done counts nothing")
	} Catch ex {
		Do $$$AssertFailure("TestLockBusyAndIssuesRaised raised "_ex.DisplayString())
	}
	Do ##class(Contrast.Test.API).RestoreSettings(saved)
	Do ..Clean(ws)
}

/// A decision_complete row not delivered 60 seconds after its first attempt fails at once, whatever its attempt
/// count; one younger than that waits. A row that reaches the deadline through its own claims fails the same way,
/// counted from its first claim. A late row of an ended generation is cancelled instead, and one whose workspace lock
/// is busy is left for the next pass.
Method TestDecisionDeadline()
{
	Set ws = "t-wk-deadline-"_$Job, ended = "t-wk-deadline-ended-"_$Job, busy = "t-wk-deadline-busy-"_$Job
	Set saved = ##class(Contrast.Test.API).SaveSettings("CONTRAST_LOCK_WAIT_SECONDS")
	Try {
		Do ##class(Contrast.Test.API).MakeWorkspace(ws, 1, 1)
		// Rows given a first attempt by hand, and a next attempt that is not due, so that no claim touches them.
		Set late = ..Queue(ws, 1, "decision_complete", "dt-1-1", "done")
		Set young = ..Queue(ws, 1, "decision_complete", "dt-1-2", "done")
		Do ..SetCol(ws, late, "attempts", 2), ..SetCol(ws, late, "firstAttemptAt", ..Now(-70)), ..SetCol(ws, late, "nextAttemptAt", ..Now(60))
		Do ..SetCol(ws, young, "attempts", 2), ..SetCol(ws, young, "firstAttemptAt", ..Now(-30)), ..SetCol(ws, young, "nextAttemptAt", ..Now(60))
		Do ##class(Contrast.BS.HandoffWorker).Pass()
		Do $$$AssertEquals(..Col(ws, late, "state")_" "_..Col(ws, late, "lastError")_" "_..Calls(ws, late), "failed decision deadline passed 0", "70 seconds after its first attempt: failed, the handler not called")
		Do $$$AssertEquals(..Col(ws, young, "state"), "queued", "30 seconds after: still queued")
		Do $$$AssertEquals(..Audits(ws), "handoff_failed 1 system handoff "_late_" "_..#CID_" {""attempts"":2,""kind"":""decision_complete""}", "one handoff_failed audit row")

		// Through real claims: the first claim writes firstAttemptAt, which is then moved 50 seconds back as if that
		// time had passed; the second claim keeps it; 20 seconds more and the deadline has passed.
		Set real = ..Queue(ws, 1, "decision_complete", "dt-1-3", "failed")
		Do ##class(Contrast.BS.HandoffWorker).Pass()
		Do $$$AssertEquals(..Col(ws, real, "state")_" "_..Col(ws, real, "attempts"), "queued 1", "the first claim failed and the row waits")
		Do $$$AssertEquals(..Col(ws, real, "firstAttemptAt"), ..Col(ws, real, "claimedAt"), "the first claim wrote firstAttemptAt")
		Do ..Shift(ws, real, "firstAttemptAt", 50)
		Set first = ..Col(ws, real, "firstAttemptAt")
		Do ..SetCol(ws, real, "nextAttemptAt", ..Now(-1))
		Do ##class(Contrast.BS.HandoffWorker).Pass()
		Do $$$AssertEquals(..Col(ws, real, "state")_" "_..Col(ws, real, "attempts")_" "_..Calls(ws, real), "queued 2 2", "50 seconds: claimed again, failed again")
		Do $$$AssertEquals(..Col(ws, real, "firstAttemptAt"), first, "the second claim kept firstAttemptAt")
		Do ..Shift(ws, real, "firstAttemptAt", 20)
		Do ##class(Contrast.BS.HandoffWorker).Pass()
		Do $$$AssertEquals(..Col(ws, real, "state")_" "_..Col(ws, real, "lastError")_" "_..Calls(ws, real), "failed decision deadline passed 2", "70 seconds after its first claim: failed at the start of the pass")
		Do $$$AssertEquals(..AuditCount(ws, "handoff_failed"), 2, "audited")

		// A late row of an ended generation: cancelled, late_work_refused in the current generation.
		Do ##class(Contrast.Test.API).MakeWorkspace(ended, 1, 1)
		Set old = ..Queue(ended, 1, "decision_complete", "dt-1-1", "done")
		Do ..SetCol(ended, old, "attempts", 1), ..SetCol(ended, old, "firstAttemptAt", ..Now(-70)), ..SetCol(ended, old, "nextAttemptAt", ..Now(60))
		Do ..Workspace(ended, "generation", 2)
		Do ##class(Contrast.BS.HandoffWorker).Pass()
		Do $$$AssertEquals(..Col(ended, old, "state")_" "_..Calls(ended, old), "cancelled 0", "a late row of an ended generation: cancelled")
		Do $$$AssertEquals(..Audits(ended), "late_work_refused 2 system handoff "_old_" "_..#CID_" {""generation"":1,""kind"":""decision_complete""}", "late_work_refused in the current generation")

		// A late row whose workspace lock is busy: left as it is for the next pass, which fails it.
		Do ##class(Contrast.Test.API).PutSetting("CONTRAST_LOCK_WAIT_SECONDS", "1")
		Do ##class(Contrast.Test.API).MakeWorkspace(busy, 1, 1)
		Set held = ..Queue(busy, 1, "decision_complete", "dt-1-1", "done")
		Do ..SetCol(busy, held, "attempts", 1), ..SetCol(busy, held, "firstAttemptAt", ..Now(-70)), ..SetCol(busy, held, "nextAttemptAt", ..Now(60))
		Do $System.Event.Clear($Job)
		Job ##class(Contrast.Test.API).HoldLock(busy, 3, $Job)
		Do $$$AssertEquals($System.Event.Wait("", 20), 1, "another process holds the workspace lock")
		Do ##class(Contrast.BS.HandoffWorker).Pass()
		Do $$$AssertEquals(..Col(busy, held, "state")_" "_..Col(busy, held, "lastError")_" "_..AuditCount(busy), "queued  0", "lock busy: the late row is left queued, nothing audited")
		Do $$$AssertEquals($System.Event.Wait("", 20), 1, "the other process let the lock go")
		Do ##class(Contrast.BS.HandoffWorker).Pass()
		Do $$$AssertEquals(..Col(busy, held, "state")_" "_..AuditCount(busy, "handoff_failed"), "failed 1", "the next pass fails it")
	} Catch ex {
		Do $$$AssertFailure("TestDecisionDeadline raised "_ex.DisplayString())
	}
	Do ##class(Contrast.Test.API).RestoreSettings(saved)
	Do ..Clean(ws), ..Clean(ended), ..Clean(busy)
}

/// Two passes started at once, one in another process, on twenty slow rows of five objects, four rows each: each row
/// is claimed and run once, the two passes together handle every row, and each object's rows run one after another in
/// id order, never two at once.
Method TestTwoPassesAtOnce()
{
	Set ws = "t-wk-twice-"_$Job
	Try {
		Do ##class(Contrast.Test.API).MakeWorkspace(ws, 1, 1)
		For n = 1:1:20 { Set ids(n) = ..Queue(ws, 1, "decision_issue_raise", "dt-1-"_((n - 1) \ 4 + 1), "slow") }
		Do ..SameSecond(ws)
		Kill ^IRIS.Temp.ContrastWorkerTest("job")
		Do $System.Event.Clear($Job)
		Job ##class(Contrast.Test.Worker).PassJob($Job, "one")
		Set child = $ZChild
		Do $$$AssertEquals($System.Event.Wait("", 20), 1, "the other process is ready")
		Do $System.Event.Signal(child)
		Do ##class(Contrast.BS.HandoffWorker).Pass(, .mine)
		Do $$$AssertEquals($System.Event.Wait("", 60), 1, "the other process's pass ended")
		Set theirs = $Get(^IRIS.Temp.ContrastWorkerTest("job", "one", "handled"))
		Do $$$AssertEquals($Get(^IRIS.Temp.ContrastWorkerTest("job", "one", "status")), 1, "the other pass answered OK")
		Do $$$AssertEquals(mine + theirs, 20, "the two passes handled 20 rows ("_mine_" and "_theirs_")")
		Do $$$AssertTrue((mine > 0) && (theirs > 0), "both passes claimed rows")
		Set once = 1, apart = 1, jobs = ""
		For n = 1:1:20 {
			If ..Calls(ws, ids(n)) '= 1 Set once = 0
			If ..Col(ws, ids(n), "state") '= "delivered" Set once = 0
			Set span = $Get(^IRIS.Temp.ContrastWorkerTest("span", ws, ids(n)))
			If span = "" {
				Set apart = 0
			} ElseIf (n - 1) # 4 {
				// Not the first row of its object: it started after the row before it ended.
				Set before = $Get(^IRIS.Temp.ContrastWorkerTest("span", ws, ids(n - 1)))
				If (before = "") || ($List(span, 1) < $List(before, 2)) Set apart = 0
			}
		}
		For n = 1:1:20 { Set jobs($List(..Seen(ws, n), 2)) = "" }
		Do $$$AssertTrue(once, "each row was run once and delivered once")
		Do $$$AssertTrue(apart, "each object's rows ran one after another, in id order")
		Do $$$AssertEquals($Data(jobs($Job)) + $Data(jobs(child)), 2, "rows were run in both processes")
		Do $$$AssertEquals(..AuditCount(ws, "handoff_delivered")_" "_..AuditCount(ws), "20 20", "one delivery audited per row, nothing else")
	} Catch ex {
		Do $$$AssertFailure("TestTwoPassesAtOnce raised "_ex.DisplayString())
	}
	Do ..Clean(ws)
}

/// Two passes race for one row: the test holds the row's SQL lock until both passes are waiting on a lock, so both
/// have looked for due rows before either can claim. The row is still claimed once, run once and delivered once.
Method TestClaimRace()
{
	Set ws = "t-wk-race-"_$Job
	Try {
		Do ##class(Contrast.Test.API).MakeWorkspace(ws, 1, 1)
		Set id = ..Queue(ws, 1, "decision_issue_raise", "dt-1-1", "done")
		Set rid = ..RowId(ws, id)
		Kill ^IRIS.Temp.ContrastWorkerTest("job")
		Do $System.Event.Clear($Job)
		TStart
		Set up = ##class(%SQL.Statement).%ExecDirect(, "UPDATE Contrast_Data.Handoff SET lastError = 'held by the test' WHERE %ID = ?", rid)
		Do $$$AssertEquals(up.%ROWCOUNT, 1, "the test holds the row's lock in an open transaction")
		Job ##class(Contrast.Test.Worker).PassJob($Job, "a")
		Set a = $ZChild
		Job ##class(Contrast.Test.Worker).PassJob($Job, "b")
		Set b = $ZChild
		Do $$$AssertEquals($System.Event.Wait("", 20) + $System.Event.Wait("", 20), 2, "both processes are ready")
		Do $System.Event.Signal(a), $System.Event.Signal(b)
		Do $$$AssertTrue(..BothWaiting(a, b, 8, .states), "both passes wait on a lock while the test holds the row ("_states_")")
		TRollback 1
		Do $$$AssertEquals($System.Event.Wait("", 30) + $System.Event.Wait("", 30), 2, "both passes ended")
		Set result = ""
		For key = "a", "b" { Set result = result_$Get(^IRIS.Temp.ContrastWorkerTest("job", key, "status"))_" " }
		Do $$$AssertEquals(result, "1 1 ", "both passes answered OK")
		Set handled = $Get(^IRIS.Temp.ContrastWorkerTest("job", "a", "handled")) + $Get(^IRIS.Temp.ContrastWorkerTest("job", "b", "handled"))
		Do $$$AssertEquals(handled_" "_..Calls(ws, id), "1 1", "one claim between them, and the handler run once")
		Do $$$AssertEquals(..Col(ws, id, "state")_" "_..Col(ws, id, "attempts")_" "_..AuditCount(ws, "handoff_delivered"), "delivered 1 1", "delivered with one attempt, one delivery audited")
	} Catch ex {
		Do $$$AssertFailure("TestClaimRace raised "_ex.DisplayString())
	}
	While $TLevel > 0 { TRollback 1 }
	Do ..Clean(ws)
}

/// A record that matches no row, because another claim took the row while its handler ran, changes nothing, counts
/// nothing and audits nothing, and the log says the claim was lost. The test handler's answer "steal" stands in for
/// the other claim: it gives the row another claim time, then answers raised.
Method TestClaimLost()
{
	Set ws = "t-wk-lost-"_$Job
	Try {
		Do ##class(Contrast.Test.API).MakeWorkspace(ws, 1, 1)
		Set id = ..Queue(ws, 1, "decision_issue_raise", "dt-1-1", "steal")
		Set log = ##class(Contrast.Test.API).LastLogId()
		Do ##class(Contrast.BS.HandoffWorker).Pass(, .handled)
		Do $$$AssertEquals(handled_" "_..Calls(ws, id), "1 1", "the row was claimed and its handler ran")
		Do $$$AssertEquals(..Col(ws, id, "state")_" "_..Col(ws, id, "attempts")_" "_..Col(ws, id, "claimedAt"), "running 1 2000-01-01 00:00:00", "the record changed nothing of the row the other claim holds")
		Do $$$AssertEquals(..Col(ws, id, "productRef")_..Col(ws, id, "deliveredAt"), "", "nothing of the delivery is recorded")
		Do $$$AssertEquals(..IssuesRaised(ws), 0, "the raised issue is not counted")
		Do $$$AssertEquals(..AuditCount(ws), 0, "no audit row")
		Do $$$AssertEquals(..LogCids(log, "handoff_claim_lost", ws)_"|"_..LogCids(log, "handoff_delivered", ws), ..#CID_"|", "one handoff_claim_lost log line with the row's correlation id, no delivery")
	} Catch ex {
		Do $$$AssertFailure("TestClaimLost raised "_ex.DisplayString())
	}
	Do ..Clean(ws)
}

/// An error while recording puts the row back to queued in two seconds with its attempt not counted, and the log line
/// names the cause by its code, never by its text. The error is made by an audit row whose id is already taken: the
/// workspace's audit counter is cleared after a first delivery. Cause composes the code for each kind of error.
Method TestRecordError()
{
	Set ws = "t-wk-recerr-"_$Job
	Try {
		Do ##class(Contrast.Test.API).MakeWorkspace(ws, 1, 1)
		Set one = ..Queue(ws, 1, "decision_flag_sync", "part-1", "done")
		Do ##class(Contrast.BS.HandoffWorker).Pass()
		Do $$$AssertEquals(..Col(ws, one, "state")_" "_..AuditCount(ws), "delivered 1", "a first row delivered and audited")
		Kill ^Contrast.Seq(ws, 1, "au")
		Set two = ..Queue(ws, 1, "decision_flag_sync", "part-2", "done")
		Set log = ##class(Contrast.Test.API).LastLogId()
		Do ##class(Contrast.BS.HandoffWorker).Pass(, .handled)
		Do $$$AssertEquals(handled_" "_..Calls(ws, two), "1 1", "the second row was claimed and its handler ran")
		Do $$$AssertEquals(..Col(ws, two, "state")_" "_..Col(ws, two, "attempts")_" "_..Col(ws, two, "lastError")_" "_..Col(ws, two, "deliveredAt"), "queued 0  ", "its record failed: queued, the attempt not counted, nothing recorded")
		Set gap = ..Gap(..Now(), ..Col(ws, two, "nextAttemptAt"))
		Do $$$AssertTrue((gap >= 1) && (gap <= 2), "due again about 2 seconds later ("_gap_")")
		Do $$$AssertEquals(..AuditCount(ws), 1, "no second audit row")
		Set detail = ..LogDetails(log, "handoff_record_failed", ws)
		Do $$$AssertTrue(detail [ (two_" decision_flag_sync attempt 1 not recorded (status "), "the log line names the row and the cause's code ("_detail_")")
		Do $$$AssertEquals(..LogCids(log, "handoff_record_failed", ws), ..#CID, "with the row's correlation id")

		Try { Set x = 1 / 0 } Catch e { Set system = ##class(Contrast.BS.HandoffWorker).Cause(e) }
		Set sql = ##class(Contrast.BS.HandoffWorker).Cause(##class(%Exception.SQL).CreateFromSQLCODE(-110, "a message from elsewhere"))
		Set status = ##class(Contrast.BS.HandoffWorker).Cause(##class(%Exception.StatusException).CreateFromStatus($$$ERROR($$$GeneralError, "a message from elsewhere")))
		Do $$$AssertEquals(system_"|"_sql_"|"_status, "<DIVIDE>|SQLCODE -110|status 5001", "Cause gives a system error's name, an SQLCODE and a status code, and no message text")
	} Catch ex {
		Do $$$AssertFailure("TestRecordError raised "_ex.DisplayString())
	}
	Do ..Clean(ws)
}

/// The humidity decision's two failure points. While their class is not compiled, a pass runs and fails a row as
/// before. With the class compiled (a stand-in the test compiles where no such class exists), the late analyses are
/// failed at the start of each pass, outside any transaction, and a row failed for good, at its maximum or past its
/// decision deadline, is told to HandoffFailed inside the record's transaction and under its workspace lock, with its
/// last error. An error status from it rolls the record back, and the row is run again.
Method TestHumidityFailurePoints()
{
	Set ws = "t-wk-humid-"_$Job, worker = "Contrast.BS.HandoffWorker"
	Set saved = ##class(Contrast.Test.API).SaveSettings("CONTRAST_HANDOFF_MAX_ATTEMPTS")
	Try {
		Do ..RemoveWeather()
		Set real = ##class(%Dictionary.ClassDefinition).%ExistsId(..#WEATHER)
		If real Do $$$LogMessage(..#WEATHER_" is in this instance, so no stand-in is compiled and only the plain pass is tested")
		Do ##class(Contrast.Test.API).PutSetting("CONTRAST_HANDOFF_MAX_ATTEMPTS", "1")
		Do ##class(Contrast.Test.API).MakeWorkspace(ws, 1, 1)
		If 'real {
			Do $$$AssertEquals($ClassMethod(worker, "Provided", ..#WEATHER, "HandoffFailed")_$ClassMethod(worker, "Provided", ..#WEATHER, "FailLateAnalyses"), "00", "with no class, neither failure point is provided")
		}
		Set plain = ..Queue(ws, 1, "humidity_flag_sync", "loc-1", "failed")
		Set sc = ##class(Contrast.BS.HandoffWorker).Pass(, .handled)
		Do $$$AssertStatusOK(sc, "the pass answers OK")
		Do $$$AssertEquals(handled_" "_..Col(ws, plain, "state")_" "_..AuditCount(ws, "handoff_failed"), "1 failed 1", "the row fails and is audited")
		If real Quit

		Do $$$AssertStatusOK(..CompileWeather(), "the stand-in compiles")
		Do $$$AssertEquals($ClassMethod(worker, "Provided", ..#WEATHER, "HandoffFailed")_$ClassMethod(worker, "Provided", ..#WEATHER, "FailLateAnalyses"), "11", "both failure points are provided")
		Set one = ..Queue(ws, 1, "humidity_flag_sync", "loc-2", "failed")
		Set sc = ##class(Contrast.BS.HandoffWorker).Pass()
		Do $$$AssertStatusOK(sc, "the pass answers OK")
		Do $$$AssertEquals($Get(^IRIS.Temp.ContrastWorkerTest("weather", "late"))_" "_$Get(^IRIS.Temp.ContrastWorkerTest("weather", "late", 1)), "1 0", "FailLateAnalyses is called once at the start of the pass, outside any transaction")
		Do $$$AssertEquals(..Col(ws, one, "state")_" "_$Get(^IRIS.Temp.ContrastWorkerTest("weather", "failed")), "failed 1", "the row fails, and HandoffFailed is called once")
		Set call = $Get(^IRIS.Temp.ContrastWorkerTest("weather", "failed", 1))
		Do $$$AssertEquals($ListToString(call, "|"), one_"|1|"_ws_"|502 the test product refused|failed", "with the row as recorded, inside the record's transaction and under its workspace lock")

		// An error status from the failure point rolls the record back: queued again, uncounted, nothing audited.
		Set ^IRIS.Temp.ContrastWorkerTest("weather", "refuse") = 1
		Set two = ..Queue(ws, 1, "humidity_flag_sync", "loc-3", "failed")
		Set audits = ..AuditCount(ws)
		Do ##class(Contrast.BS.HandoffWorker).Pass()
		Kill ^IRIS.Temp.ContrastWorkerTest("weather", "refuse")
		Do $$$AssertEquals($Get(^IRIS.Temp.ContrastWorkerTest("weather", "failed")), 2, "HandoffFailed is called for the second row")
		Do $$$AssertEquals(..Col(ws, two, "state")_" "_..Col(ws, two, "attempts")_" "_..AuditCount(ws), "queued 0 "_audits, "its error rolls the record back: queued, uncounted, no audit row")
		Do ..Due(ws)
		Do ##class(Contrast.BS.HandoffWorker).Pass()
		Do $$$AssertEquals(..Col(ws, two, "state")_" "_$Get(^IRIS.Temp.ContrastWorkerTest("weather", "failed")), "failed 3", "the next pass fails it and tells HandoffFailed again")

		// A decision_complete row past its deadline is told too.
		Set late = ..Queue(ws, 1, "decision_complete", "dt-1-1", "done")
		Do ..SetCol(ws, late, "attempts", 1), ..SetCol(ws, late, "firstAttemptAt", ..Now(-70)), ..SetCol(ws, late, "nextAttemptAt", ..Now(60))
		Do ##class(Contrast.BS.HandoffWorker).Pass()
		Set call = $Get(^IRIS.Temp.ContrastWorkerTest("weather", "failed", 4))
		Do $$$AssertEquals(..Col(ws, late, "state")_" "_$ListToString(call, "|"), "failed "_late_"|1|"_ws_"|decision deadline passed|failed", "a row past its decision deadline is told, inside the record's transaction and under the lock")

		Do ..RemoveWeather()
		Do $$$AssertEquals($ClassMethod(worker, "Provided", ..#WEATHER, "HandoffFailed"), 0, "the stand-in is removed")
	} Catch ex {
		Do $$$AssertFailure("TestHumidityFailurePoints raised "_ex.DisplayString())
	}
	Kill ^IRIS.Temp.ContrastWorkerTest("weather")
	Do ..RemoveWeather()
	Do ##class(Contrast.Test.API).RestoreSettings(saved)
	Do ..Clean(ws)
}

/// The packing hand-offs' failure point: a packing_task_create row that is retried leaves the approval's packing
/// operation pending; once it fails for good, the operation that waits on its task is failed with
/// product_call_failed, in the record's transaction.
Method TestPackingFailurePoint()
{
	Set ws = "t-wk-packing-"_$Job
	Set saved = ##class(Contrast.Test.API).SaveSettings("CONTRAST_HANDOFF_MAX_ATTEMPTS")
	Try {
		Do ##class(Contrast.Test.API).PutSetting("CONTRAST_HANDOFF_MAX_ATTEMPTS", "2")
		Do ##class(Contrast.Test.API).MakeWorkspace(ws, 1, 1)
		Set operationId = ""
		Quit:'$$$AssertTrue(##class(Contrast.Workspace).Lock(ws), "the test takes the workspace lock")
		TStart
		Set sc = ##class(Contrast.Workspace).RecordOperation(ws, 1, .operationId, "handoff", "packing_task", "pt-1-1", "pending", ..#CID)
		TCommit
		Do ##class(Contrast.Workspace).Unlock(ws)
		Quit:'$$$AssertStatusOK(sc, "a pending packing operation is recorded for task pt-1-1 ("_operationId_")")
		Set id = ..Queue(ws, 1, "packing_task_create", "pt-1-1", "failed")
		Do ##class(Contrast.BS.HandoffWorker).Pass()
		Do $$$AssertEquals(..Col(ws, id, "state")_" "_..Col(ws, id, "attempts")_" "_..Operation(ws, operationId), "queued 1 pending ", "a retried row leaves the operation pending")
		Do ..Due(ws)
		Do ##class(Contrast.BS.HandoffWorker).Pass()
		Do $$$AssertEquals(..Col(ws, id, "state")_" "_..Col(ws, id, "attempts"), "failed 2", "the row fails at the maximum")
		Do $$$AssertEquals(..Operation(ws, operationId), "failed product_call_failed", "and its operation fails with product_call_failed")
	} Catch ex {
		Do $$$AssertFailure("TestPackingFailurePoint raised "_ex.DisplayString())
	}
	While $TLevel > 0 { TRollback 1 }
	Do ##class(Contrast.Workspace).Unlock(ws)
	Do ##class(Contrast.Test.API).RestoreSettings(saved)
	Do ..Clean(ws)
}

/// The worker's start resumes the install's pending stages before anything else: with no marker it starts as before;
/// with a marker, inside a transaction, the resume's refusal is logged and the start still answers OK, which shows the
/// resume is asked. The marker is written inside the test's own transaction while the test holds the marker's lock, so
/// no other process starts the stages for it, and the rollback takes it away. A marker already there is left alone.
Method TestResumeAtStart()
{
	Set held = 0
	Try {
		If ##class(Contrast.Setup).Pending() {
			Do $$$LogMessage("an install's stages are pending on this instance, so the test leaves its marker alone")
			Quit
		}
		Set service = ##class(Contrast.BS.HandoffWorker).%New("Contrast.BS.HandoffWorker")
		Set log = ##class(Contrast.Test.API).LastLogId()
		Do $$$AssertStatusOK(service.OnInit(), "with no marker the start answers OK")
		Do $$$AssertEquals(..LogDetails(log, "stage_resume_failed", ""), "", "and logs no resume fault")
		Do $$$AssertEquals(..LogDetails(log, "handoff_worker_started", ""), "job "_$Job, "and logs its start")

		Lock +^Contrast.Install("pending"):10
		Set held = $Test
		Quit:'$$$AssertTrue(held, "the test holds the marker's lock")
		Set log = ##class(Contrast.Test.API).LastLogId()
		TStart
		Set ^Contrast.Install("pending") = $ListBuild("", "", "", "t-worker")
		Set sc = service.OnInit()
		TRollback 1
		Do $$$AssertStatusOK(sc, "with a marker and the resume refused, the start still answers OK")
		Set detail = ..LogDetails(log, "stage_resume_failed", "")
		Do $$$AssertTrue(detail [ "never started inside a transaction", "the resume was asked, and its refusal is logged ("_detail_")")
		Do $$$AssertTrue(detail [ "Contrast.Setup).Wait()", "with the command that starts the stages")
		Do $$$AssertEquals(..LogDetails(log, "handoff_worker_started", ""), "job "_$Job, "the start is logged after it")
		Do $$$AssertEquals(##class(Contrast.Setup).Pending(), 0, "the rollback took the test's marker away")
	} Catch ex {
		Do $$$AssertFailure("TestResumeAtStart raised "_ex.DisplayString())
	}
	While $TLevel > 0 { TRollback 1 }
	If held Lock -^Contrast.Install("pending")
}

/// A row left running by a job that stopped, claimed three minutes ago, is put back to queued at the start of the next
/// pass, its attempt not counted, and logged; a later row of its object, which it held, then runs after it. A row
/// claimed a minute ago is left running.
Method TestTakeBack()
{
	Set ws = "t-wk-takeback-"_$Job
	Try {
		Do ##class(Contrast.Test.API).MakeWorkspace(ws, 1, 1)
		Set stale = ..Queue(ws, 1, "decision_issue_raise", "dt-1-1", "done")
		Do ..SetCol(ws, stale, "state", "running"), ..SetCol(ws, stale, "attempts", 1), ..Back(ws, stale, "claimedAt", 180), ..Back(ws, stale, "firstAttemptAt", 180)
		Set fresh = ..Queue(ws, 1, "decision_issue_raise", "dt-1-2", "done")
		Do ..SetCol(ws, fresh, "state", "running"), ..SetCol(ws, fresh, "attempts", 1), ..Back(ws, fresh, "claimedAt", 60), ..Back(ws, fresh, "firstAttemptAt", 60)
		Set later = ..Queue(ws, 1, "decision_issue_raise", "dt-1-1", "done")
		Do ..Due(ws)
		Set log = ##class(Contrast.Test.API).LastLogId()
		Do ##class(Contrast.BS.HandoffWorker).Pass(, .handled)
		Do $$$AssertEquals(..Col(ws, stale, "state")_" "_..Col(ws, stale, "attempts"), "queued 0", "the row running three minutes after its claim is queued again, its attempt not counted")
		Set gap = ..Gap(..Now(), ..Col(ws, stale, "nextAttemptAt"))
		Do $$$AssertTrue((gap >= 1) && (gap <= 2), "due in 2 seconds ("_gap_")")
		Do $$$AssertEquals(..LogCids(log, "handoff_taken_back", ws), ..#CID, "one handoff_taken_back log line, with the row's correlation id")
		Do $$$AssertEquals(..Col(ws, fresh, "state")_" "_..Col(ws, fresh, "attempts"), "running 1", "the row claimed a minute ago is left running")
		Do $$$AssertEquals(handled_" "_..Col(ws, later, "state"), "0 queued", "the later row of the same object still waits for the earlier one")
		Do ..Due(ws)
		Do ##class(Contrast.BS.HandoffWorker).Pass(, .handled)
		Do $$$AssertEquals(handled_" "_..Col(ws, stale, "state")_" "_..Col(ws, stale, "attempts")_" "_..Col(ws, later, "state"), "2 delivered 1 delivered", "the next pass runs the row once, then the later row of its object")
		Do $$$AssertEquals(..Col(ws, fresh, "state"), "running", "the row claimed a minute ago is still running")
	} Catch ex {
		Do $$$AssertFailure("TestTakeBack raised "_ex.DisplayString())
	}
	Do ..Clean(ws)
}

/// An operator's retry of a bounded row starts a new window: the row's first "not yet" was three minutes ago, and
/// after the retry its next "not yet" is not counted and becomes the new first one, so the row stays queued.
Method TestRetryNewWindow()
{
	Set ws = "t-wk-retry-"_$Job
	Try {
		Do ##class(Contrast.Test.API).MakeWorkspace(ws, 1, 1)
		Set id = ..Queue(ws, 1, "decision_task_cancel", "dt-1-1", "not_yet")
		Do ..SetCol(ws, id, "state", "failed"), ..SetCol(ws, id, "attempts", 1), ..SetCol(ws, id, "lastError", "not ready 120 seconds after the first not yet")
		Do ..Back(ws, id, "firstAttemptAt", 180), ..Back(ws, id, "firstNotYetAt", 180), ..Back(ws, id, "claimedAt", 5)
		Do $$$AssertStatusOK(##class(Contrast.Operator).RetryHandoff(ws, id), "the retry answers OK")
		Do $$$AssertEquals(..Col(ws, id, "state")_" "_..Col(ws, id, "attempts")_" "_..Col(ws, id, "firstNotYetAt"), "queued 0 ", "queued with attempts 0 and the first not yet cleared")
		Do ..Due(ws)
		Do ##class(Contrast.BS.HandoffWorker).Pass(, .handled)
		Do $$$AssertEquals(handled_" "_..Col(ws, id, "state")_" "_..Col(ws, id, "attempts"), "1 queued 0", "its next not yet is not counted, and the row stays queued")
		Do $$$AssertEquals(..Col(ws, id, "firstNotYetAt"), ..Col(ws, id, "claimedAt"), "that not yet is the new first one")
		Do $$$AssertEquals(..AuditCount(ws, "handoff_failed"), 0, "no handoff_failed audit row")
	} Catch ex {
		Do $$$AssertFailure("TestRetryNewWindow raised "_ex.DisplayString())
	}
	Do ..Clean(ws)
}

/// The cube sync at the end of a pass. A row in each of our three tables, the lots', the shortages' and the damp
/// spells', written with the cube marker in one transaction as a publication writes them, leaves each of the three
/// cubes one fact behind its table until one pass, which synchronises all three and clears the marker; taking the rows
/// away again is synchronised the same way. With no marker the sync does nothing, and inside a transaction it is
/// refused and leaves the marker and the cubes as they were. The marker the test found is put back.
Method TestCubeSync()
{
	Set ws = "t-wk-cubes-"_$Job, lot = "t-wk-cube-lot-"_$Job, episode = "t-wk-cube-ep-"_$Job, today = +$Horolog
	Set hadMarker = ($Data(^Contrast.CubeDirty) # 2), marker = $Get(^Contrast.CubeDirty)
	Try {
		Set ^Contrast.CubeDirty = ..UtcNow()
		Do $$$AssertStatusOK(##class(Contrast.BS.HandoffWorker).Pass(), "a first pass brings the cubes level with their tables")
		Do $$$AssertEquals(..CubeLags()_" "_$Data(^Contrast.CubeDirty), "0,0,0 0", "each of the three cubes equals its table and the marker is clear")
		Do $$$AssertStatusOK(##class(Contrast.BS.HandoffWorker).SyncCubes(), "with no marker the sync answers OK")

		Set now = ..UtcNow()
		TStart
		&sql(INSERT INTO Contrast_Data.LotEligibility (workspaceId, generation, lotId, partId, planId, planningDate, windowDate, band, quantity, freeQuantity)
			VALUES (:ws, 1, :lot, 'PART001', 'pl-t-1', :today, :today, 'inside_window', 777, 777))
		Set inserted = SQLCODE
		&sql(INSERT INTO Contrast_Data.ShortageState (workspaceId, generation, episodeId, partId, planId, planRevision, planningDate, state, decisionRequired,
				ordersOverdue, ordersToday, ordersNext7Days, ordersLater, ordersBlocked, ordersOnlyBlocker, unitsShort, eligibleUnits, evidenceRevision, isCurrent, updatedAt)
			VALUES (:ws, 1, :episode, 'PART001', 'pl-t-1', 1, :today, 'decision_required', 1, 0, 1, 0, 0, 1, 1, 5, 0, 1, 1, :now))
		Set inserted = inserted + SQLCODE
		&sql(INSERT INTO Contrast_Data.ExposureEpisode (id, source, state, firstHourAt, lastHourAt, hours, peakPct, thresholdPct, minHours, isNewest, openedAt, endedAt)
			VALUES (:episode, 'live', 'ended', '2026-12-20 01:00:00', '2026-12-20 06:00:00', 6, 90, 85, 6, 0, :now, :now))
		Set inserted = inserted + SQLCODE
		Set ^Contrast.CubeDirty = ..UtcNow()
		TCommit
		If '$$$AssertEquals(inserted, 0, "a row in each of the three tables is written with the marker") Quit
		Set before = ..CubeUnits()
		Do $$$AssertEquals(..CubeLags(), "1,1,1", "until a pass each cube lags its table by the one row")
		Do $$$AssertEquals(..TableUnits() - before, 777, "and the stock cube by the row's units")

		TStart
		Set sc = ##class(Contrast.BS.HandoffWorker).SyncCubes()
		Do $$$AssertTrue($$$ISERR(sc) && ($System.Status.GetErrorText(sc) [ "transaction"), "inside a transaction the sync is refused")
		TRollback 1
		Do $$$AssertEquals(($Get(^Contrast.CubeDirty) '= "")_" "_..CubeLags(), "1 1,1,1", "the marker stays set and the cubes unchanged")

		Do $$$AssertStatusOK(##class(Contrast.BS.HandoffWorker).Pass(), "one pass answers OK")
		Do $$$AssertEquals($Data(^Contrast.CubeDirty), 0, "one pass clears the marker")
		Do $$$AssertEquals(..CubeLags(), "0,0,0", "and each of the three cubes equals its table")
		Do $$$AssertEquals(..CubeUnits() - before, 777, "the stock cube with the row's units")

		TStart
		&sql(DELETE FROM Contrast_Data.LotEligibility WHERE workspaceId = :ws)
		&sql(DELETE FROM Contrast_Data.ShortageState WHERE workspaceId = :ws)
		&sql(DELETE FROM Contrast_Data.ExposureEpisode WHERE id = :episode)
		Set ^Contrast.CubeDirty = ..UtcNow()
		TCommit
		Do ##class(Contrast.BS.HandoffWorker).Pass()
		Do $$$AssertEquals($Data(^Contrast.CubeDirty)_" "_..CubeLags(), "0 0,0,0", "the rows taken away are synchronised by the next pass, and the marker cleared")
		Do $$$AssertEquals(..CubeUnits(), before, "the stock cube is back to its units before the row")
	} Catch ex {
		Do $$$AssertFailure("TestCubeSync raised "_ex.DisplayString())
	}
	While $TLevel > 0 { TRollback 1 }
	&sql(DELETE FROM Contrast_Data.LotEligibility WHERE workspaceId = :ws)
	&sql(DELETE FROM Contrast_Data.ShortageState WHERE workspaceId = :ws)
	&sql(DELETE FROM Contrast_Data.ExposureEpisode WHERE id = :episode)
	Set ^Contrast.CubeDirty = ..UtcNow()
	Do ##class(Contrast.BS.HandoffWorker).SyncCubes()
	If hadMarker {
		Set ^Contrast.CubeDirty = marker
	} Else {
		Kill ^Contrast.CubeDirty
	}
}

/// A change marked while the sync runs is not lost: the sync clears the marker only if it still holds the value read
/// before the sync. A cube of the test's own, over a table of the test's own, writes a new marker value while its one
/// changed row is synchronised, as a publication would that commits during the sync. After that sync the new value is
/// still set; the next sync, with nothing new to read, clears it. The test's cube and table are removed at the end.
Method TestCubeSyncKeepsNewMark()
{
	Set hadMarker = ($Data(^Contrast.CubeDirty) # 2), marker = $Get(^Contrast.CubeDirty)
	Try {
		If '$$$AssertStatusOK(..CompileSyncCube(), "the test's table and cube compile") Quit
		If '$$$AssertStatusOK(##class(%DeepSee.Utils).%BuildCube(..#SYNCCUBE, 0, 0), "and the cube builds over the empty table") Quit
		&sql(INSERT INTO Contrast_Test.WorkerSyncRow (n) VALUES (1))
		If '$$$AssertEquals(SQLCODE, 0, "a row of the test's table is written") Quit
		Set ^Contrast.CubeDirty = ..UtcNow()
		Do $$$AssertStatusOK(##class(Contrast.BS.HandoffWorker).SyncCubes(..#SYNCCUBE), "the sync answers OK")
		Do $$$AssertEquals(##class(%DeepSee.Utils).%GetCubeFactCount(..#SYNCCUBE), 1, "and read the row")
		Do $$$AssertEquals($Get(^Contrast.CubeDirty), "marked while the sync ran 1", "a marker written while the sync ran stays set")
		Do $$$AssertStatusOK(##class(Contrast.BS.HandoffWorker).SyncCubes(..#SYNCCUBE), "the next sync answers OK")
		Do $$$AssertEquals($Data(^Contrast.CubeDirty), 0, "and clears the marker, with nothing new to read")
	} Catch ex {
		Do $$$AssertFailure("TestCubeSyncKeepsNewMark raised "_ex.DisplayString())
	}
	Do ..RemoveSyncCube()
	If hadMarker {
		Set ^Contrast.CubeDirty = marker
	} Else {
		Kill ^Contrast.CubeDirty
	}
}

/// A sync that fails writes its warning once for each value of the marker, not on every pass while the failure
/// lasts, and leaves the marker set: two failing syncs under one marker write one line, and a new marker value writes
/// the next. The marker the test found is put back.
Method TestCubeSyncWarnsOnce()
{
	Set hadMarker = ($Data(^Contrast.CubeDirty) # 2), marker = $Get(^Contrast.CubeDirty)
	Set cube = "ContrastNoSuchCube"
	Try {
		Kill ^||Contrast.CubeSyncWarned
		Set after = ..LastLogId()
		Set ^Contrast.CubeDirty = "2026-12-11 09:14:33"
		Set sc = ##class(Contrast.BS.HandoffWorker).SyncCubes(cube)
		Do $$$AssertTrue($$$ISERR(sc) && ($System.Status.GetErrorText(sc) [ cube), "a sync that fails answers an error naming the cube")
		Set sc = ##class(Contrast.BS.HandoffWorker).SyncCubes(cube)
		Do $$$AssertTrue($$$ISERR(sc), "and fails again on the next pass")
		Do $$$AssertEquals(..LogCount(after, "cube_sync_failed"), 1, "two failures under one marker write one warning")
		Do $$$AssertEquals($Get(^Contrast.CubeDirty), "2026-12-11 09:14:33", "and the marker stays set")
		Set ^Contrast.CubeDirty = "2026-12-11 09:14:35"
		Do ##class(Contrast.BS.HandoffWorker).SyncCubes(cube)
		Do $$$AssertEquals(..LogCount(after, "cube_sync_failed"), 2, "a new marker value writes the next")
	} Catch ex {
		Do $$$AssertFailure("TestCubeSyncWarnsOnce raised "_ex.DisplayString())
	}
	Kill ^||Contrast.CubeSyncWarned
	If hadMarker {
		Set ^Contrast.CubeDirty = marker
	} Else {
		Kill ^Contrast.CubeDirty
	}
}

/// The cube mark is written and removed under one lock. Two marks written at once differ, and each still starts with
/// its UTC time, which the readiness check dates. A writer whose transaction is still open holds the mark's lock until
/// it commits: meanwhile the sync leaves the writer's mark set, and once it has committed the next sync removes it.
/// The writer is a job of the test's own; if the test stops while that job is still in its transaction, the job is
/// told to commit and its end is awaited, so no later test meets its lock. The mark the test found is put back.
Method TestCubeMarkLock()
{
	Set hadMarker = ($Data(^Contrast.CubeDirty) # 2), marker = $Get(^Contrast.CubeDirty), worker = "Contrast.BS.HandoffWorker", child = 0
	Try {
		Do $ClassMethod(worker, "MarkCubes")
		Set one = $Get(^Contrast.CubeDirty)
		Do $ClassMethod(worker, "MarkCubes")
		Set two = $Get(^Contrast.CubeDirty)
		Do $$$AssertTrue((one '= "") && (one '= two), "two marks written at once differ ("_one_", "_two_")")
		Do $$$AssertTrue($Extract(two, 1, 19) ? 4N1"-"2N1"-"2N1" "2N1":"2N1":"2N, "and each starts with its UTC time")
		Do $$$AssertTrue(##class(Contrast.BI.Dashboard).MarkerWait() >= 0, "which the readiness check dates")
		Do $$$AssertStatusOK($ClassMethod(worker, "SyncCubes"), "a sync answers OK")
		Do $$$AssertEquals($Data(^Contrast.CubeDirty), 0, "and removes the mark")

		Do $System.Event.Clear($Job)
		Kill ^IRIS.Temp.ContrastWorkerTest("markjob")
		Job ##class(Contrast.Test.Worker).MarkJob($Job)
		Set child = $ZChild
		If '$$$AssertEquals($System.Event.Wait("", 20), 1, "setup: a writer marks the cubes inside its transaction and keeps it open") Quit
		Set marked = $Get(^Contrast.CubeDirty)
		Do $$$AssertTrue(marked '= "", "setup: the writer's mark is set ("_marked_")")
		Do $$$AssertStatusOK($ClassMethod(worker, "SyncCubes"), "a sync while the writer's transaction is open answers OK")
		Do $$$AssertEquals($Get(^Contrast.CubeDirty), marked, "and leaves the writer's mark set")
		Do $System.Event.Signal(child)
		If '$$$AssertEquals($System.Event.Wait("", 20), 1, "setup: the writer commits") Quit
		Do $$$AssertEquals($Get(^IRIS.Temp.ContrastWorkerTest("markjob", "committed")), 1, "setup: the writer's transaction is committed")
		Do $$$AssertStatusOK($ClassMethod(worker, "SyncCubes"), "the next sync answers OK")
		Do $$$AssertEquals($Data(^Contrast.CubeDirty), 0, "and removes the mark")
	} Catch ex {
		Do $$$AssertFailure("TestCubeMarkLock raised "_ex.DisplayString())
	}
	If (child > 0) && '$Data(^IRIS.Temp.ContrastWorkerTest("markjob", "committed")) {
		Do $System.Event.Signal(child)
		For i = 1:1:40 { Quit:'$Data(^$Job(child))  Hang 1 }
	}
	Kill ^IRIS.Temp.ContrastWorkerTest("markjob")
	If hadMarker {
		Set ^Contrast.CubeDirty = marker
	} Else {
		Kill ^Contrast.CubeDirty
	}
}

/// Run as a job by <method>TestCubeMarkLock</method>: opens a transaction, marks the cubes, signals <var>parent</var>,
/// waits for the parent's signal, commits and signals again.
ClassMethod MarkJob(parent As %Integer)
{
	Do $System.Event.Clear($Job)
	TStart
	Do ##class(Contrast.BS.HandoffWorker).MarkCubes()
	Do $System.Event.Signal(parent)
	Do $System.Event.Wait("", 30)
	TCommit
	Set ^IRIS.Temp.ContrastWorkerTest("markjob", "committed") = 1
	Do $System.Event.Signal(parent)
}

/// A writer never marks the cubes without the mark's lock. A job holds the lock as the sync does between comparing the
/// mark with the value it read and removing it; a writer that cannot get the lock in its wait throws, writes no mark,
/// and its transaction rolls back, so the sync's removal takes no mark of a change still to be made. Once the lock is
/// free, the writer's work done again marks the cubes, and the next sync removes that mark. A writer that names no
/// wait, as every caller does, outlasts a job that holds the lock two seconds longer than the sync's own wait, and
/// marks the cubes once the job lets go.
Method TestCubeMarkWaits()
{
	Set hadMarker = ($Data(^Contrast.CubeDirty) # 2), marker = $Get(^Contrast.CubeDirty), worker = "Contrast.BS.HandoffWorker", child = 0
	Try {
		Do $$$AssertEquals($Parameter(worker, "MARKWRITEWAIT") > $Parameter(worker, "MARKWAIT"), 1, "a writer waits longer for the lock than the sync")
		Set seen = "2026-11-30 08:00:00 read by the sync "_$Job
		Set ^Contrast.CubeDirty = seen
		Do $System.Event.Clear($Job)
		Kill ^IRIS.Temp.ContrastWorkerTest("syncjob")
		Job ##class(Contrast.Test.Worker).SyncJob($Job)
		Set child = $ZChild
		If '$$$AssertEquals($System.Event.Wait("", 20), 1, "setup: a job holds the mark's lock, having read the mark") Quit
		// The writer as its callers are: its transaction commits when the mark is written, and rolls back when it throws.
		Set threw = "", t0 = $ZHorolog
		TStart
		Try {
			Do $ClassMethod(worker, "MarkCubes", "", 1)
			TCommit
		} Catch ex {
			Set threw = $System.Status.GetErrorText(ex.AsStatus())
		}
		While $TLevel > 0 { TRollback 1 }
		Do $$$AssertTrue(threw [ "the cubes were not marked for the next sync: their mark's lock was busy for 1 seconds", "a writer that does not get the lock throws ("_threw_")")
		Do $$$AssertTrue(($ZHorolog - t0) >= 0.9, "after its wait")
		Do $$$AssertEquals($Get(^Contrast.CubeDirty), seen, "and writes no mark of its own")
		Do $System.Event.Signal(child)
		If '$$$AssertEquals($System.Event.Wait("", 20), 1, "setup: the job removes the mark it read and lets the lock go") Quit
		Set child = 0
		Do $$$AssertEquals($Data(^Contrast.CubeDirty), 0, "setup: the mark it read is removed")
		TStart
		Do $ClassMethod(worker, "MarkCubes", "", 1)
		TCommit
		Set again = $Get(^Contrast.CubeDirty)
		Do $$$AssertTrue(again '= "", "the writer's work done again marks the cubes ("_again_")")
		Do $$$AssertStatusOK($ClassMethod(worker, "SyncCubes"), "a sync answers OK")
		Do $$$AssertEquals($Data(^Contrast.CubeDirty), 0, "and removes that mark")

		Set hold = $Parameter(worker, "MARKWAIT") + 2, seen = "2026-11-30 08:00:00 held by the sync "_$Job
		Set ^Contrast.CubeDirty = seen
		Do $System.Event.Clear($Job)
		Kill ^IRIS.Temp.ContrastWorkerTest("syncjob")
		Job ##class(Contrast.Test.Worker).SyncJob($Job, hold)
		Set child = $ZChild
		If '$$$AssertEquals($System.Event.Wait("", 20), 1, "setup: a job holds the mark's lock for "_hold_" seconds") Quit
		Set threw = "", t0 = $ZHorolog
		TStart
		Try {
			Do $ClassMethod(worker, "MarkCubes")
			TCommit
		} Catch ex {
			Set threw = $System.Status.GetErrorText(ex.AsStatus())
		}
		While $TLevel > 0 { TRollback 1 }
		Do $$$AssertEquals(threw, "", "a writer with the default wait outlasts a hold longer than the sync's wait")
		Do $$$AssertTrue(($ZHorolog - t0) >= (hold - 1), "it waited for the lock ("_($ZHorolog - t0)_" s)")
		Set again = $Get(^Contrast.CubeDirty)
		Do $$$AssertTrue((again '= "") && (again '= seen), "and marks the cubes once the job lets go ("_again_")")
		If '$$$AssertEquals($System.Event.Wait("", 20), 1, "setup: the job ends") Quit
		Set child = 0
	} Catch ex {
		Do $$$AssertFailure("TestCubeMarkWaits raised "_ex.DisplayString())
	}
	While $TLevel > 0 { TRollback 1 }
	If child > 0 {
		Do $System.Event.Signal(child)
		For i = 1:1:40 { Quit:'$Data(^$Job(child))  Hang 1 }
	}
	Kill ^IRIS.Temp.ContrastWorkerTest("syncjob")
	If hadMarker {
		Set ^Contrast.CubeDirty = marker
	} Else {
		Kill ^Contrast.CubeDirty
	}
}

/// Run as a job by <method>TestCubeMarkWaits</method>: takes the mark's lock and reads the mark, as the sync does,
/// signals <var>parent</var>, waits for the parent's signal (or, with <var>hold</var> above 0, for that many seconds),
/// then removes the mark when it still holds the value read, lets the lock go and signals again.
ClassMethod SyncJob(parent As %Integer, hold As %Integer = 0)
{
	Do $System.Event.Clear($Job)
	Lock +^Contrast.CubeDirty:10
	Set seen = $Get(^Contrast.CubeDirty)
	Do $System.Event.Signal(parent)
	Do $System.Event.Wait("", $Select(hold > 0: hold, 1: 30))
	Kill:($Get(^Contrast.CubeDirty) = seen) ^Contrast.CubeDirty
	Lock -^Contrast.CubeDirty
	Set ^IRIS.Temp.ContrastWorkerTest("syncjob", "done") = 1
	Do $System.Event.Signal(parent)
}

/// A row whose result cannot be recorded is not run again without end: while the record keeps failing (here its
/// audit, whose sequence the test takes away before each pass, so each new audit row takes the number of one there
/// already) the row goes back to queued, uncounted, and its handler runs again; at
/// the fifth such failure in a row the row is recorded failed, with the reason as its last error and one error line,
/// and no pass claims it again. A pass whose record finds the workspace's lock busy, between two failed records, puts
/// the row back and keeps the count. A row whose record works again in time starts its count afresh.
Method TestRecordFailureEnds()
{
	Set ws = "t-wk-recend-"_$Job, worker = "Contrast.BS.HandoffWorker"
	Try {
		Do ##class(Contrast.Test.API).MakeWorkspace(ws, 1, 1)
		Set one = ..Queue(ws, 1, "decision_flag_sync", "part-1", "done")
		Do ##class(Contrast.BS.HandoffWorker).Pass()
		If '$$$AssertEquals(..Col(ws, one, "state"), "delivered", "setup: a first row is delivered and audited") Quit
		Set tries = $Parameter(worker, "RECORDTRIES")
		Do $$$AssertEquals(tries, 5, "five failed records in a row end a row")

		// Two failed records, then one that works: the count starts again.
		Set again = ..Queue(ws, 1, "decision_flag_sync", "part-2", "done")
		Set audit = $Get(^Contrast.Seq(ws, 1, "au"))
		For i = 1:1:2 {
			Kill ^Contrast.Seq(ws, 1, "au")
			Do ..Due(ws)
			Do ##class(Contrast.BS.HandoffWorker).Pass()
		}
		Do $$$AssertEquals(..Col(ws, again, "state")_" "_..Col(ws, again, "attempts")_" "_..Calls(ws, again), "queued 0 2", "two failed records leave the row queued, uncounted, after two runs")
		Set ^Contrast.Seq(ws, 1, "au") = audit
		Do ..Due(ws)
		Do ##class(Contrast.BS.HandoffWorker).Pass()
		Do $$$AssertEquals(..Col(ws, again, "state"), "delivered", "a record that works delivers it")
		Do $$$AssertEquals($Data(^Contrast.HandoffWorker("unrecorded", ..RowId(ws, again))), 0, "and its count is cleared")

		Set two = ..Queue(ws, 1, "decision_flag_sync", "part-3", "done")
		Set log = ##class(Contrast.Test.API).LastLogId()
		For i = 1:1:(tries - 1) {
			Kill ^Contrast.Seq(ws, 1, "au")
			Do ..Due(ws)
			Do ##class(Contrast.BS.HandoffWorker).Pass()
		}
		Do $$$AssertEquals(..Col(ws, two, "state")_" "_..Col(ws, two, "attempts")_" "_..Calls(ws, two), "queued 0 "_(tries - 1), "after "_(tries - 1)_" failed records the row is still queued, uncounted, and has run "_(tries - 1)_" times")
		Set lines = ..LogDetails(log, "handoff_record_failed", ws)
		Do $$$AssertTrue(lines [ ("(try "_(tries - 1)_" of "_tries_")"), "each failed record's line counts its try ("_lines_")")

		// A pass whose record finds the workspace's lock busy puts the row back and keeps the count.
		Set hold = ##class(Contrast.Setup).Setting("CONTRAST_LOCK_WAIT_SECONDS") + 4
		Do $System.Event.Clear($Job)
		Job ##class(Contrast.Test.API).HoldLock(ws, hold, $Job)
		Quit:'$$$AssertEquals($System.Event.Wait("", 20), 1, "setup: another process holds the workspace's lock")
		Do ..Due(ws)
		Do ##class(Contrast.BS.HandoffWorker).Pass()
		Do $$$AssertEquals(..Col(ws, two, "state")_" "_..Col(ws, two, "attempts")_" "_..Calls(ws, two), "queued 0 "_tries, "a pass with the lock busy puts the row back, uncounted")
		Do $$$AssertEquals($ListGet($Get(^Contrast.HandoffWorker("unrecorded", ..RowId(ws, two))), 2), tries - 1, "and keeps the count of its failed records")
		Quit:'$$$AssertEquals($System.Event.Wait("", hold + 10), 1, "setup: the other process lets the lock go")

		Kill ^Contrast.Seq(ws, 1, "au")
		Do ..Due(ws)
		Do ##class(Contrast.BS.HandoffWorker).Pass()
		Set why = ..Col(ws, two, "lastError")
		Do $$$AssertEquals(..Col(ws, two, "state")_" "_..Col(ws, two, "attempts")_" "_..Calls(ws, two), "failed 1 "_(tries + 1), "at the "_tries_"th failed record the row is recorded failed, at its first counted attempt")
		Do $$$AssertTrue(why [ ("its result was not recorded after "_tries_" tries (status "), "with the reason as its last error ("_why_")")
		Set failed = ..LogDetails(log, "handoff_failed", ws)
		Do $$$AssertTrue(failed [ "was not told of the failure", "and one error line says its decision issue or task was not told ("_failed_")")
		Do $$$AssertEquals($Data(^Contrast.HandoffWorker("unrecorded", ..RowId(ws, two))), 0, "its count is cleared")
		Do ..Due(ws)
		Do ##class(Contrast.BS.HandoffWorker).Pass(, .handled)
		Do $$$AssertEquals(handled_" "_..Calls(ws, two), "0 "_(tries + 1), "and no later pass claims it or runs it again")
	} Catch ex {
		Do $$$AssertFailure("TestRecordFailureEnds raised "_ex.DisplayString())
	}
	Kill ^Contrast.HandoffWorker("unrecorded")
	Do ..Clean(ws)
}

/// A decision_complete row past its deadline whose failure cannot be recorded (its audit, as in
/// <method>TestRecordFailureEnds</method>) is not tried again without end: at the fifth such failure in a row it is written failed with the reason, and no later pass meets it.
Method TestLateDecisionFailureEnds()
{
	Set ws = "t-wk-lateend-"_$Job, worker = "Contrast.BS.HandoffWorker"
	Try {
		Do ##class(Contrast.Test.API).MakeWorkspace(ws, 1, 1)
		Set one = ..Queue(ws, 1, "decision_flag_sync", "part-1", "done")
		Do ##class(Contrast.BS.HandoffWorker).Pass()
		If '$$$AssertEquals(..Col(ws, one, "state"), "delivered", "setup: a first row is delivered and audited") Quit
		Set late = ..Queue(ws, 1, "decision_complete", "dt-1-1", "done")
		Do ..SetCol(ws, late, "attempts", 1), ..SetCol(ws, late, "firstAttemptAt", ..Now(-70)), ..SetCol(ws, late, "nextAttemptAt", ..#PARKED)
		Set tries = $Parameter(worker, "RECORDTRIES")
		For i = 1:1:(tries - 1) {
			Kill ^Contrast.Seq(ws, 1, "au")
			Do ##class(Contrast.BS.HandoffWorker).Pass()
		}
		Do $$$AssertEquals(..Col(ws, late, "state"), "queued", "after "_(tries - 1)_" failed records the late row is still queued")
		Kill ^Contrast.Seq(ws, 1, "au")
		Do ##class(Contrast.BS.HandoffWorker).Pass()
		Set why = ..Col(ws, late, "lastError")
		Do $$$AssertEquals(..Col(ws, late, "state"), "failed", "at the "_tries_"th it is written failed")
		Do $$$AssertTrue((why [ "decision deadline passed") && (why [ ("not recorded after "_tries_" tries")), "with the reason ("_why_")")
		Do $$$AssertEquals($Data(^Contrast.HandoffWorker("unrecorded", ..RowId(ws, late))), 0, "and its count is cleared")
	} Catch ex {
		Do $$$AssertFailure("TestLateDecisionFailureEnds raised "_ex.DisplayString())
	}
	Kill ^Contrast.HandoffWorker("unrecorded")
	Do ..Clean(ws)
}

/// A bounded "not yet" counts only once it is past its window: at exactly 120 seconds after the first one it is still
/// inside, one second later it is past.
Method TestWindowPast()
{
	Set worker = "Contrast.BS.HandoffWorker", first = "2026-12-11 09:00:00"
	Do $$$AssertEquals($ClassMethod(worker, "Past", first, "2026-12-11 09:01:59", 120), 0, "119 seconds after the first not yet: inside the window")
	Do $$$AssertEquals($ClassMethod(worker, "Past", first, "2026-12-11 09:02:00", 120), 0, "120 seconds: still inside")
	Do $$$AssertEquals($ClassMethod(worker, "Past", first, "2026-12-11 09:02:01", 120), 1, "121 seconds: past it")
	Do $$$AssertEquals($ClassMethod(worker, "Past", "2026-12-11 23:59:30", "2026-12-12 00:01:31", 120), 1, "across midnight too")
}

/// The status of failing the late analyses is kept: an error writes one warning line naming its code, a second pass
/// with the same error writes none, an OK status clears the note, and the same error after it writes the line again.
/// Each of the two kinds is noted on its own. Then the same in real passes: while the test point
/// <code>^Contrast.TestFailAt("late_analyses", kind)</code> makes failing the late analyses answer an error, two passes
/// write one warning line, a pass without it clears the note, and the next pass with it writes the line again; the
/// humidity kind the same way while its class is compiled. The passes claim no row.
Method TestLateAnalysesKept()
{
	Set worker = "Contrast.BS.HandoffWorker", error = $$$ERROR($$$GeneralError, "a test error")
	Try {
		Kill ^||Contrast.LateWarned
		Set after = ..LastLogId()
		Do $ClassMethod(worker, "LateKept", "shortage", error)
		Do $ClassMethod(worker, "LateKept", "shortage", error)
		Do $$$AssertEquals(..LogCount(after, "late_analyses_not_failed"), 1, "the same error twice writes one warning")
		Set detail = ..LogText(after, "late_analyses_not_failed")
		Do $$$AssertTrue((detail [ "shortage analyses past their deadline could not be failed") && (detail [ "5001"), "naming the kind and the error's code ("_detail_")")
		Do $ClassMethod(worker, "LateKept", "humidity", error)
		Do $$$AssertEquals(..LogCount(after, "late_analyses_not_failed"), 2, "the other kind is noted on its own")
		Do $ClassMethod(worker, "LateKept", "shortage", $$$OK)
		Do $ClassMethod(worker, "LateKept", "shortage", error)
		Do $$$AssertEquals(..LogCount(after, "late_analyses_not_failed"), 3, "after an OK status the same error writes the line again")

		Set kinds = "shortage"_$Select(##class(Contrast.BS.HandoffWorker).Provided($Parameter(worker, "WEATHERCALLBACKS"), "FailLateAnalyses"): ",humidity", 1: "")
		For k = 1:1:$Length(kinds, ",") {
			Set kind = $Piece(kinds, ",", k)
			Kill ^||Contrast.LateWarned
			Set ^Contrast.TestFailAt("late_analyses", kind) = 1
			Set after = ..LastLogId()
			Do $$$AssertStatusOK(##class(Contrast.BS.HandoffWorker).Pass(0), "a pass whose "_kind_" late analyses answer an error answers OK")
			Do $$$AssertStatusOK(##class(Contrast.BS.HandoffWorker).Pass(0), "and so does the next")
			Do $$$AssertEquals(..LogCount(after, "late_analyses_not_failed"), 1, "the two passes write one warning")
			Set detail = ..LogText(after, "late_analyses_not_failed")
			Do $$$AssertTrue(detail [ (kind_" analyses past their deadline could not be failed"), "naming the "_kind_" kind ("_detail_")")
			Kill ^Contrast.TestFailAt("late_analyses", kind)
			Do $$$AssertStatusOK(##class(Contrast.BS.HandoffWorker).Pass(0), "a pass without the error answers OK")
			Set ^Contrast.TestFailAt("late_analyses", kind) = 1
			Do $$$AssertStatusOK(##class(Contrast.BS.HandoffWorker).Pass(0), "and the error again")
			Kill ^Contrast.TestFailAt("late_analyses", kind)
			Do $$$AssertEquals(..LogCount(after, "late_analyses_not_failed"), 2, "writes the warning again after a pass without it")
		}
	} Catch ex {
		Do $$$AssertFailure("TestLateAnalysesKept raised "_ex.DisplayString())
	}
	Kill ^Contrast.TestFailAt("late_analyses")
	Kill ^||Contrast.LateWarned
}

/// The answers a decision process kept while its workspace's lock stayed busy, planted as the shortage's and the
/// humidity decision's processes write them (<code>^Contrast.KeptChoice</code>), each recorded at the start of the
/// next pass by the callback the process would have called:
/// <ul><li>a decision and a failure of each process are recorded, and their nodes go;</li>
/// <li>an answer for a row already final gets one <code>late_work_refused</code> audit row naming its decision task,
/// and goes; one for a row of an ended generation gets the one audit row its callback writes, and goes;</li>
/// <li>a kept failure of each process for a row of an ended generation gets the one audit row its callback writes, and
/// goes;</li>
/// <li>an answer whose workspace is still busy stays, and so does the workspace's next answer, which the pass does not
/// wait for again; the pass after the lock is let go records both;</li>
/// <li>a node that names no process of ours, and one for a product issue of no decision issue of ours, are dropped
/// with a warning each, and stop none of the others;</li>
/// <li>a later pass writes nothing more.</li></ul>
Method TestKeptAnswers()
{
	Set ws = "t-wk-kept-"_$Job, ended = "t-wk-kepte-"_$Job, busy = "t-wk-keptb-"_$Job, child = 0, hold = 0
	Set saved = ##class(Contrast.Test.API).SaveSettings("CONTRAST_HUMIDITY_ROUTE"), prefix = "CONTRAST-TEST-KEPT-"_$Job_"-"
	Set shortage = "Contrast.Shortage", weather = ..#WEATHER
	// key: workspace, generation of the row, subject, state, chosen option, process, step, letter, failure, task id
	Set cases("sd") = $ListBuild(ws, 1, "shortage", "deciding", "ask_dock", shortage, "decided", "A", "", "")
	Set cases("sf") = $ListBuild(ws, 1, "shortage", "awaiting_decision", "", shortage, "failed", "", "500 the product's status call failed", "")
	Set cases("sx") = $ListBuild(ws, 1, "shortage", "decided", "ask_dock", shortage, "failed", "", "500 the product's status call failed", "9001")
	Set cases("se") = $ListBuild(ended, 1, "shortage", "deciding", "ask_dock", shortage, "decided", "A", "", "")
	Set cases("sg") = $ListBuild(ended, 1, "shortage", "awaiting_decision", "", shortage, "failed", "", "500 the product's status call failed", "")
	Set cases("sb") = $ListBuild(busy, 1, "shortage", "deciding", "ask_dock", shortage, "decided", "A", "", "")
	Set cases("hd") = $ListBuild(ws, 1, "humidity", "deciding", "inspect", weather, "decided", "A", "", "")
	Set cases("hf") = $ListBuild(ws, 1, "humidity", "awaiting_decision", "", weather, "failed", "", "500 the product's status call failed", "")
	Set cases("hx") = $ListBuild(ws, 1, "humidity", "cancelled", "", weather, "decided", "B", "", "9002")
	Set cases("he") = $ListBuild(ended, 1, "humidity", "deciding", "inspect", weather, "decided", "A", "", "")
	Set cases("hg") = $ListBuild(ended, 1, "humidity", "awaiting_decision", "", weather, "failed", "", "500 the product's status call failed", "")
	Set cases("hb") = $ListBuild(busy, 1, "humidity", "deciding", "inspect", weather, "decided", "A", "", "")
	Try {
		Do ..RemoveWeather()
		Quit:'$$$AssertTrue(##class(Contrast.BS.HandoffWorker).Provided(weather, "DecisionCompleted"), "setup: the humidity decision's callbacks are compiled")
		// The issue API's route, so a recorded humidity decision queues no flag sync for the pass to run.
		Do ##class(Contrast.Test.API).PutSetting("CONTRAST_HUMIDITY_ROUTE", "api")
		Do ##class(Contrast.Test.API).MakeWorkspace(ws, 1, 1)
		Do ##class(Contrast.Test.API).MakeWorkspace(ended, 2, 1)
		Do ##class(Contrast.Test.API).MakeWorkspace(busy, 1, 1)
		Set key = "", n = 0
		For {
			Set key = $Order(cases(key), 1, c)
			Quit:key=""
			Set n = n + 1, id = $Select($List(c, 3) = "humidity": "dh", 1: "di")_"-1-KEPT-"_key
			Do ..KeptRow($List(c, 1), $List(c, 2), id, $List(c, 3), $List(c, 4), $List(c, 5), prefix_key, $List(c, 10), n)
			Set ^Contrast.KeptChoice(prefix_key) = $ListBuild($List(c, 6), $List(c, 7), $List(c, 8), $List(c, 9), "2026-11-30 08:00:00")
		}
		Set ^Contrast.KeptChoice(prefix_"zz-bad") = $ListBuild("Contrast.Nothing", "decided", "A", "", "2026-11-30 08:00:00")
		Set ^Contrast.KeptChoice(prefix_"zz-none") = $ListBuild(shortage, "failed", "", "500 the product's status call failed", "2026-11-30 08:00:00")

		Set hold = ##class(Contrast.Setup).Setting("CONTRAST_LOCK_WAIT_SECONDS") + 4
		Do $System.Event.Clear($Job)
		Job ##class(Contrast.Test.API).HoldLock(busy, hold, $Job)
		Set child = $ZChild
		Quit:'$$$AssertEquals($System.Event.Wait("", 20), 1, "setup: another process holds the lock of "_busy)
		Set after = ..LastLogId(), t0 = $ZHorolog
		Do $$$AssertStatusOK(##class(Contrast.BS.HandoffWorker).Pass(0), "a pass answers OK")
		Set took = $ZHorolog - t0, wait = +##class(Contrast.Setup).Setting("CONTRAST_LOCK_WAIT_SECONDS")
		Do $$$AssertTrue(took < (2 * wait), "and waits for the busy workspace once, not for each of its answers ("_took_" s, lock wait "_wait_" s)")
		Do $$$AssertEquals(..KeptState(ws, "di-1-KEPT-sd")_" "_..KeptState(ws, "dh-1-KEPT-hd"), "decided decided", "a kept decision of each process is recorded")
		Do $$$AssertEquals(..KeptState(ws, "di-1-KEPT-sf")_" "_..KeptState(ws, "dh-1-KEPT-hf"), "failed failed", "and a kept failure of each")
		Do $$$AssertEquals(..KeptAudits(ws, "handoff_failed", "di-1-KEPT-sf")_" "_..KeptAudits(ws, "handoff_failed", "dh-1-KEPT-hf"), "1 1", "each failure audited once, as the callback does")
		Do $$$AssertEquals(..KeptState(ws, "di-1-KEPT-sx")_" "_..KeptState(ws, "dh-1-KEPT-hx"), "decided cancelled", "an answer for a final row changes nothing")
		Do $$$AssertEquals(..KeptAudits(ws, "late_work_refused", "di-1-KEPT-sx")_" "_..KeptAudits(ws, "late_work_refused", "dh-1-KEPT-hx"), "1 1", "and gets one late_work_refused audit row")
		Set detail = ..KeptDetail(ws, "di-1-KEPT-sx")
		Do $$$AssertTrue((detail [ """workflowTaskId"":""9001""") && (detail [ """kind"":""failed""") && (detail [ """state"":""decided"""), "naming its decision task, the callback's kind and the row's state ("_detail_")")
		Set detail = ..KeptDetail(ws, "dh-1-KEPT-hx")
		Do $$$AssertTrue((detail [ """workflowTaskId"":""9002""") && (detail [ """kind"":""decision"""), "for the humidity decision too ("_detail_")")
		Do $$$AssertEquals(..KeptAudits(ended, "late_work_refused", "di-1-KEPT-se")_" "_..KeptAudits(ended, "late_work_refused", "dh-1-KEPT-he"), "1 1", "an answer for a row of an ended generation gets the one audit row its callback writes")
		Do $$$AssertEquals(..KeptState(ended, "di-1-KEPT-se")_" "_..KeptState(ended, "dh-1-KEPT-he"), "deciding deciding", "and changes nothing")
		Do $$$AssertEquals(..KeptAudits(ended, "late_work_refused", "di-1-KEPT-sg")_" "_..KeptAudits(ended, "late_work_refused", "dh-1-KEPT-hg"), "1 1", "a kept failure for a row of an ended generation gets the one audit row its callback writes")
		Do $$$AssertEquals(..KeptState(ended, "di-1-KEPT-sg")_" "_..KeptState(ended, "dh-1-KEPT-hg"), "awaiting_decision awaiting_decision", "and fails nothing")
		Do $$$AssertEquals(..KeptAudits(ended, "handoff_failed", "di-1-KEPT-sg")_" "_..KeptAudits(ended, "handoff_failed", "dh-1-KEPT-hg"), "0 0", "nor audits a failure")
		Set left = ""
		For key = "sd", "sf", "sx", "se", "sg", "hd", "hf", "hx", "he", "hg", "zz-bad", "zz-none" {
			If $Data(^Contrast.KeptChoice(prefix_key)) Set left = left_" "_key
		}
		Do $$$AssertEquals(left, "", "every node but the busy one goes")
		Do $$$AssertEquals($Data(^Contrast.KeptChoice(prefix_"hb")) # 2, 1, "the answer whose workspace is busy stays")
		Do $$$AssertEquals(..KeptState(busy, "dh-1-KEPT-hb"), "deciding", "with its row as it was")
		Do $$$AssertEquals(($Data(^Contrast.KeptChoice(prefix_"sb")) # 2)_" "_..KeptState(busy, "di-1-KEPT-sb"), "1 deciding", "and so does the busy workspace's other answer, with its row")
		Do $$$AssertEquals(..LogCount(after, "kept_choice_dropped"), 2, "the node that names no process and the one of no decision issue of ours are each dropped with a warning")
		Set text = ..LogText(after, "kept_choice_dropped")
		Do $$$AssertTrue(text [ "names no decision process or step of ours, so it is dropped", "in plain words ("_text_")")

		Quit:'$$$AssertEquals($System.Event.Wait("", hold + 10), 1, "setup: the other process lets the lock go")
		Set child = 0
		Do $$$AssertStatusOK(##class(Contrast.BS.HandoffWorker).Pass(0), "the next pass answers OK")
		Do $$$AssertEquals(..KeptState(busy, "dh-1-KEPT-hb")_" "_($Data(^Contrast.KeptChoice(prefix_"hb")) # 2), "decided 0", "and records the answer that waited, and its node goes")
		Do $$$AssertEquals(..KeptState(busy, "di-1-KEPT-sb")_" "_($Data(^Contrast.KeptChoice(prefix_"sb")) # 2), "decided 0", "and the other answer of that workspace")
		Set audits = ..AuditCount(ws)_" "_..AuditCount(ended)_" "_..AuditCount(busy)
		Do $$$AssertStatusOK(##class(Contrast.BS.HandoffWorker).Pass(0), "a third pass answers OK")
		Do $$$AssertEquals(..AuditCount(ws)_" "_..AuditCount(ended)_" "_..AuditCount(busy), audits, "and writes no audit row")
	} Catch ex {
		Do $$$AssertFailure("TestKeptAnswers raised "_ex.DisplayString())
	}
	If child > 0 {
		Do $System.Event.Wait("", hold + 10)
	}
	Set key = ""
	For {
		Set key = $Order(cases(key))
		Quit:key=""
		Kill ^Contrast.KeptChoice(prefix_key), ^Contrast.HandoffWorker("kept", prefix_key), ^Contrast.HandoffWorker("keptTries", prefix_key)
	}
	Kill ^Contrast.KeptChoice(prefix_"zz-bad"), ^Contrast.KeptChoice(prefix_"zz-none")
	Do ##class(Contrast.Test.API).RestoreSettings(saved)
	For one = ws, ended, busy {
		Do ##class(Contrast.Test.API).Delete("DecisionIssue", one)
		Do ..Clean(one)
	}
}

/// A kept answer whose callback fails on an issue still open is not late work. A kept failure of each process meets a
/// record that fails (its audit, whose sequence the test takes away before the pass, so the new audit row takes the
/// number of one there already, and the callback rolls back and answers stop):
/// <ul><li>neither row changes, no <code>late_work_refused</code> row is written and no line calls the answer late;
/// both nodes stay, with one <code>kept_choice_failed</code> line each, in plain words;</li>
/// <li>once the record works again the next pass records the answer, and its node goes;</li>
/// <li>an answer whose record keeps failing is dropped at its fifth try, with one <code>kept_choice_not_recorded</code>
/// line, its row as it was and still no late-work audit.</li></ul>
Method TestKeptAnswerFaults()
{
	Set one = "t-wk-keptf-"_$Job, two = "t-wk-keptg-"_$Job, prefix = "CONTRAST-TEST-KEPTF-"_$Job_"-", worker = "Contrast.BS.HandoffWorker"
	Set tries = $Parameter(worker, "RECORDTRIES"), failure = "500 the product's status call failed"
	Try {
		Quit:'$$$AssertTrue(##class(Contrast.BS.HandoffWorker).Provided(..#WEATHER, "AnalysisFailed"), "setup: the humidity decision's callbacks are compiled")
		Do ##class(Contrast.Test.API).MakeWorkspace(one, 1, 1)
		Do ##class(Contrast.Test.API).MakeWorkspace(two, 1, 1)
		Do ..KeptRow(one, 1, "di-1-KEPTF-s", "shortage", "awaiting_decision", "", prefix_"s", "", 1)
		Do ..KeptRow(two, 1, "dh-1-KEPTF-h", "humidity", "awaiting_decision", "", prefix_"h", "", 1)
		Quit:'$$$AssertStatusOK(..SeedAudit(one), "setup: one audit row in the first workspace")
		Quit:'$$$AssertStatusOK(..SeedAudit(two), "setup: and in the second")
		Set seq = $Get(^Contrast.Seq(one, 1, "au"))
		Set ^Contrast.KeptChoice(prefix_"s") = $ListBuild("Contrast.Shortage", "failed", "", failure, "2026-11-30 08:00:00")
		Set ^Contrast.KeptChoice(prefix_"h") = $ListBuild(..#WEATHER, "failed", "", failure, "2026-11-30 08:00:00")

		Set after = ..LastLogId()
		Kill ^Contrast.Seq(one, 1, "au"), ^Contrast.Seq(two, 1, "au")
		Do $$$AssertStatusOK(##class(Contrast.BS.HandoffWorker).Pass(0), "a pass whose two records fail answers OK")
		Do $$$AssertEquals(..KeptState(one, "di-1-KEPTF-s")_" "_..KeptState(two, "dh-1-KEPTF-h"), "awaiting_decision awaiting_decision", "neither failure is recorded")
		Do $$$AssertEquals(..KeptAudits(one, "late_work_refused", "di-1-KEPTF-s")_" "_..KeptAudits(two, "late_work_refused", "dh-1-KEPTF-h"), "0 0", "and neither answer is audited as late work")
		Do $$$AssertEquals(($Data(^Contrast.KeptChoice(prefix_"s")) # 2)_" "_($Data(^Contrast.KeptChoice(prefix_"h")) # 2), "1 1", "both answers stay for the next pass")
		Do $$$AssertEquals(..LogCount(after, "kept_choice_late"), 0, "no line calls them late")
		Do $$$AssertEquals(..LogCount(after, "kept_choice_failed"), 2, "one line each says the answer was not recorded")
		Set text = ..LogText(after, "kept_choice_failed")
		Do $$$AssertTrue(text [ "was not recorded: the call that records it failed", "in plain words ("_text_")")

		Set ^Contrast.Seq(one, 1, "au") = seq
		Kill ^Contrast.Seq(two, 1, "au")
		Do $$$AssertStatusOK(##class(Contrast.BS.HandoffWorker).Pass(0), "the next pass answers OK")
		Do $$$AssertEquals(..KeptState(one, "di-1-KEPTF-s")_" "_($Data(^Contrast.KeptChoice(prefix_"s")) # 2), "failed 0", "the record that works again records the answer, and its node goes")
		Do $$$AssertEquals(..KeptAudits(one, "handoff_failed", "di-1-KEPTF-s"), 1, "with the failure audited once")
		Do $$$AssertEquals(($Data(^Contrast.KeptChoice(prefix_"h")) # 2)_" "_..LogCount(after, "kept_choice_failed"), "1 2", "the answer whose record still fails stays, with no second line")

		For i = 3:1:tries {
			Kill ^Contrast.Seq(two, 1, "au")
			Do $$$AssertStatusOK(##class(Contrast.BS.HandoffWorker).Pass(0), "pass "_i_" answers OK")
		}
		Do $$$AssertEquals($Data(^Contrast.KeptChoice(prefix_"h")), 0, "at its try "_tries_" the answer is dropped")
		Do $$$AssertEquals(..KeptState(two, "dh-1-KEPTF-h")_" "_..KeptAudits(two, "late_work_refused", "dh-1-KEPTF-h"), "awaiting_decision 0", "its row as it was, and no late-work audit")
		Do $$$AssertEquals(..LogCount(after, "kept_choice_not_recorded"), 1, "with one line")
		Set text = ..LogText(after, "kept_choice_not_recorded")
		Do $$$AssertTrue(text [ ("was not recorded after "_tries_" tries, so it is dropped; the issue stays awaiting_decision"), "in plain words ("_text_")")
		Do $$$AssertEquals($Data(^Contrast.HandoffWorker("keptTries", prefix_"h")), 0, "and its count goes with it")
	} Catch ex {
		Do $$$AssertFailure("TestKeptAnswerFaults raised "_ex.DisplayString())
	}
	For key = "s", "h" {
		Kill ^Contrast.KeptChoice(prefix_key), ^Contrast.HandoffWorker("kept", prefix_key), ^Contrast.HandoffWorker("keptTries", prefix_key)
	}
	For ws = one, two {
		Do ##class(Contrast.Test.API).Delete("DecisionIssue", ws)
		Do ..Clean(ws)
	}
}

/// Writes one audit row in generation 1 of the test workspace <var>ws</var>, under its lock and in a transaction of
/// its own, so a test that takes the audit sequence away makes the next audit row fail on its key.
ClassMethod SeedAudit(ws As %String) As %Status
{
	If '##class(Contrast.Workspace).Lock(ws) Quit $$$ERROR($$$GeneralError, "the lock of "_ws_" was not granted")
	Set sc = $$$OK
	Try {
		TStart
		$$$ThrowOnError(##class(Contrast.Engine).Audit(ws, 1, "handoff_failed", "system", ..#CID, "decision_issue", "di-1-KEPTF-seed", {"kind": "analysis"}))
		TCommit
	} Catch ex {
		Set sc = ex.AsStatus()
	}
	While $TLevel > 0 { TRollback 1 }
	Do ##class(Contrast.Workspace).Unlock(ws)
	Quit sc
}

/// The flag sync's step for closed issues reads every linked decision issue of the workspace, and a read that fails
/// for another part's issue is logged and skipped: this part's sync is done, the other row is left as it was, and a
/// later sync reads it again. A read that fails for this part's own issue still fails the sync. The product's address
/// is set to one that is not http, so every read fails before any call is made. The shipped handlers of the flag sync
/// and of the raise, whose sentences the flag sync's messages use, are put back for the test in place of the class's
/// stand-ins, and each stand-in that was there is compiled again after it.
Method TestCloseOtherPartRead()
{
	Set ws = "t-wk-other-"_$Job, dh = "Contrast.Test.DecisionHandoffs", part = $Parameter(dh, "PART"), other = "PARTOTHER"
	Set mine = "di-1-"_part_"-1-r1", theirs = "di-1-"_other_"-1-r1", cls = "Contrast.Handoff.DecisionFlagSync"
	Set saved = ##class(Contrast.Test.API).SaveSettings("CONTRAST_PRODUCT_API_BASE")
	Set raise = ##class(Contrast.BS.HandoffWorker).HandlerClass("decision_issue_raise")
	Set def = ##class(%Dictionary.ClassDefinition).%OpenId(raise, 0), raiseStandIn = $IsObject(def) && (def.Description = ..#STANDIN)
	// Let go of the definition at once: while it stays open, opening the class again gives this same object, which still
	// reads as the stand-in after the shipped class is back, so putting the stand-in back at the end would not keep the
	// shipped class first, and the class's clean-up would then leave no raise handler at all.
	Kill def
	Try {
		Quit:'$$$AssertStatusOK(..RemoveHandler("decision_flag_sync"), "setup: the shipped flag sync is put back")
		Quit:'$$$AssertStatusOK(..RemoveHandler("decision_issue_raise"), "setup: and the shipped raise")
		Quit:'$$$AssertTrue(##class(Contrast.BS.HandoffWorker).Provided(cls, "AfterCheck"), "setup: and it is compiled")
		Do $ClassMethod(dh, "MakeBase", ws)
		Do $ClassMethod(dh, "MakeEpisode", ws, part, "decision_required")
		Do $ClassMethod(dh, "MakeEpisode", ws, other, "decision_required")
		Do $ClassMethod(dh, "KpiRow", ws, theirs, 1)
		Set sql = "UPDATE Contrast_Data.DecisionIssue SET productIssueUid = ?, state = 'analysing', linkedAt = ? WHERE workspaceId = ? AND id = ?"
		Do ##class(%SQL.Statement).%ExecDirect(, sql, "CONTRAST-TEST-WK-OTHER-"_$Job, ..Now(), ws, theirs)
		Do ##class(Contrast.Test.API).PutSetting("CONTRAST_PRODUCT_API_BASE", "none")
		Set sync = $ClassMethod(dh, "QueueRow", ws, "decision_flag_sync", "product_part", part)
		Set handoff = ##class(Contrast.Data.Handoff).KeyIdxOpen(ws, sync, 0)
		Set counts = {"totalImpactedRecords": 1, "newIssue": 0, "existIssue": 0, "closedIssue": 0}
		Set after = ..LastLogId()
		Do $$$AssertEquals($ClassMethod(cls, "AfterCheck", handoff, part, 0, counts, .message), "done", "another part's issue that cannot be read does not fail this part's sync ("_$Get(message)_")")
		Do $$$AssertEquals(..LogCount(after, "kpi_issue_not_read"), 1, "the read that failed is logged")
		Set text = ..LogText(after, "kpi_issue_not_read")
		Do $$$AssertTrue(text [ ("of decision issue "_theirs_" (part "_other_") was not read after the flag sync of "_part), "in plain words ("_text_")")
		Do $$$AssertEquals($ClassMethod(dh, "RowOf", ws, theirs).state, "analysing", "and the other part's row is left as it was")
		Do $ClassMethod(dh, "KpiRow", ws, mine, 2)
		Do ##class(%SQL.Statement).%ExecDirect(, sql, "CONTRAST-TEST-WK-MINE-"_$Job, ..Now(), ws, mine)
		Do $$$AssertEquals($ClassMethod(cls, "AfterCheck", handoff, part, 0, counts, .message), "failed", "this part's own issue that cannot be read still fails the sync")
		Do $$$AssertTrue($Get(message) [ ("did not answer the read of issue CONTRAST-TEST-WK-MINE-"_$Job), "saying which read failed ("_$Get(message)_")")
	} Catch ex {
		Do $$$AssertFailure("TestCloseOtherPartRead raised "_ex.DisplayString())
	}
	Do ##class(Contrast.Test.API).RestoreSettings(saved)
	Do $ClassMethod(dh, "CleanTest", ws)
	Do $$$AssertStatusOK(..CompileHandler("decision_flag_sync"), "the stand-in of the flag sync is compiled again")
	If raiseStandIn Do $$$AssertStatusOK(..CompileHandler("decision_issue_raise"), "and the stand-in of the raise")
}

/// The flag sync's step for closed issues runs after every check, not only after one that counted a close: a run whose
/// check closed the issue of a linked decision issue met the workspace busy and answered "not yet"; the next run's
/// check counts nothing closed (the issue is already closed), and its step still reads the linked issue closed and
/// records the close, so the decision issue is raised again through the issue API and does not stay open. The
/// product issue is one of the test's own, made and closed through the product's issue API. The shipped handler of
/// the flag sync is put back for the test, in place of the class's stand-in, and the stand-in compiled again after it.
Method TestCloseAfterBusyCheck()
{
	Set ws = "t-wk-close-"_$Job, dh = "Contrast.Test.DecisionHandoffs", part = $Parameter(dh, "PART"), uid = ""
	Set row = "di-1-"_part_"-1-r1", cls = "Contrast.Handoff.DecisionFlagSync"
	Try {
		Quit:'$$$AssertStatusOK(..RemoveHandler("decision_flag_sync"), "setup: the shipped flag sync is put back")
		Quit:'$$$AssertTrue(##class(Contrast.BS.HandoffWorker).Provided(cls, "AfterCheck"), "setup: and it is compiled")
		Do $ClassMethod(dh, "MakeBase", ws)
		Do $ClassMethod(dh, "MakeEpisode", ws, part, "decision_required")
		Do $ClassMethod(dh, "KpiRow", ws, row, 1)
		Set uid = "CONTRAST-TEST-WK-CLOSE-"_$Job_"-"_$Increment(^IRIS.Temp.ContrastWorkerTest("uid"))
		Set body = {"uid": (uid), "triggerType": "API", "impactedObjectType": "Product", "impactedObjectId": (part), "severity": 2, "description": "Contrast test issue"}
		Set sc = ##class(Contrast.Product.Issues).Create(body, $ClassMethod(dh, "NewCid"), .code, .text)
		Quit:'$$$AssertTrue($$$ISOK(sc) && (code = 201), "setup: an issue of the test's own is made (HTTP "_$Get(code)_" "_$Get(text)_")")
		Do ##class(%SQL.Statement).%ExecDirect(, "UPDATE Contrast_Data.DecisionIssue SET productIssueUid = ?, state = 'analysing', linkedAt = ? WHERE workspaceId = ? AND id = ?", uid, ..Now(), ws, row)
		Set sc = ##class(Contrast.Product.Issues).Close(uid, "Contrast test", $ClassMethod(dh, "NewCid"), .code, .text)
		Quit:'$$$AssertTrue($$$ISOK(sc) && (code >= 200) && (code <= 299), "setup: and closed (HTTP "_$Get(code)_" "_$Get(text)_")")
		Set issue = $ClassMethod(dh, "ProductIssue", uid)
		Quit:'$$$AssertEquals($Select($IsObject(issue): issue.status, 1: ""), "closed", "setup: it reads closed")

		// The run after the busy one: its check counted no close.
		Set sync = $ClassMethod(dh, "QueueRow", ws, "decision_flag_sync", "product_part", part)
		Set handoff = ##class(Contrast.Data.Handoff).KeyIdxOpen(ws, sync, 0)
		Set counts = {"totalImpactedRecords": 1, "newIssue": 0, "existIssue": 0, "closedIssue": 0}
		Do $$$AssertEquals($ClassMethod(cls, "AfterCheck", handoff, part, 0, counts, .message), "done", "the step is done ("_$Get(message)_")")
		Set one = $ClassMethod(dh, "RowOf", ws, row)
		Do $$$AssertEquals(one.state_" "_one.route_" "_$Extract(one.productIssueUid, 1, 11), "raising api CONTRAST-D-", "the close is recorded although the check closed nothing: the row is raised again through the issue API")
		Do $$$AssertEquals($ClassMethod(dh, "KindOf", ws, "decision_task_cancel", uid), 1, "with a cancel of the closed issue's task")
	} Catch ex {
		Do $$$AssertFailure("TestCloseAfterBusyCheck raised "_ex.DisplayString())
	}
	If uid '= "" Do $$$AssertTrue(",200,404," [ (","_$ClassMethod(dh, "Delete", uid)_","), "the issue of the test's own is removed")
	Do $ClassMethod(dh, "CleanTest", ws)
	Do $$$AssertStatusOK(..CompileHandler("decision_flag_sync"), "the stand-in of the flag sync is compiled again")
}

/// Writes a decision issue row <var>id</var> of <var>subject</var> (<code>shortage</code> or <code>humidity</code>)
/// in workspace <var>ws</var>, generation <var>generation</var>, in state <var>state</var>, linked to product issue
/// <var>uid</var>, with <var>option</var> chosen on the page when it is given, decision task <var>taskId</var>, and
/// evidence revision <var>revision</var>, which keeps two rows of one workspace apart.
ClassMethod KeptRow(ws As %String, generation As %Integer, id As %String, subject As %String, state As %String, option As %String, uid As %String, taskId As %String, revision As %Integer)
{
	Set humidity = (subject = "humidity")
	Set row = ##class(Contrast.Data.DecisionIssue).%New()
	Set row.workspaceId = ws, row.generation = generation, row.id = id, row.subjectKind = subject
	Set row.episodeId = $Select(humidity: "ex-fixture-2026121103", 1: "se-1-KEPT-1"), row.evidenceRevision = revision
	Set row.route = "api", row.simulated = 0, row.state = state, row.decisionDigest = "test"
	Set row.legalOptions = $Select(humidity: "A,B", 1: "A,B,C"), row.rulesPick = $Select(humidity: "inspect", 1: "ask_dock")
	Set row.productIssueUid = uid, row.workflowTaskId = taskId, row.raisedAt = ..Now(-60), row.correlationId = ..#CID
	If option '= "" Set row.selectedOption = option, row.choiceSource = "panel", row.decidedBy = "local", row.decidedAt = ..Now(-30)
	$$$ThrowOnError(row.%Save())
}

/// The state of decision issue <var>id</var> of <var>ws</var>, read by SQL.
ClassMethod KeptState(ws As %String, id As %String) As %String
{
	Set rs = ##class(%SQL.Statement).%ExecDirect(, "SELECT state FROM Contrast_Data.DecisionIssue WHERE workspaceId = ? AND id = ?", ws, id)
	Quit $Select(rs.%Next(): rs.state, 1: "<no row>")
}

/// The number of audit rows of <var>type</var> in <var>ws</var> for decision issue <var>id</var>.
ClassMethod KeptAudits(ws As %String, type As %String, id As %String) As %Integer
{
	Set rs = ##class(%SQL.Statement).%ExecDirect(, "SELECT COUNT(*) FROM Contrast_Data.AuditEvent WHERE workspaceId = ? AND type = ? AND objectType = 'decision_issue' AND objectId = ?", ws, type, id)
	Quit $Select(rs.%Next(): +rs.%GetData(1), 1: 0)
}

/// The detail of the first <code>late_work_refused</code> audit row in <var>ws</var> for decision issue <var>id</var>.
ClassMethod KeptDetail(ws As %String, id As %String) As %String
{
	Set rs = ##class(%SQL.Statement).%ExecDirect(, "SELECT detail FROM Contrast_Data.AuditEvent WHERE workspaceId = ? AND type = 'late_work_refused' AND objectType = 'decision_issue' AND objectId = ? ORDER BY generation, seq", ws, id)
	Quit $Select(rs.%Next(): rs.%GetData(1), 1: "")
}

/// The text of the first log line for <var>event</var> after the event log's row <var>after</var>.
ClassMethod LogText(after As %Integer, event As %String) As %String
{
	Set rs = ##class(%SQL.Statement).%ExecDirect(, "SELECT TOP 1 Text FROM Ens_Util.Log WHERE ID > ? AND SourceMethod = ? ORDER BY ID", after, event)
	Quit $Select(rs.%Next(): rs.%GetData(1), 1: "")
}

/// The facts each of our three cubes lacks against its table, the stock cube's, the shortages' and the damp spells',
/// joined by commas.
ClassMethod CubeLags() As %String
{
	Set out = ""
	For pair = "ContrastLotEligibility:Contrast_Data.LotEligibility", "ContrastShortage:Contrast_Data.ShortageState", "ContrastExposure:Contrast_Data.ExposureEpisode" {
		Set rs = ##class(%SQL.Statement).%ExecDirect(, "SELECT COUNT(*) AS n FROM "_$Piece(pair, ":", 2))
		Set rows = $Select(rs.%Next(): +rs.n, 1: "")
		Set out = out_$Select(out = "": "", 1: ",")_(rows - ##class(%DeepSee.Utils).%GetCubeFactCount($Piece(pair, ":")))
	}
	Quit out
}

/// Called by the test's cube for each row it reads: writes a new marker value, as a change committed during the sync
/// would, and gives the row's number.
ClassMethod MarkDuringSync(n As %Integer) As %Integer
{
	Set ^Contrast.CubeDirty = "marked while the sync ran "_n
	Quit n
}

/// Compiles the test's table <code>Contrast.Test.WorkerSyncRow</code>, which tracks its changes for the cube sync, and
/// the test's cube over it, whose one level calls <method>MarkDuringSync</method>.
ClassMethod CompileSyncCube() As %Status
{
	Do ..RemoveSyncCube()
	Set def = ##class(%Dictionary.ClassDefinition).%New(..#SYNCROW)
	Set def.Super = "%Persistent", def.ProcedureBlock = 1
	Set def.Description = "A table of the worker's tests, removed when they end."
	Set par = ##class(%Dictionary.ParameterDefinition).%New(..#SYNCROW_":DSTIME")
	Set par.Default = "AUTO"
	Do def.Parameters.Insert(par)
	Set prop = ##class(%Dictionary.PropertyDefinition).%New(..#SYNCROW_":n")
	Set prop.Type = "%Integer"
	Do def.Properties.Insert(prop)
	Set sc = def.%Save()
	Quit:$$$ISERR(sc) sc
	Set sc = $System.OBJ.Compile(..#SYNCROW, "ck-d")
	Quit:$$$ISERR(sc) sc
	Set def = ##class(%Dictionary.ClassDefinition).%New(..#SYNCCLASS)
	Set def.Super = "%DeepSee.CubeDefinition", def.ProcedureBlock = 1, def.DependsOn = ..#SYNCROW
	Set def.Description = "A cube of the worker's tests, removed when they end."
	Set x = ##class(%Dictionary.XDataDefinition).%New(..#SYNCCLASS_":Cube")
	Set x.XMLNamespace = "http://www.intersystems.com/deepsee"
	Do x.Data.WriteLine("<cube xmlns=""http://www.intersystems.com/deepsee"" name="""_..#SYNCCUBE_""" sourceClass="""_..#SYNCROW_""" countMeasureName=""%COUNT"">")
	Do x.Data.WriteLine("  <dimension name=""n""><hierarchy name=""H1""><level name=""n"" sourceExpression=""##class(Contrast.Test.Worker).MarkDuringSync(%source.n)""/></hierarchy></dimension>")
	Do x.Data.WriteLine("</cube>")
	Do def.XDatas.Insert(x)
	Set sc = def.%Save()
	Quit:$$$ISERR(sc) sc
	Quit $System.OBJ.Compile(..#SYNCCLASS, "ck-d")
}

/// Removes the test's cube and table, with their facts, rows and change records, when they exist.
ClassMethod RemoveSyncCube()
{
	If ##class(%Dictionary.ClassDefinition).%ExistsId(..#SYNCCLASS) {
		Try {
			Do ##class(%DeepSee.Utils).%KillCube(..#SYNCCUBE)
		} Catch {
		}
		Do $System.OBJ.Delete(..#SYNCCLASS, "-d")
	}
	If ##class(%Dictionary.ClassDefinition).%ExistsId(..#SYNCROW) {
		Try {
			Do $ClassMethod(..#SYNCROW, "%KillExtent")
		} Catch {
		}
		Do $System.OBJ.Delete(..#SYNCROW, "-d")
	}
	Kill ^OBJ.DSTIME(..#SYNCROW)
}

/// The newest row of the event log; 0 when it is empty.
ClassMethod LastLogId() As %Integer
{
	Set rs = ##class(%SQL.Statement).%ExecDirect(, "SELECT MAX(ID) AS id FROM Ens_Util.Log")
	Quit $Select(rs.%Next(): +rs.id, 1: 0)
}

/// The count of log lines for <var>event</var> after the event log's row <var>after</var>.
ClassMethod LogCount(after As %Integer, event As %String) As %Integer
{
	Set rs = ##class(%SQL.Statement).%ExecDirect(, "SELECT COUNT(*) AS n FROM Ens_Util.Log WHERE ID > ? AND SourceMethod = ?", after, event)
	Quit $Select(rs.%Next(): +rs.n, 1: 0)
}

/// The units the stock cube holds over every band.
ClassMethod CubeUnits() As %Integer
{
	Set rs = ##class(%DeepSee.ResultSet).%New()
	Set sc = rs.%PrepareMDX("SELECT [Measures].[units] ON 0 FROM [ContrastLotEligibility]")
	Set:$$$ISOK(sc) sc = rs.%Execute()
	Quit:$$$ISERR(sc) ""
	Quit +rs.%GetOrdinalValue(1)
}

/// The units of every lot row, read by SQL.
ClassMethod TableUnits() As %Integer
{
	Set rs = ##class(%SQL.Statement).%ExecDirect(, "SELECT SUM(quantity) AS total FROM Contrast_Data.LotEligibility")
	Quit:'rs.%Next() ""
	Quit +rs.total
}

/// UTC now, as the cube marker holds it.
ClassMethod UtcNow() As %String
{
	Quit $ZDateTime($ZTimeStamp, 3, 1, 0)
}

/// Run as a job by the tests of two passes: signals <var>parent</var> that it is ready, waits for the parent's signal,
/// makes one pass, notes its result under <var>key</var>, and signals again.
ClassMethod PassJob(parent As %Integer, key As %String)
{
	Do $System.Event.Clear($Job)
	Do $System.Event.Signal(parent)
	If $System.Event.Wait("", 20) = 1 {
		Set sc = ##class(Contrast.BS.HandoffWorker).Pass(, .handled)
		Set ^IRIS.Temp.ContrastWorkerTest("job", key, "status") = +$$$ISOK(sc), ^IRIS.Temp.ContrastWorkerTest("job", key, "handled") = handled
	}
	Do $System.Event.Signal(parent)
}

/// 1 once both processes <var>a</var> and <var>b</var> are waiting on a lock, 0 if that has not happened within
/// <var>seconds</var>. <var>states</var> holds the two processes' last states.
ClassMethod BothWaiting(a As %Integer, b As %Integer, seconds As %Integer, Output states As %String) As %Boolean
{
	Set both = 0, states = ""
	For i = 1:1:(seconds * 20) {
		Set states = ""
		For pid = a, b {
			Set p = ##class(%SYS.ProcessQuery).%OpenId(pid)
			Set states = states_$Select(states = "": "", 1: " ")_$Select($IsObject(p): p.State, 1: "ended")
		}
		If states = "LOCKW LOCKW" Set both = 1  Quit
		Hang 0.05
	}
	Quit both
}

/// Writes one queued hand-off row through Enqueue, in a transaction of its own, whose handler answers
/// <var>answer</var>.
ClassMethod Queue(ws As %String, generation As %Integer, kind As %String, objectId As %String, answer As %String) As %String
{
	Set type = $Case(kind, "decision_flag_sync": "product_part", "humidity_flag_sync": "product_location", "reservation_mirror": "product_lot", "packing_task_create": "packing_task", : "decision_issue")
	TStart
	Set id = ##class(Contrast.Handoff).Enqueue(ws, generation, kind, type, objectId, {"answer": (answer)}, ..#CID)
	TCommit
	Quit id
}

/// Compiles the test's handler class for <var>kind</var>. Its Run notes the call and answers the row's payload
/// "answer": "throw" throws, "end_generation" ends the workspace's generation and answers done, "slow" waits a fifth
/// of a second, notes when it started and ended, and answers done, "steal" gives the row another claim time and
/// answers raised, "open_tx" leaves a transaction open, and any other answer is returned as it is.
ClassMethod CompileHandler(kind As %String) As %Status
{
	Set class = ##class(Contrast.BS.HandoffWorker).HandlerClass(kind)
	Set sc = ..SaveShipped(class)
	If $$$ISERR(sc) Quit sc
	If ##class(%Dictionary.ClassDefinition).%ExistsId(class) Do $System.OBJ.Delete(class, "-d")
	Set def = ##class(%Dictionary.ClassDefinition).%New(class)
	Set def.Abstract = 1, def.ProcedureBlock = 1
	Set def.Description = ..#STANDIN
	Set m = ##class(%Dictionary.MethodDefinition).%New(class_":Run")
	Set m.ClassMethod = 1, m.ReturnType = "%String"
	Set m.FormalSpec = "handoff:Contrast.Data.Handoff,*productRef:%String,*message:%String"
	For line = "	Set productRef = """", message = """"",
		"	Set ws = handoff.workspaceId, id = handoff.id",
		"	Do $Increment(^IRIS.Temp.ContrastWorkerTest(""calls"", ws, id))",
		"	Set ^IRIS.Temp.ContrastWorkerTest(""seen"", ws, $Increment(^IRIS.Temp.ContrastWorkerTest(""seen"", ws))) = $ListBuild(id, $Job, $TLevel, $Get(^||Contrast.Request(""locked"")))",
		"	Set answer = {}.%FromJSON(handoff.payload).answer",
		"	If $Data(^IRIS.Temp.ContrastWorkerTest(""answer"", ws, id), again) Set answer = again",
		"	If answer = ""throw"" $$$ThrowStatus($$$ERROR($$$GeneralError, ""the test handler threw""))",
		"	If answer = ""end_generation"" {",
		"		Do ##class(%SQL.Statement).%ExecDirect(, ""UPDATE Contrast_Data.Workspace SET generation = generation + 1 WHERE id = ?"", ws)",
		"		Set answer = ""done""",
		"	}",
		"	If answer = ""slow"" {",
		"		Set start = $Increment(^IRIS.Temp.ContrastWorkerTest(""tick""))",
		"		Hang 0.2",
		"		Set ^IRIS.Temp.ContrastWorkerTest(""span"", ws, id) = $ListBuild(start, $Increment(^IRIS.Temp.ContrastWorkerTest(""tick"")))",
		"		Set answer = ""done""",
		"	}",
		"	If answer = ""steal"" {",
		"		Do ##class(%SQL.Statement).%ExecDirect(, ""UPDATE Contrast_Data.Handoff SET claimedAt = '2000-01-01 00:00:00' WHERE workspaceId = ? AND id = ?"", ws, id)",
		"		Set answer = ""raised""",
		"	}",
		"	If answer = ""open_tx"" TStart  Quit ""done""",
		"	If answer = ""failed"" Set message = ""502 the test product refused""",
		"	Set productRef = ""p-""_id",
		"	Quit answer" {
		Do m.Implementation.WriteLine(line)
	}
	Do def.Methods.Insert(m)
	Set sc = def.%Save()
	If $$$ISERR(sc) Quit sc
	Quit $System.OBJ.Compile(class, "ck-d")
}

/// Removes the test's handler class for <var>kind</var>, compiled or not, and puts back the shipped class
/// <method>SaveShipped</method> kept for it: loaded and compiled, then its saved copy removed. A shipped class that
/// does not load and compile keeps its saved copy, and the error is returned. Whether the class there is the test's
/// is read from the stored definition by SQL, never from a definition object a caller may still hold open.
ClassMethod RemoveHandler(kind As %String) As %Status
{
	Set class = ##class(Contrast.BS.HandoffWorker).HandlerClass(kind)
	Set rs = ##class(%SQL.Statement).%ExecDirect(, "SELECT Description FROM %Dictionary.ClassDefinition WHERE ID = ?", class)
	If rs.%SQLCODE < 0 Quit $$$ERROR($$$SQLError, rs.%SQLCODE, rs.%Message)
	If rs.%Next() && (rs.%Get("Description") = ..#STANDIN) Do $System.OBJ.Delete(class, "-d")
	If '$Data(^Contrast.Test.WorkerSaved(class), xml) Quit $$$OK
	Set stream = ##class(%Stream.TmpCharacter).%New()
	Do stream.Write(xml)
	Set sc = $System.OBJ.LoadStream(stream, "ck-d")
	If $$$ISOK(sc) && ##class(%Dictionary.CompiledClass).%ExistsId(class) Kill ^Contrast.Test.WorkerSaved(class)
	Quit sc
}

/// Keeps the class <var>class</var> the installation ships, as exported XML in
/// <code>^Contrast.Test.WorkerSaved(class)</code>, before a test handler takes its place. Nothing is saved when no
/// such class exists, when the class there is a test handler, or when a copy is saved already. Both are read from the
/// stored definition by SQL: a definition object the process still holds open would be given back by an open of the
/// class, and could still read as an earlier class.
ClassMethod SaveShipped(class As %String) As %Status
{
	If $Data(^Contrast.Test.WorkerSaved(class)) Quit $$$OK
	Set rs = ##class(%SQL.Statement).%ExecDirect(, "SELECT Description FROM %Dictionary.ClassDefinition WHERE ID = ?", class)
	If rs.%SQLCODE < 0 Quit $$$ERROR($$$SQLError, rs.%SQLCODE, rs.%Message)
	If 'rs.%Next() || (rs.%Get("Description") = ..#STANDIN) Quit $$$OK
	Set stream = ##class(%Stream.TmpCharacter).%New()
	Set sc = $System.OBJ.ExportToStream(class_".cls", .stream, "-d")
	If $$$ISERR(sc) Quit sc
	Do stream.Rewind()
	Set xml = ""
	While 'stream.AtEnd { Set xml = xml_stream.Read(32000) }
	If xml = "" Quit $$$ERROR($$$GeneralError, "the shipped class "_class_" exported as nothing, so it is not replaced")
	Set ^Contrast.Test.WorkerSaved(class) = xml
	Quit $$$OK
}

/// Compiles a stand-in of the humidity decision's failure points, which notes each call in a temporary global:
/// HandoffFailed the row's id, $TLEVEL, the workspace lock held, the last error and the state, and answers an error
/// while the global's "refuse" entry is set; FailLateAnalyses $TLEVEL. Only where no such class exists.
ClassMethod CompileWeather() As %Status
{
	If ##class(%Dictionary.ClassDefinition).%ExistsId(..#WEATHER) Quit $$$ERROR($$$GeneralError, ..#WEATHER_" exists, so no stand-in is compiled")
	Set def = ##class(%Dictionary.ClassDefinition).%New(..#WEATHER)
	Set def.Abstract = 1, def.ProcedureBlock = 1, def.Description = ..#STANDIN
	Set m = ##class(%Dictionary.MethodDefinition).%New(..#WEATHER_":HandoffFailed")
	Set m.ClassMethod = 1, m.ReturnType = "%Status", m.FormalSpec = "handoff:Contrast.Data.Handoff"
	For line = "	Set ^IRIS.Temp.ContrastWorkerTest(""weather"", ""failed"", $Increment(^IRIS.Temp.ContrastWorkerTest(""weather"", ""failed""))) = $ListBuild(handoff.id, $TLevel, $Get(^||Contrast.Request(""locked"")), handoff.lastError, handoff.state)",
		"	If $Get(^IRIS.Temp.ContrastWorkerTest(""weather"", ""refuse"")) Quit $$$ERROR($$$GeneralError, ""the stand-in refused"")",
		"	Quit $$$OK" {
		Do m.Implementation.WriteLine(line)
	}
	Do def.Methods.Insert(m)
	Set m = ##class(%Dictionary.MethodDefinition).%New(..#WEATHER_":FailLateAnalyses")
	Set m.ClassMethod = 1, m.ReturnType = "%Status"
	For line = "	Set ^IRIS.Temp.ContrastWorkerTest(""weather"", ""late"", $Increment(^IRIS.Temp.ContrastWorkerTest(""weather"", ""late""))) = $TLevel",
		"	Quit $$$OK" {
		Do m.Implementation.WriteLine(line)
	}
	Do def.Methods.Insert(m)
	Set sc = def.%Save()
	If $$$ISERR(sc) Quit sc
	Quit $System.OBJ.Compile(..#WEATHER, "ck-d")
}

/// Removes the stand-in of <method>CompileWeather</method>, if there is one; a class that is not the stand-in stays.
ClassMethod RemoveWeather()
{
	Set def = ##class(%Dictionary.ClassDefinition).%OpenId(..#WEATHER, 0)
	If $IsObject(def) && (def.Description = ..#STANDIN) Do $System.OBJ.Delete(..#WEATHER, "-d")
}

/// An operation's state and error code, joined by a space.
ClassMethod Operation(ws As %String, id As %String) As %String
{
	Set rs = ##class(%SQL.Statement).%ExecDirect(, "SELECT state, errorCode FROM Contrast_Data.Operation WHERE workspaceId = ? AND id = ?", ws, id)
	Quit $Select(rs.%Next(): rs.state_" "_rs.errorCode, 1: "<no row>")
}

/// Removes a test workspace and everything the tests wrote for it.
ClassMethod Clean(ws As %String)
{
	For table = "Handoff", "AuditEvent", "Operation" { Do ##class(Contrast.Test.API).Delete(table, ws) }
	Do ##class(Contrast.Test.API).RemoveWorkspace(ws)
	Kill ^Contrast.Seq(ws), ^IRIS.Temp.ContrastWorkerTest("calls", ws), ^IRIS.Temp.ContrastWorkerTest("seen", ws), ^IRIS.Temp.ContrastWorkerTest("answer", ws), ^IRIS.Temp.ContrastWorkerTest("span", ws)
}

/// A hand-off column, read by SQL.
ClassMethod Col(ws As %String, id As %String, column As %String) As %String
{
	Quit ##class(Contrast.Test.API).Column(column, ws, id)
}

/// Sets a hand-off column for a test; the column "answer" changes what the test handler answers from now on.
ClassMethod SetCol(ws As %String, id As %String, column As %String, value As %String)
{
	If column = "answer" Set ^IRIS.Temp.ContrastWorkerTest("answer", ws, id) = value  Quit
	Do ##class(%SQL.Statement).%ExecDirect(, "UPDATE Contrast_Data.Handoff SET "_column_" = ? WHERE workspaceId = ? AND id = ?", value, ws, id)
}

/// Sets a time stamp column of a hand-off <var>seconds</var> before now.
ClassMethod Back(ws As %String, id As %String, column As %String, seconds As %Integer)
{
	Do ..SetCol(ws, id, column, ..Now(-seconds))
}

/// Moves a time stamp column of a hand-off <var>seconds</var> earlier than it is, as if that much time had passed.
ClassMethod Shift(ws As %String, id As %String, column As %String, seconds As %Integer)
{
	Set h = $ZDateTimeH(..Col(ws, id, column), 3), total = (+h * 86400) + ($Piece(h, ",", 2) \ 1) - seconds
	Do ..SetCol(ws, id, column, $ZDateTime((total \ 86400)_","_(total # 86400), 3, 1, 0))
}

/// The row id of a hand-off.
ClassMethod RowId(ws As %String, id As %String) As %String
{
	Quit ##class(Contrast.Test.API).Column("%ID", ws, id)
}

/// Makes every queued row of the workspace due now.
ClassMethod Due(ws As %String)
{
	Do ##class(%SQL.Statement).%ExecDirect(, "UPDATE Contrast_Data.Handoff SET nextAttemptAt = ? WHERE workspaceId = ? AND state = 'queued'", ..Now(-1), ws)
}

/// Gives every row of the workspace the same createdAt, as rows written in one second have.
ClassMethod SameSecond(ws As %String)
{
	Do ##class(%SQL.Statement).%ExecDirect(, "UPDATE Contrast_Data.Handoff SET createdAt = ? WHERE workspaceId = ?", ..Now(-5), ws)
}

/// Sets a column of the test's workspace row.
ClassMethod Workspace(ws As %String, column As %String, value As %String)
{
	Do ##class(%SQL.Statement).%ExecDirect(, "UPDATE Contrast_Data.Workspace SET "_column_" = ? WHERE id = ?", value, ws)
}

ClassMethod IssuesRaised(ws As %String) As %Integer
{
	Set rs = ##class(%SQL.Statement).%ExecDirect(, "SELECT issuesRaised FROM Contrast_Data.Workspace WHERE id = ?", ws)
	Quit $Select(rs.%Next(): rs.issuesRaised, 1: "")
}

/// How many times the test handler ran for a row.
ClassMethod Calls(ws As %String, id As %String) As %Integer
{
	Quit +$Get(^IRIS.Temp.ContrastWorkerTest("calls", ws, id))
}

/// The test handler's <var>n</var>th call in the workspace: the row id, the process, $TLEVEL and the lock held.
ClassMethod Seen(ws As %String, n As %Integer) As %List
{
	Quit $Get(^IRIS.Temp.ContrastWorkerTest("seen", ws, n), $ListBuild("", "", "", ""))
}

/// The workspace's audit rows in order, one line each: type, generation, actor, object type, object id, correlation
/// id and detail, the lines joined by "|".
ClassMethod Audits(ws As %String) As %String
{
	Set out = ""
	Set rs = ##class(%SQL.Statement).%ExecDirect(, "SELECT type, generation, actor, objectType, objectId, correlationId, detail FROM Contrast_Data.AuditEvent WHERE workspaceId = ? ORDER BY generation, seq", ws)
	While rs.%Next() {
		Set out = out_$Select(out = "": "", 1: "|")_rs.type_" "_rs.generation_" "_rs.actor_" "_rs.objectType_" "_rs.objectId_" "_rs.correlationId_" "_rs.detail
	}
	Quit out
}

/// The types of the workspace's audit rows, sorted, joined by spaces.
ClassMethod AuditTypes(ws As %String) As %String
{
	Set out = ""
	Set rs = ##class(%SQL.Statement).%ExecDirect(, "SELECT type FROM Contrast_Data.AuditEvent WHERE workspaceId = ? ORDER BY type", ws)
	While rs.%Next() { Set out = out_$Select(out = "": "", 1: " ")_rs.type }
	Quit out
}

/// The number of the workspace's audit rows, of one type or of all.
ClassMethod AuditCount(ws As %String, type As %String = "") As %Integer
{
	If type = "" {
		Set rs = ##class(%SQL.Statement).%ExecDirect(, "SELECT COUNT(*) FROM Contrast_Data.AuditEvent WHERE workspaceId = ?", ws)
	} Else {
		Set rs = ##class(%SQL.Statement).%ExecDirect(, "SELECT COUNT(*) FROM Contrast_Data.AuditEvent WHERE workspaceId = ? AND type = ?", ws, type)
	}
	Do rs.%Next()
	Quit rs.%GetData(1)
}

/// The correlation ids of the log lines for <var>event</var> written for the workspace after the event log's row
/// <var>after</var>, joined by spaces.
ClassMethod LogCids(after As %Integer, event As %String, ws As %String) As %String
{
	Set out = ""
	Set rs = ##class(%SQL.Statement).%ExecDirect(, "SELECT Text FROM Ens_Util.Log WHERE ID > ? AND SourceMethod = ? ORDER BY ID", after, event)
	While rs.%Next() {
		Set line = {}.%FromJSON(rs.Text)
		If line.ws = ws Set out = out_$Select(out = "": "", 1: " ")_line.cid
	}
	Quit out
}

/// The details of the log lines for <var>event</var> written for the workspace after the event log's row
/// <var>after</var>, joined by "|".
ClassMethod LogDetails(after As %Integer, event As %String, ws As %String) As %String
{
	Set out = ""
	Set rs = ##class(%SQL.Statement).%ExecDirect(, "SELECT Text FROM Ens_Util.Log WHERE ID > ? AND SourceMethod = ? ORDER BY ID", after, event)
	While rs.%Next() {
		Set line = {}.%FromJSON(rs.Text)
		If line.ws = ws Set out = out_$Select(out = "": "", 1: "|")_line.detail
	}
	Quit out
}

/// UTC now plus <var>seconds</var>, as the hand-off table stores time.
ClassMethod Now(seconds As %Integer = 0) As %TimeStamp
{
	Set ts = $ZTimeStamp, total = (+ts * 86400) + ($Piece(ts, ",", 2) \ 1) + seconds
	Quit $ZDateTime((total \ 86400)_","_(total # 86400), 3, 1, 0)
}

/// The seconds from one stored time stamp to another.
ClassMethod Gap(from As %TimeStamp, to As %TimeStamp) As %Integer
{
	Set a = $ZDateTimeH(from, 3), b = $ZDateTimeH(to, 3)
	Quit ((+b - +a) * 86400) + ($Piece(b, ",", 2) \ 1) - ($Piece(a, ",", 2) \ 1)
}

}
