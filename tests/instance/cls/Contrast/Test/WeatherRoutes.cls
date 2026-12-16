/// Instance tests of the two humidity routes through the gateway: the weather status, and Sam's choice on the humidity
/// decision.
/// <p>They run with <code>CONTRAST_TEST_MODE</code> 1 on an instance in F1's state: after its first start, with the
/// replay's damp spell and its humidity decision raised in the base workspace. The hand-off worker is held for each
/// test, so the rows a choice writes stay as it wrote them. Every test but <method>TestDecide</method> leaves the
/// decision as it found it, so they may run in any order; <method>TestDecide</method> makes the one choice the
/// decision takes, so it waits for the decision to ask for one and runs once on each fresh instance. Every figure is
/// read from the fixture file and the stored rows, never typed in.</p>
/// <p>The helpers that send requests through the gateway and read rows are those of
/// <class>Contrast.Test.Release</class>.</p>
Class Contrast.Test.WeatherRoutes Extends %UnitTest.TestCase
{

/// The workspace the tests work on: the base workspace, which the scenario friday names.
Parameter WS = "base";

/// A humidity decision id of the right form that no decision has.
Parameter NOSUCH = "dh-1-ex-fixture-2000010100";

/// The settings a test changes, put back after it.
Parameter SETTINGS = "CONTRAST_DEMO,CONTRAST_LOCK_WAIT_SECONDS,CONTRAST_WEATHER_SOURCE";

/// The demo's sentence for the decision.
Parameter READONLY = "Read only on the demo: this decision belongs to the installation, not to your demo session.";

/// How long a test waits for the raised decision to ask for a choice, in seconds.
Parameter AWAITSECONDS = 180;

/// Whether this test disabled the hand-off worker.
Property Held As %Boolean [ InitialExpression = 0 ];

/// The settings as they were before the test.
Property Saved As %List;

/// The status on F1: <code>200</code> answered <code>no-store</code> with no entity tag, the workspace's
/// <code>context</code> and, beside it, exactly what the status read model gives for the base workspace. On the replay
/// that is the fixture's 48 readings oldest first, its one damp spell with its hours and peak, the source's facts as the
/// file gives them with <code>readFrom</code> and <code>readAt</code>, the address and the time of the pass that read the
/// recording kept, its <code>expected</code> block and window, and the humidity decision of the spell. An unknown
/// query parameter is refused.
Method TestStatusOnF1()
{
	If '..InTestMode() Quit
	If '$$$AssertStatusOK(##class(Contrast.Weather.Fixture).Read(.file), "the fixture file is read") Quit
	Set status = ..Http("GET", "/weather/status", , , , .answer, .headers, .text)
	If '$$$AssertEquals(status, 200, "the status: "_..Text(answer)) Quit
	Do $$$AssertEquals($Get(headers("CACHE-CONTROL")), "no-store", "answered no-store")
	Do $$$AssertEquals($Data(headers("ETAG")), 0, "with no entity tag")
	Do $$$AssertEquals(answer.context.%ToJSON(), ##class(Contrast.Workspace).Context(..#WS).%ToJSON(), "the base workspace's context")
	If '$$$AssertStatusOK(##class(Contrast.Weather.Status).Read(..#WS, .model), "the read model is read") Quit
	Do answer.%Remove("context")
	Do $$$AssertEquals(answer.%ToJSON(), model.%ToJSON(), "and beside it exactly the read model's status")

	Set expected = file.expected.exposureEpisodes.%Get(0)
	Do $$$AssertEquals(answer.source_" "_answer.freshness_" "_answer.label, "fixture replay replay_labelled_fixture", "the replay, labelled")
	Do $$$AssertEquals(answer.readings.%Size(), file.readings.%Size(), "the fixture's "_file.readings.%Size()_" readings")
	Set first = answer.readings.%Get(0), last = answer.readings.%Get(answer.readings.%Size() - 1)
	Do $$$AssertEquals(first.observedAt, answer.fixtureWindow.shownFirst, "oldest first, from the first hour shown")
	Do $$$AssertEquals(last.observedAt, answer.fixtureWindow.shownLast, "to the last hour shown")
	Do $$$AssertEquals(last.observedAt_" "_last.relativeHumidity, answer.latestReading.observedAt_" "_answer.latestReading.relativeHumidity, "the last reading is the latest")
	If $$$AssertEquals(answer.%GetTypeOf("episode"), "object", "one damp spell") {
		Do $$$AssertEquals(answer.episode.exposureEpisodeId, expected.id, "the file's damp spell")
		Do $$$AssertEquals(answer.episode.hours, expected.hours, "of "_expected.hours_" hours")
		Do $$$AssertEquals(answer.episode.peak, expected.peakPct, "peak "_expected.peakPct)
	}
	Do $$$AssertEquals(answer.episodesInWindow, 1, "one damp spell in the window")
	// The source's facts are the file's, then where and when the readings shown were read: the recording kept by the
	// pass that stored them, its address (null for the package's own copy) and its time as an instant.
	Set facts = ##class(Contrast.Weather.Fixture).Facts(file)
	If $$$AssertTrue(##class(Contrast.Weather.Fixture).Kept(, .readFrom, .readAt), "the replay's recording is kept") {
		Do $$$AssertTrue((readAt '= "") && ($ZDateTimeH(readAt, 3, , , , , , , , , "") '= ""), "the recording has the time it was read ("_readAt_")")
		Do facts.%Set("readFrom", readFrom, $Select(readFrom = "": "null", 1: "string"))
		Do facts.%Set("readAt", $Select(readAt = "": "", 1: ##class(Contrast.Weather.Readings).Instant(readAt)), $Select(readAt = "": "null", 1: "string"))
	}
	Do $$$AssertEquals(answer.sourceFacts.%ToJSON(), facts.%ToJSON(), "the source's facts as the file gives them, with where and when they were read")
	Do $$$AssertEquals(answer.expected.%ToJSON(), file.expected.%ToJSON(), "the file's expected block, unchanged")
	Do $$$AssertEquals(answer.location.locationId, ##class(Contrast.Setup).Setting("CONTRAST_LOCATION_ID"), "the warehouse")
	Set id = ..DecisionId(expected.id)
	// The first start raises the spell's decision once the step that loads the replay and raises it has run. An
	// instance whose first start does not run that step yet has no decision to show, and the status must then show none.
	If id = "" {
		Do $$$AssertEquals(answer.%GetTypeOf("humidityDecision"), "null", "no decision is raised, so none is shown")
	} ElseIf $$$AssertEquals(answer.%GetTypeOf("humidityDecision"), "object", "the raised decision is shown") {
		Do $$$AssertEquals(answer.humidityDecision.decisionIssueId, id, "the base workspace's decision for the spell")
		Do $$$AssertEquals(answer.humidityDecision.readOnly, 0, "and it can be answered on a local install")
	}

	Set status = ..Http("GET", "/weather/status?hours=48", , , , .answer)
	Do $$$AssertEquals(status_" "_..Code(answer)_" "_..Field(answer), "400 bad_request hours", "an unknown query parameter is refused")
}

/// Only the source in use is shown: with the source switched off, the status has no reading, no damp spell, no source
/// facts and no replay block, though the replay's rows are still stored; switched back, the replay is shown again.
Method TestStatusSourceInUse()
{
	If '..InTestMode() Quit
	Set stored = ..Value("SELECT COUNT(*) FROM Contrast_Data.WeatherObservation WHERE source = 'fixture'")
	Do $$$AssertTrue(stored > 0, "the replay's readings are stored")
	Do ..PutSetting("CONTRAST_WEATHER_SOURCE", "off")
	Set status = ..Http("GET", "/weather/status", , , , .answer)
	Do ##class(Contrast.Test.API).RestoreSettings(..Saved)
	If $$$AssertEquals(status, 200, "the status with the source off: "_..Text(answer)) {
		Do $$$AssertEquals(answer.source_" "_answer.freshness, "off none", "the source off, with no freshness")
		Do $$$AssertEquals(answer.readings.%Size(), 0, "no reading")
		For name = "latestReading", "episode", "humidityDecision", "sourceFacts", "expected", "fixtureWindow", "label" {
			Do $$$AssertEquals(answer.%GetTypeOf(name), "null", name_" is null")
		}
		Do $$$AssertEquals(answer.episodesInWindow, 0, "no damp spell in the window")
	}
	Do $$$AssertEquals(..Value("SELECT COUNT(*) FROM Contrast_Data.WeatherObservation WHERE source = 'fixture'"), stored, "and the replay's rows are untouched")
	Set status = ..Http("GET", "/weather/status", , , , .answer)
	Do $$$AssertEquals(status_" "_$Select($IsObject(answer): answer.source_" "_answer.readings.%Size(), 1: ""), "200 fixture "_stored, "switched back, the replay is shown again")
}

/// On the demo the choice is refused first, whatever the request: <code>403 read_only</code> with the demo's sentence,
/// with or without the change marker and the key, and nothing is read or stored. Back on a local install, the same key
/// is not replayed: the request gets its own answer.
Method TestDecideReadOnlyOnDemo()
{
	If '..InTestMode() Quit
	Set key = ..NewKey(), path = ..Path(..#NOSUCH), keys = ..Keys(), audits = ..AllAudits()
	Do ..PutSetting("CONTRAST_DEMO", "1")
	Set status = ..Http("POST", path, {"optionId": "inspect"}, key, , .answer, .headers)
	Set plain = ..Http("POST", path, , , .bare, .bareAnswer)
	Set bare("X-Contrast-Request") = ""
	Set nothing = ..Http("POST", path, , , .bare, .nothingAnswer)
	Do ##class(Contrast.Test.API).RestoreSettings(..Saved)
	Do $$$AssertEquals(status_" "_..Code(answer), "403 read_only", "the choice on the demo")
	Do $$$AssertEquals($Select($IsObject(answer): answer.message, 1: ""), ..#READONLY, "with the demo's sentence")
	Do $$$AssertEquals(plain_" "_..Code(bareAnswer), "403 read_only", "with no key and no body")
	Do $$$AssertEquals(nothing_" "_..Code(nothingAnswer), "403 read_only", "and with no change marker either")
	Do $$$AssertEquals(..Keys()_" "_..AllAudits(), keys_" "_audits, "no key and no audit event were stored")
	Set status = ..Http("POST", path, {"optionId": "inspect"}, key, , .answer, .headers)
	Do $$$AssertEquals(status_" "_..Code(answer)_" "_$Get(headers("IDEMPOTENCY-REPLAYED")), "404 not_found ", "on a local install the same key gets its own answer")
}

/// The refusals of the path, the body and the headers, each <code>400</code> or <code>403</code> with one plain
/// sentence that names no id, and a decision the base workspace does not have, <code>404 not_found</code>. None is
/// stored for its key: the same key sent again is answered again, never replayed, and nothing is written.
Method TestDecideRefusals()
{
	If '..InTestMode() Quit
	Set keys = ..Keys(), audits = ..AllAudits(), handoffs = ..Handoffs()
	Set long = "", $Piece(long, "x", 502) = "", most = $Extract(long, 1, 500)
	Set shortage = ..Value("SELECT TOP 1 id FROM Contrast_Data.DecisionIssue WHERE workspaceId = ? AND subjectKind = 'shortage'", ..#WS)
	If shortage = "" Set shortage = "di-1-PART001-1-r1"
	// The bodies are kept as JSON text: a list holds no object.
	Set cases = $ListBuild(
		$ListBuild(..Path(shortage), {"optionId": "inspect"}.%ToJSON(), "400 bad_request decisionIssueId", "a shortage decision's id"),
		$ListBuild(..Path("ex-fixture-2026121103"), {"optionId": "inspect"}.%ToJSON(), "400 bad_request decisionIssueId", "an id that is no humidity decision's"),
		$ListBuild(..Path("dh-1-ex-foo-2026121103"), {"optionId": "inspect"}.%ToJSON(), "400 bad_request decisionIssueId", "a humidity decision's form with a source there is not"),
		$ListBuild(..Path(..#NOSUCH), {"optionId": "inspect"}.%ToJSON(), "404 not_found ", "a humidity decision the base workspace does not have"),
		$ListBuild(..Path(..#NOSUCH), {"optionId": "inspect", "comment": (most)}.%ToJSON(), "404 not_found ", "a comment of exactly 500 characters passes the body's checks"),
		$ListBuild(..Path(..#NOSUCH), {"optionId": "inspect", "comment": (long)}.%ToJSON(), "400 bad_request comment", "a comment over 500 characters"),
		$ListBuild(..Path(..#NOSUCH), {"optionId": "wait"}.%ToJSON(), "400 bad_request optionId", "an option the decision does not have"),
		$ListBuild(..Path(..#NOSUCH), {"comment": "no option"}.%ToJSON(), "400 bad_request optionId", "no option"),
		$ListBuild(..Path(..#NOSUCH), {"optionId": "inspect", "evidenceRevision": 1}.%ToJSON(), "400 bad_request evidenceRevision", "a field the route does not take"),
		$ListBuild(..Path(..#NOSUCH), "{"""":1,""unexpected"":2,""optionId"":""inspect""}", "400 bad_request ", "a field with an empty name, before one the route does not take"),
		$ListBuild(..Path(..#NOSUCH)_"?hours=1", {"optionId": "inspect"}.%ToJSON(), "400 bad_request hours", "a query parameter the route does not take"))
	For i = 1:1:$ListLength(cases) {
		Set case = $List(cases, i), key = ..NewKey()
		Set status = ..Http("POST", $List(case, 1), $List(case, 2), key, , .answer)
		Set first = status_" "_..Code(answer)_" "_..Field(answer)
		Do $$$AssertEquals(first, $List(case, 3), $List(case, 4))
		Do ..AssertSentence(answer, $List(case, 4))
		Set status = ..Http("POST", $List(case, 1), $List(case, 2), key, , .again, .headers)
		Do $$$AssertEquals(status_" "_..Code(again)_" "_..Field(again)_" "_$Get(headers("IDEMPOTENCY-REPLAYED")), $List(case, 3)_" ", "sent again with its key: answered again, not replayed")
	}
	Set status = ..Http("POST", ..Path(..#NOSUCH), {"optionId": "inspect"}, , , .answer)
	Do $$$AssertEquals(status_" "_..Code(answer), "400 idempotency_key_required", "no key")
	Set extra("X-Contrast-Request") = ""
	Set status = ..Http("POST", ..Path(..#NOSUCH), {"optionId": "inspect"}, ..NewKey(), .extra, .answer)
	Do $$$AssertEquals(status_" "_..Code(answer), "403 csrf", "no change marker")
	Do $$$AssertEquals(..Keys()_" "_..AllAudits()_" "_..Handoffs(), keys_" "_audits_" "_handoffs, "no key, audit event or hand-off was stored")
}

/// The checks made under the lock on a decision the base workspace has. One in any state but asking for a choice or
/// already decided answers <code>409 invalid_state</code> naming its state; one of an earlier generation answers
/// <code>409 generation_ended</code> naming the current generation, though it still asks for a choice. Neither is
/// stored for its key: the same key sent again is answered again, never replayed. Nothing is written, and the decision
/// keeps its state. The decisions tested are made for the test, for a damp spell the replay does not have, and removed
/// after it.
Method TestDecideRowChecks()
{
	If '..InTestMode() Quit
	Set generation = ..Value("SELECT generation FROM Contrast_Data.Workspace WHERE id = ?", ..#WS)
	If '$$$AssertTrue(generation > 0, "the base workspace's generation is "_generation) Quit
	Set keys = ..Keys(), audits = ..AllAudits(), handoffs = ..Handoffs()

	Set id = ..MakeRow(generation, "raising")
	If '$$$AssertTrue(id '= "", "a humidity decision of this generation made for the test") Quit
	For state = "raising", "analysing", "superseded", "cancelled", "failed" {
		Do ..Exec("UPDATE Contrast_Data.DecisionIssue SET state = ? WHERE workspaceId = ? AND id = ?", state, ..#WS, id)
		Set key = ..NewKey()
		For try = 1, 2 {
			Set status = ..Http("POST", ..Path(id), {"optionId": "inspect"}, key, , .answer, .headers)
			Do $$$AssertEquals(status_" "_..Code(answer)_" "_..Details(answer)_" "_$Get(headers("IDEMPOTENCY-REPLAYED")), "409 invalid_state "_{"state": (state)}.%ToJSON()_" ", "a decision "_state_$Select(try = 1: ", naming its state", 1: ", sent again with its key: answered again, not replayed"))
		}
		Do ..AssertSentence(answer, "the answer for a decision "_state)
		Do $$$AssertEquals(..Row(id, "state")_" "_..Row(id, "selectedOption"), state_" ", "and the decision is still "_state_" with no choice")
	}
	Do ..DropRow(id)

	Set id = ..MakeRow(generation - 1, "awaiting_decision")
	If '$$$AssertTrue(id '= "", "a humidity decision of the generation before made for the test") Quit
	Set key = ..NewKey(), current = {"currentGeneration": (+generation)}.%ToJSON()
	For try = 1, 2 {
		Set status = ..Http("POST", ..Path(id), {"optionId": "inspect"}, key, , .answer, .headers)
		Do $$$AssertEquals(status_" "_..Code(answer)_" "_..Details(answer)_" "_$Get(headers("IDEMPOTENCY-REPLAYED")), "409 generation_ended "_current_" ", "a decision of the generation before"_$Select(try = 1: ", naming the current one", 1: ", sent again with its key: answered again, not replayed"))
	}
	Do ..AssertSentence(answer, "the answer for a decision of the generation before")
	Do $$$AssertEquals(..Row(id, "state")_" "_..Row(id, "selectedOption"), "awaiting_decision ", "and the decision still asks for a choice")
	Do ..DropRow(id)

	Do $$$AssertEquals(..Keys()_" "_..AllAudits()_" "_..Handoffs(), keys_" "_audits_" "_handoffs, "no key, audit event or hand-off was stored")
}

/// A request that finds the workspace lock held by another process answers <code>503 workspace_busy</code> with
/// <code>Retry-After: 1</code>, which is not stored: the same key, once the lock is free, gets its own answer.
Method TestDecideBusy()
{
	If '..InTestMode() Quit
	Do ..PutSetting("CONTRAST_LOCK_WAIT_SECONDS", 1)
	Set key = ..NewKey(), keys = ..Keys()
	If '$$$AssertStatusOK(##class(Contrast.Workspace).TestPause(..#WS, 4), "another process holds the workspace lock") Quit
	Set status = ..Http("POST", ..Path(..#NOSUCH), {"optionId": "dismiss"}, key, , .answer, .headers)
	Do $$$AssertEquals(status_" "_..Code(answer)_" "_$Get(headers("RETRY-AFTER")), "503 workspace_busy 1", "a request while the lock is held")
	Do ..AssertSentence(answer, "the busy answer")
	Do ..AwaitFree(10)
	Set status = ..Http("POST", ..Path(..#NOSUCH), {"optionId": "dismiss"}, key, , .answer, .headers)
	Do $$$AssertEquals(status_" "_..Code(answer)_" "_$Get(headers("IDEMPOTENCY-REPLAYED")), "404 not_found ", "the same key once the lock is free: its own answer, not the busy one")
	Do $$$AssertEquals(..Keys(), keys, "no key was stored")
}

/// The choice, once the raised decision asks for one: <code>202</code> with the decision's operation and its
/// <code>Location</code>, the row <code>deciding</code> with the option, the comment, <code>local</code> and
/// <code>panel</code>, one <code>decision_recorded</code> audit event and one <code>decision_complete</code> hand-off.
/// The same key sent again gets the same answer, marked replayed, and nothing more is written; so does the same key
/// while the production is stopped, when a new key answers <code>503 production_stopped</code>, which is not stored. Once
/// the production runs, that key answers <code>409 already_decided</code>, also not stored, and the status shows the
/// choice.
Method TestDecide()
{
	If '..InTestMode() Quit
	Set episodeId = ..Episode()
	Set id = ..AwaitDecision(episodeId, ..#AWAITSECONDS)
	If '$$$AssertTrue(id '= "", "the raised humidity decision of "_episodeId_" asks for a choice within "_..#AWAITSECONDS_" s") Quit
	Set path = ..Path(id), key = ..NewKey(), comment = "Dock team checks the damp pallets first."
	Set revision = ..Value("SELECT revision FROM Contrast_Data.Workspace WHERE id = ?", ..#WS)
	Set status = ..Http("POST", path, {"optionId": "inspect", "comment": (comment)}, key, , .answer, .headers, .text)
	If '$$$AssertEquals(status, 202, "the choice: "_..Text(answer)) Quit
	Set operation = answer.operation
	Do $$$AssertEquals(operation.kind_" "_operation.subject.type_" "_operation.subject.id_" "_operation.step, "decision decision_issue "_id_" deciding", "the decision's operation, deciding")
	Do $$$AssertEquals($Get(headers("LOCATION")), "/contrast/api/v1/operations/"_operation.operationId, "its Location")
	Do $$$AssertEquals(answer.context.%ToJSON(), ##class(Contrast.Workspace).Context(..#WS).%ToJSON(), "with the workspace's context")
	Do $$$AssertEquals(..Row(id, "state")_" "_..Row(id, "selectedOption")_" "_..Row(id, "decidedBy")_" "_..Row(id, "choiceSource"), "deciding inspect local panel", "the row records the choice")
	Do $$$AssertEquals(..Row(id, "comment"), comment, "with its comment")
	Do $$$AssertTrue(..Row(id, "decidedAt") '= "", "and when it was made")
	Do $$$AssertEquals(..Value("SELECT revision FROM Contrast_Data.Workspace WHERE id = ?", ..#WS), revision + 1, "the workspace's revision moves once")
	Do $$$AssertEquals(..Audits("decision_recorded", id)_" "_..Handoffs(id), "1 1", "one decision recorded, one hand-off to tell the product")
	Do $$$AssertEquals(..Value("SELECT COUNT(*) FROM Contrast_Data.RequestKey WHERE workspaceId = ? AND ""key"" = ? AND httpStatus = 202", ..#WS, key), 1, "the 202 is stored for its key")

	Set status = ..Http("POST", path, {"optionId": "inspect", "comment": (comment)}, key, , .again, .headers, .replayed)
	Do $$$AssertEquals(status_" "_$Get(headers("IDEMPOTENCY-REPLAYED")), "202 true", "the same key again: replayed")
	Do $$$AssertEquals(replayed, text, "with the first body")
	Do $$$AssertEquals($Get(headers("LOCATION")), "/contrast/api/v1/operations/"_operation.operationId, "and the first Location")
	Do $$$AssertEquals(..Audits("decision_recorded", id)_" "_..Handoffs(id), "1 1", "and still one decision")

	Set otherKey = ..NewKey()
	Do ##class(Ens.Director).GetProductionStatus(.production, .running)
	If '$$$AssertEquals(running, 1, "the production runs before it is stopped") Quit
	Do $$$AssertStatusOK(##class(Ens.Director).StopProduction(60), "the production stops")
	Do $$$AssertTrue(..AwaitRunning(0, 20), "the readiness answer shows it stopped")
	Set status = ..Http("POST", path, {"optionId": "inspect", "comment": (comment)}, key, , .again, .headers, .whileStopped)
	Set stopped = status_" "_$Get(headers("IDEMPOTENCY-REPLAYED"))_" "_$Get(headers("LOCATION"))
	Set status = ..Http("POST", path, {"optionId": "dismiss"}, otherKey, , .answer)
	Set refusal = status_" "_..Code(answer)
	Do $$$AssertStatusOK(##class(Ens.Director).StartProduction(production), "the production starts again")
	Do $$$AssertTrue(..AwaitRunning(1, 60), "and the readiness answer shows it running")
	Do $$$AssertEquals(stopped, "202 true /contrast/api/v1/operations/"_operation.operationId, "while the production is stopped: the stored 202, replayed, with the first Location")
	Do $$$AssertEquals(whileStopped, text, "with the first body")
	Do $$$AssertEquals(refusal, "503 production_stopped", "a new key while the production is stopped is refused")

	Set status = ..Http("POST", path, {"optionId": "dismiss"}, otherKey, , .answer, .headers)
	Do $$$AssertEquals(status_" "_..Code(answer)_" "_$Get(headers("IDEMPOTENCY-REPLAYED")), "409 already_decided ", "that key once the production runs: already decided, the refusal was not stored")
	Do ..AssertSentence(answer, "the already decided answer")
	Set status = ..Http("POST", path, {"optionId": "dismiss"}, otherKey, , .answer, .headers)
	Do $$$AssertEquals(status_" "_..Code(answer)_" "_$Get(headers("IDEMPOTENCY-REPLAYED")), "409 already_decided ", "and again: answered again, not replayed")
	Do $$$AssertEquals(..Audits("decision_recorded", id)_" "_..Handoffs(id)_" "_..Row(id, "selectedOption"), "1 1 inspect", "one decision, the first choice kept")

	Set status = ..Http("GET", "/weather/status", , , , .answer)
	If $$$AssertEquals(status, 200, "the status after the choice") {
		Set decision = answer.humidityDecision
		Do $$$AssertEquals(decision.decisionIssueId_" "_decision.state, id_" deciding", "shows the decision deciding")
		Do $$$AssertEquals(decision.chosen.optionId_" "_decision.chosen.choiceSource_" "_decision.chosen.comment, "inspect panel "_comment, "with the choice made on the panel")
	}
}

// Helpers

/// The path of the choice on decision <var>id</var>.
ClassMethod Path(id As %String) As %String
{
	Quit "/weather/decisions/"_id_"/decide"
}

/// The id of the replay's damp spell, from the fixture file.
ClassMethod Episode() As %String
{
	Set sc = ##class(Contrast.Weather.Fixture).Read(.file)
	If $$$ISERR(sc) Quit ""
	Quit file.expected.exposureEpisodes.%Get(0).id
}

/// The id of the base workspace's humidity decision for <var>episodeId</var> in its current generation, or "".
ClassMethod DecisionId(episodeId As %String) As %String
{
	Quit ..Value("SELECT TOP 1 d.id FROM Contrast_Data.DecisionIssue d JOIN Contrast_Data.Workspace w ON w.id = d.workspaceId AND w.generation = d.generation WHERE d.workspaceId = ? AND d.subjectKind = 'humidity' AND d.episodeId = ? ORDER BY d.raisedAt DESC", ..#WS, episodeId)
}

/// Waits up to <var>seconds</var> for the base workspace's humidity decision for <var>episodeId</var> to be
/// <code>awaiting_decision</code>, as the analysis process leaves it once its task is made; its id once it is, else "".
ClassMethod AwaitDecision(episodeId As %String, seconds As %Integer) As %String
{
	For try = 0:1:seconds {
		Set id = ..DecisionId(episodeId)
		If (id '= "") && (..Row(id, "state") = "awaiting_decision") Quit
		Set id = ""
		Hang 1
	}
	Quit id
}

/// Waits up to <var>seconds</var> until the workspace lock is free.
ClassMethod AwaitFree(seconds As %Integer)
{
	For try = 0:1:seconds {
		Lock +^Contrast.Lock(..#WS):1
		If $Test Lock -^Contrast.Lock(..#WS) Quit
	}
}

/// A column of a decision issue of the base workspace.
ClassMethod Row(id As %String, column As %String) As %String
{
	Quit ..Value("SELECT "_column_" FROM Contrast_Data.DecisionIssue WHERE workspaceId = ? AND id = ?", ..#WS, id)
}

/// The spell the decisions made for a test are for, which the replay does not have.
Parameter TESTEPISODE = "ex-fixture-2000010101";

/// Makes a humidity decision of the base workspace for a test, of generation <var>generation</var> in state
/// <var>state</var>, filled as a raised decision is; its id, or "" when it could not be saved.
ClassMethod MakeRow(generation As %Integer, state As %String) As %String
{
	Set id = "dh-"_generation_"-"_..#TESTEPISODE
	Do ..DropRow(id)
	Set row = ##class(Contrast.Data.DecisionIssue).%New()
	Set row.workspaceId = ..#WS, row.generation = generation, row.id = id
	Set row.subjectKind = "humidity", row.episodeId = ..#TESTEPISODE, row.evidenceRevision = 1
	Set row.route = "kpi", row.simulated = 0, row.state = state
	Set row.decisionDigest = $Translate($Justify("", 64), " ", "0"), row.legalOptions = "A,B", row.rulesPick = "inspect"
	Set row.raisedAt = $ZDateTime($ZTimeStamp, 3, 1, 3), row.correlationId = "test-decide-row-checks"
	Quit $Select($$$ISOK(row.%Save()): id, 1: "")
}

/// Removes the decisions made for a test: <var>id</var>, or every one of the test's spell.
ClassMethod DropRow(id As %String = "")
{
	If id '= "" Do ..Exec("DELETE FROM Contrast_Data.DecisionIssue WHERE workspaceId = ? AND id = ?", ..#WS, id) Quit
	Do ..Exec("DELETE FROM Contrast_Data.DecisionIssue WHERE workspaceId = ? AND episodeId = ?", ..#WS, ..#TESTEPISODE)
}

/// A refusal's <code>details</code> as JSON text, or "".
ClassMethod Details(answer) As %String
{
	Quit $Select($IsObject(answer) && $IsObject(answer.details): answer.details.%ToJSON(), 1: "")
}

/// The number of <code>decision_complete</code> hand-offs of the base workspace, or of one decision issue.
ClassMethod Handoffs(id As %String = "") As %Integer
{
	If id = "" Quit ..Value("SELECT COUNT(*) FROM Contrast_Data.Handoff WHERE workspaceId = ? AND kind = 'decision_complete'", ..#WS)
	Quit ..Value("SELECT COUNT(*) FROM Contrast_Data.Handoff WHERE workspaceId = ? AND kind = 'decision_complete' AND objectId = ?", ..#WS, id)
}

/// The number of stored request keys of the base workspace.
ClassMethod Keys() As %Integer
{
	Quit ..Value("SELECT COUNT(*) FROM Contrast_Data.RequestKey WHERE workspaceId = ?", ..#WS)
}

/// The field a <code>bad_request</code> answer names, or "".
ClassMethod Field(answer) As %String
{
	Quit $Select($IsObject(answer) && $IsObject(answer.details) && (answer.details.%GetTypeOf("field") = "string"): answer.details.field, 1: "")
}

/// Checks that a refusal's sentence can be shown as it is: one sentence, ending in a full stop, with no id and no class
/// name in it.
Method AssertSentence(answer, what As %String)
{
	Set message = $Select($IsObject(answer) && (answer.%GetTypeOf("message") = "string"): answer.message, 1: "")
	Do $$$AssertTrue((message '= "") && ($Extract(message, *) = ".") && ($Length(message, ". ") = 1), what_": one sentence: "_message)
	Do $$$AssertNotTrue($Match(message, ".*(dh-|di-|ex-|Contrast\.|%).*"), what_": no id or class name in it")
}

ClassMethod AllAudits() As %Integer
{
	Quit ..Value("SELECT COUNT(*) FROM Contrast_Data.AuditEvent WHERE workspaceId = ?", ..#WS)
}

ClassMethod Audits(type As %String, objectId As %String = "") As %Integer
{
	Quit ##class(Contrast.Test.Release).Audits(type, objectId)
}

ClassMethod AwaitRunning(running As %Boolean, seconds As %Integer) As %Boolean
{
	Quit ##class(Contrast.Test.ReleaseRoutes).AwaitRunning(running, seconds)
}

ClassMethod PutSetting(name As %String, value As %String)
{
	Do ##class(Contrast.Test.API).PutSetting(name, value)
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
	Do ##class(Contrast.Test.Release).Ready("data,python,plan", 30, .failing)
	Quit $$$OK
}

/// After each test: the production started again if a test left it stopped, the settings put back and the worker let
/// go.
Method OnAfterOneTest(testname As %String) As %Status
{
	Try {
		Do ##class(Ens.Director).GetProductionStatus(.production, .state)
		If $Get(production) = "" Set production = $Parameter("Contrast.Stage.ProductLoop", "PRODUCTION")
		If $Get(state) '= 1 Do ##class(Ens.Director).StartProduction(production)
	} Catch {
	}
	Try {
		Do ..DropRow()
	} Catch {
	}
	Do ##class(Contrast.Test.API).RestoreSettings(..Saved)
	Do ##class(Contrast.Test.Release).ReleaseWorker(..Held)
	Quit $$$OK
}

}
