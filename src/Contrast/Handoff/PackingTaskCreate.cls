/// The hand-off that creates a packing task's task in the product's worklist, by sending the packing process its
/// request.
/// <p>The handler keeps its own record in the hand-off row's <code>payload</code>, under <code>send</code>: the request
/// it is about to send, written with the request before anything is sent, then the session the request went in. So a
/// retry, or a pass after a restart, looks the task and the session up by the packing task before it sends again, and
/// one packing task never gets two tasks. A session that ended without a task is reported once as a failed attempt,
/// counted by the worker, and the next attempt sends again.</p>
/// <p>The request goes through the production item <code>Contrast.BS.PackingSender</code>, which no test holds, so it can
/// be sent while the hand-off worker's own item is disabled. No lock and no transaction is held while the product is
/// called or the request is sent.</p>
Class Contrast.Handoff.PackingTaskCreate [ Abstract ]
{

/// The production item the request is sent through.
Parameter SENDER = "Contrast.BS.PackingSender";

/// The process the request starts.
Parameter PROCESS = "Contrast.BP.PackingProcess";

/// How long after its first "not yet" the row of an open packing task with no task id keeps asking the worklist, in
/// seconds: the hand-off worker's window for uncounted "not yet" answers of this kind.
Parameter IDSECONDS = 60;

/// Runs the hand-off <var>handoff</var>, whose object is a packing task. Answers <code>done</code> once the packing
/// task is recorded open or started (<var>productRef</var> the product's task id; a task id found now is stored on
/// the packing task too, and "" only when the worklist has not shown the task of an open packing task by the end of
/// <method>AwaitsId</method>'s wait, or on the table route). A <code>pending</code> packing task whose task the
/// worklist already holds is opened now with that task's id, by the packing process's own call
/// <method>PackingTaskCreated</method> of <class>Contrast.Release</class>, also while its process still waits or
/// after it has ended, so a task that exists is never left unrecorded and nothing is sent again.
/// <code>not_yet</code> while a request it sent is in flight or after it sends one, while an open packing task waits
/// for its task id (<method>AwaitsId</method>), or while the workspace lock is not granted for recording a found task;
/// <code>cancelled</code> for a generation that has ended or a packing task cancelled before its task was created, and
/// <code>failed</code> with <var>message</var> for a disabled packing operation, a send the product refused, or a
/// session that ended without a task.
ClassMethod Run(handoff As Contrast.Data.Handoff, Output productRef As %String, Output message As %String) As %String
{
	Set productRef = "", message = ""
	If '##class(Contrast.BS.HandoffWorker).Live(handoff) Quit "cancelled"
	Set ws = handoff.workspaceId, generation = handoff.generation, id = handoff.objectId
	Set task = ##class(Contrast.Data.PackingTask).KeyIdxOpen(ws, id, 0)
	If '$IsObject(task) {
		Set message = "no packing task "_id
		Quit "failed"
	}
	// A task the worklist holds for a packing task still pending is recorded now, before anything looks at sessions.
	If task.state = "pending" {
		Set found = ..TaskOf(task)
		If found '= "" Quit ..Recorded(handoff, found, .productRef, .message)
	}
	If (task.workflowTaskId '= "") || (task.state = "open") || (task.state = "started") {
		Set productRef = task.workflowTaskId
		If productRef = "" {
			// The task was opened before the worklist showed it: its id is stored now, after the product read.
			Set productRef = ..TaskOf(task)
			If (productRef '= "") && (##class(Contrast.Release).PackingTaskFound(ws, generation, id, productRef) = "retry") Quit "not_yet"
			// The workflow operation may show the task later than the packing process waited for it: the row asks
			// again while its "not yet" answers go uncounted, so the packing task gets the id of the product's task.
			If (productRef = "") && (task.state = "open") && ..AwaitsId(handoff) Quit "not_yet"
		}
		Quit "done"
	}
	If ..InFlight(ws, generation, id) Quit "not_yet"
	Set record = ..Record(handoff)
	If task.state = "cancelled" {
		Set productRef = ..TaskOf(task)
		If productRef '= "" Quit "done"
		Set message = "packing task cancelled before its task was created"
		Quit "cancelled"
	}
	// A request that ended since the first look may still have made the task.
	Set found = ..TaskOf(task)
	If found '= "" Quit ..Recorded(handoff, found, .productRef, .message)
	// A session that ended without a task is reported once, as a counted failure; the attempt after it sends again.
	// A record with no session is a request that was saved but never sent, so it is sent again at once.
	If $IsObject(record) && (record.%GetTypeOf("ended") '= "string") && (record.%GetTypeOf("sessionId") = "number") {
		Set message = ..EndedWhy(record)
		Do record.%Set("ended", message)
		If '..Remember(handoff, record) Quit "not_yet"
		Quit "failed"
	}
	// A disabled packing operation would only queue the task, so nothing is sent and the attempt counts as failed.
	If '##class(Contrast.BP.PackingProcess).Reachable() {
		Set message = "the packing role's operation "_$Parameter("Contrast.BP.PackingProcess", "TARGET")_" is disabled, so the packing task was not created"
		Quit "failed"
	}
	Set request = ##class(Contrast.BP.PackingRequest).%New()
	Set request.workspaceId = ws, request.generation = generation, request.packingTaskId = id
	Set request.handoffId = handoff.id, request.correlationId = handoff.correlationId
	Set record = {"requestId": "", "recordedAt": (..Now())}
	Do record.%Set("sessionId", "", "null")
	Do record.%Set("attempt", handoff.attempts, "number")
	If '..Remember(handoff, record, request) Quit "not_yet"
	If '##class(Contrast.BS.HandoffWorker).Live(handoff) Quit "cancelled"
	Set sc = ..Send(request, .sessionId, .message)
	If sessionId '= "" Do record.%Set("sessionId", +sessionId, "number")
	If $$$ISERR(sc) Do record.%Set("ended", message)
	If (sessionId '= "") || $$$ISERR(sc) Do ..Remember(handoff, record)
	Quit $Select($$$ISERR(sc): "failed", 1: "not_yet")
}

/// The one place that sends to the packing process: an instance of the sender item is made in this process and sends
/// <var>request</var>. <var>sessionId</var> is the session it went in; a refusal gives an error status and
/// <var>message</var>, one sentence with the product's own text.
ClassMethod Send(request As Contrast.BP.PackingRequest, Output sessionId As %Integer, Output message As %String) As %Status
{
	Set sessionId = "", message = "", service = ""
	Try {
		Set sc = ##class(Ens.Director).CreateBusinessService(..#SENDER, .service)
		If $$$ISOK(sc) Set sc = service.SendRequestAsync(..#PROCESS, request)
		If $$$ISOK(sc) Set sessionId = service.%SessionId
	} Catch ex {
		Set sc = ex.AsStatus()
	}
	Kill service
	If $$$ISERR(sc) Set message = $Extract("the packing process was not sent its request: "_$System.Status.GetOneErrorText(sc), 1, 500)
	Quit sc
}

/// 1 while the creation of the packing task's task is in flight: the request of its session is not yet processed, or
/// a packing process of the session is still alive and has not yet both sent the task and had it recorded. A process
/// that only waits for the task's answer is past the creation: once a task with the subject exists and the packing task
/// is no longer <code>pending</code>, nothing is in flight. <var>sessionId</var> is the session found, or "". The
/// session is the one the create row's record names, else the one of the newest request of the packing task. Reads
/// only. The production's message tables are read with embedded SQL, which checks no SQL privilege, so a read of a
/// release answered under the service role can make this check as the worker does.
ClassMethod InFlight(workspaceId As %String, generation As %Integer, packingTaskId As %String, Output sessionId As %Integer) As %Boolean
{
	Set sessionId = ""
	Set row = ..CreateRow(workspaceId, generation, packingTaskId)
	If $IsObject(row) {
		Set record = ..Record(row)
		If $IsObject(record) && (record.%GetTypeOf("sessionId") = "number") Set sessionId = record.sessionId
	}
	If sessionId = "" {
		Set found = ""
		&sql(SELECT TOP 1 h.SessionId INTO :found FROM Ens.MessageHeader h, Contrast_BP.PackingRequest r
			WHERE h.MessageBodyClassName = 'Contrast.BP.PackingRequest' AND h.MessageBodyId = r.ID
			AND r.workspaceId = :workspaceId AND r.generation = :generation AND r.packingTaskId = :packingTaskId ORDER BY h.ID DESC)
		If SQLCODE < 0 Throw ##class(%Exception.SQL).CreateFromSQLCODE(SQLCODE, %msg)
		If SQLCODE = 0 Set sessionId = found
	}
	Quit:sessionId="" 0
	Set status = ""
	&sql(SELECT TOP 1 Status INTO :status FROM Ens.MessageHeader
		WHERE SessionId = :sessionId AND MessageBodyClassName = 'Contrast.BP.PackingRequest' ORDER BY ID DESC)
	If SQLCODE < 0 Throw ##class(%Exception.SQL).CreateFromSQLCODE(SQLCODE, %msg)
	If SQLCODE '= 0 Quit 0
	// Created, queued, delivered, suspended or deferred: not yet processed. Discarded, aborted or in error: ended.
	If $ListFind($ListBuild(1, 2, 3, 5, 6), status) Quit 1
	If $ListFind($ListBuild(4, 7, 8), status) Quit 0
	Set alive = 0
	&sql(SELECT COUNT(*) INTO :alive FROM Ens.BusinessProcess WHERE %SessionId = :sessionId AND %IsCompleted = 0 AND %IsTerminated = 0)
	If SQLCODE < 0 Throw ##class(%Exception.SQL).CreateFromSQLCODE(SQLCODE, %msg)
	If (SQLCODE '= 0) || (+alive = 0) Quit 0
	Set task = ##class(Contrast.Data.PackingTask).KeyIdxOpen(workspaceId, packingTaskId, 0)
	If '$IsObject(task) Quit 0
	If task.state = "pending" Quit 1
	Quit (..TaskOf(task) = "")
}

/// Records the product's task <var>taskId</var>, found by the subject of the row's <code>pending</code> packing task,
/// with the packing process's own call <method>PackingTaskCreated</method> of <class>Contrast.Release</class>, which
/// opens the packing task with the task's id and ends the approval's waiting operation under the workspace lock, or
/// writes nothing when the process recorded it first; a packing task the process opened without the id gets it
/// (<method>PackingTaskFound</method>). Answers <code>done</code> with <var>productRef</var> the task's
/// id; <code>not_yet</code> while the call asks to be made again; <code>cancelled</code> when it refuses, for a
/// cancelled release or an ended generation. Public so a test can meet the packing task as the process may leave it
/// between <method>Run</method>'s read and this call.
ClassMethod Recorded(handoff As Contrast.Data.Handoff, taskId As %String, Output productRef As %String, Output message As %String) As %String
{
	Set productRef = "", message = ""
	Set ws = handoff.workspaceId, generation = handoff.generation, id = handoff.objectId
	Set answer = ##class(Contrast.Release).PackingTaskCreated(ws, generation, id)
	// Opened by the process a moment before without the id, the packing task gets it now.
	If answer = "go" Set answer = ##class(Contrast.Release).PackingTaskFound(ws, generation, id, taskId)
	If answer = "go" {
		Set productRef = taskId
		Quit "done"
	}
	If answer = "retry" Quit "not_yet"
	Set message = "task "_taskId_" exists but was not recorded: the release was cancelled or its generation ended"
	Quit "cancelled"
}

/// 1 while the create row <var>handoff</var> of an open packing task with no task id should ask the worklist again:
/// on the workflow route, until <parameter>IDSECONDS</parameter> after the row's first "not yet", the time the worker
/// leaves such answers uncounted. On the table route there is no product task to wait for, and past that time the row
/// is delivered without an id: the packing task stays open, and a start finds its task by the subject.
ClassMethod AwaitsId(handoff As Contrast.Data.Handoff) As %Boolean
{
	If ##class(Contrast.Setup).Setting("CONTRAST_PACKING_ROUTE") = "table" Quit 0
	Set first = handoff.firstNotYetAt
	If first = "" Quit 1
	Set h = $ZDateTimeH($Extract(first, 1, 19), 3), now = $ZTimeStamp
	Quit (((+now * 86400) + ($Piece(now, ",", 2) \ 1)) - ((+h * 86400) + ($Piece(h, ",", 2) \ 1))) < ..#IDSECONDS
}

/// The newest <code>packing_task_create</code> row of the packing task, or "" when there is none. An approval writes
/// one on both routes; on the table route its packing task is already open, so that row answers <code>done</code>
/// without a send. Reads only.
ClassMethod CreateRow(workspaceId As %String, generation As %Integer, packingTaskId As %String) As Contrast.Data.Handoff
{
	// The row's own property id hides the row id in SQL, so the row id is read as %ID.
	Set rs = ..Rows("SELECT TOP 1 %ID AS rid FROM Contrast_Data.Handoff WHERE workspaceId = ? AND kind = 'packing_task_create' AND objectId = ? AND generation = ? ORDER BY createdAt DESC, %ID DESC", workspaceId, packingTaskId, generation)
	If 'rs.%Next() Quit ""
	Quit ##class(Contrast.Data.Handoff).%OpenId(rs.rid, 0)
}

/// The id of the product's task with the packing task's subject, open or answered, or "".
ClassMethod TaskOf(task As Contrast.Data.PackingTask) As %String
{
	Quit ##class(Contrast.Product.Workflow).FindOpenTask(task.subject, "", 1)
}

/// The record a create row holds under <code>send</code>, or "" when it holds none.
ClassMethod Record(handoff As Contrast.Data.Handoff) As %DynamicObject [ Private ]
{
	Set record = ""
	Try {
		Set payload = ##class(%DynamicObject).%FromJSON(handoff.payload)
		If $IsObject(payload) && (payload.%GetTypeOf("send") = "object") Set record = payload.send
	} Catch ex {
		Set record = ""
	}
	Quit record
}

/// Writes <var>record</var> under <code>send</code> in the row's payload, and with <var>request</var> saves the
/// request first and names it, in one short transaction under the workspace lock. The update matches the row only
/// while it is running under this claim. 0 when the lock was not granted or the claim was lost: nothing is written.
ClassMethod Remember(handoff As Contrast.Data.Handoff, record As %DynamicObject, request As Contrast.BP.PackingRequest = "") As %Boolean [ Private ]
{
	If '##class(Contrast.Workspace).Lock(handoff.workspaceId) Quit 0
	Set done = 0, entry = $TLevel
	Try {
		Set payload = {}
		Try {
			Set payload = ##class(%DynamicObject).%FromJSON(handoff.payload)
		} Catch {
			Set payload = {}
		}
		TStart
		If $IsObject(request) {
			$$$ThrowOnError(request.%Save())
			Do record.%Set("requestId", request.%Id())
		}
		Do payload.%Set("send", record)
		Set text = payload.%ToJSON()
		Set up = ##class(%SQL.Statement).%ExecDirect(, "UPDATE Contrast_Data.Handoff SET payload = ? WHERE %ID = ? AND state = 'running' AND attempts = ? AND claimedAt = ?", text, handoff.%Id(), handoff.attempts, handoff.claimedAt)
		If up.%SQLCODE < 0 Throw ##class(%Exception.SQL).CreateFromSQLCODE(up.%SQLCODE, up.%Message)
		If up.%ROWCOUNT = 1 {
			TCommit
			Set done = 1, handoff.payload = text
		}
	} Catch ex {
		Set done = 0
		Do ##class(Contrast.Log).Write("error", "packing_record_failed", handoff.id_" "_handoff.kind_": the send's record was not written", handoff.correlationId, handoff.workspaceId, handoff.generation)
	}
	While $TLevel > entry {
		TRollback 1
	}
	Do ##class(Contrast.Workspace).Unlock(handoff.workspaceId)
	Quit done
}

/// Why the session of <var>record</var> ended without a task: the error that ended its process, when the production
/// logged one.
ClassMethod EndedWhy(record As %DynamicObject) As %String [ Private ]
{
	Set why = "the packing process ended without creating the packing task"
	Try {
		Quit:record.%GetTypeOf("sessionId")'="number"
		// The production writes the error that ended the process to its event log, under the session.
		Set rs = ..Rows("SELECT Text FROM Ens_Util.Log WHERE SessionId = ? AND Type = 2 AND ConfigName = ? ORDER BY ID DESC", record.sessionId, ..#PROCESS)
		While rs.%Next() {
			Set text = rs.Text
			Continue:$Extract(text)="{"
			If text [ "due to error: " Set text = $Piece(text, "due to error: ", 2, *)
			Set why = why_": "_text
			Quit
		}
	} Catch ex {
	}
	Quit $Extract(why, 1, 500)
}

/// Now, in UTC, as <code>YYYY-MM-DDThh:mm:ssZ</code>.
ClassMethod Now() As %String [ Private ]
{
	Quit $ZDateTime($ZTimeStamp, 3, 7)
}

/// Runs <var>sql</var> with <var>args</var>; an SQL error is thrown.
ClassMethod Rows(sql As %String, args...) As %SQL.StatementResult [ Private ]
{
	Set rs = ##class(%SQL.Statement).%ExecDirect(, sql, args...)
	If rs.%SQLCODE < 0 Throw ##class(%Exception.SQL).CreateFromSQLCODE(rs.%SQLCODE, rs.%Message)
	Quit rs
}

}
