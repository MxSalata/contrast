/// Tests of the analysis started while a visitor's workspace is made or reset (<method>Contrast.Shortage:RaiseAhead</method>):
/// with <code>CONTRAST_MAX_ANALYSES_AHEAD</code> 1 or more on a demo start, the workspace's shortage is being analysed
/// before the answer that made it is sent, and the product's analysis then ends with the base workspace's options; with
/// the default 0, without room, or at a limit, nothing is written and the workspace is made as before.
/// <p>Needs a demo start (<code>CONTRAST_DEMO=1</code>) in test mode; on a local install every test is skipped. Each test
/// makes its own visitors with <method>Contrast.Workspace:IssueVisitor</method>, as <code>POST /workspace</code> does, from
/// addresses of its own, changes the settings it needs only for its time, and removes its visitors after. The hand-off
/// worker's production item is held for the whole class, so every hand-off runs in the test's own passes.</p>
Class Contrast.Test.AnalysisAhead Extends %UnitTest.TestCase
{

/// The settings the tests change for their time and put back.
Parameter SETTINGS = "CONTRAST_MAX_ANALYSES_AHEAD,CONTRAST_DEMO,CONTRAST_MAX_ISSUES_PER_WORKSPACE,CONTRAST_MAX_OPEN_VISITOR_ISSUES,CONTRAST_MAX_VISITOR_ISSUES_PER_DAY,CONTRAST_MAX_ANALYSES_PER_WORKSPACE,CONTRAST_VISITOR_ISSUES,CONTRAST_NEW_VISITORS_PER_ADDRESS_HOUR,CONTRAST_NEW_VISITORS_PER_HOUR,CONTRAST_MAX_VISITORS";

/// The correlation id of the visits this class makes.
Parameter CID = "c-analysis-ahead-00000001";

/// Seconds a test waits for the product's analysis to bring an issue to its decision task.
Parameter ANALYSISWAIT = 90;

/// The most milliseconds the raise may add to a workspace's creation, at the median of three.
Parameter COSTMS = 300;

/// 1 when <method>OnBeforeAllTests</method> held the worker's production item, so it is let go afterwards.
Property WorkerHeld As %Boolean [ InitialExpression = 0 ];

Method OnBeforeAllTests() As %Status
{
	If ##class(Contrast.Setup).Setting("CONTRAST_DEMO") '= "1" Quit $$$OK
	If ##class(Contrast.Setup).Setting("CONTRAST_TEST_MODE") '= "1" Quit $$$ERROR($$$GeneralError, "these tests need CONTRAST_TEST_MODE=1")
	Set ..WorkerHeld = ##class(Contrast.Test.Worker).HoldWorker()
	Quit $$$OK
}

Method OnAfterAllTests() As %Status
{
	Do ##class(Contrast.Test.Worker).ReleaseWorker(..WorkerHeld)
	Set ..WorkerHeld = 0
	Quit $$$OK
}

/// A new visitor on the demo with the setting at 4: right after the visit is admitted and its workspace made, the
/// workspace's shortage holds a decision issue raised by that visit (its correlation id), <code>raising</code> or later,
/// counted once as an issue and once as an analysis, <code>decision_issue_raised</code> audited by the system, and the
/// mark says <code>raised</code> with the issue's id. The product's analysis then brings it to its decision task, and its
/// options, the rules' pick and the pick's shipment, and what each option's shipment would free, equal the base
/// workspace's for the same part.
Method TestNewVisitor()
{
	Quit:'..Demo()
	Set saved = ##class(Contrast.Test.API).SaveSettings(..#SETTINGS), today = $ZDate($ZTimeStamp, 3), day = ##class(Contrast.Test.Workspace).DayIssues(today), visitors = ""
	Try {
		Do ..Ready(4)
		Set ws = ..Visit(1, .visitors, .cid)
		If '$$$AssertTrue(ws '= "", "a visitor is admitted and its workspace made") Quit
		Set id = ..Issue(ws, 1, .episodeId)
		If '$$$AssertTrue(id '= "", "right after the visit the shortage holds a decision issue") Do $$$LogMessage(..MarkText(ws, 1)) Quit
		Do $$$AssertTrue(",raising,analysing,awaiting_decision," [ (","_..Col(ws, id, "state")_","), "raising or later: "_..Col(ws, id, "state"))
		Do $$$AssertEquals(..Col(ws, id, "correlationId"), cid, "raised by the visit itself")
		Do $$$AssertEquals(..Counters(ws), "1 1", "counted once as an issue and once as an analysis")
		Do $$$AssertEquals(..Value("SELECT actor||' '||correlationId FROM Contrast_Data.AuditEvent WHERE workspaceId = ? AND type = 'decision_issue_raised' AND objectId = ?", ws, id), "system "_cid, "decision_issue_raised audited by the system, with the visit's correlation id")
		Do $$$AssertEquals(..MarkText(ws, 1), "raised "_id, "the mark says raised, naming the issue")
		Do ..AssertLikeBase(ws, id, episodeId, "a new visitor")
	} Catch ex {
		Do $$$AssertFailure("TestNewVisitor raised "_ex.DisplayString())
	}
	Do ..End(visitors, saved, today, day)
}

/// The visitor's workspace reset through <code>POST /workspace/reset</code>, as the page's Reset sends it: right after
/// the answer, generation 2's shortage holds its own decision issue, <code>raising</code> or later, the mark of
/// generation 2 says <code>raised</code>, and the product's analysis ends with the base workspace's options. The same
/// request sent again with its key is answered from the stored answer and raises nothing more.
Method TestResetVisitor()
{
	Quit:'..Demo()
	Set saved = ##class(Contrast.Test.API).SaveSettings(..#SETTINGS), today = $ZDate($ZTimeStamp, 3), day = ##class(Contrast.Test.Workspace).DayIssues(today), visitors = ""
	Try {
		Do ..Ready(4)
		Set ws = ..Visit(2, .visitors, .cid, .token)
		If '$$$AssertTrue(ws '= "", "a visitor is admitted and its workspace made") Quit
		Do $$$AssertTrue(..Issue(ws, 1) '= "", "generation 1 holds its issue")
		Set headers = {"cookie": (token), "X-Contrast-Request": "1", "Idempotency-Key": (##class(Contrast.Test.Analysis).Key()), "X-Contrast-Generation": "1"}
		Set sc = ##class(Contrast.Test.Workspace).Call("POST", "/workspace/reset", , headers, , .status, , .text)
		If '$$$AssertStatusOK(sc, "the reset is sent") Quit
		If '$$$AssertEquals(status, 200, "the reset answers 200") Do $$$LogMessage($Extract(text, 1, 500)) Quit
		Set id = ..Issue(ws, 2, .episodeId)
		If '$$$AssertTrue(id '= "", "right after the reset's answer generation 2's shortage holds a decision issue") Do $$$LogMessage(..MarkText(ws, 2)) Quit
		Do $$$AssertTrue(",raising,analysing,awaiting_decision," [ (","_..Col(ws, id, "state")_","), "raising or later: "_..Col(ws, id, "state"))
		Do $$$AssertEquals(..MarkText(ws, 2), "raised "_id, "the mark of generation 2 says raised")
		Set issues = ..Value("SELECT COUNT(*) FROM Contrast_Data.DecisionIssue WHERE workspaceId = ? AND subjectKind = 'shortage'", ws)
		Set sc = ##class(Contrast.Test.Workspace).Call("POST", "/workspace/reset", , headers, , .status, .got, .text)
		Do $$$AssertEquals(status_" "_$Get(got("IDEMPOTENCY-REPLAYED")), "200 true", "the same reset sent again is answered from its stored answer")
		Do $$$AssertEquals(..Value("SELECT COUNT(*) FROM Contrast_Data.DecisionIssue WHERE workspaceId = ? AND subjectKind = 'shortage'", ws), issues, "and raises nothing more")
		Do ..AssertLikeBase(ws, id, episodeId, "after a reset")
	} Catch ex {
		Do $$$AssertFailure("TestResetVisitor raised "_ex.DisplayString())
	}
	Do ..End(visitors, saved, today, day)
}

/// With the setting absent (on a start whose environment does not set it) and then at 0, a new visitor's workspace holds
/// no decision issue, counts nothing and leaves no mark. With <code>CONTRAST_DEMO</code> at 0 and the setting at 4,
/// <method>Contrast.Shortage:RaiseAhead</method> called on a visitor's workspace under its lock and in a transaction
/// writes nothing and leaves no mark.
Method TestOffByDefault()
{
	Quit:'..Demo()
	Set saved = ##class(Contrast.Test.API).SaveSettings(..#SETTINGS), today = $ZDate($ZTimeStamp, 3), day = ##class(Contrast.Test.Workspace).DayIssues(today), visitors = ""
	Try {
		Do ..Ready(4)
		Kill ^Contrast.Config("setting", "CONTRAST_MAX_ANALYSES_AHEAD")
		If $SYSTEM.Util.GetEnviron("CONTRAST_MAX_ANALYSES_AHEAD") = "" {
			Do $$$AssertEquals(##class(Contrast.Shortage).AheadBound(), 0, "absent, the setting reads 0")
			Set ws = ..Visit(3, .visitors)
			If $$$AssertTrue(ws '= "", "a visitor is admitted with the setting absent") {
				Do $$$AssertEquals(..Issue(ws, 1), "", "absent: no decision issue")
				Do $$$AssertEquals(..Counters(ws), "0 0", "absent: nothing counted")
				Do $$$AssertEquals(..MarkText(ws, 1), "", "absent: no mark")
			}
		} Else {
			Do $$$LogMessage("this start's environment sets CONTRAST_MAX_ANALYSES_AHEAD, so the setting is never absent here")
		}
		Do ##class(Contrast.Test.API).PutSetting("CONTRAST_MAX_ANALYSES_AHEAD", 0)
		Set ws = ..Visit(4, .visitors)
		If $$$AssertTrue(ws '= "", "a visitor is admitted with the setting at 0") {
			Do $$$AssertEquals(..Issue(ws, 1), "", "0: no decision issue")
			Do $$$AssertEquals(..Counters(ws), "0 0", "0: nothing counted")
			Do $$$AssertEquals(..MarkText(ws, 1), "", "0: no mark")
		}
		For value = "x", "-1", "2.5" {
			Do ##class(Contrast.Test.API).PutSetting("CONTRAST_MAX_ANALYSES_AHEAD", value)
			Do $$$AssertEquals(##class(Contrast.Shortage).AheadBound(), 0, "the setting "_value_" counts as 0")
		}
		// Off the demo, at 4: called on a visitor's workspace as its creation calls it, it writes nothing.
		Do ##class(Contrast.Test.API).PutSetting("CONTRAST_MAX_ANALYSES_AHEAD", 4)
		Do ##class(Contrast.Test.API).PutSetting("CONTRAST_DEMO", 0)
		Set footprint = ##class(Contrast.Test.VisitorIssues).Footprint(ws)
		If (ws '= "") && ##class(Contrast.Workspace).Lock(ws) {
			TStart
			Set level = $TLevel
			Do ##class(Contrast.Engine).Plan(ws, 1, ..#CID, .plan, .ms, .input)
			Do ##class(Contrast.Shortage).RaiseAhead(ws, 1, input, ..#CID)
			Do $$$AssertEquals($TLevel, level, "it leaves the transaction's level as it found it")
			TCommit
			Do ##class(Contrast.Workspace).Unlock(ws)
		}
		Do $$$AssertEquals(##class(Contrast.Test.VisitorIssues).Footprint(ws), footprint, "off the demo: nothing written")
		Do $$$AssertEquals(..MarkText(ws, 1), "", "off the demo: no mark")
	} Catch ex {
		Do $$$AssertFailure("TestOffByDefault raised "_ex.DisplayString())
	}
	While $TLevel > 0 { TRollback 1 }
	Do ..End(visitors, saved, today, day)
}

/// Nothing is raised ahead without room, each case end to end through a visit, and nothing is counted: (1) as many
/// visitors' analyses under way as the setting allows; (2) half of <code>open_issues</code> taken; (3) half of the
/// day's <code>daily_issues</code> taken; (4) the visitor's address holding half its share of the open issues: of two
/// visitors from one address, the second gets no issue and its mark names its address, while a visitor from another
/// address still gets one. In each case the mark says <code>no_room</code> and why.
Method TestNoRoom()
{
	Quit:'..Demo()
	Set saved = ##class(Contrast.Test.API).SaveSettings(..#SETTINGS), today = $ZDate($ZTimeStamp, 3), day = ##class(Contrast.Test.Workspace).DayIssues(today), visitors = ""
	Try {
		Do ..Ready(0)
		// (1) An analysis under way in a workspace of this test, and the setting at the number under way.
		Set held = ..Visit(5, .visitors)
		If '$$$AssertTrue(held '= "", "a visitor whose workspace holds an analysis under way") Quit
		Do ##class(Contrast.Test.Workspace).Issue(held, 1, 901, "analysing", "shortage", "")
		Set busy = ..Busy()
		Do ##class(Contrast.Test.API).PutSetting("CONTRAST_MAX_ANALYSES_AHEAD", busy)
		Set ws = ..Visit(6, .visitors)
		Do ..AssertNoRoom(ws, busy_" visitors' analyses are under way, the most CONTRAST_MAX_ANALYSES_AHEAD allows", "(1) the analyses under way")

		// (2) Half of the open issues taken: the limit at twice those open now.
		Do ##class(Contrast.Test.API).PutSetting("CONTRAST_MAX_ANALYSES_AHEAD", 1000)
		Set open = ##class(Contrast.Workspace).SharedCount("open_issues", today)
		Do ##class(Contrast.Test.Workspace).Limit("open_issues", 2 * open)
		Set ws = ..Visit(7, .visitors)
		Do ..AssertNoRoom(ws, open_" of "_(2 * open)_" open issues are taken, half are kept for analyses asked on the page", "(2) the open issues")
		Do ##class(Contrast.Test.Workspace).Limit("open_issues", 1000)

		// (3) Half of the day's issues taken: the limit at twice the day's count (one put in when the day holds none).
		If ##class(Contrast.Workspace).DailyIssues(today) = 0 Do ##class(Contrast.Test.Workspace).PutCount("issues", today, 1)
		Set daily = ##class(Contrast.Workspace).DailyIssues(today)
		Do ##class(Contrast.Test.Workspace).Limit("daily_issues", 2 * daily)
		Set ws = ..Visit(8, .visitors)
		Do ..AssertNoRoom(ws, daily_" of "_(2 * daily)_" of today's issues are taken, half are kept for analyses asked on the page", "(3) the day's issues")
		Do ##class(Contrast.Test.Workspace).Limit("daily_issues", 100000)

		// (4) One address holding half its share of the open issues: a limit of 15 is a share of 3 and half of it 1, while
		// half of the whole pool (7) is not reached by this test's own two issues.
		Do ..Forget(held)
		Set value = 15, share = ##class(Contrast.Workspace).AddressShare(value)
		Do $$$AssertEquals(share \ 2, 1, "an address's share of "_value_" is "_share_", half of it 1")
		If (..OpenIssues() + 2) >= (value \ 2) Do $$$AssertSkipped("(4) this start holds "_..OpenIssues()_" open visitors' issues, so half of a pool of "_value_" leaves no room for the case's own two") Quit
		Do ##class(Contrast.Test.Workspace).Limit("open_issues", value)
		Set first = ..Visit(9, .visitors)
		If $$$AssertTrue((first '= "") && (..Issue(first, 1) '= ""), "the address's first visitor gets its analysis started") {
			Set second = ..Visit(9, .visitors)
			Set count = ##class(Contrast.Workspace).SharedCount("open_issues", today, ..Source(second))
			Do ..AssertNoRoom(second, "its address holds "_count_" of its share of "_share_" open issues, half are kept for analyses asked on the page", "(4) the address's second visitor")
			Set other = ..Visit(10, .visitors)
			Do $$$AssertTrue((other '= "") && (..Issue(other, 1) '= ""), "(4) a visitor from another address still gets its analysis started")
		}
	} Catch ex {
		Do $$$AssertFailure("TestNoRoom raised "_ex.DisplayString())
	}
	Do ..End(visitors, saved, today, day)
}

/// At a limit the analyse route would refuse, nothing is written: with <code>CONTRAST_MAX_ISSUES_PER_WORKSPACE</code> 0
/// the visitor is admitted and its workspace made, with no decision issue, nothing counted, the day's issues as they
/// were, and the mark <code>refused</code> naming <code>issues</code>.
Method TestRefusedWritesNothing()
{
	Quit:'..Demo()
	Set saved = ##class(Contrast.Test.API).SaveSettings(..#SETTINGS), today = $ZDate($ZTimeStamp, 3), day = ##class(Contrast.Test.Workspace).DayIssues(today), visitors = ""
	Try {
		Do ..Ready(4)
		Do ##class(Contrast.Test.Workspace).Limit("issues", 0)
		Set before = ##class(Contrast.Workspace).DailyIssues(today), open = ..OpenIssues()
		Set ws = ..Visit(11, .visitors)
		If '$$$AssertTrue(ws '= "", "the visitor is admitted and its workspace made") Quit
		Do $$$AssertTrue(##class(Contrast.Workspace).Context(ws).planId '= "", "with its plan published")
		Do $$$AssertEquals(..Issue(ws, 1), "", "no decision issue")
		Do $$$AssertEquals(..Counters(ws), "0 0", "nothing counted in the workspace")
		Do $$$AssertEquals(##class(Contrast.Workspace).DailyIssues(today)_" "_..OpenIssues(), before_" "_open, "the day's issues and the open issues as they were")
		Do $$$AssertEquals(..Value("SELECT COUNT(*) FROM Contrast_Data.Handoff WHERE workspaceId = ? AND kind = 'decision_issue_raise'", ws), 0, "no raise hand-off")
		Do $$$AssertEquals(..MarkText(ws, 1), "refused issues", "the mark says refused, naming the limit")
	} Catch ex {
		Do $$$AssertFailure("TestRefusedWritesNothing raised "_ex.DisplayString())
	}
	Do ..End(visitors, saved, today, day)
}

/// Two visitors admitted at the same moment in two processes, from two addresses: both workspaces hold their decision
/// issue right after their creation, and both reach the decision task.
Method TestTwoAtOnce()
{
	Quit:'..Demo()
	Set saved = ##class(Contrast.Test.API).SaveSettings(..#SETTINGS), today = $ZDate($ZTimeStamp, 3), day = ##class(Contrast.Test.Workspace).DayIssues(today), visitors = ""
	Set node = $Name(^IRIS.Temp.ContrastAnalysisAheadTest("two"))
	Kill @node
	Try {
		Do ..Ready(4)
		Job ##class(Contrast.Test.AnalysisAhead).Admit("a", ..Address(12))
		Job ##class(Contrast.Test.AnalysisAhead).Admit("b", ..Address(13))
		Set @node@("go") = 1
		For i = 1:1:1200 { Quit:($Get(@node@("a", "done"))'="")&&($Get(@node@("b", "done"))'="")  Hang 0.05 }
		For tag = "a", "b" { If $Get(@node@(tag, "visitorId")) '= "" Set visitors = visitors_$ListBuild(@node@(tag, "visitorId")) }
		For tag = "a", "b" {
			If '$$$AssertEquals($Get(@node@(tag, "done")), "ok", "visitor "_tag_" is admitted") Continue
			Do $$$AssertTrue($Get(@node@(tag, "issue")) '= "", "visitor "_tag_"'s workspace holds its issue right after its creation ("_$Get(@node@(tag, "state"))_")")
		}
		Quit:$ListLength(visitors)'=2
		For tag = "a", "b" {
			Set ws = "v-"_@node@(tag, "visitorId")_"-friday", id = $Get(@node@(tag, "issue"))
			Continue:id=""
			Set state = ##class(Contrast.Test.VisitorIssues).Await(ws, id, "awaiting_decision", ..#ANALYSISWAIT)
			Do $$$AssertEquals(state, "awaiting_decision", "visitor "_tag_"'s analysis reaches its decision task")
		}
	} Catch ex {
		Do $$$AssertFailure("TestTwoAtOnce raised "_ex.DisplayString())
	}
	Kill @node
	Do ..End(visitors, saved, today, day)
}

/// One admission of <method>TestTwoAtOnce</method> in its own process, from <var>address</var>, once the test says go;
/// records under <code>^IRIS.Temp.ContrastAnalysisAheadTest("two", tag)</code> the visitor, its workspace's decision
/// issue and state right after the admission returned, and the outcome.
ClassMethod Admit(tag As %String, address As %String)
{
	Set node = $Name(^IRIS.Temp.ContrastAnalysisAheadTest("two", tag))
	For i = 1:1:200 { Quit:$Get(^IRIS.Temp.ContrastAnalysisAheadTest("two", "go"))  Hang 0.05 }
	Set sc = ##class(Contrast.Workspace).IssueVisitor(address, ..#CID, .visitorId, .token, .planId)
	Set @node@("visitorId") = $Get(visitorId)
	If $$$ISOK(sc) {
		Set id = ..Issue("v-"_visitorId_"-friday", 1)
		Set @node@("issue") = id, @node@("state") = $Select(id '= "": ..Col("v-"_visitorId_"-friday", id, "state"), 1: "")
	}
	Set @node@("done") = $Select($$$ISOK(sc): "ok", 1: ##class(Contrast.Engine).ErrorCode(sc))
}

/// What the raise adds to a workspace's creation: three visitors made one after another, each mark's milliseconds (the
/// time <method>Contrast.Shortage:RaiseAhead</method> took inside <method>Contrast.Workspace:VisitorWorkspace</method>)
/// logged, and the median at most <parameter>COSTMS</parameter>.
Method TestCost()
{
	Quit:'..Demo()
	Set saved = ##class(Contrast.Test.API).SaveSettings(..#SETTINGS), today = $ZDate($ZTimeStamp, 3), day = ##class(Contrast.Test.Workspace).DayIssues(today), visitors = ""
	Try {
		Do ..Ready(1000)
		Set times = "", all = ""
		For n = 14, 15, 16 {
			Set ws = ..Visit(n, .visitors)
			Continue:ws=""
			Set mark = $Get(^IRIS.Temp.ContrastAnalysisAhead($Namespace, ws, 1))
			If '$$$AssertEquals($ListGet(mark, 1), "raised", "visitor "_n_": raised") Continue
			Set ms = +$ListGet(mark, 3), all = all_$ListBuild(ms), times = times_$Select(times = "": "", 1: ", ")_ms_" ms"
		}
		Do $$$LogMessage("the raise's time inside each creation: "_times)
		If $$$AssertEquals($ListLength(all), 3, "three visitors raised ahead") {
			Set a = $List(all, 1), b = $List(all, 2), c = $List(all, 3)
			Set ms = a + b + c - $Select(a > b: $Select(a > c: a, 1: c), 1: $Select(b > c: b, 1: c)) - $Select(a < b: $Select(a < c: a, 1: c), 1: $Select(b < c: b, 1: c))
			Do $$$AssertTrue(ms <= ..#COSTMS, "the median, "_ms_" ms, is at most "_..#COSTMS_" ms")
		}
	} Catch ex {
		Do $$$AssertFailure("TestCost raised "_ex.DisplayString())
	}
	Do ..End(visitors, saved, today, day)
}

// ---- Helpers ----

/// Whether this start is a demo start; otherwise the test is skipped, saying so.
Method Demo() As %Boolean
{
	If ##class(Contrast.Setup).Setting("CONTRAST_DEMO") = "1" Quit 1
	Do $$$AssertSkipped("the analysis is started ahead on a demo start only")
	Quit 0
}

/// The settings every test starts from: room for its visitors, the visitors' issues in the product, every limit as the
/// demo ships it, and the setting at <var>ahead</var>.
ClassMethod Ready(ahead As %Integer)
{
	Do ##class(Contrast.Test.Workspace).Room()
	Do ##class(Contrast.Test.API).PutSetting("CONTRAST_VISITOR_ISSUES", "product")
	For name = "CONTRAST_MAX_ISSUES_PER_WORKSPACE", "CONTRAST_MAX_ANALYSES_PER_WORKSPACE" { Kill ^Contrast.Config("setting", name) }
	Do ##class(Contrast.Test.API).PutSetting("CONTRAST_MAX_OPEN_VISITOR_ISSUES", 1000)
	Do ##class(Contrast.Test.API).PutSetting("CONTRAST_MAX_VISITOR_ISSUES_PER_DAY", 100000)
	Do ##class(Contrast.Test.API).PutSetting("CONTRAST_MAX_ANALYSES_AHEAD", ahead)
}

/// A visitor admitted as <code>POST /workspace</code> admits one, from this class's address number <var>n</var>; its
/// workspace's id, or "" when none was made. The visitor is added to <var>visitors</var>; <var>cid</var> is the visit's
/// correlation id and <var>token</var> its cookie's value.
ClassMethod Visit(n As %Integer, ByRef visitors As %List, Output cid As %String, Output token As %String) As %String
{
	Set cid = "c-ahead-"_$Translate($Justify(n, 2), " ", "0")_"-"_$Extract($ZConvert(##class(%xsd.hexBinary).LogicalToXSD($System.Encryption.GenCryptRand(8)), "L"), 1, 14)
	Set sc = ##class(Contrast.Workspace).IssueVisitor(..Address(n), cid, .visitorId, .token, .planId)
	If $Get(visitorId) '= "" Set visitors = visitors_$ListBuild(visitorId)
	Quit $Select($$$ISOK(sc): "v-"_visitorId_"-friday", 1: "")
}

/// The client address of this class's number <var>n</var>, of its own for this process (documentation addresses).
ClassMethod Address(n As %Integer) As %String
{
	Quit "192.0.2."_(((($Job * 17) + n) # 250) + 1)
}

/// The id of the decision issue of the first shortage of <var>ws</var>'s generation <var>generation</var> that wants a
/// decision, at its evidence revision; "" when it has none. <var>episodeId</var> is that shortage.
ClassMethod Issue(ws As %String, generation As %Integer, Output episodeId As %String) As %String
{
	Set episodeId = ..Value("SELECT TOP 1 id FROM Contrast_Data.ShortageEpisode WHERE workspaceId = ? AND generation = ? AND state = 'decision_required' ORDER BY partId", ws, generation)
	Quit:episodeId="" ""
	Quit ##class(Contrast.Test.VisitorIssues).Current(ws, episodeId)
}

/// The mark <method>Contrast.Shortage:RaiseAhead</method> left for <var>ws</var>'s generation <var>generation</var>: its
/// outcome and detail, "" when it left none.
ClassMethod MarkText(ws As %String, generation As %Integer) As %String
{
	Set mark = $Get(^IRIS.Temp.ContrastAnalysisAhead($Namespace, ws, generation))
	Quit:mark="" ""
	Quit $ListGet(mark, 1)_" "_$ListGet(mark, 2)
}

/// Asserts that the visit made workspace <var>ws</var> with no decision issue and nothing counted, and that its mark says
/// <code>no_room</code> with <var>why</var>.
Method AssertNoRoom(ws As %String, why As %String, name As %String)
{
	If '$$$AssertTrue(ws '= "", name_": the visitor is admitted and its workspace made") Quit
	Do $$$AssertEquals(..Issue(ws, 1), "", name_": no decision issue")
	Do $$$AssertEquals(..Counters(ws), "0 0", name_": nothing counted")
	Do $$$AssertEquals(..MarkText(ws, 1), "no_room "_why, name_": the mark says why")
}

/// Waits for decision issue <var>id</var> of <var>ws</var> to reach its decision task, then asserts that what the first
/// screen reads of it equals the base workspace's issue for the same part: the options, the rules' pick and its
/// shipment, and each option's shipment's effect as <method>Contrast.Shortage:Read</method> gives it.
Method AssertLikeBase(ws As %String, id As %String, episodeId As %String, name As %String)
{
	Set state = ##class(Contrast.Test.VisitorIssues).Await(ws, id, "awaiting_decision", ..#ANALYSISWAIT)
	If '$$$AssertEquals(state, "awaiting_decision", name_": the product's analysis brings it to its decision task") Do $$$LogMessage(##class(Contrast.Test.VisitorIssues).RaiseState(ws, id)) Quit
	Set part = ..Value("SELECT partId FROM Contrast_Data.ShortageEpisode WHERE workspaceId = ? AND id = ?", ws, episodeId)
	Set g = ..Value("SELECT generation FROM Contrast_Data.Workspace WHERE id = 'base'")
	Set baseEpisode = ..Value("SELECT id FROM Contrast_Data.ShortageEpisode WHERE workspaceId = 'base' AND generation = ? AND partId = ? AND state = 'decision_required'", g, part)
	Set baseId = $Select(baseEpisode '= "": ##class(Contrast.Test.VisitorIssues).Current("base", baseEpisode), 1: "")
	If '$$$AssertTrue(baseId '= "", name_": the base workspace's shortage of "_part_" has its issue") Quit
	For column = "legalOptions", "rulesPick", "rulesPickShipmentId" {
		Do $$$AssertEquals(..Col(ws, id, column), ..Col("base", baseId, column), name_": "_column_" as the base's")
	}
	Do $$$AssertEquals(..Effects(ws, episodeId), ..Effects("base", baseEpisode), name_": each option's shipment frees what the base's does")
}

/// Each option of the decision issue of shortage <var>episodeId</var> of <var>ws</var>, as the shortage's read with its
/// evidence gives it: the option, whether it is legal, its shipment and that shipment's effect.
ClassMethod Effects(ws As %String, episodeId As %String) As %String
{
	Set g = ..Value("SELECT generation FROM Contrast_Data.Workspace WHERE id = ?", ws)
	Set sc = ##class(Contrast.Shortage).Read(ws, g, episodeId, 1, .shortage, .evidence)
	If $$$ISERR(sc) Quit "not read: "_$System.Status.GetErrorText(sc)
	If '$IsObject(shortage.decisionIssue) Quit "no issue"
	Set out = "", iter = shortage.decisionIssue.options.%GetIterator()
	While iter.%GetNext(, .option) {
		Set effect = option.effect, said = "none"
		If $IsObject(effect) Set said = effect.ordersGained_"/"_effect.ordersLost_"/"_effect.gainedDueNow
		Set out = out_option.optionId_" "_option.legal_" "_option.shipmentId_" "_said_"; "
	}
	Quit out
}

/// The workspace's issues raised and analyses run.
ClassMethod Counters(ws As %String) As %String
{
	Quit (+..Value("SELECT issuesRaised FROM Contrast_Data.Workspace WHERE id = ?", ws))_" "_(+..Value("SELECT analysesRun FROM Contrast_Data.Workspace WHERE id = ?", ws))
}

/// The visitors' decision issues being raised or analysed, in their workspaces' current generations, not simulated.
ClassMethod Busy() As %Integer
{
	Quit +..Value("SELECT COUNT(*) FROM Contrast_Data.DecisionIssue d, Contrast_Data.Workspace w WHERE w.kind = 'visitor' AND d.workspaceId = w.id AND d.generation = w.generation AND d.simulated = 0 AND d.state IN ('raising', 'analysing')")
}

/// The visitors' decision issues in an open state, as the limit on open issues counts them.
ClassMethod OpenIssues() As %Integer
{
	Quit ##class(Contrast.Test.Workspace).OpenIssues()
}

/// The address workspace <var>ws</var>'s visitor is counted by.
ClassMethod Source(ws As %String) As %String
{
	Quit ..Value("SELECT v.sourceHash FROM Contrast_Data.Visitor v, Contrast_Data.Workspace w WHERE w.id = ? AND v.visitorId = w.visitorId", ws)
}

/// Column <var>column</var> of decision issue <var>id</var> of <var>ws</var>.
ClassMethod Col(ws As %String, id As %String, column As %String) As %String
{
	Quit ##class(Contrast.Test.DecisionGuards).Col(ws, id, column)
}

/// The first column of the first row <var>sql</var> answers with <var>args</var>, "" when none.
ClassMethod Value(sql As %String, args...) As %String
{
	Quit ##class(Contrast.Test.DecisionGuards).Value(sql, args...)
}

/// Removes workspace <var>ws</var> and every row written for it.
ClassMethod Forget(ws As %String)
{
	Do ##class(Contrast.Test.Workspace).Forget(ws)
}

/// The end of every test: its visitors and their workspaces removed with their marks, the settings and the day's count
/// of issues put back.
ClassMethod End(visitors As %List, saved As %List, today As %String, day As %String)
{
	Kill ^||Contrast.Request
	If $ListValid(visitors) {
		Set p = 0
		While $ListNext(visitors, p, id) { Kill:id'="" ^IRIS.Temp.ContrastAnalysisAhead($Namespace, "v-"_id_"-friday") }
	}
	Do ##class(Contrast.Test.Workspace).Unvisit(visitors)
	Do ##class(Contrast.Test.API).RestoreSettings(saved)
	Do ##class(Contrast.Test.Workspace).PutCount("issues", today, day)
}

}
