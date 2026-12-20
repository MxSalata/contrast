/// <p><b>In short.</b> Proves the steps of <class>Contrast.Uninstall</class> and leaves the installed instance as it
/// found it. <code>scripts/checks/run.sh</code> runs each test method on the fixture its row of the id table names. It
/// never touches the instance's own web applications, roles, users, items, tasks, globals or KPIs (every object a
/// method removes is one it made under a test name), and it never runs the whole uninstall.</p>
/// Instance tests of <class>Contrast.Uninstall</class> that leave the installed instance as they found it: the names
/// the uninstall removes are the names the install makes; the ten steps run in their order, each line is written,
/// a failing step stops the run with one line of at most 200 characters and nothing after it runs; each removal takes
/// only what carries the marker, or what is ours by name, and a second removal finds nothing; packing and inspection
/// tasks are withdrawn and a decision task is left; a reserved quantity is put back only on a lot Contrast wrote, and
/// never while the mirror is off; the globals go with the install's own last; the analysis queue's interval is put
/// back from the value the install kept; a KPI of ours is removed and read back as gone; a flag is put back to false.
/// <p>Every object a method removes is one the method made itself under a test name, so the instance's own web
/// applications, roles, users, items, tasks, globals and KPIs are never touched. The whole uninstall, which removes
/// them, is proved on the package manager's route, not here: it would remove these tests too.
/// <method>TestTasks</method> sends its tasks through the small items <class>Contrast.Test.ProductCalls</class>
/// compiles, to workflow roles of its own, and removes them all afterwards.</p>
Class Contrast.Test.Uninstall Extends %UnitTest.TestCase
{

Parameter CID = "c-uninstall-test-0000000000000001";

/// The prefix of every object the tests make.
Parameter TESTNAME = "ContrastTestUninstall";

/// The steps of the uninstall, in the order the install's own documentation gives them.
Parameter ORDER = "StopItems,CloseIssues,WithdrawTasks,ClearMarks,RemoveKpis,RemoveScenario,RemoveItems,RemoveDashboard,RemoveSecurity,RemovePackage";

/// The ten steps are the class's, in their order, each a class method taking the four arguments of a step; the run
/// writes one line per step and then the line of what is left, with what a step left on it; a failing step writes
/// the stop line, ending with the one thing to do, and no later step runs; a step that throws stops the run the same
/// way.
Method TestSteps()
{
	Set u = "Contrast.Uninstall"
	Do $$$AssertEquals($Parameter(u, "STEPS"), ..#ORDER, "the ten steps in their order")
	Set steps = $ListFromString(..#ORDER)
	For i = 1:1:$ListLength(steps) {
		Set method = ##class(%Dictionary.CompiledMethod).%OpenId(u _ "||" _ $List(steps, i))
		If '$$$AssertTrue($IsObject(method) && method.ClassMethod, "step " _ i _ " is the class method " _ $List(steps, i)) Continue
		Do $$$AssertEquals($ListLength(method.FormalSpecParsed), 4, "which takes a step's four arguments")
	}

	Kill ^||ContrastTestUninstall
	Set sc = ##class(Contrast.Uninstall).RunSteps($ClassName(), $ListBuild("StepDone", "StepSkipped", "StepLeaves"), .lines)
	Do $$$AssertStatusOK(sc, "three steps that work run to the end")
	Do $$$AssertEquals(lines, 4, "a line for each step, then the last line")
	Do $$$AssertEquals($Get(lines(1)), "contrast uninstall step 1 of 3 done: 2 test things removed", "a step done says so")
	Do $$$AssertEquals($Get(lines(2)), "contrast uninstall step 2 of 3 skipped: no test thing", "a step that found nothing says skipped")
	Do $$$AssertEquals($Get(lines(4)), ##class(Contrast.Uninstall).LastLine(.left) _ "; a test thing the step had to leave", "the last line names what a step left")
	Do $$$AssertTrue($Get(lines(4)) [ "business data", "and the product's business data, which stays")
	Do $$$AssertEquals($Get(^||ContrastTestUninstall), "StepDone,StepSkipped,StepLeaves", "each step ran once, in order")

	Kill ^||ContrastTestUninstall
	Set sc = ##class(Contrast.Uninstall).RunSteps($ClassName(), $ListBuild("StepDone", "StepFails", "StepDone"), .lines)
	Do $$$AssertStatusNotOK(sc, "a failing step stops the run with an error")
	Do $$$AssertEquals(lines, 2, "after the failing step's line nothing is written")
	Do $$$AssertEquals($Get(^||ContrastTestUninstall), "StepDone,StepFails", "and no later step runs")
	Set stop = $Get(lines(2))
	Do $$$AssertEquals($Piece(stop, ": ", 1), "contrast uninstall stopped at step 2 of 3", "the stop line names the step")
	Do $$$AssertTrue(stop [ "the test thing could not be removed (a test failure)", "and what failed")
	Do $$$AssertEquals($Extract(stop, * - $Length(##class(Contrast.Uninstall).#AGAIN) + 1, *), ##class(Contrast.Uninstall).#AGAIN, "it ends with what to do")
	Do $$$AssertEquals($Length(stop, "zpm"), 2, "once")
	Do $$$AssertEquals(##class(Contrast.Uninstall).Text(sc), stop, "the error is the stop line")

	Kill ^||ContrastTestUninstall
	Set sc = ##class(Contrast.Uninstall).RunSteps($ClassName(), $ListBuild("StepThrows", "StepDone"), .lines)
	Do $$$AssertStatusNotOK(sc, "a step that throws stops the run")
	Do $$$AssertEquals(lines _ " " _ $Get(^||ContrastTestUninstall), "1 StepThrows", "with its stop line only")
	Do $$$AssertTrue($Get(lines(1)) [ "it met an error it did not expect (", "which says the error was not expected: " _ $Get(lines(1)))
	Do $$$AssertTrue($Length($Get(lines(1))) <= 200, "within 200 characters (" _ $Length($Get(lines(1))) _ ")")

	// Two decided shortages: step 2 closes their two issues and counts the two decision tasks that ended with them,
	// and step 9 leaves SuperUser's workflow user, which the last line names.
	Kill ^||ContrastTestUninstall
	Set sc = ##class(Contrast.Uninstall).RunSteps($ClassName(), $ListBuild("StepClosesTwo", "StepKeepsSuperUser"), .lines)
	Do $$$AssertStatusOK(sc, "the two steps run to the end")
	Do $$$AssertEquals($Get(lines(1)), "contrast uninstall step 1 of 2 done: 2 product issues closed, their 2 decision tasks ended", "the issues closed and their decision tasks ended, counted")
	Kill none
	Do $$$AssertEquals($Get(lines(3)), ##class(Contrast.Uninstall).LastLine(.none) _ "; the workflow user SuperUser, kept without its place in Contrast's roles", "the last line names SuperUser's workflow user as kept")
	Kill ^||ContrastTestUninstall
}

/// Step 2's count: a decision task that was open before its issue was closed counts as ended, whether the product ended
/// it as it closed the issue or the step ended it because the product left it open; a task already ended, or none,
/// does not count. The calls are this class's stand-ins: the product's issue calls, and the task's read and end.
Method TestEndedTasks()
{
	Set uid = "F9A7FCDF-0000-4000-8000-00000000AB01", open = $ListBuild($ListBuild(200, "", "open")), done = $ListBuild($ListBuild(200, ""))
	// The product ends the task as it closes the issue.
	Do ..IssueCase(open, done, "task-1", 1, 1)
	Set sc = ##class(Contrast.Uninstall).CloseOne(uid, "task-1", ..#CID, .didClose, .didEnd, .detail, $ClassName(), 5, $ClassName())
	Do $$$AssertStatusOK(sc, "the issue is closed (" _ $Get(detail) _ ")")
	Do $$$AssertEquals(didClose _ "/" _ didEnd, "1/1", "the issue closed and its task, ended by the product, counted")
	Do $$$AssertEquals(+$Get(^||ContrastTestUninstallTask("ends")), 0, "without ending it again")
	// The product leaves the task open: the step ends it.
	Do ..IssueCase(open, done, "task-2", 1, 0)
	Set sc = ##class(Contrast.Uninstall).CloseOne(uid, "task-2", ..#CID, .didClose, .didEnd, .detail, $ClassName(), 5, $ClassName())
	Do $$$AssertEquals(didClose _ "/" _ didEnd _ "/" _ +$Get(^||ContrastTestUninstallTask("ends")), "1/1/1", "the task left open is ended by the step and counted")
	// No task, or a task already ended: the issue alone.
	Do ..IssueCase(open, done, "", 0, 0)
	Set sc = ##class(Contrast.Uninstall).CloseOne(uid, "", ..#CID, .didClose, .didEnd, .detail, $ClassName(), 5, $ClassName())
	Do $$$AssertEquals(didClose _ "/" _ didEnd, "1/0", "an issue with no task: the issue alone")
	Do ..IssueCase(open, done, "task-3", 0, 0)
	Set sc = ##class(Contrast.Uninstall).CloseOne(uid, "task-3", ..#CID, .didClose, .didEnd, .detail, $ClassName(), 5, $ClassName())
	Do $$$AssertEquals(didClose _ "/" _ didEnd, "1/0", "a task already ended is not counted")
	// An issue already closed whose task is still open: the step ends the task, and counts it.
	Do ..IssueCase($ListBuild($ListBuild(200, "", "closed")), done, "task-4", 1, 0)
	Set sc = ##class(Contrast.Uninstall).CloseOne(uid, "task-4", ..#CID, .didClose, .didEnd, .detail, $ClassName(), 5, $ClassName())
	Do $$$AssertEquals(didClose _ "/" _ didEnd _ "/" _ +$Get(^||ContrastTestUninstallIssue("closes")), "0/1/0", "an issue already closed is not closed again, and its open task is ended")
	Kill ^||ContrastTestUninstallIssue, ^||ContrastTestUninstallTask

	// The step's words.
	For case = "2 2 2 product issues closed, their 2 decision tasks ended", "1 1 1 product issue closed, its decision task ended", "2 0 2 product issues closed", "2 1 2 product issues closed, 1 decision task ended", "0 2 2 decision tasks of closed issues ended" {
		Do $$$AssertEquals(##class(Contrast.Uninstall).ClosedDetail($Piece(case, " ", 1), $Piece(case, " ", 2)), $Piece(case, " ", 3, *), "closed " _ $Piece(case, " ", 1) _ ", ended " _ $Piece(case, " ", 2))
	}
}

/// Sets up one case of <method>TestEndedTasks</method>: the issue's read and close answers, its task, open or not, and
/// whether the product's close ends that task.
ClassMethod IssueCase(read As %List, close As %List, task As %String, taskOpen As %Boolean, closeEnds As %Boolean)
{
	Kill ^||ContrastTestUninstallIssue, ^||ContrastTestUninstallTask
	Set ^||ContrastTestUninstallIssue("read") = read, ^||ContrastTestUninstallIssue("close") = close
	Set:task'="" ^||ContrastTestUninstallTask(task) = taskOpen
	Set:closeEnds ^||ContrastTestUninstallIssue("ends") = task
}

/// The stand-in for <method>Contrast.Uninstall.TaskOpen</method> in <method>TestEndedTasks</method>.
ClassMethod TaskOpen(taskId As %String) As %Boolean
{
	Quit:taskId="" 0
	Quit +$Get(^||ContrastTestUninstallTask(taskId))
}

/// The stand-in for <method>Contrast.Uninstall.EndTask</method> in <method>TestEndedTasks</method>: ends the task and
/// counts it.
ClassMethod EndTask(taskId As %String) As %Status
{
	Set ^||ContrastTestUninstallTask(taskId) = 0, ^||ContrastTestUninstallTask("ends") = $Get(^||ContrastTestUninstallTask("ends")) + 1
	Quit $$$OK
}

/// A step of the run's test that closes two issues, each with its decision task ended.
ClassMethod StepClosesTwo(cid As %String, Output result As %String, Output detail As %String, ByRef left) As %Status
{
	Set result = "done", detail = ##class(Contrast.Uninstall).ClosedDetail(2, 2)
	Quit $$$OK
}

/// A step of the run's test that keeps SuperUser's workflow user, as step 9 does.
ClassMethod StepKeepsSuperUser(cid As %String, Output result As %String, Output detail As %String, ByRef left) As %Status
{
	Set left($Increment(left)) = ##class(Contrast.Uninstall).KeptUser("SuperUser")
	Set result = "done", detail = "4 roles removed"
	Quit $$$OK
}

/// A stop line is at most 200 characters, whatever the product said, and ends with one thing to do: when the product
/// did not answer, to run the uninstall again once it answers; otherwise, to put the fault right and run it again.
Method TestStopLines()
{
	Set u = "Contrast.Uninstall", uid = "F9A7FCDF-0000-4000-8000-0123456789AB"
	Set long = "", err = $$$ERROR($$$GeneralError, "The product did not answer GET scdata/v1/issues/" _ uid _ ": could not connect.")
	For i = 1:1:40 { Set long = long _ "word" _ i _ " " }
	Set cases = $ListBuild(
		$ListBuild("issue " _ uid _ " could not be read", 0, "0 the product did not answer: could not connect", "NOANSWER", "(no answer: could not connect)"),
		$ListBuild("issue " _ uid _ " could not be closed", 0, "0 the product did not answer: no answer within 15 s", "NOANSWER", "(no answer: none within 15 s)"),
		$ListBuild("the issues of KPI ContrastDecisionRequired could not be listed", 0, "", "NOANSWER", "(no answer: "),
		$ListBuild("the lot LOT-SUPPLIED-0000000001 could not be read", 500, "500 " _ long, "AGAIN", "(HTTP 500 word1 "),
		$ListBuild("KPI ContrastSupplierOnTimeRequested could not be removed", 0, "0 no call made: a product call never runs inside a transaction", "AGAIN", "(no call made: "))
	For i = 1:1:$ListLength(cases) {
		Set case = $List(cases, i)
		Set sc = ##class(Contrast.Uninstall).ProductFailed($List(case, 1), $List(case, 2), $List(case, 3), $Select(i = 3: err, 1: $$$OK), .detail)
		Do $$$AssertStatusNotOK(sc, "case " _ i _ " is an error")
		Do $$$AssertTrue(detail [ $List(case, 5), "case " _ i _ " says why: " _ detail)
		Set line = ##class(Contrast.Uninstall).StopLine(9, 9, detail), remedy = $Parameter(u, $List(case, 4))
		Do $$$AssertTrue($Length(line) <= 200, "case " _ i _ " is within 200 characters (" _ $Length(line) _ ")")
		Do $$$AssertEquals($Extract(line, * - $Length(remedy) + 1, *), remedy, "case " _ i _ " ends with " _ $List(case, 4))
		Do $$$AssertEquals($Length(line, "zpm"), 2, "and one remedy only")
	}
	Set sc = ##class(Contrast.Uninstall).Failed($$$ERROR($$$GeneralError, long), "the decision task 123456789 of a closed issue could not be ended", .detail)
	Set line = ##class(Contrast.Uninstall).StopLine(2, 9, detail)
	Do $$$AssertTrue($Length(line) <= 200, "a long status is cut to fit (" _ $Length(line) _ ")")
	Do $$$AssertTrue(line [ "(word1 ", "with its start kept")
	Set line = ##class(Contrast.Uninstall).StopLine(2, 9, $Translate($Justify("", 400), " ", "x"))
	Do $$$AssertEquals($Length(line), 200, "any detail at all is cut to fit")
	Do $$$AssertEquals($Extract(line, * - $Length(##class(Contrast.Uninstall).#AGAIN) + 1, *), ##class(Contrast.Uninstall).#AGAIN, "and still ends with what to do")
}

/// Step 9's stop line, when the file of generated passwords could not be deleted, names that file whole, on this
/// instance's own path and on a longer one, ends with the step's remedy and stays within 200 characters. A path in the
/// manager's folder too long for the line whole is named from that folder, and the line is not cut.
Method TestPasswordsLine()
{
	Set u = "Contrast.Uninstall", again = ##class(Contrast.Uninstall).#AGAIN
	Set here = ##class(%File).NormalizeDirectory("contrast", $SYSTEM.Util.ManagerDirectory()) _ "users.txt"
	For file = here, "/usr/irissys/mgr/contrast/users.txt", "/usr/irissys/instances/iris01/mgr/contrast/users.txt" {
		Set line = $ClassMethod(u, "StopLine", 9, 10, $ClassMethod(u, "PasswordsKept", file))
		Do $$$AssertEquals(line, "contrast uninstall stopped at step 9 of 10: Contrast's passwords file " _ file _ " could not be deleted; " _ again, "the file named whole: " _ file)
		Do $$$AssertTrue($Length(line) <= 200, "within 200 characters (" _ $Length(line) _ ")")
	}
	Set manager = "/usr/irissys/instances/production-instance-01/mgr/", file = manager _ "contrast/users.txt"
	Do $$$AssertEquals($Length(file), 68, "a longer path: " _ file)
	Set detail = $ClassMethod(u, "PasswordsKept", file, manager)
	Do $$$AssertEquals(detail, "Contrast's passwords file contrast/users.txt in this instance's manager folder could not be deleted", "named from the manager's folder")
	Set line = $ClassMethod(u, "StopLine", 9, 10, detail)
	Do $$$AssertEquals(line, "contrast uninstall stopped at step 9 of 10: " _ detail _ "; " _ again, "the line holds it uncut")
	Do $$$AssertTrue($Length(line) <= 200, "within 200 characters (" _ $Length(line) _ ")")
}

/// Step 9's removals, driven with names no object carries and a folder of the test's own: while the file of generated
/// passwords in that folder cannot be deleted (the folder read-only), they stop, the step's detail names the file whole
/// and the stop line carries it with the step's remedy; once it can be, the same removals take the file and its folder
/// and say so. The instance's own objects and its own passwords file are never touched.
Method TestPasswordsStop()
{
	Set u = "Contrast.Uninstall", none = $ListBuild(..#TESTNAME _ "None"), name = ..#TESTNAME _ "None"
	Set folder = ##class(%File).NormalizeDirectory("/tmp/" _ ..#TESTNAME _ $Job), file = folder _ "users.txt"
	Try {
		Do ##class(%File).RemoveDirectoryTree(folder)
		If '$$$AssertTrue(##class(%File).CreateDirectoryChain(folder), "the test's folder is made: " _ folder) Quit
		Set stream = ##class(%Stream.FileCharacter).%New(), sc = stream.LinkToFile(file)
		Do stream.Write("test")
		Set:$$$ISOK(sc) sc = stream.%Save()
		Kill stream
		If '$$$AssertStatusOK(sc, "with a file users.txt in it") Quit
		Do $$$AssertEquals($ZF(-100, "", "chmod", "555", folder), 0, "the folder made read-only")
		Set sc = $ClassMethod(u, "RemoveSecurityOf", none, none, none, none, none, name, name, folder, .result, .detail)
		Do $$$AssertStatusNotOK(sc, "the removals stop")
		Do $$$AssertTrue(##class(%File).Exists(file), "the file is still there")
		Do $$$AssertEquals(detail, "Contrast's passwords file " _ file _ " could not be deleted", "the step's detail names the file whole: " _ detail)
		Do $$$AssertEquals(##class(Contrast.Uninstall).Text(sc), detail, "and so does its error")
		Set line = $ClassMethod(u, "StopLine", 9, 10, detail)
		Do $$$AssertEquals(line, "contrast uninstall stopped at step 9 of 10: Contrast's passwords file " _ file _ " could not be deleted; " _ ##class(Contrast.Uninstall).#AGAIN, "the stop line: " _ line)
		Do $$$AssertEquals($ZF(-100, "", "chmod", "755", folder), 0, "the folder made writable")
		Set sc = $ClassMethod(u, "RemoveSecurityOf", none, none, none, none, none, name, name, folder, .result, .detail)
		Do $$$AssertStatusOK(sc, "the same removals pass")
		Do $$$AssertEquals(result _ ": " _ detail, "done: the file of generated passwords removed", "and say what they removed")
		Do $$$AssertNotTrue(##class(%File).Exists(file), "the file is gone")
		Do $$$AssertNotTrue(##class(%File).DirectoryExists(folder), "and its folder")
	} Catch ex {
		Do $$$AssertFailure("the test threw: " _ ex.DisplayString())
	}
	If ##class(%File).DirectoryExists(folder) {
		Do $ZF(-100, "", "chmod", "755", folder)
		Do ##class(%File).RemoveDirectoryTree(folder)
	}
}

/// Step 9's done line counts each kind in the singular or the plural, names the credential and the SSL configuration
/// apart, and stays within 80 characters on a full install.
Method TestSecurityDetail()
{
	Set u = "Contrast.Uninstall"
	Set full = $ClassMethod(u, "SecurityDetail", 3, 5, 4, 1, 1, 1)
	Do $$$AssertEquals(full, "3 web apps, 5 roles, 4 users, the credential and the SSL configuration removed", "a full install")
	Do $$$AssertTrue($Length(full) <= 80, "within 80 characters (" _ $Length(full) _ ")")
	Do $$$AssertEquals($ClassMethod(u, "SecurityDetail", 1, 1, 1, 0, 0, 0), "1 web app, 1 role and 1 user removed", "one of each, in the singular")
	Do $$$AssertEquals($ClassMethod(u, "SecurityDetail", 0, 0, 0, 1, 0, 1), "the credential removed", "the credential alone")
	Do $$$AssertEquals($ClassMethod(u, "SecurityDetail", 0, 0, 0, 0, 1, 0), "the SSL configuration removed", "the SSL configuration alone, not as a credential")
	Do $$$AssertEquals($ClassMethod(u, "SecurityDetail", 0, 0, 0, 0, 0, 1), "the file of generated passwords removed", "the passwords' file when nothing else went")
	Do $$$AssertEquals($ClassMethod(u, "SecurityDetail", 0, 0, 0, 0, 0, 0), "", "nothing")
}

/// The global walk finds every global that starts <code>^Contrast.</code>; the removal kills each it is given and the
/// one named last after all the others, also when the list does not hold it, and counts the list.
Method TestGlobals()
{
	Set a = "^Contrast.TestUninstallA", b = "^Contrast.TestUninstallB", z = "^Contrast.TestUninstallZ"
	Try {
		Set @a = 1, @b@(1, "x") = 2, @z = 3
		Set found = ##class(Contrast.Uninstall).Globals()
		Do $$$AssertTrue($ListFind(found, a) && $ListFind(found, b) && $ListFind(found, z), "the walk finds the test's three globals")
		Set p = 0, ours = 1
		While $ListNext(found, p, g) { Set:$Extract(g, 1, 10)'="^Contrast." ours = 0 }
		Do $$$AssertTrue(ours, "and only globals that start ^Contrast.")
		Do $$$AssertEquals(##class(Contrast.Uninstall).DropGlobals($ListBuild(z, a, b), z, .order), 3, "three globals counted")
		Do $$$AssertEquals($Data(@a) _ $Data(@b) _ $Data(@z), "000", "each is gone")
		Do $$$AssertEquals($ListToString(order), $ListToString($ListBuild(a, b, z)), "the one named last is killed last")
		Set @a = 1, @z = 3
		Do $$$AssertEquals(##class(Contrast.Uninstall).DropGlobals($ListBuild(a), z, .order), 1, "a list without the last")
		Do $$$AssertEquals($Data(@a) _ $Data(@z), "00", "still kills the last")
	} Catch ex {
		Do $$$AssertStatusOK(ex.AsStatus(), "the globals test ran to its end")
	}
	Kill @a, @b, @z
}

/// Open tasks of a packing role and of an inspection role, sent to workflow roles of the test's own: the packing task
/// and the inspection task are withdrawn, and read discarded and complete; a decision task in the inspection role is
/// left open and counted; a second pass withdraws nothing. Only the roles named are looked at.
Method TestTasks()
{
	Set packing = ..#TESTNAME _ "Packing", inspection = ..#TESTNAME _ "Inspection", roles = $ListBuild(packing, inspection)
	Set base = "t-uninstall-" _ $Job _ "/", (packTask, inspTask, decideTask) = ""
	Kill ^IRIS.Temp.ContrastProductCallsTest
	Try {
		If '$$$AssertStatusOK(##class(Contrast.Test.ProductCalls).CompileItems(), "setup: the sending items compile") Quit
		If '$$$AssertStatusOK(##class(Contrast.Test.ProductCalls).AddItems(), "setup: and join the production") Quit
		If '$$$AssertStatusOK(..AddRoleItems(roles), "setup: the test's workflow roles and their items") Quit
		Set packTask = ##class(Contrast.Test.ProductCalls).SendTask(base _ "pack", packing, "Started,Withdrawn", 0)
		Set inspTask = ##class(Contrast.Test.ProductCalls).SendTask(base _ "inspect", inspection, "Done,Withdrawn", 0)
		Set decideTask = ##class(Contrast.Test.ProductCalls).SendTask(base _ "decide", inspection, "Approve,Reject,Defer", 0)
		If '$$$AssertTrue((packTask '= "") && (inspTask '= "") && (decideTask '= ""), "setup: the three tasks are open (" _ packTask _ "," _ inspTask _ "," _ decideTask _ ")") Quit

		Do $$$AssertStatusOK(##class(Contrast.Uninstall).Withdraw(packing, inspection, roles, .withdrawn, .still, .detail), "the withdrawal (" _ detail _ ")")
		Do $$$AssertEquals(withdrawn, 2, "the packing and the inspection task are withdrawn")
		Do $$$AssertEquals(still, 1, "one decision task is left open")
		Do $$$AssertEquals(..TaskState(packTask), "Discarded 1", "the packing task reads discarded and complete")
		Do $$$AssertEquals(..TaskState(inspTask), "Discarded 1", "the inspection task reads discarded and complete")
		Do $$$AssertEquals($Piece(..TaskState(decideTask), " ", 2), 0, "the decision task is still open")
		Do $$$AssertStatusOK(##class(Contrast.Uninstall).Withdraw(packing, inspection, roles, .withdrawn, .still, .detail), "a second pass")
		Do $$$AssertEquals(withdrawn _ "/" _ still, "0/1", "withdraws nothing and finds the decision task")
		Do $$$AssertStatusOK(##class(Contrast.Uninstall).Withdraw(packing, inspection, $ListBuild("ContrastTestUninstallNone"), .withdrawn, .still, .detail), "a pass over another role")
		Do $$$AssertEquals(withdrawn _ "/" _ still, "0/0", "finds nothing of the test's")
	} Catch ex {
		Do $$$AssertStatusOK(ex.AsStatus(), "the tasks test ran to its end")
	}
	For task = packTask, inspTask, decideTask {
		Do:(task '= "")&&##class(Contrast.Uninstall).TaskOpen(task) ##class(Contrast.Product.Workflow).Cancel(task)
	}
	Do ..DropRoleItems(roles)
	Do ##class(Contrast.Test.ProductCalls).RemoveItems()
	For class = "SENDER", "PROCESS", "ANALYSIS" {
		Set name = $Parameter("Contrast.Test.ProductCalls", class)
		Do:##class(%Dictionary.ClassDefinition).%ExistsId(name) $System.OBJ.Delete(name, "-d")
	}
	Kill ^IRIS.Temp.ContrastProductCallsTest
}

/// A lot whose reserved quantity the test sets: while no reservation mirror hand-off of the base workspace was
/// delivered on it, it keeps its quantity; with one delivered but the mirror switched off for the installation, it
/// keeps it too; with the mirror on, it is written 0, and a second pass finds nothing. The lot, the hand-off row and
/// the switch are put back as they were.
Method TestReserved()
{
	Set rs = ##class(%SQL.Statement).%ExecDirect(, "SELECT TOP 1 uid FROM SC_Data.ProductInventory WHERE (quantityReserved IS NULL OR quantityReserved = 0) AND NOT (%EXACT(uid) %STARTSWITH 'contrast-') ORDER BY uid")
	If '$$$AssertTrue((rs.%SQLCODE >= 0) && rs.%Next(), "setup: a supplied lot with nothing reserved") Quit
	Set lot = rs.%Get("uid"), node = $Name(^Contrast.Config("reservationMirrorOff"))
	Set had = $Data(@node, kept) # 2, handoff = "", first = "", original = ""
	Try {
		Set sc = ##class(Contrast.Product.Inventory).Read(lot, ..#CID, .httpStatus, .message, .first)
		If '$$$AssertTrue($$$ISOK(sc) && (httpStatus = 200) && $IsObject(first), "setup: the lot " _ lot _ " reads") Quit
		Set original = first.%ToJSON()
		Set sc = ##class(Contrast.Product.Inventory).SetReserved(lot, 5, first, ..#CID, .httpStatus, .message, .readBack)
		If '$$$AssertTrue($$$ISOK(sc) && $IsObject(readBack) && (+readBack.%Get("quantityReserved") = 5), "setup: the test reserves 5 on it (" _ message _ ")") Quit

		Set @node = 0
		Do $$$AssertStatusOK(##class(Contrast.Uninstall).ReservedOff($ListBuild(lot), ..#CID, .count, .detail), "with no hand-off on the lot (" _ detail _ ")")
		Do $$$AssertEquals(count _ "/" _ ..Reserved(lot), "0/5", "a lot Contrast never wrote keeps its reserved quantity")

		Set handoff = ..DeliveredMirror(lot)
		If '$$$AssertTrue(handoff '= "", "setup: a delivered mirror hand-off on the lot") Quit
		Set @node = 1
		Do $$$AssertStatusOK(##class(Contrast.Uninstall).ReservedOff($ListBuild(lot), ..#CID, .count, .detail), "with the mirror off")
		Do $$$AssertEquals(count _ "/" _ ..Reserved(lot), "0/5", "nothing is written while the mirror is off for the installation")

		Set @node = 0
		Do $$$AssertStatusOK(##class(Contrast.Uninstall).ReservedOff($ListBuild(lot), ..#CID, .count, .detail), "with the mirror on (" _ detail _ ")")
		Do $$$AssertEquals(count _ "/" _ ..Reserved(lot), "1/0", "a lot Contrast wrote is written 0")
		Do $$$AssertStatusOK(##class(Contrast.Uninstall).ReservedOff($ListBuild(lot), ..#CID, .count, .detail), "a second pass")
		Do $$$AssertEquals(count, 0, "finds nothing")
	} Catch ex {
		Do $$$AssertStatusOK(ex.AsStatus(), "the reserved test ran to its end")
	}
	Do:handoff'="" ##class(Contrast.Data.Handoff).KeyIdxDelete("base", handoff)
	If had { Set @node = kept } Else { Kill @node }
	If original '= "" {
		Set first = {}.%FromJSON(original)
		Do:..Reserved(lot)'=+first.%Get("quantityReserved") ##class(Contrast.Product.Inventory).Write(lot, first, ..#CID, .httpStatus, .message)
		Do $$$AssertEquals(..Reserved(lot), +first.%Get("quantityReserved"), "the lot is put back as it was")
	}
}

/// A lot Contrast added to the product for a recorded receipt is deleted by the step that puts the product's lots
/// back, and counted; the lot is deleted while it holds a reserved quantity; a lot with the same prefix that no
/// delivered hand-off of ours wrote is left, and a second pass finds nothing; no supplied lot is touched.
Method TestReceivedLots()
{
	Set ours = "contrast-t-uninstall-"_$Job_"-PART001", other = "contrast-t-uninstall-"_$Job_"-PART002", handoff = ""
	Try {
		For uid = ours, other {
			Set lot = {"uid": (uid), "productId": "PART001", "siteLocationId": (##class(Contrast.Setup).Setting("CONTRAST_LOCATION_ID")), "quantity": 5, "expirationDate": "2028-12-31T00:00:00Z", "quantityReserved": 2}
			Set sc = ##class(Contrast.Product.Inventory).Create(lot, ..#CID, .httpStatus, .message, .created)
			If '$$$AssertTrue($$$ISOK(sc) && (httpStatus >= 200) && (httpStatus <= 299), "setup: the product holds the test's lot "_uid_" ("_httpStatus_" "_message_")") Quit
		}
		Set handoff = ..DeliveredMirror(ours)
		If '$$$AssertTrue(handoff '= "", "setup: a delivered hand-off on the lot") Quit
		&sql(UPDATE Contrast_Data.Handoff SET kind = 'receipt_mirror' WHERE workspaceId = 'base' AND id = :handoff)
		Set supplied = ##class(Contrast.Test.Release).Value("SELECT COUNT(*) FROM SC_Data.ProductInventory WHERE NOT (%EXACT(uid) %STARTSWITH 'contrast-')")
		Do $$$AssertStatusOK(##class(Contrast.Uninstall).ReceivedOff(..#CID, .count, .detail), "the received lots are deleted ("_detail_")")
		Do $$$AssertEquals(count, 1, "one lot, the one a hand-off of ours wrote, is counted")
		Do $$$AssertEquals(..Reserved(ours)_" "_..Reserved(other), "-1 2", "it is gone from the product's table, reserved or not, and the other lot is left")
		Do $$$AssertEquals(##class(Contrast.Test.Release).Value("SELECT COUNT(*) FROM SC_Data.ProductInventory WHERE NOT (%EXACT(uid) %STARTSWITH 'contrast-')"), supplied, "no supplied lot is touched")
		Do $$$AssertStatusOK(##class(Contrast.Uninstall).ReceivedOff(..#CID, .count, .detail), "a second pass")
		Do $$$AssertEquals(count, 0, "finds nothing")
	} Catch ex {
		Do $$$AssertStatusOK(ex.AsStatus(), "the received lots' test ran to its end")
	}
	Do:handoff'="" ##class(Contrast.Data.Handoff).KeyIdxDelete("base", handoff)
	For uid = ours, other Do ##class(Contrast.Product.Inventory).Delete(uid, ..#CID, .httpStatus, .message)
}

/// A step of the run's test that does its work.
ClassMethod StepDone(cid As %String, Output result As %String, Output detail As %String, ByRef left) As %Status
{
	Set ^||ContrastTestUninstall = $Select($Get(^||ContrastTestUninstall) = "": "", 1: ^||ContrastTestUninstall _ ",") _ "StepDone"
	Set result = "done", detail = "2 test things removed"
	Quit $$$OK
}

/// A step of the run's test that finds nothing to do.
ClassMethod StepSkipped(cid As %String, Output result As %String, Output detail As %String, ByRef left) As %Status
{
	Set ^||ContrastTestUninstall = ^||ContrastTestUninstall _ ",StepSkipped"
	Set result = "skipped", detail = "no test thing"
	Quit $$$OK
}

/// A step of the run's test that has to leave something, for the last line.
ClassMethod StepLeaves(cid As %String, Output result As %String, Output detail As %String, ByRef left) As %Status
{
	Set ^||ContrastTestUninstall = ^||ContrastTestUninstall _ ",StepLeaves"
	Set left($Increment(left)) = "a test thing the step had to leave"
	Set result = "done", detail = "1 test thing removed"
	Quit $$$OK
}

/// A step of the run's test that fails.
ClassMethod StepFails(cid As %String, Output result As %String, Output detail As %String, ByRef left) As %Status
{
	Set ^||ContrastTestUninstall = ^||ContrastTestUninstall _ ",StepFails"
	Quit ##class(Contrast.Uninstall).Failed($$$ERROR($$$GeneralError, "a test failure"), "the test thing could not be removed", .detail)
}

/// A step of the run's test that throws an error.
ClassMethod StepThrows(cid As %String, Output result As %String, Output detail As %String, ByRef left) As %Status
{
	Set ^||ContrastTestUninstall = "StepThrows"
	Set x = 1 / 0
	Quit $$$OK
}

/// Makes a workflow role for each name of <var>roles</var>, and an enabled workflow operation of the same name in the
/// product's production, which its tasks are sent to.
ClassMethod AddRoleItems(roles As %List) As %Status
{
	Set production = ##class(Contrast.Uninstall).Production()
	Quit:'$IsObject(production) $$$ERROR($$$GeneralError, "the product's production does not open")
	For i = 1:1:$ListLength(roles) {
		Set role = $List(roles, i)
		Do:'##class(EnsLib.Workflow.RoleDefinition).%ExistsId(role) ##class(EnsLib.Workflow.RoleDefinition).CreateRole(role)
		Continue:..Has(production, role)
		Set item = ##class(Ens.Config.Item).%New()
		Set item.Name = role, item.ClassName = "EnsLib.Workflow.Operation", item.PoolSize = 1, item.Enabled = 1
		Set item.Comment = "a test item of the uninstall's tests"
		Do production.Items.Insert(item)
	}
	Quit ##class(Contrast.Uninstall).Commit(production, .detail, "the test's workflow operations could not be added")
}

/// Removes the items and the workflow roles <method>AddRoleItems</method> made.
ClassMethod DropRoleItems(roles As %List)
{
	Set production = ##class(Contrast.Uninstall).Production()
	If $IsObject(production) {
		For i = production.Items.Count():-1:1 {
			Set item = production.Items.GetAt(i)
			Do:$ListFind(roles, item.Name) production.RemoveItem(item)
		}
		Do ##class(Contrast.Uninstall).Commit(production, .detail, "the test's workflow operations could not be removed")
	}
	For i = 1:1:$ListLength(roles) {
		Set role = $List(roles, i)
		Continue:'##class(EnsLib.Workflow.RoleDefinition).%ExistsId(role)
		Do ##class(Contrast.Uninstall).DropMemberships("RoleName", role)
		Do ##class(EnsLib.Workflow.RoleDefinition).%DeleteId(role)
	}
}

/// A workflow task's status and whether it is complete, such as <code>Discarded 1</code>.
ClassMethod TaskState(task As %String) As %String
{
	Set response = ##class(EnsLib.Workflow.TaskResponse).%OpenId(task, 0)
	Quit:'$IsObject(response) "missing"
	Quit response.%Status _ " " _ +response.%TaskStatus.IsComplete
}

/// The reserved quantity of lot <var>uid</var> as SQL reads it: 0 for no value.
ClassMethod Reserved(uid As %String) As %Integer
{
	Set rs = ##class(%SQL.Statement).%ExecDirect(, "SELECT quantityReserved AS q FROM SC_Data.ProductInventory WHERE uid = ?", uid)
	Quit:'rs.%Next() -1
	Quit +rs.%Get("q")
}

/// Writes a delivered reservation mirror hand-off of the base workspace on lot <var>lot</var>, as the worker leaves
/// one, and returns its id, or "" when it could not be saved.
ClassMethod DeliveredMirror(lot As %String) As %String
{
	Set workspace = ##class(Contrast.Data.Workspace).KeyIdxOpen("base")
	Quit:'$IsObject(workspace) ""
	Set now = $ZDateTime($ZTimeStamp, 3, 1, 0), id = "ho-test-uninstall-" _ $Job
	Do:##class(Contrast.Data.Handoff).KeyIdxExists("base", id) ##class(Contrast.Data.Handoff).KeyIdxDelete("base", id)
	Set row = ##class(Contrast.Data.Handoff).%New()
	Set row.workspaceId = "base", row.generation = workspace.generation, row.targetGeneration = workspace.generation
	Set row.id = id, row.kind = "reservation_mirror", row.state = "delivered", row.objectType = "product_lot", row.objectId = lot
	Set row.payload = "{}", row.attempts = 1, row.nextAttemptAt = now, row.firstAttemptAt = now, row.deliveredAt = now
	Set row.createdAt = now, row.correlationId = ..#CID, row.productRef = lot
	Quit $Select($$$ISOK(row.%Save()): id, 1: "")
}

/// The uninstall's names are the install's, with the report account's role and user: roles, users, workflow roles and members, web applications, the
/// credential, the marker, the production and the analysis queue, the cubes, the dashboard's folder, the issue KPIs
/// and the packing role. Every production item the install adds carries the marker, so every one is removed.
Method TestNames()
{
	Set u = "Contrast.Uninstall"
	Do ##class(Contrast.Stage.Code).RoleTable(.roles, .users)
	Set report = "Contrast.Report.Account"
	Do $$$AssertEquals($Parameter(u, "ROLES"), ..Keys(.roles)_","_$Parameter(report, "ROLE"), "the IRIS roles: the install's, then the report account's")
	Do $$$AssertEquals($Parameter(u, "USERS"), ..SortedAs(..Keys(.users), $Piece($Parameter(u, "USERS"), ",", 1, *-1))_","_$Parameter(report, "USER"), "the IRIS users: the install's, then the report account's")
	Do ##class(Contrast.Stage.Code).WorkflowTable(.members)
	Do $$$AssertEquals(..Sorted($Parameter(u, "WORKFLOWROLES")), ..Keys(.members), "the workflow roles")
	Set all = "", role = ""
	For {
		Set role = $Order(members(role), 1, list)
		Quit:role=""
		Set p = 0
		While $ListNext(list, p, user) { Set:'$ListFind(all, user) all = all _ $ListBuild(user) }
	}
	Do $$$AssertEquals(..Sorted($Parameter(u, "WORKFLOWUSERS")), ..Sorted($ListToString(all)), "the workflow users")
	Set apps = $Parameter("Contrast.Stage.Code", "WEBAPP") _ "," _ $Parameter("Contrast.Stage.Code", "APIAPP") _ "," _ $Parameter("Contrast.Stage.Code", "BIAPP")
	Do $$$AssertEquals($Parameter(u, "WEBAPPS"), apps, "the web applications")
	Do $$$AssertEquals($Parameter(u, "CREDENTIAL"), $Parameter("Contrast.Stage.Code", "CREDENTIAL"), "the credential")
	Do $$$AssertEquals($Parameter(u, "MARKER"), $Parameter("Contrast.Stage.Code", "MARKER"), "the marker of the install's objects")
	Do $$$AssertEquals($Parameter(u, "MARKER"), $Parameter("Contrast.Stage.ProductLoop", "MARKER"), "the marker of the install's items")
	Do $$$AssertEquals($Parameter(u, "PRODUCTION"), $Parameter("Contrast.Stage.ProductLoop", "PRODUCTION"), "the production")
	Do $$$AssertEquals($Parameter(u, "QUEUEITEM"), $Parameter("Contrast.Stage.ProductLoop", "QUEUEITEM"), "the analysis queue")
	Set cubes = "", spec = $Parameter("Contrast.BI.Dashboard", "CUBES")
	For i = 1:1:$Length(spec, ",") { Set cubes = cubes _ $ListBuild($Piece($Piece(spec, ",", i), ":")) }
	Do $$$AssertEquals(..Sorted($Parameter(u, "CUBES")), ..Sorted($ListToString(cubes)), "the cubes")
	Do $$$AssertEquals($Parameter(u, "FOLDER"), $Piece($Parameter("Contrast.BI.Dashboard", "DASHBOARD"), "/"), "the dashboard's folder")
	Do $$$AssertEquals($Parameter(u, "ISSUEKPIS"), ##class(Contrast.Product.Kpi).#DECISIONKPI _ "," _ ##class(Contrast.Product.Kpi).#DAMPKPI, "the issue KPIs")
	Do $$$AssertEquals($Parameter(u, "PACKINGROLE"), $Parameter("Contrast.Product.Workflow", "PACKINGROLE"), "the packing role")
	Do ##class(Contrast.Stage.ProductLoop).ItemTable(.items)
	For n = 1:1:items {
		Do $$$AssertTrue(##class(Contrast.Uninstall).Marked($List(items(n), 4)), "the item " _ $List(items(n), 1) _ " carries the marker")
	}
	Set kpis = ##class(Contrast.Product.Kpi).All()
	Do $$$AssertEquals($ListToString(##class(Contrast.Uninstall).OurKpis(kpis)), $ListToString(kpis), "every KPI of ours is taken as ours")
}

/// Web applications, IRIS roles and IRIS users: of two the test makes under each kind, only the one whose own field
/// carries the marker is removed, and a second removal finds nothing.
Method TestSecurity()
{
	Set app = "/contrasttestuninstall", other = "/contrasttestuninstallother"
	Set role = ..#TESTNAME _ "Role", otherRole = ..#TESTNAME _ "Other"
	Set user = "contrast_testuninstall", otherUser = "contrast_testuninstallother"
	Try {
		Do ..MakeSecurity(app, other, role, otherRole, user, otherUser)
		Do $$$AssertStatusOK(##class(Contrast.Uninstall).RemoveApps($ListBuild(app, other), .count), "the web applications' removal")
		Do $$$AssertEquals(count, 1, "one web application removed")
		Do $$$AssertEquals(..Exists("Security.Applications", app) _ ..Exists("Security.Applications", other), "01", "the marked one is gone, the other stays")
		Do $$$AssertStatusOK(##class(Contrast.Uninstall).RemoveApps($ListBuild(app, other), .count), "a second removal")
		Do $$$AssertEquals(count, 0, "finds nothing")

		Do $$$AssertStatusOK(##class(Contrast.Uninstall).RemoveRoles($ListBuild(role, otherRole), .count), "the roles' removal")
		Do $$$AssertEquals(count, 1, "one role removed")
		Do $$$AssertEquals(..Exists("Security.Roles", role) _ ..Exists("Security.Roles", otherRole), "01", "the marked one is gone, the other stays")
		Do $$$AssertStatusOK(##class(Contrast.Uninstall).RemoveRoles($ListBuild(role, otherRole), .count), "a second removal")
		Do $$$AssertEquals(count, 0, "finds nothing")

		Do $$$AssertTrue(##class(Contrast.Uninstall).UserMarked(user), "a user whose comment carries the marker is ours")
		Do $$$AssertNotTrue(##class(Contrast.Uninstall).UserMarked(otherUser), "a user whose comment does not is not")
		Do $$$AssertStatusOK(##class(Contrast.Uninstall).RemoveUsers($ListBuild(user, otherUser), .count), "the users' removal")
		Do $$$AssertEquals(count, 1, "one user removed")
		Do $$$AssertEquals(..Exists("Security.Users", user) _ ..Exists("Security.Users", otherUser), "01", "the marked one is gone, the other stays")
		Do $$$AssertStatusOK(##class(Contrast.Uninstall).RemoveUsers($ListBuild(user, otherUser), .count), "a second removal")
		Do $$$AssertEquals(count, 0, "finds nothing")
	} Catch ex {
		Do $$$AssertStatusOK(ex.AsStatus(), "the security test ran to its end")
	}
	Do ..DropSecurity(app, other, role, otherRole, user, otherUser)
}

/// Workflow roles and users: a workflow user is removed only when the IRIS user of the same name carries the marker;
/// the workflow role goes by its name, with every membership in it; a second removal finds nothing.
Method TestWorkflow()
{
	Set role = ..#TESTNAME _ "Flow", user = "contrast_testuninstall", otherUser = "contrast_testuninstallother"
	Try {
		Do ..MakeSecurity("", "", "", "", user, otherUser)
		For name = user, otherUser {
			Do:'##class(EnsLib.Workflow.UserDefinition).%ExistsId(name) ##class(EnsLib.Workflow.UserDefinition).CreateUser(name, name)
		}
		Do:'##class(EnsLib.Workflow.RoleDefinition).%ExistsId(role) ##class(EnsLib.Workflow.RoleDefinition).CreateRole(role)
		For name = user, otherUser {
			Do ##class(EnsLib.Workflow.RoleDefinition).AddUserToRole(role, name)
		}
		Do $$$AssertTrue(##class(EnsLib.Workflow.RoleMembership).%ExistsId(role _ "||" _ otherUser), "the test's role holds both users")
		Do $$$AssertStatusOK(##class(Contrast.Uninstall).RemoveWorkflow($ListBuild(role), $ListBuild(user, otherUser), .count, , .kept), "the workflow removal")
		Do $$$AssertEquals(count, 2, "the marked user's workflow user and the role removed")
		Do $$$AssertEquals($ListToString(kept), otherUser, "the other, which was in the role, is named as kept")
		Do $$$AssertNotTrue(##class(EnsLib.Workflow.UserDefinition).%ExistsId(user), "the marked user's workflow user is gone")
		Do $$$AssertTrue(##class(EnsLib.Workflow.UserDefinition).%ExistsId(otherUser), "the other's stays")
		Do $$$AssertNotTrue(##class(EnsLib.Workflow.RoleDefinition).%ExistsId(role), "the role is gone")
		Do $$$AssertNotTrue(##class(EnsLib.Workflow.RoleMembership).%ExistsId(role _ "||" _ otherUser), "with every membership in it")
		Do $$$AssertStatusOK(##class(Contrast.Uninstall).RemoveWorkflow($ListBuild(role), $ListBuild(user, otherUser), .count, , .kept), "a second removal")
		Do $$$AssertEquals(count, 0, "finds nothing")
		Do $$$AssertEquals(kept, "", "and names nobody as kept, since no role of ours holds the other now")
	} Catch ex {
		Do $$$AssertStatusOK(ex.AsStatus(), "the workflow test ran to its end")
	}
	Do ##class(EnsLib.Workflow.RoleDefinition).%DeleteId(role)
	For name = user, otherUser { Do ##class(EnsLib.Workflow.UserDefinition).%DeleteId(name) }
	Do ..DropSecurity("", "", "", "", user, otherUser)
}

/// The credential and a client SSL configuration go by name, and a second removal finds nothing.
Method TestByName()
{
	Set credential = ..#TESTNAME _ "Credential", ssl = ..#TESTNAME _ ".SSL"
	Try {
		Do $$$AssertStatusOK(##class(Ens.Config.Credentials).SetCredential(credential, "nobody", ##class(Contrast.Uninstall).Cid(), 1), "the test's credential is made")
		Do $$$AssertStatusOK(##class(Contrast.Uninstall).RemoveCredential(credential, .count), "the credential's removal")
		Do $$$AssertEquals(count, 1, "removes it")
		Do $$$AssertNotTrue(##class(Ens.Config.Credentials).%ExistsId(credential), "it is gone")
		Do $$$AssertStatusOK(##class(Contrast.Uninstall).RemoveCredential(credential, .count), "a second removal")
		Do $$$AssertEquals(count, 0, "finds nothing")

		Do $$$AssertStatusOK(..MakeSSL(ssl), "the test's client SSL configuration is made")
		Do $$$AssertStatusOK(##class(Contrast.Uninstall).RemoveSSL(ssl, .count), "the SSL configuration's removal")
		Do $$$AssertEquals(count, 1, "removes it")
		Do $$$AssertEquals(..Exists("Security.SSLConfigs", ssl), 0, "it is gone")
		Do $$$AssertStatusOK(##class(Contrast.Uninstall).RemoveSSL(ssl, .count), "a second removal")
		Do $$$AssertEquals(count, 0, "finds nothing")
	} Catch ex {
		Do $$$AssertStatusOK(ex.AsStatus(), "the test by name ran to its end")
	}
	Do ##class(Ens.Config.Credentials).%DeleteId(credential)
	Do ..DropSSL(ssl)
}

/// Production items: of two disabled items the test adds, only the one whose comment carries the marker is removed,
/// and a second removal finds nothing.
Method TestItems()
{
	Set ours = ..#TESTNAME _ "Item", other = ..#TESTNAME _ "Other"
	Try {
		Set production = ##class(Contrast.Uninstall).Production()
		If '$$$AssertTrue($IsObject(production), "the product's production exists") Quit
		For name = ours, other {
			Set item = ##class(Ens.Config.Item).%New()
			Set item.Name = name, item.ClassName = "EnsLib.Workflow.Operation", item.PoolSize = 1, item.Enabled = 0
			Set item.Comment = $Select(name = ours: "Contrast: a test item of the uninstall's tests", 1: "a test item of the uninstall's tests")
			Do production.Items.Insert(item)
		}
		If '$$$AssertStatusOK(##class(Contrast.Uninstall).Commit(production, .detail, "the test's items could not be added"), "the test's two items are added") Quit
		Set production = ##class(Contrast.Uninstall).Production()
		Do $$$AssertEquals(##class(Contrast.Uninstall).DropItems(production, $ListBuild(ours, other)), 1, "one item removed")
		Do $$$AssertStatusOK(##class(Contrast.Uninstall).Commit(production, .detail, "the test's item could not be removed"), "the production is saved")
		Set production = ##class(Contrast.Uninstall).Production()
		Do $$$AssertEquals(..Has(production, ours) _ ..Has(production, other), "01", "the marked item is gone, the other stays")
		Do $$$AssertEquals(##class(Contrast.Uninstall).DropItems(production, $ListBuild(ours, other)), 0, "a second removal finds nothing")
	} Catch ex {
		Do $$$AssertStatusOK(ex.AsStatus(), "the items test ran to its end")
	}
	Set production = ##class(Contrast.Uninstall).Production()
	For i = production.Items.Count():-1:1 {
		Set item = production.Items.GetAt(i)
		Do:(item.Name = ours)||(item.Name = other) production.RemoveItem(item)
	}
	Do $$$AssertStatusOK(##class(Contrast.Uninstall).Commit(production, .detail, "the test's items could not be removed"), "the test's items are removed again")
}

/// The analysis queue's interval is put back to the value the install kept, read from the branch it keeps it in; an
/// interval that already reads that value, and an install that kept none, change nothing. Nothing is saved.
Method TestInterval()
{
	Set node = $Name(^Contrast.Install("changes", ##class(Contrast.Uninstall).#QUEUEITEM, "CallInterval"))
	Set had = $Data(@node, kept) # 2
	Try {
		Set production = ##class(Contrast.Uninstall).Production()
		Set now = ..Interval(production)
		If '$$$AssertTrue(now '= "", "the queue holds an interval (" _ now _ ")") Quit
		Set @node = now + 7
		Do $$$AssertTrue(##class(Contrast.Uninstall).PutIntervalBack(production, .interval), "a kept value that differs is put back")
		Do $$$AssertEquals(interval, now + 7, "the value put back is the one kept")
		Do $$$AssertEquals(..Interval(production), now + 7, "and the item reads it")
		Do $$$AssertNotTrue(##class(Contrast.Uninstall).PutIntervalBack(production, .interval), "again, it changes nothing")
		Kill @node
		Do $$$AssertNotTrue(##class(Contrast.Uninstall).PutIntervalBack(production, .interval), "with no value kept, nothing changes")
	} Catch ex {
		Do $$$AssertStatusOK(ex.AsStatus(), "the interval test ran to its end")
	}
	If had { Set @node = kept } Else { Kill @node }
}

/// A KPI of ours is removed and read back as gone, and a second removal finds it gone; only names that start
/// <code>Contrast</code> are ours.
Method TestKpis()
{
	Set kpi = ..#TESTNAME
	Do $$$AssertEquals($ListToString(##class(Contrast.Uninstall).OurKpis($ListBuild("ContrastA", "Other", "contrastLower", "ContrastB"))), "ContrastA,ContrastB", "only names starting Contrast are ours")
	Try {
		If '$$$AssertStatusOK(##class(Contrast.Product.Kpi).FileDefinition("ContrastSupplierOnTimeRequested", .definition), "a file of ours to copy") Quit
		Do definition.%Set("name", kpi)
		Do ##class(Contrast.Product.Kpi).PostDefinition(definition, ..#CID, .httpStatus, .message)
		If '$$$AssertEquals(httpStatus, 200, "the test's KPI posts (" _ message _ ")") Quit
		Do $$$AssertStatusOK(##class(Contrast.Uninstall).RemoveNamed($ListBuild(kpi), ..#CID, .removed, .refused, .detail), "the removal")
		Do $$$AssertEquals(removed, 1, "removes it")
		Do $$$AssertEquals(refused, "", "and none is refused")
		Do $$$AssertNotTrue(##class(Contrast.Product.Kpi).IsPosted(kpi, ..#CID), "it is no longer posted")
		Do $$$AssertStatusOK(##class(Contrast.Uninstall).RemoveNamed($ListBuild(kpi), ..#CID, .removed, .refused, .detail), "a second removal")
		Do $$$AssertEquals(removed _ "/" _ refused, "1/", "reads it as gone")
	} Catch ex {
		Do $$$AssertStatusOK(ex.AsStatus(), "the KPI test ran to its end")
	}
	Do:##class(Contrast.Product.Kpi).IsPosted(kpi) ##class(Contrast.Product.Kpi).DeleteDefinition(kpi, ..#CID, .httpStatus, .message)
}

/// A location's humidity flag set true is written false through the product's API, and a second pass finds nothing.
/// Only the test's location is looked at, so no other record changes.
Method TestFlags()
{
	Set rs = ##class(%SQL.Statement).%ExecDirect(, "SELECT TOP 1 uid FROM SC_Data.Location WHERE contrastHumidityAlert IS NULL OR contrastHumidityAlert = 0 ORDER BY uid")
	If '$$$AssertTrue((rs.%SQLCODE >= 0) && rs.%Next(), "a location whose flag is not set") Quit
	Set uid = rs.%Get("uid")
	Try {
		Do ##class(Contrast.Product.Attributes).SetFlag("locations", uid, "contrastHumidityAlert", 1, ..#CID, .httpStatus, .message)
		If '$$$AssertEquals(message, "", "the test sets the flag of " _ uid) Quit
		Do $$$AssertEquals(..Flag(uid), 1, "the flag reads true")
		Do $$$AssertStatusOK(##class(Contrast.Uninstall).FlagsOff($ListBuild(uid), ..#CID, .count, .detail), "the flags are put back (" _ detail _ ")")
		Do $$$AssertEquals(count, 1, "one flag written")
		Do $$$AssertEquals(..Flag(uid), 0, "the flag reads false")
		Do $$$AssertStatusOK(##class(Contrast.Uninstall).FlagsOff($ListBuild(uid), ..#CID, .count, .detail), "a second pass")
		Do $$$AssertEquals(count, 0, "finds nothing")
	} Catch ex {
		Do $$$AssertStatusOK(ex.AsStatus(), "the flags test ran to its end")
	}
	Do:..Flag(uid) ##class(Contrast.Product.Attributes).SetFlag("locations", uid, "contrastHumidityAlert", 0, ..#CID, .httpStatus, .message)
}

/// The words of the uninstall: an inspection task is told by its two actions; the last line names what is always
/// left, then each thing a step had to leave; the package manager lists the module on an installed instance, so the
/// last line does not ask for this class to be deleted by hand.
Method TestWords()
{
	Do $$$AssertTrue(##class(Contrast.Uninstall).IsInspection("Done,Withdrawn"), "Done and Withdrawn is an inspection task")
	Do $$$AssertTrue(##class(Contrast.Uninstall).IsInspection("Withdrawn,Done"), "in either order")
	Do $$$AssertNotTrue(##class(Contrast.Uninstall).IsInspection("Started,Withdrawn"), "a packing task is not")
	Do $$$AssertNotTrue(##class(Contrast.Uninstall).IsInspection("A,B,Done,Withdrawn"), "nor a decision task")
	Set u = "Contrast.Uninstall", pr = $Parameter(u, "PACKINGROLE"), ir = $Parameter(u, "INSPECTIONROLE")
	Do $$$AssertTrue(##class(Contrast.Uninstall).Withdrawable("ContrastPacking", "Started,Withdrawn", pr, ir), "a packing task of ours is withdrawn")
	Do $$$AssertTrue(##class(Contrast.Uninstall).Withdrawable("ContrastInspection", "Done,Withdrawn", pr, ir), "so is an inspection task of ours")
	Do $$$AssertNotTrue(##class(Contrast.Uninstall).Withdrawable("ContrastInspection", "Approve,Reject,Defer", pr, ir), "a damp spell's decision task is not")
	Do $$$AssertNotTrue(##class(Contrast.Uninstall).Withdrawable("ContrastDecisions", "Done,Withdrawn", pr, ir), "nor a task of the decision role")
	Set refused = ##class(Contrast.Uninstall).Refused("ContrastSupplierOnTimeRequested", "403 " _ $Translate($Justify("", 200), " ", "x"))
	Do $$$AssertTrue(refused [ "KPI ContrastSupplierOnTimeRequested, whose removal the product refused (403 x", "a refused KPI is named with the product's words")
	Do $$$AssertTrue(refused [ "): remove it in the product's KPI settings", "and what to do")
	Do $$$AssertEquals($Length(refused), $Length(##class(Contrast.Uninstall).Refused("ContrastSupplierOnTimeRequested", "")) + 60, "the product's words cut to 60 characters")
	Set line = ##class(Contrast.Uninstall).LastLine()
	Do $$$AssertTrue(line [ "contrastDecisionRequired", "the last line names the decision flag")
	Do $$$AssertTrue(line [ "contrastHumidityAlert", "and the humidity flag")
	Set left(1) = "KPI ContrastX, whose removal the product refused", left(2) = "the class Contrast.Uninstall"
	Set line = ##class(Contrast.Uninstall).LastLine(.left)
	Do $$$AssertEquals($Piece(line, "; ", 3, 4), left(1) _ "; " _ left(2), "then each thing left, in order")
	Do $$$AssertTrue($Length(line) <= 320, "within one line (" _ $Length(line) _ ")")
	Do $$$AssertEquals(##class(Contrast.Uninstall).Registered(), ##class(%IPM.Storage.Module).NameExists("contrast"), "the module is registered as the package manager says")
	Do $$$AssertEquals(##class(Contrast.Uninstall).Plural(1) _ "|" _ ##class(Contrast.Uninstall).Plural(2), "|s", "one thing, two things")
}

/// Step 1 stops an item of ours that a failed update left disabled but running: a marked test item, enabled and
/// running, is saved disabled without the running production taking it, as a first uninstall whose update failed
/// leaves it; stopping it again finds it running, has the production take the change, and it runs no more. A second
/// stop finds nothing. Only the test's item is looked at, so the installed items keep running.
Method TestStopRunning()
{
	Set ours = ..#TESTNAME _ "Run"
	Try {
		Do:'##class(EnsLib.Workflow.RoleDefinition).%ExistsId(ours) ##class(EnsLib.Workflow.RoleDefinition).CreateRole(ours)
		Set production = ##class(Contrast.Uninstall).Production()
		If '$$$AssertTrue($IsObject(production), "the product's production exists") Quit
		Set item = ##class(Ens.Config.Item).%New()
		Set item.Name = ours, item.ClassName = "EnsLib.Workflow.Operation", item.PoolSize = 1, item.Enabled = 1
		Set item.Comment = "Contrast: a test item of the uninstall's tests"
		Do production.Items.Insert(item)
		If '$$$AssertStatusOK(##class(Contrast.Uninstall).Commit(production, .detail, "the test's item could not be added"), "the test's item is added") Quit
		If '$$$AssertTrue(##class(Contrast.Uninstall).Runs(ours), "and runs") Quit
		Set production = ##class(Contrast.Uninstall).Production()
		For i = 1:1:production.Items.Count() { Set:production.Items.GetAt(i).Name=ours production.Items.GetAt(i).Enabled = 0 }
		If '$$$AssertStatusOK(production.%Save(), "the item is saved disabled, with no update") Quit
		Do $$$AssertTrue(##class(Contrast.Uninstall).Runs(ours), "it still runs, as after an update that failed")
		Set production = ##class(Contrast.Uninstall).Production()
		Do $$$AssertStatusOK(##class(Contrast.Uninstall).StopMarked(production, $ListBuild(ours), .count, .detail), "stopping it again")
		Do $$$AssertEquals(count, 1, "finds the disabled item still running")
		Do $$$AssertNotTrue(##class(Contrast.Uninstall).Runs(ours), "and it runs no more")
		Set production = ##class(Contrast.Uninstall).Production()
		Do $$$AssertStatusOK(##class(Contrast.Uninstall).StopMarked(production, $ListBuild(ours), .count, .detail), "a second stop")
		Do $$$AssertEquals(count, 0, "finds nothing to do")
	} Catch ex {
		Do $$$AssertStatusOK(ex.AsStatus(), "the stop test ran to its end")
	}
	Do ..DropRoleItems($ListBuild(ours))
	Do $$$AssertNotTrue(##class(Contrast.Uninstall).Runs(ours), "the test's item is gone again")
}

/// Step 6 keeps the name of each item of ours it removes, and afterwards none of them runs. An item removed from the
/// saved production by a run whose update failed still runs: a run again finds nothing left to remove, has the
/// running production take the change, and the item runs no more; a further run finds nothing to do. The kept name is
/// removed again.
Method TestRemoveRunning()
{
	Set ours = ..#TESTNAME _ "Gone", node = $Name(^Contrast.Install("uninstall", "items", ours)), u = "Contrast.Uninstall"
	Try {
		Kill @node
		If '$$$AssertStatusOK(..AddMarkedItem(ours), "the test's item is added") Quit
		If '$$$AssertTrue($ClassMethod(u, "Runs", ours), "and runs") Quit
		Do $$$AssertStatusOK($ClassMethod(u, "RemoveMarked", $ClassMethod(u, "Production"), $ListBuild(ours), 0, .removed, .stopped, .detail), "removing it")
		Do $$$AssertEquals(removed _ "/" _ stopped, "1/0", "removes it")
		Do $$$AssertTrue($Data(@node), "keeps its name")
		Do $$$AssertNotTrue(..Has($ClassMethod(u, "Production"), ours), "it is gone from the saved production")
		Do $$$AssertNotTrue($ClassMethod(u, "Runs", ours), "and runs no more")
		If '$$$AssertStatusOK(..AddMarkedItem(ours), "the test's item is added again") Quit
		Set production = $ClassMethod(u, "Production")
		Do $ClassMethod(u, "DropItems", production, $ListBuild(ours))
		If '$$$AssertStatusOK(production.%Save(), "the item is dropped from the saved production, with no update") Quit
		Do $$$AssertTrue($ClassMethod(u, "Runs", ours), "it still runs, as after an update that failed")
		Do $$$AssertStatusOK($ClassMethod(u, "RemoveMarked", $ClassMethod(u, "Production"), $ListBuild(ours), 0, .removed, .stopped, .detail), "a run again")
		Do $$$AssertEquals(removed _ "/" _ stopped, "0/1", "finds nothing to remove and the item still running")
		Do $$$AssertNotTrue($ClassMethod(u, "Runs", ours), "and it runs no more")
		Do $$$AssertStatusOK($ClassMethod(u, "RemoveMarked", $ClassMethod(u, "Production"), $ListBuild(ours), 0, .removed, .stopped, .detail), "a further run")
		Do $$$AssertEquals(removed _ "/" _ stopped, "0/0", "finds nothing to do")
	} Catch ex {
		Do $$$AssertStatusOK(ex.AsStatus(), "the removal test ran to its end")
	}
	Kill @node
	Do ..DropRoleItems($ListBuild(ours))
	Do $$$AssertNotTrue($ClassMethod(u, "Runs", ours), "the test's item is gone again")
}

/// Adds an enabled workflow operation named <var>name</var>, with a workflow role of the same name, to the product's
/// production, carrying the marker, and has the running production take it.
ClassMethod AddMarkedItem(name As %String) As %Status
{
	Do:'##class(EnsLib.Workflow.RoleDefinition).%ExistsId(name) ##class(EnsLib.Workflow.RoleDefinition).CreateRole(name)
	Set production = ##class(Contrast.Uninstall).Production()
	Quit:'$IsObject(production) $$$ERROR($$$GeneralError, "the product's production does not open")
	Set item = ##class(Ens.Config.Item).%New()
	Set item.Name = name, item.ClassName = "EnsLib.Workflow.Operation", item.PoolSize = 1, item.Enabled = 1
	Set item.Comment = "Contrast: a test item of the uninstall's tests"
	Do production.Items.Insert(item)
	Quit ##class(Contrast.Uninstall).Commit(production, .detail, "the test's item could not be added")
}

/// Step 1 stops only our services: the items of ours that are business services, the hand-off worker among them, and
/// none of our processes or operations, which keep running until step 6 removes them. Nothing is changed.
Method TestServices()
{
	Set production = ##class(Contrast.Uninstall).Production()
	If '$$$AssertTrue($IsObject(production), "the product's production exists") Quit
	Set services = ##class(Contrast.Uninstall).Services(production), (ours, processes) = ""
	For i = 1:1:production.Items.Count() {
		Set item = production.Items.GetAt(i)
		Continue:'##class(Contrast.Uninstall).Marked(item.Comment)
		Set ours = ours _ $ListBuild(item.Name)
		Set:$ClassMethod(item.ClassName, "%Extends", "Ens.BusinessProcess") processes = processes _ $ListBuild(item.Name)
	}
	Do $$$AssertTrue($ListFind(services, "Contrast.BS.HandoffWorker"), "the hand-off worker is one (" _ $ListToString(services) _ ")")
	Do $$$AssertTrue($ListLength(services) < $ListLength(ours), "and not every item of ours is")
	Set p = 0, wrong = ""
	While $ListNext(processes, p, name) { Set:$ListFind(services, name) wrong = wrong _ " " _ name }
	Do $$$AssertEquals(wrong, "", "no process of ours is one, " _ $ListLength(processes) _ " checked")
}

/// Once an uninstall has reached step 9, which removes Contrast's sign-in to the product, a run again goes past the
/// three steps that call the product, each saying it was done by the earlier run, and makes no call; without that
/// record none of them is passed. The record is put back as it was.
Method TestPastProduct()
{
	Set node = $Name(^Contrast.Install("uninstall", "security"))
	Set had = $Data(@node, kept) # 2
	Try {
		Kill @node
		Do $$$AssertNotTrue(##class(Contrast.Uninstall).PastProduct(.result, .detail), "with no record no step is passed")
		Set @node = "2026-11-30 12:00:00"
		For step = "CloseIssues", "ClearMarks", "RemoveKpis" {
			Set result = "", detail = "", left = 0
			Do $$$AssertStatusOK($ClassMethod("Contrast.Uninstall", step, ..#CID, .result, .detail, .left), step _ " runs")
			Do $$$AssertEquals(result, "skipped", step _ " is passed")
			Do $$$AssertEquals(detail, "done by an earlier run, before Contrast's sign-in to the product was removed", step _ " says why")
		}
	} Catch ex {
		Do $$$AssertStatusOK(ex.AsStatus(), "the resume test ran to its end")
	}
	If had { Set @node = kept } Else { Kill @node }
}

/// A KPI's removal is read from both answers: removed when the read finds it gone; refused, with the product's words,
/// when the removal is refused, and then nothing is read; still held when the read finds it after the removal; and when
/// the read fails, with an answer or with none, the step stops with a sentence saying the removal could not be
/// confirmed, never that it was refused. The two calls are this class's stand-ins.
Method TestKpiOutcomes()
{
	Set name = ..#TESTNAME _ "Kpi", u = "Contrast.Uninstall"
	Set cases = $ListBuild(
		$ListBuild("removed", $ListBuild(200, ""), $ListBuild(404, "404 not found"), 1, 0, ""),
		$ListBuild("refused", $ListBuild(403, "403 not allowed"), "", 0, 1, "whose removal the product refused (403 not allowed)"),
		$ListBuild("kept", $ListBuild(200, ""), $ListBuild(200, ""), 0, 1, "which the product still holds after accepting its removal"),
		$ListBuild("unread", $ListBuild(200, ""), $ListBuild(500, "500 a read that failed"), 0, 0, "could not be confirmed"),
		$ListBuild("no answer", $ListBuild(200, ""), $ListBuild(0, "0 the product did not answer: could not connect"), 0, 0, "could not be confirmed"))
	For i = 1:1:$ListLength(cases) {
		Set case = $List(cases, i), what = $List(case, 1)
		Kill ^||ContrastTestUninstallKpi
		Set ^||ContrastTestUninstallKpi("delete") = $List(case, 2), ^||ContrastTestUninstallKpi("read") = $List(case, 3)
		Set sc = ##class(Contrast.Uninstall).RemoveNamed($ListBuild(name), ..#CID, .removed, .refused, .detail, $ClassName())
		Do $$$AssertEquals(+$Get(^||ContrastTestUninstallKpi("reads")), $Select(what = "refused": 0, 1: 1), what _ ": the read is made " _ $Select(what = "refused": "not at all", 1: "once"))
		If $List(case, 4) + $List(case, 5) {
			Do $$$AssertStatusOK(sc, what _ ": the step goes on")
			Do $$$AssertEquals(removed _ "/" _ $ListLength(refused), $List(case, 4) _ "/" _ $List(case, 5), what _ ": counted as such")
			Do:$List(case, 6)'="" $$$AssertTrue($ListToString(refused) [ $List(case, 6), what _ ": named so on the last line (" _ $ListToString(refused) _ ")")
		} Else {
			Do $$$AssertStatusNotOK(sc, what _ ": the step stops")
			Do $$$AssertTrue(detail [ "the removal of KPI " _ name _ " could not be confirmed", what _ ": saying so (" _ detail _ ")")
			Do $$$AssertNotTrue(detail [ "refused", what _ ": never as refused")
			Set line = ##class(Contrast.Uninstall).StopLine(5, 9, detail)
			Do $$$AssertTrue($Length(line) <= 200, what _ ": the stop line fits (" _ $Length(line) _ ")")
			Do $$$AssertEquals($Extract(line, * - $Length($Parameter(u, $Select(what = "no answer": "NOANSWER", 1: "AGAIN"))) + 1, *), $Parameter(u, $Select(what = "no answer": "NOANSWER", 1: "AGAIN")), what _ ": and ends with what to do")
		}
	}
	Kill ^||ContrastTestUninstallKpi
}

/// While the product is still analysing an issue its read answers a 500 of its own GetIssueById: the read is made
/// again until the analysis ends, and the issue is then closed; after the wait the step stops saying the analysis
/// still runs and what to do; any other 500 stops at once. The two calls are this class's stand-ins.
Method TestAnalysing()
{
	Set uid = "F9A7FCDF-0000-4000-8000-0123456789AB", busy = $ListBuild(500, "500 ERROR #5002: ObjectScript error: <UNDEFINED>GetIssueById+2^datamodelAPI.impl.1 *statusCode")
	Kill ^||ContrastTestUninstallIssue
	Set ^||ContrastTestUninstallIssue("read") = $ListBuild(busy, busy, $ListBuild(200, "", "open")), ^||ContrastTestUninstallIssue("close") = $ListBuild($ListBuild(200, ""))
	Set t0 = $ZHorolog
	Set sc = ##class(Contrast.Uninstall).CloseOne(uid, "", ..#CID, .didClose, .didEnd, .detail, $ClassName(), 20)
	Do $$$AssertStatusOK(sc, "the issue is read once its analysis ends (" _ $Get(detail) _ ")")
	Do $$$AssertEquals(^||ContrastTestUninstallIssue("reads"), 3, "after two answers that it still runs")
	Do $$$AssertEquals(didClose _ "/" _ didEnd, "1/0", "and closed")
	Do $$$AssertTrue(($ZHorolog - t0) >= 3.9, "the reads two seconds apart")
	Set line = ##class(Contrast.Uninstall).WaitLine(uid, 120)
	Do $$$AssertEquals(line, "contrast uninstall step 2 waits: the product is still analysing issue " _ uid _ ", and it can be closed only after that; waiting up to 120 s", "the line written once while it waits")
	Do $$$AssertTrue($Length(line) <= 200, "fits (" _ $Length(line) _ ")")
	Set told = 0
	Do ##class(Contrast.Uninstall).TellWait(uid, 120, 200, "", .told)
	Do $$$AssertEquals(told, 0, "no line for an answer that is not the analysis's")
	Kill ^||ContrastTestUninstallIssue
	Set ^||ContrastTestUninstallIssue("read") = $ListBuild(busy)
	Set sc = ##class(Contrast.Uninstall).CloseOne(uid, "", ..#CID, .didClose, .didEnd, .detail, $ClassName(), 3)
	Do $$$AssertStatusNotOK(sc, "an analysis still running after the wait stops the step")
	Do $$$AssertEquals(didClose, 0, "with nothing closed")
	Do $$$AssertTrue(^||ContrastTestUninstallIssue("reads") >= 2, "after reading again (" _ ^||ContrastTestUninstallIssue("reads") _ " reads)")
	Do $$$AssertEquals(detail, "the product is still analysing issue " _ uid _ " (after 3 s)", "saying so")
	Set line = ##class(Contrast.Uninstall).StopLine(2, 9, detail)
	Do $$$AssertTrue($Length(line) <= 200, "the stop line fits (" _ $Length(line) _ ")")
	Do $$$AssertEquals($Piece(line, "; ", 2, *), ##class(Contrast.Uninstall).#ANALYSING, "and ends with what to do")
	Kill ^||ContrastTestUninstallIssue
	Set ^||ContrastTestUninstallIssue("read") = $ListBuild($ListBuild(500, "500 another error"))
	Set t0 = $ZHorolog
	Set sc = ##class(Contrast.Uninstall).CloseOne(uid, "", ..#CID, .didClose, .didEnd, .detail, $ClassName(), 20)
	Do $$$AssertStatusNotOK(sc, "any other 500 stops the step")
	Do $$$AssertEquals(^||ContrastTestUninstallIssue("reads"), 1, "at once, read once")
	Do $$$AssertTrue(detail [ "could not be read (HTTP 500 another error)", "with the product's words (" _ detail _ ")")
	Kill ^||ContrastTestUninstallIssue
}

/// Makes the test's web applications, roles and users (each pair: the first marked, the second not), skipping an
/// empty name.
ClassMethod MakeSecurity(app As %String, other As %String, role As %String, otherRole As %String, user As %String, otherUser As %String)
{
	// A password for nobody, made before the namespace changes, since the class that makes it is in SC.
	Set password = ##class(Contrast.Uninstall).Cid()
	New $Namespace
	Set $Namespace = "%SYS"
	For name = app, other {
		Continue:(name="")||##class(Security.Applications).Exists(name)
		Kill p
		Set p("NameSpace") = "SC", p("Enabled") = 0, p("Description") = $Select(name = app: "Contrast: a test application", 1: "a test application")
		$$$ThrowOnError(##class(Security.Applications).Create(name, .p))
	}
	For name = role, otherRole {
		Continue:(name="")||##class(Security.Roles).Exists(name)
		$$$ThrowOnError(##class(Security.Roles).Create(name, $Select(name = role: "Contrast: a test role", 1: "a test role")))
	}
	For name = user, otherUser {
		Continue:(name="")||##class(Security.Users).Exists(name)
		Kill p
		Set comment = $Select(name = user: "Contrast: a test user", 1: "a test user")
		$$$ThrowOnError(##class(Security.Users).Create(name, "", password, "", "", "", "", 0, 0, comment))
	}
}

/// Removes whatever of the test's web applications, roles and users is left.
ClassMethod DropSecurity(app As %String, other As %String, role As %String, otherRole As %String, user As %String, otherUser As %String)
{
	New $Namespace
	Set $Namespace = "%SYS"
	For name = app, other { Do:(name'="")&&##class(Security.Applications).Exists(name) ##class(Security.Applications).Delete(name) }
	For name = role, otherRole { Do:(name'="")&&##class(Security.Roles).Exists(name) ##class(Security.Roles).Delete(name) }
	For name = user, otherUser { Do:(name'="")&&##class(Security.Users).Exists(name) ##class(Security.Users).Delete(name) }
}

/// Makes a client SSL configuration named <var>name</var>.
ClassMethod MakeSSL(name As %String) As %Status
{
	New $Namespace
	Set $Namespace = "%SYS"
	Quit:##class(Security.SSLConfigs).Exists(name) $$$OK
	Set p("Type") = 0, p("Enabled") = 1, p("Description") = "a test configuration"
	Quit ##class(Security.SSLConfigs).Create(name, .p)
}

ClassMethod DropSSL(name As %String)
{
	New $Namespace
	Set $Namespace = "%SYS"
	Do:##class(Security.SSLConfigs).Exists(name) ##class(Security.SSLConfigs).Delete(name)
}

/// 1 when <var>class</var> (a class of the Security package) holds <var>name</var>, else 0.
ClassMethod Exists(class As %String, name As %String) As %Boolean
{
	New $Namespace
	Set $Namespace = "%SYS"
	Quit +$ClassMethod(class, "Exists", name)
}

/// 1 when <var>production</var> holds an item named <var>name</var>, else 0.
ClassMethod Has(production As Ens.Config.Production, name As %String) As %Boolean
{
	For i = 1:1:production.Items.Count() {
		Return:production.Items.GetAt(i).Name=name 1
	}
	Quit 0
}

/// The analysis queue's <code>CallInterval</code> as <var>production</var> holds it.
ClassMethod Interval(production As Ens.Config.Production) As %String
{
	For i = 1:1:production.Items.Count() {
		Set item = production.Items.GetAt(i)
		Continue:item.Name'=##class(Contrast.Uninstall).#QUEUEITEM
		For j = 1:1:item.Settings.Count() {
			Set setting = item.Settings.GetAt(j)
			Return:(setting.Name="CallInterval")&&(setting.Target="Adapter") setting.Value
		}
	}
	Quit ""
}

/// The humidity flag of location <var>uid</var> as SQL reads it: 1, or 0 for false or no value.
ClassMethod Flag(uid As %String) As %Boolean
{
	Set rs = ##class(%SQL.Statement).%ExecDirect(, "SELECT contrastHumidityAlert AS f FROM SC_Data.Location WHERE uid = ?", uid)
	Quit:'rs.%Next() 0
	Quit +rs.%Get("f")
}

/// The subscripts of <var>array</var>, in order, joined by commas.
ClassMethod Keys(ByRef array) As %String
{
	Set out = "", key = ""
	For {
		Set key = $Order(array(key))
		Quit:key=""
		Set out = out _ $ListBuild(key)
	}
	Quit $ListToString(out)
}

/// The comma-separated <var>names</var>, sorted.
ClassMethod Sorted(names As %String) As %String
{
	Kill seen
	For i = 1:1:$Length(names, ",") { Set seen($Piece(names, ",", i)) = "" }
	Quit ..Keys(.seen)
}

/// <var>names</var> when it holds the same names as <var>like</var>, in <var>like</var>'s order; else
/// <var>names</var> as it is.
ClassMethod SortedAs(names As %String, like As %String) As %String
{
	Quit:..Sorted(names)'=..Sorted(like) names
	Quit like
}

/// The stand-in for <method>Contrast.Product.Kpi.DeleteDefinition</method> in <method>TestKpiOutcomes</method>: the
/// status and message the test set.
ClassMethod DeleteDefinition(kpiName As %String, correlationId As %String, Output httpStatus As %Integer, Output message As %String) As %Status
{
	Set answer = ^||ContrastTestUninstallKpi("delete"), httpStatus = $List(answer, 1), message = $List(answer, 2)
	Quit $$$OK
}

/// The stand-in for <method>Contrast.Product.Kpi.ReadDefinition</method>: the status and message the test set, and an
/// error, as the product calls give, when no answer came. It counts its reads.
ClassMethod ReadDefinition(kpiName As %String, correlationId As %String, Output httpStatus As %Integer, Output message As %String, Output definition As %DynamicObject) As %Status
{
	Set x = $Increment(^||ContrastTestUninstallKpi("reads"))
	Set answer = ^||ContrastTestUninstallKpi("read"), httpStatus = $List(answer, 1), message = $List(answer, 2), definition = ""
	Set:httpStatus=200 definition = {"name": (kpiName)}
	Quit:httpStatus=0 $$$ERROR($$$GeneralError, "The product did not answer GET scbi/v1/kpi/definitions: could not connect.")
	Quit $$$OK
}

/// The stand-in for <method>Contrast.Product.Issues.Read</method> in <method>TestAnalysing</method>: the test's answers
/// in turn, the last one again once they run out. It counts its reads.
ClassMethod Read(uid As %String, correlationId As %String, Output httpStatus As %Integer, Output message As %String, Output issue As %DynamicObject) As %Status
{
	Set n = $Increment(^||ContrastTestUninstallIssue("reads")), answers = ^||ContrastTestUninstallIssue("read")
	Set answer = $List(answers, $Select(n > $ListLength(answers): $ListLength(answers), 1: n))
	Set httpStatus = $List(answer, 1), message = $List(answer, 2), issue = ""
	Set:httpStatus=200 issue = {"uid": (uid), "status": ($List(answer, 3))}
	Quit $$$OK
}

/// The stand-in for <method>Contrast.Product.Issues.Close</method>: the test's answers in turn.
ClassMethod Close(uid As %String, note As %String, correlationId As %String, Output httpStatus As %Integer, Output message As %String) As %Status
{
	Set n = $Increment(^||ContrastTestUninstallIssue("closes")), answers = ^||ContrastTestUninstallIssue("close")
	Set answer = $List(answers, $Select(n > $ListLength(answers): $ListLength(answers), 1: n))
	Set httpStatus = $List(answer, 1), message = $List(answer, 2)
	// As the product ends an issue's decision task when it closes the issue, for TestEndedTasks.
	Set task = $Get(^||ContrastTestUninstallIssue("ends"))
	Set:(task'="")&&(httpStatus=200) ^||ContrastTestUninstallTask(task) = 0
	Quit $$$OK
}

/// The worklist's own user and its role are the uninstall's to remove: both are in its lists, and both carry the
/// marker the removal looks for.
Method TestWorklistUser()
{
	Set u = "Contrast.Uninstall", role = ##class(Contrast.Stage.Code).#WORKLISTROLE
	Do $$$AssertTrue($ListFind($ListFromString($Parameter(u, "USERS")), "contrast_worklist"), "the user is in the uninstall's users")
	Do $$$AssertTrue($ListFind($ListFromString($Parameter(u, "ROLES")), role), "its role is in the uninstall's roles")
	Do $$$AssertTrue(##class(Contrast.Uninstall).UserMarked("contrast_worklist"), "the user carries the marker, so the uninstall removes it")
	Do $$$AssertTrue(##class(Contrast.Uninstall).Marked(..RoleDescription(role)), "the role carries the marker, so the uninstall removes it")
}

/// The description of the IRIS role <var>role</var>, read in %SYS.
ClassMethod RoleDescription(role As %String) As %String [ Private ]
{
	New $Namespace
	Set $Namespace = "%SYS"
	Kill props
	Do ##class(Security.Roles).Get(role, .props)
	Quit $Get(props("Description"))
}

}
