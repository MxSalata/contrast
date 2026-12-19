/// <p><b>In short.</b> Proves the health routes through the gateway against the stage records and the compiled classes
/// of the instance it runs on; <method>Base</method> is the one address every instance test calls the routes at.
/// <code>scripts/checks/run.sh</code> runs each test method on the fixture its row of the id table names. It never
/// holds a fixed list of what passes.</p>
/// Instance tests of the health routes. <method>Base</method> is the one place of the address every instance test
/// calls our routes at.
/// <p>The route tests call the routes through the gateway, as the container's own health check does, and hold no
/// fixed list of what passes: they read the stage records and the compiled classes of the instance they run on and
/// assert that the answer tells the truth about them. <method>TestImportReport</method> needs an instance where the
/// base workspace has no row yet, <method>TestImportReportCached</method> one where it has.</p>
Class Contrast.Test.Health Extends %UnitTest.TestCase
{

/// The readiness checks, in the order the answer lists them, each with the stage it waits on and the method that
/// holds its logic.
Parameter CHECKS = "data:data:Contrast.Stage.Data||Ready,python:code:Contrast.Engine||Ready,plan:workspace:Contrast.Stage.Workspace||Ready,bi:product_loop:Contrast.BI.Dashboard||Ready,production:product_loop:Contrast.Stage.ProductLoop||Ready,handoffs:code:Contrast.Health||ReadyHandoffs,mode:code:Contrast.Health||ReadyMode";

/// The first-start stages, in the order they run.
Parameter STAGES = "instance,ipm,code,data,workspace,product_loop";

/// The base address of our routes from inside the <code>contrast</code> container: the gateway service, as the
/// container's own health check calls it. No test calls the instance's own web port.
ClassMethod Base() As %String
{
	Quit "http://gateway/contrast/api/v1"
}

/// The base address is the gateway's, with no trailing slash, so a caller adds a path that starts with "/".
Method TestBase()
{
	Do $$$AssertEquals(..Base(), "http://gateway/contrast/api/v1")
	Do $$$AssertNotEquals($Extract(..Base(), *), "/")
}

/// <code>GET /health/live</code> answers 200 with exactly <code>state</code> <code>ok</code>, the module version and what
/// the image was built from (<class>Contrast.Test.BuiltFrom</class> holds what <code>build</code> says).
Method TestLive()
{
	If '..Get("/health/live", .response, .body) Quit
	Do $$$AssertEquals(response.StatusCode, 200, "status 200")
	Do $$$AssertEquals(..Keys(body), "state,version,build", "the body holds state, version and build only")
	Do $$$AssertEquals(body.state, "ok", "state is ok")
	Do $$$AssertEquals(body.%GetTypeOf("version"), "string", "version is a string")
	Do $$$AssertEquals(body.version, $Get(^Contrast.Config("version")), "version is the module version install stored")
	Do ..AssertHeaders(response)
}

/// <code>GET /health/ready</code> tells the truth about the instance: every stage with its recorded state; every
/// check in order; a check whose stage is not done fails with a detail that starts <code>stage &lt;name&gt; not
/// done</code>; once its stage is done, a check whose method does not exist fails with <code>not built</code>; a
/// check that was called carries the figures its method gives; <code>ok</code> and 200 only
/// when every stage is done and every check passes, else <code>not_ready</code>, 503 and <code>Retry-After: 5</code>.
/// The answer is stored with its time and served again for 5 seconds, unless the base workspace moved to a new
/// generation after its computing began. The hand-offs the start itself queued are let through first: one still queued
/// or running would move the figures of check <code>handoffs</code> between the answer and its method's own call.
Method TestReady()
{
	Do ..HandoffsAtRest(60)
	Kill ^Contrast.Health("ready")
	If '..Get("/health/ready", .response, .body) Quit
	Do $$$AssertEquals(..Keys(body), "state,version,build,checkedAt,stages,checks", "the body's fields, in order")
	Do $$$AssertEquals(body.version, $Get(^Contrast.Config("version")), "version is the module version install stored")
	Do $$$AssertTrue(body.checkedAt?4N1"-"2N1"-"2N1"T"2N1":"2N1":"2N1"Z", "checkedAt is a UTC instant: "_body.checkedAt)
	Do ..AssertHeaders(response)

	// The stages, in order, each with the state its record holds.
	Do ..RecordedStages(.recorded)
	Set allDone = 1, stages = body.stages
	Do $$$AssertEquals($Select($IsObject(stages): stages.%Size(), 1: -1), $Length(..#STAGES, ","), "six stages")
	For i = 1:1:$Length(..#STAGES, ",") {
		Set stage = $Piece(..#STAGES, ",", i), entry = $Select($IsObject(stages): stages.%Get(i - 1), 1: "")
		Set state(stage) = $Select($IsObject(entry): entry.state, 1: "")
		Do $$$AssertEquals($Select($IsObject(entry): entry.stage, 1: ""), stage, "stage "_i_" is "_stage)
		Do $$$AssertEquals(state(stage), recorded(stage), "stage "_stage_" is "_recorded(stage)_", as recorded")
		If recorded(stage) '= "done" Set allDone = 0
	}

	// The checks, in order, each telling the truth about its stage and its method.
	Set allPass = 1, checks = body.checks
	Do $$$AssertEquals($Select($IsObject(checks): checks.%Size(), 1: -1), $Length(..#CHECKS, ","), "seven checks")
	For i = 1:1:$Length(..#CHECKS, ",") {
		Set spec = $Piece(..#CHECKS, ",", i), id = $Piece(spec, ":", 1), stage = $Piece(spec, ":", 2)
		Set method = $Piece(spec, ":", 3), check = $Select($IsObject(checks): checks.%Get(i - 1), 1: "")
		If '$IsObject(check) { Do $$$AssertFailure("check "_id_" is missing") Set allPass = 0 Continue }
		Do $$$AssertEquals(check.id, id, "check "_i_" is "_id)
		Set exists = ##class(%Dictionary.CompiledMethod).%ExistsId(method)
		If (id = "mode") && exists && (recorded(stage) = "done") {
			// Check mode, once called, also carries its mode object.
			Do $$$AssertEquals(..Keys(check), "id,state,detail,figures,mode", "check mode has id, state, detail, figures, mode")
			Do $$$AssertEquals(..Keys(check.mode), "demo,aiMode,aiFallbackReason,issueRoute,visitorIssues,reservationMirror,packingRoute,scenarios,testMode,changedSwitches,unknownSettings", "the mode object's fields, in order")
		} Else {
			Do $$$AssertEquals(..Keys(check), "id,state,detail,figures", "check "_id_" has id, state, detail, figures")
		}
		Do $$$AssertTrue($IsObject(check.figures), "check "_id_" has a figures object")
		Do $$$AssertTrue((check.state = "pass") || (check.state = "fail"), "check "_id_" is pass or fail: "_check.state)
		If check.state '= "pass" Set allPass = 0
		If recorded(stage) '= "done" {
			Do $$$AssertEquals(check.state, "fail", "check "_id_" fails while stage "_stage_" is "_recorded(stage))
			Do $$$AssertTrue(..Waits(check.detail, stage), "check "_id_" waits on stage "_stage_": "_check.detail)
		} ElseIf 'exists {
			Do $$$AssertEquals(check.state_": "_check.detail, "fail: not built", "check "_id_" has no method "_method)
		} Else {
			Do $$$AssertNotEquals(check.detail, "not built", "check "_id_" has its method and was called")
		}
		// A check that was called is compared below with the figures its method gives.
		If exists && ((recorded(stage) = "done") || ((id = "data") && (recorded(stage) = "failed"))) && $IsObject(check.figures) {
			Set called(id) = check.figures.%ToJSON()
		}
	}

	Set ready = allDone && allPass
	Do $$$AssertEquals(body.state, $Select(ready: "ok", 1: "not_ready"), "state follows the stages and the checks")
	Do $$$AssertEquals(response.StatusCode, $Select(ready: 200, 1: 503), "status follows the state")
	If 'ready Do $$$AssertEquals(response.GetHeader("RETRY-AFTER"), 5, "a 503 carries Retry-After: 5")

	// The answer is stored with its time and the time its computing began, and served again within 5 seconds.
	Set stored = $Get(^Contrast.Health("ready"))
	Do $$$AssertTrue($ListValid(stored) && ($ListLength(stored) = 3) && ($ListGet(stored, 3) '> $ListGet(stored, 1)), "the answer is stored with its time and the time its computing began")
	If $ListValid(stored) && ($ListLength(stored) = 3) {
		Do $$$AssertEquals({}.%FromJSON($ListGet(stored, 2)).checkedAt, body.checkedAt, "the stored answer is the one served")
	}
	If '..Get("/health/ready", .again, .second) Quit
	Do $$$AssertEquals(second.checkedAt, body.checkedAt, "a second call within 5 seconds is served the stored answer")
	Do $$$AssertEquals(again.StatusCode, response.StatusCode, "with the same status")
	// Once the base workspace has moved to a new generation after its computing began, it is not served again: it may
	// have read the workspace half way through. One that began after the move is.
	Set moved = $Get(^Contrast.Health("moved")), now = $ZTimeStamp, now = ($Piece(now, ",", 1) * 86400) + $Piece(now, ",", 2)
	Set ^Contrast.Health("ready") = $ListBuild(now, body.%ToJSON(), now - 1)
	Set ^Contrast.Health("moved") = now - 2
	Do $$$AssertTrue($IsObject(##class(Contrast.Health).Stored()), "an answer begun after the base workspace last moved is served")
	Set ^Contrast.Health("moved") = now - 0.5
	Do $$$AssertEquals(##class(Contrast.Health).Stored(), "", "an answer begun before the base workspace last moved is not served")
	Do $$$AssertEquals(##class(Contrast.Health).Stored(1), "", "not even when an answer of any age would do")
	Kill ^Contrast.Health("ready")
	If moved = "" { Kill ^Contrast.Health("moved") } Else { Set ^Contrast.Health("moved") = moved }

	// Each check that was called carries the figures its method gives. The methods are called again only now, so a
	// slow one cannot age the stored answer before the second call above. The self-test's milliseconds differ from one
	// call to the next, so that one figure is compared as present on both sides, not by its value.
	Set id = ""
	For {
		Set id = $Order(called(id))
		Quit:id=""
		Set figures = "", detail = ""
		Try { Do ##class(Contrast.Health).Call(id, .detail, .figures) } Catch { Set figures = "" }
		// In demo mode the answer leaves out the figures that describe the host, so they are left out here too.
		If $IsObject(figures) && ##class(Contrast.Health).Demo() Do ##class(Contrast.Health).ForDemo({"figures": (figures)})
		Set expected = $Select($IsObject(figures): figures.%ToJSON(), 1: "{}")
		Do $$$AssertEquals(..Untimed(called(id)), ..Untimed(expected), "check "_id_" carries its method's figures")
	}
}

/// The rules of one check, from given stage states: a stage that is not done gives <code>stage &lt;name&gt; not
/// done</code> whether or not the method exists; a done stage and no method give <code>not built</code>; a check
/// over the time limit fails with <code>timed out</code>; only a method that returned 1 in time passes.
/// Nothing is written to the instance.
Method TestCheckRules()
{
	For i = 1:1:$Length(..#STAGES, ",") { Set pending($Piece(..#STAGES, ",", i)) = "pending", done($Piece(..#STAGES, ",", i)) = "done" }
	For i = 1:1:$Length(..#CHECKS, ",") {
		Set spec = $Piece(..#CHECKS, ",", i), id = $Piece(spec, ":", 1), stage = $Piece(spec, ":", 2)
		Set method = $Piece(spec, ":", 3)
		Do $$$AssertEquals(##class(Contrast.Health).StageOf(id), stage, "check "_id_" waits on stage "_stage)
		Do $$$AssertEquals($Replace(##class(Contrast.Health).MethodOf(id), ":", "||"), method, "check "_id_" is "_method)
		Set check = ##class(Contrast.Health).Check(id, .pending)
		Do $$$AssertEquals(check.state_": "_check.detail, "fail: stage "_stage_" not done", "check "_id_" with every stage pending")
		Kill other Merge other = done Set other(stage) = "running"
		Set check = ##class(Contrast.Health).Check(id, .other)
		Do $$$AssertEquals(check.state_": "_check.detail, "fail: stage "_stage_" not done", "check "_id_" with only its stage running")
		Set other(stage) = "failed"
		Set check = ##class(Contrast.Health).Check(id, .other)
		Do $$$AssertEquals(check.state, "fail", "check "_id_" fails with only its stage failed")
		Do $$$AssertTrue(..Waits(check.detail, stage), "check "_id_" with only its stage failed: "_check.detail)
		If id '= "data" Do $$$AssertEquals(check.detail, "stage "_stage_" not done", "check "_id_" is not asked while its stage failed")
		If '##class(%Dictionary.CompiledMethod).%ExistsId(method) {
			Set check = ##class(Contrast.Health).Check(id, .done)
			Do $$$AssertEquals(check.state_": "_check.detail, "fail: not built", "check "_id_" with every stage done and no method")
		}
	}
	Set result = ##class(Contrast.Health).Outcome("data", 1, "Loaded.", 0.2)
	Do $$$AssertEquals(result.state_": "_result.detail, "pass: Loaded.", "1 within the limit passes with its detail")
	Set result = ##class(Contrast.Health).Outcome("data", 1, "Loaded.", 5)
	Do $$$AssertEquals(result.state, "pass", "exactly 5 seconds is within the limit")
	Set result = ##class(Contrast.Health).Outcome("data", 1, "Loaded.", 5.01)
	Do $$$AssertEquals(result.state_": "_result.detail, "fail: timed out", "over 5 seconds fails as timed out, though it returned 1")
	Set result = ##class(Contrast.Health).Outcome("data", 0, "Counts differ.", 1)
	Do $$$AssertEquals(result.state_": "_result.detail, "fail: Counts differ.", "0 fails with its detail")
	Set result = ##class(Contrast.Health).Outcome("data", "", "", 1)
	Do $$$AssertEquals(result.state, "fail", "no return value fails")
	Do $$$AssertEquals(..Keys(result), "id,state,detail,figures", "a result has id, state, detail, figures")
	Do $$$AssertEquals(result.figures.%ToJSON(), "{}", "a check that returns no figures has an empty figures object")
	Set result = ##class(Contrast.Health).Outcome("data", 1, "Loaded.", 0.2, {"Location": 17, "BOM": 39})
	Do $$$AssertEquals(result.figures.%ToJSON(), "{""Location"":17,""BOM"":39}", "a check's figures are carried")
	Set result = ##class(Contrast.Health).Outcome("data", 1, "Loaded.", 6, {"BOM": 39})
	Do $$$AssertEquals(result.state_": "_result.detail_" "_result.figures.%ToJSON(), "fail: timed out {""BOM"":39}", "a check over the limit keeps its figures")
}

/// A failed stage's own line in the checks that wait on it, for stages <code>workspace</code> (check <code>plan</code>)
/// and <code>product_loop</code> (checks <code>bi</code> and <code>production</code>): with the stage's record failed
/// and a line kept, each check gives <code>stage &lt;name&gt; not done: </code> and that line, whole; with the record
/// failed and no line kept, the words alone. Each record is changed inside a transaction rolled back here.
Method TestFailedStageLines()
{
	Set line("workspace") = "the plan could not be built: the product's analysis stopped with an error; run docker compose up -d --force-recreate --wait"
	Set line("product_loop") = "the production did not start in time: start Contrast again, and the stage sets it again"
	Set level = $TLevel
	Try {
		For stage = "workspace", "product_loop" {
			TStart
			Set row = ##class(Contrast.Data.InstallStage).KeyIdxOpen(stage)
			Do $$$AssertTrue($IsObject(row), "stage "_stage_" has a record")
			Set row.state = "failed"
			Do row.detail.Clear()
			Do row.detail.Write(line(stage))
			$$$ThrowOnError(row.%Save())
			Kill row
			Do ##class(Contrast.Health).StageStates(.states)
			Set said = ##class(Contrast.Setup).Said(stage, line(stage))
			For id = "plan", "bi", "production" {
				Continue:##class(Contrast.Health).StageOf(id)'=stage
				Set check = ##class(Contrast.Health).Check(id, .states)
				Do $$$AssertEquals(check.state_" "_check.detail, "fail stage "_stage_" not done: "_said, "check "_id_" gives the failed stage's own line")
			}
			Set row = ##class(Contrast.Data.InstallStage).KeyIdxOpen(stage)
			Do row.detail.Clear()
			$$$ThrowOnError(row.%Save())
			Kill row
			For id = "plan", "bi", "production" {
				Continue:##class(Contrast.Health).StageOf(id)'=stage
				Set check = ##class(Contrast.Health).Check(id, .states)
				Do $$$AssertEquals(check.state_" "_check.detail, "fail stage "_stage_" not done", "check "_id_" says no more when the failed stage kept no line")
			}
			TRollback 1
		}
	} Catch ex {
		Do $$$AssertStatusOK(ex.AsStatus(), "the stage records were changed without an error")
	}
	While $TLevel > level { TRollback 1 }
	For stage = "workspace", "product_loop" {
		Set row = ##class(Contrast.Data.InstallStage).KeyIdxOpen(stage)
		Do $$$AssertEquals($Select($IsObject(row): row.state, 1: ""), "done", "stage "_stage_" is done again")
		Kill row
	}
}

/// Check <code>handoffs</code> over rows the test writes by SQL in a workspace of its own and removes after, of a
/// kind that has a compiled handler (one already installed, or one the test compiles and removes after): rows are
/// counted by state over all workspaces, and only <code>queued</code>, <code>running</code> and <code>failed</code>
/// count; a young queued row and a running row older than the limit pass, since only queued rows give the age; a
/// queued row older than 300 seconds fails, one of 290 does not; a failed row fails; each detail is one plain
/// sentence. The worker is held from before the first count to after the last: each row is written due and only then
/// made due far in the future, and a pass in between would claim the queued row and age it from that claim. Once the
/// rows are gone, the counts and the verdict are what they were before. The worker is let go again whatever the steps
/// do, a step that throws included.
Method TestHandoffs()
{
	Set held = ##class(Contrast.Test.Release).HoldWorker()
	Try {
		Do ..HandoffsHeld()
	} Catch ex {
		Do $$$AssertFailure("TestHandoffs raised "_ex.DisplayString())
	}
	Do ##class(Contrast.Test.Release).ReleaseWorker(held)
}

/// The steps of <method>TestHandoffs</method>, run while it holds the worker.
Method HandoffsHeld()
{
	Set ws = "t-ready-"_$Job
	Do ..CleanHandoffs(ws)
	Set before = ##class(Contrast.Health).ReadyHandoffs(.detail, .base)
	Do $$$AssertTrue(before, "check handoffs passes before the test writes its rows: "_detail)
	Do $$$AssertEquals(..Keys(base), "queued,running,failed,oldestQueuedSeconds", "the figures, in order")
	Set kind = ..HandledKind(.stub), stub2 = ""
	If kind = "" {
		Do $$$AssertSkipped("no kind has a handler or is free for the test's own handler on this instance")
		Quit
	}
	Try {
		Do ##class(Contrast.Test.API).MakeWorkspace(ws, 1, 1)
		Do ..Handoff(ws, "ho-1-1", kind, "queued", 10)
		Do ..Handoff(ws, "ho-1-2", kind, "running", 400)
		Do ..Handoff(ws, "ho-1-3", kind, "delivered", 900)
		Do ..Handoff(ws, "ho-1-4", kind, "cancelled", 900)
		Do ..NotDue(ws)
		If stub '= "" Do $$$AssertStatusOK(..StubHandler(stub), "the test's handler for "_kind_" is compiled")
		Do $$$AssertTrue(##class(Contrast.BS.HandoffWorker).HandlerCompiled(kind), "the rows are of kind "_kind_", which has a compiled handler")
		Set ok = ##class(Contrast.Health).ReadyHandoffs(.detail, .figures)
		// The running row is older than the limit: only queued rows give the age, so it passes.
		Do $$$AssertTrue(ok, "a queued row of 10 seconds and a running row of 400 seconds pass: "_detail)
		Do $$$AssertEquals(figures.queued - base.queued, 1, "the queued row is counted")
		Do $$$AssertEquals(figures.running - base.running, 1, "the running row is counted")
		Do $$$AssertEquals(figures.failed - base.failed, 0, "delivered and cancelled rows are not counted as failed")
		If base.oldestQueuedSeconds = 0 {
			Do $$$AssertTrue((figures.oldestQueuedSeconds >= 10) && (figures.oldestQueuedSeconds < 70), "the oldest queued row's age, from createdAt: "_figures.oldestQueuedSeconds)
		}
		Do $$$AssertEquals($Extract(detail, 1, 19), "No failed hand-offs", "the passing detail: "_detail)
		Do ..AssertPlain(detail)

		Do ..Created(ws, "ho-1-1", 290)
		Set ok = ##class(Contrast.Health).ReadyHandoffs(.detail, .figures)
		Do $$$AssertTrue(ok, "a queued row of 290 seconds passes: "_detail)
		Do ..Created(ws, "ho-1-1", 310)
		Set ok = ##class(Contrast.Health).ReadyHandoffs(.detail, .figures)
		Do $$$AssertNotTrue(ok, "a queued row older than 300 seconds fails")
		Do $$$AssertTrue(figures.oldestQueuedSeconds >= 310, "its age is reported: "_figures.oldestQueuedSeconds)
		If base.failed = 0 {
			// The kinds with no handler, when there are any, follow a semicolon: only the part before it is compared.
			Do $$$AssertEquals($Piece($Piece($Piece(detail, ";"), ".", 1), " seconds", 2), ", longer than the 300 allowed", "the detail says how long it has waited: "_detail)
			Do $$$AssertEquals($Extract(detail, 1, 38), "The oldest queued hand-off has waited ", "and starts with the row it is about: "_detail)
		}
		Do ..AssertPlain(detail)

		// The oldest queued row is taken over every kind with a handler: a younger row of a second kind leaves it.
		Set kind2 = ..HandledKind(.stub2, kind)
		If kind2 '= "" {
			Do ..Handoff(ws, "ho-1-6", kind2, "queued", 20)
			Do ..NotDue(ws)
			If stub2 '= "" Do $$$AssertStatusOK(..StubHandler(stub2), "the test's handler for "_kind2_" is compiled")
			Do $$$AssertTrue(##class(Contrast.BS.HandoffWorker).HandlerCompiled(kind2), "the second kind, "_kind2_", has a compiled handler")
			Set ok = ##class(Contrast.Health).ReadyHandoffs(.detail, .figures)
			Do $$$AssertNotTrue(ok, "a younger queued row of a second kind leaves the old row failing: "_detail)
			Do $$$AssertTrue(figures.oldestQueuedSeconds >= 310, "the age is still the older row's: "_figures.oldestQueuedSeconds)
		}

		Do ..Created(ws, "ho-1-1", 10)
		Do ..Handoff(ws, "ho-1-5", kind, "failed", 30)
		Do ..NotDue(ws)
		Set ok = ##class(Contrast.Health).ReadyHandoffs(.detail, .figures)
		Do $$$AssertNotTrue(ok, "a failed row fails")
		Do $$$AssertEquals(figures.failed - base.failed, 1, "the failed row is counted")
		If base.failed = 0 Do $$$AssertEquals($Extract(detail, 1, 21), "1 hand-off has failed", "the detail counts it: "_detail)
		Do ..AssertPlain(detail)

		Do ..Created(ws, "ho-1-1", 400)
		Set ok = ##class(Contrast.Health).ReadyHandoffs(.detail, .figures)
		Do $$$AssertNotTrue(ok, "a failed row and an old queued row fail")
		If base.failed = 0 Do $$$AssertTrue(detail [ "1 hand-off has failed, and the oldest queued one has waited ", "the detail names both: "_detail)
		Do ..AssertPlain(detail)
	} Catch ex {
		Do $$$AssertFailure("TestHandoffs raised "_ex.DisplayString())
	}
	Do ..CleanHandoffs(ws)
	If (stub '= "") && ##class(%Dictionary.ClassDefinition).%ExistsId(stub) Do $System.OBJ.Delete(stub, "-d")
	If (stub2 '= "") && ##class(%Dictionary.ClassDefinition).%ExistsId(stub2) Do $System.OBJ.Delete(stub2, "-d")
	Set after = ##class(Contrast.Health).ReadyHandoffs(.detail, .figures)
	Do $$$AssertEquals(after, before, "the verdict is what it was once the test's rows are gone")
	Do $$$AssertEquals(figures.queued_","_figures.running_","_figures.failed, base.queued_","_base.running_","_base.failed, "and so are the counts")
}

/// Check <code>handoffs</code> counts a failed hand-off only while it stands for work left undone, in a workspace of
/// the test's own at generation 2: a failed decision hand-off of generation 1, which a reset ended, is not counted and
/// leaves the verdict as it was; nor is one of generation 2 whose decision issue reads decided (it was recorded after
/// all, or tried again); once that decision issue reads failed, the row counts and the check fails. Once the issue reads
/// superseded, its decision hand-off no longer counts, but a failed cancel of that issue of generation 2 does, because
/// the product's task it was to close is still open. The rows are due only far in the future, so the worker never
/// claims them; the worker is held all the same from before the first count to after the last, as its neighbours hold
/// it, so no hand-off of another workspace moves the counts the test's own are measured against.
Method TestHandoffsSettledFailures()
{
	Set ws = "t-ready-s-"_$Job, before = "", base = ""
	Set held = ##class(Contrast.Test.Release).HoldWorker()
	Try {
		Do ..CleanHandoffs(ws), ##class(Contrast.Test.API).Delete("DecisionIssue", ws)
		Set before = ##class(Contrast.Health).ReadyHandoffs(.detail, .base)
		Do ##class(Contrast.Test.API).MakeWorkspace(ws, 2, 1)
		Do ..FailedDecision(ws, 1, "ho-1-1", "di-1-PARTHS1-1-r1")
		Set ok = ##class(Contrast.Health).ReadyHandoffs(.detail, .figures)
		Do $$$AssertEquals(figures.failed - base.failed, 0, "a failed hand-off of a generation a reset ended is not counted")
		Do $$$AssertEquals(ok, before, "and leaves the verdict as it was: "_detail)

		Set row = ##class(Contrast.Data.DecisionIssue).%New()
		Set row.workspaceId = ws, row.generation = 2, row.id = "di-2-PARTHS1-1-r1", row.subjectKind = "shortage"
		Set row.episodeId = "se-2-PARTHS1-1", row.evidenceRevision = 1, row.route = "api", row.simulated = 0
		Set row.state = "decided", row.decisionDigest = "test", row.legalOptions = "A,B,C", row.rulesPick = "ask_dock"
		Set row.selectedOption = "ask_dock", row.choiceSource = "panel", row.correlationId = "c-ready-test-0000000000000002"
		Set row.raisedAt = ..Ago(60)
		Do $$$AssertStatusOK(row.%Save(), "the test's decision issue is written")
		Do ..FailedDecision(ws, 2, "ho-2-1", row.id)
		Set ok = ##class(Contrast.Health).ReadyHandoffs(.detail, .figures)
		Do $$$AssertEquals(figures.failed - base.failed, 0, "a failed hand-off whose decision issue reads decided is not counted")
		Do $$$AssertEquals(ok, before, "and leaves the verdict as it was: "_detail)

		Do ##class(%SQL.Statement).%ExecDirect(, "UPDATE Contrast_Data.DecisionIssue SET state = 'failed' WHERE workspaceId = ? AND id = ?", ws, row.id)
		Set ok = ##class(Contrast.Health).ReadyHandoffs(.detail, .figures)
		Do $$$AssertEquals(figures.failed - base.failed, 1, "once the decision issue reads failed, its hand-off is counted")
		Do $$$AssertNotTrue(ok, "and the check fails: "_detail)
		Do ..AssertPlain(detail)

		Do ##class(%SQL.Statement).%ExecDirect(, "UPDATE Contrast_Data.DecisionIssue SET state = 'superseded' WHERE workspaceId = ? AND id = ?", ws, row.id)
		Do ..FailedDecision(ws, 2, "ho-2-2", row.id, "decision_task_cancel")
		Set ok = ##class(Contrast.Health).ReadyHandoffs(.detail, .figures)
		Do $$$AssertEquals(figures.failed - base.failed, 1, "a failed cancel of a superseded decision issue is counted, its decision hand-off not")
		Do $$$AssertNotTrue(ok, "and the check fails: "_detail)
		Do ..CleanHandoffs(ws), ##class(Contrast.Test.API).Delete("DecisionIssue", ws)
		Set after = ##class(Contrast.Health).ReadyHandoffs(.detail, .figures)
		Do $$$AssertEquals(after, before, "the verdict is what it was once the test's rows are gone")
	} Catch ex {
		Do $$$AssertFailure("TestHandoffsSettledFailures raised "_ex.DisplayString())
		Try { Do ..CleanHandoffs(ws), ##class(Contrast.Test.API).Delete("DecisionIssue", ws) } Catch { }
	}
	Do ##class(Contrast.Test.Release).ReleaseWorker(held)
}

/// Writes one failed hand-off <var>id</var> of kind <var>kind</var> (by default decision_complete) and generation
/// <var>g</var> in the test's workspace <var>ws</var> for decision issue <var>objectId</var>, due only far in the future.
ClassMethod FailedDecision(ws As %String, g As %Integer, id As %String, objectId As %String, kind As %String = "decision_complete")
{
	Set at = ..Ago(30)
	Set rs = ##class(%SQL.Statement).%ExecDirect(, "INSERT INTO Contrast_Data.Handoff (workspaceId, generation, id, kind, state, targetGeneration, objectType, objectId, payload, attempts, nextAttemptAt, createdAt, correlationId, lastError) VALUES (?, ?, ?, ?, 'failed', ?, 'decision_issue', ?, '{}', 1, '2999-12-31 00:00:00', ?, 'c-ready-test-0000000000000002', 'decision deadline passed')", ws, g, id, kind, g, objectId, at)
	If rs.%SQLCODE < 0 $$$ThrowStatus($$$ERROR($$$GeneralError, "the test's hand-off row "_id_" was not written: SQLCODE "_rs.%SQLCODE_" "_rs.%Message))
}

/// Check <code>handoffs</code> ages a queued row from when it was last queued afresh, as for a row queued again by the
/// release's send, which clears its first attempt and makes it due now. A row written and last due an hour ago, never
/// attempted, fails the check; due again five seconds ago with no first attempt, it passes with an age under a minute;
/// first attempted four seconds ago and waiting for its next attempt in two seconds, as after a "not yet", it still
/// passes, aged from that attempt; first attempted an hour ago and waiting for its next attempt, it fails; and never
/// attempted and due only in the future, it is aged from <code>createdAt</code> and fails. The passing steps run only
/// when the instance holds no older queued row of its own, and say so when they do not. The worker is held while the
/// rows exist.
Method TestQueuedAgeFromSend()
{
	Set ws = "t-ready-"_$Job
	Do ..CleanHandoffs(ws)
	Set kind = ..HandledKind(.stub)
	If kind = "" {
		Do $$$AssertSkipped("no kind has a handler or is free for the test's own handler on this instance")
		Quit
	}
	Set held = ##class(Contrast.Test.Release).HoldWorker()
	Try {
		Set before = ##class(Contrast.Health).ReadyHandoffs(.detail, .base)
		Do ##class(Contrast.Test.API).MakeWorkspace(ws, 1, 1)
		Do ..Handoff(ws, "ho-1-1", kind, "queued", 3600)
		If stub '= "" Do $$$AssertStatusOK(..StubHandler(stub), "the test's handler for "_kind_" is compiled")
		Set ok = ##class(Contrast.Health).ReadyHandoffs(.detail, .figures)
		Do $$$AssertNotTrue(ok, "a queued row written and last due an hour ago fails: "_detail)
		Do $$$AssertTrue(figures.oldestQueuedSeconds >= 3600, "its age counts from then: "_figures.oldestQueuedSeconds)
		Set young = (base.oldestQueuedSeconds = 0)
		If 'young Do $$$AssertSkipped("the instance holds a queued row "_base.oldestQueuedSeconds_" seconds old of its own, so a young row cannot be told apart")
		Do ..Exec(ws, "nextAttemptAt = ?, firstAttemptAt = NULL", ..Ago(5))
		Set ok = ##class(Contrast.Health).ReadyHandoffs(.detail, .figures)
		If young {
			Do $$$AssertEquals(ok, before, "sent again five seconds ago it gives the verdict it gave before the row: "_detail)
			Do $$$AssertTrue((figures.oldestQueuedSeconds >= 5) && (figures.oldestQueuedSeconds < 60), "aged from when it was due again: "_figures.oldestQueuedSeconds)
		}
		Do ..Exec(ws, "firstAttemptAt = ?, nextAttemptAt = ?", ..Ago(4), ..Ago(-2))
		Set ok = ##class(Contrast.Health).ReadyHandoffs(.detail, .figures)
		If young {
			Do $$$AssertEquals(ok, before, "attempted four seconds ago and waiting for its next attempt, it still gives that verdict: "_detail)
			Do $$$AssertTrue((figures.oldestQueuedSeconds >= 4) && (figures.oldestQueuedSeconds < 60), "aged from its first attempt after the send: "_figures.oldestQueuedSeconds)
		}
		Do ..Exec(ws, "firstAttemptAt = ?", ..Ago(3600))
		Set ok = ##class(Contrast.Health).ReadyHandoffs(.detail, .figures)
		Do $$$AssertNotTrue(ok, "first attempted an hour ago and waiting for its next attempt, it fails: "_detail)
		Do $$$AssertTrue(figures.oldestQueuedSeconds >= 3600, "aged from that attempt: "_figures.oldestQueuedSeconds)
		Do ..Exec(ws, "firstAttemptAt = NULL")
		Do ..NotDue(ws)
		Set ok = ##class(Contrast.Health).ReadyHandoffs(.detail, .figures)
		Do $$$AssertNotTrue(ok, "never attempted and due only in the future it is aged from createdAt, and fails: "_detail)
		Do $$$AssertTrue(figures.oldestQueuedSeconds >= 3600, "with its age from createdAt: "_figures.oldestQueuedSeconds)
	} Catch ex {
		Do $$$AssertFailure("TestQueuedAgeFromSend raised "_ex.DisplayString())
	}
	Do ..CleanHandoffs(ws)
	If (stub '= "") && ##class(%Dictionary.ClassDefinition).%ExistsId(stub) Do $System.OBJ.Delete(stub, "-d")
	Do ##class(Contrast.Test.Release).ReleaseWorker(held)
}

/// Sets <var>columns</var> (an SQL assignment list with up to two <code>?</code>) on the test's hand-off rows of
/// workspace <var>ws</var>.
ClassMethod Exec(ws As %String, columns As %String, one As %String = "", two As %String = "")
{
	Set args = 0
	If columns [ "?" Set args = args + 1, args(args) = one
	If $Length(columns, "?") > 2 Set args = args + 1, args(args) = two
	Set args = args + 1, args(args) = ws
	Set rs = ##class(%SQL.Statement).%ExecDirect(, "UPDATE Contrast_Data.Handoff SET "_columns_" WHERE workspaceId = ?", args...)
	If rs.%SQLCODE < 0 $$$ThrowStatus($$$ERROR($$$GeneralError, "the test's hand-off rows were not changed: SQLCODE "_rs.%SQLCODE_" "_rs.%Message))
}

/// Check <code>handoffs</code> names each of the eleven kinds whose handler class is not compiled, by the worker's own
/// rule, and that alone does not fail it. A handler class the test compiles for one such kind takes that kind off the
/// list, and the kind is named again once the class is removed.
/// <p>On a complete instance every kind has its handler, so the test takes the first kind with no queued or running
/// row and, through the worker's test point (test mode only), has a class of the test's own stand in for that kind's
/// handler class while it runs: the kind has no compiled handler while that class does not exist, and while it is
/// saved but not compiled, and has one once it is compiled. The kind's own handler class is never touched, and the
/// point is removed at the end, whatever was thrown before.</p>
Method TestHandoffKinds()
{
	Set kinds = ##class(Contrast.Health).Kinds()
	Do $$$AssertEquals($ListLength(kinds), 11, "the eleven kinds of hand-off, the receipt's mirror among them")
	Do $$$AssertTrue($ListFind(kinds, "receipt_mirror"), "receipt_mirror is a kind of hand-off")
	Quit:'$$$AssertEquals(##class(Contrast.Setup).Setting("CONTRAST_TEST_MODE"), "1", "the test needs CONTRAST_TEST_MODE=1 for the worker's test point")
	Set free = "", class = "Contrast.Test.HandlerStandIn"_$Job
	For i = 1:1:$ListLength(kinds) If ..Rows($List(kinds, i)) = 0 Set free = $List(kinds, i) Quit
	If free = "" {
		Do $$$AssertFailure("every kind has a queued or running row on this instance, so none can be given the test's handler class")
		Quit
	}
	If ##class(%Dictionary.ClassDefinition).%ExistsId(class) Do $System.OBJ.Delete(class, "-d")
	// Everything from the point's Set to its Kill is in one protected block; whatever is thrown there is a failure
	// with its text, and the point and the test's class are removed after it in every path.
	Try {
		Set ^Contrast.TestFailAt("handler_class", free) = class
		Set ok = ##class(Contrast.Health).ReadyHandoffs(.detail)
		For i = 1:1:$ListLength(kinds) {
			Set kind = $List(kinds, i), compiled = ##class(Contrast.BS.HandoffWorker).HandlerCompiled(kind)
			Do $$$AssertEquals(..Named(detail, kind), 'compiled, "kind "_kind_" is named exactly when its handler is not compiled")
		}
		Do $$$AssertNotTrue(##class(Contrast.BS.HandoffWorker).HandlerCompiled(free), "kind "_free_" has no compiled handler while the class that stands in for its handler does not exist")
		If ##class(Contrast.Health).KindsWithoutHandler() '= "" {
			Do $$$AssertTrue(detail [ "; no handler is installed yet for ", "the detail names them: "_detail)
		}
		Set def = ##class(%Dictionary.ClassDefinition).%New(class)
		Set def.Abstract = 1, def.Description = "A handler compiled by Contrast.Test.Health for one test and removed after it."
		Set m = ##class(%Dictionary.MethodDefinition).%New(class_":Run")
		Set m.ClassMethod = 1, m.ReturnType = "%String", m.FormalSpec = "handoff:Contrast.Data.Handoff,*productRef:%String,*message:%String"
		Do m.Implementation.WriteLine("	Set productRef = """", message = """"")
		Do m.Implementation.WriteLine("	Quit ""done""")
		Do def.Methods.Insert(m)
		Do $$$AssertStatusOK(def.%Save(), "the test's handler class for "_free_" is saved")
		// A class that is defined but not compiled is no handler yet: the worker would not run it.
		Set again = ##class(Contrast.Health).ReadyHandoffs(.detail)
		Do $$$AssertTrue(..Named(detail, free), "kind "_free_" is still named while its handler is saved but not compiled: "_detail)
		Do $$$AssertStatusOK($System.OBJ.Compile(class, "ck-d"), "and compiled")
		Set again = ##class(Contrast.Health).ReadyHandoffs(.detail)
		Do $$$AssertNotTrue(..Named(detail, free), "kind "_free_" is no longer named once its handler is compiled: "_detail)
		Do $$$AssertEquals(again, ok, "the verdict does not change with the handlers")
		Do $$$AssertStatusOK($System.OBJ.Delete(class, "-d"), "the test's handler class is removed")
		Set again = ##class(Contrast.Health).ReadyHandoffs(.detail)
		Do $$$AssertTrue(..Named(detail, free), "kind "_free_" is named again once the class is removed")
		Do $$$AssertEquals(again, ok, "and the verdict is what it was")
		Kill ^Contrast.TestFailAt("handler_class", free)
		Do ##class(Contrast.Health).ReadyHandoffs(.detail)
		Do $$$AssertEquals(..Named(detail, free), '##class(Contrast.BS.HandoffWorker).HandlerCompiled(free), "with the point removed, kind "_free_" is named as its own handler says: "_detail)
	} Catch ex {
		Do $$$AssertFailure("TestHandoffKinds raised "_ex.DisplayString())
	}
	Kill ^Contrast.TestFailAt("handler_class", free)
	If ##class(%Dictionary.ClassDefinition).%ExistsId(class) Do $System.OBJ.Delete(class, "-d")
}

/// Check <code>handoffs</code> does not age a queued row whose kind has no compiled handler, since the worker never
/// claims it: a row of such a kind queued 400 seconds ago passes, is counted as queued, leaves
/// <code>oldestQueuedSeconds</code> as it was, and the detail names its kind among those that wait for a handler.
/// <p>On a complete instance every kind has its handler, so the test takes the first kind with no queued or running
/// row and, through the worker's test point (test mode only), has a class that does not exist stand in for that
/// kind's handler class while its row exists: the kind then has no compiled handler for the check and for the worker
/// alike. The point is removed at the end, whatever was thrown before.</p>
Method TestHandoffsWithoutHandler()
{
	Set ws = "t-wait-"_$Job
	Do ..CleanHandoffs(ws)
	Quit:'$$$AssertEquals(##class(Contrast.Setup).Setting("CONTRAST_TEST_MODE"), "1", "the test needs CONTRAST_TEST_MODE=1 for the worker's test point")
	Set kinds = ##class(Contrast.Health).Kinds(), kind = "", none = "Contrast.Test.HandlerStandIn"_$Job
	For i = 1:1:$ListLength(kinds) If ..Rows($List(kinds, i)) = 0 Set kind = $List(kinds, i) Quit
	If kind = "" {
		Do $$$AssertFailure("every kind has a queued or running row on this instance, so none can be taken off its handler for the test")
		Quit
	}
	If ##class(%Dictionary.ClassDefinition).%ExistsId(none) Do $System.OBJ.Delete(none, "-d")
	// Everything from the point's Set to its Kill is in one protected block; whatever is thrown there is a failure
	// with its text, and the point, the test's row and its workspace are removed after it in every path.
	Set cleaned = 0
	Try {
		Set ^Contrast.TestFailAt("handler_class", kind) = none
		Set before = ##class(Contrast.Health).ReadyHandoffs(.detail, .base)
		Do $$$AssertTrue($ListFind(##class(Contrast.Health).KindsWithoutHandler(), kind) > 0, "kind "_kind_" has no compiled handler while the test runs")
		Do ##class(Contrast.Test.API).MakeWorkspace(ws, 1, 1)
		Do ..Handoff(ws, "ho-1-1", kind, "queued", 400)
		Set ok = ##class(Contrast.Health).ReadyHandoffs(.detail, .figures)
		Do $$$AssertEquals(ok, before, "a queued row of 400 seconds of kind "_kind_", which has no handler, does not change the verdict: "_detail)
		Do $$$AssertEquals(figures.queued - base.queued, 1, "the queued row is counted")
		Do $$$AssertEquals(figures.oldestQueuedSeconds, base.oldestQueuedSeconds, "its age is not taken: "_figures.oldestQueuedSeconds)
		Set waiting = $Piece($Piece($Piece(detail, " for a handler to be installed, of ", 2), ";"), ".")
		Set waiting = $Select($Extract(waiting, 1, 6) = "kinds ": $Extract(waiting, 7, *), 1: $Extract(waiting, 6, *))
		Do $$$AssertTrue($ListFind($ListFromString($Translate(waiting, " ")), kind), "the detail names kind "_kind_" among those that wait for a handler: "_detail)
		Do $$$AssertTrue(detail [ " queued hand-off", "and counts the waiting rows: "_detail)
		Do ..AssertPlain(detail)
		If before Do $$$AssertTrue(ok, "check handoffs passes with the row waiting")
		Do ..CleanHandoffs(ws)
		Set cleaned = 1
		Set after = ##class(Contrast.Health).ReadyHandoffs(.detail, .figures)
		Do $$$AssertEquals(after, before, "the verdict is what it was once the test's row is gone")
		Do $$$AssertEquals(figures.queued, base.queued, "and so is the queued count")
	} Catch ex {
		Do $$$AssertFailure("TestHandoffsWithoutHandler raised "_ex.DisplayString())
	}
	Kill ^Contrast.TestFailAt("handler_class", kind)
	If 'cleaned Do ..CleanHandoffs(ws)
}

/// A kind of hand-off that has a compiled handler, for the tests that age rows. When none has one, a kind with no
/// handler class and no queued or running rows, with the name of the handler class the test is to compile for it in
/// <var>stub</var> (by <method>StubHandler</method>, once its rows are held back, and removed after); "" when there is
/// no such kind either. A kind given in <var>except</var> is never chosen.
ClassMethod HandledKind(Output stub As %String, except As %String = "") As %String
{
	Set stub = "", kinds = ##class(Contrast.Health).Kinds(), free = ""
	For i = 1:1:$ListLength(kinds) {
		Set kind = $List(kinds, i)
		If kind = except Set kind = "" Continue
		If ##class(Contrast.BS.HandoffWorker).HandlerCompiled(kind) Quit
		If (free = "") && '##class(%Dictionary.ClassDefinition).%ExistsId(##class(Contrast.BS.HandoffWorker).HandlerClass(kind)) && (..Rows(kind) = 0) Set free = kind
		Set kind = ""
	}
	If $Get(kind) '= "" Quit kind
	If free '= "" Set stub = ##class(Contrast.BS.HandoffWorker).HandlerClass(free)
	Quit free
}

/// Saves and compiles <var>class</var> as a handler that does nothing but answer <code>done</code>.
ClassMethod StubHandler(class As %String) As %Status
{
	Set def = ##class(%Dictionary.ClassDefinition).%New(class)
	Set def.Abstract = 1, def.Description = "A handler compiled by Contrast.Test.Health for one test and removed after it."
	Set m = ##class(%Dictionary.MethodDefinition).%New(class_":Run")
	Set m.ClassMethod = 1, m.ReturnType = "%String", m.FormalSpec = "handoff:Contrast.Data.Handoff,*productRef:%String,*message:%String"
	Do m.Implementation.WriteLine("	Set productRef = """", message = """"")
	Do m.Implementation.WriteLine("	Quit ""done""")
	Do def.Methods.Insert(m)
	Set sc = def.%Save()
	If $$$ISERR(sc) Quit sc
	Quit $System.OBJ.Compile(class, "ck-d")
}

/// Makes the test's hand-off rows in workspace <var>ws</var> due only far in the future, so the worker does not
/// claim them while the test reads them.
ClassMethod NotDue(ws As %String)
{
	Set rs = ##class(%SQL.Statement).%ExecDirect(, "UPDATE Contrast_Data.Handoff SET nextAttemptAt = '2999-12-31 00:00:00' WHERE workspaceId = ?", ws)
	If rs.%SQLCODE < 0 $$$ThrowStatus($$$ERROR($$$GeneralError, "the test's hand-off rows were not held back: SQLCODE "_rs.%SQLCODE_" "_rs.%Message))
}

/// A reset of the base workspace that commits while a request computes the readiness answer, on the path where the
/// request holds the store: the request's computing is held at the test point between its end and its check against
/// the reset's marker (<method>Contrast.Health.HoldComputed</method>), and real resets are sent through the gateway
/// in that time.
/// <ul><li>One reset: the answer is computed once more, its computing began after the reset committed, and that one
/// is stored and served.</li>
/// <li>Two resets, one in each of the first two computings: computed three times, the third begun after the second
/// reset, stored and served.</li>
/// <li>A reset in each of three computings: no fourth computing; the answer is <code>not_ready</code>, check
/// <code>plan</code> fails and says why, the stored answer is never served again, and the next request computes a
/// new one whose check <code>plan</code> passes.</li></ul>
Method TestReadyOvertaken()
{
	Quit:'$$$AssertEquals(##class(Contrast.Setup).Setting("CONTRAST_TEST_MODE"), "1", "the test needs CONTRAST_TEST_MODE=1 for the readiness test point")
	For resets = 1, 2 {
		If '..Overtake(resets, 0, .answer, .held, .moved, .stored) Quit
		Set what = resets_" reset"_$Select(resets = 1: "", 1: "s")_" while it was computed"
		Do $$$AssertEquals(held, resets + 1, what_": the answer was computed "_(resets + 1)_" times")
		Do $$$AssertTrue($ListValid(stored) && ($ListGet(stored, 3) > moved), what_": the stored answer's computing began after the last reset committed")
		If $ListValid(stored) Do $$$AssertEquals({}.%FromJSON($ListGet(stored, 2)).checkedAt, answer.checkedAt, what_": the answer served is the one stored")
		Do $$$AssertEquals(..PlanCheckOf(answer).state, "pass", what_": check plan passes on the new generation's plan")
	}
	If '..Overtake(3, 0, .answer, .held, .moved, .stored) Quit
	Do $$$AssertEquals(held, 3, "a reset in each computing: computed three times, never a fourth")
	Do $$$AssertEquals(answer.state, "not_ready", "then the answer is not_ready, never an ok begun before a reset committed")
	Do $$$AssertEquals(..PlanCheckOf(answer).state_": "_..PlanCheckOf(answer).detail, "fail: "_##class(Contrast.Health).#UNSETTLED, "and check plan fails and says why")
	Do $$$AssertEquals(##class(Contrast.Health).Stored(1), "", "that answer, begun before the last reset, is never served again")
	Set next = ##class(Contrast.Health).Answer()
	Do $$$AssertEquals(..PlanCheckOf(next).state, "pass", "the next request computes a new answer, whose check plan passes")
}

/// The same on the path where a request has waited in vain for the store: the test holds the store's lock, as a
/// request that computes does, so the request computes its own answer and stores nothing. One reset in its first
/// computing: computed once more and served. A reset in each of three computings: <code>not_ready</code>, check
/// <code>plan</code> failed with the reason, and no fourth computing.
Method TestReadyOvertakenLockWait()
{
	Quit:'$$$AssertEquals(##class(Contrast.Setup).Setting("CONTRAST_TEST_MODE"), "1", "the test needs CONTRAST_TEST_MODE=1 for the readiness test point")
	If '..Overtake(1, 1, .answer, .held, .moved, .stored) Quit
	Do $$$AssertEquals(held, 2, "one reset while it was computed: the answer was computed twice")
	Do $$$AssertEquals(stored, "", "a request that waited in vain for the store stores nothing")
	Do $$$AssertEquals(..PlanCheckOf(answer).state, "pass", "check plan passes on the new generation's plan")
	If '..Overtake(3, 1, .answer, .held, .moved, .stored) Quit
	Do $$$AssertEquals(held, 3, "a reset in each computing: computed three times, never a fourth")
	Do $$$AssertEquals(answer.state, "not_ready", "then the answer is not_ready")
	Do $$$AssertEquals(..PlanCheckOf(answer).state_": "_..PlanCheckOf(answer).detail, "fail: "_##class(Contrast.Health).#UNSETTLED, "and check plan fails and says why")
}

/// The rules of check <code>mode</code>, from given settings and facts: the mode object at the defaults; the demo
/// mode, the AI mode and its reason; the switches away from their defaults and the reservation mirror switched off by
/// the first start; each setting outside its allowed values named, alone or with others; the scenarios rule; the
/// test provider only in test mode; unknown <code>CONTRAST_</code> names reported, never failing; the last start's
/// failed status with its sentence; a changed <code>CONTRAST_DEMO</code> in the words of each route; the order of the
/// failures; the licence warning. Nothing is read from or written to the instance.
Method TestModeRules()
{
	Do ..ModeDefaults(.base)
	Set ok = ##class(Contrast.Health).ModeJudge(.base, .facts, .detail, .mode)
	Do $$$AssertTrue(ok, "the defaults pass")
	Do $$$AssertEquals(detail, "Local mode, rules.", "the passing detail at the defaults")
	Do $$$AssertEquals(mode.%ToJSON(), "{""demo"":false,""aiMode"":""rules"",""aiFallbackReason"":""no_key"",""issueRoute"":""kpi"",""visitorIssues"":""product"",""reservationMirror"":true,""packingRoute"":""workflow"",""scenarios"":[""friday""],""testMode"":false,""changedSwitches"":[],""unknownSettings"":[]}", "the mode object at the defaults, in the answer's order")

	Do ..Mode(.base, "CONTRAST_DEMO", "1", , .ok, .detail, .mode)
	Do $$$AssertEquals(ok_" "_detail_" "_mode.demo, "1 Demo mode, rules. 1", "demo mode")
	Do ..Mode(.base, "CONTRAST_AI_MODE", "rules", , .ok, .detail, .mode)
	Do $$$AssertEquals(ok_" "_mode.aiFallbackReason_" "_mode.changedSwitches.%ToJSON(), "1 switched_off [""CONTRAST_AI_MODE""]", "the AI switched off: its reason, and a switch away from its default")

	Kill v Merge v = base
	Set v("CONTRAST_ISSUE_ROUTE") = "api", v("CONTRAST_RESERVATION_MIRROR") = "0", v("CONTRAST_PACKING_ROUTE") = "table", v("CONTRAST_WEATHER_SOURCE") = "off"
	Kill f
	Set ok = ##class(Contrast.Health).ModeJudge(.v, .f, .detail, .mode)
	Do $$$AssertTrue(ok, "switches away from their defaults do not fail it")
	Do $$$AssertEquals(mode.changedSwitches.%ToJSON(), "[""CONTRAST_ISSUE_ROUTE"",""CONTRAST_RESERVATION_MIRROR"",""CONTRAST_PACKING_ROUTE"",""CONTRAST_WEATHER_SOURCE""]", "changed switches, in the table's order")
	Do $$$AssertEquals(mode.issueRoute_" "_mode.reservationMirror_" "_mode.packingRoute, "api 0 table", "and their values")
	Kill f Set f("mirrorOff") = "1"
	Set ok = ##class(Contrast.Health).ModeJudge(.base, .f, .detail, .mode)
	Do $$$AssertEquals(ok_" "_mode.reservationMirror_" "_mode.changedSwitches.%ToJSON(), "1 0 []", "the mirror switched off by the first start: off, and no switch changed")

	Do ..Mode(.base, "CONTRAST_SCENARIOS", "monday", , .ok, .detail, .mode)
	Do $$$AssertEquals(ok_" "_detail, "0 CONTRAST_SCENARIOS=monday lists monday, which this build does not hold: remove CONTRAST_SCENARIOS from the instance's environment, or set it there to friday.", "scenarios without friday fail, and monday is named as the stage names it")
	Do $$$AssertEquals(mode.scenarios.%ToJSON(), "[""monday""]", "and the scenarios are reported as listed")
	Do ..Mode(.base, "CONTRAST_SCENARIOS", "friday,tuesday", , .ok, .detail)
	Do $$$AssertEquals(ok_" "_detail, "0 CONTRAST_SCENARIOS=friday,tuesday does not list friday, or lists a scenario other than friday and monday: remove CONTRAST_SCENARIOS from the instance's environment, or set it there to friday.", "an id that is no scenario fails")
	Do ..Mode(.base, "CONTRAST_SCENARIOS", "monday, tuesday", , .ok, .detail)
	Do $$$AssertEquals(ok_" "_detail, "0 CONTRAST_SCENARIOS=monday, tuesday lists monday, which this build does not hold: remove CONTRAST_SCENARIOS from the instance's environment, or set it there to friday.", "a list with monday and an id that is no scenario names monday first, as the stage does")
	Do ..Mode(.base, "CONTRAST_SCENARIOS", "", , .ok)
	Do $$$AssertEquals(ok, 0, "no scenario fails")
	Do ..Mode(.base, "CONTRAST_SCENARIOS", "friday, monday", , .ok, .detail, .mode)
	Do $$$AssertEquals(ok_" "_mode.scenarios.%ToJSON(), "1 [""friday"",""monday""]", "friday and monday pass, spaces ignored")

	Do ..Mode(.base, "CONTRAST_AI_PROVIDER", "stub", , .ok, .detail)
	Do $$$AssertEquals(ok_" "_detail, "0 CONTRAST_AI_PROVIDER=stub is not a provider Contrast knows: remove CONTRAST_AI_PROVIDER from the instance's environment, or set it there to openai or anthropic.", "the test provider outside test mode fails")
	Kill v Merge v = base Set v("CONTRAST_AI_PROVIDER") = "stub", v("CONTRAST_TEST_MODE") = "1"
	Set ok = ##class(Contrast.Health).ModeJudge(.v, .f0, .detail, .mode)
	Do $$$AssertEquals(ok_" "_mode.testMode, "1 1", "the test provider in test mode passes, and test mode is reported")
	For provider = "openai", "anthropic" {
		Do ..Mode(.base, "CONTRAST_AI_PROVIDER", provider, , .ok)
		Do $$$AssertTrue(ok, "provider "_provider_" passes")
	}
	Do ..Mode(.base, "CONTRAST_AI_PROVIDER", "other", , .ok)
	Do $$$AssertEquals(ok, 0, "another provider fails")

	Do ..Mode(.base, "CONTRAST_LOAD_DATA", "2", , .ok, .detail)
	Do $$$AssertEquals(ok_" "_detail, "0 CONTRAST_LOAD_DATA=2 is not a load mode: remove CONTRAST_LOAD_DATA from the instance's environment, or set it there to 1, 0 or bom.", "a load mode outside its values fails, named with its value and what to change")
	Kill f Set f("route") = "docker"
	Do ..Mode(.base, "CONTRAST_LOAD_DATA", "2", .f, .ok, .detail)
	Do $$$AssertEquals(ok_" "_detail, "0 CONTRAST_LOAD_DATA=2 is not a load mode: remove that line from .env, or set it to 1, 0 or bom.", "on the Docker route, the stage data line's words with a full stop")
	Do ..Mode(.base, "CONTRAST_DEMO", "yes", , .ok, .detail)
	Do $$$AssertEquals(ok_" "_detail, "0 CONTRAST_DEMO=yes is not one of its values: remove CONTRAST_DEMO from the instance's environment, or set it there to 0 or 1.", "a demo flag outside its values fails")
	For name = "CONTRAST_PRIORITY_RULE", "CONTRAST_OVERDUE_BASIS", "CONTRAST_SHELF_LIFE_LAST_DAY", "CONTRAST_AI_MODE", "CONTRAST_WEATHER_SOURCE", "CONTRAST_LOG_LEVEL", "CONTRAST_TEST_MODE", "CONTRAST_ISSUE_ROUTE", "CONTRAST_HUMIDITY_ROUTE", "CONTRAST_VISITOR_ISSUES", "CONTRAST_RESERVATION_MIRROR", "CONTRAST_PACKING_ROUTE" {
		Do ..Mode(.base, name, "unknown_value", , .ok, .detail)
		Do $$$AssertEquals(ok_" "_$Piece(detail, " "), "0 "_name_"=unknown_value", name_" outside its values fails and is named with its value")
		Do ..AssertPlain(detail)
	}
	Kill v Merge v = base Set v("CONTRAST_LOAD_DATA") = "2", v("CONTRAST_LOG_LEVEL") = "loud"
	Set ok = ##class(Contrast.Health).ModeJudge(.v, .f0, .detail)
	Do $$$AssertEquals(ok_" "_detail, "0 CONTRAST_LOAD_DATA=2 and CONTRAST_LOG_LEVEL=loud are not values these settings take: remove them from the instance's environment, and each takes its default.", "two settings outside their values")
	Set v("CONTRAST_PACKING_ROUTE") = "box"
	Set ok = ##class(Contrast.Health).ModeJudge(.v, .f0, .detail)
	Do $$$AssertEquals(detail, "CONTRAST_LOAD_DATA=2, CONTRAST_LOG_LEVEL=loud and CONTRAST_PACKING_ROUTE=box are not values these settings take: remove them from the instance's environment, and each takes its default.", "three settings outside their values")

	Kill f Set f("unknown") = $ListBuild("CONTRAST_COLOUR", "CONTRAST_SIZE")
	Set ok = ##class(Contrast.Health).ModeJudge(.base, .f, .detail, .mode)
	Do $$$AssertEquals(ok_" "_detail, "1 Local mode, rules; unknown settings ignored: CONTRAST_COLOUR, CONTRAST_SIZE.", "unknown names are reported in the detail and never fail it")
	Do $$$AssertEquals(mode.unknownSettings.%ToJSON(), "[""CONTRAST_COLOUR"",""CONTRAST_SIZE""]", "and listed by name")

	Kill f Set f("atStart") = "failed", f("atStartDetail") = "the product's own API sign-in could not be set at this start"
	Set ok = ##class(Contrast.Health).ModeJudge(.base, .f, .detail)
	Do $$$AssertEquals(ok_" "_detail, "0 The product's own API sign-in could not be set at this start.", "the last start's failed status fails it with its sentence")
	Set f("atStartDetail") = "the product API credential could not be set again at this start; see readiness check mode"
	Set ok = ##class(Contrast.Health).ModeJudge(.base, .f, .detail)
	Do $$$AssertEquals(ok_" "_detail, "0 The product API credential could not be set again at this start.", "a kept sentence that points to this check loses the pointer")
	Kill f Set f("atStart") = "failed"
	Set ok = ##class(Contrast.Health).ModeJudge(.base, .f, .detail)
	Do $$$AssertEquals(ok_" "_detail, "0 The last start did not finish setting up.", "a failed status with no sentence")
	Kill f Set f("atStart") = "ok"
	Set ok = ##class(Contrast.Health).ModeJudge(.base, .f, .detail)
	Do $$$AssertTrue(ok, "the status ok passes")

	Kill f Set f("demoAtFirstStart") = "1", f("route") = "docker"
	Set ok = ##class(Contrast.Health).ModeJudge(.base, .f, .detail)
	Do $$$AssertEquals(ok_" "_detail, "0 CONTRAST_DEMO=0 differs from the 1 of the first start: set it back to 1 in .env, or run docker compose down -v, which removes the data.", "a changed CONTRAST_DEMO on the Docker route")
	Kill f Set f("demoAtFirstStart") = "1"
	Set ok = ##class(Contrast.Health).ModeJudge(.base, .f, .detail)
	Do $$$AssertEquals(ok_" "_detail, "0 CONTRAST_DEMO=0 differs from the 1 of the first install: install again with -Ddemo=1, or uninstall Contrast with zpm ""uninstall contrast"" (this removes Contrast's data), then install it again.", "a changed CONTRAST_DEMO on the IPM route, with no Docker words")
	Kill f Set f("demoAtFirstStart") = "0", f("route") = "docker"
	Set ok = ##class(Contrast.Health).ModeJudge(.base, .f, .detail)
	Do $$$AssertTrue(ok, "CONTRAST_DEMO as it was at the first start passes")

	Kill v Merge v = base Set v("CONTRAST_LOAD_DATA") = "2"
	Kill f Set f("demoAtFirstStart") = "1", f("route") = "docker", f("atStart") = "failed", f("atStartDetail") = "the interval could not be set"
	Set ok = ##class(Contrast.Health).ModeJudge(.v, .f, .detail)
	Do $$$AssertEquals($Piece(detail, "="), "CONTRAST_DEMO", "a changed CONTRAST_DEMO comes first")
	Kill f("demoAtFirstStart")
	Set ok = ##class(Contrast.Health).ModeJudge(.v, .f, .detail)
	Do $$$AssertEquals(detail, "CONTRAST_LOAD_DATA=2 is not a load mode: remove that line from .env, or set it to 1, 0 or bom.", "then a setting outside its values")
	Set ok = ##class(Contrast.Health).ModeJudge(.base, .f, .detail)
	Do $$$AssertEquals(detail, "The interval could not be set.", "then the last start's status")

	Kill f Set f("licenceUnits") = 6, f("licenceTotal") = 8
	Set ok = ##class(Contrast.Health).ModeJudge(.base, .f, .detail)
	Do $$$AssertEquals(ok_" "_detail, "1 Local mode, rules; 6 of 8 licence units in use.", "a warning from 6 licence units, which does not fail it")
	Set f("licenceUnits") = 5
	Set ok = ##class(Contrast.Health).ModeJudge(.base, .f, .detail)
	Do $$$AssertEquals(detail, "Local mode, rules.", "no warning at 5")
	Set f("licenceUnits") = 7, f("licenceTotal") = 0, f("unknown") = $ListBuild("CONTRAST_COLOUR")
	Set ok = ##class(Contrast.Health).ModeJudge(.base, .f, .detail)
	Do $$$AssertEquals(detail, "Local mode, rules; unknown settings ignored: CONTRAST_COLOUR; 7 licence units in use.", "the warning with no known total, after the unknown names")
	Do ..AssertPlain(detail)
	Kill f Set f("licenceUnits") = 6, f("licenceTotal") = 8
	Do ..Mode(.base, "CONTRAST_DEMO", "1", .f, .ok, .detail)
	Do $$$AssertEquals(ok_" "_detail, "1 Demo mode, rules.", "in demo mode no warning names the licence units, at 6 of 8 as at any number")
}

/// The switches whose change check <code>mode</code> reports are compared with the defaults the settings reader
/// applies, and each is a setting the reader knows, with its default among the values check <code>mode</code>
/// allows. Every setting check <code>mode</code> judges is one the reader knows.
Method TestModeSwitchDefaults()
{
	Set source = ##class(%Dictionary.CompiledMethod).%OpenId("Contrast.Setup||Table", 0)
	If '$IsObject(source) { Do $$$AssertFailure("the settings table of Contrast.Setup is not compiled") Quit }
	Set text = "" Do source.Implementation.Rewind()
	While 'source.Implementation.AtEnd { Set text = text_source.Implementation.ReadLine()_$Char(10) }
	Do ##class(Contrast.Health).Switches(.switches)
	Do ##class(Contrast.Health).Allowed(.allowed)
	Do $$$AssertEquals(switches, 7, "seven switches")
	For i = 1:1:switches {
		Set name = $List(switches(i), 1), default = $List(switches(i), 2)
		Do $$$AssertTrue(text [ ("$ListBuild("""_name_""", """_default_""")"), "switch "_name_"'s default "_default_" is the settings table's")
		Do $$$AssertTrue($ListFind(allowed(name), default), "and one of the values it allows")
	}
	For i = 1:1:allowed {
		Set name = allowed("order", i), known = 1
		Try { Do ##class(Contrast.Setup).Setting(name) } Catch { Set known = 0 }
		Do $$$AssertTrue(known, name_" is a setting the reader knows")
	}
}

/// Check <code>mode</code> on this instance: the mode object's fields and the figures, read under this process's
/// settings; the scenarios as <method>Contrast.Setup.Setting</method> gives them, failing without friday; an unknown
/// <code>CONTRAST_</code> name set in this process's environment reported and not failing; the last start's
/// <code>failed</code> status failing with its sentence, and the answer's entry still carrying the mode object; no
/// name of the settings table reported as unknown; a <code>CONTRAST_DEMO</code> that differs from the value of
/// the first start failing in this route's words. Each value the test changes is put back.
Method TestModeOnInstance()
{
	Set ok = ##class(Contrast.Health).ReadyMode(.detail, .figures, .mode)
	Do $$$AssertEquals(..Keys(mode), "demo,aiMode,aiFallbackReason,issueRoute,visitorIssues,reservationMirror,packingRoute,scenarios,testMode,changedSwitches,unknownSettings", "the mode object's fields, in order")
	Do $$$AssertEquals(..Keys(figures), "licenceUnits,databaseMb", "the figures: licence units and the database's size")
	Do $$$AssertTrue((figures.%GetTypeOf("licenceUnits") = "number") && (figures.licenceUnits >= 0) && (figures.licenceUnits = (figures.licenceUnits \ 1)), "licence units are a whole number: "_figures.licenceUnits)
	Do $$$AssertTrue((figures.%GetTypeOf("databaseMb") = "number") && (figures.databaseMb > 0) && (figures.databaseMb = (figures.databaseMb \ 1)), "the database's size is a whole number of MB: "_figures.databaseMb)
	Do ..AssertPlain(detail)
	Set listed = $Translate(##class(Contrast.Setup).Setting("CONTRAST_SCENARIOS"), " "), expect = []
	For i = 1:1:$Length(listed, ",") { Do expect.%Push($Piece(listed, ",", i)) }
	Do $$$AssertEquals(mode.scenarios.%ToJSON(), expect.%ToJSON(), "the scenarios are the setting's")
	Do $$$AssertEquals(mode.demo, (##class(Contrast.Setup).Setting("CONTRAST_DEMO") = "1"), "demo is the setting's")
	If '$ListFind($ListFromString(listed), "friday") {
		Do $$$AssertNotTrue(ok, "CONTRAST_SCENARIOS without friday fails the check")
		Do $$$AssertTrue(detail [ "CONTRAST_SCENARIOS", "and its detail names it: "_detail)
	}

	Set name = "CONTRAST_HEALTH_TEST_"_$Job
	Try {
		Do ..SetEnvironment(name, "1")
		Set again = ##class(Contrast.Health).ReadyMode(.detail2, , .mode2)
		Set names = "" For i = 0:1:mode2.unknownSettings.%Size() - 1 { Set names = names_$ListBuild(mode2.unknownSettings.%Get(i)) }
		Do $$$AssertTrue($ListFind(names, name), "an unknown CONTRAST_ name in the environment is reported: "_mode2.unknownSettings.%ToJSON())
		Do $$$AssertEquals(again, ok, "and does not change the verdict")
		If again Do $$$AssertTrue(detail2 [ name, "a passing detail names it: "_detail2)
	} Catch ex {
		Do $$$AssertFailure("the unknown name case raised "_ex.DisplayString())
	}
	Do ..SetEnvironment(name, "")
	Set again = ##class(Contrast.Health).ReadyMode(, , .mode2)
	Do $$$AssertNotTrue(mode2.unknownSettings.%ToJSON() [ name, "and is gone once the name is removed")

	// Every name of the settings table is a setting, whether the reader gives its value or refuses it (a secret, a
	// name only Compose reads): none is reported as unknown. Names the environment lacks are added, empty, for the call.
	Set table = ..TableNames(), added = ""
	Do $$$AssertTrue($ListFind(table, "CONTRAST_ADMIN_PASSWORD") && $ListFind(table, "CONTRAST_DEMO"), "the settings table's names are read: "_$ListLength(table))
	Try {
		For i = 1:1:$ListLength(table) {
			If '..HasEnvironment($List(table, i)) Do ..PutEnvironment($List(table, i), "") Set added = added_$ListBuild($List(table, i))
		}
		Set again = ##class(Contrast.Health).ReadyMode(.detail2, , .mode2)
		Set reported = ""
		For i = 0:1:mode2.unknownSettings.%Size() - 1 {
			If $ListFind(table, mode2.unknownSettings.%Get(i)) Set reported = reported_$ListBuild(mode2.unknownSettings.%Get(i))
		}
		Do $$$AssertEquals($ListToString(reported, ", "), "", "no setting of the table is reported as unknown")
		Do $$$AssertEquals(again, ok, "and the verdict does not change")
	} Catch ex {
		Do $$$AssertFailure("the settings table case raised "_ex.DisplayString())
	}
	For i = 1:1:$ListLength(added) { Do ..SetEnvironment($List(added, i), "") }

	Merge saved = ^Contrast.Config("atStart")
	Try {
		Kill ^Contrast.Config("atStart")
		Set ^Contrast.Config("atStart") = "failed", ^Contrast.Config("atStart", "detail") = "the product's own API sign-in could not be set at this start"
		Set failed = ##class(Contrast.Health).ReadyMode(.detail2)
		Do $$$AssertNotTrue(failed, "the last start's failed status fails the check")
		If ok Do $$$AssertEquals(detail2, "The product's own API sign-in could not be set at this start.", "with its sentence")
		// The readiness answer's entry for a failing check mode still carries the mode object a reader needs.
		Do ##class(Contrast.Health).StageStates(.states)
		If $Get(states("code")) = "done" {
			Set entry = ##class(Contrast.Health).Check("mode", .states)
			Do $$$AssertEquals(entry.state, "fail", "the answer's entry for check mode fails: "_entry.detail)
			Do $$$AssertTrue($IsObject(entry.mode), "and carries the mode object")
			If $IsObject(entry.mode) Do $$$AssertEquals(..Keys(entry.mode), "demo,aiMode,aiFallbackReason,issueRoute,visitorIssues,reservationMirror,packingRoute,scenarios,testMode,changedSwitches,unknownSettings", "with its eleven fields")
		} Else {
			Do $$$AssertSkipped("stage code is not done on this instance, so the answer does not call check mode")
		}
	} Catch ex {
		Do $$$AssertFailure("the failed start case raised "_ex.DisplayString())
	}
	Kill ^Contrast.Config("atStart") Merge ^Contrast.Config("atStart") = saved
	Do $$$AssertEquals(##class(Contrast.Health).ReadyMode(), ok, "the verdict is back once the status is put back")

	Set had = ($Data(^Contrast.Config("demoAtFirstStart"), first) # 2), demo = ##class(Contrast.Setup).Setting("CONTRAST_DEMO")
	Try {
		Set ^Contrast.Config("demoAtFirstStart") = $Select(demo = "1": "0", 1: "1")
		Set changed = ##class(Contrast.Health).ReadyMode(.detail2)
		Do $$$AssertNotTrue(changed, "CONTRAST_DEMO other than at the first start fails the check")
		Set other = $Select(demo = "1": "0", 1: "1")
		Set words = $Select($Get(^Contrast.Config("route")) = "docker": "CONTRAST_DEMO="_demo_" differs from the "_other_" of the first start: set it back to "_other_" in .env, or run docker compose down -v, which removes the data.", 1: "CONTRAST_DEMO="_demo_" differs from the "_other_" of the first install: install again with -Ddemo="_other_", or uninstall Contrast with zpm ""uninstall contrast"" (this removes Contrast's data), then install it again.")
		Do $$$AssertEquals(detail2, words, "in this route's words")
		Set ^Contrast.Config("demoAtFirstStart") = demo
		Do $$$AssertEquals(##class(Contrast.Health).ReadyMode(), ok, "CONTRAST_DEMO as at the first start does not change the verdict")
	} Catch ex {
		Do $$$AssertFailure("the CONTRAST_DEMO case raised "_ex.DisplayString())
	}
	If had { Set ^Contrast.Config("demoAtFirstStart") = first } Else { Kill ^Contrast.Config("demoAtFirstStart") }
	Do $$$AssertEquals(##class(Contrast.Health).ReadyMode(), ok, "the verdict is back once the value is put back")
}

/// The restart path of an install on an existing instance: readiness never starts the stages, it says they are
/// waiting and what to run, and the wait command starts them. A pending marker that no process holds, the state of an
/// instance restarted with a marker left in place: a readiness request answers <code>not_ready</code>, names stages
/// <code>data</code>, <code>workspace</code> and <code>product_loop</code> <code>pending</code>, says in each check
/// waiting on them that the stages are waiting and to run <code>do ##class(Contrast.Setup).Wait()</code>, and leaves
/// the marker; a readiness answer asked from this process, which holds the rights the stages need, starts nothing
/// either; then the wait command, <method>Contrast.Setup.Wait</method>, starts them once, and readiness stops saying
/// they wait to start. Stage
/// <code>product_loop</code>, left <code>pending</code>, runs one time; a stage that was
/// <code>done</code> is verified and keeps its attempt; the marker is cleared; later calls and requests start nothing.
/// When the instance holds no marker the test leaves one itself, with the load mode and demo setting the instance has
/// stored, and sets <code>product_loop</code> back to <code>pending</code>, as a restart in the middle of the stages
/// leaves them. Then, with no marker,
/// <method>Contrast.Setup.ResumePending</method> returns at once and starts nothing, and inside a transaction it never
/// starts the stages. On the Docker route, where nothing writes a marker, only that last part runs.
Method TestResumePending()
{
	If $Get(^Contrast.Config("route")) '= "docker" {
		Do ..RestartPath()
	} Else {
		Do $$$LogMessage("the Docker route writes no pending marker: the restart path itself is not run here")
	}

	// No marker: at once, and nothing runs.
	Do $$$AssertNotTrue(##class(Contrast.Setup).Pending(), "no install stages are pending")
	Do ..Attempts(.before)
	Set t0 = $ZHorolog, sc = ##class(Contrast.Setup).ResumePending(), took = $ZHorolog - t0
	Do $$$AssertStatusOK(sc, "with no marker ResumePending returns OK")
	Do $$$AssertTrue(took < 1, "and at once ("_$FNumber(took, "", 3)_" s)")
	Hang 2
	Do ..Attempts(.after)
	Do $$$AssertEquals(..Differences(.before, .after), "", "no stage ran")

	// Inside a transaction a marker is never acted on. The marker's lock is held meanwhile, so a readiness request
	// that reads the marker before the rollback starts nothing either.
	Lock +^Contrast.Install("pending"):10
	TStart
	Set ^Contrast.Install("pending") = $ListBuild("", "", "", "")
	Set sc = ##class(Contrast.Setup).ResumePending()
	TRollback
	Lock -^Contrast.Install("pending")
	Do $$$AssertStatusNotOK(sc, "inside a transaction ResumePending refuses: "_$System.Status.GetErrorText(sc))
	Do $$$AssertNotTrue(##class(Contrast.Setup).Pending(), "the marker written inside the transaction is gone with it")
	Hang 2
	Do ..Attempts(.after)
	Do $$$AssertEquals(..Differences(.before, .after), "", "no stage ran")
}

/// The first part of <method>TestResumePending</method>: the restart path itself.
Method RestartPath()
{
	Set left = ##class(Contrast.Setup).Pending()
	If 'left {
		Set ^Contrast.Install("pending") = ..Marker()
		&sql(UPDATE Contrast_Data.InstallStage SET state = 'pending' WHERE stage = 'product_loop')
		Do $$$AssertEquals(SQLCODE, 0, "stage product_loop set back to pending")
	}
	Do $$$LogMessage($Select(left: "a marker the fixture left in place before the restart", 1: "a marker the test left, with product_loop pending"))
	Do ..Attempts(.before, .state)
	Lock +^Contrast.Install("pending"):0
	Set free = $Test
	Lock:free -^Contrast.Install("pending")
	Do $$$AssertTrue(free, "no process holds the marker's lock")

	Kill ^Contrast.Health("ready")
	If '..Get("/health/ready", .response, .body) Quit
	Do $$$AssertEquals(response.StatusCode, 503, "the readiness request answers 503 while the stages are pending")
	Do $$$AssertEquals(body.state, "not_ready", "and not_ready")
	Do $$$AssertEquals(..Answered(body), "data:pending,workspace:pending,product_loop:pending", "and names the stages still to run pending")
	Do ..SaysWaiting(body, "the readiness request")
	// Readiness only reports: the hand-off worker's start or the wait command starts the stages.
	Hang 2
	Do ..Attempts(.unmoved)
	Do $$$AssertTrue(##class(Contrast.Setup).Pending(), "the readiness request left the marker in place")
	Do $$$AssertEquals(..Differences(.before, .unmoved), "", "and ran no stage")
	Kill ^Contrast.Health("ready")
	Set answer = ##class(Contrast.Health).Answer()
	Do $$$AssertEquals(answer.state, "not_ready", "a readiness answer asked from a process with every right is not_ready")
	Do ..SaysWaiting(answer, "that answer")
	Do $$$AssertNotTrue(..Started(), "and it started nothing: the marker is there and no process holds its lock")
	// A request that computed its answer before the stages' process took the marker's lock stores it while the wait
	// command starts them: a second process holds the store's lock and stores such an answer just after that.
	Kill ^Contrast.TestHold
	Job ##class(Contrast.Test.Health).HoldStore()::10
	Do $$$AssertTrue($Test, "a process that holds the readiness store is started")
	Set t0 = $ZHorolog
	For {
		Quit:$Data(^Contrast.TestHold("storing"))
		Quit:($ZHorolog - t0)>10
		Hang 0.1
	}
	Do $$$AssertTrue($Data(^Contrast.TestHold("storing")), "and holds it")
	// The wait command itself, for five seconds: it starts the stages and stops waiting before they end.
	Set sc = ##class(Contrast.Setup).Wait(5)
	Do $$$LogMessage("the wait command returned: "_$Select($$$ISOK(sc): "OK", 1: $System.Status.GetErrorText(sc)))
	Do $$$AssertTrue(..Started(), "the wait command started the stages' process: it holds the marker's lock, or has cleared the marker")
	Set t0 = $ZHorolog
	For {
		Quit:$Data(^Contrast.TestHold("kept"))
		Quit:($ZHorolog - t0)>20
		Hang 0.2
	}
	Do $$$AssertEquals($Get(^Contrast.TestHold("kept"), "no end"), 0, "an answer stored while the wait command started the stages was dropped, not kept")
	Kill ^Contrast.TestHold
	Set stored = ##class(Contrast.Health).Answer(), waits = 0
	Set iter = stored.checks.%GetIterator()
	While iter.%GetNext(, .check) { Set:check.detail[##class(Contrast.Health).#WAITING waits = waits + 1 }
	Do $$$AssertEquals(waits, 0, "once the wait command started them, readiness no longer says the stages wait to start")
	// Asked again while the stages run, nothing more starts.
	Do $$$AssertStatusOK(##class(Contrast.Setup).ResumePending(), "ResumePending while the stages run")
	Do $$$AssertStatusOK(##class(Contrast.Setup).ResumePending(), "and once more")

	Set t0 = $ZHorolog
	For {
		Quit:'##class(Contrast.Setup).Pending()
		Quit:($ZHorolog - t0)>300
		Hang 1
	}
	Do $$$AssertNotTrue(##class(Contrast.Setup).Pending(), "the marker is cleared once the stages ended, after "_($ZHorolog - t0 \ 1)_" s")
	Do ..Attempts(.after, .now)
	For stage = "data", "workspace", "product_loop" {
		Do $$$AssertEquals(now(stage), "done", "stage "_stage_" is done")
		If state(stage) = "done" {
			Do $$$AssertEquals(after(stage), before(stage), "stage "_stage_", done before, was verified and not run again")
		} Else {
			Do $$$AssertEquals(after(stage), before(stage) + 1, "stage "_stage_", "_state(stage)_" before, ran once")
		}
	}
	Kill ^Contrast.Health("ready")
	If '..Get("/health/ready", .response, .body) Quit
	Hang 3
	Do ..Attempts(.again)
	Do $$$AssertEquals(..Differences(.after, .again), "", "a later readiness request starts nothing")
}

/// Asserts that each check of <var>answer</var> waiting on stage <code>data</code>, <code>workspace</code> or
/// <code>product_loop</code> says the install's last stages are waiting and names the wait command; <var>who</var>
/// names the answer in the assertions.
Method SaysWaiting(answer As %DynamicObject, who As %String)
{
	Set waiting = 0, iter = answer.checks.%GetIterator()
	While iter.%GetNext(, .check) {
		Set stage = $Piece($Piece(..#CHECKS, check.id_":", 2), ":", 1)
		Continue:'$ListFind($ListBuild("data", "workspace", "product_loop"), stage)
		Set waiting = waiting + 1
		Do $$$AssertEquals(check.detail, "stage "_stage_" not done: "_##class(Contrast.Health).Waiting(), who_": check "_check.id_" says the stages wait: "_check.detail)
	}
	Do $$$AssertTrue(waiting > 0, who_": "_waiting_" checks wait on those stages")
}

/// Whether the stages' process of a pending marker has started, within five seconds: another process holds the
/// marker's lock, or the marker is gone.
ClassMethod Started() As %Boolean
{
	Set t0 = $ZHorolog, started = 0
	For {
		If '##class(Contrast.Setup).Pending() Set started = 1 Quit
		Lock +^Contrast.Install("pending"):0
		If '$Test Set started = 1 Quit
		Lock -^Contrast.Install("pending")
		Quit:($ZHorolog - t0)>5
		Hang 0.2
	}
	Quit started
}

/// A pending marker as an install writes it: the folder the module was loaded from, the load mode and the demo
/// setting the instance has stored (so the stages' process stores them again unchanged), and the time.
ClassMethod Marker() As %List
{
	Set module = ##class(%IPM.Storage.Module).NameOpen("contrast")
	Set load = ##class(Contrast.Setup).Setting("CONTRAST_LOAD_DATA"), demo = ##class(Contrast.Setup).Setting("CONTRAST_DEMO")
	Quit $ListBuild($Select($IsObject(module): module.Root, 1: ""), load, demo, $ZDateTime($ZTimeStamp, 3, 1))
}

/// The stages <code>data</code>, <code>workspace</code> and <code>product_loop</code> of a readiness answer, as
/// <code>stage:state</code> joined by commas.
ClassMethod Answered(answer As %DynamicObject) As %String
{
	Set out = ""
	Set iter = answer.stages.%GetIterator()
	While iter.%GetNext(, .entry) {
		Continue:'$ListFind($ListBuild("data", "workspace", "product_loop"), entry.stage)
		Set out = out_$Select(out = "": "", 1: ",")_entry.stage_":"_entry.state
	}
	Quit out
}

/// Readiness while an install's later stages are pending, on any instance whose stages are all <code>done</code>,
/// with no stage run: a marker is set while another process holds its lock, as while a load or the stages' process
/// runs, so nothing starts them. A stored <code>ok</code> answer is not served: the answer is <code>not_ready</code>
/// and names stages <code>data</code>, <code>workspace</code> and <code>product_loop</code> <code>pending</code>, and
/// each check that waits on one of them says its stage is not done, and nothing about the stages waiting to start.
/// With the marker removed the same instance's answer names those stages <code>done</code> again. The marker, the lock and the stored answer are put back as they were.
Method TestPendingAnswer()
{
	Set pending = ##class(Contrast.Setup).Pending()
	Do $$$AssertNotTrue(pending, "no install stages are pending before the test")
	Quit:pending
	Do ..Attempts(.before, .states)
	Set all = 1
	For stage = "data", "workspace", "product_loop" { Set:states(stage)'="done" all = 0 }
	If 'all {
		Do $$$LogMessage("stages data, workspace and product_loop are not all done on this instance: not judged here")
		Quit
	}
	Set saved = $Get(^Contrast.Health("ready")), now = $ZTimeStamp
	Lock +^Contrast.TestHold("release"):10
	Do $$$AssertTrue($Test, "the test holds its release lock")
	Kill ^Contrast.TestHold("holding")
	Job ##class(Contrast.Test.Health).HoldMarker()::10
	Do $$$AssertTrue($Test, "a process that holds the marker's lock is started")
	Set t0 = $ZHorolog
	For {
		Quit:$Data(^Contrast.TestHold("holding"))
		Quit:($ZHorolog - t0)>10
		Hang 0.2
	}
	Do $$$AssertTrue($Data(^Contrast.TestHold("holding")), "and holds it")
	Try {
		Set ok = ##class(Contrast.Health).Compute()
		Do ok.%Set("state", "ok", "string")
		Set ^Contrast.Health("ready") = $ListBuild(($Piece(now, ",", 1) * 86400) + $Piece(now, ",", 2), ok.%ToJSON())
		Set ^Contrast.Install("pending") = ..Marker()

		Set answer = ##class(Contrast.Health).Answer()
		Do $$$AssertEquals(answer.state, "not_ready", "a stored ok answer is not served while stages are pending")
		Do $$$AssertEquals(..Answered(answer), "data:pending,workspace:pending,product_loop:pending", "the answer names the stages still to run pending")
		Set iter = answer.checks.%GetIterator()
		While iter.%GetNext(, .check) {
			Set stage = $Piece($Piece(..#CHECKS, check.id_":", 2), ":", 1)
			If $ListFind($ListBuild("data", "workspace", "product_loop"), stage) {
				Do $$$AssertEquals(check.state, "fail", "check "_check.id_" fails while its stage "_stage_" is pending")
				Do $$$AssertEquals(check.detail, "stage "_stage_" not done", "and says its stage is not done, no more, while a process holds the marker's lock: "_check.detail)
			}
		}
		Do $$$AssertEquals(..Answered(##class(Contrast.Health).Compute()), "data:pending,workspace:pending,product_loop:pending", "a computed answer names them pending too")

		Kill ^Contrast.Install("pending")
		Set unmarked = ##class(Contrast.Health).Compute()
		Do $$$AssertEquals(..Answered(unmarked), "data:done,workspace:done,product_loop:done", "with the marker removed the answer names them done, as their rows say")
	} Catch ex {
		Do $$$AssertStatusOK(ex.AsStatus(), "the test ran without an error")
	}
	Kill ^Contrast.Install("pending")
	Lock -^Contrast.TestHold("release")
	Lock +^Contrast.Install("pending"):30
	Do $$$AssertTrue($Test, "the holding process let the marker's lock go")
	Lock -^Contrast.Install("pending")
	Kill ^Contrast.TestHold
	If saved = "" { Kill ^Contrast.Health("ready") } Else { Set ^Contrast.Health("ready") = saved }
	Hang 2
	Do ..Attempts(.after)
	Do $$$AssertEquals(..Differences(.before, .after), "", "no stage ran")
}

/// Asks for the readiness answer in a process of its own (<method>AnswerOf</method>) with no answer stored, holds each
/// of its computings at the test point, and sends a real reset of the base workspace through the gateway during each
/// of the first <var>resets</var> of them. With <var>lockWait</var> 1 the test holds the store's lock meanwhile, so
/// the request computes after waiting for it in vain; otherwise the test holds the lock only while it empties the
/// store and starts the process, so that a health check computing at that moment cannot store an answer the request
/// would serve instead of computing. Should one slip in all the same (the request answers without computing), the
/// whole is tried again, three times at most. Returns 0, with the failure asserted, when a step did not happen.
/// <var>held</var> is the number of computings, <var>moved</var> the reset's marker after the last reset,
/// <var>stored</var> the store as the request left it. The test point's nodes are removed in every path.
Method Overtake(resets As %Integer, lockWait As %Boolean, Output answer As %DynamicObject, Output held As %Integer, Output moved As %Numeric, Output stored As %List) As %Boolean
{
	For try = 1:1:3 {
		Set ok = ..OvertakeOnce(resets, lockWait, .answer, .held, .moved, .stored, .again)
		Quit:'again
		Do $$$LogMessage("try "_try_": a health check stored an answer before the request computed its own; tried again")
	}
	If again Do $$$AssertFailure("in three tries a health check always stored an answer before the request computed")
	Quit ok && 'again
}

/// One try of <method>Overtake</method>. <var>again</var> is 1 when the request answered without computing at all.
Method OvertakeOnce(resets As %Integer, lockWait As %Boolean, Output answer As %DynamicObject, Output held As %Integer, Output moved As %Numeric, Output stored As %List, Output again As %Boolean) As %Boolean
{
	Set answer = "", held = 0, moved = "", stored = "", ok = 0, child = "", again = 0, failed = 0
	Kill ^Contrast.TestHold
	Lock +^Contrast.Health("ready"):30
	If '$$$AssertTrue($Test, "the test holds the store's lock") Quit 0
	Kill ^Contrast.Health("ready")
	Try {
		Job ##class(Contrast.Test.Health).AnswerOf()::10
		If '$$$AssertTrue($Test, "a process that asks for the answer is started") Quit
		Set child = $ZChild
		If 'lockWait Lock -^Contrast.Health("ready")
		For n = 1:1:##class(Contrast.Health).#COMPUTINGS {
			// With lockWait the first computing starts after the 10 seconds a request waits for the store's lock.
			Set t0 = $ZHorolog
			For {
				Quit:(($Get(^Contrast.Test("held", "ready", child)) >= n) || $Data(^Contrast.TestHold("answer", child)))
				Quit:($ZHorolog - t0)>40
				Hang 0.05
			}
			// The request answered before this computing began, so its answer is in; before the first one, the request
			// never computed at all, and the whole is tried again.
			If $Get(^Contrast.Test("held", "ready", child)) < n {
				If '$Data(^Contrast.TestHold("answer", child)) { Set failed = 1 } ElseIf n = 1 { Set again = 1 }
				Quit
			}
			If n <= resets {
				Set generation = ##class(Contrast.Test.Release).Ws("generation"), before = $Get(^Contrast.Health("moved"))
				Kill extra
				Set extra("X-Contrast-Generation") = generation
				// The hand-off worker may hold the workspace's lock for a moment, running what an earlier reset left to
				// undo: a refusal workspace_busy stores nothing, and the reset is sent again, five times at most.
				For tries = 1:1:5 {
					Set status = ##class(Contrast.Test.Release).Http("POST", "/workspace/reset", "", ##class(Contrast.Test.Release).NewKey(), .extra, .reset, , .text)
					Quit:'((status = 409) && $IsObject(reset) && (reset.code = "workspace_busy"))
					Do $$$LogMessage("reset "_n_" refused workspace_busy, try "_tries)
					Hang 1
				}
				If '$$$AssertEquals(status, 200, "reset "_n_" of generation "_generation_" during computing "_n_": "_$Extract(text, 1, 200)) Set failed = 1 Quit
				Set moved = $Get(^Contrast.Health("moved"))
				If '$$$AssertTrue(moved > before, "reset "_n_" moved the reset's marker") Set failed = 1 Quit
			}
			Set ^Contrast.Test("go", "ready", child) = n
		}
		Quit:again
		If failed Do $$$AssertFailure("computing "_n_" was not held at the test point, or its reset failed") Quit
		Set t0 = $ZHorolog
		For {
			Quit:$Data(^Contrast.TestHold("answer", child))
			Quit:($ZHorolog - t0)>60
			Hang 0.05
		}
		If '$$$AssertTrue($Data(^Contrast.TestHold("answer", child)), "the request answered") Quit
		Set held = +$Get(^Contrast.Test("held", "ready", child)), stored = $Get(^Contrast.Health("ready"))
		Set answer = ##class(Contrast.Test.Release).Json(^Contrast.TestHold("answer", child))
		If '$$$AssertTrue($IsObject(answer), "the answer is JSON: "_$Extract(^Contrast.TestHold("answer", child), 1, 200)) Quit
		Set ok = 1
	} Catch ex {
		Do $$$AssertStatusOK(ex.AsStatus(), "the test ran without an error")
	}
	If child '= "" {
		// A request still held is let go, and its answer waited for, so no process of the test outlives it.
		Kill ^Contrast.Test("hold", "ready", child)
		Set t0 = $ZHorolog
		While '$Data(^Contrast.TestHold("answer", child)) && (($ZHorolog - t0) < 20) { Hang 0.05 }
		Kill ^Contrast.Test("held", "ready", child), ^Contrast.Test("go", "ready", child)
	}
	Lock:lockWait -^Contrast.Health("ready")
	Lock:'lockWait&&(child="") -^Contrast.Health("ready")
	Kill ^Contrast.TestHold
	Quit ok
}

/// Run as a process of its own by <method>Overtake</method>: asks for the readiness answer with its computings held
/// at the test point, and leaves the answer, or the error it met, in <code>^Contrast.TestHold("answer", $Job)</code>.
ClassMethod AnswerOf() [ Internal ]
{
	Set ^Contrast.Test("hold", "ready", $Job) = 1
	Try {
		Set answer = ##class(Contrast.Health).Answer()
		Set ^Contrast.TestHold("answer", $Job) = answer.%ToJSON()
	} Catch ex {
		Set ^Contrast.TestHold("answer", $Job) = "error: "_ex.DisplayString()
	}
	Kill ^Contrast.Test("hold", "ready", $Job)
}

/// Check <code>plan</code>'s entry of a readiness answer, or an empty object when it has none.
ClassMethod PlanCheckOf(answer As %DynamicObject) As %DynamicObject
{
	If '$IsObject(answer) || (answer.%GetTypeOf("checks") '= "array") Quit {}
	Set iter = answer.checks.%GetIterator()
	While iter.%GetNext(, .check) {
		If $IsObject(check) && (check.id = "plan") Quit
	}
	Quit $Select($IsObject($Get(check)) && (check.id = "plan"): check, 1: {})
}

/// Run as a process of its own by <method>TestPendingAnswer</method>: holds the pending marker's lock, as a load or the
/// stages' process does, until the test lets its release lock go, at most two minutes.
ClassMethod HoldMarker() [ Internal ]
{
	Lock +^Contrast.Install("pending"):10
	Quit:'$Test
	Set ^Contrast.TestHold("holding") = $Job
	Lock +^Contrast.TestHold("release"):120
	Lock -^Contrast.TestHold("release")
	Lock -^Contrast.Install("pending")
}

/// Run as a process of its own by <method>RestartPath</method>: holds the readiness store's lock, as a request does
/// while it computes, until a process takes the pending marker's lock (at most 20 seconds), then a second longer, and
/// stores an answer that says the stages wait to start, as a request that began before them stores it. Half a second
/// after it lets the store go it sets <code>^Contrast.TestHold("kept")</code> to 1 when that answer is still stored.
ClassMethod HoldStore() [ Internal ]
{
	Lock +^Contrast.Health("ready"):10
	If '$Test {
		Set ^Contrast.TestHold("kept") = "the store's lock was not taken"
		Quit
	}
	Set ^Contrast.TestHold("storing") = $Job, t0 = $ZHorolog
	For {
		Quit:$Data(^$LOCK("^Contrast.Install(""pending"")"))
		Quit:($ZHorolog - t0)>20
		Hang 0.1
	}
	Hang 1
	Set now = $ZTimeStamp, answer = {"state": "not_ready", "checks": [{"id": "data", "state": "fail"}]}
	Do answer.checks.%Get(0).%Set("detail", "stage data not done: "_##class(Contrast.Health).Waiting(), "string")
	Set stale = $ListBuild(($Piece(now, ",", 1) * 86400) + $Piece(now, ",", 2), answer.%ToJSON())
	Set ^Contrast.Health("ready") = stale
	Lock -^Contrast.Health("ready")
	Hang 0.5
	Set ^Contrast.TestHold("kept") = ($Get(^Contrast.Health("ready")) = stale)
}

/// The wait command run by a user without <code>%All</code>, with a pending marker left as a restart leaves it.
/// While no process holds the marker's lock it prints one line saying the stages need that role and who should run
/// it, returns an error at once, and leaves the marker and every stage as they were. While a process holds the lock,
/// as when the stages already run, the same user waits as anyone does: no such line, and the usual line when the
/// time runs out. A user who may not read the database that holds the marker gets the same line at once, not an
/// error; that part is judged only where the namespace's globals and routines are in different databases. The test
/// makes the users and their roles and removes them, the marker and its files afterwards.
Method TestWaitWithoutAll()
{
	If $Get(^Contrast.Config("route")) = "docker" {
		Do $$$LogMessage("the Docker route writes no pending marker and its user holds every right: not run here")
		Quit
	}
	Set pending = ##class(Contrast.Setup).Pending()
	Do $$$AssertNotTrue(pending, "no install stages are pending before the test")
	Quit:pending
	Do ..Attempts(.before)
	Set user = "ContrastTestNoAll", password = $System.Encryption.Base64Encode($System.Encryption.GenCryptRand(18))
	Set sc = ..MakeUser(user, password)
	Do $$$AssertStatusOK(sc, "a user with the namespace's databases and no %All is made")
	If $$$ISOK(sc) {
		Set ^Contrast.Install("pending") = ..Marker()
		Set out = ..WaitAs(user, password, 5)
		Do $$$LogMessage("the wait command printed: "_$Translate(out, $Char(13, 10), "  "))
		Do $$$AssertTrue(out [ "contrast cannot start the install's last stages: they need the %All role", "with the stages waiting to start it says they need %All")
		Do $$$AssertTrue(out [ "STATUS 0", "and returns an error")
		Do $$$AssertTrue(out [ "SECONDS 0", "at once")
		Do $$$AssertTrue(##class(Contrast.Setup).Pending(), "the marker is left in place")
		Do ..Attempts(.after)
		Do $$$AssertEquals(..Differences(.before, .after), "", "and no stage ran")

		Lock +^Contrast.TestHold("release"):10
		Kill ^Contrast.TestHold("holding")
		Job ##class(Contrast.Test.Health).HoldMarker()::10
		Set t0 = $ZHorolog
		For {
			Quit:$Data(^Contrast.TestHold("holding"))
			Quit:($ZHorolog - t0)>10
			Hang 0.2
		}
		Do $$$AssertTrue($Data(^Contrast.TestHold("holding")), "a second process holds the marker's lock, as the stages' process does")
		Set out = ..WaitAs(user, password, 3)
		Do $$$AssertNotTrue(out [ "they need the %All role", "while it is held the same user is not refused")
		Do $$$LogMessage("the wait command printed: "_$Translate(out, $Char(13, 10), "  "))
		Do $$$AssertTrue(out [ "contrast not ready after 3s", "and waits as anyone does")
		Lock -^Contrast.TestHold("release")
		Lock +^Contrast.Install("pending"):30
		Do $$$AssertTrue($Test, "the holding process let the marker's lock go")
		Kill ^Contrast.Install("pending")
		Lock -^Contrast.Install("pending")
		Kill ^Contrast.TestHold
		Hang 2
		Do ..Attempts(.after)
		Do $$$AssertEquals(..Differences(.before, .after), "", "no stage ran")
	}
	Kill ^Contrast.Install("pending"), ^Contrast.Health("ready")
	Do $$$AssertStatusOK(..DropUser(user), "the test's user and role are removed")

	Do ..Databases($Namespace, .globals, .routines)
	If globals = routines {
		Do $$$LogMessage("the namespace's globals and routines share one database: a user without the marker's database is not judged here")
		Quit
	}
	Set user = "ContrastTestNoData"
	Set sc = ..MakeUser(user, password, 0)
	Do $$$AssertStatusOK(sc, "a user with the routines' database only is made")
	If $$$ISOK(sc) {
		Set ^Contrast.Install("pending") = ..Marker()
		Set out = ..WaitAs(user, password, 5)
		Do $$$LogMessage("the wait command printed: "_$Translate(out, $Char(13, 10), "  "))
		Do $$$AssertTrue(out [ "contrast cannot start the install's last stages: they need the %All role", "a user who may not read the marker is told the same")
		Do $$$AssertNotTrue(out [ "ERROR", "and is shown no error")
		Do $$$AssertTrue(out [ "STATUS 0", "an error is returned")
		Do $$$AssertTrue(out [ "SECONDS 0", "at once")
		Do $$$AssertTrue(##class(Contrast.Setup).Pending(), "the marker is left in place")
	}
	Kill ^Contrast.Install("pending"), ^Contrast.Health("ready")
	Do $$$AssertStatusOK(..DropUser(user), "that user and role are removed")
}

/// The closing lines of the wait command. With the stages done and readiness failing,
/// <method>Contrast.Setup.NotReady</method> gives one <code>contrast not ready: </code> line per failing check and
/// none for a passing one, never a check's id: a check's own sentence as it is, and the readiness answer's own short
/// results (not built, timed out, stopped with an error, no words) with the check's plain name and the thing to do;
/// then the line that says to do what the line above says and run the wait again. With readiness <code>ok</code> and
/// nothing pending, the wait command's last line gives the address in the README's words.
Method TestWaitLines()
{
	Set mode = "CONTRAST_DEMO was changed after the first install; set it back, or uninstall and install again."
	Set answer = {"state": "not_ready", "checks": [
		{"id": "data", "state": "pass", "detail": "Contest data loaded."},
		{"id": "python", "state": "fail", "detail": "timed out"},
		{"id": "plan", "state": "fail", "detail": "The check stopped with an error."},
		{"id": "bi", "state": "fail", "detail": "not built"},
		{"id": "production", "state": "fail", "detail": ""},
		{"id": "handoffs", "state": "fail", "detail": "ERROR #5001: the product's own API sign-in could not be set at this start."},
		{"id": "mode", "state": "fail", "detail": (mode)}]}
	Set lines = ##class(Contrast.Setup).NotReady(answer)
	Do $$$AssertEquals($ListLength(lines), 7, "six failing checks give six lines and the closing line")
	Do $$$AssertEquals($ListGet(lines, 1), "contrast not ready: the allocation engine: took longer than 5 seconds to answer: give the instance a minute", "a check that timed out")
	Do $$$AssertEquals($ListGet(lines, 2), "contrast not ready: the base workspace's plan: stopped with an error: read its name in "_##class(Contrast.Log).WhereToLook(), "a check that stopped with an error")
	Do $$$AssertEquals($ListGet(lines, 3), "contrast not ready: the analytics dashboards: not in this build", "a check this build does not hold")
	Do $$$AssertEquals($ListGet(lines, 4), "contrast not ready: Contrast's items in Supply Chain Orchestrator's production: not ready yet: give the instance a minute", "a check with no words")
	Do $$$AssertEquals($ListGet(lines, 5), "contrast not ready: the product's own API sign-in could not be set at this start.", "a sentence that carries a status code, without it")
	Do $$$AssertEquals($ListGet(lines, 6), "contrast not ready: "_mode, "a check's own sentence, as it is")
	Do $$$AssertEquals($ListGet(lines, 7), "contrast stopped before ready: do what the line above says, then run do ##class(Contrast.Setup).Wait()", "the closing line")
	Set ids = 0
	For i = 1:1:$ListLength(lines) {
		Set line = $ListGet(lines, i)
		Set:(line["not built")||(line["timed out")||(line["readiness check")||(line["ERROR #") ids = ids + 1
		For id = "data", "python", "plan", "bi", "production", "handoffs", "mode" {
			Set:(line[("check "_id))||($Extract(line, 1, $Length(id) + 21)=("contrast not ready: "_id_":")) ids = ids + 1
		}
	}
	Do $$$AssertEquals(ids, 0, "no line names a check by its id or by the answer's short words")

	Do ..Attempts(, .states)
	Set done = 1
	For i = 1:1:$Length(..#STAGES, ",") { Set:states($Piece(..#STAGES, ",", i))'="done" done = 0 }
	If ##class(Contrast.Setup).Pending() || 'done {
		Do $$$LogMessage("this instance's stages are not all done: the ready line is not judged here")
		Quit
	}
	Set saved = $Get(^Contrast.Health("ready")), now = $ZTimeStamp
	Set ok = ##class(Contrast.Health).Compute()
	Do ok.%Set("state", "ok", "string")
	Set ^Contrast.Health("ready") = $ListBuild(($Piece(now, ",", 1) * 86400) + $Piece(now, ",", 2), ok.%ToJSON())
	Set out = ..WaitAs("", "", 5)
	If saved = "" { Kill ^Contrast.Health("ready") } Else { Set ^Contrast.Health("ready") = saved }
	Do $$$LogMessage("the wait command printed: "_$Translate(out, $Char(13, 10), "  "))
	Set last = "", n = $Length(out, $Char(10))
	For i = 1:1:n {
		Set line = $ZStrip($Piece(out, $Char(10), i), "<>W")
		Set:$Extract(line, 1, 9)="contrast " last = line
	}
	Do $$$AssertEquals(last, "contrast ready: open /contrast/index.html at this instance's Management Portal address", "the wait's last line once ready")
	Do $$$AssertTrue(out [ "STATUS 1", "and it returns OK")
}

/// The wait command runs the start's last step again when it failed when it last ran and no stages wait: with that
/// step's kept outcome set to <code>failed</code>, as a failure leaves it, a wait of five seconds leaves it
/// <code>ok</code> on an instance where the step can pass, and the load mode and demo setting in force unchanged.
/// The kept outcome is put back as it was when the wait could not set it.
Method TestWaitRunsAtStartAgain()
{
	Do ..Attempts(, .states)
	Set done = 1
	For i = 1:1:$Length(..#STAGES, ",") { Set:states($Piece(..#STAGES, ",", i))'="done" done = 0 }
	If ##class(Contrast.Setup).Pending() || 'done || ($Get(^Contrast.Config("atStart")) '= "ok") {
		Do $$$LogMessage("this instance's stages are not all done, or its last start did not pass: not judged here")
		Quit
	}
	Merge kept = ^Contrast.Config("atStart")
	Set load = ##class(Contrast.Setup).Setting("CONTRAST_LOAD_DATA"), demo = ##class(Contrast.Setup).Setting("CONTRAST_DEMO")
	Set ^Contrast.Config("atStart") = "failed", ^Contrast.Config("atStart", "detail") = "the product's own API sign-in could not be set at this start"
	Set out = ..WaitAs("", "", 5)
	Do $$$LogMessage("the wait command printed: "_$Translate(out, $Char(13, 10), "  "))
	Do $$$AssertEquals($Get(^Contrast.Config("atStart")), "ok", "the wait ran the start's last step again, and it passed")
	Do $$$AssertEquals(##class(Contrast.Setup).Setting("CONTRAST_LOAD_DATA"), load, "the load mode in force is unchanged")
	Do $$$AssertEquals(##class(Contrast.Setup).Setting("CONTRAST_DEMO"), demo, "and the demo setting")
	If $Get(^Contrast.Config("atStart")) '= "ok" {
		Kill ^Contrast.Config("atStart")
		Merge ^Contrast.Config("atStart") = kept
	}
	Kill ^Contrast.Health("ready")
}

/// Runs <method>Contrast.Setup.Wait</method> for <var>seconds</var> in a process of its own signed in as
/// <var>user</var> (as this process's user when it is ""), and returns what it printed followed by lines
/// <code>STATUS</code> and <code>SECONDS</code>, once that process has ended.
Method WaitAs(user As %String, password As %String, seconds As %Integer) As %String
{
	Set file = ##class(%File).TempFilename("txt")
	Job ##class(Contrast.Test.Health).WaitAsJob(user, password, seconds, file)::10
	Set started = $Test, child = $ZChild
	Do $$$AssertTrue(started, "a process for the wait is started")
	Set t0 = $ZHorolog
	For {
		Quit:'started
		Quit:'$Data(^$JOB(child))
		Quit:($ZHorolog - t0)>(seconds + 30)
		Hang 0.2
	}
	Set out = "", stream = ##class(%Stream.FileCharacter).%New()
	If $$$ISOK(stream.LinkToFile(file)) {
		While 'stream.AtEnd { Set out = out_stream.Read(32000) }
	}
	Kill stream
	Do ##class(%File).Delete(file)
	Quit out
}

/// Run as a process of its own by <method>WaitAs</method>: signs in as <var>user</var> unless it is "", runs the wait
/// command with its output in <var>file</var>, and adds its status and how long it took.
ClassMethod WaitAsJob(user As %String, password As %String, seconds As %Integer, file As %String) [ Internal ]
{
	Open file:"WNS":5
	Quit:'$Test
	Set ok = (user = "") || $System.Security.Login(user, password)
	Use file
	If 'ok {
		Write "LOGIN failed", !
	} Else {
		Try {
			Set t0 = $ZHorolog
			Set sc = ##class(Contrast.Setup).Wait(seconds)
			Write "STATUS ", $$$ISOK(sc), " ", $System.Status.GetErrorText(sc), !
			Write "SECONDS ", ($ZHorolog - t0) \ 1, !
		} Catch ex {
			Write "ERROR ", ex.DisplayString(), !
		}
	}
	Close file
}

/// Makes <var>user</var> with the SQL rights of the readiness address (Contrast's service role) and one role of its
/// own, its name followed by <code>Role</code>: the use of the login service and of development, and read
/// and write on each database this namespace's globals and routines live in, and nothing more. With <var>data</var>
/// 0 the role has the routines' database only, and the user no service role.
ClassMethod MakeUser(user As %String, password As %String, data As %Boolean = 1) As %Status
{
	Set ns = $Namespace, resources = "%Service_Login:U,%Development:U"
	New $Namespace
	Set $Namespace = "%SYS"
	Try {
		Set dests = $ListBuild(##class(%SYS.Namespace).GetRoutineDest(ns))
		Set:data dests = dests_$ListBuild(##class(%SYS.Namespace).GetGlobalDest(ns))
		Set p = 0
		While $ListNext(dests, p, dest) {
			Set db = ##class(SYS.Database).%OpenId($Piece(dest, "^", $Length(dest, "^")))
			Continue:'$IsObject(db)
			Continue:(","_resources_",")[(","_db.ResourceName_":RW,")
			Set resources = resources_","_db.ResourceName_":RW"
		}
		Do ..DropUser(user)
		Set sc = ##class(Security.Roles).Create(user_"Role", "a test's role without %All", resources)
		Set roles = user_"Role"_$Select(data && ##class(Security.Roles).Exists("Contrast_ServiceRole"): ",Contrast_ServiceRole", 1: "")
		If $$$ISOK(sc) Set sc = ##class(Security.Users).Create(user, roles, password, "test user", ns, "", "", 0, 1, "made by a test, removed after it")
	} Catch ex {
		Set sc = ex.AsStatus()
	}
	Quit sc
}

/// The resources of the databases namespace <var>ns</var>'s globals and routines live in.
ClassMethod Databases(ns As %String, Output globals As %String, Output routines As %String)
{
	New $Namespace
	Set $Namespace = "%SYS", (globals, routines) = ""
	Set dest = ##class(%SYS.Namespace).GetGlobalDest(ns), db = ##class(SYS.Database).%OpenId($Piece(dest, "^", $Length(dest, "^")))
	Set:$IsObject(db) globals = db.ResourceName
	Set dest = ##class(%SYS.Namespace).GetRoutineDest(ns), db = ##class(SYS.Database).%OpenId($Piece(dest, "^", $Length(dest, "^")))
	Set:$IsObject(db) routines = db.ResourceName
}

/// Removes <var>user</var> and its role when they exist.
ClassMethod DropUser(user As %String) As %Status
{
	New $Namespace
	Set $Namespace = "%SYS", sc = $$$OK
	If ##class(Security.Users).Exists(user) Set sc = ##class(Security.Users).Delete(user)
	If ##class(Security.Roles).Exists(user_"Role") Set sc = $$$ADDSC(sc, ##class(Security.Roles).Delete(user_"Role"))
	Quit sc
}

/// The attempt of each stage's row in <var>attempts(stage)</var> and its state in <var>states(stage)</var>; 0 and
/// <code>pending</code> for a stage with no row.
ClassMethod Attempts(Output attempts, Output states)
{
	Kill attempts, states
	For i = 1:1:$Length(..#STAGES, ",") {
		Set stage = $Piece(..#STAGES, ",", i), attempts(stage) = 0, states(stage) = "pending"
	}
	Set rs = ##class(%SQL.Statement).%ExecDirect(, "SELECT stage, state, attempt FROM Contrast_Data.InstallStage")
	While rs.%Next() {
		Set attempts(rs.%Get("stage")) = +rs.%Get("attempt"), states(rs.%Get("stage")) = rs.%Get("state")
	}
}

/// The stages whose attempt differs between <var>a</var> and <var>b</var>, as <code>stage a&gt;b</code>, or "".
ClassMethod Differences(ByRef a, ByRef b) As %String
{
	Set out = ""
	For i = 1:1:$Length(..#STAGES, ",") {
		Set stage = $Piece(..#STAGES, ",", i)
		If $Get(a(stage)) '= $Get(b(stage)) Set out = out_$Select(out = "": "", 1: ", ")_stage_" "_$Get(a(stage))_">"_$Get(b(stage))
	}
	Quit out
}

/// The settings check <code>mode</code> judges, each at its default, in <var>values</var>.
ClassMethod ModeDefaults(Output values)
{
	Kill values
	For pair = "CONTRAST_DEMO=0", "CONTRAST_LOAD_DATA=1", "CONTRAST_SCENARIOS=friday", "CONTRAST_PRIORITY_RULE=committed_placed_id", "CONTRAST_OVERDUE_BASIS=past_committed", "CONTRAST_SHELF_LIFE_LAST_DAY=too_soon", "CONTRAST_AI_MODE=live", "CONTRAST_AI_PROVIDER=", "CONTRAST_WEATHER_SOURCE=fixture", "CONTRAST_LOG_LEVEL=info", "CONTRAST_TEST_MODE=0", "CONTRAST_ISSUE_ROUTE=kpi", "CONTRAST_HUMIDITY_ROUTE=kpi", "CONTRAST_VISITOR_ISSUES=product", "CONTRAST_RESERVATION_MIRROR=1", "CONTRAST_PACKING_ROUTE=workflow" {
		Set values($Piece(pair, "=")) = $Piece(pair, "=", 2)
	}
}

/// Judges the settings <var>base</var> with <var>name</var> set to <var>value</var>, and the facts <var>facts</var>.
ClassMethod Mode(ByRef base, name As %String, value As %String, ByRef facts, Output ok As %Boolean, Output detail As %String, Output mode As %DynamicObject)
{
	Merge values = base
	Set values(name) = value
	Set ok = ##class(Contrast.Health).ModeJudge(.values, .facts, .detail, .mode)
}

/// Sets <var>name</var> in this process's environment to <var>value</var>, or removes it when <var>value</var> is
/// empty.
ClassMethod SetEnvironment(name As %String, value As %String) [ Language = python ]
{
	import os
	if value == "":
		os.environ.pop(name, None)
	else:
		os.environ[name] = value
}

/// Sets <var>name</var> in this process's environment to <var>value</var>, an empty one included.
ClassMethod PutEnvironment(name As %String, value As %String) [ Language = python ]
{
	import os
	os.environ[name] = value
}

/// Whether <var>name</var> is in this process's environment, empty or not.
ClassMethod HasEnvironment(name As %String) As %Boolean [ Language = python ]
{
	import os
	return 1 if name in os.environ else 0
}

/// The names of the settings table of <class>Contrast.Setup</class>, read from its compiled source, in order.
ClassMethod TableNames() As %List
{
	Set names = "", source = ##class(%Dictionary.CompiledMethod).%OpenId("Contrast.Setup||Table", 0)
	If '$IsObject(source) Quit ""
	Do source.Implementation.Rewind()
	While 'source.Implementation.AtEnd {
		Set line = source.Implementation.ReadLine(), at = $Find(line, "$ListBuild(""CONTRAST_")
		If at Set names = names_$ListBuild("CONTRAST_"_$Piece($Extract(line, at, *), """"))
	}
	Quit names
}

/// <code>GET /import/report</code> before the base workspace exists: <code>503 not_ready</code> in the error shape,
/// <code>details.failedChecks</code> <code>["data"]</code> while stage <code>data</code> is not done and
/// <code>["plan"]</code> once it is, with <code>Retry-After: 5</code>.
Method TestImportReport()
{
	Set exists = ..BaseExists(.sqlcode)
	If exists = "" {
		Do $$$AssertFailure("the workspace table could not be read: SQLCODE "_sqlcode)
		Quit
	}
	If exists {
		Do $$$AssertSkipped("the base workspace has a row on this instance; this test needs one where it has none")
		Quit
	}
	If '..Get("/import/report", .response, .body) Quit
	Do ..RecordedStages(.recorded)
	Set failing = $Select(recorded("data") = "done": "plan", 1: "data")
	Do $$$AssertEquals(response.StatusCode, 503, "status 503")
	Do $$$AssertEquals(..Keys(body), "code,message,correlationId,details", "the error shape")
	Do $$$AssertEquals(body.code, "not_ready", "code not_ready")
	Do $$$AssertEquals(body.correlationId, response.GetHeader("X-CORRELATION-ID"), "correlationId is the header's")
	Set failed = $Select($IsObject(body.details) && $IsObject(body.details.failedChecks): body.details.failedChecks.%ToJSON(), 1: "")
	Do $$$AssertEquals(failed, "["""_failing_"""]", "failedChecks names "_failing_" while stage data is "_recorded("data"))
	Do $$$AssertEquals(response.GetHeader("RETRY-AFTER"), 5, "Retry-After: 5")
	Do ..AssertHeaders(response)
}

/// <code>GET /import/report</code> once the base workspace exists: <code>200</code> with exactly
/// <code>context</code> and <code>report</code>, the report being stage <code>data</code>'s record; cached as
/// workspace data, <code>private, no-cache</code> with the entity tag <code>"&lt;planId&gt;.&lt;revision&gt;"</code>;
/// a request that sends that tag in <code>If-None-Match</code> gets <code>304</code> and no body, one that sends
/// another tag gets the whole answer again. Changes nothing.
Method TestImportReportCached()
{
	Set exists = ..BaseExists(.sqlcode)
	If exists = "" {
		Do $$$AssertFailure("the workspace table could not be read: SQLCODE "_sqlcode)
		Quit
	}
	If 'exists {
		Do $$$AssertSkipped("the base workspace has no row on this instance; this test needs one where it has")
		Quit
	}
	If '..Get("/import/report", .response, .body) Quit
	Do $$$AssertEquals(response.StatusCode, 200, "status 200")
	Do $$$AssertEquals(..Keys(body), "context,report", "the body holds context and report only")
	Set context = ##class(Contrast.Workspace).Context("base")
	Do $$$AssertEquals(body.context.%ToJSON(), context.%ToJSON(), "context is the base workspace's")
	Set sc = ##class(Contrast.Stage.Data).Report(.stored)
	Do $$$AssertStatusOK(sc, "stage data's report is read")
	Do $$$AssertEquals(body.report.%ToJSON(), $Select($IsObject(stored): stored.%ToJSON(), 1: ""), "report is stage data's record exactly")
	Set tag = """"_context.planId_"."_context.revision_""""
	Do $$$AssertEquals($ZConvert($Translate(response.ContentType, " "), "L"), "application/json;charset=utf-8", "Content-Type")
	Do $$$AssertEquals(response.GetHeader("CACHE-CONTROL"), "private, no-cache", "Cache-Control: private, no-cache")
	Do $$$AssertEquals(response.GetHeader("ETag"), tag, "ETag is the workspace's plan and revision, quoted")
	Do $$$AssertTrue(response.GetHeader("X-CORRELATION-ID") '= "", "X-Correlation-Id is set")

	For sent = tag, "W/"_tag, """other"", "_tag, "*" {
		Set request = ##class(%Net.HttpRequest).%New(), request.Timeout = 30
		Do request.SetHeader("If-None-Match", sent)
		Do $$$AssertStatusOK(request.Get(..Base()_"/import/report"), "GET /import/report with If-None-Match "_sent)
		Set again = request.HttpResponse, text = ""
		If $IsObject(again.Data) { Do again.Data.Rewind() Set text = again.Data.Read(100) } Else { Set text = again.Data }
		Do $$$AssertEquals(again.StatusCode, 304, "If-None-Match "_sent_" answers 304")
		Do $$$AssertEquals(text, "", "the 304 for "_sent_" has no body")
		Do $$$AssertEquals(again.GetHeader("ETag"), tag, "the 304 for "_sent_" carries the tag")
	}
	Set request = ##class(%Net.HttpRequest).%New(), request.Timeout = 30
	Do request.SetHeader("If-None-Match", """pl-0-0.0""")
	Do $$$AssertStatusOK(request.Get(..Base()_"/import/report"), "GET /import/report with another tag")
	Do $$$AssertEquals(request.HttpResponse.StatusCode, 200, "another tag answers 200")
}

/// When an open order changes in the product's table after the plan was calculated, the instance stays ready and
/// says so: check <code>plan</code> passes, its figures carry <code>openOrders</code>, the table now, and
/// <code>planOpenOrders</code>, the plan's own count, and the two differ by the one order; the detail says the open
/// orders have changed and that <code>POST /plan/refresh</code> plans them again; <code>GET /board</code> answers 200
/// with the plan it had. <code>POST /plan/refresh</code> then publishes a new plan and the two figures are equal again.
/// The order is one the SQL count holds open, closed by SQL on the product's own table and put back on every path,
/// after which the plan is calculated once more so the instance ends as current as it began. It changes the base
/// workspace's plan, so it needs an instance of its own.
Method TestPlanDrift()
{
	Set order = "", status = "", changed = 0
	Try {
		Set before = ..PlanCheck()
		If '$$$AssertTrue($IsObject(before) && (before.state = "pass"), "check plan passes before the change: "_$Select($IsObject(before): before.detail, 1: "no answer")) Quit
		Set planId = ##class(Contrast.Workspace).Context("base").planId, open = before.figures.openOrders
		Do $$$AssertEquals(before.figures.planOpenOrders, open, "before the change the plan counts the open orders the table holds")
		Do $$$AssertEquals(before.detail, "Base plan "_planId_" is current.", "before the change the detail is the plain pass")

		// One order the count holds open: status Open and a line not yet shipped in full.
		Set sql = "SELECT TOP 1 o.uid, o.orderStatus FROM SC_Data.SalesOrder o JOIN SC_Data.SalesOrderLine l ON l.salesOrderId = o.uid"
		Set sql = sql_" LEFT JOIN (SELECT salesOrderLineId, SUM(quantityShipped) AS shipped FROM SC_Data.SalesShipmentLine GROUP BY salesOrderLineId) s ON s.salesOrderLineId = l.uid"
		Set sql = sql_" WHERE %EXACT(o.orderStatus) = 'Open' AND l.quantity > COALESCE(s.shipped, 0) ORDER BY o.uid"
		Set rs = ##class(%SQL.Statement).%ExecDirect(, sql)
		If '$$$AssertTrue(rs.%Next(), "an open order is found to change") Quit
		Set order = rs.%Get("uid"), status = rs.%Get("orderStatus")
		Set rs = ##class(%SQL.Statement).%ExecDirect(, "UPDATE SC_Data.SalesOrder SET orderStatus = 'Closed' WHERE uid = ?", order)
		If '$$$AssertEquals(rs.%SQLCODE, 0, "the order is closed in the product's table") Quit
		Set changed = 1

		Set drift = ..PlanCheck()
		If '$$$AssertTrue($IsObject(drift), "the readiness route answers after the change") Quit
		Do $$$AssertEquals(drift.state, "pass", "check plan still passes once the open orders have changed: "_drift.detail)
		Do $$$AssertEquals(drift.figures.%GetTypeOf("openOrders")_" "_drift.figures.openOrders, "number "_(open - 1), "openOrders is the table now, one fewer")
		Do $$$AssertEquals(drift.figures.%GetTypeOf("planOpenOrders")_" "_drift.figures.planOpenOrders, "number "_open, "planOpenOrders is the plan's own count, unchanged")
		Do $$$AssertEquals(drift.detail, "Base plan "_planId_" stands, but the open orders have changed since it was calculated ("_(open - 1)_" now, "_open_" in the plan): POST /plan/refresh, or ""Calculate the plan again"" on the page, plans them again.", "the detail says what changed and the one thing to do")
		If '..Get("/health/ready", .response, .body) Quit
		Do $$$AssertEquals(response.StatusCode_" "_body.state, "200 ok", "the readiness route answers 200 ok on drift")

		If '..Get("/board", .response, .board) Quit
		Do $$$AssertEquals(response.StatusCode, 200, "GET /board answers 200 on drift")
		Do $$$AssertEquals($Select($IsObject(board.context): board.context.planId, 1: ""), planId, "the board answers with the plan it had")
		Do $$$AssertEquals($Select($IsObject(board.summary): board.summary.openOrders, 1: ""), open, "the board's open orders are the plan's")

		Set sc = ##class(Contrast.Test.Workspace).Call("POST", "/plan/refresh", "", {"X-Contrast-Request": "1"}, , .code, , .text)
		Do $$$AssertStatusOK(sc, "POST /plan/refresh is sent")
		Do $$$AssertEquals(code, 200, "POST /plan/refresh answers 200: "_$Extract(text, 1, 300))
		Set answer = $Select(text '= "": {}.%FromJSON(text), 1: {})
		Do $$$AssertEquals(answer.published_" "_answer.previousPlanId, "1 "_planId, "the refresh publishes a new plan in place of the one that had drifted")
		Set after = ..PlanCheck()
		If '$$$AssertTrue($IsObject(after), "the readiness route answers after the refresh") Quit
		Set newPlan = ##class(Contrast.Workspace).Context("base").planId
		Do $$$AssertNotEquals(newPlan, planId, "the base workspace's plan is the new one")
		Do $$$AssertEquals(after.state_" "_after.figures.openOrders_" "_after.figures.planOpenOrders, "pass "_(open - 1)_" "_(open - 1), "after the refresh the two figures are equal")
		Do $$$AssertEquals(after.detail, "Base plan "_newPlan_" is current.", "after the refresh the detail is the plain pass")
	} Catch ex {
		Do $$$AssertStatusOK(ex.AsStatus(), "no error")
	}
	If order '= "" {
		Set rs = ##class(%SQL.Statement).%ExecDirect(, "UPDATE SC_Data.SalesOrder SET orderStatus = ? WHERE uid = ?", status, order)
		Do $$$AssertEquals(rs.%SQLCODE, 0, "the order's status is put back")
	}
	If changed {
		// The plan was made without the order: calculated again so the instance ends with the counts equal.
		Set sc = ##class(Contrast.Test.Workspace).Call("POST", "/plan/refresh", "", {"X-Contrast-Request": "1"}, , .code)
		Do $$$AssertEquals($Select($$$ISOK(sc): code, 1: ""), 200, "the plan is calculated again once the order is put back")
		Set last = ..PlanCheck()
		Do $$$AssertTrue($IsObject(last) && (last.figures.openOrders = last.figures.planOpenOrders), "the instance ends with the two figures equal")
	}
}

/// What the readiness answer says of the host, in each mode. In demo mode no check's figures hold the engine's file,
/// the embedded Python's version, the licence units in use or the database's size, and every other figure is kept;
/// outside it the answer carries each of them that its check could read. Both answers are computed here, one after
/// the other, with the mode given, so the instance's own setting is never changed; on a demo-mode start the mode
/// check's sentence names no licence units. Nothing is written.
Method TestDemoAnswer()
{
	Set hidden = $ListFromString($Parameter("Contrast.Health", "HOSTFIGURES"))
	Do $$$AssertEquals($ListToString(hidden), "engineFile,pythonVersion,licenceUnits,databaseMb", "the four figures that describe the host")

	// The rule alone, on a made-up entry: the four go, the rest stay in order, and the state and detail are untouched.
	Set check = {"id": "python", "state": "pass", "detail": "Engine 1.0.0 self-test passed.", "figures": {"engineVersion": "1.0.0", "pythonVersion": "3.12.3", "engineFile": "/x/contrast_engine/__init__.py", "selfTestMs": 40}}
	Do ##class(Contrast.Health).ForDemo(check)
	Do $$$AssertEquals(check.%ToJSON(), "{""id"":""python"",""state"":""pass"",""detail"":""Engine 1.0.0 self-test passed."",""figures"":{""engineVersion"":""1.0.0"",""selfTestMs"":40}}", "the python check without the file and the Python version")
	Set check = {"id": "mode", "state": "pass", "detail": "Demo mode, rules.", "figures": {"licenceUnits": 2, "databaseMb": 102}, "mode": {"demo": true}}
	Do ##class(Contrast.Health).ForDemo(check)
	Do $$$AssertEquals(check.%ToJSON(), "{""id"":""mode"",""state"":""pass"",""detail"":""Demo mode, rules."",""figures"":{},""mode"":{""demo"":true}}", "the mode check with an empty figures object and its mode object kept")
	Set check = {"id": "data", "state": "fail", "detail": "not built", "figures": {}}
	Do ##class(Contrast.Health).ForDemo(check)
	Do $$$AssertEquals(check.figures.%ToJSON(), "{}", "an entry with no figures stays as it was")

	// Both answers of this instance.
	Do ..HandoffsAtRest(60)
	Set local = ##class(Contrast.Health).Compute(0), demo = ##class(Contrast.Health).Compute(1)
	Do $$$AssertEquals(..Keys(demo), ..Keys(local), "the demo answer has the local answer's fields")
	Set iter = demo.checks.%GetIterator()
	While iter.%GetNext(.i, .entry) {
		Set other = local.checks.%Get(i)
		Do $$$AssertEquals(entry.id, other.id, "check "_(i + 1)_" is the same in both")
		For j = 1:1:$ListLength(hidden) {
			Set name = $List(hidden, j)
			Do $$$AssertNotTrue(entry.figures.%IsDefined(name), "demo mode: check "_entry.id_" has no "_name)
		}
		// Every figure the local answer has besides the four is in the demo answer too.
		Set kept = other.figures.%GetIterator()
		While kept.%GetNext(.name) {
			Continue:$ListFind(hidden, name)
			Do $$$AssertTrue(entry.figures.%IsDefined(name), "demo mode: check "_entry.id_" keeps "_name)
		}
	}
	// Outside demo mode, the figures each check could read are there.
	Set python = ..Entry(local, "python"), mode = ..Entry(local, "mode")
	If $IsObject(python) && python.figures.%IsDefined("engineVersion") {
		Do $$$AssertTrue(python.figures.%IsDefined("pythonVersion") && python.figures.%IsDefined("engineFile"), "local mode: the python check names the embedded Python and the engine's file")
	}
	If $IsObject(mode) && (mode.state = "pass") {
		Do $$$AssertTrue(mode.figures.%IsDefined("databaseMb"), "local mode: the mode check gives the database's size")
	}
	// The mode check's sentence follows the instance's own setting (its rules are tested in TestModeRules).
	Set mode = ..Entry(demo, "mode")
	If $IsObject(mode) && ##class(Contrast.Health).Demo() Do $$$AssertNotTrue(mode.detail [ "licence", "demo mode: no licence units in the mode check's sentence: "_mode.detail)
}

/// The entry of check <var>id</var> in the readiness answer <var>answer</var>, or "" when it has none.
ClassMethod Entry(answer As %DynamicObject, id As %String) As %DynamicObject
{
	Set iter = answer.checks.%GetIterator(), found = ""
	While iter.%GetNext(, .entry) {
		If entry.id = id Set found = entry
	}
	Quit found
}

/// Check <code>plan</code>'s entry of a fresh answer of the readiness route (the stored answer is dropped first), or
/// "" when the route gives none.
Method PlanCheck() As %DynamicObject
{
	Kill ^Contrast.Health("ready")
	If '..Get("/health/ready", , .body) Quit ""
	If '$IsObject(body.checks) Quit ""
	Set iter = body.checks.%GetIterator()
	While iter.%GetNext(, .check) {
		If $IsObject(check) && (check.id = "plan") Quit
		Set check = ""
	}
	Quit $Get(check)
}

/// Calls <code>GET</code> on <var>path</var> under <method>Base</method>. Returns 1 with the response and its body
/// parsed as JSON, or 0 after a failed assertion.
Method Get(path As %String, Output response As %Net.HttpResponse, Output body As %DynamicObject) As %Boolean
{
	Set response = "", body = ""
	Set request = ##class(%Net.HttpRequest).%New()
	Set request.Timeout = 30
	Set sc = request.Get(..Base()_path)
	Do $$$AssertStatusOK(sc, "GET "_path_" through the gateway")
	If $$$ISERR(sc) Quit 0
	Set response = request.HttpResponse, text = ""
	If $IsObject(response.Data) { Do response.Data.Rewind() Set text = response.Data.Read(1000000) } Else { Set text = response.Data }
	Try {
		Set body = {}.%FromJSON(text)
	} Catch {
		Set body = ""
	}
	Do $$$AssertTrue($IsObject(body), "GET "_path_" answers JSON: "_$Extract(text, 1, 200))
	Quit $IsObject(body)
}

/// The headers every answer of these routes carries.
Method AssertHeaders(response As %Net.HttpResponse)
{
	Do $$$AssertEquals($ZConvert($Translate(response.ContentType, " "), "L"), "application/json;charset=utf-8", "Content-Type")
	Do $$$AssertEquals(response.GetHeader("CACHE-CONTROL"), "no-store", "Cache-Control: no-store")
	Do $$$AssertEquals(response.GetHeader("X-CONTENT-TYPE-OPTIONS"), "nosniff", "X-Content-Type-Options: nosniff")
	Do $$$AssertTrue(response.GetHeader("X-CORRELATION-ID") '= "", "X-Correlation-Id is set")
}

/// The figures <var>json</var> with the values that differ from one call to the next replaced, when they are
/// numbers, by the word <code>measured</code>: the self-test's <code>selfTestMs</code>, and check
/// <code>mode</code>'s <code>licenceUnits</code> and <code>databaseMb</code>, which follow the connections open and the
/// database's growth.
ClassMethod Untimed(json As %String) As %String
{
	Try {
		Set figures = {}.%FromJSON(json)
		For name = "selfTestMs", "licenceUnits", "databaseMb" {
			If figures.%GetTypeOf(name) = "number" Do figures.%Set(name, "measured")
		}
		Set json = figures.%ToJSON()
	} Catch {
	}
	Quit json
}

/// Waits at most <var>seconds</var> until check <code>handoffs</code> counts no hand-off queued or running, so its
/// figures stand still for a test that reads them twice. 1 when they are at rest; 0 when the wait ran out, and the test
/// goes on as it would have.
ClassMethod HandoffsAtRest(seconds As %Integer) As %Boolean
{
	For i = 1:1:seconds {
		Set detail = "", figures = ""
		Try { Do ##class(Contrast.Health).ReadyHandoffs(.detail, .figures) } Catch { Set figures = "" }
		If $IsObject(figures) && (figures.queued = 0) && (figures.running = 0) Return 1
		Hang 1
	}
	Quit 0
}

/// The keys of <var>object</var>, in order, joined by commas.
ClassMethod Keys(object As %DynamicObject) As %String
{
	If '$IsObject(object) Quit ""
	Set keys = "", it = object.%GetIterator()
	While it.%GetNext(.key) { Set keys = keys_$ListBuild(key) }
	Quit $ListToString(keys)
}

/// Fills <var>recorded(stage)</var> with each stage's recorded state, <code>pending</code> where there is no record.
ClassMethod RecordedStages(Output recorded)
{
	Kill recorded
	For i = 1:1:$Length(..#STAGES, ",") { Set recorded($Piece(..#STAGES, ",", i)) = "pending" }
	Set rs = ##class(%SQL.Statement).%ExecDirect(, "SELECT stage, state FROM Contrast_Data.InstallStage")
	While rs.%Next() { Set recorded(rs.%Get("stage")) = rs.%Get("state") }
}

/// Whether the base workspace has a row: 1 or 0. An instance without the workspace table (SQLCODE -30) has none.
/// Any other failure to read the table returns "", with its code in <var>sqlcode</var>.
ClassMethod BaseExists(Output sqlcode As %Integer) As %String
{
	Set rs = ##class(%SQL.Statement).%ExecDirect(, "SELECT COUNT(*) AS n FROM Contrast_Data.Workspace WHERE id = 'base'")
	Set sqlcode = rs.%SQLCODE
	If sqlcode = -30 Quit 0
	If sqlcode < 0 Quit ""
	Quit rs.%Next() && (rs.%Get("n") > 0)
}

/// Writes one hand-off row of the test's workspace <var>ws</var> by SQL, in <var>state</var>, created
/// <var>age</var> seconds ago.
ClassMethod Handoff(ws As %String, id As %String, kind As %String, state As %String, age As %Integer)
{
	Set at = ..Ago(age)
	Set rs = ##class(%SQL.Statement).%ExecDirect(, "INSERT INTO Contrast_Data.Handoff (workspaceId, generation, id, kind, state, targetGeneration, objectType, objectId, payload, attempts, nextAttemptAt, createdAt, correlationId) VALUES (?, 1, ?, ?, ?, 1, 'handoff', ?, '{}', 0, ?, ?, 'c-ready-test-0000000000000001')", ws, id, kind, state, id, at, at)
	If rs.%SQLCODE < 0 $$$ThrowStatus($$$ERROR($$$GeneralError, "the test's hand-off row "_id_" was not written: SQLCODE "_rs.%SQLCODE_" "_rs.%Message))
}

/// Sets the creation time of one of the test's rows to <var>age</var> seconds ago.
ClassMethod Created(ws As %String, id As %String, age As %Integer)
{
	Do ##class(%SQL.Statement).%ExecDirect(, "UPDATE Contrast_Data.Handoff SET createdAt = ? WHERE workspaceId = ? AND id = ?", ..Ago(age), ws, id)
}

/// The UTC time stamp <var>age</var> seconds ago, as hand-off rows store it.
ClassMethod Ago(age As %Integer) As %TimeStamp
{
	Set now = $ZTimeStamp, total = (+now * 86400) + ($Piece(now, ",", 2) \ 1) - age
	Quit $ZDateTime((total \ 86400)_","_(total # 86400), 3, 1, 0)
}

/// Removes the test's workspace and its hand-off rows.
ClassMethod CleanHandoffs(ws As %String)
{
	Do ##class(Contrast.Test.API).Delete("Handoff", ws)
	Do ##class(Contrast.Test.API).RemoveWorkspace(ws)
}

/// The rows of one kind that are queued or running, in any workspace.
ClassMethod Rows(kind As %String) As %Integer
{
	Set rs = ##class(%SQL.Statement).%ExecDirect(, "SELECT COUNT(*) AS n FROM Contrast_Data.Handoff WHERE kind = ? AND state IN ('queued', 'running')", kind)
	Quit $Select(rs.%Next(): +rs.%Get("n"), 1: -1)
}

/// Whether check <code>handoffs</code>'s <var>detail</var> names <var>kind</var> among the kinds with no handler.
ClassMethod Named(detail As %String, kind As %String) As %Boolean
{
	Set list = $Piece(detail, "; no handler is installed yet for ", 2)
	If list = "" Quit 0
	Quit ''$ListFind($ListFromString($Translate($Extract(list, 1, *-1), " ")), kind)
}

/// A detail is one plain sentence: it ends with a full stop, holds no other, and names no class.
Method AssertPlain(detail As %String)
{
	Do $$$AssertEquals($Extract(detail, *), ".", "the detail ends with a full stop: "_detail)
	Do $$$AssertNotTrue($Extract(detail, 1, *-1) [ ". ", "the detail is one sentence: "_detail)
	Do $$$AssertNotTrue(detail [ "Contrast.", "the detail names no class: "_detail)
}

/// Whether <var>detail</var> is a waiting check's: <code>stage &lt;name&gt; not done</code>, alone or followed by
/// ": " and how to recover.
ClassMethod Waits(detail As %String, stage As %String) As %Boolean
{
	Set waiting = "stage "_stage_" not done"
	Quit (detail = waiting) || ($Extract(detail, 1, $Length(waiting) + 2) = (waiting_": "))
}

}
