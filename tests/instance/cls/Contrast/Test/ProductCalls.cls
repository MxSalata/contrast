/// <p><b>In short.</b> Proves the product calls the shortage loop makes: the issue calls against the product's own REST
/// API and the workflow task calls on real tasks in the product's production. <code>scripts/checks/run.sh</code> runs
/// each test method on the fixture its row of the id table names. It never leaves its own small items or their classes
/// in the production, and it never deletes an issue but those of the KPI search's tests.</p>
/// Tests of the product calls the shortage loop makes: the issue calls of <class>Contrast.Product.Issues</class> against
/// the product's own REST API, and the workflow task calls of <class>Contrast.Product.Workflow</class> on real tasks in
/// the product's production.
/// <p>The tests need tasks that a process sends and, for some, waits on. So they compile small items of their own: a
/// service that sends, a process that sends one workflow task per request (asking for its answer, or not, as the
/// request says, and with a second task sent with no answer wanted when the request asks) and notes the answer it gets,
/// and the analysis process <class>Contrast.BP.ShortageAnalysis</class> under another name whose callbacks are the class
/// methods of this class, answering each step as the test scripts it. They add the three to the production, and remove
/// them and their classes afterwards. The product keeps every issue the tests create (no issue is ever deleted, except the
/// issues the KPI search's tests make, so none of them keeps an issue KPI from raising an issue later), each with a uid that starts
/// <code>CONTRAST-TEST-</code>, so these tests run on an instance of their own that serves no other evidence.</p>
/// <p><method>TestIssueReachesWorkflow</method> reads the base workspace's first decision issue as the installation's
/// own start raised it, with the real analysis process and Contrast's own callbacks, and changes nothing of it.</p>
Class Contrast.Test.ProductCalls Extends %UnitTest.TestCase
{

/// The service the tests send from.
Parameter SENDER = "Contrast.Test.ProductCallsSender";

/// The process that sends each test task.
Parameter PROCESS = "Contrast.Test.ProductCallsProcess";

/// The analysis process whose callbacks are this class's.
Parameter ANALYSIS = "Contrast.Test.ProductCallsAnalysis";

Parameter CID = "c-product-calls-test-000000000001";

/// Seconds a test waits for a task to appear or for a process to note an answer.
Parameter WAIT = 15;

Method OnBeforeAllTests() As %Status
{
	Kill ^IRIS.Temp.ContrastProductCallsTest
	Set sc = ..CompileItems()
	Set:$$$ISOK(sc) sc = ..AddItems()
	Quit sc
}

Method OnAfterAllTests() As %Status
{
	Do ..RemoveItems()
	For class = ..#SENDER, ..#PROCESS, ..#ANALYSIS {
		If ##class(%Dictionary.ClassDefinition).%ExistsId(class) Do $System.OBJ.Delete(class, "-d")
	}
	Kill ^IRIS.Temp.ContrastProductCallsTest
	Quit $$$OK
}

/// A task is found by its exact subject only while it is open: a subject with more before or after it, one that
/// differs only in case, and the bare key of a packing task's subject find nothing of it. The tasks whose subjects
/// hold the subject with more around it are made first, so they are the older ones.
Method TestFindOpenTask()
{
	Set ws = "t-pc-find-" _ $Job, subject = "Contrast packing " _ ws _ "/pt-1"
	Try {
		Set mark = ..LastLogId()
		Set ten = ..SendTask("Contrast packing " _ ws _ "/pt-10", "ContrastPacking", "Started,Withdrawn", 0)
		Set after = ..SendTask(subject _ " again", "ContrastPacking", "Started,Withdrawn", 0)
		Set before = ..SendTask("x" _ subject, "ContrastPacking", "Started,Withdrawn", 0)
		Set upper = ..SendTask($ZConvert(subject, "U"), "ContrastPacking", "Started,Withdrawn", 0)
		Set one = ..SendTask(subject, "ContrastPacking", "Started,Withdrawn", 0)
		Quit:'$$$AssertTrue((one '= "") && (ten '= "") && (after '= "") && (before '= "") && (upper '= ""), "the five test tasks were made (" _ one _ ", " _ ten _ ", " _ after _ ", " _ before _ ", " _ upper _ ")")
		Do $$$AssertEquals(##class(Contrast.Product.Workflow).FindOpenTask(subject), one, "the exact subject finds its own task, not the older ones whose subjects hold it")
		Do $$$AssertEquals(##class(Contrast.Product.Workflow).FindOpenTask($ZConvert(subject, "U")), upper, "a subject that differs only in case finds its own task")
		Do $$$AssertEquals(##class(Contrast.Product.Workflow).FindOpenTask(subject _ " again"), after, "a subject with more after it finds its own task")
		Do $$$AssertEquals(##class(Contrast.Product.Workflow).FindOpenTask("x" _ subject), before, "a subject with more before it finds its own task")
		Do $$$AssertEquals(##class(Contrast.Product.Workflow).FindOpenTask(ws _ "/pt-1"), "", "the bare key of a packing task's subject finds nothing")
		Do $$$AssertEquals(##class(Contrast.Product.Workflow).FindOpenTask("Contrast packing " _ ws _ "/pt-2"), "", "a subject with no task finds none")
		Do $$$AssertEquals(##class(Contrast.Product.Workflow).FindOpenTask(""), "", "an empty subject finds none")
		Set two = ..SendTask(subject, "ContrastPacking", "Started,Withdrawn", 0, , one)
		If $$$AssertTrue(two > one, "a second open task with the same subject was made (" _ two _ ")") {
			Do $$$AssertEquals(##class(Contrast.Product.Workflow).FindOpenTask(subject), two, "of two open tasks with the exact subject, the newer is found")
			Do $$$AssertStatusOK(##class(Contrast.Product.Workflow).Cancel(two), "the newer task is withdrawn")
		}
		Do $$$AssertEquals(##class(Contrast.Product.Workflow).FindOpenTask(subject), one, "then the older open one is found")
		Do $$$AssertStatusOK(##class(Contrast.Product.Workflow).Cancel(one), "the task is withdrawn")
		Do $$$AssertEquals(##class(Contrast.Product.Workflow).FindOpenTask(subject), "", "a withdrawn task is no longer found")
		Do $$$AssertEquals(##class(Contrast.Product.Workflow).FindOpenTask("Contrast packing " _ ws _ "/pt-10"), ten, "the other tasks are still found")
		Do $$$AssertEquals(..LogLines(mark, "workflow_call", "FindOpenTask " _ ten _ " ok tlevel=0"), 1, "the call that found the task wrote one line with the task and the transaction level")
		Set inner = ..LastLogId()
		TStart
		Set found = ##class(Contrast.Product.Workflow).FindOpenTask("Contrast packing " _ ws _ "/pt-10")
		TCommit
		Do $$$AssertEquals(found, ten, "the task is found inside a transaction too")
		Do $$$AssertEquals(..LogLines(inner, "workflow_call", "FindOpenTask " _ ten _ " ok tlevel=1"), 1, "and its line names transaction level 1")
		For task = ten, after, before, upper {
			Do ##class(Contrast.Product.Workflow).Cancel(task)
		}
	} Catch ex {
		Do $$$AssertFailure("TestFindOpenTask raised " _ ex.DisplayString())
	}
}

/// Two decision issues whose keys share a beginning, and both kinds of task on them: each task is found only by its
/// own exact subject. The decision task of <code>di-1</code> is never found by the subject of <code>di-10</code> or
/// by the packing task's subject that holds the same key, and the other way round.
Method TestFindByExactSubject()
{
	Set ws = "t-pc-exact-" _ $Job, d1 = ws _ "/di-1", d10 = ws _ "/di-10", pack = "Contrast packing " _ ws _ "/di-1"
	Try {
		Set ten = ..SendTask(d10, "ContrastDecisions", "A,B,C", 0)
		Set packing = ..SendTask(pack, "ContrastPacking", "Started,Withdrawn", 0)
		Set one = ..SendTask(d1, "ContrastDecisions", "A,B", 0)
		Quit:'$$$AssertTrue((one '= "") && (ten '= "") && (packing '= ""), "the three test tasks were made (" _ one _ ", " _ ten _ ", " _ packing _ ")")
		Do $$$AssertEquals(##class(Contrast.Product.Workflow).FindOpenTask(d1), one, "di-1's subject finds di-1's decision task")
		Do $$$AssertEquals(##class(Contrast.Product.Workflow).FindOpenTask(d10), ten, "di-10's subject finds di-10's decision task")
		Do $$$AssertEquals(##class(Contrast.Product.Workflow).FindOpenTask(pack), packing, "the packing subject finds the packing task")
		Do $$$AssertStatusOK(##class(Contrast.Product.Workflow).Cancel(one), "di-1's decision task is withdrawn")
		Do $$$AssertEquals(##class(Contrast.Product.Workflow).FindOpenTask(d1), "", "di-1's subject then finds nothing: not di-10's task, not the packing task")
		Do $$$AssertEquals(##class(Contrast.Product.Workflow).FindOpenTask(ws _ "/di"), "", "a shorter key finds nothing")
		Do ##class(Contrast.Product.Workflow).Cancel(ten)
		Do ##class(Contrast.Product.Workflow).Cancel(packing)
	} Catch ex {
		Do $$$AssertFailure("TestFindByExactSubject raised " _ ex.DisplayString())
	}
}

/// A subject is a sentence for a person, then the task's key in square brackets; the key is read back from the brackets
/// that end the subject, and a subject with none is its own key. A sentence too long for the product's subject is cut,
/// never the key.
Method TestSubjectAndKey()
{
	Set key = "base/di-1-PART001-1-r1", subject = ##class(Contrast.Product.Workflow).Subject("Candy canes short: decide what to do", key)
	Do $$$AssertEquals(subject, "Candy canes short: decide what to do [base/di-1-PART001-1-r1]", "the sentence, then the key in square brackets")
	Do $$$AssertEquals(##class(Contrast.Product.Workflow).KeyOf(subject), key, "the key is read back from the brackets")
	Do $$$AssertEquals(##class(Contrast.Product.Workflow).KeyOf(key), key, "a subject with no brackets is its own key")
	Do $$$AssertEquals(##class(Contrast.Product.Workflow).Subject("", key), key, "with no sentence the subject is the key")
	Do $$$AssertEquals(##class(Contrast.Product.Workflow).KeyOf(##class(Contrast.Product.Workflow).Subject("Pack [gift] sets [soon]", "Contrast packing base/pk-1-1")), "Contrast packing base/pk-1-1", "brackets inside the sentence are not the key")
	Do $$$AssertEquals(##class(Contrast.Product.Workflow).KeyOf("Decide on [base/di-1] today"), "Decide on [base/di-1] today", "brackets that do not end the subject hold no key")
	Do $$$AssertEquals(##class(Contrast.Product.Workflow).KeyOf(""), "", "an empty subject has an empty key")
	Set long = ##class(Contrast.Product.Workflow).Subject($Translate($Justify("", 400), " ", "x"), key)
	Do $$$AssertEquals($Length(long), 255, "a long sentence is cut to the product's 255 characters")
	Do $$$AssertEquals(##class(Contrast.Product.Workflow).KeyOf(long), key, "and the key is whole")
	Do $$$AssertEquals(##class(Contrast.Handoff.DecisionComplete).Note("ask_dock") _ "|" _ ##class(Contrast.Handoff.DecisionComplete).Note("dismiss") _ "|" _ ##class(Contrast.Handoff.DecisionComplete).Note("other"), "Contrast: Ask the dock|Contrast: Dismiss|Contrast: other", "a choice's note for the product says the option in words, or its id when it has none")
}

/// A task whose subject is a sentence with its key in brackets is found by that key, each kind by its own, and its
/// state gives the key as its subject. A task whose subject is the bare key is still found. A longer key, a key in
/// brackets that do not end the subject, and the sentence itself find nothing.
Method TestFindByKeyInSubject()
{
	Set ws = "t-pc-words-" _ $Job, key = ws _ "/di-1", ten = ws _ "/di-10", bare = ws _ "/di-2"
	Set (decision, inspection, other, plain, stray) = ""
	Try {
		Set subject = ##class(Contrast.Product.Workflow).Subject("Damp spell at the warehouse: inspect or dismiss", key)
		Set decision = ..SendTask(subject, "ContrastInspection", "A,B", 0)
		Quit:'$$$AssertTrue(decision '= "", "a decision task with a sentence and its key was made")
		Do $$$AssertEquals(##class(Contrast.Product.Workflow).FindOpenTask(key, "decision"), decision, "the key finds the decision task")
		Do $$$AssertEquals(##class(Contrast.Product.Workflow).FindOpenTask(key), decision, "asked plainly too")
		Do $$$AssertEquals(##class(Contrast.Product.Workflow).FindOpenTask(subject), "", "the whole subject is no key")
		Do $$$AssertEquals(##class(Contrast.Product.Workflow).FindOpenTask("Damp spell at the warehouse: inspect or dismiss"), "", "nor is the sentence")
		Set state = ##class(Contrast.Product.Workflow).TaskState(decision, .role, .read)
		Do $$$AssertEquals(role _ " " _ read, "ContrastInspection " _ key, "the task's state gives its role and its key")
		Set inspection = ..SendTask(##class(Contrast.Product.Workflow).Subject("Inspect the stock at the warehouse after the damp spell", key), "ContrastInspection", "Done,Withdrawn", 0)
		Quit:'$$$AssertTrue(inspection '= "", "an inspection task with another sentence and the same key was made")
		Do $$$AssertEquals(##class(Contrast.Product.Workflow).FindOpenTask(key, "inspection") _ " " _ ##class(Contrast.Product.Workflow).FindOpenTask(key, "decision"), inspection _ " " _ decision, "one key, two sentences: each kind finds its own task")
		Set other = ..SendTask(##class(Contrast.Product.Workflow).Subject("Candy canes short: decide what to do", ten), "ContrastDecisions", "A,B,C", 0)
		Quit:'$$$AssertTrue(other '= "", "a task with a longer key was made")
		Do $$$AssertEquals(##class(Contrast.Product.Workflow).FindOpenTask(ten, "decision") _ " " _ ##class(Contrast.Product.Workflow).FindOpenTask(key, "decision"), other _ " " _ decision, "di-10's key finds di-10's task, and di-1's key still finds only its own")
		Set stray = ..SendTask("About [" _ bare _ "] and more", "ContrastDecisions", "A,B", 0)
		Quit:'$$$AssertTrue(stray '= "", "a task that names a key in brackets inside its subject was made")
		Do $$$AssertEquals(##class(Contrast.Product.Workflow).FindOpenTask(bare), "", "brackets that do not end the subject name no key")
		Set plain = ..SendTask(bare, "ContrastDecisions", "A,B", 0)
		Quit:'$$$AssertTrue(plain '= "", "a task whose subject is the bare key was made")
		Do $$$AssertEquals(##class(Contrast.Product.Workflow).FindOpenTask(bare, "decision"), plain, "a subject that is the bare key is still found")
	} Catch ex {
		Do $$$AssertFailure("TestFindByKeyInSubject raised " _ ex.DisplayString())
	}
	For task = decision, inspection, other, plain, stray {
		Do:task'="" ##class(Contrast.Product.Workflow).Cancel(task)
	}
}

/// A damp spell's decision task and its inspection task open on one subject, both in role ContrastInspection, beside a
/// shortage's decision task on another subject: each kind finds its own. Asked plainly or for the decision, the call
/// returns the decision task although the inspection task is newer; asked for the inspection, the inspection task. A
/// task offering Done and Withdrawn in another role is no inspection task, a task in the packing role is no decision
/// task, and a kind the call does not know is refused.
Method TestFindInspectionTask()
{
	Set ws = "t-pc-inspect-" _ $Job, subject = ws _ "/di-1", other = ws _ "/di-2", third = ws _ "/di-3"
	Set (decision, inspection, shortage, stray, packing) = ""
	Try {
		Set decision = ..SendTask(subject, "ContrastInspection", "A,B", 0)
		Quit:'$$$AssertTrue(decision '= "", "the damp spell's decision task was made")
		Do $$$AssertEquals(##class(Contrast.Product.Workflow).FindOpenTask(subject, "inspection"), "", "with only a decision task open, the inspection call finds nothing")
		Set inspection = ..SendTask(subject, "ContrastInspection", "Done,Withdrawn", 0, , decision)
		Quit:'$$$AssertTrue(inspection > decision, "the inspection task is the newer one (" _ inspection _ ", " _ decision _ ")")
		Do $$$AssertEquals(##class(Contrast.Product.Workflow).FindOpenTask(subject), decision, "asked plainly, the call returns the decision task")
		Do $$$AssertEquals(##class(Contrast.Product.Workflow).FindOpenTask(subject, "decision"), decision, "asked for the decision, it returns the decision task")
		Do $$$AssertEquals(##class(Contrast.Product.Workflow).FindOpenTask(subject, "inspection"), inspection, "asked for the inspection, it returns the inspection task")
		Do $$$AssertEquals(##class(Contrast.Product.Workflow).FindOpenTask(subject, "", 1), decision, "asked plainly in any state, it still never returns the inspection task")
		Do $$$AssertEquals(##class(Contrast.Product.Workflow).FindOpenTask(subject, "decision", 1), decision, "asked for the decision in any state, the same")
		Set shortage = ..SendTask(other, "ContrastDecisions", "A,B,C", 0)
		Quit:'$$$AssertTrue(shortage '= "", "a shortage's decision task was made")
		Do $$$AssertEquals(##class(Contrast.Product.Workflow).FindOpenTask(other, "decision"), shortage, "a shortage's decision task is a decision task")
		Do $$$AssertEquals(##class(Contrast.Product.Workflow).FindOpenTask(other, "inspection"), "", "and no inspection task")
		Set stray = ..SendTask(other, "ContrastDecisions", "Done,Withdrawn", 0, , shortage)
		Quit:'$$$AssertTrue(stray '= "", "a task offering Done and Withdrawn in the shortage role was made")
		Do $$$AssertEquals(##class(Contrast.Product.Workflow).FindOpenTask(other, "inspection"), "", "a task offering Done and Withdrawn in another role is no inspection task")
		Do $$$AssertEquals(##class(Contrast.Product.Workflow).FindOpenTask(other, "decision"), shortage, "nor a decision task")
		Set packing = ..SendTask(third, "ContrastPacking", "Started,Withdrawn", 0)
		Quit:'$$$AssertTrue(packing '= "", "a task in the packing role was made")
		Do $$$AssertEquals(##class(Contrast.Product.Workflow).FindOpenTask(third), packing, "asked plainly, a task in the packing role is found")
		Do $$$AssertEquals(##class(Contrast.Product.Workflow).FindOpenTask(third, "decision"), "", "but it is no decision task")
		Do $$$AssertStatusOK(##class(Contrast.Product.Workflow).Cancel(decision), "the decision task is withdrawn")
		Do $$$AssertEquals(##class(Contrast.Product.Workflow).FindOpenTask(subject), "", "with only the inspection task open, the plain call finds nothing")
		Do $$$AssertEquals(##class(Contrast.Product.Workflow).FindOpenTask(subject, "decision"), "", "nor the decision call")
		Do $$$AssertEquals(##class(Contrast.Product.Workflow).FindOpenTask(subject, "inspection"), inspection, "and the inspection call still finds it")
		Set refused = ""
		Try {
			Do ##class(Contrast.Product.Workflow).FindOpenTask(subject, "packing")
		} Catch err {
			Set refused = $Select(err.%IsA("%Exception.StatusException"): err.DisplayString(), 1: "")
		}
		Do $$$AssertTrue(refused [ "unknown task kind: packing", "a kind the call does not know is refused (" _ refused _ ")")
	} Catch ex {
		Do $$$AssertFailure("TestFindInspectionTask raised " _ ex.DisplayString())
	}
	For task = decision, inspection, shortage, stray, packing {
		Do:task'="" ##class(Contrast.Product.Workflow).Cancel(task)
	}
}

/// With <var>anyState</var> 1 a task is found whatever its state, the newest first: an answered packing task, then a
/// newer open one with the same subject, then that one withdrawn. <method>Action</method> reads the answered task's
/// action, and "" for an open task, a withdrawn one and one that does not exist.
Method TestFindAnyStateAndAction()
{
	Set ws = "t-pc-any-" _ $Job, subject = "Contrast packing " _ ws _ "/pt-1"
	Try {
		Do $$$AssertEquals(##class(Contrast.Product.Workflow).FindOpenTask(subject, "", 1), "", "a subject with no task finds none in any state")
		Set answered = ..SendTask(subject, "ContrastPacking", "Started,Withdrawn", 1)
		Quit:'$$$AssertTrue(answered '= "", "the packing task was made")
		Do $$$AssertEquals(##class(Contrast.Product.Workflow).Action(answered), "", "an open task has no action")
		Do $$$AssertStatusOK(##class(Contrast.Product.Workflow).Complete(answered, "Started", "contrast_packer"), "the task is answered with Started")
		Do $$$AssertEquals(##class(Contrast.Product.Workflow).FindOpenTask(subject), "", "an answered task is not found as open")
		Do $$$AssertEquals(##class(Contrast.Product.Workflow).FindOpenTask(subject, "", 1), answered, "it is found in any state")
		Do $$$AssertEquals(##class(Contrast.Product.Workflow).Action(answered), "Started", "and its action reads Started")
		Set newer = ..SendTask(subject, "ContrastPacking", "Started,Withdrawn", 0)
		Quit:'$$$AssertTrue(newer '= "", "a second task with the same subject was made")
		Do $$$AssertEquals(##class(Contrast.Product.Workflow).FindOpenTask(subject, "", 1), newer, "in any state the newer task comes first")
		Do $$$AssertEquals(##class(Contrast.Product.Workflow).FindOpenTask(subject), newer, "and it is the open one")
		Do $$$AssertStatusOK(##class(Contrast.Product.Workflow).Cancel(newer), "the newer task is withdrawn")
		Do $$$AssertEquals(##class(Contrast.Product.Workflow).FindOpenTask(subject, "", 1), newer, "a withdrawn task is still found in any state")
		Do $$$AssertEquals(##class(Contrast.Product.Workflow).Action(newer), "", "a withdrawn task has no action")
		Do $$$AssertEquals(##class(Contrast.Product.Workflow).Action(""), "", "no task id has no action")
		Do $$$AssertEquals(##class(Contrast.Product.Workflow).Action("999999999"), "", "a task that does not exist has no action")
	} Catch ex {
		Do $$$AssertFailure("TestFindAnyStateAndAction raised " _ ex.DisplayString())
	}
}

/// The packing process's first call is refused as <code>task_exists</code> when the product's worklist already holds
/// a task with the packing task's stored subject that was answered, not only one still open: once the task was
/// answered Started it is no longer found as open, and the process must still not send another. A pending packing
/// task of a standing release, on a workspace of the test's own, first answers go with its stored subject.
Method TestBeginPackingSeesAnsweredTask()
{
	Set ws = "t-pc-pack-" _ $Job, task = ""
	Try {
		Set generation = ..ScratchWorkspace(ws), releaseId = "rel-" _ generation _ "-1", packingId = "pk-" _ generation _ "-1"
		Set stored = "Contrast packing " _ ws _ "/" _ packingId, now = $ZDateTime($Horolog, 3), zero = $Translate($Justify("", 64), " ", "0")
		Set release = ##class(Contrast.Data.Release).%New()
		Set release.workspaceId = ws, release.generation = generation, release.id = releaseId, release.state = "released"
		Set release.previewId = "pv-test", release.orderIds = "[]", (release.orderCount, release.basketCount, release.unitCount, release.lotCount) = 0
		Set (release.releaseDigest, release.rulesHash) = zero, release.planningDate = +$Horolog, (release.planIdBefore, release.planIdAfter) = "plan-test"
		Set release.approvedBy = "local", release.idempotencyKey = $System.Util.CreateGUID(), release.approvedAt = now, release.correlationId = ..#CID
		$$$ThrowOnError(release.%Save())
		Set packing = ##class(Contrast.Data.PackingTask).%New()
		Set packing.workspaceId = ws, packing.generation = generation, packing.id = packingId, packing.releaseId = releaseId
		Set packing.state = "pending", packing.subject = stored
		Do packing.manifest.Write("Contrast test manifest")
		$$$ThrowOnError(packing.%Save())
		Do $$$AssertEquals(##class(Contrast.Release).BeginPacking(ws, generation, packingId, .subject, .manifest), "go", "with no task in the worklist the first call answers go")
		Do $$$AssertEquals(subject, stored, "with the packing task's stored subject")
		Set task = ..SendTask(stored, "ContrastPacking", "Started,Withdrawn", 1)
		Quit:'$$$AssertTrue(task '= "", "a packing task with the stored subject was sent")
		Do $$$AssertStatusOK(##class(Contrast.Product.Workflow).Complete(task, "Started", "contrast_packer"), "and answered Started")
		Do $$$AssertEquals(##class(Contrast.Product.Workflow).FindOpenTask(stored), "", "the answered task is no longer found as open")
		Set answer = ##class(Contrast.Release).BeginPacking(ws, generation, packingId, .subject, .manifest)
		Do $$$AssertEquals(answer, "stop", "the first call finds the answered task")
		Set detail = ..LastAudit(ws, "late_work_refused")
		Do $$$AssertEquals(detail.kind _ " " _ detail.reason, "begin_packing task_exists", "and is refused as task_exists")
		Do $$$AssertEquals(subject _ manifest, "", "the process is given nothing to send")
	} Catch ex {
		Do $$$AssertFailure("TestBeginPackingSeesAnsweredTask raised " _ ex.DisplayString())
	}
	Do ..DropScratch(ws)
}

/// Right after the analysis made its task, the decision issue records the decision task's id, found by its exact
/// subject <code>&lt;workspaceId&gt;/&lt;decisionIssueId&gt;</code>, even when a newer inspection task is open on the
/// same subject; with no task on its subject the id stays empty. The issues are saved on a workspace of the test's own.
Method TestTaskCreatedRecordsDecisionTask()
{
	Set ws = "t-pc-made-" _ $Job, (decision, inspection) = ""
	Try {
		Set generation = ..ScratchWorkspace(ws), id = "di-" _ generation _ "-T1-1-r1", uid = ..NewUid("made")
		Do ..AnalysingIssue(ws, generation, id, uid)
		Set subject = ws _ "/" _ id
		Set decision = ..SendTask(subject, "ContrastDecisions", "A,B", 0)
		Quit:'$$$AssertTrue(decision '= "", "the decision task was made")
		Set inspection = ..SendTask(subject, "ContrastInspection", "Done,Withdrawn", 0, , decision)
		Quit:'$$$AssertTrue(inspection > decision, "a newer inspection task with the same subject is put in the worklist (" _ inspection _ ")")
		Do $$$AssertEquals(##class(Contrast.Shortage).TaskCreated(uid), "go", "the task-created callback answers go")
		Set row = ##class(Contrast.Data.DecisionIssue).KeyIdxOpen(ws, id)
		Do $$$AssertEquals(row.state _ " " _ row.workflowTaskId, "awaiting_decision " _ decision, "the issue awaits the decision and records the decision task, not the inspection task")
		Do $$$AssertEquals(..LastAudit(ws, "analysis_completed").workflowTaskId, decision, "analysis_completed names the decision task")

		Set lone = "di-" _ generation _ "-T2-1-r1", loneUid = ..NewUid("made")
		Do ..AnalysingIssue(ws, generation, lone, loneUid)
		Do $$$AssertEquals(##class(Contrast.Shortage).TaskCreated(loneUid), "go", "with no task on its subject the callback answers go")
		Set row = ##class(Contrast.Data.DecisionIssue).KeyIdxOpen(ws, lone)
		Do $$$AssertEquals(row.state _ " [" _ row.workflowTaskId _ "]", "awaiting_decision []", "and the task's id stays empty")
	} Catch ex {
		Do $$$AssertFailure("TestTaskCreatedRecordsDecisionTask raised " _ ex.DisplayString())
	}
	Do:decision'="" ##class(Contrast.Product.Workflow).Cancel(decision)
	Do:inspection'="" ##class(Contrast.Product.Workflow).Cancel(inspection)
	Do ..DropScratch(ws)
}

/// A packing task with the actions Started and Withdrawn, sent by a process that waits for it, is completed with
/// Started as the packer: the process resumes with Started at once. A complete task, a task of another role and an
/// action the task does not offer are refused, with nothing changed.
Method TestComplete()
{
	Set ws = "t-pc-complete-" _ $Job, subject = ws _ "/pt-1"
	Try {
		Set mark = ..LastLogId()
		Set task = ..SendTask(subject, "ContrastPacking", "Started,Withdrawn", 1)
		Quit:'$$$AssertTrue(task '= "", "the packing task was made")
		Do $$$AssertStatusNotOK(##class(Contrast.Product.Workflow).Complete(task, "Packed", "contrast_packer"), "an action the task does not offer is refused")
		Do $$$AssertEquals(..Open(task), 1, "the refused task is still open")
		Do $$$AssertStatusOK(##class(Contrast.Product.Workflow).Complete(task, "Started", "contrast_packer"), "the packing task is completed with Started")
		Set response = ##class(EnsLib.Workflow.TaskResponse).%OpenId(task, 0)
		Do $$$AssertEquals(response.%Action _ " " _ response.%UserName _ " " _ response.%TaskStatus.IsComplete, "Started contrast_packer 1", "the task reads complete, with Started, by contrast_packer")
		Do $$$AssertEquals(..Answer(subject), "Started", "the process that sent the task resumed with Started")
		Do $$$AssertEquals(..WorklistRows(task), 0, "the task left the worklist")
		Do $$$AssertStatusNotOK(##class(Contrast.Product.Workflow).Complete(task, "Started", "contrast_packer"), "a complete task is refused")
		Do $$$AssertEquals(..LogLines(mark, "workflow_call", "Complete " _ task _ " ok"), 1, "one workflow_call line records the completion")
		Do $$$AssertEquals(..LogLines(mark, "workflow_call", "Complete " _ task _ " error"), 2, "one workflow_call line records each refusal")

		Set decision = ..SendTask(ws _ "/di-1", "ContrastDecisions", "A,B,C", 1)
		Quit:'$$$AssertTrue(decision '= "", "the decision task was made")
		Do $$$AssertStatusNotOK(##class(Contrast.Product.Workflow).Complete(decision, "A", ""), "a task that is not a packing task is refused")
		Do $$$AssertEquals(..Open(decision), 1, "the decision task is still open")
		Do $$$AssertEquals(..Answer(ws _ "/di-1"), "", "its process has had no answer")
		Do ##class(Contrast.Product.Workflow).EndTask(decision)
	} Catch ex {
		Do $$$AssertFailure("TestComplete raised " _ ex.DisplayString())
	}
}

/// A task is awaited only while it is open and its process waits for the answer: not when it was sent with no answer
/// wanted, even by a process that is still waiting on another task, not once it is answered or withdrawn, and not for
/// a task that does not exist.
Method TestAwaited()
{
	Set ws = "t-pc-awaited-" _ $Job
	Try {
		Set waited = ..SendTask(ws _ "/pt-1", "ContrastPacking", "Started,Withdrawn", 1, ws _ "/pt-2")
		Set notice = ..TaskBySubject(ws _ "/pt-2")
		Quit:'$$$AssertTrue((waited '= "") && (notice '= ""), "both test tasks were made, by one process")
		Do $$$AssertEquals(##class(Contrast.Product.Workflow).Awaited(waited), 1, "a task its process waits on is awaited")
		Do $$$AssertEquals(##class(Contrast.Product.Workflow).Awaited(notice), 0, "a task sent with no answer wanted is not awaited, while the process that sent it still waits")
		Do $$$AssertEquals(##class(Contrast.Product.Workflow).Awaited("999999999"), 0, "a task that does not exist is not awaited")
		Do $$$AssertStatusOK(##class(Contrast.Product.Workflow).Complete(waited, "Withdrawn", ""), "the awaited task is answered with Withdrawn")
		Do $$$AssertEquals(..Answer(ws _ "/pt-1"), "Withdrawn", "its process resumed with Withdrawn")
		Do $$$AssertEquals(##class(Contrast.Product.Workflow).Awaited(waited), 0, "an answered task is not awaited")
		Do $$$AssertStatusOK(##class(Contrast.Product.Workflow).Cancel(notice), "the other task is withdrawn")
		Do $$$AssertEquals(##class(Contrast.Product.Workflow).Awaited(notice), 0, "a withdrawn task is not awaited")
	} Catch ex {
		Do $$$AssertFailure("TestAwaited raised " _ ex.DisplayString())
	}
}

/// A task nobody waits on is withdrawn: it reads discarded and complete and leaves the worklist, and no answer is sent.
/// Withdrawing it again changes nothing; a task that does not exist is an error.
Method TestCancel()
{
	Set ws = "t-pc-cancel-" _ $Job, subject = ws _ "/pt-1"
	Try {
		Set task = ..SendTask(subject, "ContrastPacking", "Started,Withdrawn", 0)
		Quit:'$$$AssertTrue(task '= "", "the packing task was made")
		Do $$$AssertTrue(..WorklistRows(task) > 0, "the task is in the packers' worklist")
		Do $$$AssertStatusOK(##class(Contrast.Product.Workflow).Cancel(task), "the task is withdrawn")
		Set response = ##class(EnsLib.Workflow.TaskResponse).%OpenId(task, 0)
		Do $$$AssertEquals(response.%Status _ " " _ response.%TaskStatus.IsComplete, "Discarded 1", "the task reads discarded and complete")
		Do $$$AssertEquals(..WorklistRows(task), 0, "the task left the worklist")
		Do $$$AssertStatusOK(##class(Contrast.Product.Workflow).Cancel(task), "withdrawing it again is OK")
		Set again = ##class(EnsLib.Workflow.TaskResponse).%OpenId(task, 0)
		Do $$$AssertEquals(again.%Status _ " " _ again.%TaskStatus.TimeCompleted, response.%Status _ " " _ response.%TaskStatus.TimeCompleted, "and changes nothing")
		Do $$$AssertStatusNotOK(##class(Contrast.Product.Workflow).Cancel("999999999"), "a task that does not exist is an error")
	} Catch ex {
		Do $$$AssertFailure("TestCancel raised " _ ex.DisplayString())
	}
}

/// A decision task left open after the product closed its issue is ended with no action: the process waiting on it
/// resumes with Cancelled, the task leaves the worklist, and the issue still reads closed as it was. Ending it again
/// changes nothing.
Method TestEndTask()
{
	Set ws = "t-pc-end-" _ $Job, uid = ..NewUid("end")
	Try {
		Set sc = ##class(Contrast.Product.Issues).Create(..IssueBody(uid), ..#CID, .code, .message)
		Quit:'$$$AssertTrue($$$ISOK(sc) && (code = 201), "the test issue was created (HTTP " _ code _ ")")
		Set subject = ws _ "/di-" _ $Job
		Set task = ..SendTask(subject, "ContrastDecisions", "A,B,C", 1)
		Quit:'$$$AssertTrue(task '= "", "the decision task was made")
		Set sc = ##class(Contrast.Product.Issues).Close(uid, "Contrast: resolved", ..#CID, .code, .message)
		Do $$$AssertTrue($$$ISOK(sc) && (code = 200), "the product closed the issue (HTTP " _ code _ ")")
		Set sc = ##class(Contrast.Product.Issues).Read(uid, ..#CID, .code, .message, .before)
		Quit:'$$$AssertTrue($IsObject(before) && (before.status = "closed"), "the issue reads closed")
		Do $$$AssertEquals(..Open(task), 1, "its decision task is still open")
		Do $$$AssertStatusOK(##class(Contrast.Product.Workflow).EndTask(task), "the decision task is ended")
		Set response = ##class(EnsLib.Workflow.TaskResponse).%OpenId(task, 0)
		Do $$$AssertEquals(response.%Action _ " " _ response.%TaskStatus.IsComplete, "Cancelled 1", "the task reads complete with the action Cancelled")
		Do $$$AssertEquals(..Answer(subject), "Cancelled", "the process waiting on it resumed with Cancelled")
		Do $$$AssertEquals(..WorklistRows(task), 0, "the task left the worklist")
		Set sc = ##class(Contrast.Product.Issues).Read(uid, ..#CID, .code, .message, .after)
		Do $$$AssertTrue($IsObject(after) && (after.status = before.status) && (after.resolutionType = before.resolutionType) && (after.resolutionNote = before.resolutionNote), "the issue still reads " _ before.status _ ", " _ before.resolutionType)
		Do $$$AssertStatusOK(##class(Contrast.Product.Workflow).EndTask(task), "ending it again is OK")
		Do $$$AssertEquals(##class(EnsLib.Workflow.TaskResponse).%OpenId(task, 0).%TaskStatus.TimeCompleted, response.%TaskStatus.TimeCompleted, "and changes nothing")
		Do $$$AssertStatusNotOK(##class(Contrast.Product.Workflow).EndTask("999999999"), "a task that does not exist is an error")
	} Catch ex {
		Do $$$AssertFailure("TestEndTask raised " _ ex.DisplayString())
	}
}

/// Each issue call against the product: the status, the message for a hand-off's last error and the one line of each
/// call. A create answers 201; the same uid again 400 with the product's message; a read 200 with the issue, an unknown
/// uid 404; an analysis started by name reaches the named process; a choice on an issue not in workflow is refused with
/// 400; a close answers 200 and keeps the note and the correlation id; a second close 400. A call inside a transaction
/// sends nothing, and a base with nothing behind it is no answer: each an error status and HTTP status 0.
Method TestIssueCalls()
{
	Set uid = ..NewUid("calls")
	Try {
		Set mark = ..LastLogId()
		Set sc = ##class(Contrast.Product.Issues).Create(..IssueBody(uid), ..#CID, .code, .message, .body)
		Do $$$AssertTrue($$$ISOK(sc) && (code = 201) && (message = ""), "create answers 201 with no message (HTTP " _ code _ ", " _ message _ ")")
		Set sc = ##class(Contrast.Product.Issues).Create(..IssueBody(uid), ..#CID, .code, .message)
		Do $$$AssertTrue($$$ISOK(sc) && (code = 400) && ($Extract(message, 1, 4) = "400 ") && ($Length(message) > 4), "the same uid again answers 400 with the product's message (" _ message _ ")")
		Set sc = ##class(Contrast.Product.Issues).Read(uid, ..#CID, .code, .message, .issue)
		Do $$$AssertTrue($$$ISOK(sc) && (code = 200) && $IsObject(issue) && (issue.uid = uid) && (issue.status = "open"), "read answers 200 with the open issue")
		Set sc = ##class(Contrast.Product.Issues).Read(uid _ "-none", ..#CID, .code, .message, .none)
		Do $$$AssertTrue($$$ISOK(sc) && (code = 404) && (none = ""), "an unknown uid answers 404 and no issue (HTTP " _ code _ ")")

		Set sc = ##class(Contrast.Product.Issues).RunAnalysis(uid, ..#PROCESS, ..#CID, .code, .message)
		Do $$$AssertTrue($$$ISOK(sc) && (code = 201) && (message = ""), "starting the analysis by name answers 201 (HTTP " _ code _ ", " _ message _ ")")
		Do $$$AssertTrue(..WaitFor("analysis", uid), "the named process received the issue's analysis request")
		// While the analysis runs the product answers a read with a 500 whose Message is empty; the message then
		// carries the product's first error, which names GetIssueById.
		Set sc = ##class(Contrast.Product.Issues).Read(uid, ..#CID, .code, .message, .issue)
		If code = 500 {
			Do $$$AssertTrue($$$ISOK(sc) && (message [ "GetIssueById") && ($Extract(message, 1, 4) = "500 "), "a read while the analysis runs answers 500 with the product's first error (" _ message _ ")")
		} Else {
			Do $$$LogMessage("skipped: the read while the analysis runs answered " _ code _ ", so the live 500's message was not seen on this run; the stored answers below still check how it is built")
		}
		// The message is built the same way from stored answers, whatever the timing of the live read.
		Set running = {"Message": "", "errors": [{"error": "ERROR #5002: ObjectScript error: <UNDEFINED>GetIssueById+2"}]}
		Do $$$AssertEquals(##class(Contrast.Product.Issues).Message(500, running), "500 ERROR #5002: ObjectScript error: <UNDEFINED>GetIssueById+2", "an empty Message gives the first error's text")
		Do $$$AssertEquals(##class(Contrast.Product.Issues).Message(400, {"Message": "bad uid", "errors": [{"error": "other"}]}), "400 bad uid", "a Message comes before any error")
		Do $$$AssertEquals(##class(Contrast.Product.Issues).Message(500, {"errors": []}), "500", "no Message and no error give the status alone")
		Do $$$AssertEquals(##class(Contrast.Product.Issues).Message(502, ""), "502", "an answer that is not JSON gives the status alone")
		// Until the product records the analysis as ended it answers calls on the issue with a 500, so the calls
		// below wait for that.
		Do $$$AssertEquals(..AnalysisStatus(uid), "completed", "the product recorded the analysis as completed")

		Set sc = ##class(Contrast.Product.Issues).CompleteWorkflow(uid, "A", "Contrast: ask_dock", ..#CID, .code, .message)
		Do $$$AssertTrue($$$ISOK(sc) && (code = 400) && ($Extract(message, 1, 4) = "400 "), "a choice on an issue not in workflow answers 400 (" _ message _ ")")

		Set sc = ##class(Contrast.Product.Issues).Close(uid, "Contrast: resolved", ..#CID, .code, .message)
		Do $$$AssertTrue($$$ISOK(sc) && (code = 200) && (message = ""), "close answers 200 (HTTP " _ code _ ", " _ message _ ")")
		Set sc = ##class(Contrast.Product.Issues).Read(uid, ..#CID, .code, .message, .issue)
		Do $$$AssertTrue($IsObject(issue) && (issue.status = "closed") && (issue.resolutionNote = ("Contrast: resolved (cid " _ ..#CID _ ")")), "the issue reads closed, its note followed by the correlation id")
		Set sc = ##class(Contrast.Product.Issues).Close(uid, "Contrast: resolved", ..#CID, .code, .message)
		Do $$$AssertTrue($$$ISOK(sc) && (code = 400) && ($Extract(message, 1, 4) = "400 "), "a second close answers 400 (" _ message _ ")")

		Do $$$AssertEquals(..LogLines(mark, "product_call", "POST /api/SC/scdata/v1/issues 201 "), 1, "one product_call line records the create, with its status")
		Do $$$AssertEquals(..LogLines(mark, "product_call", "Contrast: resolved"), 0, "no line carries a body")
		Set before = ..LastLogId()
		Set sc = ##class(Contrast.Product.Issues).Read(uid, ..#CID, .code, .message, .issue)
		Do $$$AssertEquals(..LogLines(before, "product_call", "GET /api/SC/scdata/v1/issues/" _ uid _ " 200 "), 1, "one product_call line records a read, with its status")
		Do $$$AssertEquals(..LogLines(before, "product_call", "ms tlevel=0"), 1, "and ends with the milliseconds and the caller's transaction level, 0")

		Set before = ..LastLogId()
		TStart
		Set sc = ##class(Contrast.Product.Issues).Read(uid, ..#CID, .code, .message, .issue)
		TRollback
		Do $$$AssertTrue($$$ISERR(sc) && (code = 0) && ($Extract(message, 1, 14) = "0 no call made"), "inside a transaction nothing is sent: an error status with HTTP status 0 (" _ message _ ")")
		Do $$$AssertEquals(..LogLines(before, "product_call", "GET scdata/v1/issues/" _ uid _ " 0 "), 1, "the refused call still writes its product_call line")
		Do $$$AssertEquals(..LogLines(before, "product_call", "ms tlevel=1"), 1, "which names the caller's transaction level, 1")

		Set saved = $Get(^Contrast.Config("setting", "CONTRAST_PRODUCT_API_BASE")), had = $Data(^Contrast.Config("setting", "CONTRAST_PRODUCT_API_BASE"))
		Set ^Contrast.Config("setting", "CONTRAST_PRODUCT_API_BASE") = "http://127.0.0.1:1/api/SC"
		Try {
			Set sc = ##class(Contrast.Product.Issues).Read(uid, ..#CID, .code, .message, .issue)
		} Catch inner {
			Set sc = inner.AsStatus()
		}
		If had { Set ^Contrast.Config("setting", "CONTRAST_PRODUCT_API_BASE") = saved } Else { Kill ^Contrast.Config("setting", "CONTRAST_PRODUCT_API_BASE") }
		Do $$$AssertTrue($$$ISERR(sc) && (code = 0) && ($Extract(message, 1, 2) = "0 "), "no answer is an error status with HTTP status 0 (" _ message _ ")")
	} Catch ex {
		Do $$$AssertFailure("TestIssueCalls raised " _ ex.DisplayString())
	}
}

/// The open issues a KPI raised, for the uninstall: two issues of a KPI of the test's own and one of a KPI whose name
/// only begins the same way. The list holds the two, and once one is closed only the other; a KPI with no issue gives
/// an empty list, and a base with nothing behind it no list and an error status. The issues are closed afterwards.
Method TestOpenForKpi()
{
	Set kpi = "ContrastTestKpi" _ $Job _ "x" _ $Increment(^IRIS.Temp.ContrastProductCallsTest("kpi")), made = ""
	Try {
		Set sc = ##class(Contrast.Product.Issues).OpenForKpi(kpi, ..#CID, .code, .message, .uids)
		Do $$$AssertTrue($$$ISOK(sc) && (code = 200) && (uids = ""), "a KPI with no issue lists none (HTTP " _ code _ ", " _ message _ ")")
		For name = kpi, kpi, kpi _ "Other" {
			Set uid = ..NewUid("kpi"), body = ..IssueBody(uid)
			Set body.triggerType = "KPI", body.triggerObjectId = name
			Set sc = ##class(Contrast.Product.Issues).Create(body, ..#CID, .code, .message)
			Quit:'$$$AssertTrue($$$ISOK(sc) && (code = 201), "an issue of KPI " _ name _ " is created (HTTP " _ code _ ", " _ message _ ")")
			Set made = made _ $ListBuild(uid)
		}
		Quit:($ListLength(made) '= 3)
		Set first = $List(made, 1), second = $List(made, 2), other = $List(made, 3)
		Set sc = ##class(Contrast.Product.Issues).Read(first, ..#CID, .code, .message, .issue)
		Do $$$AssertEquals($Select($IsObject(issue): issue.triggerObjectId, 1: ""), kpi, "the product keeps the KPI's name as the issue's triggerObjectId")

		Set mark = ..LastLogId()
		Set sc = ##class(Contrast.Product.Issues).OpenForKpi(kpi, ..#CID, .code, .message, .uids)
		Do $$$AssertTrue($$$ISOK(sc) && (code = 200), "the list answers 200 (HTTP " _ code _ ", " _ message _ ")")
		Do $$$AssertEquals($ListLength(uids) _ " " _ ($ListFind(uids, first) > 0) _ ($ListFind(uids, second) > 0) _ ($ListFind(uids, other) > 0), "2 110", "it holds the KPI's two open issues and not the other KPI's (" _ $ListToString(uids) _ ")")
		Do $$$AssertEquals(..LogLines(mark, "product_call", "GET /api/SC/scdata/v1/issues?triggerObjectId=" _ kpi _ " 200 "), 1, "with one product_call line")

		Set sc = ##class(Contrast.Product.Issues).Close(first, "Contrast: test KPI removed", ..#CID, .code, .message)
		Do $$$AssertTrue($$$ISOK(sc) && (code = 200), "one of them is closed (HTTP " _ code _ ")")
		Set sc = ##class(Contrast.Product.Issues).Read(first, ..#CID, .code, .message, .issue)
		Do $$$AssertEquals($Select($IsObject(issue): issue.status, 1: ""), "closed", "and reads closed")
		Set sc = ##class(Contrast.Product.Issues).OpenForKpi(kpi, ..#CID, .code, .message, .uids)
		Do $$$AssertEquals($ListToString(uids), second, "then the list holds only the one still open")

		Set saved = $Get(^Contrast.Config("setting", "CONTRAST_PRODUCT_API_BASE")), had = $Data(^Contrast.Config("setting", "CONTRAST_PRODUCT_API_BASE"))
		Set ^Contrast.Config("setting", "CONTRAST_PRODUCT_API_BASE") = "http://127.0.0.1:1/api/SC"
		Try {
			Set sc = ##class(Contrast.Product.Issues).OpenForKpi(kpi, ..#CID, .code, .message, .uids)
		} Catch inner {
			Set sc = inner.AsStatus(), uids = ""
		}
		If had { Set ^Contrast.Config("setting", "CONTRAST_PRODUCT_API_BASE") = saved } Else { Kill ^Contrast.Config("setting", "CONTRAST_PRODUCT_API_BASE") }
		Do $$$AssertTrue($$$ISERR(sc) && (code = 0) && (uids = ""), "no answer is an error status, HTTP status 0 and no list (" _ message _ ")")
	} Catch ex {
		Do $$$AssertFailure("TestOpenForKpi raised " _ ex.DisplayString())
	}
	For i = 1:1:$ListLength(made) {
		Do ##class(Contrast.Product.Issues).Close($List(made, i), "Contrast: test KPI removed", ..#CID, .code, .message)
	}
}

/// The decision KPI's issues of one part, found by the search whatever their status: none before any is made, then
/// the one open issue, then that issue closed, then it and a second, open one. Issues on the same part from the API
/// or from the damp spell KPI, and the decision KPI's issue of another part, are never found.
Method TestSearchProduct()
{
	Do ..Search("Product", "ContrastDecisionRequired", "ContrastDampSpell")
}

/// The damp spell KPI's issues of one location, as <method>TestSearchProduct</method> finds a part's.
Method TestSearchLocation()
{
	Do ..Search("Location", "ContrastDampSpell", "ContrastDecisionRequired")
}

/// The check of each record the search returns, on stored records: only an issue of the KPI named, for the record
/// named, is kept, with the KPI's name matched whatever its case. Then on the product: a filter whose name the product
/// does not know is dropped and the answer holds records it would have left out, which is why the check is made.
Method TestSearchDropsOtherRecords()
{
	Set issues = "Contrast.Product.Issues", kpi = "ContrastDecisionRequired"
	Set good = {"uid": "u1", "status": "open", "triggerType": "KPI", "triggerObjectId": (kpi), "impactedObjectType": "Product", "impactedObjectId": "PART001"}
	Do $$$AssertTrue($ClassMethod(issues, "IsKpiRecord", good, kpi, "Product", "PART001"), "an issue of the KPI for the part is kept")
	Set lower = good.%ToJSON(), lower = {}.%FromJSON(lower), lower.triggerObjectId = "contrastdecisionrequired"
	Do $$$AssertTrue($ClassMethod(issues, "IsKpiRecord", lower, kpi, "Product", "PART001"), "and kept with the KPI's name in another case")
	For field = "triggerType:API", "triggerObjectId:ContrastDampSpell", "impactedObjectType:Location", "impactedObjectId:PART0011", "impactedObjectId:part001", "triggerObjectId:" {
		Set other = {}.%FromJSON(good.%ToJSON())
		Do other.%Set($Piece(field, ":"), $Piece(field, ":", 2, *))
		Do $$$AssertNotTrue($ClassMethod(issues, "IsKpiRecord", other, kpi, "Product", "PART001"), "an issue with " _ field _ " is dropped")
	}
	Set none = {}.%FromJSON(good.%ToJSON())
	Do none.%Remove("triggerType")
	Do $$$AssertNotTrue($ClassMethod(issues, "IsKpiRecord", none, kpi, "Product", "PART001"), "an issue with no triggerType is dropped")
	Do $$$AssertNotTrue($ClassMethod(issues, "IsKpiRecord", "", kpi, "Product", "PART001"), "a record that is not an object is dropped")
	Do $$$AssertNotTrue($ClassMethod(issues, "IsKpiRecord", [], kpi, "Product", "PART001"), "and so is a list")

	Set part = ..RecordFor("Product", 1), made = ""
	Try {
		Set uid = ..KpiIssue("Product", part, "ContrastDampSpell")
		Quit:'$$$AssertTrue(uid '= "", "an issue of another KPI is made on a part of the test's own")
		Set made = $ListBuild(uid)
		Set code = ..Get("scdata/v1/issues?impactedObjectType=Product&impactedObjectId=" _ part _ "&triggerObjectIdd=" _ kpi, .body)
		Do $$$AssertTrue((code = 200) && $IsObject(body) && (body.%Size() = 1) && (body.%Get(0).uid = uid), "with a misspelt filter the product returns the other KPI's issue (HTTP " _ code _ ")")
		Set sc = ##class(Contrast.Product.Issues).FindKpiIssues("Product", part, ..#CID, .code, .message, .found)
		Do $$$AssertTrue($$$ISOK(sc) && (code = 200) && $IsObject(found) && (found.%Size() = 0), "the search for the decision KPI's issues finds none of it (" _ $Select($IsObject($Get(found)): found.%ToJSON(), 1: "no list") _ ")")
	} Catch ex {
		Do $$$AssertFailure("TestSearchDropsOtherRecords raised " _ ex.DisplayString())
	}
	Do ..RemoveAll(made)
}

/// With the product's base set to a port where nothing listens, the search is an error status, HTTP status 0, a
/// message and no list.
Method TestSearchNoAnswer()
{
	Set name = "CONTRAST_PRODUCT_API_BASE", had = $Data(^Contrast.Config("setting", name), was) # 2
	Set ^Contrast.Config("setting", name) = "http://127.0.0.1:1/api/SC"
	Try {
		Set sc = ##class(Contrast.Product.Issues).FindKpiIssues("Product", "PART001", ..#CID, .code, .message, .found)
	} Catch ex {
		Set sc = ex.AsStatus(), found = "", code = 0, message = ""
	}
	If had { Set ^Contrast.Config("setting", name) = was } Else { Kill ^Contrast.Config("setting", name) }
	Do $$$AssertTrue($$$ISERR(sc) && (code = 0) && ($Extract(message, 1, 2) = "0 ") && (found = ""), "no answer is an error status, HTTP status 0 and no list (" _ message _ ")")
}

/// An object type that no KPI of ours watches sends nothing: an error status, HTTP status 0, a message that says so
/// and no list, and no product_call line.
Method TestSearchUnknownType()
{
	Set mark = ..LastLogId()
	For type = "Supplier", "product", "" {
		Set sc = ##class(Contrast.Product.Issues).FindKpiIssues(type, "PART001", ..#CID, .code, .message, .found)
		Do $$$AssertTrue($$$ISERR(sc) && (code = 0) && (found = ""), "the type '" _ type _ "' is an error status with HTTP status 0 and no list")
		Do $$$AssertEquals(message, "0 no call made: no KPI issue search for " _ type, "with a message that names the type")
	}
	Do $$$AssertEquals(..LogLines(mark, "product_call", "scdata/v1/issues"), 0, "and nothing is sent")
}

/// The search for <var>objectType</var>, whose KPI is <var>kpi</var>, on a record of the product's data that holds no
/// issue, with decoys of KPI <var>otherKpi</var> and of the API on the same record and an issue of <var>kpi</var> on
/// another record. Each issue found carries the status the product's own read gives. The product's minute task closes
/// a KPI's open issue on a record its KPI does not count, so the issues are made just after a minute begins and read
/// within seconds. They are removed afterwards.
Method Search(objectType As %String, kpi As %String, otherKpi As %String)
{
	Set object = ..RecordFor(objectType, 1), neighbour = ..RecordFor(objectType, 2), made = ""
	Try {
		Set mark = ..LastLogId()
		Set sc = ##class(Contrast.Product.Issues).FindKpiIssues(objectType, object, ..#CID, .code, .message, .found)
		Do $$$AssertTrue($$$ISOK(sc) && (code = 200) && (message = "") && $IsObject(found) && (found.%Size() = 0), "with no issue the search answers 200 and an empty list (HTTP " _ code _ ", " _ message _ ")")
		Set want = "GET /api/SC/scdata/v1/issues?triggerType=KPI&triggerObjectId=" _ kpi _ "&impactedObjectType=" _ objectType _ "&impactedObjectId=" _ object _ " 200 "
		Do $$$AssertEquals(..LogLines(mark, "product_call", want), 1, "one product_call line names the four filters and no status filter")

		Quit:'$$$AssertTrue((object '= "") && (neighbour '= ""), "two records of type "_objectType_" with no issue are found ("_object_", "_neighbour_")")
		Do ..AfterMinute()
		Set first = ..KpiIssue(objectType, object, kpi)
		Set decoyKpi = ..KpiIssue(objectType, object, otherKpi)
		Set decoyApi = ..KpiIssue(objectType, object, "")
		Set decoyObject = ..KpiIssue(objectType, neighbour, kpi)
		Set made = $ListBuild(first, decoyKpi, decoyApi, decoyObject)
		Quit:'$$$AssertTrue($ListFind(made, "") = 0, "the issue and its three decoys are made")

		Do $$$AssertEquals(..Found(objectType, object), first _ ":" _ ..Status(first), "with one issue the search finds it, with its status")
		Do $$$AssertEquals(..Status(first), "open", "which is open")

		Set sc = ##class(Contrast.Product.Issues).Close(first, "Contrast: test search", ..#CID, .code, .message)
		Do $$$AssertTrue($$$ISOK(sc) && (code = 200), "the issue is closed (HTTP " _ code _ ")")
		Do $$$AssertEquals(..Found(objectType, object), first _ ":closed", "the search still finds it, closed")

		Do ..AfterMinute()
		Set second = ..KpiIssue(objectType, object, kpi)
		Set made = made _ $ListBuild(second)
		Set got = ..Found(objectType, object)
		Do $$$AssertEquals(..Sorted(got), ..Sorted(first _ ":closed," _ second _ ":" _ ..Status(second)), "with a second issue made it finds both, each with its status (" _ got _ ")")
		Do $$$AssertEquals(..Found(objectType, neighbour), decoyObject _ ":" _ ..Status(decoyObject), "and the other object's search finds only its own")
	} Catch ex {
		Do $$$AssertFailure("Search " _ objectType _ " raised " _ ex.DisplayString())
	}
	Do ..RemoveAll(made)
}

/// Waits, when the minute is more than 45 seconds old, until 2 seconds into the next, so what a test makes and reads
/// at once falls between two runs of the product's minute task.
ClassMethod AfterMinute()
{
	Set second = $Piece($Horolog, ",", 2) # 60
	Hang:second>45 62 - second
}

/// "uid:status" of each issue the search for <var>objectType</var> <var>objectId</var> finds, joined by commas, or
/// the HTTP status in brackets when it does not answer 200 with a list.
Method Found(objectType As %String, objectId As %String) As %String
{
	Set sc = ##class(Contrast.Product.Issues).FindKpiIssues(objectType, objectId, ..#CID, .code, .message, .found)
	Quit:'$IsObject(found) "(" _ code _ " " _ message _ ")"
	Set out = ""
	Set iter = found.%GetIterator()
	While iter.%GetNext(, .issue) {
		Do $$$AssertEquals(..Keys(issue), "uid,status", "each issue found holds its uid and status only")
		Set out = out _ $Select(out = "": "", 1: ",") _ issue.uid _ ":" _ issue.status
	}
	Quit out
}

/// The status of issue <var>uid</var> as the product's read gives it.
ClassMethod Status(uid As %String) As %String
{
	Do ##class(Contrast.Product.Issues).Read(uid, ..#CID, .code, .message, .issue)
	Quit $Select($IsObject(issue): issue.status, 1: "(" _ code _ ")")
}

/// Makes an issue on <var>objectType</var> <var>objectId</var> as KPI <var>kpi</var> would raise it, or, with
/// <var>kpi</var> empty, as the issue API does, with no process named so nothing analyses it. Answers its uid, or ""
/// when the product refused it.
ClassMethod KpiIssue(objectType As %String, objectId As %String, kpi As %String) As %String
{
	Set uid = ..NewUid("search")
	Set body = {"uid": (uid), "triggerType": "API", "impactedObjectType": (objectType), "impactedObjectId": (objectId), "severity": 2, "description": "Contrast test issue"}
	If kpi '= "" Set body.triggerType = "KPI", body.triggerObjectId = kpi
	Set sc = ##class(Contrast.Product.Issues).Create(body, ..#CID, .code, .message)
	Quit $Select($$$ISOK(sc) && (code = 201): uid, 1: "")
}

/// The id of the <var>n</var>th record of <var>objectType</var> (<code>Product</code> or <code>Location</code>) in the
/// product's data, from the end, that no issue names, leaving out the records the installation's own loop uses
/// (<code>PART001</code>, <code>LOC-WARE-001</code>); "" when there is none. The product refuses an issue on a record
/// it does not hold.
ClassMethod RecordFor(objectType As %String, n As %Integer) As %String
{
	Set table = $Case(objectType, "Product": "SC_Data.Product", "Location": "SC_Data.Location", : "")
	Quit:table="" ""
	Set rs = ##class(%SQL.Statement).%ExecDirect(, "SELECT r.uid FROM " _ table _ " r WHERE r.uid NOT IN ('PART001', 'LOC-WARE-001') AND NOT EXISTS (SELECT 1 FROM SC_Data.Issue i WHERE i.impactedObjectType = ? AND i.impactedObjectId = r.uid) ORDER BY r.uid DESC", objectType)
	Set found = 0, id = ""
	While (found < n) && rs.%Next() { Set found = found + 1, id = rs.uid }
	Quit $Select(found = n: id, 1: "")
}

/// Removes each issue of <var>uids</var> the search's tests made, so no issue of an issue KPI is left on a record,
/// where it would keep the KPI from raising another for it. The class under test never deletes an issue. Each deletion
/// must answer 200, or 404 for an issue already gone; any other answer fails the test, since it leaves the issue behind.
Method RemoveAll(uids As %List)
{
	For i = 1:1:$ListLength(uids) {
		Set uid = $ListGet(uids, i)
		Continue:uid=""
		Set status = ..Send("DELETE", "scdata/v1/issues/" _ $ZConvert(uid, "O", "URL"))
		Do $$$AssertTrue((status = 200) || (status = 404), "the issue "_uid_" is deleted (200) or already gone (404): "_status)
	}
}

/// A GET of <var>path</var> below the product's base with the production credential, outside the class under test,
/// so a test can send what the class never sends. Answers the HTTP status, with <var>body</var> the JSON answer.
ClassMethod Get(path As %String, Output body) As %Integer
{
	Quit ..Send("GET", path, .body)
}

/// <var>method</var> on <var>path</var> below the product's base with the production credential, as
/// <method>Get</method> says. Answers the HTTP status, with <var>body</var> the JSON answer.
ClassMethod Send(method As %String, path As %String, Output body) As %Integer
{
	Set body = ""
	Set base = ##class(Contrast.Setup).Setting("CONTRAST_PRODUCT_API_BASE"), rest = $Piece(base, "://", 2, *)
	Set scheme = $ZConvert($Piece(base, "://"), "L"), hostPort = $Piece(rest, "/")
	Set credential = ##class(Ens.Config.Credentials).%OpenId("ContrastProductAPI")
	Set request = ##class(%Net.HttpRequest).%New()
	// The address as the product's client reads it: the port given, else the scheme's own.
	Set request.Server = $Piece(hostPort, ":"), request.Port = $Select($Piece(hostPort, ":", 2) '= "": $Piece(hostPort, ":", 2), scheme = "https": 443, 1: 80)
	If scheme = "https" Set request.Https = 1, request.SSLConfiguration = "ISC.FeatureTracker.SSL.Config"
	Set request.Username = credential.Username, request.Password = credential.Password, request.Timeout = 15
	Set path = "/" _ $Piece(rest, "/", 2, *) _ "/" _ path
	Quit:$$$ISERR(request.Send(method, path)) 0
	Try { Set body = {}.%FromJSON(request.HttpResponse.Data) } Catch { Set body = "" }
	Quit request.HttpResponse.StatusCode
}

/// The keys of <var>object</var>, in order, joined by commas.
ClassMethod Keys(object As %DynamicObject) As %String
{
	Set keys = "", iter = object.%GetIterator()
	While iter.%GetNext(.key) { Set keys = keys _ $Select(keys = "": "", 1: ",") _ key }
	Quit keys
}

/// The comma-separated items of <var>list</var>, sorted.
ClassMethod Sorted(list As %String) As %String
{
	Kill items
	For i = 1:1:$Length(list, ",") { Set:$Piece(list, ",", i)'="" items($Piece(list, ",", i)) = "" }
	Set out = "", item = ""
	For { Set item = $Order(items(item)) Quit:item=""  Set out = out _ $Select(out = "": "", 1: ",") _ item }
	Quit out
}

/// The base workspace's first shortage decision issue, as the start's own raise hand-off raised it in the product
/// and linked it: the path a judge gets. The analysis process ran with Contrast's callbacks, so the issue reads
/// workflow, and its latest analysis keeps the severity, a root cause and one scenario per legal option in letter
/// order, the rules' pick recommended; its workflowId is the decision task, the first and only task of that analysis,
/// sent to ContrastDecisions with the legal letters and nothing else, its subject exactly the workspace and the
/// decision issue; the decision issue reads awaiting_decision. Nothing is created or closed here, so the issue stays
/// for the planner. It needs the installation's first start with the issue route <code>api</code>, before anyone has
/// decided that shortage; it waits up to 150 seconds for the hand-off and the product's analysis.
Method TestIssueReachesWorkflow()
{
	Try {
		Set sql = "SELECT TOP 1 d.id AS did, d.generation AS gen, d.episodeId AS ep, d.productIssueUid AS uid, d.legalOptions AS legal, d.rulesPick AS pick, d.state AS state FROM Contrast_Data.DecisionIssue d WHERE d.workspaceId = 'base' AND d.route = 'api' AND d.subjectKind = 'shortage' ORDER BY d.id"
		// The raise hand-off may still be on its way when the test starts: the row reads awaiting_decision once the
		// analysis has sent its task, and the product reads the issue as workflow from its next full minute on.
		Set deadline = $ZHorolog + 150, rs = "", read = "", state = "", message = ""
		While $ZHorolog < deadline {
			Set rs = ##class(%SQL.Statement).%ExecDirect(, sql)
			Quit:'rs.%Next()
			Set di = rs.did, generation = rs.gen, episode = rs.ep, uid = rs.uid, legal = rs.legal, pick = rs.pick, state = rs.state
			If (state = "awaiting_decision") && (uid '= "") {
				Set sc = ##class(Contrast.Product.Issues).Read(uid, ..#CID, .code, .message, .read)
				Quit:$IsObject(read)&&(read.status = "workflow")&&$IsObject(read.latestAnalysis)&&(read.latestAnalysis.workflowId '= "")
			}
			Set rs = ""
			Hang 1
		}
		Quit:'$$$AssertTrue($Data(di), "the base workspace holds a shortage decision issue on the api route")
		Quit:'$$$AssertEquals(state, "awaiting_decision", "the start's hand-off raised decision issue " _ di _ " and its analysis sent the task")
		Quit:'$$$AssertTrue(uid '= "", "the decision issue " _ di _ " has its product uid")
		Quit:'$$$AssertTrue($IsObject(read) && (read.status = "workflow"), "the issue reads workflow (" _ $Select($IsObject(read): read.status, 1: message) _ ")")
		Set analysis = read.latestAnalysis
		Do $$$AssertEquals(analysis.status, "workflow", "its latest analysis reads workflow")
		Do $$$AssertEquals(analysis.severity, ##class(Contrast.Shortage).Severity("base", generation, episode), "the analysis keeps the shortage's severity")
		Do $$$AssertTrue(analysis.rootCauseAnalysis '= "", "the analysis keeps a root cause")
		Set letters = "", recommended = ""
		If $IsObject(analysis.scenarios) {
			Set it = analysis.scenarios.%GetIterator()
			While it.%GetNext(, .scenario) {
				Set letters = letters _ $Select(letters = "": "", 1: ",") _ scenario.optionNumber
				Set:scenario.recommended recommended = recommended _ scenario.supportingData
			}
		}
		Do $$$AssertEquals(letters, legal, "one scenario per legal option, in letter order")
		Do $$$AssertEquals(recommended, pick, "the rules' pick is the one recommended scenario")

		Set subject = "base/" _ di, task = analysis.workflowId
		Set tasks = ##class(%SQL.Statement).%ExecDirect(, "SELECT ID AS tid, %Subject AS subj, %Actions AS acts, %RoleName AS rol FROM EnsLib_Workflow.TaskResponse WHERE TaskStatus_SessionId = ? ORDER BY ID", analysis.tSessionId)
		Set count = 0, first = ""
		While tasks.%Next() {
			Set count = count + 1
			If count = 1 Set first = tasks.tid, firstSubject = tasks.subj, firstActions = tasks.acts, firstRole = tasks.rol
		}
		Do $$$AssertEquals(count, 1, "the analysis made one workflow task")
		Do $$$AssertEquals(first, task, "the issue's workflowId is that task")
		If first '= "" {
			Do $$$AssertEquals(firstRole, "ContrastDecisions", "the task went to ContrastDecisions")
			Do $$$AssertEquals(firstActions, "", "it has no actions of its own: the decision is made on Contrast's page")
			Do $$$AssertEquals(firstSubject, "Candy canes short: decide what to do ["_subject_"]", "its subject says what is asked of which part, then exactly the workspace and the decision issue in brackets")
		}
		Do $$$AssertEquals(##class(Contrast.Product.Workflow).FindOpenTask(subject), task, "the task is found by its subject")
		Do $$$AssertEquals(##class(Contrast.Product.Workflow).FindOpenTask(subject, "decision"), task, "asked for the decision, the same task")
		Do $$$AssertEquals(##class(Contrast.Product.Workflow).FindOpenTask(subject, "inspection"), "", "and it is not an inspection task")

		Set rs = ##class(%SQL.Statement).%ExecDirect(, "SELECT state, workflowTaskId AS wf, linkedAt FROM Contrast_Data.DecisionIssue WHERE workspaceId = 'base' AND id = ?", di)
		Do rs.%Next()
		Do $$$AssertEquals(rs.state, "awaiting_decision", "the decision issue reads awaiting_decision")
		Do $$$AssertTrue(rs.linkedAt '= "", "the decision issue records when the analysis began")
		Do $$$AssertTrue((rs.wf = "") || (rs.wf = task), "a task id the decision issue recorded is the issue's workflowId (" _ rs.wf _ ")")
		Do $$$LogMessage("decision issue " _ di _ ": workflowTaskId recorded at the callback " _ $Select(rs.wf = "": "none", 1: rs.wf) _ ", the issue's workflowId " _ task)
	} Catch ex {
		Do $$$AssertFailure("TestIssueReachesWorkflow raised " _ ex.DisplayString())
	}
}

/// The analysis process with this class's callbacks, on five issues at once, each stopped before any task: Contrast
/// answers stop at the start, and at the evidence; an answer the process does not know at the proposal; a workspace
/// still busy after ten retries when the task is to be prepared; and a fault while the product's analysis is written.
/// Each ends with no workflow task and calls no callback after the one that stopped it. A stop records no action in the
/// product's analysis; the unknown answer and the busy workspace each write one error line of their own event; the
/// fault is reported to Contrast once, in a plain sentence.
Method TestAnalysisStops()
{
	Try {
		Set mark = ..LastLogId(), cases = $ListBuild("begin:stop", "evidence:stop", "propose:maybe", "ready:retry", "analysis:broken")
		For k = 1:1:$ListLength(cases) {
			Set step(k) = $Piece($List(cases, k), ":"), answer = $Piece($List(cases, k), ":", 2)
			Set uid(k) = ..NewUid("an-" _ step(k))
			If answer = "broken" {
				Set ^IRIS.Temp.ContrastProductCallsTest("broken", uid(k)) = 1
			} Else {
				Set ^IRIS.Temp.ContrastProductCallsTest("script", uid(k), step(k)) = answer
			}
			Set started(k) = ..StartAnalysis(uid(k))
		}
		For k = 1:1:$ListLength(cases) {
			Continue:'started(k)
			Set u = uid(k), ws = ..CallbackWorkspace(u), status = ..AnalysisStatus(u)
			Do $$$AssertTrue(status '= "", "the analysis of " _ u _ " ended (" _ status _ ")")
			Set sc = ##class(Contrast.Product.Issues).Read(u, ..#CID, .code, .message, .issue)
			Set resolution = $Select($IsObject(issue) && $IsObject(issue.latestAnalysis): issue.latestAnalysis.resolution, 1: "")
			Do $$$AssertEquals(..Tasks(u), 0, "no workflow task was sent for " _ u)
			If step(k) = "begin" {
				Do $$$AssertEquals(..Calls(u, "begin") _ " " _ ..Calls(u, "evidence"), "1 0", "a stop at the start ends the analysis there")
				Do $$$AssertEquals(resolution, "noAction", "a stop at the start records no action in the product's analysis")
			} ElseIf step(k) = "evidence" {
				Do $$$AssertEquals(..Calls(u, "evidence") _ " " _ ..Calls(u, "propose"), "1 0", "a stop at the evidence ends the analysis there")
				Do $$$AssertEquals(resolution, "noAction", "a stop at the evidence records no action in the product's analysis")
			} ElseIf step(k) = "propose" {
				Do $$$AssertEquals(..Calls(u, "propose") _ " " _ ..Calls(u, "analysis"), "1 0", "an answer the process does not know counts as a stop")
				Do $$$AssertEquals(resolution, "noAction", "an unknown answer records no action in the product's analysis")
				Do $$$AssertEquals(..LogLines(mark, "analysis_unknown_answer", ws), 1, "an unknown answer writes one analysis_unknown_answer line")
				Do $$$AssertEquals(..LogLines(mark, "analysis_busy", ws), 0, "and no analysis_busy line")
			} ElseIf step(k) = "ready" {
				Do $$$AssertEquals(..Calls(u, "ready") _ " " _ ..Calls(u, "created"), "11 0", "a busy workspace is asked eleven times, then the analysis stops")
				Do $$$AssertEquals(resolution, "noAction", "a workspace that stayed busy records no action in the product's analysis")
				Do $$$AssertEquals(..LogLines(mark, "analysis_busy", ws), 1, "it writes one analysis_busy line")
				Do $$$AssertEquals(..LogLines(mark, "analysis_busy", "gave up while preparing the decision task after asking 11 times"), 1, "the line says in plain words what the analysis was doing")
			} Else {
				Set failure = $Get(^IRIS.Temp.ContrastProductCallsTest("seen", u, "failed"))
				Do $$$AssertEquals(..Calls(u, "failed") _ " " _ ..Calls(u, "ready"), "1 0", "a fault while the analysis is written is reported to Contrast once, and nothing follows")
				Do $$$AssertTrue(($Find(failure, "The shortage analysis failed while writing the product's analysis") > 0) && '(failure [ " step "), "the failure reads in plain words (" _ failure _ ")")
			}
			Do $$$AssertEquals(..Calls(u, "decided"), 0, "no choice is handed over for " _ u)
			Do:$IsObject(issue)&&(issue.status '= "closed") ##class(Contrast.Product.Issues).Close(u, "Contrast: test finished", ..#CID, .code, .message)
		}
	} Catch ex {
		Do $$$AssertFailure("TestAnalysisStops raised " _ ex.DisplayString())
	}
}

/// The analysis process with this class's callbacks, on three issues at once that each reach workflow with one decision
/// task. A choice made through the product's call (after a workspace busy three times at the start) is reported to the
/// product, which closes the issue with that action, and is handed to Contrast once. A close of the issue by the
/// product while the task is open answers the task Cancelled, and the process ends with no callback. A choice made after
/// Contrast answered stop once the task was sent is reported to the product but not handed to Contrast.
Method TestAnalysisDecisions()
{
	Try {
		Set cases = $ListBuild("choice", "closed", "stopped")
		For k = 1:1:$ListLength(cases) {
			Set case(k) = $List(cases, k), uid(k) = ..NewUid("an-" _ case(k))
			Set:case(k)="choice" ^IRIS.Temp.ContrastProductCallsTest("script", uid(k), "begin") = "retry:3"
			Set:case(k)="stopped" ^IRIS.Temp.ContrastProductCallsTest("script", uid(k), "created") = "stop"
			Set started(k) = ..StartAnalysis(uid(k))
		}
		For k = 1:1:$ListLength(cases) {
			Continue:'started(k)
			Set u = uid(k), issue = ..WaitStatus(u, "workflow", 90)
			Continue:'$$$AssertTrue($IsObject(issue) && $IsObject(issue.latestAnalysis) && (issue.latestAnalysis.workflowId '= ""), "the issue " _ u _ " reads workflow with its task")
			Set task(k) = issue.latestAnalysis.workflowId, session(k) = issue.latestAnalysis.tSessionId
			Do $$$AssertEquals(..Tasks(u), 1, "one decision task was sent for " _ u)
			Do $$$AssertEquals(##class(Contrast.Product.Workflow).FindOpenTask(..CallbackSubject(u)), task(k), "the issue's workflowId is that task, found by its subject")
			Do $$$AssertEquals(..Calls(u, "created"), 1, "Contrast was told of the task once")
			Do $$$AssertEquals(..Running(session(k)), 1, "its analysis process waits on the task")
		}
		For k = 1:1:$ListLength(cases) {
			Continue:'$Data(task(k))
			Set u = uid(k)
			If case(k) = "closed" {
				Set sc = ##class(Contrast.Product.Issues).Close(u, "Contrast: superseded", ..#CID, .code, .message)
				Do $$$AssertTrue($$$ISOK(sc) && (code = 200), "the product closed the issue with its task open (HTTP " _ code _ ")")
			} Else {
				Set letter = $Select(case(k) = "choice": "B", 1: "A")
				Set sc = ##class(Contrast.Product.Issues).CompleteWorkflow(u, letter, "Contrast: choice " _ letter, ..#CID, .code, .message)
				Do $$$AssertTrue($$$ISOK(sc) && (code = 200), "the choice " _ letter _ " was made through the product (HTTP " _ code _ ", " _ message _ ")")
			}
		}
		For k = 1:1:$ListLength(cases) {
			Continue:'$Data(task(k))
			Set u = uid(k)
			Do $$$AssertTrue(..ProcessEnded(session(k)), "the analysis process of " _ u _ " ended")
			Set issue = ..WaitStatus(u, "closed", 30)
			Set analysis = $Select($IsObject(issue): issue.latestAnalysis, 1: "")
			Set response = ##class(EnsLib.Workflow.TaskResponse).%OpenId(task(k), 0)
			Set answered = $Select($IsObject(response): response.%Action _ " " _ response.%TaskStatus.IsComplete, 1: "")
			Do $$$AssertEquals(..Calls(u, "failed"), 0, "no failure was reported for " _ u)
			If case(k) = "choice" {
				Do $$$AssertEquals(..Calls(u, "begin"), 4, "a workspace busy three times at the start is asked four times")
				Do $$$AssertEquals(answered, "B 1", "the task reads complete with the choice B")
				Do $$$AssertTrue($IsObject(issue) && (issue.resolutionType = "bpl") && (analysis.actionTaken = "B"), "the issue reads closed by the process with the action B")
				Do $$$AssertEquals(..Calls(u, "decided") _ " " _ $Get(^IRIS.Temp.ContrastProductCallsTest("seen", u, "decided")), "1 B", "the choice B is handed to Contrast once")
			} ElseIf case(k) = "closed" {
				Do $$$AssertEquals(answered, "Cancelled 1", "the task reads complete with the action Cancelled")
				Do $$$AssertTrue($IsObject(issue) && (issue.resolutionType = "manual"), "the issue reads closed by hand")
				Do $$$AssertEquals(..Calls(u, "decided"), 0, "no choice is handed to Contrast after a close")
			} Else {
				Do $$$AssertEquals(answered, "A 1", "the task reads complete with the choice A")
				Do $$$AssertTrue($IsObject(issue) && (issue.resolutionType = "bpl") && (analysis.actionTaken = "A"), "the action is still reported to the product, which closes the issue")
				Do $$$AssertEquals(..Calls(u, "decided"), 0, "a choice after Contrast answered stop is not handed to Contrast")
			}
		}
	} Catch ex {
		Do $$$AssertFailure("TestAnalysisDecisions raised " _ ex.DisplayString())
	}
}

/// The product's own once-a-minute task starts the analysis of an issue created with a process name, so a start can
/// come second. An issue is created naming the test's analysis process, with its workspace answering busy nine times at
/// the start (about nine seconds) and stop at the evidence. Once the product's task has begun its analysis, a start is
/// answered 400 "is still running", and the helper that starts analyses takes that answer as started, with the analysis
/// in the product's tables. That analysis is the only one: the start is asked ten times, the evidence once, nothing
/// after, and no workflow task is sent. A start for an issue that does not exist is answered otherwise and is not
/// taken as started. It waits up to 90 seconds for the product's task.
Method TestStartWhileRunning()
{
	Try {
		Set uid = ..NewUid("an-running")
		Set ^IRIS.Temp.ContrastProductCallsTest("script", uid, "begin") = "retry:9"
		Set ^IRIS.Temp.ContrastProductCallsTest("script", uid, "evidence") = "stop"
		Set body = ..IssueBody(uid)
		Set body.processName = ..#ANALYSIS
		Set sc = ##class(Contrast.Product.Issues).Create(body, ..#CID, .code, .message)
		Quit:'$$$AssertTrue($$$ISOK(sc) && (code = 201), "the issue " _ uid _ " was created (HTTP " _ code _ ", " _ message _ ")")
		Set t0 = $ZHorolog, begun = ..AnalysisBegun(uid, 90)
		Do $$$LogMessage("the product's own task began the analysis after " _ $Justify($ZHorolog - t0, 0, 1) _ " s: " _ $Select(begun = "": "(none)", 1: begun))
		If $$$AssertTrue(begun '= "", "the product's own task began the analysis of " _ uid) {
			Set started = ..TryStart(uid, .code, .message, .running, .status)
			Do $$$AssertTrue(running, "a start now is answered 400 is still running (HTTP " _ code _ ", " _ message _ ")")
			Do $$$AssertTrue(started, "the helper takes that answer as started, with the analysis in the product's tables (" _ status _ ")")
			Set final = ..AnalysisStatus(uid)
			Do $$$AssertTrue(final '= "", "the analysis of " _ uid _ " ended (" _ final _ ")")
			Do $$$AssertEquals(..Calls(uid, "begin") _ " " _ ..Calls(uid, "evidence") _ " " _ ..Calls(uid, "propose"), "10 1 0", "one analysis ran: the start asked ten times, the evidence once, nothing after")
			Do $$$AssertEquals(..Tasks(uid), 0, "no workflow task was sent for " _ uid)
		}
		Set sc = ##class(Contrast.Product.Issues).Read(uid, ..#CID, .code, .message, .issue)
		Do:$IsObject(issue)&&(issue.status '= "closed") ##class(Contrast.Product.Issues).Close(uid, "Contrast: test finished", ..#CID, .code, .message)

		Set none = ..NewUid("an-none")
		Set started = ..TryStart(none, .code, .message, .running, .status)
		Do $$$AssertEquals(started _ " " _ running, "0 0", "a start for an issue that does not exist is not taken as started (HTTP " _ code _ ", " _ message _ ")")
		Do $$$AssertTrue((code '= "") && (code '= 201) && (code '= 400), "and it is answered with a refusal of its own (HTTP " _ code _ ")")
	} Catch ex {
		Do $$$AssertFailure("TestStartWhileRunning raised " _ ex.DisplayString())
	}
}

/// Creates the test issue <var>uid</var> naming the test's analysis process and starts its analysis, as the raise
/// hand-off does (<method>Started</method>); 1 when the issue was created and its analysis started.
Method StartAnalysis(uid As %String) As %Boolean
{
	Set body = ..IssueBody(uid)
	Set body.processName = ..#ANALYSIS
	Set sc = ##class(Contrast.Product.Issues).Create(body, ..#CID, .code, .message)
	Quit:'$$$AssertTrue($$$ISOK(sc) && (code = 201), "the issue " _ uid _ " was created (HTTP " _ code _ ", " _ message _ ")") 0
	Quit ..Started(uid)
}

/// Starts the analysis of the test issue <var>uid</var>; 1 when it was started (<method>TryStart</method>), with a
/// failed assertion otherwise.
Method Started(uid As %String) As %Boolean
{
	Set started = ..TryStart(uid, .code, .message, .running, .status)
	If running {
		Do $$$LogMessage("the product's own task had started the analysis of " _ uid _ " (HTTP 400, " _ message _ "); its analysis reads " _ $Select(status = "": "(none)", 1: status))
		Quit $$$AssertTrue(started, "its analysis was started by the product's own task and is in the product's tables")
	}
	Quit $$$AssertTrue(started, "its analysis was started (HTTP " _ code _ ", " _ message _ ")")
}

/// Starts the analysis of the test issue <var>uid</var> and asserts nothing; 1 when it was started. The product's own
/// once-a-minute task starts the analysis of an issue created with a process name, so it can be first: the start is
/// then answered 400 "is still running" (<var>running</var> 1), which the raise takes as started too. On that answer
/// the analysis is waited for, at most <parameter>WAIT</parameter> seconds, until the product's tables hold it
/// (<var>status</var>, its status), and 1 is returned once they do. Any other refusal returns 0. <var>code</var> and
/// <var>message</var> are the product's answer.
Method TryStart(uid As %String, Output code As %Integer, Output message As %String, Output running As %Boolean, Output status As %String) As %Boolean
{
	Set code = "", message = "", status = ""
	Set sc = ##class(Contrast.Product.Issues).RunAnalysis(uid, ..#ANALYSIS, ..#CID, .code, .message)
	Set running = $$$ISOK(sc) && (code = 400) && ($ZConvert(message, "L") [ "still running")
	If running {
		Set status = ..AnalysisBegun(uid, ..#WAIT)
		Quit status '= ""
	}
	Quit $$$ISOK(sc) && (code = 201)
}

/// The status of the latest analysis of issue <var>uid</var> once the product's tables hold one, read every half second
/// for at most <var>seconds</var>; "" when none appeared.
ClassMethod AnalysisBegun(uid As %String, seconds As %Integer) As %String
{
	Set deadline = $ZHorolog + seconds, status = ""
	While $ZHorolog < deadline {
		Set rs = ##class(%SQL.Statement).%ExecDirect(, "SELECT a.status AS status FROM SC_Core_Data_Internal.IssueAnalysis a JOIN SC_Data.Issue i ON a.issueId = i.ID WHERE i.uid = ? ORDER BY a.runSequence DESC", uid)
		Set status = $Select(rs.%Next(): rs.status, 1: "")
		Quit:status'=""
		Hang 0.5
	}
	Quit status
}

/// Issue <var>uid</var> once it reads <var>status</var> and its latest analysis is no longer running, waiting up to
/// <var>seconds</var>; the last issue read otherwise. While the analysis runs the product answers a read with a 500.
ClassMethod WaitStatus(uid As %String, status As %String, seconds As %Integer) As %DynamicObject
{
	Set deadline = $ZHorolog + seconds, issue = ""
	While $ZHorolog < deadline {
		Set sc = ##class(Contrast.Product.Issues).Read(uid, ..#CID, .code, .message, .read)
		Set:$IsObject(read) issue = read
		Quit:$IsObject(read)&&(read.status = status)&&$IsObject(read.latestAnalysis)&&'$ListFind($ListBuild("created", "in progress", "running custom bp", "awaiting sam run", "running sam"), read.latestAnalysis.status)
		Hang 1
	}
	Quit issue
}

/// How many business processes of session <var>session</var> are still running. The production removes a process
/// once it has ended.
ClassMethod Running(session As %String) As %Integer
{
	Set rs = ##class(%SQL.Statement).%ExecDirect(, "SELECT COUNT(*) AS n FROM Ens.BusinessProcess WHERE %SessionId = ? AND %IsCompleted = 0 AND %IsTerminated = 0", session)
	Quit $Select(rs.%Next(): +rs.n, 1: -1)
}

/// Whether no business process of session <var>session</var> is running any more, waiting up to
/// <parameter>WAIT</parameter> seconds.
ClassMethod ProcessEnded(session As %String) As %Boolean
{
	Quit:session="" 0
	Set deadline = $ZHorolog + ..#WAIT
	While (..Running(session) '= 0) && ($ZHorolog < deadline) {
		Hang 0.5
	}
	Quit ..Running(session) = 0
}

/// The workflow tasks whose subject is the decision task subject of test issue <var>uid</var>.
ClassMethod Tasks(uid As %String) As %Integer
{
	Set rs = ##class(%SQL.Statement).%ExecDirect(, "SELECT COUNT(*) AS n FROM EnsLib_Workflow.TaskResponse WHERE %Subject = ?", ..CallbackSubject(uid))
	Quit $Select(rs.%Next(): +rs.n, 1: -1)
}

/// How many times the analysis process called the callback of <var>step</var> for test issue <var>uid</var>.
ClassMethod Calls(uid As %String, step As %String) As %Integer
{
	Quit +$Get(^IRIS.Temp.ContrastProductCallsTest("calls", uid, step))
}

/// The workspace id the callbacks give test issue <var>uid</var>, so its log lines are told apart.
ClassMethod CallbackWorkspace(uid As %String) As %String
{
	Quit "t-pc-" _ $ZConvert(uid, "L")
}

/// The subject of the decision task of test issue <var>uid</var>.
ClassMethod CallbackSubject(uid As %String) As %String
{
	Quit ..CallbackWorkspace(uid) _ "/di-1"
}

/// The answer the test scripted for <var>step</var> of test issue <var>uid</var>, <code>go</code> by default. A
/// script <code>retry:N</code> answers <code>retry</code> to the first N calls, then <code>go</code>. Each call is
/// counted.
ClassMethod CallbackAnswer(uid As %String, step As %String) As %String
{
	Set n = $Increment(^IRIS.Temp.ContrastProductCallsTest("calls", uid, step))
	Set answer = $Get(^IRIS.Temp.ContrastProductCallsTest("script", uid, step), "go")
	If ($Piece(answer, ":") = "retry") && ($Piece(answer, ":", 2) '= "") {
		Set answer = $Select(n <= $Piece(answer, ":", 2): "retry", 1: "go")
	}
	Quit answer
}

/// The test's callback for the start of an analysis.
ClassMethod BeginAnalysis(issueUid As %String, impactedObjectType As %String, impactedObjectId As %String, triggerType As %String, triggerObjectId As %String, status As %String, Output workspaceId As %String, Output generation As %Integer, Output decisionIssueId As %String, Output episodeId As %String, Output evidenceRevision As %Integer) As %String
{
	Set workspaceId = ..CallbackWorkspace(issueUid), generation = 1, decisionIssueId = "di-1", episodeId = "se-1", evidenceRevision = 1
	Quit ..CallbackAnswer(issueUid, "begin")
}

/// The test's callback for the evidence.
ClassMethod PrepareEvidence(issueUid As %String, evidenceRevision As %Integer, Output bundleHash As %String) As %String
{
	Set bundleHash = "test"
	Quit ..CallbackAnswer(issueUid, "evidence")
}

/// The test's callback for the proposal.
ClassMethod Propose(issueUid As %String, Output proposal As %DynamicObject) As %String
{
	Set proposal = {"source": "rules", "ranking": ["ask_dock", "chase_supplier", "wait"]}
	Quit ..CallbackAnswer(issueUid, "propose")
}

/// The test's callback for the analysis text: three scenarios, or none when the test marked the issue broken.
ClassMethod AnalysisText(issueUid As %String, Output analysis As %DynamicObject) As %String
{
	Set analysis = {"severity": 3, "urgency": 3, "rootCause": "A test shipment is late.", "impact": "Two test orders cannot be packed."}
	If '$Get(^IRIS.Temp.ContrastProductCallsTest("broken", issueUid)) {
		Set analysis.scenarios = [
			{"letter": "A", "optionId": "ask_dock", "title": "Ask the dock", "description": "Ask the dock about the shipment.", "recommended": true},
			{"letter": "B", "optionId": "chase_supplier", "title": "Chase the supplier", "description": "Chase the supplier.", "recommended": false},
			{"letter": "C", "optionId": "wait", "title": "Hold and review tomorrow", "description": "Wait for the shipment.", "recommended": false}]
	}
	Quit ..CallbackAnswer(issueUid, "analysis")
}

/// The test's callback before the decision task is sent.
ClassMethod ReadyForTask(issueUid As %String, Output subject As %String, Output actions As %String, Output message As %String) As %String
{
	Set subject = ..CallbackSubject(issueUid), actions = "A,B,C", message = "cid " _ ..#CID _ $Char(10) _ "A test decision."
	Quit ..CallbackAnswer(issueUid, "ready")
}

/// The test's callback once the decision task is sent.
ClassMethod TaskCreated(issueUid As %String) As %String
{
	Quit ..CallbackAnswer(issueUid, "created")
}

/// The test's callback for the planner's choice; notes the choice.
ClassMethod DecisionCompleted(issueUid As %String, action As %String) As %String
{
	Set ^IRIS.Temp.ContrastProductCallsTest("seen", issueUid, "decided") = action
	Quit ..CallbackAnswer(issueUid, "decided")
}

/// The test's callback for a fault; notes the sentence.
ClassMethod AnalysisFailed(issueUid As %String, message As %String) As %String
{
	Set ^IRIS.Temp.ContrastProductCallsTest("seen", issueUid, "failed") = message
	Quit ..CallbackAnswer(issueUid, "failed")
}

/// Sends one workflow task through the test process and returns its task id once it is in the worklist, or "" after
/// <parameter>WAIT</parameter> seconds. With <var>reply</var> 1 the process waits for the task's answer. With
/// <var>notice</var>, the same process first sends a second task with that subject, wanting no answer.
ClassMethod SendTask(subject As %String, role As %String, actions As %String, reply As %Boolean, notice As %String = "", after As %String = "") As %String
{
	Set spec = {"subject": (subject), "role": (role), "actions": (actions), "reply": (''reply), "notice": (notice)}
	Set request = ##class(Ens.StringRequest).%New(spec.%ToJSON())
	$$$ThrowOnError(##class(Ens.Director).CreateBusinessService(..#SENDER, .service))
	$$$ThrowOnError(service.SendRequestAsync(..#PROCESS, request))
	Kill service
	Set deadline = $ZHorolog + ..#WAIT, task = ""
	While ((task = "") || (task = after)) && ($ZHorolog < deadline) {
		Set task = ..TaskBySubject(subject)
		Hang:(task="")||(task=after) 0.2
	}
	Quit $Select(task = after: "", 1: task)
}

/// Makes workspace <var>ws</var> for one test, a copy of the base workspace's row that nothing else uses, so the
/// callbacks under test lock it and audit in it and the base workspace is left as it was. Returns its generation.
ClassMethod ScratchWorkspace(ws As %String) As %Integer
{
	Do ..DropScratch(ws)
	Set row = ##class(Contrast.Data.Workspace).KeyIdxOpen("base").%ConstructClone(0)
	Set row.id = ws, row.kind = "scenario", row.visitorId = ""
	$$$ThrowOnError(row.%Save())
	Quit row.generation
}

/// Removes a workspace <method>ScratchWorkspace</method> made, with every row a test wrote in it.
ClassMethod DropScratch(ws As %String)
{
	Quit:$Extract(ws, 1, 5)'="t-pc-"
	For table = "AuditEvent", "PackingTask", "Release", "DecisionIssue" {
		Do ##class(%SQL.Statement).%ExecDirect(, "DELETE FROM Contrast_Data." _ table _ " WHERE workspaceId = ?", ws)
	}
	Do ##class(%SQL.Statement).%ExecDirect(, "DELETE FROM Contrast_Data.Workspace WHERE id = ?", ws)
	Kill ^Contrast.Seq(ws)
}

/// The detail of the newest audit event of <var>type</var> in workspace <var>ws</var>, or an empty object.
ClassMethod LastAudit(ws As %String, type As %String) As %DynamicObject
{
	Set rs = ##class(%SQL.Statement).%ExecDirect(, "SELECT detail FROM Contrast_Data.AuditEvent WHERE workspaceId = ? AND type = ? ORDER BY seq DESC", ws, type)
	Quit $Select(rs.%Next(): ##class(%DynamicObject).%FromJSON(rs.detail), 1: {})
}

/// Saves a decision issue in state <code>analysing</code> on workspace <var>ws</var>, linked to the product's issue
/// <var>uid</var>, as the analysis leaves it before its task is made.
ClassMethod AnalysingIssue(ws As %String, generation As %Integer, id As %String, uid As %String) As Contrast.Data.DecisionIssue
{
	Set row = ##class(Contrast.Data.DecisionIssue).%New()
	Set row.workspaceId = ws, row.generation = generation, row.id = id, row.subjectKind = "shortage"
	Set row.episodeId = "ep-" _ id, row.evidenceRevision = 1, row.route = "api", row.simulated = 0
	Set row.productIssueUid = uid, row.state = "analysing", row.decisionDigest = $Translate($Justify("", 64), " ", "0")
	Set row.legalOptions = "A,B", row.rulesPick = "ask_dock", row.raisedAt = $ZDateTime($Horolog, 3), row.correlationId = ..#CID
	$$$ThrowOnError(row.%Save())
	Quit row
}

/// The newest open task whose subject is exactly <var>subject</var>, case for case, found without the code under
/// test; "" when none.
ClassMethod TaskBySubject(subject As %String) As %String
{
	Set rs = ##class(%SQL.Statement).%ExecDirect(, "SELECT ID, %Subject AS subj FROM EnsLib_Workflow.TaskResponse WHERE TaskStatus_IsComplete = 0 AND %Subject = ? ORDER BY ID DESC", subject)
	While rs.%Next() {
		Return:rs.subj=subject rs.ID
	}
	Quit ""
}

/// The answer the test process noted for the task about <var>subject</var>, waiting up to
/// <parameter>WAIT</parameter> seconds for it; "" when none came.
ClassMethod Answer(subject As %String) As %String
{
	Quit:'..WaitFor("answer", subject) ""
	Quit $Get(^IRIS.Temp.ContrastProductCallsTest("answer", subject))
}

/// Whether the test process noted <var>kind</var> for <var>key</var> within <parameter>WAIT</parameter> seconds.
ClassMethod WaitFor(kind As %String, key As %String) As %Boolean
{
	Set deadline = $ZHorolog + ..#WAIT
	While '$Data(^IRIS.Temp.ContrastProductCallsTest(kind, key)) && ($ZHorolog < deadline) {
		Hang 0.2
	}
	Quit ''$Data(^IRIS.Temp.ContrastProductCallsTest(kind, key))
}

/// The status of issue <var>uid</var>'s latest analysis once it is no longer running, waiting up to 90 seconds: the
/// product records the end of an analysis at its next full minute, even when the process ended at once. "" when the
/// issue has none.
ClassMethod AnalysisStatus(uid As %String) As %String
{
	Set deadline = $ZHorolog + 90, status = ""
	While $ZHorolog < deadline {
		Set rs = ##class(%SQL.Statement).%ExecDirect(, "SELECT a.status AS status FROM SC_Core_Data_Internal.IssueAnalysis a JOIN SC_Data.Issue i ON a.issueId = i.ID WHERE i.uid = ? ORDER BY a.runSequence DESC", uid)
		Set status = $Select(rs.%Next(): rs.status, 1: "")
		Quit:(status '= "")&&'$ListFind($ListBuild("created", "in progress", "running custom bp", "awaiting sam run", "running sam"), status)
		Hang 0.5
	}
	Quit status
}

/// 1 while task <var>task</var> is not complete.
ClassMethod Open(task As %String) As %Boolean
{
	Set response = ##class(EnsLib.Workflow.TaskResponse).%OpenId(task, 0)
	Quit $IsObject(response) && 'response.%TaskStatus.IsComplete
}

/// The rows of task <var>task</var> in the worklist.
ClassMethod WorklistRows(task As %String) As %Integer
{
	Set rs = ##class(%SQL.Statement).%ExecDirect(, "SELECT COUNT(*) AS n FROM EnsLib_Workflow.Worklist WHERE Task = ?", task)
	Quit $Select(rs.%Next(): +rs.n, 1: -1)
}

/// A uid for a test issue, unique to this run.
ClassMethod NewUid(what As %String) As %String
{
	Quit "CONTRAST-TEST-" _ $ZConvert(what, "U") _ "-" _ $Job _ "-" _ $Increment(^IRIS.Temp.ContrastProductCallsTest("uid"))
}

/// The body of a test issue on the first product of the product's data, with no process named, so nothing analyses it
/// unless a test asks.
ClassMethod IssueBody(uid As %String) As %DynamicObject
{
	Set rs = ##class(%SQL.Statement).%ExecDirect(, "SELECT TOP 1 uid FROM SC_Data.Product ORDER BY uid")
	Set product = $Select(rs.%Next(): rs.uid, 1: "")
	Quit {"uid": (uid), "triggerType": "API", "impactedObjectType": "Product", "impactedObjectId": (product), "severity": 2, "description": "Contrast test issue"}
}

/// The id of the newest line of the event log, so a test counts only the lines written after it.
ClassMethod LastLogId() As %Integer
{
	Set rs = ##class(%SQL.Statement).%ExecDirect(, "SELECT MAX(ID) AS id FROM Ens_Util.Log")
	Quit $Select(rs.%Next(): +rs.id, 1: 0)
}

/// How many of our event log lines after <var>mark</var> carry <var>event</var> and hold <var>text</var>.
ClassMethod LogLines(mark As %Integer, event As %String, text As %String) As %Integer
{
	Set rs = ##class(%SQL.Statement).%ExecDirect(, "SELECT COUNT(*) AS n FROM Ens_Util.Log WHERE ID > ? AND Text [ ? AND Text [ ?", mark, """event"":""" _ event _ """", text)
	Quit $Select(rs.%Next(): +rs.n, 1: -1)
}

/// Compiles the test's service and processes.
ClassMethod CompileItems() As %Status
{
	For class = ..#SENDER, ..#PROCESS, ..#ANALYSIS {
		If ##class(%Dictionary.ClassDefinition).%ExistsId(class) Do $System.OBJ.Delete(class, "-d")
	}
	Set def = ##class(%Dictionary.ClassDefinition).%New(..#SENDER)
	Set def.Super = "Ens.BusinessService", def.ProcedureBlock = 1
	Set def.Description = "A service with no adapter, compiled by Contrast.Test.ProductCalls to send its test requests."
	Set sc = def.%Save()
	Quit:$$$ISERR(sc) sc

	Set def = ##class(%Dictionary.ClassDefinition).%New(..#PROCESS)
	Set def.Super = "Ens.BusinessProcess", def.ProcedureBlock = 1
	Set def.Description = "A process compiled by Contrast.Test.ProductCalls: it sends one workflow task per request and notes the answer."
	Set m = ##class(%Dictionary.MethodDefinition).%New(..#PROCESS _ ":OnRequest")
	Set m.FormalSpec = "request:%Library.Persistent,*response:%Library.Persistent", m.ReturnType = "%Status"
	For line = "	Set response = """"",
		"	If request.%IsA(""SC.Core.BP.Message.IssueAnalysisRequest"") {",
		"		Set ^IRIS.Temp.ContrastProductCallsTest(""analysis"", request.issueId) = request.issueAnalysisId",
		"		Quit $$$OK",
		"	}",
		"	Set spec = {}.%FromJSON(request.StringValue)",
		"	If spec.notice '= """" {",
		"		Set notice = ##class(EnsLib.Workflow.TaskRequest).%New()",
		"		Set notice.%Subject = spec.notice, notice.%Actions = spec.actions, notice.%Message = ""cid " _ ..#CID _ """",
		"		Set sc = ..SendRequestAsync(spec.role, notice, 0)",
		"		Quit:$$$ISERR(sc) sc",
		"	}",
		"	Set task = ##class(EnsLib.Workflow.TaskRequest).%New()",
		"	Set task.%Subject = spec.subject, task.%Actions = spec.actions, task.%Message = ""cid " _ ..#CID _ """",
		"	Quit ..SendRequestAsync(spec.role, task, spec.reply, spec.subject)" {
		Do m.Implementation.WriteLine(line)
	}
	Do def.Methods.Insert(m)
	Set m = ##class(%Dictionary.MethodDefinition).%New(..#PROCESS _ ":OnResponse")
	Set m.FormalSpec = "request:%Library.Persistent,&response:%Library.Persistent,callrequest:%Library.Persistent,callresponse:%Library.Persistent,pCompletionKey:%String", m.ReturnType = "%Status"
	For line = "	Set ^IRIS.Temp.ContrastProductCallsTest(""answer"", pCompletionKey) = $Select($IsObject(callresponse): callresponse.%Action, 1: ""(none)"")",
		"	Quit $$$OK" {
		Do m.Implementation.WriteLine(line)
	}
	Do def.Methods.Insert(m)
	Set sc = def.%Save()
	Quit:$$$ISERR(sc) sc

	Set def = ##class(%Dictionary.ClassDefinition).%New(..#ANALYSIS)
	Set def.Super = "Contrast.BP.ShortageAnalysis", def.ProcedureBlock = 1
	Set def.Description = "The analysis process, compiled by Contrast.Test.ProductCalls with that class's callbacks."
	Set parameter = ##class(%Dictionary.ParameterDefinition).%New()
	Set parameter.Name = "CALLBACKS", parameter.Default = $ClassName()
	Do def.Parameters.Insert(parameter)
	Set sc = def.%Save()
	Quit:$$$ISERR(sc) sc
	Quit $System.OBJ.Compile(..#SENDER _ "," _ ..#PROCESS _ "," _ ..#ANALYSIS, "ck-d")
}

/// Adds the three test items to the product's production and updates it.
ClassMethod AddItems() As %Status
{
	Set production = ..Production()
	Quit:'$IsObject(production) $$$ERROR($$$GeneralError, "the product's production does not open")
	Do ..Without(production)
	For class = ..#SENDER, ..#PROCESS, ..#ANALYSIS {
		Set item = ##class(Ens.Config.Item).%New()
		Set item.Name = class, item.ClassName = class, item.Enabled = 1
		Set item.PoolSize = $Select(class = ..#SENDER: 0, 1: 1)
		Set item.Comment = "Test item of Contrast.Test.ProductCalls, removed after its tests"
		Do production.Items.Insert(item)
	}
	Quit ..Save(production)
}

/// Removes the three test items from the production, if they are there.
ClassMethod RemoveItems() As %Status
{
	Set production = ..Production()
	Quit:'$IsObject(production) $$$OK
	Quit:'..Without(production) $$$OK
	Quit ..Save(production)
}

/// Takes the test items out of <var>production</var> in memory; returns 1 when one was there.
ClassMethod Without(production As Ens.Config.Production) As %Boolean
{
	Set removed = 0
	For i = production.Items.Count():-1:1 {
		Set name = production.Items.GetAt(i).Name
		If (name = ..#SENDER) || (name = ..#PROCESS) || (name = ..#ANALYSIS) {
			Do production.Items.RemoveAt(i)
			Set removed = 1
		}
	}
	Quit removed
}

ClassMethod Production() As Ens.Config.Production
{
	Quit ##class(Ens.Config.Production).%OpenId($Parameter("Contrast.Stage.ProductLoop", "PRODUCTION"))
}

ClassMethod Save(production As Ens.Config.Production) As %Status
{
	Set sc = production.%Save()
	Set:$$$ISOK(sc) sc = production.SaveToClass()
	Set:$$$ISOK(sc) sc = ##class(Ens.Director).UpdateProduction()
	Quit sc
}

}
