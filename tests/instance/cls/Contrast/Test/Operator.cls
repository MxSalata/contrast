/// Tests of the administrator's commands in <class>Contrast.Operator</class> that need no particular state of the
/// workspaces: the demonstration's counters, read from nodes the test plants, and the product's answer to the delete
/// of an issue it does not hold. <method>Contrast.Operator.ForgetKpiIssues</method> is tested on the whole loop, after
/// the product's KPIs have raised and closed their issues (<class>Contrast.Test.Loop</class>).
/// <p>The counters' own nodes are saved before a test plants its nodes and put back after it, whatever the outcome.
/// <method>Printed</method> runs a command with what it prints kept in a file, so a test reads its lines; other test
/// classes call it too.</p>
Class Contrast.Test.Operator Extends %UnitTest.TestCase
{

/// The correlation id of this class's own product calls.
Parameter CID = "c-operator-test-0000000000000001";

/// The counters <method>Contrast.Operator.DemoCounter</method> prints.
Parameter NAMES = "visits,releases";

/// The counters' days, newest first: one line per day that has either counter, from today back to the eighth day
/// before it; a day older than that, and a counter of another name, are not printed; and the nodes are as they were.
Method TestDemoCounter()
{
	Merge saved = ^Contrast.Count
	Try {
		Do ..Clear()
		Set today = ..Day(0)
		Set ^Contrast.Count("visits", today) = 5, ^Contrast.Count("releases", today) = 2
		Set ^Contrast.Count("visits", ..Day(1)) = 3
		Set ^Contrast.Count("releases", ..Day(3)) = 1
		Set ^Contrast.Count("visits", ..Day(8)) = 7
		Set ^Contrast.Count("visits", ..Day(9)) = 9, ^Contrast.Count("releases", ..Day(9)) = 4
		Set ^Contrast.Count("issues", today) = 6
		Set before = ..Snapshot()
		Set lines = ..Printed("DemoCounter", .sc)
		Do $$$AssertStatusOK(sc, "DemoCounter answers OK")
		Set want = $ListBuild(today_" visits 5 releases 2", ..Day(1)_" visits 3 releases 0", ..Day(3)_" visits 0 releases 1", ..Day(8)_" visits 7 releases 0")
		Do $$$AssertEquals($ListToString(lines, " | "), $ListToString(want, " | "), "one line per day kept, newest first, each with both counters")
		Do $$$AssertEquals(..Snapshot(), before, "it changed no node of ^Contrast.Count")
	} Catch ex {
		Do $$$AssertFailure("TestDemoCounter raised "_ex.DisplayString())
	}
	Do ..Restore(.saved)
}

/// With no counter of a day kept, one line says so, naming the oldest day it looked at.
Method TestDemoCounterNone()
{
	Merge saved = ^Contrast.Count
	Try {
		Do ..Clear()
		Set ^Contrast.Count("visits", ..Day(9)) = 4
		Set lines = ..Printed("DemoCounter", .sc)
		Do $$$AssertStatusOK(sc, "DemoCounter answers OK")
		Do $$$AssertEquals($ListToString(lines, " | "), "no visits or releases counted since "_..Day(8), "one line says no day is counted")
		Do $$$AssertEquals(^Contrast.Count("visits", ..Day(9)), 4, "the older day's node is left for housekeeping")
	} Catch ex {
		Do $$$AssertFailure("TestDemoCounterNone raised "_ex.DisplayString())
	}
	Do ..Restore(.saved)
}

/// The delete of an issue the product does not hold reaches the product and is answered with an error status of
/// its own, which the call returns as an answer: an OK status, the HTTP status and its message, and one
/// <code>product_call</code> line naming the delete.
Method TestDeleteUnknownIssue()
{
	Try {
		Set uid = "CONTRAST-T-NO-SUCH-ISSUE-"_$Job
		Set mark = ##class(Contrast.Test.Loop).LastLogId()
		Set sc = ##class(Contrast.Product.Issues).Delete(uid, ..#CID, .code, .message)
		Do $$$AssertStatusOK(sc, "the product answered the delete")
		Do $$$AssertTrue((code >= 400) && (code < 600), "with an error status ("_code_" "_message_")")
		Do $$$AssertEquals($Piece(message, " "), code, "the message starts with the HTTP status ("_message_")")
		Set line = ##class(Contrast.Test.Loop).Value("SELECT TOP 1 Text FROM Ens_Util.Log WHERE ID > ? AND Text [ ? AND Text [ ?", mark, """event"":""product_call""", uid)
		Do $$$AssertTrue(line [ ("DELETE "), "one product_call line names the delete ("_$Extract(line, 1, 300)_")")
		Do $$$AssertTrue(line [ ("scdata/v1/issues/"_uid_" "_code), "with the issue's path and the status")
	} Catch ex {
		Do $$$AssertFailure("TestDeleteUnknownIssue raised "_ex.DisplayString())
	}
}

// ---- Helpers ----

/// Runs <method>Contrast.Operator</method>'s command <var>command</var>, which takes no argument, with what it
/// prints kept in a file of its own, and returns the lines it printed, without empty ones; <var>sc</var> is the
/// command's status.
ClassMethod Printed(command As %String, Output sc As %Status) As %List
{
	Set sc = $$$OK, lines = "", io = $IO, file = ##class(%File).TempFilename("txt")
	Open file:("WNS"):5
	If '$Test Set sc = $$$ERROR($$$GeneralError, "the file "_file_" could not be opened") Quit ""
	Use file
	Try {
		Set sc = $ClassMethod("Contrast.Operator", command)
	} Catch ex {
		Set sc = ex.AsStatus()
	}
	Use io
	Close file
	Set stream = ##class(%Stream.FileCharacter).%New()
	Do stream.LinkToFile(file)
	While 'stream.AtEnd {
		Set line = stream.ReadLine()
		Set:line'="" lines = lines_$ListBuild(line)
	}
	Kill stream
	Do ##class(%File).Delete(file)
	Quit lines
}

/// The UTC date <var>back</var> days before today, <code>YYYY-MM-DD</code>.
ClassMethod Day(back As %Integer) As %String
{
	Quit $ZDate($Piece($ZTimeStamp, ",") - back, 3)
}

/// Every node of the two counters and of <code>issues</code>, in one line.
ClassMethod Snapshot() As %String
{
	Set text = ""
	For name = "visits", "releases", "issues" {
		Set day = ""
		For {
			Set day = $Order(^Contrast.Count(name, day), 1, value)
			Quit:day=""
			Set text = text_name_" "_day_"="_value_";"
		}
	}
	Quit text
}

/// Removes the nodes of the two counters and of <code>issues</code> before a test plants its own.
ClassMethod Clear()
{
	For name = "visits", "releases", "issues" {
		Kill ^Contrast.Count(name)
	}
}

/// Puts back the counters' nodes as <var>saved</var> held them before the test.
ClassMethod Restore(ByRef saved)
{
	Do ..Clear()
	For name = "visits", "releases", "issues" {
		Merge:$Data(saved(name)) ^Contrast.Count(name) = saved(name)
	}
}

}
