/// <p><b>In short.</b> Proves the humidity alert and its two hand-offs against the product itself: the decision issue a
/// damp spell raises, the product's issue, and the location's humidity flag with its cube and KPI.
/// <code>scripts/checks/run.sh</code> runs each test method on the fixture its row of the id table names. It never
/// leaves a pass to the installed worker or weather service (their items are held for the whole class), and it leaves
/// the spell raised as the first start left it.</p>
/// Tests of the humidity alert and its two hand-offs: the decision issue a damp spell raises in the base workspace, the
/// issue raised in the product through the issue API, and the warehouse location's humidity flag with the cube and the
/// damp spell KPI behind it, against the product itself.
/// <p>Needs an instance after its first start with test mode on (<code>CONTRAST_TEST_MODE=1</code>), on either route.
/// The hand-off worker's and the weather service's production items are held for the whole class, so each pass is the
/// test's own. A method that needs the other route sets it through <code>^Contrast.Config("setting")</code> and puts
/// it back. Each method starts from the spell with no humidity issue in the base generation (<method>Fresh</method>)
/// and raises it again with one pass; afterwards the class leaves the spell raised by the instance's own route, as the
/// first start left it.</p>
Class Contrast.Test.HumidityHandoffs Extends %UnitTest.TestCase
{

/// The settings the methods change and put back.
Parameter SETTINGS = "CONTRAST_HUMIDITY_ROUTE,CONTRAST_ISSUE_ROUTE";

/// The correlation ids of the requests the tests send start with this.
Parameter CIDPREFIX = "c-humidity-test-";

/// The production items held while the class runs.
Parameter ITEMS = "Contrast.BS.HandoffWorker,Contrast.BS.WeatherService";

/// The items this class disabled, so they are enabled again afterwards.
Property Held As %String;

Method OnBeforeAllTests() As %Status
{
	If ##class(Contrast.Setup).Setting("CONTRAST_TEST_MODE") '= "1" Quit $$$ERROR($$$GeneralError, "these tests need CONTRAST_TEST_MODE=1")
	Kill ^Contrast.Test.HumiditySaved
	For i = 1:1:$Length(..#SETTINGS, ",") {
		Set name = $Piece(..#SETTINGS, ",", i)
		If $Data(^Contrast.Config("setting", name), value) Set ^Contrast.Test.HumiditySaved("setting", name) = value
	}
	Set location = ..Location()
	If $Data(^Contrast.KpiIssued("Location", location), value) Set ^Contrast.Test.HumiditySaved("kpiIssued") = value
	Set ..Held = ""
	For i = 1:1:$Length(..#ITEMS, ",") {
		Set item = $Piece(..#ITEMS, ",", i)
		If ..Hold(item) Set ..Held = ..Held_$ListBuild(item)
	}
	Quit $$$OK
}

Method OnAfterAllTests() As %Status
{
	Do ..Restore()
	Do ..Fresh()
	Do ##class(Contrast.Weather.Service).Pass(##class(Contrast.Weather.Service).#WAITSECONDS, ..NewCid(), .detail)
	For i = 1:1:$ListLength(..Held) { Do ##class(Ens.Director).EnableConfigItem($List(..Held, i), 1, 1) }
	Set ..Held = ""
	Kill ^Contrast.Test.HumiditySaved
	Quit $$$OK
}

/// One pass raises the spell's decision issue in the base generation, with what its route needs; a second pass raises
/// nothing and writes nothing. What is true whoever runs beside the test is asserted: the issue is raising or any later
/// state of the same row, its analysis operation is of the row, and its hand-offs exist, whatever a running worker or
/// the product has done with them since.
Method TestRaise()
{
	Try {
		Quit:'..Fresh(.spell, .generation)
		Set inForce = ##class(Contrast.Weather.Alert).RouteInForce(), id = "dh-"_generation_"-"_spell
		Set audits = ..Count("AuditEvent", "type = 'decision_issue_raised' AND objectId = ?", id)
		Quit:'$$$AssertStatusOK(##class(Contrast.Weather.Service).Pass(60, ..NewCid(), .detail), "a pass runs")
		Do $$$AssertEquals(detail.raise, "raised", "the pass raises the spell's humidity issue")
		Do $$$AssertEquals(detail.decisionIssueId, id, "as "_id)
		Set row = ##class(Contrast.Data.DecisionIssue).KeyIdxOpen("base", id, 0)
		Quit:'$$$AssertTrue($IsObject(row), "the row "_id_" exists")
		Set route = $Select((inForce = "kpi") && '$Data(^Contrast.KpiIssued("Location", ..Location())): "kpi", 1: "api")
		Do $$$AssertEquals(row.subjectKind_" "_row.episodeId_" "_row.evidenceRevision_" "_row.simulated, "humidity "_spell_" 1 0", "a humidity issue of the spell, evidence revision 1")
		Do $$$AssertTrue(..RaisingOrLater(row.state), "raising or any later state ("_row.state_")")
		Do $$$AssertEquals(row.route, route, "its route follows the route in force ("_inForce_")")
		Do $$$AssertEquals(row.legalOptions_" "_row.rulesPick, "A,B inspect", "its options are inspect and dismiss")
		Do $$$AssertTrue(row.decisionDigest ?64(1N,1"a",1"b",1"c",1"d",1"e",1"f"), "its digest is 64 hexadecimal characters")
		Set uid = $Select(route = "api": "CONTRAST-H-"_^Contrast.Config("installationId")_"-"_generation_"-"_spell, 1: "")
		Do $$$AssertEquals(row.productIssueUid, uid, "its product uid "_$Select(uid = "": "is left to the product's KPI", 1: "is the stable humidity uid"))
		Do $$$AssertEquals(..Value("SELECT kind||' '||objectId FROM Contrast_Data.Operation WHERE workspaceId = 'base' AND id = ?", row.analysisOperationId), "analysis "_id, "its analysis operation is the row's")
		Set syncs = ..Count("Handoff", "kind = 'humidity_flag_sync' AND objectType = 'product_location' AND objectId = ? AND correlationId = ?", ..Location(), row.correlationId)
		Do $$$AssertEquals(syncs, $Select(inForce = "kpi": 1, 1: 0), "a flag sync of the location is written with it only while the route in force is kpi")
		Set raises = ..Count("Handoff", "kind = 'humidity_issue_raise' AND objectType = 'decision_issue' AND objectId = ?", id)
		Do $$$AssertEquals(raises, $Select(route = "api": 1, 1: 0), "the raise through the issue API is written only for a row of route api")
		Do $$$AssertEquals(..Count("AuditEvent", "type = 'decision_issue_raised' AND objectId = ?", id), audits + 1, "one decision_issue_raised audit")
		Do $$$AssertTrue(##class(Contrast.Weather.Alert).Wanted(..Location()), "the location's flag is wanted while the issue is open")
		Do $$$AssertNotTrue(##class(Contrast.Weather.Alert).Wanted("LOC-NOT-OURS"), "and no other location's")

		Set before = ..Counts()
		Do $$$AssertStatusOK(##class(Contrast.Weather.Service).Pass(60, ..NewCid(), .detail), "a second pass runs")
		Do $$$AssertEquals(detail.raise_" "_detail.decisionIssueId, "none ", "it raises nothing")
		Do $$$AssertEquals(..Counts(), before, "and writes no decision issue, operation, hand-off or audit")
	} Catch ex {
		Do $$$AssertFailure("TestRaise raised "_ex.DisplayString())
	}
}

/// Once the product has raised a damp spell issue for the location, every later spell's issue is raised through the
/// issue API, with its stable uid, even while the route in force is kpi; the location's flag sync is written all the
/// same. The issue is raising or any later state of the same row, and its two hand-offs exist, whatever a running
/// worker has done with them since.
Method TestRouteAfterKpiIssue()
{
	Try {
		Do ..Route("kpi")
		Quit:'..Fresh(.spell, .generation)
		Set ^Contrast.KpiIssued("Location", ..Location()) = "KPI-ISSUE-TEST"
		Quit:'$$$AssertStatusOK(##class(Contrast.Weather.Service).Pass(60, ..NewCid(), .detail), "a pass runs")
		Quit:'$$$AssertEquals(detail.raise, "raised", "the pass raises the spell's humidity issue")
		Set id = detail.decisionIssueId, row = ##class(Contrast.Data.DecisionIssue).KeyIdxOpen("base", id, 0)
		Do $$$AssertEquals(row.route, "api", "a location that has had its KPI issue is raised through the issue API")
		Do $$$AssertTrue(..RaisingOrLater(row.state), "raising or any later state ("_row.state_")")
		Do $$$AssertEquals(row.productIssueUid, "CONTRAST-H-"_^Contrast.Config("installationId")_"-"_generation_"-"_spell, "with its stable uid")
		Do $$$AssertEquals(..Count("Handoff", "kind = 'humidity_issue_raise' AND objectType = 'decision_issue' AND objectId = ?", id), 1, "its raise is written")
		Do $$$AssertEquals(..Count("Handoff", "kind = 'humidity_flag_sync' AND objectType = 'product_location' AND objectId = ? AND correlationId = ?", ..Location(), row.correlationId), 1, "and the location's flag sync too, as the route in force is kpi")
	} Catch ex {
		Do $$$AssertFailure("TestRouteAfterKpiIssue raised "_ex.DisplayString())
	}
	Do ..Restore()
}

/// The issue's analysis is asked for at most once for one hand-off: a run that finds the mark of its own hand-off asks
/// nothing, though the issue reads open with no analysis; a mark of an earlier row with the same id is not this
/// hand-off's, so the analysis is asked for once and the mark written before the call; a later run asks nothing again.
/// The spell is the test's own, so its issue is new in the product on either route; the clean-up closes that issue in
/// the product before it removes the test's rows, also when an assertion or an error ended the test early.
Method TestAnalysisAskedOnce()
{
	Set own = ..OwnSpell("asked"), id = ""
	Try {
		Do ..Route("api")
		Quit:'..Fresh(.spell, .generation)
		Quit:'$$$AssertStatusOK(..Spell(own, spell), "a spell of the test's own is added")
		Do ..ClearOfMinute()
		Do $$$AssertStatusOK(##class(Contrast.Weather.Alert).Raise(..NewCid(), .id, .outcome), "the alert is asked")
		Quit:'$$$AssertEquals(outcome_" "_id, "raised dh-"_generation_"-"_own, "the test's spell is raised by route api")
		Set uid = ##class(Contrast.Data.DecisionIssue).KeyIdxOpen("base", id, 0).productIssueUid
		Set raise = ..HandoffOf("humidity_issue_raise", id)
		Quit:'$$$AssertTrue(raise '= "", "its raise is queued")
		Set cid = ..Col(raise, "correlationId"), created = ##class(Contrast.Data.Handoff).KeyIdxOpen("base", raise, 0).createdAt
		Set issues = ..BasePath()_"/scdata/v1/issues"

		// An earlier attempt of this hand-off asked, and its answer was lost.
		Set ^Contrast.RaiseAsked("base", raise) = created
		Set mark = ..LastLogId(), answer = ..RunCaught(raise, .message, .error)
		Set calls = ##class(Contrast.Test.DecisionHandoffs).Calls(mark, cid)
		Do $$$AssertEquals($Piece(calls, ",", 1), "GET "_issues_"/"_uid_" 404", "the first run reads the stable uid first ("_calls_")")
		Do $$$AssertEquals($Length(calls, "POST "_issues_" ") - 1, 1, "creates the issue once")
		Do $$$AssertEquals($Piece($Piece(calls, ",", 3), " ", 1, 2), "GET "_issues_"/"_uid, "and reads it again")
		Do $$$AssertTrue(calls '[ "runissueanalysis", "with its hand-off's mark, the analysis is not asked for again")
		Do $$$AssertEquals(answer_" "_error, "not_yet ", "the run answers not yet ("_message_")")

		// A mark of an earlier row with the same id belongs to another hand-off.
		Set ^Contrast.RaiseAsked("base", raise) = "2000-01-01 00:00:00"
		Set mark = ..LastLogId(), answer = ..RunCaught(raise, .message, .error)
		Set calls = ##class(Contrast.Test.DecisionHandoffs).Calls(mark, cid)
		Do $$$AssertEquals($Piece(calls, ",", 1), "GET "_issues_"/"_uid_" 200", "the second run reads the open issue ("_calls_")")
		Do $$$AssertEquals($Length(calls, "runissueanalysis") - 1, 1, "and asks for its analysis once")
		Do $$$AssertEquals($Get(^Contrast.RaiseAsked("base", raise)), created, "after marking this hand-off as having asked")
		Do $$$AssertEquals(answer_" "_error, "not_yet ", "the run answers not yet ("_message_")")

		Set mark = ..LastLogId(), answer = ..RunCaught(raise, .message, .error)
		Set calls = ##class(Contrast.Test.DecisionHandoffs).Calls(mark, cid)
		Do $$$AssertEquals($Piece($Piece(calls, ",", 1), " ", 1, 2), "GET "_issues_"/"_uid, "a third run reads the issue ("_calls_")")
		Do $$$AssertTrue(calls '[ "runissueanalysis", "and does not ask for the analysis again")
	} Catch ex {
		Do $$$AssertFailure("TestAnalysisAskedOnce raised "_ex.DisplayString())
	}
	Do ..CloseOwnIssues()
	If $Get(raise) '= "" Kill ^Contrast.RaiseAsked("base", raise)
	If id '= "" Do ..Remove(id)
	Do ..RemoveOwnSpells()
	Do ..Restore()
}

/// The analysis request's answers: a 2xx, and the 400 that says an analysis is still running, count as started; a
/// refusal (a 503, when no server took the request, or another 4xx) started nothing, so the attempt fails and the
/// hand-off's mark goes, and the next attempt asks again while the issue reads open with no analysis; a call with no
/// answer, and a 5xx that leaves open whether the product took the request, fail the attempt and keep the mark, so the
/// analysis is never asked for twice.
Method TestAskRefused()
{
	Set ws = "t-hum-ask-"_$Job, id = "h-ask-1"
	Try {
		Set handoff = ##class(Contrast.Data.Handoff).%New(), handoff.workspaceId = ws, handoff.id = id, handoff.createdAt = "2026-12-13 03:00:00"
		Set uid = "CONTRAST-H-TEST", raise = "Contrast.Handoff.HumidityIssueRaise", n = 0
		Set case($Increment(n)) = $ListBuild(201, "", "", 1, "a 201")
		Set case($Increment(n)) = $ListBuild(400, "400 The last analysis for the issue with id [CONTRAST-H-TEST] is still running. Wait for the analysis to complete.", "", 1, "the 400 of an analysis still running")
		Set case($Increment(n)) = $ListBuild(503, "503 Service Unavailable", "failed", 0, "a 503")
		Set case($Increment(n)) = $ListBuild(404, "404 Unable to find Issue with uid [CONTRAST-H-TEST]", "failed", 0, "a 404")
		Set case($Increment(n)) = $ListBuild(400, "400 Unexpected format for value of field, processName", "failed", 0, "a 400 of another kind")
		Set case($Increment(n)) = $ListBuild(500, "500 ERROR #5002: ObjectScript error: <UNDEFINED>GetIssueById+2^datamodelAPI.impl.1 *statusCode", "failed", 1, "the 500 of an analysis running")
		Set case($Increment(n)) = $ListBuild(500, "500", "failed", 1, "a bare 500")
		Set case($Increment(n)) = $ListBuild(502, "502 Bad Gateway", "failed", 1, "a 502")
		Set case($Increment(n)) = $ListBuild(504, "504 Gateway Timeout", "failed", 1, "a 504")
		For i = 1:1:n {
			Set code = $ListGet(case(i), 1), text = $ListGet(case(i), 2), expected = $ListGet(case(i), 3), kept = $ListGet(case(i), 4), what = $ListGet(case(i), 5)
			Set ^Contrast.RaiseAsked(ws, id) = handoff.createdAt
			Set answer = $ClassMethod(raise, "Asking", handoff, uid, $$$OK, code, text, .message)
			Do $$$AssertEquals(answer, expected, what_" answers "_$Select(expected = "": "as started", 1: expected)_" ("_message_")")
			Do $$$AssertEquals($Data(^Contrast.RaiseAsked(ws, id)) > 0, kept, what_" "_$Select(kept: "keeps", 1: "takes back")_" the hand-off's mark")
		}
		Set ^Contrast.RaiseAsked(ws, id) = handoff.createdAt
		Set sc = $$$ERROR($$$GeneralError, "The product did not answer POST scbi/v1/runissueanalysis/CONTRAST-H-TEST: no answer within 15 s.")
		Set answer = $ClassMethod(raise, "Asking", handoff, uid, sc, 0, "0 the product did not answer: no answer within 15 s", .message)
		Do $$$AssertEquals(answer, "failed", "a call with no answer fails the attempt ("_message_")")
		Do $$$AssertEquals($Get(^Contrast.RaiseAsked(ws, id)), handoff.createdAt, "and keeps the hand-off's mark, as the request may have reached the product")
	} Catch ex {
		Do $$$AssertFailure("TestAskRefused raised "_ex.DisplayString())
	}
	Kill ^Contrast.RaiseAsked(ws)
}

/// A newer spell waits behind the open humidity issue and is raised by the first pass after that issue is decided;
/// an ended spell raises nothing.
Method TestQueuedBehindOpen()
{
	Set newer = "ex-fixture-2026121399"
	Try {
		Quit:'..Fresh(.spell, .generation)
		Do ##class(Contrast.Weather.Service).Pass(60, ..NewCid(), .detail)
		Quit:'$$$AssertEquals(detail.raise, "raised", "the spell's issue is raised")
		Set open = detail.decisionIssueId
		Quit:'$$$AssertStatusOK(..Spell(newer, spell), "a newer active spell is added")
		Set before = ..Counts()
		Do $$$AssertStatusOK(##class(Contrast.Weather.Alert).Raise(..NewCid(), .id, .outcome), "the alert is asked again")
		Do $$$AssertEquals(outcome_" "_id, "queued ", "the newer spell waits behind the open issue")
		Do $$$AssertEquals(..Counts(), before, "and nothing is written")
		Do ..SetState(open, "decided")
		Do $$$AssertStatusOK(##class(Contrast.Weather.Alert).Raise(..NewCid(), .id, .outcome), "the alert is asked once the open issue is decided")
		Do $$$AssertEquals(outcome_" "_id, "raised dh-"_generation_"-"_newer, "the newer spell is raised")
		Do ..Remove("dh-"_generation_"-"_newer)
		Do ##class(%SQL.Statement).%ExecDirect(, "UPDATE Contrast_Data.ExposureEpisode SET state = 'ended', endedAt = lastHourAt WHERE id = ?", newer)
		Do $$$AssertStatusOK(##class(Contrast.Weather.Alert).Raise(..NewCid(), .id, .outcome), "the alert is asked with the newest spell ended")
		Do $$$AssertEquals(outcome_" "_id, "none ", "an ended spell raises nothing")
	} Catch ex {
		Do $$$AssertFailure("TestQueuedBehindOpen raised "_ex.DisplayString())
	}
	Do ..Remove("dh-"_$Get(generation)_"-"_newer)
	Do ##class(%SQL.Statement).%ExecDirect(, "DELETE FROM Contrast_Data.ExposureEpisode WHERE id = ?", newer)
}

/// While another process holds the base workspace's lock, the alert answers busy and writes nothing; the pass after it
/// raises the issue.
Method TestBusy()
{
	Try {
		Quit:'..Fresh(.spell, .generation)
		Set wait = +##class(Contrast.Setup).Setting("CONTRAST_LOCK_WAIT_SECONDS")
		Quit:'$$$AssertStatusOK(..HoldLock(wait + 4), "another process holds the base workspace's lock")
		Set before = ..Counts()
		Do $$$AssertStatusOK(##class(Contrast.Weather.Alert).Raise(..NewCid(), .id, .outcome), "the alert is asked")
		Do $$$AssertEquals(outcome_" "_id, "busy ", "it answers busy")
		Do $$$AssertEquals(..Counts(), before, "and writes nothing")
		Hang 5
		Do $$$AssertStatusOK(##class(Contrast.Weather.Service).Pass(60, ..NewCid(), .detail), "the next pass runs")
		Do $$$AssertEquals(detail.raise, "raised", "and raises the issue")
	} Catch ex {
		Do $$$AssertFailure("TestBusy raised "_ex.DisplayString())
	}
}

/// A reset of the base workspace raises the damp spell's decision in the new generation by itself, with no weather pass
/// (the weather service is held): the issue <code>dh-&lt;new generation&gt;-&lt;spell&gt;</code> exists once the reset
/// has answered, raising or any later state, of the route in force, with the reset's correlation id; the next pass
/// raises nothing more.
Method TestRaisedByReset()
{
	Try {
		Quit:'..Fresh(.spell, .generation)
		Do ##class(Contrast.Weather.Service).Pass(60, ..NewCid(), .detail)
		Quit:'$$$AssertEquals(detail.raise, "raised", "the spell's issue is raised in generation "_generation)
		Set extra("X-Contrast-Generation") = generation
		Set status = ##class(Contrast.Test.Release).Http("POST", "/workspace/reset", "", ##class(Contrast.Test.Release).NewKey(), .extra, .answer, .headers)
		Quit:'$$$AssertEquals(status, 200, "the base workspace is reset from generation "_generation_" ("_##class(Contrast.Test.Release).Text(answer)_")")
		Do ##class(Contrast.Test.Release).Ready("data,python,plan", 30, .failing)
		Set next = ..Value("SELECT generation FROM Contrast_Data.Workspace WHERE id = 'base'"), id = "dh-"_next_"-"_spell
		Do $$$AssertEquals(next, generation + 1, "the base workspace is in generation "_(generation + 1))
		Set row = ##class(Contrast.Data.DecisionIssue).KeyIdxOpen("base", id, 0)
		Quit:'$$$AssertTrue($IsObject(row), "the reset itself raised "_id_", with no weather pass")
		Do $$$AssertTrue(..RaisingOrLater(row.state), "raising or any later state ("_row.state_")")
		Do $$$AssertEquals(row.subjectKind_" "_row.episodeId, "humidity "_spell, "a humidity issue of the spell")
		Set route = $Select((##class(Contrast.Weather.Alert).RouteInForce() = "kpi") && '$Data(^Contrast.KpiIssued("Location", ..Location())): "kpi", 1: "api")
		Do $$$AssertEquals(row.route, route, "its route follows the route in force and the location's KPI issue")
		Set cid = $Get(headers("X-CORRELATION-ID"))
		If cid '= "" Do $$$AssertEquals(row.correlationId, cid, "with the reset's correlation id")
		Do $$$AssertEquals(..Count("AuditEvent", "type = 'decision_issue_raised' AND objectId = ?", id), 1, "one decision_issue_raised audit")
		Do $$$AssertStatusOK(##class(Contrast.Weather.Service).Pass(60, ..NewCid(), .detail), "a pass runs after the reset")
		Do $$$AssertEquals(detail.raise_" "_detail.decisionIssueId, "none ", "and raises nothing more")
	} Catch ex {
		Do $$$AssertFailure("TestRaisedByReset raised "_ex.DisplayString())
	}
}

/// The issue API's route: the raise hand-off, run twice by the worker, reads the stable uid first, creates the issue
/// once with the humidity body, asks for its analysis at most once, and answers "not yet", uncounted, until the
/// analysis has begun. Linking the analysing issue is the humidity callbacks' record. On an instance whose first start
/// raised the fixture's spell through the issue API the run meets that issue; on any other the spell is the test's own,
/// and the clean-up closes its issue in the product.
Method TestIssueRaiseTwice()
{
	Set own = "", id = ""
	Try {
		Do ..Route("api")
		Quit:'..Fresh(.spell, .generation)
		If ..Value("SELECT COUNT(*) FROM SC_Data.Issue WHERE uid = ?", ##class(Contrast.Weather.Alert).IssueUid(generation, spell)) > 0 {
			Do ##class(Contrast.Weather.Service).Pass(60, ..NewCid(), .detail)
			Quit:'$$$AssertEquals(detail.raise, "raised", "the spell's issue is raised by route api")
			Set id = detail.decisionIssueId
		} Else {
			// The first start raised the fixture's spell by the KPI: a spell of the test's own is raised instead, so no
			// issue is ever left in the product under the fixture spell's uid.
			Set own = ..OwnSpell("twice")
			Quit:'$$$AssertStatusOK(..Spell(own, spell), "a spell of the test's own is added")
			Do $$$AssertStatusOK(##class(Contrast.Weather.Alert).Raise(..NewCid(), .id, .outcome), "the alert is asked")
			Quit:'$$$AssertEquals(outcome_" "_id, "raised dh-"_generation_"-"_own, "the test's spell is raised by route api")
		}
		Set uid = ##class(Contrast.Data.DecisionIssue).KeyIdxOpen("base", id, 0).productIssueUid
		Set raise = ..HandoffOf("humidity_issue_raise", id)
		Quit:'$$$AssertTrue(raise '= "", "its raise is queued")
		Set cid = ..Col(raise, "correlationId"), mark = ..LastLogId()
		Set existed = (..Value("SELECT COUNT(*) FROM SC_Data.Issue WHERE uid = ?", uid) > 0)
		Do ##class(Contrast.BS.HandoffWorker).Pass()
		Set calls = ##class(Contrast.Test.DecisionHandoffs).Calls(mark, cid), issues = ..BasePath()_"/scdata/v1/issues"
		// An issue that exists answers 200, or 500 while its analysis runs.
		Set read = $Piece(calls, ",", 1), status = $Piece(read, " ", 3)
		Do $$$AssertEquals($Piece(read, " ", 1, 2)_" "_$Select(existed && (status = "500"): "200", 1: status), "GET "_issues_"/"_uid_" "_$Select(existed: "200", 1: "404"), "the first call reads the issue by its stable uid ("_read_")")
		Do $$$AssertEquals($Length(calls, "POST "_issues_" ") - 1, $Select(existed: 0, 1: 1), "the issue is created once, only when the read found none ("_calls_")")
		Do $$$AssertTrue($Length(calls, "runissueanalysis") - 1 <= 1, "its analysis is asked for at most once")
		// Read from the product's own table: while its analysis runs, the issue API answers a read with a 500.
		// The severity is ours only on an issue this run created: the product's analysis of an issue sets it afterwards.
		Set issue = ..Value("SELECT triggerType||' '||impactedObjectType||' '||impactedObjectId FROM SC_Data.Issue WHERE uid = ?", uid)
		Do $$$AssertEquals(issue, "externalEvent Location "_..Location(), "the product holds the issue "_uid_", an external event at the warehouse location")
		Do:'existed $$$AssertEquals(..Value("SELECT severity FROM SC_Data.Issue WHERE uid = ?", uid), 3, "created with severity 3")
		// An issue an earlier attempt raised may have its analysis already: its link is the callbacks' record, below.
		Set state = ..Col(raise, "state"), linking = (..Col(raise, "lastError") [ "Contrast.Weather.Callbacks")
		If (state = "queued") && 'linking {
			Do $$$AssertEquals(..Col(raise, "attempts"), 0, "a not yet answer is not counted as an attempt")
			Set first = ..Col(raise, "firstNotYetAt")
			Do $$$AssertTrue(first '= "", "the first not yet is kept on the hand-off")
			Do ..Due(raise)
			Set mark = ..LastLogId()
			Do ##class(Contrast.BS.HandoffWorker).Pass()
			Set calls = ##class(Contrast.Test.DecisionHandoffs).Calls(mark, cid)
			Do $$$AssertEquals($Piece(calls, ",", 1), "GET "_issues_"/"_uid_" "_$Piece($Piece(calls, ",", 1), " ", 3), "the second run reads the issue first")
			Do $$$AssertTrue(calls '[ ("POST "_issues_" "), "and creates nothing ("_calls_")")
			Do $$$AssertTrue(calls '[ "runissueanalysis", "and does not ask for the analysis again")
			If $Piece($Piece(calls, ",", 1), " ", 3) = "500" Do $$$AssertEquals(..Col(raise, "state")_" "_..Col(raise, "attempts"), "queued 0", "the 500 of the running analysis is not yet, not counted ("_..Col(raise, "lastError")_")")
			If ..Col(raise, "state") = "queued" Do $$$AssertEquals(..Col(raise, "firstNotYetAt"), first, "a later not yet leaves the first one's time as it is")
		}
		If '##class(%Dictionary.CompiledMethod).%ExistsId("Contrast.Weather.Callbacks||RecordAnalysing") {
			Do $$$AssertFailure("the link of the analysing issue waits on Contrast.Weather.Callbacks.RecordAnalysing, which is not compiled")
		} Else {
			Do $$$AssertTrue(",queued,delivered," [ (","_..Col(raise, "state")_","), "the raise is delivered once the analysis has begun, until then queued ("_..Col(raise, "state")_" "_..Col(raise, "lastError")_")")
		}
	} Catch ex {
		Do $$$AssertFailure("TestIssueRaiseTwice raised "_ex.DisplayString())
	}
	Do ..CloseOwnIssues()
	If (own '= "") && (id '= "") Do ..Remove(id)
	Do ..RemoveOwnSpells()
	Do ..Restore()
}

/// The KPI's route: the flag sync, run twice on one row, writes the location's flag once, rebuilds the cube or keeps
/// the mark of a skipped rebuild, forces the damp spell KPI's issue check when the KPI is posted, and looks for the
/// location's damp spell issues while the issue waits for the KPI. The second run writes nothing to the record. The
/// product raises no second issue for a record that has had one, so when the location holds only closed damp spell
/// issues before the run, the search moves the decision issue to the issue API instead.
Method TestFlagSyncTwice()
{
	Set posted = 1
	Try {
		Do ..Route("kpi")
		// The issue waits for the product's KPI only while the location is not marked as having had one.
		Kill ^Contrast.KpiIssued("Location", ..Location())
		Quit:'..Fresh(.spell, .generation)
		Do ##class(Contrast.Weather.Service).Pass(60, ..NewCid(), .detail)
		Quit:'$$$AssertEquals(detail.raise, "raised", "the spell's issue is raised by route kpi")
		Set id = detail.decisionIssueId, sync = ..HandoffOf("humidity_flag_sync", ..Location())
		Quit:'$$$AssertTrue(sync '= "", "the location's flag sync is queued")
		Set posted = ##class(Contrast.Product.Kpi).IsPosted("ContrastDampSpell")
		If 'posted {
			Do ##class(Contrast.Product.Kpi).PostFile("ContrastDampSpell", ..NewCid(), .outcome, .why)
			Quit:'$$$AssertTrue(##class(Contrast.Product.Kpi).IsPosted("ContrastDampSpell"), "the damp spell KPI is posted for the test ("_$Get(outcome)_" "_$Get(why)_")")
		}
		Do ##class(Contrast.Product.Attributes).SetFlag("locations", ..Location(), "contrastHumidityAlert", 0, ..NewCid(), .code, .text)
		Quit:'$$$AssertTrue(..Flag() '= "true", "the location's flag does not read true before the sync ("_..Flag()_")")
		Set cid = ..Col(sync, "correlationId"), record = ..BasePath()_"/scdata/v1/locations/"_..Location()
		Set all = ..KpiIssues(.open), closedOnly = (all > 0) && (open = 0)

		Set mark = ..LastLogId(), answer = ..RunCaught(sync, .message, .error)
		Set calls = ##class(Contrast.Test.DecisionHandoffs).Calls(mark, cid)
		Do $$$AssertEquals($Piece(calls, ",", 1, 3), "GET "_record_" 200,PUT "_record_" 200,GET "_record_" 200", "the first run reads the record, writes it whole and reads it again ("_calls_")")
		Do $$$AssertEquals(..Flag(), "true", "the location's flag reads true")
		Set marked = $Data(^Contrast.CubeRebuild("ContrastHumidityLocation", ..Location()))
		If marked {
			Do $$$AssertNotTrue(##class(Contrast.Handoff.DecisionFlagSync).BiPasses(), "a skipped rebuild is marked only while check bi is not passing")
			Do $$$AssertEquals(answer, "done", "and the sync is done with the mark kept")
			Do $$$AssertTrue(..Col(sync, "lastError") [ "marked as pending until check bi passes", "its row says why")
		} Else {
			Set force = $Piece(calls, ",", 4)
			Do $$$AssertEquals($Piece(force, " ", 1, 2)_" "_$Extract($Piece(force, " ", 3)), "POST "_..BasePath()_"/scbi/v1/kpiissues 2", "after the cube is rebuilt the KPI's issue check is forced, and answered 2xx ("_force_")")
			If 'closedOnly {
				Set sc = ##class(Contrast.Product.Issues).OpenForKpi("ContrastDampSpell", ..NewCid(), .code, .text, .uids)
				Do $$$AssertTrue($ListLength(uids) >= 1, "and the product's KPI has an open issue")
			}
			Do ..Search(answer, error, calls, id, 1, $Select(closedOnly: "api", 1: "kpi"))
		}
		Set waits = (..Value("SELECT COUNT(*) FROM Contrast_Data.DecisionIssue WHERE workspaceId = 'base' AND id = ? AND state = 'raising' AND route = 'kpi' AND productIssueUid IS NULL", id) > 0)
		Set mark = ..LastLogId(), answer = ..RunCaught(sync, .message, .error)
		Set calls = ##class(Contrast.Test.DecisionHandoffs).Calls(mark, cid)
		Do $$$AssertEquals($Piece(calls, ",", 1), "GET "_record_" 200", "the second run reads the record")
		Do $$$AssertTrue(calls '[ "PUT ", "and writes nothing to it ("_calls_")")
		Do $$$AssertEquals(..Flag(), "true", "the flag still reads true")
		If 'marked Do ..Search(answer, error, calls, id, waits, "")
	} Catch ex {
		Do $$$AssertFailure("TestFlagSyncTwice raised "_ex.DisplayString())
	}
	Do ..Unpost(posted)
	Do ..Restore()
}

/// AC-70's flag: once the humidity issue is decided the sync clears the location's flag, with no search. While a
/// cancel of a humidity issue is still pending, a clearing sync waits, not yet, with no product call.
Method TestFlagCleared()
{
	Try {
		Do ..Route("kpi")
		Quit:'..Fresh(.spell, .generation)
		Do ##class(Contrast.Weather.Service).Pass(60, ..NewCid(), .detail)
		Quit:'$$$AssertEquals(detail.raise, "raised", "the spell's issue is raised by route kpi")
		Set id = detail.decisionIssueId, sync = ..HandoffOf("humidity_flag_sync", ..Location())
		Do ##class(Contrast.Product.Attributes).SetFlag("locations", ..Location(), "contrastHumidityAlert", 1, ..NewCid(), .code, .text)
		Quit:'$$$AssertEquals(..Flag(), "true", "the location's flag reads true before the issue is decided")
		Set cid = ..Col(sync, "correlationId"), record = ..BasePath()_"/scdata/v1/locations/"_..Location()

		Do ..SetState(id, "cancelled")
		Do $$$AssertNotTrue(##class(Contrast.Weather.Alert).Wanted(..Location()), "with the issue cancelled no humidity issue wants the flag (open: "_..OpenIssues()_")")
		Set cancel = ..Queue("base", generation, "decision_task_cancel", "decision_issue", id)
		Quit:'$$$AssertTrue(cancel '= "", "a cancel of the issue is queued")
		Set mark = ..LastLogId(), answer = ..RunCaught(sync, .message, .error)
		Do $$$AssertEquals(answer, "not_yet", "with a cancel of the issue pending the clearing sync waits ("_answer_" "_error_", sync "_sync_" "_..Col(sync, "state")_")")
		Do $$$AssertTrue(message [ "no cancel of a humidity issue is pending", "and says why ("_message_")")
		Do $$$AssertEquals(##class(Contrast.Test.DecisionHandoffs).Calls(mark, cid), "", "with no product call")
		Do ##class(%SQL.Statement).%ExecDirect(, "DELETE FROM Contrast_Data.Handoff WHERE workspaceId = 'base' AND id = ?", cancel)

		Do ..SetState(id, "decided")
		Do $$$AssertNotTrue(##class(Contrast.Weather.Alert).Wanted(..Location()), "a decided issue wants no flag")
		Set mark = ..LastLogId(), answer = ..RunCaught(sync, .message, .error)
		Set calls = ##class(Contrast.Test.DecisionHandoffs).Calls(mark, cid)
		Do $$$AssertEquals($Piece(calls, ",", 1, 3), "GET "_record_" 200,PUT "_record_" 200,GET "_record_" 200", "the sync writes the record ("_calls_")")
		Do $$$AssertEquals(..Flag(), "false", "the location's flag is cleared")
		Do $$$AssertEquals(answer_" "_error, "done ", "and the sync is done ("_message_")")
		Do $$$AssertTrue(calls '[ "/scdata/v1/issues?", "with no search of the location's issues")
	} Catch ex {
		Do $$$AssertFailure("TestFlagCleared raised "_ex.DisplayString())
	}
	Do ..Restore()
}

/// Both hand-offs' "not yet": a 500 whose message names GetIssueById, as the product's REST layer answers while an
/// issue's analysis runs, is not yet; a bare 500 and any other 500 fail from the first. Through the worker, the flag
/// sync's not yet is not counted, its first time is kept, and 120 seconds after it the row fails with the handler's
/// message, shown for retry.
Method TestNotYet()
{
	Set ws = "t-hum-notyet-"_$Job
	Try {
		Set seen = "500 ERROR #5002: ObjectScript error: <UNDEFINED>GetIssueById+2^datamodelAPI.impl.1 *statusCode"
		Set other = "500 ERROR #5001: the issue was not saved"
		Set sync = "Contrast.Handoff.HumidityFlagSync", uid = "CONTRAST-H-TEST"
		Do $$$AssertEquals($ClassMethod(sync, "Answer", 500, seen, "the search", .message), "not_yet", "flag sync: a 500 that names GetIssueById is not yet")
		Do $$$AssertTrue(message [ "still running", "and says the analysis is still running ("_message_")")
		Do $$$AssertEquals($ClassMethod(sync, "Answer", 500, "500", "the search", .message), "failed", "flag sync: a bare 500 fails the attempt")
		Do $$$AssertEquals($ClassMethod(sync, "Answer", 500, other, "the search", .message), "failed", "flag sync: any other 500 fails the attempt")
		Do $$$AssertTrue(message [ other, "with the product's message ("_message_")")
		Set raise = "Contrast.Handoff.DecisionIssueRaise"
		Do $$$AssertEquals($ClassMethod(raise, "ReadAnswer", 500, seen, uid, .message), "not_yet", "issue raise: a 500 that names GetIssueById is not yet")
		Do $$$AssertEquals($ClassMethod(raise, "ReadAnswer", 500, other, uid, .message), "failed", "issue raise: any other 500 fails the attempt")
		Set kinds = $Parameter("Contrast.BS.HandoffWorker", "WINDOWKINDS")
		For kind = "humidity_issue_raise", "humidity_flag_sync" {
			Do $$$AssertTrue(kinds [ (","_kind_","), kind_"'s not yet is bounded by the worker's 120 seconds")
		}

		// A clearing sync that waits, run by the worker in a workspace of the test's own, marked base. The base workspace
		// starts with no humidity hand-off queued, so the worker's passes below deliver none of its rows to the product.
		Quit:'..Fresh()
		Do ##class(Contrast.Test.DecisionHandoffs).MakeBase(ws)
		Do ..RowIn(ws, "dh-1-ex-test", "cancelled")
		Set cancel = ..Queue(ws, 1, "decision_task_cancel", "decision_issue", "dh-1-ex-test")
		Do ##class(%SQL.Statement).%ExecDirect(, "UPDATE Contrast_Data.Handoff SET state = 'running', claimedAt = ?, attempts = 1 WHERE workspaceId = ? AND id = ?", $ZDateTime($ZTimeStamp, 3, 1, 0), ws, cancel)
		Set row = ..Queue(ws, 1, "humidity_flag_sync", "product_location", ..Location())
		Do ##class(Contrast.BS.HandoffWorker).Pass()
		Do $$$AssertEquals(..ColIn(ws, row, "state")_" "_..ColIn(ws, row, "attempts"), "queued 0", "the not yet is not counted")
		Set first = ..ColIn(ws, row, "firstNotYetAt")
		Do $$$AssertTrue(first '= "", "its time is kept")
		Do ..Back(ws, row, 110)
		Set first = ..ColIn(ws, row, "firstNotYetAt")
		Do ##class(Contrast.BS.HandoffWorker).Pass()
		Do $$$AssertEquals(..ColIn(ws, row, "state")_" "_..ColIn(ws, row, "attempts"), "queued 0", "110 seconds after it, still not counted")
		Do $$$AssertEquals(..ColIn(ws, row, "firstNotYetAt"), first, "and the first time is not moved")
		Do ..Back(ws, row, 125)
		Do ##class(Contrast.BS.HandoffWorker).Pass()
		Do $$$AssertEquals(..ColIn(ws, row, "state"), "failed", "125 seconds after it the row fails, shown for retry")
		Do $$$AssertTrue(..ColIn(ws, row, "lastError") [ "no cancel of a humidity issue is pending", "with the handler's message ("_..ColIn(ws, row, "lastError")_")")
	} Catch ex {
		Do $$$AssertFailure("TestNotYet raised "_ex.DisplayString())
	}
	For table = "Handoff", "AuditEvent", "DecisionIssue", "Operation" { Do ##class(Contrast.Test.API).Delete(table, ws) }
	Do ##class(Contrast.Test.API).RemoveWorkspace(ws)
	Kill ^Contrast.Seq(ws)
}

/// A rebuild skipped while check bi is not passing is queued once, as one flag sync, when check bi passes, and its
/// mark removed; while check bi does not pass, nothing is queued and the mark stays.
Method TestQueueRebuild()
{
	Set location = ..Location()
	Try {
		Set ^Contrast.CubeRebuild("ContrastHumidityLocation", location) = $ZDateTime($ZTimeStamp, 3, 1, 0)
		Set before = ..Count("Handoff", "kind = 'humidity_flag_sync' AND objectId = ?", location)
		Do $$$AssertStatusOK(##class(Contrast.Handoff.HumidityFlagSync).QueueRebuild(0), "the queue is asked while check bi does not pass")
		Do $$$AssertEquals(..Count("Handoff", "kind = 'humidity_flag_sync' AND objectId = ?", location), before, "nothing is queued")
		Do $$$AssertTrue($Data(^Contrast.CubeRebuild("ContrastHumidityLocation", location)), "and the mark stays")
		Do $$$AssertStatusOK(##class(Contrast.Handoff.HumidityFlagSync).QueueRebuild(1), "the queue is asked once check bi passes")
		Do $$$AssertEquals(..Count("Handoff", "kind = 'humidity_flag_sync' AND objectId = ? AND state = 'queued'", location), 1, "one flag sync of the location is queued")
		Do $$$AssertEquals(..Count("Handoff", "kind = 'humidity_flag_sync' AND objectId = ?", location), before + 1, "one row is written")
		Do $$$AssertNotTrue($Data(^Contrast.CubeRebuild("ContrastHumidityLocation", location)), "and the mark is removed")
		Do $$$AssertStatusOK(##class(Contrast.Handoff.HumidityFlagSync).QueueRebuild(1), "the queue is asked again")
		Do $$$AssertEquals(..Count("Handoff", "kind = 'humidity_flag_sync' AND objectId = ?", location), before + 1, "and queues nothing more")
	} Catch ex {
		Do $$$AssertFailure("TestQueueRebuild raised "_ex.DisplayString())
	}
	Kill ^Contrast.CubeRebuild("ContrastHumidityLocation", location)
}

/// A rebuild that failed after the flag was written: while check bi does not pass the sync is done, the rebuild is
/// marked as pending, nothing is queued yet, and the row's note says so; while check bi passes the attempt fails.
/// Made on a workspace of the test's own.
Method TestRebuildSkipped()
{
	Set ws = "t-hum-skip-"_$Job, location = ..Location(), sync = "Contrast.Handoff.HumidityFlagSync"
	Set had = $Data(^Contrast.CubeRebuild("ContrastHumidityLocation", location), was) # 2
	Try {
		Kill ^Contrast.CubeRebuild("ContrastHumidityLocation", location)
		Do ##class(Contrast.Test.DecisionHandoffs).MakeBase(ws)
		Set row = ..Queue(ws, 1, "humidity_flag_sync", "product_location", location)
		Quit:'$$$AssertTrue(row '= "", "a flag sync is queued in the test's workspace")
		Set handoff = ##class(Contrast.Data.Handoff).KeyIdxOpen(ws, row, 0)
		Set queued = ##class(Contrast.Test.API).Count("Handoff", ws) + ..Count("Handoff", "kind = 'humidity_flag_sync'")
		Set answer = $ClassMethod(sync, "Skipped", handoff, location, "error 5001", 0, .message)
		Do $$$AssertEquals(answer, "done", "with check bi not passing the sync is done")
		Do $$$AssertTrue($Data(^Contrast.CubeRebuild("ContrastHumidityLocation", location)) # 2, "the rebuild is marked as pending")
		Do $$$AssertEquals(##class(Contrast.Test.API).Count("Handoff", ws) + ..Count("Handoff", "kind = 'humidity_flag_sync'"), queued, "and no sync is queued yet")
		Set note = ..ColIn(ws, row, "lastError")
		Do $$$AssertTrue(note [ "the rebuild is marked as pending until check bi passes", "the row's note says the rebuild is pending ("_note_")")
		Do $$$AssertNotTrue(note [ "queued", "and claims no sync is queued")
		Kill ^Contrast.CubeRebuild("ContrastHumidityLocation", location)
		Set answer = $ClassMethod(sync, "Skipped", handoff, location, "error 5001", 1, .message)
		Do $$$AssertEquals(answer, "failed", "with check bi passing the attempt fails ("_message_")")
		Do $$$AssertNotTrue($Data(^Contrast.CubeRebuild("ContrastHumidityLocation", location)), "with no mark")
	} Catch ex {
		Do $$$AssertFailure("TestRebuildSkipped raised "_ex.DisplayString())
	}
	Kill ^Contrast.CubeRebuild("ContrastHumidityLocation", location)
	If had Set ^Contrast.CubeRebuild("ContrastHumidityLocation", location) = was
	For table = "Handoff", "AuditEvent", "DecisionIssue", "Operation" { Do ##class(Contrast.Test.API).Delete(table, ws) }
	Do ##class(Contrast.Test.API).RemoveWorkspace(ws)
	Kill ^Contrast.Seq(ws)
}

/// When the product holds only closed damp spell issues for the location it raises no new one, so an issue waiting
/// for the KPI moves to the issue API's route: the location marked as having had its KPI issue, the row's route api
/// with its stable uid, and its raise queued. Only such a row moves, once.
Method TestToIssueApi()
{
	Try {
		Set sync = "Contrast.Handoff.HumidityFlagSync"
		Do $$$AssertEquals($ClassMethod(sync, "OnlyClosed", [{"uid": "K-1", "status": "closed"}, {"uid": "K-2", "status": "closed"}]), "K-1", "only closed issues: the first one's uid")
		Do $$$AssertEquals($ClassMethod(sync, "OnlyClosed", [{"uid": "K-1", "status": "closed"}, {"uid": "K-2", "status": "open"}]), "", "an issue not closed: none")
		Do $$$AssertEquals($ClassMethod(sync, "OnlyClosed", []), "", "no issue: none")
		Do ..Route("kpi")
		Kill ^Contrast.KpiIssued("Location", ..Location())
		Quit:'..Fresh(.spell, .generation)
		Do ##class(Contrast.Weather.Service).Pass(60, ..NewCid(), .detail)
		Set id = detail.decisionIssueId
		Quit:'$$$AssertEquals(##class(Contrast.Data.DecisionIssue).KeyIdxOpen("base", id, 0).route, "kpi", "the spell's issue is raised by route kpi")
		Do $$$AssertStatusOK(##class(Contrast.Weather.Alert).ToIssueApi("base", id, "KPI-ISSUE-TEST", ..NewCid(), .outcome), "the row is moved")
		Do $$$AssertEquals(outcome, "moved", "it answers moved")
		Set row = ##class(Contrast.Data.DecisionIssue).KeyIdxOpen("base", id, 0)
		Do $$$AssertEquals(row.route_" "_row.state, "api raising", "the row is raised through the issue API now")
		Do $$$AssertEquals(row.productIssueUid, "CONTRAST-H-"_^Contrast.Config("installationId")_"-"_generation_"-"_spell, "with its stable uid")
		Do $$$AssertEquals($Get(^Contrast.KpiIssued("Location", ..Location())), "KPI-ISSUE-TEST", "the location is marked as having had its KPI issue")
		Do $$$AssertEquals(..Count("Handoff", "kind = 'humidity_issue_raise' AND objectId = ? AND state = 'queued'", id), 1, "its raise is queued")
		Set before = ..Counts()
		Do $$$AssertStatusOK(##class(Contrast.Weather.Alert).ToIssueApi("base", id, "KPI-ISSUE-TEST", ..NewCid(), .outcome), "asked again")
		Do $$$AssertEquals(outcome, "unchanged", "a row of route api is not moved again")
		Do $$$AssertEquals(..Counts(), before, "and nothing is written")
	} Catch ex {
		Do $$$AssertFailure("TestToIssueApi raised "_ex.DisplayString())
	}
	Do ..Restore()
}

// ---- Bringing the base workspace to the state a method needs ----

/// Removes the base workspace's humidity issues of its current generation, with their operations, their hand-offs and
/// the queued flag syncs of the location, so the next pass raises the spell's issue again. <var>spell</var> is the
/// fixture's expected spell, <var>generation</var> the base generation. Fails, naming it, when the spell is not active.
Method Fresh(Output spell As %String, Output generation As %Integer) As %Boolean
{
	Set spell = "", generation = ..Value("SELECT generation FROM Contrast_Data.Workspace WHERE id = 'base'")
	If $$$ISERR(##class(Contrast.Weather.Fixture).Read(.file)) Do $$$AssertFailure("the fixture file is not readable") Quit 0
	Set spell = file.expected.exposureEpisodes.%Get(0).id
	// Right after a first start the spell may not be found yet: one pass of the test's own finds it.
	If ..Value("SELECT state FROM Contrast_Data.ExposureEpisode WHERE id = ?", spell) '= "active" Do ##class(Contrast.Weather.Service).Pass(60, ..NewCid(), .detail)
	Set rs = ##class(%SQL.Statement).%ExecDirect(, "SELECT id FROM Contrast_Data.DecisionIssue WHERE workspaceId = 'base' AND generation = ? AND subjectKind = 'humidity'", generation)
	While rs.%Next() { Do ..Remove(rs.%GetData(1)) }
	Do ##class(%SQL.Statement).%ExecDirect(, "DELETE FROM Contrast_Data.Handoff WHERE workspaceId = 'base' AND kind = 'humidity_flag_sync' AND state = 'queued'")
	Quit $$$AssertEquals(..Value("SELECT state FROM Contrast_Data.ExposureEpisode WHERE id = ?", spell), "active", "the fixture's spell "_spell_" is active")
}

/// The id of a spell of the test's own, for the method named <var>kind</var>: <code>ex-</code>, the kind and the time.
ClassMethod OwnSpell(kind As %String) As %String
{
	Quit "ex-"_kind_"-"_$Extract($ZStrip($ZDateTime($ZTimeStamp, 8, 1, 0), "*P"), 3, 14)
}

/// Closes each open product issue raised for a spell of the test's own (this run's, and any an interrupted run left),
/// once the product's analysis of it lets it close, at most 90 seconds each, and checks both the call's answer and the
/// issue's status in the product.
Method CloseOwnIssues()
{
	Try {
		Set prefix = "CONTRAST-H-"_$Get(^Contrast.Config("installationId"))_"-", uids = ""
		Set rs = ##class(%SQL.Statement).%ExecDirect(, "SELECT uid FROM SC_Data.Issue WHERE (uid LIKE ? OR uid LIKE ?) AND status <> 'closed'", prefix_"%-ex-asked-%", prefix_"%-ex-twice-%")
		While rs.%Next() { Set uids = uids_$ListBuild(rs.%GetData(1)) }
		For i = 1:1:$ListLength(uids) {
			Set uid = $List(uids, i), closed = 0, code = 0, text = ""
			// While the analysis is starting the product answers the close with a 400 "in progress".
			For try = 1:1:45 {
				Set sc = ##class(Contrast.Product.Issues).Close(uid, "Closed after the test", ..NewCid(), .code, .text)
				Set closed = $$$ISOK(sc) && ((code = 200) || ((code = 400) && (text [ "already closed")))
				Quit:closed
				Hang 2
			}
			Do $$$AssertTrue(closed, "the test's product issue "_uid_" is closed ("_code_" "_text_")")
			Do $$$AssertEquals(..Value("SELECT status FROM SC_Data.Issue WHERE uid = ?", uid), "closed", "and the product reads it closed")
		}
	} Catch ex {
		Do $$$AssertFailure("closing the test's product issues raised "_ex.DisplayString())
	}
}

/// Deletes the spells of the test's own.
ClassMethod RemoveOwnSpells()
{
	Do ##class(%SQL.Statement).%ExecDirect(, "DELETE FROM Contrast_Data.ExposureEpisode WHERE id %STARTSWITH 'ex-asked-' OR id %STARTSWITH 'ex-twice-'")
}

/// Deletes the base workspace's decision issue <var>id</var>, its operations, its hand-offs and its audits.
ClassMethod Remove(id As %String)
{
	Do ##class(%SQL.Statement).%ExecDirect(, "DELETE FROM Contrast_Data.Operation WHERE workspaceId = 'base' AND objectType = 'decision_issue' AND objectId = ?", id)
	Do ##class(%SQL.Statement).%ExecDirect(, "DELETE FROM Contrast_Data.Handoff WHERE workspaceId = 'base' AND objectId = ?", id)
	Do ##class(%SQL.Statement).%ExecDirect(, "DELETE FROM Contrast_Data.AuditEvent WHERE workspaceId = 'base' AND objectType = 'decision_issue' AND objectId = ?", id)
	Do ##class(%SQL.Statement).%ExecDirect(, "DELETE FROM Contrast_Data.DecisionIssue WHERE workspaceId = 'base' AND id = ?", id)
}

/// Adds an active spell of the fixture, opened after <var>like</var> and shaped as it, under the settings in force.
ClassMethod Spell(id As %String, like As %String) As %Status
{
	Set old = ##class(Contrast.Data.ExposureEpisode).KeyIdxOpen(like, 0)
	Quit:'$IsObject(old) $$$ERROR($$$GeneralError, "no spell "_like)
	Set row = ##class(Contrast.Data.ExposureEpisode).%New()
	Set row.id = id, row.source = old.source, row.state = "active", row.hours = old.hours, row.peakPct = old.peakPct
	Set row.firstHourAt = "2026-12-13 03:00:00", row.lastHourAt = "2026-12-13 13:00:00"
	Set row.thresholdPct = old.thresholdPct, row.minHours = old.minHours, row.isNewest = 0, row.openedAt = old.openedAt
	Quit row.%Save()
}

/// Sets the state of the base workspace's decision issue <var>id</var>.
ClassMethod SetState(id As %String, state As %String)
{
	Do ##class(%SQL.Statement).%ExecDirect(, "UPDATE Contrast_Data.DecisionIssue SET state = ? WHERE workspaceId = 'base' AND id = ?", state, id)
}

/// Writes a humidity decision issue <var>id</var> of generation 1 in the test workspace <var>ws</var>.
ClassMethod RowIn(ws As %String, id As %String, state As %String)
{
	Set row = ##class(Contrast.Data.DecisionIssue).%New()
	Set row.workspaceId = ws, row.generation = 1, row.id = id, row.subjectKind = "humidity", row.episodeId = "ex-test"
	Set row.evidenceRevision = 1, row.route = "kpi", row.simulated = 0, row.state = state, row.decisionDigest = "test"
	Set row.legalOptions = "A,B", row.rulesPick = "inspect", row.raisedAt = $ZDateTime($ZTimeStamp, 3, 1, 0), row.correlationId = ..NewCid()
	$$$ThrowOnError(row.%Save())
}

/// Sets the route in force: <code>api</code> or <code>kpi</code>, through both settings that choose it.
ClassMethod Route(route As %String)
{
	Set ^Contrast.Config("setting", "CONTRAST_HUMIDITY_ROUTE") = route
	Set ^Contrast.Config("setting", "CONTRAST_ISSUE_ROUTE") = route
}

/// Puts back the settings and the location's KPI mark as they were before the class ran.
ClassMethod Restore()
{
	For i = 1:1:$Length(..#SETTINGS, ",") {
		Set name = $Piece(..#SETTINGS, ",", i)
		If $Data(^Contrast.Test.HumiditySaved("setting", name), value) {
			Set ^Contrast.Config("setting", name) = value
		} Else {
			Kill ^Contrast.Config("setting", name)
		}
	}
	If $Data(^Contrast.Test.HumiditySaved("kpiIssued"), value) {
		Set ^Contrast.KpiIssued("Location", ..Location()) = value
	} Else {
		Kill ^Contrast.KpiIssued("Location", ..Location())
	}
}

/// Removes the damp spell KPI when the test posted it (<var>posted</var> 0), after closing the open issues it raised.
ClassMethod Unpost(posted As %Boolean)
{
	Quit:posted
	Do ##class(Contrast.Product.Issues).OpenForKpi("ContrastDampSpell", ..NewCid(), .code, .text, .uids)
	For i = 1:1:$ListLength(uids) { Do ##class(Contrast.Product.Issues).Close($List(uids, i), "Contrast: test", ..NewCid(), .code, .text) }
	Do ##class(Contrast.Product.Kpi).DeleteDefinition("ContrastDampSpell", ..NewCid(), .code, .text)
}

/// Disables production item <var>item</var> when the production has it enabled, and returns 1 then.
ClassMethod Hold(item As %String) As %Boolean
{
	Set held = 0
	Try {
		Set rs = ##class(%SQL.Statement).%ExecDirect(, "SELECT Enabled FROM Ens_Config.Item WHERE Name = ? AND Production = 'SC.Core.BP.SCDefaultProduction'", item)
		If rs.%Next(), rs.Enabled Set held = $$$ISOK(##class(Ens.Director).EnableConfigItem(item, 0, 1))
	} Catch {
		Set held = 0
	}
	Quit held
}

/// Starts a process that holds the base workspace's lock for <var>seconds</var>, and waits until it does.
ClassMethod HoldLock(seconds As %Integer) As %Status
{
	Do $System.Event.Clear($Job)
	Job ##class(Contrast.Test.HumidityHandoffs).Holder(seconds, $Job)::10
	If '$Test Quit $$$ERROR($$$GeneralError, "the process that holds the lock did not start")
	Set signal = $System.Event.WaitMsg("", 15)
	If ($ListGet(signal, 1) '= 1) || ($ListGet(signal, 2) '= "held") Quit $$$ERROR($$$GeneralError, "the process did not get the lock")
	Quit $$$OK
}

/// The process <method>HoldLock</method> starts.
ClassMethod Holder(seconds As %Integer, caller As %Integer)
{
	Lock +^Contrast.Lock("base"):10
	If '$Test {
		Do $System.Event.Signal(caller, "busy")
		Quit
	}
	Do $System.Event.Signal(caller, "held")
	Hang seconds
	Lock -^Contrast.Lock("base")
}

/// Queues a hand-off in workspace <var>ws</var> under its lock, in a transaction of its own, and returns its id.
ClassMethod Queue(ws As %String, generation As %Integer, kind As %String, objectType As %String, objectId As %String) As %String
{
	Set id = ""
	Quit:'##class(Contrast.Workspace).Lock(ws) ""
	Try {
		TStart
		Set id = ##class(Contrast.Handoff).Enqueue(ws, generation, kind, objectType, objectId, {}, ..NewCid())
		TCommit
	} Catch ex {
		While $TLevel > 0 { TRollback 1 }
	}
	Do ##class(Contrast.Workspace).Unlock(ws)
	Quit id
}

/// Runs the base workspace's hand-off <var>id</var> once, as the worker would; an error it raises is kept in
/// <var>error</var> and the answer is "".
ClassMethod RunCaught(id As %String, Output message As %String, Output error As %String) As %String
{
	Set error = "", message = "", answer = ""
	Try {
		Set answer = ##class(Contrast.Test.DecisionHandoffs).RunRow("base", id, .message)
	} Catch ex {
		Set error = ex.DisplayString()
	}
	While $TLevel > 0 { TRollback 1 }
	Quit answer
}

/// The search of the location's damp spell issues, after the run that answered <var>answer</var> (or raised
/// <var>error</var>) with the product calls <var>calls</var>: one search when <var>searched</var>, none otherwise, and
/// the run done. <var>route</var>, when given, is the route decision issue <var>id</var> holds afterwards: <code>api</code>
/// when the search found only closed issues, with its raise queued and the location marked as having had its KPI issue.
Method Search(answer As %String, error As %String, calls As %String, id As %String, searched As %Boolean, route As %String)
{
	If searched && '##class(%Dictionary.CompiledMethod).%ExistsId("Contrast.Product.Issues||FindKpiIssues") {
		Do $$$AssertFailure("the search of the location's damp spell issues waits on Contrast.Product.Issues.FindKpiIssues, which is not compiled ("_error_")")
		Quit
	}
	If searched {
		Do $$$AssertTrue(calls [ ("GET "_..BasePath()_"/scdata/v1/issues?"), "the location's damp spell issues are searched ("_calls_")")
	} Else {
		Do $$$AssertTrue(calls '[ "/scdata/v1/issues?", "no search is made for an issue no longer waiting for the KPI ("_calls_")")
	}
	Do $$$AssertEquals(answer_" "_error, "done ", "and the sync is done")
	Quit:route=""
	Do $$$AssertEquals(##class(Contrast.Data.DecisionIssue).KeyIdxOpen("base", id, 0).route, route, "the decision issue's route is "_route_" after the search")
	If route = "api" {
		Do $$$AssertTrue($Get(^Contrast.KpiIssued("Location", ..Location())) '= "", "the location is marked as having had its KPI issue")
		Do $$$AssertEquals(..Count("Handoff", "kind = 'humidity_issue_raise' AND objectId = ? AND state = 'queued'", id), 1, "and its raise through the issue API is queued")
	}
}

/// The product's damp spell KPI issues of the warehouse location, whatever their status; <var>open</var> the number of
/// them not closed.
ClassMethod KpiIssues(Output open As %Integer) As %Integer
{
	Set where = "FROM SC_Data.Issue WHERE triggerType = 'KPI' AND LOWER(triggerObjectId) = 'contrastdampspell' AND impactedObjectType = 'Location' AND impactedObjectId = ?"
	Set open = +..Value("SELECT COUNT(*) "_where_" AND status <> 'closed'", ..Location())
	Quit +..Value("SELECT COUNT(*) "_where, ..Location())
}

/// Waits until the clock is clear of a full minute, from 2 to 30 seconds past it, so the product's minute task starts
/// no analysis between the runs that follow.
ClassMethod ClearOfMinute()
{
	For {
		Set second = $ZTimeStamp, second = $Piece(second, ",", 2) \ 1 # 60
		If (second >= 2) && (second <= 30) Quit
		Hang 1
	}
}

/// Moves the first "not yet" of the test workspace's hand-off <var>id</var> <var>seconds</var> back, and makes it due.
ClassMethod Back(ws As %String, id As %String, seconds As %Integer)
{
	Set h = $ZTimeStamp, s = ($Piece(h, ",", 1) * 86400) + ($Piece(h, ",", 2) \ 1) - seconds
	Set at = $ZDateTime((s \ 86400)_","_(s # 86400), 3, 1, 0)
	Set now = $ZDateTime($ZTimeStamp, 3, 1, 0)
	Do ##class(%SQL.Statement).%ExecDirect(, "UPDATE Contrast_Data.Handoff SET firstNotYetAt = ?, nextAttemptAt = ? WHERE workspaceId = ? AND id = ?", at, now, ws, id)
}

/// Makes the base workspace's hand-off <var>id</var> due now.
ClassMethod Due(id As %String)
{
	Do ##class(%SQL.Statement).%ExecDirect(, "UPDATE Contrast_Data.Handoff SET nextAttemptAt = ? WHERE workspaceId = 'base' AND id = ?", $ZDateTime($ZTimeStamp, 3, 1, 0), id)
}

// ---- Reading what happened ----

/// The warehouse location.
ClassMethod Location() As %String
{
	Quit ##class(Contrast.Setup).Setting("CONTRAST_LOCATION_ID")
}

/// The location's contrastHumidityAlert as the product's record holds it: "true", "false", or "" when not set.
ClassMethod Flag() As %String
{
	Set rs = ##class(%SQL.Statement).%ExecDirect(, "SELECT contrastHumidityAlert FROM SC_Data.Location WHERE uid = ?", ..Location())
	If 'rs.%Next() Quit ""
	Set value = rs.%GetData(1)
	Quit $Select(value = "": "", value: "true", 1: "false")
}

/// The id of the newest base hand-off of <var>kind</var> on object <var>objectId</var>.
ClassMethod HandoffOf(kind As %String, objectId As %String) As %String
{
	Quit ..Value("SELECT TOP 1 id FROM Contrast_Data.Handoff WHERE workspaceId = 'base' AND kind = ? AND objectId = ? ORDER BY ID DESC", kind, objectId)
}

/// A column of the base workspace's hand-off <var>id</var>.
ClassMethod Col(id As %String, column As %String) As %String
{
	Quit ##class(Contrast.Test.API).Column(column, "base", id)
}

/// A column of the hand-off <var>id</var> of workspace <var>ws</var>.
ClassMethod ColIn(ws As %String, id As %String, column As %String) As %String
{
	Quit ##class(Contrast.Test.API).Column(column, ws, id)
}

/// Whether <var>state</var> is <code>raising</code> or a state a humidity issue can reach from it.
ClassMethod RaisingOrLater(state As %String) As %Boolean
{
	Quit ",raising,analysing,awaiting_decision,deciding,decided,failed," [ (","_state_",")
}

/// The humidity issues of the base workspace's current generation that are not final, with their states.
ClassMethod OpenIssues() As %String
{
	Set out = "", rs = ##class(%SQL.Statement).%ExecDirect(, "SELECT d.id, d.state FROM Contrast_Data.DecisionIssue d, Contrast_Data.Workspace w WHERE w.id = 'base' AND d.workspaceId = 'base' AND d.generation = w.generation AND d.subjectKind = 'humidity' AND d.state NOT IN ('decided', 'cancelled', 'superseded')")
	While rs.%Next() { Set out = out_rs.%GetData(1)_" "_rs.%GetData(2)_"; " }
	Quit out
}

/// The rows of the base workspace in <var>table</var> that meet <var>where</var>.
ClassMethod Count(table As %String, where As %String, args...) As %Integer
{
	Quit +..Value("SELECT COUNT(*) FROM Contrast_Data."_table_" WHERE workspaceId = 'base' AND "_where, args...)
}

/// The base workspace's counts of decision issues, operations, hand-offs and audits, joined by spaces.
ClassMethod Counts() As %String
{
	Set out = ""
	For table = "DecisionIssue", "Operation", "Handoff", "AuditEvent" { Set out = out_..Count(table, "1 = 1")_" " }
	Quit out
}

ClassMethod BasePath() As %String
{
	Quit ##class(Contrast.Test.DecisionHandoffs).BasePath()
}

ClassMethod LastLogId() As %Integer
{
	Quit ##class(Contrast.Test.DecisionHandoffs).LastLogId()
}

ClassMethod Value(sql As %String, args...) As %String
{
	Set rs = ##class(%SQL.Statement).%ExecDirect(, sql, args...)
	If rs.%SQLCODE < 0 Quit "SQLCODE "_rs.%SQLCODE
	Quit $Select(rs.%Next(): rs.%GetData(1), 1: "")
}

ClassMethod NewCid() As %String
{
	Quit ..#CIDPREFIX_$ZConvert($System.Util.CreateGUID(), "L")
}

}
