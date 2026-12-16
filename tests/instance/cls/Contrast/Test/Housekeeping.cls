/// <p><b>In short.</b> Proves the housekeeping service's pass through its test hook, at a time of the test's own.
/// <code>scripts/checks/run.sh</code> runs each test method on the fixture its row of the id table names. It never
/// waits for time to pass (it sets times back instead) and never leaves a workspace, visitor, row or node it made.</p>
/// Tests of the housekeeping service's pass, called through its test hook <code>TestRun</code> with a time of the
/// test's own.
/// <p>Each test holds the production's housekeeping item and the hand-off worker for its time, so no pass of theirs
/// runs meanwhile, and puts them back after. The tests make their own workspaces (ids starting <code>t-hkp-</code>),
/// visitors, rows and nodes, set their times back instead of waiting, and remove all of them. They need an instance
/// with <code>CONTRAST_TEST_MODE=1</code>. <method>TestHousekeepingExpiry</method> admits two visitors through
/// <code>Contrast.Workspace</code> as the start route does, so it runs on a demo start; every other test runs on a
/// local install or a demo start. <method>TestHousekeepingQuiet</method> needs an instance in F1's state and nothing
/// left by another test.</p>
Class Contrast.Test.Housekeeping Extends %UnitTest.TestCase
{

/// The next attempt of the tests' hand-off rows: no worker pass reaches it, so none of them is ever claimed.
Parameter PARKED = "2999-12-31 00:00:00";

/// The correlation id of the tests' rows.
Parameter CID = "c-housekeeping-test-0001";

/// Every table of ours, for the footprint of a pass.
Parameter TABLES = "AiRecord,AuditEvent,BoardFigure,DecisionIssue,ExposureEpisode,Handoff,InstallStage,LotEligibility,Operation,PackingTask,PlanLine,PlanRun,Preview,Receipt,ReceiptLine,Release,RequestKey,Reservation,ShortageEpisode,ShortageState,Visitor,WeatherObservation,Workspace";

/// The globals a pass may change, for the footprint of a pass.
Parameter GLOBALS = "^Contrast.Effect,^Contrast.OrderRelease,^Contrast.Seq,^Contrast.ProductRecord,^Contrast.RaiseAsked,^Contrast.Rate,^Contrast.Count";

/// A pass on F1 changes nothing: with the clock as now, every table of ours holds the same rows, every workspace and
/// visitor the same state, and the globals a pass may change the same nodes; every count of the pass is 0, and the pass
/// keeps none of the workspaces' locks it took.
Method TestHousekeepingQuiet()
{
	Set held = ..Hold()
	Try {
		Set before = ..Settled()
		Set sc = ##class(Contrast.BS.Housekeeping).TestRun("", .done)
		If $$$AssertStatusOK(sc, "the pass answers OK") {
			Set counts = ""
			Set iter = done.%GetIterator()
			While iter.%GetNext(.key, .value) { If value '= 0 Set counts = counts_" "_key_"="_value }
			Do $$$AssertEquals(counts, "", "every count of the pass is 0 (those that are not:"_counts_")")
		}
		Do $$$AssertEquals(..HeldHere(), "", "the pass keeps no workspace's lock after it")
		Do $$$AssertEquals(..Footprint(), before, "the tables, the states and the globals are as they were")
		Set sc = ##class(Contrast.BS.Housekeeping).TestRun(..Utc(..Now() + 60))
		Do $$$AssertStatusOK(sc, "a pass a minute later answers OK")
		Do $$$AssertEquals(..Footprint(), before, "and changes nothing either")
	} Catch ex {
		Do $$$AssertFailure("TestHousekeepingQuiet raised "_ex.DisplayString())
	}
	Do ..Release(held)
}

/// The hook's gate and its argument: with <code>CONTRAST_TEST_MODE</code> other than 1 it answers
/// <code>not_found</code> and a visitor due to expire is left as it is; a time in another form than
/// <code>YYYY-MM-DDThh:mm:ssZ</code> answers <code>bad_request</code> with <code>details.field</code>
/// <code>nowUtc</code> and <code>reason</code> <code>malformed</code>, and changes nothing either.
Method TestHousekeepingGate()
{
	Set held = ..Hold(), ws = "t-hkp-gate-"_$Job, v = ..NewVisitorId(), t = ..Now()
	Set stored = $Data(^Contrast.Config("setting", "CONTRAST_TEST_MODE"), mode)
	Try {
		Do ..Visitor(v, "active", t - 3600)
		Do ..Make(ws, "visitor", 1, v)
		Set ^Contrast.Config("setting", "CONTRAST_TEST_MODE") = "0"
		Set sc = ##class(Contrast.BS.Housekeeping).TestRun(..Utc(t))
		Do $$$AssertEquals(##class(Contrast.Engine).ErrorCode(sc, .details, .message), "not_found", "with test mode off the hook answers not_found")
		Do $$$AssertTrue(message [ "CONTRAST_TEST_MODE", "and says why: "_message)
		Do $$$AssertEquals(..State(ws)_" "_..VisitorState(v), "active active", "and the visitor due and its workspace are left as they are")
		If stored # 2 { Set ^Contrast.Config("setting", "CONTRAST_TEST_MODE") = mode } Else { Kill ^Contrast.Config("setting", "CONTRAST_TEST_MODE") }
		For bad = "2026-12-10 10:00:00", "2026-12-10T10:00:00", "2026-13-40T10:00:00Z", "tomorrow" {
			Set sc = ##class(Contrast.BS.Housekeeping).TestRun(bad)
			Do $$$AssertEquals(##class(Contrast.Engine).ErrorCode(sc, .details, .message), "bad_request", bad_": bad_request")
			Do $$$AssertEquals($Select($IsObject($Get(details)): details.field_" "_details.reason, 1: ""), "nowUtc malformed", bad_": the field and the reason")
		}
		Do $$$AssertEquals(..State(ws)_" "_..VisitorState(v), "active active", "a refused time changes nothing")
		Do $$$AssertStatusOK(##class(Contrast.BS.Housekeeping).TestRun(..Utc(t)), "with test mode on the same time is taken")
		Do $$$AssertEquals(..State(ws)_" "_..VisitorState(v), "expired expired", "and the visitor and its workspace expire")
	} Catch ex {
		Do $$$AssertFailure("TestHousekeepingGate raised "_ex.DisplayString())
	}
	If stored # 2 { Set ^Contrast.Config("setting", "CONTRAST_TEST_MODE") = mode } Else { Kill ^Contrast.Config("setting", "CONTRAST_TEST_MODE") }
	Do ..Clean(ws), ..RemoveVisitor(v)
	Do ..Release(held)
}

/// A workspace whose lock another process holds is left for the next pass, and the pass does not wait for it: with
/// its lock held, a pass ends within two seconds, counts it busy and leaves it active; once the lock is free, the next
/// pass expires it and releases the lock it took.
Method TestHousekeepingBusy()
{
	Set held = ..Hold(), ws = "t-hkp-busy-"_$Job, v = ..NewVisitorId(), t = ..Now()
	Try {
		Do ..Visitor(v, "expired", t - 3600)
		Do ..Make(ws, "visitor", 1, v)
		If '$$$AssertStatusOK(##class(Contrast.Workspace).TestPause(ws, 4), "another process holds the workspace's lock") Quit
		Set start = $ZHorolog
		Set sc = ##class(Contrast.BS.Housekeeping).TestRun(..Utc(t), .done)
		Set took = $ZHorolog - start
		Do $$$AssertStatusOK(sc, "the pass answers OK")
		Do $$$AssertTrue(took < 2, "and did not wait for the lock ("_$FNumber(took, "", 2)_" s)")
		Do $$$AssertTrue($IsObject($Get(done)) && (done.busy >= 1), "it counts the workspace busy")
		Do $$$AssertEquals(..State(ws), "active", "and leaves it as it was")
		Hang 4.5
		Set sc = ##class(Contrast.BS.Housekeeping).TestRun(..Utc(t), .done)
		Do $$$AssertStatusOK(sc, "the next pass answers OK")
		Do $$$AssertEquals(..State(ws), "expired", "and expires it, its lock free")
		Do $$$AssertEquals(..HeldHere(), "", "and keeps no workspace's lock after it, so the routes are never refused as busy")
	} Catch ex {
		Do $$$AssertFailure("TestHousekeepingBusy raised "_ex.DisplayString())
	}
	Do ..Clean(ws), ..RemoveVisitor(v)
	Do ..Release(held)
}

/// A visitor admitted as the start route admits one, given an analysis, a decision issue awaiting its decision and a
/// failed one, a packing task, queued and running hand-offs and the product's record Contrast keeps, expires and is purged, and nothing of its
/// workspace is left; a second visitor with nothing open is purged an hour after its expiry.
/// <ol><li>The tables the purge clears are every table of ours with a <code>workspaceId</code> column, as the catalogue
/// lists them. Before its time, a pass leaves both visitors active.</li>
/// <li>Its <code>expiresAt</code> set back, a pass expires each visitor and its workspace, at the pass's time: the
/// queued hand-off of another kind is cancelled, a running one is left to the worker, and the two cancels queued
/// before the expiry stay queued; the decision issue awaiting its decision and a failed one are cancelled and a
/// <code>decision_task_cancel</code> with the note <code>Contrast: expired</code> is queued for each, and a
/// <code>packing_task_cancel</code> for the packing task while the product keeps the packing list; one audit row
/// <code>workspace_expired</code> and one log line name it. A second pass changes nothing more.</li>
/// <li><code>CONTRAST_PURGE_AFTER_HOURS</code> after the expiry, the second workspace, with no hand-off left, is purged
/// and its visitor with it (address hash cleared, token hash kept); the first, whose cancels are still queued, is
/// not.</li>
/// <li>24 hours after its expiry, the first is purged whatever its hand-offs, with a warning naming them.</li>
/// <li>Of either workspace no row is left in any table that holds a workspace's rows, and no node in any global of
/// ours under its id; their own <code>Workspace</code> rows stay, <code>purged</code>, with their totals.</li></ol>
Method TestHousekeepingExpiry()
{
	Set held = ..Hold(), (v1, v2, ws1, ws2) = "", t = ..Now()
	Try {
		Set address = "198.51.100."_(($Job # 200) + 20)
		If '$$$AssertStatusOK(##class(Contrast.Workspace).IssueVisitor(address, ..#CID, .v1, .token, .plan), "the first visitor is admitted") Quit
		If '$$$AssertStatusOK(##class(Contrast.Workspace).IssueVisitor(address, ..#CID, .v2, .token, .plan), "the second visitor is admitted") Quit
		Set ws1 = "v-"_v1_"-friday", ws2 = "v-"_v2_"-friday"
		Do $$$AssertEquals(..State(ws1)_" "_..State(ws2), "active active", "with their Friday workspaces")
		Set g = ..Column("SELECT generation FROM Contrast_Data.Workspace WHERE id = ?", ws1)
		Set issue = "di-"_g_"-PART001-1-r1", task = "pk-"_g_"-1", handoff = "ho-"_g_"-901", failed = "di-"_g_"-PART002-1-r1"
		Set running = "ho-"_g_"-902", earlierIssue = "ho-"_g_"-903", earlierTask = "ho-"_g_"-904"
		Do ..Issue(ws1, g, issue, "awaiting_decision")
		Do ..Issue(ws1, g, failed, "failed", "PART002")
		Do ..Analysis(ws1, g, issue)
		Do ..Task(ws1, g, task, "pending")
		Do ..Handoff(ws1, g, handoff, "decision_issue_raise", "queued", "decision_issue", issue)
		Do ..Handoff(ws1, g, running, "packing_task_create", "running", "packing_task", task)
		Do ..Handoff(ws1, g, earlierIssue, "decision_task_cancel", "queued", "decision_issue", "di-"_g_"-PART009-1-r1")
		Do ..Handoff(ws1, g, earlierTask, "packing_task_cancel", "queued", "packing_task", "pk-"_g_"-9")
		Set ^Contrast.ProductRecord(ws1, g, issue) = $ListBuild(t, "{}")
		Set ^Contrast.RaiseAsked(ws1, handoff) = ..Stamp(t)
		Set ^Contrast.AiAsked(ws2, g, "se-"_g_"-PART001-1", 1) = "asking"
		Do $$$AssertEquals(..Sorted(..Tables()), ..Sorted(##class(Contrast.BS.Housekeeping).#WORKSPACETABLES), "the purge clears every table of ours with a workspaceId column")
		Do $$$AssertTrue(..Rows(ws1) > 0, "the first workspace holds its plan, its analysis and the rest ("_..Rows(ws1)_" rows)")

		Set sc = ##class(Contrast.BS.Housekeeping).TestRun(..Utc(t), .done)
		Do $$$AssertStatusOK(sc, "a pass before their time answers OK")
		Do $$$AssertEquals(..VisitorState(v1)_" "_..VisitorState(v2)_" "_..State(ws1)_" "_..State(ws2), "active active active active", "and leaves both visitors and their workspaces active")

		Do ..Run("UPDATE Contrast_Data.Visitor SET expiresAt = ? WHERE visitorId IN (?, ?)", ..Stamp(t - 120), v1, v2)
		Set mark = ..LastLogId(), at = t + 60
		Set sc = ##class(Contrast.BS.Housekeeping).TestRun(..Utc(at), .done)
		Do $$$AssertStatusOK(sc, "the pass after their time answers OK")
		Do $$$AssertEquals(..VisitorState(v1)_" "_..VisitorState(v2), "expired expired", "both visitors expire")
		Do $$$AssertEquals(..State(ws1)_" "_..State(ws2), "expired expired", "and their workspaces")
		Do $$$AssertEquals(..Column("SELECT expiredAt FROM Contrast_Data.Workspace WHERE id = ?", ws1), ..Stamp(at), "at the pass's time")
		Do $$$AssertTrue(done.visitorsExpired >= 2, "the pass counts the visitors: "_done.visitorsExpired)
		Do $$$AssertTrue(done.expired >= 2, "and the workspaces: "_done.expired)
		Do $$$AssertEquals(..HandoffColumn(ws1, handoff, "state"), "cancelled", "the queued hand-off of another kind is cancelled")
		Do $$$AssertEquals(..HandoffColumn(ws1, running, "state"), "running", "the running one is left to the worker")
		Do $$$AssertEquals(..HandoffColumn(ws1, earlierIssue, "state")_" "_..HandoffColumn(ws1, earlierTask, "state"), "queued queued", "the two cancels queued before the expiry stay queued")
		Do $$$AssertEquals(..Column("SELECT state FROM Contrast_Data.DecisionIssue WHERE workspaceId = ? AND id = ?", ws1, issue), "cancelled", "the decision issue is cancelled")
		Do $$$AssertTrue(..Column("SELECT closedAt FROM Contrast_Data.DecisionIssue WHERE workspaceId = ? AND id = ?", ws1, issue) '= "", "and closed")
		Do $$$AssertEquals(..Column("SELECT state||' '||payload||' '||generation FROM Contrast_Data.Handoff WHERE workspaceId = ? AND kind = 'decision_task_cancel' AND objectId = ?", ws1, issue), "queued {""note"":""Contrast: expired""} "_g, "its task's cancel is queued with the note")
		Do $$$AssertEquals(..Column("SELECT state||' '||CASE WHEN closedAt IS NULL THEN 'open' ELSE 'closed' END FROM Contrast_Data.DecisionIssue WHERE workspaceId = ? AND id = ?", ws1, failed), "cancelled closed", "the failed decision issue is cancelled and closed too, so it cannot be retried")
		Do $$$AssertEquals(..Column("SELECT state||' '||payload FROM Contrast_Data.Handoff WHERE workspaceId = ? AND kind = 'decision_task_cancel' AND objectId = ?", ws1, failed), "queued {""note"":""Contrast: expired""}", "and its task's cancel is queued with the note")
		Set packing = ..Column("SELECT COUNT(*) FROM Contrast_Data.Handoff WHERE workspaceId = ? AND kind = 'packing_task_cancel' AND objectId = ? AND state = 'queued'", ws1, task)
		Do $$$AssertEquals(packing, $Select(##class(Contrast.Setup).Setting("CONTRAST_PACKING_ROUTE") = "table": 0, 1: 1), "the packing task's cancel is queued while the product keeps the packing list")
		Do $$$AssertEquals(..Column("SELECT COUNT(*) FROM Contrast_Data.AuditEvent WHERE workspaceId = ? AND type = 'workspace_expired'", ws1), 1, "one audit row workspace_expired")
		Do $$$AssertEquals(..LogLines(mark, "workspace_expired", "visitor "_v1), 1, "one log line names the visitor")

		Set rows = ..Rows(ws1)
		Set sc = ##class(Contrast.BS.Housekeeping).TestRun(..Utc(at + 60), .done)
		Do $$$AssertStatusOK(sc, "a second pass answers OK")
		Do $$$AssertEquals(done.expired_" "_done.purged, "0 0", "and expires and purges nothing more")
		Do $$$AssertEquals(..Rows(ws1)_" "_..Column("SELECT COUNT(*) FROM Contrast_Data.AuditEvent WHERE workspaceId = ? AND type = 'workspace_expired'", ws1), rows_" 1", "the first workspace's rows are as they were")

		Set hour = 3600 * ##class(Contrast.Setup).Setting("CONTRAST_PURGE_AFTER_HOURS")
		Do ..Run("UPDATE Contrast_Data.Workspace SET expiredAt = ? WHERE id IN (?, ?)", ..Stamp(at - hour - 60), ws1, ws2)
		Set mark = ..LastLogId()
		Set sc = ##class(Contrast.BS.Housekeeping).TestRun(..Utc(at), .done)
		Do $$$AssertStatusOK(sc, "the pass an hour after the expiry answers OK")
		Do $$$AssertEquals(..State(ws2)_" "_..VisitorState(v2), "purged purged", "the second workspace, with no hand-off left, is purged, and its visitor")
		Do $$$AssertEquals(..Column("SELECT COALESCE(sourceHash, '')||' '||LENGTH(tokenHash) FROM Contrast_Data.Visitor WHERE visitorId = ?", v2), " 64", "the visitor's address hash is cleared and its token hash kept")
		Do $$$AssertEquals(..LogLines(mark, "workspace_purged", "0 undelivered hand-offs"), 1, "one log line says none was undelivered")
		Do $$$AssertEquals($Data(^Contrast.AiAsked(ws2)), 0, "and the answers kept for its proposals are removed with the rest")
		Do $$$AssertEquals(..State(ws1)_" "_..VisitorState(v1), "expired expired", "the first, whose cancels are queued, waits")

		Do ..Run("UPDATE Contrast_Data.Workspace SET expiredAt = ? WHERE id = ?", ..Stamp(at - 86400 - 60), ws1)
		Set open = ..Column("SELECT COUNT(*) FROM Contrast_Data.Handoff WHERE workspaceId = ? AND state IN ('queued', 'running')", ws1)
		Set mark = ..LastLogId()
		Set sc = ##class(Contrast.BS.Housekeeping).TestRun(..Utc(at), .done)
		Do $$$AssertStatusOK(sc, "the pass 24 hours after the expiry answers OK")
		Do $$$AssertEquals(..State(ws1)_" "_..VisitorState(v1), "purged purged", "the first workspace is purged whatever its hand-offs, and its visitor")
		Do $$$AssertEquals(..LogLines(mark, "workspace_purged", open_" undelivered hand-offs"), 1, "one log line names the "_open_" undelivered hand-offs")

		For ws = ws1, ws2 {
			Do $$$AssertEquals(..Rows(ws), 0, ws_": no row is left in any table of a workspace's rows")
			Do $$$AssertEquals(..Nodes(ws), "", ws_": no node of ours under its id is left")
			Do $$$AssertTrue(..Column("SELECT purgedAt FROM Contrast_Data.Workspace WHERE id = ?", ws) '= "", ws_": its own row stays, purged, with its time")
		}
		Do $$$AssertEquals(..Column("SELECT generation||' '||kind FROM Contrast_Data.Workspace WHERE id = ?", ws1), g_" visitor", "with its totals")
	} Catch ex {
		Do $$$AssertFailure("TestHousekeepingExpiry raised "_ex.DisplayString())
	}
	For ws = ws1, ws2 { If ws '= "" Do ..Clean(ws) }
	For v = v1, v2 { If v '= "" Do ..RemoveVisitor(v) }
	Do ..Release(held)
}

/// One failure of one workspace's step is logged once, and the pass goes on: with the step's test point set for the
/// first of two visitor workspaces whose visitor has expired, a pass answers that failure (<code>server_error</code>),
/// writes exactly one <code>housekeeping_failed</code> line, naming that workspace and saying why, and none naming the
/// other; the failed step is rolled back, so the first workspace stays active, and the pass goes on to the second and
/// expires it. With the point taken away the next pass expires the first too and writes no such line. The point is
/// taken away on every path.
Method TestHousekeepingFailedOnce()
{
	Set held = ..Hold(), t = ..Now(), v = ..NewVisitorId(), first = "t-hkp-fail1-"_$Job, next = "t-hkp-fail2-"_$Job
	Try {
		Do ..Visitor(v, "expired", t - 3600)
		Do ..Make(first, "visitor", 1, v), ..Make(next, "visitor", 1, v)
		Set ^Contrast.Test("fail", "housekeeping", first) = 1
		Set mark = ..LastLogId()
		Set sc = ##class(Contrast.BS.Housekeeping).TestRun(..Utc(t), .done)
		Do $$$AssertEquals(##class(Contrast.Engine).ErrorCode(sc, , .message), "server_error", "the pass answers the failure")
		Do $$$AssertTrue(message [ first, "naming the workspace: "_message)
		Do $$$AssertEquals(..LogLines(mark, "housekeeping_failed", """level"":""error"""), 1, "exactly one housekeeping_failed line is written")
		Do $$$AssertEquals(..LogLines(mark, "housekeeping_failed", """ws"":"""_first_""""), 1, "and it names the failing workspace")
		Do $$$AssertEquals(..LogLines(mark, "housekeeping_failed", "the test point stopped the housekeeping step of workspace "_first), 1, "and says why")
		Do $$$AssertEquals(..LogLines(mark, "housekeeping_failed", """ws"":"""_next_""""), 0, "none names the other workspace")
		Do $$$AssertEquals(..State(first), "active", "the failed step is rolled back: the first workspace stays active")
		Do $$$AssertEquals(..State(next), "expired", "the pass goes on to the next workspace and expires it")
		Do $$$AssertTrue($IsObject($Get(done)) && (done.expired >= 1), "and counts it")
		Kill ^Contrast.Test("fail", "housekeeping", first)
		Set mark = ..LastLogId()
		Set sc = ##class(Contrast.BS.Housekeeping).TestRun(..Utc(t + 60), .done)
		Do $$$AssertStatusOK(sc, "with the point taken away the next pass answers OK")
		Do $$$AssertEquals(..State(first), "expired", "and expires the first workspace")
		Do $$$AssertEquals(..LogLines(mark, "housekeeping_failed", """level"":""error"""), 0, "with no housekeeping_failed line")
	} Catch ex {
		Do $$$AssertFailure("TestHousekeepingFailedOnce raised "_ex.DisplayString())
	}
	Kill ^Contrast.Test("fail", "housekeeping", first)
	Do ..Clean(first), ..Clean(next), ..RemoveVisitor(v)
	Do ..Release(held)
}

/// A visitor's workspace lives 24 hours from its creation, whatever its visitor's activity: a visitor renewed into the
/// future whose workspace was made 24 hours ago expires with it; a visitor made an hour ago with the same renewal stays
/// active.
Method TestHousekeepingLifetime()
{
	Set held = ..Hold(), t = ..Now(), old = "t-hkp-old-"_$Job, young = "t-hkp-young-"_$Job, v1 = ..NewVisitorId(), v2 = ..NewVisitorId()
	Try {
		Do ..Visitor(v1, "active", t + 3600), ..Visitor(v2, "active", t + 3600)
		Do ..Make(old, "visitor", 1, v1), ..Make(young, "visitor", 1, v2)
		Do ..Run("UPDATE Contrast_Data.Workspace SET createdAt = ? WHERE id = ?", ..Stamp(t - 86400 - 60), old)
		Do ..Run("UPDATE Contrast_Data.Workspace SET createdAt = ? WHERE id = ?", ..Stamp(t - 3600), young)
		Set sc = ##class(Contrast.BS.Housekeeping).TestRun(..Utc(t), .done)
		Do $$$AssertStatusOK(sc, "the pass answers OK")
		Do $$$AssertEquals(..VisitorState(v1)_" "_..State(old), "expired expired", "the visitor whose workspace is 24 hours old expires, with it")
		Do $$$AssertEquals(..VisitorState(v2)_" "_..State(young), "active active", "the one made an hour ago stays active")
	} Catch ex {
		Do $$$AssertFailure("TestHousekeepingLifetime raised "_ex.DisplayString())
	}
	Do ..Clean(old), ..Clean(young), ..RemoveVisitor(v1), ..RemoveVisitor(v2)
	Do ..Release(held)
}

/// A refresh whose owner died is ended by the pass, once: planted running with no lock held, it is ended as failed
/// with <code>server_error</code> and one warning line <code>refresh_interrupted</code>; a second pass leaves its end as
/// it was and writes no second line.
Method TestHousekeepingRefresh()
{
	Set held = ..Hold(), ws = "t-hkp-refresh-"_$Job, t = ..Now()
	Try {
		Do ..Make(ws, "scenario", 1, "")
		Do ..Operation(ws, 1, "op-1-91", "plan_refresh", "running", t)
		Set mark = ..LastLogId()
		Set sc = ##class(Contrast.BS.Housekeeping).TestRun(..Utc(t), .done)
		Do $$$AssertStatusOK(sc, "the pass answers OK")
		Do $$$AssertTrue(done.refreshesEnded >= 1, "and counts the refresh it ended: "_done.refreshesEnded)
		Set ended = ..Column("SELECT state||' '||errorCode||' '||endedAt FROM Contrast_Data.Operation WHERE workspaceId = ? AND id = 'op-1-91'", ws)
		Do $$$AssertEquals($Piece(ended, " ", 1, 2), "failed server_error", "the dead refresh is ended as failed, server_error")
		Do $$$AssertTrue($Piece(ended, " ", 3) '= "", "with its end")
		Do $$$AssertEquals(..LogLines(mark, "refresh_interrupted", "op-1-91 interrupted"), 1, "one line refresh_interrupted names it")
		Hang 1.1
		Set sc = ##class(Contrast.BS.Housekeeping).TestRun(..Utc(t + 60), .done)
		Do $$$AssertStatusOK(sc, "a second pass answers OK")
		Do $$$AssertEquals(..Column("SELECT state||' '||errorCode||' '||endedAt FROM Contrast_Data.Operation WHERE workspaceId = ? AND id = 'op-1-91'", ws), ended, "and leaves its end as it was")
		Do $$$AssertEquals(..LogLines(mark, "refresh_interrupted", "op-1-91 interrupted"), 1, "with no second line")
	} Catch ex {
		Do $$$AssertFailure("TestHousekeepingRefresh raised "_ex.DisplayString())
	}
	Do ..Clean(ws)
	Do ..Release(held)
}

/// The clean-up of a reset is ended by the pass when the reset's own record did not end it: with every undo hand-off
/// delivered, the reset's operation still running is ended <code>succeeded</code>; with one still queued, it stays
/// running.
Method TestHousekeepingCleanup()
{
	Set held = ..Hold(), done = "t-hkp-cleaned-"_$Job, open = "t-hkp-cleaning-"_$Job, t = ..Now()
	Try {
		For ws = done, open {
			Do ..Make(ws, "scenario", 2, "")
			Do ..Operation(ws, 2, "op-2-1", "reset", "running", t)
			Do ..Handoff(ws, 2, "ho-2-1", "decision_flag_sync", $Select(ws = done: "delivered", 1: "queued"), "product_part", "PART001", 1)
		}
		Set sc = ##class(Contrast.BS.Housekeeping).TestRun(..Utc(t), .counts)
		Do $$$AssertStatusOK(sc, "the pass answers OK")
		Do $$$AssertTrue(counts.cleanupsEnded >= 1, "and counts the clean-up it ended: "_counts.cleanupsEnded)
		Do $$$AssertEquals(..Column("SELECT state FROM Contrast_Data.Operation WHERE workspaceId = ? AND id = 'op-2-1'", done), "succeeded", "every undo hand-off delivered: the reset's clean-up is ended succeeded")
		Do $$$AssertEquals(..Column("SELECT state FROM Contrast_Data.Operation WHERE workspaceId = ? AND id = 'op-2-1'", open), "running", "one still queued: it stays running")
	} Catch ex {
		Do $$$AssertFailure("TestHousekeepingCleanup raised "_ex.DisplayString())
	}
	Do ..Clean(done), ..Clean(open)
	Do ..Release(held)
}

/// What a reset leaves after its commit is removed by the next pass: the cached conditional effects of every ended
/// generation of a workspace are killed, and those of its current generation are kept.
Method TestHousekeepingEffects()
{
	Set held = ..Hold(), ws = "t-hkp-effects-"_$Job, t = ..Now()
	Try {
		Do ..Make(ws, "scenario", 3, "")
		For g = 1, 2, 3 { Set ^Contrast.Effect(ws, g, "pl-"_g_"-1", "d9882c88") = "{}" }
		Set sc = ##class(Contrast.BS.Housekeeping).TestRun(..Utc(t), .done)
		Do $$$AssertStatusOK(sc, "the pass answers OK")
		Do $$$AssertTrue(done.effectsRemoved >= 2, "and counts the generations whose effects it removed: "_done.effectsRemoved)
		Do $$$AssertEquals($Data(^Contrast.Effect(ws, 1))_" "_$Data(^Contrast.Effect(ws, 2)), "0 0", "the ended generations' effects are gone")
		Do $$$AssertEquals($Get(^Contrast.Effect(ws, 3, "pl-3-1", "d9882c88")), "{}", "the current generation's are kept")
	} Catch ex {
		Do $$$AssertFailure("TestHousekeepingEffects raised "_ex.DisplayString())
	}
	Do ..Clean(ws)
	Do ..Release(held)
}

/// The trim of old generations. A visitor's workspace in generation 3:
/// <ul><li>generation 1, ended by a reset three hours ago, nothing of it open: every row of it is deleted, with its
/// nodes in our globals;</li>
/// <li>generation 2, ended two hours ago, a hand-off of it still queued: kept, until its end is 24 hours past, when it
/// is deleted whatever its hand-offs;</li>
/// <li>generation 3, the current one: kept.</li></ul>
/// A Monday workspace in generation 2, its first generation ended two hours ago: only that generation's plan lines,
/// previews, stored answers and operations are deleted; its audit rows and hand-offs are kept as history.
Method TestHousekeepingGenerations()
{
	Set held = ..Hold(), ws = "t-hkp-gens-"_$Job, monday = "t-hkp-monday-"_$Job, t = ..Now()
	Try {
		Do ..Make(ws, "visitor", 3, "")
		Do ..Run("UPDATE Contrast_Data.Workspace SET generationStartedAt = ? WHERE id = ?", ..Stamp(t - 7200), ws)
		For g = 1, 2, 3 {
			Do ..Audit(ws, g, t), ..Lines(ws, g, "pl-"_g_"-1", 2), ..Operation(ws, g, "op-"_g_"-5", "analysis", "succeeded", t)
			Do ..Handoff(ws, g, "ho-"_g_"-1", "decision_issue_raise", $Select(g = 2: "queued", 1: "delivered"), "decision_issue", "di-"_g_"-PART001-1-r1")
			Set ^Contrast.Seq(ws, g, "au") = 1, ^Contrast.OrderRelease(ws, g, "SO-1") = "rel-"_g_"-1", ^Contrast.ProductRecord(ws, g, "di-"_g_"-PART001-1-r1") = ""
			Set ^Contrast.RaiseAsked(ws, "ho-"_g_"-1") = ..Stamp(t), ^Contrast.AiAsked(ws, g, "se-"_g_"-PART001-1", 1) = "asking"
		}
		Do ..Operation(ws, 2, "op-2-1", "reset", "succeeded", t - 10800)
		Do ..Operation(ws, 3, "op-3-1", "reset", "succeeded", t - 7200)
		Do ..Make(monday, "scenario", 2, "")
		Do ..Run("UPDATE Contrast_Data.Workspace SET generationStartedAt = ? WHERE id = ?", ..Stamp(t - 7200), monday)
		Do ..Audit(monday, 1, t), ..Lines(monday, 1, "pl-1-1", 2), ..Operation(monday, 1, "op-1-5", "analysis", "succeeded", t)
		Do ..Preview(monday, 1, "pv-1-1", "valid", t + 600), ..Key(monday, 1, t)
		Do ..Handoff(monday, 1, "ho-1-1", "decision_issue_raise", "delivered", "decision_issue", "di-1-PART001-1-r1")

		Set sc = ##class(Contrast.BS.Housekeeping).TestRun(..Utc(t), .done)
		Do $$$AssertStatusOK(sc, "the pass answers OK")
		Do $$$AssertEquals(..GenerationRows(ws, 1), 0, "generation 1 of the visitor's workspace: every row deleted")
		Do $$$AssertEquals($Data(^Contrast.Seq(ws, 1))_$Data(^Contrast.OrderRelease(ws, 1))_$Data(^Contrast.ProductRecord(ws, 1))_$Data(^Contrast.RaiseAsked(ws, "ho-1-1"))_$Data(^Contrast.AiAsked(ws, 1)), "00000", "and its nodes, the answers kept for its proposals among them")
		Do $$$AssertEquals(..GenerationRows(ws, 2), 6, "generation 2, a hand-off of it queued: kept (its audit row, lines, operations and hand-off)")
		Do $$$AssertEquals(..GenerationRows(ws, 3), 6, "generation 3: kept")
		Do $$$AssertEquals($Data(^Contrast.Seq(ws, 2))_$Data(^Contrast.Seq(ws, 3))_$Data(^Contrast.RaiseAsked(ws, "ho-2-1"))_$Data(^Contrast.AiAsked(ws, 2))_$Data(^Contrast.AiAsked(ws, 3)), "101011010", "with their nodes")
		Do $$$AssertTrue(done.trimmed >= 5, "the pass counts the rows it trimmed: "_done.trimmed)
		Set rows = ""
		For table = "PlanLine", "Preview", "RequestKey", "Operation", "AuditEvent", "Handoff" { Set rows = rows_" "_table_"="_..Column("SELECT COUNT(*) FROM Contrast_Data."_table_" WHERE workspaceId = ? AND generation = 1", monday) }
		Do $$$AssertEquals(rows, " PlanLine=0 Preview=0 RequestKey=0 Operation=0 AuditEvent=1 Handoff=1", "the Monday workspace deletes only its old plan lines, previews, stored answers and operations")

		Do ..Run("UPDATE Contrast_Data.Operation SET createdAt = ? WHERE workspaceId = ? AND id = 'op-3-1'", ..Stamp(t - 86400 - 60), ws)
		Set sc = ##class(Contrast.BS.Housekeeping).TestRun(..Utc(t), .done)
		Do $$$AssertStatusOK(sc, "the pass after 24 hours answers OK")
		Do $$$AssertEquals(..GenerationRows(ws, 2), 0, "generation 2 is deleted whatever its hand-offs")
		Do $$$AssertEquals($Data(^Contrast.Seq(ws, 2))_$Data(^Contrast.RaiseAsked(ws, "ho-2-1"))_$Data(^Contrast.AiAsked(ws, 2)), "000", "with its nodes")
		Do $$$AssertEquals(..GenerationRows(ws, 3), 6, "generation 3 is kept")
	} Catch ex {
		Do $$$AssertFailure("TestHousekeepingGenerations raised "_ex.DisplayString())
	}
	Do ..Clean(ws), ..Clean(monday)
	Do ..Release(held)
}

/// The trim of plans: of the current generation's five plans, the lines of every plan but the newest three are
/// deleted, with those plans' cached effects; the current plan's are kept even when it is not among the newest; every
/// plan's own row is kept.
Method TestHousekeepingPlans()
{
	Set held = ..Hold(), ws = "t-hkp-plans-"_$Job, t = ..Now()
	Try {
		Do ..Make(ws, "scenario", 1, "")
		For n = 1:1:5 {
			Do ..Plan(ws, 1, "pl-1-"_n, n), ..Lines(ws, 1, "pl-1-"_n, 2)
			Set ^Contrast.Effect(ws, 1, "pl-1-"_n, "d9882c88") = "{}"
		}
		Do ..Run("UPDATE Contrast_Data.Workspace SET currentPlanId = 'pl-1-1', planRevision = 5 WHERE id = ?", ws)
		Set sc = ##class(Contrast.BS.Housekeeping).TestRun(..Utc(t), .done)
		Do $$$AssertStatusOK(sc, "the pass answers OK")
		Set lines = "", effects = ""
		For n = 1:1:5 {
			Set lines = lines_" "_..Column("SELECT COUNT(*) FROM Contrast_Data.PlanLine WHERE workspaceId = ? AND planId = ?", ws, "pl-1-"_n)
			Set effects = effects_" "_$Data(^Contrast.Effect(ws, 1, "pl-1-"_n))
		}
		Do $$$AssertEquals(lines, " 2 0 2 2 2", "the lines of the newest three plans and of the current plan are kept, the rest deleted")
		Do $$$AssertEquals(effects, " 10 0 10 10 10", "and the deleted plans' effects with them")
		Do $$$AssertEquals(..Column("SELECT COUNT(*) FROM Contrast_Data.PlanRun WHERE workspaceId = ?", ws), 5, "every plan's own row is kept")
		Do $$$AssertTrue(done.trimmed >= 2, "the pass counts the rows it trimmed: "_done.trimmed)
	} Catch ex {
		Do $$$AssertFailure("TestHousekeepingPlans raised "_ex.DisplayString())
	}
	Do ..Clean(ws)
	Do ..Release(held)
}

/// The trim of previews: a preview past its expiry by more than an hour and one marked expired are deleted; one past
/// its expiry by half an hour, one used by a release and one a release names are kept.
Method TestHousekeepingPreviews()
{
	Set held = ..Hold(), ws = "t-hkp-previews-"_$Job, t = ..Now()
	Try {
		Do ..Make(ws, "scenario", 1, "")
		Do ..Preview(ws, 1, "pv-1-1", "valid", t - 7200)
		Do ..Preview(ws, 1, "pv-1-2", "valid", t - 1800)
		Do ..Preview(ws, 1, "pv-1-3", "expired", t + 3600)
		Do ..Preview(ws, 1, "pv-1-4", "used", t - 7200, "rel-1-1")
		Do ..Preview(ws, 1, "pv-1-5", "valid", t - 7200)
		Do ..ReleaseRow(ws, 1, "rel-1-2", "pv-1-5", t)
		Set sc = ##class(Contrast.BS.Housekeeping).TestRun(..Utc(t), .done)
		Do $$$AssertStatusOK(sc, "the pass answers OK")
		Set kept = ""
		For n = 1:1:5 { Set kept = kept_" "_..Column("SELECT COUNT(*) FROM Contrast_Data.Preview WHERE workspaceId = ? AND id = ?", ws, "pv-1-"_n) }
		Do $$$AssertEquals(kept, " 0 1 0 1 1", "an hour past its expiry and marked expired: deleted; half an hour past, used and named by a release: kept")
	} Catch ex {
		Do $$$AssertFailure("TestHousekeepingPreviews raised "_ex.DisplayString())
	}
	Do ..Clean(ws)
	Do ..Release(held)
}

/// The trim of what a visitor's workspace gathers while it lives. A visitor's workspace in generation 2:
/// <ul><li>of its plan refreshes, one that succeeded an hour ago and one that failed twenty minutes ago are deleted;
/// one that ended five minutes ago is kept, and so is one that started half an hour ago and ended two minutes ago, and
/// its refresh of generation 1 (that generation's trim decides);
/// its analysis of an hour ago is kept;</li>
/// <li>of its stored answers, one made an hour and a minute ago is deleted with its stored body, one made half an hour
/// ago is kept.</li></ul>
/// A second visitor's workspace whose refreshes all ended long ago keeps only its newest. The Monday workspace keeps
/// its old refreshes and its old stored answer. An hour later, the first workspace's refresh of five minutes ago, now
/// old, is kept as the newest of generation 2, and its stored answer of half an hour ago is deleted.
Method TestHousekeepingVisit()
{
	Set held = ..Hold(), t = ..Now(), ws = "t-hkp-visit-"_$Job, quiet = "t-hkp-quiet-"_$Job, monday = "t-hkp-mvisit-"_$Job
	Set v1 = ..NewVisitorId(), v2 = ..NewVisitorId()
	Try {
		Do ..Visitor(v1, "active", t + 86400), ..Visitor(v2, "active", t + 86400)
		Do ..Make(ws, "visitor", 2, v1), ..Make(quiet, "visitor", 1, v2), ..Make(monday, "scenario", 1, "")
		Do ..Operation(ws, 1, "op-1-1", "plan_refresh", "succeeded", t - 7200)
		Do ..Operation(ws, 2, "op-2-1", "plan_refresh", "succeeded", t - 3600)
		Do ..Operation(ws, 2, "op-2-2", "plan_refresh", "failed", t - 1200)
		Do ..Operation(ws, 2, "op-2-3", "plan_refresh", "succeeded", t - 300)
		Do ..Operation(ws, 2, "op-2-4", "analysis", "succeeded", t - 3600)
		Do ..Operation(ws, 2, "op-2-5", "plan_refresh", "succeeded", t - 1800), ..Run("UPDATE Contrast_Data.Operation SET endedAt = ? WHERE workspaceId = ? AND id = 'op-2-5'", ..Stamp(t - 120), ws)
		Do ..Key(ws, 2, t - 3660, "k-hkp-old"), ..Key(ws, 2, t - 1800, "k-hkp-young")
		Set body = ##class(Contrast.Data.RequestKey).KeyIdxOpen(ws, 2, "k-hkp-old").responseBody.%Oid()
		Do $$$AssertTrue(##class(%Stream.GlobalCharacter).%Exists(body), "the old stored answer's body is there before the pass")
		For n = 1:1:3 { Do ..Operation(quiet, 1, "op-1-"_n, "plan_refresh", "succeeded", t - 7200 + (n * 60)) }
		Do ..Operation(monday, 1, "op-1-1", "plan_refresh", "succeeded", t - 7200), ..Operation(monday, 1, "op-1-2", "plan_refresh", "succeeded", t - 3600)
		Do ..Key(monday, 1, t - 7200, "k-hkp-monday")

		Set sc = ##class(Contrast.BS.Housekeeping).TestRun(..Utc(t), .done)
		Do $$$AssertStatusOK(sc, "the pass answers OK")
		Do $$$AssertTrue(done.trimmed >= 5, "and counts the rows it trimmed: "_done.trimmed)
		Do $$$AssertEquals(..Ids(ws, "Operation"), "op-1-1 op-2-3 op-2-4 op-2-5", "the visitor's refreshes ended over ten minutes ago are deleted; the one of five minutes ago, generation 1's and the analysis are kept; one that ended two minutes ago after a long run is kept")
		Do $$$AssertEquals(..Ids(ws, "RequestKey"), "k-hkp-young", "its stored answer of over an hour ago is deleted and the one of half an hour ago kept")
		Do $$$AssertNotTrue(##class(%Stream.GlobalCharacter).%Exists(body), "with the deleted answer's stored body")
		Do $$$AssertEquals(..Ids(quiet, "Operation"), "op-1-3", "a visitor whose refreshes all ended long ago keeps its newest")
		Do $$$AssertEquals(..Ids(monday, "Operation")_" / "_..Ids(monday, "RequestKey"), "op-1-1 op-1-2 / k-hkp-monday", "the Monday workspace keeps its old refreshes and stored answer")
		Do $$$AssertEquals(..State(ws)_" "_..VisitorState(v1), "active active", "and the visitor's workspace stays active")

		Set sc = ##class(Contrast.BS.Housekeeping).TestRun(..Utc(t + 3600), .done)
		Do $$$AssertStatusOK(sc, "a pass an hour later answers OK")
		Do $$$AssertEquals(..Ids(ws, "Operation", 2), "op-2-3 op-2-4", "the refresh of then five minutes ago, old now, is kept as the newest")
		Do $$$AssertEquals(..Ids(ws, "RequestKey", 2), "", "and the stored answer of then half an hour ago is deleted")
	} Catch ex {
		Do $$$AssertFailure("TestHousekeepingVisit raised "_ex.DisplayString())
	}
	Do ..Clean(ws), ..Clean(quiet), ..Clean(monday), ..RemoveVisitor(v1), ..RemoveVisitor(v2)
	Do ..Release(held)
}

/// What belongs to no workspace: live weather readings older than <code>CONTRAST_WEATHER_KEEP_DAYS</code> are deleted
/// and the fixture's kept; visitors' rows expired or purged more than seven days ago are deleted and one six days ago
/// kept; day counters more than eight days before the current UTC date are killed, eight days and today kept; the
/// rate limit keeps the current minute and the one before, and the older minutes are killed.
Method TestHousekeepingShared()
{
	Set held = ..Hold(), t = ..Now(), rate = "t-hkp-rate-"_$Job, count = "t-hkp-count-"_$Job
	Set (v1, v2, v3) = ""
	Try {
		Set days = 86400 * ##class(Contrast.Setup).Setting("CONTRAST_WEATHER_KEEP_DAYS")
		Set oldReading = ..Stamp(t - days - 3600 - ($Job # 3600)), newReading = ..Stamp(t - 86400 - ($Job # 3600))
		Do ..Reading("live", oldReading), ..Reading("fixture", oldReading), ..Reading("live", newReading)
		Set v1 = ..NewVisitorId(), v2 = ..NewVisitorId(), v3 = ..NewVisitorId()
		Do ..Visitor(v1, "expired", t - (8 * 86400)), ..Visitor(v2, "purged", t - (8 * 86400)), ..Visitor(v3, "expired", t - (6 * 86400))
		Set today = t \ 86400
		For back = 9, 8, 0 { Set ^Contrast.Count(count, $ZDate(today - back, 3)) = 1 }
		Set ^Contrast.Count(count, "total") = 1
		For back = 0, 1, 2, 10 { Set ^Contrast.Rate(rate, ..Minute(t - (60 * back))) = 1 }
		Set sc = ##class(Contrast.BS.Housekeeping).TestRun(..Utc(t), .done)
		Do $$$AssertStatusOK(sc, "the pass answers OK")
		Set readings = ""
		For item = "live "_oldReading, "fixture "_oldReading, "live "_newReading {
			Set readings = readings_" "_..Column("SELECT COUNT(*) FROM Contrast_Data.WeatherObservation WHERE source = ? AND observedAt = ?", $Piece(item, " "), $Piece(item, " ", 2, 3))
		}
		Do $$$AssertEquals(readings, " 0 1 1", "an old live reading is deleted; the fixture's and a recent live one are kept")
		Do $$$AssertEquals(..VisitorState(v1)_"|"_..VisitorState(v2)_"|"_..VisitorState(v3), "||expired", "visitors expired or purged eight days ago are deleted, six days ago kept")
		Set kept = ""
		For back = 9, 8, 0 { Set kept = kept_$Data(^Contrast.Count(count, $ZDate(today - back, 3))) }
		Do $$$AssertEquals(kept_$Data(^Contrast.Count(count, "total")), "0111", "counters of nine days ago are killed; of eight days ago and today kept, and a node that is no date")
		Set kept = ""
		For back = 0, 1, 2, 10 { Set kept = kept_$Data(^Contrast.Rate(rate, ..Minute(t - (60 * back)))) }
		Do $$$AssertEquals(kept, "1100", "the rate limit keeps the current minute and the one before")
		Do $$$AssertTrue((done.visitorsRemoved >= 2) && (done.countersRemoved >= 1) && (done.rateMinutes >= 2), "the pass counts them: "_done.%ToJSON())
	} Catch ex {
		Do $$$AssertFailure("TestHousekeepingShared raised "_ex.DisplayString())
	}
	Kill ^Contrast.Rate(rate), ^Contrast.Count(count)
	For v = v1, v2, v3 { If v '= "" Do ..RemoveVisitor(v) }
	Try {
		Do ..Run("DELETE FROM Contrast_Data.WeatherObservation WHERE locationId = 't-hkp'")
	} Catch {
	}
	Do ..Release(held)
}

// ---- Helpers ----

/// Holds the production's housekeeping item and the hand-off worker: each enabled one is disabled, and its name
/// returned, so <method>Release</method> enables it again.
ClassMethod Hold() As %String
{
	Set held = ""
	For item = "Contrast.BS.Housekeeping", "Contrast.BS.HandoffWorker" {
		Try {
			Set rs = ##class(%SQL.Statement).%ExecDirect(, "SELECT Enabled FROM Ens_Config.Item WHERE Name = ? AND Production = 'SC.Core.BP.SCDefaultProduction'", item)
			If rs.%Next() && rs.%GetData(1) && $$$ISOK(##class(Ens.Director).EnableConfigItem(item, 0, 1)) Set held = held_$ListBuild(item)
		} Catch {
		}
	}
	Quit held
}

/// Enables again each item <method>Hold</method> disabled.
ClassMethod Release(held As %String)
{
	Set p = 0
	While $ListNext(held, p, item) { Do ##class(Ens.Director).EnableConfigItem(item, 1, 1) }
}

/// The seconds since 1840 (UTC) now.
ClassMethod Now() As %Integer
{
	Set ts = $ZTimeStamp
	Quit (+ts * 86400) + ($Piece(ts, ",", 2) \ 1)
}

/// <var>t</var> as the hook's form, <code>YYYY-MM-DDThh:mm:ssZ</code>.
ClassMethod Utc(t As %Integer) As %String
{
	Quit $Translate(..Stamp(t), " ", "T")_"Z"
}

/// <var>t</var> as a <code>%TimeStamp</code>.
ClassMethod Stamp(t As %Integer) As %String
{
	Quit $ZDateTime((t \ 86400)_","_(t # 86400), 3, 1, 0)
}

/// The rate limit's minute of <var>t</var>, <code>YYYY-MM-DDThh:mm</code>.
ClassMethod Minute(t As %Integer) As %String
{
	Quit $Translate($Extract(..Stamp(t), 1, 16), " ", "T")
}

/// A visitor id no other row has: 16 hex characters.
ClassMethod NewVisitorId() As %String
{
	Quit $ZConvert(##class(%xsd.hexBinary).LogicalToXSD($System.Encryption.GenCryptRand(8)), "L")
}

/// A visitor's row in <var>state</var>, expiring at <var>expires</var>, made an hour before now.
ClassMethod Visitor(visitorId As %String, state As %String, expires As %Integer)
{
	Set now = ..Now(), row = ##class(Contrast.Data.Visitor).%New()
	Set row.visitorId = visitorId, row.tokenHash = $ZConvert(##class(%xsd.hexBinary).LogicalToXSD($System.Encryption.GenCryptRand(32)), "L")
	Set row.state = state, row.sourceHash = $Extract(row.tokenHash, 1, 16), row.createdAt = ..Stamp(now - 3600), row.lastSeenAt = ..Stamp(now - 3600)
	Set row.expiresAt = ..Stamp(expires)
	$$$ThrowOnError(row.%Save())
}

ClassMethod RemoveVisitor(visitorId As %String)
{
	Do ##class(%SQL.Statement).%ExecDirect(, "DELETE FROM Contrast_Data.Visitor WHERE visitorId = ?", visitorId)
	Kill ^Contrast.Rate(visitorId)
}

/// A workspace row of <var>kind</var> in <var>generation</var>, of visitor <var>visitorId</var> when given, made now.
ClassMethod Make(ws As %String, kind As %String, generation As %Integer, visitorId As %String)
{
	Do ##class(Contrast.Test.API).MakeWorkspace(ws, generation, 0)
	Do ..Run("UPDATE Contrast_Data.Workspace SET kind = ?, scenario = ?, visitorId = ? WHERE id = ?", kind, $Select(kind = "scenario": "monday", 1: "friday"), $Select(visitorId = "": "", 1: visitorId), ws)
}

/// Removes a test workspace: its rows in every table, its nodes in our globals and its own row.
ClassMethod Clean(ws As %String)
{
	Try {
		Set tables = ..Tables()
		For i = 1:1:$Length(tables, ",") { Do ##class(%SQL.Statement).%ExecDirect(, "DELETE FROM Contrast_Data."_$Piece(tables, ",", i)_" WHERE workspaceId = ?", ws) }
		For name = "^Contrast.Effect", "^Contrast.OrderRelease", "^Contrast.Seq", "^Contrast.ProductRecord", "^Contrast.RaiseAsked", "^Contrast.AiAsked" { Kill @name@(ws) }
		Do ##class(%SQL.Statement).%ExecDirect(, "DELETE FROM Contrast_Data.Workspace WHERE id = ?", ws)
	} Catch {
	}
}

/// A decision issue about the shortage of <var>part</var>, raised on the issue API's route, in <var>state</var>.
ClassMethod Issue(ws As %String, generation As %Integer, id As %String, state As %String, part As %String = "PART001")
{
	Set row = ##class(Contrast.Data.DecisionIssue).%New()
	Set row.workspaceId = ws, row.generation = generation, row.id = id, row.subjectKind = "shortage", row.episodeId = "se-"_generation_"-"_part_"-1"
	Set row.evidenceRevision = 1, row.route = "api", row.simulated = 0, row.state = state, row.decisionDigest = "digest-hkp"
	Set row.legalOptions = "A,B", row.rulesPick = "ask_dock", row.raisedAt = ..Stamp(..Now()), row.correlationId = ..#CID
	$$$ThrowOnError(row.%Save())
}

/// The analysis of decision issue <var>issue</var>: its rules record.
ClassMethod Analysis(ws As %String, generation As %Integer, issue As %String)
{
	Set row = ##class(Contrast.Data.AiRecord).%New()
	Set row.workspaceId = ws, row.generation = generation, row.id = "ai-"_generation_"-901", row.decisionIssueId = issue
	Set row.episodeId = "se-"_generation_"-PART001-1", row.evidenceRevision = 1, row.mode = "rules", row.source = "rules"
	Set row.bundleHash = "bundle-hkp", row.output = "{}", row.validation = "{}", row.startedAt = ..Stamp(..Now()), row.correlationId = ..#CID
	Do row.bundle.Write("{}")
	$$$ThrowOnError(row.%Save())
}

/// A packing task in <var>state</var>, for a release of its own.
ClassMethod Task(ws As %String, generation As %Integer, id As %String, state As %String)
{
	Set row = ##class(Contrast.Data.PackingTask).%New()
	Set row.workspaceId = ws, row.generation = generation, row.id = id, row.releaseId = "rel-"_generation_"-901"
	Set row.state = state, row.subject = "Contrast housekeeping test"
	Do row.manifest.Write("{}")
	$$$ThrowOnError(row.%Save())
}

/// A parked hand-off of <var>kind</var> in <var>state</var> about <var>objectType</var> <var>objectId</var>, written in
/// <var>generation</var> for <var>target</var> (that generation when "").
ClassMethod Handoff(ws As %String, generation As %Integer, id As %String, kind As %String, state As %String, objectType As %String, objectId As %String, target As %Integer = "")
{
	Set now = ..Stamp(..Now()), row = ##class(Contrast.Data.Handoff).%New()
	Set row.workspaceId = ws, row.generation = generation, row.id = id, row.kind = kind, row.state = state
	Set row.targetGeneration = $Select(target = "": generation, 1: target), row.objectType = objectType, row.objectId = objectId
	Set row.payload = "{}", row.attempts = $Select(state = "queued": 0, 1: 1), row.nextAttemptAt = ..#PARKED, row.createdAt = now
	Set row.correlationId = ..#CID
	If state '= "queued" Set row.firstAttemptAt = now, row.claimedAt = now
	If state = "delivered" Set row.deliveredAt = now
	$$$ThrowOnError(row.%Save())
}

/// An operation of <var>kind</var> about the workspace, in <var>state</var>, made at <var>t</var>.
ClassMethod Operation(ws As %String, generation As %Integer, id As %String, kind As %String, state As %String, t As %Integer)
{
	Set row = ##class(Contrast.Data.Operation).%New()
	Set row.workspaceId = ws, row.generation = generation, row.id = id, row.kind = kind, row.state = state
	Set row.objectType = "workspace", row.objectId = ws, row.createdAt = ..Stamp(t), row.correlationId = ..#CID
	If (state = "succeeded") || (state = "failed") Set row.endedAt = ..Stamp(t)
	$$$ThrowOnError(row.%Save())
}

/// One audit row of <var>generation</var>.
ClassMethod Audit(ws As %String, generation As %Integer, t As %Integer)
{
	Set row = ##class(Contrast.Data.AuditEvent).%New()
	Set row.workspaceId = ws, row.generation = generation, row.id = "au-"_generation_"-1", row.seq = 1, row.type = "settings_changed"
	Set row.at = ..Stamp(t), row.planningDate = $ZDateH("2026-12-11", 3), row.workspaceRevision = 0, row.actor = "system"
	Set row.detail = "{}", row.correlationId = ..#CID
	$$$ThrowOnError(row.%Save())
}

/// A plan's own row, <var>planId</var> of plan revision <var>revision</var>, copied from the base workspace's first
/// plan.
ClassMethod Plan(ws As %String, generation As %Integer, planId As %String, revision As %Integer)
{
	Set id = ..Column("SELECT TOP 1 %ID FROM Contrast_Data.PlanRun WHERE workspaceId = 'base' ORDER BY %ID")
	Set row = ##class(Contrast.Data.PlanRun).%OpenId(id).%ConstructClone(1)
	Set row.workspaceId = ws, row.generation = generation, row.id = planId, row.planRevision = revision, row.correlationId = ..#CID
	$$$ThrowOnError(row.%Save())
}

/// <var>n</var> lines of plan <var>planId</var>, copied from the base workspace's first lines.
ClassMethod Lines(ws As %String, generation As %Integer, planId As %String, n As %Integer)
{
	Set rs = ##class(%SQL.Statement).%ExecDirect(, "SELECT TOP "_(n \ 1)_" ID FROM Contrast_Data.PlanLine WHERE workspaceId = 'base' ORDER BY ID")
	Set k = 0
	While rs.%Next() {
		Set row = ##class(Contrast.Data.PlanLine).%OpenId(rs.%GetData(1)).%ConstructClone(1)
		Set row.workspaceId = ws, row.generation = generation, row.planId = planId, row.position = $Increment(k)
		$$$ThrowOnError(row.%Save())
	}
}

/// A preview in <var>state</var> expiring at <var>expires</var>, used by release <var>usedBy</var> when given.
ClassMethod Preview(ws As %String, generation As %Integer, id As %String, state As %String, expires As %Integer, usedBy As %String = "")
{
	Set row = ##class(Contrast.Data.Preview).%New()
	Set row.workspaceId = ws, row.generation = generation, row.id = id, row.state = state, row.orderIds = "SO-1"
	Do row.excluded.Write("[]"), row.picks.Write("[]")
	Set row.releaseDigest = "digest-hkp", row.rulesHash = "test", row.planId = "pl-"_generation_"-1", row.workspaceRevision = 0
	Set row.orderCount = 1, row.basketCount = 1, row.unitCount = 1, row.lotCount = 1
	Set row.createdAt = ..Stamp(expires - 900), row.expiresAt = ..Stamp(expires)
	If usedBy '= "" Set row.usedByReleaseId = usedBy
	$$$ThrowOnError(row.%Save())
}

/// A release made from preview <var>previewId</var>.
ClassMethod ReleaseRow(ws As %String, generation As %Integer, id As %String, previewId As %String, t As %Integer)
{
	Set row = ##class(Contrast.Data.Release).%New()
	Set row.workspaceId = ws, row.generation = generation, row.id = id, row.state = "released", row.previewId = previewId
	Set row.orderIds = "SO-1", row.orderCount = 1, row.basketCount = 1, row.unitCount = 1, row.lotCount = 1
	Set row.releaseDigest = "digest-hkp", row.rulesHash = "test", row.planningDate = $ZDateH("2026-12-11", 3)
	Set row.planIdBefore = "pl-"_generation_"-1", row.planIdAfter = "pl-"_generation_"-2", row.approvedBy = "local"
	Set row.idempotencyKey = id, row.approvedAt = ..Stamp(t), row.correlationId = ..#CID
	$$$ThrowOnError(row.%Save())
}

/// A stored answer of <var>generation</var> made at <var>t</var>, under <var>key</var> (by default one named after the
/// generation).
ClassMethod Key(ws As %String, generation As %Integer, t As %Integer, key As %String = "")
{
	Set row = ##class(Contrast.Data.RequestKey).%New()
	Set row.workspaceId = ws, row.generation = generation, row.requestGeneration = generation, row.key = $Select(key = "": "k-hkp-"_generation, 1: key)
	Set row.requestHash = "hash", row.method = "POST", row.path = "/plan/refresh", row.httpStatus = 200, row.truncated = 0
	Set row.createdAt = ..Stamp(t)
	Do row.responseBody.Write("{}")
	$$$ThrowOnError(row.%Save())
}

/// A weather reading of <var>source</var> at <var>observedAt</var>, of the tests' own location.
ClassMethod Reading(source As %String, observedAt As %String)
{
	Set row = ##class(Contrast.Data.WeatherObservation).%New()
	Set row.source = source, row.observedAt = observedAt, row.locationId = "t-hkp", row.relativeHumidityPct = 50, row.fetchedAt = observedAt
	$$$ThrowOnError(row.%Save())
}

/// The tables that hold a workspace's rows, as the catalogue lists them: every table of <code>Contrast_Data</code> with
/// a <code>workspaceId</code> column, as a comma list.
ClassMethod Tables() As %String
{
	Set out = ""
	Set rs = ##class(%SQL.Statement).%ExecDirect(, "SELECT c.TABLE_NAME FROM INFORMATION_SCHEMA.COLUMNS c JOIN INFORMATION_SCHEMA.TABLES t ON t.TABLE_SCHEMA = c.TABLE_SCHEMA AND t.TABLE_NAME = c.TABLE_NAME WHERE c.TABLE_SCHEMA = 'Contrast_Data' AND c.COLUMN_NAME = 'workspaceId' AND t.TABLE_TYPE = 'BASE TABLE'")
	If rs.%SQLCODE < 0 Throw ##class(%Exception.SQL).CreateFromSQLCODE(rs.%SQLCODE, rs.%Message)
	While rs.%Next() { Set out = out_$Select(out = "": "", 1: ",")_rs.%GetData(1) }
	Quit out
}

/// The comma list <var>list</var> in order, without repeats.
ClassMethod Sorted(list As %String) As %String
{
	Kill seen
	For i = 1:1:$Length(list, ",") { Set item = $Piece(list, ",", i) If item '= "" Set seen(item) = "" }
	Set out = "", item = ""
	For { Set item = $Order(seen(item)) Quit:item=""  Set out = out_$Select(out = "": "", 1: ",")_item }
	Quit out
}

/// How many rows workspace <var>ws</var> holds in the tables that hold a workspace's rows.
ClassMethod Rows(ws As %String) As %Integer
{
	Set n = 0, tables = ..Tables()
	For i = 1:1:$Length(tables, ",") { Set n = n + ..Column("SELECT COUNT(*) FROM Contrast_Data."_$Piece(tables, ",", i)_" WHERE workspaceId = ?", ws) }
	Quit n
}

/// How many rows of generation <var>generation</var> workspace <var>ws</var> holds in those tables.
ClassMethod GenerationRows(ws As %String, generation As %Integer) As %Integer
{
	Set n = 0, tables = ..Tables()
	For i = 1:1:$Length(tables, ",") { Set n = n + ..Column("SELECT COUNT(*) FROM Contrast_Data."_$Piece(tables, ",", i)_" WHERE workspaceId = ? AND generation = ?", ws, generation) }
	Quit n
}

/// The locks of workspaces (<code>^Contrast.Lock(ws)</code>) this process holds, as a space-separated list ("" when
/// none): after a pass, the pass's own process holds none.
ClassMethod HeldHere() As %String
{
	Set found = "", name = ""
	For {
		Set name = $Order(^$LOCK(name))
		If name = "" Quit
		If name '[ "Contrast.Lock(" Continue
		If (","_$Get(^$LOCK(name, "OWNER"))_",") [ (","_$Job_",") Set found = found_$Select(found = "": "", 1: " ")_name
	}
	Quit found
}

/// Every node of a global of ours, outside our tables' own globals, with <var>ws</var> among its subscripts, as a
/// comma list of the globals that hold one ("" when none does).
ClassMethod Nodes(ws As %String) As %String
{
	Set found = "", name = "^Contrast"
	For {
		Set name = $Order(^$GLOBAL(name))
		If (name = "") || ($Extract(name, 1, 10) '= "^Contrast.") Quit
		If $Extract(name, 1, 15) = "^Contrast.Data." Continue
		Set node = name
		For {
			Set node = $Query(@node)
			If node = "" Quit
			Set hit = 0
			For k = 1:1:$QLength(node) { If $QSubscript(node, k) = ws Set hit = 1 Quit }
			If hit Set found = found_$Select(found = "": "", 1: ",")_name Quit
		}
	}
	Quit found
}

/// The footprint once the instance has settled: the same twice two seconds apart, waiting at most a minute for it.
ClassMethod Settled() As %String
{
	Set now = ..Footprint()
	For i = 1:1:30 {
		Hang 2
		Set last = now, now = ..Footprint()
		If now = last Quit
	}
	Quit now
}

/// The footprint of a pass: the rows of each table of ours, the state of each workspace and visitor, and the nodes of
/// each global a pass may change.
ClassMethod Footprint() As %String
{
	Set out = ""
	For i = 1:1:$Length(..#TABLES, ",") {
		Set table = $Piece(..#TABLES, ",", i)
		Set out = out_table_"="_..Column("SELECT COUNT(*) FROM Contrast_Data."_table)_";"
	}
	Set rs = ##class(%SQL.Statement).%ExecDirect(, "SELECT id, state, generation FROM Contrast_Data.Workspace ORDER BY id")
	While rs.%Next() { Set out = out_rs.%GetData(1)_":"_rs.%GetData(2)_":"_rs.%GetData(3)_";" }
	Set rs = ##class(%SQL.Statement).%ExecDirect(, "SELECT visitorId, state FROM Contrast_Data.Visitor ORDER BY visitorId")
	While rs.%Next() { Set out = out_rs.%GetData(1)_":"_rs.%GetData(2)_";" }
	For i = 1:1:$Length(..#GLOBALS, ",") {
		Set name = $Piece(..#GLOBALS, ",", i), node = name, n = 0
		For { Set node = $Query(@node) Quit:node=""  Set n = n + 1 }
		Set out = out_name_"="_n_";"
	}
	Quit out
}

/// The ids of workspace <var>ws</var>'s rows in <var>table</var>, of generation <var>generation</var> when given,
/// <code>Operation</code> by their <code>id</code> and <code>RequestKey</code> by their <code>key</code>, in order,
/// space-separated.
ClassMethod Ids(ws As %String, table As %String, generation As %Integer = "") As %String
{
	Set column = $Select(table = "RequestKey": "key", 1: "id"), out = ""
	Set sql = "SELECT "_column_" FROM Contrast_Data."_table_" WHERE workspaceId = ?"_$Select(generation = "": "", 1: " AND generation = "_(+generation))_" ORDER BY "_column
	Set rs = ##class(%SQL.Statement).%ExecDirect(, sql, ws)
	If rs.%SQLCODE < 0 Throw ##class(%Exception.SQL).CreateFromSQLCODE(rs.%SQLCODE, rs.%Message)
	While rs.%Next() { Set out = out_$Select(out = "": "", 1: " ")_rs.%GetData(1) }
	Quit out
}

ClassMethod State(ws As %String) As %String
{
	Quit ..Column("SELECT state FROM Contrast_Data.Workspace WHERE id = ?", ws)
}

ClassMethod VisitorState(visitorId As %String) As %String
{
	Quit ..Column("SELECT state FROM Contrast_Data.Visitor WHERE visitorId = ?", visitorId)
}

ClassMethod HandoffColumn(ws As %String, id As %String, column As %String) As %String
{
	Quit ..Column("SELECT "_column_" FROM Contrast_Data.Handoff WHERE workspaceId = ? AND id = ?", ws, id)
}

/// The first column of the first row of <var>sql</var> with its arguments, or "" when there is no row.
ClassMethod Column(sql As %String, args...) As %String
{
	Set rs = ##class(%SQL.Statement).%ExecDirect(, sql, args...)
	If rs.%SQLCODE < 0 Throw ##class(%Exception.SQL).CreateFromSQLCODE(rs.%SQLCODE, rs.%Message)
	Quit $Select(rs.%Next(): rs.%GetData(1), 1: "")
}

/// Runs <var>sql</var> with its arguments, throwing on an error.
ClassMethod Run(sql As %String, args...)
{
	Set rs = ##class(%SQL.Statement).%ExecDirect(, sql, args...)
	If rs.%SQLCODE < 0 Throw ##class(%Exception.SQL).CreateFromSQLCODE(rs.%SQLCODE, rs.%Message)
}

/// The id of the newest line of the event log, so a test counts only the lines written after it.
ClassMethod LastLogId() As %Integer
{
	Set rs = ##class(%SQL.Statement).%ExecDirect(, "SELECT MAX(ID) AS id FROM Ens_Util.Log")
	Quit $Select(rs.%Next(): +rs.id, 1: 0)
}

/// How many of our event log lines after <var>mark</var> carry <var>event</var> and hold <var>text</var>.
ClassMethod LogLines(mark As %Integer, event As %String, text As %String) As %Integer
{
	Set rs = ##class(%SQL.Statement).%ExecDirect(, "SELECT COUNT(*) AS n FROM Ens_Util.Log WHERE ID > ? AND Text [ ? AND Text [ ?", mark, """event"":""" _ event _ """", text)
	Quit $Select(rs.%Next(): +rs.n, 1: -1)
}

}
