/// Instance tests of why a failed decision is read as failed: <code>failureCause</code> on a shortage's decision issue
/// and on the humidity decision, for each cause a failure's audit line names, null for a row that has not failed and for
/// a failed row whose failure named no cause, and the newest failure of the row's own generation the one read; and the
/// humidity decision's task number, as the shortage's decision gives it. Also the
/// reads of committed data: the raise's delivery, the analysis's completion and a failure, written by a second process
/// in a transaction it holds open, are not read until it commits, and the read does not wait more than its bound. And
/// the weather status's <code>fetchFailure</code>, why the live source shows no fresh reading.
/// <p>Needs a fresh instance; test mode is not needed. The shortage methods write their own workspace of kind
/// <code>base</code>, with a part the product does not hold, and remove it afterwards. The humidity methods plant a
/// humidity decision in the base workspace (a humidity decision is the base workspace's only): one for a damp spell
/// that never happened, and one on the newest episode of the source in use, raised later than any other, so the
/// weather status shows it; each removes every row it wrote. The worker's production item is held for the whole class,
/// so nothing queued here is run.</p>
Class Contrast.Test.FailureCause Extends %UnitTest.TestCase
{

/// The test workspace.
Parameter WS = "test-cause-1";

/// A part the product does not hold, for the rows of the test workspace.
Parameter PART = "PARTFC1";

/// The hour of a damp spell that never happened, for the humidity decision planted in the base workspace.
Parameter SPELL = "2099010200";

/// The evidence revision of the humidity decision planted on the newest episode, which no real decision reaches.
Parameter REVISION = 99;

/// Every cause a failure's audit line names, in the order of the description's list.
Parameter CAUSES = "deadline,raise,decision,reported,evidence,analysis_refused,analysis_unanswered,worklist";

/// 1 when <method>OnBeforeAllTests</method> disabled the worker's production item, so it is enabled again afterwards.
Property WorkerHeld As %Boolean [ InitialExpression = 0 ];

Method OnBeforeAllTests() As %Status
{
	Set ..WorkerHeld = ##class(Contrast.Test.Worker).HoldWorker()
	Quit $$$OK
}

Method OnAfterAllTests() As %Status
{
	Do ##class(Contrast.Test.Worker).ReleaseWorker(..WorkerHeld)
	Set ..WorkerHeld = 0
	Quit $$$OK
}

Method OnBeforeOneTest(testname As %String) As %Status
{
	Do ..Clean()
	Quit $$$OK
}

Method OnAfterOneTest(testname As %String) As %Status
{
	Do ..Clean()
	Quit $$$OK
}

/// A failed shortage decision is read with the cause its failure's audit line names, for each of the eight, by the
/// reader and on the shortage's decision issue as the routes send it.
Method TestShortageCauses()
{
	For i = 1:1:$Length(..#CAUSES, ",") {
		Set cause = $Piece(..#CAUSES, ",", i)
		Do ..Clean(), ..Base()
		Set id = ..Row("failed")
		Do ..Failure(..#WS, id, {"kind": "analysis", "state": "analysing", "cause": (cause)})
		Do $$$AssertEquals(##class(Contrast.API.Shortages).FailureCause(..#WS, 1, id, "failed"), cause, cause_": the reader names the cause")
		Do $$$AssertEquals(..Sent(id), cause, cause_": the shortage's decision issue carries it")
	}
}

/// A failure recorded the product's way is read with its cause: a task answered in the product's worklist is
/// <code>worklist</code>, and an analysis that reported a fault is <code>reported</code>.
Method TestRecordedFailure()
{
	For case = "awaiting_decision:worklist", "analysing:reported" {
		Set state = $Piece(case, ":"), cause = $Piece(case, ":", 2)
		Do ..Clean(), ..Base()
		Set uid = ..Uid(), id = ..Row(state, uid)
		Do $$$AssertEquals(##class(Contrast.Shortage).AnalysisFailed(uid, "the step failed"), "go", state_": the failure is recorded")
		Do $$$AssertEquals(..Col(id, "state"), "failed", state_": the row has failed")
		Do $$$AssertEquals(..Sent(id), cause, state_": and is read with cause "_cause)
	}
}

/// A row that has not failed reads null, even with a failure audited for it earlier; a failed row with no failure
/// audited, or whose failure named no cause or a cause outside the list, reads null too.
Method TestNull()
{
	Do ..Base()
	Set id = ..Row("failed")
	Do $$$AssertEquals(..Sent(id), "null", "a failed row with no failure audited reads null")
	Do ..Failure(..#WS, id, {"kind": "analysis", "state": "analysing"})
	Do $$$AssertEquals(..Sent(id), "null", "nor with a failure that named no cause")
	Do ..Failure(..#WS, id, {"kind": "analysis", "state": "analysing", "cause": "something_else"})
	Do $$$AssertEquals(..Sent(id), "null", "nor with a cause outside the list")
	Do ..Failure(..#WS, id, {"kind": "analysis", "state": "analysing", "cause": "deadline"})
	For state = "raising", "analysing", "awaiting_decision", "deciding", "decided", "superseded", "cancelled" {
		Do ..Set(id, "state", state)
		Do $$$AssertEquals(..Sent(id), "null", state_": a row that has not failed reads null")
		Do $$$AssertEquals(##class(Contrast.API.Shortages).FailureCause(..#WS, 1, id, state), "", state_": and the reader reads nothing for it")
	}
}

/// The newest failure of the row is read, and only in the row's generation: a failure of the row before a retry gives
/// way to the newer one, and an audit line of another generation with the same row id is not read.
Method TestNewestOfGeneration()
{
	Do ..Base()
	Set id = ..Row("failed")
	Do ..Failure(..#WS, id, {"kind": "analysis", "state": "analysing", "cause": "deadline"})
	Do ..Failure(..#WS, id, {"kind": "decision", "state": "awaiting_decision", "cause": "worklist"})
	Do $$$AssertEquals(..Sent(id), "worklist", "the newest failure is read")
	Do ..Failure(..#WS, id, {"kind": "analysis", "state": "analysing", "cause": "raise"}, 2)
	Do $$$AssertEquals(##class(Contrast.API.Shortages).FailureCause(..#WS, 1, id, "failed"), "worklist", "a newer failure of another generation is not read")
	Do $$$AssertEquals(##class(Contrast.API.Shortages).FailureCause(..#WS, 2, id, "failed"), "raise", "and is read in its own generation")
}

/// A failed humidity decision is read with the cause its failure's audit line names, for each of the eight; one
/// that has not failed reads nothing, and one failed with no cause audited reads nothing.
Method TestHumidityCauses()
{
	Set g = ..BaseGeneration(), id = ..HumidityId(g)
	Do ..HumidityRow(g, id, "ex-fixture-"_..#SPELL, 1, "failed")
	Do $$$AssertEquals(##class(Contrast.API.Shortages).FailureCause("base", g, id, "failed"), "", "a failed decision with no failure audited reads nothing")
	For i = 1:1:$Length(..#CAUSES, ",") {
		Set cause = $Piece(..#CAUSES, ",", i)
		Do ..Failure("base", id, {"kind": "analysis", "state": "analysing", "cause": (cause)}, g)
		Do $$$AssertEquals(##class(Contrast.API.Shortages).FailureCause("base", g, id, "failed"), cause, cause_": the reader names the cause")
	}
	Do $$$AssertEquals(##class(Contrast.API.Shortages).FailureCause("base", g, id, "decided"), "", "a decision that has not failed reads nothing")
}

/// The weather status's humidity decision carries <code>failureCause</code>: the cause of a failed decision, and null
/// for one that has not failed. The decision is planted on the newest episode of the source in use.
Method TestHumidityStatus()
{
	Set source = ##class(Contrast.Weather.Status).SourceInUse(), episodeId = ##class(Contrast.Weather.Episodes).Newest(source)
	If '$$$AssertNotEquals(episodeId, "", "the source in use ("_source_") has an episode to show") Quit
	Set g = ..BaseGeneration(), id = ..HumidityId(g, 1)
	Do ..HumidityRow(g, id, episodeId, ..#REVISION, "failed", 1)
	Do ..Failure("base", id, {"kind": "decision", "state": "awaiting_decision", "cause": "worklist"}, g)
	Set decision = ..HumidityDecision()
	If $$$AssertEquals($Select($IsObject(decision): decision.decisionIssueId, 1: ""), id, "the status shows the planted decision") {
		Do $$$AssertEquals(decision.%GetTypeOf("failureCause")_" "_decision.failureCause, "string worklist", "with the cause of its failure")
	}
	Do ..SetHumidity(id, "state", "decided")
	Set decision = ..HumidityDecision()
	If $$$AssertEquals($Select($IsObject(decision): decision.decisionIssueId, 1: ""), id, "the status shows the decision once decided") {
		Do $$$AssertEquals(decision.%GetTypeOf("failureCause"), "null", "and its failureCause is null")
	}
}

/// The weather status's humidity decision carries <code>workflowTaskId</code>, its task's number in the product's
/// worklist, as a shortage's decision does: null before the product gave the task, the number once it did, and null for
/// a simulated issue. The decision is planted on the newest episode of the source in use.
Method TestHumidityTaskNumber()
{
	Set source = ##class(Contrast.Weather.Status).SourceInUse(), episodeId = ##class(Contrast.Weather.Episodes).Newest(source)
	If '$$$AssertNotEquals(episodeId, "", "the source in use ("_source_") has an episode to show") Quit
	Set g = ..BaseGeneration(), id = ..HumidityId(g, 1)
	Do ..HumidityRow(g, id, episodeId, ..#REVISION, "awaiting_decision", 1)
	Set decision = ..HumidityDecision()
	If $$$AssertEquals($Select($IsObject(decision): decision.decisionIssueId, 1: ""), id, "the status shows the planted decision") {
		Do $$$AssertEquals(decision.%GetTypeOf("workflowTaskId"), "null", "with no task number before the product gave the task")
	}
	Do ..SetHumidity(id, "workflowTaskId", "4711")
	Set decision = ..HumidityDecision()
	If $$$AssertEquals($Select($IsObject(decision): decision.decisionIssueId, 1: ""), id, "the status shows the decision once its task is made") {
		Do $$$AssertEquals(decision.%GetTypeOf("workflowTaskId")_" "_decision.workflowTaskId, "string 4711", "with the task's number as text")
	}
	Do ..SetHumidity(id, "simulated", 1)
	Set decision = ..HumidityDecision()
	If $$$AssertEquals($Select($IsObject(decision): decision.decisionIssueId, 1: ""), id, "the status shows a simulated decision") {
		Do $$$AssertEquals(decision.%GetTypeOf("workflowTaskId"), "null", "with no task number, as the product holds none")
	}
}

/// The raise's delivery and the analysis's completion, written by another process in a transaction it holds open, are
/// not shown while it holds them: the read answers within its bound (one wait of a second, however many facts are
/// held) with the raise's time and the analysis's step as they were, and leaves the process's isolation and lock
/// timeout as they were. Once committed, the next read shows both.
Method TestCommittedSteps()
{
	Do ..Base()
	Set id = ..Row("analysing"), handoffId = ..Raise(id)
	Set steps = ..StepsHeld(id, handoffId, "steps", .elapsed, .restored, .louder)
	Do $$$LogMessage("the read with two facts held took "_$FNumber(elapsed, "", 3)_" s")
	Do $$$AssertTrue(elapsed < 1.5, "the read answers within its bound of one second, with room for overhead, while the facts are held")
	Do $$$AssertEquals(louder, 0, "and writes no log line above info")
	Do $$$AssertEquals(restored, 1, "and leaves the process's isolation and lock timeout as they were")
	If $$$AssertTrue($IsObject(steps), "the steps are read while the facts are held") {
		Do $$$AssertEquals(steps.raise.%GetTypeOf("at"), "null", "the raise's delivery not yet committed is not shown")
		Do $$$AssertEquals(steps.analyse.state_" "_steps.analyse.%GetTypeOf("at"), "in_progress null", "nor is the analysis's completion")
	}
	Do $$$AssertEquals(..Released(id), "committed", "the other process commits")
	Set row = ##class(Contrast.Data.DecisionIssue).KeyIdxOpen(..#WS, id)
	Set steps = ##class(Contrast.API.Shortages).Steps(row)
	Do $$$AssertEquals(steps.raise.%GetTypeOf("at"), "string", "once committed the raise's time is shown")
	Do $$$AssertEquals(steps.analyse.state_" "_steps.analyse.%GetTypeOf("at"), "done string", "and the analysis is done, with its time")
}

/// A failure written by another process in a transaction it holds open is not read while it holds it: the read waits
/// for it at most its bound and then reads no cause at all (null), not the row's older committed failure, since a read
/// of committed data cannot step past the newest row while it is held; the next read corrects it. Once committed, the
/// newest failure's cause is read.
Method TestCommittedCause()
{
	Do ..Base()
	Set id = ..Row("failed")
	Do ..Failure(..#WS, id, {"kind": "analysis", "state": "analysing", "cause": "raise"})
	Set cause = ..StepsHeld(id, "", "failure", .elapsed, .restored, .louder)
	Do $$$LogMessage("the read with the failure held took "_$FNumber(elapsed, "", 3)_" s and read '"_cause_"'")
	Do $$$AssertTrue(elapsed < 1.5, "the read answers within its bound of one second, with room for overhead, while the failure is held")
	Do $$$AssertEquals(restored, 1, "and leaves the process's isolation and lock timeout as they were")
	Do $$$AssertEquals(louder, 0, "and writes no log line above info")
	Do $$$AssertEquals(cause, "", "the held newest failure is not read, nor the older committed one: the cause reads null")
	Do $$$AssertEquals(..Released(id), "committed", "the other process commits")
	Do $$$AssertEquals(..Sent(id), "worklist", "once committed, its cause is read")
}

/// A read of committed data that fails for any reason but a held row throws its error, and still puts back the
/// process's isolation and lock timeout as they were before the read, and writes no log line above info.
Method TestCommittedRestore()
{
	Set isolation = $System.SQL.Util.GetOption("IsolationMode"), timeout = $System.SQL.Util.GetOption("ProcessLockTimeout")
	Set floor = ..LogFloor(.cid), held = "", code = ""
	Try {
		Set value = ##class(Contrast.API.Shortages).Committed(1, .held, "SELECT nosuchcolumn FROM Contrast_Data.AuditEvent WHERE workspaceId = ?", ..#WS)
	} Catch ex {
		Set code = $Select(ex.%IsA("%Exception.SQL"): ex.Code, 1: ex.Name)
	}
	Do $$$AssertEquals(code, -29, "a read of a column that does not exist throws its SQL error")
	Do $$$AssertEquals(held, 0, "and is not read as a held row")
	Do $$$AssertEquals($System.SQL.Util.GetOption("IsolationMode"), isolation, "the process's isolation is put back after the error")
	Do $$$AssertEquals($System.SQL.Util.GetOption("ProcessLockTimeout"), timeout, "and so is its lock timeout")
	Do $$$AssertEquals(..Louder(floor, cid), 0, "no log line above info is written")
}

/// The weather status carries <code>fetchFailure</code>: the kept message of the last live fetch that failed while
/// the live source is in use and shows no fresh reading, and null with the replay in use. The source in use and the
/// kept failure are put back as they were, under the weather pass's lock, so no pass runs meanwhile.
Method TestFetchFailure()
{
	Set lock = ##class(Contrast.Weather.Service).#LOCK
	Set source = $Get(^Contrast.Config("setting", "CONTRAST_WEATHER_SOURCE")), had = $Data(^Contrast.Config("setting", "CONTRAST_WEATHER_SOURCE"))
	Set kept = $Get(^Contrast.Weather("fetchFailed")), hadKept = $Data(^Contrast.Weather("fetchFailed"))
	Lock +@lock:##class(Contrast.Weather.Service).#WAITSECONDS
	If '$$$AssertTrue($Test, "the test holds the weather pass's lock") Quit
	Try {
		Set ^Contrast.Config("setting", "CONTRAST_WEATHER_SOURCE") = "live"
		Set ^Contrast.Weather("fetchFailed") = $ListBuild(##class(Contrast.Weather.Readings).Now(), "a failed fetch planted by the test")
		If ##class(Contrast.Weather.Status).Freshness("live", ##class(Contrast.Weather.Readings).Newest("live")) '= "fresh" {
			$$$ThrowOnError(##class(Contrast.Weather.Status).Read("base", .status))
			Do $$$AssertEquals(status.fetchFailure.message, "a failed fetch planted by the test", "the live source with no fresh reading says why")
		} Else {
			Do $$$AssertFailure("setup: the instance has a fresh live reading, so no failure is shown")
		}
		Set ^Contrast.Config("setting", "CONTRAST_WEATHER_SOURCE") = "fixture"
		$$$ThrowOnError(##class(Contrast.Weather.Status).Read("base", .status))
		Do $$$AssertEquals(status.%GetTypeOf("fetchFailure"), "null", "the replay in use shows none")
	} Catch ex {
		Do $$$AssertFailure("the test threw: "_ex.DisplayString())
	}
	If had { Set ^Contrast.Config("setting", "CONTRAST_WEATHER_SOURCE") = source } Else { Kill ^Contrast.Config("setting", "CONTRAST_WEATHER_SOURCE") }
	If hadKept { Set ^Contrast.Weather("fetchFailed") = kept } Else { Kill ^Contrast.Weather("fetchFailed") }
	Lock -@lock
}

// ---- The second process ----

/// Starts the second process (<method>Hold</method>) for decision issue <var>id</var> and, once it holds its writes,
/// reads: <var>what</var> <code>steps</code> gives the issue's steps, <code>failure</code> its failure's cause. Returns
/// what was read, with <var>elapsed</var> the read's seconds, <var>restored</var> 1 when the process's isolation and
/// lock timeout were as before, and <var>louder</var> our log lines above info written during the read, by this
/// process or a worker it handed a line to (<method>Louder</method>). The gate stays closed until <method>Released</method>.
ClassMethod StepsHeld(id As %String, handoffId As %String, what As %String, Output elapsed As %Numeric, Output restored As %Boolean, Output louder As %Integer)
{
	Set elapsed = 0, restored = 0, louder = -1
	Kill ^Contrast.TestHold(id)
	Lock +^Contrast.TestGate(id):5
	If '$Test Quit ""
	Job ##class(Contrast.Test.FailureCause).Hold(..#WS, id, handoffId, what)
	For i = 1:1:300 { Quit:$Get(^Contrast.TestHold(id))="held"  Quit:$Get(^Contrast.TestHold(id))="error"  Hang 0.05 }
	If $Get(^Contrast.TestHold(id)) '= "held" Quit ""
	Set isolation = $System.SQL.Util.GetOption("IsolationMode"), timeout = $System.SQL.Util.GetOption("ProcessLockTimeout")
	Set floor = ..LogFloor(.cid), t0 = $ZHorolog
	If what = "steps" {
		Set out = ##class(Contrast.API.Shortages).Steps(##class(Contrast.Data.DecisionIssue).KeyIdxOpen(..#WS, id))
	} Else {
		Set out = ##class(Contrast.API.Shortages).FailureCause(..#WS, 1, id, "failed")
	}
	Set elapsed = $ZHorolog - t0, louder = ..Louder(floor, cid)
	Set restored = (isolation = $System.SQL.Util.GetOption("IsolationMode")) && (timeout = $System.SQL.Util.GetOption("ProcessLockTimeout"))
	Quit out
}

/// The id of the newest row of the event log, where our log lines are written, before a read. The read gets a
/// correlation id of its own in <var>cid</var>: every line it writes without naming one carries it
/// (<method>Contrast.Log.Compose</method>), so the lines of the read are told apart from those other processes write
/// meanwhile (the hand-off worker's retries, the product's loop, another test's job). A process that already has one
/// keeps it.
ClassMethod LogFloor(Output cid As %String) As %Integer
{
	Set cid = $Get(^||Contrast.Request("cid"))
	If cid = "" Set (cid, ^||Contrast.Request("cid")) = "c-failure-cause-"_$Job_"-"_$Translate($ZTimeStamp, ",.")
	Quit +$Order(^Ens.Util.LogD(""), -1)
}

/// Our log lines above <var>floor</var> at a level above info (a warning, an error, an assert or an alert) that carry
/// the read's correlation id <var>cid</var>, written by any process: a line written inside a transaction is written by
/// a work-queue worker, another process, so the lines are told apart by the id they carry, not by the process that
/// wrote them. Ours are those whose source is one of <class>Contrast.Log</class>'s two. The id
/// <method>LogFloor</method> gave the process is taken off again.
ClassMethod Louder(floor As %Integer, cid As %String) As %Integer
{
	Kill:$Get(^||Contrast.Request("cid"))=cid ^||Contrast.Request("cid")
	Set rs = ##class(%SQL.Statement).%ExecDirect(, "SELECT COUNT(*) FROM Ens_Util.Log WHERE ID > ? AND SourceClass IN ('Contrast.API', 'Contrast.Setup') AND Type IN (1, 2, 3, 6) AND Text [ ?", floor, """cid"":"""_cid_"""")
	Quit $Select(rs.%Next(): rs.%GetData(1), 1: -1)
}

/// Opens the gate of decision issue <var>id</var>'s second process and waits for it to end; returns how it ended.
ClassMethod Released(id As %String) As %String
{
	Lock -^Contrast.TestGate(id)
	For i = 1:1:300 { Quit:$Get(^Contrast.TestHold(id))="committed"  Quit:$Get(^Contrast.TestHold(id))="rolled back"  Quit:$Get(^Contrast.TestHold(id))="error"  Hang 0.05 }
	Quit $Get(^Contrast.TestHold(id))
}

/// The second process: under the workspace's lock and in one transaction, as the worker and the analysis's callbacks
/// write, <var>what</var> <code>steps</code> marks the raise hand-off <var>handoffId</var> delivered and audits the
/// analysis of <var>id</var> completed; <code>failure</code> audits a failure of <var>id</var> with cause
/// <code>worklist</code>. It then holds the transaction open until the test opens the gate (thirty seconds at most,
/// then it rolls back), and commits.
ClassMethod Hold(ws As %String, id As %String, handoffId As %String, what As %String)
{
	Set ^Contrast.TestHold(id) = "started"
	If '##class(Contrast.Workspace).Lock(ws) Set ^Contrast.TestHold(id) = "error" Quit
	Try {
		Set cid = ..Cid()
		TStart
		If what = "steps" {
			Set rs = ##class(%SQL.Statement).%ExecDirect(, "UPDATE Contrast_Data.Handoff SET state = 'delivered', deliveredAt = ? WHERE workspaceId = ? AND id = ?", ..Utc(0), ws, handoffId)
			If rs.%ROWCOUNT '= 1 $$$ThrowStatus($$$ERROR($$$GeneralError, "the raise was not marked delivered"))
			$$$ThrowOnError(##class(Contrast.Engine).Audit(ws, 1, "analysis_completed", "system", cid, "decision_issue", id, {}))
		} Else {
			$$$ThrowOnError(##class(Contrast.Engine).Audit(ws, 1, "handoff_failed", "system", cid, "decision_issue", id, {"kind": "decision", "state": "awaiting_decision", "cause": "worklist"}))
		}
		Set ^Contrast.TestHold(id) = "held"
		Lock +^Contrast.TestGate(id):30
		Set open = $Test
		If open {
			TCommit
		} Else {
			TRollback 1
		}
		Lock -^Contrast.TestGate(id)
		Set ^Contrast.TestHold(id) = $Select(open: "committed", 1: "rolled back")
	} Catch ex {
		While $TLevel > 0 { TRollback 1 }
		Set ^Contrast.TestHold(id) = "error"
	}
	Do ##class(Contrast.Workspace).Unlock(ws)
}

// ---- The rows ----

/// The test workspace, of kind <code>base</code>.
ClassMethod Base()
{
	Do ##class(Contrast.Test.API).MakeWorkspace(..#WS, 1, 1)
	Do ##class(%SQL.Statement).%ExecDirect(, "UPDATE Contrast_Data.Workspace SET kind = 'base' WHERE id = ?", ..#WS)
}

/// The part's episode and its decision issue for evidence revision 1 in <var>state</var>, on route <code>api</code>,
/// with product uid <var>uid</var> ("" for a fresh one) and its analysis operation, made the episode's current one;
/// returns the decision issue's id.
ClassMethod Row(state As %String, uid As %String = "") As %String
{
	Set cid = ..Cid(), operationId = "", id = "di-1-"_..#PART_"-1-r1", episodeId = "se-1-"_..#PART_"-1"
	If uid = "" Set uid = ..Uid()
	Quit:'##class(Contrast.Workspace).Lock(..#WS) ""
	Try {
		TStart
		Set episode = ##class(Contrast.Data.ShortageEpisode).%New()
		Set episode.workspaceId = ..#WS, episode.generation = 1, episode.id = episodeId, episode.partId = ..#PART
		Set episode.state = $Select(state = "awaiting_decision": "action_outstanding", 1: "decision_required")
		Set episode.openSlot = ..#PART, episode.evidenceRevision = 1, episode.decisionDigest = "test", episode.openedPlanId = "pl-1-1"
		Set episode.openedPlanningDate = $ZDateH("2026-12-11", 3), episode.openedAt = ..Utc(0), episode.lastDecisionIssueId = id
		$$$ThrowOnError(episode.%Save())
		$$$ThrowOnError(##class(Contrast.Workspace).RecordOperation(..#WS, 1, .operationId, "analysis", "decision_issue", id, "running", cid))
		If state = "failed" $$$ThrowOnError(##class(Contrast.Workspace).RecordOperation(..#WS, 1, .operationId, "", "", "", "failed", cid, "", "product_call_failed"))
		Set row = ##class(Contrast.Data.DecisionIssue).%New()
		Set row.workspaceId = ..#WS, row.generation = 1, row.id = id, row.subjectKind = "shortage"
		Set row.episodeId = episodeId, row.evidenceRevision = 1, row.route = "api", row.simulated = 0
		Set row.state = state, row.decisionDigest = "test", row.legalOptions = "A,B,C", row.rulesPick = "ask_dock"
		Set row.productIssueUid = uid, row.analysisOperationId = operationId, row.raisedAt = ..Utc(-200), row.correlationId = cid
		$$$ThrowOnError(row.%Save())
		TCommit
	} Catch ex {
		While $TLevel > 0 { TRollback 1 }
		Do ##class(Contrast.Workspace).Unlock(..#WS)
		Throw ex
	}
	Do ##class(Contrast.Workspace).Unlock(..#WS)
	Quit id
}

/// Queues the raise hand-off of decision issue <var>id</var> of the test workspace, committed; returns its id.
ClassMethod Raise(id As %String) As %String
{
	Quit:'##class(Contrast.Workspace).Lock(..#WS) ""
	Try {
		TStart
		Set handoffId = ##class(Contrast.Handoff).Enqueue(..#WS, 1, "decision_issue_raise", "decision_issue", id, {}, ..Cid())
		TCommit
	} Catch ex {
		While $TLevel > 0 { TRollback 1 }
		Set handoffId = ""
	}
	Do ##class(Contrast.Workspace).Unlock(..#WS)
	Quit handoffId
}

/// Audits a failure of decision issue <var>id</var> of workspace <var>ws</var> at generation <var>g</var> with
/// <var>detail</var>, under the workspace's lock and in a transaction of its own, as a failure is audited.
ClassMethod Failure(ws As %String, id As %String, detail As %DynamicObject, g As %Integer = 1)
{
	Quit:'##class(Contrast.Workspace).Lock(ws)
	Try {
		TStart
		$$$ThrowOnError(##class(Contrast.Engine).Audit(ws, g, "handoff_failed", "system", ..Cid(), "decision_issue", id, detail))
		TCommit
	} Catch ex {
		While $TLevel > 0 { TRollback 1 }
		Do ##class(Contrast.Workspace).Unlock(ws)
		Throw ex
	}
	Do ##class(Contrast.Workspace).Unlock(ws)
}

/// The <code>failureCause</code> the shortage's decision issue <var>id</var> is sent with: the cause, or
/// <code>null</code>, or <code>missing</code> when the field is not there.
ClassMethod Sent(id As %String) As %String
{
	Set shortage = {"decisionIssue": {"decisionIssueId": (id)}}
	$$$ThrowOnError(##class(Contrast.API.Shortages).WithSteps(..#WS, shortage))
	Set type = shortage.decisionIssue.%GetTypeOf("failureCause")
	Quit $Case(type, "unassigned": "missing", "null": "null", : shortage.decisionIssue.failureCause)
}

/// The base workspace's generation, which the humidity decisions planted there take.
ClassMethod BaseGeneration() As %Integer
{
	Set base = ##class(Contrast.Data.Workspace).KeyIdxOpen("base", 0)
	Quit $Select($IsObject(base): base.generation, 1: 0)
}

/// The id of a humidity decision the tests plant in the base workspace at generation <var>g</var>: the first for a
/// damp spell that never happened, the second (<var>n</var> 1) on the newest episode.
ClassMethod HumidityId(g As %Integer, n As %Integer = 0) As %String
{
	Quit "dh-"_g_"-ex-fixture-"_(..#SPELL + n)
}

/// Plants humidity decision <var>id</var> of the base workspace at generation <var>g</var> for episode
/// <var>episodeId</var> and evidence revision <var>revision</var> in <var>state</var>, raised now, or a day from now
/// with <var>later</var> 1, so the status's read of the newest decision of the episode finds it.
ClassMethod HumidityRow(g As %Integer, id As %String, episodeId As %String, revision As %Integer, state As %String, later As %Boolean = 0)
{
	Set cid = ..Cid()
	Quit:'##class(Contrast.Workspace).Lock("base")
	Try {
		TStart
		Set row = ##class(Contrast.Data.DecisionIssue).%New()
		Set row.workspaceId = "base", row.generation = g, row.id = id, row.subjectKind = "humidity"
		Set row.episodeId = episodeId, row.evidenceRevision = revision, row.route = "api", row.simulated = 0
		Set row.state = state, row.decisionDigest = "test", row.legalOptions = "A,B", row.rulesPick = "inspect"
		Set row.raisedAt = ..Utc($Select(later: 86400, 1: 0)), row.correlationId = cid
		$$$ThrowOnError(row.%Save())
		TCommit
	} Catch ex {
		While $TLevel > 0 { TRollback 1 }
		Do ##class(Contrast.Workspace).Unlock("base")
		Throw ex
	}
	Do ##class(Contrast.Workspace).Unlock("base")
}

/// Sets <var>column</var> of the planted humidity decision <var>id</var> to <var>value</var>.
ClassMethod SetHumidity(id As %String, column As %String, value As %String)
{
	Do ##class(%SQL.Statement).%ExecDirect(, "UPDATE Contrast_Data.DecisionIssue SET "_column_" = ? WHERE workspaceId = 'base' AND id = ?", value, id)
}

/// The weather status's <code>humidityDecision</code> for the base workspace, or "" when it is null.
ClassMethod HumidityDecision() As %DynamicObject
{
	$$$ThrowOnError(##class(Contrast.Weather.Status).Read("base", .status))
	Quit $Select(status.%GetTypeOf("humidityDecision") = "object": status.humidityDecision, 1: "")
}

/// Sets <var>column</var> of decision issue <var>id</var> of the test workspace to <var>value</var>.
ClassMethod Set(id As %String, column As %String, value As %String)
{
	Do ##class(%SQL.Statement).%ExecDirect(, "UPDATE Contrast_Data.DecisionIssue SET "_column_" = ? WHERE workspaceId = ? AND id = ?", value, ..#WS, id)
}

/// A column of decision issue <var>id</var> of the test workspace, read by SQL.
ClassMethod Col(id As %String, column As %String) As %String
{
	Set rs = ##class(%SQL.Statement).%ExecDirect(, "SELECT "_column_" FROM Contrast_Data.DecisionIssue WHERE workspaceId = ? AND id = ?", ..#WS, id)
	Quit $Select(rs.%Next(): rs.%GetData(1), 1: "")
}

/// Removes the test workspace and every row written for it, and the humidity decisions planted in the base workspace
/// with every row about them.
ClassMethod Clean()
{
	For table = "Handoff", "AuditEvent", "DecisionIssue", "Operation", "ShortageEpisode", "ShortageState" { Do ##class(Contrast.Test.API).Delete(table, ..#WS) }
	Do ##class(Contrast.Test.API).RemoveWorkspace(..#WS)
	Kill ^Contrast.Seq(..#WS), ^Contrast.TestHold
	Set g = ..BaseGeneration()
	For n = 0, 1 {
		Set id = ..HumidityId(g, n)
		For table = "DecisionIssue", "Operation", "Handoff", "AuditEvent" {
			Set column = $Select(table = "DecisionIssue": "id", 1: "objectId")
			Do ##class(%SQL.Statement).%ExecDirect(, "DELETE FROM Contrast_Data."_table_" WHERE workspaceId = 'base' AND "_column_" = ?", id)
		}
	}
}

/// A fresh uid for an issue the test names, which the product never had.
ClassMethod Uid() As %String
{
	Quit "CONTRAST-TEST-FC-"_$ZConvert(##class(%xsd.hexBinary).LogicalToXSD($System.Encryption.GenCryptRand(6)), "U")
}

ClassMethod Cid() As %String
{
	Quit "c-cause-test-"_$ZConvert(##class(%xsd.hexBinary).LogicalToXSD($System.Encryption.GenCryptRand(8)), "L")
}

/// UTC now moved on by <var>seconds</var>, as a timestamp.
ClassMethod Utc(seconds As %Integer) As %String
{
	Set h = $ZTimeStamp, total = $Piece(h, ",", 2) \ 1 + seconds
	Quit $ZDateTime(($Piece(h, ",") + (total \ 86400))_","_(total # 86400), 3, 1, 0)
}

}
