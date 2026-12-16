/// <p><b>In short.</b> Proves how soon a decision pressed on the page reads <code>decided</code>, against the product
/// itself, with the hand-off worker running as installed. <code>scripts/checks/run.sh</code> runs each test method on
/// the fixture its row of the id table names. It never holds the worker's production item, so every second counted is
/// the worker's and the product's own.</p>
/// Tests of how soon a decision pressed on the page reads <code>decided</code>, against the product itself, with the
/// hand-off worker running as installed (its production item is not held), so every second counted is the worker's
/// and the product's own.
/// <p>Needs an instance after its first start with test mode on (<code>CONTRAST_TEST_MODE=1</code>): the next day's
/// review comes through the settings hook, and a test point names another class as the product's step: one that does
/// not exist, or this class itself, whose <method>OnTask</method> counts its runs and moves nothing.</p>
/// <p>The two methods that time a press end to end need the first decisions of a default first start, whose issues
/// the product's own KPI raised: nothing of ours then stands in front of the choice in the worker's queue. The
/// product's status step moves every analysis whose task is open, so the damp spell's decision pressed after the
/// shortage's on one instance meets an analysis that the shortage's hand-off already moved, which is what a planner
/// who presses both meets. A decision
/// whose issue Contrast raised through the issue API (the next day's review, or any decision on that route) follows
/// its raise in the queue; the raise starts the product's step itself once the task is open, which the methods named
/// <code>TestRaise</code> prove. The
/// other methods hold such a decision behind its raise on purpose, through the test point that leaves the raise to
/// the product's minute: while the queue holds the worker back, the test runs the decision's hand-off itself at the
/// second it needs. In a run of the whole class on a fresh first start the methods
/// run in their names' order, so the shortage's first decision is pressed first, then the damp spell's, and each
/// method checks the state it needs and says so when it is not there.</p>
/// <p>Why 15 seconds: the product's own <code>completeissueworkflow</code> call takes about 5 seconds, the worker
/// passes every 2 seconds, and the product's process with our callback takes under a second: about 8 seconds in all.
/// A build that waits for the product's next full minute instead also writes no line of the product's step, which the
/// timed methods assert.</p>
Class Contrast.Test.DecisionWait Extends %UnitTest.TestCase
{

/// The part whose shortage F1 holds.
Parameter PART = "PART001";

/// Seconds from the press within which a timed decision must read decided.
Parameter WITHIN = 15;

/// The fewest seconds between the product's next full minute and a press whose hand-off the test runs itself
/// outside the window.
Parameter MARGIN = 20;

/// Seconds a method waits for a decision issue to await its decision.
Parameter AWAITWAIT = 180;

/// Seconds a method waits for a decision that the product's minute completes: past the decision's 60-second
/// deadline, so a decision that misses it is seen failed.
Parameter DECISIONWAIT = 75;

/// How many next-day decisions a method tries before it gives up finding one it can press in time.
Parameter TRIES = 4;

/// The status of the product's analysis while its process runs, until its minute task moves it to workflow.
Parameter RUNNING = "running custom bp";

/// The class whose window and step the tests meet.
Parameter HANDOFF = "Contrast.Handoff.DecisionComplete";

/// The correlation ids of the requests the tests send start with this.
Parameter CIDPREFIX = "c-wait-test-";

Method OnBeforeAllTests() As %Status
{
	If ##class(Contrast.Setup).Setting("CONTRAST_TEST_MODE") '= "1" Quit $$$ERROR($$$GeneralError, "these tests need CONTRAST_TEST_MODE=1")
	Set rs = ##class(%SQL.Statement).%ExecDirect(, "SELECT Enabled FROM Ens_Config.Item WHERE Name = 'Contrast.BS.HandoffWorker' AND Production = 'SC.Core.BP.SCDefaultProduction'")
	If 'rs.%Next() || 'rs.Enabled Quit $$$ERROR($$$GeneralError, "these tests need the hand-off worker running as installed")
	Quit $$$OK
}

Method OnAfterAllTests() As %Status
{
	Do ..StandIn("")
	Kill ^Contrast.TestFailAt("raise_step")
	Quit $$$OK
}

/// The first shortage decision of a default first start, recorded as the page records it as soon as it awaits its
/// decision while the product's analysis still runs, reads decided within 15 seconds. Pressed outside the window
/// around the full minute (one that awaits in the seconds just after a minute is pressed when they end), the worker's
/// run of its hand-off starts the product's status step itself. One that awaits in the seconds just before a minute
/// cannot be pressed outside the window before that minute moves its analysis, so it is pressed at once, and its
/// hand-off says it leaves the step to the product's minute.
Method TestAskDockInSeconds()
{
	Try {
		Set row = ##class(Contrast.Test.DecisionHandoffs).Current()
		Quit:'$$$AssertTrue($IsObject(row), "the base workspace holds a decision issue for "_..#PART)
		Quit:'..Awaits(row)
		Quit:'$$$AssertEquals(..Raises(row.id), 0, "no raise of ours stands in front of its choice: its issue came from the product's own KPI, the first decision of a default first start")
		Set uid = row.productIssueUid
		If ..Second() < ..After() Quit:'$$$AssertTrue(..OutsideWindow(uid, .second), "the product's analysis still runs when the window after the full minute ends")
		Set second = ..Second(), inside = (second >= (60 - ..Before()))
		Quit:'$$$AssertEquals(..AnalysisStatus(uid), ..#RUNNING, "the product's analysis still runs at the press, second "_$FNumber(second, "", 1))
		Set mark = ##class(Contrast.Test.DecisionHandoffs).LastLogId()
		Quit:'..Press(row, .t0)
		Set decided = ..Decided(row.id, ..#DECISIONWAIT, t0, .took)
		Do $$$LogMessage("shortage "_row.id_" pressed at second "_$FNumber(second, "", 1)_" of the minute"_$Select(inside: ", inside the window", 1: "")_", decided after "_$FNumber(took, "", 1)_" s")
		Do $$$AssertTrue(decided && (took <= ..#WITHIN), "the decision reads decided within "_..#WITHIN_" seconds of the press ("_$FNumber(took, "", 1)_" s)")
		Set lines = ..StepLines(mark, row.id)
		If 'inside {
			Do $$$AssertEquals(..Count(lines, "CheckIssueAnalysisStatus ok"), 1, "the hand-off started the product's status step once ("_..Joined(lines)_")")
		} Else {
			Do $$$AssertTrue((..Count(lines, "not started") >= 1) && (..Count(lines, "CheckIssueAnalysisStatus") = 0), "in the window the hand-off said it left the step to the product's minute ("_..Joined(lines)_")")
		}
		Do $$$AssertEquals(..HandoffState(row.id), "delivered", "its decision_complete is delivered")
	} Catch ex {
		Do $$$AssertFailure("TestAskDockInSeconds raised "_ex.DisplayString())
	}
}

/// The damp spell's decision of a default first start, Inspect pressed as the page presses it before the full minute
/// after its task opens, reads decided within 15 seconds: the product's analysis of its issue was moved by the status
/// step that a hand-off of ours started (its own, or an earlier decision's on this instance, since the step moves
/// every analysis whose task is open), or its own hand-off left it to the product's minute in the window.
Method TestHumidityInSeconds()
{
	Try {
		Set deadline = $ZHorolog + ..#AWAITWAIT, row = ""
		While '$IsObject(row) && ($ZHorolog < deadline) {
			Set row = ..NewestHumidity()
			Hang:'$IsObject(row) 1
		}
		Quit:'$$$AssertTrue($IsObject(row), "the base generation holds the damp spell's decision issue")
		Quit:'..Awaits(row)
		Quit:'$$$AssertEquals(..Raises(row.id), 0, "no raise of ours stands in front of its choice: its issue came from the product's own KPI, the fixture's decision of a default first start")
		Set opened = ..TaskOpened(row), status = ..AnalysisStatus(row.productIssueUid)
		Set pressedAt = $ZDateTime($ZTimeStamp, 3, 1, 3)
		Quit:'$$$AssertTrue(opened '= "", "the product holds its decision task")
		Quit:'$$$AssertEquals($Extract(pressedAt, 1, 16), $Extract(opened, 1, 16), "the press comes before the full minute after its task opened (opened "_opened_", pressed "_pressedAt_")")
		Set mark = ##class(Contrast.Test.DecisionHandoffs).LastLogId()
		Quit:'..Press(row, .t0)
		Set decided = ..Decided(row.id, ..#DECISIONWAIT, t0, .took)
		Do $$$LogMessage("humidity "_row.id_" task opened "_opened_", pressed "_pressedAt_" with its analysis "_status_", decided after "_$FNumber(took, "", 1)_" s")
		Do $$$AssertTrue(decided && (took <= ..#WITHIN), "the decision reads decided within "_..#WITHIN_" seconds of the press ("_$FNumber(took, "", 1)_" s)")
		Set ours = ..StepsSince(opened), lines = ..StepLines(mark, row.id)
		Do $$$AssertTrue((ours + ..Count(lines, "not started")) >= 1, "a status step started from a hand-off of ours moved its analysis ("_ours_" since the task opened), or its own hand-off left it to the product's minute in the window ("_..Joined(lines)_")")
		Do $$$AssertEquals(..HandoffState(row.id), "delivered", "its decision_complete is delivered")
	} Catch ex {
		Do $$$AssertFailure("TestHumidityInSeconds raised "_ex.DisplayString())
	}
}

/// The same press timed so the hand-off's run falls in the window around the full minute, on a next-day decision
/// that waits behind its raise, so the test runs the hand-off itself just after the press: the run answers not yet,
/// does not start the product's step and says so, and the product's analysis still runs; the product's own minute
/// then moves it, and the decision still reads decided within its deadline.
Method TestInWindowNotStarted()
{
	Try {
		Set from = 60 - ..Before() + 0.2
		Quit:'..BehindRaiseAt(from, from + 0.8, .row, .second)
		Set mark = ##class(Contrast.Test.DecisionHandoffs).LastLogId()
		Quit:'..Press(row, .t0)
		Set began = $ZTimeStamp
		Set answer = ##class(Contrast.Test.DecisionHandoffs).RunAgain(..Handoff(row.id), .ref, .message)
		Set status = ..AnalysisStatus(row.productIssueUid), ended = $ZTimeStamp
		Set at = $Piece(began, ",", 2) # 60, after = $Piece(ended, ",", 2) # 60
		Do $$$AssertTrue($ClassMethod(..#HANDOFF, "NearMinute", began) && $ClassMethod(..#HANDOFF, "NearMinute", ended), "the hand-off ran in the window, from second "_$FNumber(at, "", 1)_" to "_$FNumber(after, "", 1))
		Do $$$AssertEquals(answer, "not_yet", "it answers not yet ("_message_")")
		Set lines = ..StepLines(mark, row.id)
		Do $$$AssertEquals(..Count(lines, "not started"), 1, "it says it did not start the product's step in the window ("_..Joined(lines)_")")
		Do $$$AssertEquals(..Count(lines, "CheckIssueAnalysisStatus"), 0, "and did not start it")
		Do $$$AssertEquals(status, ..#RUNNING, "the product's analysis still runs after the run, at second "_$FNumber(after, "", 1))
		Set decided = ..Decided(row.id, ..#DECISIONWAIT, t0, .took)
		Do $$$LogMessage("shortage "_row.id_" pressed at second "_$FNumber(second, "", 1)_" of the minute, its hand-off run at second "_$FNumber(at, "", 1)_", decided after "_$FNumber(took, "", 1)_" s")
		Do $$$AssertTrue(decided, "the decision reads decided once the product's minute has moved the analysis ("_$FNumber(took, "", 1)_" s after the press)")
		Do $$$AssertEquals(..HandoffState(row.id), "delivered", "its decision_complete is delivered within the decision's deadline")
	} Catch ex {
		Do $$$AssertFailure("TestInWindowNotStarted raised "_ex.DisplayString())
	}
}

/// A build of the product without the status step, met through the test point that names a class that does not
/// exist, on a next-day decision that waits behind its raise, so the test runs the hand-off itself twice after the
/// press: each run behaves as before the change (it reads the issue, answers not yet and sends nothing), the log says
/// so once, and the product's analysis still runs; the decision still reads decided within its deadline.
Method TestMissingStepAsBefore()
{
	Set class = "Contrast.Test.NoProductStep"_$Job_$Piece($ZHorolog, ".", 1)
	Try {
		// Pressed from 25 to 40 seconds into a minute, both runs come well before the product's minute.
		Quit:'..BehindRaiseAt(25, 60 - ..#MARGIN, .row, .second)
		Set ^Contrast.TestFailAt("product_step") = class
		Set mark = ##class(Contrast.Test.DecisionHandoffs).LastLogId()
		Quit:'..Press(row, .t0)
		Set handoff = ..Handoff(row.id)
		Set first = ##class(Contrast.Test.DecisionHandoffs).RunAgain(handoff, .ref, .message)
		Set again = ##class(Contrast.Test.DecisionHandoffs).RunAgain(handoff, .ref, .message2)
		Set status = ..AnalysisStatus(row.productIssueUid)
		Do $$$AssertEquals(first_" "_again, "not_yet not_yet", "both runs answer not yet, as before the change ("_message_"; "_message2_")")
		Set lines = ..StepLines(mark, row.id)
		Do $$$AssertEquals(..Count(lines, "has no "_class_".OnTask"), 1, "the log says once that the product has no such step ("_..Joined(lines)_")")
		Do $$$AssertEquals($ListLength(lines), 1, "and holds no other line of the step")
		Set calls = ..CallLines(mark, row.id)
		Do $$$AssertEquals(..Count(calls, "/issues/"_row.productIssueUid_" 500"), 2, "each run read the issue once and met the running analysis's 500 ("_..Joined(calls)_")")
		Do $$$AssertEquals(..Count(calls, "completeissueworkflow"), 0, "and sent nothing")
		Do $$$AssertEquals(status, ..#RUNNING, "the product's analysis still runs")
		Set decided = ..Decided(row.id, ..#DECISIONWAIT, t0, .took)
		Do $$$LogMessage("shortage "_row.id_" pressed at second "_$FNumber(second, "", 1)_" of the minute, decided after "_$FNumber(took, "", 1)_" s")
		Do $$$AssertTrue(decided, "the decision reads decided once the product's minute has moved the analysis ("_$FNumber(took, "", 1)_" s after the press)")
		Do $$$AssertEquals(..HandoffState(row.id), "delivered", "its decision_complete is delivered within the decision's deadline")
	} Catch ex {
		Do $$$AssertFailure("TestMissingStepAsBefore raised "_ex.DisplayString())
	}
	Kill ^Contrast.TestFailAt("product_step")
}

/// Two runs of the hand-off over the same refused read start the step once. The test point names this class as the
/// step (<method>OnTask</method>, which counts its runs and moves nothing), so the analysis still runs and the second
/// read is refused as the first. The issue's mark is kept between the runs and removed once the hand-off ends.
Method TestStepOncePerIssue()
{
	Try {
		Quit:'..BehindRaiseAt(..After() + 1, 60 - ..#MARGIN, .row, .second)
		Do ..StandIn(0)
		Set mark = ##class(Contrast.Test.DecisionHandoffs).LastLogId()
		Quit:'..Press(row, .t0)
		Set handoff = ..Handoff(row.id), uid = row.productIssueUid
		Set first = ##class(Contrast.Test.DecisionHandoffs).RunAgain(handoff, .ref, .message)
		Set again = ##class(Contrast.Test.DecisionHandoffs).RunAgain(handoff, .ref, .message2)
		Do $$$AssertEquals(first_" "_again, "not_yet not_yet", "both runs answer not yet ("_message_"; "_message2_")")
		Do $$$AssertEquals(+$Get(^Contrast.Test.StepRuns), 1, "the step was started once for the issue")
		Set lines = ..StepLines(mark, row.id)
		Do $$$AssertEquals(..Count(lines, ..%ClassName(0)_" ok"), 1, "and logged once ("_..Joined(lines)_")")
		Set calls = ..CallLines(mark, row.id)
		Do $$$AssertEquals(..Count(calls, "/issues/"_uid_" 500"), 3, "the first run read the issue before and after the step, the second once ("_..Joined(calls)_")")
		Do $$$AssertEquals($ListGet($Get(^Contrast.StepStarted(uid)), 2), handoff, "the issue's mark names the hand-off while it lives")
		Kill ^Contrast.TestFailAt("product_step")
		Set decided = ..Decided(row.id, ..#DECISIONWAIT, t0, .took)
		Do $$$LogMessage("shortage "_row.id_" pressed at second "_$FNumber(second, "", 1)_" of the minute, decided after "_$FNumber(took, "", 1)_" s")
		Do $$$AssertTrue(decided, "the decision reads decided once the product's minute has moved the analysis")
		Do $$$AssertEquals(..HandoffState(row.id), "delivered", "its decision_complete is delivered")
		Do $$$AssertEquals($Data(^Contrast.StepStarted(uid)), 0, "and the issue's mark is gone with it")
	} Catch ex {
		Do $$$AssertFailure("TestStepOncePerIssue raised "_ex.DisplayString())
	}
	Do ..StandIn("")
}

/// The step is never started inside a transaction or while the process holds a lock of ours: inside a transaction
/// neither a run nor the step's own check starts it, and the check says why; a run holding a lock on a global of
/// ours answers not yet, starts nothing and says why; a run with neither starts it, and at its call the transaction
/// level is 0 and no lock of ours is held.
Method TestStepNotUnderLock()
{
	Set lock = "^Contrast.Lock(""t-wait-"_$Job_""")"
	Try {
		Quit:'..BehindRaiseAt(..After() + 1, 60 - ..#MARGIN, .row, .second)
		Do ..StandIn(0)
		Set mark = ##class(Contrast.Test.DecisionHandoffs).LastLogId()
		Quit:'..Press(row, .t0)
		Set handoff = ..Handoff(row.id), uid = row.productIssueUid
		// A product call never runs inside a transaction, so a run in one stops at its read; the step's own check is
		// met by asking for the step directly.
		Set object = ##class(Contrast.Data.Handoff).KeyIdxOpen("base", handoff, 0)
		TStart
		Set inside = ##class(Contrast.Test.DecisionHandoffs).RunAgain(handoff, .ref, .message)
		Set asked = ##class(Contrast.Handoff.DecisionComplete).CheckAnalyses(object, uid, object.correlationId)
		TCommit
		Do $$$AssertEquals(asked_" "_(+$Get(^Contrast.Test.StepRuns)), "0 0", "inside a transaction neither the run ("_inside_": "_message_") nor the step's own check starts it")
		Lock +@lock:5
		Set locked = ##class(Contrast.Test.DecisionHandoffs).RunAgain(handoff, .ref, .message)
		Lock -@lock
		Do $$$AssertEquals(locked_" "_(+$Get(^Contrast.Test.StepRuns)), "not_yet 0", "holding a lock of ours the run answers not yet and starts nothing ("_message_")")
		Set plain = ##class(Contrast.Test.DecisionHandoffs).RunAgain(handoff, .ref, .message)
		Do $$$AssertEquals(plain_" "_(+$Get(^Contrast.Test.StepRuns)), "not_yet 1", "with neither, the run starts the step ("_message_")")
		Do $$$AssertEquals($Get(^Contrast.Test.StepRuns(1)), $ListBuild(0, ""), "at its call the transaction level is 0 and no lock of ours is held")
		Set lines = ..StepLines(mark, row.id)
		Do $$$AssertEquals(..Count(lines, "not started: inside a transaction"), 1, "the log says why the first did not start it ("_..Joined(lines)_")")
		Do $$$AssertEquals(..Count(lines, "not started: holding a lock of ours"), 1, "and why the second did not")
		Do $$$AssertEquals(..Count(lines, ..%ClassName(0)_" ok"), 1, "and the third started it once")
		Kill ^Contrast.TestFailAt("product_step")
		Set decided = ..Decided(row.id, ..#DECISIONWAIT, t0, .took)
		Do $$$LogMessage("shortage "_row.id_" pressed at second "_$FNumber(second, "", 1)_" of the minute, decided after "_$FNumber(took, "", 1)_" s")
		Do $$$AssertTrue(decided, "the decision reads decided once the product's minute has moved the analysis")
		Do $$$AssertEquals(..HandoffState(row.id), "delivered", "its decision_complete is delivered")
	} Catch ex {
		Do $$$AssertFailure("TestStepNotUnderLock raised "_ex.DisplayString())
	}
	While $TLevel > 0 { TRollback 1 }
	Lock -@lock
	Do ..StandIn("")
}

/// A step that fails changes nothing else: the run that started it answers not yet as before, sends nothing and logs
/// the failure; the issue's mark stops a second start, so the next run reads and waits as before.
Method TestStepFailsAsBefore()
{
	Try {
		Quit:'..BehindRaiseAt(..After() + 1, 60 - ..#MARGIN, .row, .second)
		Do ..StandIn(1)
		Set mark = ##class(Contrast.Test.DecisionHandoffs).LastLogId()
		Quit:'..Press(row, .t0)
		Set handoff = ..Handoff(row.id), uid = row.productIssueUid
		Set first = ##class(Contrast.Test.DecisionHandoffs).RunAgain(handoff, .ref, .message)
		Set again = ##class(Contrast.Test.DecisionHandoffs).RunAgain(handoff, .ref, .message2)
		Do $$$AssertEquals(first_" "_again, "not_yet not_yet", "both runs answer not yet, as before the change ("_message_"; "_message2_")")
		Do $$$AssertEquals(+$Get(^Contrast.Test.StepRuns), 1, "the failed step was started once")
		Set lines = ..StepLines(mark, row.id)
		Do $$$AssertEquals(..Count(lines, "status step answered"), 1, "its failure is logged ("_..Joined(lines)_")")
		Do $$$AssertEquals(..Count(lines, ..%ClassName(0)_" failed"), 1, "once")
		Set calls = ..CallLines(mark, row.id)
		Do $$$AssertEquals(..Count(calls, "/issues/"_uid_" 500"), 2, "each run read the issue once ("_..Joined(calls)_")")
		Do $$$AssertEquals(..Count(calls, "completeissueworkflow"), 0, "and sent nothing")
		Do $$$AssertEquals(..AnalysisStatus(uid), ..#RUNNING, "the product's analysis still runs")
		Kill ^Contrast.TestFailAt("product_step")
		Set decided = ..Decided(row.id, ..#DECISIONWAIT, t0, .took)
		Do $$$LogMessage("shortage "_row.id_" pressed at second "_$FNumber(second, "", 1)_" of the minute, decided after "_$FNumber(took, "", 1)_" s")
		Do $$$AssertTrue(decided, "the decision reads decided once the product's minute has moved the analysis")
		Do $$$AssertEquals(..HandoffState(row.id), "delivered", "its decision_complete is delivered")
		Do $$$AssertEquals($Data(^Contrast.StepStarted(uid)), 0, "and the issue's mark is gone with it")
	} Catch ex {
		Do $$$AssertFailure("TestStepFailsAsBefore raised "_ex.DisplayString())
	}
	Do ..StandIn("")
}

/// A next day's review, whose issue Contrast raises through the issue API, pressed as soon as it awaits its decision,
/// reads decided within 15 seconds: once the analysis's task is open, the raise's own refused read starts the
/// product's status step (or, in the window around the full minute, the product's minute moves the analysis a few
/// seconds later), so the raise is delivered in seconds and the choice behind it in the queue with it. The step is
/// started at most once for the issue, by the raise or by the decision's hand-off, and the issue's mark is gone once
/// the decision is delivered.
Method TestRaiseInSeconds()
{
	Kill ^Contrast.TestFailAt("raise_step")
	Try {
		Set row = ##class(Contrast.Test.DecisionHandoffs).Current()
		Quit:'$$$AssertTrue($IsObject(row), "the base workspace holds a decision issue for "_..#PART)
		Quit:'..ClearShortage(.row)
		Quit:'$$$AssertEquals(row.route, "api", "the next day's review is raised through the issue API")
		Set mark = ##class(Contrast.Test.DecisionHandoffs).LastLogId()
		Quit:'..Awaits(row)
		Set second = ..Second(), uid = row.productIssueUid
		Quit:'..Press(row, .t0)
		Set decided = ..Decided(row.id, ..#DECISIONWAIT, t0, .took)
		Set raise = ..Raise(row.id)
		Do $$$LogMessage("review "_row.id_" awaited and pressed at second "_$FNumber(second, "", 1)_" of the minute, decided after "_$FNumber(took, "", 1)_" s; its raise first tried "_..Col(raise, "firstAttemptAt")_", delivered "_..Col(raise, "deliveredAt"))
		Do $$$AssertTrue(decided && (took <= ..#WITHIN), "the decision reads decided within "_..#WITHIN_" seconds of the press ("_$FNumber(took, "", 1)_" s)")
		Do $$$AssertEquals(..Col(raise, "state"), "delivered", "its raise is delivered")
		Set lines = ..IssueSteps(mark, row.id)
		Set started = ..Count(lines, "CheckIssueAnalysisStatus ok"), window = ..Count(lines, "not started: within")
		Do $$$AssertTrue((started = 1) || ((started = 0) && (window > 0)), "the product's step was started once for the issue, or left to the product's minute in the window ("_..Joined(lines)_")")
		Do $$$AssertEquals(..Count(lines, "CheckIssueAnalysisStatus"), started, "and never a second time")
		Do $$$AssertEquals(..HandoffState(row.id), "delivered", "its decision_complete is delivered")
		Do $$$AssertEquals($Data(^Contrast.StepStarted(uid)), 0, "and the issue's mark is gone with it")
	} Catch ex {
		Do $$$AssertFailure("TestRaiseInSeconds raised "_ex.DisplayString())
	}
}

/// The raise starts the step at most once for an issue: with this class standing in for the step (it moves nothing),
/// the raise's first refused read once the task is open starts it, every later read of the raise and every run of
/// the decision's hand-off leave it to the product's minute, and the issue's mark names the raise until the decision
/// is delivered, when it is gone.
Method TestRaiseStepOnce()
{
	Kill ^Contrast.TestFailAt("raise_step")
	Try {
		Set row = ##class(Contrast.Test.DecisionHandoffs).Current()
		Quit:'$$$AssertTrue($IsObject(row), "the base workspace holds a decision issue for "_..#PART)
		Do ..StandIn(0)
		Quit:'..ClearShortage(.row)
		Set mark = ##class(Contrast.Test.DecisionHandoffs).LastLogId()
		Quit:'..Awaits(row)
		Set uid = row.productIssueUid
		// The raise's step falls in the seconds after the task opened, unless the window holds it to the minute.
		Set deadline = $ZHorolog + 10, raise = ..Raise(row.id)
		While (..Count(..Naming(..Lines(mark, raise), uid), ..%ClassName(0)_" ok") = 0) && ($ZHorolog < deadline) && (..Raises(row.id) > 0) { Hang 0.25 }
		Set runs = ..Count(..Naming(..Lines(mark, raise), uid), ..%ClassName(0)_" ok")
		If runs = 0 {
			Set lines = ..IssueSteps(mark, row.id)
			Quit:'$$$AssertTrue(..Count(lines, "not started: within") > 0, "the raise started the stand-in step, or the window left it to the product's minute ("_..Joined(lines)_")")
			Do $$$LogMessage("the task opened in the window: the raise left the step to the product's minute")
		} Else {
			Do $$$AssertEquals($ListGet($Get(^Contrast.StepStarted(uid)), 2), raise, "the issue's mark names the raise")
		}
		Quit:'..Press(row, .t0)
		Set decided = ..Decided(row.id, ..#DECISIONWAIT, t0, .took)
		Do $$$LogMessage("review "_row.id_" decided "_$FNumber(took, "", 1)_" s after the press; the stand-in ran "_(+$Get(^Contrast.Test.StepRuns))_" time(s) for this day's raises")
		Do $$$AssertTrue(decided, "the decision reads decided once the product's minute has moved the analysis")
		Set lines = ..IssueSteps(mark, row.id)
		Do $$$AssertEquals(..Count(lines, ..%ClassName(0)), runs, "the step was started "_runs_" time(s) for the issue, by the raise, and not again by the raise or the decision's hand-off ("_..Joined(lines)_")")
		Do $$$AssertEquals(..Count(..Naming(..Lines(mark, ..Handoff(row.id)), uid), ..%ClassName(0)), 0, "the decision's hand-off started none")
		Do $$$AssertEquals(..HandoffState(row.id), "delivered", "its decision_complete is delivered")
		Do $$$AssertEquals($Data(^Contrast.StepStarted(uid)), 0, "and the issue's mark, the raise's, is gone with it")
	} Catch ex {
		Do $$$AssertFailure("TestRaiseStepOnce raised "_ex.DisplayString())
	}
	Do ..StandIn("")
}

/// A raise whose refused reads with the task open all fall in the window around the full minute starts no step: it
/// says so, the product's own minute moves the analysis, and the raise is delivered just after it.
Method TestRaiseInWindow()
{
	Try {
		Set from = 60 - ..Before() + 0.2
		Quit:'..BehindRaiseAt(from, from + 0.8, .row, .second)
		Set mark = ##class(Contrast.Test.DecisionHandoffs).LastLogId(), uid = row.productIssueUid
		Kill ^Contrast.TestFailAt("raise_step")
		Set deadline = $ZHorolog + 20
		While (..Raises(row.id) > 0) && ($ZHorolog < deadline) { Hang 0.25 }
		Set raise = ..Raise(row.id), ended = ..Second()
		Do $$$LogMessage("review "_row.id_" held to second "_$FNumber(second, "", 1)_"; its raise delivered "_..Col(raise, "deliveredAt")_", seen at second "_$FNumber(ended, "", 1))
		Do $$$AssertEquals(..Col(raise, "state"), "delivered", "the raise is delivered after the product's minute")
		Set lines = ..Naming(..Lines(mark, raise), uid)
		Do $$$AssertTrue(..Count(lines, "not started: within") >= 1, "it says it left the step to the product's minute ("_..Joined(lines)_")")
		Do $$$AssertEquals(..Count(lines, "CheckIssueAnalysisStatus"), 0, "and started none")
		Do $$$AssertEquals($Data(^Contrast.StepStarted(uid)), 0, "so the issue holds no mark")
		Quit:'..Press(row, .t0)
		Do $$$AssertTrue(..Decided(row.id, ..#DECISIONWAIT, t0, .took) && (took <= ..#WITHIN), "the decision then reads decided within "_..#WITHIN_" seconds of the press ("_$FNumber(took, "", 1)_" s)")
		Do $$$AssertEquals(..HandoffState(row.id), "delivered", "its decision_complete is delivered")
	} Catch ex {
		Do $$$AssertFailure("TestRaiseInWindow raised "_ex.DisplayString())
	}
	Kill ^Contrast.TestFailAt("raise_step")
}

/// A build of the product without the status step: the raise reads, answers not yet and waits for the product's
/// minute as before, the worker's log says once that the step is missing, and no step line is written; the raise is
/// delivered once the product's minute has moved the analysis.
Method TestRaiseMissingStep()
{
	Set class = "Contrast.Test.NoProductStep"_$Job_$Piece($ZHorolog, ".", 1)
	Try {
		Set ^Contrast.TestFailAt("product_step") = class, mark = ##class(Contrast.Test.DecisionHandoffs).LastLogId()
		Quit:'..BehindRaiseAt(25, 60 - ..#MARGIN, .row, .second, 0)
		Set raise = ..Raise(row.id), uid = row.productIssueUid
		// The raise's attempts come every 2 seconds: after 4 its refused read with the task open has met the build.
		Hang 4
		Set before = ..Lines(mark, raise)
		Do $$$AssertEquals(..AnalysisStatus(uid), ..#RUNNING, "the product's analysis still runs at second "_$FNumber(..Second(), "", 1)_", with the raise waiting in front of the choice")
		Do $$$AssertTrue(..Raises(row.id) > 0, "the raise is not delivered before the product's minute")
		Do $$$AssertTrue(..Count(before, "has no "_class_".OnTask") >= 1, "the log says that the product has no such step, once in each worker process that met it ("_..Joined(before)_")")
		Do $$$AssertEquals($ListLength(..Naming(before, uid)), 0, "and holds no line of a step started or held for the issue")
		Set deadline = $ZHorolog + 75
		While (..Raises(row.id) > 0) && ($ZHorolog < deadline) { Hang 0.5 }
		Do $$$AssertEquals(..Col(raise, "state"), "delivered", "the raise is delivered after the product's minute ("_..Col(raise, "deliveredAt")_")")
		Do $$$LogMessage("review "_row.id_" taken at second "_$FNumber(second, "", 1)_"; its raise delivered "_..Col(raise, "deliveredAt"))
		Kill ^Contrast.TestFailAt("product_step")
		Quit:'..Press(row, .t0)
		Do $$$AssertTrue(..Decided(row.id, ..#DECISIONWAIT, t0, .took), "the decision reads decided")
	} Catch ex {
		Do $$$AssertFailure("TestRaiseMissingStep raised "_ex.DisplayString())
	}
	Kill ^Contrast.TestFailAt("product_step")
}

/// Lets the hand-off make this class's object as it makes the product's step, with no argument.
Method %OnNew(initvalue As %String = "") As %Status
{
	Quit ##super(initvalue)
}

/// Stands in for the product's status step while the test point names this class: counts its runs in
/// <code>^Contrast.Test.StepRuns</code>, keeps for each the transaction level and any lock of ours held at the call,
/// moves nothing, and fails when the test asked it to.
Method OnTask() As %Status
{
	Set n = $Increment(^Contrast.Test.StepRuns)
	Do ##class(Contrast.Handoff.DecisionComplete).HoldsLock(.lock)
	Set ^Contrast.Test.StepRuns(n) = $ListBuild($TLevel, lock)
	If $Get(^Contrast.Test.StepRuns("fail")) Quit $$$ERROR($$$GeneralError, "the stand-in step fails, as the test asked")
	Quit $$$OK
}

/// Names this class as the product's step through the test point, with its run count cleared and <var>fail</var>
/// saying whether it fails; "" clears both.
ClassMethod StandIn(fail As %String)
{
	Kill ^Contrast.Test.StepRuns
	If fail = "" Kill ^Contrast.TestFailAt("product_step") Quit
	Set ^Contrast.Test.StepRuns("fail") = fail
	Set ^Contrast.TestFailAt("product_step") = ..%ClassName(1)
}

// ---- A decision to press, at the second it needs ----

/// Brings the part to a decision issue awaiting its decision behind its raise in the worker's queue, whose analysis
/// the product still runs, at a second of the minute from <var>from</var> to <var>to</var> (<var>second</var>): the
/// current one when it serves, otherwise the next day's review, at most <parameter>TRIES</parameter> of them. A next
/// day's review whose raise read its issue before the product's analysis began is delivered at once, and serves
/// not. Unless <var>hold</var> is 0, the test point that leaves every raise to the product's minute is set first.
/// Returns 0 after a failed assertion.
Method BehindRaiseAt(from As %Numeric, to As %Numeric, Output row As Contrast.Data.DecisionIssue, Output second As %Numeric, hold As %Boolean = 1) As %Boolean
{
	Set row = "", second = ""
	// A raise starts the product's step itself once the task is open; the test point leaves it to the minute instead.
	If hold Set ^Contrast.TestFailAt("raise_step") = 1
	For try = 1:1:..#TRIES {
		Set row = ##class(Contrast.Test.DecisionHandoffs).Current()
		Return:'$$$AssertTrue($IsObject(row), "the base workspace holds a decision issue for "_..#PART) 0
		If ",raising,analysing," [ (","_row.state_",") Return:'..Awaits(row) 0
		Do row.%Reload()
		If (row.state '= "awaiting_decision") || (..Raises(row.id) = 0) {
			Return:'..ClearShortage(.row) 0
			Return:'..Awaits(row) 0
		}
		// While the product's analysis runs, a raise still queued stays in front of the choice until the product's minute.
		If ..At(row.productIssueUid, from, to, .second) && (..Raises(row.id) > 0) Return 1
	}
	Quit $$$AssertTrue(0, "no decision of "_..#PART_" in "_..#TRIES_" waited behind its raise with its analysis running from second "_from_" to "_to)
}

/// Ends the part's decision issue <var>row</var> and takes the next day's review: an issue awaiting its decision is
/// decided as the page decides it, one deciding is waited for, and once it is decided and its flag sync delivered,
/// the planning date moves forward a day, early in a minute, so the new decision awaits well before the next one.
Method ClearShortage(ByRef row As Contrast.Data.DecisionIssue) As %Boolean
{
	Do row.%Reload()
	If row.state = "awaiting_decision" Quit:'..Press(row, .t0) 0
	If ",awaiting_decision,deciding," [ (","_row.state_",") Quit:'$$$AssertTrue(..Decided(row.id, ..#DECISIONWAIT, $ZHorolog, .took), "the decision issue "_row.id_" reads decided ("_..State(row.id)_")") 0
	Do row.%Reload()
	If row.state = "decided" {
		Quit:'..Settled(row) 0
	} ElseIf '((row.state = "failed") && (##class(Contrast.Test.DecisionHandoffs).EpisodeState(row.episodeId) = "action_outstanding")) {
		Quit $$$AssertTrue(0, "the decision issue "_row.id_" can make way for the next day's review ("_row.state_")")
	}
	Do ..WaitSecond(3, 20)
	Set before = row.id
	Set ws = ##class(Contrast.Data.Workspace).KeyIdxOpen("base", 0)
	Do ws.%Reload()
	Quit:'$$$AssertStatusOK(##class(Contrast.Workspace).TestSettings("base", {"planningDate": ($ZDate(ws.planningDate + 1, 3))}), "the planning date moves forward a day") 0
	Set row = ##class(Contrast.Test.DecisionHandoffs).Current()
	Quit $$$AssertTrue($IsObject(row) && (row.id '= before) && (",raising,analysing,awaiting_decision," [ (","_row.state_",")), "the next day's review raises a new decision issue ("_$Select($IsObject(row): row.id_" "_row.state, 1: "none")_")")
}

/// When the product created the decision task of decision issue <var>row</var>, by the product's clock (UTC), to the
/// millisecond: the task the row names, or else the first task whose subject is the row's workspace and id (a damp
/// spell's row names no task).
ClassMethod TaskOpened(row As Contrast.Data.DecisionIssue) As %String
{
	If row.workflowTaskId '= "" {
		Set rs = ##class(%SQL.Statement).%ExecDirect(, "SELECT TaskStatus_TimeCreated FROM EnsLib_Workflow.TaskResponse WHERE ID = ?", row.workflowTaskId)
		If rs.%Next() Quit rs.%GetData(1)
	}
	Set rs = ##class(%SQL.Statement).%ExecDirect(, "SELECT TOP 1 TaskStatus_TimeCreated FROM EnsLib_Workflow.TaskResponse WHERE %Subject = ? OR %Subject [ ? ORDER BY ID", row.workspaceId_"/"_row.id, " ["_row.workspaceId_"/"_row.id_"]")
	Quit $Select(rs.%Next(): rs.%GetData(1), 1: "")
}

/// How many times a hand-off of ours started the product's status step since <var>since</var> (UTC), by the log.
ClassMethod StepsSince(since As %String) As %Integer
{
	Set rs = ##class(%SQL.Statement).%ExecDirect(, "SELECT COUNT(*) FROM Ens_Util.Log WHERE TimeLogged >= ? AND Text LIKE '%""product_step""%' AND Text LIKE '%CheckIssueAnalysisStatus ok%'", since)
	Quit $Select(rs.%Next(): +rs.%GetData(1), 1: 0)
}

/// How many raise hand-offs of decision issue <var>id</var> are still queued or running, in front of its choice.
ClassMethod Raises(id As %String) As %Integer
{
	Set rs = ##class(%SQL.Statement).%ExecDirect(, "SELECT COUNT(*) FROM Contrast_Data.Handoff WHERE workspaceId = 'base' AND objectType = 'decision_issue' AND objectId = ? AND kind IN ('decision_issue_raise', 'humidity_issue_raise') AND state IN ('queued', 'running')", id)
	Quit $Select(rs.%Next(): +rs.%GetData(1), 1: 0)
}

/// The base generation's newest humidity decision issue, read fresh, or "".
ClassMethod NewestHumidity() As Contrast.Data.DecisionIssue
{
	Set rs = ##class(%SQL.Statement).%ExecDirect(, "SELECT TOP 1 id FROM Contrast_Data.DecisionIssue WHERE workspaceId = 'base' AND generation = ? AND subjectKind = 'humidity' ORDER BY raisedAt DESC, %ID DESC", ..Generation())
	If 'rs.%Next() Quit ""
	Set row = ##class(Contrast.Data.DecisionIssue).KeyIdxOpen("base", rs.%GetData(1), 0)
	If $IsObject(row) Do row.%Reload()
	Quit row
}

/// Waits until the decision issue <var>row</var> awaits its decision, through the worker's own passes and the
/// product's analysis, at most <parameter>AWAITWAIT</parameter> seconds.
Method Awaits(row As Contrast.Data.DecisionIssue) As %Boolean
{
	Set deadline = $ZHorolog + ..#AWAITWAIT, state = ..State(row.id)
	While (state '= "awaiting_decision") && ($ZHorolog < deadline) && (",raising,analysing," [ (","_state_",")) {
		Hang 0.25
		Set state = ..State(row.id)
	}
	Do row.%Reload()
	Quit $$$AssertEquals(row.state, "awaiting_decision", "the decision issue "_row.id_" awaits its decision")
}

/// Waits, while the product's analysis of issue <var>uid</var> still runs, until the clock is outside the window
/// around the full minute in which the hand-off does not start the product's step; returns 1 then with that second,
/// or 0 as soon as the analysis no longer runs.
ClassMethod OutsideWindow(uid As %String, Output second As %Numeric) As %Boolean
{
	Set second = ""
	For {
		If (uid = "") || (..AnalysisStatus(uid) '= ..#RUNNING) Return 0
		Set second = ..Second()
		If (second >= ..After()) && (second < (60 - ..Before())) Return 1
		Hang 0.25
	}
}

/// Waits, while the product's analysis of issue <var>uid</var> still runs, until the clock reads a second of the
/// minute from <var>from</var> to <var>to</var>, and returns 1 then with that second; returns 0 as soon as the
/// analysis no longer runs or the minute is past <var>to</var>.
ClassMethod At(uid As %String, from As %Numeric, to As %Numeric, Output second As %Numeric) As %Boolean
{
	Set second = ""
	For {
		If (uid = "") || (..AnalysisStatus(uid) '= ..#RUNNING) Return 0
		Set second = ..Second()
		If (second >= from) && (second <= to) Return 1
		If second > to Return 0
		Hang $Select((from - second) > 1: 1, 1: from - second)
	}
}

/// Waits until the clock reads a second of the minute from <var>from</var> to <var>to</var>.
ClassMethod WaitSecond(from As %Numeric, to As %Numeric)
{
	For {
		Set second = ..Second()
		If (second >= from) && (second <= to) Quit
		Hang $Select(second < from: from - second, 1: 60 - second + from)
	}
}

/// The second of the minute now by the instance's clock, with its fraction.
ClassMethod Second() As %Numeric
{
	Quit $Piece($ZTimeStamp, ",", 2) # 60
}

/// The seconds before the full minute in which the hand-off does not start the product's step.
ClassMethod Before() As %Integer
{
	Set n = $Parameter(..#HANDOFF, "WINDOWBEFORE")
	Quit $Select(n = "": 3, 1: +n)
}

/// The seconds after the full minute in which the hand-off does not start the product's step.
ClassMethod After() As %Integer
{
	Set n = $Parameter(..#HANDOFF, "WINDOWAFTER")
	Quit $Select(n = "": 5, 1: +n)
}

/// The status of the latest analysis the product holds for issue <var>uid</var>, read from its own tables, or "".
ClassMethod AnalysisStatus(uid As %String) As %String
{
	Set rs = ##class(%SQL.Statement).%ExecDirect(, "SELECT TOP 1 a.status FROM SC_Core_Data_Internal.IssueAnalysis a, SC_Data.Issue i WHERE a.issueId = i.ID AND i.uid = ? ORDER BY a.ID DESC", uid)
	If rs.%SQLCODE < 0 Throw ##class(%Exception.SQL).CreateFromSQLCODE(rs.%SQLCODE, rs.%Message)
	Quit $Select(rs.%Next(): rs.%GetData(1), 1: "")
}

// ---- The press and what follows ----

/// Records the choice on decision issue <var>row</var> as the page does, through the gateway with the page's headers:
/// the rules' pick of a shortage, Inspect on a damp spell. <var>t0</var> is the moment just before the request.
Method Press(row As Contrast.Data.DecisionIssue, Output t0 As %Numeric) As %Boolean
{
	If row.subjectKind = "humidity" {
		Set path = "/weather/decisions/"_row.id_"/decide", payload = {"optionId": "inspect"}
	} Else {
		Set path = "/shortages/"_row.episodeId_"/decide", payload = {"decisionIssueId": (row.id), "optionId": (row.rulesPick)}
		Do payload.%Set("evidenceRevision", row.evidenceRevision, "number")
	}
	Set t0 = $ZHorolog
	Set code = ..Post(path, payload, ..NewCid(), .body)
	Quit $$$AssertEquals(code, 202, "the decision on "_row.id_" is accepted ("_$Select($IsObject(body): body.%ToJSON(), 1: "")_")")
}

/// Waits until decision issue <var>id</var> reads decided, at most <var>seconds</var> seconds, reading it every
/// quarter of a second; <var>took</var> is the seconds from <var>t0</var> to the read that saw it.
ClassMethod Decided(id As %String, seconds As %Integer, t0 As %Numeric, Output took As %Numeric) As %Boolean
{
	Set deadline = $ZHorolog + seconds, took = "", state = ..State(id)
	While (state '= "decided") && ($ZHorolog < deadline) && ('(",failed,cancelled,superseded," [ (","_state_","))) {
		Hang 0.25
		Set state = ..State(id)
	}
	Set took = $ZHorolog - t0
	Quit (state = "decided")
}

/// Waits until the flag sync written after the decision on <var>row</var> is delivered.
Method Settled(row As Contrast.Data.DecisionIssue) As %Boolean
{
	Set deadline = $ZHorolog + ..#DECISIONWAIT, sync = ""
	While $ZHorolog < deadline {
		Set sync = ##class(Contrast.Test.DecisionHandoffs).SyncAfter(row)
		Quit:(sync'="")&&(",delivered,failed,cancelled,"[(","_##class(Contrast.Test.DecisionHandoffs).Col(sync, "state")_","))
		Hang 0.5
	}
	Quit $$$AssertEquals(##class(Contrast.Test.DecisionHandoffs).Col(sync, "state"), "delivered", "the flag sync after "_row.id_" is delivered")
}

/// The state of the decision_complete of decision issue <var>id</var>, once it is no longer queued or running, at
/// most 15 seconds after the call.
ClassMethod HandoffState(id As %String) As %String
{
	Set deadline = $ZHorolog + 15, handoff = ..Handoff(id), state = ""
	For {
		Set state = $Select(handoff = "": "", 1: ##class(Contrast.Test.API).Column("state", "base", handoff))
		Quit:(",queued,running," '[ (","_state_","))||($ZHorolog >= deadline)
		Hang 0.25
	}
	Quit state
}

/// The id of the newest decision_complete of decision issue <var>id</var>, or "".
ClassMethod Handoff(id As %String) As %String
{
	Set rs = ##class(%SQL.Statement).%ExecDirect(, "SELECT TOP 1 id FROM Contrast_Data.Handoff WHERE workspaceId = 'base' AND kind = 'decision_complete' AND objectId = ? ORDER BY createdAt DESC, %ID DESC", id)
	Quit $Select(rs.%Next(): rs.%GetData(1), 1: "")
}

/// The details of the log lines of the product's step written after <var>mark</var> for the decision_complete of
/// decision issue <var>id</var>.
ClassMethod StepLines(mark As %Integer, id As %String) As %List
{
	Set handoff = ..Handoff(id)
	If handoff = "" Quit ""
	Quit ##class(Contrast.Test.DecisionHandoffs).Lines(mark, ##class(Contrast.Test.API).Column("correlationId", "base", handoff), "product_step")
}

/// The details of the product calls written after <var>mark</var> for the decision_complete of decision issue
/// <var>id</var>.
ClassMethod CallLines(mark As %Integer, id As %String) As %List
{
	Set handoff = ..Handoff(id)
	If handoff = "" Quit ""
	Quit ##class(Contrast.Test.DecisionHandoffs).Lines(mark, ##class(Contrast.Test.API).Column("correlationId", "base", handoff), "product_call")
}

/// The id of the newest raise of decision issue <var>id</var>, or "".
ClassMethod Raise(id As %String) As %String
{
	Set rs = ##class(%SQL.Statement).%ExecDirect(, "SELECT TOP 1 id FROM Contrast_Data.Handoff WHERE workspaceId = 'base' AND objectType = 'decision_issue' AND objectId = ? AND kind IN ('decision_issue_raise', 'humidity_issue_raise') ORDER BY createdAt DESC, %ID DESC", id)
	Quit $Select(rs.%Next(): rs.%GetData(1), 1: "")
}

/// A column of the base workspace's hand-off <var>handoff</var>.
ClassMethod Col(handoff As %String, column As %String) As %String
{
	If handoff = "" Quit ""
	Quit ##class(Contrast.Test.API).Column(column, "base", handoff)
}

/// The details of the log lines of the product's step written after <var>mark</var> for hand-off <var>handoff</var>.
ClassMethod Lines(mark As %Integer, handoff As %String) As %List
{
	If handoff = "" Quit ""
	Quit ##class(Contrast.Test.DecisionHandoffs).Lines(mark, ..Col(handoff, "correlationId"), "product_step")
}

/// The details of the log lines of the product's step written after <var>mark</var> for decision issue <var>id</var>:
/// its raise's and its decision_complete's that name its product issue (the raises of one day's review share a
/// correlation id), each once when both hand-offs carry one correlation id.
ClassMethod IssueSteps(mark As %Integer, id As %String) As %List
{
	Set raise = ..Raise(id), complete = ..Handoff(id), lines = ..Lines(mark, raise)
	If (complete '= "") && (..Col(complete, "correlationId") '= ..Col(raise, "correlationId")) Set lines = lines_..Lines(mark, complete)
	Quit ..Naming(lines, ..IssueOf(id))
}

/// Those of <var>lines</var> that name issue <var>uid</var>.
ClassMethod Naming(lines As %List, uid As %String) As %List
{
	Set out = ""
	For i = 1:1:$ListLength(lines) {
		Set line = $List(lines, i)
		If (line [ "issue ") && ($Translate($Piece(line, "issue ", *), ")") = uid) Set out = out_$ListBuild(line)
	}
	Quit out
}

/// The product issue's uid of the base workspace's decision issue <var>id</var>.
ClassMethod IssueOf(id As %String) As %String
{
	Set rs = ##class(%SQL.Statement).%ExecDirect(, "SELECT productIssueUid FROM Contrast_Data.DecisionIssue WHERE workspaceId = 'base' AND id = ?", id)
	Quit $Select(rs.%Next(): rs.%GetData(1), 1: "")
}

/// How many of <var>lines</var> contain <var>text</var>.
ClassMethod Count(lines As %List, text As %String) As %Integer
{
	Set n = 0
	For i = 1:1:$ListLength(lines) { Set:$List(lines, i)[text n = n + 1 }
	Quit n
}

/// <var>lines</var> joined by "; ", for a message.
ClassMethod Joined(lines As %List) As %String
{
	Quit $ListToString(lines, "; ")
}

/// The state of the base workspace's decision issue <var>id</var>, read by SQL.
ClassMethod State(id As %String) As %String
{
	Set rs = ##class(%SQL.Statement).%ExecDirect(, "SELECT state FROM Contrast_Data.DecisionIssue WHERE workspaceId = 'base' AND id = ?", id)
	Quit $Select(rs.%Next(): rs.%GetData(1), 1: "")
}

/// The base workspace's generation.
ClassMethod Generation() As %Integer
{
	Set rs = ##class(%SQL.Statement).%ExecDirect(, "SELECT generation FROM Contrast_Data.Workspace WHERE id = 'base'")
	Quit $Select(rs.%Next(): rs.%GetData(1), 1: "")
}

/// Sends <var>payload</var> to route <var>path</var> through the gateway with the headers the page sends on a change:
/// the change marker, a new key and the workspace's generation. Returns the HTTP status (0 when no answer came) and
/// the parsed body.
ClassMethod Post(path As %String, payload As %DynamicObject, cid As %String, Output body As %DynamicObject) As %Integer
{
	Set body = ""
	Set base = ##class(Contrast.Test.Health).Base()
	Set request = ##class(%Net.HttpRequest).%New()
	Set hostport = $Piece(base, "/", 3)
	Set request.Server = $Piece(hostport, ":", 1)
	If $Piece(hostport, ":", 2) '= "" Set request.Port = $Piece(hostport, ":", 2)
	Set request.Timeout = 30, request.ContentType = "application/json"
	Do request.SetHeader("X-Correlation-Id", cid)
	Do request.SetHeader("X-Contrast-Request", "1")
	Do request.SetHeader("Idempotency-Key", ##class(Contrast.Test.DecisionHandoffs).Key())
	Do request.SetHeader("X-Contrast-Generation", ..Generation())
	Do request.EntityBody.Write(payload.%ToJSON())
	Set sc = request.Post("/"_$Piece(base, "/", 4, *)_path)
	If $$$ISERR(sc) Quit 0
	Set response = request.HttpResponse, text = ""
	If $IsObject(response.Data) {
		While 'response.Data.AtEnd { Set text = text_response.Data.Read(32000) }
	} Else {
		Set text = response.Data
	}
	Set body = ##class(Contrast.Test.API).Parse($ZConvert(text, "I", "UTF8"))
	Quit response.StatusCode
}

ClassMethod NewCid() As %String
{
	Quit ..#CIDPREFIX_$Job_"-"_$Increment(^||Contrast.Test.DecisionWait)
}

}
