/// <p><b>In short.</b> Proves the shortage loop: the product's analysis of a decision issue, the analysis process's
/// share in it and the record of the calls made to the product on the way. <code>scripts/checks/run.sh</code> runs each
/// test method on the fixture its row of the id table names. It never waits longer than the analysis operation's
/// deadline for one step, and the test of the analysis changes nothing.</p>
/// Instance tests of the shortage loop: the product's analysis of a decision issue, our analysis process's part in it,
/// and the record of the calls our code made to the product on the way.
/// <p>The test of the analysis runs on a fresh install in its first state (the base workspace of the friday scenario,
/// generation 1, plan revision 1, no events) on either issue route, with the hand-off worker on its own interval and the
/// product's <code>Queue Issue Analysis</code> at its interval. It changes nothing: it watches the decision issue the
/// first plan raised until the operation's deadline, then reads the product's issue, its analysis, the decision task,
/// our tables and the event log. Every reference figure is read by its key from the copy of <code>extras.json</code>
/// the harness puts in the container.</p>
/// <p>The helpers below the tests are plain class methods, so more tests of the loop can be added to this class and
/// use them.</p>
/// <p>The tests of the whole loop on the KPI's route, from the part's first issue to the end of its shortage, change
/// the base workspace, so each runs on a fresh default first start of its own with <code>CONTRAST_TEST_MODE=1</code>:
/// the issue route <code>kpi</code>, the first plan's decision issue of the candy canes raised by the product's own KPI.
/// Each waits for what the product and the hand-off worker do, never longer than the analysis operation's deadline
/// for one step, and reads every figure from the reference.</p>
/// <p>The test of the administrator's <method>Contrast.Operator.ForgetKpiIssues</method> takes the base workspace
/// through two resets on its own fresh first start with <code>CONTRAST_TEST_MODE=1</code>, so that the weather
/// service's pass raises the damp spell's decision issue of each new generation when the test asks for it.</p>
Class Contrast.Test.Loop Extends %UnitTest.TestCase
{

/// The workspace the tests watch: the base workspace, which the scenario friday names.
Parameter WS = "base";

/// Where the harness copies the reference's figures in the container.
Parameter EXTRAS = "/tmp/contrast-reference/extras.json";

/// The analysis operation's deadline, in seconds from the first attempt of the decision issue's raise.
Parameter DEADLINE = 120;

/// The product records the end of an analysis at its next full minute, even when the process sent its task at once,
/// so the product's issue is watched for up to this many seconds after the decision task exists.
Parameter PRODUCTMINUTE = 65;

/// The correlation id of this class's own reads of the product's issue.
Parameter CID = "c-loop-test-00000000000000000001";

/// The part whose shortage the first plan of the friday scenario opens.
Parameter PART = "PART001";

/// The longest one step of the loop is waited for, in seconds: the analysis operation's deadline.
Parameter WAIT = 120;

/// The product's issue KPI that raises a part's decision issue.
Parameter KPI = "ContrastDecisionRequired";

/// The production item of the hand-off worker.
Parameter WORKER = "Contrast.BS.HandoffWorker";

/// The planning date a settings event moves the friday scenario to: the next day.
Parameter NEXTDAY = "2026-12-12";

/// The warehouse whose humidity the weather service watches.
Parameter LOCATION = "LOC-WARE-001";

/// The product's issue KPI that raises the warehouse's damp spell issue.
Parameter DAMPKPI = "ContrastDampSpell";

/// The exposure episode of the weather fixture's damp spell, whose decision issue each base generation raises while
/// the spell is active.
Parameter SPELL = "ex-fixture-2026121103";

/// The longest a humidity decision issue is waited for to await its decision, in seconds: its flag sync, the
/// product's check and the product's minute.
Parameter HUMIDITYWAIT = 180;

/// A part id the product does not hold: a test gives it an entry in <code>^Contrast.KpiIssued</code> to show that an
/// entry whose record has no closed KPI issue is kept.
Parameter NOPART = "PART-T-NONE";

/// The uid a test puts in the warehouse's entry of <code>^Contrast.KpiIssued</code> in place of its closed issue's, to
/// show that the entry of a record whose closed KPI issue is deleted stays when it holds another uid.
Parameter OTHERUID = "CONTRAST-T-OTHER";

/// A record type with no KPI issue search and an id of it: a test gives it an entry in <code>^Contrast.KpiIssued</code>
/// to see the search refused, reported and the entry kept.
Parameter NOSEARCH = "Shelf";

Parameter NOSEARCHID = "T-1";

/// The first plan's decision issue is analysed by the product with our analysis process, and its decision task is the
/// one the planner answers. Once the issue is linked, the test waits until the row leaves <code>raising</code> and
/// <code>analysing</code>, up to the operation's deadline, then watches the product's analysis record until the product
/// has recorded its end, and reads the product's issue. It checks that:
/// <ul>
/// <li>the row reads <code>awaiting_decision</code>, with the time it was linked;</li>
/// <li>the product recorded the analysis as <code>workflow</code>, and its latest analysis keeps the shortage's severity, a root cause and one scenario per legal option, A,
/// B and C, and it is the analysis record the product asked our process to open: the issue has that one analysis
/// record and no other;</li>
/// <li>its <code>workflowId</code> is the decision task, the first task of the analysis's session: role
/// <code>ContrastDecisions</code>, actions <code>A,B,C</code> and nothing else, still open;</li>
/// <li>the rules' pick is <code>ask_dock</code>, naming the shipment of the part whose receipt makes orders due now
/// ready and no ready order short (with none, the one past its committed date with the most units), and the task's
/// message names that shipment and its quantity;</li>
/// <li>the record of product calls: on the issue API's route it holds one <code>runissueanalysis</code> for the
/// issue, made by the raise handler: it carries the correlation id of the issue's raise hand-off and was not made
/// while a request was answered (the handler runs in the hand-off worker, or in the first start's own pass of it). On
/// the KPI's route, the default, the issue is the product KPI's own, our code has no raise hand-off for it, and the
/// product's analysis service started the analysis, so the record holds no <code>runissueanalysis</code> for it.
/// Either way no workflow call of ours completed or ended the decision task.</li>
/// </ul>
/// The route is the one the first start gives the part's first issue: <code>api</code> with
/// <code>CONTRAST_ISSUE_ROUTE=api</code>, <code>kpi</code> otherwise.
Method TestAnalysis()
{
	Try {
		Set extras = ..Extras()
		Quit:'$$$AssertTrue($IsObject(extras), "extras.json is at "_..#EXTRAS)
		Set reference = extras.shortageFriday.%Get(0), part = reference.part
		Quit:'$$$AssertTrue(part '= "", "the reference names the part short on Friday")
		Do ..PickShipment(extras, part, .shipment, .quantity)
		Quit:'$$$AssertTrue(shipment '= "", "the reference holds a shipment of "_part_" for the dock to be asked about")

		Set ws = ..#WS, episode = ..Episode(ws, part, .di)
		Quit:'$$$AssertTrue(episode '= "", "the first plan opened an episode for "_part)
		Quit:'$$$AssertTrue(di '= "", "the episode "_episode_" has a decision issue")
		Set row = ..Row(ws, di)
		Quit:'$$$AssertTrue($IsObject(row), "the decision issue "_di_" is in the table")
		Set route = $Select(##class(Contrast.Setup).Setting("CONTRAST_ISSUE_ROUTE") = "api": "api", 1: "kpi")
		Quit:'$$$AssertEquals(row.route, route, "the decision issue goes by the "_$Select(route = "api": "issue API's", 1: "KPI's")_" route, the first issue's on this start")
		If route = "api" Quit:'$$$AssertTrue(row.productIssueUid '= "", "the decision issue has its product uid")

		Set row = ..AwaitAnalysis(ws, di, .deadline, .waited)
		If (row.state = "raising") || (row.state = "analysing") {
			Do $$$AssertFailure("the decision issue "_di_" still reads "_row.state_" at the operation's deadline (watched "_waited_" s): "_..RaiseSummary(ws, di))
			Quit
		}
		Quit:'$$$AssertEquals(row.state, "awaiting_decision", "the decision issue reads awaiting_decision ("_..RaiseSummary(ws, di)_")")
		Set uid = row.productIssueUid
		Quit:'$$$AssertTrue(uid '= "", "the decision issue has its product uid")
		Do $$$AssertTrue(row.linkedAt '= "", "the decision issue records when it was linked")
		Do $$$LogMessage("timing T-AC35 awaiting_decision "_..Seconds(row.linkedAt, ..Now()))

		// The product's issue: its analysis record watched in the product's table, then the issue read once through our
		// own issue calls.
		Set until = $Select(..After(deadline, ..Now(..#PRODUCTMINUTE)): deadline, 1: ..Now(..#PRODUCTMINUTE))
		Set issue = ..AwaitWorkflow(uid, until, .message, .recorded)
		Do ..RecordStatus(uid, .note)
		Do $$$AssertEquals(recorded, "workflow", "the product recorded the analysis as workflow"_$Select(note '= "": " ("_note_")", 1: ""))
		Quit:'$$$AssertTrue($IsObject(issue) && (issue.status = "workflow"), "the product's issue reads workflow ("_$Select($IsObject(issue): issue.status, 1: message)_")")
		Set analysis = issue.latestAnalysis
		Quit:'$$$AssertTrue($IsObject(analysis), "the issue has its latest analysis")
		Set severity = ##class(Contrast.Shortage).Severity(ws, row.generation, episode)
		Do $$$AssertTrue(severity > 0, "the shortage has a severity ("_severity_")")
		Do $$$AssertEquals(analysis.severity, severity, "the analysis keeps the shortage's severity")
		Do $$$AssertTrue(analysis.rootCauseAnalysis '= "", "the analysis keeps a root cause")
		Do $$$AssertEquals(row.legalOptions, "A,B,C", "the three options of a shortage are legal")
		Set letters = "", recommended = ""
		If $IsObject(analysis.scenarios) {
			Set it = analysis.scenarios.%GetIterator()
			While it.%GetNext(, .scenario) {
				Set letters = letters_$Select(letters = "": "", 1: ",")_scenario.optionNumber
				If scenario.recommended Set recommended = recommended_scenario.supportingData
			}
		}
		Do $$$AssertEquals(letters, row.legalOptions, "the analysis keeps one scenario per legal option, in letter order")
		Do $$$AssertEquals(recommended, row.rulesPick, "the rules' pick is the one recommended scenario")
		Set records = ..AnalysisRecords(uid, .asked)
		Do $$$AssertEquals(records, 1, "the issue has one analysis record")
		Do $$$AssertTrue((asked '= "") && (asked = ..LatestRecord(uid)), "the latest analysis is the record the product asked our process to open ("_asked_")")

		// The decision task.
		Set task = analysis.workflowId, first = ..FirstTask(analysis.tSessionId, .count, .subject, .actions, .role, .message)
		Do $$$AssertTrue(task '= "", "the analysis names its workflow task")
		Do $$$AssertEquals(count, 1, "the analysis made one workflow task")
		Do $$$AssertEquals(first, task, "the analysis's workflowId is the first task the process made")
		Do $$$AssertEquals(role, "ContrastDecisions", "the task went to ContrastDecisions")
		Do $$$AssertEquals(actions, "", "the task has no actions of its own: the decision is made on Contrast's page")
		Do $$$AssertTrue(subject [ (ws_"/"_di), "the task's subject holds "_ws_"/"_di)
		Do $$$AssertTrue(..TaskOpen(task), "the decision task is still open")
		Do $$$AssertTrue((row.workflowTaskId = "") || (row.workflowTaskId = task), "a task id the decision issue recorded is the analysis's workflowId ("_row.workflowTaskId_")")

		// The rules' pick.
		Do $$$AssertEquals(row.rulesPick, "ask_dock", "the rules' pick is to ask the dock")
		Do $$$AssertEquals(row.rulesPickShipmentId, shipment, "the pick names the shipment of "_part_" whose receipt makes orders due now ready and no ready order short")
		Do $$$AssertTrue(message [ $Extract(shipment, 1, 8), "the task's message names shipment "_$Extract(shipment, 1, 8))
		Do $$$AssertTrue(message [ ("("_quantity_" "), "the task's message gives its "_quantity_" units")

		// The record of product calls.
		Set runs = ..ProductCalls("runissueanalysis/"_uid, .sources, .cids)
		If route = "api" {
			Do $$$AssertEquals(runs, 1, "our code asked the product to analyse the issue once")
			Set raiseCid = ..RaiseColumn(ws, di, "correlationId")
			Do $$$AssertTrue(raiseCid '= "", "the issue's raise hand-off has a correlation id")
			Do $$$AssertEquals(cids, raiseCid, "that call carries the raise hand-off's correlation id, so the raise handler made it")
			Do $$$AssertTrue('$ListFind($ListFromString(sources), "Contrast.API"), "that call was not made while a request was answered ("_sources_")")
		} Else {
			Set product = ..Issue(uid)
			Do $$$AssertEquals(product.triggerType_" "_product.triggerObjectId_" "_product.impactedObjectId, "KPI "_..#KPI_" "_part, "the issue is the KPI's own issue of "_part)
			Do $$$AssertEquals(..RaiseColumn(ws, di, "id"), "", "our code has no raise hand-off for it")
			Do $$$AssertEquals(runs, 0, "and never asked the product to analyse it: the KPI's analysis service started the analysis ("_cids_")")
		}
		Do $$$AssertEquals(..WorkflowCalls("Complete", task) + ..WorkflowCalls("EndTask", task), 0, "no workflow call of ours completed or ended the decision task")
		Do $$$LogMessage("decision issue "_di_": linked "_row.linkedAt_", task "_task_", watched "_waited_" s; product calls on the issue: "_..ProductCalls(uid))
	} Catch ex {
		Do $$$AssertFailure("TestAnalysis raised "_ex.DisplayString())
	}
}

/// Measures how long a decision issue took from its link to its decision task: writes one line
/// <code>awaiting_decision &lt;seconds&gt;</code>, the whole seconds from the row's <code>linkedAt</code> to the time of
/// its first <code>analysis_completed</code> audit row. Returns an error status, and writes no line, when either is
/// missing. The line starts on a line of its own, after whatever a terminal printed before it. It is not a test: it
/// measures, and the timing limit's own check reads the line.
ClassMethod MeasureAwaitingDecision(decisionIssueId As %String = "di-1-PART001-1-r1", workspaceId As %String = "base") As %Status
{
	Set rs = ##class(%SQL.Statement).%ExecDirect(, "SELECT linkedAt FROM Contrast_Data.DecisionIssue WHERE workspaceId = ? AND id = ?", workspaceId, decisionIssueId)
	If 'rs.%Next() Quit $$$ERROR($$$GeneralError, "no decision issue "_decisionIssueId_" in workspace "_workspaceId)
	Set linked = rs.linkedAt
	If linked = "" Quit $$$ERROR($$$GeneralError, "decision issue "_decisionIssueId_" has not been linked")
	Set rs = ##class(%SQL.Statement).%ExecDirect(, "SELECT TOP 1 ""at"" AS completed FROM Contrast_Data.AuditEvent WHERE workspaceId = ? AND type = 'analysis_completed' AND objectType = 'decision_issue' AND objectId = ? ORDER BY seq", workspaceId, decisionIssueId)
	If 'rs.%Next() Quit $$$ERROR($$$GeneralError, "decision issue "_decisionIssueId_" has no analysis_completed audit row")
	Write !, "awaiting_decision ", ..Seconds(linked, rs.completed), !
	Quit $$$OK
}

/// AC-34: in the base workspace the product's own KPI raises the part's first issue, and analyse only reports on it.
/// On a fresh default first start it checks that:
/// <ul>
/// <li>the first plan's shortage step wrote <code>di-1-PART001-1-r1</code> with route <code>kpi</code> and no raise
/// hand-off, and queued one <code>decision_flag_sync</code> for the part;</li>
/// <li>that flag sync set <code>contrastDecisionRequired</code> on PART001 only and forced the KPI's check, which raised
/// one issue; the KPI's value is 1; the part has exactly one open issue of the KPI, and the check forced twice more
/// finds it open each time and raises no other;</li>
/// <li>the analysis linked that issue to the row and set <code>^Contrast.KpiIssued</code> to its uid, and the row read
/// <code>awaiting_decision</code> within 120 seconds of the flag sync's delivery; the analysis made one workflow
/// task, the one its <code>workflowId</code> names, whose subject names the decision issue;</li>
/// <li>analyse answers 202 with the row's analysis operation at once, makes no product call and writes no hand-off;</li>
/// <li>after the rules' pick is decided, the issue reads <code>closed</code> by the process, the flag sync that clears
/// the flag is written no earlier than the product's closing time and delivered, the flag reads false, and the check
/// forced again raises no second issue: the part keeps its one KPI issue and the analysis its one task.</li>
/// </ul>
Method TestKpiRoute()
{
	Try {
		Set ws = ..#WS, part = ..#PART, kpi = ..#KPI
		Quit:'..Fresh("TestKpiRoute")
		Set episode = ..Episode(ws, part, .di)
		Quit:'$$$AssertEquals(di, "di-1-"_part_"-1-r1", "the first plan opened the decision issue of "_part)
		Set plan = ..Col("ShortageEpisode", ws, episode, "openedPlanId")
		Do $$$AssertEquals(..Col("DecisionIssue", ws, di, "correlationId"), ..Col("PlanRun", ws, plan, "correlationId"), "the shortage step of plan "_plan_" wrote the row as it published the plan")
		Do $$$AssertEquals(..Col("DecisionIssue", ws, di, "route"), "kpi", "the row has route kpi")
		Do $$$AssertEquals(..RaiseColumn(ws, di, "id"), "", "no raise hand-off of ours: the product's KPI raises the issue")
		Set sync = ..HandoffOf(ws, "decision_flag_sync", part, 0)
		Quit:'$$$AssertTrue(sync '= "", "the plan queued a decision_flag_sync for "_part)
		Do $$$AssertEquals(..Count("SELECT COUNT(*) FROM Contrast_Data.Handoff WHERE workspaceId = ? AND kind = 'decision_flag_sync'", ws), 1, "one flag sync, of "_part_" only")
		Quit:'$$$AssertEquals(..AwaitHandoff(ws, sync), "delivered", "the flag sync "_sync_" is delivered")

		// The flag and the product's KPI.
		Do $$$AssertEquals(..Flag(part), 1, "contrastDecisionRequired is set on "_part)
		Do $$$AssertEquals(..Count("SELECT COUNT(*) FROM SC_Data.Product WHERE contrastDecisionRequired = 1"), 1, "and on no other product")
		Set forced = ..LogDetail("kpi_check_forced", ..Col("Handoff", ws, sync, "correlationId"))
		Do $$$AssertTrue(forced [ "1 issues raised", "the flag sync's forced check raised one issue ("_forced_")")
		Do ##class(Contrast.Product.Kpi).Values(kpi, 0, ..#CID, .code, .message, .values)
		Do $$$AssertTrue($IsObject(values) && (values.%Size() = 1) && (values.%Get(0).value = 1), "the KPI's value is 1 ("_code_" "_$Select($IsObject(values): values.%ToJSON(), 1: message)_")")

		// The analysis links the KPI's issue.
		Set row = ..AwaitAnalysis(ws, di, .deadline, .waited)
		Quit:'$$$AssertEquals(row.state, "awaiting_decision", "the decision issue reads awaiting_decision")
		Set uid = row.productIssueUid
		Do $$$AssertEquals($Get(^Contrast.KpiIssued("Product", part)), uid, "^Contrast.KpiIssued holds the linked issue's uid")
		Set issue = ..Issue(uid)
		Do $$$AssertEquals(issue.triggerType_" "_issue.triggerObjectId_" "_issue.impactedObjectId, "KPI "_kpi_" "_part, "the linked issue is the KPI's issue of "_part)
		Do $$$AssertEquals(..KpiIssues(part, 1)_" of "_..KpiIssues(part), "1 of 1", "the part has exactly one issue of the KPI, open")
		Set completed = ..Value("SELECT TOP 1 ""at"" FROM Contrast_Data.AuditEvent WHERE workspaceId = ? AND type = 'analysis_completed' AND objectId = ? ORDER BY seq", ws, di)
		Set delivered = ..Col("Handoff", ws, sync, "deliveredAt")
		Do $$$AssertTrue((completed '= "") && (..Seconds(delivered, completed) <= ..#DEADLINE), "awaiting_decision at "_completed_", within "_..#DEADLINE_" s of the flag sync's delivery at "_delivered)

		// The product's analysis recorded, then the check forced twice more.
		Set issue = ..AwaitWorkflow(uid, ..Now(..#WAIT), .message, .recorded)
		Quit:'$$$AssertTrue($IsObject(issue) && (issue.status = "workflow"), "the product's issue reads workflow ("_recorded_" "_message_")")
		Set session = issue.latestAnalysis.tSessionId
		Do ..AssertOneTask(ws, di, uid)
		For n = 1, 2 {
			Do ##class(Contrast.Product.Kpi).ForceIssueCheck(kpi, ..#CID, .code, .message, .counts)
			Do $$$AssertEquals(..Counts(counts), "1 0 1 0", "the check forced again ("_n_") counts one record, raises none, finds one open ("_code_" "_message_")")
		}
		Do $$$AssertEquals(..KpiIssues(part), 1, "still one issue of the KPI on "_part)

		// Analyse only reports.
		Set mark = ..LastLogId(), handoffs = ..Count("SELECT COUNT(*) FROM Contrast_Data.Handoff WHERE workspaceId = ?", ws), cid = ..NewCid()
		Set t0 = $ZHorolog
		Set status = ..Http("POST", "/shortages/"_episode_"/analyse", {}, cid, .answer)
		Set took = $ZHorolog - t0
		Do $$$AssertEquals(status, 202, "analyse answers 202 ("_$Select($IsObject(answer): answer.%ToJSON(), 1: "")_")")
		Do $$$AssertEquals($Select($IsObject(answer) && $IsObject(answer.operation): answer.operation.operationId, 1: ""), ..Col("DecisionIssue", ws, di, "analysisOperationId"), "with the row's analysis operation")
		Do $$$AssertTrue(took < 5, "at once ("_$FNumber(took, "", 2)_" s)")
		Do $$$AssertEquals(..LogLines(mark, "product_call", cid), 0, "analyse made no product call")
		Do $$$AssertEquals(..Count("SELECT COUNT(*) FROM Contrast_Data.Handoff WHERE workspaceId = ?", ws), handoffs, "and wrote no hand-off")

		// The decision, then the flag cleared once the issue is closed.
		Quit:'..Press(ws, di)
		Quit:'$$$AssertEquals(..AwaitState(ws, di, "decided,failed,cancelled,superseded"), "decided", "the decision issue reads decided")
		Set issue = ..Issue(uid)
		Do $$$AssertEquals(issue.status_" "_issue.resolutionType, "closed bpl", "the issue is closed by the process")
		Set clear = ..NextHandoff(ws, "decision_flag_sync", part, sync)
		Quit:'$$$AssertTrue(clear '= "", "a second flag sync of "_part_" was written")
		Set closed = $Extract($Select(issue.closeTime '= "": issue.closeTime, 1: issue.lastUpdatedTime), 1, 19), written = ..Col("Handoff", ws, clear, "createdAt")
		Do $$$AssertTrue((closed '= "") && '..After(closed, written), "it was written once the product had closed the issue (closed "_closed_", written "_written_")")
		Quit:'$$$AssertEquals(..AwaitHandoff(ws, clear), "delivered", "the flag sync "_clear_" is delivered")
		Do $$$AssertEquals(..Flag(part), 0, "contrastDecisionRequired reads false on "_part)
		Do ##class(Contrast.Product.Kpi).ForceIssueCheck(kpi, ..#CID, .code, .message, .counts)
		Do $$$AssertEquals(..Counts(counts), "0 0 0 0", "the check forced after the clear counts nothing and raises no issue ("_code_" "_message_")")
		Do $$$AssertEquals(..KpiIssues(part)_" "_..KpiIssues(part, 1), "1 0", "the part keeps its one KPI issue, closed")
		Do ..FirstTask(session, .tasks)
		Do $$$AssertEquals(tasks, 1, "the analysis still has one workflow task")
	} Catch ex {
		Do $$$AssertFailure("TestKpiRoute raised "_ex.DisplayString())
	}
}

/// AC-72.1: in the base workspace a part's first issue comes from the product's KPI and every later one through the
/// issue API. On a fresh default first start, after the first issue of PART001 came by the KPI's route:
/// <ul>
/// <li>(a) the supersede of a settings event: <code>di-1-PART001-1-r2</code> has route <code>api</code> and a
/// <code>decision_issue_raise</code>, and its product issue a <code>CONTRAST-D-</code> uid, <code>triggerType</code>
/// <code>API</code> and <code>processName</code> <code>Contrast.BP.ShortageAnalysis</code>;</li>
/// <li>(c) the two receipts of the reference, recorded after the planning date is put back to the scenario's own:
/// the parts short afterwards, as the reference names them, have had no issue, so the first issue of each has route
/// <code>kpi</code>: <code>di-1-PART004-1-r1</code>, and <code>di-1-PART008-1-r1</code> as well when the last day of
/// the shelf life counts;</li>
/// <li>(b) the shortage half of the reset: generation 2's <code>di-2-PART001-1-r1</code> goes through the issue API
/// as (a) does.</li>
/// </ul>
/// Every analysis on either route makes one workflow task, the one its <code>workflowId</code> names.
Method TestRoutePerIssue()
{
	Try {
		Set ws = ..#WS, part = ..#PART, r1 = "di-1-"_part_"-1-r1"
		Quit:'..Fresh("TestRoutePerIssue")
		Set extras = ..Extras()
		Quit:'$$$AssertTrue($IsObject(extras), "extras.json is at "_..#EXTRAS)
		Set row = ..AwaitAnalysis(ws, r1, .deadline, .waited)
		Quit:'$$$AssertEquals(row.state, "awaiting_decision", r1_" reads awaiting_decision")
		Do $$$AssertEquals(row.route, "kpi", "the part's first issue came by the KPI's route")
		Do ..AssertOneTask(ws, r1, row.productIssueUid)
		Set friday = ..PlanningDate(ws)

		// (a) The supersede.
		Quit:'$$$AssertStatusOK(##class(Contrast.Workspace).TestSettings(ws, {"planningDate": (..#NEXTDAY)}), "the planning date moves to "_..#NEXTDAY)
		Quit:'..AssertApiRow(ws, "di-1-"_part_"-1-r2", "(a)", 1)

		// (c) The receipts, on the scenario's own planning date, which supersedes the part's issue once more.
		Quit:'$$$AssertStatusOK(##class(Contrast.Workspace).TestSettings(ws, {"planningDate": (friday)}), "the planning date moves back to "_friday)
		Quit:'..AssertApiRow(ws, "di-1-"_part_"-1-r3", "the date put back", 0)
		// The parts the reference finds short after the two receipts, under the start's reading of the last day.
		Set others = "", iter = extras.fridayAfterTwoCaneReceipts.shortParts.%GetIterator()
		While iter.%GetNext(, .short) { Set others = others_$ListBuild(short.part) }
		Quit:'$$$AssertTrue(others '= "", "(c): the reference names the parts short after the receipts")
		For i = 1:1:$ListLength(others) {
			Set other = $List(others, i)
			Do $$$AssertEquals($Data(^Contrast.KpiIssued("Product", other)), 0, "(c): no issue of "_other_" was recorded before the receipts")
		}
		Quit:'..Receive(ws, extras.fridayAfterTwoCaneReceipts)
		Do $$$AssertEquals(..Col("ShortageEpisode", ws, "se-1-"_part_"-1", "state"), "resolved", "(c): the receipts end the shortage of "_part)
		For i = 1:1:$ListLength(others) {
			Set other = $List(others, i), id = "di-1-"_other_"-1-r1"
			Do $$$AssertEquals(..Col("DecisionIssue", ws, id, "route"), "kpi", "(c): "_id_" has route kpi")
			Do $$$AssertEquals(..RaiseColumn(ws, id, "id"), "", "(c): and no raise hand-off")
		}

		// (b) The reset.
		Set status = ..Http("POST", "/workspace/reset", "", ..NewCid(), .answer)
		Quit:'$$$AssertEquals(status, 200, "the reset answers 200 ("_$Select($IsObject(answer): $Extract(answer.%ToJSON(), 1, 200), 1: "")_")")
		Do $$$AssertEquals(..Generation(ws), 2, "the reset starts generation 2")
		Do ..AssertApiRow(ws, "di-2-"_part_"-1-r1", "(b)", 1)
	} Catch ex {
		Do $$$AssertFailure("TestRoutePerIssue raised "_ex.DisplayString())
	}
}

/// AC-37 (a): changed evidence supersedes an open decision. On a fresh default first start, while
/// <code>di-1-PART001-1-r1</code> (route <code>kpi</code>) awaits its decision, the settings hook moves the planning
/// date to the next day. In the new plan's transaction: the episode moves to evidence revision 2; r1 reads
/// <code>superseded</code>; its <code>decision_task_cancel</code> carries the note <code>Contrast: superseded by
/// r2</code>; <code>di-1-PART001-1-r2</code> is raised on route <code>api</code> with its
/// <code>decision_issue_raise</code>; no flag sync is written, since the part still wants a decision; and a decision
/// that names r1 answers 409 <code>stale_evidence</code> with the current revision 2. After the worker: the KPI's
/// issue reads <code>closed</code>, <code>manual</code>, its note starting <code>Contrast: superseded</code>; its task
/// is answered <code>Cancelled</code>; r1 records the product's status, resolution type and the time the product
/// closed the issue (its last-updated time, since the product gives a cancelled issue no closing time); the flag stays
/// set and no other KPI issue is raised for the part; and r2's issue <code>CONTRAST-D-...</code> is created with our
/// analysis process, analysed once, and r2 awaits its decision.
Method TestSupersede()
{
	Try {
		Set ws = ..#WS, part = ..#PART, r1 = "di-1-"_part_"-1-r1", r2 = "di-1-"_part_"-1-r2"
		Quit:'..Fresh("TestSupersede")
		Set row = ..AwaitAnalysis(ws, r1, .deadline, .waited)
		Quit:'$$$AssertEquals(row.state, "awaiting_decision", r1_" reads awaiting_decision")
		Do $$$AssertEquals(row.route, "kpi", r1_" came by the KPI's route")
		Set uid = row.productIssueUid, task = row.workflowTaskId, episode = ..Episode(ws, part)
		Quit:'$$$AssertTrue(..TaskOpen(task), "its decision task "_task_" is open")
		Set syncs = ..Count("SELECT COUNT(*) FROM Contrast_Data.Handoff WHERE workspaceId = ? AND kind = 'decision_flag_sync'", ws)
		Set kpiIssues = ..KpiIssues(part)

		Quit:'$$$AssertStatusOK(##class(Contrast.Workspace).TestSettings(ws, {"planningDate": (..#NEXTDAY)}), "the planning date moves to "_..#NEXTDAY)
		Set plan = ..Value("SELECT currentPlanId FROM Contrast_Data.Workspace WHERE id = ?", ws), cid = ..Col("PlanRun", ws, plan, "correlationId")
		Do $$$AssertEquals(..Col("ShortageEpisode", ws, episode, "evidenceRevision"), 2, "the episode moves to evidence revision 2")
		Do $$$AssertEquals(..Col("DecisionIssue", ws, r1, "state"), "superseded", r1_" reads superseded")
		Set cancel = ..HandoffOf(ws, "decision_task_cancel", r1, 1)
		Do $$$AssertEquals(..Col("Handoff", ws, cancel, "payload"), {"note": "Contrast: superseded by r2"}.%ToJSON(), "its cancel carries the note")
		Do $$$AssertEquals(..Col("Handoff", ws, cancel, "correlationId"), cid, "the plan "_plan_" queued the cancel")
		Do $$$AssertEquals(..Col("DecisionIssue", ws, r2, "route")_" "_..Col("DecisionIssue", ws, r2, "correlationId"), "api "_cid, "the plan raised "_r2_" on route api")
		Do $$$AssertEquals(..RaiseColumn(ws, r2, "correlationId"), cid, "with its decision_issue_raise")
		Do $$$AssertEquals(..Count("SELECT COUNT(*) FROM Contrast_Data.Handoff WHERE workspaceId = ? AND kind = 'decision_flag_sync'", ws), syncs, "no flag sync: the part still wants a decision")
		Set body = {"decisionIssueId": (r1), "optionId": (row.rulesPick)}
		Do body.%Set("evidenceRevision", 1, "number")
		Set status = ..Http("POST", "/shortages/"_episode_"/decide", body, ..NewCid(), .answer)
		Set got = status_" "_$Select($IsObject(answer): answer.code_" "_$Select($IsObject(answer.details): answer.details.currentEvidenceRevision, 1: ""), 1: "")
		Do $$$AssertEquals(got, "409 stale_evidence 2", "a decision that names r1 is stale, with the current revision")

		// After the worker.
		Quit:'$$$AssertEquals(..AwaitHandoff(ws, cancel), "delivered", "the cancel "_cancel_" is delivered")
		Set issue = ..Issue(uid), note = "Contrast: superseded"
		Do $$$AssertEquals(issue.status_" "_issue.resolutionType, "closed manual", "the KPI's issue is closed by hand")
		Do $$$AssertEquals($Extract(issue.resolutionNote, 1, $Length(note)), note, "its note starts with "_note_" ("_issue.resolutionNote_")")
		Set response = ##class(EnsLib.Workflow.TaskResponse).%OpenId(task, 0)
		Do $$$AssertTrue($IsObject(response) && response.%TaskStatus.IsComplete && (response.%Action = "Cancelled"), "its task "_task_" is answered Cancelled")
		Set closed = $Extract($Select(issue.closeTime '= "": issue.closeTime, 1: issue.lastUpdatedTime), 1, 19)
		Do $$$AssertEquals(..Col("DecisionIssue", ws, r1, "productStatus")_" "_..Col("DecisionIssue", ws, r1, "productResolutionType"), "closed manual", r1_" records the product's status and resolution type")
		Do $$$AssertEquals($Extract(..Col("DecisionIssue", ws, r1, "closedAt"), 1, 19), closed, r1_" records when the product closed its issue")
		Do $$$AssertEquals(..Flag(part), 1, "the flag stays set")
		Do $$$AssertEquals(..KpiIssues(part), kpiIssues, "no other KPI issue is raised for "_part)
		Do ..AssertApiRow(ws, r2, "the successor", 0)
	} Catch ex {
		Do $$$AssertFailure("TestSupersede raised "_ex.DisplayString())
	}
}

/// AC-37 (b) and (c): unchanged evidence does not reopen a closed decision, a re-review trigger does. On a fresh default
/// first start the rules' pick of <code>di-1-PART001-1-r1</code> is decided. (b) Then the selection
/// <code>due_now</code> is released: every order PART001 blocks moves to <code>no_free_stock</code> with its
/// <code>needed</code> and <code>shortfall</code> unchanged (the reference's <code>afterReleaseOfDueNow</code>), the
/// episode's decision digest is the same, it stays <code>action_outstanding</code> at evidence revision 1, and no
/// decision issue or product issue is raised. (c) Then the settings hook moves the planning date to the next day: the
/// trigger <code>next_day_review</code> makes the episode <code>decision_required</code> again, with
/// <code>di-1-PART001-1-r2</code> raised through the issue API.
Method TestReReview()
{
	Try {
		Set ws = ..#WS, part = ..#PART, r1 = "di-1-"_part_"-1-r1"
		Quit:'..Fresh("TestReReview")
		Set extras = ..Extras()
		Quit:'$$$AssertTrue($IsObject(extras), "extras.json is at "_..#EXTRAS)
		Set reference = extras.afterReleaseOfDueNow.part001Blockers
		Set row = ..AwaitAnalysis(ws, r1, .deadline, .waited)
		Quit:'$$$AssertEquals(row.state, "awaiting_decision", r1_" reads awaiting_decision")
		Set episode = ..Episode(ws, part)
		Quit:'..Press(ws, r1)
		Quit:'$$$AssertEquals(..AwaitState(ws, r1, "decided,failed,cancelled,superseded"), "decided", r1_" reads decided")
		Do $$$AssertEquals(..Col("ShortageEpisode", ws, episode, "state"), "action_outstanding", "the episode's action is outstanding")

		// (b) The release of the orders due now.
		Set digest = ..Col("ShortageEpisode", ws, episode, "decisionDigest"), plan = ..Value("SELECT currentPlanId FROM Contrast_Data.Workspace WHERE id = ?", ws)
		Set issues = ..Count("SELECT COUNT(*) FROM Contrast_Data.DecisionIssue WHERE workspaceId = ?", ws), productIssues = ..Count("SELECT COUNT(*) FROM SC_Data.Issue")
		Do $$$AssertEquals(..Blockers(ws, plan, part, .before), reference.friday, "before the release "_reference.friday_" orders are blocked by "_part)
		Set status = ..Http("POST", "/releases/preview", {"selection": "due_now"}, ..NewCid(), .preview)
		Quit:'$$$AssertEquals(status, 200, "the preview of due_now answers 200")
		Set status = ..Http("POST", "/releases", {"previewToken": (preview.previewToken)}, ..NewCid(), .approval)
		Quit:'$$$AssertEquals(status, 201, "its approval answers 201 ("_$Select($IsObject(approval): $Extract(approval.%ToJSON(), 1, 200), 1: "")_")")
		Set after = ..Value("SELECT currentPlanId FROM Contrast_Data.Workspace WHERE id = ?", ws)
		Quit:'$$$AssertTrue(after '= plan, "the release published plan "_after)
		Do $$$AssertEquals(..Blockers(ws, after, part, .now), reference.after, "after it "_reference.after_" orders are blocked by "_part)
		Set kept = 0, order = ""
		For {
			Set order = $Order(before(order), 1, was)
			Quit:order=""
			Set is = $Get(now(order))
			If (is '= "") && ($List(is, 1) = "no_free_stock") && ($List(is, 2) = $List(was, 2)) && ($List(is, 3) = $List(was, 3)) Set kept = kept + 1
		}
		Do $$$AssertEquals(kept, reference.neededAndShortfallUnchanged, "every one moves to no_free_stock with needed and shortfall unchanged")
		Do $$$AssertEquals(..Col("ShortageEpisode", ws, episode, "decisionDigest"), digest, "the decision digest is unchanged")
		Do $$$AssertEquals(..Col("ShortageEpisode", ws, episode, "state")_" "_..Col("ShortageEpisode", ws, episode, "evidenceRevision"), "action_outstanding 1", "the episode stays action_outstanding at evidence revision 1")
		Do $$$AssertEquals(..Count("SELECT COUNT(*) FROM Contrast_Data.DecisionIssue WHERE workspaceId = ?", ws), issues, "no decision issue is raised")
		Do $$$AssertEquals(..Count("SELECT COUNT(*) FROM SC_Data.Issue"), productIssues, "no product issue is raised")
		Set sql = "SELECT COUNT(*) FROM Contrast_Data.Handoff WHERE workspaceId = ? AND correlationId = ? AND kind IN ('decision_issue_raise', 'decision_flag_sync', 'decision_task_cancel')"
		Do $$$AssertEquals(..Count(sql, ws, ..Col("PlanRun", ws, after, "correlationId")), 0, "and the release's plan queued nothing that would raise or close one")

		// (c) The next day's review.
		Quit:'$$$AssertStatusOK(##class(Contrast.Workspace).TestSettings(ws, {"planningDate": (..#NEXTDAY)}), "the planning date moves to "_..#NEXTDAY)
		Do $$$AssertEquals(..Col("ShortageEpisode", ws, episode, "state")_" "_..Col("ShortageEpisode", ws, episode, "lastTrigger"), "decision_required next_day_review", "the trigger next_day_review makes the episode decision_required again")
		Set r2 = ..Col("ShortageEpisode", ws, episode, "lastDecisionIssueId")
		Do $$$AssertEquals(r2, "di-1-"_part_"-1-r2", "with a new decision issue")
		Do $$$AssertEquals(..Col("DecisionIssue", ws, r2, "route"), "api", "raised through the issue API")
		Do $$$AssertTrue(..RaiseColumn(ws, r2, "id") '= "", "with its decision_issue_raise")
	} Catch ex {
		Do $$$AssertFailure("TestReReview raised "_ex.DisplayString())
	}
}

/// AC-38: a shortage that ends resolves its episode and cleans up the product side, and the parts short afterwards open
/// their own episodes. On a fresh default first start, while the decision task of <code>di-1-PART001-1-r1</code> is
/// open, the hand-off worker's item is held and the receipts hook records the reference's two receipts (each the
/// shipment's PART001 line only, at the line's quantity); then the worker's passes run until no row is queued. It
/// checks that:
/// <ul>
/// <li>the plan's orders and baskets by state are the reference's <code>fridayAfterTwoCaneReceipts</code>, with its
/// eligible PART001 units and open demand;</li>
/// <li><code>se-1-PART001-1</code> is <code>resolved</code> (audited <code>shortage_resolved</code>) and r1
/// <code>cancelled</code>;</li>
/// <li>a pass of the worker while the cancel is not yet due (the test puts its next attempt a minute later) runs the
/// <code>decision_flag_sync</code> that clears the flag: it answers "not yet", the row stays queued with no attempt
/// counted and its first "not yet" recorded;</li>
/// <li>with the cancel due again, the worker's passes deliver the <code>decision_task_cancel</code> before that flag
/// sync, which then counts one attempt: the "not yet" was not one;</li>
/// <li>the product issue is <code>closed</code>, <code>manual</code>, its note starting <code>Contrast: resolved</code>;
/// no open task of <code>ContrastDecisions</code> has <code>base/di-1-PART001-1-r1</code> as its subject, and the
/// decision task is answered <code>Cancelled</code>; then the flag reads false;</li>
/// <li>the episodes the reference opens are <code>decision_required</code> with its figures, each with its flag set and
/// a decision task of its own once the worker runs again;</li>
/// <li>once the product has recorded their analyses, the KPI's check forced again raises no issue and closes none,
/// and PART001 keeps its one KPI issue.</li>
/// </ul>
Method TestResolve()
{
	Set held = 0
	Try {
		Set ws = ..#WS, part = ..#PART, r1 = "di-1-"_part_"-1-r1"
		Quit:'..Fresh("TestResolve")
		Set extras = ..Extras()
		Quit:'$$$AssertTrue($IsObject(extras), "extras.json is at "_..#EXTRAS)
		Set reference = extras.fridayAfterTwoCaneReceipts
		Set row = ..AwaitAnalysis(ws, r1, .deadline, .waited)
		Quit:'$$$AssertEquals(row.state, "awaiting_decision", r1_" reads awaiting_decision")
		Set uid = row.productIssueUid, task = row.workflowTaskId, episode = ..Episode(ws, part), subject = ws_"/"_r1
		Quit:'$$$AssertTrue(..TaskOpen(task), "its decision task "_task_" is open")
		Set first = ..HandoffOf(ws, "decision_flag_sync", part, 1)
		Set held = ..Hold()
		Quit:'$$$AssertTrue(held, "the hand-off worker's item is held")
		Quit:'..Receive(ws, reference)

		// The plan.
		Set counts = ..PlanCounts(ws)
		For state = "ready", "short", "no_lasting_stock" {
			Set want = reference.counts.%Get(state)
			Do $$$AssertEquals(+counts.%Get(state).orders_" ("_(+counts.%Get(state).baskets)_")", want.orders_" ("_want.baskets_")", "the plan's "_state_" orders (baskets) are the reference's")
		}
		Do ##class(Contrast.Evidence).PartEvidence(ws, ..Generation(ws), part, .answer)
		Do $$$AssertEquals($Select($IsObject(answer): answer.stock.eligible_" "_answer.demand.allOpen, 1: ""), reference.part001.eligibleFreeUnitsAtPlanningBoundary_" "_reference.part001.openDemand, "eligible units of "_part_" against its open demand")
		Do $$$AssertEquals(..Col("ShortageEpisode", ws, episode, "state"), "resolved", episode_" is resolved")
		Do $$$AssertEquals(..Count("SELECT COUNT(*) FROM Contrast_Data.AuditEvent WHERE workspaceId = ? AND type = 'shortage_resolved' AND objectId = ?", ws, episode), 1, "and audited shortage_resolved")
		Do $$$AssertEquals(..Col("DecisionIssue", ws, r1, "state"), "cancelled", r1_" is cancelled")
		Set cancel = ..HandoffOf(ws, "decision_task_cancel", r1, 1), clear = ..HandoffOf(ws, "decision_flag_sync", part, 1)
		Do $$$AssertEquals(..Col("Handoff", ws, cancel, "payload"), {"note": "Contrast: resolved"}.%ToJSON(), "its cancel carries the note")
		Quit:'$$$AssertTrue((clear '= "") && (clear '= first), "a flag sync of "_part_" is queued to clear its flag")
		Set opened = reference.episodes.opened
		For i = 0:1:opened.%Size() - 1 {
			Set other = opened.%Get(i).partId, id = "di-1-"_other_"-1-r1"
			Do $$$AssertEquals(..Col("ShortageEpisode", ws, opened.%Get(i).episodeId, "state"), "decision_required", opened.%Get(i).episodeId_" opens in decision_required")
			Do $$$AssertEquals(..Col("DecisionIssue", ws, id, "route")_" "_..Col("DecisionIssue", ws, id, "state"), "kpi raising", id_" is raised on the KPI's route")
			Do $$$AssertTrue(..HandoffOf(ws, "decision_flag_sync", other, 1) '= "", "a flag sync of "_other_" is queued")
		}

		// A "not yet": with the cancel not due for a minute, one pass meets the flag sync while the cancel still waits.
		Quit:'..Postpone(ws, cancel, ..Now(60))
		Do ##class(Contrast.BS.HandoffWorker).TestRun()
		Set got = ..Col("Handoff", ws, clear, "state")_" "_..Col("Handoff", ws, clear, "attempts")_" "_(..Col("Handoff", ws, clear, "firstNotYetAt") '= "")
		Do $$$AssertEquals(got, "queued 0 1", "the flag sync's run while the cancel waits answers not yet: still queued, no attempt counted, its first not yet recorded")
		Do $$$AssertEquals(..Col("Handoff", ws, cancel, "state"), "queued", "the cancel still waits")
		Quit:'..Postpone(ws, cancel, ..Now())

		// The worker's passes.
		Quit:'$$$AssertTrue(..Drain(ws, .passes), "the worker's passes leave no row queued ("_passes_" passes)")
		Do $$$AssertEquals(..Col("Handoff", ws, cancel, "state")_" "_..Col("Handoff", ws, clear, "state"), "delivered delivered", "the cancel and the flag sync are delivered")
		Set cancelSeq = ..Value("SELECT seq FROM Contrast_Data.AuditEvent WHERE workspaceId = ? AND type = 'handoff_delivered' AND objectId = ?", ws, cancel)
		Set clearSeq = ..Value("SELECT seq FROM Contrast_Data.AuditEvent WHERE workspaceId = ? AND type = 'handoff_delivered' AND objectId = ?", ws, clear)
		Do $$$AssertTrue((cancelSeq '= "") && (clearSeq '= "") && (cancelSeq < clearSeq), "the cancel was delivered before the flag sync")
		Do $$$AssertEquals(..Col("Handoff", ws, clear, "attempts"), 1, "the flag sync counts one attempt")
		Set issue = ..Issue(uid), note = "Contrast: resolved"
		Do $$$AssertEquals(issue.status_" "_issue.resolutionType, "closed manual", "the product issue is closed by hand")
		Do $$$AssertEquals($Extract(issue.resolutionNote, 1, $Length(note)), note, "its note starts with "_note_" ("_issue.resolutionNote_")")
		Do $$$AssertEquals(..OpenTasks(subject), 0, "no open task of ContrastDecisions has the subject "_subject)
		Set response = ##class(EnsLib.Workflow.TaskResponse).%OpenId(task, 0)
		Do $$$AssertTrue($IsObject(response) && response.%TaskStatus.IsComplete && (response.%Action = "Cancelled"), "its decision task "_task_" is answered Cancelled")
		Do $$$AssertEquals(..Flag(part), 0, "contrastDecisionRequired reads false on "_part)
		Do ..Unhold(held)
		Set held = 0

		// The episodes the receipts open.
		For i = 0:1:opened.%Size() - 1 {
			Set other = opened.%Get(i).partId, id = "di-1-"_other_"-1-r1", want = ""
			For j = 0:1:reference.shortParts.%Size() - 1 {
				If reference.shortParts.%Get(j).part = other Set want = reference.shortParts.%Get(j)
			}
			If '$$$AssertTrue($IsObject(want), "the reference holds the shortage of "_other) Continue
			Set got = ..Value("SELECT ordersBlocked||' '||ordersLater||' '||ordersOnlyBlocker||' '||unitsShort FROM Contrast_Data.ShortageState WHERE workspaceId = ? AND episodeId = ? AND isCurrent = 1", ws, opened.%Get(i).episodeId)
			Do $$$AssertEquals(got, want.ordersBlocked_" "_want.ordersByDueGroup.later_" "_want.ordersOnlyBlocker_" "_want.unitsShort, opened.%Get(i).episodeId_": orders blocked, later, only blocker, units short")
			Set row = ..AwaitAnalysis(ws, id, .deadline, .waited)
			Do $$$AssertEquals(row.state, "awaiting_decision", id_" awaits its decision")
			Do $$$AssertEquals(..Flag(other), 1, "contrastDecisionRequired is set on "_other)
			Do $$$AssertEquals(..OpenTasks(ws_"/"_id), 1, id_" has its own decision task")
			Set issue = ..AwaitWorkflow(row.productIssueUid, ..Now(..#WAIT), .message, .recorded)
			Do $$$AssertTrue($IsObject(issue), "the product recorded the analysis of "_id_" ("_recorded_" "_message_")")
		}

		// The check forced once every analysis is recorded: PART001's flag is false, so it closes nothing and raises
		// nothing, and the part keeps its one KPI issue.
		Do ##class(Contrast.Product.Kpi).ForceIssueCheck(..#KPI, ..#CID, .code, .message, .counts)
		Do $$$AssertEquals($Select($IsObject(counts): counts.newIssue_" "_counts.closedIssue, 1: ""), "0 0", "the check forced after the clear raises no issue and closes none ("_..Counts(counts)_"; "_code_" "_message_")")
		Do $$$AssertEquals(..KpiIssues(part), 1, part_" keeps its one KPI issue")
	} Catch ex {
		Do $$$AssertFailure("TestResolve raised "_ex.DisplayString())
	}
	Do ..Unhold(held)
}

/// AC-72.2: the administrator's command that forgets the KPI issues our decisions closed, and the damp spell's issue
/// after a reset. On a fresh default first start with <code>CONTRAST_TEST_MODE=1</code>:
/// <ul>
/// <li>the first decision issues of PART001 and of the damp spell come from the product's KPIs; each is decided as the
/// page decides it (the rules' pick, and <code>inspect</code>), its issue reads closed and the flag sync that clears
/// its flag is delivered;</li>
/// <li>(d) <method>Contrast.Operator.ForgetKpiIssues</method> is first run with three faults in its way: the delete of
/// PART001's issue answered 500 (planted in test mode), the warehouse's entry holding another uid, and an entry of a
/// record type with no KPI issue search. It deletes the warehouse's issue and keeps its entry, reports the refused
/// delete and the refused search each on a line, keeps their entries, counts the two failures and answers an error. Run
/// again, it deletes PART001's issue and removes its entry, printing that line and the count. Then neither issue
/// exists, an entry whose record has no closed KPI issue is kept, and no row of ours was written by either run. After
/// a reset and the weather service's pass, generation 2's <code>di-2-PART001-1-r1</code> and <code>dh-2-ex-fixture-2026121103</code> have route <code>kpi</code> again:
/// each is linked to a new issue of its KPI, with no raise of ours;</li>
/// <li>run again while those two issues are open, the command deletes nothing and keeps their entries;</li>
/// <li>(b), the damp spell's half of the reset: after a second reset and the weather service's pass, generation 3's
/// <code>dh-3-ex-fixture-2026121103</code> goes through the issue API by its <code>humidity_issue_raise</code>, with
/// the uid <code>CONTRAST-H-&lt;installationId&gt;-3-ex-fixture-2026121103</code>, and awaits its decision; the KPI
/// issue that generation 2 left open reads <code>closed</code>, <code>manual</code>, its note starting
/// <code>Contrast: reset</code>.</li>
/// </ul>
/// On a start where the reset comes first, (b)'s row is <code>dh-2-</code>; here (d) comes first and takes generation 2,
/// so (b)'s row is generation 3's.
Method TestForgetKpiIssues()
{
	Set spare = 0
	Try {
		Set ws = ..#WS, part = ..#PART, location = ..#LOCATION
		Quit:'$$$AssertEquals(##class(Contrast.Setup).Setting("CONTRAST_TEST_MODE"), 1, "the test runs with CONTRAST_TEST_MODE=1: it asks for the weather service's pass after each reset")
		Quit:'..Fresh("TestForgetKpiIssues")
		Set r1 = "di-1-"_part_"-1-r1", h1 = "dh-1-"_..#SPELL

		// Generation 1: the first issues come from the KPIs, and are decided.
		Set row = ..AwaitAnalysis(ws, r1, .deadline, .waited)
		Quit:'$$$AssertEquals(row.route_" "_row.state, "kpi awaiting_decision", r1_" came by the KPI's route and awaits its decision")
		Set partUid = row.productIssueUid
		Set humidity = ..AwaitHumidity(ws, h1)
		Quit:'$$$AssertEquals(humidity.route_" "_humidity.state, "kpi awaiting_decision", h1_" came by the KPI's route and awaits its decision")
		Set dampUid = humidity.productIssueUid
		Set partSync = ..HandoffOf(ws, "decision_flag_sync", part, 1), dampSync = ..HandoffOf(ws, "humidity_flag_sync", location, 1)
		Quit:'..Press(ws, r1)
		Quit:'$$$AssertEquals(..AwaitState(ws, r1, "decided,failed,cancelled,superseded"), "decided", r1_" reads decided")
		Quit:'..Inspect(ws, h1)
		Quit:'$$$AssertEquals(..AwaitState(ws, h1, "decided,failed,cancelled,superseded"), "decided", h1_" reads decided")
		Set partClear = ..NextHandoff(ws, "decision_flag_sync", part, partSync), dampClear = ..NextHandoff(ws, "humidity_flag_sync", location, dampSync)
		Quit:'$$$AssertEquals(..AwaitHandoff(ws, partClear)_" "_..AwaitHandoff(ws, dampClear), "delivered delivered", "the flag syncs that clear the two flags ("_partClear_", "_dampClear_") are delivered")
		Do $$$AssertEquals(..Issue(partUid).status_" "_..Issue(dampUid).status, "closed closed", "both KPI issues read closed")
		Do $$$AssertEquals($Get(^Contrast.KpiIssued("Product", part))_" "_$Get(^Contrast.KpiIssued("Location", location)), partUid_" "_dampUid, "^Contrast.KpiIssued holds both")

		// (d) The command with a refused delete, an entry that holds another uid and a refused search; then again.
		Set shelf = ..#NOSEARCH, shelfId = ..#NOSEARCHID, other = ..#OTHERUID
		Set ^Contrast.KpiIssued("Product", ..#NOPART) = "CONTRAST-T-NO-ISSUE", spare = 1
		Set ^Contrast.KpiIssued("Location", location) = other
		Set ^Contrast.KpiIssued(shelf, shelfId) = "CONTRAST-T-NO-SEARCH"
		Set ^Contrast.TestFailAt("forget_delete", partUid) = {"code": 500, "text": "500 refused by the test"}.%ToJSON()
		Set audits = ..Count("SELECT COUNT(*) FROM Contrast_Data.AuditEvent"), handoffs = ..Count("SELECT COUNT(*) FROM Contrast_Data.Handoff")
		Set rows = ..Count("SELECT COUNT(*) FROM Contrast_Data.DecisionIssue")
		Set lines = ##class(Contrast.Test.Operator).Printed("ForgetKpiIssues", .sc)
		Kill ^Contrast.TestFailAt("forget_delete", partUid)
		Do $$$LogMessage("ForgetKpiIssues printed: "_$ListToString(lines, " | "))
		Set want = "2 searches or deletes of closed KPI issues failed"
		Do $$$AssertTrue($$$ISERR(sc) && ($System.Status.GetErrorText(sc) [ want), "(d), with the faults: ForgetKpiIssues answers an error saying "_want_" ("_$System.Status.GetErrorText(sc)_")")
		Do $$$AssertEquals(..Matching(lines, "deleted "_dampUid_", the closed KPI issue of Location "_location), 1, "(d), with the faults: the warehouse's closed issue is deleted, and the line does not say its entry was removed")
		Do $$$AssertEquals($Get(^Contrast.KpiIssued("Location", location)), other, "(d), with the faults: the warehouse's entry, which holds another uid, is kept")
		Do $$$AssertEquals(..Matching(lines, "not deleted: "_partUid_", the closed KPI issue of Product "_part_" (500 refused by the test)"), 1, "(d), with the faults: one line for the refused delete of "_part_"'s issue")
		Do $$$AssertEquals(..Matching(lines, "deleted "_partUid_", the closed KPI issue of Product "_part_"; its entry in ^Contrast.KpiIssued removed")_" "_$Get(^Contrast.KpiIssued("Product", part)), "0 "_partUid, "(d), with the faults: the refused delete is not reported as a deletion, and "_part_"'s entry is kept")
		Do $$$AssertEquals(..Issue(partUid).status, "closed", "(d), with the faults: "_part_"'s closed issue still exists in the product")
		Do $$$AssertEquals(..Matching(lines, "not searched: the KPI issues of "_shelf_" "_shelfId_" (0 no call made: no KPI issue search for "_shelf_")"), 1, "(d), with the faults: one line for the refused search")
		Do $$$AssertEquals($Get(^Contrast.KpiIssued(shelf, shelfId)), "CONTRAST-T-NO-SEARCH", "(d), with the faults: the entry whose search was refused is kept")
		Do $$$AssertEquals($ListGet(lines, $ListLength(lines))_" ("_$ListLength(lines)_" lines)", "1 closed KPI issue deleted; 2 searches or deletes failed (4 lines)", "(d), with the faults: then the count with the failures, and nothing else")
		Kill ^Contrast.KpiIssued(shelf, shelfId), ^Contrast.KpiIssued("Location", location)
		Set lines = ##class(Contrast.Test.Operator).Printed("ForgetKpiIssues", .sc)
		Do $$$LogMessage("ForgetKpiIssues printed: "_$ListToString(lines, " | "))
		Do $$$AssertStatusOK(sc, "(d): run again without the faults, ForgetKpiIssues answers OK")
		Do $$$AssertEquals(..Matching(lines, "deleted "_partUid_", the closed KPI issue of Product "_part_"; its entry in ^Contrast.KpiIssued removed"), 1, "(d): one line for the deletion of "_part_"'s issue")
		Do $$$AssertEquals($ListGet(lines, $ListLength(lines))_" ("_$ListLength(lines)_" lines)", "1 closed KPI issue deleted (2 lines)", "(d): then the count, and nothing else")
		Do $$$AssertEquals(..Count("SELECT COUNT(*) FROM SC_Data.Issue WHERE uid = ? OR uid = ?", partUid, dampUid), 0, "(d): neither issue exists in the product any more")
		Do $$$AssertEquals(..KpiIssues(part)_" "_..DampIssues(), "0 0", "(d): no issue of either KPI is left on "_part_" or the warehouse")
		Do $$$AssertEquals($Data(^Contrast.KpiIssued("Product", part))_" "_$Data(^Contrast.KpiIssued("Location", location)), "0 0", "(d): ^Contrast.KpiIssued holds no entry for an issue it deleted")
		Do $$$AssertEquals($Get(^Contrast.KpiIssued("Product", ..#NOPART)), "CONTRAST-T-NO-ISSUE", "(d): an entry whose record has no closed KPI issue is kept")
		Kill ^Contrast.KpiIssued("Product", ..#NOPART)
		Set spare = 0
		Set now = ..Count("SELECT COUNT(*) FROM Contrast_Data.AuditEvent")_" "_..Count("SELECT COUNT(*) FROM Contrast_Data.Handoff")_" "_..Count("SELECT COUNT(*) FROM Contrast_Data.DecisionIssue")
		Do $$$AssertEquals(now, audits_" "_handoffs_" "_rows, "(d): no row of ours is written (audit rows, hand-offs, decision issues)")
		Do $$$AssertEquals(..Col("DecisionIssue", ws, r1, "productIssueUid")_" "_..Col("DecisionIssue", ws, h1, "productIssueUid"), partUid_" "_dampUid, "(d): our decided rows keep the uids of their issues")
		Quit:'..Reset(2)
		Do $$$AssertStatusOK(##class(Contrast.BS.WeatherService).TestRun(), "(d): the weather service's pass runs")
		Set r2 = "di-2-"_part_"-1-r1", h2 = "dh-2-"_..#SPELL
		Set row = ..AwaitAnalysis(ws, r2, .deadline, .waited)
		Do $$$AssertEquals(row.route, "kpi", "(d): "_r2_" has route kpi again")
		Quit:'$$$AssertEquals(row.state, "awaiting_decision", "(d): "_r2_" awaits its decision")
		Set partUid2 = row.productIssueUid, issue = ..Issue(partUid2)
		Do $$$AssertEquals(issue.triggerType_" "_issue.triggerObjectId_" "_issue.impactedObjectId, "KPI "_..#KPI_" "_part, "(d): "_r2_" is linked to a new issue of the KPI on "_part_" ("_partUid2_")")
		Do $$$AssertEquals(..RaiseColumn(ws, r2, "id"), "", "(d): with no raise hand-off of ours")
		Do $$$AssertEquals($Get(^Contrast.KpiIssued("Product", part)), partUid2, "(d): ^Contrast.KpiIssued holds the new issue of "_part)
		Set humidity = ..AwaitHumidity(ws, h2)
		Do $$$AssertEquals(humidity.route, "kpi", "(d): "_h2_" has route kpi again")
		Quit:'$$$AssertEquals(humidity.state, "awaiting_decision", "(d): "_h2_" awaits its decision")
		Set dampUid2 = humidity.productIssueUid, issue = ..Issue(dampUid2)
		Do $$$AssertEquals(issue.triggerType_" "_issue.triggerObjectId_" "_issue.impactedObjectId, "KPI "_..#DAMPKPI_" "_location, "(d): "_h2_" is linked to a new issue of the damp spell KPI ("_dampUid2_")")
		Do $$$AssertEquals(..Count("SELECT COUNT(*) FROM Contrast_Data.Handoff WHERE workspaceId = ? AND kind = 'humidity_issue_raise' AND objectId = ?", ws, h2), 0, "(d): with no humidity_issue_raise")
		Do $$$AssertEquals($Get(^Contrast.KpiIssued("Location", location)), dampUid2, "(d): ^Contrast.KpiIssued holds the new issue of the warehouse")

		// The command again, while those issues are open.
		Set lines = ##class(Contrast.Test.Operator).Printed("ForgetKpiIssues", .sc)
		Do $$$AssertStatusOK(sc, "run again, ForgetKpiIssues answers OK")
		Do $$$AssertEquals($ListToString(lines, " | "), "0 closed KPI issues deleted", "run again while the KPI issues are open, it deletes nothing")
		Do $$$AssertEquals(..KpiIssues(part, 1)_" "_..DampIssues(1), "1 1", "both open KPI issues still exist")
		Do $$$AssertEquals($Get(^Contrast.KpiIssued("Product", part))_" "_$Get(^Contrast.KpiIssued("Location", location)), partUid2_" "_dampUid2, "and both entries are kept")

		// (b) The damp spell's half of the reset: the next generation's issue goes through the issue API.
		Quit:'..Reset(3)
		Do $$$AssertStatusOK(##class(Contrast.BS.WeatherService).TestRun(), "(b): the weather service's pass runs")
		Set h3 = "dh-3-"_..#SPELL, want = "CONTRAST-H-"_$Get(^Contrast.Config("installationId"))_"-3-"_..#SPELL
		Do $$$AssertEquals(..Col("DecisionIssue", ws, h3, "route")_" "_..Col("DecisionIssue", ws, h3, "productIssueUid"), "api "_want, "(b): "_h3_" has route api and the uid "_want)
		Do $$$AssertEquals(..Count("SELECT COUNT(*) FROM Contrast_Data.Handoff WHERE workspaceId = ? AND kind = 'humidity_issue_raise' AND objectId = ?", ws, h3), 1, "(b): raised by its humidity_issue_raise")
		Set humidity = ..AwaitHumidity(ws, h3)
		Do $$$AssertEquals(humidity.state, "awaiting_decision", "(b): "_h3_" awaits its decision")
		Set issue = ..Issue(want)
		Do $$$AssertEquals(issue.triggerType_" "_issue.processName, "externalEvent Contrast.BP.HumidityAnalysis", "(b): its issue was raised through the issue API as an external event, with the humidity analysis process")
		Do $$$AssertEquals(..Col("DecisionIssue", ws, "di-3-"_part_"-1-r1", "route"), "api", "(b): and di-3-"_part_"-1-r1 has route api, as AC-72.1 has it")
		Set issue = ..AwaitClosed(dampUid2), note = "Contrast: reset"
		Do $$$AssertEquals(issue.status_" "_issue.resolutionType, "closed manual", "(b): the damp spell's KPI issue of generation 2 is closed by hand")
		Do $$$AssertEquals($Extract(issue.resolutionNote, 1, $Length(note)), note, "(b): its note starts with "_note_" ("_issue.resolutionNote_")")
	} Catch ex {
		Do $$$AssertFailure("TestForgetKpiIssues raised "_ex.DisplayString())
	}
	If spare {
		Kill ^Contrast.KpiIssued("Product", ..#NOPART), ^Contrast.KpiIssued(..#NOSEARCH, ..#NOSEARCHID), ^Contrast.TestFailAt("forget_delete")
		Kill:$Get(^Contrast.KpiIssued("Location", ..#LOCATION))=..#OTHERUID ^Contrast.KpiIssued("Location", ..#LOCATION)
	}
}

/// A visitor who is gone leaves no issue behind (a visitor's workspace expiring with its analysis in flight). On a
/// start with <code>CONTRAST_TEST_MODE=1</code>, a visitor is admitted and its Friday workspace made; the analyse
/// route's work, done as the route does it (under the workspace's lock, in one transaction), raises the PART001
/// shortage's issue in the product through the issue API, and the test waits until it awaits its decision. Then:
/// <ul>
/// <li>housekeeping's pass at a time 25 hours later (<method>Contrast.BS.Housekeeping.TestRun</method> with that time)
/// expires the visitor and its workspace, and the decision issue reads <code>cancelled</code> with a
/// <code>decision_task_cancel</code> queued;</li>
/// <li>once the worker has delivered the cancel, the product issue reads <code>closed</code>, <code>manual</code>, its
/// note starting <code>Contrast: expired</code>, and its decision task is answered <code>Cancelled</code>;</li>
/// <li>a second pass, past the purge's delay, purges the workspace: no decision issue row of it is left.</li>
/// </ul>
/// Skipped, with a sentence that says why, while housekeeping has no <code>TestRun</code> (no pass can expire the
/// visitor then), and while the analysis in a visitor's workspace answers that it is not built (no issue of a
/// visitor can be raised then).
Method TestVisitorExpires()
{
	Try {
		If '##class(%Dictionary.CompiledMethod).%ExistsId("Contrast.BS.Housekeeping||TestRun") {
			Do $$$AssertSkipped("housekeeping's TestRun(nowUtc) is not built yet, so no pass can expire a visitor")
			Quit
		}
		Quit:'$$$AssertEquals(##class(Contrast.Setup).Setting("CONTRAST_TEST_MODE"), 1, "the test runs with CONTRAST_TEST_MODE=1: it calls housekeeping's test hook")
		Set cid = ..NewCid(), part = ..#PART
		Quit:'$$$AssertStatusOK(##class(Contrast.Workspace).IssueVisitor("198.51.100.81", cid, .visitor, .token, .planId), "a visitor is admitted")
		Quit:'$$$AssertStatusOK(##class(Contrast.Workspace).VisitorWorkspace(visitor, "friday", cid, .ws), "its Friday workspace is made")
		Set episode = ..Episode(ws, part)
		Quit:'$$$AssertTrue(episode '= "", "the visitor's first plan opened the shortage of "_part)
		Set generation = ..Generation(ws)

		// The analyse route's work, as the route does it.
		Quit:'$$$AssertTrue(##class(Contrast.Workspace).Lock(ws), "the workspace's lock is granted")
		Set sc = $$$OK, level = $TLevel
		Try {
			TStart
			Set sc = ##class(Contrast.Shortage).Analyse(ws, generation, episode, cid, .operation)
			If $$$ISOK(sc) { TCommit } Else { TRollback 1 }
		} Catch ex {
			Set sc = ex.AsStatus()
		}
		While $TLevel > level { TRollback 1 }
		Do ##class(Contrast.Workspace).Unlock(ws)
		If $$$ISERR(sc) && ($System.Status.GetErrorText(sc) [ "not built: analysis outside the base workspace") {
			Do $$$AssertSkipped("the analysis in a visitor's workspace is not built yet, so no issue of a visitor can be raised")
			Quit
		}
		Quit:'$$$AssertStatusOK(sc, "the analysis of "_episode_" is asked for in "_ws)
		Set di = ..Col("ShortageEpisode", ws, episode, "lastDecisionIssueId")
		Quit:'$$$AssertTrue(di '= "", "the episode has its decision issue")
		Set row = ..AwaitAnalysis(ws, di, .deadline, .waited)
		Quit:'$$$AssertEquals(row.state, "awaiting_decision", di_" of "_ws_" awaits its decision ("_..RaiseSummary(ws, di)_")")
		Set uid = row.productIssueUid, task = row.workflowTaskId
		Do $$$AssertEquals($Extract(uid, 1, 11), "CONTRAST-D-", "its issue was raised through the issue API ("_uid_")")

		// Housekeeping's pass a day and an hour later.
		Set later = $Translate(..Now(25 * 3600), " ", "T")_"Z"
		Quit:'$$$AssertStatusOK(##class(Contrast.BS.Housekeeping).TestRun(later), "housekeeping's pass at "_later_" runs")
		Do $$$AssertEquals(..Value("SELECT state FROM Contrast_Data.Visitor WHERE visitorId = ?", visitor), "expired", "the visitor is expired")
		Do $$$AssertEquals(..Value("SELECT state FROM Contrast_Data.Workspace WHERE id = ?", ws), "expired", "its workspace is expired")
		Do $$$AssertEquals(..Col("DecisionIssue", ws, di, "state"), "cancelled", di_" is cancelled")
		Set cancel = ..HandoffOf(ws, "decision_task_cancel", di, 1)
		Quit:'$$$AssertTrue(cancel '= "", "a decision_task_cancel of "_di_" is queued")
		Quit:'$$$AssertEquals(..AwaitHandoff(ws, cancel), "delivered", "the cancel "_cancel_" is delivered")
		Set issue = ..Issue(uid), note = "Contrast: expired"
		Do $$$AssertEquals(issue.status_" "_issue.resolutionType, "closed manual", "the product issue is closed by hand")
		Do $$$AssertEquals($Extract(issue.resolutionNote, 1, $Length(note)), note, "its note starts with "_note_" ("_issue.resolutionNote_")")
		Set response = $Select(task '= "": ##class(EnsLib.Workflow.TaskResponse).%OpenId(task, 0), 1: "")
		Do $$$AssertTrue($IsObject(response) && response.%TaskStatus.IsComplete && (response.%Action = "Cancelled"), "its decision task "_task_" is answered Cancelled")

		// A second pass, past the purge's delay.
		Set purge = $Translate(..Now(27 * 3600), " ", "T")_"Z"
		Quit:'$$$AssertStatusOK(##class(Contrast.BS.Housekeeping).TestRun(purge), "housekeeping's pass at "_purge_" runs")
		Do $$$AssertEquals(..Value("SELECT state FROM Contrast_Data.Workspace WHERE id = ?", ws), "purged", "the workspace is purged")
		Do $$$AssertEquals(..Count("SELECT COUNT(*) FROM Contrast_Data.DecisionIssue WHERE workspaceId = ?", ws), 0, "no decision issue row of it is left")
	} Catch ex {
		Do $$$AssertFailure("TestVisitorExpires raised "_ex.DisplayString())
	}
}

/// AC-36, a decision accepted once and only against current evidence: on a fresh first start, once
/// <code>di-1-PART001-1-r1</code> awaits its decision, a decision that names evidence revision 2 answers
/// <code>409 stale_evidence</code> with <code>details.currentEvidenceRevision</code> 1. The rules' pick is then
/// decided, as the thin slice decides it, and once the row reads <code>decided</code> the same decision sent again
/// with a new key answers <code>409 already_decided</code>, and one naming revision 2 still
/// <code>409 stale_evidence</code> with the current revision 1. No refused call records anything
/// (<method>DecisionMarks</method>).
Method TestDecisionGuards()
{
	Try {
		Set ws = ..#WS, part = ..#PART, r1 = "di-1-"_part_"-1-r1"
		Quit:'..Fresh("TestDecisionGuards")
		Set row = ..AwaitAnalysis(ws, r1, .deadline, .waited)
		Quit:'$$$AssertEquals(row.state, "awaiting_decision", r1_" reads awaiting_decision")
		Set episode = ..Col("DecisionIssue", ws, r1, "episodeId")
		Set marks = ..DecisionMarks(ws, r1)
		Do ..AssertDecideRefused(ws, episode, r1, row.rulesPick, 2, 409, "stale_evidence", "currentEvidenceRevision", 1, "a decision naming evidence revision 2")
		Do $$$AssertEquals(..DecisionMarks(ws, r1), marks, "the refused decision recorded nothing")
		Quit:'..Press(ws, r1)
		Quit:'$$$AssertEquals(..AwaitState(ws, r1, "decided,failed,cancelled,superseded"), "decided", r1_" reads decided")
		Set marks = ..DecisionMarks(ws, r1)
		Do ..AssertDecideRefused(ws, episode, r1, row.rulesPick, 1, 409, "already_decided", "", "", "the same decision again, with a new key")
		Do ..AssertDecideRefused(ws, episode, r1, row.rulesPick, 2, 409, "stale_evidence", "currentEvidenceRevision", 1, "a decision naming evidence revision 2 once decided")
		Do $$$AssertEquals(..DecisionMarks(ws, r1), marks, "the refused decisions recorded nothing")
		Do $$$AssertEquals(..Col("DecisionIssue", ws, r1, "selectedOption"), row.rulesPick, "the first decision stands")
	} Catch ex {
		Do $$$AssertFailure("TestDecisionGuards raised "_ex.DisplayString())
	}
}

/// AC-36, a decision while the first one is still being handed to the product: on a fresh first start, once
/// <code>di-1-PART001-1-r1</code> awaits its decision, the hand-off worker is held and the rules' pick is decided
/// (<code>202</code>): the row reads <code>deciding</code> and its <code>decision_complete</code> is queued. A second
/// decision with a new key answers <code>409 already_decided</code>, records nothing, and leaves the row
/// <code>deciding</code> and the hand-off queued.
Method TestDecideWhileDeciding()
{
	Set held = 0
	Try {
		Set ws = ..#WS, part = ..#PART, r1 = "di-1-"_part_"-1-r1"
		Quit:'..Fresh("TestDecideWhileDeciding")
		Set row = ..AwaitAnalysis(ws, r1, .deadline, .waited)
		Quit:'$$$AssertEquals(row.state, "awaiting_decision", r1_" reads awaiting_decision")
		Set held = ..Hold()
		Quit:'$$$AssertTrue(held, "the hand-off worker is held")
		Quit:'$$$AssertTrue(..HeldStopped(..#WORKERSTOP), "no job of the hand-off worker is left running")
		Set episode = ..Col("DecisionIssue", ws, r1, "episodeId")
		Quit:'..Press(ws, r1)
		Do $$$AssertEquals(..Col("DecisionIssue", ws, r1, "state"), "deciding", r1_" reads deciding")
		Set complete = ..HandoffOf(ws, "decision_complete", r1, 1)
		Quit:'$$$AssertEquals(..Col("Handoff", ws, complete, "state"), "queued", "its decision_complete "_complete_" is still queued")
		Set marks = ..DecisionMarks(ws, r1)
		Do ..AssertDecideRefused(ws, episode, r1, row.rulesPick, 1, 409, "already_decided", "", "", "a decision while deciding")
		Do $$$AssertEquals(..DecisionMarks(ws, r1), marks, "the refused decision recorded nothing")
		Do $$$AssertEquals(..Col("DecisionIssue", ws, r1, "state")_" "_..Col("Handoff", ws, complete, "state"), "deciding queued", r1_" still reads deciding, its decision_complete queued")
	} Catch ex {
		Do $$$AssertFailure("TestDecideWhileDeciding raised "_ex.DisplayString())
	}
	Do ..Unhold(held)
}

/// AC-36, a decision on superseded evidence: on a fresh first start, while <code>di-1-PART001-1-r1</code> awaits its
/// decision, the settings hook moves the planning date to the next day, so the episode moves to evidence revision 2
/// and r1 is <code>superseded</code>. A decision on r1 naming the current revision 2 answers
/// <code>409 stale_evidence</code> with <code>details.currentEvidenceRevision</code> 2, as does one naming its own
/// revision 1, and neither records anything.
Method TestDecideSuperseded()
{
	Try {
		Set ws = ..#WS, part = ..#PART, r1 = "di-1-"_part_"-1-r1"
		Quit:'..Fresh("TestDecideSuperseded")
		Set row = ..AwaitAnalysis(ws, r1, .deadline, .waited)
		Quit:'$$$AssertEquals(row.state, "awaiting_decision", r1_" reads awaiting_decision")
		Set episode = ..Col("DecisionIssue", ws, r1, "episodeId")
		Quit:'$$$AssertStatusOK(##class(Contrast.Workspace).TestSettings(ws, {"planningDate": (..#NEXTDAY)}), "the planning date moves to "_..#NEXTDAY)
		Quit:'$$$AssertEquals(..Col("ShortageEpisode", ws, episode, "evidenceRevision")_" "_..Col("DecisionIssue", ws, r1, "state"), "2 superseded", "the episode moves to evidence revision 2 and "_r1_" reads superseded")
		Set marks = ..DecisionMarks(ws, r1)
		Do ..AssertDecideRefused(ws, episode, r1, row.rulesPick, 2, 409, "stale_evidence", "currentEvidenceRevision", 2, "a decision on the superseded "_r1_" at revision 2")
		Do ..AssertDecideRefused(ws, episode, r1, row.rulesPick, 1, 409, "stale_evidence", "currentEvidenceRevision", 2, "a decision on the superseded "_r1_" at its revision 1")
		Do $$$AssertEquals(..DecisionMarks(ws, r1), marks, "the refused decisions recorded nothing")
		Do $$$AssertEquals(..Col("DecisionIssue", ws, r1, "state"), "superseded", r1_" still reads superseded")
	} Catch ex {
		Do $$$AssertFailure("TestDecideSuperseded raised "_ex.DisplayString())
	}
}

/// AC-36, a decision before the issue is analysed: on a fresh first start, once <code>di-1-PART001-1-r1</code> awaits
/// its decision, the hand-off worker is held and the settings hook moves the planning date to the next day. The plan
/// it publishes raises <code>di-1-PART001-1-r2</code> through the issue API, and with the worker held from that plan on
/// its raise is never handed to the product, so r2 stays <code>raising</code>. (The fixture's own first plan cannot be
/// held: the first start's worker has delivered its flag sync before any test runs, and the product's KPI then raises
/// the issue.) A decision on r2 at the current revision answers <code>409 invalid_state</code> with
/// <code>details.state</code> <code>raising</code>, records nothing, and leaves r2 <code>raising</code>.
Method TestDecideWhileRaising()
{
	Set held = 0
	Try {
		Set ws = ..#WS, part = ..#PART, r1 = "di-1-"_part_"-1-r1", r2 = "di-1-"_part_"-1-r2"
		Quit:'..Fresh("TestDecideWhileRaising")
		Set row = ..AwaitAnalysis(ws, r1, .deadline, .waited)
		Quit:'$$$AssertEquals(row.state, "awaiting_decision", r1_" reads awaiting_decision")
		Set held = ..Hold()
		Quit:'$$$AssertTrue(held, "the hand-off worker is held")
		Quit:'$$$AssertTrue(..HeldStopped(..#WORKERSTOP), "no job of the hand-off worker is left running")
		Set episode = ..Col("DecisionIssue", ws, r1, "episodeId")
		Quit:'$$$AssertStatusOK(##class(Contrast.Workspace).TestSettings(ws, {"planningDate": (..#NEXTDAY)}), "the planning date moves to "_..#NEXTDAY)
		Quit:'$$$AssertEquals(..Col("DecisionIssue", ws, r2, "state")_" "_..Col("DecisionIssue", ws, r2, "route"), "raising api", r2_" is raised through the issue API and reads raising")
		Set raise = ..RaiseColumn(ws, r2, "id")
		Do $$$AssertEquals(..Col("Handoff", ws, raise, "state"), "queued", "its raise "_raise_" is queued")
		Set marks = ..DecisionMarks(ws, r2)
		Do ..AssertDecideRefused(ws, episode, r2, ..Col("DecisionIssue", ws, r2, "rulesPick"), 2, 409, "invalid_state", "state", "raising", "a decision on "_r2_" while raising")
		Do $$$AssertEquals(..DecisionMarks(ws, r2), marks, "the refused decision recorded nothing")
		Do $$$AssertEquals(..Col("DecisionIssue", ws, r2, "state")_" "_..Col("Handoff", ws, raise, "state"), "raising queued", r2_" still reads raising, its raise queued")
	} Catch ex {
		Do $$$AssertFailure("TestDecideWhileRaising raised "_ex.DisplayString())
	}
	Do ..Unhold(held)
}

/// AC-36, an option that is not legal: on a fresh first start, once <code>di-1-PART001-1-r1</code> awaits its decision,
/// the settings hook moves the planning date to 9 Dec, when no PART001 shipment is past its committed date (the
/// reference's committed dates). The plan raises <code>di-1-PART001-1-r2</code>; once the product has analysed it, its
/// legal options are <code>B,C</code>, the product's analysis keeps the scenarios <code>B</code> and <code>C</code>,
/// the letters never renumbered, its one decision task has no actions of its own (the decision is made on Contrast's
/// page, as for every decision task), and the rules' pick is not "Ask the dock". A decision of <code>ask_dock</code>
/// answers <code>409 option_not_legal</code> and records nothing.
Method TestDecideOptionNotLegal()
{
	Try {
		Set ws = ..#WS, part = ..#PART, r1 = "di-1-"_part_"-1-r1", r2 = "di-1-"_part_"-1-r2", date = "2026-12-09"
		Quit:'..Fresh("TestDecideOptionNotLegal")
		Set extras = ..Extras()
		Quit:'$$$AssertTrue($IsObject(extras), "extras.json is at "_..#EXTRAS)
		Do $$$AssertEquals(..PastCommitted(extras, part, date), 0, "by the reference no "_part_" shipment is past its committed date on "_date)
		Set row = ..AwaitAnalysis(ws, r1, .deadline, .waited)
		Quit:'$$$AssertEquals(row.state, "awaiting_decision", r1_" reads awaiting_decision")
		Set episode = ..Col("DecisionIssue", ws, r1, "episodeId")
		Quit:'$$$AssertStatusOK(##class(Contrast.Workspace).TestSettings(ws, {"planningDate": (date)}), "the planning date moves to "_date)
		Set later = ..AwaitAnalysis(ws, r2, .deadline, .waited)
		Quit:'$$$AssertEquals(later.state, "awaiting_decision", r2_" awaits its decision ("_..RaiseSummary(ws, r2)_")")
		Do $$$AssertEquals(later.legalOptions, "B,C", r2_"'s legal options are B and C")
		Do $$$AssertNotEquals(later.rulesPick, ..#OPTIONASK, "the rules' pick is not "_..#OPTIONASK_" ("_later.rulesPick_")")
		Set issue = ..AwaitWorkflow(later.productIssueUid, ..Now(..#WAIT), .message, .recorded)
		If $$$AssertTrue($IsObject(issue) && $IsObject(issue.latestAnalysis), "the product recorded the analysis of "_r2_" ("_recorded_" "_message_")") {
			Set letters = ""
			If $IsObject(issue.latestAnalysis.scenarios) {
				Set it = issue.latestAnalysis.scenarios.%GetIterator()
				While it.%GetNext(, .scenario) { Set letters = letters_$Select(letters = "": "", 1: ",")_scenario.optionNumber }
			}
			Do $$$AssertEquals(letters, "B,C", "its analysis keeps the scenarios B and C, the letters not renumbered")
			Set first = ..FirstTask(issue.latestAnalysis.tSessionId, .count, .subject, .actions)
			Do $$$AssertEquals(count_" "_actions, "1 ", "its one decision task has no actions of its own: the decision is made on Contrast's page")
		}
		Set marks = ..DecisionMarks(ws, r2)
		Do ..AssertDecideRefused(ws, episode, r2, ..#OPTIONASK, 2, 409, "option_not_legal", "", "", "a decision of "_..#OPTIONASK_" on "_r2)
		Do $$$AssertEquals(..DecisionMarks(ws, r2), marks, "the refused decision recorded nothing")
		Do $$$AssertEquals(..Col("DecisionIssue", ws, r2, "state"), "awaiting_decision", r2_" still awaits its decision")
	} Catch ex {
		Do $$$AssertFailure("TestDecideOptionNotLegal raised "_ex.DisplayString())
	}
}

// ---- Helpers ----

/// The longest a test waits for the job of the held hand-off worker to end, in seconds: the production retries a stop
/// that did not end within its own ten seconds about two minutes later.
Parameter WORKERSTOP = 180;

/// The option of "Ask the dock".
Parameter OPTIONASK = "ask_dock";

/// Sends <code>POST /shortages/{episodeId}/decide</code> for decision issue <var>id</var> with option
/// <var>option</var> and evidence revision <var>revision</var>, with a new key, and asserts the refusal: the status
/// <var>status</var>, the code <var>code</var>, and when <var>detail</var> is given that <code>details</code> holds
/// it with the value <var>value</var>; the body's correlation id is the request's.
Method AssertDecideRefused(ws As %String, episode As %String, id As %String, option As %String, revision As %Integer, status As %Integer, code As %String, detail As %String, value As %String, what As %String)
{
	Set body = {"decisionIssueId": (id), "optionId": (option)}
	Do body.%Set("evidenceRevision", revision, "number")
	Set cid = ..NewCid()
	Set got = ..Http("POST", "/shortages/"_episode_"/decide", body, cid, .answer)
	Set text = got_" "_$Select($IsObject(answer): answer.code, 1: "")
	If detail '= "" Set text = text_" "_detail_" "_$Select($IsObject(answer) && $IsObject(answer.details): answer.details.%Get(detail), 1: "")
	Do $$$AssertEquals(text, status_" "_code_$Select(detail '= "": " "_detail_" "_value, 1: ""), what_" answers "_status_" "_code)
	Do $$$AssertEquals($Select($IsObject(answer): answer.correlationId, 1: ""), cid, what_": the error carries the request's correlation id")
}

/// What a decision on decision issue <var>id</var> writes, in one line to compare before and after a refused call: the
/// workspace's revision and decisions, the row's state, choice and decision time, its episode's state, choice and
/// decision time, and the workspace's counts of <code>decision_recorded</code> audit events, decision operations,
/// <code>decision_complete</code> hand-offs and stored answers of request keys.
ClassMethod DecisionMarks(ws As %String, id As %String) As %String
{
	Set episode = ..Col("DecisionIssue", ws, id, "episodeId")
	Set out = "revision "_..Value("SELECT revision FROM Contrast_Data.Workspace WHERE id = ?", ws)_"; decisions "_..Value("SELECT decisionsTotal FROM Contrast_Data.Workspace WHERE id = ?", ws)
	Set out = out_"; row "_..Col("DecisionIssue", ws, id, "state")_" "_..Col("DecisionIssue", ws, id, "selectedOption")_" "_..Col("DecisionIssue", ws, id, "decidedAt")
	Set out = out_"; episode "_..Col("ShortageEpisode", ws, episode, "state")_" "_..Col("ShortageEpisode", ws, episode, "lastOption")_" "_..Col("ShortageEpisode", ws, episode, "decidedAt")
	Set out = out_"; decision_recorded "_..Count("SELECT COUNT(*) FROM Contrast_Data.AuditEvent WHERE workspaceId = ? AND type = 'decision_recorded'", ws)
	Set out = out_"; decision operations "_..Count("SELECT COUNT(*) FROM Contrast_Data.Operation WHERE workspaceId = ? AND kind = 'decision'", ws)
	Set out = out_"; decision_complete "_..Count("SELECT COUNT(*) FROM Contrast_Data.Handoff WHERE workspaceId = ? AND kind = 'decision_complete'", ws)
	Quit out_"; stored answers "_..Count("SELECT COUNT(*) FROM Contrast_Data.RequestKey WHERE workspaceId = ?", ws)
}

/// How many of the reference's undelivered shipments with a line of <var>part</var> (the demonstration order's
/// <code>inboundForBlockers</code>, which lists every one for the parts that block it) are past their committed date
/// on <var>date</var> (<code>YYYY-MM-DD</code>): committed on an earlier day. -1 when the list is missing.
ClassMethod PastCommitted(extras As %DynamicObject, part As %String, date As %String) As %Integer
{
	Set inbound = extras.demonstrationOrder.inboundForBlockers
	If '$IsObject(inbound) Quit -1
	Set n = 0, it = inbound.%GetIterator()
	While it.%GetNext(, .entry) {
		Set has = 0, lines = entry.lines.%GetIterator()
		While lines.%GetNext(, .line) { If line.part = part Set has = 1 }
		Set day = $Extract(entry.committed, 1, 10)
		If has && (day '= "") && (day ']] date) && (day '= date) Set n = n + 1
	}
	Quit n
}

/// The reference's figures, from the copy the harness puts in the container; "" when it is missing or not JSON.
ClassMethod Extras() As %DynamicObject
{
	If '##class(%File).Exists(..#EXTRAS) Quit ""
	Set file = ##class(%Stream.FileCharacter).%New()
	Set file.TranslateTable = "UTF8"
	If $$$ISERR(file.LinkToFile(..#EXTRAS)) Quit ""
	Try {
		Set x = ##class(%DynamicAbstractObject).%FromJSON(file)
	} Catch {
		Set x = ""
	}
	Quit x
}

/// The shipment the rules' pick names for <var>part</var>, from the reference: of the inbound shipments of the
/// demonstration order's blockers, the one whose receipt, by its reference effect, makes orders due now (overdue or
/// due today) ready and no ready order short: of several the one that makes the most such orders ready, then the one
/// expected on the earliest day, then the lowest id. With none, the one past its committed date with the most units
/// of the part. Returns its id and quantity, or "" for both.
ClassMethod PickShipment(extras As %DynamicObject, part As %String, Output shipment As %String, Output quantity As %Integer)
{
	Set shipment = "", quantity = "", late = "", lateQuantity = ""
	Set inbound = extras.demonstrationOrder.inboundForBlockers
	Quit:'$IsObject(inbound)
	If $IsObject(extras.effects) {
		Set it = extras.effects.%GetIterator()
		While it.%GetNext(, .effect) {
			Set effects(effect.shipmentId) = effect
		}
	}
	Set it = inbound.%GetIterator()
	While it.%GetNext(, .entry) {
		Set units = "", lines = entry.lines.%GetIterator()
		While lines.%GetNext(, .line) {
			If (line.part = part) && ((units = "") || (line.qty > units)) Set units = line.qty
		}
		Continue:units=""
		If entry.pastCommitted && ((lateQuantity = "") || (units > lateQuantity)) Set late = entry.shipment, lateQuantity = units
		Set effect = $Get(effects(entry.shipment))
		Continue:'$IsObject(effect)
		Set dueNow = effect.gainedByDueGroup.overdue + effect.gainedByDueGroup.today
		Continue:(effect.ordersLost>0)||(dueNow<1)
		Set harmless(-dueNow, $Select(entry.eta = "": "9999-99-99", 1: $Extract(entry.eta, 1, 10)), entry.shipment) = units
	}
	Set most = $Order(harmless(""))
	If most = "" Set shipment = late, quantity = lateQuantity Quit
	Set day = $Order(harmless(most, "")), shipment = $Order(harmless(most, day, "")), quantity = harmless(most, day, shipment)
}

/// The episode the first plan opened for <var>part</var> in <var>ws</var>, with its decision issue's id in
/// <var>decisionIssueId</var>; "" when there is none.
ClassMethod Episode(ws As %String, part As %String, Output decisionIssueId As %String) As %String
{
	Set decisionIssueId = ""
	Set rs = ##class(%SQL.Statement).%ExecDirect(, "SELECT TOP 1 id, lastDecisionIssueId FROM Contrast_Data.ShortageEpisode WHERE workspaceId = ? AND partId = ? ORDER BY openedAt, id", ws, part)
	Quit:'rs.%Next() ""
	Set decisionIssueId = rs.lastDecisionIssueId
	Quit rs.id
}

/// A decision issue's row as an object of its columns; "" when there is none.
ClassMethod Row(ws As %String, decisionIssueId As %String) As %DynamicObject
{
	Set rs = ##class(%SQL.Statement).%ExecDirect(, "SELECT generation, state, route, productIssueUid, legalOptions, rulesPick, rulesPickShipmentId, workflowTaskId, linkedAt, raisedAt FROM Contrast_Data.DecisionIssue WHERE workspaceId = ? AND id = ?", ws, decisionIssueId)
	Quit:'rs.%Next() ""
	Set row = {}
	For column = "generation", "state", "route", "productIssueUid", "legalOptions", "rulesPick", "rulesPickShipmentId", "workflowTaskId", "linkedAt", "raisedAt" {
		Do row.%Set(column, rs.%Get(column))
	}
	Quit row
}

/// Watches a decision issue until it leaves <code>raising</code> and <code>analysing</code>, or until the analysis
/// operation's deadline: <parameter>DEADLINE</parameter> seconds after its raise was first tried, or after the watch
/// began while it has not been tried. Returns the row as last read, with the deadline (UTC) and the seconds watched.
ClassMethod AwaitAnalysis(ws As %String, decisionIssueId As %String, Output deadline As %String, Output waited As %Integer) As %DynamicObject
{
	Set began = $ZHorolog, deadline = ..Now(..#DEADLINE)
	For {
		Set row = ..Row(ws, decisionIssueId)
		Quit:'$IsObject(row)
		Quit:(row.state '= "raising")&&(row.state '= "analysing")
		Set attempted = ..RaiseColumn(ws, decisionIssueId, "firstAttemptAt")
		If attempted '= "" Set deadline = ..Later(attempted, ..#DEADLINE)
		Quit:..After(..Now(), deadline)
		Hang 1
	}
	Set waited = $Number($ZHorolog - began, 0)
	Quit row
}

/// Watches issue <var>uid</var>'s latest analysis record in the product's tables until the product has recorded
/// its end, or until <var>until</var> (UTC), then reads the issue once through our issue calls, again every two
/// seconds while it answers with no issue, up to <var>until</var>. The product's table is watched, not its issue route:
/// the route answers 500 while the analysis runs, and a read of the issue at the moment the product records the
/// analysis can make that record fail on the issue's lock. Returns the issue as read, "" when none could be read,
/// with the last answer's message and the analysis record's status in <var>recorded</var>.
ClassMethod AwaitWorkflow(uid As %String, until As %String, Output message As %String, Output recorded As %String) As %DynamicObject
{
	Set issue = "", message = "", recorded = ""
	For {
		Set recorded = ..RecordStatus(uid)
		Quit:(recorded '= "")&&'$ListFind($ListBuild("created", "in progress", "running custom bp", "awaiting sam run", "running sam"), recorded)
		Quit:..After(..Now(), until)
		Hang 1
	}
	For {
		Set read = ""
		Set sc = ##class(Contrast.Product.Issues).Read(uid, ..#CID, .code, .message, .read)
		If $IsObject(read) Set issue = read Quit
		Quit:..After(..Now(), until)
		Hang 2
	}
	Quit issue
}

/// The status of issue <var>uid</var>'s latest analysis record in the product's table, with its status message when
/// it has one; "" when it has none.
ClassMethod RecordStatus(uid As %String, Output statusMessage As %String) As %String
{
	Set statusMessage = ""
	Set rs = ##class(%SQL.Statement).%ExecDirect(, "SELECT TOP 1 a.status AS status, a.statusMessage AS note FROM SC_Core_Data_Internal.IssueAnalysis a JOIN SC_Data.Issue i ON a.issueId = i.ID WHERE i.uid = ? ORDER BY a.runSequence DESC", uid)
	Quit:'rs.%Next() ""
	Set statusMessage = rs.note
	Quit rs.status
}

/// A column of the newest raise hand-off of a decision issue, "" when there is none.
ClassMethod RaiseColumn(ws As %String, decisionIssueId As %String, column As %String) As %String
{
	Set rs = ##class(%SQL.Statement).%ExecDirect(, "SELECT "_column_" FROM Contrast_Data.Handoff WHERE workspaceId = ? AND kind = 'decision_issue_raise' AND objectId = ? ORDER BY createdAt DESC", ws, decisionIssueId)
	Quit $Select(rs.%Next(): rs.%GetData(1), 1: "")
}

/// The state of a decision issue's raise, in words for a failure message: the hand-off's state, attempts and last
/// error, and whether its handler is compiled.
ClassMethod RaiseSummary(ws As %String, decisionIssueId As %String) As %String
{
	Set handler = ##class(Contrast.BS.HandoffWorker).HandlerClass("decision_issue_raise")
	Set compiled = ##class(%Dictionary.CompiledMethod).%ExistsId(handler_"||Run")
	Set rs = ##class(%SQL.Statement).%ExecDirect(, "SELECT state, attempts, firstAttemptAt, lastError FROM Contrast_Data.Handoff WHERE workspaceId = ? AND kind = 'decision_issue_raise' AND objectId = ? ORDER BY createdAt DESC", ws, decisionIssueId)
	If 'rs.%Next() Quit "no raise hand-off; handler "_handler_$Select(compiled: " compiled", 1: " not compiled")
	Set text = "its raise hand-off reads "_rs.state_" after "_rs.attempts_" attempts"
	Set text = text_$Select(rs.firstAttemptAt = "": ", never tried", 1: ", first tried "_rs.firstAttemptAt)
	If rs.lastError '= "" Set text = text_", last error: "_rs.lastError
	Quit text_"; handler "_handler_$Select(compiled: " compiled", 1: " not compiled")
}

/// How many analysis records the product holds for issue <var>uid</var>, with the record the product's request asked
/// our analysis process to open in <var>asked</var> ("" when no request is found).
ClassMethod AnalysisRecords(uid As %String, Output asked As %String) As %Integer
{
	Set asked = ""
	Set rs = ##class(%SQL.Statement).%ExecDirect(, "SELECT COUNT(*) AS n FROM SC_Core_Data_Internal.IssueAnalysis a JOIN SC_Data.Issue i ON a.issueId = i.ID WHERE i.uid = ?", uid)
	Set count = $Select(rs.%Next(): +rs.n, 1: -1)
	Set rs = ##class(%SQL.Statement).%ExecDirect(, "SELECT TOP 1 r.issueAnalysisId AS asked FROM SC_Core_BP_Message.IssueAnalysisRequest r WHERE r.issueId = ? ORDER BY r.ID DESC", uid)
	If rs.%Next() Set asked = rs.asked
	Quit count
}

/// The id of issue <var>uid</var>'s latest analysis record, "" when it has none.
ClassMethod LatestRecord(uid As %String) As %String
{
	Set rs = ##class(%SQL.Statement).%ExecDirect(, "SELECT TOP 1 a.ID AS id FROM SC_Core_Data_Internal.IssueAnalysis a JOIN SC_Data.Issue i ON a.issueId = i.ID WHERE i.uid = ? ORDER BY a.runSequence DESC", uid)
	Quit $Select(rs.%Next(): rs.id, 1: "")
}

/// The first workflow task of session <var>session</var>, with how many the session made and the first one's subject,
/// actions, role and message; "" when it made none.
ClassMethod FirstTask(session As %String, Output count As %Integer, Output subject As %String, Output actions As %String, Output role As %String, Output message As %String) As %String
{
	Set count = 0, first = "", subject = "", actions = "", role = "", message = ""
	Quit:session="" ""
	Set rs = ##class(%SQL.Statement).%ExecDirect(, "SELECT ID AS tid, %Subject AS subj, %Actions AS acts, %RoleName AS rol, %Message AS msg FROM EnsLib_Workflow.TaskResponse WHERE TaskStatus_SessionId = ? ORDER BY ID", session)
	While rs.%Next() {
		Set count = count + 1
		If count = 1 Set first = rs.tid, subject = rs.subj, actions = rs.acts, role = rs.rol, message = rs.msg
	}
	Quit first
}

/// 1 while workflow task <var>task</var> is not complete.
ClassMethod TaskOpen(task As %String) As %Boolean
{
	Set response = ##class(EnsLib.Workflow.TaskResponse).%OpenId(task, 0)
	Quit $IsObject(response) && 'response.%TaskStatus.IsComplete
}

/// How many <code>product_call</code> lines of our event log hold <var>text</var>, with the sources that wrote them
/// in <var>sources</var> (the log's source class: <code>Contrast.API</code> while a request is answered) and their
/// correlation ids in <var>cids</var>, each comma separated, each once.
ClassMethod ProductCalls(text As %String, Output sources As %String, Output cids As %String) As %Integer
{
	Set sources = "", cids = "", count = 0
	Set rs = ##class(%SQL.Statement).%ExecDirect(, "SELECT SourceClass, Text FROM Ens_Util.Log WHERE Text [ ? AND Text [ ? ORDER BY ID", """event"":""product_call""", text)
	While rs.%Next() {
		Set count = count + 1
		If '$ListFind($ListFromString(sources), rs.SourceClass) Set sources = sources_$Select(sources = "": "", 1: ",")_rs.SourceClass
		Set cid = ""
		Try {
			Set cid = {}.%FromJSON(rs.Text).%Get("cid")
		} Catch {
		}
		If '$ListFind($ListFromString(cids), cid) Set cids = cids_$Select(cids = "": "", 1: ",")_cid
	}
	Quit count
}

/// How many <code>workflow_call</code> lines of our event log record <var>method</var> on task <var>task</var>.
ClassMethod WorkflowCalls(method As %String, task As %String) As %Integer
{
	Set rs = ##class(%SQL.Statement).%ExecDirect(, "SELECT COUNT(*) AS n FROM Ens_Util.Log WHERE Text [ ? AND Text [ ?", """event"":""workflow_call""", """detail"":"""_method_" "_task_" ")
	Quit $Select(rs.%Next(): +rs.n, 1: -1)
}

/// The time now in UTC, moved on by <var>seconds</var>, as <code>YYYY-MM-DD HH:MM:SS</code>.
ClassMethod Now(seconds As %Integer = 0) As %String
{
	Quit ..Later($ZDateTime($ZTimeStamp, 3, 1, 0), seconds)
}

/// A UTC timestamp moved on by whole seconds.
ClassMethod Later(timestamp As %String, seconds As %Integer) As %String
{
	Set h = $ZDateTimeH($Extract(timestamp, 1, 19), 3)
	Set total = $Piece(h, ",", 2) + seconds
	Quit $ZDateTime(($Piece(h, ",") + (total \ 86400))_","_(total # 86400), 3, 1, 0)
}

/// 1 when timestamp <var>a</var> is later than <var>b</var>.
ClassMethod After(a As %String, b As %String) As %Boolean
{
	Quit ..Seconds(b, a) > 0
}

/// The whole seconds from one timestamp to another.
ClassMethod Seconds(from As %String, to As %String) As %Integer
{
	Set a = $ZDateTimeH($Extract(from, 1, 19), 3), b = $ZDateTimeH($Extract(to, 1, 19), 3)
	Quit (($Piece(b, ",") - $Piece(a, ",")) * 86400) + ($Piece(b, ",", 2) - $Piece(a, ",", 2))
}

// ---- Helpers of the whole loop's tests ----

/// Checks a decision issue raised through the issue API, for the case <var>what</var>: route <code>api</code> with
/// its <code>decision_issue_raise</code>; it awaits its decision before the analysis operation's deadline; its product
/// issue has a <code>CONTRAST-D-</code> uid, <code>triggerType</code> <code>API</code> and our analysis process, and
/// our code asked for its analysis once. With <var>tasks</var> 1 it also checks the analysis's one task
/// (<method>AssertOneTask</method>). Returns 0 when the row is not there to check further.
Method AssertApiRow(ws As %String, id As %String, what As %String, tasks As %Boolean) As %Boolean
{
	Quit:'$$$AssertEquals(..Col("DecisionIssue", ws, id, "route"), "api", what_": "_id_" has route api") 0
	Do $$$AssertTrue(..RaiseColumn(ws, id, "id") '= "", what_": "_id_" has its decision_issue_raise")
	Set row = ..AwaitAnalysis(ws, id, .deadline, .waited)
	Set why = $Select(row.state = "awaiting_decision": "", 1: " ("_..RaiseSummary(ws, id)_")")
	Quit:'$$$AssertEquals(row.state, "awaiting_decision", what_": "_id_" awaits its decision"_why) 0
	Set uid = row.productIssueUid, issue = ..Issue(uid)
	Do $$$AssertEquals($Extract(uid, 1, 11), "CONTRAST-D-", what_": its product issue has a CONTRAST-D- uid ("_uid_")")
	Do $$$AssertEquals(issue.triggerType_" "_issue.processName, "API Contrast.BP.ShortageAnalysis", what_": raised through the issue API with our analysis process")
	Do $$$AssertEquals(..ProductCalls("runissueanalysis/"_uid), 1, what_": our code asked the product to analyse it once")
	If tasks Do ..AssertOneTask(ws, id, uid)
	Quit 1
}

/// Once the product has recorded the analysis of issue <var>uid</var>, checks that the analysis made one workflow
/// task, that its <code>workflowId</code> names that task, and that the task's subject names decision issue
/// <var>id</var>.
Method AssertOneTask(ws As %String, id As %String, uid As %String)
{
	Set issue = ..AwaitWorkflow(uid, ..Now(..#WAIT), .message, .recorded)
	Quit:'$$$AssertTrue($IsObject(issue) && $IsObject(issue.latestAnalysis), id_": the product recorded its analysis ("_recorded_" "_message_")")
	Set first = ..FirstTask(issue.latestAnalysis.tSessionId, .count, .subject)
	Do $$$AssertEquals(count, 1, id_": its analysis made one workflow task")
	Do $$$AssertEquals(first, issue.latestAnalysis.workflowId, id_": the analysis's workflowId is that task")
	Do $$$AssertTrue(subject [ (ws_"/"_id), id_": the task's subject names it ("_subject_")")
}

/// Records the rules' pick on decision issue <var>id</var> as the page does, through the gateway; 1 when it is accepted.
Method Press(ws As %String, id As %String) As %Boolean
{
	Set body = {"decisionIssueId": (id), "optionId": (..Col("DecisionIssue", ws, id, "rulesPick"))}
	Do body.%Set("evidenceRevision", +..Col("DecisionIssue", ws, id, "evidenceRevision"), "number")
	Set status = ..Http("POST", "/shortages/"_..Col("DecisionIssue", ws, id, "episodeId")_"/decide", body, ..NewCid(), .answer)
	Quit $$$AssertEquals(status, 202, "the decision on "_id_" is accepted ("_$Select($IsObject(answer): $Extract(answer.%ToJSON(), 1, 200), 1: "")_")")
}

/// Records the receipts of <var>reference</var> (its <code>receipts</code>, each the shipment's line of one part at its
/// quantity and expiry) through the receipts hook, and checks each receipt's id. 1 when every one is recorded.
Method Receive(ws As %String, reference As %DynamicObject) As %Boolean
{
	Set all = 1
	For i = 0:1:reference.receipts.%Size() - 1 {
		Set receipt = reference.receipts.%Get(i)
		Set lines = [].%Push({"partId": (receipt.partId), "expiryDate": (receipt.expiry)})
		Do lines.%Get(0).%Set("quantity", receipt.quantity, "number")
		Set sc = ##class(Contrast.Release).TestReceipt(ws, receipt.shipmentId, lines)
		If '$$$AssertStatusOK(sc, "the receipt of "_receipt.quantity_" "_receipt.partId_" from "_$Extract(receipt.shipmentId, 1, 8)_" is recorded") Set all = 0 Quit
		Set id = ..Value("SELECT TOP 1 id FROM Contrast_Data.Receipt WHERE workspaceId = ? AND shipmentId = ? ORDER BY recordedAt DESC, %ID DESC", ws, receipt.shipmentId)
		Do $$$AssertEquals(id, receipt.receiptId, "as "_receipt.receiptId)
	}
	Quit all
}

/// 1 when the base workspace is as a fresh first start left it: generation 1, no second decision issue of the part,
/// and the first one neither decided, cancelled nor superseded. Otherwise a failure that says <var>what</var> needs a
/// fresh first start of its own, and what shows that this instance is not one.
Method Fresh(what As %String) As %Boolean
{
	Set ws = ..#WS, part = ..#PART, generation = ..Generation(ws)
	Set state = ..Col("DecisionIssue", ws, "di-1-"_part_"-1-r1", "state")
	Set why = ""
	If generation '= 1 {
		Set why = "the base workspace is at generation "_generation
	} ElseIf ..Col("DecisionIssue", ws, "di-1-"_part_"-1-r2", "id") '= "" {
		Set why = "di-1-"_part_"-1-r2 exists"
	} ElseIf ",decided,cancelled,superseded," [ (","_state_",") {
		Set why = "di-1-"_part_"-1-r1 reads "_state
	}
	Quit $$$AssertTrue(why = "", $Select(why = "": what_" starts on a fresh first start", 1: what_" needs a fresh first start of its own, and this instance is not one: "_why))
}

/// Records the choice <code>inspect</code> on humidity decision issue <var>id</var> as the page does, through the
/// gateway; 1 when it is accepted.
Method Inspect(ws As %String, id As %String) As %Boolean
{
	Set status = ..Http("POST", "/weather/decisions/"_id_"/decide", {"optionId": "inspect"}, ..NewCid(), .answer)
	Quit $$$AssertEquals(status, 202, "the decision inspect on "_id_" is accepted ("_$Select($IsObject(answer): $Extract(answer.%ToJSON(), 1, 200), 1: "")_")")
}

/// Resets the base workspace through the gateway as the page does; 1 when it answers 200 and the workspace is at
/// <var>generation</var>.
Method Reset(generation As %Integer) As %Boolean
{
	Set status = ..Http("POST", "/workspace/reset", "", ..NewCid(), .answer)
	Quit:'$$$AssertEquals(status, 200, "the reset answers 200 ("_$Select($IsObject(answer): $Extract(answer.%ToJSON(), 1, 200), 1: "")_")") 0
	Quit $$$AssertEquals(..Generation(..#WS), generation, "the reset starts generation "_generation)
}

/// Watches humidity decision issue <var>id</var> until its row exists and has left <code>raising</code> and
/// <code>analysing</code>, for at most <parameter>HUMIDITYWAIT</parameter> seconds, and returns the row as last read
/// (an empty object when there is none). On generation 1, a row the first start has not raised yet is raised by one
/// pass of the weather service (test mode), as the service's own interval would.
ClassMethod AwaitHumidity(ws As %String, id As %String) As %DynamicObject
{
	Set deadline = $ZHorolog + ..#HUMIDITYWAIT, asked = 0
	For {
		Set row = ..Row(ws, id)
		If '$IsObject(row) && 'asked && ($Piece(id, "-", 2) = 1) {
			Do ##class(Contrast.BS.WeatherService).TestRun()
			Set asked = 1
			Continue
		}
		Quit:$IsObject(row)&&(row.state'="raising")&&(row.state'="analysing")
		Quit:$ZHorolog>=deadline
		Hang 1
	}
	Quit $Select($IsObject(row): row, 1: {})
}

/// The product's issue <var>uid</var> once it reads <code>closed</code>, read every half second for at most
/// <parameter>WAIT</parameter> seconds; as last read otherwise.
ClassMethod AwaitClosed(uid As %String) As %DynamicObject
{
	Set deadline = $ZHorolog + ..#WAIT
	For {
		Set issue = ..Issue(uid)
		Quit:issue.status="closed"
		Quit:$ZHorolog>=deadline
		Hang 0.5
	}
	Quit issue
}

/// How many items of the list <var>lines</var> are <var>text</var>.
ClassMethod Matching(lines As %List, text As %String) As %Integer
{
	Set n = 0
	For i = 1:1:$ListLength(lines) {
		Set:$ListGet(lines, i)=text n = n + 1
	}
	Quit n
}

/// How many issues of the damp spell KPI the product holds on the warehouse; with <var>open</var> 1, only those not
/// closed.
ClassMethod DampIssues(open As %Boolean = 0) As %Integer
{
	Set sql = "SELECT COUNT(*) FROM SC_Data.Issue WHERE triggerType = 'KPI' AND triggerObjectId = ? AND impactedObjectId = ?"
	Quit ..Count(sql_$Select(open: " AND status <> 'closed'", 1: ""), ..#DAMPKPI, ..#LOCATION)
}

/// Sends a request to the API through the gateway, with correlation id <var>cid</var>, the workspace's generation
/// and, for a POST, a new key. Returns the HTTP status (0 when none came) and the parsed body.
ClassMethod Http(method As %String, path As %String, body, cid As %String, Output answer As %DynamicObject) As %Integer
{
	Set extra("X-Correlation-Id") = cid, extra("X-Contrast-Generation") = ..Generation(..#WS)
	Set key = $Select(method = "POST": ##class(Contrast.Test.Release).NewKey(), 1: "")
	Quit +##class(Contrast.Test.Release).Http(method, path, body, key, .extra, .answer)
}

/// A new correlation id for one of this class's requests.
ClassMethod NewCid() As %String
{
	Quit "c-loop-test-"_$Job_"-"_$Increment(^||Contrast.Test.Loop)
}

/// The first column of the first row <var>sql</var> answers with <var>args</var>, "" when none.
ClassMethod Value(sql As %String, args...) As %String
{
	Set rs = ##class(%SQL.Statement).%ExecDirect(, sql, args...)
	If rs.%SQLCODE < 0 Throw ##class(%Exception.SQL).CreateFromSQLCODE(rs.%SQLCODE, rs.%Message)
	Quit $Select(rs.%Next(): rs.%GetData(1), 1: "")
}

/// <method>Value</method> as a number.
ClassMethod Count(sql As %String, args...) As %Integer
{
	Quit +..Value(sql, args...)
}

/// Column <var>column</var> of the row <var>id</var> of workspace <var>ws</var> in our table <var>table</var>.
ClassMethod Col(table As %String, ws As %String, id As %String, column As %String) As %String
{
	Quit ..Value("SELECT "_column_" FROM Contrast_Data."_table_" WHERE workspaceId = ? AND id = ?", ws, id)
}

/// The workspace's generation.
ClassMethod Generation(ws As %String) As %Integer
{
	Quit +..Value("SELECT generation FROM Contrast_Data.Workspace WHERE id = ?", ws)
}

/// The workspace's planning date, <code>YYYY-MM-DD</code>.
ClassMethod PlanningDate(ws As %String) As %String
{
	Quit $ZDate(..Value("SELECT planningDate FROM Contrast_Data.Workspace WHERE id = ?", ws), 3)
}

/// The id of the newest (<var>newest</var> 1) or oldest hand-off of <var>kind</var> on object <var>objectId</var> in
/// the workspace's current generation, "" when there is none.
ClassMethod HandoffOf(ws As %String, kind As %String, objectId As %String, newest As %Boolean) As %String
{
	Set sql = "SELECT TOP 1 id FROM Contrast_Data.Handoff WHERE workspaceId = ? AND generation = ? AND kind = ? AND objectId = ? ORDER BY createdAt "_$Select(newest: "DESC, %ID DESC", 1: ", %ID")
	Quit ..Value(sql, ws, ..Generation(ws), kind, objectId)
}

/// The newest hand-off of <var>kind</var> on object <var>objectId</var> once it is another than <var>previous</var>,
/// read every half second for at most <parameter>WAIT</parameter> seconds; "" when none came. A row read in another
/// process's open transaction can be seen before the rest of that transaction is written, so a test that sees a
/// state waits for the hand-off written with it.
ClassMethod NextHandoff(ws As %String, kind As %String, objectId As %String, previous As %String) As %String
{
	Set deadline = $ZHorolog + ..#WAIT
	For {
		Set id = ..HandoffOf(ws, kind, objectId, 1)
		Quit:(id'="")&&(id'=previous)
		Quit:$ZHorolog>=deadline
		Hang 0.5
	}
	Quit $Select(id = previous: "", 1: id)
}

/// The state of hand-off <var>id</var> once it is neither queued nor running, read every half second for at most
/// <parameter>WAIT</parameter> seconds.
ClassMethod AwaitHandoff(ws As %String, id As %String) As %String
{
	Set deadline = $ZHorolog + ..#WAIT
	For {
		Set state = ..Col("Handoff", ws, id, "state")
		Quit:(state'="queued")&&(state'="running")
		Quit:$ZHorolog>=deadline
		Hang 0.5
	}
	Quit state
}

/// The state of decision issue <var>id</var> once it is one of <var>states</var> (comma separated), read every half
/// second for at most <parameter>WAIT</parameter> seconds.
ClassMethod AwaitState(ws As %String, id As %String, states As %String) As %String
{
	Set deadline = $ZHorolog + ..#WAIT
	For {
		Set state = ..Col("DecisionIssue", ws, id, "state")
		Quit:$ListFind($ListFromString(states), state)
		Quit:$ZHorolog>=deadline
		Hang 0.5
	}
	Quit state
}

/// The product's issue <var>uid</var> as an object of its columns, read from the product's table.
ClassMethod Issue(uid As %String) As %DynamicObject
{
	Set issue = {}
	Set rs = ##class(%SQL.Statement).%ExecDirect(, "SELECT status, triggerType, triggerObjectId, impactedObjectId, processName, resolutionType, resolutionNote, closeTime, lastUpdatedTime FROM SC_Data.Issue WHERE uid = ?", uid)
	Quit:'rs.%Next() issue
	For column = "status", "triggerType", "triggerObjectId", "impactedObjectId", "processName", "resolutionType", "resolutionNote", "closeTime", "lastUpdatedTime" {
		Do issue.%Set(column, rs.%Get(column))
	}
	Quit issue
}

/// How many issues of the decision KPI the product holds on part <var>part</var>; with <var>open</var> 1, only those
/// not closed.
ClassMethod KpiIssues(part As %String, open As %Boolean = 0) As %Integer
{
	Set sql = "SELECT COUNT(*) FROM SC_Data.Issue WHERE triggerType = 'KPI' AND triggerObjectId = ? AND impactedObjectId = ?"
	Quit ..Count(sql_$Select(open: " AND status <> 'closed'", 1: ""), ..#KPI, part)
}

/// The product record's <code>contrastDecisionRequired</code> of part <var>part</var>: 1, 0, or "" when never set.
ClassMethod Flag(part As %String) As %String
{
	Quit ..Value("SELECT contrastDecisionRequired FROM SC_Data.Product WHERE uid = ?", part)
}

/// A forced check's four counts in one line, "total new open closed"; "" when there are none.
ClassMethod Counts(counts) As %String
{
	Quit:'$IsObject(counts) ""
	Quit counts.totalImpactedRecords_" "_counts.newIssue_" "_counts.existIssue_" "_counts.closedIssue
}

/// The id of the event log's last line.
ClassMethod LastLogId() As %Integer
{
	Quit +..Value("SELECT MAX(ID) FROM Ens_Util.Log")
}

/// How many lines of event <var>event</var> with correlation id <var>cid</var> the event log holds after line
/// <var>mark</var>.
ClassMethod LogLines(mark As %Integer, event As %String, cid As %String) As %Integer
{
	Quit ..Count("SELECT COUNT(*) FROM Ens_Util.Log WHERE ID > ? AND Text [ ? AND Text [ ?", mark, """event"":"""_event_"""", """cid"":"""_cid_"""")
}

/// The detail of the first line of event <var>event</var> with correlation id <var>cid</var>, "" when none.
ClassMethod LogDetail(event As %String, cid As %String) As %String
{
	Set text = ..Value("SELECT TOP 1 Text FROM Ens_Util.Log WHERE Text [ ? AND Text [ ? ORDER BY ID", """event"":"""_event_"""", """cid"":"""_cid_"""")
	Set detail = ""
	Try {
		Set detail = {}.%FromJSON(text).detail
	} Catch {
	}
	Quit detail
}

/// How many open tasks of <code>ContrastDecisions</code> have the key <var>subject</var>, as their whole subject or in
/// the brackets that end it.
ClassMethod OpenTasks(subject As %String) As %Integer
{
	Quit ..Count("SELECT COUNT(*) FROM EnsLib_Workflow.TaskResponse WHERE TaskStatus_IsComplete = 0 AND %RoleName = 'ContrastDecisions' AND (%Subject = ? OR %Subject [ ?)", subject, " ["_subject_"]")
}

/// The current plan's orders and baskets by state, as <code>{state: {orders, baskets}}</code>.
ClassMethod PlanCounts(ws As %String) As %DynamicObject
{
	Set counts = {}, plan = ..Value("SELECT currentPlanId FROM Contrast_Data.Workspace WHERE id = ?", ws)
	Set rs = ##class(%SQL.Statement).%ExecDirect(, "SELECT state, COUNT(*) AS orders, SUM(remainingBaskets) AS baskets FROM Contrast_Data.PlanLine WHERE workspaceId = ? AND planId = ? GROUP BY state", ws, plan)
	While rs.%Next() {
		Do counts.%Set(rs.state, {"orders": (+rs.orders), "baskets": (+rs.baskets)})
	}
	Quit counts
}

/// How many orders of plan <var>planId</var> part <var>part</var> blocks, each in <var>blocked</var> by order id as
/// <code>$ListBuild(cause, needed, shortfall)</code>.
ClassMethod Blockers(ws As %String, planId As %String, part As %String, Output blocked) As %Integer
{
	Kill blocked
	Set n = 0
	Set rs = ##class(%SQL.Statement).%ExecDirect(, "SELECT orderId, blockers FROM Contrast_Data.PlanLine WHERE workspaceId = ? AND planId = ?", ws, planId)
	While rs.%Next() {
		Continue:rs.blockers'[part
		Set it = [].%FromJSON(rs.blockers).%GetIterator()
		While it.%GetNext(, .blocker) {
			Continue:blocker.partId'=part
			Set blocked(rs.orderId) = $ListBuild(blocker.cause, blocker.needed, blocker.shortfall), n = n + 1
		}
	}
	Quit n
}

/// Disables the hand-off worker's production item; 1 once it reads disabled.
ClassMethod Hold() As %Boolean
{
	Set sc = ##class(Ens.Director).EnableConfigItem(..#WORKER, 0, 1)
	Quit $$$ISOK(sc) && (##class(Contrast.Stage.ProductLoop).ItemState(..#WORKER) = "disabled")
}

/// Waits, at most <var>seconds</var> seconds, until no job of the hand-off worker's item is alive, and returns 1 then.
/// A disabled item's job can be in the middle of a pass when it is told to stop; the production then stops it later,
/// and until then it may still claim a row a test means to hand to the worker's test hook alone.
ClassMethod HeldStopped(seconds As %Integer) As %Boolean
{
	Set deadline = $ZHorolog + seconds
	For {
		Set alive = 0, key = ""
		For {
			Set key = $Order(^IRIS.Temp.EnsHostMonitor($Namespace, ..#WORKER, "%Job", key))
			Quit:key=""
			Set job = $Piece(key, ":", 2)
			If (job '= "") && ($Data(^$JOB(job)) # 2) Set alive = 1 Quit
		}
		Quit:'alive
		Quit:$ZHorolog>=deadline
		Hang 1
	}
	Quit 'alive
}

/// Enables the hand-off worker's item again when <var>held</var> is 1.
ClassMethod Unhold(held As %Boolean)
{
	If held Do ##class(Ens.Director).EnableConfigItem(..#WORKER, 1, 1)
}

/// Sets the time hand-off <var>id</var> of <var>ws</var> is next due, while it is queued; 1 when the row was changed.
Method Postpone(ws As %String, id As %String, due As %String) As %Boolean
{
	Set rs = ##class(%SQL.Statement).%ExecDirect(, "UPDATE Contrast_Data.Handoff SET nextAttemptAt = ? WHERE workspaceId = ? AND id = ? AND state = 'queued'", due, ws, id)
	Quit $$$AssertEquals(rs.%SQLCODE_" "_rs.%ROWCOUNT, "0 1", "hand-off "_id_" is next due at "_due)
}

/// With the worker's item held, runs one pass of the worker after another, a second apart, until no hand-off of the
/// workspace is queued or running, for at most <parameter>WAIT</parameter> seconds; 1 when none is left.
ClassMethod Drain(ws As %String, Output passes As %Integer) As %Boolean
{
	Set deadline = $ZHorolog + ..#WAIT, passes = 0, sql = "SELECT COUNT(*) FROM Contrast_Data.Handoff WHERE workspaceId = ? AND state IN ('queued', 'running')"
	For {
		Do ##class(Contrast.BS.HandoffWorker).TestRun()
		Set passes = passes + 1
		Quit:'..Count(sql, ws)
		Quit:$ZHorolog>=deadline
		Hang 1
	}
	Quit '..Count(sql, ws)
}

}
