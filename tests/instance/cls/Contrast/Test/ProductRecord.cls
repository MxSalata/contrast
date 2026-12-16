/// Tests of the product's record of a decision issue (<class>Contrast.API.ProductRecord</class>): what it answers in
/// each state of the decision issue, from rows planted here that are never saved; which decision issue a request
/// names, on rows saved here; the fields copied from the product's answer and no others; the base workspace's first
/// shortage decision issue read from the product itself; the bound of 5 seconds on the issue read, with the test hook
/// <method>Contrast.Product.Issues.TestDelay</method> and against a server that never answers; and the reads holding
/// no lock, neither the issue read nor the task read, while another process holds the task.
/// <p>They need <code>CONTRAST_TEST_MODE</code> 1 for the test hook, which each test sets for its own process only.
/// Planted and saved rows belong to the workspace <parameter>WS</parameter>, which has no row of its own, and every
/// row, kept read and task they plant is removed at the end. <method>TestReadFromProduct</method> reads the base
/// workspace's issue as the start raised it and changes nothing of it but the kept read, which it removes.
/// <method>TestSilentProduct</method> points the product's address at a server of its own that never answers for
/// about 8 seconds, for the whole instance, and puts it back.</p>
Class Contrast.Test.ProductRecord Extends %UnitTest.TestCase
{

/// The workspace of the planted rows.
Parameter WS = "contrast-test-record";

/// A uid the product does not hold.
Parameter NOSUCHUID = "CONTRAST-TEST-RECORD-NO-SUCH-ISSUE";

/// The delay that holds every issue read past its bound, in seconds.
Parameter LONGDELAY = 30;

/// The longest each step of the read of the base workspace's issue waits for what it needs, in seconds.
Parameter READWAIT = 240;

/// The first of the two ports, inside the instance, of the servers that never answer.
Parameter SILENTPORT = 54771;

/// A simulated issue, and an issue the product does not hold yet, make no call: the answer comes at once, with every
/// product field null, although every issue read would wait <parameter>LONGDELAY</parameter> seconds.
Method TestNoCall()
{
	Do ..Clean()
	Try {
		Do $$$AssertStatusOK(##class(Contrast.Product.Issues).TestDelay(..#LONGDELAY, $Job), "every issue read of this process is held back")
		Set row = ..Planted(1, "awaiting_decision", "CONTRAST-TEST-RECORD-SIMULATED", 1, "17")
		Set started = $ZHorolog, record = ##class(Contrast.API.ProductRecord).Record(row)
		Do $$$AssertTrue(($ZHorolog - started) < 1, "a simulated issue is answered at once")
		Do $$$AssertEquals(..Shape(record), "di-1-PART001-1-r1 awaiting_decision simulated=1 uid= answered=0 readAt= last= issue= analysis= task=", "with simulated true and every product field null")

		Set row = ..Planted(2, "raising", "")
		Set started = $ZHorolog, record = ##class(Contrast.API.ProductRecord).Record(row)
		Do $$$AssertTrue(($ZHorolog - started) < 1, "an issue with no product uid is answered at once")
		Do $$$AssertEquals(..Shape(record), "di-1-PART001-1-r2 raising simulated=0 uid= answered=0 readAt= last= issue= analysis= task=", "with no uid and nothing read")
		Do $$$AssertEquals(record.%GetTypeOf("productIssueUid")_" "_record.%GetTypeOf("issue")_" "_record.%GetTypeOf("simulated"), "null null boolean", "null, not empty text")
	} Catch ex {
		Do $$$AssertFailure("the test threw: "_ex.DisplayString())
	}
	Do ..Clean()
}

/// Every state of a decision issue, each with the read the product would hold for it, kept a second ago: the record
/// answers our state and the kept read, with no call (every issue read is held back), the options' letters and the
/// recommended one, the action taken once there is one, and the issue's resolution once it is closed.
Method TestStates()
{
	Do ..Clean()
	Try {
		Do $$$AssertStatusOK(##class(Contrast.Product.Issues).TestDelay(..#LONGDELAY, $Job), "every issue read of this process is held back")
		// state, issue status, resolution type, note, analysis status, action taken
		Set cases = $ListBuild(
			$ListBuild("raising", "open", "", "", "", ""),
			$ListBuild("analysing", "open", "", "", "created", ""),
			$ListBuild("awaiting_decision", "workflow", "", "", "workflow", ""),
			$ListBuild("deciding", "workflow action triggered", "", "", "workflow", "A"),
			$ListBuild("decided", "closed", "bpl", "Contrast: ask_dock", "completed", "A"),
			$ListBuild("superseded", "closed", "manual", "Contrast: superseded by r2", "cancelled", ""),
			$ListBuild("cancelled", "closed", "manual", "Contrast: resolved", "cancelled", ""),
			$ListBuild("failed", "workflow action error", "", "", "workflow", ""))
		For i = 1:1:$ListLength(cases) {
			Set case = $List(cases, i), state = $List(case, 1), uid = "CONTRAST-TEST-RECORD-"_i
			Set row = ..Planted(i, state, uid)
			Set readAt = ..Kept(row, 1, $List(case, 2), $List(case, 3), $List(case, 4), $List(case, 5), $List(case, 6))
			Set started = $ZHorolog, record = ##class(Contrast.API.ProductRecord).Record(row), took = $ZHorolog - started
			Do $$$AssertTrue(took < 1, state_": answered from the kept read, with no call")
			Do $$$AssertEquals(record.state_" "_record.answered_" "_record.readAt_" "_record.lastAnsweredAt, state_" 1 "_readAt_" "_readAt, state_": our state, answered, read at the kept read's time")
			Do $$$AssertEquals(record.productIssueUid_" "_record.issue.uid_" "_record.issue.status, uid_" "_uid_" "_$List(case, 2), state_": the product's uid and the issue's status")
			Do $$$AssertEquals(..Text(record.issue, "resolutionType")_"|"_..Text(record.issue, "resolutionNote"), $List(case, 3)_"|"_$List(case, 4), state_": the issue's resolution, null while it is open")
			If $List(case, 5) = "" {
				Do $$$AssertEquals(record.%GetTypeOf("analysis"), "null", state_": no analysis yet")
				Continue
			}
			Do $$$AssertEquals(record.analysis.status, $List(case, 5), state_": the analysis's status")
			Do $$$AssertEquals(..Options(record.analysis), "A* B C", state_": options A, B and C, A recommended")
			Do $$$AssertEquals(..Text(record.analysis, "actionTaken"), $List(case, 6), state_": the action taken, null before the choice")
			Do $$$AssertEquals(record.%GetTypeOf("task"), "null", state_": a task id that names no task gives no task")
		}
	} Catch ex {
		Do $$$AssertFailure("the test threw: "_ex.DisplayString())
	}
	Do ..Clean()
}

/// Only the fields the record names are copied from the product's answer, under the API's names: the product's issue
/// as it read after a decision, with three fields of its own added that the record must leave out.
Method TestFields()
{
	Set answer = {"ID":"9","uid":"U-1","triggerType":"KPI","triggerObjectId":"ContrastDecisionRequired","impactedObjectType":"Product","impactedObjectId":"PART001","processName":"Contrast.BP.ShortageAnalysis","severity":4,"urgency":"4","status":"closed","resolutionType":"bpl","resolutionNote":"Contrast: ask_dock (cid c-1)","internalNote":"x","latestAnalysis":{"issueId":9,"runSequence":1,"processName":"Contrast.BP.ShortageAnalysis","severity":4,"urgency":4,"rootCauseAnalysis":"Candy canes short: 3 due now blocked.","impactAnalysis":"249 orders blocked; 532 units short.","actionTaken":"A","recommendation":"Ask the dock","workflowId":"4","status":"completed","resolution":"workflowAction","tSessionId":12,"scenarios":[{"optionNumber":"A","optionName":"Ask the dock","description":"Ask the dock.","supportingData":"ask_dock","recommended":1},{"optionNumber":"B","optionName":"Chase the supplier","description":"Chase.","supportingData":"chase_supplier","recommended":0}]}}
	Set issue = ##class(Contrast.API.ProductRecord).IssueView(answer)
	Do $$$AssertEquals(issue.%ToJSON(), "{""uid"":""U-1"",""status"":""closed"",""resolutionType"":""bpl"",""resolutionNote"":""Contrast: ask_dock (cid c-1)"",""triggerType"":""KPI"",""triggerObjectId"":""ContrastDecisionRequired"",""impactedObjectType"":""Product"",""impactedObjectId"":""PART001"",""processName"":""Contrast.BP.ShortageAnalysis"",""severity"":4,""urgency"":4}", "the issue's eleven fields, in order, numbers as numbers, and nothing else")
	Set analysis = ##class(Contrast.API.ProductRecord).AnalysisView(answer.latestAnalysis)
	Do $$$AssertEquals(analysis.%ToJSON(), "{""status"":""completed"",""severity"":4,""urgency"":4,""rootCause"":""Candy canes short: 3 due now blocked."",""impact"":""249 orders blocked; 532 units short."",""recommendation"":""Ask the dock"",""options"":[{""letter"":""A"",""name"":""Ask the dock"",""description"":""Ask the dock."",""recommended"":true},{""letter"":""B"",""name"":""Chase the supplier"",""description"":""Chase."",""recommended"":false}],""actionTaken"":""A"",""resolution"":""workflowAction"",""workflowTaskId"":""4""}", "the analysis under the API's names, and nothing else")
	Set open = ##class(Contrast.API.ProductRecord).AnalysisView({"status":"created","severity":"high"})
	Do $$$AssertEquals(open.%ToJSON(), "{""status"":""created"",""severity"":null,""urgency"":null,""rootCause"":null,""impact"":null,""recommendation"":null,""options"":[],""actionTaken"":null,""resolution"":null,""workflowTaskId"":null}", "an analysis not written yet: every missing field null, no options")
	Do $$$AssertEquals(##class(Contrast.API.ProductRecord).AnalysisView(""), "", "no analysis at all")
}

/// The base workspace's first shortage decision issue, read from the product while it waits for the planner's choice:
/// the issue in workflow, its analysis with the options of its legal choices, and the task in the decision role, open
/// with no action. A second read within 5 seconds is answered from the first, with the same time.
/// <p>It waits for what the read needs, in order, each for at most <parameter>READWAIT</parameter> seconds: the issue
/// of the workspace's current generation raised in the product and waiting for the planner's choice, read from our
/// own table only; then the product's analysis record of it ended, read from the product's table; and only then the
/// product's issue read, at most every 5 seconds, until the product gives the issue in workflow (its route reads an
/// issue as workflow only from the full minute after its analysis). The product is never read while it records the
/// analysis, since a read of the issue at that moment can make the record fail on the issue's lock. A wait that ends
/// short says which step it stopped at and what the raise's hand-off and the analysis record read then.</p>
Method TestReadFromProduct()
{
	Try {
		Do $$$AssertStatusOK(##class(Contrast.Product.Issues).TestDelay(0), "no delay")
		Set generation = ##class(Contrast.Data.Workspace).KeyIdxOpen("base", 0).generation
		Set sql = "SELECT TOP 1 id FROM Contrast_Data.DecisionIssue WHERE workspaceId = 'base' AND generation = ? AND subjectKind = 'shortage' AND simulated = 0 ORDER BY raisedAt, id"
		Set deadline = $ZHorolog + ..#READWAIT, id = ""
		While (id = "") && ($ZHorolog < deadline) {
			Set rs = ##class(%SQL.Statement).%ExecDirect(, sql, generation)
			If rs.%Next() { Set id = rs.id } Else { Hang 1 }
		}
		Quit:'$$$AssertNotEquals(id, "", "the base workspace's generation "_generation_" has a shortage decision issue")
		Set row = ..AwaitChoice(id)
		Quit:'$$$AssertTrue($IsObject(row) && (row.state = "awaiting_decision") && (row.productIssueUid '= "") && (row.workflowTaskId '= ""), "the base workspace's first shortage decision issue "_id_" waits for the planner's choice ("_..Waited(id)_")")
		Set analysis = ..AwaitAnalysisEnd(row.productIssueUid)
		Quit:'$$$AssertTrue((analysis '= "") && '$ListFind($ListBuild("created", "in progress", "running custom bp", "awaiting sam run", "running sam"), analysis), "the product's analysis record of "_id_" has ended ("_..Waited(id)_")")
		Set deadline = $ZHorolog + ..#READWAIT, record = "", ready = 0
		While 'ready && ($ZHorolog < deadline) {
			Kill ^Contrast.ProductRecord("base", row.generation, row.id)
			Set record = ##class(Contrast.API.ProductRecord).Record(row, "c-test-record")
			Set ready = $IsObject(record.issue) && (record.issue.status = "workflow") && $IsObject(record.analysis)
			Hang:'ready 5
		}
		Quit:'$$$AssertTrue(ready, "the product reads it in workflow, with its analysis ("_..Waited(id)_"; the issue read "_$Select($IsObject(record) && $IsObject(record.issue): record.issue.status, 1: "nothing")_")")
		Kill row
		Set row = ##class(Contrast.Data.DecisionIssue).KeyIdxOpen("base", id, 0)
		Do $$$AssertEquals(record.decisionIssueId_" "_record.state_" "_record.simulated_" "_record.productIssueUid, row.id_" awaiting_decision 0 "_row.productIssueUid, "our row's id, state and uid")
		Do $$$AssertEquals(record.answered, 1, "the product answered")
		Do $$$AssertTrue(record.readAt?4N1"-"2N1"-"2N1"T"2N1":"2N1":"2N1"Z", "read now: "_record.readAt)
		Do $$$AssertEquals(record.lastAnsweredAt, record.readAt, "the last answer is this one")
		Do $$$AssertEquals(record.issue.uid_" "_record.issue.status_" "_record.issue.impactedObjectId, row.productIssueUid_" workflow "_$Piece(row.episodeId, "-", 3), "the issue in workflow, for the episode's part")
		Do $$$AssertEquals(record.issue.%GetTypeOf("resolutionType"), "null", "with no resolution yet")
		Do $$$AssertEquals(record.analysis.status_" "_record.analysis.workflowTaskId, "workflow "_row.workflowTaskId, "the analysis in workflow, naming the row's task")
		Do $$$AssertEquals($Translate(..Options(record.analysis), "* "), $Translate(row.legalOptions, ","), "an option for each legal choice: "_..Options(record.analysis))
		Do $$$AssertEquals($Length(..Options(record.analysis), "*"), 2, "one of them recommended")
		Do $$$AssertTrue((record.analysis.rootCause '= "") && (record.analysis.impact '= "") && (record.analysis.recommendation '= ""), "its root cause, impact and recommendation as stored")
		Do $$$AssertEquals(record.analysis.%GetTypeOf("actionTaken"), "null", "no action taken yet")
		Do $$$AssertEquals(record.task.workflowTaskId_" "_record.task.role, row.workflowTaskId_" ContrastDecisions", "the decision task in the decisions role")
		Do $$$AssertTrue($ListFind($ListBuild("Unassigned", "Assigned"), record.task.status), "open: "_record.task.status)
		Do $$$AssertEquals(record.task.%GetTypeOf("action"), "null", "with no action")
		Do $$$AssertTrue($Data(^Contrast.ProductRecord("base", row.generation, row.id)) # 2, "the read is kept")
		Do $$$AssertTrue('record.issue.%IsDefined("ID") && 'record.analysis.%IsDefined("scenarios") && 'record.analysis.%IsDefined("tSessionId"), "none of the product's other fields")
		Set again = ##class(Contrast.API.ProductRecord).Record(row, "c-test-record")
		Do $$$AssertEquals(again.readAt_" "_again.answered, record.readAt_" 1", "a read within 5 seconds is the kept one")
		Kill ^Contrast.ProductRecord("base", row.generation, row.id)
	} Catch ex {
		Do $$$AssertFailure("the test threw: "_ex.DisplayString())
	}
}

/// Waits, at most <parameter>READWAIT</parameter> seconds, until decision issue <var>id</var> of the base workspace
/// waits for the planner's choice with its product uid and task, or has gone past it, reading our own table only.
/// Returns the row as read last. The row is let go before each read: an object still held is not read again, so a
/// row opened while it was raising would read raising for as long as it is held.
ClassMethod AwaitChoice(id As %String) As Contrast.Data.DecisionIssue
{
	Set deadline = $ZHorolog + ..#READWAIT
	For {
		Kill row
		Set row = ##class(Contrast.Data.DecisionIssue).KeyIdxOpen("base", id, 0)
		If $IsObject(row) {
			Quit:(row.state = "awaiting_decision")&&(row.productIssueUid '= "")&&(row.workflowTaskId '= "")
			Quit:(row.state '= "raising")&&(row.state '= "analysing")&&(row.state '= "awaiting_decision")
		}
		Quit:($ZHorolog > deadline)
		Hang 1
	}
	Quit row
}

/// Waits, at most <parameter>READWAIT</parameter> seconds, until the product's newest analysis record of issue
/// <var>uid</var> is no longer running, reading the product's table, never its issue route. Returns its status, ""
/// when there is none.
ClassMethod AwaitAnalysisEnd(uid As %String) As %String
{
	Set deadline = $ZHorolog + ..#READWAIT
	For {
		Set status = ..AnalysisStatus(uid)
		Quit:(status '= "")&&'$ListFind($ListBuild("created", "in progress", "running custom bp", "awaiting sam run", "running sam"), status)
		Quit:($ZHorolog > deadline)
		Hang 1
	}
	Quit status
}

/// The status of the product's newest analysis record of issue <var>uid</var>, "" when there is none.
ClassMethod AnalysisStatus(uid As %String) As %String
{
	If uid = "" Quit ""
	Set rs = ##class(%SQL.Statement).%ExecDirect(, "SELECT TOP 1 a.status AS status FROM SC_Core_Data_Internal.IssueAnalysis a JOIN SC_Data.Issue i ON a.issueId = i.ID WHERE i.uid = ? ORDER BY a.runSequence DESC", uid)
	Quit $Select(rs.%Next(): rs.status, 1: "")
}

/// Where decision issue <var>id</var> of the base workspace stands, in words for a message: its state, product uid and
/// task, its raise hand-off's state, attempts and last error, and the product's analysis record's status. It reads by
/// SQL, so a row object its caller still holds does not stand in for the row as it is now.
ClassMethod Waited(id As %String) As %String
{
	Set rs = ##class(%SQL.Statement).%ExecDirect(, "SELECT %EXACT(state) AS state, productIssueUid, workflowTaskId FROM Contrast_Data.DecisionIssue WHERE workspaceId = 'base' AND id = ?", id)
	If 'rs.%Next() Quit "no row "_id
	Set uid = rs.productIssueUid
	Set text = id_" reads "_rs.state_", uid "_uid_", task "_rs.workflowTaskId
	Set rs = ##class(%SQL.Statement).%ExecDirect(, "SELECT TOP 1 state, attempts, lastError FROM Contrast_Data.Handoff WHERE workspaceId = 'base' AND kind = 'decision_issue_raise' AND objectId = ? ORDER BY createdAt DESC", id)
	Set text = text_$Select(rs.%Next(): "; its raise hand-off "_rs.state_" after "_rs.attempts_" attempts"_$Select(rs.lastError '= "": ", last error "_rs.lastError, 1: ""), 1: "; no raise hand-off")
	Quit text_"; the analysis record "_$Select(uid = "": "not asked", 1: ..AnalysisStatus(uid))
}

/// The issue read waits 5 seconds at most. Held back longer, the record comes after 5 seconds with answered false:
/// nothing when no read was ever kept, otherwise the kept read with its own time. The read's message names the bound.
/// Held back less, the product is asked and answers without a record (it holds no such issue): nothing to show when no
/// read was kept, otherwise the kept read with its own time and this answer's time as the last answer. The hook is
/// refused unless test mode is on.
Method TestFiveSecondBound()
{
	Do ..Clean()
	Try {
		Do $$$AssertStatusOK(##class(Contrast.Product.Issues).TestDelay(10, $Job), "every issue read of this process is held back 10 s")
		Set row = ..Planted(1, "awaiting_decision", ..#NOSUCHUID)
		Set started = $ZHorolog, record = ##class(Contrast.API.ProductRecord).Record(row), took = $ZHorolog - started
		Do $$$AssertTrue((took >= 4.9) && (took < 6), "the record comes after 5 s: "_$FNumber(took, "", 2))
		Do $$$AssertEquals(..Shape(record), "di-1-PART001-1-r1 awaiting_decision simulated=0 uid="_..#NOSUCHUID_" answered=0 readAt= last= issue= analysis= task=", "unanswered, with nothing kept to show")

		Do $$$AssertStatusOK(##class(Contrast.Product.Issues).TestDelay(1, $Job), "every issue read of this process is held back 1 s")
		Set started = $ZHorolog, record = ##class(Contrast.API.ProductRecord).Record(row), took = $ZHorolog - started
		Do $$$AssertTrue((took >= 1) && (took < 5), "the product is asked after 1 s and answers: "_$FNumber(took, "", 2))
		Do $$$AssertEquals(record.answered_" "_(record.readAt = record.lastAnsweredAt)_" "_record.%GetTypeOf("issue")_" "_record.%GetTypeOf("analysis"), "1 1 null null", "answered now, with no record for an issue the product does not hold and none kept")
		Do $$$AssertEquals(##class(Contrast.API.ProductRecord).LastRead(..#WS, 1, row.id), "", "and nothing is kept")

		Do $$$AssertStatusOK(##class(Contrast.Product.Issues).TestDelay(10, $Job), "held back 10 s again")
		Set readAt = ..Kept(row, 60, "workflow", "", "", "workflow", "")
		Set started = $ZHorolog, record = ##class(Contrast.API.ProductRecord).Record(row), took = $ZHorolog - started
		Do $$$AssertTrue((took >= 4.9) && (took < 6), "a kept read a minute old is not reused: the product is asked, 5 s: "_$FNumber(took, "", 2))
		Do $$$AssertEquals(record.answered_" "_record.readAt_" "_record.lastAnsweredAt_" "_record.issue.status, "0 "_readAt_" "_readAt_" workflow", "unanswered, with the kept read and its own time")

		Set sc = ##class(Contrast.Product.Issues).Read(..#NOSUCHUID, "c-test-record", .httpStatus, .message, .issue, 5)
		Do $$$AssertStatusNotOK(sc, "the read itself is an error")
		Do $$$AssertEquals(httpStatus_" "_message, "0 0 the product did not answer: no answer within 5 s", "naming its bound")

		Do $$$AssertStatusOK(##class(Contrast.Product.Issues).TestDelay(1, $Job), "every issue read of this process is held back 1 s")
		Set started = $ZHorolog, record = ##class(Contrast.API.ProductRecord).Record(row), took = $ZHorolog - started
		Do $$$AssertTrue((took >= 1) && (took < 5), "the product is asked after 1 s and answers: "_$FNumber(took, "", 2))
		Do $$$AssertEquals(record.answered_" "_record.readAt_" "_record.issue.status_" "_record.analysis.status, "1 "_readAt_" workflow workflow", "answered without a record: the kept read is shown, with its own time")
		Do $$$AssertTrue(record.lastAnsweredAt ]] readAt, "and the product's answer now as the last answer: "_record.lastAnsweredAt)
		Set kept = ##class(Contrast.API.ProductRecord).LastRead(..#WS, 1, row.id)
		Do $$$AssertEquals(kept.readAt_" "_kept.answeredAt, readAt_" "_record.lastAnsweredAt, "the earlier good read stays kept, with the product's last answer noted")

		Set had = ($Data(^Contrast.Config("setting", "CONTRAST_TEST_MODE"), was) # 2)
		Set ^Contrast.Config("setting", "CONTRAST_TEST_MODE") = "0"
		Set sc = ##class(Contrast.Product.Issues).TestDelay(10, $Job)
		Set held = $Get(^Contrast.TestDelay("issueRead", $Job))
		If had { Set ^Contrast.Config("setting", "CONTRAST_TEST_MODE") = was } Else { Kill ^Contrast.Config("setting", "CONTRAST_TEST_MODE") }
		Do $$$AssertStatusNotOK(sc, "the hook is refused with test mode off")
		Do $$$AssertEquals($System.Status.GetErrorText(sc), "ERROR #5001: test hooks are off (CONTRAST_TEST_MODE is not 1)", "saying why")
		Do $$$AssertEquals(held, 1, "and the delay is not changed")
		Do $$$AssertEquals($Data(^Contrast.TestDelay("issueRead")) # 2, 0, "and no read but this process's was held back")
	} Catch ex {
		Do $$$AssertFailure("the test threw: "_ex.DisplayString())
	}
	Do ..Clean()
}

/// The bound reaches the request the read really sends: against a server that accepts the connection and never
/// answers, the record comes after 5 seconds with answered false, and an issue read with a bound of 3 seconds ends
/// after 3, its message naming the bound. The product's address is that server's for the length of the two reads only.
Method TestSilentProduct()
{
	Do ..Clean()
	Set setting = "CONTRAST_PRODUCT_API_BASE", had = ($Data(^Contrast.Config("setting", setting), was) # 2)
	Try {
		For port = ..#SILENTPORT, ..#SILENTPORT + 1 {
			Job ##class(Contrast.Test.ProductRecord).Silent($Job, port)
			Set deadline = $ZHorolog + 10
			While ($Get(^CacheTempContrastRecord($Job, port)) = "") && ($ZHorolog < deadline) { Hang 0.1 }
			Do $$$AssertEquals($Get(^CacheTempContrastRecord($Job, port)), "listening", "a server that never answers listens on port "_port)
		}
		Set row = ..Planted(1, "awaiting_decision", ..#NOSUCHUID)
		Set ^Contrast.Config("setting", setting) = "http://127.0.0.1:"_..#SILENTPORT_"/api/SC"
		Set started = $ZHorolog, record = ##class(Contrast.API.ProductRecord).Record(row), took = $ZHorolog - started
		Set ^Contrast.Config("setting", setting) = "http://127.0.0.1:"_(..#SILENTPORT + 1)_"/api/SC"
		Set started = $ZHorolog, sc = ##class(Contrast.Product.Issues).Read(..#NOSUCHUID, "c-test-record", .httpStatus, .message, .issue, 3), tookRead = $ZHorolog - started
		Do ..PutBack(setting, had, $Get(was))
		Do $$$AssertTrue((took >= 4.9) && (took < 7), "the record comes after 5 s: "_$FNumber(took, "", 2))
		Do $$$AssertEquals(..Shape(record), "di-1-PART001-1-r1 awaiting_decision simulated=0 uid="_..#NOSUCHUID_" answered=0 readAt= last= issue= analysis= task=", "unanswered, with nothing kept to show")
		Do $$$AssertTrue((tookRead >= 2.9) && (tookRead < 5), "a read bound to 3 s ends after 3 s: "_$FNumber(tookRead, "", 2))
		Do $$$AssertEquals($$$ISERR(sc)_" "_httpStatus_" "_message, "1 0 0 the product did not answer: no answer within 3 s", "as a read with no answer, naming its bound")
	} Catch ex {
		Do $$$AssertFailure("the test threw: "_ex.DisplayString())
	}
	Do ..PutBack(setting, had, $Get(was))
	For port = ..#SILENTPORT, ..#SILENTPORT + 1 { Set ^CacheTempContrastRecord($Job, port) = "stop" }
	Hang 1.5
	Kill ^CacheTempContrastRecord($Job)
	Do ..Clean()
}

/// Run in a job by <method>TestSilentProduct</method>: listens on <var>port</var>, accepts a connection and reads what
/// comes, never answering, until the test says <code>stop</code> (30 seconds at most). What it reads is not kept.
ClassMethod Silent(parent As %String, port As %Integer)
{
	Set device = "|TCP|"_port
	Try {
		Open device:(:port:"S"):5
		If '$Test {
			Set ^CacheTempContrastRecord(parent, port) = "not open"
		} Else {
			Set ^CacheTempContrastRecord(parent, port) = "listening"
			Use device
			Set deadline = $ZHorolog + 30
			While ($ZHorolog < deadline) && ($Get(^CacheTempContrastRecord(parent, port)) = "listening") {
				Read data:1
				Set data = ""
			}
		}
	} Catch {
	}
	Close device
}

/// Puts setting <var>name</var> back as it was: <var>value</var> when <var>had</var>, otherwise no stored value.
ClassMethod PutBack(name As %String, had As %Boolean, value As %String)
{
	If had {
		Set ^Contrast.Config("setting", name) = value
	} Else {
		Kill ^Contrast.Config("setting", name)
	}
}

/// Which decision issue a request names (<method>Contrast.API.ProductRecord.Row</method>), on rows saved here: the
/// episode's current one when none is named, and another of the same episode and generation when it is named; none for
/// one of another episode, one of another generation, one of another subject, or one that does not exist, nor for an
/// episode with no decision issue; and the episode read's <code>not_found</code> for an episode that is not one of the
/// workspace's in that generation.
Method TestRow()
{
	Do ..Unplant()
	Try {
		If '$$$AssertStatusOK(..Plant(), "two episodes and five decision issues saved") Quit
		// episode, generation, the decision issue named, the row found
		Set cases = $ListBuild(
			$ListBuild("se-1-PART001-1", 1, "", "di-1-PART001-1-r2", "none named: the episode's current one"),
			$ListBuild("se-1-PART001-1", 1, "di-1-PART001-1-r1", "di-1-PART001-1-r1", "an earlier one of the same episode and generation"),
			$ListBuild("se-1-PART001-1", 1, "di-1-PART001-1-r2", "di-1-PART001-1-r2", "the current one named"),
			$ListBuild("se-1-PART001-1", 1, "di-1-PART002-1-r1", "", "one of another episode"),
			$ListBuild("se-1-PART001-1", 1, "di-2-PART001-1-r1", "", "one of another generation"),
			$ListBuild("se-1-PART001-1", 1, "di-1-PART001-1-r3", "", "one of another subject"),
			$ListBuild("se-1-PART001-1", 1, "di-1-PART001-1-r9", "", "one that does not exist"),
			$ListBuild("se-1-PART002-1", 1, "", "", "an episode with no decision issue"))
		For i = 1:1:$ListLength(cases) {
			Set case = $List(cases, i)
			Set sc = ##class(Contrast.API.ProductRecord).Row(..#WS, $List(case, 2), $List(case, 1), $List(case, 3), .row)
			Do $$$AssertEquals($$$ISOK(sc)_" "_$Select($IsObject(row): row.id, 1: "none"), "1 "_$Select($List(case, 4) '= "": $List(case, 4), 1: "none"), $List(case, 5))
		}
		For case = $ListBuild("se-1-PART009-1", 1, "an episode the workspace does not have"), $ListBuild("se-1-PART001-1", 2, "an episode of another generation") {
			Set sc = ##class(Contrast.API.ProductRecord).Row(..#WS, $List(case, 2), $List(case, 1), "", .row)
			Do $$$AssertEquals($$$ISERR(sc)_" "_##class(Contrast.Engine).ErrorCode(sc)_" "_$IsObject(row), "1 not_found 0", $List(case, 3))
		}
	} Catch ex {
		Do $$$AssertFailure("the test threw: "_ex.DisplayString())
	}
	Do ..Unplant()
}

/// Saves, in workspace <parameter>WS</parameter>, the episodes <code>se-1-PART001-1</code> (its current decision issue
/// <code>r2</code>) and <code>se-1-PART002-1</code> (none), both resolved, and five closed decision issues: <code>r1</code>
/// and <code>r2</code> of the first episode, <code>r3</code> of it about humidity, one of the second episode, and one of
/// generation 2 under the first episode's id.
ClassMethod Plant() As %Status
{
	Set sc = $$$OK, now = $ZDateTime($Horolog, 3)
	For part = "PART001", "PART002" {
		Set episode = ##class(Contrast.Data.ShortageEpisode).%New()
		Set episode.workspaceId = ..#WS, episode.generation = 1, episode.id = "se-1-"_part_"-1", episode.partId = part
		Set episode.state = "resolved", episode.openSlot = "test-"_part, episode.evidenceRevision = 1, episode.decisionDigest = "test"
		Set episode.openedPlanId = "test-plan", episode.openedPlanningDate = +$Horolog, episode.openedAt = now
		Set:part="PART001" episode.lastDecisionIssueId = "di-1-PART001-1-r2"
		Set sc = episode.%Save()
		Quit:$$$ISERR(sc)
	}
	Quit:$$$ISERR(sc) sc
	// id, generation, episode, subject, evidence revision
	Set rows = $ListBuild(
		$ListBuild("di-1-PART001-1-r1", 1, "se-1-PART001-1", "shortage", 1),
		$ListBuild("di-1-PART001-1-r2", 1, "se-1-PART001-1", "shortage", 2),
		$ListBuild("di-1-PART001-1-r3", 1, "se-1-PART001-1", "humidity", 3),
		$ListBuild("di-1-PART002-1-r1", 1, "se-1-PART002-1", "shortage", 1),
		$ListBuild("di-2-PART001-1-r1", 2, "se-1-PART001-1", "shortage", 1))
	For i = 1:1:$ListLength(rows) {
		Set r = $List(rows, i), row = ##class(Contrast.Data.DecisionIssue).%New()
		Set row.workspaceId = ..#WS, row.id = $List(r, 1), row.generation = $List(r, 2), row.episodeId = $List(r, 3)
		Set row.subjectKind = $List(r, 4), row.evidenceRevision = $List(r, 5), row.route = "kpi", row.simulated = 0
		Set row.state = "cancelled", row.decisionDigest = "test", row.legalOptions = "A,B,C", row.rulesPick = "ask_dock"
		Set row.raisedAt = now, row.correlationId = "c-test-record", row.productIssueUid = "CONTRAST-TEST-ROW-"_i
		Set sc = row.%Save()
		Quit:$$$ISERR(sc)
	}
	Quit sc
}

/// Removes every episode and decision issue saved in workspace <parameter>WS</parameter>.
ClassMethod Unplant()
{
	Do ##class(%SQL.Statement).%ExecDirect(, "DELETE FROM Contrast_Data.DecisionIssue WHERE workspaceId = ?", ..#WS)
	Do ##class(%SQL.Statement).%ExecDirect(, "DELETE FROM Contrast_Data.ShortageEpisode WHERE workspaceId = ?", ..#WS)
}

/// Neither read takes a lock. While the issue read of a record waits in another process, that process holds no lock;
/// while another process holds the decision task open for change, the record's task read answers at once, and gives
/// the task's action once it is answered.
Method TestNoLock()
{
	Do ..Clean()
	Set taskId = "", requestId = "", roleId = ""
	Try {
		Kill ^CacheTempContrastRecord($Job)
		Job ##class(Contrast.Test.ProductRecord).RecordInJob($Job, ..#WS, ..#NOSUCHUID, 3)
		Set child = $ZChild
		Hang 1
		Do $$$AssertEquals(..Locks(child), "", "the process reading the issue holds no lock while it waits")
		Set deadline = $ZHorolog + 15
		While '$Data(^CacheTempContrastRecord($Job)) && ($ZHorolog < deadline) { Hang 0.2 }
		Do $$$AssertEquals($Get(^CacheTempContrastRecord($Job)), "done 0", "and its read ended outside any transaction")

		Set role = ##class(EnsLib.Workflow.RoleDefinition).%New(), role.Name = "Contrast test record role "_$Job
		Set request = ##class(EnsLib.Workflow.TaskRequest).%New(), request.%Subject = ..#WS_"/di-1-PART001-1-r1"
		Set task = ##class(EnsLib.Workflow.TaskResponse).%New()
		Set task.%Subject = request.%Subject, task.%TaskStatus.IsComplete = 0, task.%Status = "Unassigned"
		Set task.%TaskStatus.Request = request, task.%TaskStatus.Role = role
		If '$$$AssertStatusOK(task.%Save(), "a decision task is put in the worklist") Quit
		Set taskId = task.%Id(), requestId = request.%Id(), roleId = role.%Id()
		Kill task, request, role
		Kill ^CacheTempContrastRecord($Job)
		Job ##class(Contrast.Test.ProductRecord).HoldTask($Job, taskId)
		Set child = $ZChild, deadline = $ZHorolog + 10
		While ($Get(^CacheTempContrastRecord($Job)) '= "held") && ($ZHorolog < deadline) { Hang 0.1 }
		Do $$$AssertTrue(..Locks(child) [ ("("_taskId_")"), "another process holds the task open for change: "_..Locks(child))
		Set mine = ..Locks($Job)
		Set started = $ZHorolog, view = ##class(Contrast.API.ProductRecord).TaskView(taskId, ..#WS_"/di-1-PART001-1-r1"), took = $ZHorolog - started
		Do $$$AssertTrue(took < 1, "the task is read at once: "_$FNumber(took, "", 2))
		Do $$$AssertEquals($Select($IsObject(view): view.workflowTaskId_" "_view.status_" "_view.role_" "_view.%GetTypeOf("action"), 1: "none"), taskId_" Unassigned Contrast test record role "_$Job_" null", "as it stands, open with no action")
		Do $$$AssertEquals(..Locks($Job), mine, "and this process took no lock in reading it: "_mine)
		Set ^CacheTempContrastRecord($Job) = "release"
		Set deadline = $ZHorolog + 10
		While ($Get(^CacheTempContrastRecord($Job)) '= "released") && ($ZHorolog < deadline) { Hang 0.1 }

		Set task = ##class(EnsLib.Workflow.TaskResponse).%OpenId(taskId)
		Set task.%TaskStatus.IsComplete = 1, task.%Action = "A", task.%Status = "Completed"
		Do $$$AssertStatusOK(task.%Save(), "the task answered A")
		Kill task
		Do $$$AssertEquals(##class(Contrast.Product.Workflow).ActionRead(taskId), "A", "the action read with no lock")
		Set view = ##class(Contrast.API.ProductRecord).TaskView(taskId, ..#WS_"/di-1-PART001-1-r1")
		Do $$$AssertEquals($Select($IsObject(view): view.status_" "_view.action, 1: "none"), "Completed A", "the record's task shows it")
		Do $$$AssertEquals(##class(Contrast.API.ProductRecord).TaskView(taskId, ..#WS_"/di-1-PART001-1-r9"), "", "a task of another decision issue is never shown")
		Do $$$AssertEquals(##class(Contrast.API.ProductRecord).TaskView("", ..#WS_"/di-1-PART001-1-r1"), "", "nor one with no id")
	} Catch ex {
		Do $$$AssertFailure("the test threw: "_ex.DisplayString())
	}
	Set ^CacheTempContrastRecord($Job) = "release"
	Do:taskId'="" ##class(EnsLib.Workflow.TaskResponse).%DeleteId(taskId)
	Do:requestId'="" ##class(EnsLib.Workflow.TaskRequest).%DeleteId(requestId)
	Do:roleId'="" ##class(EnsLib.Workflow.RoleDefinition).%DeleteId(roleId)
	Hang 0.5
	Kill ^CacheTempContrastRecord($Job)
	Do ..Clean()
}

/// Run in a job by <method>TestNoLock</method>: the record of a planted issue, its issue read held back
/// <var>delay</var> seconds, then <code>done</code> and the transaction level at the end in
/// <code>^CacheTempContrastRecord(parent)</code>.
ClassMethod RecordInJob(parent As %String, workspaceId As %String, uid As %String, delay As %Numeric)
{
	Do ##class(Contrast.Product.Issues).TestDelay(delay, $Job)
	Set row = ##class(Contrast.Data.DecisionIssue).%New()
	Set row.workspaceId = workspaceId, row.generation = 1, row.id = "di-1-PART001-1-r1", row.episodeId = "se-1-PART001-1"
	Set row.subjectKind = "shortage", row.state = "awaiting_decision", row.simulated = 0, row.productIssueUid = uid
	Set record = ##class(Contrast.API.ProductRecord).Record(row)
	Do ##class(Contrast.Product.Issues).TestDelay(0, $Job)
	Set ^CacheTempContrastRecord(parent) = "done "_$TLevel
}

/// Run in a job by <method>TestNoLock</method>: opens task <var>taskId</var> for change, as the worker does, and holds
/// it until the test says <code>release</code> (20 seconds at most).
ClassMethod HoldTask(parent As %String, taskId As %String)
{
	Set task = ##class(EnsLib.Workflow.TaskResponse).%OpenId(taskId, 4)
	Set ^CacheTempContrastRecord(parent) = $Select($IsObject(task): "held", 1: "not held")
	Set deadline = $ZHorolog + 20
	While ($Get(^CacheTempContrastRecord(parent)) '= "release") && ($ZHorolog < deadline) { Hang 0.1 }
	Kill task
	Set ^CacheTempContrastRecord(parent) = "released"
}

/// The locks process <var>pid</var> owns, as <code>^$LOCK</code> lists them, separated by spaces; "" when none.
ClassMethod Locks(pid As %String) As %String
{
	Set out = "", name = ""
	For {
		Set name = $Order(^$LOCK(name))
		Quit:name=""
		If $Get(^$LOCK(name, "OWNER")) = pid Set out = out_$Select(out = "": "", 1: " ")_name
	}
	Quit out
}

/// A decision issue row of workspace <var>WS</var>, never saved: <code>di-1-PART001-1-r&lt;n&gt;</code> of episode
/// <code>se-1-PART001-1</code>, in <var>state</var>, with the product's uid and task id given.
ClassMethod Planted(n As %Integer, state As %String, uid As %String, simulated As %Boolean = 0, taskId As %String = "") As Contrast.Data.DecisionIssue
{
	Set row = ##class(Contrast.Data.DecisionIssue).%New()
	Set row.workspaceId = ..#WS, row.generation = 1, row.id = "di-1-PART001-1-r"_n, row.episodeId = "se-1-PART001-1"
	Set row.subjectKind = "shortage", row.route = "kpi", row.state = state, row.simulated = simulated
	Set row.productIssueUid = uid, row.workflowTaskId = taskId
	Quit row
}

/// Keeps for <var>row</var> a good read made <var>age</var> seconds ago, as the product would give it: the issue's
/// status and resolution, and, when <var>analysisStatus</var> is given, an analysis with options A, B and C (A
/// recommended), the action taken and the task id <code>99999999</code>, which names no task. Returns the read's time.
ClassMethod Kept(row As Contrast.Data.DecisionIssue, age As %Integer, status As %String, resolutionType As %String, note As %String, analysisStatus As %String, actionTaken As %String) As %String
{
	Set now = $ZTimestamp, seconds = (now * 86400) + ($Piece(now, ",", 2) \ 1) - age
	Set readAt = $Translate($ZDateTime((seconds \ 86400)_","_(seconds # 86400), 3, 1, 0), " ", "T")_"Z"
	Set answer = {"uid": (row.productIssueUid), "status": (status), "triggerType": "KPI", "severity": 4, "urgency": 4}
	Do:resolutionType'="" answer.%Set("resolutionType", resolutionType)
	Do:note'="" answer.%Set("resolutionNote", note)
	If analysisStatus '= "" {
		Set analysis = {"status": (analysisStatus), "rootCauseAnalysis": "Candy canes short.", "workflowId": "99999999"}
		Set analysis.scenarios = [{"optionNumber": "A", "optionName": "Ask the dock", "recommended": 1}, {"optionNumber": "B", "optionName": "Chase the supplier", "recommended": 0}, {"optionNumber": "C", "optionName": "Hold and review tomorrow", "recommended": 0}]
		Do:actionTaken'="" analysis.%Set("actionTaken", actionTaken)
		Set answer.latestAnalysis = analysis
	}
	Set kept = {"goodAt": (seconds), "readAt": (readAt), "answeredAt": (readAt)}
	Do kept.%Set("issue", ##class(Contrast.API.ProductRecord).IssueView(answer))
	Set view = ##class(Contrast.API.ProductRecord).AnalysisView(answer.%Get("latestAnalysis"))
	If $IsObject(view) { Do kept.%Set("analysis", view) } Else { Do kept.%Set("analysis", "", "null") }
	Set ^Contrast.ProductRecord(..#WS, 1, row.id) = kept.%ToJSON()
	Quit readAt
}

/// A record in one line: id, state, and each field's value, empty for null.
ClassMethod Shape(record As %DynamicObject) As %String
{
	Set out = record.decisionIssueId_" "_record.state_" simulated="_record.simulated_" uid="_record.productIssueUid_" answered="_record.answered
	Set out = out_" readAt="_record.readAt_" last="_record.lastAnsweredAt
	For name = "issue", "analysis", "task" {
		Set out = out_" "_name_"="_$Select(record.%GetTypeOf(name) = "null": "", 1: record.%GetTypeOf(name))
	}
	Quit out
}

/// The options of <var>analysis</var> as <code>A* B C</code>: each letter, the recommended one starred.
ClassMethod Options(analysis As %DynamicObject) As %String
{
	Set out = "", iter = analysis.options.%GetIterator()
	While iter.%GetNext(, .option) {
		Set out = out_$Select(out = "": "", 1: " ")_option.letter_$Select(option.recommended: "*", 1: "")
	}
	Quit out
}

/// Field <var>name</var> of <var>object</var> as text, "" when it is null.
ClassMethod Text(object As %DynamicObject, name As %String) As %String
{
	Quit:object.%GetTypeOf(name)="null" ""
	Quit object.%Get(name)
}

/// Ends the delay and removes every kept read of the planted rows.
ClassMethod Clean()
{
	Do ##class(Contrast.Product.Issues).TestDelay(0)
	Kill ^Contrast.ProductRecord(..#WS)
}

}
