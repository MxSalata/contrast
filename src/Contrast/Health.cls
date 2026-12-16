/// <p><b>In short.</b> Computes the readiness answer of <code>GET /health/ready</code>: the state of every first-start
/// stage and the result of every readiness check. Callers enter by <method>Answer</method>;
/// <method>ReadyHandoffs</method> and <method>ReadyMode</method> are the application's own two checks. A check that is
/// not built is never passing, and an answer computed before a reset of the base workspace is never served after
/// it.</p>
/// The readiness answer: the state of every first-start stage and the result of every readiness check, as
/// <code>GET /health/ready</code> answers it.
/// <p>A check whose logic belongs to another part of the application is called by one line into that part's
/// <code>Ready</code> method, and none of its logic is here. The application's own two checks, <code>handoffs</code>
/// and <code>mode</code>, are the methods <code>ReadyHandoffs</code> and <code>ReadyMode</code> of this class.
/// Each check waits on one stage: while that stage is not <code>done</code> the check fails with
/// <code>stage &lt;name&gt; not done</code>, followed by the stage's own line once that stage has failed. Once it is, a
/// check whose method does not exist fails with
/// <code>not built</code>; a check that is not built is never passing. A check's method may also return
/// <code>figures</code>, which the answer carries, and check <code>mode</code> returns its <code>mode</code> object
/// too.</p>
/// <p>The answer is computed at most once every <parameter>INTERVAL</parameter> seconds and kept, with the time it was
/// computed, in <code>^Contrast.Health("ready")</code>. An answer whose computing began before a reset of the base
/// workspace committed is never served after it (<method>Fresh</method>).</p>
Class Contrast.Health [ Abstract ]
{

/// The readiness checks, in the order the answer lists them.
Parameter CHECKS = "data,python,plan,bi,production,handoffs,mode";

/// The first-start stages, in the order they run.
Parameter STAGES = "instance,ipm,code,data,workspace,product_loop";

/// How long a computed answer is served again before it is computed anew, in seconds. A 503 of the readiness route
/// carries it as <code>Retry-After</code>.
Parameter INTERVAL = 5;

/// How many times one request computes the answer while a reset of the base workspace keeps committing during the
/// computing (<method>Fresh</method>). When the reset's marker has moved during each of them the answer is
/// <code>not_ready</code>.
Parameter COMPUTINGS = 3;

/// What check <code>plan</code> says when the base workspace was reset during each computing of one answer.
Parameter UNSETTLED = "the base workspace was reset while this answer was being computed, 3 times running: ask again in a few seconds";

/// The longest a check may take, in seconds. A check that takes longer fails with <code>timed out</code>.
Parameter CHECKSECONDS = 5;

/// Check <code>handoffs</code> fails when the oldest queued hand-off is older than this, in seconds.
Parameter QUEUEDSECONDS = 300;

/// Check <code>mode</code> warns in its detail from this many licence units in use, outside demo mode.
Parameter LICENCEWARN = 6;

/// The figures the readiness answer leaves out in demo mode, where anyone may read it: they describe the host, not
/// Contrast (<method>ForDemo</method>). The engine's file is a path inside the container, the embedded Python's version
/// and the licence units name what runs there, and the database's size says how full its disk is.
Parameter HOSTFIGURES = "engineFile,pythonVersion,licenceUnits,databaseMb";

/// The readiness answer: the stored one while it is younger than <parameter>INTERVAL</parameter> seconds, else a new
/// one, which is stored with the time its computing began. Requests that arrive while an answer is being computed
/// wait for it rather than compute their own.
/// <p>The answer never starts the stages an install on an existing instance left pending: a request has not the
/// rights they need. The hand-off worker's start and <method>Contrast.Setup.Wait</method> start them, and while they
/// wait the answer says so and what to run (<method>Compute</method>). While they are pending a stored
/// <code>ok</code> is never served.</p>
/// <p>Whichever way an answer is computed, while holding the store or after waiting for it in vain, it is checked
/// against the reset's marker once it is computed (<method>Fresh</method>).</p>
ClassMethod Answer() As %DynamicObject
{
	Set pending = ..Pending()
	Set answer = ..Stored()
	If $IsObject(answer) && ('pending || (answer.state '= "ok")) Quit answer
	Lock +^Contrast.Health("ready"):10
	If '$Test {
		// Another request has held the store for 10 seconds. An old not_ready answer is served as it is; an old ok
		// could hide a check that hangs now, so it is never served late and this request computes its own answer.
		Set answer = ..Stored(1)
		If $IsObject(answer) && (answer.state '= "ok") Quit answer
		Quit ..Fresh()
	}
	Try {
		Set answer = ..Stored()
		If '$IsObject(answer) || (pending && (answer.state = "ok")) {
			Set answer = ..Fresh(.began)
			Set ^Contrast.Health("ready") = $ListBuild(..Seconds(), answer.%ToJSON(), began)
		}
	} Catch ex {
		Lock -^Contrast.Health("ready")
		Throw ex
	}
	Lock -^Contrast.Health("ready")
	Quit answer
}

/// What a check waiting on a pending stage adds while no process runs the install's last stages, followed by the
/// namespace Contrast runs in, a colon and the command that starts them.
Parameter WAITING = "the install's last steps have not started yet: in an IRIS terminal on this instance, in namespace";

/// The words <parameter>WAITING</parameter> stands for, with this namespace and the command.
ClassMethod Waiting() As %String
{
	Quit ..#WAITING_" "_$Namespace_", run: do ##class(Contrast.Setup).Wait()"
}

/// Whether a process holds the pending marker's lock: a load that is still running, or the process that runs the
/// install's last stages. It is read from the lock table, so a request never takes the lock itself. 1 when it cannot
/// be read, so the answer then says no more than that the stages are not done.
ClassMethod Running() As %Boolean [ Private ]
{
	Set running = 1
	Try {
		Set running = ($Data(^$LOCK("^Contrast.Install(""pending"")")) > 0)
	} Catch {
	}
	Quit running
}

/// Whether an install's later stages are pending, as <method>Contrast.Setup.Pending</method> says; 0 when it cannot
/// be asked.
ClassMethod Pending() As %Boolean [ Private ]
{
	Set pending = 0
	Try {
		Set pending = ##class(Contrast.Setup).Pending()
	} Catch {
	}
	Quit pending
}

/// The stored answer, or "" when there is none or it is older than <parameter>INTERVAL</parameter> seconds.
/// With <var>anyAge</var> 1 the stored answer is returned however old it is. Either way an answer whose computing
/// began before the base workspace last moved to a new generation (<method>Moved</method>) is not returned: it may
/// have read the workspace half way through that change.
ClassMethod Stored(anyAge As %Boolean = 0) As %DynamicObject
{
	Set stored = $Get(^Contrast.Health("ready"))
	If stored = "" Quit ""
	Set age = ..Seconds() - $ListGet(stored, 1)
	If 'anyAge && ((age < 0) || (age >= ..#INTERVAL)) Quit ""
	Set began = $ListGet(stored, 3)
	If (began '= "") && ..MovedSince(began) Quit ""
	Quit {}.%FromJSON($ListGet(stored, 2))
}

/// Whether the base workspace moved to a new generation (<method>Moved</method>) at or after <var>began</var>, a time
/// as <method>Seconds</method> gives it. The same instant counts as moved: the marker is written just after the reset
/// commits, so a computing that began in the same instant may have begun before the commit.
ClassMethod MovedSince(began As %Numeric) As %Boolean
{
	Set moved = $Get(^Contrast.Health("moved"))
	Quit (moved '= "") && (began '> moved)
}

/// A new answer that no reset of the base workspace overtook: the answer is computed (<method>Compute</method>) and,
/// once it is computed, the reset's marker is read; when the marker moved after that computing began, the answer may
/// have read the workspace half way through the reset, so it is computed again, at most
/// <parameter>COMPUTINGS</parameter> times in all. When the marker moved during each of them the answer is the last
/// one with state <code>not_ready</code> and check <code>plan</code> (the check that reads the base workspace) failed
/// with <parameter>UNSETTLED</parameter>: never an <code>ok</code> that began before a reset committed.
/// <var>began</var> is the time the returned answer's computing began, as the store keeps it.
ClassMethod Fresh(Output began As %Numeric) As %DynamicObject
{
	For computing = 1:1:..#COMPUTINGS {
		Set began = ..Seconds()
		Set answer = ..Compute()
		Do ..HoldComputed()
		If '..MovedSince(began) Quit
	}
	If ..MovedSince(began) {
		Do answer.%Set("state", "not_ready", "string")
		Set iter = answer.checks.%GetIterator()
		While iter.%GetNext(, .check) {
			Continue:check.id'="plan"
			Do check.%Set("state", "fail", "string")
			Do check.%Set("detail", ..#UNSETTLED, "string")
		}
		Do ##class(Contrast.Log).Write("info", "readiness_unsettled", "the base workspace was reset during each of "_..#COMPUTINGS_" computings of the readiness answer")
	}
	Quit answer
}

/// The test point of <method>Fresh</method>, between a computing and its check against the reset's marker: in test
/// mode only, while <code>^Contrast.Test("hold", "ready", $Job)</code> is set for this process, counts the computing
/// in <code>^Contrast.Test("held", "ready", $Job)</code> and waits until <code>^Contrast.Test("go", "ready", $Job)</code>
/// reaches that count, at most a minute. A test commits a reset in that time. Other processes, such as the
/// container's own health check, are never held.
ClassMethod HoldComputed() [ Private ]
{
	If '$Data(^Contrast.Test("hold", "ready", $Job)) Quit
	If ##class(Contrast.Setup).Setting("CONTRAST_TEST_MODE") '= "1" Quit
	Set count = $Increment(^Contrast.Test("held", "ready", $Job)), until = $ZHorolog + 60
	While $Data(^Contrast.Test("hold", "ready", $Job)) && ($Get(^Contrast.Test("go", "ready", $Job)) < count) && ($ZHorolog < until) { Hang 0.05 }
}

/// Called once a reset of the base workspace has committed. The reset moves the workspace's row to its new
/// generation and plan before it calculates that plan, inside its transaction, and every other process reads the row
/// as it is meanwhile; so an answer computed in that time finds the plan missing and fails check <code>plan</code>,
/// and would be served for its <parameter>INTERVAL</parameter> seconds after the reset has ended, refusing the routes
/// that ask for that check. From now on no answer whose computing began before this call is served, neither the
/// stored one (<method>Stored</method>) nor one still being computed (<method>Fresh</method>); the next request
/// computes a new one.
ClassMethod Moved()
{
	Set ^Contrast.Health("moved") = ..Seconds()
}

/// Computes the readiness answer now: <code>state</code> (<code>ok</code> only when every stage is
/// <code>done</code> and every check passes, else <code>not_ready</code>), <code>version</code> (the module version
/// install stores in <code>^Contrast.Config("version")</code>), <code>build</code> (what the image was built from,
/// <method>Build</method>), <code>checkedAt</code>, <code>stages</code> and
/// <code>checks</code>. While an install's later stages are pending the state is <code>not_ready</code> whatever the
/// rows say, and each of those stages whose row is <code>done</code> is answered <code>pending</code>, as are the
/// checks that wait on it, so the answer names what is still to run. When no process is running them, each of those
/// checks also says that the stages are waiting to start and the one command that starts them.
/// <p>In demo mode (<var>demo</var> 1; given "", <code>CONTRAST_DEMO</code> says) each check's figures leave out what
/// describes the host (<method>ForDemo</method>).</p>
ClassMethod Compute(demo As %String = "") As %DynamicObject
{
	If demo = "" Set demo = ..Demo()
	Do ..StageStates(.states)
	Set ready = '..Pending(), stages = [], idle = 0
	If 'ready {
		// The stages the pending marker's process runs, as Contrast.Setup.LaterStages runs them.
		For stage = "data", "workspace", "product_loop" {
			If states(stage) = "done" Set states(stage) = "pending"
		}
		Set idle = '..Running()
	}
	For i = 1:1:$Length(..#STAGES, ",") {
		Set stage = $Piece(..#STAGES, ",", i)
		Do stages.%Push({"stage": (stage), "state": (states(stage))})
		If states(stage) '= "done" Set ready = 0
	}
	Set checks = []
	For i = 1:1:$Length(..#CHECKS, ",") {
		Set check = ..Check($Piece(..#CHECKS, ",", i), .states)
		If demo Do ..ForDemo(check)
		If check.state '= "pass" Set ready = 0
		If idle && $ListFind($ListBuild("stage data not done", "stage workspace not done", "stage product_loop not done"), check.detail) {
			Set check.detail = check.detail_": "_..Waiting()
		}
		Do checks.%Push(check)
	}
	Set answer = {}
	Do answer.%Set("state", $Select(ready: "ok", 1: "not_ready"), "string")
	Do answer.%Set("version", $Get(^Contrast.Config("version")), "string")
	Do answer.%Set("build", ..Build())
	Do answer.%Set("checkedAt", $ZDateTime($ZTimeStamp, 3, 7), "string")
	Do answer.%Set("stages", stages)
	Do answer.%Set("checks", checks)
	Quit answer
}

/// Whether this instance runs in demo mode, as <code>CONTRAST_DEMO</code> says; 0 when the setting cannot be read.
ClassMethod Demo() As %Boolean
{
	Try {
		Set demo = (##class(Contrast.Setup).Setting("CONTRAST_DEMO") = "1")
	} Catch {
		Set demo = 0
	}
	Quit demo
}

/// Removes from the figures of the answer's entry <var>check</var> each figure <parameter>HOSTFIGURES</parameter> names,
/// as the answer is given in demo mode. The other figures, the state and the detail stay as they are.
ClassMethod ForDemo(check As %DynamicObject)
{
	If '$IsObject(check) || (check.%GetTypeOf("figures") '= "object") Quit
	For i = 1:1:$Length(..#HOSTFIGURES, ",") {
		Set name = $Piece(..#HOSTFIGURES, ",", i)
		If check.figures.%IsDefined(name) Do check.figures.%Remove(name)
	}
}

/// The result of the readiness check <var>id</var>, given the state of each stage in <var>states</var>
/// (<var>states(stage)</var>, as <method>StageStates</method> fills it): <code>{id, state, detail, figures}</code>.
/// While the check's stage is not <code>done</code> it fails with <code>stage &lt;name&gt; not done</code> and is not
/// called. Once that stage has failed, the words are followed by the stage's own line (<method>FailedLine</method>),
/// so the page can say what stopped the install and what to do, with one exception: while stage <code>data</code> is
/// <code>failed</code>, check <code>data</code>'s method is asked, because it names how to recover from a failed load,
/// and its detail is used when it starts with those same words. Once the stage is done, a check whose method does not
/// exist fails with <code>not built</code>; any other check is called and judged by <method>Outcome</method>.
ClassMethod Check(id As %String, ByRef states) As %DynamicObject
{
	Set stage = ..StageOf(id), waiting = "stage "_stage_" not done"
	Set method = ..MethodOf(id)
	Set exists = (method '= "") && ##class(%Dictionary.CompiledMethod).%ExistsId($Replace(method, ":", "||"))
	If $Get(states(stage)) '= "done" {
		If (id '= "data") && ($Get(states(stage)) = "failed") {
			Set line = ..FailedLine(stage)
			Quit ..Result(id, 0, waiting_$Select(line '= "": ": "_line, 1: ""))
		}
		If (id '= "data") || ($Get(states(stage)) '= "failed") || 'exists Quit ..Result(id, 0, waiting)
		Do ..Run(id, .detail, .figures)
		If (detail '= waiting) && ($Extract(detail, 1, $Length(waiting) + 2) '= (waiting_": ")) Set detail = waiting
		Quit ..Result(id, 0, detail, figures)
	}
	If 'exists Quit ..Result(id, 0, "not built")
	Set seconds = ..Run(id, .detail, .figures, .passed, .mode)
	Quit ..Outcome(id, passed, detail, seconds, figures, mode)
}

/// What the failed stage <var>stage</var> says of itself, read from its record, as its progress line words it but never
/// cut (<method>Contrast.Setup.Said</method>); "" when its record is not <code>failed</code>, keeps no line or cannot be
/// read.
ClassMethod FailedLine(stage As %String) As %String
{
	Set line = ""
	Try {
		Set row = ##class(Contrast.Data.InstallStage).KeyIdxOpen(stage)
		If '$IsObject(row) || (row.state '= "failed") || '$IsObject(row.detail) || (row.detail.Size = 0) Quit
		Do row.detail.Rewind()
		Set text = ""
		While 'row.detail.AtEnd { Set text = text_row.detail.Read(32000) }
		Set line = ##class(Contrast.Setup).Said(stage, text)
	} Catch {
		Set line = ""
	}
	Quit line
}

/// Calls check <var>id</var>'s method through its call line and returns the seconds it took. A method that throws
/// fails with a plain sentence, and the error is logged by its name only.
ClassMethod Run(id As %String, Output detail As %String, Output figures As %DynamicObject, Output passed As %Boolean, Output mode As %DynamicObject) As %Numeric [ Private ]
{
	Set detail = "", figures = "", passed = 0, mode = "", started = $ZHorolog
	Try {
		Set passed = ..Call(id, .detail, .figures, .mode)
	} Catch ex {
		Set passed = 0, detail = "The check stopped with an error.", figures = "", mode = ""
		Do ##class(Contrast.Log).Write("error", "readiness_check_error", "check "_id_" stopped with "_ex.Name)
	}
	Set detail = $Get(detail), figures = $Get(figures), passed = $Get(passed), mode = $Get(mode)
	Set seconds = $ZHorolog - started
	If seconds < 0 Set seconds = seconds + 86400
	Quit seconds
}

/// The result of a check that was called: it passes only when its method returned 1 within
/// <parameter>CHECKSECONDS</parameter> seconds. One that took longer fails with <code>timed out</code>, whatever it
/// returned. The figures it returned, and the mode object of check <code>mode</code>, are carried either way.
ClassMethod Outcome(id As %String, passed As %Boolean, detail As %String, seconds As %Numeric, figures As %DynamicObject = "", mode As %DynamicObject = "") As %DynamicObject
{
	If seconds > ..#CHECKSECONDS Quit ..Result(id, 0, "timed out", figures, mode)
	Quit ..Result(id, (passed = 1), detail, figures, mode)
}

/// One check's entry of the answer. <code>figures</code> is the object the check's method returned, or empty when
/// it returned none. <code>mode</code> is there only when the method returned a mode object.
ClassMethod Result(id As %String, passed As %Boolean, detail As %String, figures As %DynamicObject = "", mode As %DynamicObject = "") As %DynamicObject [ Private ]
{
	Set result = {}
	Do result.%Set("id", id, "string")
	Do result.%Set("state", $Select(passed: "pass", 1: "fail"), "string")
	Do result.%Set("detail", detail, "string")
	Do result.%Set("figures", $Select($IsObject(figures) && figures.%IsA("%DynamicObject"): figures, 1: {}))
	If $IsObject(mode) && mode.%IsA("%DynamicObject") Do result.%Set("mode", mode)
	Quit result
}

/// One call line per check into the method that holds its logic. A method that returns figures fills
/// <var>figures</var>; the others leave it empty. Only check <code>mode</code> fills <var>mode</var>.
ClassMethod Call(id As %String, Output detail As %String, Output figures As %DynamicObject, Output mode As %DynamicObject) As %Boolean
{
	Set detail = "", figures = "", mode = ""
	If id = "data" Quit ##class(Contrast.Stage.Data).Ready(.detail, .figures)
	If id = "python" Quit ##class(Contrast.Engine).Ready(.detail, .figures)
	If id = "plan" Quit ##class(Contrast.Stage.Workspace).Ready(.detail, .figures)
	If id = "bi" Quit ##class(Contrast.BI.Dashboard).Ready(.detail, .figures)
	If id = "production" Quit ##class(Contrast.Stage.ProductLoop).Ready(.detail, .figures)
	If id = "handoffs" Quit ..ReadyHandoffs(.detail, .figures)
	If id = "mode" Quit ..ReadyMode(.detail, .figures, .mode)
	Quit 0
}

/// The class and method that hold the logic of check <var>id</var>, as <code>Class:Method</code>.
ClassMethod MethodOf(id As %String) As %String
{
	Quit $Case(id,
		"data": "Contrast.Stage.Data:Ready",
		"python": "Contrast.Engine:Ready",
		"plan": "Contrast.Stage.Workspace:Ready",
		"bi": "Contrast.BI.Dashboard:Ready",
		"production": "Contrast.Stage.ProductLoop:Ready",
		"handoffs": "Contrast.Health:ReadyHandoffs",
		"mode": "Contrast.Health:ReadyMode",
		: "")
}

/// The first-start stage check <var>id</var> waits on.
ClassMethod StageOf(id As %String) As %String
{
	Quit $Case(id,
		"data": "data",
		"python": "code",
		"plan": "workspace",
		"bi": "product_loop",
		"production": "product_loop",
		"handoffs": "code",
		"mode": "code",
		: "")
}

/// Readiness check <code>handoffs</code>: <var>figures</var> holds the hand-offs <code>queued</code>,
/// <code>running</code> and <code>failed</code> over all workspaces, and <code>oldestQueuedSeconds</code>, the age
/// of the oldest queued one whose kind has a compiled handler (0 when there is none), counted from when it was last
/// queued afresh: its <code>firstAttemptAt</code> when that is later than its <code>createdAt</code>; with no first
/// attempt, its <code>nextAttemptAt</code> when that is later than its <code>createdAt</code> and has come; else its
/// <code>createdAt</code>. A row queued again by the release's send, or by an operator's retry, has its first attempt
/// cleared, so it is aged from when it became due again until the worker claims it, and from that claim afterwards,
/// also while a "not yet" or a retry has it wait for a later attempt; a row never queued again is aged from its
/// <code>createdAt</code> until the worker first claims it, and from that claim afterwards. It fails on any failed hand-off
/// that still stands for work left undone, or when that oldest queued one is older than
/// <parameter>QUEUEDSECONDS</parameter> seconds. A failed hand-off no longer counts, in <code>failed</code> or in the
/// verdict, once a reset has ended its generation, or once the decision issue it was about reads anything but
/// <code>failed</code> (tried again, recorded after all, or replaced), so a decision that failed on a loaded server
/// never leaves the instance unready after it is settled. A failed <code>decision_task_cancel</code> is the exception:
/// it counts while its generation is current, whatever its decision issue reads, because the product's task it was to
/// close is still open.
/// <p>Only rows whose kind has a compiled handler, by the worker's own rule
/// (<method>Contrast.BS.HandoffWorker.HandlerCompiled</method>), are aged: the worker never claims a row of a kind
/// without one, so such a row waits until its handler is installed and never fails the check, however long it has
/// waited. The detail is one sentence. It names the kinds whose queued rows wait for a handler, and then each kind of
/// hand-off whose handler class is not compiled.</p>
ClassMethod ReadyHandoffs(Output detail As %String, Output figures As %DynamicObject) As %Boolean
{
	Set detail = "", figures = {"queued": 0, "running": 0, "failed": 0, "oldestQueuedSeconds": 0}
	Set now = $ZDateTime($ZTimeStamp, 3, 1, 0)
	// A failed row counts while it still stands for work left undone: in its workspace's current generation, and, for a
	// row about a decision issue, while that decision issue itself still reads failed. A failed cancel always counts in
	// its generation: it is written once the issue is replaced, cancelled or closed, so its issue never reads failed, and
	// the product's task it was to close is still open.
	Set rs = ##class(%SQL.Statement).%ExecDirect(, "SELECT %EXACT(h.state) AS state, %EXACT(h.kind) AS kind, COUNT(*) AS n, MIN(CASE WHEN h.firstAttemptAt > h.createdAt THEN h.firstAttemptAt WHEN h.firstAttemptAt IS NULL AND h.nextAttemptAt > h.createdAt AND h.nextAttemptAt <= ? THEN h.nextAttemptAt ELSE h.createdAt END) AS oldest FROM Contrast_Data.Handoff h LEFT JOIN Contrast_Data.Workspace w ON w.id = h.workspaceId LEFT JOIN Contrast_Data.DecisionIssue d ON h.objectType = 'decision_issue' AND d.workspaceId = h.workspaceId AND d.id = h.objectId WHERE h.state IN ('queued', 'running') OR (h.state = 'failed' AND w.generation = h.generation AND (d.id IS NULL OR h.kind = 'decision_task_cancel' OR d.state = 'failed')) GROUP BY %EXACT(h.state), %EXACT(h.kind)", now)
	If rs.%SQLCODE < 0 {
		Do ##class(Contrast.Log).Write("error", "readiness_handoffs_unread", "the hand-off records could not be read: SQLCODE "_rs.%SQLCODE)
		Set detail = ##class(Contrast.Setup).ReadWhy("the hand-off records could not be read")_"."
		Quit 0
	}
	Set oldest = "", waiting = 0, waitingKinds = ""
	While rs.%Next() {
		Set state = rs.%Get("state"), kind = rs.%Get("kind"), n = +rs.%Get("n")
		Do figures.%Set(state, figures.%Get(state) + n, "number")
		If state '= "queued" Continue
		If '$Data(compiled(kind)) Set compiled(kind) = ##class(Contrast.BS.HandoffWorker).HandlerCompiled(kind)
		If 'compiled(kind) {
			Set waiting = waiting + n
			If '$ListFind(waitingKinds, kind) Set waitingKinds = waitingKinds_$ListBuild(kind)
			Continue
		}
		// The stamps are ODBC strings of one length, so the earlier one sorts first.
		If (oldest = "") || (oldest ] rs.%Get("oldest")) Set oldest = rs.%Get("oldest")
	}
	If oldest '= "" {
		// Both stamps are written in UTC, as the time this class keeps.
		Set at = $ZDateTimeH(oldest, 3)
		Set age = (..Seconds() - ((+at * 86400) + $Piece(at, ",", 2))) \ 1
		Do figures.%Set("oldestQueuedSeconds", $Select(age > 0: age, 1: 0), "number")
	}
	Set failed = figures.failed, age = figures.oldestQueuedSeconds
	Set late = (oldest '= "") && (age > ..#QUEUEDSECONDS)
	Set failedWords = failed_" "_$Select(failed = 1: "hand-off has", 1: "hand-offs have")_" failed"
	If failed && late {
		Set sentence = failedWords_", and the oldest queued one has waited "_age_" seconds"
	} ElseIf failed {
		Set sentence = failedWords
	} ElseIf late {
		Set sentence = "The oldest queued hand-off has waited "_age_" seconds, longer than the "_..#QUEUEDSECONDS_" allowed"
	} Else {
		Set sentence = "No failed hand-offs"
	}
	If waiting Set sentence = sentence_"; "_waiting_" queued "_$Select(waiting = 1: "hand-off waits", 1: "hand-offs wait")_" for a handler to be installed, of "_$Select($ListLength(waitingKinds) = 1: "kind ", 1: "kinds ")_$ListToString(waitingKinds, ", ")
	Set missing = ..KindsWithoutHandler()
	If missing '= "" Set sentence = sentence_"; no handler is installed yet for "_$ListToString(missing, ", ")
	Set detail = sentence_"."
	Quit 'failed && 'late
}

/// The kinds of hand-off, in the order the hand-off table lists them, whose handler class is not compiled.
ClassMethod KindsWithoutHandler() As %List
{
	Set missing = "", kinds = ..Kinds()
	For i = 1:1:$ListLength(kinds) {
		Set kind = $List(kinds, i)
		If '##class(Contrast.BS.HandoffWorker).HandlerCompiled(kind) Set missing = missing_$ListBuild(kind)
	}
	Quit missing
}

/// Every kind of hand-off, as the hand-off table's column <code>kind</code> allows them.
ClassMethod Kinds() As %List
{
	Set property = ##class(%Dictionary.CompiledProperty).%OpenId("Contrast.Data.Handoff||kind", 0)
	If '$IsObject(property) Quit ""
	Quit $ListFromString($Extract(property.Parameters.GetAt("VALUELIST"), 2, *))
}

/// Readiness check <code>mode</code>: how this instance is set up. <var>mode</var> is the mode object of the
/// readiness answer, and <var>figures</var> holds <code>licenceUnits</code>, the licence units in use, and
/// <code>databaseMb</code>, the size of the database that holds namespace SC, each only when it could be read.
/// Every setting is read through <method>Contrast.Setup.Setting</method>; the facts it also reads are those of
/// <method>ModeJudge</method>, which holds the rules.
ClassMethod ReadyMode(Output detail As %String, Output figures As %DynamicObject, Output mode As %DynamicObject) As %Boolean
{
	Set detail = "", figures = {}, mode = ""
	Do ..Allowed(.allowed)
	For i = 1:1:allowed {
		Set name = allowed("order", i), values(name) = ##class(Contrast.Setup).Setting(name)
	}
	Set facts("unknown") = ..UnknownSettings()
	Set facts("atStart") = $Get(^Contrast.Config("atStart")), facts("atStartDetail") = $Get(^Contrast.Config("atStart", "detail"))
	If $Data(^Contrast.Config("demoAtFirstStart"), demo) # 2 Set facts("demoAtFirstStart") = demo
	Set facts("route") = $Get(^Contrast.Config("route")), facts("mirrorOff") = $Get(^Contrast.Config("reservationMirrorOff"))
	If ..LicenceUnits(.units, .total) {
		Set facts("licenceUnits") = units, facts("licenceTotal") = total
		Do figures.%Set("licenceUnits", units, "number")
	}
	If ..DatabaseMb(.mb) Do figures.%Set("databaseMb", mb, "number")
	Set facts("aiMode") = ##class(Contrast.AI.Proposal).EffectiveMode("base", .reason), facts("aiFallbackReason") = reason
	Quit ..ModeJudge(.values, .facts, .detail, .mode)
}

/// The rules of check <code>mode</code>, from the settings in force <var>values(name)</var> (each name of
/// <method>Allowed</method>) and the facts read from the instance: <var>facts("unknown")</var>, the
/// <code>CONTRAST_</code> names of the environment that are no setting, as a list; <var>facts("atStart")</var> and
/// <var>facts("atStartDetail")</var>, the last start's status and sentence; <var>facts("demoAtFirstStart")</var>,
/// the value <code>CONTRAST_DEMO</code> had when the base workspace was first made, defined only once it was recorded;
/// <var>facts("route")</var>, <code>docker</code> on the Docker route; <var>facts("mirrorOff")</var>, 1 when the
/// first start found reservations already in the product; <var>facts("licenceUnits")</var> and
/// <var>facts("licenceTotal")</var>, defined when they could be read.
/// <p>It fails, with one sentence, on the first of: <code>CONTRAST_DEMO</code> changed since the base workspace was
/// made, in the words of the route in use; a setting outside its allowed values, named; the last start's failed
/// status, with its sentence. Otherwise it passes with the mode and the AI mode, any unknown <code>CONTRAST_</code>
/// names (reported, never failing), and a warning from <parameter>LICENCEWARN</parameter> licence units in use, which
/// demo mode leaves out, as it leaves the licence units out of the answer's figures.</p>
/// <p>The base workspace's AI mode and its reason are <var>facts("aiMode")</var> and
/// <var>facts("aiFallbackReason")</var>, the effective mode <method>ReadyMode</method> reads; given none, the mode is
/// <code>rules</code>, with the reason <code>switched_off</code> when <code>CONTRAST_AI_MODE</code> is
/// <code>rules</code> and <code>no_key</code> otherwise. The reason is null while the mode is <code>live</code>.</p>
ClassMethod ModeJudge(ByRef values, ByRef facts, Output detail As %String, Output mode As %DynamicObject) As %Boolean
{
	Do ..Allowed(.allowed)
	Set demo = ($Get(values("CONTRAST_DEMO")) = "1")
	Set aiMode = "rules", reason = $Select($Get(values("CONTRAST_AI_MODE")) = "rules": "switched_off", 1: "no_key")
	If $Data(facts("aiMode")) # 2 Set aiMode = facts("aiMode"), reason = $Get(facts("aiFallbackReason"))
	Set listed = $Translate($Get(values("CONTRAST_SCENARIOS")), " "), scenarios = []
	For i = 1:1:$Length(listed, ",") { Do scenarios.%Push($Piece(listed, ",", i)) }
	Set changed = [], unknown = [], names = $Get(facts("unknown"))
	Do ..Switches(.switches)
	For i = 1:1:switches {
		Set name = $List(switches(i), 1)
		If $Get(values(name)) '= $List(switches(i), 2) Do changed.%Push(name)
	}
	For i = 1:1:$ListLength(names) { Do unknown.%Push($List(names, i)) }

	Set mode = {}
	Do mode.%Set("demo", demo, "boolean")
	Do mode.%Set("aiMode", aiMode, "string")
	Do mode.%Set("aiFallbackReason", reason, $Select(reason = "": "null", 1: "string"))
	Do mode.%Set("issueRoute", $Get(values("CONTRAST_ISSUE_ROUTE")), "string")
	Do mode.%Set("visitorIssues", $Get(values("CONTRAST_VISITOR_ISSUES")), "string")
	Do mode.%Set("reservationMirror", ($Get(values("CONTRAST_RESERVATION_MIRROR")) = "1") && ($Get(facts("mirrorOff")) '= "1"), "boolean")
	Do mode.%Set("packingRoute", $Get(values("CONTRAST_PACKING_ROUTE")), "string")
	Do mode.%Set("scenarios", scenarios)
	Do mode.%Set("testMode", ($Get(values("CONTRAST_TEST_MODE")) = "1"), "boolean")
	Do mode.%Set("changedSwitches", changed)
	Do mode.%Set("unknownSettings", unknown)

	// The first problem found fails the check, in this order.
	If $Data(facts("demoAtFirstStart")) && (facts("demoAtFirstStart") '= $Get(values("CONTRAST_DEMO"))) {
		Set now = $Get(values("CONTRAST_DEMO")), first = facts("demoAtFirstStart")
		If $Get(facts("route")) = "docker" {
			Set detail = "CONTRAST_DEMO="_..Shown(now)_" differs from the "_first_" of the first start: set it back to "_first_" in .env, or run docker compose down -v, which removes the data."
		} Else {
			Set detail = "CONTRAST_DEMO="_..Shown(now)_" differs from the "_first_" of the first install: install again with -Ddemo="_first_", or uninstall Contrast with zpm ""uninstall contrast"" (this removes Contrast's data), then install it again."
		}
		Quit 0
	}
	Set bad = ""
	For i = 1:1:allowed {
		Set name = allowed("order", i)
		If '..AllowedValue(name, .values, .allowed) Set bad = bad_$ListBuild(name)
	}
	If $ListLength(bad) = 1 {
		Set name = $List(bad, 1)
		Set detail = ..AllowedSentence(name, .allowed, $Get(values(name)), $Get(facts("route")))
		Quit 0
	}
	If bad '= "" {
		Set named = ""
		For i = 1:1:$ListLength(bad) { Set name = $List(bad, i), named = named_$ListBuild(name_"="_..Shown($Get(values(name)))) }
		Set detail = $ListToString($List(named, 1, $ListLength(named) - 1), ", ")_" and "_$List(named, *)_" are not values these settings take: "
		Set detail = detail_$Select($Get(facts("route")) = "docker": "remove those lines from .env, and each takes its default.", 1: "remove them from the instance's environment, and each takes its default.")
		Quit 0
	}
	If $Get(facts("atStart")) = "failed" {
		Set sentence = $Get(facts("atStartDetail"))
		If sentence = "" Set sentence = "the last start did not finish setting up"
		// A kept sentence may still point the reader to this check; it is the check being read, so the pointer goes.
		Set pointer = "; see readiness check mode"
		If $Extract(sentence, * - $Length(pointer) + 1, *) = pointer Set sentence = $Extract(sentence, 1, * - $Length(pointer))
		Set sentence = $ZConvert($Extract(sentence), "U")_$Extract(sentence, 2, *)
		If $Extract(sentence, *) '= "." Set sentence = sentence_"."
		Set detail = sentence
		Quit 0
	}

	Set detail = $Select(demo: "Demo", 1: "Local")_" mode, "_aiMode
	If names '= "" Set detail = detail_"; unknown settings ignored: "_$ListToString(names, ", ")
	If 'demo && $Data(facts("licenceUnits")) && (facts("licenceUnits") >= ..#LICENCEWARN) {
		Set detail = detail_"; "_facts("licenceUnits")_$Select(+$Get(facts("licenceTotal")): " of "_facts("licenceTotal"), 1: "")_" licence units in use"
	}
	Set detail = detail_"."
	Quit 1
}

/// Whether the setting <var>name</var>'s value in <var>values</var> is one it allows. <code>CONTRAST_SCENARIOS</code>
/// lists scenario ids separated by commas, <code>friday</code> among them; the provider <code>stub</code> is a test
/// double, allowed only with <code>CONTRAST_TEST_MODE</code> 1.
ClassMethod AllowedValue(name As %String, ByRef values, ByRef allowed) As %Boolean [ Private ]
{
	Set value = $Get(values(name))
	If name = "CONTRAST_SCENARIOS" {
		Set listed = $Translate(value, " "), ok = 1
		For i = 1:1:$Length(listed, ",") {
			If '$ListFind(allowed(name), $Piece(listed, ",", i)) Set ok = 0
		}
		Quit ok && $ListFind($ListFromString(listed), "friday")
	}
	If (name = "CONTRAST_AI_PROVIDER") && (value = "stub") Quit ($Get(values("CONTRAST_TEST_MODE")) = "1")
	Quit ''$ListFind(allowed(name), value)
}

/// The sentence that names one setting outside its allowed values, and what it allows.
ClassMethod AllowedSentence(name As %String, ByRef allowed, value As %String = "", route As %String = "") As %String [ Private ]
{
	Set fix = $Select(route = "docker": "remove that line from .env, or set it to ", 1: "remove "_name_" from the instance's environment, or set it there to ")
	Set start = name_"="_..Shown(value)
	If name = "CONTRAST_LOAD_DATA" Quit start_" is not a load mode: "_fix_"1, 0 or bom."
	// Monday is a scenario id the setting knows, but this build does not hold it: the stage that makes the workspaces
	// stops on it with this sentence, so the check says the same.
	If (name = "CONTRAST_SCENARIOS") && $ListFind($ListFromString($Translate(value, " ")), "monday") Quit start_" lists monday, which this build does not hold: "_fix_"friday."
	If name = "CONTRAST_SCENARIOS" Quit start_" does not list friday, or lists a scenario other than friday and monday: "_fix_"friday."
	If name = "CONTRAST_AI_PROVIDER" Quit start_" is not a provider Contrast knows: "_fix_"openai or anthropic."
	Set list = allowed(name), words = ""
	For i = 1:1:$ListLength(list) { Continue:$List(list, i)=""  Set words = words_$ListBuild($List(list, i)) }
	Quit start_" is not one of its values: "_fix_$Select($ListLength(words) = 1: $List(words, 1), 1: $ListToString($List(words, 1, $ListLength(words) - 1), ", ")_" or "_$List(words, *))_"."
}

/// A setting's value as a sentence shows it: one line of at most 60 characters.
ClassMethod Shown(value As %String) As %String [ Private ]
{
	Set value = $Translate(value, $Char(9, 10, 13), "   ")
	Quit $Select($Length(value) > 60: $Extract(value, 1, 57)_"...", 1: value)
}

/// The settings whose values are an enumeration, each with the values it allows, in the order
/// <var>allowed("order", n)</var>, <var>allowed</var> their count. The allowed values of
/// <code>CONTRAST_SCENARIOS</code> are the scenario ids it may list.
ClassMethod Allowed(Output allowed)
{
	Kill allowed
	Set rows = $ListBuild(
		$ListBuild("CONTRAST_DEMO", "0", "1"),
		$ListBuild("CONTRAST_LOAD_DATA", "1", "0", "bom"),
		$ListBuild("CONTRAST_SCENARIOS", "friday", "monday"),
		$ListBuild("CONTRAST_PRIORITY_RULE", "committed_placed_id", "requested_placed_id"),
		$ListBuild("CONTRAST_OVERDUE_BASIS", "past_committed", "past_eta"),
		$ListBuild("CONTRAST_SHELF_LIFE_LAST_DAY", "counts", "too_soon"),
		$ListBuild("CONTRAST_AI_MODE", "live", "rules"),
		$ListBuild("CONTRAST_AI_PROVIDER", "", "openai", "anthropic"),
		$ListBuild("CONTRAST_WEATHER_SOURCE", "fixture", "live", "off"),
		$ListBuild("CONTRAST_LOG_LEVEL", "debug", "info", "warn", "error"),
		$ListBuild("CONTRAST_TEST_MODE", "0", "1"),
		$ListBuild("CONTRAST_ISSUE_ROUTE", "kpi", "api"),
		$ListBuild("CONTRAST_HUMIDITY_ROUTE", "kpi", "api"),
		$ListBuild("CONTRAST_VISITOR_ISSUES", "product", "simulated"),
		$ListBuild("CONTRAST_RESERVATION_MIRROR", "1", "0"),
		$ListBuild("CONTRAST_PACKING_ROUTE", "workflow", "table"))
	For i = 1:1:$ListLength(rows) {
		Set row = $List(rows, i), name = $List(row, 1), allowed("order", $Increment(allowed)) = name
		Set allowed(name) = $List(row, 2, *)
	}
}

/// The switches check <code>mode</code> lists in <code>changedSwitches</code> when they are away from their
/// defaults: <var>switches(n)</var> is <code>$ListBuild(name, default)</code>, <var>switches</var> their count.
/// <method>Contrast.Setup.Setting</method> applies the defaults; this list only compares with them, and the class's
/// tests hold it to that one.
ClassMethod Switches(Output switches)
{
	Kill switches
	Set rows = $ListBuild(
		$ListBuild("CONTRAST_ISSUE_ROUTE", "kpi"),
		$ListBuild("CONTRAST_HUMIDITY_ROUTE", "kpi"),
		$ListBuild("CONTRAST_VISITOR_ISSUES", "product"),
		$ListBuild("CONTRAST_RESERVATION_MIRROR", "1"),
		$ListBuild("CONTRAST_PACKING_ROUTE", "workflow"),
		$ListBuild("CONTRAST_AI_MODE", "live"),
		$ListBuild("CONTRAST_WEATHER_SOURCE", "fixture"))
	For i = 1:1:$ListLength(rows) {
		Set switches($Increment(switches)) = $List(rows, i)
	}
}

/// The <code>CONTRAST_</code> names of the process environment that are no setting, in order, as a list. Names only:
/// no value is read. A name is a setting when <method>Contrast.Setup.Setting</method> knows it.
ClassMethod UnknownSettings() As %List
{
	Set unknown = "", names = $ListFromString(..EnvironmentNames())
	For i = 1:1:$ListLength(names) {
		Set name = $List(names, i)
		Try {
			Do ##class(Contrast.Setup).Setting(name)
		} Catch ex {
			If $System.Status.GetErrorText(ex.AsStatus()) [ ("unknown setting "_name) Set unknown = unknown_$ListBuild(name)
		}
	}
	Quit unknown
}

/// The names in the process environment that start with <code>CONTRAST_</code>, sorted, separated by commas.
ClassMethod EnvironmentNames() As %String [ Language = python ]
{
	import os
	return ",".join(sorted(name for name in os.environ if name.startswith("CONTRAST_")))
}

/// The licence units in use, summed over the rows of <code>%SYSTEM.License:UserListAll</code>, and the units the
/// licence key allows. Returns 0 when they cannot be read.
ClassMethod LicenceUnits(Output units As %Integer, Output total As %Integer) As %Boolean
{
	Set units = 0, total = 0
	Try {
		Set rs = ##class(%ResultSet).%New("%SYSTEM.License:UserListAll")
		If $$$ISERR(rs.Execute()) Quit
		While rs.Next() { Set units = units + rs.Get("LU") }
		Set total = +$SYSTEM.License.KeyLicenseUnits(), read = 1
	} Catch {
	}
	Quit $Get(read, 0)
}

/// The size in MB, rounded, of the database file that holds namespace SC's globals. Returns 0 when it cannot be read.
ClassMethod DatabaseMb(Output mb As %Integer) As %Boolean
{
	Set mb = 0
	Try {
		Set folder = $Piece(##class(%SYS.Namespace).GetGlobalDest("SC"), "^", 2)
		Set bytes = ##class(%File).GetFileSize(##class(%File).NormalizeFilename("IRIS.DAT", folder))
		If bytes > 0 Set mb = $Normalize(bytes / 1048576, 0), read = 1
	} Catch {
	}
	Quit $Get(read, 0)
}

/// Fills <var>states(stage)</var> for every first-start stage from its record: <code>pending</code> for a stage
/// with no record yet, or when the records cannot be read.
ClassMethod StageStates(Output states)
{
	Kill states
	For i = 1:1:$Length(..#STAGES, ",") { Set states($Piece(..#STAGES, ",", i)) = "pending" }
	Try {
		Set rs = ##class(%SQL.Statement).%ExecDirect(, "SELECT stage, state FROM Contrast_Data.InstallStage")
		If rs.%SQLCODE < 0 {
			Do ##class(Contrast.Log).Write("error", "readiness_stages_unread", "the stage records could not be read: SQLCODE "_rs.%SQLCODE)
			Quit
		}
		While rs.%Next() {
			Set stage = rs.%Get("stage")
			If $Data(states(stage)) Set states(stage) = rs.%Get("state")
		}
	} Catch ex {
		Do ##class(Contrast.Log).Write("error", "readiness_stages_unread", "the stage records could not be read: "_ex.Name)
	}
}

/// The UTC time now, in seconds, as the store records it.
ClassMethod Seconds() As %Numeric [ Private ]
{
	Set now = $ZTimeStamp
	Quit ($Piece(now, ",", 1) * 86400) + $Piece(now, ",", 2)
}

/// The file the image's build writes (<code>first-start.sh --built-from</code>, run by the Dockerfile): what the image
/// was built from, as <code>{"commit", "tag"}</code>.
Parameter BUILTFROM = "/opt/contrast/built-from.json";

/// What this installation was built from, as both health answers carry it: <code>{"commit", "tag", "summary"}</code>.
/// <code>commit</code> and <code>tag</code> are what the image's build recorded in <var>file</var>, each a string or
/// null; a value that is not a commit id (7 to 64 hexadecimal digits) or a tag's name is null, so nothing else is ever
/// shown. With no file (an install with IPM has no image) or one that cannot be read, both are null.
/// <code>summary</code> says it in one sentence (<method>BuildSentence</method>).
ClassMethod Build(file As %String = {..#BUILTFROM}) As %DynamicObject
{
	Set commit = "", tag = ""
	Try {
		If ##class(%File).Exists(file) {
			Set stream = ##class(%Stream.FileCharacter).%New()
			$$$ThrowOnError(stream.LinkToFile(file))
			Set read = {}.%FromJSON(stream)
			If read.%GetTypeOf("commit") = "string" Set commit = $ZConvert(read.commit, "L")
			If read.%GetTypeOf("tag") = "string" Set tag = read.tag
		}
	} Catch {
		Set commit = "", tag = ""
	}
	If (commit '= "") && '$Match(commit, "[0-9a-f]{7,64}") Set commit = ""
	If (tag '= "") && ('$Match(tag, "[A-Za-z0-9][A-Za-z0-9._/+-]{0,99}") || (tag [ "..")) Set tag = ""
	Set build = {}
	Do build.%Set("commit", commit, $Select(commit = "": "null", 1: "string"))
	Do build.%Set("tag", tag, $Select(tag = "": "null", 1: "string"))
	Do build.%Set("summary", ..BuildSentence(commit, tag), "string")
	Quit build
}

/// The sentence that says what an installation was built from, as "How this was calculated" writes it too: the tag
/// when one was recorded, and the commit's first 12 digits, or that the commit was not recorded.
ClassMethod BuildSentence(commit As %String, tag As %String) As %String
{
	Set short = $Extract(commit, 1, 12)
	If (commit '= "") && (tag '= "") Quit "Built from tag "_tag_", commit "_short_"."
	If commit '= "" Quit "Built from commit "_short_"."
	If tag '= "" Quit "Built from tag "_tag_", commit not recorded."
	Quit "The commit and tag it was built from were not recorded."
}

}
