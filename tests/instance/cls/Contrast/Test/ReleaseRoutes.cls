/// <p><b>In short.</b> Proves cancelling a release, starting its packing, the basket lines of its manifest's orders and
/// the calls the packing process makes into <class>Contrast.Release</class>. <code>scripts/checks/run.sh</code> runs
/// each test method on the fixture its row of the id table names. It never lets the installed worker touch the hand-off
/// rows a route writes: the worker is held for each test.</p>
/// Instance tests of cancelling a release, of starting its packing, of the basket lines of its manifest's orders, and of
/// the calls the packing process makes into <class>Contrast.Release</class>.
/// <p>They run with <code>CONTRAST_TEST_MODE</code> 1 on an instance of their own in its first state, which they change:
/// each releases orders of its own in the base workspace, picked from the plan in force, and leaves the instance in a
/// state the next one can start from, so they may run in any order. The hand-off worker is held for each test, so the
/// hand-off rows a route writes stay as it wrote them; the callbacks are called here as the packing process calls them.
/// The helpers that send requests through the gateway and read rows are those of <class>Contrast.Test.Release</class>.</p>
Class Contrast.Test.ReleaseRoutes Extends %UnitTest.TestCase
{

/// The workspace the tests work on: the base workspace, which the scenario friday names.
Parameter WS = "base";

/// The release id no release has.
Parameter NOSUCH = "rel-1-999";

/// The release a test writes in generation 0 to stand for a release of the workspace before a reset.
Parameter OLDRELEASE = "rel-0-1";

/// The settings a test changes, put back after it.
Parameter SETTINGS = "CONTRAST_PACKING_ROUTE,CONTRAST_LOCK_WAIT_SECONDS,CONTRAST_HANDOFF_MAX_ATTEMPTS";

/// The workflow operation, and role, of packing tasks.
Parameter ROLE = "ContrastPacking";

/// Whether this test disabled the hand-off worker.
Property Held As %Boolean [ InitialExpression = 0 ];

/// The settings as they were before the test.
Property Saved As %List;

/// Each refusal of the cancel route, in its checks' order: no key, no such release, a release of an earlier
/// generation, a release already cancelled (and the same cancel again, which replays the first answer), a release whose
/// packing has started, and a workspace that is busy. None changes the release.
Method TestCancelRefusals()
{
	If '..InTestMode() Quit
	Set status = ..Http("POST", "/releases/"_..#NOSUCH_"/cancel", "", "", , .answer)
	Do $$$AssertEquals(status_" "_..Code(answer), "400 idempotency_key_required", "a cancel without a key is refused: "_..Text(answer))

	Set status = ..Http("POST", "/releases/"_..#NOSUCH_"/cancel", "", ..NewKey(), , .answer)
	Do $$$AssertEquals(status_" "_..Code(answer), "404 not_found", "a release that does not exist: "_..Text(answer))
	Do $$$AssertEquals(answer.message, "There is no release by that name in this workspace.", "its sentence")

	If '..Approve(1, .releaseId, .taskId) Quit
	Do ..OldRelease(releaseId)
	Set status = ..Http("POST", "/releases/"_..#OLDRELEASE_"/cancel", "", ..NewKey(), , .answer)
	Do $$$AssertEquals(status_" "_..Code(answer), "409 generation_ended", "a release of an earlier generation: "_..Text(answer))
	Do $$$AssertEquals($Select($IsObject(answer): answer.details.currentGeneration, 1: ""), ..Ws("generation"), "it names the current generation")
	Do ..Exec("DELETE FROM Contrast_Data.Release WHERE workspaceId = ? AND id = ?", ..#WS, ..#OLDRELEASE)

	Set key = ..NewKey()
	Set status = ..Http("POST", "/releases/"_releaseId_"/cancel", {"reason": "Wrong orders chosen"}, key, , .first, , .firstText)
	Do $$$AssertEquals(status, 200, "the first cancel is answered: "_..Text(first))
	Set status = ..Http("POST", "/releases/"_releaseId_"/cancel", {"reason": "Wrong orders chosen"}, key, , .answer, .headers, .text)
	Do $$$AssertEquals(status, 200, "the same cancel again gets the first answer")
	Do $$$AssertEquals($Get(headers("IDEMPOTENCY-REPLAYED")), "true", "marked as replayed")
	Do $$$AssertEquals(text, firstText, "byte for byte")
	Set status = ..Http("POST", "/releases/"_releaseId_"/cancel", {"reason": "Another reason"}, key, , .answer)
	Do $$$AssertEquals(status_" "_..Code(answer), "409 idempotency_conflict", "the same key with another body: "_..Text(answer))
	Set audits = ..Audits("release_cancelled", releaseId)
	Set status = ..Http("POST", "/releases/"_releaseId_"/cancel", "", ..NewKey(), , .answer)
	Do $$$AssertEquals(status_" "_..Code(answer), "409 invalid_state", "a second cancel with a new key: "_..Text(answer))
	Do $$$AssertEquals($Select($IsObject(answer): answer.details.state, 1: ""), "cancelled", "it names the state")
	Do $$$AssertEquals(answer.message, "This release is already cancelled.", "its sentence")
	Do $$$AssertEquals(..Audits("release_cancelled", releaseId), audits, "and records nothing")

	If '..Approve(1, .releaseId, .taskId) Quit
	Do $$$AssertEquals(..Created(taskId), "go", "the packing task is created")
	Do $$$AssertEquals(##class(Contrast.Release).PackingStarted(..#WS, ..Ws("generation"), taskId, ""), "go", "and its packing starts")
	Set status = ..Http("POST", "/releases/"_releaseId_"/cancel", "", ..NewKey(), , .answer)
	Do $$$AssertEquals(status_" "_..Code(answer), "409 cancel_refused", "a release whose packing has started: "_..Text(answer))
	Do $$$AssertTrue($IsObject(answer) && (answer.message [ "can no longer be cancelled"), "its sentence says why")
	Do $$$AssertEquals(..Column("state", releaseId), "released", "the release stands")

	If '..Approve(1, .releaseId, .taskId) Quit
	Do ..PutSetting("CONTRAST_LOCK_WAIT_SECONDS", 1)
	If '..HoldLock(5) Quit
	Set status = ..Http("POST", "/releases/"_releaseId_"/cancel", "", ..NewKey(), , .answer)
	Do $$$AssertEquals(status_" "_..Code(answer), "503 workspace_busy", "a cancel while the workspace is busy: "_..Text(answer))
	Do ..AwaitLock()
	Do $$$AssertEquals(..Column("state", releaseId), "released", "the release stands")
	Set status = ..Http("POST", "/releases/"_releaseId_"/cancel", "", ..NewKey(), , .answer)
	Do $$$AssertEquals(status, 200, "and is cancelled once the workspace is free: "_..Text(answer))
}

/// The cancel body, first fault first: <code>reason</code> not a string, longer than 500 characters, another key, a
/// body that is not an object; none changes the release. Then a reason of exactly 500 characters, and a cancel with no
/// body, each with the rows one cancel writes: the release, its reservations, its orders free again, its packing task,
/// the approval's operation, the hand-offs, the revision, the audit events and the next plan. Last, a release holding a
/// lot that is not a supplied lot: no mirror hand-off for that lot.
Method TestCancelBodyChecks()
{
	If '..InTestMode() Quit
	If '..Approve(1, .releaseId, .taskId) Quit
	Set path = "/releases/"_releaseId_"/cancel"
	Set long = {"reason": ($Translate($Justify("", 501), " ", "x"))}.%ToJSON()
	For case = $ListBuild("{""reason"": 5}", "reason", "malformed"), $ListBuild(long, "reason", "out_of_range"),
		$ListBuild("{""reason"": ""fine"", ""note"": ""x""}", "body", "unknown"), $ListBuild("{""note"": ""x""}", "body", "unknown"), $ListBuild("[]", "body", "malformed") {
		Set status = ..Http("POST", path, $List(case, 1), ..NewKey(), , .answer)
		Set got = status_" "_..Code(answer)_" "_$Select($IsObject(answer) && $IsObject(answer.details): answer.details.field_" "_answer.details.reason, 1: "")
		Do $$$AssertEquals(got, "400 bad_request "_$List(case, 2)_" "_$List(case, 3), "the body is refused: "_..Text(answer))
	}
	Do $$$AssertEquals(..Column("state", releaseId), "released", "no refused body changes the release")

	Set reason = $Translate($Justify("", 500), " ", "r")
	Do ..CancelAndCheck(releaseId, taskId, {"reason": (reason)}, reason)
	If '..Approve(1, .releaseId, .taskId) Quit
	Do ..CancelAndCheck(releaseId, taskId, "", "")

	// A lot that is not one of the product's supplied lots (a lot received here) gets no mirror hand-off on a cancel.
	If '..Approve(1, .releaseId, .taskId) Quit
	Set task = ##class(Contrast.Data.PackingTask).KeyIdxOpen(..#WS, taskId)
	Set manifest = ##class(%DynamicObject).%FromJSON(task.manifest), received = ""
	Set orders = manifest.orders.%GetIterator()
	While orders.%GetNext(, .order) {
		Set picks = order.picks.%GetIterator()
		While picks.%GetNext(, .pick) {
			If received = "" Set received = pick.lotId
			If pick.lotId = received {
				Set pick.lotKind = "receipt"
			} ElseIf pick.lotKind = "supplied" {
				Set kept(pick.lotId) = ""
			}
		}
	}
	If '$$$AssertTrue(received '= "", "the release picks from a lot") Quit
	Do task.manifest.Clear()
	Do task.manifest.Write(manifest.%ToJSON())
	Do $$$AssertStatusOK(task.%Save(), "one of its lots is marked as received here")
	Set status = ..Http("POST", "/releases/"_releaseId_"/cancel", "", ..NewKey(), , .answer)
	If '$$$AssertEquals(status, 200, "the release is cancelled: "_..Text(answer)) Quit
	Set cid = ..Value("SELECT correlationId FROM Contrast_Data.AuditEvent WHERE workspaceId = ? AND type = 'release_cancelled' AND objectId = ?", ..#WS, releaseId)
	Set mine = ..Value("SELECT COUNT(*) FROM Contrast_Data.Handoff WHERE workspaceId = ? AND kind = 'reservation_mirror' AND correlationId = ? AND objectId = ?", ..#WS, cid, received)
	Set all = ..Value("SELECT COUNT(*) FROM Contrast_Data.Handoff WHERE workspaceId = ? AND kind = 'reservation_mirror' AND correlationId = ?", ..#WS, cid)
	Set mirrorOn = (##class(Contrast.Setup).Setting("CONTRAST_RESERVATION_MIRROR") '= "0") && ($Get(^Contrast.Config("reservationMirrorOff")) '= "1")
	Do $$$AssertEquals(mine, 0, "no mirror hand-off for the received lot")
	Do $$$AssertEquals(all, $Select(mirrorOn: ..Count(.kept), 1: 0), "and one for each supplied lot it still held")
}

/// The number of subscripts at the top of <var>items</var>.
ClassMethod Count(ByRef items) As %Integer
{
	Set n = 0, key = ""
	For {
		Set key = $Order(items(key))
		Quit:key=""
		Set n = n + 1
	}
	Quit n
}

/// Each refusal of the start of packing: no key, a body with a key, no such release, a generation the page names that
/// is not the workspace's, a release of an earlier generation, a workspace that is busy, a packing task still
/// <code>pending</code>, already <code>started</code>, or <code>cancelled</code>. None writes a hand-off. Then the
/// table route: the start is recorded at once and answered <code>200</code> with the release. Last, the production
/// stopped: <code>503 production_stopped</code>, also when the page names another generation; the production is
/// started again before the test ends.
Method TestStartRefusals()
{
	If '..InTestMode() Quit
	If '..Approve(1, .releaseId, .taskId) Quit
	Set path = "/releases/"_releaseId_"/packing/start"
	Set status = ..Http("POST", path, "", "", , .answer)
	Do $$$AssertEquals(status_" "_..Code(answer), "400 idempotency_key_required", "a start without a key: "_..Text(answer))
	Set status = ..Http("POST", path, {"now": true}, ..NewKey(), , .answer)
	Do $$$AssertEquals(status_" "_..Code(answer)_" "_$Select($IsObject(answer) && $IsObject(answer.details): answer.details.field_" "_answer.details.reason, 1: ""), "400 bad_request body unknown", "a body with a key: "_..Text(answer))
	Set status = ..Http("POST", "/releases/"_..#NOSUCH_"/packing/start", "", ..NewKey(), , .answer)
	Do $$$AssertEquals(status_" "_..Code(answer), "404 not_found", "no such release: "_..Text(answer))
	Set extra("X-Contrast-Generation") = ..Ws("generation") + 1
	Set status = ..Http("POST", path, "", ..NewKey(), .extra, .answer)
	Do $$$AssertEquals(status_" "_..Code(answer), "409 generation_ended", "a generation that is not the workspace's: "_..Text(answer))
	Do ..OldRelease(releaseId)
	Set status = ..Http("POST", "/releases/"_..#OLDRELEASE_"/packing/start", "", ..NewKey(), , .answer)
	Do $$$AssertEquals(status_" "_..Code(answer), "409 generation_ended", "a release of an earlier generation: "_..Text(answer))
	Do ..Exec("DELETE FROM Contrast_Data.Release WHERE workspaceId = ? AND id = ?", ..#WS, ..#OLDRELEASE)
	Do ..PutSetting("CONTRAST_LOCK_WAIT_SECONDS", 1)
	If '..HoldLock(5) Quit
	Set status = ..Http("POST", path, "", ..NewKey(), , .answer)
	Do $$$AssertEquals(status_" "_..Code(answer), "503 workspace_busy", "a start while the workspace is busy: "_..Text(answer))
	Do ..AwaitLock()

	Set status = ..Http("POST", path, "", ..NewKey(), , .answer)
	Do $$$AssertEquals(status_" "_..Code(answer)_" "_..State(answer), "409 invalid_state pending", "a packing task still pending: "_..Text(answer))
	Do $$$AssertTrue($IsObject(answer) && (answer.message [ "not in the packing worklist yet"), "its sentence says to wait")
	Do $$$AssertEquals(..Created(taskId), "go", "the packing task is created")
	Do $$$AssertEquals(##class(Contrast.Release).PackingStarted(..#WS, ..Ws("generation"), taskId, ""), "go", "and its packing starts")
	Set status = ..Http("POST", path, "", ..NewKey(), , .answer)
	Do $$$AssertEquals(status_" "_..Code(answer)_" "_..State(answer), "409 invalid_state started", "a packing already started: "_..Text(answer))
	Do $$$AssertEquals(..StartRows(taskId), 0, "no start hand-off was written")

	If '..Approve(1, .releaseId, .taskId) Quit
	Set status = ..Http("POST", "/releases/"_releaseId_"/cancel", "", ..NewKey(), , .answer)
	Do $$$AssertEquals(status, 200, "a release is cancelled: "_..Text(answer))
	Set status = ..Http("POST", "/releases/"_releaseId_"/packing/start", "", ..NewKey(), , .answer)
	Do $$$AssertEquals(status_" "_..Code(answer)_" "_..State(answer), "409 invalid_state cancelled", "a cancelled release: "_..Text(answer))
	Do $$$AssertEquals(..StartRows(taskId), 0, "no start hand-off was written")

	// The table route: no product workflow, so the packing task is open at the approval and the start is recorded here.
	Do ..PutSetting("CONTRAST_PACKING_ROUTE", "table")
	If '..Approve(1, .releaseId, .taskId) Quit
	Do $$$AssertEquals(..Task("state", taskId), "open", "on the table route the packing task is open at once")
	Set revision = ..Ws("revision"), started = ..Audits("packing_started", taskId)
	Set status = ..Http("POST", "/releases/"_releaseId_"/packing/start", "", ..NewKey(), , .answer)
	Do $$$AssertEquals(status, 200, "the table route answers 200: "_..Text(answer))
	Do $$$AssertEquals($Select($IsObject(answer) && $IsObject(answer.release): answer.release.packingTask.state, 1: ""), "started", "with the release, its packing started")
	Do $$$AssertEquals(..Task("state", taskId), "started", "the packing task is started")
	Do $$$AssertEquals(..Audits("packing_started", taskId), started + 1, "one packing_started audit event")
	Do $$$AssertEquals(..AuditDetail("packing_started", taskId).route, "table", "its detail names the table route")
	Do $$$AssertEquals(..Value("SELECT actor FROM Contrast_Data.AuditEvent WHERE workspaceId = ? AND type = 'packing_started' AND objectId = ?", ..#WS, taskId), "local", "the person on the page started it")
	Do $$$AssertEquals(..Ws("revision"), revision, "the workspace's revision is unchanged")
	Do $$$AssertEquals(..StartRows(taskId), 0, "no hand-off on the table route")

	// The production stopped: the start is refused before anything else is read, and the production runs again after.
	If '..Approve(1, .releaseId, .taskId) Quit
	Set path = "/releases/"_releaseId_"/packing/start"
	Do ##class(Ens.Director).GetProductionStatus(.production, .running)
	If '$$$AssertEquals(running, 1, "the production runs before it is stopped") Quit
	Do $$$AssertStatusOK(##class(Ens.Director).StopProduction(60), "the production stops")
	Do $$$AssertTrue(..AwaitRunning(0, 20), "the readiness answer shows it stopped")
	Set status = ..Http("POST", path, "", ..NewKey(), , .answer)
	Set stopped = status_" "_..Code(answer)
	Kill extra
	Set extra("X-Contrast-Generation") = ..Ws("generation") + 1
	Set status = ..Http("POST", path, "", ..NewKey(), .extra, .answer)
	Set stoppedOther = status_" "_..Code(answer)
	Do $$$AssertStatusOK(##class(Ens.Director).StartProduction(production), "the production starts again")
	Do $$$AssertTrue(..AwaitRunning(1, 60), "and the readiness answer shows it running")
	Do $$$AssertEquals(stopped, "503 production_stopped", "a start while the production is stopped")
	Do $$$AssertEquals(stoppedOther, "503 production_stopped", "also when the page names another generation")
	Do $$$AssertEquals(..StartRows(taskId), 0, "no start hand-off was written")
}

/// Two starts of one open packing task with different keys write one hand-off and answer the same operation; the same
/// key again replays the first answer. Then the packing process records the start, and the operation succeeds. A start
/// hand-off that failed at the product fails its own operation only, and the packing task stays open.
Method TestStartTwiceGivesOneRow()
{
	If '..InTestMode() Quit
	If '..Approve(1, .releaseId, .taskId) Quit
	Do $$$AssertEquals(..Created(taskId), "go", "the packing task is created")
	Set path = "/releases/"_releaseId_"/packing/start", revision = ..Ws("revision"), key = ..NewKey()
	Set status = ..Http("POST", path, "", key, , .first, .headers, .firstText)
	Do $$$AssertEquals(status, 202, "the start is accepted: "_..Text(first))
	If '$IsObject(first) || '$IsObject(first.operation) Quit
	Set operationId = first.operation.operationId
	Do $$$AssertEquals($Get(headers("LOCATION")), "/contrast/api/v1/operations/"_operationId, "Location names its operation")
	Do $$$AssertEquals(first.operation.kind_" "_first.operation.state_" "_first.operation.subject.type_" "_first.operation.subject.id, "handoff pending packing_task "_taskId, "a pending hand-off operation of the packing task")
	Do $$$AssertEquals(first.operation.step, "queued", "its hand-off is queued")
	Set status = ..Http("POST", path, "", ..NewKey(), , .second)
	Do $$$AssertEquals(status, 202, "a second start with a new key is accepted too: "_..Text(second))
	Do $$$AssertEquals($Select($IsObject(second) && $IsObject(second.operation): second.operation.operationId, 1: ""), operationId, "with the first start's operation")
	Do $$$AssertEquals(..StartRows(taskId), 1, "one start hand-off")
	Set row = ..Value("SELECT payload FROM Contrast_Data.Handoff WHERE workspaceId = ? AND kind = 'packing_task_start' AND objectId = ?", ..#WS, taskId)
	Do $$$AssertEquals(##class(%DynamicObject).%FromJSON(row).operationId, operationId, "the hand-off names the operation")
	Set status = ..Http("POST", path, "", key, , .answer, .headers, .text)
	Do $$$AssertEquals(status_" "_$Get(headers("IDEMPOTENCY-REPLAYED")), "202 true", "the first key again replays")
	Do $$$AssertEquals(text, firstText, "byte for byte")
	Do $$$AssertEquals($Get(headers("LOCATION")), "/contrast/api/v1/operations/"_operationId, "with the first Location")
	Do $$$AssertEquals(..Ws("revision"), revision, "the workspace's revision is unchanged")

	Do $$$AssertEquals(##class(Contrast.Release).PackingStarted(..#WS, ..Ws("generation"), taskId, ""), "go", "the packing process records the start")
	Do $$$AssertEquals(..Operation("state", operationId), "succeeded", "the start's operation succeeded")
	Do $$$AssertEquals(##class(%DynamicObject).%FromJSON(..Operation("result", operationId)).state, "started", "its result says started")
	Do $$$AssertEquals(..AuditDetail("packing_started", taskId).route, "workflow", "the audit event names the workflow route")

	// A start hand-off that failed at the product: the start's operation fails, the packing task stays open, and the
	// waiting operation of another packing task is left alone.
	If '..Approve(1, .otherRelease, .otherTask) Quit
	Set otherApproval = ..Value("SELECT id FROM Contrast_Data.Operation WHERE workspaceId = ? AND objectType = 'packing_task' AND objectId = ?", ..#WS, otherTask)
	If '..Approve(1, .releaseId, .taskId) Quit
	Do $$$AssertEquals(..Created(taskId), "go", "a second packing task is created")
	Set status = ..Http("POST", "/releases/"_releaseId_"/packing/start", "", ..NewKey(), , .answer)
	If '$$$AssertEquals(status, 202, "its start is accepted: "_..Text(answer)) Quit
	Set operationId = answer.operation.operationId
	Set handoff = ##class(Contrast.Data.Handoff).KeyIdxOpen(..#WS, ..Value("SELECT id FROM Contrast_Data.Handoff WHERE workspaceId = ? AND kind = 'packing_task_start' AND objectId = ?", ..#WS, taskId))
	If '$$$AssertTrue($IsObject(handoff), "the start wrote its hand-off") Quit
	TStart
	Set sc = ##class(Contrast.Release).PackingHandoffFailed(handoff)
	TCommit
	Do $$$AssertStatusOK(sc, "a failed start hand-off is recorded")
	Do $$$AssertEquals(..Operation("state", operationId)_" "_..Operation("errorCode", operationId), "failed product_call_failed", "the start's operation failed")
	Do $$$AssertEquals(..Operation("result", operationId), "", "with no result")
	Do $$$AssertEquals(..Task("state", taskId)_" "_..Task("startedAt", taskId), "open ", "the packing task stays open")
	Do $$$AssertEquals(..Operation("state", otherApproval), "pending", "the other packing task's waiting operation is untouched")
	Set status = ..Http("POST", "/releases/"_releaseId_"/cancel", "", ..NewKey(), , .answer)
	Do $$$AssertEquals(status, 200, "the release can still be cancelled: "_..Text(answer))
	Set status = ..Http("POST", "/releases/"_otherRelease_"/cancel", "", ..NewKey(), , .answer)
	Do $$$AssertEquals(status, 200, "and so can the other: "_..Text(answer))
}

/// The callbacks answer <code>go</code> and record each step once: the first call of the process, the task created,
/// the start; a second call of each finds the state set and writes nothing. A start that comes before the task was
/// recorded records both. A failed create hand-off fails the approval's operation and leaves the packing task
/// pending, and the release can still be cancelled. The lock not granted: <code>retry</code>.
Method TestCallbacksRepeat()
{
	If '..InTestMode() Quit
	Set generation = ..Ws("generation")
	If '..Approve(1, .releaseId, .taskId) Quit
	Set approval = ..Value("SELECT id FROM Contrast_Data.Operation WHERE workspaceId = ? AND objectType = 'packing_task' AND objectId = ?", ..#WS, taskId)
	Set audits = ..AllAudits()
	For call = 1, 2 {
		Do $$$AssertEquals(##class(Contrast.Release).BeginPacking(..#WS, generation, taskId, .subject, .manifest), "go", "the process may send the task, call "_call)
	}
	Do $$$AssertEquals(subject, "Contrast packing base/"_taskId, "with the packing task's subject")
	Do $$$AssertTrue($IsObject(..Json(manifest)) && (..Json(manifest).orders.%Size() = 1), "and its stored manifest")
	Do $$$AssertEquals(..AllAudits(), audits, "the first call writes nothing")

	Do $$$AssertEquals(..Created(taskId), "go", "the task is recorded")
	Set openedAt = ..Task("openedAt", taskId)
	Do $$$AssertEquals(..Task("state", taskId), "open", "the packing task is open")
	Do $$$AssertTrue(openedAt '= "", "with the time it opened")
	Do $$$AssertEquals(..Operation("state", approval), "succeeded", "the approval's operation succeeded")
	Do $$$AssertEquals(##class(%DynamicObject).%FromJSON(..Operation("result", approval)).state, "open", "its result says open")
	Hang 1.1
	Do $$$AssertEquals(..Created(taskId), "go", "the task recorded again")
	Do $$$AssertEquals(..Task("openedAt", taskId), openedAt, "a second call writes nothing")

	Do $$$AssertEquals(##class(Contrast.Release).PackingStarted(..#WS, generation, taskId, "17"), "go", "the start is recorded")
	Set startedAt = ..Task("startedAt", taskId), started = ..Audits("packing_started", taskId)
	Do $$$AssertEquals(..Task("state", taskId)_" "_..Task("workflowTaskId", taskId), "started 17", "the packing task is started, with the task's id")
	Do $$$AssertEquals(started, 1, "one packing_started audit event")
	Do $$$AssertEquals(..Value("SELECT actor FROM Contrast_Data.AuditEvent WHERE workspaceId = ? AND type = 'packing_started' AND objectId = ?", ..#WS, taskId), "product", "the product's workflow started it")
	Hang 1.1
	Do $$$AssertEquals(##class(Contrast.Release).PackingStarted(..#WS, generation, taskId, "17"), "go", "the start recorded again")
	Do $$$AssertEquals(..Task("startedAt", taskId)_" "_..Audits("packing_started", taskId), startedAt_" 1", "a second call writes nothing")

	// A start that arrives while the packing task is still pending records the task and the start together.
	If '..Approve(1, .releaseId, .taskId) Quit
	Set approval = ..Value("SELECT id FROM Contrast_Data.Operation WHERE workspaceId = ? AND objectType = 'packing_task' AND objectId = ?", ..#WS, taskId)
	Do $$$AssertEquals(##class(Contrast.Release).PackingStarted(..#WS, generation, taskId, "18"), "go", "a start before the task was recorded")
	Do $$$AssertEquals(..Task("state", taskId)_" "_(..Task("openedAt", taskId) '= ""), "started 1", "the packing task is opened and started")
	Do $$$AssertEquals(..Operation("state", approval), "succeeded", "the approval's operation succeeded")

	// A create hand-off that failed: the page stops waiting, the packing task stays pending, the release can be cancelled.
	If '..Approve(1, .releaseId, .taskId) Quit
	Set approval = ..Value("SELECT id FROM Contrast_Data.Operation WHERE workspaceId = ? AND objectType = 'packing_task' AND objectId = ?", ..#WS, taskId)
	Set handoff = ##class(Contrast.Data.Handoff).KeyIdxOpen(..#WS, ..Value("SELECT id FROM Contrast_Data.Handoff WHERE workspaceId = ? AND kind = 'packing_task_create' AND objectId = ?", ..#WS, taskId))
	Set other = ##class(Contrast.Data.Handoff).KeyIdxOpen(..#WS, ..Value("SELECT id FROM Contrast_Data.Handoff WHERE workspaceId = ? AND kind = 'reservation_mirror'", ..#WS))
	If $IsObject(other) Do $$$AssertStatusOK(##class(Contrast.Release).PackingHandoffFailed(other), "another kind of row is let through")
	Do $$$AssertEquals(..Operation("state", approval), "pending", "and changes nothing")
	If '$$$AssertTrue($IsObject(handoff), "the approval wrote its create hand-off") Quit
	TStart
	Set sc = ##class(Contrast.Release).PackingHandoffFailed(handoff)
	TCommit
	Do $$$AssertStatusOK(sc, "a failed create hand-off is recorded")
	Do $$$AssertEquals(..Operation("state", approval)_" "_..Operation("errorCode", approval), "failed product_call_failed", "the approval's operation failed")
	Do $$$AssertEquals(..Task("state", taskId), "pending", "the packing task stays pending")
	Set status = ..Http("POST", "/releases/"_releaseId_"/cancel", "", ..NewKey(), , .answer)
	Do $$$AssertEquals(status, 200, "the release can still be cancelled: "_..Text(answer))

	// The lock held elsewhere: the process is told to call again.
	If '..Approve(1, .releaseId, .taskId) Quit
	Do ..PutSetting("CONTRAST_LOCK_WAIT_SECONDS", 1)
	If '..HoldLock(5) Quit
	Do $$$AssertEquals(..Created(taskId), "retry", "the lock not granted")
	Do ..AwaitLock()
	Do $$$AssertEquals(..Task("state", taskId), "pending", "nothing was written")
	Do $$$AssertEquals(..Created(taskId), "go", "and the next call records the task")
}

/// Calls that come too late answer <code>stop</code>, change nothing, and each writes one
/// <code>late_work_refused</code> audit event in the current generation with the call and the reason: every callback on
/// a cancelled release (a start that came after the cancel keeps the packing task cancelled), a call of another
/// generation, and a packing task that does not exist. A workspace that does not exist gives <code>stop</code> and no
/// audit event. The first call is refused when a task with the packing task's subject is already in the worklist, and
/// when the packing task is no longer <code>pending</code>.
Method TestLateCallbacksRefused()
{
	If '..InTestMode() Quit
	Set generation = ..Ws("generation")
	If '..Approve(1, .releaseId, .taskId) Quit
	Set status = ..Http("POST", "/releases/"_releaseId_"/cancel", "", ..NewKey(), , .answer)
	If '$$$AssertEquals(status, 200, "the release is cancelled: "_..Text(answer)) Quit
	Set cases = $ListBuild($ListBuild("begin_packing", "cancelled"), $ListBuild("packing_task_created", "cancelled"), $ListBuild("packing_started", "cancelled_before_start"))
	For i = 1:1:$ListLength(cases) {
		Set kind = $List($List(cases, i), 1), reason = $List($List(cases, i), 2), before = ..Audits("late_work_refused", taskId)
		Set answer = $Case(kind, "begin_packing": ##class(Contrast.Release).BeginPacking(..#WS, generation, taskId, .subject, .manifest),
			"packing_task_created": ..Created(taskId), : ##class(Contrast.Release).PackingStarted(..#WS, generation, taskId, "19"))
		Do $$$AssertEquals(answer, "stop", kind_" on a cancelled release")
		Do $$$AssertEquals(..Audits("late_work_refused", taskId), before + 1, "one late_work_refused audit event")
		Set detail = ..AuditDetail("late_work_refused", taskId)
		Do $$$AssertEquals(detail.kind_" "_detail.reason_" "_detail.generation, kind_" "_reason_" "_generation, "it names the call and the reason")
	}
	Do $$$AssertEquals(subject_manifest, "", "the process is given nothing to send")
	Do $$$AssertEquals(..Task("state", taskId)_" "_..Task("startedAt", taskId)_" "_..Task("workflowTaskId", taskId), "cancelled  ", "the packing task stays cancelled")
	Do $$$AssertTrue(detail.at ? 4N1"-"2N1"-"2N1"T"2N1":"2N1":"2N1"Z", "the late start keeps the moment it arrived")

	If '..Approve(1, .releaseId, .taskId) Quit
	Do $$$AssertEquals(##class(Contrast.Release).PackingTaskCreated(..#WS, generation + 1, taskId), "stop", "a call of another generation")
	Set detail = ..AuditDetail("late_work_refused", taskId)
	Do $$$AssertEquals(detail.reason_" "_detail.generation, "generation_ended "_(generation + 1), "is refused as an ended generation")
	Do $$$AssertEquals(..Value("SELECT generation FROM Contrast_Data.AuditEvent WHERE workspaceId = ? AND type = 'late_work_refused' AND objectId = ? ORDER BY seq DESC", ..#WS, taskId), generation, "in the current generation")
	Do $$$AssertEquals(..Task("state", taskId), "pending", "and changes nothing")
	Do $$$AssertEquals(##class(Contrast.Release).PackingStarted(..#WS, generation, "pk-1-999", ""), "stop", "a packing task that does not exist")
	Do $$$AssertEquals(..AuditDetail("late_work_refused", "pk-1-999").reason, "unknown", "is refused as unknown")
	Set all = ..AllAudits("contrast-no-such-workspace")
	Do $$$AssertEquals(##class(Contrast.Release).PackingTaskCreated("contrast-no-such-workspace", 1, taskId), "stop", "a workspace that does not exist")
	Do $$$AssertEquals(..AllAudits("contrast-no-such-workspace"), all, "writes no audit event")

	// A task with the packing task's subject already in the product's worklist: the process must not send another.
	Set role = ##class(EnsLib.Workflow.RoleDefinition).%New(), role.Name = "Contrast test role "_$Job
	Set request = ##class(EnsLib.Workflow.TaskRequest).%New(), request.%Subject = ..Task("subject", taskId)
	Set worklist = ##class(EnsLib.Workflow.TaskResponse).%New()
	Set worklist.%Subject = request.%Subject, worklist.%TaskStatus.IsComplete = 0
	Set worklist.%TaskStatus.Request = request, worklist.%TaskStatus.Role = role
	If $$$AssertStatusOK(worklist.%Save(), "a task with that subject is put in the worklist") {
		Set answer = ##class(Contrast.Release).BeginPacking(..#WS, generation, taskId, .subject, .manifest)
		Set detail = ..AuditDetail("late_work_refused", taskId)
		Do ##class(EnsLib.Workflow.TaskResponse).%DeleteId(worklist.%Id())
		Do ##class(EnsLib.Workflow.TaskRequest).%DeleteId(request.%Id())
		Do ##class(EnsLib.Workflow.RoleDefinition).%DeleteId(role.%Id())
		Do $$$AssertEquals(answer, "stop", "the first call finds the task already sent")
		Do $$$AssertEquals(detail.kind_" "_detail.reason, "begin_packing task_exists", "and is refused as task_exists")
		Do $$$AssertEquals(subject_manifest, "", "the process is given nothing to send")
		Do $$$AssertEquals(..Task("state", taskId), "pending", "and nothing changes")
	}
	// A packing task no longer pending: a retried first call must not send the task again.
	Do $$$AssertEquals(..Created(taskId), "go", "the packing task is created")
	Set before = ..Audits("late_work_refused", taskId)
	Do $$$AssertEquals(##class(Contrast.Release).BeginPacking(..#WS, generation, taskId, .subject, .manifest), "stop", "a first call once the task is open")
	Do $$$AssertEquals(..Audits("late_work_refused", taskId), before + 1, "one late_work_refused audit event")
	Do $$$AssertEquals(..AuditDetail("late_work_refused", taskId).reason, "not_pending", "refused as not_pending")
	Do $$$AssertEquals(subject_manifest, "", "the process is given nothing to send")
	Do $$$AssertEquals(..Task("state", taskId), "open", "and the packing task stays open")
	Set status = ..Http("POST", "/releases/"_releaseId_"/cancel", "", ..NewKey(), , .answer)
	Do $$$AssertEquals(status, 200, "the release is cancelled after: "_..Text(answer))
}

/// <code>packingStartedAt</code> is on every release the routes answer: null on the approval, on the release and on the
/// list while packing has not started, and on a cancelled release; the instant of the start once it has started.
Method TestPackingStartedAtOnEveryRelease()
{
	If '..InTestMode() Quit
	If '..Approve(1, .releaseId, .taskId, .approval) Quit
	Do $$$AssertEquals(approval.release.%GetTypeOf("packingStartedAt"), "null", "the approval's release has it, null")
	Do $$$AssertEquals(..ReadStartedAt(releaseId, .listed), "null", "the release read alone has it, null")
	Do $$$AssertEquals(listed, "null", "and so does its line in the list")
	Set status = ..Http("GET", "/releases", "", "", , .list)
	Set missing = 0
	If $IsObject(list) {
		Set iter = list.items.%GetIterator()
		While iter.%GetNext(, .item) { If 'item.%IsDefined("packingStartedAt") Set missing = missing + 1 }
	}
	Do $$$AssertEquals(status_" "_missing, "200 0", "every line of the list has it")

	Do $$$AssertEquals(..Created(taskId), "go", "the packing task is created")
	Do $$$AssertEquals(##class(Contrast.Release).PackingStarted(..#WS, ..Ws("generation"), taskId, ""), "go", "and its packing starts")
	Set expected = $Translate($Extract(..Task("startedAt", taskId), 1, 19), " ", "T")_"Z"
	Do $$$AssertEquals(..ReadStartedAt(releaseId, .listed), expected, "the release has the instant packing started")
	Do $$$AssertEquals(listed, expected, "and so does its line in the list")

	If '..Approve(1, .releaseId, .taskId) Quit
	Set status = ..Http("POST", "/releases/"_releaseId_"/cancel", "", ..NewKey(), , .answer)
	Do $$$AssertEquals(status_" "_$Select($IsObject(answer): answer.release.%GetTypeOf("packingStartedAt"), 1: ""), "200 null", "the cancel's release has it, null")
}

/// An approval sent again with its key gets its stored answer before readiness is asked. While the production is
/// stopped, which the approval does not need, and while check <code>data</code> fails, which it does: the stored
/// <code>201</code> again, marked replayed, with its <code>Location</code> and the first body, and nothing created. A new
/// key while check <code>data</code> fails gets <code>503 not_ready</code>, which is not stored: the same request with
/// that key approves once the check passes. The check is made to fail by a carrier added inside a transaction rolled back
/// here.
Method TestApprovalReplayFirst()
{
	If '..InTestMode() Quit
	If '..Preview(1, .body) Quit
	Set key = ..NewKey()
	Set status = ..Http("POST", "/releases", body, key, , .answer, .headers, .text)
	If '$$$AssertEquals(status, 201, "the approval: "_..Text(answer)) Quit
	Set location = $Get(headers("LOCATION"))
	Do $$$AssertEquals(location, "/contrast/api/v1/releases/"_answer.release.releaseId, "its Location")
	Set releases = ..Releases(), audits = ..RequestAudits()

	Do ##class(Ens.Director).GetProductionStatus(.production, .running)
	If '$$$AssertEquals(running, 1, "the production runs before it is stopped") Quit
	Do $$$AssertStatusOK(##class(Ens.Director).StopProduction(60), "the production stops")
	Do $$$AssertTrue(..AwaitRunning(0, 20), "the readiness answer shows it stopped")
	Set status = ..Http("POST", "/releases", body, key, , .again, .headers, .replayed)
	Set stopped = status_" "_$Get(headers("IDEMPOTENCY-REPLAYED"))_" "_$Get(headers("LOCATION"))
	Do $$$AssertStatusOK(##class(Ens.Director).StartProduction(production), "the production starts again")
	Do $$$AssertTrue(..AwaitRunning(1, 60), "and the readiness answer shows it running")
	Do $$$AssertEquals(stopped, "201 true "_location, "while the production is stopped: the stored 201, replayed, with its Location")
	Do $$$AssertEquals(replayed, text, "and the first body")

	If '..Preview(1, .other) Quit
	Set otherKey = ..NewKey(), level = $TLevel
	Try {
		TStart
		Do ##class(Contrast.Test.Import).AddOne("Carrier")
		Set failing = ..AwaitCheck("data", "fail", 10)
		Set status = ..Http("POST", "/releases", body, key, , .again, .headers, .replayed)
		Set refused = ..AwaitCheck("data", "fail", 10)
		Set failed = status_" "_$Get(headers("IDEMPOTENCY-REPLAYED"))_" "_$Get(headers("LOCATION"))
		Set status = ..Http("POST", "/releases", other, otherKey, , .answer, .headers)
		Set refusal = status_" "_..Code(answer)_" "_$Select($IsObject(answer) && $IsObject(answer.details) && $IsObject(answer.details.failedChecks): answer.details.failedChecks.%ToJSON(), 1: "")
		TRollback 1
	} Catch ex {
		Do $$$AssertStatusOK(ex.AsStatus(), "check data was made to fail without an error")
	}
	While $TLevel > level { TRollback 1 }
	Do $$$AssertTrue(..AwaitCheck("data", "pass", 10), "check data passes again once the carrier is rolled back")
	If '$$$AssertTrue($Get(failing) && $Get(refused), "check data failed while both requests were sent") Quit
	Do $$$AssertEquals(failed, "201 true "_location, "while check data fails: the stored 201, replayed, with its Location")
	Do $$$AssertEquals(replayed, text, "and the first body")
	Do $$$AssertEquals(refusal, "503 not_ready [""data""]", "a new key while check data fails is refused")
	Do $$$AssertEquals(..Releases()_" "_..RequestAudits(), releases_" "_audits, "no release and no audit event were created")

	Set status = ..Http("POST", "/releases", other, otherKey, , .answer, .headers)
	Do $$$AssertEquals(status_" "_$Get(headers("IDEMPOTENCY-REPLAYED")), "201 ", "the refused key approves once the check passes: the refusal was not stored")
	Do $$$AssertEquals(..Releases(), releases + 1, "one release more")
}

/// A start of packing sent again with its key gets its stored answer before the production is asked: while the
/// production is stopped, the stored <code>202</code> again, marked replayed, with the first body and the first
/// <code>Location</code>, and no hand-off written. A new key while it is stopped gets <code>503 production_stopped</code>, which is not stored: the same key
/// once the production runs gets the start's operation.
Method TestStartReplayFirst()
{
	If '..InTestMode() Quit
	If '..Approve(1, .releaseId, .taskId) Quit
	Do $$$AssertEquals(..Created(taskId), "go", "the packing task is created")
	Set path = "/releases/"_releaseId_"/packing/start", key = ..NewKey()
	Set status = ..Http("POST", path, "", key, , .answer, .headers, .text)
	If '$$$AssertEquals(status, 202, "the start: "_..Text(answer)) Quit
	Set operationId = answer.operation.operationId, rows = ..StartRows(taskId), audits = ..RequestAudits()
	Do $$$AssertEquals(rows, 1, "one start hand-off")
	Do $$$AssertEquals($Get(headers("LOCATION")), "/contrast/api/v1/operations/"_operationId, "the start's Location names its operation")

	Do ##class(Ens.Director).GetProductionStatus(.production, .running)
	If '$$$AssertEquals(running, 1, "the production runs before it is stopped") Quit
	Do $$$AssertStatusOK(##class(Ens.Director).StopProduction(60), "the production stops")
	Do $$$AssertTrue(..AwaitRunning(0, 20), "the readiness answer shows it stopped")
	Set status = ..Http("POST", path, "", key, , .again, .headers, .replayed)
	Set stopped = status_" "_$Get(headers("IDEMPOTENCY-REPLAYED")), location = $Get(headers("LOCATION"))
	Set otherKey = ..NewKey()
	Set status = ..Http("POST", path, "", otherKey, , .answer)
	Set refusal = status_" "_..Code(answer)
	Do $$$AssertStatusOK(##class(Ens.Director).StartProduction(production), "the production starts again")
	Do $$$AssertTrue(..AwaitRunning(1, 60), "and the readiness answer shows it running")
	Do $$$AssertEquals(stopped, "202 true", "while the production is stopped: the stored 202, replayed")
	Do $$$AssertEquals(replayed, text, "and the first body")
	Do $$$AssertEquals(location, "/contrast/api/v1/operations/"_operationId, "and the first Location")
	Do $$$AssertEquals(refusal, "503 production_stopped", "a new key while the production is stopped is refused")
	Do $$$AssertEquals(..StartRows(taskId)_" "_..RequestAudits(), rows_" "_audits, "no hand-off and no audit event were written")

	Set status = ..Http("POST", path, "", otherKey, , .answer, .headers)
	Do $$$AssertEquals(status_" "_$Get(headers("IDEMPOTENCY-REPLAYED")), "202 ", "the refused key is answered once the production runs: the refusal was not stored")
	Do $$$AssertEquals($Select($IsObject(answer) && $IsObject(answer.operation): answer.operation.operationId, 1: ""), operationId, "with the start's operation")
	Do $$$AssertEquals(..StartRows(taskId), rows, "and still one start hand-off")
}

/// A packing task whose create hand-off failed for good reads <code>failed</code> on every read of its release, while
/// the stored packing task stays <code>pending</code>: with the packing role's operation disabled the approval's create
/// row fails at its last attempt, the approval's operation fails, <code>GET /releases/{releaseId}</code> and its line
/// in <code>GET /releases</code> say <code>failed</code>, and the start is refused with that state and a sentence that
/// says to send the task again. The release can still be cancelled.
Method TestFailedCreateReadsFailed()
{
	If '..InTestMode() Quit
	If '..FailedCreate(.releaseId, .taskId, .row, .approval) Quit
	Do $$$AssertEquals(..Task("state", taskId), "pending", "the stored packing task stays pending")
	Do $$$AssertEquals(..Operation("state", approval)_" "_..Operation("errorCode", approval), "failed product_call_failed", "the approval's operation failed")
	Do $$$AssertEquals(..ReadState(releaseId, .listed), "failed", "GET /releases/{releaseId} reads failed")
	Do $$$AssertEquals(listed, "failed", "and so does its line in GET /releases")
	Set status = ..Http("POST", "/releases/"_releaseId_"/packing/start", "", ..NewKey(), , .answer)
	Do $$$AssertEquals(status_" "_..Code(answer)_" "_..State(answer), "409 invalid_state failed", "the start is refused: "_..Text(answer))
	Do $$$AssertTrue($IsObject(answer) && (answer.message [ "send it again"), "with a sentence that says to send it again")
	Do $$$AssertEquals(..StartRows(taskId), 0, "no start hand-off was written")
	Do $$$AssertStatusOK(##class(Ens.Director).EnableConfigItem(..#ROLE, 1, 1), "the packing role's operation is enabled again")
	Set status = ..Http("POST", "/releases/"_releaseId_"/cancel", {}, ..NewKey(), , .answer)
	Do $$$AssertEquals(status, 200, "the release can still be cancelled: "_..Text(answer))
	Do $$$AssertEquals(..ReadState(releaseId), "cancelled", "and then reads cancelled")
}

/// A packing task that was not sent is sent again by its route, once: with the packing role's operation enabled again,
/// <code>POST /releases/{releaseId}/packing/send</code> answers <code>202</code> with a new operation and its
/// <code>Location</code>, queues the same create row again with its attempts and windows cleared, and the release reads
/// <code>pending</code>. The same key again replays that answer with the same <code>Location</code>; another key while
/// the row is queued is refused as <code>pending</code>. Passes then deliver the row: one request, one task of the
/// subject, the packing task <code>open</code>, the operation <code>succeeded</code>, and a later send is refused as
/// <code>open</code>. A row written an hour before is due from the send, keeping its <code>createdAt</code>. No release is approved again and the workspace's revision does not move.
Method TestSendAgain()
{
	If '..InTestMode() Quit
	If '..FailedCreate(.releaseId, .taskId, .row, .approval) Quit
	If '$$$AssertStatusOK(##class(Ens.Director).EnableConfigItem(..#ROLE, 1, 1), "the packing role's operation is enabled again") Quit
	Set path = "/releases/"_releaseId_"/packing/send", key = ..NewKey(), subject = ..Task("subject", taskId)
	Set revision = ..Ws("revision"), releases = ..Releases(), total = ..Ws("releasesTotal"), approvals = ..Audits("release_approved")
	// As for a release approved an hour ago: the row was written, and last due, then.
	Set hour = ##class(Contrast.Test.Packing).Ago(3600)
	Do ..Exec("UPDATE Contrast_Data.Handoff SET createdAt = ?, nextAttemptAt = ? WHERE ID = ?", hour, hour, row)
	Set before = ##class(Contrast.Test.Packing).Ago(1)
	Set status = ..Http("POST", path, "", key, , .answer, .headers, .text)
	If '$$$AssertEquals(status, 202, "the packing task is sent again: "_..Text(answer)) Quit
	Do $$$AssertEquals(..Row("createdAt", row), hour, "the row keeps when it was written")
	Do $$$AssertTrue(..Row("nextAttemptAt", row) ] before, "and is due from the send, so readiness ages it from then (due "_..Row("nextAttemptAt", row)_", sent after "_before_")")
	Set operationId = answer.operation.operationId
	Do $$$AssertNotEquals(operationId, approval, "with an operation of its own")
	Do $$$AssertEquals($Get(headers("LOCATION")), "/contrast/api/v1/operations/"_operationId, "and its Location")
	Do $$$AssertEquals(answer.operation.state_" "_answer.operation.step, "pending queued", "the operation waits on the create row, queued again: "_answer.operation.%ToJSON())
	Do $$$AssertEquals(answer.operation.subject.type_" "_answer.operation.subject.id, "packing_task "_taskId, "about the packing task")
	Do $$$AssertEquals(..Row("state", row)_" "_..Row("attempts", row)_" '"_..Row("firstAttemptAt", row)_"' '"_..Row("firstNotYetAt", row)_"'", "queued 0 '' ''", "the same create row is queued again with a new window")
	Do $$$AssertEquals(..Value("SELECT COUNT(*) FROM Contrast_Data.Handoff WHERE workspaceId = ? AND kind = 'packing_task_create' AND objectId = ?", ..#WS, taskId), 1, "and no second create row is written")
	Do $$$AssertEquals(..ReadState(releaseId, .listed), "pending", "the release reads pending again")
	Do $$$AssertEquals(listed, "pending", "and so does its line")

	Set status = ..Http("POST", path, "", key, , .again, .headers, .replayed)
	Do $$$AssertEquals(status_" "_$Get(headers("IDEMPOTENCY-REPLAYED")), "202 true", "the same key again is replayed")
	Do $$$AssertEquals(replayed, text, "with the first body")
	Do $$$AssertEquals($Get(headers("LOCATION")), "/contrast/api/v1/operations/"_operationId, "and the first Location")
	Set status = ..Http("POST", path, "", ..NewKey(), , .other)
	Do $$$AssertEquals(status_" "_..Code(other)_" "_..State(other), "409 invalid_state pending", "another key while the task is being sent: "_..Text(other))
	Do $$$AssertTrue($IsObject(other) && (other.message [ "wait for its answer"), "with a sentence that says to wait")

	If '$$$AssertTrue(..PassUntil(row, "delivered"), "passes deliver the create row (it reads "_..Row("state", row)_", "_..Row("lastError", row)_")") Quit
	Do $$$AssertTrue(##class(Contrast.Test.Packing).TaskUntil(taskId, "open"), "the packing task is open (it reads "_..Task("state", taskId)_")")
	Do $$$AssertEquals(##class(Contrast.Test.Packing).Tasks(subject), 1, "one task has its subject")
	Do $$$AssertEquals(##class(Contrast.Test.Packing).Requests(taskId), 1, "one request was sent")
	Do $$$AssertEquals(..Operation("state", operationId), "succeeded", "the operation of the send succeeded")
	Do $$$AssertEquals(..Operation("state", approval), "failed", "the approval's operation stays as it ended")
	Do $$$AssertEquals(..ReadState(releaseId, .listed), "open", "the release reads open")
	Do $$$AssertEquals(listed, "open", "and so does its line")
	Set status = ..Http("POST", path, "", ..NewKey(), , .later)
	Do $$$AssertEquals(status_" "_..Code(later)_" "_..State(later), "409 invalid_state open", "a send once the task is open: "_..Text(later))
	Do $$$AssertEquals(..Releases()_" "_..Ws("releasesTotal")_" "_..Audits("release_approved"), releases_" "_total_" "_approvals, "no release was approved again")
	Do $$$AssertEquals(..Ws("revision"), revision, "the workspace's revision is unchanged")
	Set status = ..Http("POST", "/releases/"_releaseId_"/cancel", {}, ..NewKey(), , .answer)
	Do $$$AssertEquals(status, 200, "the release is cancelled afterwards: "_..Text(answer))
}

/// Each refusal of the send route, in its checks' order, none of which writes a hand-off or an operation: no key, a
/// body, no such release, a release of another workspace, a release of an earlier generation, a busy workspace, then
/// a packing task that is not <code>failed</code>: one still <code>pending</code>, one <code>open</code> (as the table
/// route opens it at once), one <code>started</code> and one <code>cancelled</code>, each with its state and a sentence.
Method TestSendRefusals()
{
	If '..InTestMode() Quit
	Do ..PutSetting("CONTRAST_PACKING_ROUTE", "workflow")
	If '..Approve(1, .releaseId, .taskId) Quit
	Set path = "/releases/"_releaseId_"/packing/send", other = "t-send-"_$Job, otherId = "rel-1-998"
	Set written = ..Written()
	Set status = ..Http("POST", path, "", "", , .answer)
	Do $$$AssertEquals(status_" "_..Code(answer), "400 idempotency_key_required", "a send without a key: "_..Text(answer))
	Set status = ..Http("POST", path, {"again": true}, ..NewKey(), , .answer)
	Do $$$AssertEquals(status_" "_..Code(answer)_" "_$Select($IsObject(answer) && $IsObject(answer.details): answer.details.field_" "_answer.details.reason, 1: ""), "400 bad_request body unknown", "a body: "_..Text(answer))
	Set status = ..Http("POST", "/releases/"_..#NOSUCH_"/packing/send", "", ..NewKey(), , .answer)
	Do $$$AssertEquals(status_" "_..Code(answer), "404 not_found", "no such release: "_..Text(answer))
	Try {
		Set copy = ##class(Contrast.Data.Release).KeyIdxOpen(..#WS, releaseId).%ConstructClone(0)
		Set copy.workspaceId = other, copy.id = otherId
		$$$ThrowOnError(copy.%Save())
		Kill copy
		Set status = ..Http("POST", "/releases/"_otherId_"/packing/send", "", ..NewKey(), , .answer)
		Do $$$AssertEquals(status_" "_..Code(answer), "404 not_found", "a release of another workspace: "_..Text(answer))
	} Catch ex {
		Do $$$AssertStatusOK(ex.AsStatus(), "a release of another workspace is written for the test")
	}
	Do ..Exec("DELETE FROM Contrast_Data.Release WHERE workspaceId = ? AND id = ?", other, otherId)
	Do ..OldRelease(releaseId)
	Set status = ..Http("POST", "/releases/"_..#OLDRELEASE_"/packing/send", "", ..NewKey(), , .answer)
	Do $$$AssertEquals(status_" "_..Code(answer), "409 generation_ended", "a release of an earlier generation: "_..Text(answer))
	Do ..Exec("DELETE FROM Contrast_Data.Release WHERE workspaceId = ? AND id = ?", ..#WS, ..#OLDRELEASE)
	Do ..PutSetting("CONTRAST_LOCK_WAIT_SECONDS", 1)
	If '..HoldLock(5) Quit
	Set status = ..Http("POST", path, "", ..NewKey(), , .answer)
	Do $$$AssertEquals(status_" "_..Code(answer), "503 workspace_busy", "a send while the workspace is busy: "_..Text(answer))
	Do ..AwaitLock()

	Set status = ..Http("POST", path, "", ..NewKey(), , .answer)
	Do $$$AssertEquals(status_" "_..Code(answer)_" "_..State(answer), "409 invalid_state pending", "a packing task still being sent: "_..Text(answer))
	Do $$$AssertTrue($IsObject(answer) && (answer.message [ "wait for its answer"), "its sentence says to wait")
	Do $$$AssertEquals(..Written(), written, "the refusals so far wrote no operation and no hand-off")
	Set status = ..Http("POST", "/releases/"_releaseId_"/cancel", {}, ..NewKey(), , .answer)
	Do $$$AssertEquals(status, 200, "the release is cancelled: "_..Text(answer))
	Set written = ..Written()
	Set status = ..Http("POST", path, "", ..NewKey(), , .answer)
	Do $$$AssertEquals(status_" "_..Code(answer)_" "_..State(answer), "409 invalid_state cancelled", "a cancelled release: "_..Text(answer))
	Do $$$AssertTrue($IsObject(answer) && (answer.message [ "cancelled"), "its sentence says it was cancelled")
	Do $$$AssertEquals(..Written(), written, "this refusal wrote no operation and no hand-off")

	Do ..PutSetting("CONTRAST_PACKING_ROUTE", "table")
	If '..Approve(1, .tableId, .tableTask) Quit
	Set written = ..Written()
	Set status = ..Http("POST", "/releases/"_tableId_"/packing/send", "", ..NewKey(), , .answer)
	Do $$$AssertEquals(status_" "_..Code(answer)_" "_..State(answer), "409 invalid_state open", "a packing task already open: "_..Text(answer))
	Do $$$AssertTrue($IsObject(answer) && (answer.message [ "already in the packing worklist"), "its sentence says it is in the worklist")
	Do $$$AssertEquals(..Written(), written, "this refusal wrote no operation and no hand-off")
	Set status = ..Http("POST", "/releases/"_tableId_"/packing/start", "", ..NewKey(), , .answer)
	If '$$$AssertEquals(status, 200, "the table route's packing is started: "_..Text(answer)) Quit
	Set written = ..Written()
	Set status = ..Http("POST", "/releases/"_tableId_"/packing/send", "", ..NewKey(), , .answer)
	Do $$$AssertEquals(status_" "_..Code(answer)_" "_..State(answer), "409 invalid_state started", "a packing task already started: "_..Text(answer))
	Do $$$AssertTrue($IsObject(answer) && (answer.message [ "already started"), "its sentence says packing has started")
	Do $$$AssertEquals(..Written(), written, "this refusal wrote no operation and no hand-off")
	Set status = ..Http("POST", "/releases/"_tableId_"/cancel", {}, ..NewKey(), , .answer)
	Do $$$AssertTrue((status = 200) || (status = 409), "the table route's release is left as it is or cancelled afterwards: "_..Text(answer))
}

/// <code>GET /releases/{releaseId}</code> never answers <code>304</code> to a tag given before its packing task moved:
/// the packing task is opened by the packing process's call, which leaves the plan and the revision as they were, and
/// the old tag then gets <code>200</code> with the new state and a new tag, which in turn answers <code>304</code>.
Method TestReleaseTagFollowsPacking()
{
	If '..InTestMode() Quit
	Do ..PutSetting("CONTRAST_PACKING_ROUTE", "workflow")
	If '..Approve(1, .releaseId, .taskId) Quit
	Do ..TagFollowsPacking("/releases/"_releaseId, releaseId, taskId)
	Set status = ..Http("POST", "/releases/"_releaseId_"/cancel", {}, ..NewKey(), , .answer)
	Do $$$AssertEquals(status, 200, "the release is cancelled afterwards: "_..Text(answer))
}

/// <code>GET /releases</code> never answers <code>304</code> to a tag given before the packing task of one of its
/// releases moved, as <method>TestReleaseTagFollowsPacking</method> shows for one release.
Method TestListTagFollowsPacking()
{
	If '..InTestMode() Quit
	Do ..PutSetting("CONTRAST_PACKING_ROUTE", "workflow")
	If '..Approve(1, .releaseId, .taskId) Quit
	Do ..TagFollowsPacking("/releases?limit=200", releaseId, taskId)
	Set status = ..Http("POST", "/releases/"_releaseId_"/cancel", {}, ..NewKey(), , .answer)
	Do $$$AssertEquals(status, 200, "the release is cancelled afterwards: "_..Text(answer))
}

/// Reads <var>path</var>, opens the pending packing task <var>taskId</var> of <var>releaseId</var> as the packing
/// process does, and reads <var>path</var> again with the first tag: <code>200</code>, the release's packing task
/// <code>open</code> in the body, a new tag with the same plan and revision, and <code>304</code> for that new tag.
Method TagFollowsPacking(path As %String, releaseId As %String, taskId As %String)
{
	Set status = ..Http("GET", path, "", "", , .answer, .headers)
	If '$$$AssertEquals(status, 200, "GET "_path_": "_..Text(answer)) Quit
	Set tag = $Get(headers("ETAG")), revision = ..Ws("revision"), plan = ..Ws("currentPlanId")
	Do $$$AssertTrue($Match(tag, """pl-[0-9]+-[0-9]+\.[0-9]+\.[0-9a-f]{16}"""), "the tag is the plan, the revision and a digest of the body: "_tag)
	Do $$$AssertEquals(..PackingIn(answer, releaseId), "pending", "the packing task reads pending before")
	Do $$$AssertEquals(..Created(taskId), "go", "the packing process's call opens the packing task")
	Do $$$AssertEquals(..Ws("revision")_" "_..Ws("currentPlanId"), revision_" "_plan, "and leaves the revision and the plan as they were")
	Kill extra
	Set extra("If-None-Match") = tag
	Set status = ..Http("GET", path, "", "", .extra, .answer, .headers)
	Do $$$AssertEquals(status, 200, "GET "_path_" with the old tag gets the new body, not 304")
	Do $$$AssertEquals(..PackingIn(answer, releaseId), "open", "with the packing task open")
	Set again = $Get(headers("ETAG"))
	Do $$$AssertNotEquals(again, tag, "and a new tag")
	Do $$$AssertEquals($Piece(again, ".", 1, 2), $Piece(tag, ".", 1, 2), "of the same plan and revision")
	Set extra("If-None-Match") = again
	Set status = ..Http("GET", path, "", "", .extra, .answer, .headers, .text)
	Do $$$AssertEquals(status_" '"_text_"'", "304 ''", "the new tag answers 304 with no body")
}

/// The basket lines of a manifest order of two basket kinds: the preview names each kind once, with the product's name
/// and what the order still holds of it, and the quantities add up to the order's baskets; the release read alone gives
/// the same lines, and the manifest the approval stored holds no lines and is the same after the read.
Method TestLinesOfTwoKinds()
{
	If '..InTestMode() Quit
	Do ..LinesOf(2)
}

/// The basket lines of a manifest order of one basket kind, as <method>TestLinesOfTwoKinds</method> reads them: one line,
/// its quantity the order's baskets.
Method TestLinesOfOneKind()
{
	If '..InTestMode() Quit
	Do ..LinesOf(1)
}

/// Previews the first ready order of the plan in force whose lines hold <var>kinds</var> basket kinds, one of whose
/// lines has a shipment line when there is such an order, approves it, reads the release, checks the lines of both
/// answers against the order's lines in the product's tables, and cancels the release, so the order is ready again for
/// the next test.
Method LinesOf(kinds As %Integer)
{
	Set orderId = ..OrderOfKinds(kinds, 1, .expected, .baskets, .carried)
	If orderId = "" Set orderId = ..OrderOfKinds(kinds, 0, .expected, .baskets, .carried)
	If '$$$AssertTrue(orderId '= "", "a ready order of "_kinds_" basket kind(s) in the plan in force ("_carried_" of its baskets shipped)") Quit
	Set status = ..Http("POST", "/releases/preview", {"orderIds": [(orderId)]}, "", , .preview)
	If '$$$AssertEquals(status, 200, "its preview: "_..Text(preview)) Quit
	Set order = preview.orders.%Get(0)
	If '$$$AssertEquals(preview.orders.%Size()_" "_order.orderId, "1 "_orderId, "the preview holds that one order") Quit
	Do $$$AssertEquals(order.lines.%Size(), kinds, "with a line per basket kind")
	Do $$$AssertEquals(..LinesText(order.lines), expected, "each the basket's id, the product's name for it and what is left to pack")
	Do $$$AssertEquals(..Sum(order.lines)_" "_order.baskets, baskets_" "_baskets, "the quantities add up to the order's baskets")

	Set status = ..Http("POST", "/releases", {"previewToken": (preview.previewToken)}, ..NewKey(), , .approval)
	If '$$$AssertEquals(status, 201, "its approval: "_..Text(approval)) Quit
	Set releaseId = approval.release.releaseId
	Set stored = ..Manifest(releaseId)
	Do $$$AssertTrue((stored [ orderId) && (stored '[ """lines"""), "the stored manifest holds the order and no lines")
	Set status = ..Http("GET", "/releases/"_releaseId, "", "", , .read)
	If $$$AssertEquals(status, 200, "the release read alone: "_..Text(read)) {
		Set got = read.release.orders.%Get(0)
		Do $$$AssertEquals(got.orderId_" "_..LinesText(got.lines), orderId_" "_expected, "gives the same lines")
		Do $$$AssertEquals(..Sum(got.lines), got.baskets, "adding up to its baskets")
	}
	Do $$$AssertEquals(..Manifest(releaseId), stored, "the stored manifest is the same after the read")
	Set status = ..Http("POST", "/releases/"_releaseId_"/cancel", {}, ..NewKey(), , .answer)
	Do $$$AssertEquals(status, 200, "the release is cancelled afterwards: "_..Text(answer))
}

/// The first ready order of the plan in force, by position, whose lines with something left to pack hold
/// <var>kinds</var> basket kinds, with <var>shipped</var> 1 one of whose lines has a shipment line; "" when there is
/// none. <var>expected</var>, <var>baskets</var> and <var>carried</var> are its lines as <method>Expected</method>
/// gives them.
ClassMethod OrderOfKinds(kinds As %Integer, shipped As %Boolean, Output expected As %String, Output baskets As %Integer, Output carried As %Integer) As %String
{
	Set expected = "", baskets = 0, found = "", carried = 0
	Set orders = ##class(Contrast.Test.Release).Rows("SELECT orderId FROM Contrast_Data.PlanLine WHERE workspaceId = ? AND planId = ? AND state = 'ready' ORDER BY position", ..#WS, ..Ws("currentPlanId"))
	While (found = "") && orders.%Next() {
		If (..Expected(orders.orderId, .expected, .baskets, .carried) = kinds) && ('shipped || (carried > 0)) Set found = orders.orderId
	}
	Quit found
}

/// The basket lines an order should have, read from the product's order and shipment lines line by line: returns how many
/// basket kinds still hold something to pack; <var>expected</var> is those lines as <method>LinesText</method> writes
/// them, kinds in the order of their first line, <var>baskets</var> what they hold together and <var>carried</var> what
/// the order's shipment lines carried.
ClassMethod Expected(orderId As %String, Output expected As %String, Output baskets As %Integer, Output carried As %Integer) As %Integer
{
	Set expected = "", baskets = 0, carried = 0, seen = ""
	Set lines = ##class(Contrast.Test.Release).Rows("SELECT uid, productId, quantity FROM SC_Data.SalesOrderLine WHERE salesOrderId = ? ORDER BY lineNumber, uid", orderId)
	While lines.%Next() {
		Set out = +..Value("SELECT SUM(quantityShipped) FROM SC_Data.SalesShipmentLine WHERE salesOrderLineId = ?", lines.uid)
		Set carried = carried + out, quantity = lines.quantity - out
		If quantity <= 0 Continue
		If '$Data(left(lines.productId)) Set left(lines.productId) = 0, seen = seen_$ListBuild(lines.productId)
		Set left(lines.productId) = left(lines.productId) + quantity
	}
	For i = 1:1:$ListLength(seen) {
		Set basketId = $List(seen, i), name = ..Value("SELECT name FROM SC_Data.Product WHERE uid = ?", basketId)
		Set expected = expected_$Select(expected = "": "", 1: "; ")_basketId_" "_$Select(name '= "": name, 1: basketId)_" x"_left(basketId)
		Set baskets = baskets + left(basketId)
	}
	Quit $ListLength(seen)
}

/// The basket lines <method>Contrast.API.Releases:Lines</method> reads from the product's tables for the first order of
/// the product, by id, that had baskets shipped and still holds some to pack, whatever the plan says of it: what was
/// shipped is taken off, so the lines are what the order's lines still hold, kind by kind.
Method TestLinesTakeOffShipped()
{
	Set rows = ##class(Contrast.Test.Release).Rows("SELECT DISTINCT %EXACT(l.salesOrderId) AS salesOrderId FROM SC_Data.SalesOrderLine l JOIN SC_Data.SalesShipmentLine s ON s.salesOrderLineId = l.uid ORDER BY 1")
	Set found = ""
	While (found = "") && rows.%Next() {
		If (..Expected(rows.salesOrderId, .expected, .baskets, .carried) > 0) && (carried > 0) Set found = rows.salesOrderId
	}
	If '$$$AssertTrue(found '= "", "an order of the product that had baskets shipped and holds some still") Quit
	Do $$$AssertTrue(carried > 0, "its shipment lines carried "_carried_" basket(s)")
	Set orders = [{"orderId": (found)}]
	Do $$$AssertStatusOK(##class(Contrast.API.Releases).Lines(orders), "its lines are read")
	Do $$$AssertEquals(..LinesText(orders.%Get(0).lines), expected, "each the basket's id, the product's name for it and what is left to pack, shipped baskets taken off")
	Do $$$AssertEquals(..Sum(orders.%Get(0).lines), baskets, "together what the order still holds")
}

/// How the basket lines of an order are put together from its order lines, on lines made up here: two lines of one
/// kind are summed into one, in the order of the kind's first line; a line with nothing left counts for nothing, so a
/// kind whose lines hold nothing is left out; a basket the product does not name keeps its id; an order with no line
/// gets an empty list, and an order that already carries lines keeps them.
Method TestLinesPutTogether()
{
	Set orders = [{"orderId": "o-1"}, {"orderId": "o-2"}, {"orderId": "o-3", "lines": [{"basketId": "PROD009", "basketName": "Kept", "quantity": 1}]}]
	Set rows = $ListBuild($ListBuild("o-1", "PROD002", "Peppermint Lovers Basket", 1), $ListBuild("o-1", "PROD001", "Classic Holiday Cookie Basket", 2))
	Set rows = rows_$ListBuild($ListBuild("o-1", "PROD002", "Peppermint Lovers Basket", 3), $ListBuild("o-1", "PROD003", "Fireside Snack Box", 0))
	Set rows = rows_$ListBuild($ListBuild("o-1", "PROD004", "", 1), $ListBuild("o-1", "PROD005", "Festive Tray", -1), $ListBuild("o-3", "PROD001", "Classic Holiday Cookie Basket", 4))
	Do ##class(Contrast.API.Releases).Put(orders, rows)
	Do $$$AssertEquals(..LinesText(orders.%Get(0).lines), "PROD002 Peppermint Lovers Basket x4; PROD001 Classic Holiday Cookie Basket x2; PROD004 PROD004 x1", "two lines of one kind summed in the order of its first line, a kind with nothing left out, an unnamed basket by its id")
	Do $$$AssertEquals(orders.%Get(1).lines.%ToJSON(), "[]", "an order with no line gets an empty list")
	Do $$$AssertEquals(..LinesText(orders.%Get(2).lines), "PROD009 Kept x1", "an order that carries lines keeps them")
}

/// The lines of a manifest order as one string, <code>&lt;basketId&gt; &lt;basketName&gt; x&lt;quantity&gt;</code>
/// each, separated by semicolons; every line must have exactly those three fields, so a missing or extra field shows.
ClassMethod LinesText(lines) As %String
{
	If '$IsObject(lines) Quit "no lines"
	Set out = "", iter = lines.%GetIterator()
	While iter.%GetNext(, .line) {
		Set text = line.basketId_" "_line.basketName_" x"_line.quantity
		If (##class(Contrast.Test.API).Keys(line) '= "basketId,basketName,quantity") || (line.%GetTypeOf("quantity") '= "number") {
			Set text = text_" (fields "_##class(Contrast.Test.API).Keys(line)_")"
		}
		Set out = out_$Select(out = "": "", 1: "; ")_text
	}
	Quit out
}

/// What the lines of a manifest order hold together.
ClassMethod Sum(lines) As %Integer
{
	Set sum = 0
	If '$IsObject(lines) Quit sum
	Set iter = lines.%GetIterator()
	While iter.%GetNext(, .line) { Set sum = sum + line.quantity }
	Quit sum
}

/// The manifest stored with the packing task of release <var>releaseId</var>, as its text.
ClassMethod Manifest(releaseId As %String) As %String
{
	Set task = ##class(Contrast.Data.PackingTask).WsReleaseIdIdxOpen(..#WS, releaseId)
	If '$IsObject(task) Quit ""
	Set text = ""
	Do task.manifest.Rewind()
	While 'task.manifest.AtEnd { Set text = text_task.manifest.Read(32000) }
	Quit text
}

/// The packing task's state of release <var>releaseId</var> in a read's answer: its <code>release</code>, or its line
/// among <code>items</code>; "" when the answer does not hold it.
ClassMethod PackingIn(answer, releaseId As %String) As %String
{
	If '$IsObject(answer) Quit ""
	If answer.%GetTypeOf("release") = "object" Quit answer.release.packingTask.state
	Set state = ""
	If answer.%GetTypeOf("items") = "array" {
		Set iter = answer.items.%GetIterator()
		While iter.%GetNext(, .item) {
			If item.releaseId = releaseId Set state = item.packingTask.state
		}
	}
	Quit state
}

/// The number of operations and of hand-off rows of the base workspace, as one string.
ClassMethod Written() As %String
{
	Quit ..Value("SELECT COUNT(*) FROM Contrast_Data.Operation WHERE workspaceId = ?", ..#WS)_" "_..Value("SELECT COUNT(*) FROM Contrast_Data.Handoff WHERE workspaceId = ?", ..#WS)
}

/// Approves one ready order on the workflow route with the packing role's operation disabled and passes the worker's
/// hook until the create row has failed at its last attempt (two, set for the test). <var>row</var> is that row,
/// <var>approval</var> the approval's operation. The operation is left disabled. 0 with a failure otherwise.
Method FailedCreate(Output releaseId As %String, Output taskId As %String, Output row As %String, Output approval As %String) As %Boolean
{
	Set releaseId = "", taskId = "", row = "", approval = ""
	Do ..PutSetting("CONTRAST_PACKING_ROUTE", "workflow")
	Do ..PutSetting("CONTRAST_HANDOFF_MAX_ATTEMPTS", 2)
	If '$$$AssertStatusOK(##class(Ens.Director).EnableConfigItem(..#ROLE, 0, 1), "the packing role's operation is disabled") Quit 0
	If '..Approve(1, .releaseId, .taskId, .answer) Quit 0
	Set approval = answer.handoffOperation.operationId
	Set row = ##class(Contrast.Test.Packing).CreateRow(taskId)
	If '$$$AssertTrue(row '= "", "the approval queued the create hand-off") Quit 0
	Quit $$$AssertTrue(..PassUntil(row, "failed"), "the create hand-off fails at its last attempt (it reads "_..Row("state", row)_", "_..Row("lastError", row)_")")
}

/// Passes of the worker's hook, about a second apart, until hand-off row <var>row</var> reads <var>state</var>.
ClassMethod PassUntil(row As %String, state As %String) As %Boolean
{
	For pass = 1:1:40 {
		Do ##class(Contrast.BS.HandoffWorker).TestRun()
		Quit:..Row("state", row)=state
		Hang 1
	}
	Quit (..Row("state", row) = state)
}

/// A column of hand-off row <var>row</var>.
ClassMethod Row(column As %String, row As %String) As %String
{
	Quit ##class(Contrast.Test.Packing).Row(column, row)
}

/// The packing task's state as <code>GET /releases/{releaseId}</code> answers it, and in <var>listed</var> as the
/// release's line of <code>GET /releases</code> does; "" when a read does not answer it.
Method ReadState(releaseId As %String, Output listed As %String) As %String
{
	Set listed = "", one = ""
	Set status = ..Http("GET", "/releases/"_releaseId, "", "", , .answer)
	If $$$AssertEquals(status, 200, "GET /releases/"_releaseId_": "_..Text(answer)) Set one = answer.release.packingTask.state
	Set status = ..Http("GET", "/releases?limit=200", "", "", , .answer)
	If $$$AssertEquals(status, 200, "GET /releases: "_..Text(answer)) {
		Set iter = answer.items.%GetIterator()
		While iter.%GetNext(, .item) {
			If item.releaseId = releaseId Set listed = item.packingTask.state
		}
	}
	Quit one
}

/// A preview of <var>n</var> ready orders; <var>body</var> is the approval's body for it.
Method Preview(n As %Integer, Output body As %DynamicObject) As %Boolean
{
	Set body = ""
	Do ..Ready("data,python,plan", 30)
	Set ids = ##class(Contrast.Test.Release).ReadyOrders(n)
	Set status = ..Http("POST", "/releases/preview", {"orderIds": (ids)}, "", , .preview)
	If '$$$AssertEquals(status, 200, "a preview of "_ids.%ToJSON()_": "_..Text(preview)) Quit 0
	Set body = {"previewToken": (preview.previewToken)}
	Quit 1
}

/// The number of releases of the base workspace.
ClassMethod Releases() As %Integer
{
	Quit ..Value("SELECT COUNT(*) FROM Contrast_Data.Release WHERE workspaceId = ?", ..#WS)
}

/// Waits up to <var>seconds</var> for the readiness answer, made in this process, to give check <var>id</var> the
/// state <var>state</var>; 1 once it does. Made here, it counts what this process's open transaction holds.
ClassMethod AwaitCheck(id As %String, state As %String, seconds As %Integer) As %Boolean
{
	Set seen = 0
	For try = 0:1:seconds {
		Set answer = ""
		Try {
			Set answer = ##class(Contrast.Health).Answer()
		} Catch {
			Set answer = ""
		}
		If $IsObject(answer) && (answer.%GetTypeOf("checks") = "array") {
			Set iter = answer.checks.%GetIterator()
			While iter.%GetNext(, .entry) {
				If $IsObject(entry) && (entry.id = id) && (entry.state = state) Set seen = 1
			}
		}
		Quit:seen
		Hang 1
	}
	Quit seen
}

/// The cancel of <var>releaseId</var> with <var>body</var>, and what it must write.
Method CancelAndCheck(releaseId As %String, taskId As %String, body, reason As %String)
{
	Set generation = ..Ws("generation"), revision = ..Ws("revision"), planRevision = ..Ws("planRevision"), planBefore = ..Ws("currentPlanId")
	Set orderIds = ##class(%DynamicArray).%FromJSON(..Column("orderIds", releaseId)), orderId = orderIds.%Get(0)
	Set approval = ..Value("SELECT id FROM Contrast_Data.Operation WHERE workspaceId = ? AND objectType = 'packing_task' AND objectId = ?", ..#WS, taskId)
	Set lots = ..Value("SELECT COUNT(DISTINCT r.lotId) FROM Contrast_Data.Reservation r WHERE r.workspaceId = ? AND r.releaseId = ? AND r.lotId IN (SELECT uid FROM SC_Data.ProductInventory)", ..#WS, releaseId)
	Set mirrorsBefore = ..Value("SELECT COUNT(*) FROM Contrast_Data.Handoff WHERE workspaceId = ? AND kind = 'reservation_mirror' AND state = 'queued'", ..#WS)
	Set mirrorOn = (##class(Contrast.Setup).Setting("CONTRAST_RESERVATION_MIRROR") '= "0") && ($Get(^Contrast.Config("reservationMirrorOff")) '= "1")

	Set status = ..Http("POST", "/releases/"_releaseId_"/cancel", body, ..NewKey(), , .answer)
	If '$$$AssertEquals(status, 200, "the cancel is answered 200: "_..Text(answer)) Quit
	Do $$$AssertEquals(answer.release.releaseId_" "_answer.release.state_" "_answer.release.packingTask.state, releaseId_" cancelled cancelled", "with the cancelled release")
	Do $$$AssertTrue(answer.release.cancelledAt ? 4N1"-"2N1"-"2N1"T"2N1":"2N1":"2N1"Z", "and the time it was cancelled")
	Do $$$AssertEquals(answer.context.revision_" "_answer.context.planRevision, (revision + 1)_" "_(planRevision + 1), "the revision and the plan revision move by one")
	Do $$$AssertEquals(..Column("cancelledBy", releaseId), "local", "cancelled by the person on the page")
	Do $$$AssertEquals(..Value("SELECT COUNT(*) FROM Contrast_Data.Reservation WHERE workspaceId = ? AND releaseId = ? AND (state <> 'released' OR releasedAt IS NULL)", ..#WS, releaseId), 0, "every reservation is released")
	Do $$$AssertEquals($Data(^Contrast.OrderRelease(..#WS, generation, orderId)), 0, "its order is free to be released again")
	Do $$$AssertTrue(..Task("cancelledAt", taskId) '= "", "the packing task has the time it was cancelled")
	Do $$$AssertEquals(..Operation("state", approval)_" "_..Operation("errorCode", approval), "failed invalid_state", "the approval's operation ended")
	Do $$$AssertEquals(..Value("SELECT state FROM Contrast_Data.Handoff WHERE workspaceId = ? AND kind = 'packing_task_create' AND objectId = ?", ..#WS, taskId), "cancelled", "the queued create hand-off is cancelled")
	Do $$$AssertEquals(..Value("SELECT COUNT(*) FROM Contrast_Data.Handoff WHERE workspaceId = ? AND kind = 'packing_task_cancel' AND objectId = ? AND state = 'queued'", ..#WS, taskId), 1, "one cancel hand-off")
	Set mirrors = ..Value("SELECT COUNT(*) FROM Contrast_Data.Handoff WHERE workspaceId = ? AND kind = 'reservation_mirror' AND state = 'queued'", ..#WS)
	If mirrorOn {
		Set cid = ..Value("SELECT correlationId FROM Contrast_Data.AuditEvent WHERE workspaceId = ? AND type = 'release_cancelled' AND objectId = ?", ..#WS, releaseId)
		Set ours = ..Value("SELECT COUNT(DISTINCT objectId) FROM Contrast_Data.Handoff WHERE workspaceId = ? AND kind = 'reservation_mirror' AND state = 'queued' AND correlationId = ? AND objectId IN (SELECT lotId FROM Contrast_Data.Reservation WHERE workspaceId = ? AND releaseId = ?)", ..#WS, cid, ..#WS, releaseId)
		Set all = ..Value("SELECT COUNT(*) FROM Contrast_Data.Handoff WHERE workspaceId = ? AND kind = 'reservation_mirror' AND correlationId = ?", ..#WS, cid)
		Do $$$AssertTrue(lots > 0, "the release held supplied lots ("_lots_")")
		Do $$$AssertEquals(ours_" "_all, lots_" "_lots, "the cancel queued one mirror hand-off per supplied lot it held, and no other")
	} Else {
		Do $$$AssertEquals(mirrors, mirrorsBefore, "no mirror hand-off while the mirror is off")
	}
	Set detail = ..AuditDetail("release_cancelled", releaseId)
	Do $$$AssertEquals(detail.reason, reason, "the audit event keeps the reason")
	Do $$$AssertEquals(detail.planningDate_" "_detail.packingTaskId_" "_detail.packingStateBefore, $ZDate(..Ws("planningDate"), 3)_" "_taskId_" pending", "the planning date, the packing task and its state before")
	Do $$$AssertEquals(detail.planIdBefore_" "_detail.planIdAfter, planBefore_" "_answer.context.planId, "and the plans before and after")
	Do $$$AssertEquals(..Value("SELECT cause FROM Contrast_Data.PlanRun WHERE workspaceId = ? AND id = ?", ..#WS, answer.context.planId), "cancel", "the next plan's cause is the cancel")
	Do $$$AssertEquals(..Value("SELECT state FROM Contrast_Data.PlanLine WHERE workspaceId = ? AND planId = ? AND orderId = ?", ..#WS, answer.context.planId, orderId), "ready", "its order is ready again in the next plan")
	Do ..Ready("data,python,plan", 30)
	Set status = ..Http("POST", "/releases/preview", {"orderIds": [(orderId)]}, "", , .preview)
	Do $$$AssertEquals(status, 200, "a new preview of the cancelled order is accepted: "_..Text(preview))
}

/// Previews the first <var>n</var> ready orders of the plan in force and approves them: 1 with the release's id, its
/// packing task's and the approval's answer, else 0 after a failure.
Method Approve(n As %Integer, Output releaseId As %String, Output taskId As %String, Output answer As %DynamicObject) As %Boolean
{
	Set releaseId = "", taskId = "", answer = ""
	Do ..Ready("data,python,plan", 30)
	Set ids = ##class(Contrast.Test.Release).ReadyOrders(n)
	Set status = ..Http("POST", "/releases/preview", {"orderIds": (ids)}, "", , .preview)
	If '$$$AssertEquals(status, 200, "a preview of "_ids.%ToJSON()_": "_..Text(preview)) Quit 0
	Set status = ..Http("POST", "/releases", {"previewToken": (preview.previewToken)}, ..NewKey(), , .answer)
	If '$$$AssertEquals(status, 201, "its approval: "_..Text(answer)) Quit 0
	Set releaseId = answer.release.releaseId, taskId = answer.release.packingTask.packingTaskId
	Quit 1
}

/// The packing process's call once it has sent the product's task.
ClassMethod Created(taskId As %String) As %String
{
	Quit ##class(Contrast.Release).PackingTaskCreated(..#WS, ..Ws("generation"), taskId)
}

/// Writes a copy of a release in generation 0, as a release of the workspace before a reset; the test removes it.
ClassMethod OldRelease(releaseId As %String)
{
	Do ..Exec("DELETE FROM Contrast_Data.Release WHERE workspaceId = ? AND id = ?", ..#WS, ..#OLDRELEASE)
	Set old = ##class(Contrast.Data.Release).KeyIdxOpen(..#WS, releaseId).%ConstructClone(0)
	Set old.id = ..#OLDRELEASE, old.generation = 0
	$$$ThrowOnError(old.%Save())
}

/// <code>packingStartedAt</code> of a release as <code>GET /releases/{releaseId}</code> answers it, and in
/// <var>listed</var> as its line of <code>GET /releases</code> does: the instant, or "null".
Method ReadStartedAt(releaseId As %String, Output listed As %String) As %String
{
	Set listed = "missing", one = "missing"
	Set status = ..Http("GET", "/releases/"_releaseId, "", "", , .answer)
	If (status = 200) && $IsObject(answer) Set one = ..StartedAt(answer.release)
	Set status = ..Http("GET", "/releases?limit=200", "", "", , .list)
	If (status = 200) && $IsObject(list) {
		Set iter = list.items.%GetIterator()
		While iter.%GetNext(, .item) { If item.releaseId = releaseId Set listed = ..StartedAt(item) }
	}
	Quit one
}

ClassMethod StartedAt(release As %DynamicObject) As %String
{
	If 'release.%IsDefined("packingStartedAt") Quit "missing"
	If release.%GetTypeOf("packingStartedAt") = "null" Quit "null"
	Quit release.packingStartedAt
}

/// Holds the base workspace's lock from another process for <var>seconds</var>; 1 once it is held.
Method HoldLock(seconds As %Integer) As %Boolean
{
	Job ##class(Contrast.Test.API).HoldLock(..#WS, seconds, $Job)
	Quit $$$AssertEquals($System.Event.Wait("", 10), 1, "another process holds the workspace lock")
}

/// Waits until the process of <method>HoldLock</method> has let the lock go.
Method AwaitLock()
{
	Do $System.Event.Wait("", 15)
}

/// Waits up to <var>seconds</var> for the readiness answer to say that the production's <code>running</code> is
/// <var>running</var>; 1 once it does.
ClassMethod AwaitRunning(running As %Boolean, seconds As %Integer) As %Boolean
{
	Set seen = 0
	For try = 0:1:seconds {
		Set answer = ""
		Try {
			Set answer = ##class(Contrast.Health).Answer()
		} Catch {
			Set answer = ""
		}
		If $IsObject(answer) && (answer.%GetTypeOf("checks") = "array") {
			Set iter = answer.checks.%GetIterator()
			While iter.%GetNext(, .entry) {
				If '$IsObject(entry) || (entry.id '= "production") || (entry.%GetTypeOf("figures") '= "object") Continue
				If (entry.figures.%GetTypeOf("running") = "boolean") && (entry.figures.running = running) Set seen = 1
			}
		}
		Quit:seen
		Hang 1
	}
	Quit seen
}

/// The number of <code>packing_task_start</code> rows of a packing task.
ClassMethod StartRows(taskId As %String) As %Integer
{
	Quit ..Value("SELECT COUNT(*) FROM Contrast_Data.Handoff WHERE workspaceId = ? AND kind = 'packing_task_start' AND objectId = ?", ..#WS, taskId)
}

/// The detail of the newest audit event of a type about an object.
ClassMethod AuditDetail(type As %String, objectId As %String) As %DynamicObject
{
	Set text = ..Value("SELECT detail FROM Contrast_Data.AuditEvent WHERE workspaceId = ? AND type = ? AND objectId = ? ORDER BY seq DESC", ..#WS, type, objectId)
	Quit $Select(text = "": {}, 1: ##class(%DynamicObject).%FromJSON(text))
}

/// The number of audit events of the base workspace that a change of releases writes: an approval, a cancel, a start of
/// packing and the plan each publishes. The instance's own work goes on meanwhile and writes others, whatever test
/// set it going: a production started again delivers the hand-offs queued while it was stopped, and a plan published
/// sends its new decision issues to be analysed.
ClassMethod RequestAudits() As %Integer
{
	Quit ..Value("SELECT COUNT(*) FROM Contrast_Data.AuditEvent WHERE workspaceId = ? AND type IN ('release_approved', 'release_cancelled', 'packing_started', 'plan_published')", ..#WS)
}

/// The number of audit events of a workspace.
ClassMethod AllAudits(workspaceId As %String = {..#WS}) As %Integer
{
	Quit ..Value("SELECT COUNT(*) FROM Contrast_Data.AuditEvent WHERE workspaceId = ?", workspaceId)
}

/// A column of a release, a packing task or an operation of the base workspace.
ClassMethod Column(column As %String, releaseId As %String) As %String
{
	Quit ..Value("SELECT "_column_" FROM Contrast_Data.Release WHERE workspaceId = ? AND id = ?", ..#WS, releaseId)
}

ClassMethod Task(column As %String, taskId As %String) As %String
{
	Quit ..Value("SELECT "_column_" FROM Contrast_Data.PackingTask WHERE workspaceId = ? AND id = ?", ..#WS, taskId)
}

ClassMethod Operation(column As %String, operationId As %String) As %String
{
	Quit ..Value("SELECT "_column_" FROM Contrast_Data.Operation WHERE workspaceId = ? AND id = ?", ..#WS, operationId)
}

/// The state an <code>invalid_state</code> answer names, or "".
ClassMethod State(answer) As %String
{
	Quit $Select($IsObject(answer) && $IsObject(answer.details): answer.details.state, 1: "")
}

ClassMethod PutSetting(name As %String, value As %String)
{
	Do ##class(Contrast.Test.API).PutSetting(name, value)
}

ClassMethod Ready(checks As %String, seconds As %Integer) As %Boolean
{
	Quit ##class(Contrast.Test.Release).Ready(checks, seconds, .failing)
}

ClassMethod Http(method As %String, path As %String, body = "", key As %String = "", ByRef extra, Output answer As %DynamicObject, Output headers, Output text As %String) As %Integer
{
	Quit ##class(Contrast.Test.Release).Http(method, path, body, key, .extra, .answer, .headers, .text)
}

ClassMethod NewKey() As %String
{
	Quit ##class(Contrast.Test.Release).NewKey()
}

ClassMethod Json(text As %String) As %DynamicAbstractObject
{
	Quit ##class(Contrast.Test.Release).Json(text)
}

ClassMethod Text(answer) As %String
{
	Quit ##class(Contrast.Test.Release).Text(answer)
}

ClassMethod Code(answer) As %String
{
	Quit ##class(Contrast.Test.Release).Code(answer)
}

ClassMethod Ws(column As %String) As %String
{
	Quit ##class(Contrast.Test.Release).Ws(column)
}

ClassMethod Value(sql As %String, args...) As %String
{
	Quit ##class(Contrast.Test.Release).Value(sql, args...)
}

ClassMethod Exec(sql As %String, args...)
{
	Do ##class(Contrast.Test.Release).Exec(sql, args...)
}

ClassMethod Audits(type As %String, objectId As %String = "") As %Integer
{
	Quit ##class(Contrast.Test.Release).Audits(type, objectId)
}

/// 1 when test mode is on, as these tests need; otherwise a failure says so.
Method InTestMode() As %Boolean
{
	Quit $$$AssertEquals(##class(Contrast.Setup).Setting("CONTRAST_TEST_MODE"), "1", "these tests run with CONTRAST_TEST_MODE 1")
}

/// Before each test: the settings it may change are saved, the hand-off worker is held, and the checks the routes ask
/// for are waited for.
Method OnBeforeOneTest(testname As %String) As %Status
{
	Set ..Saved = ##class(Contrast.Test.API).SaveSettings(..#SETTINGS)
	Set ..Held = ##class(Contrast.Test.Release).HoldWorker()
	Do ..Ready("data,python,plan", 30)
	Quit $$$OK
}

/// After each test: the production started again if a test left it stopped, the settings put back, the worker let go,
/// and a copied release of an earlier generation removed.
Method OnAfterOneTest(testname As %String) As %Status
{
	Try {
		Do ##class(Ens.Director).GetProductionStatus(.production, .state)
		If $Get(production) = "" Set production = $Parameter("Contrast.Stage.ProductLoop", "PRODUCTION")
		If $Get(state) '= 1 Do ##class(Ens.Director).StartProduction(production)
		Do ##class(Ens.Director).EnableConfigItem(..#ROLE, 1, 1)
	} Catch {
	}
	Do ##class(Contrast.Test.API).RestoreSettings(..Saved)
	Do ##class(Contrast.Test.Release).ReleaseWorker(..Held)
	Try {
		Do ..Exec("DELETE FROM Contrast_Data.Release WHERE workspaceId = ? AND id = ?", ..#WS, ..#OLDRELEASE)
	} Catch {
	}
	Quit $$$OK
}

}
