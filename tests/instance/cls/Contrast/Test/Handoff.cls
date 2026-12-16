/// Instance tests of a release whose packing task cannot be handed to the product's worklist at once: a hand-off that
/// fails until the operator sends it again, and a production restarted between the approval and the hand-off.
/// <p>Each test changes the base workspace (it releases the orders due now), so each runs on a fresh first start of its
/// own with <code>CONTRAST_TEST_MODE=1</code>. The hand-off worker's item is held for the whole test, so every row is
/// handled by the worker's test hook alone, pass by pass, and the test sets a row's next attempt back before each pass
/// instead of waiting for its back-off. Requests go through the gateway as the page sends them, with the helpers of
/// <class>Contrast.Test.Release</class> and <class>Contrast.Test.Packing</class>.</p>
Class Contrast.Test.Handoff Extends %UnitTest.TestCase
{

/// The workspace the tests release in.
Parameter WS = "base";

/// The production item of the packing role's workflow operation.
Parameter ROLE = "ContrastPacking";

/// The production item of the hand-off worker.
Parameter WORKER = "Contrast.BS.HandoffWorker";

/// The attempts a hand-off is given before it is failed, when the setting is at its default.
Parameter ATTEMPTS = 8;

/// The waits after attempts 1 to 7, in seconds: 2 doubled after each failed attempt.
Parameter WAITS = "2 4 8 16 32 64 128";

/// A next attempt no pass reaches, for a row a test parks.
Parameter PARKED = "2999-12-31 00:00:00";

/// The longest the tests wait for the readiness answer to show a change, in seconds.
Parameter READYWAIT = 30;

/// Whether this test disabled the hand-off worker's item.
Property Held As %Boolean [ InitialExpression = 0 ];

/// AC-29, the first case: with the packing role's operation disabled and the worker held, the orders due now are
/// approved. The release is <code>released</code> at once with its packing task <code>pending</code>, and a new preview
/// of the orders due now offers nothing to release. The mirror of the release's reservations is delivered first, the
/// create hand-off parked meanwhile, so each pass after it claims the create hand-off once. That row is then tried by
/// passes of the worker's hook,
/// its next attempt set back before each, until it is <code>failed</code> after eight attempts, having waited 2, 4, 8,
/// 16, 32, 64 and 128 seconds after attempts 1 to 7, with one <code>handoff_failed</code> audited and no task made.
/// Every read of the release then shows its packing task as <code>failed</code> (the stored task still
/// <code>pending</code>), and the readiness check <code>handoffs</code> fails and reports one failed hand-off. Once the
/// operation is enabled again, <method>Contrast.Operator.RetryHandoff</method> queues the row again with no attempt
/// counted, the task reads <code>pending</code>, and the passes that follow deliver the row with one attempt counted:
/// the first sends the packing process its request and answers "not yet", the next records the task it opened. The
/// packing task is <code>open</code>, exactly one workflow task of the packing role names <code>base/</code> and the
/// packing task, and no hand-off is failed any more.
Method TestFailedThenRecovered()
{
	Quit:'..InTestMode()
	Quit:'..Fresh("TestFailedThenRecovered")
	Set disabled = 0
	Try {
		Quit:'$$$AssertTrue(..Held, "the hand-off worker's item is held")
		Quit:'$$$AssertTrue(##class(Contrast.Test.Loop).HeldStopped(##class(Contrast.Test.Loop).#WORKERSTOP), "no job of the hand-off worker is left running")
		Set disabled = $$$AssertStatusOK(##class(Ens.Director).EnableConfigItem(..#ROLE, 0, 1), "the packing role's operation is disabled")
		Quit:'disabled
		Quit:'..ApproveDueNow(.releaseId, .taskId, .approval)
		Do $$$AssertEquals(approval.release.state_" "_approval.release.packingTask.state, "released pending", "the release is released at once, its packing task pending")
		Do ..AssertNothingToRelease()
		Set row = ##class(Contrast.Test.Packing).CreateRow(taskId)
		Quit:'$$$AssertTrue(row '= "", "the approval queued the packing task's create hand-off")
		Set id = ##class(Contrast.Test.Packing).Row("id", row), subject = ##class(Contrast.Test.Packing).Task("subject", taskId)

		// The release's other hand-offs, the mirror of its reservations, are delivered first while the create row is
		// parked, so each pass below claims the create row once: a pass that runs longer than the row's first back-off
		// would claim it a second time.
		Do ##class(Contrast.Test.Packing).Exec("UPDATE Contrast_Data.Handoff SET nextAttemptAt = ? WHERE ID = ? AND state = 'queued'", ..#PARKED, row)
		Set passes = ..DeliverMirrors()
		Quit:'$$$AssertEquals(..Mirrors(), 0, "the mirror of the release's reservations is delivered first ("_passes_" passes)")
		Do $$$AssertEquals(##class(Contrast.Test.Packing).Row("state", row)_" "_##class(Contrast.Test.Packing).Row("attempts", row), "queued 0", "the parked create hand-off was not tried")

		// Attempts 1 to 7 fail and the row waits; attempt 8 fails it.
		Set waits = ""
		For k = 1:1:..#ATTEMPTS {
			Do ..DueNow(row)
			Do ##class(Contrast.BS.HandoffWorker).TestRun()
			Set state = ##class(Contrast.Test.Packing).Row("state", row), attempts = ##class(Contrast.Test.Packing).Row("attempts", row)
			If k < ..#ATTEMPTS {
				Quit:'$$$AssertEquals(state_" "_attempts, "queued "_k, "attempt "_k_" failed and the row waits ("_##class(Contrast.Test.Packing).Row("lastError", row)_")")
				Set wait = ..Gap(##class(Contrast.Test.Packing).Row("claimedAt", row), ##class(Contrast.Test.Packing).Row("nextAttemptAt", row))
				// The failure may be recorded in the second after the claim.
				Set waits = waits_$Select(waits = "": "", 1: " ")_$Select(wait - (2 ** k) = 1: 2 ** k, 1: wait)
			}
		}
		Do $$$AssertEquals(waits, ..#WAITS, "the waits after attempts 1 to 7")
		Quit:'$$$AssertEquals(##class(Contrast.Test.Packing).Row("state", row)_" "_##class(Contrast.Test.Packing).Row("attempts", row), "failed "_..#ATTEMPTS, "the create hand-off is failed after "_..#ATTEMPTS_" attempts")
		Do $$$AssertTrue(##class(Contrast.Test.Packing).Row("lastError", row) [ (..#ROLE_" is disabled"), "its last error names the disabled operation ("_##class(Contrast.Test.Packing).Row("lastError", row)_")")
		Do $$$AssertEquals(..Audits("handoff_failed", id), 1, "one handoff_failed is audited for "_id)
		Do $$$AssertEquals(##class(Contrast.Test.Packing).Task("state", taskId), "pending", "the packing task still reads pending")
		Do $$$AssertEquals(##class(Contrast.Test.Packing).Tasks(subject), 0, "no workflow task has its subject")
		// The stored task is still pending; every read of the release shows it as failed, so the page can offer to send it again.
		Do $$$AssertEquals(..ReleaseState(releaseId), "released failed", "the release still reads released, its packing task read as failed")
		Do $$$AssertNotTrue(##class(Contrast.Health).ReadyHandoffs(.detail, .figures), "the check handoffs fails ("_detail_")")
		Do $$$AssertEquals(figures.failed, 1, "and counts one failed hand-off")
		Do $$$AssertEquals(..ReadyCheck("handoffs", "fail", .served), "fail 1", "the readiness answer reports the check handoffs failing with 1 failed ("_served_")")

		// The operation comes back and the operator sends the row again.
		Set disabled = '$$$AssertStatusOK(##class(Ens.Director).EnableConfigItem(..#ROLE, 1, 1), "the packing role's operation is enabled again")
		Quit:disabled
		Quit:'$$$AssertStatusOK(##class(Contrast.Operator).RetryHandoff(..#WS, id), "RetryHandoff queues "_id_" again")
		Do $$$AssertEquals(##class(Contrast.Test.Packing).Row("state", row)_" "_##class(Contrast.Test.Packing).Row("attempts", row), "queued 0", "the row is queued with no attempt counted")
		Do $$$AssertEquals(..ReleaseState(releaseId), "released pending", "queued again, the packing task reads pending")
		Do ..DueNow(row)
		Set passes = ..DeliverRow(row)
		Do $$$AssertEquals(##class(Contrast.Test.Packing).Row("state", row)_" "_##class(Contrast.Test.Packing).Row("attempts", row), "delivered 1", "the passes after the retry deliver it with one attempt counted ("_passes_" passes)")
		Do $$$AssertTrue(##class(Contrast.Test.Packing).TaskUntil(taskId, "open"), "the packing task reads open")
		Do $$$AssertEquals(..PackingTasks(taskId), 1, "exactly one workflow task of "_..#ROLE_" names "_..#WS_"/"_taskId)
		Do $$$AssertEquals(##class(Contrast.Test.Packing).Tasks(subject), 1, "and one has its subject")
		Do $$$AssertEquals(..ReleaseState(releaseId), "released open", "the release reads released, its packing task open")
		Kill detail, figures
		Do ##class(Contrast.Health).ReadyHandoffs(.detail, .figures)
		Do $$$AssertEquals(figures.failed, 0, "the check handoffs counts no failed hand-off any more ("_detail_")")
	} Catch ex {
		Do $$$AssertFailure("TestFailedThenRecovered raised "_ex.DisplayString())
	}
	If disabled Do ##class(Ens.Director).EnableConfigItem(..#ROLE, 1, 1)
}

/// AC-29, the second case: with the worker held, the orders due now are approved and the production is restarted, as a
/// crash after the approval's commit would leave it, before any hand-off is tried. The release and its queued create
/// hand-off are still there. Its first attempt then delivers <code>packing_task_create</code> (the pass that sends the
/// request answers "not yet", the next records the task) and the packing task is <code>open</code> with one workflow
/// task; one more pass creates nothing: one task, one request to the packing process, and no other packing hand-off
/// delivered.
Method TestCrashAfterCommit()
{
	Quit:'..InTestMode()
	Quit:'..Fresh("TestCrashAfterCommit")
	Try {
		Quit:'$$$AssertTrue(..Held, "the hand-off worker's item is held")
		Quit:'$$$AssertTrue(##class(Contrast.Test.Loop).HeldStopped(##class(Contrast.Test.Loop).#WORKERSTOP), "no job of the hand-off worker is left running")
		Quit:'..ApproveDueNow(.releaseId, .taskId, .approval)
		Set row = ##class(Contrast.Test.Packing).CreateRow(taskId)
		Quit:'$$$AssertTrue(row '= "", "the approval queued the packing task's create hand-off")
		Do $$$AssertEquals(##class(Contrast.Test.Packing).Row("state", row)_" "_##class(Contrast.Test.Packing).Row("attempts", row), "queued 0", "the create hand-off is queued, never tried")
		Set subject = ##class(Contrast.Test.Packing).Task("subject", taskId)

		Quit:'$$$AssertStatusOK(##class(Ens.Director).RestartProduction(120, 1), "the production is restarted")
		Do $$$AssertTrue(##class(Ens.Director).IsProductionRunning(), "the production runs again")
		Do $$$AssertNotEquals(##class(Contrast.Stage.ProductLoop).ItemState(..#WORKER), "running", "the worker's item is still held after the restart")
		Do $$$AssertEquals(##class(Contrast.Stage.ProductLoop).ItemState(..#ROLE), "running", "the packing role's operation runs")
		Do ##class(Contrast.Test.Release).Ready("data,python,plan", ..#READYWAIT)
		Do $$$AssertEquals(..ReleaseState(releaseId), "released pending", "after the restart the release reads released, its packing task pending")
		Do $$$AssertEquals(##class(Contrast.Test.Packing).Row("state", row), "queued", "its create hand-off is still queued")

		Do ..DueNow(row)
		Set passes = ..DeliverRow(row)
		Do $$$AssertEquals(##class(Contrast.Test.Packing).Row("state", row)_" "_##class(Contrast.Test.Packing).Row("attempts", row), "delivered 1", "the first attempt delivers packing_task_create ("_passes_" passes)")
		Do $$$AssertTrue(##class(Contrast.Test.Packing).TaskUntil(taskId, "open"), "the packing task reads open")
		Do $$$AssertEquals(..PackingTasks(taskId), 1, "one workflow task of "_..#ROLE_" names "_..#WS_"/"_taskId)
		Set delivered = ..Delivered(taskId)

		Do ..DueNow(row)
		Do ##class(Contrast.BS.HandoffWorker).TestRun()
		Do $$$AssertEquals(..PackingTasks(taskId), 1, "after the second pass still one workflow task names "_..#WS_"/"_taskId)
		Do $$$AssertEquals(##class(Contrast.Test.Packing).Tasks(subject), 1, "and one has its subject")
		Do $$$AssertEquals(##class(Contrast.Test.Packing).Requests(taskId), 1, "the packing process was asked once")
		Do $$$AssertEquals(..Delivered(taskId), delivered, "the second pass delivered no other packing hand-off")
		Do $$$AssertEquals(..ReleaseState(releaseId), "released open", "the release reads released, its packing task open")
	} Catch ex {
		Do $$$AssertFailure("TestCrashAfterCommit raised "_ex.DisplayString())
	}
}

/// Previews the orders due now and approves the preview with a new key, through the gateway. 1 when the approval
/// answers 201, with the release's id, its packing task's id and the answer.
Method ApproveDueNow(Output releaseId As %String, Output taskId As %String, Output approval As %DynamicObject) As %Boolean
{
	Set (releaseId, taskId, approval) = ""
	Do ##class(Contrast.Test.Release).Ready("data,python,plan", ..#READYWAIT)
	Set status = ##class(Contrast.Test.Release).Http("POST", "/releases/preview", {"selection": "due_now"}, "", , .preview)
	Quit:'$$$AssertEquals(status, 200, "the preview of the orders due now answers 200 ("_##class(Contrast.Test.Release).Text(preview)_")") 0
	Set status = ##class(Contrast.Test.Release).Http("POST", "/releases", {"previewToken": (preview.previewToken)}, ##class(Contrast.Test.Release).NewKey(), , .approval)
	Quit:'$$$AssertEquals(status, 201, "its approval answers 201 ("_##class(Contrast.Test.Release).Text(approval)_")") 0
	Set releaseId = approval.release.releaseId, taskId = approval.release.packingTask.packingTaskId
	Do $$$LogMessage("released "_releaseId_" with packing task "_taskId_": "_approval.release.totals.orders_" orders")
	Quit $$$AssertTrue((releaseId '= "") && (taskId '= ""), "the approval names its release and packing task")
}

/// Asserts that the orders just released are offered for release no more: a new preview of the orders due now finds
/// none ready, <code>409 invalid_state</code> with <code>details.state</code> <code>nothing_ready</code>.
Method AssertNothingToRelease()
{
	Set status = ##class(Contrast.Test.Release).Http("POST", "/releases/preview", {"selection": "due_now"}, "", , .answer)
	Set got = status_" "_##class(Contrast.Test.Release).Code(answer)_" "_$Select($IsObject(answer) && $IsObject(answer.details): answer.details.state, 1: "")
	Do $$$AssertEquals(got, "409 invalid_state nothing_ready", "no release is offered for those orders: a new preview of the orders due now finds none ready")
}

/// The release's state and its packing task's state, as <code>GET /releases/{releaseId}</code> answers them.
ClassMethod ReleaseState(releaseId As %String) As %String
{
	Set status = ##class(Contrast.Test.Release).Http("GET", "/releases/"_releaseId, "", "", , .answer)
	If (status '= 200) || '$IsObject(answer) Quit status_" "_##class(Contrast.Test.Release).Text(answer)
	Quit answer.release.state_" "_answer.release.packingTask.state
}

/// Passes of the worker's hook, about a second apart, until hand-off row <var>row</var> is no longer queued or
/// running, at most <parameter>READYWAIT</parameter> passes, and returns how many ran. The create hand-off's first pass
/// after it is queued sends the packing process its request and answers "not yet", which counts no attempt; a later
/// pass finds the task the process opened and records it.
ClassMethod DeliverRow(row As %String) As %Integer
{
	For passes = 1:1:..#READYWAIT {
		Do ##class(Contrast.BS.HandoffWorker).TestRun()
		Set state = ##class(Contrast.Test.Packing).Row("state", row)
		Quit:(state'="queued")&&(state'="running")
		Hang 1
	}
	Quit passes
}

/// Passes of the worker's hook, about a second apart, until no <code>reservation_mirror</code> hand-off of the
/// workspace is queued or running, at most <parameter>READYWAIT</parameter> passes; returns how many ran.
ClassMethod DeliverMirrors() As %Integer
{
	For passes = 1:1:..#READYWAIT {
		Do ##class(Contrast.BS.HandoffWorker).TestRun()
		Quit:..Mirrors()=0
		Hang 1
	}
	Quit passes
}

/// How many <code>reservation_mirror</code> hand-offs of the workspace are queued or running.
ClassMethod Mirrors() As %Integer
{
	Quit +##class(Contrast.Test.Release).Value("SELECT COUNT(*) FROM Contrast_Data.Handoff WHERE workspaceId = ? AND kind = 'reservation_mirror' AND state IN ('queued', 'running')", ..#WS)
}

/// Sets the next attempt of hand-off row <var>row</var> to now, while it is queued, so the next pass claims it.
ClassMethod DueNow(row As %String)
{
	Do ##class(Contrast.Test.Packing).Exec("UPDATE Contrast_Data.Handoff SET nextAttemptAt = ? WHERE ID = ? AND state = 'queued'", $ZDateTime($ZTimeStamp, 3, 1, 0), row)
}

/// The whole seconds from one UTC timestamp to another.
ClassMethod Gap(from As %String, to As %String) As %Integer
{
	Set a = $ZDateTimeH($Extract(from, 1, 19), 3), b = $ZDateTimeH($Extract(to, 1, 19), 3)
	Quit (($Piece(b, ",") - $Piece(a, ",")) * 86400) + ($Piece(b, ",", 2) - $Piece(a, ",", 2))
}

/// How many audit rows of <var>type</var> the base workspace holds for object <var>objectId</var>.
ClassMethod Audits(type As %String, objectId As %String) As %Integer
{
	Quit +##class(Contrast.Test.Release).Value("SELECT COUNT(*) FROM Contrast_Data.AuditEvent WHERE workspaceId = ? AND type = ? AND objectId = ?", ..#WS, type, objectId)
}

/// How many workflow tasks of the packing role, in any state, have a subject that contains the workspace and packing
/// task <var>taskId</var> (<code>base/pk-1-1</code>), ended by the end of the subject or by a character that is not a
/// digit, so <code>pk-1-1</code> does not count <code>pk-1-10</code>.
ClassMethod PackingTasks(taskId As %String) As %Integer
{
	Set name = ..#WS_"/"_taskId, n = 0
	Set rs = ##class(%SQL.Statement).%ExecDirect(, "SELECT %Subject AS subject FROM EnsLib_Workflow.TaskResponse WHERE %RoleName = ? AND %Subject [ ?", ..#ROLE, name)
	While rs.%Next() {
		Set after = $Extract(rs.subject, $Find(rs.subject, name))
		If (after = "") || (after '? 1N) Set n = n + 1
	}
	Quit n
}

/// How many hand-offs of packing task <var>taskId</var> are delivered.
ClassMethod Delivered(taskId As %String) As %Integer
{
	Quit +##class(Contrast.Test.Release).Value("SELECT COUNT(*) FROM Contrast_Data.Handoff WHERE workspaceId = ? AND objectId = ? AND state = 'delivered'", ..#WS, taskId)
}

/// The state of readiness check <var>id</var> in the answer <code>GET /health/ready</code> serves, with its count of
/// failed hand-offs: read again, a second apart, until the check reads <var>want</var> or for at most
/// <parameter>READYWAIT</parameter> seconds, since the answer is kept for a few seconds. <var>served</var> is the
/// check's detail as last read.
ClassMethod ReadyCheck(id As %String, want As %String, Output served As %String) As %String
{
	Set got = "", served = ""
	For try = 0:1:..#READYWAIT {
		Set status = ##class(Contrast.Test.Release).Http("GET", "/health/ready", "", "", , .answer)
		If $IsObject(answer) && (answer.%GetTypeOf("checks") = "array") {
			Set iter = answer.checks.%GetIterator()
			While iter.%GetNext(, .check) {
				Continue:'$IsObject(check)||(check.id'=id)
				Set served = check.detail
				Set got = check.state_" "_$Select($IsObject(check.figures): check.figures.failed, 1: "")
			}
		}
		Quit:$Piece(got, " ")=want
		Hang 1
	}
	Quit got
}

/// 1 when test mode is on, as these tests need; otherwise a failure says so.
Method InTestMode() As %Boolean
{
	Quit $$$AssertEquals(##class(Contrast.Setup).Setting("CONTRAST_TEST_MODE"), "1", "these tests run with CONTRAST_TEST_MODE 1")
}

/// 1 when no release has been made in the base workspace yet, as on a fresh first start; otherwise a failure says that
/// <var>what</var> needs a fresh first start of its own, since the orders due now it releases are already released.
Method Fresh(what As %String) As %Boolean
{
	Set made = +##class(Contrast.Test.Release).Value("SELECT COUNT(*) FROM Contrast_Data.Release WHERE workspaceId = ?", ..#WS)
	Quit $$$AssertEquals(made, 0, what_" needs a fresh first start of its own: the base workspace holds "_made_" release(s) already")
}

/// Before each test, the hand-off worker held.
Method OnBeforeOneTest(testname As %String) As %Status
{
	Set ..Held = ##class(Contrast.Test.Release).HoldWorker()
	Quit $$$OK
}

/// After each test, the packing role's operation enabled and the worker let go.
Method OnAfterOneTest(testname As %String) As %Status
{
	Try {
		Do ##class(Ens.Director).EnableConfigItem(..#ROLE, 1, 1)
	} Catch {
	}
	Do ##class(Contrast.Test.Release).ReleaseWorker(..Held)
	Set ..Held = 0
	Quit $$$OK
}

}
