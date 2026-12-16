/// Instance tests of the two workflow task reads through the gateway, <code>GET /tasks</code> and
/// <code>GET /tasks/{taskId}</code>, against the product's own task records.
/// <p>The methods up to <method>TestAfterReset</method> run in this order on one default start (F1), the base workspace
/// on the Friday scenario, with the production's own hand-off worker running (in test mode a wait also runs the worker's
/// test pass). <method>TestListOnStart</method>, <method>TestExactSubjects</method>, <method>TestOtherWorkspace</method>
/// and <method>TestRecentWindow</method> only read, apart from the rows they make and remove;
/// <method>TestAfterDecision</method> makes the one choice the shortage's decision takes, <method>TestAfterApproval</method>
/// releases the orders due now and starts their packing, <method>TestHumidity</method> chooses to inspect after the damp
/// spell, and <method>TestAfterReset</method> resets the workspace, so each of these runs once on each fresh instance,
/// the reset last. <method>TestVisitors</method> runs on a demo start in test mode (F5) with the fixture's
/// two visitors, or two made here when the fixture has none.</p>
/// <p>Every expected value is read from the product's task records and from Contrast's own rows, never typed in.</p>
Class Contrast.Test.TaskRoutes Extends %UnitTest.TestCase
{

/// The workspace of the default start.
Parameter WS = "base";

/// The part whose shortage the first start analyses.
Parameter PART = "PART001";

/// The longest wait, in seconds, for the product's side of an analysis, a choice, a release or a start.
Parameter WAIT = 180;

/// The fields of every task, in the order the reads give them.
Parameter FIELDS = "taskId,kind,title,subject,message,role,roleLabel,state,open,actions,answer,userName,createdAt,completedAt,belongsTo,choices,readOnly";

/// The workflow tasks of the base workspace after its first start: the shortage's decision task open, with no actions
/// of its own and the decision's legal options as its choices, in letter order with the names Contrast gave the
/// product's scenarios; the damp spell's decision task open after it, with the choices inspect and dismiss; every field
/// as the product's task record holds it. The read of one task answers the same task; the list's entity tag answers
/// <code>304</code> when sent back; an unknown query parameter is refused.
Method TestListOnStart()
{
	Set id = ..AwaitDecision(.taskId)
	If '$$$AssertTrue(taskId '= "", "the shortage's decision issue "_id_" has a decision task open within "_..#WAIT_" s") Quit
	Set humidityId = ..AwaitHumidity(.humidityTask)
	If '$$$AssertTrue(humidityTask '= "", "the damp spell's decision "_humidityId_" has a decision task open within "_..#WAIT_" s") Quit

	Set status = ..Http("GET", "/tasks", , , , .answer, .headers)
	If '$$$AssertEquals(status, 200, "GET /tasks: "_..Text(answer)) Quit
	Do $$$AssertEquals(answer.context.%ToJSON(), ##class(Contrast.Workspace).Context(..#WS).%ToJSON(), "with the workspace's context")
	Do $$$AssertEquals($Get(headers("CACHE-CONTROL")), "private, no-cache", "answered private, no-cache")
	Set task = ..Find(answer.items, taskId)
	If '$$$AssertTrue($IsObject(task), "the open tasks hold the decision task "_taskId) Quit
	Do ..AssertRecord(task, taskId)
	Set row = ..Issue(id)
	Do $$$AssertEquals(task.kind_" "_task.role_" "_task.roleLabel, "shortage_decision ContrastDecisions Warehouse manager", "a shortage's decision, routed to the warehouse manager's role")
	Do $$$AssertEquals(task.subject, "Candy canes short: decide what to do ["_..#WS_"/"_id_"]", "its subject says what is asked, then names the workspace and the decision issue")
	Do $$$AssertEquals(task.open_" "_task.state_" "_task.actions.%ToJSON()_" "_..Null(task, "answer")_" "_..Null(task, "userName")_" "_..Null(task, "completedAt"), "1 Unassigned [] null null null", "open, unassigned, no actions of its own, not answered")
	Do $$$AssertEquals(task.belongsTo.%ToJSON(), {"type": "decision_issue", "decisionIssueId": (id), "episodeId": ($List(row, 1)), "evidenceRevision": (+$List(row, 2))}.%ToJSON(), "it belongs to the decision issue and its shortage")
	Set want = []
	For i = 1:1:$Length($List(row, 3), ",") {
		Set letter = $Piece($List(row, 3), ",", i), optionId = ##class(Contrast.Evidence).OptionOfLetter(letter)
		Do want.%Push({"letter": (letter), "optionId": (optionId), "name": (##class(Contrast.AI.Proposal).Label(optionId))})
	}
	Do $$$AssertEquals(task.choices.%ToJSON(), want.%ToJSON(), "its choices are the legal options by letter, with their names")
	Do $$$AssertTrue(task.choices.%Size() > 0, "a decision task has at least one choice")
	Do $$$AssertNotTrue(task.choices.%ToJSON() [ "Approve", "the worklist's own Approve is never a choice")
	Do $$$AssertTrue($Match(task.title, ".+ short: [0-9]+ (due now blocked|orders blocked)"), "its title says what is short: "_task.title)
	Do $$$AssertEquals(task.readOnly, 0, "a decision of a local install's base workspace is not read only")

	Set humidity = ..Find(answer.items, humidityTask)
	If $$$AssertTrue($IsObject(humidity), "the open tasks hold the damp spell's decision task "_humidityTask) {
		Do ..AssertRecord(humidity, humidityTask)
		Do $$$AssertEquals(humidity.kind_" "_humidity.role_" "_humidity.roleLabel, "humidity_decision ContrastInspection Warehouse manager", "a damp spell's decision, routed to the inspection role")
		Do $$$AssertEquals(humidity.choices.%ToJSON(), [{"letter": "A", "optionId": "inspect", "name": "Inspect"}, {"letter": "B", "optionId": "dismiss", "name": "Dismiss"}].%ToJSON(), "its choices inspect and dismiss")
		Do $$$AssertEquals(humidity.belongsTo.type_" "_humidity.belongsTo.decisionIssueId, "humidity_decision "_humidityId, "it belongs to the humidity decision")
		Do $$$AssertEquals(humidity.readOnly, 0, "the humidity decision is not read only on a local install's base workspace")
		Do $$$AssertTrue(..Position(answer.items, taskId) < ..Position(answer.items, humidityTask), "a shortage's decision comes before a damp spell's")
	}
	Set iter = answer.items.%GetIterator()
	While iter.%GetNext(, .each) {
		Set key = ##class(Contrast.Product.Workflow).KeyOf(each.subject)
		Do $$$AssertTrue(each.open && (key '= each.subject) && ($Extract(key, 1, $Length(..#WS) + 1) = (..#WS_"/") || ($Extract(key, 1, 22) = ("Contrast packing "_..#WS_"/"))), "every open task is open and the workspace's own: "_each.taskId_" "_each.subject)
	}

	Set status = ..Http("GET", "/tasks/"_taskId, , , , .one, .oneHeaders)
	If $$$AssertEquals(status, 200, "GET /tasks/"_taskId_": "_..Text(one)) {
		Do $$$AssertEquals(one.task.%ToJSON(), task.%ToJSON(), "the read of one task answers the task the list gives")
		Do $$$AssertEquals(one.context.workspaceId, ..#WS, "with the workspace's context")
	}
	Set tag = $Get(headers("ETAG"))
	Do $$$AssertTrue(tag '= "", "the list carries an entity tag")
	Set extra("If-None-Match") = tag
	Set status = ..Http("GET", "/tasks", , , .extra, , , .text)
	Do $$$AssertEquals(status_" "_$Length(text), "304 0", "the tag sent back answers 304 with no body")
	Set status = ..Http("GET", "/tasks?state=open", , , , .refused)
	Do $$$AssertEquals(status_" "_..Code(refused)_" "_..Field(refused), "400 bad_request state", "a query parameter the read does not take is refused")
}

/// A task is the workspace's only when its subject is exactly one of the workspace's and Contrast's row names it:
/// tasks made here in the product's task table with a subject that differs in case, one with more after the id, one
/// for a packing task that does not exist, one in another workspace, and a second task with the decision task's own
/// subject that the decision issue does not name, are in neither list and each answers <code>404 not_found</code> with
/// the sentence of a number that names no task. So does a number that is not one. The tasks made here are removed.
Method TestExactSubjects()
{
	Set id = ..AwaitDecision(.taskId)
	If '$$$AssertTrue(taskId '= "", "the shortage's decision issue "_id_" has a decision task") Quit
	Set made = ""
	Try {
		For subject = $ZConvert(..#WS, "U")_"/"_id, ..#WS_"/"_id_"x", "Contrast packing "_..#WS_"/pk-1-999999", "zz-tasks-test/"_id, ..#WS_"/"_id {
			Set n = ..MakeTask(subject)
			If n '= "" Set made = made_$ListBuild(n)
		}
		If '$$$AssertEquals($ListLength(made), 5, "five tasks made in the product's task table") Quit
		Set status = ..Http("GET", "/tasks", , , , .answer)
		If '$$$AssertEquals(status, 200, "GET /tasks") Quit
		For i = 1:1:$ListLength(made) {
			Set n = $List(made, i), subject = ..TaskSubject(n)
			Do $$$AssertNotTrue($IsObject(..Find(answer.items, n)) || $IsObject(..Find(answer.recent, n)), "task "_n_" ("_subject_") is in neither list")
			Set status = ..Http("GET", "/tasks/"_n, , , , .one)
			Do $$$AssertEquals(status_" "_..Code(one), "404 not_found", "task "_n_" ("_subject_") answers as one that does not exist")
			Do $$$AssertEquals(..Message(one), "There is no workflow task by that number in this workspace.", "with the sentence of a number that names no task")
		}
		Do $$$AssertTrue($IsObject(..Find(answer.items, taskId)), "the decision task itself is still listed")
		For n = "999999999", "abc", "0", "-4" {
			Set status = ..Http("GET", "/tasks/"_n, , , , .one)
			Do $$$AssertEquals(status_" "_..Code(one)_" "_..Message(one), "404 not_found There is no workflow task by that number in this workspace.", "the number "_n_" answers as a task that does not exist")
		}
	} Catch ex {
		Do $$$AssertFailure("TestExactSubjects raised "_ex.DisplayString())
	}
	For i = 1:1:$ListLength(made) { Do:$List(made, i)'="" ..DropTask($List(made, i)) }
}

/// A task number of another workspace answers as missing on the read, and the objects such a task belongs to are
/// refused as missing on every write a task's buttons send, on a default start: a decision issue and its task made here
/// for a workspace other than the base one. Nothing is written for the base workspace. The rows made here are
/// removed.
Method TestOtherWorkspace()
{
	Set other = "zz-tasks-test", id = "di-1-"_..#PART_"-1-r90", taskNumber = ""
	Do ..Exec("DELETE FROM Contrast_Data.DecisionIssue WHERE workspaceId = ?", other)
	Try {
		Set row = ##class(Contrast.Data.DecisionIssue).%New()
		Set row.workspaceId = other, row.generation = 1, row.id = id, row.subjectKind = "shortage", row.episodeId = "se-1-"_..#PART_"-1"
		Set row.evidenceRevision = 1, row.route = "api", row.simulated = 0, row.state = "awaiting_decision", row.legalOptions = "A,B,C", row.rulesPick = "ask_dock"
		Set row.decisionDigest = $Translate($Justify("", 64), " ", "0"), row.raisedAt = $ZDateTime($ZTimeStamp, 3, 1, 3), row.correlationId = "c-tasks-test-other"
		If '$$$AssertStatusOK(row.%Save(), "a decision issue of another workspace made") Quit
		Set taskNumber = ..MakeTask(other_"/"_id, "ContrastDecisions")
		If '$$$AssertTrue(taskNumber '= "", "its decision task made in the product's task table") Quit
		Set before = ##class(Contrast.Test.Visitors).Footprint(..#WS)
		Set status = ..Http("GET", "/tasks/"_taskNumber, , , , .one)
		Do $$$AssertEquals(status_" "_..Code(one), "404 not_found", "the other workspace's task answers as missing")
		Set status = ..Http("GET", "/tasks", , , , .answer)
		Do $$$AssertNotTrue($IsObject(..Find(answer.items, taskNumber)), "and is not listed")
		Set status = ..Http("POST", "/shortages/se-1-"_..#PART_"-1/decide", {"decisionIssueId": (id), "evidenceRevision": 1, "optionId": "ask_dock"}, ..NewKey(), , .refused)
		Do $$$AssertEquals(status_" "_..Code(refused), "404 not_found", "a choice on the other workspace's decision issue is refused as missing")
		Set status = ..Http("POST", "/weather/decisions/dh-1-ex-fixture-2000010199/decide", {"optionId": "inspect"}, ..NewKey(), , .refused)
		Do $$$AssertEquals(status_" "_..Code(refused), "404 not_found", "a choice on a humidity decision the workspace does not have is refused as missing")
		Set status = ..Http("POST", "/releases/rel-1-999999/packing/start", {}, ..NewKey(), , .refused)
		Do $$$AssertEquals(status_" "_..Code(refused), "404 not_found", "packing started on a release the workspace does not have is refused as missing")
		Set status = ..Http("POST", "/releases/rel-1-999999/cancel", {"reason": "test"}, ..NewKey(), , .refused)
		Do $$$AssertEquals(status_" "_..Code(refused), "404 not_found", "a release the workspace does not have cannot be cancelled")
		Set status = ..Http("POST", "/weather/decisions/dh-1-ex-fixture-2000010199/inspection", {"action": "Done"}, ..NewKey(), , .refused)
		Do $$$AssertEquals(status_" "_..Code(refused), "404 not_found", "no route answers an inspection task")
		Do $$$AssertEquals(##class(Contrast.Test.Visitors).Footprint(..#WS), before, "nothing was written for the base workspace")
	} Catch ex {
		Do $$$AssertFailure("TestOtherWorkspace raised "_ex.DisplayString())
	}
	If taskNumber '= "" Do ..DropTask(taskNumber)
	Do ..Exec("DELETE FROM Contrast_Data.DecisionIssue WHERE workspaceId = ?", other)
}

/// After the choice A on the shortage through its route: once the product has recorded it, the decision task is no
/// longer open and is in <code>recent</code>, completed, answered <code>A</code>, with the time the product completed
/// it; the task is assigned to <code>contrast_sam</code> just before the product's issue workflow call completes it,
/// so <code>userName</code> is <code>contrast_sam</code>. The list's entity tag has moved.
Method TestAfterDecision()
{
	Set id = ..AwaitDecision(.taskId)
	If '$$$AssertTrue(taskId '= "", "the shortage's decision issue "_id_" has a decision task open") Quit
	Set status = ..Http("GET", "/tasks", , , , .before, .headers)
	Set tagBefore = $Get(headers("ETAG"))
	Set row = ..Issue(id)
	Set status = ..Http("POST", "/shortages/"_$List(row, 1)_"/decide", {"decisionIssueId": (id), "evidenceRevision": (+$List(row, 2)), "optionId": "ask_dock"}, ..NewKey(), , .answer)
	If '$$$AssertEquals(status, 202, "the choice A: "_..Text(answer)) Quit
	Set state = ..Await("SELECT state FROM Contrast_Data.DecisionIssue WHERE workspaceId = ? AND id = ?", "decided", ..#WS, id)
	If '$$$AssertEquals(state, "decided", "the decision issue is decided within "_..#WAIT_" s") Quit
	Set status = ..Http("GET", "/tasks", , , , .after, .headers)
	If '$$$AssertEquals(status, 200, "GET /tasks after the choice") Quit
	Do $$$AssertNotTrue($IsObject(..Find(after.items, taskId)), "the decision task is no longer open")
	Set task = ..Find(after.recent, taskId)
	If '$$$AssertTrue($IsObject(task), "it is in recent") Quit
	Do ..AssertRecord(task, taskId)
	Do $$$AssertEquals(task.open_" "_task.state_" "_task.answer, "0 Completed A", "completed in the product, answered A")
	Do $$$AssertEquals(..Null(task, "userName"), "contrast_sam", "the product records the workflow user Contrast answers for, contrast_sam, on a decision sent through its issue workflow call")
	Do $$$AssertTrue(task.completedAt ] task.createdAt, "completed after it was made")
	Do $$$AssertNotEquals($Get(headers("ETAG")), tagBefore, "the entity tag moved")
	Set status = ..Http("GET", "/tasks/"_taskId, , , , .one)
	Do $$$AssertEquals(status_" "_one.task.%ToJSON(), "200 "_task.%ToJSON(), "the read of one task answers it the same, closed")
}

/// After the release of the orders due now: the packing task is open with the task's own two actions, Started and
/// Withdrawn, routed to the packer's role, belonging to the release, read only nowhere. Packing started through the
/// release's route: the task is completed, answered Started, and the product records the packer's workflow user,
/// <code>contrast_packer</code>, as Contrast assigns the task to it before completing it.
Method TestAfterApproval()
{
	Set status = ..Http("POST", "/releases/preview", {"selection": "due_now"}, , , .preview)
	If '$$$AssertEquals(status, 200, "the preview of the orders due now: "_..Text(preview)) Quit
	Set status = ..Http("POST", "/releases", {"previewToken": (preview.previewToken)}, ..NewKey(), , .approved)
	If '$$$AssertEquals(status, 201, "the release approved: "_..Text(approved)) Quit
	Set releaseId = approved.release.releaseId
	Set state = ..Await("SELECT state FROM Contrast_Data.PackingTask WHERE workspaceId = ? AND releaseId = ?", "open", ..#WS, releaseId)
	If '$$$AssertEquals(state, "open", "its packing task is open within "_..#WAIT_" s") Quit
	Set packingTaskId = ..Value("SELECT id FROM Contrast_Data.PackingTask WHERE workspaceId = ? AND releaseId = ?", ..#WS, releaseId)
	Set taskId = ..Value("SELECT workflowTaskId FROM Contrast_Data.PackingTask WHERE workspaceId = ? AND releaseId = ?", ..#WS, releaseId)
	If '$$$AssertTrue(taskId '= "", "the packing task names its task in the product") Quit
	Set status = ..Http("GET", "/tasks", , , , .answer)
	Set task = ..Find(answer.items, taskId)
	If '$$$AssertTrue($IsObject(task), "the open tasks hold the packing task "_taskId) Quit
	Do ..AssertRecord(task, taskId)
	Do $$$AssertEquals(task.kind_" "_task.role_" "_task.roleLabel_" "_task.actions.%ToJSON(), "packing ContrastPacking Packer [""Started"",""Withdrawn""]", "a packing task, routed to the packer's role, with its own two actions")
	Do $$$AssertTrue($Match(task.subject, "Pack release "_releaseId_": [0-9]+ orders?, [0-9]+ baskets? \[Contrast packing "_..#WS_"/"_packingTaskId_"\]"), "its subject says what to pack, then names the workspace and the packing task ("_task.subject_")")
	Do $$$AssertEquals(task.belongsTo.%ToJSON(), {"type": "release", "releaseId": (releaseId), "packingTaskId": (packingTaskId)}.%ToJSON(), "it belongs to the release")
	Do $$$AssertEquals(..Null(task, "choices")_" "_task.readOnly_" "_task.open, "null 0 1", "no choices, not read only, open")
	Set release = ##class(Contrast.Data.Release).KeyIdxOpen(..#WS, releaseId, 0)
	Do $$$AssertEquals(task.title, "Pack release "_releaseId_": "_release.orderCount_" orders, "_release.basketCount_" baskets", "its title gives the release's orders and baskets")

	Set status = ..Http("POST", "/releases/"_releaseId_"/packing/start", {}, ..NewKey(), , .started)
	If '$$$AssertEquals(status, 202, "packing started: "_..Text(started)) Quit
	Set state = ..Await("SELECT state FROM Contrast_Data.PackingTask WHERE workspaceId = ? AND releaseId = ?", "started", ..#WS, releaseId)
	If '$$$AssertEquals(state, "started", "the packing task reads started within "_..#WAIT_" s") Quit
	Set status = ..Http("GET", "/tasks/"_taskId, , , , .one)
	If '$$$AssertEquals(status, 200, "GET /tasks/"_taskId_" after the start") Quit
	Do ..AssertRecord(one.task, taskId)
	Do $$$AssertEquals(one.task.open_" "_one.task.state_" "_one.task.answer_" "_one.task.userName, "0 Completed Started contrast_packer", "completed, answered Started, the packer's workflow user recorded")
	Set status = ..Http("GET", "/tasks", , , , .answer)
	Do $$$AssertTrue($IsObject(..Find(answer.recent, taskId)), "it is in recent")
}

/// The damp spell's decision chosen inspect through its route: the decision task is completed, answered A, with the
/// workflow user contrast_sam recorded; the inspection task the process sends then is open in its own role with its
/// own actions Done and Withdrawn, belongs to the same humidity decision, offers no choices and is not read only,
/// since its own route answers it; the humidity route has none.
Method TestHumidity()
{
	Set id = ..AwaitHumidity(.decisionTask)
	If '$$$AssertTrue(decisionTask '= "", "the damp spell's decision "_id_" has a decision task open") Quit
	Set status = ..Http("POST", "/weather/decisions/"_id_"/decide", {"optionId": "inspect"}, ..NewKey(), , .answer)
	If '$$$AssertEquals(status, 202, "the choice inspect: "_..Text(answer)) Quit
	Set state = ..Await("SELECT state FROM Contrast_Data.DecisionIssue WHERE workspaceId = ? AND id = ?", "decided", ..#WS, id)
	If '$$$AssertEquals(state, "decided", "the humidity decision is decided within "_..#WAIT_" s") Quit
	Set inspection = ""
	For try = 1:1:30 {
		Set inspection = ##class(Contrast.Product.Workflow).FindOpenTask(..#WS_"/"_id, "inspection", 1)
		Quit:inspection'=""
		Hang 1
	}
	If '$$$AssertTrue(inspection '= "", "the inspection task is sent") Quit
	Set status = ..Http("GET", "/tasks", , , , .list)
	If '$$$AssertEquals(status, 200, "GET /tasks after the choice") Quit
	Set decision = ..Find(list.recent, decisionTask)
	If $$$AssertTrue($IsObject(decision), "the damp spell's decision task is in recent") {
		Do ..AssertRecord(decision, decisionTask)
		Do $$$AssertEquals(decision.open_" "_decision.state_" "_decision.answer_" "_..Null(decision, "userName"), "0 Completed A contrast_sam", "completed, answered A, the workflow user contrast_sam recorded")
	}
	Set task = ..Find(list.items, inspection)
	If '$$$AssertTrue($IsObject(task), "the open tasks hold the inspection task "_inspection) Quit
	Do ..AssertRecord(task, inspection)
	Do $$$AssertEquals(task.kind_" "_task.role_" "_task.actions.%ToJSON(), "inspection ContrastInspectors [""Done"",""Withdrawn""]", "an inspection task in its own role with its own two actions")
	Do $$$AssertTrue($Match(task.subject, "Inspect stock at .+ \["_..#WS_"/"_id_"\]"), "its subject says what to inspect and where, then the decision's key ("_task.subject_")")
	Do $$$AssertEquals(task.belongsTo.type_" "_task.belongsTo.decisionIssueId, "humidity_decision "_id, "it belongs to the humidity decision")
	Do $$$AssertEquals(..Null(task, "choices")_" "_task.readOnly_" "_task.open, "null 0 1", "no choices, answerable, open")
	Do $$$AssertTrue(..Position(list.items, inspection) = (list.items.%Size() - 1) || '..Later(list.items, inspection), "inspections come last")
	Set status = ..Http("POST", "/weather/decisions/"_id_"/inspection", {"action": "Done"}, ..NewKey(), , .refused)
	Do $$$AssertEquals(status_" "_..Code(refused), "404 not_found", "the humidity route does not answer the inspection task")
	Do $$$AssertEquals(..TaskStatus(inspection), "Unassigned", "and the read changed nothing in the product")
}

/// <code>recent</code> holds only the tasks the product completed in the last 24 hours, the newest first, at most 20:
/// with completed decision tasks made here, each named by a decision issue of the base workspace's current generation
/// made here, one completed 25 hours ago is in neither list while one completed 23 hours ago is in <code>recent</code>,
/// the oldest there; with twenty more completed in the last half hour, <code>recent</code> holds 20, the newest first,
/// and the one of 23 hours ago has left it. The tasks and rows made here are removed.
Method TestRecentWindow()
{
	Set generation = ..Value("SELECT generation FROM Contrast_Data.Workspace WHERE id = ?", ..#WS)
	Set episodeId = "se-"_generation_"-PART998-1", made = ""
	Do ..Exec("DELETE FROM Contrast_Data.DecisionIssue WHERE workspaceId = ? AND episodeId = ?", ..#WS, episodeId)
	Try {
		Set old = ..MakeCompleted(generation, episodeId, 1, 25 * 3600), made = made_$ListBuild(old)
		Set kept = ..MakeCompleted(generation, episodeId, 2, 23 * 3600), made = made_$ListBuild(kept)
		If '$$$AssertTrue((old '= "") && (kept '= ""), "two completed decision tasks made, 25 and 23 hours old") Quit
		Set status = ..Http("GET", "/tasks", , , , .answer)
		If '$$$AssertEquals(status, 200, "GET /tasks: "_..Text(answer)) Quit
		Do $$$AssertNotTrue($IsObject(..Find(answer.items, old)) || $IsObject(..Find(answer.recent, old)), "the task completed 25 hours ago ("_old_") is in neither list")
		Do $$$AssertTrue($IsObject(..Find(answer.recent, kept)), "the task completed 23 hours ago ("_kept_") is in recent")
		Do $$$AssertEquals(..Position(answer.recent, kept), answer.recent.%Size() - 1, "and is the last there, the oldest")
		Do ..AssertNewestFirst(answer.recent)

		For k = 1:1:20 {
			Set n = ..MakeCompleted(generation, episodeId, k + 2, k * 60)
			If n '= "" Set made = made_$ListBuild(n)
		}
		If '$$$AssertEquals($ListLength(made), 22, "twenty more completed decision tasks made, the oldest 20 minutes old") Quit
		Set status = ..Http("GET", "/tasks", , , , .answer)
		If '$$$AssertEquals(status, 200, "GET /tasks: "_..Text(answer)) Quit
		Do $$$AssertEquals(answer.recent.%Size(), 20, "recent holds 20 tasks at most")
		Do $$$AssertNotTrue($IsObject(..Find(answer.recent, kept)), "the task completed 23 hours ago has left it for newer ones")
		Do $$$AssertNotTrue($IsObject(..Find(answer.items, old)) || $IsObject(..Find(answer.recent, old)), "the task completed 25 hours ago is still in neither list")
		Do ..AssertNewestFirst(answer.recent)
	} Catch ex {
		Do $$$AssertFailure("TestRecentWindow raised "_ex.DisplayString())
	}
	For i = 1:1:$ListLength(made) { Do:$List(made, i)'="" ..DropTask($List(made, i)) }
	Do ..Exec("DELETE FROM Contrast_Data.DecisionIssue WHERE workspaceId = ? AND episodeId = ?", ..#WS, episodeId)
}

/// After the base workspace is reset through its route, no task of the earlier generation is in either list, and each
/// answers <code>404 not_found</code>, although the product still holds it; the new generation's decision task is
/// listed. It resets the workspace, so it runs last on its start.
Method TestAfterReset()
{
	Set earlier = "", deadline = $ZHorolog + ..#WAIT
	For {
		Set status = ..Http("GET", "/tasks", , , , .before)
		If '$$$AssertEquals(status, 200, "GET /tasks before the reset: "_..Text(before)) Quit
		For list = before.items, before.recent {
			Set iter = list.%GetIterator()
			While iter.%GetNext(, .task) { Set earlier = earlier_$ListBuild(task.taskId) }
		}
		If (earlier '= "") || ($ZHorolog > deadline) Quit
		Do ..Pass()
		Hang 2
	}
	If '$$$AssertTrue(earlier '= "", "the workspace has tasks listed before the reset: "_$ListToString(earlier)) Quit
	Set generation = before.context.generation

	Set extra("X-Contrast-Generation") = generation
	Set status = ..Http("POST", "/workspace/reset", "", ..NewKey(), .extra, .reset)
	If '$$$AssertEquals(status, 200, "the workspace is reset: "_..Text(reset)) Quit
	Do ##class(Contrast.Test.Release).Ready("data,python,plan", 60, .failing)
	Set newTask = "", deadline = $ZHorolog + ..#WAIT
	Set sql = "SELECT TOP 1 d.workflowTaskId FROM Contrast_Data.DecisionIssue d JOIN Contrast_Data.Workspace w ON w.id = d.workspaceId AND w.generation = d.generation WHERE d.workspaceId = ? AND d.subjectKind = 'shortage' AND d.state = 'awaiting_decision' AND d.workflowTaskId IS NOT NULL ORDER BY d.raisedAt DESC"
	For {
		Set newTask = ..Value(sql, ..#WS)
		If (newTask '= "") || ($ZHorolog > deadline) Quit
		Do ..Pass()
		Hang 2
	}

	Set status = ..Http("GET", "/tasks", , , , .after)
	If '$$$AssertEquals(status, 200, "GET /tasks after the reset: "_..Text(after)) Quit
	Do $$$AssertEquals(after.context.generation, generation + 1, "the workspace is in its next generation")
	If $$$AssertTrue(newTask '= "", "the new generation's shortage has a decision task within "_..#WAIT_" s") {
		Do $$$AssertTrue($IsObject(..Find(after.items, newTask)), "the new generation's decision task "_newTask_" is listed")
	}
	For i = 1:1:$ListLength(earlier) {
		Set n = $List(earlier, i)
		Do $$$AssertTrue($IsObject(##class(EnsLib.Workflow.TaskResponse).%OpenId(n, 0)), "the product still holds the earlier generation's task "_n)
		Do $$$AssertNotTrue($IsObject(..Find(after.items, n)) || $IsObject(..Find(after.recent, n)), "the earlier generation's task "_n_" is in neither list")
		Set status = ..Http("GET", "/tasks/"_n, , , , .one)
		Do $$$AssertEquals(status_" "_..Code(one)_" "_..Message(one), "404 not_found There is no workflow task by that number in this workspace.", "the earlier generation's task "_n_" answers as one that does not exist")
	}
}

/// On a demo start, each of two visitors reads only the tasks of its own workspace: the decision task of its own
/// shortage, and for the first its packing task. A task number of one visitor answers the other as missing. The writes
/// a task's buttons send name the task's objects by the ids of its own workspace, which count within each workspace:
/// sent by the second visitor with the first visitor's ids before it has objects of its own by those ids, each is
/// refused as missing and writes nothing in either workspace. Read with <code>scenario=base</code>, the shared base
/// workspace's tasks are all read only.
Method TestVisitors()
{
	If ##class(Contrast.Setup).Setting("CONTRAST_DEMO") '= "1" Do $$$AssertSkipped("this start is not a demo start: it has no visitors") Quit
	If ##class(Contrast.Setup).Setting("CONTRAST_TEST_MODE") '= "1" Do $$$AssertSkipped("this demo start is not in test mode") Quit
	If '..Pair(.v1, .v2) Quit
	Try {
		If '..VisitorDecision(v1, .decisionIssueId, .taskId) Quit
		Do v1.%Set("decisionIssueId", decisionIssueId), v1.%Set("taskId", taskId)
		Set releaseId = ..VisitorRelease(v1, .packingTask)
		If releaseId = "" Quit
		Do v1.%Set("releaseId", releaseId), v1.%Set("packingTask", packingTask)

		// V2's writes with V1's ids, each sent only while V2 has no object of its own by that id. The footprint is
		// taken once V1's release has settled: its hand-offs still write after the packing task reads open.
		Set before = ..Settled(v1.workspaceId, v2.workspaceId)
		If '$$$AssertTrue(before '= "", "both workspaces are steady, with no hand-off waiting or running, within "_..#WAIT_" s") Quit
		Set row = ..Issue(v1.decisionIssueId, v1.workspaceId)
		If ..Value("SELECT COUNT(*) FROM Contrast_Data.DecisionIssue WHERE workspaceId = ? AND id = ?", v2.workspaceId, v1.decisionIssueId) = 0 {
			Do ..Refuses(v2, "/shortages/"_$List(row, 1)_"/decide", {"decisionIssueId": (v1.decisionIssueId), "evidenceRevision": (+$List(row, 2)), "optionId": "ask_dock"}, 404, "not_found", "V2 decides on V1's task's decision issue")
		} Else {
			Do $$$AssertSkipped("V2 has a decision issue of its own named "_v1.decisionIssueId_": the choice on V1's is not sent")
		}
		If ..Value("SELECT COUNT(*) FROM Contrast_Data.Release WHERE workspaceId = ? AND id = ?", v2.workspaceId, v1.releaseId) = 0 {
			Do ..Refuses(v2, "/releases/"_v1.releaseId_"/packing/start", {}, 404, "not_found", "V2 starts the packing of V1's task's release")
			Do ..Refuses(v2, "/releases/"_v1.releaseId_"/cancel", {"reason": "test"}, 404, "not_found", "V2 cancels V1's task's release")
		} Else {
			Do $$$AssertSkipped("V2 has a release of its own named "_v1.releaseId_": the two writes on V1's release are not sent")
		}
		Do ..Refuses(v2, "/weather/decisions/dh-1-ex-fixture-2026121103/decide", {"optionId": "inspect"}, 403, "read_only", "V2 chooses on the base workspace's humidity decision")
		Set after = ##class(Contrast.Test.Visitors).Footprint(v1.workspaceId)_" | "_##class(Contrast.Test.Visitors).Footprint(v2.workspaceId)
		Do $$$AssertEquals(after, before, "nothing was written in either workspace")

		If '..VisitorDecision(v2, .decisionIssueId, .taskId) Quit
		Do v2.%Set("decisionIssueId", decisionIssueId), v2.%Set("taskId", taskId)
		For visitor = v1, v2 {
			Set other = $Select(visitor = v1: v2, 1: v1)
			If '..Expect(visitor, "GET", "/tasks", , 200, .answer, "the tasks of "_visitor.workspaceId) Continue
			Do $$$AssertTrue($IsObject(..Find(answer.items, visitor.taskId)), visitor.workspaceId_" reads its own decision task "_visitor.taskId)
			If visitor = v1 Do $$$AssertTrue($IsObject(..Find(answer.items, v1.packingTask)), "V1 reads its own packing task "_v1.packingTask)
			For list = answer.items, answer.recent {
				Set iter = list.%GetIterator()
				While iter.%GetNext(, .task) {
					Do $$$AssertTrue((task.subject [ (visitor.workspaceId_"/")) && '(task.subject [ other.workspaceId), visitor.workspaceId_" reads only its own: task "_task.taskId_" "_task.subject)
				}
			}
			Do ..Expect(visitor, "GET", "/tasks/"_visitor.taskId, , 200, .one, visitor.workspaceId_" reads its own task")
			Set numbers = $ListBuild(other.taskId)
			If other = v1 Set numbers = numbers_$ListBuild(v1.packingTask)
			For i = 1:1:$ListLength(numbers) {
				Set n = $List(numbers, i)
				If ..Expect(visitor, "GET", "/tasks/"_n, , 404, .refused, visitor.workspaceId_" reads the other visitor's task "_n) {
					Do $$$AssertEquals(refused.code_" "_refused.message, "not_found There is no workflow task by that number in this workspace.", "the other visitor's task "_n_" answers as one that does not exist")
				}
			}
		}

		If ..Expect(v1, "GET", "/tasks?scenario=base", , 200, .base, "V1 reads the base workspace's tasks") {
			Do $$$AssertEquals(base.context.workspaceId_" "_base.context.readOnly, "base 1", "the shared base workspace, read only")
			For list = base.items, base.recent {
				Set iter = list.%GetIterator()
				While iter.%GetNext(, .task) {
					Do $$$AssertEquals(task.readOnly, 1, "the base workspace's task "_task.taskId_" is read only for a visitor")
				}
			}
		}
	} Catch ex {
		Do $$$AssertFailure("TestVisitors raised "_ex.DisplayString())
	}
}

// Helpers

/// Asserts that <var>task</var>, as a read answers it, holds every field in order and the values of the product's task
/// record <var>taskId</var>: subject, message, state, actions, answer, workflow user and times.
Method AssertRecord(task As %DynamicObject, taskId As %String)
{
	Set names = "", iter = task.%GetIterator()
	While iter.%GetNext(.name) { Set names = names_$Select(names = "": "", 1: ",")_name }
	Do $$$AssertEquals(names, ..#FIELDS, "task "_taskId_" has every field, in order")
	Set record = ##class(EnsLib.Workflow.TaskResponse).%OpenId(taskId, 0)
	If '$$$AssertTrue($IsObject(record), "task "_taskId_" is a task of the product") Quit
	Do $$$AssertEquals(task.taskId, taskId_"", "its number")
	Do $$$AssertEquals(task.subject, record.%Subject, "its subject as the product holds it")
	Do $$$AssertEquals(task.message, record.%Message, "its message as the product holds it")
	Do $$$AssertEquals(task.state, record.%Status, "its state as the product gives it")
	Set actions = [], list = $ListFromString(record.%Actions)
	For i = 1:1:$ListLength(list) { Do:$List(list, i)'="" actions.%Push($List(list, i)) }
	Do $$$AssertEquals(task.actions.%ToJSON(), actions.%ToJSON(), "its own actions as the product holds them")
	Do $$$AssertEquals(task.role, ##class(Contrast.Product.Workflow).RoleOf(record), "the role it was sent to")
	If task.open {
		Do $$$AssertEquals(..Null(task, "answer")_" "_..Null(task, "completedAt"), "null null", "an open task has no answer and no completion")
	} Else {
		Do $$$AssertEquals(task.answer, record.%Action, "its answer as the product holds it")
		Do $$$AssertEquals(task.completedAt, $Translate($Piece(record.%TaskStatus.TimeCompleted, "."), " ", "T")_"Z", "when the product completed it, in UTC")
	}
	Do $$$AssertEquals($Select(task.%GetTypeOf("userName") = "null": "", 1: task.userName), record.%UserName, "the workflow user the product records on it")
	Do $$$AssertEquals(task.createdAt, $Translate($Piece(record.%TaskStatus.TimeCreated, "."), " ", "T")_"Z", "when the product made it, in UTC")
}

/// Waits for the base workspace's decision issue of its first shortage to await a choice with its decision task named;
/// its id, with <var>taskId</var> the task's number ("" when it did not within <parameter>WAIT</parameter> seconds).
ClassMethod AwaitDecision(Output taskId As %String) As %String
{
	Set taskId = "", id = "", deadline = $ZHorolog + ..#WAIT, episodeId = "se-1-"_..#PART_"-1"
	For {
		Set id = ..Value("SELECT TOP 1 id FROM Contrast_Data.DecisionIssue WHERE workspaceId = ? AND episodeId = ? ORDER BY raisedAt DESC", ..#WS, episodeId)
		If (id '= "") && ($ListGet(..Issue(id), 4) = "awaiting_decision") Set taskId = $ListGet(..Issue(id), 5)
		If (taskId '= "") || ($ZHorolog > deadline) Quit
		Do ..Pass()
		Hang 2
	}
	Quit id
}

/// Waits for the base workspace's humidity decision to await a choice with its decision task named; its id, with
/// <var>taskId</var> the task's number ("" when it did not within <parameter>WAIT</parameter> seconds).
ClassMethod AwaitHumidity(Output taskId As %String) As %String
{
	Set taskId = "", id = "", deadline = $ZHorolog + ..#WAIT
	For {
		Set rs = ##class(%SQL.Statement).%ExecDirect(, "SELECT TOP 1 d.id, d.state, d.workflowTaskId FROM Contrast_Data.DecisionIssue d JOIN Contrast_Data.Workspace w ON w.id = d.workspaceId AND w.generation = d.generation WHERE d.workspaceId = ? AND d.subjectKind = 'humidity' ORDER BY d.raisedAt DESC", ..#WS)
		If rs.%Next() {
			Set id = rs.%GetData(1)
			If rs.%GetData(2) = "awaiting_decision" Set taskId = rs.%GetData(3)
		}
		If (taskId '= "") || ($ZHorolog > deadline) Quit
		Do ..Pass()
		Hang 2
	}
	Quit id
}

/// The columns of decision issue <var>id</var> of <var>ws</var> a test reads: <code>$ListBuild(episodeId,
/// evidenceRevision, legalOptions, state, workflowTaskId)</code>.
ClassMethod Issue(id As %String, ws As %String = {..#WS}) As %List
{
	Set rs = ##class(%SQL.Statement).%ExecDirect(, "SELECT episodeId, evidenceRevision, legalOptions, state, workflowTaskId FROM Contrast_Data.DecisionIssue WHERE workspaceId = ? AND id = ?", ws, id)
	If 'rs.%Next() Quit ""
	Quit $ListBuild(rs.%GetData(1), rs.%GetData(2), rs.%GetData(3), rs.%GetData(4), rs.%GetData(5))
}

/// Waits until <var>sql</var> with <var>args</var> reads <var>want</var>, at most <parameter>WAIT</parameter> seconds;
/// the last value read.
ClassMethod Await(sql As %String, want As %String, args...) As %String
{
	Set deadline = $ZHorolog + ..#WAIT
	For {
		Set value = ..Value(sql, args...)
		If (value = want) || ($ZHorolog > deadline) Quit
		Do ..Pass()
		Hang 2
	}
	Quit value
}

/// One pass of the hand-off worker's test hook in test mode; nothing otherwise, where the production runs it.
ClassMethod Pass()
{
	If ##class(Contrast.Setup).Setting("CONTRAST_TEST_MODE") = "1" Do ##class(Contrast.BS.HandoffWorker).TestRun()
}

/// Makes a task in the product's task table with <var>subject</var>, in <var>role</var>, the actions of a decision
/// task (none), with the request it answers; its number, or "" when it could not be saved. <method>DropTask</method>
/// removes both.
ClassMethod MakeTask(subject As %String, role As %String = "ContrastDecisions") As %String
{
	Set request = ##class(EnsLib.Workflow.TaskRequest).%New()
	Set request.%Subject = subject, request.%Actions = ""
	Set task = ##class(EnsLib.Workflow.TaskResponse).%New()
	Set task.%Subject = subject, task.%RoleName = role, task.%Actions = "", task.%Status = "Unassigned"
	Set task.%TaskStatus.Request = request, task.%TaskStatus.Role = ##class(EnsLib.Workflow.RoleDefinition).%OpenId(role)
	Set task.%TaskStatus.TimeCreated = $ZDateTime($ZTimeStamp, 3, 1, 3)
	If $$$ISERR(task.%Save()) Quit ""
	Quit task.%Id()
}

/// Removes task <var>n</var> made by <method>MakeTask</method> and its request.
ClassMethod DropTask(n As %String)
{
	Set task = ##class(EnsLib.Workflow.TaskResponse).%OpenId(n, 0)
	If '$IsObject(task) Quit
	Set requestId = task.%TaskStatus.RequestGetObjectId()
	Kill task
	Do ##class(EnsLib.Workflow.TaskResponse).%DeleteId(n)
	If requestId '= "" Do ##class(EnsLib.Workflow.TaskRequest).%DeleteId(requestId)
}

/// Makes decision issue <code>di-&lt;generation&gt;-PART998-1-r&lt;revision&gt;</code> of the base workspace, decided, on
/// <var>episodeId</var>, and its decision task in the product's task table, completed with the answer A
/// <var>ago</var> seconds ago and named by the row; the task's number, or "" when either could not be saved.
ClassMethod MakeCompleted(generation As %Integer, episodeId As %String, revision As %Integer, ago As %Integer) As %String
{
	Set id = "di-"_generation_"-PART998-1-r"_revision
	Set n = ..MakeTask(..#WS_"/"_id)
	If n = "" Quit ""
	Set task = ##class(EnsLib.Workflow.TaskResponse).%OpenId(n)
	Set task.%Status = "Completed", task.%Action = "A", task.%TaskStatus.IsComplete = 1
	Set task.%TaskStatus.TimeCreated = ..UtcAgo(ago + 60), task.%TaskStatus.TimeCompleted = ..UtcAgo(ago)
	If $$$ISERR(task.%Save()) Do ..DropTask(n) Quit ""
	Set row = ##class(Contrast.Data.DecisionIssue).%New()
	Set row.workspaceId = ..#WS, row.generation = generation, row.id = id, row.subjectKind = "shortage", row.episodeId = episodeId
	Set row.evidenceRevision = revision, row.route = "api", row.simulated = 0, row.state = "decided", row.legalOptions = "A,B,C", row.rulesPick = "ask_dock"
	Set row.selectedOption = "ask_dock", row.workflowTaskId = n, row.decisionDigest = $Translate($Justify("", 64), " ", "0")
	Set row.raisedAt = $ZDateTime($ZTimeStamp, 3, 1, 3), row.correlationId = "c-tasks-test-recent"
	If $$$ISERR(row.%Save()) Do ..DropTask(n) Quit ""
	Quit n
}

/// The time <var>ago</var> seconds before now, in UTC, as the product keeps a task's times.
ClassMethod UtcAgo(ago As %Integer) As %String
{
	Set now = $ZTimeStamp, seconds = ($Piece(now, ",") * 86400) + ($Piece(now, ",", 2) \ 1) - ago
	Quit $ZDateTime((seconds \ 86400)_","_(seconds # 86400), 3, 1, 3)
}

/// Asserts that every task of <var>list</var> was completed no earlier than the one after it.
Method AssertNewestFirst(list As %DynamicArray)
{
	Set previous = "", ordered = 1, iter = list.%GetIterator()
	While iter.%GetNext(, .task) {
		If (previous '= "") && (task.completedAt ] previous) Set ordered = 0
		Set previous = task.completedAt
	}
	Do $$$AssertTrue(ordered, "recent is the newest first")
}

ClassMethod TaskSubject(n As %String) As %String
{
	Set task = ##class(EnsLib.Workflow.TaskResponse).%OpenId(n, 0)
	Quit $Select($IsObject(task): task.%Subject, 1: "")
}

ClassMethod TaskStatus(n As %String) As %String
{
	Set task = ##class(EnsLib.Workflow.TaskResponse).%OpenId(n, 0)
	Quit $Select($IsObject(task): task.%Status, 1: "")
}

/// The task of number <var>taskId</var> in <var>list</var>, or "".
ClassMethod Find(list As %DynamicArray, taskId As %String) As %DynamicObject
{
	If '$IsObject(list) Quit ""
	Set iter = list.%GetIterator(), found = ""
	While iter.%GetNext(, .task) { If task.taskId = taskId Set found = task }
	Quit found
}

/// The place of task <var>taskId</var> in <var>list</var>, from 0, or -1.
ClassMethod Position(list As %DynamicArray, taskId As %String) As %Integer
{
	Set iter = list.%GetIterator(), at = -1
	While iter.%GetNext(.key, .task) { If task.taskId = taskId Set at = key }
	Quit at
}

/// 1 when a task of another kind than inspection follows task <var>taskId</var> in <var>list</var>.
ClassMethod Later(list As %DynamicArray, taskId As %String) As %Boolean
{
	Set at = ..Position(list, taskId), later = 0, iter = list.%GetIterator()
	While iter.%GetNext(.key, .task) { If (key > at) && (task.kind '= "inspection") Set later = 1 }
	Quit later
}

/// "null" when field <var>name</var> of <var>object</var> is null, else its value.
ClassMethod Null(object As %DynamicObject, name As %String) As %String
{
	Quit $Select(object.%GetTypeOf(name) = "null": "null", 1: object.%Get(name))
}

ClassMethod Message(answer) As %String
{
	Quit $Select($IsObject(answer) && (answer.%GetTypeOf("message") = "string"): answer.message, 1: "")
}

ClassMethod Field(answer) As %String
{
	Quit $Select($IsObject(answer) && $IsObject(answer.details) && (answer.details.%GetTypeOf("field") = "string"): answer.details.field, 1: "")
}

/// The two visitors: the fixture's, or two made here with <method>Contrast.Workspace:IssueVisitor</method>. Each is
/// <code>{"workspaceId", "token"}</code>.
Method Pair(Output v1 As %DynamicObject, Output v2 As %DynamicObject) As %Boolean
{
	Set (v1, v2) = ""
	Set file = ##class(Contrast.Test.Visitors).#VISITORS
	If ##class(%File).Exists(file) {
		Set json = ##class(Contrast.Test.Visitors).Json(file)
		If '$$$AssertTrue($IsObject(json) && $IsObject(json.visitors) && (json.visitors.%Size() >= 2), file_" holds two visitors") Quit 0
		For n = 1, 2 {
			Set entry = json.visitors.%Get(n - 1), token = ""
			Set iter = entry.cookies.%GetIterator()
			While iter.%GetNext(, .cookie) { If cookie.name = "contrast_visitor" Set token = cookie.value }
			Set visitor = {"workspaceId": (entry.workspaceId), "token": (token)}
			If n = 1 { Set v1 = visitor } Else { Set v2 = visitor }
		}
	} Else {
		For n = 1, 2 {
			Set address = "203.0.113."_(((($Job * 11) + n) # 250) + 1)
			If '$$$AssertStatusOK(##class(Contrast.Workspace).IssueVisitor(address, "c-tasks-test-visitors-0001", .visitorId, .token), "a visitor admitted from "_address) Quit
			Set visitor = {"workspaceId": ("v-"_visitorId_"-friday"), "token": (token)}
			If n = 1 { Set v1 = visitor } Else { Set v2 = visitor }
		}
	}
	Quit $IsObject(v1) && $IsObject(v2)
}

/// The footprints of workspaces <var>ws1</var> and <var>ws2</var> once neither has a hand-off running or due and
/// both read the same on three reads two seconds apart; "" when they did not within <parameter>WAIT</parameter>
/// seconds.
ClassMethod Settled(ws1 As %String, ws2 As %String) As %String
{
	Set deadline = $ZHorolog + ..#WAIT, last = "", same = 0
	Set sql = "SELECT COUNT(*) FROM Contrast_Data.Handoff WHERE workspaceId IN (?, ?) AND (state = 'running' OR (state = 'queued' AND nextAttemptAt <= ?))"
	For {
		Set now = ##class(Contrast.Test.Visitors).Footprint(ws1)_" | "_##class(Contrast.Test.Visitors).Footprint(ws2)
		Set busy = ..Value(sql, ws1, ws2, $ZDateTime($ZTimeStamp, 3, 1, 0))
		Set same = $Select((now = last) && (busy = 0): same + 1, 1: 0), last = now
		If same >= 2 Quit
		If $ZHorolog > deadline Set last = "" Quit
		Do ..Pass()
		Hang 2
	}
	Quit last
}

/// The decision issue of the first part's shortage in <var>visitor</var>'s workspace, asked for through the analysis
/// route unless an earlier run did, and its decision task once the product has made it.
Method VisitorDecision(visitor As %DynamicObject, Output decisionIssueId As %String, Output taskId As %String) As %Boolean
{
	Set (decisionIssueId, taskId) = "", ws = visitor.workspaceId
	Set generation = ..Value("SELECT generation FROM Contrast_Data.Workspace WHERE id = ?", ws)
	Set episodeId = "se-"_generation_"-"_..#PART_"-1"
	Set sql = "SELECT TOP 1 id FROM Contrast_Data.DecisionIssue WHERE workspaceId = ? AND episodeId = ? ORDER BY raisedAt DESC"
	Set decisionIssueId = ..Value(sql, ws, episodeId)
	If decisionIssueId = "" {
		If '..Expect(visitor, "POST", "/shortages/"_episodeId_"/analyse", {}, 202, .started, "the analysis of "_episodeId_" in "_ws, 1) Quit 0
		Set decisionIssueId = ..Value(sql, ws, episodeId)
	}
	Set deadline = $ZHorolog + ..#WAIT
	For {
		Set row = ..Issue(decisionIssueId, ws)
		If ($ListGet(row, 4) = "awaiting_decision") && ($ListGet(row, 5) '= "") Set taskId = $ListGet(row, 5) Quit
		If $ZHorolog > deadline Quit
		Do ..Pass()
		Hang 2
	}
	Quit $$$AssertTrue(taskId '= "", "the decision issue "_decisionIssueId_" of "_ws_" has a decision task within "_..#WAIT_" s")
}

/// The release of the orders due now in <var>visitor</var>'s workspace, an earlier run's or one approved now, and its
/// packing task's number in the product once it is open; "" when it failed.
Method VisitorRelease(visitor As %DynamicObject, Output taskId As %String) As %String
{
	Set taskId = "", ws = visitor.workspaceId
	If '..Expect(visitor, "GET", "/releases", , 200, .list, "the releases of "_ws) Quit ""
	If list.items.%Size() > 0 {
		Set releaseId = list.items.%Get(0).releaseId
	} Else {
		If '..Expect(visitor, "POST", "/releases/preview", {"selection": "due_now"}, 200, .preview, "the preview of "_ws) Quit ""
		If '..Expect(visitor, "POST", "/releases", {"previewToken": (preview.previewToken)}, 201, .approved, "the release of "_ws, 1) Quit ""
		Set releaseId = approved.release.releaseId
	}
	Set deadline = $ZHorolog + ..#WAIT
	For {
		Set taskId = ..Value("SELECT workflowTaskId FROM Contrast_Data.PackingTask WHERE workspaceId = ? AND releaseId = ? AND state = 'open'", ws, releaseId)
		If (taskId '= "") || ($ZHorolog > deadline) Quit
		Do ..Pass()
		Hang 2
	}
	If '$$$AssertTrue(taskId '= "", "the packing task of "_releaseId_" in "_ws_" is open within "_..#WAIT_" s") Quit ""
	Quit releaseId
}

/// Sends a request as <var>visitor</var> through the gateway and asserts its status <var>want</var>; 1 then, with
/// the parsed body.
Method Expect(visitor As %DynamicObject, method As %String, path As %String, body As %DynamicObject = "", want As %Integer, Output answer, name As %String, keyed As %Boolean = 0) As %Boolean
{
	Set send = {}, answer = ""
	If visitor.token '= "" Do send.%Set("cookie", visitor.token)
	If method '= "GET" Do send.%Set("X-Contrast-Request", "1")
	If keyed || (method '= "GET") Do send.%Set("Idempotency-Key", ..NewKey())
	If '$$$AssertStatusOK(##class(Contrast.Test.Workspace).Call(method, path, , send, body, .status, .headers, .text), name_": sent") Quit 0
	Set answer = ##class(Contrast.Test.Workspace).Parse(text)
	Quit $$$AssertEquals(status, want, name_": "_method_" "_path_" answers "_want_$Select(status '= want: " ("_$Extract(text, 1, 200)_")", 1: ""))
}

/// Asserts that <var>visitor</var>'s keyed POST of <var>body</var> to <var>path</var> is refused with <var>want</var>
/// and <var>code</var>.
Method Refuses(visitor As %DynamicObject, path As %String, body As %DynamicObject, want As %Integer, code As %String, name As %String)
{
	If ..Expect(visitor, "POST", path, body, want, .answer, name, 1) Do $$$AssertEquals(answer.code, code, name_": "_code)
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

ClassMethod Value(sql As %String, args...) As %String
{
	Quit ##class(Contrast.Test.Release).Value(sql, args...)
}

ClassMethod Exec(sql As %String, args...)
{
	Do ##class(Contrast.Test.Release).Exec(sql, args...)
}

}
