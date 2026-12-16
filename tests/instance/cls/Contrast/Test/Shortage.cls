/// Instance tests of the shortage episodes the plan opens, and of what the shortage reads show of the product's steps.
/// <p><method>TestFirstEpisode</method> and <method>TestStepsRoutes</method> run on a fresh install in its first state
/// (the base workspace of the friday scenario, generation 1, plan revision 1, no events). They only read: the shortage
/// list and the shortage through the gateway, as the page reads them, and our tables. <method>TestPartsShortKpi</method>
/// reads the product's KPI of the parts short in that state. <method>TestSteps</method> and
/// <method>TestStepsSimulated</method> write their rows under workspace ids of their own and remove them.
/// <method>TestStepsTag</method> adds an audit row of the base workspace and changes its first decision issue's link
/// time for its time, waiting until that issue's loop rests, and puts both back. Every reference figure is read by its
/// key from the copy of <code>extras.json</code> the harness puts in the container.</p>
Class Contrast.Test.Shortage Extends %UnitTest.TestCase
{

/// The workspace the tests read: the base workspace, which the scenario friday names.
Parameter WS = "base";

/// Where the harness copies the reference's figures in the container.
Parameter EXTRAS = "/tmp/contrast-reference/extras.json";

/// The correlation id of the product calls of <method>TestPartsShortKpi</method>.
Parameter CID = "c-shortage-test-0000000000000001";

/// The due groups of the shortage list's blocked orders, each with its key in the reference, as
/// <code>answer:reference</code>.
Parameter GROUPS = "overdue:overdue,today:today,next_7_days:next7Days,later:later";

/// The first plan opens exactly one shortage episode for each part the reference finds short on Friday, and none for
/// any other part. Through the shortage list (<code>GET /shortages</code>) each episode reads
/// <code>decision_required</code>, evidence revision 1, with the reference's blocked orders by due group, their total
/// and the units short; in our tables its current state holds the same counts and the orders the part alone blocks.
Method TestFirstEpisode()
{
	Try {
		Set extras = ..Extras()
		Quit:'$$$AssertTrue($IsObject(extras), "extras.json is at "_..#EXTRAS)
		Set parts = extras.shortageFriday
		Quit:'$$$AssertTrue($IsObject(parts) && (parts.%Size() > 0), "the reference lists the parts short on Friday")

		Set status = ..Get("/shortages", .answer, .text)
		Quit:'$$$AssertEquals(status, 200, "GET /shortages answers 200 ("_$Extract(text, 1, 200)_")")
		Quit:'$$$AssertTrue($IsObject(answer) && $IsObject(answer.items), "the answer lists its items")
		Set context = answer.context
		Do $$$AssertEquals(context.workspaceId, ..#WS, "the list is the base workspace's")
		Do $$$AssertEquals(context.generation, 1, "the base workspace is in its first generation")
		Do $$$AssertEquals(context.planRevision, 1, "the list reads the first plan")
		Do $$$AssertEquals(answer.items.%Size(), parts.%Size(), "one episode for each part short on Friday")
		Do $$$AssertEquals(answer.page.total, parts.%Size(), "the page counts the same episodes")
		Do $$$AssertEquals(answer.page.nextCursor, "", "the first page is the last")

		Set it = parts.%GetIterator()
		While it.%GetNext(, .reference) {
			Set part = reference.part, item = ..Item(answer.items, part)
			Continue:'$$$AssertTrue($IsObject(item), "the list holds an episode for "_part)
			Set episode = "se-"_context.generation_"-"_part_"-1"
			Do $$$AssertEquals(item.episodeId, episode, "the first episode of "_part_" in this generation")
			Do $$$AssertEquals(item.partName, reference.name, "the episode names the part")
			Do $$$AssertEquals(item.state, "decision_required", "the episode of "_part_" reads decision_required")
			Do $$$AssertEquals(item.decisionRequired, 1, "a decision is required")
			Do $$$AssertEquals(item.evidenceRevision, 1, "the episode is at evidence revision 1")
			Set blocked = item.figures.blockedOrders
			For i = 1:1:$Length(..#GROUPS, ",") {
				Set pair = $Piece(..#GROUPS, ",", i), key = $Piece(pair, ":"), group = $Piece(pair, ":", 2)
				Do $$$AssertEquals(blocked.%Get(key), reference.ordersByDueGroup.%Get(group), "orders blocked by "_part_", due "_key)
			}
			Do $$$AssertEquals(blocked.total, reference.ordersBlocked, "orders blocked by "_part_" in all")
			Do $$$AssertEquals(item.figures.unitsShort, reference.unitsShort, "units of "_part_" short")

			Set state = ..State(..#WS, episode)
			Continue:'$$$AssertTrue($IsObject(state), "our tables hold the current state of "_episode)
			Do $$$AssertEquals(state.state, "decision_required", "the stored state reads decision_required")
			Do $$$AssertEquals(state.ordersBlocked, reference.ordersBlocked, "the stored orders blocked")
			Do $$$AssertEquals(state.ordersOnlyBlocker, reference.ordersOnlyBlocker, "orders "_part_" alone blocks")
			Do $$$AssertEquals(state.unitsShort, reference.unitsShort, "the stored units short")
			Do $$$AssertEquals(state.ordersOverdue + state.ordersToday + state.ordersNext7Days + state.ordersLater, state.ordersBlocked, "the stored due groups add up to the orders blocked")
		}

		Set others = ..OtherEpisodes(..#WS, parts, .count)
		Do $$$AssertEquals(count, parts.%Size(), "our tables hold one episode for each part short on Friday")
		Do $$$AssertEquals(others, "", "no episode for any other part")
	} Catch ex {
		Do $$$AssertFailure("TestFirstEpisode raised "_ex.DisplayString())
	}
}

/// The product's KPI of the parts short in the base workspace's current plan counts the parts the reference finds
/// short on Friday: one. A KPI the instance lacks is posted from its file, and the shortage cube built where it is
/// not, and both are put back after the test.
Method TestPartsShortKpi()
{
	Set kpi = "ContrastPartsShort", cube = "ContrastShortage", posted = 0, built = 0
	Try {
		Set extras = ..Extras()
		Quit:'$$$AssertTrue($IsObject(extras), "extras.json is at "_..#EXTRAS)
		Set want = extras.shortageFriday.%Size()
		If '##class(Contrast.Product.Kpi).IsPosted(kpi) {
			Do ##class(Contrast.Product.Kpi).PostFile(kpi, ..#CID, .outcome, .detail)
			Quit:'$$$AssertEquals(outcome, "posted", kpi_" was not posted on this instance, so the test posts it from its file ("_detail_")")
			Set posted = 1
		}
		If '##class(Contrast.BI.Dashboard).CubeBuilt(cube, "Contrast_Data.ShortageState") {
			Quit:'$$$AssertStatusOK(##class(%DeepSee.Utils).%BuildCube(cube, 0, 0), "cube "_cube_" was not built on this instance, so the test builds it")
			Set built = 1
		}
		Do $$$AssertStatusOK(##class(Contrast.Product.Kpi).Values(kpi, 0, ..#CID, .httpStatus, .message, .values), kpi_": its value is read")
		Quit:'$$$AssertEquals(httpStatus, 200, kpi_": its value answers 200 ("_message_")")
		Quit:'$$$AssertEquals($Select($IsObject(values): values.%Size(), 1: 0), 1, kpi_": one value")
		Do $$$AssertEquals(values.%Get(0).value, want, "KPI "_kpi_" is "_want_", the parts short on Friday")
	} Catch ex {
		Do $$$AssertStatusOK(ex.AsStatus(), "the test of the parts short KPI ran to its end")
	}
	Do:posted ##class(Contrast.Product.Kpi).DeleteDefinition(kpi, ..#CID, .httpStatus, .message)
	Do:built ##class(%DeepSee.Utils).%KillCube(cube)
}

/// What the three steps in Supply Chain Orchestrator show, for a decision issue in each of its states on both routes:
/// each step's state, its time only once it is done, the issue's id only once the product holds the issue, the KPI's
/// name on the KPI's route and the analysis process's name once it has called. The times come from our stored rows: the
/// earlier of the raise hand-off's delivery (route <code>api</code>) and the link, the audited end of the analysis and
/// the choice. The rows of this test are written under a workspace id of its own and removed after.
Method TestSteps()
{
	Set ws = "t-rds-steps-"_$Job, t1 = "2026-12-11 14:00:01", t2 = "2026-12-11 14:00:05", t3 = "2026-12-11 14:01:00", t4 = "2026-12-11 14:03:30"
	Set uid = "CONTRAST-D-0123456789ABCDEF01234567", kpi = "ContrastDecisionRequired", bp = "Contrast.BP.ShortageAnalysis"
	// The name the raise step shows is one of the KPIs Contrast posts to the product, so a renamed KPI fails here.
	Do $$$AssertTrue($ListFind(##class(Contrast.Product.Kpi).All(), ##class(Contrast.Product.Kpi).#DECISIONKPI) > 0, "the raise step's KPI is one Contrast posts")
	Do $$$AssertEquals(kpi, ##class(Contrast.Product.Kpi).#DECISIONKPI, "and the one the steps below name")
	Try {
		// Route api, before the product accepted the create call: the minted uid is not shown yet.
		Set row = ..Issue(ws, "api", "raising", uid)
		Do ..AssertSteps(row, "in_progress,,,,waiting,,,waiting,,", "api, raising, not yet accepted")
		Do ..RaiseDelivered(ws, row.id, t1)
		Do ..AssertSteps(row, "done,"_t1_","_uid_",,in_progress,,,waiting,,", "api, raising, accepted by the product")
		Set row = ..Issue(ws, "api", "analysing", uid, t2)
		Do ..AssertSteps(row, "done,"_t1_","_uid_",,in_progress,,"_bp_",waiting,,", "api, analysing")
		Set row = ..Issue(ws, "api", "failed", uid, t2)
		Do ..AssertSteps(row, "done,"_t1_","_uid_",,failed,,"_bp_",not_reached,,", "api, failed during the analysis")
		Set row = ..Issue(ws, "api", "awaiting_decision", uid, t2, "82")
		Do ..AssertSteps(row, "done,"_t1_","_uid_",,done,,"_bp_",in_progress,,82", "api, awaiting a decision, its analysis not audited: done, with no time")
		Do ..Analysed(ws, row.id, t3)
		Do ..AssertSteps(row, "done,"_t1_","_uid_",,done,"_t3_","_bp_",in_progress,,82", "api, awaiting a decision")
		Set row = ..Issue(ws, "api", "deciding", uid, t2, "82", "ask_dock", t4)
		Do ..AssertSteps(row, "done,"_t1_","_uid_",,done,"_t3_","_bp_",done,"_t4_",82", "api, the choice being told to the product")
		Set row = ..Issue(ws, "api", "decided", uid, t2, "82", "ask_dock", t4)
		Do ..AssertSteps(row, "done,"_t1_","_uid_",,done,"_t3_","_bp_",done,"_t4_",82", "api, decided")
		Set row = ..Issue(ws, "api", "superseded", uid, t2, "82")
		Do ..AssertSteps(row, "done,"_t1_","_uid_",,done,"_t3_","_bp_",not_reached,,82", "api, replaced while it waited for the choice")
		// Ended after the task existed: the task step is the one that failed, also when the choice was stored but never
		// told to the product; cancelled after the choice, the task was not reached. The choice's time still shows.
		Set row = ..Issue(ws, "api", "failed", uid, t2, "82")
		Do ..AssertSteps(row, "done,"_t1_","_uid_",,done,"_t3_","_bp_",failed,,82", "api, failed while it waited for the choice")
		Set row = ..Issue(ws, "api", "failed", uid, t2, "82", "ask_dock", t4)
		Do ..AssertSteps(row, "done,"_t1_","_uid_",,done,"_t3_","_bp_",failed,"_t4_",82", "api, failed after the choice, before the product was told")
		Set row = ..Issue(ws, "api", "cancelled", uid, t2, "82", "ask_dock", t4)
		Do ..AssertSteps(row, "done,"_t1_","_uid_",,done,"_t3_","_bp_",not_reached,"_t4_",82", "api, cancelled after the choice")
		// The raise hand-off may end after the analysis has begun: the link is then the first sign the product held it.
		Set row = ..Issue(ws, "api", "awaiting_decision", uid, "2026-12-11 13:59:59", "82")
		Do ..AssertSteps(row, "done,2026-12-11 13:59:59,"_uid_",,done,"_t3_","_bp_",in_progress,,82", "api, linked before its raise hand-off was delivered")

		// Route kpi: the KPI's own issue, known from the link on; the KPI is named from the start.
		Set ws2 = ws_"k"
		Set row = ..Issue(ws2, "kpi", "raising")
		Do ..AssertSteps(row, "in_progress,,,"_kpi_",waiting,,,waiting,,", "kpi, waiting for the KPI")
		Set row = ..Issue(ws2, "kpi", "failed")
		Do ..AssertSteps(row, "failed,,,"_kpi_",not_reached,,,not_reached,,", "kpi, failed before the KPI raised it")
		Set row = ..Issue(ws2, "kpi", "cancelled")
		Do ..AssertSteps(row, "not_reached,,,"_kpi_",not_reached,,,not_reached,,", "kpi, cancelled before the KPI raised it")
		Set row = ..Issue(ws2, "kpi", "analysing", uid, t2)
		Do ..AssertSteps(row, "done,"_t2_","_uid_","_kpi_",in_progress,,"_bp_",waiting,,", "kpi, linked and analysing")
		Do ..Analysed(ws2, row.id, t3)
		Set row = ..Issue(ws2, "kpi", "awaiting_decision", uid, t2, "91")
		Do ..AssertSteps(row, "done,"_t2_","_uid_","_kpi_",done,"_t3_","_bp_",in_progress,,91", "kpi, awaiting a decision")
		Set row = ..Issue(ws2, "kpi", "decided", uid, t2, "91", "hold_review", t4)
		Do ..AssertSteps(row, "done,"_t2_","_uid_","_kpi_",done,"_t3_","_bp_",done,"_t4_",91", "kpi, decided")
		Set row = ..Issue(ws2, "kpi", "failed", uid, t2, "91", "hold_review", t4)
		Do ..AssertSteps(row, "done,"_t2_","_uid_","_kpi_",done,"_t3_","_bp_",failed,"_t4_",91", "kpi, failed after the choice")
	} Catch ex {
		Do $$$AssertFailure("TestSteps raised "_ex.DisplayString())
	}
	For w = ws, ws_"k" {
		For table = "Handoff", "AuditEvent" { Do ##class(Contrast.Test.API).Delete(table, w) }
	}
}

/// A simulated issue, where the profile simulates a visitor's issues, keeps the three steps with the states its
/// simulation gives and no id the product did not issue: no issue uid, task id, KPI name or process name, in the
/// steps or in the decision issue itself, which says it is simulated. The time it was made shows once its raise is
/// done. The rows of this test are written under a workspace id of its own and removed after.
Method TestStepsSimulated()
{
	Set ws = "t-rds-sim-"_$Job, t3 = "2026-12-11 14:01:00", t4 = "2026-12-11 14:03:30", made = "2026-12-11 14:00:00"
	Try {
		Set row = ..Issue(ws, "api", "raising"), row.simulated = 1
		Do ..AssertSteps(row, "in_progress,,,,waiting,,,waiting,,", "simulated, raising")
		Set row = ..Issue(ws, "api", "analysing", , "2026-12-11 14:00:05"), row.simulated = 1
		Do ..AssertSteps(row, "done,"_made_",,,in_progress,,,waiting,,", "simulated, analysing: no process named")
		Set row = ..Issue(ws, "api", "awaiting_decision", , "2026-12-11 14:00:05", "82"), row.simulated = 1
		Do ..AssertSteps(row, "done,"_made_",,,done,,,in_progress,,", "simulated, awaiting a decision: no task id")
		Do ..Analysed(ws, row.id, t3)
		Do ..AssertSteps(row, "done,"_made_",,,done,"_t3_",,in_progress,,", "simulated, awaiting a decision, its analysis recorded")
		Set row = ..Issue(ws, "kpi", "decided", "CONTRAST-D-0123456789ABCDEF01234567", "2026-12-11 14:00:05", "82", "ask_dock", t4), row.simulated = 1
		Do ..AssertSteps(row, "done,"_made_",,,done,"_t3_",,done,"_t4_",", "simulated, decided: no uid, KPI or task id")

		$$$ThrowOnError(row.%Save())
		Set shortage = {"decisionIssue": {"decisionIssueId": (row.id), "productIssueUid": "CONTRAST-D-0123456789ABCDEF01234567", "workflowTaskId": "82"}}
		Do ##class(Contrast.API.Shortages).WithSteps(ws, shortage)
		Set issue = shortage.decisionIssue
		Do $$$AssertEquals(issue.%GetTypeOf("simulated")_" "_issue.simulated, "boolean 1", "the decision issue says it is simulated")
		Do $$$AssertEquals(issue.%GetTypeOf("productIssueUid")_" "_issue.%GetTypeOf("workflowTaskId"), "null null", "and carries no id of the product's")
		Do $$$AssertEquals(issue.productSteps.%ToJSON(), ##class(Contrast.API.Shortages).Steps(row).%ToJSON(), "its steps are the row's")
		Set row.simulated = 0
		$$$ThrowOnError(row.%Save())
		Set shortage = {"decisionIssue": {"decisionIssueId": (row.id), "productIssueUid": "CONTRAST-D-0123456789ABCDEF01234567", "workflowTaskId": 82}}
		Do ##class(Contrast.API.Shortages).WithSteps(ws, shortage)
		Set issue = shortage.decisionIssue
		Do $$$AssertEquals(issue.%GetTypeOf("simulated")_" "_issue.simulated_" "_issue.productIssueUid_" "_issue.workflowTaskId, "boolean 0 CONTRAST-D-0123456789ABCDEF01234567 82", "an issue in the product is not simulated and keeps its ids")
		Do $$$AssertEquals(issue.%GetTypeOf("productIssueUid")_" "_issue.%GetTypeOf("workflowTaskId"), "string string", "its ids are text, also a task id of digits")
	} Catch ex {
		Do $$$AssertFailure("TestStepsSimulated raised "_ex.DisplayString())
	}
	For table = "DecisionIssue", "AuditEvent" { Do ##class(Contrast.Test.API).Delete(table, ws) }
}

/// The tag of GET /shortages and GET /shortages/{episodeId} moves with the steps' own facts, which change while the plan stands: the analysis's
/// audited end (the analysis step) and the link to the product's issue (the raise step and the process's name). For
/// each, on F1's first decision issue once its loop rests: the old tag gets the new body, whose steps changed, and a
/// new tag; with the change put back the old tag answers 304 again. The task step's facts (its id, the choice and its
/// time) are in the decision issue's own fields already.
Method TestStepsTag()
{
	Set row = "", audit = ""
	Try {
		Set row = ..RestingIssue(.episodeId)
		Quit:'$$$AssertTrue($IsObject(row), "a decision issue whose loop rests (raising, analysing and deciding move)")
		Set id = row.id, linkedAt = row.linkedAt

		// The analysis step: an audited end of the analysis, earlier than any the loop recorded, so it is the one read.
		Set before = ..Tags(episodeId, .t17, .t18)
		Set audit = ##class(Contrast.Data.AuditEvent).%New()
		Set audit.workspaceId = ..#WS, audit.generation = row.generation, audit.id = "au-"_row.generation_"-t"_$Job, audit.seq = 900000000 + $Job
		Set audit.type = "analysis_completed", audit.at = "2026-01-01 00:00:00", audit.planningDate = $ZDateH("2026-12-11", 3)
		Set audit.workspaceRevision = 0, audit.actor = "system", audit.objectType = "decision_issue", audit.objectId = id
		Set audit.detail = "{}", audit.correlationId = "c-shortage-test-000000000002"
		$$$ThrowOnError(audit.%Save())
		Do ..AssertMoved(episodeId, t17, t18, before, "analyse", "the analysis's audited end")
		$$$ThrowOnError(##class(Contrast.Data.AuditEvent).%DeleteId(audit.%Id()))
		Set audit = ""
		Do ..AssertBack(episodeId, t17, t18, "the analysis's audited end")

		// The raise step: the link to the product's issue, which also names the process.
		Set before = ..Tags(episodeId, .t17, .t18)
		// No link yet: a link is made. On route kpi the link's time is the raise's, so it moves; on route api the
		// raise's time is the hand-off's, so the link is removed and the process's name goes with it.
		Set moved = $Select(linkedAt = "": $ZDateTime($ZTimeStamp, 3, 1, 0), row.route = "kpi": "2026-01-01 00:00:00", 1: "")
		Set step = $Select(row.route = "kpi": "raise", 1: "analyse")
		Do ..SetLinked(id, moved)
		Do ..AssertMoved(episodeId, t17, t18, before, step, "the link to the product's issue")
		Do ..SetLinked(id, linkedAt)
		Do ..AssertBack(episodeId, t17, t18, "the link to the product's issue")
	} Catch ex {
		Do $$$AssertFailure("TestStepsTag raised "_ex.DisplayString())
		// What the test changed is put back whatever failed.
		If $IsObject(audit) && (audit.%Id() '= "") Do ##class(Contrast.Data.AuditEvent).%DeleteId(audit.%Id())
		If $IsObject(row) Do ..SetLinked(row.id, row.linkedAt)
	}
}

/// Sets the link time of the base workspace's decision issue <var>id</var>, or clears it when <var>at</var> is "".
ClassMethod SetLinked(id As %String, at As %String)
{
	If at = "" {
		&sql(UPDATE Contrast_Data.DecisionIssue SET linkedAt = NULL WHERE workspaceId = 'base' AND id = :id)
	} Else {
		&sql(UPDATE Contrast_Data.DecisionIssue SET linkedAt = :at WHERE workspaceId = 'base' AND id = :id)
	}
	If SQLCODE '= 0 $$$ThrowStatus($$$ERROR($$$GeneralError, "the link time of "_id_" was not set: SQLCODE "_SQLCODE))
}

/// The base workspace's first decision issue, once its loop rests (any state but raising, analysing and deciding),
/// waiting up to 150 seconds for it; "" when there is none. <var>episodeId</var> is its episode.
ClassMethod RestingIssue(Output episodeId As %String) As Contrast.Data.DecisionIssue
{
	Set episodeId = "", until = $ZHorolog + 150
	For {
		Set rs = ##class(%SQL.Statement).%ExecDirect(, "SELECT TOP 1 id, episodeId, state FROM Contrast_Data.DecisionIssue WHERE workspaceId = ? AND subjectKind = 'shortage' ORDER BY id", ..#WS)
		If 'rs.%Next() Quit
		If '$ListFind($ListBuild("raising", "analysing", "deciding"), rs.state) {
			Set episodeId = rs.episodeId
			Quit
		}
		If $ZHorolog > until Quit
		Hang 2
	}
	If episodeId = "" Quit ""
	Quit ##class(Contrast.Data.DecisionIssue).KeyIdxOpen(..#WS, rs.id)
}

/// Reads GET /shortages and GET /shortages/{episodeId} for episode <var>episodeId</var>: their tags, and the episode's
/// steps on each as JSON (the list's, a space, the shortage's own).
ClassMethod Tags(episodeId As %String, Output t17 As %String, Output t18 As %String) As %String
{
	Do ##class(Contrast.Test.Workspace).Call("GET", "/shortages", , , , .status, .headers, .text)
	Set t17 = $Get(headers("ETAG")), list = {}.%FromJSON(text)
	Set steps = ..StepsOf(list, episodeId)
	Do ##class(Contrast.Test.Workspace).Call("GET", "/shortages/"_episodeId, , , , .status, .headers, .text)
	Set t18 = $Get(headers("ETAG")), one = {}.%FromJSON(text)
	Quit steps_" "_one.shortage.decisionIssue.productSteps.%ToJSON()
}

/// The steps of episode <var>episodeId</var> in a list answer, as JSON; "" when it is not listed.
ClassMethod StepsOf(list As %DynamicObject, episodeId As %String) As %String
{
	Set iter = list.items.%GetIterator()
	While iter.%GetNext(, .item) {
		If item.episodeId = episodeId Quit
		Set item = ""
	}
	If '$IsObject($Get(item)) Quit ""
	Quit item.decisionIssue.productSteps.%ToJSON()
}

/// After a change of <var>what</var>: each route, sent its old tag, answers 200 with a new tag, and the episode's
/// <var>step</var> step differs from <var>before</var> on both.
Method AssertMoved(episodeId As %String, t17 As %String, t18 As %String, before As %String, step As %String, what As %String)
{
	For pair = "/shortages:"_t17, "/shortages/"_episodeId_":"_t18 {
		Set path = $Piece(pair, ":"), tag = $Piece(pair, ":", 2, *)
		Do ##class(Contrast.Test.Workspace).Call("GET", path, , {"If-None-Match": (tag)}, , .status, .headers, .text)
		If '$$$AssertEquals(status, 200, path_" answers the new body to the old tag after a change of "_what) Continue
		Do $$$AssertTrue($Get(headers("ETAG")) '= tag, path_" gives a new tag")
		Set answer = {}.%FromJSON(text)
		Set now = $Select(path = "/shortages": ..StepsOf(answer, episodeId), 1: answer.shortage.decisionIssue.productSteps.%ToJSON())
		Set was = $Piece(before, " ", $Select(path = "/shortages": 1, 1: 2))
		Set a = ##class(%DynamicObject).%FromJSON(now).%Get(step).%ToJSON(), b = ##class(%DynamicObject).%FromJSON(was).%Get(step).%ToJSON()
		Do $$$AssertNotEquals(a, b, path_": the "_step_" step changed with "_what)
	}
}

/// After a change of <var>what</var> was put back, both routes answer 304 to their old tags again.
Method AssertBack(episodeId As %String, t17 As %String, t18 As %String, what As %String)
{
	Do ##class(Contrast.Test.Workspace).Call("GET", "/shortages", , {"If-None-Match": (t17)}, , .status)
	Do $$$AssertEquals(status, 304, "/shortages answers 304 to its old tag once "_what_" is put back")
	Do ##class(Contrast.Test.Workspace).Call("GET", "/shortages/"_episodeId, , {"If-None-Match": (t18)}, , .status)
	Do $$$AssertEquals(status, 304, "/shortages/"_episodeId_" answers 304 to its old tag once "_what_" is put back")
}

/// GET /shortages and GET /shortages/{episodeId} carry, on each shortage's decision issue, the three steps as our stored rows give them, and
/// nothing the product was asked for on the read. On F1 that is the first plan's decision issue for its one short part,
/// in whatever state the loop has reached.
Method TestStepsRoutes()
{
	Try {
		Set status = ..Get("/shortages", .list, .text)
		Quit:'$$$AssertEquals(status, 200, "GET /shortages answers 200 ("_$Extract(text, 1, 200)_")")
		Set seen = 0, iter = list.items.%GetIterator()
		While iter.%GetNext(, .item) {
			If item.%GetTypeOf("decisionIssue") '= "object" Continue
			Set seen = seen + 1
			Do ..AssertRouteSteps(item, "/shortages")
			Set status = ..Get("/shortages/"_item.episodeId, .one, .text)
			If $$$AssertEquals(status, 200, "GET /shortages/"_item.episodeId_" answers 200") {
				Do ..AssertRouteSteps(one.shortage, "/shortages/"_item.episodeId)
			}
		}
		Do $$$AssertTrue(seen > 0, "a shortage has a decision issue")
	} Catch ex {
		Do $$$AssertFailure("TestStepsRoutes raised "_ex.DisplayString())
	}
}

/// Asserts that the shortage <var>shortage</var>, read on <var>path</var>, carries the steps of its stored row. A loop
/// that moved between the read and the row is read once more.
Method AssertRouteSteps(shortage As %DynamicObject, path As %String)
{
	Set issue = shortage.decisionIssue, ws = ..#WS
	Set row = ##class(Contrast.Data.DecisionIssue).KeyIdxOpen(ws, issue.decisionIssueId)
	If '$$$AssertTrue($IsObject(row), "the row of "_issue.decisionIssueId_" exists") Quit
	Set got = $Select(issue.%GetTypeOf("productSteps") = "object": issue.productSteps.%ToJSON(), 1: "")
	Set want = ##class(Contrast.API.Shortages).Steps(row).%ToJSON()
	If got '= want {
		Do ..Get(path, .again)
		Set issue = $Select($IsObject($Get(again)) && $IsObject(again.%Get("shortage")): again.shortage.decisionIssue, $IsObject($Get(again)): ..Item(again.items, shortage.partId).decisionIssue, 1: "")
		Set row = ##class(Contrast.Data.DecisionIssue).KeyIdxOpen(ws, issue.decisionIssueId)
		Set got = $Select($IsObject(issue) && (issue.%GetTypeOf("productSteps") = "object"): issue.productSteps.%ToJSON(), 1: "")
		Set want = ##class(Contrast.API.Shortages).Steps(row).%ToJSON()
	}
	Do $$$AssertEquals(got, want, path_": the steps of "_issue.decisionIssueId_" are its stored row's")
	Do $$$AssertEquals(..Keys(issue.productSteps), "raise,analyse,task", path_": the three steps, in order")
	Do $$$AssertTrue($ListFind($ListBuild("string", "null"), issue.%GetTypeOf("workflowTaskId")) && $ListFind($ListBuild("string", "null"), issue.%GetTypeOf("productIssueUid")), path_": the product's ids are text or null")
	Do $$$AssertEquals(..Keys(issue.productSteps.raise)_" "_..Keys(issue.productSteps.analyse)_" "_..Keys(issue.productSteps.task), "state,at,issueUid,kpiName state,at,processName state,at,workflowTaskId", path_": each step's fields")
}

/// Asserts the steps of <var>row</var> against <var>want</var>: the raise's state, time, uid and KPI name, the
/// analysis's state, time and process name, and the task's state, time and id, comma separated, "" for null.
Method AssertSteps(row As Contrast.Data.DecisionIssue, want As %String, case As %String)
{
	Set s = ##class(Contrast.API.Shortages).Steps(row), got = ""
	For pair = "raise:state", "raise:at", "raise:issueUid", "raise:kpiName", "analyse:state", "analyse:at", "analyse:processName", "task:state", "task:at", "task:workflowTaskId" {
		Set step = s.%Get($Piece(pair, ":")), key = $Piece(pair, ":", 2)
		Set value = $Select(step.%GetTypeOf(key) = "null": "", 1: step.%Get(key))
		// Times are compared in the stored form the test wrote them in.
		If (key = "at") && (value '= "") Set value = $Translate($Extract(value, 1, 19), "T", " ")
		Set got = got_$Select(got = "": "", 1: ",")_value
	}
	Do $$$AssertEquals(got, want, case)
}

/// A decision issue row in memory, never saved: workspace <var>ws</var>, generation 1, part PART004, with the given
/// route, state, product uid, link time, task id, choice and the choice's time.
ClassMethod Issue(ws As %String, route As %String, state As %String, uid As %String = "", linkedAt As %String = "", task As %String = "", option As %String = "", decidedAt As %String = "") As Contrast.Data.DecisionIssue
{
	Set row = ##class(Contrast.Data.DecisionIssue).%New()
	Set row.workspaceId = ws, row.generation = 1, row.id = "di-1-PART004-1-r1", row.subjectKind = "shortage"
	Set row.episodeId = "se-1-PART004-1", row.evidenceRevision = 1, row.route = route, row.simulated = 0, row.state = state
	Set row.productIssueUid = uid, row.linkedAt = linkedAt, row.workflowTaskId = task
	Set row.selectedOption = option, row.decidedAt = decidedAt, row.raisedAt = "2026-12-11 14:00:00"
	Set row.decisionDigest = "test", row.legalOptions = "123", row.rulesPick = "ask_dock", row.correlationId = "c-shortage-test-000000000001"
	Quit row
}

/// Writes the delivered raise hand-off of decision issue <var>id</var> in workspace <var>ws</var>, delivered at
/// <var>at</var>.
ClassMethod RaiseDelivered(ws As %String, id As %String, at As %String)
{
	Set row = ##class(Contrast.Data.Handoff).%New()
	Set row.workspaceId = ws, row.generation = 1, row.id = "ho-1-1", row.kind = "decision_issue_raise", row.state = "delivered"
	Set row.targetGeneration = 1, row.objectType = "decision_issue", row.objectId = id, row.payload = "{}", row.attempts = 1
	Set row.nextAttemptAt = "2999-12-31 00:00:00", row.createdAt = at, row.firstAttemptAt = at, row.claimedAt = at
	Set row.deliveredAt = at, row.productRef = "p-test", row.correlationId = "c-shortage-test-000000000001"
	$$$ThrowOnError(row.%Save())
}

/// Writes the audit row of the completed analysis of decision issue <var>id</var> in workspace <var>ws</var>, at
/// <var>at</var>.
ClassMethod Analysed(ws As %String, id As %String, at As %String)
{
	Set row = ##class(Contrast.Data.AuditEvent).%New()
	Set row.workspaceId = ws, row.generation = 1, row.id = "au-1-"_$Increment(^||C.Audit), row.seq = ^||C.Audit
	Set row.type = "analysis_completed", row.at = at, row.planningDate = $ZDateH("2026-12-11", 3), row.workspaceRevision = 0
	Set row.actor = "system", row.objectType = "decision_issue", row.objectId = id, row.detail = "{}"
	Set row.correlationId = "c-shortage-test-000000000001"
	$$$ThrowOnError(row.%Save())
}

/// The names of an object's members, in order, comma separated.
ClassMethod Keys(object As %DynamicObject) As %String
{
	Set keys = "", iter = object.%GetIterator()
	While iter.%GetNext(.key) { Set keys = keys_$Select(keys = "": "", 1: ",")_key }
	Quit keys
}

// ---- Helpers ----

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

/// Sends <code>GET</code> on <var>path</var> under the gateway's base address and returns the HTTP status ("" when it
/// could not be sent), with the answer as JSON in <var>answer</var> ("" when it is not JSON) and as text in
/// <var>text</var>.
ClassMethod Get(path As %String, Output answer As %DynamicObject, Output text As %String) As %Integer
{
	Set answer = "", text = ""
	Set base = ##class(Contrast.Test.Health).Base()
	Set request = ##class(%Net.HttpRequest).%New()
	Set hostport = $Piece(base, "/", 3)
	Set request.Server = $Piece(hostport, ":", 1)
	If $Piece(hostport, ":", 2) '= "" Set request.Port = $Piece(hostport, ":", 2)
	Set request.Timeout = 30
	Do request.SetHeader("X-Contrast-Request", "1")
	Set sc = request.Get("/"_$Piece(base, "/", 4, *)_path)
	If $$$ISERR(sc) Set text = $System.Status.GetErrorText(sc) Quit ""
	Set response = request.HttpResponse
	If $IsObject(response.Data) {
		While 'response.Data.AtEnd { Set text = text_response.Data.Read(32000) }
	} Else {
		Set text = response.Data
	}
	Set text = $ZConvert(text, "I", "UTF8")
	Try {
		Set answer = ##class(%DynamicAbstractObject).%FromJSON(text)
	} Catch {
		Set answer = ""
	}
	Quit response.StatusCode
}

/// The item of the shortage list <var>items</var> for part <var>part</var>, "" when there is none.
ClassMethod Item(items As %DynamicArray, part As %String) As %DynamicObject
{
	Set found = ""
	Set it = items.%GetIterator()
	While it.%GetNext(, .item) {
		If item.partId = part Set found = item Quit
	}
	Quit found
}

/// The current stored state of episode <var>episode</var> as an object of its columns, "" when there is none.
ClassMethod State(ws As %String, episode As %String) As %DynamicObject
{
	Set columns = "state,ordersOverdue,ordersToday,ordersNext7Days,ordersLater,ordersBlocked,ordersOnlyBlocker,unitsShort"
	Set rs = ##class(%SQL.Statement).%ExecDirect(, "SELECT "_columns_" FROM Contrast_Data.ShortageState WHERE workspaceId = ? AND episodeId = ? AND isCurrent = 1", ws, episode)
	Quit:'rs.%Next() ""
	Set state = {}
	For i = 1:1:$Length(columns, ",") {
		Set column = $Piece(columns, ",", i)
		Do state.%Set(column, rs.%Get(column))
	}
	Quit state
}

/// The decided line says the quantity with its unit once: on the base data the late shipment's 440 are packs of
/// "Candy Canes (12 ct)", so asking the dock reads "ask the dock about Cocoa Ridge Chocolatiers' 440 packs of candy
/// canes, promised Wed 9 Dec." and chasing "chase Cocoa Ridge Chocolatiers for a firm date for 440 packs of candy
/// canes, promised Wed 9 Dec.", after "Decided" and the time. The dock is asked about a shipment that is not past
/// its promised date with the day it is expected as well: the 117 packs read "ask the dock about Prairie Crunch
/// Snacks' 117 packs of candy canes, promised Sun 13 Dec, expected Fri 11 Dec.". Each option names its own shipment:
/// with the rules' pick asking the dock about the 117 packs, chasing the supplier names the shipment its option fact
/// names in the evidence the proposal was made on, the 440 packs, and so do the row's options as the API gives them.
/// The rows are written under a workspace of their own, a copy of the base workspace's row and of its candy-cane
/// episode, and removed after.
Method TestDecidedLine()
{
	Set ws = "t-rds-line-"_$Job
	Try {
		Set generation = ..Scratch(ws), episodeId = ..ScratchEpisode(ws, "PART001")
		Quit:'$$$AssertTrue(episodeId '= "", "the base workspace has a candy-cane episode to copy")
		Set row = ..Issue(ws, "api", "decided", "CONTRAST-D-LINE-"_$Job, , , "ask_dock", "2026-12-11 10:12:00")
		Set row.generation = generation, row.id = "di-"_generation_"-PART001-1-r1", row.episodeId = episodeId
		Set row.rulesPickShipmentId = "d9882c88-e199-4d8b-a7c6-42243814230c"
		$$$ThrowOnError(row.%Save())
		Set sentence = ##class(Contrast.Shortage).ActionSentence(ws, row.id)
		Do $$$AssertTrue($Match($Piece(sentence, ": "), "Decided \d\d:\d\d"), "the line starts with the time of the choice: "_sentence)
		Do $$$AssertEquals($Piece(sentence, ": ", 2, *), "ask the dock about Cocoa Ridge Chocolatiers' 440 packs of candy canes, promised Wed 9 Dec.", "asking the dock, the quantity in packs")
		Set row.selectedOption = "chase_supplier", row.rulesPick = "chase_supplier"
		$$$ThrowOnError(row.%Save())
		Set sentence = ##class(Contrast.Shortage).ActionSentence(ws, row.id)
		Do $$$AssertEquals($Piece(sentence, ": ", 2, *), "chase Cocoa Ridge Chocolatiers for a firm date for 440 packs of candy canes, promised Wed 9 Dec.", "chasing the supplier, the quantity in packs")
		// Chasing when the pick asks the dock, with no proposal recorded: the row does not hold the chase's shipment, and the line names none.
		Set row.rulesPick = "ask_dock"
		$$$ThrowOnError(row.%Save())
		Set sentence = ##class(Contrast.Shortage).ActionSentence(ws, row.id)
		Do $$$AssertEquals($Piece(sentence, ": ", 2, *), "chase the supplier for a firm date.", "chasing a shipment the row does not hold: no shipment is named")
		// The rules' pick asks the dock about the 117 packs expected on the planning date, promised two days later.
		Set late = "d9882c88-e199-4d8b-a7c6-42243814230c", today = "a91f55ee-528e-43a5-9dfc-97b445ea05e6"
		Set row.selectedOption = "ask_dock", row.rulesPickShipmentId = today, row.legalOptions = "A,B,C"
		$$$ThrowOnError(row.%Save())
		Set sentence = ##class(Contrast.Shortage).ActionSentence(ws, row.id)
		Do $$$AssertEquals($Piece(sentence, ": ", 2, *), "ask the dock about Prairie Crunch Snacks' 117 packs of candy canes, promised Sun 13 Dec, expected Fri 11 Dec.", "asking the dock about a shipment not past its promised date: that date, then the day it is expected")
		// Before the proposal's record is there, the row holds the pick's shipment alone.
		Do $$$AssertEquals(##class(Contrast.Evidence).RowShipment(row, "ask_dock") _ " " _ ##class(Contrast.Evidence).RowShipment(row, "chase_supplier") _ " " _ ##class(Contrast.Evidence).RowShipment(row, "hold_review"), today _ "  ", "with no proposal recorded: the pick names its shipment, chasing and holding name none")
		Set options = ##class(Contrast.Evidence).RowOptions(row.legalOptions, row.rulesPickShipmentId, ##class(Contrast.Evidence).RowShipment(row, "chase_supplier"))
		Do $$$AssertEquals(options.%Get(0).shipmentId _ " " _ options.%Get(1).%GetTypeOf("shipmentId"), today _ " null", "and the row's options: A the pick's shipment, B none yet")
		// The evidence the proposal was made on: the dock is asked about today's shipment, the supplier chased about the late one.
		Set record = ##class(Contrast.Data.AiRecord).%New()
		Set record.workspaceId = ws, record.generation = generation, record.id = "ai-"_generation_"-1", record.decisionIssueId = row.id
		Set record.episodeId = episodeId, record.evidenceRevision = 1, record.mode = "rules", record.source = "rules"
		Set record.bundleHash = "test", record.output = "{}", record.validation = "{}", record.startedAt = "2026-12-11 10:11:00", record.correlationId = "c-shortage-test-000000000001"
		Set bundle = {"facts": [{"factId": "option:ask_dock", "type": "option", "optionId": "ask_dock", "legal": true, "shipmentId": (today)}, {"factId": "option:chase_supplier", "type": "option", "optionId": "chase_supplier", "legal": true, "shipmentId": (late)}, {"factId": "option:hold_review", "type": "option", "optionId": "hold_review", "legal": true, "shipmentId": null}]}
		$$$ThrowOnError(record.bundle.Write(bundle.%ToJSON()))
		$$$ThrowOnError(record.%Save())
		Set row.aiRecordId = record.id
		$$$ThrowOnError(row.%Save())
		Do $$$AssertEquals(##class(Contrast.Evidence).RowShipment(row, "ask_dock") _ " " _ ##class(Contrast.Evidence).RowShipment(row, "chase_supplier") _ " " _ ##class(Contrast.Evidence).RowShipment(row, "hold_review"), today _ " " _ late _ " ", "with the proposal recorded: each option names its own shipment")
		Set options = ##class(Contrast.Evidence).RowOptions(row.legalOptions, row.rulesPickShipmentId, ##class(Contrast.Evidence).RowShipment(row, "chase_supplier"))
		Do $$$AssertEquals(options.%Get(0).shipmentId _ " " _ options.%Get(1).shipmentId _ " " _ options.%Get(2).%GetTypeOf("shipmentId"), today _ " " _ late _ " null", "the row's options as the API gives them: A today's shipment, B the late one, C none")
		Do $$$AssertEquals(options.%Get(1).factIds.%ToJSON(), "[""shipment:" _ late _ """,""option:chase_supplier""]", "B cites the shipment it names")
		Set sentence = ##class(Contrast.Shortage).ActionSentence(ws, row.id)
		Do $$$AssertEquals($Piece(sentence, ": ", 2, *), "ask the dock about Prairie Crunch Snacks' 117 packs of candy canes, promised Sun 13 Dec, expected Fri 11 Dec.", "asking the dock still names the pick's shipment")
		Set row.selectedOption = "chase_supplier"
		$$$ThrowOnError(row.%Save())
		Set sentence = ##class(Contrast.Shortage).ActionSentence(ws, row.id)
		Do $$$AssertEquals($Piece(sentence, ": ", 2, *), "chase Cocoa Ridge Chocolatiers for a firm date for 440 packs of candy canes, promised Wed 9 Dec.", "chasing the supplier names the late shipment, not the one the dock is asked about")
		// With the dock not an option the supplier is the pick, and chasing names the pick's shipment.
		Set row.legalOptions = "B,C", row.rulesPick = "chase_supplier", row.rulesPickShipmentId = late
		$$$ThrowOnError(row.%Save())
		Set options = ##class(Contrast.Evidence).RowOptions(row.legalOptions, row.rulesPickShipmentId, ##class(Contrast.Evidence).RowShipment(row, "chase_supplier"))
		Do $$$AssertEquals(options.%Get(0).%GetTypeOf("shipmentId") _ " " _ options.%Get(1).shipmentId, "null " _ late, "the dock not legal: A names none, B the pick's shipment")
	} Catch ex {
		Do $$$AssertFailure("TestDecidedLine raised "_ex.DisplayString())
	}
	Do ##class(%SQL.Statement).%ExecDirect(, "DELETE FROM Contrast_Data.AiRecord WHERE workspaceId = ?", ws)
	Do ..Drop(ws)
}

/// The decision task's text is for a person: it opens with where the decision is made and the shortage's address on
/// the page, then what the task records, and its last line, the only one with the correlation id, is
/// <code>cid &lt;id&gt;</code>, so a search for that line still finds it. On the public demo the address is the
/// shortage's path on the page, with no host. The row is written under a workspace of its own and removed after.
Method TestTaskText()
{
	Set ws = "t-rds-task-"_$Job
	Try {
		Set generation = ..Scratch(ws), episodeId = ..ScratchEpisode(ws, "PART001")
		Quit:'$$$AssertTrue(episodeId '= "", "the base workspace has a candy-cane episode to copy")
		Set uid = "CONTRAST-D-TASK-"_$Job, row = ..Issue(ws, "api", "analysing", uid)
		Set row.generation = generation, row.id = "di-"_generation_"-PART001-1-r1", row.episodeId = episodeId
		Set row.evidenceRevision = ##class(Contrast.Data.ShortageEpisode).KeyIdxOpen(ws, episodeId).evidenceRevision
		$$$ThrowOnError(row.%Save())
		Set answer = ##class(Contrast.Shortage).ReadyForTask(uid, .subject, .actions, .message)
		Quit:'$$$AssertEquals(answer, "go", "the task is made for an analysing row")
		Set lines = $Length(message, $Char(10))
		Do $$$AssertTrue($Piece(message, $Char(10), 1) [ ("Decide on Contrast's page: ") && ($Piece(message, $Char(10), 1) [ ("#/shortages/"_episodeId)), "the first line says where the decision is made: "_$Piece(message, $Char(10), 1))
		Do $$$AssertEquals($Piece(message, $Char(10), 2), ##class(Contrast.Shortage).#TASKWORDS, "then what the task records")
		Do $$$AssertEquals($Piece(message, $Char(10), lines), "cid "_row.correlationId, "the last line is the correlation id")
		Do $$$AssertEquals($Length(message, "cid "_row.correlationId) - 1, 1, "and no other line holds it")
		Do $$$AssertTrue(message [ ("cid "_row.correlationId), "a search for the line by containment still finds it")
		Do $$$AssertEquals(subject, "Candy canes short: decide what to do ["_ws_"/"_row.id_"]", "the task's subject says what is asked of which part, then the row's key in brackets")
		Do $$$AssertEquals(##class(Contrast.Product.Workflow).KeyOf(subject), ws_"/"_row.id, "and its key is the row's")
		Do $$$AssertTrue((lines = 3) || (lines = 4), "the text has where, what the task shows, at most one sentence of the proposal, and the correlation id ("_lines_" lines)")
		Do $$$AssertEquals(##class(Contrast.Shortage).TaskSentence(ws, "se-none"), "Shortage: decide what to do", "a shortage that is not found still gives a sentence")
		// On the public demo the instance's own address is inside the demo's host: the text gives the shortage's path on
		// the page instead, and says the rest as an installation does.
		Set demoSaved = ##class(Contrast.Test.API).SaveSettings("CONTRAST_DEMO")
		Do ##class(Contrast.Test.API).PutSetting("CONTRAST_DEMO", "1")
		Set answer = ##class(Contrast.Shortage).ReadyForTask(uid, .subject, .actions, .demoMessage)
		Do ##class(Contrast.Test.API).RestoreSettings(demoSaved)
		Set demoSaved = ""
		Quit:'$$$AssertEquals(answer, "go", "on the demo too the task is made for an analysing row")
		Do $$$AssertEquals($Piece(demoMessage, $Char(10), 1), "Decide on Contrast's page: /contrast/#/shortages/"_episodeId, "on the demo the first line gives the shortage's path on the page")
		Do $$$AssertTrue(demoMessage '[ "://", "and no address with a host: "_$Piece(demoMessage, $Char(10), 1))
		Do $$$AssertEquals($Piece(demoMessage, $Char(10), 2, *), $Piece(message, $Char(10), 2, *), "the rest of the text is as on an installation")
	} Catch ex {
		Do $$$AssertFailure("TestTaskText raised "_ex.DisplayString())
	}
	If $Get(demoSaved) '= "" Do ##class(Contrast.Test.API).RestoreSettings(demoSaved)
	Do ..Drop(ws)
}

/// A humidity alert's failed analysis read as an operation: its deadline runs from the first attempt of the alert's
/// own raise hand-off (<code>humidity_issue_raise</code>), as a shortage's runs from its raise, and a failure by an
/// answer given in the product's worklist reads the sentence that says where decisions are made. The rows are written
/// under a workspace of their own and removed after.
Method TestHumidityOperation()
{
	Set ws = "t-rds-hum-"_$Job
	Try {
		Set generation = ..Scratch(ws), id = "dh-"_generation_"-test-2026121103", op = "op-"_generation_"-900001"
		Set row = ..Issue(ws, "api", "failed", "CONTRAST-H-OP-"_$Job)
		Set row.generation = generation, row.id = id, row.subjectKind = "humidity", row.episodeId = "ex-test-2026121103"
		Set row.rulesPick = "inspect", row.analysisOperationId = op
		$$$ThrowOnError(row.%Save())
		Do ..Raised(ws, generation, id, "humidity_issue_raise", "2026-12-11 14:00:01", "2026-12-11 14:00:05")
		Set operation = ##class(Contrast.Data.Operation).%New()
		Set operation.workspaceId = ws, operation.generation = generation, operation.id = op, operation.kind = "analysis"
		Set operation.state = "failed", operation.objectType = "decision_issue", operation.objectId = id
		Set operation.errorCode = "product_call_failed", operation.createdAt = "2026-12-11 14:00:00", operation.endedAt = "2026-12-11 14:01:30"
		Set operation.correlationId = row.correlationId
		$$$ThrowOnError(operation.%Save())
		Do ..AuditRow(ws, generation, "handoff_failed", id, {"kind": "analysis", "state": "awaiting_decision", "cause": "worklist", "operationId": (op)})
		Set view = ##class(Contrast.Shortage).OperationView(ws, op)
		Quit:'$$$AssertTrue($IsObject(view), "the operation is read")
		Do $$$AssertEquals(view.deadlineAt, "2026-12-11T14:02:05Z", "the deadline runs from the first attempt of the alert's raise")
		Do $$$AssertEquals(view.error.code, "product_call_failed", "the operation failed on a product call")
		Do $$$AssertEquals(view.error.message, ##class(Contrast.Shortage).#WORKLISTWORDS, "with the sentence that says where decisions are made")
	} Catch ex {
		Do $$$AssertFailure("TestHumidityOperation raised "_ex.DisplayString())
	}
	Do ..Drop(ws)
}

/// Late work on a row whose generation has ended is refused with one <code>late_work_refused</code> audit row in the
/// workspace's current generation that names the row's decision task (<code>workflowTaskId</code>), or null for a row
/// with no task yet. Late work refused on a row of the current generation (a task asked for a row no longer being
/// analysed) names the task the same way, beside the row's state. The rows are written under a workspace of their own
/// and removed after.
Method TestLateWorkNamesTask()
{
	Set ws = "t-rds-late-"_$Job
	Try {
		Set generation = ..Scratch(ws)
		For case = "12", "", "now" {
			Set task = $Select(case = "now": "34", 1: case), state = $Select(case = "now": "awaiting_decision", 1: "analysing")
			Set uid = "CONTRAST-D-LATE-"_$Job_"-"_$Select(case = "": "none", 1: case), row = ..Issue(ws, "api", state, uid, , task)
			Set rowGeneration = $Select(case = "now": generation, 1: generation - 1), revision = $Select(case = "": 2, case = "now": 3, 1: 1)
			Set row.generation = rowGeneration, row.id = "di-"_rowGeneration_"-PART001-1-r"_revision, row.evidenceRevision = revision
			$$$ThrowOnError(row.%Save())
			Set answer = ##class(Contrast.Shortage).ReadyForTask(uid, .subject, .actions, .message)
			Do $$$AssertEquals(answer, "stop", "late work stops ("_$Select(case = "now": "current generation", 1: "ended generation")_")")
			Set rs = ##class(%SQL.Statement).%ExecDirect(, "SELECT generation, detail FROM Contrast_Data.AuditEvent WHERE workspaceId = ? AND type = 'late_work_refused' AND objectId = ? ORDER BY seq DESC", ws, row.id)
			If '$$$AssertTrue(rs.%Next(), "the refusal is audited") Continue
			Set detail = {}.%FromJSON(rs.%GetData(2))
			Do $$$AssertEquals(rs.%GetData(1), generation, "in the current generation")
			Do $$$AssertEquals(detail.kind_" "_detail.generation, "task "_rowGeneration, "the work and the row's generation")
			If case = "" {
				Do $$$AssertEquals(detail.%GetTypeOf("workflowTaskId"), "null", "no task yet: workflowTaskId is null")
			} Else {
				Do $$$AssertEquals(detail.%GetTypeOf("workflowTaskId")_" "_detail.workflowTaskId, "string "_task, "the row's decision task is named")
			}
			If case = "now" Do $$$AssertEquals(detail.state, "awaiting_decision", "and, in the current generation, the row's state")
		}
	} Catch ex {
		Do $$$AssertFailure("TestLateWorkNamesTask raised "_ex.DisplayString())
	}
	Do ..Drop(ws)
}

/// Writes a delivered raise hand-off of kind <var>kind</var> for decision issue <var>id</var> in workspace
/// <var>ws</var>, made at <var>created</var> and first attempted at <var>attempted</var>.
ClassMethod Raised(ws As %String, generation As %Integer, id As %String, kind As %String, created As %String, attempted As %String)
{
	Set row = ##class(Contrast.Data.Handoff).%New()
	Set row.workspaceId = ws, row.generation = generation, row.id = "ho-"_generation_"-900001", row.kind = kind, row.state = "delivered"
	Set row.targetGeneration = generation, row.objectType = "decision_issue", row.objectId = id, row.payload = "{}", row.attempts = 1
	Set row.nextAttemptAt = "2999-12-31 00:00:00", row.createdAt = created, row.firstAttemptAt = attempted, row.claimedAt = attempted
	Set row.deliveredAt = attempted, row.productRef = "p-test", row.correlationId = "c-shortage-test-000000000001"
	$$$ThrowOnError(row.%Save())
}

/// Writes an audit row of <var>type</var> about decision issue <var>id</var> in workspace <var>ws</var>, with
/// <var>detail</var>.
ClassMethod AuditRow(ws As %String, generation As %Integer, type As %String, id As %String, detail As %DynamicObject)
{
	Set row = ##class(Contrast.Data.AuditEvent).%New()
	Set row.workspaceId = ws, row.generation = generation, row.id = "au-"_generation_"-900001", row.seq = 900001
	Set row.type = type, row.at = "2026-12-11 14:01:30", row.planningDate = $ZDateH("2026-12-11", 3), row.workspaceRevision = 0
	Set row.actor = "system", row.objectType = "decision_issue", row.objectId = id, row.detail = detail.%ToJSON()
	Set row.correlationId = "c-shortage-test-000000000001"
	$$$ThrowOnError(row.%Save())
}

/// A workspace of a test's own, <var>ws</var> (starting <code>t-rds-</code>): a copy of the base workspace's row under
/// that id. Returns its generation.
ClassMethod Scratch(ws As %String) As %Integer
{
	Do ..Drop(ws)
	Set row = ##class(Contrast.Data.Workspace).KeyIdxOpen(..#WS).%ConstructClone(0)
	Set row.id = ws, row.kind = "scenario", row.visitorId = ""
	$$$ThrowOnError(row.%Save())
	Quit row.generation
}

/// A copy in workspace <var>ws</var> of the base workspace's episode of <var>partId</var> that is not resolved; its id,
/// or "" when the base workspace has none.
ClassMethod ScratchEpisode(ws As %String, partId As %String) As %String
{
	Set rs = ##class(%SQL.Statement).%ExecDirect(, "SELECT id FROM Contrast_Data.ShortageEpisode WHERE workspaceId = ? AND partId = ? AND state <> 'resolved'", ..#WS, partId)
	If 'rs.%Next() Quit ""
	Set episode = ##class(Contrast.Data.ShortageEpisode).KeyIdxOpen(..#WS, rs.%GetData(1)).%ConstructClone(0)
	Set episode.workspaceId = ws
	$$$ThrowOnError(episode.%Save())
	Quit episode.id
}

/// Removes a workspace of a test's own (<method>Scratch</method>) with every row written under it.
ClassMethod Drop(ws As %String)
{
	Quit:$Extract(ws, 1, 6)'="t-rds-"
	For table = "AuditEvent", "DecisionIssue", "ShortageEpisode", "Operation", "Handoff" {
		Do ##class(%SQL.Statement).%ExecDirect(, "DELETE FROM Contrast_Data."_table_" WHERE workspaceId = ?", ws)
	}
	Do ##class(%SQL.Statement).%ExecDirect(, "DELETE FROM Contrast_Data.Workspace WHERE id = ?", ws)
	Kill ^Contrast.Seq(ws)
}

/// The parts with an episode in <var>ws</var> that the reference list <var>parts</var> does not name, comma separated,
/// with the number of episodes in <var>count</var>.
ClassMethod OtherEpisodes(ws As %String, parts As %DynamicArray, Output count As %Integer) As %String
{
	Set named = ""
	Set it = parts.%GetIterator()
	While it.%GetNext(, .reference) { Set named = named_$ListBuild(reference.part) }
	Set others = "", count = 0
	Set rs = ##class(%SQL.Statement).%ExecDirect(, "SELECT partId FROM Contrast_Data.ShortageEpisode WHERE workspaceId = ? ORDER BY partId", ws)
	While rs.%Next() {
		Set count = count + 1
		If '$ListFind(named, rs.partId) Set others = others_$Select(others = "": "", 1: ",")_rs.partId
	}
	Quit others
}

}
