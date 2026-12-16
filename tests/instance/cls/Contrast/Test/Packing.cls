/// <p><b>In short.</b> Proves the packing process and its three hand-offs: creating the product's packing task,
/// starting it and withdrawing it. <code>scripts/checks/run.sh</code> runs each test method on the fixture its row of
/// the id table names. It never leaves its hand-off rows to the installed worker: the worker's item is held for each
/// test, and the rows are handled pass by pass through the worker's test hook.</p>
/// Instance tests of the packing process and its three hand-offs: creating the product's packing task, starting it and
/// withdrawing it.
/// <p>They run with <code>CONTRAST_TEST_MODE</code> 1 on an instance of their own in its first state, on the workflow
/// route, which they change: each releases orders of its own in the base workspace through the gateway, picked from
/// the plan in force, so they may run in any order. The hand-off worker's item is held for each test, so the rows are
/// handled only by the worker's test hook, called here pass by pass; the packing process and the product's worklist
/// run in the production as they do on a real install. The helpers that send requests through the gateway and read
/// rows are those of <class>Contrast.Test.Release</class>.</p>
Class Contrast.Test.Packing Extends %UnitTest.TestCase
{

/// The workspace the tests work on.
Parameter WS = "base";

/// The workflow operation of packing tasks.
Parameter ROLE = "ContrastPacking";

/// The packing process's item.
Parameter PROCESS = "Contrast.BP.PackingProcess";

/// The longest a test waits for a hand-off, in passes about a second apart.
Parameter PASSES = 40;

/// The settings a test changes, put back after it.
Parameter SETTINGS = "CONTRAST_PACKING_ROUTE,CONTRAST_HANDOFF_MAX_ATTEMPTS,CONTRAST_LOCK_WAIT_SECONDS,CONTRAST_WEB_PORT,CONTRAST_BIND_ADDRESS";

/// Whether this test disabled the hand-off worker.
Property Held As %Boolean [ InitialExpression = 0 ];

/// The settings as they were before the test.
Property Saved As %List;

/// The create hand-off sends the packing process its request while the hand-off worker's own item is disabled: the
/// request goes through the sender item, the row is delivered by passes of the worker's test hook and the packing task
/// is open.
Method TestSendWhileWorkerDisabled()
{
	If '..InTestMode() Quit
	Set state = ##class(Contrast.Stage.ProductLoop).ItemState("Contrast.BS.HandoffWorker")
	Do $$$AssertNotEquals(state, "running", "the hand-off worker's item is held (it reads "_state_")")
	If '..Approve(1, .releaseId, .taskId) Quit
	Set row = ..CreateRow(taskId)
	If '$$$AssertTrue(row '= "", "the approval queued the create hand-off") Quit
	If '$$$AssertTrue(..PassUntil(row, "delivered"), "the create hand-off is delivered (it reads "_..Row("state", row)_", "_..Row("lastError", row)_")") Quit
	Set route = ..Value("SELECT TOP 1 h.SourceConfigName||'>'||h.TargetConfigName FROM Ens.MessageHeader h, Contrast_BP.PackingRequest r WHERE h.MessageBodyClassName = 'Contrast.BP.PackingRequest' AND h.MessageBodyId = r.ID AND r.workspaceId = ? AND r.packingTaskId = ? ORDER BY h.ID DESC", ..#WS, taskId)
	Do $$$AssertEquals(route, "Contrast.BS.PackingSender>Contrast.BP.PackingProcess", "the request went from the sender item to the packing process")
	Do $$$AssertTrue(..TaskUntil(taskId, "open"), "the packing task is open (it reads "_..Task("state", taskId)_")")
	Do ..Cancel(releaseId)
}

/// A release's packing task is created in the product by its hand-off alone: the packing task is <code>open</code>
/// with one task of its subject in the packing role, offering <code>Started</code> and <code>Withdrawn</code>, whose
/// message is one line naming the release, its figures from the stored manifest and the address of its packing list.
/// The row is delivered with the task's id and the request it sent is recorded.
Method TestCreateOpensOneTask()
{
	If '..InTestMode() Quit
	If '..Approve(2, .releaseId, .taskId) Quit
	Set subject = ..Task("subject", taskId)
	Do $$$AssertEquals(..Task("state", taskId), "pending", "on the workflow route the packing task waits for its task")
	Do $$$AssertEquals(..Tasks(subject), 0, "no task has its subject before the hand-off runs")
	Set row = ..CreateRow(taskId)
	If '$$$AssertTrue(row '= "", "the approval queued the create hand-off") Quit
	Do $$$AssertEquals(..Row("state", row), "queued", "the create hand-off is queued")

	If '$$$AssertTrue(..PassUntil(row, "delivered"), "the create hand-off is delivered by passes of the worker's hook (it reads "_..Row("state", row)_", "_..Row("lastError", row)_")") Quit
	Do $$$AssertTrue(..TaskUntil(taskId, "open"), "the packing task is open (it reads "_..Task("state", taskId)_")")
	Do $$$AssertEquals(..Tasks(subject), 1, "one task has its subject")
	Set found = ##class(Contrast.Product.Workflow).FindOpenTask(subject)
	If '$$$AssertTrue(found '= "", "the task is open in the worklist") Quit
	Do $$$AssertEquals(..Row("productRef", row), found, "the row names the product's task")
	Do $$$AssertEquals(..Task("workflowTaskId", taskId), found, "the packing task names the product's task")
	Set result = ..Value("SELECT TOP 1 result FROM Contrast_Data.Operation WHERE workspaceId = ? AND kind = 'handoff' AND objectType = 'packing_task' AND objectId = ? ORDER BY ID", ..#WS, taskId)
	Do $$$AssertTrue(result [ ("""workflowTaskId"":"""_found_""""), "the approval's operation ended with the product's task, so the task was opened with its id (it reads "_result_")")
	Set status = ..Http("GET", "/releases/"_releaseId, "", "", , .answer)
	If $$$AssertEquals(status, 200, "GET /releases/"_releaseId_": "_..Text(answer)) {
		Do $$$AssertEquals(answer.release.packingTask.workflowTaskId, found, "and the release's read names it")
		Do $$$AssertEquals(answer.release.packingTask.%GetTypeOf("workflowTaskId"), "string", "as a string")
	}
	Set task = ##class(EnsLib.Workflow.TaskResponse).%OpenId(found, 0)
	If '$$$AssertTrue($IsObject(task), "the task opens") Quit
	Do $$$AssertEquals(task.%Actions, "Started,Withdrawn", "the task offers Started and Withdrawn")
	Do $$$AssertEquals(task.%RoleName, ..#ROLE, "the task went to the packing role (it reads "_task.%RoleName_")")

	Set manifest = ##class(Contrast.Test.Release).Manifest(taskId), totals = manifest.totals
	Set want = "Release "_releaseId_": "_..Counted(totals.orders, "order")_", "_..Counted(totals.baskets, "basket")_", "_..Counted(totals.units, "unit")_", "_..Counted(totals.lots, "lot")_". Packing list: http://localhost:"_##class(Contrast.Setup).Setting("CONTRAST_WEB_PORT")_"/contrast/#/releases/"_releaseId_"/packing"
	Set want = want_$Char(10)_"cid "_..Row("correlationId", row)
	Do $$$AssertEquals(task.%Message, want, "the task's message is the release's one line, then the correlation id as its last line (it reads: "_task.%Message_")")
	Do $$$AssertTrue(($Length(task.%Message) <= 2000) && ($Length(task.%Message, $Char(10)) = 2), "the message is two lines within the worklist's 2,000 characters")
	Do $$$AssertNotTrue(task.%Message [ manifest.orders.%Get(0).orderId, "the message does not carry the manifest's orders")

	Set record = ##class(%DynamicObject).%FromJSON(..Row("payload", row)).send
	Do $$$AssertTrue($IsObject(record) && (record.%GetTypeOf("sessionId") = "number") && (record.requestId '= ""), "the row's record names the request and its session (it reads "_$Select($IsObject(record): record.%ToJSON(), 1: "none")_")")
	Do $$$AssertEquals(..Requests(taskId), 1, "one request was sent for the packing task")
	Do $$$AssertNotTrue(##class(Contrast.Handoff.PackingTaskCreate).InFlight(..#WS, ..Ws("generation"), taskId), "its session is no longer in flight once the task is recorded")
	Do ..Cancel(releaseId)
}

/// Once the task is created nothing sends again: later passes leave the row delivered with one request and one task,
/// and the create handler run again on the row answers <code>done</code> with the same task and sends nothing.
Method TestSecondPassSendsNothing()
{
	If '..InTestMode() Quit
	If '..Created(1, .releaseId, .taskId, .found) Quit
	Set row = ..CreateRow(taskId), subject = ..Task("subject", taskId)
	Do ..Pass()
	Do ..Pass()
	Do $$$AssertEquals(..Requests(taskId), 1, "later passes send no second request")
	Do $$$AssertEquals(..Tasks(subject), 1, "and the worklist still holds one task of its subject")
	Do $$$AssertEquals(..Row("state", row), "delivered", "the row stays delivered")
	Set handoff = ..Claimed(row)
	Set answer = ##class(Contrast.Handoff.PackingTaskCreate).Run(handoff, .ref, .message)
	Kill handoff
	Do ..Restore(row, "delivered")
	Do $$$AssertEquals(answer, "done", "the handler run again answers done ("_message_")")
	Do $$$AssertEquals(ref, found, "with the task it created")
	Do $$$AssertEquals(..Requests(taskId), 1, "and sends nothing")
	Do ..Cancel(releaseId)
}

/// The packing process's call after the send waits a moment for the product's task: when the worklist shows the task
/// only about half a second after the call starts, the packing task still opens with the task's id, and the approval's
/// operation ends naming it.
Method TestCreatedWaitsForTask()
{
	If '..InTestMode() Quit
	If '..Created(1, .first, .firstTask, .found) Quit
	If '..Approve(1, .releaseId, .taskId) Quit
	Set subject = ..Task("subject", taskId)
	Do $$$AssertEquals(..Task("state", taskId), "pending", "the second packing task waits for its task")
	// The second packing task takes the first one's subject half a second after the call starts, as if its own task
	// appeared in the worklist then.
	Job ##class(Contrast.Test.Packing).LateSubject(taskId, ..Task("subject", firstTask), $Job)
	If '$$$AssertEquals($System.Event.Wait("", 10), 1, "the job that gives the subject late has started") Quit
	Set answer = ##class(Contrast.Release).PackingTaskCreated(..#WS, ..Ws("generation"), taskId)
	Do ..Exec("UPDATE Contrast_Data.PackingTask SET subject = ? WHERE workspaceId = ? AND id = ?", subject, ..#WS, taskId)
	Do $$$AssertEquals(answer, "go", "the call answers go")
	Do $$$AssertEquals(..Task("state", taskId), "open", "the packing task is open")
	Do $$$AssertEquals(..Task("workflowTaskId", taskId), found, "with the task the worklist showed late")
	Set result = ..Value("SELECT TOP 1 result FROM Contrast_Data.Operation WHERE workspaceId = ? AND kind = 'handoff' AND objectType = 'packing_task' AND objectId = ? ORDER BY ID", ..#WS, taskId)
	Do $$$AssertTrue(result [ ("""workflowTaskId"":"""_found_""""), "and the approval's operation ended naming it (it reads "_result_")")
	// The second packing task is put back as it was, so its cancel withdraws nothing of the first one's task.
	Do ..Exec("UPDATE Contrast_Data.PackingTask SET state = 'pending', workflowTaskId = NULL, openedAt = NULL WHERE workspaceId = ? AND id = ?", ..#WS, taskId)
	Do ..Cancel(releaseId)
	Do ..Cancel(first)
}

/// A packing task opened before the worklist showed its task gets the task's id from the create hand-off's next pass:
/// with the id cleared, the handler run on the row answers <code>done</code> with the task and stores its id on the
/// packing task; while the workspace lock is held elsewhere it waits and stores nothing.
Method TestCreatePassStoresTaskId()
{
	If '..InTestMode() Quit
	If '..Created(1, .releaseId, .taskId, .found) Quit
	Set row = ..CreateRow(taskId)
	Do ..Exec("UPDATE Contrast_Data.PackingTask SET workflowTaskId = NULL WHERE workspaceId = ? AND id = ?", ..#WS, taskId)
	Do $$$AssertEquals(..Task("workflowTaskId", taskId), "", "the packing task's id is cleared, as when it was opened before the worklist showed the task")
	Do ##class(Contrast.Test.API).PutSetting("CONTRAST_LOCK_WAIT_SECONDS", 1)
	Job ##class(Contrast.Test.API).HoldLock(..#WS, 10, $Job)
	If '$$$AssertEquals($System.Event.Wait("", 10), 1, "another process holds the workspace lock") Quit
	Set handoff = ..Claimed(row)
	Set answer = ##class(Contrast.Handoff.PackingTaskCreate).Run(handoff, , .message)
	Kill handoff
	Do ..Restore(row, "delivered")
	Do $$$AssertEquals(answer, "not_yet", "while the lock is held the handler waits ("_message_")")
	Do $$$AssertEquals(..Task("workflowTaskId", taskId), "", "and stores nothing")
	If '$$$AssertEquals($System.Event.Wait("", 30), 1, "the lock is let go") Quit
	Set handoff = ..Claimed(row)
	Set answer = ##class(Contrast.Handoff.PackingTaskCreate).Run(handoff, .ref, .message)
	Kill handoff
	Do ..Restore(row, "delivered")
	Do $$$AssertEquals(answer, "done", "the handler run on the row answers done ("_message_")")
	Do $$$AssertEquals(ref, found, "with the product's task")
	Do $$$AssertEquals(..Task("workflowTaskId", taskId), found, "and the packing task now names it")
	Do $$$AssertEquals(..Task("state", taskId), "open", "and stays open")
	Do $$$AssertEquals(..Requests(taskId), 1, "nothing was sent again")
	Do ..Cancel(releaseId)
}

/// A retry finds the request already sent by the packing task's key and does not send again, even when the row's
/// record lost the session, as after a stop between the send and the record: the handler run on the row sends once,
/// then, with the record's session cleared, finds the same session from the request of the packing task and answers
/// without a second send. Passes then deliver the row with one request and one task.
Method TestRetryFindsSessionByKey()
{
	If '..InTestMode() Quit
	If '..Approve(1, .releaseId, .taskId) Quit
	Set row = ..CreateRow(taskId), subject = ..Task("subject", taskId)
	Set handoff = ..Claimed(row)
	Set answer = ##class(Contrast.Handoff.PackingTaskCreate).Run(handoff, , .message)
	Kill handoff
	Do $$$AssertEquals(answer, "not_yet", "the first run sends and waits ("_message_")")
	Do $$$AssertEquals(..Requests(taskId), 1, "one request was sent")
	Set payload = ##class(%DynamicObject).%FromJSON(..Row("payload", row))
	If '$$$AssertTrue($IsObject(payload.send) && (payload.send.%GetTypeOf("sessionId") = "number"), "the record names the session (it reads "_payload.%ToJSON()_")") Quit
	Set session = payload.send.sessionId
	Do payload.send.%Set("sessionId", "", "null")
	Do ..Exec("UPDATE Contrast_Data.Handoff SET payload = ? WHERE ID = ?", payload.%ToJSON(), row)
	Set handoff = ##class(Contrast.Data.Handoff).KeyIdxOpen(..#WS, row, 0)
	Set answer = ##class(Contrast.Handoff.PackingTaskCreate).Run(handoff, , .message)
	Kill handoff
	Do $$$AssertTrue((answer = "not_yet") || (answer = "done"), "the retry waits for the session it finds, or finds the task (it answers "_answer_": "_message_")")
	Do $$$AssertEquals(..Requests(taskId), 1, "the retry sent no second request")
	Do ##class(Contrast.Handoff.PackingTaskCreate).InFlight(..#WS, ..Ws("generation"), taskId, .again)
	Do $$$AssertEquals(again, session, "the session is found by the packing task's request")
	Do ..Restore(row, "queued")
	If '$$$AssertTrue(..PassUntil(row, "delivered"), "passes deliver the row (it reads "_..Row("state", row)_", "_..Row("lastError", row)_")") Quit
	Do $$$AssertEquals(..Requests(taskId), 1, "still one request")
	Do $$$AssertEquals(..Tasks(subject), 1, "and one task of its subject")
	Do ..Cancel(releaseId)
}

/// An open packing task whose task the worklist has not shown yet waits for its id: with the id cleared and the subject
/// changed so no task is found, the handler on the workflow route answers <code>not_yet</code>, also with its first
/// "not yet" 55 seconds back; with it 61 seconds back it answers <code>done</code> without an id, and on the table
/// route at once. Both reads of the release carry the installation's packing route. Once the worklist shows the task
/// (the subject put back), the handler answers <code>done</code> with the task and stores its id.
Method TestOpenWaitsForTaskId()
{
	If '..InTestMode() Quit
	If '..Created(1, .releaseId, .taskId, .found) Quit
	Set row = ..CreateRow(taskId), subject = ..Task("subject", taskId)
	// As when the packing task was opened before the worklist showed its task: no id stored, none found by the subject.
	Do ..Exec("UPDATE Contrast_Data.PackingTask SET workflowTaskId = NULL, subject = ? WHERE workspaceId = ? AND id = ?", subject_" (not shown yet)", ..#WS, taskId)
	Do $$$AssertEquals(..RunOn(row, .ref, .message)_" '"_ref_"'", "not_yet ''", "on the workflow route the open packing task waits for its task's id ("_message_")")
	Do ..Exec("UPDATE Contrast_Data.Handoff SET firstNotYetAt = ? WHERE ID = ?", ..Ago(55), row)
	Do $$$AssertEquals(..RunOn(row, .ref, .message)_" '"_ref_"'", "not_yet ''", "55 seconds after its first not yet it still waits ("_message_")")
	Do ..Exec("UPDATE Contrast_Data.Handoff SET firstNotYetAt = ? WHERE ID = ?", ..Ago(61), row)
	Do $$$AssertEquals(..RunOn(row, .ref, .message)_" '"_ref_"'", "done ''", "61 seconds after its first not yet the row is delivered without an id ("_message_")")
	Do ..Exec("UPDATE Contrast_Data.Handoff SET firstNotYetAt = NULL WHERE ID = ?", row)
	Do ##class(Contrast.Test.API).PutSetting("CONTRAST_PACKING_ROUTE", "table")
	Do $$$AssertEquals(..RunOn(row, .ref, .message)_" '"_ref_"'", "done ''", "on the table route it waits for nothing ("_message_")")
	Do ..ProductTaskIn("/releases/"_releaseId, releaseId, .one)
	Do ..ProductTaskIn("/releases?limit=200", releaseId, .listed)
	Do $$$AssertEquals(one.route_" "_listed.route, "table table", "both reads carry the table route")
	Do ##class(Contrast.Test.API).PutSetting("CONTRAST_PACKING_ROUTE", "workflow")
	Do ..ProductTaskIn("/releases/"_releaseId, releaseId, .one)
	Do ..ProductTaskIn("/releases?limit=200", releaseId, .listed)
	Do $$$AssertEquals(one.route_" "_listed.route, "workflow workflow", "and then the workflow route")
	Do $$$AssertEquals(one.state_" "_one.%GetTypeOf("workflowTaskId"), "open null", "with the packing task open and no task id yet")
	Do ..Exec("UPDATE Contrast_Data.PackingTask SET subject = ? WHERE workspaceId = ? AND id = ?", subject, ..#WS, taskId)
	Do $$$AssertEquals(..RunOn(row, .ref, .message)_" "_ref, "done "_found, "once the worklist shows the task the row is delivered with it ("_message_")")
	Do $$$AssertEquals(..Task("workflowTaskId", taskId), found, "and the packing task names it")
	Do ..Cancel(releaseId)
}

/// A task the product holds for a packing task that was never recorded is recorded by the create hand-off, while the
/// packing process still waits for its answer: the packing task is put back to <code>pending</code> with no id and the
/// approval's operation waiting, as when the process gave up its call with the task already in the worklist. The
/// handler run on the row answers <code>done</code> with that task, the packing task is open with its id, the
/// approval's operation succeeded and nothing was sent again; "Mark packing started" then starts it.
Method TestUnrecordedTaskOpened()
{
	If '..InTestMode() Quit
	If '..Unrecorded(.releaseId, .taskId, .found, .row, .approval) Quit
	Do $$$AssertEquals(..ReadState(releaseId), "pending", "the release reads pending while the product holds its task")
	Do $$$AssertEquals(..RunOn(row, .ref, .message)_" "_ref, "done "_found, "the create handler records the task the worklist holds ("_message_")")
	Do $$$AssertEquals(..Task("state", taskId)_" "_..Task("workflowTaskId", taskId), "open "_found, "the packing task is open with its task")
	Do $$$AssertEquals(..Value("SELECT state FROM Contrast_Data.Operation WHERE workspaceId = ? AND id = ?", ..#WS, approval), "succeeded", "the approval's operation succeeded")
	Do $$$AssertEquals(..Requests(taskId)_" "_..Tasks(..Task("subject", taskId)), "1 1", "one request and one task: nothing was sent again")
	Do $$$AssertEquals(..ReadState(releaseId), "open", "the release reads open")
	Do ..StartsPacking(releaseId, taskId, found)
}

/// A task that exists but was never recorded, once its process has ended, is recovered by "Send again": the packing
/// task is put back to <code>pending</code> with no id, the approval's operation waiting, and the create row failed
/// with a record naming a session that has ended, so the release reads <code>failed</code>. The send answers with the
/// approval's operation; passes deliver the row by recording the task the worklist holds, with no second request, the
/// operation succeeds, the release reads <code>open</code>, and "Mark packing started" starts it.
Method TestSendOpensUnrecordedTask()
{
	If '..InTestMode() Quit
	If '..Unrecorded(.releaseId, .taskId, .found, .row, .approval) Quit
	Set payload = ##class(%DynamicObject).%FromJSON(..Row("payload", row))
	If '$$$AssertEquals(payload.%GetTypeOf("send"), "object", "the row keeps the record of its send") Quit
	// A session that no longer exists: its request is in no queue and no process of it runs.
	Do payload.send.%Set("sessionId", 999999999, "number")
	Do ..Exec("UPDATE Contrast_Data.Handoff SET state = 'failed', lastError = 'session ended', payload = ? WHERE ID = ?", payload.%ToJSON(), row)
	Do $$$AssertEquals(##class(Contrast.Handoff.PackingTaskCreate).InFlight(..#WS, ..Ws("generation"), taskId), 0, "nothing of the packing task is in flight")
	Do $$$AssertEquals(..ReadState(releaseId), "failed", "so the release reads failed")
	Set status = ..Http("POST", "/releases/"_releaseId_"/packing/send", "", ..NewKey(), , .answer)
	If '$$$AssertEquals(status, 202, "the packing task is sent again: "_..Text(answer)) Quit
	Do $$$AssertEquals(answer.operation.operationId_" "_answer.operation.state, approval_" pending", "with the approval's own operation, still waiting")
	If '$$$AssertTrue(..PassUntil(row, "delivered"), "passes deliver the create row (it reads "_..Row("state", row)_", "_..Row("lastError", row)_")") Quit
	Do $$$AssertEquals(..Row("productRef", row), found, "naming the task the worklist holds")
	Do $$$AssertEquals(..Task("state", taskId)_" "_..Task("workflowTaskId", taskId), "open "_found, "the packing task is open with that task")
	Do $$$AssertEquals(..Value("SELECT state FROM Contrast_Data.Operation WHERE workspaceId = ? AND id = ?", ..#WS, approval), "succeeded", "the approval's operation succeeded")
	Do $$$AssertEquals(..Requests(taskId)_" "_..Tasks(..Task("subject", taskId)), "1 1", "one request and one task: nothing was sent again")
	Do $$$AssertEquals(..ReadState(releaseId), "open", "the release reads open")
	Do ..StartsPacking(releaseId, taskId, found)
}

/// A call of the packing process given up after its ten tries is told apart from a refusal: with the workspace lock
/// held elsewhere for longer than the tries take, the process's call that records the sent task answers
/// <code>retry</code>, not <code>stop</code>, and the packing task stays <code>pending</code>; once the lock is free the
/// same call opens it. After the release is cancelled the call is refused with <code>stop</code>.
Method TestGivenUpCallIsNotRefusal()
{
	If '..InTestMode() Quit
	If '..Unrecorded(.releaseId, .taskId, .found, .row, .approval) Quit
	Set request = ##class(Contrast.BP.PackingRequest).%New()
	Set request.workspaceId = ..#WS, request.generation = ..Ws("generation"), request.packingTaskId = taskId
	Do ##class(Contrast.Test.API).PutSetting("CONTRAST_LOCK_WAIT_SECONDS", 1)
	Job ##class(Contrast.Test.API).HoldLock(..#WS, 40, $Job)
	If '$$$AssertEquals($System.Event.Wait("", 10), 1, "another process holds the workspace lock") Quit
	Set answer = ##class(Contrast.BP.PackingProcess).Ask("PackingTaskCreated", request)
	Do $$$AssertEquals(answer, "retry", "the call given up after its tries answers retry, not stop")
	Do $$$AssertEquals(..Task("state", taskId), "pending", "and the packing task stays pending")
	If '$$$AssertEquals($System.Event.Wait("", 45), 1, "the lock is let go") Quit
	Do $$$AssertEquals(##class(Contrast.BP.PackingProcess).Ask("PackingTaskCreated", request), "go", "once the lock is free the call answers go")
	Do $$$AssertEquals(..Task("state", taskId)_" "_..Task("workflowTaskId", taskId), "open "_found, "and the packing task is open with its task")
	Do ..Cancel(releaseId)
	Do ..Exec("UPDATE Contrast_Data.PackingTask SET state = 'pending' WHERE workspaceId = ? AND id = ?", ..#WS, taskId)
	Do $$$AssertEquals(##class(Contrast.BP.PackingProcess).Ask("PackingTaskCreated", request), "stop", "for a cancelled release the call is refused with stop")
	Do ..Exec("UPDATE Contrast_Data.PackingTask SET state = 'cancelled' WHERE workspaceId = ? AND id = ?", ..#WS, taskId)
}

/// A packing process whose call that records the sent task was given up still records a <code>Started</code> answer
/// itself. A slow task sent just before keeps the workflow operation busy for five seconds, so the process's call
/// waits for the worklist and then meets the workspace lock, which another process takes as soon as the packing task's
/// request reaches the workflow operation and holds until the process has given the call up. The packing task is then
/// still <code>pending</code>. The product's task is answered <code>Started</code> in the worklist, with no start
/// route and no start hand-off, and the process's own call opens and starts the packing task with the task's id; the
/// create row is then delivered with it.
Method TestGivenUpCallStillStarts()
{
	If '..InTestMode() Quit
	// The worker's own passes would record the task as soon as the lock is free, so its item must be held: a hold
	// asked for while the production is still being updated by the test before is asked for again.
	For try = 1:1:15 {
		Set state = ##class(Contrast.Stage.ProductLoop).ItemState("Contrast.BS.HandoffWorker"), alive = ..WorkerJob()
		Quit:(state'="running")&&'alive
		If '..Held Set ..Held = ##class(Contrast.Test.Release).HoldWorker()
		Hang 1
	}
	If '$$$AssertEquals(state_" "_alive, "disabled 0", "the hand-off worker's item is held, with no job of it left") Quit
	If '..Approve(1, .releaseId, .taskId) Quit
	Set row = ..CreateRow(taskId), slow = "Contrast.Test.SlowPackingTask", slowSubject = "slow task "_$Job_" "_$ZTimeStamp
	If '$$$AssertTrue(row '= "", "the approval queued the create hand-off") Quit
	Try {
		If '$$$AssertStatusOK(..SlowHandler(slow), "a task handler that keeps the workflow operation busy is compiled") Quit
		Do ##class(Contrast.Test.API).PutSetting("CONTRAST_LOCK_WAIT_SECONDS", 1)
		Set headers = +..Value("SELECT MAX(ID) FROM Ens.MessageHeader"), lines = +..Value("SELECT MAX(ID) FROM Ens_Util.Log")
		Job ##class(Contrast.Test.Packing).HoldUntilGivenUp(..#WS, taskId, headers, lines, $Job)
		If '$$$AssertEquals($ListGet($System.Event.WaitMsg("", 10), 2), "waiting", "the job that takes the lock waits for the request") Quit
		If '$$$AssertStatusOK(..SendSlow(slow, slowSubject), "the slow task is sent to the workflow operation") Quit
		// The handler is run once by the test itself: a pass of the worker's hook would keep passing while the lock is
		// held, and record the task the moment it is free.
		Do $$$AssertEquals(..RunOn(row, .ref, .message), "not_yet", "the create handler sends the packing process its request ("_message_")")
		Set outcome = $ListGet($System.Event.WaitMsg("", 150), 2)
		If '$$$AssertEquals(outcome, "given up", "the lock was held from the task's request until the process gave its call up") Quit
		Do $$$AssertEquals(..Task("state", taskId), "pending", "so the packing task is still pending")
		Set subject = ..Task("subject", taskId), found = ""
		For try = 1:1:20 {
			Set found = ##class(Contrast.Product.Workflow).FindOpenTask(subject)
			Quit:found'=""
			Hang 0.5
		}
		If '$$$AssertTrue(found '= "", "the product's task is in the worklist") Quit
		If '$$$AssertStatusOK(##class(Contrast.Product.Workflow).Complete(found, "Started", "contrast_packer"), "the task is answered Started in the worklist") Quit
		Do $$$AssertTrue(..TaskUntil(taskId, "started"), "the process records the answer: the packing task is started (it reads "_..Task("state", taskId)_")")
		Do $$$AssertEquals(..Task("workflowTaskId", taskId), found, "with the product's task")
		Do $$$AssertEquals(+..Value("SELECT COUNT(*) FROM Contrast_Data.Handoff WHERE workspaceId = ? AND kind = 'packing_task_start' AND objectId = ?", ..#WS, taskId), 0, "with no start hand-off")
		Do $$$AssertEquals(..ReadState(releaseId), "started", "the release reads started")
		If '$$$AssertTrue(..PassUntil(row, "delivered"), "the create row is delivered (it reads "_..Row("state", row)_", "_..Row("lastError", row)_")") Quit
		Do $$$AssertEquals(..Row("productRef", row), found, "naming the task")
	} Catch ex {
		Do $$$AssertFailure("TestGivenUpCallStillStarts raised "_ex.DisplayString())
	}
	Try {
		Set slowTask = ##class(Contrast.Product.Workflow).FindOpenTask(slowSubject, "", 1)
		If slowTask '= "" {
			Do ##class(Contrast.Product.Workflow).Complete(slowTask, "Withdrawn", "contrast_packer")
			Do ##class(EnsLib.Workflow.TaskResponse).%DeleteId(slowTask)
		}
	} Catch {
	}
	If ##class(%Dictionary.ClassDefinition).%ExistsId(slow) Do $System.OBJ.Delete(slow, "-d")
}

/// The create hand-off gives the task it found to a packing task the process opened without it a moment before: with
/// the packing task open, its id cleared and the product's task in the worklist, as when the process's call opened it
/// between the handler's read and the handler's own call, the handler's recording answers <code>done</code> with the
/// task, and the packing task names it.
Method TestRecordedGivesIdToOpenedTask()
{
	If '..InTestMode() Quit
	If '..Created(1, .releaseId, .taskId, .found) Quit
	Set row = ..CreateRow(taskId)
	Do ..Exec("UPDATE Contrast_Data.PackingTask SET workflowTaskId = NULL WHERE workspaceId = ? AND id = ?", ..#WS, taskId)
	Set handoff = ..Claimed(row)
	Set answer = ##class(Contrast.Handoff.PackingTaskCreate).Recorded(handoff, found, .ref, .message)
	Kill handoff
	Do ..Restore(row, "delivered")
	Do $$$AssertEquals(answer_" "_ref, "done "_found, "the recording answers done with the task ("_message_")")
	Do $$$AssertEquals(..Task("state", taskId)_" "_..Task("workflowTaskId", taskId), "open "_found, "and the open packing task names it")
	Do ..Cancel(releaseId)
}

/// A packing task created and then put back as never recorded: its task is open in the worklist, the packing task is
/// <code>pending</code> with no id, and the approval's operation waits again. <var>found</var> is the product's task,
/// <var>row</var> the create row, <var>approval</var> the approval's operation. 0 with a failure.
Method Unrecorded(Output releaseId As %String, Output taskId As %String, Output found As %String, Output row As %String, Output approval As %String) As %Boolean
{
	Set row = "", approval = ""
	If '..Created(1, .releaseId, .taskId, .found) Quit 0
	Set row = ..CreateRow(taskId)
	Set approval = ..Value("SELECT TOP 1 id FROM Contrast_Data.Operation WHERE workspaceId = ? AND objectType = 'packing_task' AND objectId = ? ORDER BY %ID", ..#WS, taskId)
	Do ..Exec("UPDATE Contrast_Data.PackingTask SET state = 'pending', workflowTaskId = NULL, openedAt = NULL WHERE workspaceId = ? AND id = ?", ..#WS, taskId)
	Do ..Exec("UPDATE Contrast_Data.Operation SET state = 'pending', result = NULL, endedAt = NULL WHERE workspaceId = ? AND id = ?", ..#WS, approval)
	Quit $$$AssertEquals(##class(Contrast.Product.Workflow).FindOpenTask(..Task("subject", taskId)), found, "the product's task is open in the worklist, never recorded")
}

/// "Mark packing started" on release <var>releaseId</var>: the start is accepted, its hand-off is delivered with the
/// product's task <var>found</var>, and the packing task is started.
Method StartsPacking(releaseId As %String, taskId As %String, found As %String)
{
	Set status = ..Http("POST", "/releases/"_releaseId_"/packing/start", "", ..NewKey(), , .answer)
	If '$$$AssertEquals(status, 202, "Mark packing started is accepted: "_..Text(answer)) Quit
	Set start = ..Value("SELECT TOP 1 ID FROM Contrast_Data.Handoff WHERE workspaceId = ? AND kind = 'packing_task_start' AND objectId = ? ORDER BY ID DESC", ..#WS, taskId)
	If '$$$AssertTrue(..PassUntil(start, "delivered"), "its hand-off is delivered (it reads "_..Row("state", start)_", "_..Row("lastError", start)_")") Quit
	Do $$$AssertEquals(..Task("state", taskId)_" "_..Row("productRef", start), "started "_found, "and packing started with the product's task")
}

/// Runs the create handler once on hand-off row <var>row</var> under a claim of the test's own and puts the row back
/// as it was; answers what the handler answered.
Method RunOn(row As %String, Output ref As %String, Output message As %String) As %String
{
	Set was = ..Row("state", row), ref = "", message = ""
	Set handoff = ..Claimed(row)
	Set answer = ##class(Contrast.Handoff.PackingTaskCreate).Run(handoff, .ref, .message)
	Kill handoff
	Do ..Restore(row, was)
	Quit answer
}

/// The start route's hand-off answers the open task Started as the packer: the row is delivered with the task's id, the
/// packing process records the start, so the packing task is started with the task's id, and the task reads Started.
Method TestStartOnce()
{
	If '..InTestMode() Quit
	If '..Created(1, .releaseId, .taskId, .found) Quit
	Set status = ..Http("POST", "/releases/"_releaseId_"/packing/start", "", ..NewKey(), , .answer)
	If '$$$AssertEquals(status, 202, "the start is accepted: "_..Text(answer)) Quit
	Set row = ..Value("SELECT TOP 1 ID FROM Contrast_Data.Handoff WHERE workspaceId = ? AND kind = 'packing_task_start' AND objectId = ? ORDER BY ID DESC", ..#WS, taskId)
	If '$$$AssertTrue(row '= "", "the start queued its hand-off") Quit
	If '$$$AssertTrue(..PassUntil(row, "delivered"), "the start hand-off is delivered (it reads "_..Row("state", row)_", "_..Row("lastError", row)_")") Quit
	Do $$$AssertEquals(..Row("productRef", row), found, "the row names the task it started")
	Do $$$AssertTrue(..TaskUntil(taskId, "started"), "the packing process records the start (the packing task reads "_..Task("state", taskId)_")")
	Do $$$AssertEquals(..Task("workflowTaskId", taskId), found, "the packing task names the product's task")
	Do $$$AssertEquals(##class(Contrast.Product.Workflow).Action(found), "Started", "the task was answered Started")
	Do $$$AssertEquals(##class(Contrast.Product.Workflow).FindOpenTask(..Task("subject", taskId)), "", "no task of its subject is open any more")
	Do ..Pass()
	Do $$$AssertEquals(..Row("state", row), "delivered", "a later pass leaves the start delivered")
}

/// The cancel route's hand-off withdraws the open task its process waits on: the row is delivered with the task's id,
/// the task reads Withdrawn and is no longer open, the packing task stays cancelled and nothing records a start.
Method TestCancelWithdrawsOpenTask()
{
	If '..InTestMode() Quit
	If '..Created(1, .releaseId, .taskId, .found) Quit
	Do $$$AssertTrue(##class(Contrast.Product.Workflow).Awaited(found), "the packing process waits on the task")
	Set status = ..Http("POST", "/releases/"_releaseId_"/cancel", {}, ..NewKey(), , .answer)
	If '$$$AssertTrue((status = 200) || (status = 202), "the cancel is accepted (it answers "_status_": "_..Text(answer)_")") Quit
	Do $$$AssertEquals(..Task("state", taskId), "cancelled", "the packing task is cancelled")
	Set row = ..Value("SELECT TOP 1 ID FROM Contrast_Data.Handoff WHERE workspaceId = ? AND kind = 'packing_task_cancel' AND objectId = ? ORDER BY ID DESC", ..#WS, taskId)
	If '$$$AssertTrue(row '= "", "the cancel queued its hand-off") Quit
	If '$$$AssertTrue(..PassUntil(row, "delivered"), "the cancel hand-off is delivered (it reads "_..Row("state", row)_", "_..Row("lastError", row)_")") Quit
	Do $$$AssertEquals(..Row("productRef", row), found, "the row names the task it withdrew")
	Do $$$AssertEquals(##class(Contrast.Product.Workflow).Action(found), "Withdrawn", "the task was answered Withdrawn")
	Do $$$AssertEquals(##class(Contrast.Product.Workflow).FindOpenTask(..Task("subject", taskId)), "", "no task of its subject is open")
	Hang 2
	Do $$$AssertNotTrue(##class(Contrast.Product.Workflow).Awaited(found), "the packing process no longer waits")
	Do $$$AssertEquals(..Task("state", taskId), "cancelled", "the packing task stays cancelled")
	Do $$$AssertEquals(..Task("startedAt", taskId), "", "nothing recorded a start")
}

/// A start whose task was lost is answered failed, never done: with the task answered Withdrawn outside Contrast the
/// start row counts a failed attempt naming the answer, and with no task left of the subject while the creation has
/// ended the start handler answers failed too. Nothing records a start.
Method TestStartAnswersFailedWhenTaskLost()
{
	If '..InTestMode() Quit
	If '..Created(1, .releaseId, .taskId, .found) Quit
	If '$$$AssertStatusOK(##class(Contrast.Product.Workflow).Complete(found, "Withdrawn", "contrast_packer"), "the task is answered Withdrawn outside Contrast") Quit
	Hang 2
	Set status = ..Http("POST", "/releases/"_releaseId_"/packing/start", "", ..NewKey(), , .answer)
	If '$$$AssertEquals(status, 202, "the start is accepted: "_..Text(answer)) Quit
	Set row = ..Value("SELECT TOP 1 ID FROM Contrast_Data.Handoff WHERE workspaceId = ? AND kind = 'packing_task_start' AND objectId = ? ORDER BY ID DESC", ..#WS, taskId)
	If '$$$AssertTrue(row '= "", "the start queued its hand-off") Quit
	Do $$$AssertTrue(..FailedOnce(row), "the start hand-off counts a failed attempt (it reads "_..Row("state", row)_", attempts "_..Row("attempts", row)_")")
	Do $$$AssertTrue(..Row("lastError", row) [ "answered Withdrawn", "with a message naming the answer: "_..Row("lastError", row))
	Do $$$AssertNotEquals(..Row("state", row), "delivered", "the start is not taken as done")
	// The task lost altogether: no task has the packing task's subject any more.
	Do ..Exec("UPDATE Contrast_Data.PackingTask SET subject = subject||' (lost)' WHERE workspaceId = ? AND id = ?", ..#WS, taskId)
	Set handoff = ##class(Contrast.Data.Handoff).KeyIdxOpen(..#WS, row, 0)
	Set answer = ##class(Contrast.Handoff.PackingTaskStart).Run(handoff, .ref, .message)
	Kill handoff
	Do $$$AssertEquals(answer, "failed", "with no task of the subject and the creation ended the start fails (it answers "_answer_": "_message_")")
	Do $$$AssertTrue(message [ "no task has the subject", "with a message that says so: "_message)
	Do $$$AssertEquals(ref, "", "and names no task")
	Do $$$AssertNotEquals(..Task("state", taskId), "started", "nothing recorded a start")
	Do ..Cancel(releaseId)
}

/// A cancel run while the creation is in flight waits for it. With the packing process's item held, the create
/// handler's request stays queued: the cancel handler answers <code>not_yet</code>, the release is cancelled, and
/// passes leave the cancel row undelivered while the request waits. Once the process runs again the creation ends and
/// passes deliver the cancel row with no task of the subject left open, so a task that arrives late is withdrawn too.
Method TestCancelWaitsForCreationInFlight()
{
	If '..InTestMode() Quit
	If '..Approve(1, .releaseId, .taskId) Quit
	Set row = ..CreateRow(taskId), subject = ..Task("subject", taskId)
	If '$$$AssertStatusOK(##class(Ens.Director).EnableConfigItem(..#PROCESS, 0, 1), "the packing process's item is held") Quit
	Try {
		Set handoff = ..Claimed(row)
		Set answer = ##class(Contrast.Handoff.PackingTaskCreate).Run(handoff, , .message)
		Set cancel = ##class(Contrast.Data.Handoff).%New()
		Set cancel.workspaceId = handoff.workspaceId, cancel.generation = handoff.generation, cancel.objectId = taskId, cancel.kind = "packing_task_cancel"
		Kill handoff
		Do $$$AssertEquals(answer, "not_yet", "the create handler sent and waits ("_message_")")
		Do $$$AssertEquals(##class(Contrast.Handoff.PackingTaskCancel).Run(cancel, , .why), "not_yet", "the cancel waits while the request is queued ("_why_")")
		Kill cancel
		Do ..Restore(row, "queued")
		Set status = ..Http("POST", "/releases/"_releaseId_"/cancel", {}, ..NewKey(), , .reply)
		If '$$$AssertTrue((status = 200) || (status = 202), "the cancel is accepted (it answers "_status_": "_..Text(reply)_")") Quit
		Set crow = ..Value("SELECT TOP 1 ID FROM Contrast_Data.Handoff WHERE workspaceId = ? AND kind = 'packing_task_cancel' AND objectId = ? ORDER BY ID DESC", ..#WS, taskId)
		If '$$$AssertTrue(crow '= "", "the cancel queued its hand-off") Quit
		Do ..Pass()
		Do ..Pass()
		Do $$$AssertNotEquals(..Row("state", crow), "delivered", "the cancel row is not delivered while the creation is in flight")
	} Catch ex {
		Do $$$AssertStatusOK(ex.AsStatus(), "the test ran to its end")
	}
	Do $$$AssertStatusOK(##class(Ens.Director).EnableConfigItem(..#PROCESS, 1, 1), "the packing process runs again")
	If $Get(crow) = "" Quit
	If '$$$AssertTrue(..PassUntil(crow, "delivered"), "the cancel hand-off is delivered once the creation ended (it reads "_..Row("state", crow)_", "_..Row("lastError", crow)_")") Quit
	Do $$$AssertEquals(##class(Contrast.Product.Workflow).FindOpenTask(subject), "", "no task of its subject is open")
	Set ref = ..Row("productRef", crow)
	If ref '= "" Do $$$AssertEquals(##class(Contrast.Product.Workflow).Action(ref), "Withdrawn", "the late task was withdrawn")
	Do $$$AssertEquals(..Requests(taskId), 1, "one request was sent")
	Do $$$AssertEquals(..Task("state", taskId), "cancelled", "the packing task stays cancelled")
}

/// With the packing role's operation disabled the task cannot be created: the create hand-off counts failed attempts
/// with a message naming the disabled operation, sends no request and creates no task, and the packing process is not
/// left in error. Once the operation is enabled again the release is cancelled, so nothing is left waiting.
Method TestCreateFailsWhileQueueDisabled()
{
	If '..InTestMode() Quit
	If '$$$AssertStatusOK(##class(Ens.Director).EnableConfigItem(..#ROLE, 0, 1), "the packing role's operation is disabled") Quit
	Try {
		If '..Approve(1, .releaseId, .taskId) Quit
		Set row = ..CreateRow(taskId), subject = ..Task("subject", taskId)
		Set failed = 0
		For pass = 1:1:..#PASSES {
			Do ..Pass()
			If (..Row("lastError", row) '= "") && (+..Row("attempts", row) >= 1) && ((..Row("state", row) = "queued") || (..Row("state", row) = "failed")) {
				Set failed = 1
				Quit
			}
			Hang 1
		}
		Do $$$AssertTrue(failed, "the create hand-off counts a failed attempt (it reads "_..Row("state", row)_", attempts "_..Row("attempts", row)_", "_..Row("lastError", row)_")")
		Do $$$AssertTrue(..Row("lastError", row) [ (..#ROLE_" is disabled"), "with a message that names the disabled operation: "_..Row("lastError", row))
		Do $$$AssertEquals(..Tasks(subject), 0, "no task has its subject")
		Do $$$AssertEquals(..Requests(taskId), 0, "no request was sent to the packing process")
		Set state = ##class(Contrast.Stage.ProductLoop).ItemState("Contrast.BP.PackingProcess")
		Do $$$AssertEquals(state, "running", "the packing process is not left in error (it reads "_state_")")
		Do $$$AssertEquals(..Task("state", taskId), "pending", "the packing task still waits")
	} Catch ex {
		Do $$$AssertStatusOK(ex.AsStatus(), "the test ran to its end")
	}
	Do $$$AssertStatusOK(##class(Ens.Director).EnableConfigItem(..#ROLE, 1, 1), "the packing role's operation is enabled again")
	If $Get(releaseId) '= "" {
		Set status = ..Http("POST", "/releases/"_releaseId_"/cancel", {}, ..NewKey(), , .answer)
		Do $$$AssertTrue((status = 200) || (status = 202), "the release is cancelled afterwards (it answers "_status_": "_..Text(answer)_")")
	}
}

/// A create row that fails while its request is still queued leaves the approval's operation waiting, so the two
/// never disagree: with the packing process's item held the handler sends and waits, and the row then fails at its
/// last attempt. The product still has the request, so the release reads pending, not failed, and a send is refused
/// as pending. Once the process runs, it opens the task, and the operation ends succeeded with the packing task open
/// and one task of its subject.
Method TestCreateFailedWhileQueued()
{
	If '..InTestMode() Quit
	Set ok = ..FailedInFlight(.releaseId, .taskId, .row, .approval)
	If ok {
		Set subject = ..Task("subject", taskId)
		Do $$$AssertEquals(..ReadState(releaseId), "pending", "the release reads pending while the request is queued")
		Set status = ..Http("POST", "/releases/"_releaseId_"/packing/send", "", ..NewKey(), , .answer)
		Do $$$AssertEquals(status_" "_..Code(answer)_" "_$Select($IsObject(answer) && $IsObject(answer.details): answer.details.state, 1: ""), "409 invalid_state pending", "a send while the request is queued is refused: "_..Text(answer))
		Do $$$AssertEquals(..Row("state", row), "failed", "and the create row is left as it is")
	}
	Do $$$AssertStatusOK(##class(Ens.Director).EnableConfigItem(..#PROCESS, 1, 1), "the packing process runs again")
	If 'ok Quit
	Do $$$AssertTrue(..TaskUntil(taskId, "open"), "the process opens the packing task (it reads "_..Task("state", taskId)_")")
	Do $$$AssertEquals(..Value("SELECT state FROM Contrast_Data.Operation WHERE workspaceId = ? AND id = ?", ..#WS, approval), "succeeded", "and the approval's operation ends succeeded")
	Do $$$AssertEquals(..Tasks(subject), 1, "one task has its subject")
	Do $$$AssertEquals(..ReadState(releaseId), "open", "the release reads open")
	Do ..Cancel(releaseId)
}

/// A request that ends without opening its task, after its create row failed while the request was in flight, leaves
/// the approval's operation waiting until a send settles it: the row fails while its request is queued, the request
/// is then aborted in the packing process's queue, and the release reads failed. The send answers with the
/// approval's own operation, still waiting, and queues the row again; its passes report the ended session and send a
/// new request, the process opens the task, and that operation ends succeeded with one task of the subject.
Method TestSendEndsWaitingOperation()
{
	If '..InTestMode() Quit
	Set ok = ..FailedInFlight(.releaseId, .taskId, .row, .approval)
	If ok {
		Set subject = ..Task("subject", taskId)
		Set ok = $$$AssertStatusOK(..AbortRequest(taskId), "the queued request is aborted")
	}
	If ok {
		Do $$$AssertEquals(##class(Contrast.Handoff.PackingTaskCreate).InFlight(..#WS, ..Ws("generation"), taskId), 0, "so nothing is in flight")
		Do $$$AssertEquals(..Value("SELECT state FROM Contrast_Data.Operation WHERE workspaceId = ? AND id = ?", ..#WS, approval), "pending", "the approval's operation still waits")
		Do $$$AssertEquals(..ReadState(releaseId), "failed", "and the release reads failed")
	}
	Do $$$AssertStatusOK(##class(Ens.Director).EnableConfigItem(..#PROCESS, 1, 1), "the packing process runs again")
	If 'ok Quit
	Do $$$AssertEquals(..Task("state", taskId), "pending", "the aborted request opened nothing")
	Do ##class(Contrast.Test.API).PutSetting("CONTRAST_HANDOFF_MAX_ATTEMPTS", 3)
	Set status = ..Http("POST", "/releases/"_releaseId_"/packing/send", "", ..NewKey(), , .answer)
	If '$$$AssertEquals(status, 202, "the packing task is sent again: "_..Text(answer)) Quit
	Do $$$AssertEquals(answer.operation.operationId_" "_answer.operation.state, approval_" pending", "with the approval's own operation, still waiting")
	Do $$$AssertEquals(..ReadState(releaseId), "pending", "the release reads pending")
	If '$$$AssertTrue(..PassUntil(row, "delivered"), "passes deliver the create row (it reads "_..Row("state", row)_", "_..Row("lastError", row)_")") Quit
	Do $$$AssertTrue(..TaskUntil(taskId, "open"), "the process opens the packing task (it reads "_..Task("state", taskId)_")")
	Do $$$AssertEquals(..Value("SELECT state FROM Contrast_Data.Operation WHERE workspaceId = ? AND id = ?", ..#WS, approval), "succeeded", "and the approval's operation ends succeeded")
	Do $$$AssertEquals(..Requests(taskId), 2, "a second request was sent")
	Do $$$AssertEquals(..Tasks(subject), 1, "one task has its subject")
	Do $$$AssertEquals(..ReadState(releaseId), "open", "the release reads open")
	Do ..Cancel(releaseId)
}

/// A start is recorded even when the packing process gave up its call: the task is answered Started in the product's
/// worklist while another process holds the workspace lock, so the process's ten calls are refused and it gives up,
/// leaving the packing task open. A start then queues its hand-off. While the lock is held again its handler answers
/// not yet, with the packing task still open and the start's operation waiting; once the lock is free its passes
/// record the start with the same call: the row is delivered only with the packing task started, its task's id, and
/// the start's operation succeeded.
Method TestStartRecordedWhenCallbackGaveUp()
{
	If '..InTestMode() Quit
	If '..Created(1, .releaseId, .taskId, .found) Quit
	Do ##class(Contrast.Test.API).PutSetting("CONTRAST_LOCK_WAIT_SECONDS", 1)
	Job ##class(Contrast.Test.API).HoldLock(..#WS, 30, $Job)
	If '$$$AssertEquals($System.Event.Wait("", 10), 1, "another process holds the workspace lock") Quit
	Set sc = ##class(Contrast.Product.Workflow).Complete(found, "Started", "contrast_packer")
	Do $System.Event.Wait("", 45)
	If '$$$AssertStatusOK(sc, "the task is answered Started in the worklist") Quit
	Do $$$AssertEquals(##class(Contrast.Product.Workflow).Action(found), "Started", "the task reads Started")
	If '$$$AssertEquals(..Task("state", taskId), "open", "the process gave up, so the packing task is still open") Quit
	Set status = ..Http("POST", "/releases/"_releaseId_"/packing/start", "", ..NewKey(), , .answer)
	If '$$$AssertEquals(status, 202, "the start is accepted: "_..Text(answer)) Quit
	Set operationId = answer.operation.operationId
	Set row = ..Value("SELECT TOP 1 ID FROM Contrast_Data.Handoff WHERE workspaceId = ? AND kind = 'packing_task_start' AND objectId = ? ORDER BY ID DESC", ..#WS, taskId)
	// With the workspace lock held elsewhere the start cannot be recorded, so the handler waits and nothing moves.
	Job ##class(Contrast.Test.API).HoldLock(..#WS, 15, $Job)
	If '$$$AssertEquals($System.Event.Wait("", 10), 1, "another process holds the workspace lock again") Quit
	Set handoff = ..Claimed(row)
	Set answer = ##class(Contrast.Handoff.PackingTaskStart).Run(handoff, .ref, .message)
	Kill handoff
	Do ..Restore(row, "queued")
	Do $$$AssertEquals(answer_" '"_ref_"'", "not_yet ''", "while the lock is held the start hand-off waits, naming no task ("_message_")")
	Do $$$AssertEquals(..Task("state", taskId), "open", "the packing task stays open")
	Do $$$AssertEquals(..Value("SELECT state FROM Contrast_Data.Operation WHERE workspaceId = ? AND id = ?", ..#WS, operationId), "pending", "and the start's operation waits")
	If '$$$AssertEquals($System.Event.Wait("", 30), 1, "the lock is let go") Quit
	If '$$$AssertTrue(..PassUntil(row, "delivered"), "the start hand-off is delivered (it reads "_..Row("state", row)_", "_..Row("lastError", row)_")") Quit
	Do $$$AssertEquals(..Task("state", taskId), "started", "the packing task is started once its row is delivered")
	Do $$$AssertEquals(..Task("workflowTaskId", taskId), found, "with the product's task")
	Do $$$AssertEquals(..Row("productRef", row), found, "the row names the task")
	Do $$$AssertEquals(..Value("SELECT state FROM Contrast_Data.Operation WHERE workspaceId = ? AND id = ?", ..#WS, operationId), "succeeded", "and the start's operation succeeded")
	Do $$$AssertEquals(..ReadState(releaseId), "started", "the release reads started")
}

/// The view of a packing operation that the operation route answers: the approval's operation follows the create
/// hand-off and ends with the open task; the start's operation is the one its answer gave, follows the start hand-off
/// and ends with the task started. Another workspace's rows of the same ids (planted) never reach this workspace's view.
/// An id this workspace never wrote, one only another workspace holds, an id of this workspace asked for in another
/// one, and an id of another form are all answered "" alike.
Method TestOperationView()
{
	If '..InTestMode() Quit
	If '..Created(1, .releaseId, .taskId, .found) Quit
	Set approval = ..Value("SELECT TOP 1 id FROM Contrast_Data.Operation WHERE workspaceId = ? AND objectType = 'packing_task' AND objectId = ? ORDER BY %ID", ..#WS, taskId)
	Set view = ##class(Contrast.Release).OperationView(..#WS, approval)
	If '$$$AssertTrue($IsObject(view), "the approval's operation "_approval_" has a view") Quit
	Do $$$AssertEquals(view.operationId_" "_view.kind_" "_view.subject.type_" "_view.subject.id, approval_" handoff packing_task "_taskId, "of the packing task's hand-off")
	Do $$$AssertEquals(view.state_" "_view.step, "succeeded delivered", "it ended with its create hand-off delivered")
	Do $$$AssertEquals(view.result.state_" "_view.result.workflowTaskId, "open "_found, "naming the open task")
	Do $$$AssertEquals(view.%GetTypeOf("deadlineAt")_" "_view.pollAfterSeconds_" "_view.%GetTypeOf("error"), "null 0 null", "with no deadline, no more polling and no error")

	Set status = ..Http("POST", "/releases/"_releaseId_"/packing/start", "", ..NewKey(), , .answer)
	If '$$$AssertEquals(status, 202, "the start is accepted: "_..Text(answer)) Quit
	Set operationId = answer.operation.operationId
	Set row = ..Value("SELECT TOP 1 ID FROM Contrast_Data.Handoff WHERE workspaceId = ? AND kind = 'packing_task_start' AND objectId = ? ORDER BY ID DESC", ..#WS, taskId)
	Set view = ##class(Contrast.Release).OperationView(..#WS, operationId)
	If '$$$AssertTrue($IsObject(view), "the start's operation "_operationId_" has a view") Quit
	Do $$$AssertEquals(view.operationId_" "_view.state_" "_view.step_" "_view.pollAfterSeconds, operationId_" pending queued 1", "it waits on its start hand-off, as the start's answer said")
	Do $$$AssertEquals(view.createdAt, answer.operation.createdAt, "created when the answer says")
	If '$$$AssertTrue(..PassUntil(row, "delivered"), "the start hand-off is delivered (it reads "_..Row("state", row)_", "_..Row("lastError", row)_")") Quit
	Set view = ##class(Contrast.Release).OperationView(..#WS, operationId)
	Do $$$AssertEquals(view.state_" "_view.step_" "_view.pollAfterSeconds, "succeeded delivered 0", "and ends once it is delivered")
	Do $$$AssertEquals(view.result.packingTaskId_" "_view.result.state, taskId_" started", "with the packing task started")
	Set again = ##class(Contrast.Release).OperationView(..#WS, approval)
	Do $$$AssertEquals(again.state_" "_again.step, "succeeded delivered", "the approval's operation still reads as it ended")

	Set number = +$Piece(operationId, "-", 3), other = "other"
	Set planted = ..Planted(other, operationId, row, "ho-1-"_(number + 500000), "failed")
	Set only = ..Planted(other, operationId, "", "op-1-"_(number + 200000))
	Set view = ##class(Contrast.Release).OperationView(..#WS, operationId)
	Set elsewhere = ##class(Contrast.Release).OperationView(other, operationId)
	Do ..Unplant(other, planted, only)
	Do $$$AssertEquals(view.state_" "_view.step, "succeeded delivered", "another workspace's start row of the same packing task and operation ids does not reach this view")
	Do $$$AssertEquals($Select($IsObject(elsewhere): elsewhere.step, 1: ""), "failed", "and that workspace's view shows its own row")
	For id = "op-1-"_(number + 100000), "op-1-"_(number + 200000), "op-9-"_number, "op-1-x", "pk-1-1", "", "op-1-"_number_" " {
		Do $$$AssertEquals(##class(Contrast.Release).OperationView(..#WS, id), "", "no view for '"_id_"' in this workspace")
	}
	Do $$$AssertEquals(##class(Contrast.Release).OperationView("nobody", operationId), "", "and none for this workspace's id asked for in another one")
	Do $$$AssertEquals(##class(Contrast.Release).OperationView("", operationId), "", "or in none")
}

/// Plants in workspace <var>workspaceId</var> a copy of this workspace's operation <var>operationId</var>, under the
/// same id, or under <var>newId</var> when no hand-off row is given; with hand-off row <var>row</var>, also a copy of
/// that row under the id <var>newId</var> in <var>state</var>. Answers the planted rows' ids, for
/// <method>Unplant</method>.
ClassMethod Planted(workspaceId As %String, operationId As %String, row As %String, newId As %String, state As %String = "") As %List
{
	Set operation = ##class(Contrast.Data.Operation).KeyIdxOpen(..#WS, operationId, 0).%ConstructClone()
	Set operation.workspaceId = workspaceId
	If row = "" Set operation.id = newId
	$$$ThrowOnError(operation.%Save())
	Set planted = $ListBuild(operation.%Id())
	If row '= "" {
		Set handoff = ##class(Contrast.Data.Handoff).KeyIdxOpen(..#WS, row, 0).%ConstructClone()
		Set handoff.workspaceId = workspaceId, handoff.id = newId, handoff.state = state
		$$$ThrowOnError(handoff.%Save())
		Set planted = planted_$ListBuild(handoff.%Id())
	}
	Quit planted
}

/// Removes the rows <method>Planted</method> wrote: the operations and hand-offs of the lists given.
ClassMethod Unplant(workspaceId As %String, lists...)
{
	For i = 1:1:$Get(lists) {
		Set list = lists(i)
		Do ##class(Contrast.Data.Operation).%DeleteId($ListGet(list, 1))
		If $ListLength(list) > 1 Do ##class(Contrast.Data.Handoff).%DeleteId($ListGet(list, 2))
	}
}

/// A start of packing the product has not confirmed 60 seconds after its hand-off's first attempt fails: its row is
/// failed with the deadline's error and audited, its operation fails with <code>product_call_failed</code> and the
/// deadline's sentence, and the packing task stays open, its task still open in the worklist, so a second start is
/// accepted and ends with packing started; the first start's operation keeps its own failed view. An attempt past the
/// deadline does not answer the product's task. Before its first attempt the operation has no deadline; after it, the
/// deadline is that attempt plus 60 seconds. The first attempt is planted 61 seconds back and the row left queued, as a
/// row whose product answer is held stays between its attempts. Once packing has started, the failed start's sentence
/// no longer says to mark packing started again.
Method TestStartDeadline()
{
	If '..InTestMode() Quit
	If '..Created(1, .releaseId, .taskId, .found) Quit
	Set status = ..Http("POST", "/releases/"_releaseId_"/packing/start", "", ..NewKey(), , .answer)
	If '$$$AssertEquals(status, 202, "the start is accepted: "_..Text(answer)) Quit
	Set operationId = answer.operation.operationId
	Do $$$AssertEquals(answer.operation.%GetTypeOf("deadlineAt"), "null", "the start's answer has no deadline before its hand-off's first attempt")
	Set row = ..Value("SELECT TOP 1 ID FROM Contrast_Data.Handoff WHERE workspaceId = ? AND kind = 'packing_task_start' AND objectId = ? ORDER BY ID DESC", ..#WS, taskId)
	Set first = ..Ago(61), late = ##class(Contrast.Release).StartLateError()
	Do ..Exec("UPDATE Contrast_Data.Handoff SET attempts = 1, firstAttemptAt = ?, nextAttemptAt = ? WHERE ID = ?", first, ..Ago(-30), row)
	Set view = ##class(Contrast.Release).OperationView(..#WS, operationId)
	Do $$$AssertEquals(view.deadlineAt, $Translate(..Ago(-60, first), " ", "T")_"Z", "after its first attempt the deadline is that attempt plus 60 seconds")
	Do $$$AssertEquals(view.state, "pending", "and the operation still waits")
	Set result = ##class(Contrast.Handoff.PackingTaskStart).Run(..Claimed(row), .productRef, .message)
	Do ..Restore(row, "queued")
	Do $$$AssertEquals(result_" "_message, "failed "_late, "an attempt past the deadline fails with the deadline's error")
	Do $$$AssertEquals(##class(Contrast.Product.Workflow).FindOpenTask(..Task("subject", taskId)), found, "and leaves the product's task open, unanswered")

	If '$$$AssertStatusOK(##class(Contrast.Release).FailLateStarts(), "the late starts are failed") Quit
	Do $$$AssertEquals(..Row("state", row)_" "_..Row("lastError", row), "failed "_late, "the start's row failed with the deadline's error")
	Do $$$AssertEquals(..Value("SELECT COUNT(*) FROM Contrast_Data.AuditEvent WHERE workspaceId = ? AND type = 'handoff_failed' AND objectId = ?", ..#WS, row), 1, "and is audited once")
	Set view = ##class(Contrast.Release).OperationView(..#WS, operationId)
	Do $$$AssertEquals(view.state_" "_view.step_" "_view.error.code_" "_view.pollAfterSeconds, "failed failed product_call_failed 0", "the operation failed with product_call_failed")
	Do $$$AssertEquals(view.error.message, "Supply Chain Orchestrator did not confirm the start of packing within 60 seconds. The packing task is still open: mark packing started again.", "with the deadline's sentence")
	Do $$$AssertEquals(..Task("state", taskId), "open", "the packing task stays open")
	Do $$$AssertEquals(..ReadState(releaseId), "open", "and the release reads open")
	Do $$$AssertEquals(##class(Contrast.Product.Workflow).FindOpenTask(..Task("subject", taskId)), found, "its task is still open in the worklist")
	If '$$$AssertStatusOK(##class(Contrast.Release).FailLateStarts(), "a second call") Quit
	Do $$$AssertEquals(..Value("SELECT COUNT(*) FROM Contrast_Data.AuditEvent WHERE workspaceId = ? AND type = 'handoff_failed' AND objectId = ?", ..#WS, row), 1, "writes nothing more")

	Set status = ..Http("POST", "/releases/"_releaseId_"/packing/start", "", ..NewKey(), , .answer)
	If '$$$AssertEquals(status, 202, "a second start is accepted: "_..Text(answer)) Quit
	Set second = answer.operation.operationId
	Do $$$AssertNotEquals(second, operationId, "with an operation of its own")
	Set again = ..Value("SELECT TOP 1 ID FROM Contrast_Data.Handoff WHERE workspaceId = ? AND kind = 'packing_task_start' AND objectId = ? ORDER BY ID DESC", ..#WS, taskId)
	If '$$$AssertTrue(..PassUntil(again, "delivered"), "its hand-off is delivered (it reads "_..Row("state", again)_", "_..Row("lastError", again)_")") Quit
	Set view = ##class(Contrast.Release).OperationView(..#WS, second)
	Do $$$AssertEquals(view.state_" "_view.step_" "_view.result.state, "succeeded delivered started", "the deadline met: the second start succeeded")
	Do $$$AssertTrue(view.deadlineAt ] view.createdAt, "its deadline "_view.deadlineAt_" is after its creation "_view.createdAt)
	Set view = ##class(Contrast.Release).OperationView(..#WS, operationId)
	Do $$$AssertEquals(view.state_" "_view.step_" "_view.error.code_" "_view.deadlineAt, "failed failed product_call_failed "_$Translate(..Ago(-60, first), " ", "T")_"Z", "the first start's operation keeps its own row's view and deadline, not the second start's")
	Do $$$AssertEquals(view.error.message, "Supply Chain Orchestrator did not confirm the start of packing within 60 seconds.", "with its deadline's sentence, which no longer says to start packing again once it has started")
	Do $$$AssertEquals(..Task("state", taskId), "started", "and packing started")

	// A row of a packing task already started is left for its next attempt, whatever its age.
	Do ..Exec("UPDATE Contrast_Data.Handoff SET state = 'queued', firstAttemptAt = ?, nextAttemptAt = ? WHERE ID = ?", first, ..Ago(-30), again)
	Do $$$AssertStatusOK(##class(Contrast.Release).FailLateStarts(), "the late starts are failed again")
	Do $$$AssertEquals(..Row("state", again), "queued", "a late row of a started packing task is left queued")
	Do $$$AssertTrue(..PassUntil(again, "delivered"), "and its next attempt delivers it")
}

/// Both reads of a release carry the product's own task once the product has confirmed it: while the packing task is
/// being made there is no id and no task; once it is open, its id, its state and the role that holds it, as the
/// product's worklist shows them, and the release it belongs to, also at once while another process holds the
/// product's task. When the task moves in the product the tag of each read moves with it, so the old tag gets the new
/// body. A task id the product does not hold with the packing task's subject is never given as the product's task.
Method TestReleaseCarriesProductTask()
{
	If '..InTestMode() Quit
	If '..Approve(1, .releaseId, .taskId) Quit
	Set list = "/releases?limit=200"
	Do ..ProductTaskIn("/releases/"_releaseId, releaseId, .one)
	Do ..ProductTaskIn(list, releaseId, .listed)
	Do $$$AssertEquals(one.state_" "_one.%GetTypeOf("workflowTaskId")_" "_one.%GetTypeOf("workflowTask"), "pending null null", "while it is being made the release names no task")
	Do $$$AssertEquals(listed.%ToJSON(), one.%ToJSON(), "and its line in the list says the same")
	Set row = ..CreateRow(taskId)
	If '$$$AssertTrue(..PassUntil(row, "delivered"), "the create hand-off is delivered (it reads "_..Row("state", row)_", "_..Row("lastError", row)_")") Quit
	If '$$$AssertTrue(..TaskUntil(taskId, "open"), "the packing task is open") Quit
	Set found = ##class(Contrast.Product.Workflow).FindOpenTask(..Task("subject", taskId))

	Set tag = ..ProductTaskIn("/releases/"_releaseId, releaseId, .one), listTag = ..ProductTaskIn(list, releaseId, .listed)
	Set product = one.workflowTask
	If '$$$AssertEquals(one.%GetTypeOf("workflowTask"), "object", "once open the release carries the product's task: "_one.%ToJSON()) Quit
	Do $$$AssertEquals(product.%GetTypeOf("taskId")_" "_product.taskId, "string "_found, "its id is the product's task")
	Do $$$AssertEquals(product.state_" "_product.role, ..Worklist(found), "its state and role are the worklist's")
	Do $$$AssertEquals(product.role, ..#ROLE, "held by the packing role")
	Do $$$AssertEquals(product.releaseId, releaseId, "of this release")
	Do $$$AssertEquals(listed.%ToJSON(), one.%ToJSON(), "and its line in the list says the same")

	Job ##class(Contrast.Test.Packing).HoldTask(found, 12, $Job)
	If '$$$AssertEquals($System.Event.Wait("", 10), 1, "another process holds the product's task") Quit
	Set began = $ZHorolog
	Do ..ProductTaskIn("/releases/"_releaseId, releaseId, .held)
	Do ..ProductTaskIn(list, releaseId, .heldListed)
	Set took = $ZHorolog - began
	Do $System.Event.Wait("", 20)
	Do $$$AssertTrue(took < 4, "both reads answer at once while the product's task is held ("_$FNumber(took, "", 1)_" s)")
	Do $$$AssertEquals(held.%ToJSON()_" "_heldListed.%ToJSON(), one.%ToJSON()_" "_one.%ToJSON(), "with the product's task as before")

	Set task = ##class(EnsLib.Workflow.TaskResponse).%OpenId(found, 4)
	If '$$$AssertStatusOK(task.AssignTask("contrast_packer"), "the task is taken by the packer in the product") Quit
	Kill task
	Set moved = ..Worklist(found)
	Do $$$AssertNotEquals($Piece(moved, " "), product.state, "the product's state moved: "_moved)
	Kill extra
	Set extra("If-None-Match") = tag
	Set status = ..Http("GET", "/releases/"_releaseId, "", "", .extra, .answer, .headers)
	Do $$$AssertEquals(status, 200, "the old tag gets the new body, not 304")
	Do $$$AssertEquals(answer.release.packingTask.workflowTask.state_" "_answer.release.packingTask.workflowTask.role, moved, "with the task's new state")
	Do $$$AssertNotEquals($Get(headers("ETAG")), tag, "and a new tag")
	Set extra("If-None-Match") = listTag
	Set status = ..Http("GET", list, "", "", .extra, .answer, .headers)
	Do $$$AssertEquals(status, 200, "the list's old tag gets the new list, not 304")
	Do $$$AssertNotEquals($Get(headers("ETAG")), listTag, "with a new tag")

	Set subject = ..Task("subject", taskId)
	Do ..Exec("UPDATE Contrast_Data.PackingTask SET subject = ? WHERE workspaceId = ? AND id = ?", subject_" (another)", ..#WS, taskId)
	Do ..ProductTaskIn("/releases/"_releaseId, releaseId, .one)
	Do ..Exec("UPDATE Contrast_Data.PackingTask SET subject = ? WHERE workspaceId = ? AND id = ?", subject, ..#WS, taskId)
	Do $$$AssertEquals(one.%GetTypeOf("workflowTask"), "null", "a task the product does not hold with the packing task's subject is not given as its task")
	Do ..Cancel(releaseId)
}

/// A start whose product answer is held past its deadline: the attempt begins 56 seconds after the first, while another
/// process holds the product's task for 8 seconds, so the product answers only after the 60 seconds. The attempt ends as
/// the product answered it: the task is answered Started, the row delivered, the operation succeeded and packing
/// started, so Contrast and the product's worklist agree.
Method TestStartHeldPastDeadline()
{
	If '..InTestMode() Quit
	If '..Created(1, .releaseId, .taskId, .found) Quit
	Set status = ..Http("POST", "/releases/"_releaseId_"/packing/start", "", ..NewKey(), , .answer)
	If '$$$AssertEquals(status, 202, "the start is accepted: "_..Text(answer)) Quit
	Set operationId = answer.operation.operationId
	Set row = ..Value("SELECT TOP 1 ID FROM Contrast_Data.Handoff WHERE workspaceId = ? AND kind = 'packing_task_start' AND objectId = ? ORDER BY ID DESC", ..#WS, taskId)
	Set first = ..Ago(56)
	Do ..Exec("UPDATE Contrast_Data.Handoff SET attempts = 1, firstAttemptAt = ?, nextAttemptAt = ? WHERE ID = ?", first, ..Ago(1), row)
	Job ##class(Contrast.Test.Packing).HoldTask(found, 8, $Job)
	If '$$$AssertEquals($System.Event.Wait("", 10), 1, "another process holds the product's task") Quit
	Set began = $ZHorolog
	Do ..Pass()
	Set took = $ZHorolog - began
	Do $System.Event.Wait("", 20)
	Do $$$AssertTrue(took >= 5, "the attempt waited for the product's answer ("_$FNumber(took, "", 1)_" s)")
	Do $$$AssertTrue(..Ago(0) ] ..Ago(-60, first), "and it ended past the deadline, "_..Ago(-60, first))
	Do $$$AssertEquals(..Row("state", row)_" "_..Row("attempts", row), "delivered 2", "the attempt begun before the deadline is delivered")
	Set view = ##class(Contrast.Release).OperationView(..#WS, operationId)
	Do $$$AssertEquals(view.state_" "_view.step_" "_view.result.state, "succeeded delivered started", "its operation succeeded with packing started")
	Do $$$AssertEquals($Piece(..Worklist(found), " "), "Completed", "as the product's task was answered")
	Do $$$AssertEquals(..Task("state", taskId), "started", "and the packing task is started")
}

/// Run as a job by <method>TestGivenUpCallStillStarts</method>: signals <var>parent</var> <code>waiting</code>; waits
/// up to 30 seconds for the packing process's request to the workflow operation, the first message header after
/// <var>headers</var>; takes the workspace lock of <var>ws</var> at once and holds it until the event log, after
/// <var>lines</var>, says the process gave up its call that records packing task <var>taskId</var>, 90 seconds at
/// most; lets it go and signals the outcome: <code>given up</code>, or what did not happen.
ClassMethod HoldUntilGivenUp(ws As %String, taskId As %String, headers As %Integer, lines As %Integer, parent As %Integer)
{
	Do $System.Event.Signal(parent, "waiting")
	Set outcome = "no request reached the workflow operation", seen = 0, locked = 0
	For try = 1:1:600 {
		Set seen = (..Value("SELECT TOP 1 ID FROM Ens.MessageHeader WHERE ID > ? AND SourceConfigName = ? AND TargetConfigName = ?", headers, ..#PROCESS, ..#ROLE) '= "")
		Quit:seen
		Hang 0.05
	}
	If seen {
		Set outcome = "the workspace lock was not granted"
		For try = 1:1:10 {
			Set locked = ##class(Contrast.Workspace).Lock(ws)
			Quit:locked
		}
	}
	If locked {
		Set outcome = "the process did not give its call up"
		For try = 1:1:180 {
			If ..Value("SELECT TOP 1 ID FROM Ens_Util.Log WHERE ID > ? AND SourceMethod = 'callback_gave_up' AND Text [ ?", lines, "PackingTaskCreated for packing task "_taskId_" ") '= "" {
				Set outcome = "given up"
				Quit
			}
			Hang 0.5
		}
		Do ##class(Contrast.Workspace).Unlock(ws)
	}
	Do $System.Event.Signal(parent, outcome)
}

/// 1 while a job of the hand-off worker's item is alive, as the production's monitor records its jobs.
ClassMethod WorkerJob() As %Boolean
{
	Set key = "", alive = 0
	For {
		Set key = $Order(^IRIS.Temp.EnsHostMonitor($Namespace, "Contrast.BS.HandoffWorker", "%Job", key))
		Quit:key=""
		Set job = $Piece(key, ":", 2)
		If (job '= "") && ($Data(^$JOB(job)) # 2) {
			Set alive = 1
			Quit
		}
	}
	Quit alive
}

/// Compiles <var>class</var>, a task handler whose new task keeps the workflow operation busy for five seconds.
ClassMethod SlowHandler(class As %String) As %Status
{
	If '##class(%Dictionary.ClassDefinition).%ExistsId(class) {
		Set def = ##class(%Dictionary.ClassDefinition).%New(class)
		Set def.Super = "EnsLib.Workflow.TaskResponse", def.Description = "A task handler compiled by Contrast.Test.Packing for one test and removed after it."
		Set m = ##class(%Dictionary.MethodDefinition).%New(class_":OnNewTask")
		Set m.ReturnType = "%Status", m.FormalSpec = "pRequest:EnsLib.Workflow.TaskRequest"
		Do m.Implementation.WriteLine("	Hang 5")
		Do m.Implementation.WriteLine("	Quit $$$OK")
		Do def.Methods.Insert(m)
		Set sc = def.%Save()
		If $$$ISERR(sc) Quit sc
	}
	Quit $System.OBJ.Compile(class, "ck-d")
}

/// Sends the workflow operation a task with subject <var>subject</var> handled by <var>class</var>, through the
/// packing sender item, as the packing process sends its own.
ClassMethod SendSlow(class As %String, subject As %String) As %Status
{
	Set sc = ##class(Ens.Director).CreateBusinessService("Contrast.BS.PackingSender", .service)
	Quit:$$$ISERR(sc) sc
	Set task = ##class(EnsLib.Workflow.TaskRequest).%New()
	Set task.%Subject = subject, task.%TaskHandler = class, task.%Actions = "Started,Withdrawn"
	Quit service.SendRequestAsync(..#ROLE, task)
}

/// Holds the product's task <var>taskId</var> for <var>seconds</var> in this job, as a process answering it does, and
/// signals <var>parent</var> once it holds it and again once it has let it go.
ClassMethod HoldTask(taskId As %String, seconds As %Integer, parent As %Integer)
{
	If $$$ISOK(##class(EnsLib.Workflow.TaskResponse).%LockId(taskId, 0, 5)) {
		Do $System.Event.Signal(parent)
		Hang seconds
		Do ##class(EnsLib.Workflow.TaskResponse).%UnlockId(taskId, 0)
	}
	Do $System.Event.Signal(parent)
}

/// Reads <var>path</var> and gives in <var>packing</var> the <code>packingTask</code> of release <var>releaseId</var>,
/// from its <code>release</code> or its line among <code>items</code> (an empty object when it is not there); answers
/// the read's tag.
Method ProductTaskIn(path As %String, releaseId As %String, Output packing As %DynamicObject) As %String
{
	Set packing = {}
	Set status = ..Http("GET", path, "", "", , .answer, .headers)
	If '$$$AssertEquals(status, 200, "GET "_path_": "_..Text(answer)) Quit ""
	If answer.%GetTypeOf("release") = "object" {
		Set packing = answer.release.packingTask
	} ElseIf answer.%GetTypeOf("items") = "array" {
		Set iter = answer.items.%GetIterator()
		While iter.%GetNext(, .item) {
			If item.releaseId = releaseId Set packing = item.packingTask
		}
	}
	Quit $Get(headers("ETAG"))
}

/// The status and the role of the product's task <var>taskId</var>, read from the product's worklist table, as one
/// string.
ClassMethod Worklist(taskId As %String) As %String
{
	Set rs = ##class(%SQL.Statement).%ExecDirect(, "SELECT %Status, %RoleName FROM EnsLib_Workflow.TaskResponse WHERE ID = ?", taskId)
	Quit:'rs.%Next() ""
	Quit rs.%GetData(1)_" "_rs.%GetData(2)
}

/// The hand-off worker's own pass fails a start of packing past its deadline, before it claims any row: with the
/// first attempt planted 61 seconds back and the row due now, one pass of the worker's test hook leaves the row failed
/// with the deadline's error, never run again, and the start's operation failed with <code>product_call_failed</code>;
/// the packing task stays open, and the operation's sentence says to start packing again until the release is
/// cancelled.
Method TestStartDeadlineInPass()
{
	If '..InTestMode() Quit
	If '..Created(1, .releaseId, .taskId, .found) Quit
	Set status = ..Http("POST", "/releases/"_releaseId_"/packing/start", "", ..NewKey(), , .answer)
	If '$$$AssertEquals(status, 202, "the start is accepted: "_..Text(answer)) Quit
	Set operationId = answer.operation.operationId
	Set row = ..Value("SELECT TOP 1 ID FROM Contrast_Data.Handoff WHERE workspaceId = ? AND kind = 'packing_task_start' AND objectId = ? ORDER BY ID DESC", ..#WS, taskId)
	Do ..Exec("UPDATE Contrast_Data.Handoff SET attempts = 1, firstAttemptAt = ?, nextAttemptAt = ? WHERE ID = ?", ..Ago(61), ..Ago(1), row)
	Do ..Pass()
	Do $$$AssertEquals(..Row("state", row)_" "_..Row("attempts", row), "failed 1", "one pass fails the late start's row before it is claimed again")
	Do $$$AssertEquals(..Row("lastError", row), ##class(Contrast.Release).StartLateError(), "with the deadline's error")
	Set view = ##class(Contrast.Release).OperationView(..#WS, operationId)
	Do $$$AssertEquals(view.state_" "_view.%GetTypeOf("deadlineAt"), "failed string", "the start's operation failed, past the deadline it gives")
	Do $$$AssertEquals(..Task("state", taskId), "open", "the packing task stays open")
	Do $$$AssertEquals(##class(Contrast.Product.Workflow).FindOpenTask(..Task("subject", taskId)), found, "and its task open in the worklist")
	Do $$$AssertEquals(view.error.message, "Supply Chain Orchestrator did not confirm the start of packing within 60 seconds. The packing task is still open: mark packing started again.", "while the task is open the sentence says to start packing again")
	Do ..Cancel(releaseId)
	Set view = ##class(Contrast.Release).OperationView(..#WS, operationId)
	Do $$$AssertEquals(view.error.message, "Supply Chain Orchestrator did not confirm the start of packing within 60 seconds.", "once the release is cancelled it no longer does")
}

/// A start past its deadline whose product task was already answered Started, while the packing process could not
/// record it (its item is held, so the answer waits in its queue), is not failed: the sweep of late starts leaves the
/// row queued, and the row's next attempt records the start, so the packing task is started and the start's operation
/// succeeded.
Method TestLateStartAnsweredInProduct()
{
	If '..InTestMode() Quit
	If '..Created(1, .releaseId, .taskId, .found) Quit
	Set status = ..Http("POST", "/releases/"_releaseId_"/packing/start", "", ..NewKey(), , .answer)
	If '$$$AssertEquals(status, 202, "the start is accepted: "_..Text(answer)) Quit
	Set operationId = answer.operation.operationId
	Set row = ..Value("SELECT TOP 1 ID FROM Contrast_Data.Handoff WHERE workspaceId = ? AND kind = 'packing_task_start' AND objectId = ? ORDER BY ID DESC", ..#WS, taskId)
	If '$$$AssertStatusOK(##class(Ens.Director).EnableConfigItem(..#PROCESS, 0, 1), "the packing process's item is held") Quit
	If '$$$AssertStatusOK(##class(Contrast.Product.Workflow).Complete(found, "Started", "contrast_packer"), "the product's task is answered Started") Quit
	Do $$$AssertEquals(..Task("state", taskId), "open", "the start is not recorded yet")
	Do ..Exec("UPDATE Contrast_Data.Handoff SET attempts = 1, firstAttemptAt = ?, nextAttemptAt = ? WHERE ID = ?", ..Ago(61), ..Ago(-30), row)
	If '$$$AssertStatusOK(##class(Contrast.Release).FailLateStarts(), "the late starts are swept") Quit
	Do $$$AssertEquals(..Row("state", row), "queued", "a late start the product already answered is not failed")
	Do $$$AssertEquals(..Value("SELECT state FROM Contrast_Data.Operation WHERE workspaceId = ? AND id = ?", ..#WS, operationId), "pending", "and its operation still waits")
	Do ..Exec("UPDATE Contrast_Data.Handoff SET nextAttemptAt = ? WHERE ID = ?", ..Ago(1), row)
	If '$$$AssertTrue(..PassUntil(row, "delivered"), "its next attempt delivers it (it reads "_..Row("state", row)_", "_..Row("lastError", row)_")") Quit
	Do $$$AssertEquals(..Task("state", taskId)_" "_..Row("productRef", row), "started "_found, "the start is recorded with the product's task")
	Do $$$AssertEquals(..Value("SELECT state FROM Contrast_Data.Operation WHERE workspaceId = ? AND id = ?", ..#WS, operationId), "succeeded", "and the start's operation succeeded")
	Do $$$AssertStatusOK(##class(Ens.Director).EnableConfigItem(..#PROCESS, 1, 1), "the packing process runs again")
}

/// The UTC time stamp <var>seconds</var> before <var>from</var> (now when it is empty), as the hand-off table stores it.
ClassMethod Ago(seconds As %Integer, from As %String = "") As %String
{
	If from = "" Set from = $ZDateTime($ZTimeStamp, 3, 1, 0)
	Set h = $ZDateTimeH(from, 3), total = (+h * 86400) + ($Piece(h, ",", 2) \ 1) - seconds
	Quit $ZDateTime((total \ 86400)_","_(total # 86400), 3, 1, 0)
}

/// The packing list's address in the task's message follows the install route, as the install's closing lines give
/// the page's address. On the Docker route: <code>localhost</code> for a loopback bind address or every address, the
/// bind address itself otherwise (in brackets for an IPv6 one), at <code>CONTRAST_WEB_PORT</code>, and 8080 for a port
/// that is not a number. On the package manager's route the instance's own web server serves the page, so the address
/// is the page's path at the instance's Management Portal address, whatever the Docker settings say; the task's
/// message then carries that form. On the public demo the task's message gives the list's path on the page instead.
Method TestListAddress()
{
	If '..InTestMode() Quit
	Set route = $Get(^Contrast.Config("route")), had = $Data(^Contrast.Config("route")) # 2
	Try {
		Set ^Contrast.Config("route") = "docker"
		Do ##class(Contrast.Test.API).PutSetting("CONTRAST_WEB_PORT", 23517)
		Set list = "/contrast/#/releases/rel-1-5/packing"
		For bind = "127.0.0.1", "0.0.0.0", "localhost", "::1", "" {
			Do ##class(Contrast.Test.API).PutSetting("CONTRAST_BIND_ADDRESS", bind)
			Do $$$AssertEquals(##class(Contrast.BP.PackingProcess).ListAddress("rel-1-5"), "http://localhost:23517"_list, "Docker, bind address '"_bind_"': the page on this machine")
		}
		Do ##class(Contrast.Test.API).PutSetting("CONTRAST_BIND_ADDRESS", "192.168.0.20")
		Do $$$AssertEquals(##class(Contrast.BP.PackingProcess).ListAddress("rel-1-5"), "http://192.168.0.20:23517"_list, "Docker, a bind address that is not local: that address")
		Do ##class(Contrast.Test.API).PutSetting("CONTRAST_BIND_ADDRESS", "fd00::5")
		Do $$$AssertEquals(##class(Contrast.BP.PackingProcess).ListAddress("rel-1-5"), "http://[fd00::5]:23517"_list, "Docker, an IPv6 bind address: in brackets")
		For bind = "[::1]", "[::]" {
			Do ##class(Contrast.Test.API).PutSetting("CONTRAST_BIND_ADDRESS", bind)
			Do $$$AssertEquals(##class(Contrast.BP.PackingProcess).ListAddress("rel-1-5"), "http://localhost:23517"_list, "Docker, bind address '"_bind_"' given in brackets: the page on this machine")
		}
		Do ##class(Contrast.Test.API).PutSetting("CONTRAST_BIND_ADDRESS", "[fd00::5]")
		Do $$$AssertEquals(##class(Contrast.BP.PackingProcess).ListAddress("rel-1-5"), "http://[fd00::5]:23517"_list, "Docker, an IPv6 bind address given in brackets: in one pair of brackets")
		Do ##class(Contrast.Test.API).PutSetting("CONTRAST_WEB_PORT", "web")
		Do $$$AssertEquals(##class(Contrast.BP.PackingProcess).ListAddress("rel-1-5"), "http://[fd00::5]:8080"_list, "Docker, a port that is not a number: 8080")
		// The packing task's message gives the same address on an installation. On the public demo the instance is
		// published at an address inside the demo's host: the message gives the page's path, and the list's address stays.
		Set demoSaved = ##class(Contrast.Test.API).SaveSettings("CONTRAST_DEMO")
		Do ##class(Contrast.Test.API).PutSetting("CONTRAST_DEMO", "0")
		Do $$$AssertEquals(##class(Contrast.BP.PackingProcess).TaskAddress("rel-1-5"), "http://[fd00::5]:8080"_list, "on an installation the task's address is the list's")
		Do ##class(Contrast.Test.API).PutSetting("CONTRAST_DEMO", "1")
		Do $$$AssertEquals(##class(Contrast.BP.PackingProcess).TaskAddress("rel-1-5"), list, "on the demo the task's address is the list's path on the page")
		Do $$$AssertEquals(##class(Contrast.BP.PackingProcess).ListAddress("rel-1-5"), "http://[fd00::5]:8080"_list, "and the list's own address is unchanged")
		Do ##class(Contrast.Test.API).RestoreSettings(demoSaved)
		Set demoSaved = ""

		Kill ^Contrast.Config("route")
		Set want = "/contrast/index.html#/releases/rel-1-5/packing at this instance's Management Portal address"
		Do $$$AssertEquals(##class(Contrast.BP.PackingProcess).ListAddress("rel-1-5"), want, "the package manager's route: the page's path at the instance's own address")
		If '..Approve(1, .releaseId, .taskId) Quit
		Set request = ##class(Contrast.BP.PackingRequest).%New()
		Set request.workspaceId = ..#WS, request.packingTaskId = taskId, request.correlationId = "c-list-address"
		Set line = ##class(Contrast.BP.PackingProcess).Summary(request, {"totals": {"orders": 1, "baskets": 1, "units": 3, "lots": 2}}.%ToJSON())
		Do $$$AssertEquals(line, "Release "_releaseId_": 1 order, 1 basket, 3 units, 2 lots. Packing list: /contrast/index.html#/releases/"_releaseId_"/packing at this instance's Management Portal address"_$Char(10)_"cid c-list-address", "and the task's message carries that form: "_line)
	} Catch ex {
		Do $$$AssertStatusOK(ex.AsStatus(), "the test ran to its end")
	}
	If $Get(demoSaved) '= "" Do ##class(Contrast.Test.API).RestoreSettings(demoSaved)
	If had {
		Set ^Contrast.Config("route") = route
	} Else {
		Kill ^Contrast.Config("route")
	}
	If $Get(releaseId) '= "" Do ..Cancel(releaseId)
}

/// The task's message ends with the correlation id: <code>cid &lt;id&gt;</code> is its last line, after the summary
/// for the person. A summary too long for the worklist's 2,000 characters is cut to leave the line room, so the line
/// is never cut; with no correlation id the message is the summary alone, cut to the 2,000.
Method TestTaskTextEndsWithCid()
{
	Set max = $Parameter("Contrast.BP.PackingProcess", "MAXMESSAGE")
	Do $$$AssertEquals(max, 2000, "the worklist's limit is 2,000 characters")
	Set text = ##class(Contrast.BP.PackingProcess).Message("Release rel-1-1: 1 order.", "c-short")
	Do $$$AssertEquals(text, "Release rel-1-1: 1 order."_$Char(10)_"cid c-short", "a short summary is kept whole, the correlation id its last line")
	Set long = $Translate($Justify("", 2100), " ", "x"), cid = "c-"_$Translate($Justify("", 62), " ", "7")
	Set text = ##class(Contrast.BP.PackingProcess).Message(long, cid)
	Do $$$AssertEquals($Length(text), max, "a long summary is cut so the message is exactly 2,000 characters")
	Do $$$AssertEquals($Piece(text, $Char(10), 2), "cid "_cid, "and its last line is the whole correlation id")
	Do $$$AssertEquals($Piece(text, $Char(10), 1), $Extract(long, 1, max - $Length(cid) - 5), "the summary gave way to it")
	Do $$$AssertEquals(##class(Contrast.BP.PackingProcess).Message(long, ""), $Extract(long, 1, max), "with no correlation id the message is the summary alone, cut to 2,000")
}

/// Approves one ready order with the packing process's item held, runs the create handler once so it sends its
/// request, and fails the row at its last attempt while that request is queued. <var>row</var> is the create row,
/// <var>approval</var> the approval's operation. The process's item is left held, also on a failure; 0 with a failure.
Method FailedInFlight(Output releaseId As %String, Output taskId As %String, Output row As %String, Output approval As %String) As %Boolean
{
	Set releaseId = "", taskId = "", row = "", approval = "", ok = 0
	If '..Approve(1, .releaseId, .taskId) Quit 0
	Set row = ..CreateRow(taskId)
	Set approval = ..Value("SELECT TOP 1 id FROM Contrast_Data.Operation WHERE workspaceId = ? AND objectType = 'packing_task' AND objectId = ? ORDER BY %ID", ..#WS, taskId)
	If '$$$AssertStatusOK(##class(Ens.Director).EnableConfigItem(..#PROCESS, 0, 1), "the packing process's item is held") Quit 0
	Try {
		Set handoff = ..Claimed(row)
		Set answer = ##class(Contrast.Handoff.PackingTaskCreate).Run(handoff, , .message)
		Kill handoff
		If '$$$AssertEquals(answer, "not_yet", "the create handler sent and waits ("_message_")") Quit
		// Its last attempt, with its first "not yet" long past: the next pass fails the row while the request is queued.
		Do ##class(Contrast.Test.API).PutSetting("CONTRAST_HANDOFF_MAX_ATTEMPTS", 2)
		Do ..Restore(row, "queued")
		Set ts = $ZTimeStamp, t = (+ts * 86400) + ($Piece(ts, ",", 2) \ 1) - 180
		Do ..Exec("UPDATE Contrast_Data.Handoff SET firstNotYetAt = ? WHERE ID = ?", $ZDateTime((t \ 86400)_","_(t # 86400), 3, 1, 0), row)
		Do ..Pass()
		If '$$$AssertEquals(..Row("state", row), "failed", "the create row fails while its request is queued ("_..Row("lastError", row)_")") Quit
		Do $$$AssertEquals(..Requests(taskId), 1, "one request was sent")
		If '$$$AssertEquals(##class(Contrast.Handoff.PackingTaskCreate).InFlight(..#WS, ..Ws("generation"), taskId), 1, "and it is still in flight") Quit
		Set ok = $$$AssertEquals(..Value("SELECT state FROM Contrast_Data.Operation WHERE workspaceId = ? AND id = ?", ..#WS, approval), "pending", "the approval's operation stays waiting")
	} Catch ex {
		Do $$$AssertStatusOK(ex.AsStatus(), "the row was failed while its request is queued")
	}
	Quit ok
}

/// Aborts the newest request of packing task <var>taskId</var> where it waits in the packing process's queue, as an
/// operator does from the production's queue page.
ClassMethod AbortRequest(taskId As %String) As %Status
{
	Set header = ..Value("SELECT TOP 1 h.ID FROM Ens.MessageHeader h, Contrast_BP.PackingRequest r WHERE h.MessageBodyClassName = 'Contrast.BP.PackingRequest' AND h.MessageBodyId = r.ID AND r.workspaceId = ? AND r.packingTaskId = ? ORDER BY h.ID DESC", ..#WS, taskId)
	If header = "" Quit $$$ERROR($$$GeneralError, "no request of packing task "_taskId)
	Set sc = $$$ERROR($$$GeneralError, "request "_header_" of packing task "_taskId_" is in no queue")
	Set queue = ""
	For {
		Set queue = $Order(^Ens.Queue(queue))
		Quit:queue=""
		Set priority = 0
		For {
			Set priority = $Order(^Ens.Queue(queue, priority))
			Quit:priority=""
			Set index = ""
			For {
				Set index = $Order(^Ens.Queue(queue, priority, index), 1, id)
				Quit:index=""
				If id = header Quit
			}
			If index '= "" Quit
		}
		If priority '= "" {
			Set sc = ##class(Ens.Queue).AbortItem(queue, priority, index)
			Quit
		}
	}
	Quit sc
}

/// The packing task's state as <code>GET /releases/{releaseId}</code> answers it, or "".
Method ReadState(releaseId As %String) As %String
{
	Set status = ..Http("GET", "/releases/"_releaseId, "", "", , .answer)
	If '$$$AssertEquals(status, 200, "GET /releases/"_releaseId_": "_..Text(answer)) Quit ""
	Quit answer.release.packingTask.state
}

/// Approves the first <var>n</var> ready orders and passes the worker's hook until the packing task's create
/// hand-off is delivered and the task is open; <var>found</var> is the product's task. 0 with a failure otherwise.
Method Created(n As %Integer, Output releaseId As %String, Output taskId As %String, Output found As %String) As %Boolean
{
	Set found = ""
	If '..Approve(n, .releaseId, .taskId) Quit 0
	Set row = ..CreateRow(taskId)
	If '$$$AssertTrue(..PassUntil(row, "delivered"), "the create hand-off is delivered (it reads "_..Row("state", row)_", "_..Row("lastError", row)_")") Quit 0
	If '$$$AssertTrue(..TaskUntil(taskId, "open"), "the packing task is open") Quit 0
	Set found = ##class(Contrast.Product.Workflow).FindOpenTask(..Task("subject", taskId))
	Quit $$$AssertTrue(found '= "", "its task is open in the worklist")
}

/// Previews and approves the first <var>n</var> ready orders through the gateway.
Method Approve(n As %Integer, Output releaseId As %String, Output taskId As %String) As %Boolean
{
	Set releaseId = "", taskId = ""
	Do ##class(Contrast.Test.Release).Ready("data,python,plan", 30)
	Set ids = ##class(Contrast.Test.Release).ReadyOrders(n)
	Set status = ..Http("POST", "/releases/preview", {"orderIds": (ids)}, "", , .preview)
	If '$$$AssertEquals(status, 200, "a preview of "_ids.%ToJSON()_": "_..Text(preview)) Quit 0
	Set status = ..Http("POST", "/releases", {"previewToken": (preview.previewToken)}, ..NewKey(), , .answer)
	If '$$$AssertEquals(status, 201, "its approval: "_..Text(answer)) Quit 0
	Set releaseId = answer.release.releaseId, taskId = answer.release.packingTask.packingTaskId
	Quit 1
}

/// Run as a job by <method>TestCreatedWaitsForTask</method>: signals <var>parent</var>, then half a second later gives
/// packing task <var>taskId</var> the subject <var>subject</var>.
ClassMethod LateSubject(taskId As %String, subject As %String, parent As %Integer)
{
	Do $System.Event.Signal(parent)
	Hang 0.5
	Do ..Exec("UPDATE Contrast_Data.PackingTask SET subject = ? WHERE workspaceId = ? AND id = ?", subject, ..#WS, taskId)
}

/// Hand-off row <var>row</var> marked running under a claim of the test's own, as a pass of the worker claims it, and
/// opened, so a handler can be run on it directly.
ClassMethod Claimed(row As %String) As Contrast.Data.Handoff
{
	Do ..Exec("UPDATE Contrast_Data.Handoff SET state = 'running', attempts = attempts + 1, claimedAt = ? WHERE ID = ?", $ZDateTime($ZTimeStamp, 3, 1, 0), row)
	Quit ##class(Contrast.Data.Handoff).KeyIdxOpen(..#WS, row, 0)
}

/// Puts hand-off row <var>row</var> back in <var>state</var>, unclaimed and due now.
ClassMethod Restore(row As %String, state As %String)
{
	Do ..Exec("UPDATE Contrast_Data.Handoff SET state = ?, claimedAt = NULL, nextAttemptAt = ? WHERE ID = ?", state, $ZDateTime($ZTimeStamp, 3, 1, 0), row)
}

/// Passes of the worker's hook until hand-off row <var>row</var> has counted a failed attempt with a message.
Method FailedOnce(row As %String) As %Boolean
{
	For pass = 1:1:..#PASSES {
		Do ..Pass()
		If (..Row("lastError", row) '= "") && (+..Row("attempts", row) >= 1) && ((..Row("state", row) = "queued") || (..Row("state", row) = "failed")) Quit
		Hang 1
	}
	Quit (..Row("lastError", row) '= "") && (+..Row("attempts", row) >= 1)
}

/// Cancels release <var>releaseId</var> through the gateway, so a test leaves nothing waiting.
Method Cancel(releaseId As %String)
{
	Set status = ..Http("POST", "/releases/"_releaseId_"/cancel", {}, ..NewKey(), , .answer)
	Do $$$AssertTrue((status = 200) || (status = 202), "the release is cancelled afterwards (it answers "_status_": "_..Text(answer)_")")
}

/// Runs the statement <var>sql</var> with <var>args</var>; an SQL error throws.
ClassMethod Exec(sql As %String, args...)
{
	Do ##class(Contrast.Test.Release).Rows(sql, args...)
}

/// Passes of the worker's hook, about a second apart, until hand-off row <var>row</var> reads <var>state</var>.
Method PassUntil(row As %String, state As %String) As %Boolean
{
	For pass = 1:1:..#PASSES {
		Do ..Pass()
		Quit:..Row("state", row)=state
		Hang 1
	}
	Quit (..Row("state", row) = state)
}

/// Waits, about a second at a time, until packing task <var>taskId</var> reads <var>state</var>.
ClassMethod TaskUntil(taskId As %String, state As %String) As %Boolean
{
	For try = 1:1:20 {
		Quit:..Task("state", taskId)=state
		Hang 0.5
	}
	Quit (..Task("state", taskId) = state)
}

/// One pass of the worker's test hook.
ClassMethod Pass()
{
	Do ##class(Contrast.BS.HandoffWorker).TestRun()
}

/// The newest create hand-off row of packing task <var>taskId</var>, or "".
ClassMethod CreateRow(taskId As %String) As %String
{
	Quit ..Value("SELECT TOP 1 ID FROM Contrast_Data.Handoff WHERE workspaceId = ? AND kind = 'packing_task_create' AND objectId = ? ORDER BY ID DESC", ..#WS, taskId)
}

/// A column of hand-off row <var>row</var>.
ClassMethod Row(column As %String, row As %String) As %String
{
	Quit ..Value("SELECT "_column_" FROM Contrast_Data.Handoff WHERE ID = ?", row)
}

/// A column of packing task <var>taskId</var>.
ClassMethod Task(column As %String, taskId As %String) As %String
{
	Quit ..Value("SELECT "_column_" FROM Contrast_Data.PackingTask WHERE workspaceId = ? AND id = ?", ..#WS, taskId)
}

/// The number of the product's tasks, in any state, whose key is exactly <var>subject</var>, as their whole subject
/// or in the brackets that end it.
ClassMethod Tasks(subject As %String) As %Integer
{
	Set n = 0
	Set rs = ##class(%SQL.Statement).%ExecDirect(, "SELECT %Subject AS Subject FROM EnsLib_Workflow.TaskResponse WHERE %Subject = ? OR %Subject [ ?", subject, " ["_subject_"]")
	While rs.%Next() {
		If ##class(Contrast.Product.Workflow).KeyOf(rs.Subject) = subject Set n = n + 1
	}
	Quit n
}

/// The number of requests sent to the packing process for packing task <var>taskId</var>.
ClassMethod Requests(taskId As %String) As %Integer
{
	Quit +..Value("SELECT COUNT(*) FROM Ens.MessageHeader h, Contrast_BP.PackingRequest r WHERE h.MessageBodyClassName = 'Contrast.BP.PackingRequest' AND h.MessageBodyId = r.ID AND r.workspaceId = ? AND r.packingTaskId = ?", ..#WS, taskId)
}

/// <var>count</var> followed by <var>noun</var>, with an s unless the count is one.
ClassMethod Counted(count As %String, noun As %String) As %String
{
	Set count = +count
	Quit count_" "_noun_$Select(count = 1: "", 1: "s")
}

ClassMethod Http(method As %String, path As %String, body = "", key As %String = "", ByRef extra, Output answer As %DynamicObject, Output headers, Output text As %String) As %Integer
{
	Quit ##class(Contrast.Test.Release).Http(method, path, body, key, .extra, .answer, .headers, .text)
}

ClassMethod NewKey() As %String
{
	Quit ##class(Contrast.Test.Release).NewKey()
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

/// 1 when test mode is on, as these tests need; otherwise a failure says so.
Method InTestMode() As %Boolean
{
	Quit $$$AssertEquals(##class(Contrast.Setup).Setting("CONTRAST_TEST_MODE"), "1", "these tests run with CONTRAST_TEST_MODE 1")
}

/// Before each test: the workflow route, and the hand-off worker held.
Method OnBeforeOneTest(testname As %String) As %Status
{
	Set ..Saved = ##class(Contrast.Test.API).SaveSettings(..#SETTINGS)
	Do ##class(Contrast.Test.API).PutSetting("CONTRAST_PACKING_ROUTE", "workflow")
	Set ..Held = ##class(Contrast.Test.Release).HoldWorker()
	Quit $$$OK
}

/// After each test: the packing role's operation and the packing process enabled, the settings put back and the worker let go.
Method OnAfterOneTest(testname As %String) As %Status
{
	Try {
		Do ##class(Ens.Director).EnableConfigItem(..#ROLE, 1, 1)
		Do ##class(Ens.Director).EnableConfigItem(..#PROCESS, 1, 1)
	} Catch {
	}
	Do ##class(Contrast.Test.API).RestoreSettings(..Saved)
	Do ##class(Contrast.Test.Release).ReleaseWorker(..Held)
	Quit $$$OK
}

}
