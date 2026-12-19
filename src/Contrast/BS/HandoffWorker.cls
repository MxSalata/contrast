/// <p><b>In short.</b> Claims queued hand-off rows, runs each one's handler class, one row at a time, and records the
/// result. The production item enters by <method>OnProcessInput</method>, which calls <method>Pass</method>; the first
/// start calls <method>Pass</method> directly and the tests <method>TestRun</method>. A pass never holds a transaction
/// or a lock while a handler runs, and never claims one row twice.</p>
/// The hand-off worker: claims queued hand-off rows and runs each one's handler class, one row at a time.
/// <p><method>Pass</method> is the one pass method. The production item calls it every <code>CallInterval</code>
/// seconds while <code>^Contrast.Config("triggers")</code> is 1; the first start and the test hook call it directly.
/// A row's handler is <code>Contrast.Handoff.&lt;Kind&gt;</code> (<method>HandlerClass</method>); a kind whose handler
/// is not compiled stays <code>queued</code>.</p>
/// <p>A pass never holds a transaction or a lock while a handler runs. A row is claimed in a short transaction of its
/// own, and its result is recorded under the workspace lock in one transaction. Only one process claims at a time, so
/// two passes running at once never claim one row twice.</p>
Class Contrast.BS.HandoffWorker Extends Ens.BusinessService [ DependsOn = Contrast.Handoff.PackingTaskCreate ]
{

Parameter ADAPTER = "Ens.InboundAdapter";

/// The kinds that cancel product work; they still run in an expired workspace, for its current generation.
Parameter CANCELKINDS = ",packing_task_cancel,decision_task_cancel,";

/// The two kinds whose handler may answer "raised".
Parameter RAISEKINDS = ",decision_issue_raise,humidity_issue_raise,";

/// The kinds whose "not yet" answers are bounded by a window of 120 seconds from the first one: uncounted inside it,
/// and the row fails at the first "not yet" past it. Any other kind's "not yet" goes uncounted for the packing task's
/// wait for its task id (60 seconds, <parameter>NOTYETWINDOW</parameter>), is then counted, and fails the row at the
/// maximum number of attempts.
Parameter WINDOWKINDS = ",decision_issue_raise,humidity_issue_raise,decision_task_cancel,decision_flag_sync,humidity_flag_sync,";

/// The seconds any other kind's "not yet" answers go uncounted: the packing task's wait for its task id, read from
/// <code>Contrast.Handoff.PackingTaskCreate</code>'s <code>IDSECONDS</code> when this class is compiled (the class is
/// compiled after that one), so the two are one number, and a handler compiled in its place later does not change it.
Parameter NOTYETWINDOW = {##class(Contrast.Handoff.PackingTaskCreate).#IDSECONDS};

/// The class of the humidity decision's failure points. It is called only while it is compiled, so a pass runs the
/// same without it.
Parameter WEATHERCALLBACKS = "Contrast.Weather.Callbacks";

/// Seconds after its first attempt by which a decision_complete row must be delivered.
Parameter DECISIONDEADLINE = 60;

/// Seconds after its claim by which a running row is taken back, as left by a job that stopped.
Parameter TAKEBACK = 120;

/// Seconds a claim waits for another process's claim to end.
Parameter CLAIMWAIT = 10;

/// How many times running a row may end with its result not recorded, one after another, before the row is recorded
/// failed without telling its decision issue or task, so a failure in the record is never retried without end.
Parameter RECORDTRIES = 5;

/// Seconds the sync that removes the cube mark waits for the mark's lock.
Parameter MARKWAIT = 5;

/// Seconds a writer of the cube mark waits for the mark's lock before it fails: longer than the sync, since another
/// writer keeps the lock to the end of its transaction.
Parameter MARKWRITEWAIT = 30;

/// The classes a kept answer may name: the shortage decision's and the humidity decision's, whose callbacks the
/// decision processes call.
Parameter KEPTCALLBACKS = ",Contrast.Shortage,Contrast.Weather.Callbacks,";

/// Starts the install's pending stages, if any wait, then logs the start of the worker's job. The worker's start is
/// one of the two callers that may resume them, since it holds the rights the stages need; the resume returns at
/// once and never runs a stage here. A resume that answers an error is logged, and the worker starts all the same.
Method OnInit() As %Status
{
	Set resumed = ##class(Contrast.Setup).ResumePending()
	If $$$ISERR(resumed) {
		Do ##class(Contrast.Log).Write("warn", "stage_resume_failed", "the pending install stages were not started at the worker's start ("_$System.Status.GetErrorText(resumed)_"); run do ##class(Contrast.Setup).Wait() to start them")
	}
	Do ##class(Contrast.Log).Write("info", "handoff_worker_started", "job "_$Job)
	Quit $$$OK
}

/// Called by the adapter every CallInterval seconds: does nothing until the first start has switched the triggers on,
/// then makes one pass.
Method OnProcessInput(pInput As %RegisteredObject, Output pOutput As %RegisteredObject) As %Status
{
	Set pOutput = ""
	If $Get(^Contrast.Config("triggers")) '= 1 Quit $$$OK
	Quit ..Pass()
}

/// Makes one pass: first records the answers a decision process kept while the workspace was busy
/// (<method>SweepKept</method>), then puts rows left running by a stopped job back to queued (<method>TakeBack</method>), fails the
/// shortage and humidity analyses, the decision_complete rows and the starts of packing whose deadlines have passed
/// (<method>FailLateStarts</method> of <class>Contrast.Release</class>, which logs its own error), then claims
/// and runs due rows one at a time, oldest first, until none is due or <var>limit</var> rows are handled. An error
/// from failing the late analyses is logged (<method>LateKept</method>) and the pass goes on.
/// <var>handled</var> is the number of rows claimed. A row that fails for good tells its decision issue, in the same
/// transaction as its record (<method>TellFailed</method>).
/// <p>Refuses with an error status, and changes nothing, while a transaction is open: a handler must never run inside
/// the caller's transaction. Returns OK whatever each row's result, since each row records its own; an error status
/// means the pass itself could not read or claim rows.</p>
ClassMethod Pass(limit As %Integer = 50, Output handled As %Integer) As %Status
{
	Set handled = 0
	If $TLevel > 0 {
		Quit $$$ERROR($$$GeneralError, "the hand-off pass does not run inside a transaction ($TLEVEL "_$TLevel_")")
	}
	Set sc = $$$OK
	Try {
		Do ..SweepKept()
		Do ..TakeBack()
		Do ..LateKept("shortage", ..FailLateAnalyses("shortage"))
		If ..Provided(..#WEATHERCALLBACKS, "FailLateAnalyses") Do ..LateKept("humidity", ..FailLateAnalyses("humidity"))
		Do ..FailLateDecisions()
		Do ##class(Contrast.Release).FailLateStarts()
		For {
			Quit:(handled >= limit)
			Set rowId = ..Claim(.attempts, .claimedAt)
			Quit:(rowId = "")
			Set handled = handled + 1
			Do ..Work(rowId, attempts, claimedAt)
		}
	} Catch ex {
		Set sc = ex.AsStatus()
	}
	While $TLevel > 0 { TRollback 1 }
	Do ..SyncCubes()
	Quit sc
}

/// Records each answer a decision process kept because the workspace's lock stayed busy through all its attempts:
/// <code>^Contrast.KeptChoice(issueUid) = $ListBuild(callbacks, step, letter, failure, keptAt)</code>, by the product
/// issue's uid. Each is recorded by the very call the process makes at that step, on the class it names
/// (<parameter>KEPTCALLBACKS</parameter>): <code>DecisionCompleted(uid, letter)</code> for <code>decided</code>,
/// <code>AnalysisFailed(uid, failure)</code> for <code>failed</code>; the callback takes the workspace's lock itself.
/// <ul><li><code>go</code> or <code>done</code>: recorded, and the node goes;</li>
/// <li><code>retry</code> (the workspace still busy): the node stays for the next pass, and the other answers of that
/// workspace wait for the next pass too, so a busy workspace holds the pass up for one lock wait, not one for each
/// answer;</li>
/// <li><code>stop</code>, or any other answer, when the callback refused it as late work (it has just written the
/// <code>late_work_refused</code> audit row), or when the issue is final or of an ended generation: one
/// <code>late_work_refused</code> audit row for the decision issue, unless the callback has just written it, and the
/// node goes. While the lock for that check is not granted, the node stays and the callback is not called again;</li>
/// <li><code>stop</code> on an issue still open in the workspace's current generation: the callback failed, so the
/// answer was not recorded and was not late. The node stays and the next pass calls the callback again, with one
/// <code>kept_choice_failed</code> line; after <parameter>RECORDTRIES</parameter> such answers in a row the node is
/// dropped with one <code>kept_choice_not_recorded</code> error line, and the issue stays as it is.</li></ul>
/// <p>Runs outside any transaction, at the start of the pass. A fault in one node is logged once
/// (<code>kept_choice_failed</code>) and leaves that node for the next pass; the other nodes are recorded all the same.
/// A node that names no class or step of ours is logged and removed.</p>
ClassMethod SweepKept() [ Private ]
{
	Set uid = ""
	For {
		Set uid = $Order(^Contrast.KeptChoice(uid))
		Quit:uid=""
		Try {
			Do ..Kept(uid, .busy)
			Kill ^Contrast.HandoffWorker("kept", uid)
		} Catch ex {
			While $TLevel > 0 { TRollback 1 }
			Set cause = ..Cause(ex)
			If $Get(^Contrast.HandoffWorker("kept", uid)) '= cause {
				Set ^Contrast.HandoffWorker("kept", uid) = cause
				Do ##class(Contrast.Log).Write("warn", "kept_choice_failed", "the answer kept for product issue "_uid_" was not recorded ("_cause_"); the next pass tries again")
			}
		}
		If '$Data(^Contrast.KeptChoice(uid)) Kill ^Contrast.HandoffWorker("keptTries", uid)
	}
}

/// Records the kept answer of product issue <var>uid</var>, as <method>SweepKept</method> describes. <var>busy</var>
/// holds the workspaces found busy in this pass, by id: an answer of one of them is left for the next pass.
ClassMethod Kept(uid As %String, ByRef busy) [ Private ]
{
	Set kept = $Get(^Contrast.KeptChoice(uid))
	Set valid = $ListValid(kept) && (kept '= "")
	Set callbacks = $Select(valid: $ListGet(kept, 1), 1: ""), step = $Select(valid: $ListGet(kept, 2), 1: "")
	If (callbacks = "") || (..#KEPTCALLBACKS '[ (","_callbacks_",")) || ((step '= "decided") && (step '= "failed")) {
		Kill ^Contrast.KeptChoice(uid)
		Do ##class(Contrast.Log).Write("warn", "kept_choice_dropped", "the answer kept for product issue "_uid_" names no decision process or step of ours, so it is dropped")
		Quit
	}
	Set method = $Select(step = "decided": "DecisionCompleted", 1: "AnalysisFailed")
	// A class that is not compiled yet leaves its answers for a later pass.
	If '..Provided(callbacks, method) Quit
	Set row = ##class(Contrast.Data.DecisionIssue).ProductIssueUidIdxOpen(uid, 0)
	If $IsObject(row) && $Data(busy(row.workspaceId)) Quit
	Set kind = $Select(step = "decided": "decision", 1: "failed")
	If $Data(^Contrast.KeptChoice(uid, "stop"), audited) {
		// The callback already answered stop on an earlier pass, and only the check of the row is left.
		Set answer = "stop"
	} Else {
		Set before = $Select($IsObject(row): ..Refusals(row), 1: 0)
		Set answer = $ClassMethod(callbacks, method, uid, $Select(step = "decided": $ListGet(kept, 3), 1: $ListGet(kept, 4)))
		If $TLevel > 0 {
			While $TLevel > 0 { TRollback 1 }
			$$$ThrowStatus($$$ERROR($$$GeneralError, "the callback "_method_" left a transaction open"))
		}
		If answer = "retry" {
			Set:$IsObject(row) busy(row.workspaceId) = 1
			Quit
		}
		If (answer = "go") || (answer = "done") {
			Kill ^Contrast.KeptChoice(uid)
			Do ##class(Contrast.Log).Write("info", "kept_choice_recorded", "the answer kept for decision issue "_$Select($IsObject(row): row.id, 1: uid)_" ("_step_") is recorded", $Select($IsObject(row): row.correlationId, 1: ""), $Select($IsObject(row): row.workspaceId, 1: ""), $Select($IsObject(row): row.generation, 1: ""))
			Quit
		}
		Set audited = $IsObject(row) && (..Refusals(row) > before)
		Set ^Contrast.KeptChoice(uid, "stop") = audited
	}
	If '$IsObject(row) {
		Kill ^Contrast.KeptChoice(uid)
		Do ##class(Contrast.Log).Write("warn", "kept_choice_dropped", "the answer kept for product issue "_uid_" names no decision issue of ours, so it is dropped")
		Quit
	}
	If 'audited {
		Set late = ..KeptLate(row, kind, $Parameter(callbacks, "FINALSTATES"))
		If late = "" Set busy(row.workspaceId) = 1 Quit
		If 'late Do ..KeptFailed(uid, row, step) Quit
	}
	Kill ^Contrast.KeptChoice(uid)
	Do ##class(Contrast.Log).Write("info", "kept_choice_late", "the answer kept for decision issue "_row.id_" ("_step_") came too late (the issue was final or no longer waited for it, or its generation had ended), so it is recorded as late work and dropped", row.correlationId, row.workspaceId, row.generation)
}

/// Checks, under the workspace's lock, whether the kept answer of the callback kind <var>kind</var>
/// (<code>decision</code> or <code>failed</code>) for decision issue <var>row</var> came too late: the row is in one of
/// the states <var>finalStates</var> (a comma-delimited list), its generation is not the workspace's current one, or
/// the workspace is not active. If so it writes one <code>late_work_refused</code> audit row, in a transaction of its
/// own and in the workspace's current generation; the detail names the kind, the row's generation and state, and its
/// decision task (<code>workflowTaskId</code>, null when not known). Answers 1 then, also when the workspace has no
/// row any more; 0, with nothing written, when the row is still open in the current generation of an active
/// workspace; "" when the lock is not granted. <var>row</var> is read again under the lock.
ClassMethod KeptLate(row As Contrast.Data.DecisionIssue, kind As %String, finalStates As %String) As %String [ Private ]
{
	Set ws = row.workspaceId, late = 1
	If '##class(Contrast.Workspace).Lock(ws, .generation) Quit ""
	Try {
		If generation '= "" {
			$$$ThrowOnError(row.%Reload())
			Set workspace = ##class(Contrast.Data.Workspace).KeyIdxOpen(ws)
			Set active = $IsObject(workspace) && (workspace.state = "active")
			Set late = (row.generation '= generation) || 'active || (finalStates [ (","_row.state_","))
			If late {
				Set detail = {"kind": (kind), "generation": (row.generation), "state": (row.state)}
				Do detail.%Set("workflowTaskId", row.workflowTaskId, $Select(row.workflowTaskId = "": "null", 1: "string"))
				TStart
				$$$ThrowOnError(##class(Contrast.Engine).Audit(ws, generation, "late_work_refused", "system", row.correlationId, "decision_issue", row.id, detail))
				TCommit
			}
		}
	} Catch ex {
		While $TLevel > 0 { TRollback 1 }
		Do ##class(Contrast.Workspace).Unlock(ws)
		Throw ex
	}
	Do ##class(Contrast.Workspace).Unlock(ws)
	Quit late
}

/// The callback answered <code>stop</code> for the kept answer of product issue <var>uid</var> (decision issue
/// <var>row</var>, step <var>step</var>) while the issue is still open in its workspace's current generation: the
/// record failed (the callback has logged why, <code>callback_failed</code>). The next pass calls the callback again;
/// the first such answer is logged once, and the <parameter>RECORDTRIES</parameter>th in a row drops the node with an
/// error line, leaving the issue as it is.
ClassMethod KeptFailed(uid As %String, row As Contrast.Data.DecisionIssue, step As %String) [ Private ]
{
	Kill ^Contrast.KeptChoice(uid, "stop")
	Set tries = $Increment(^Contrast.HandoffWorker("keptTries", uid))
	If tries < ..#RECORDTRIES {
		If tries = 1 Do ##class(Contrast.Log).Write("warn", "kept_choice_failed", "the answer kept for decision issue "_row.id_" ("_step_") was not recorded: the call that records it failed, as the line callback_failed says; the next pass tries again, up to "_..#RECORDTRIES_" times", row.correlationId, row.workspaceId, row.generation)
		Quit
	}
	Kill ^Contrast.KeptChoice(uid)
	Do ##class(Contrast.Log).Write("error", "kept_choice_not_recorded", "the answer kept for decision issue "_row.id_" ("_step_") was not recorded after "_tries_" tries, so it is dropped; the issue stays "_row.state, row.correlationId, row.workspaceId, row.generation)
}

/// The number of <code>late_work_refused</code> audit rows written for decision issue <var>row</var>, in any
/// generation of its workspace.
ClassMethod Refusals(row As Contrast.Data.DecisionIssue) As %Integer [ Private ]
{
	Set rs = ##class(%SQL.Statement).%ExecDirect(, "SELECT COUNT(*) FROM Contrast_Data.AuditEvent WHERE workspaceId = ? AND type = 'late_work_refused' AND objectType = 'decision_issue' AND objectId = ?", row.workspaceId, row.id)
	If rs.%SQLCODE < 0 Throw ##class(%Exception.SQL).CreateFromSQLCODE(rs.%SQLCODE, rs.%Message)
	Quit $Select(rs.%Next(): +rs.%GetData(1), 1: 0)
}

/// When <code>^Contrast.CubeDirty</code> is set: synchronises our three cubes over our own tables,
/// <code>ContrastShortage</code>, <code>ContrastLotEligibility</code> and <code>ContrastExposure</code>, outside any
/// transaction, then removes the marker only if it still holds the value read before the sync, so a change marked
/// while the sync ran is synchronised by the next pass. Does nothing when the marker is not set. Reads no product
/// figure.
/// <p>An error status names the cube whose sync failed, and the marker is then left set, so check <code>bi</code>
/// reports the wait once it passes 60 seconds. The warning <code>cube_sync_failed</code> is written once for each
/// value of the marker, not on every pass while the failure lasts. Refused, with the marker left as it is, inside a
/// transaction.</p>
/// <p><var>cubes</var> is the comma-separated list of cubes to synchronise; the pass leaves it at our three.</p>
ClassMethod SyncCubes(cubes As %String = "ContrastShortage,ContrastLotEligibility,ContrastExposure") As %Status
{
	Set seen = $Get(^Contrast.CubeDirty)
	Quit:seen="" $$$OK
	If $TLevel > 0 {
		Quit $$$ERROR($$$GeneralError, "the cube sync does not run inside a transaction ($TLEVEL "_$TLevel_")")
	}
	Set sc = $$$OK
	For i = 1:1:$Length(cubes, ",") {
		Set cube = $Piece(cubes, ",", i)
		Try {
			Set one = ##class(%DeepSee.Utils).%SynchronizeCube(cube, 0)
		} Catch ex {
			Set one = ex.AsStatus()
		}
		If $$$ISERR(one) {
			Set sc = $$$ERROR($$$GeneralError, "the cube "_cube_" could not be synchronised")
			If $Get(^||Contrast.CubeSyncWarned) '= seen {
				Do ##class(Contrast.Log).Write("warn", "cube_sync_failed", "the cube "_cube_" could not be synchronised ("_$Extract($System.Status.GetErrorCodes(one), 1, 40)_"); the next pass tries again")
				Set ^||Contrast.CubeSyncWarned = seen
			}
			Quit
		}
	}
	Quit:$$$ISERR(sc) sc
	Kill ^||Contrast.CubeSyncWarned
	// The mark is compared and removed under its lock, which every writer takes (MarkCubes), so a mark written
	// meanwhile is never removed. While a writer holds it, the mark stays and the next pass synchronises again.
	Lock +^Contrast.CubeDirty:..#MARKWAIT
	Quit:'$Test $$$OK
	Kill:($Get(^Contrast.CubeDirty) = seen) ^Contrast.CubeDirty
	Lock -^Contrast.CubeDirty
	Quit $$$OK
}

/// Marks that our cubes need the next pass's sync: sets <code>^Contrast.CubeDirty</code> to <var>stamp</var>, a UTC
/// time stamp (now when ""), followed by a space and a number no mark has had before, so two marks written in one
/// second still differ and the sync never takes a newer one for the one it read. The mark is written under its lock,
/// which <method>SyncCubes</method> takes while it compares and removes the mark; inside a transaction the lock is
/// kept until the transaction ends, so the sync cannot remove the mark of changes not yet committed. The mark is never
/// written without its lock: a lock not granted within <var>wait</var> seconds (<parameter>MARKWRITEWAIT</parameter>
/// when "") throws an error and writes nothing, so the caller's transaction rolls back and its work is done again
/// later, mark and all. Every writer of the mark calls this method.
ClassMethod MarkCubes(stamp As %String = "", wait As %Integer = "")
{
	If stamp = "" Set stamp = $ZDateTime($ZTimeStamp, 3, 1, 0)
	If wait = "" Set wait = ..#MARKWRITEWAIT
	Lock +^Contrast.CubeDirty:wait
	If '$Test $$$ThrowStatus($$$ERROR($$$GeneralError, "the cubes were not marked for the next sync: their mark's lock was busy for "_wait_" seconds"))
	Set ^Contrast.CubeDirty = stamp_" "_$Increment(^Contrast.CubeDirtyCount)
	Lock -^Contrast.CubeDirty
}

/// Fails the late <var>what</var> analyses (<code>shortage</code>, or <code>humidity</code> through the humidity
/// decision's class) and answers the status. In test mode only (<code>CONTRAST_TEST_MODE</code> 1), while
/// <code>^Contrast.TestFailAt("late_analyses", what)</code> is set, it fails none and answers an error instead, so a
/// test sees what a pass does with that error.
ClassMethod FailLateAnalyses(what As %String) As %Status [ Private ]
{
	If ..TestMode() && $Data(^Contrast.TestFailAt("late_analyses", what)) {
		Quit $$$ERROR($$$GeneralError, "the "_what_" analyses past their deadline were not failed, as a test asked")
	}
	If what = "humidity" Quit $ClassMethod(..#WEATHERCALLBACKS, "FailLateAnalyses")
	Quit ##class(Contrast.Shortage).FailLateAnalyses()
}

/// 1 when the setting <code>CONTRAST_TEST_MODE</code> is 1; 0 otherwise, also when it cannot be read.
ClassMethod TestMode() As %Boolean [ Private ]
{
	Set mode = ""
	Try {
		Set mode = ##class(Contrast.Setup).Setting("CONTRAST_TEST_MODE")
	} Catch {
		Set mode = ""
	}
	Quit (mode = "1")
}

/// Logs the status <var>sc</var> of failing the late <var>what</var> analyses (<code>shortage</code> or
/// <code>humidity</code>) when it is an error, once for each error while it lasts, so a pass every few seconds does
/// not repeat the line; the next pass tries again. An OK status clears the note of the last error.
ClassMethod LateKept(what As %String, sc As %Status)
{
	If $$$ISOK(sc) Kill ^||Contrast.LateWarned(what) Quit
	Set codes = $Extract($System.Status.GetErrorCodes(sc), 1, 40)
	Quit:$Get(^||Contrast.LateWarned(what))=codes
	Set ^||Contrast.LateWarned(what) = codes
	Do ##class(Contrast.Log).Write("warn", "late_analyses_not_failed", "the "_what_" analyses past their deadline could not be failed (error "_codes_"); the next pass tries again")
}

/// Test hook: one pass of <method>Pass</method>, for a test that has disabled the production item, so the rows the
/// test queued are handled by this call alone. Only with <code>CONTRAST_TEST_MODE</code> 1; otherwise refused as
/// <code>not_found</code>, and nothing is read or claimed. Answers the pass's own status. It is no route.
ClassMethod TestRun() As %Status
{
	If '..TestMode() Quit ##class(Contrast.Engine).Error("not_found", , "test hooks are off (CONTRAST_TEST_MODE is not 1)")
	Quit ..Pass()
}

/// The handler class of a hand-off kind: <code>Contrast.Handoff.</code> and the kind in PascalCase
/// (<code>decision_complete</code> gives <code>Contrast.Handoff.DecisionComplete</code>); "" for a string that is not
/// one of the eleven kinds.
ClassMethod HandlerClass(kind As %String) As %String
{
	If (kind = "") || $$$ISERR(##class(Contrast.Data.Handoff).kindIsValid(kind)) Quit ""
	Set name = ""
	For i = 1:1:$Length(kind, "_") {
		Set word = $Piece(kind, "_", i)
		Set name = name_$ZConvert($Extract(word), "U")_$Extract(word, 2, *)
	}
	Quit "Contrast.Handoff."_name
}

/// 1 when the kind's handler class is compiled with a class method <code>Run</code>.
/// <p>In test mode only (<code>CONTRAST_TEST_MODE</code> 1), <code>^Contrast.TestFailAt("handler_class", kind)</code>
/// names a class that stands in for the kind's handler class in this answer alone, so a test can give a kind no
/// compiled handler on an instance where every kind has one (a name of no class), and then one of its own (by
/// compiling a class of that name). The worker still runs the kind's own handler class when it claims a row; while
/// the point is set it claims rows of the kind only when the class the point names is compiled. Outside test mode the
/// point is ignored. The test that sets it removes it.</p>
ClassMethod HandlerCompiled(kind As %String) As %Boolean
{
	Set class = ..HandlerClass(kind)
	If class = "" Quit 0
	// The point is read once, before the setting, so the setting is read only while a test has set it, and a test that
	// removes the point meanwhile cannot leave this answer reading a node that is gone.
	Set point = $Get(^Contrast.TestFailAt("handler_class", kind))
	If (point '= "") && ..TestMode() Set class = point
	Set method = ##class(%Dictionary.CompiledMethod).%OpenId(class_"||Run", 0)
	Quit $IsObject(method) && method.ClassMethod
}

/// Whether the work of a hand-off row is still wanted: 1 when the row's generation is its workspace's current
/// generation and the workspace is active; and for a cancel kind (<parameter>CANCELKINDS</parameter>), whatever its
/// generation, while its workspace is active or expired. A cancel of ours closes a product object nobody wants any
/// more, so it is wanted after a reset and after an expiry too: a reset leaves a running cancel to finish, so that no
/// second row of its object runs beside it, and a cancel that fails an attempt is retried as any other row. Reads the
/// workspace row fresh and takes no lock. The worker checks it before it runs a handler and again when it records the
/// result; a handler checks it before its product call and before it records its object.
ClassMethod Live(handoff As Contrast.Data.Handoff) As %Boolean
{
	Set rs = ##class(%SQL.Statement).%ExecDirect(, "SELECT generation, state FROM Contrast_Data.Workspace WHERE id = ?", handoff.workspaceId)
	If rs.%SQLCODE < 0 Throw ##class(%Exception.SQL).CreateFromSQLCODE(rs.%SQLCODE, rs.%Message)
	If 'rs.%Next() Quit 0
	If ..#CANCELKINDS [ (","_handoff.kind_",") Quit (rs.state = "active") || (rs.state = "expired")
	If rs.generation '= handoff.generation Quit 0
	Quit rs.state = "active"
}

/// Claims the next due row, if any, and returns its row id ("" when none is due). The row is the oldest queued row
/// whose next attempt is due, of a kind whose handler is compiled, with no earlier row of the same object still
/// queued and no row of it running. The object is the workspace, the object type and the object id; "oldest" and
/// "earlier" go by createdAt, then by the generation and number of the id as integers, so ho-1-2 comes before ho-1-10.
/// <p>The claim runs in a short transaction of its own, and its update matches the row only while it is still
/// queued: running, one more attempt, claimedAt now, and firstAttemptAt now when it is empty.</p>
ClassMethod Claim(Output attempts As %Integer, Output claimedAt As %TimeStamp) As %String [ Private ]
{
	Set attempts = "", claimedAt = "", rowId = ""
	Lock +^Contrast.HandoffWorker("claim"):..#CLAIMWAIT
	If '$Test {
		Do ##class(Contrast.Log).Write("warn", "handoff_claim_busy", "another pass held the claim for "_..#CLAIMWAIT_" seconds; this pass ends and the next one claims")
		Quit ""
	}
	Try {
		Set now = ..Now()
		Set rs = ##class(%SQL.Statement).%ExecDirect(, "SELECT %ID AS rid, workspaceId, id, kind, objectType, objectId, createdAt FROM Contrast_Data.Handoff WHERE state = 'queued' AND nextAttemptAt <= ?", now)
		If rs.%SQLCODE < 0 Throw ##class(%Exception.SQL).CreateFromSQLCODE(rs.%SQLCODE, rs.%Message)
		While rs.%Next() {
			If '$Data(compiled(rs.kind)) Set compiled(rs.kind) = ..HandlerCompiled(rs.kind)
			Continue:'compiled(rs.kind)
			Set due(rs.createdAt, +$Piece(rs.id, "-", 2), +$Piece(rs.id, "-", 3), rs.rid) = $ListBuild(rs.workspaceId, rs.objectType, rs.objectId, rs.createdAt, rs.id)
		}
		Set created = ""
		For {
			Set created = $Order(due(created))
			Quit:((created = "") || (rowId '= ""))
			Set gen = ""
			For {
				Set gen = $Order(due(created, gen))
				Quit:((gen = "") || (rowId '= ""))
				Set n = ""
				For {
					Set n = $Order(due(created, gen, n))
					Quit:((n = "") || (rowId '= ""))
					Set id = $Order(due(created, gen, n, ""), 1, row)
					If '..Blocked(id, row) Set rowId = id
				}
			}
		}
		If rowId '= "" {
			TStart
			Set up = ##class(%SQL.Statement).%ExecDirect(, "UPDATE Contrast_Data.Handoff SET state = 'running', attempts = attempts + 1, claimedAt = ?, firstAttemptAt = COALESCE(firstAttemptAt, ?) WHERE %ID = ? AND state = 'queued'", now, now, rowId)
			If up.%SQLCODE < 0 Throw ##class(%Exception.SQL).CreateFromSQLCODE(up.%SQLCODE, up.%Message)
			If up.%ROWCOUNT = 1 {
				Set back = ##class(%SQL.Statement).%ExecDirect(, "SELECT attempts, claimedAt FROM Contrast_Data.Handoff WHERE %ID = ?", rowId)
				Do back.%Next()
				Set attempts = back.attempts, claimedAt = back.claimedAt
			} Else {
				Set rowId = ""
			}
			TCommit
		}
	} Catch ex {
		While $TLevel > 0 { TRollback 1 }
		Lock -^Contrast.HandoffWorker("claim")
		Throw ex
	}
	Lock -^Contrast.HandoffWorker("claim")
	Quit rowId
}

/// 1 when another row of the same object stops the row <var>rowId</var> from being claimed: any row of the object
/// that is running, or one that is queued and comes earlier. <var>row</var> holds the workspace, the object type, the
/// object id, createdAt and the id.
ClassMethod Blocked(rowId As %String, row As %List) As %Boolean [ Private ]
{
	Set rs = ##class(%SQL.Statement).%ExecDirect(, "SELECT %ID AS rid, id, state, createdAt FROM Contrast_Data.Handoff WHERE workspaceId = ? AND objectType = ? AND objectId = ? AND state IN ('queued', 'running') AND %ID <> ?", $List(row, 1), $List(row, 2), $List(row, 3), rowId)
	If rs.%SQLCODE < 0 Throw ##class(%Exception.SQL).CreateFromSQLCODE(rs.%SQLCODE, rs.%Message)
	Set blocked = 0
	While 'blocked && rs.%Next() {
		If rs.state = "running" {
			Set blocked = 1
		} Else {
			Set blocked = ..Earlier(rs.createdAt, rs.id, $List(row, 4), $List(row, 5))
		}
	}
	Quit blocked
}

/// 1 when the row written at <var>createdA</var> with id <var>idA</var> comes before the one at <var>createdB</var>
/// with <var>idB</var>.
ClassMethod Earlier(createdA As %TimeStamp, idA As %String, createdB As %TimeStamp, idB As %String) As %Boolean [ Private ]
{
	If createdA '= createdB Quit createdB ] createdA
	Set genA = +$Piece(idA, "-", 2), genB = +$Piece(idB, "-", 2)
	If genA '= genB Quit genA < genB
	Quit +$Piece(idA, "-", 3) < +$Piece(idB, "-", 3)
}

/// Runs one claimed row: the generation check, the handler outside any transaction and lock, then the record.
/// An error while recording puts the row back to queued, uncounted, so the next pass runs it again; after
/// <parameter>RECORDTRIES</parameter> such errors in a row the row is recorded failed with the reason
/// (<method>NotRecorded</method>). A record put back because the workspace lock was busy neither counts as such an
/// error nor clears the count.
ClassMethod Work(rowId As %String, attempts As %Integer, claimedAt As %TimeStamp) [ Private ]
{
	Set handoff = ##class(Contrast.Data.Handoff).%OpenId(rowId, 0)
	If '$IsObject(handoff) Quit
	Set result = "", productRef = "", message = "", error = ""
	Try {
		If '..Live(handoff) {
			Set result = "cancelled"
		} Else {
			Set class = ..HandlerClass(handoff.kind)
			Try {
				Set result = $ClassMethod(class, "Run", handoff, .productRef, .message)
				If $TLevel > 0 {
					While $TLevel > 0 { TRollback 1 }
					Set result = "", error = "handler left a transaction open"
				}
			} Catch ex {
				While $TLevel > 0 { TRollback 1 }
				Set result = "", error = ex.DisplayString()
			}
		}
		// A record put back for a busy workspace lock wrote nothing, so the count of failed records stays.
		If ..Record(handoff, attempts, claimedAt, result, $Get(productRef), $Get(message), error) Kill ^Contrast.HandoffWorker("unrecorded", rowId)
	} Catch ex {
		While $TLevel > 0 { TRollback 1 }
		Do ##class(Contrast.Workspace).Unlock(handoff.workspaceId)
		Set cause = ..Cause(ex), tries = ..Unrecorded(handoff)
		If tries < ..#RECORDTRIES {
			Do ##class(Contrast.Log).Write("error", "handoff_record_failed", handoff.id_" "_handoff.kind_" attempt "_attempts_" not recorded ("_cause_"); queued again, uncounted (try "_tries_" of "_..#RECORDTRIES_")", handoff.correlationId, handoff.workspaceId, handoff.generation)
			Do ..PutBack(rowId, attempts, claimedAt)
		} Else {
			Do ..NotRecorded(handoff, "state = 'running' AND attempts = ? AND claimedAt = ?", $ListBuild(attempts, claimedAt), "its result was not recorded after "_tries_" tries ("_cause_")")
		}
	}
}

/// Counts one more failed record of the row <var>handoff</var>, one after another, and returns the count. The count is
/// kept with the row's createdAt, so a later row that has the same row id starts again from one; its third item notes
/// that <method>NotRecorded</method> has logged that the row could not be written failed either.
ClassMethod Unrecorded(handoff As Contrast.Data.Handoff) As %Integer [ Private ]
{
	Set rowId = handoff.%Id(), kept = $Get(^Contrast.HandoffWorker("unrecorded", rowId)), same = ($ListGet(kept, 1) = handoff.createdAt)
	Set tries = $Select(same: $ListGet(kept, 2), 1: 0) + 1
	Set ^Contrast.HandoffWorker("unrecorded", rowId) = $ListBuild(handoff.createdAt, tries, $Select(same: $ListGet(kept, 3), 1: ""))
	Quit tries
}

/// Records the row <var>handoff</var> failed, with <var>reason</var> as its last error, after its result could not be
/// recorded <parameter>RECORDTRIES</parameter> times in a row: the record or one of the failure points it calls
/// (<method>TellFailed</method>) keeps failing, so this record calls no failure point, and its decision issue or task
/// is not told. It runs in a transaction of its own, under the workspace lock when that is granted, with a
/// <code>handoff_failed</code> audit row; if that fails too, the row alone is written failed. The update matches the
/// row only while <var>where</var> holds, with the values <var>args</var>. One <code>handoff_failed</code> error line
/// says what happened, and the count of failed records is cleared. When the row cannot be written failed either, it
/// stays as it is and the count is kept, so its next failed record comes straight back here; one
/// <code>handoff_not_written</code> error line says so, the first time only.
ClassMethod NotRecorded(handoff As Contrast.Data.Handoff, where As %String, args As %List, reason As %String) [ Private ]
{
	Set rowId = handoff.%Id(), ws = handoff.workspaceId, cid = handoff.correlationId
	Set sql = "UPDATE Contrast_Data.Handoff SET state = 'failed', lastError = ? WHERE %ID = ? AND "_where
	Set a = 2, a(1) = $Extract(reason, 1, 500), a(2) = rowId, matched = 0
	For i = 1:1:$ListLength(args) { Set a($Increment(a)) = $ListGet(args, i) }
	Set locked = ##class(Contrast.Workspace).Lock(ws, .generation)
	Try {
		TStart
		Set up = ##class(%SQL.Statement).%ExecDirect(, sql, a...)
		If up.%SQLCODE < 0 Throw ##class(%Exception.SQL).CreateFromSQLCODE(up.%SQLCODE, up.%Message)
		Set matched = (up.%ROWCOUNT = 1)
		If matched && locked && (generation '= "") {
			$$$ThrowOnError(##class(Contrast.Engine).Audit(ws, generation, "handoff_failed", "system", cid, "handoff", handoff.id, {"kind": (handoff.kind), "attempts": (handoff.attempts)}, .auditId))
		}
		TCommit
	} Catch ex {
		While $TLevel > 0 { TRollback 1 }
		Try {
			Set up = ##class(%SQL.Statement).%ExecDirect(, sql, a...)
			Set matched = (up.%SQLCODE = 0) && (up.%ROWCOUNT = 1)
			If up.%SQLCODE < 0 Set unwritten = "SQLCODE "_up.%SQLCODE
		} Catch again {
			Set unwritten = ..Cause(again)
		}
	}
	If locked Do ##class(Contrast.Workspace).Unlock(ws)
	If '$Data(unwritten) {
		// Written failed, or changed by another process meanwhile: either way the row is no longer counted.
		Kill ^Contrast.HandoffWorker("unrecorded", rowId)
		If matched {
			Do ##class(Contrast.Log).Write("error", "handoff_failed", handoff.id_" "_handoff.kind_" failed: "_reason_"; its decision issue or task was not told of the failure", cid, ws, handoff.generation)
		}
		Quit
	}
	Set kept = $Get(^Contrast.HandoffWorker("unrecorded", rowId))
	Quit:$ListGet(kept, 3)=1
	Set ^Contrast.HandoffWorker("unrecorded", rowId) = $ListBuild($ListGet(kept, 1), $ListGet(kept, 2), 1)
	Do ##class(Contrast.Log).Write("error", "handoff_not_written", handoff.id_" "_handoff.kind_" could not be written failed either ("_unwritten_"): "_reason_"; it stays as it is, and its next failed record tries again", cid, ws, handoff.generation)
}

/// Records a row's result under the workspace lock, in one transaction. The update matches the row only while it is
/// running under this claim; if another process has taken the row since, nothing is changed and nothing counted.
/// The lock not granted puts the row back to queued in two seconds, its attempt not counted, and answers 0; otherwise
/// answers 1 once the record's transaction is committed.
ClassMethod Record(handoff As Contrast.Data.Handoff, attempts As %Integer, claimedAt As %TimeStamp, result As %String, productRef As %String, message As %String, error As %String) As %Boolean [ Private ]
{
	Set rowId = handoff.%Id(), ws = handoff.workspaceId, kind = handoff.kind, cid = handoff.correlationId
	If '##class(Contrast.Workspace).Lock(ws, .generation) {
		Do ##class(Contrast.Log).Write("warn", "handoff_lock_busy", handoff.id_" "_kind_" attempt "_attempts_" recorded on a later pass", cid, ws, handoff.generation)
		Do ..PutBack(rowId, attempts, claimedAt)
		Quit 0
	}
	Set raise = (..#RAISEKINDS [ (","_kind_","))
	If result '= "cancelled", '..Live(handoff) Set result = "cancelled"
	If result = "cancelled" {
		Set state = "cancelled"
	} ElseIf (result = "done") || ((result = "raised") && raise) {
		Set state = "delivered"
	} ElseIf result = "not_yet" {
		Set state = "not_yet"
	} Else {
		If error = "" Set error = $Select(result = "failed": message, 1: "handler returned "_result)
		Set state = "failed"
	}
	Set now = ..Now(), max = ..MaxAttempts(), set = "", args = 0, audit = "", event = "", level = "info"
	If state = "cancelled" {
		Set set = "state = 'cancelled'", audit = "late_work_refused", event = "handoff_cancelled"
		Set detail = {"kind": (kind), "generation": (handoff.generation)}
	} ElseIf state = "delivered" {
		Set set = "state = 'delivered', deliveredAt = ?, productRef = ?", args = 2, args(1) = now, args(2) = $Extract(productRef, 1, 64)
		Set audit = "handoff_delivered", event = "handoff_delivered"
		Set detail = {"kind": (kind), "attempts": (attempts)}
	} ElseIf state = "not_yet" {
		// The first "not yet" time is kept from the row's first such answer and never moved by a later one.
		Set first = handoff.firstNotYetAt, bounded = (..#WINDOWKINDS [ (","_kind_",")), window = ..NotYetWindow(kind)
		If first = "" Set first = now
		Set counted = ..Past(first, now, window)
		If counted && (bounded || (attempts >= max)) {
			Set why = $Select(bounded: "not ready "_window_" seconds after the first not yet", 1: "not ready after "_attempts_" attempts")
			Set set = "state = 'failed', firstNotYetAt = ?, lastError = ?", args = 2, args(1) = first, args(2) = $Extract($Select(message '= "": message, 1: why), 1, 500)
			Set audit = "handoff_failed", event = "handoff_failed", level = "error"
			Set detail = {"kind": (kind), "attempts": (attempts)}
		} Else {
			Set set = "state = 'queued', nextAttemptAt = ?, firstNotYetAt = ?", args = 2, args(1) = ..Now(2), args(2) = first
			If 'counted Set set = set_", attempts = attempts - 1"
			Set event = "handoff_not_yet", level = "debug"
		}
	} ElseIf attempts >= max {
		Set set = "state = 'failed', lastError = ?", args = 1, args(1) = $Extract(error, 1, 500)
		Set audit = "handoff_failed", event = "handoff_failed", level = "error"
		Set detail = {"kind": (kind), "attempts": (attempts)}
	} Else {
		Set set = "state = 'queued', nextAttemptAt = ?, lastError = ?", args = 2, args(1) = ..Now(..Backoff(attempts)), args(2) = $Extract(error, 1, 500)
		Set event = "handoff_retry", level = "warn"
	}
	Set args = args + 3, args(args - 2) = rowId, args(args - 1) = attempts, args(args) = claimedAt
	TStart
	Set up = ##class(%SQL.Statement).%ExecDirect(, "UPDATE Contrast_Data.Handoff SET "_set_" WHERE %ID = ? AND state = 'running' AND attempts = ? AND claimedAt = ?", args...)
	If up.%SQLCODE < 0 Throw ##class(%Exception.SQL).CreateFromSQLCODE(up.%SQLCODE, up.%Message)
	Set matched = (up.%ROWCOUNT = 1)
	If matched && (audit '= "") && (generation '= "") {
		$$$ThrowOnError(##class(Contrast.Engine).Audit(ws, generation, audit, "system", cid, "handoff", handoff.id, detail, .auditId))
	}
	If matched && (audit = "handoff_failed") {
		// The row's object is told of the failure with the last error just written; an error rolls the record back.
		$$$ThrowOnError(handoff.%Reload())
		Do ..TellFailed(handoff)
	}
	// A hand-off that undoes an earlier generation's product side may be the last one its reset waits for.
	If matched && (handoff.targetGeneration < handoff.generation) $$$ThrowOnError(##class(Contrast.Workspace).EndCleanup(ws, handoff.generation))
	TCommit
	Do ##class(Contrast.Workspace).Unlock(ws)
	If matched {
		Do ##class(Contrast.Log).Write(level, event, handoff.id_" "_kind_" attempt "_attempts, cid, ws, handoff.generation)
	} Else {
		Do ##class(Contrast.Log).Write("warn", "handoff_claim_lost", handoff.id_" "_kind_" attempt "_attempts_" was taken by another claim; nothing recorded", cid, ws, handoff.generation)
	}
	Quit 1
}

/// Puts every row still running more than <parameter>TAKEBACK</parameter> seconds after its claim back to queued, due
/// in two seconds, its attempt not counted. Such a row was claimed by a job that stopped before it recorded the result,
/// for example at a restart; while it stays running it holds every later row of its object. Each row is matched by its
/// claim, so a row recorded meanwhile is left as it is, and each one put back is logged.
ClassMethod TakeBack() [ Private ]
{
	Set rs = ##class(%SQL.Statement).%ExecDirect(, "SELECT %ID AS rid, id, kind, workspaceId, generation, correlationId, attempts, claimedAt FROM Contrast_Data.Handoff WHERE state = 'running' AND claimedAt < ?", ..Now(-..#TAKEBACK))
	If rs.%SQLCODE < 0 Throw ##class(%Exception.SQL).CreateFromSQLCODE(rs.%SQLCODE, rs.%Message)
	While rs.%Next() {
		Set stale(rs.rid) = $ListBuild(rs.id, rs.kind, rs.workspaceId, rs.generation, rs.correlationId, rs.attempts, rs.claimedAt)
	}
	Set rid = ""
	For {
		Set rid = $Order(stale(rid), 1, row)
		Quit:(rid = "")
		Continue:'..PutBack(rid, $List(row, 6), $List(row, 7))
		Do ##class(Contrast.Log).Write("warn", "handoff_taken_back", $List(row, 1)_" "_$List(row, 2)_" attempt "_$List(row, 6)_" was still running "_..#TAKEBACK_" seconds after its claim at "_$List(row, 7)_"; queued again, uncounted", $List(row, 5), $List(row, 3), $List(row, 4))
	}
}

/// Puts a claimed row back to queued, due in two seconds, with its attempt not counted, in a transaction of its own.
/// The update matches the row only while it is running under this claim; answers 1 when it did.
ClassMethod PutBack(rowId As %String, attempts As %Integer, claimedAt As %TimeStamp) As %Boolean [ Private ]
{
	TStart
	Set up = ##class(%SQL.Statement).%ExecDirect(, "UPDATE Contrast_Data.Handoff SET state = 'queued', nextAttemptAt = ?, attempts = attempts - 1 WHERE %ID = ? AND state = 'running' AND attempts = ? AND claimedAt = ?", ..Now(2), rowId, attempts, claimedAt)
	If up.%SQLCODE < 0 {
		TRollback 1
		Throw ##class(%Exception.SQL).CreateFromSQLCODE(up.%SQLCODE, up.%Message)
	}
	TCommit
	Quit (up.%ROWCOUNT = 1)
}

/// A decision_complete row not delivered within its deadline after its first attempt fails at once, whatever its
/// attempt count, unless the product has already confirmed its choice (<method>DecisionSpared</method>):
/// that row is left queued for its next attempt, which records the decision, and one line says so. Each is recorded
/// under its workspace lock; a row whose lock is busy is left for the next pass.
ClassMethod FailLateDecisions() [ Private ]
{
	Set cutoff = ..Now(-..#DECISIONDEADLINE)
	Set rs = ##class(%SQL.Statement).%ExecDirect(, "SELECT %ID AS rid FROM Contrast_Data.Handoff WHERE state = 'queued' AND kind = 'decision_complete' AND firstAttemptAt IS NOT NULL AND firstAttemptAt < ?", cutoff)
	If rs.%SQLCODE < 0 Throw ##class(%Exception.SQL).CreateFromSQLCODE(rs.%SQLCODE, rs.%Message)
	While rs.%Next() { Set late(rs.rid) = "" }
	Set rowId = ""
	For {
		Set rowId = $Order(late(rowId))
		Quit:(rowId = "")
		Set handoff = ##class(Contrast.Data.Handoff).%OpenId(rowId, 0)
		Continue:'$IsObject(handoff)
		Set ws = handoff.workspaceId, cid = handoff.correlationId
		If '##class(Contrast.Workspace).Lock(ws, .generation) {
			Continue
		}
		Try {
			Set spared = 0
			If ..Live(handoff) && ..DecisionSpared(handoff) {
				// The product holds the choice already: the next attempt records the decision.
				Set spared = 1
				If '$Data(^Contrast.HandoffWorker("spared", rowId)) {
					Set ^Contrast.HandoffWorker("spared", rowId) = ""
					Do ##class(Contrast.Log).Write("info", "decision_deadline_spared", handoff.id_" "_handoff.kind_" is past its deadline, but the product has confirmed the choice; the next attempt records it", cid, ws, handoff.generation)
				}
			} ElseIf ..Live(handoff) {
				Set set = "state = 'failed', lastError = 'decision deadline passed'", audit = "handoff_failed"
				Set detail = {"kind": (handoff.kind), "attempts": (handoff.attempts)}
			} Else {
				Set set = "state = 'cancelled'", audit = "late_work_refused"
				Set detail = {"kind": (handoff.kind), "generation": (handoff.generation)}
			}
			If 'spared {
				TStart
				Set up = ##class(%SQL.Statement).%ExecDirect(, "UPDATE Contrast_Data.Handoff SET "_set_" WHERE %ID = ? AND state = 'queued'", rowId)
				If up.%SQLCODE < 0 Throw ##class(%Exception.SQL).CreateFromSQLCODE(up.%SQLCODE, up.%Message)
				Set matched = (up.%ROWCOUNT = 1)
				If matched && (generation '= "") {
					$$$ThrowOnError(##class(Contrast.Engine).Audit(ws, generation, audit, "system", cid, "handoff", handoff.id, detail, .auditId))
				}
				If matched && (audit = "handoff_failed") {
					$$$ThrowOnError(handoff.%Reload())
					Do ..TellFailed(handoff)
				}
				TCommit
				If matched Do ##class(Contrast.Log).Write($Select(audit = "handoff_failed": "error", 1: "info"), $Select(audit = "handoff_failed": "handoff_failed", 1: "handoff_cancelled"), handoff.id_" "_handoff.kind_" decision deadline passed", cid, ws, handoff.generation)
				Kill ^Contrast.HandoffWorker("unrecorded", rowId)
			}
		} Catch ex {
			While $TLevel > 0 { TRollback 1 }
			Set cause = ..Cause(ex), tries = ..Unrecorded(handoff)
			If tries < ..#RECORDTRIES {
				Do ##class(Contrast.Log).Write("error", "handoff_record_failed", handoff.id_" "_handoff.kind_" decision deadline not recorded ("_cause_"); the next pass tries again (try "_tries_" of "_..#RECORDTRIES_")", cid, ws, handoff.generation)
			} Else {
				Set giveUp = cause
			}
		}
		Do ##class(Contrast.Workspace).Unlock(ws)
		If $Data(giveUp) {
			Do ..NotRecorded(handoff, "state = 'queued'", "", "decision deadline passed, and the failure was not recorded after "_..#RECORDTRIES_" tries ("_giveUp_")")
			Kill giveUp
		}
	}
}

/// Whether the decision's deadline must spare the decision_complete hand-off <var>handoff</var>: the product has
/// already confirmed the choice it sends, so the next attempt records the decision rather than fail it. That is so
/// when its decision issue already
/// reads <code>decided</code>, <code>superseded</code> or <code>cancelled</code> (the attempt that recorded it could
/// not record its own end while the workspace was busy), or when an attempt of this very row read the issue closed
/// with the choice and found the workspace busy when it went to record it (<code>^Contrast.DecisionConfirmed</code>,
/// set with the row's <code>createdAt</code>, so a later row of the same id is not spared). On a loaded server the
/// product confirms the choice within seconds while the workspace lock stays busy for longer than the 60 seconds, and
/// a decision the product holds must never be reported as one it did not take. It is read here, not in the handler
/// class, so the deadline holds whatever handler is installed for the kind.
ClassMethod DecisionSpared(handoff As Contrast.Data.Handoff) As %Boolean
{
	If $Data(^Contrast.DecisionConfirmed(handoff.workspaceId, handoff.id), mark) # 2 && (mark = handoff.createdAt) Quit 1
	Set row = ##class(Contrast.Data.DecisionIssue).KeyIdxOpen(handoff.workspaceId, handoff.objectId, 0)
	If '$IsObject(row) Quit 0
	Do row.%Reload()
	Quit (",decided,superseded,cancelled," [ (","_row.state_","))
}

/// Tells the failure points of a row just recorded failed, inside the record's transaction and under its workspace
/// lock: the shortage decision's, the packing hand-offs', and the humidity decision's while its class is compiled.
/// Each acts only on its own rows. An error status from one is thrown, so the record rolls back and the row is run
/// again.
ClassMethod TellFailed(handoff As Contrast.Data.Handoff) [ Private ]
{
	$$$ThrowOnError(##class(Contrast.Shortage).HandoffFailed(handoff))
	$$$ThrowOnError(##class(Contrast.Release).PackingHandoffFailed(handoff))
	If ..Provided(..#WEATHERCALLBACKS, "HandoffFailed") {
		$$$ThrowOnError($ClassMethod(..#WEATHERCALLBACKS, "HandoffFailed", handoff))
	}
}

/// 1 when the class method <var>method</var> of <var>class</var> is compiled.
ClassMethod Provided(class As %String, method As %String) As %Boolean
{
	Set compiled = ##class(%Dictionary.CompiledMethod).%OpenId(class_"||"_method, 0)
	Quit $IsObject(compiled) && compiled.ClassMethod
}

/// A short cause for the log, composed from the kind of error and its code, never from its text: "SQLCODE -110",
/// "status 5001", or a system error's name such as "&lt;UNDEFINED&gt;".
ClassMethod Cause(ex As %Exception.AbstractException) As %String
{
	If ex.%IsA("%Exception.SQL") Quit "SQLCODE "_ex.Code
	If ex.%IsA("%Exception.SystemException") Quit $Extract(ex.Name, 1, 40)
	If ex.%IsA("%Exception.StatusException") Quit "status "_$Extract($System.Status.GetErrorCodes(ex.AsStatus()), 1, 40)
	Quit $Extract(ex.%ClassName(1), 1, 60)
}

/// The wait before the next attempt after <var>attempts</var> failed ones: 2 seconds times 2 to the power of
/// attempts minus 1, at most 300 seconds.
ClassMethod Backoff(attempts As %Integer) As %Integer
{
	Set seconds = 2 * (2 ** (attempts - 1))
	Quit $Select(seconds > 300: 300, 1: seconds \ 1)
}

/// The seconds after a row's first "not yet" during which its "not yet" answers are not counted: 120 for the kinds of
/// <parameter>WINDOWKINDS</parameter>; for any other kind, the time the packing task's create row waits for its task
/// id (<parameter>NOTYETWINDOW</parameter>).
ClassMethod NotYetWindow(kind As %String) As %Integer
{
	Quit $Select(..#WINDOWKINDS [ (","_kind_","): 120, 1: ..#NOTYETWINDOW)
}

/// The setting CONTRAST_HANDOFF_MAX_ATTEMPTS, as a whole number of at least 1.
ClassMethod MaxAttempts() As %Integer [ Private ]
{
	Set max = ##class(Contrast.Setup).Setting("CONTRAST_HANDOFF_MAX_ATTEMPTS") \ 1
	Quit $Select(max < 1: 8, 1: max)
}

/// UTC now plus <var>seconds</var>, in the form the hand-off table stores (YYYY-MM-DD hh:mm:ss).
ClassMethod Now(seconds As %Integer = 0) As %TimeStamp [ Private ]
{
	Set ts = $ZTimeStamp, total = (+ts * 86400) + ($Piece(ts, ",", 2) \ 1) + seconds
	Quit $ZDateTime((total \ 86400)_","_(total # 86400), 3, 1, 0)
}

/// 1 when the time stamp <var>now</var> is past the window of <var>window</var> seconds that began at the time stamp
/// <var>first</var>: more than <var>window</var> seconds later, so a "not yet" at the window's very end is still
/// inside it.
ClassMethod Past(first As %TimeStamp, now As %TimeStamp, window As %Integer) As %Boolean
{
	Quit (..Seconds(now) - ..Seconds(first)) > window
}

/// The seconds since the start of the $HOROLOG count of a stored time stamp.
ClassMethod Seconds(ts As %TimeStamp) As %Integer [ Private ]
{
	Set h = $ZDateTimeH(ts, 3)
	Quit (+h * 86400) + ($Piece(h, ",", 2) \ 1)
}

}
