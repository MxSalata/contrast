/// Tests of where a log line ends up when it is written inside a transaction: in the event log once, whether the
/// transaction is then committed or rolled back, at one level or two, when the process ends inside it, when the work
/// queue cannot take it, and when several processes write at once; that an error line is also in the instance's
/// console log; and the place a failure sentence names.
/// <p>Runs in this process and in processes it starts, outside any transaction of its own caller, and removes the rows
/// it writes.</p>
Class Contrast.Test.Log Extends %UnitTest.TestCase
{

/// The number of event-log rows with this source method.
ClassMethod Count(event As %String) As %Integer
{
	&sql(SELECT COUNT(*) INTO :n FROM Ens_Util.Log WHERE SourceMethod = :event)
	Quit $Select(SQLCODE = 0: n, 1: -1)
}

/// A time stamp as seconds, so that stamps written with and without trailing zeros compare as times.
ClassMethod Seconds(stamp As %String) As %Numeric
{
	Set h = $ZDateTimeH(stamp, 3, , , , , , , , "")
	Quit:(h = "") 0
	Quit ($Piece(h, ",") * 86400) + $Piece(h, ",", 2)
}

/// Removes the event-log rows with this source method.
ClassMethod Remove(event As %String)
{
	&sql(DELETE FROM Ens_Util.Log WHERE SourceMethod = :event)
}

/// A line written in a transaction that is rolled back, committed, or nested in another, is in the event log once,
/// with the text and the time of the moment it was written; the caller's transaction level is left as it was.
Method TestLineSurvivesRollback()
{
	Do $$$AssertEquals($TLevel, 0, "the test starts outside a transaction")
	Quit:$TLevel
	Kill ^||Contrast.Request
	Set tag = "t" _ $Job _ "_"

	// Rolled back.
	Set event = tag _ "rollback"
	Set before = $ZDateTime($ZTimeStamp, 3, 1, 3)
	TStart
	Do ##class(Contrast.Log).Write("error", event, "a line before a rollback")
	Do $$$AssertEquals($TLevel, 1, "writing leaves the caller's transaction level as it was")
	Set written = $ZDateTime($ZTimeStamp, 3, 1, 3)
	Hang 1.1
	TRollback 1
	Do $$$AssertEquals(..Count(event), 1, "a line written in a transaction that is rolled back is in the event log once")
	&sql(SELECT Text, SourceClass, TimeLogged INTO :text, :source, :logged FROM Ens_Util.Log WHERE SourceMethod = :event)
	If SQLCODE = 0 {
		Set line = {}.%FromJSON(text)
		Do $$$AssertEquals(line.event_"|"_line.detail_"|"_line.level, event_"|a line before a rollback|error", "the row holds the line as it was written")
		Do $$$AssertEquals(source, "Contrast.Setup", "outside a request the source is Contrast.Setup")
		Set at = $Translate($Extract(line.at, 1, 19), "T", " ")
		Do $$$AssertTrue((at ']] $Extract(written, 1, 19)) && ($Extract(before, 1, 19) ']] at), "the line keeps the time it was written, "_at_", not the time of the rollback")
		Do $$$AssertTrue((..Seconds(before) <= ..Seconds(logged)) && (..Seconds(logged) <= ..Seconds(written)), "the row was logged when the line was written, "_logged)
	} Else {
		Do $$$AssertTrue(0, "the row can be read: SQLCODE "_SQLCODE)
	}
	Do ..Remove(event)

	// Committed.
	Set event = tag _ "commit"
	TStart
	Do ##class(Contrast.Log).Write("error", event, "a line before a commit")
	TCommit
	Do $$$AssertEquals(..Count(event), 1, "a line written in a transaction that is committed is in the event log once")
	Do ..Remove(event)

	// Inside a request, rolled back: the source is the request's.
	Set event = tag _ "request"
	Set ^||Contrast.Request("cid") = "c-cccccccccccccccccccccccc"
	TStart
	Do ##class(Contrast.Log).Write("error", event, "a line of a request")
	TRollback 1
	Kill ^||Contrast.Request
	Do $$$AssertEquals(..Count(event), 1, "a request's line rolled back is in the event log once")
	&sql(SELECT SourceClass, Text INTO :source, :text FROM Ens_Util.Log WHERE SourceMethod = :event)
	Set:SQLCODE source = "", text = "{}"
	Do $$$AssertEquals(source, "Contrast.API", "with the source Contrast.API")
	Do $$$AssertEquals({}.%FromJSON(text).cid, "c-cccccccccccccccccccccccc", "and the request's correlation id")
	Do ..Remove(event)

	// Nested: the inner level rolled back, the outer committed.
	Set event = tag _ "inner_rb"
	TStart
	TStart
	Do ##class(Contrast.Log).Write("error", event, "inner rolled back")
	Do $$$AssertEquals($TLevel, 2, "writing at the second level leaves it there")
	TRollback 1
	TCommit
	Do $$$AssertEquals(..Count(event), 1, "nested: inner level rolled back, outer committed: once")
	Do ..Remove(event)

	// Nested: the inner level committed, the outer rolled back.
	Set event = tag _ "outer_rb"
	TStart
	TStart
	Do ##class(Contrast.Log).Write("error", event, "outer rolled back")
	TCommit
	TRollback 1
	Do $$$AssertEquals(..Count(event), 1, "nested: inner level committed, outer rolled back: once")
	Do ..Remove(event)

	// Nested: both levels committed.
	Set event = tag _ "both_c"
	TStart
	TStart
	Do ##class(Contrast.Log).Write("error", event, "both committed")
	TCommit
	TCommit
	Do $$$AssertEquals(..Count(event), 1, "nested: both levels committed: once")
	Do ..Remove(event)

	// Nested: both levels rolled back at once.
	Set event = tag _ "both_rb"
	TStart
	TStart
	Do ##class(Contrast.Log).Write("error", event, "both rolled back")
	TRollback
	Do $$$AssertEquals(..Count(event), 1, "nested: both levels rolled back at once: once")
	Do ..Remove(event)

	// Outside a transaction, as before.
	Set event = tag _ "none"
	Do ##class(Contrast.Log).Write("error", event, "no transaction")
	Do $$$AssertEquals(..Count(event), 1, "a line written outside a transaction is in the event log once")
	Do ..Remove(event)

	// Lines keep their order.
	Set event = tag _ "order"
	TStart
	For i = 1:1:3 { Do ##class(Contrast.Log).Write("error", event, "line "_i) }
	TRollback 1
	Set order = ""
	&sql(DECLARE lines CURSOR FOR SELECT Text INTO :text FROM Ens_Util.Log WHERE SourceMethod = :event ORDER BY ID)
	&sql(OPEN lines)
	For { &sql(FETCH lines) Quit:SQLCODE  Set order = order _ $ListBuild({}.%FromJSON(text).detail) }
	&sql(CLOSE lines)
	Do $$$AssertEquals($ListToString(order), "line 1,line 2,line 3", "three lines written in a transaction keep their order")
	Do ..Remove(event)

	// The caller has written an event-log row of its own in the same transaction: the line does not wait on it.
	Set event = tag _ "own_row", own = tag _ "own_row_caller"
	TStart
	Do ##class(Ens.Util.Log).LogError("Contrast.Setup", own, "the caller's own row")
	Set t0 = $ZHorolog
	Do ##class(Contrast.Log).Write("error", event, "after the caller's own row")
	Set seconds = $ZHorolog - t0
	TRollback 1
	Do $$$AssertEquals(..Count(own)_" "_..Count(event), "0 1", "the caller's own row is rolled back and the line is kept once")
	Do $$$AssertTrue(seconds < 2, "the line did not wait on the caller's row ("_$FNumber(seconds, "", 3)_" s)")
	Do ..Remove(event)
	Do $$$AssertEquals($TLevel, 0, "the test ends outside a transaction")
}

/// The path a line takes when the work queue cannot take it: written in the caller's transaction and kept in the
/// process, then written again by the process's next line when a rollback removed it, and forgotten when it was
/// committed. Once in every case, at one level and two, with its own text.
Method TestHeldLineIsSettled()
{
	Do $$$AssertEquals($TLevel, 0, "the test starts outside a transaction")
	Quit:$TLevel
	Kill ^||Contrast.Request, ^||Contrast.LogHeld
	Set tag = "t" _ $Job _ "_held_", next = tag _ "next"

	// Rolled back: the next line, outside a transaction, writes it again.
	Set event = tag _ "rollback", line = ##class(Contrast.Log).Line("error", event, "held, rolled back", "", "", "")
	TStart
	Do ##class(Contrast.Log).Hold("error", "Contrast.Setup", event, line)
	Do $$$AssertEquals(..Count(event), 1, "held: the line is in the caller's transaction")
	Do $$$AssertTrue($Data(^||Contrast.LogHeld), "held: the line is kept in the process")
	TRollback 1
	Do $$$AssertEquals(..Count(event), 0, "held: the rollback removed it")
	Do ##class(Contrast.Log).Write("error", next, "the next line")
	Do $$$AssertEquals(..Count(event), 1, "held, rolled back: the next line wrote it again, once")
	&sql(SELECT Text INTO :text FROM Ens_Util.Log WHERE SourceMethod = :event)
	Do $$$AssertEquals($Select(SQLCODE = 0: text, 1: ""), line, "with its own text and time")
	Do $$$AssertTrue('$Data(^||Contrast.LogHeld), "and it is no longer kept")
	Do ##class(Contrast.Log).Write("error", next, "a later line")
	Do $$$AssertEquals(..Count(event), 1, "a later line does not write it again")
	Do ..Remove(event)

	// Committed: the next line forgets it.
	Set event = tag _ "commit", line = ##class(Contrast.Log).Line("error", event, "held, committed", "", "", "")
	TStart
	Do ##class(Contrast.Log).Hold("error", "Contrast.Setup", event, line)
	TCommit
	Do ##class(Contrast.Log).Write("error", next, "the next line")
	Do $$$AssertEquals(..Count(event), 1, "held, committed: once")
	Do $$$AssertTrue('$Data(^||Contrast.LogHeld), "and it is no longer kept")
	Do ..Remove(event)

	// Nested: the inner level rolled back, the next line written at the outer level, which is then committed.
	Set event = tag _ "inner_rb", line = ##class(Contrast.Log).Line("error", event, "held, inner rolled back", "", "", "")
	TStart
	TStart
	Do ##class(Contrast.Log).Hold("error", "Contrast.Setup", event, line)
	TRollback 1
	Do ##class(Contrast.Log).Write("error", next, "the next line, at the outer level")
	Do $$$AssertEquals($TLevel, 1, "the next line leaves the outer level open")
	TCommit
	Do ##class(Contrast.Log).Write("error", next, "a line after the commit")
	Do $$$AssertEquals(..Count(event), 1, "held, nested: inner rolled back, outer committed: once")
	Do ..Remove(event)

	// Nested: the inner level committed, the outer rolled back.
	Set event = tag _ "outer_rb", line = ##class(Contrast.Log).Line("error", event, "held, outer rolled back", "", "", "")
	TStart
	TStart
	Do ##class(Contrast.Log).Hold("error", "Contrast.Setup", event, line)
	TCommit
	Do ##class(Contrast.Log).Write("error", next, "the next line, still inside the outer level")
	Do $$$AssertEquals(..Count(event), 1, "held, nested: still there while the outer level is open")
	TRollback 1
	Do ##class(Contrast.Log).Write("error", next, "a line after the rollback")
	Do $$$AssertEquals(..Count(event), 1, "held, nested: inner committed, outer rolled back: once")
	Do ..Remove(event)

	// Nested: both levels committed.
	Set event = tag _ "both_c", line = ##class(Contrast.Log).Line("error", event, "held, both committed", "", "", "")
	TStart
	TStart
	Do ##class(Contrast.Log).Hold("error", "Contrast.Setup", event, line)
	TCommit
	TCommit
	Do ##class(Contrast.Log).Write("error", next, "the next line")
	Do $$$AssertEquals(..Count(event), 1, "held, nested: both committed: once")
	Do ..Remove(event)

	Do $$$AssertTrue('$Data(^||Contrast.LogHeld), "nothing is kept at the end")
	Do ..Remove(next)
	Do $$$AssertEquals($TLevel, 0, "the test ends outside a transaction")
}

/// Eight processes at once, each writing five lines inside its own transaction; half commit and half roll back. Every
/// line is in the event log once, none twice.
Method TestManyWritersAtOnce()
{
	Set event = "t" _ $Job _ "_many", name = "ContrastTestMany" _ $Job, n = 8, k = 5
	Do ..Remove(event)
	Do $System.Event.Create(name)
	Set started = 0
	For i = 1:1:n {
		Job ##class(Contrast.Test.Log).WriteInTransaction(name, event, k, i # 2)::10
		Set:$Test started = started + 1
	}
	Do $$$AssertEquals(started, n, "the processes started")
	Set said = 0
	For i = 1:1:started {
		Set a = $System.Event.WaitMsg(name, 60)
		Set:($ListGet(a, 1) = 1) said = said + 1
	}
	Do $System.Event.Delete(name)
	Do $$$AssertEquals(said, started, "each process said it ended its transaction")
	&sql(SELECT COUNT(*), COUNT(DISTINCT Text) INTO :rows, :distinct FROM Ens_Util.Log WHERE SourceMethod = :event)
	Do $$$AssertEquals(rows_" "_distinct, (n * k)_" "_(n * k), "every line is in the event log once")
	Do ..Remove(event)
}

/// A process of <method>TestManyWritersAtOnce</method>: writes <var>k</var> lines in a transaction, commits or rolls
/// back, says so, and ends.
ClassMethod WriteInTransaction(name As %String, event As %String, k As %Integer, commit As %Boolean)
{
	TStart
	For j = 1:1:k { Do ##class(Contrast.Log).Write("error", event, "process "_$Job_" line "_j) }
	If commit { TCommit } Else { TRollback }
	Do $System.Event.Signal(name, "ended")
}

/// A line written by a process that then ends inside its transaction, which rolls it back, is in the event log once.
Method TestLineSurvivesTheEndOfItsProcess()
{
	Set event = "t" _ $Job _ "_ended", name = "ContrastTest" _ $Job
	Do $System.Event.Create(name)
	Job ##class(Contrast.Test.Log).EndInTransaction(name, event)::10
	Set started = $Test, child = $ZChild
	Do $$$AssertTrue(started, "the process started")
	Set said = $System.Event.WaitMsg(name, 15)
	Do $System.Event.Delete(name)
	Do $$$AssertEquals($ListGet(said, 2), "written 1", "the process wrote the line at transaction level 1")
	// Wait for the process to end, which rolls its transaction back.
	For i = 1:1:100 { Quit:'$Data(^$Job(child))  Hang 0.1 }
	Do $$$AssertTrue('$Data(^$Job(child)), "the process ended")
	Do $$$AssertEquals(..Count(event), 1, "its line is in the event log once")
	Do ..Remove(event)
}

/// The process of <method>TestLineSurvivesTheEndOfItsProcess</method>: opens a transaction, writes a line, says so,
/// and ends without committing.
ClassMethod EndInTransaction(name As %String, event As %String)
{
	TStart
	Do ##class(Contrast.Log).Write("error", event, "a line before the process ends")
	Do $System.Event.Signal(name, "written " _ $TLevel)
	Halt
}

/// The place a failure sentence names: <code>docker compose logs contrast</code> on the Docker route, and on the
/// package manager's route, where no route is recorded, the event log with its namespace and menu path. The recorded
/// route is put back as it was.
Method TestWhereToLook()
{
	Set had = $Data(^Contrast.Config("route"), route)
	Try {
		Set ^Contrast.Config("route") = "docker"
		Set docker = ##class(Contrast.Log).WhereToLook()
		Kill ^Contrast.Config("route")
		Set ipm = ##class(Contrast.Log).WhereToLook()
	} Catch ex {
		Set (docker, ipm) = "the method stopped: " _ ex.DisplayString()
	}
	If had # 2 {
		Set ^Contrast.Config("route") = route
	} Else {
		Kill ^Contrast.Config("route")
	}
	Do $$$AssertEquals(docker, "docker compose logs contrast", "on the Docker route the place is the container's log (it reads: " _ docker _ ")")
	Do $$$AssertEquals(ipm, "the Interoperability event log of namespace SC (Interoperability > View > Event Log)", "on the package manager's route the place is the event log and its menu path (it reads: " _ ipm _ ")")
	Do $$$AssertEquals($Get(^Contrast.Config("route"), "unset"), $Select(had # 2: route, 1: "unset"), "the recorded route is as it was")
}

/// An error line is in the instance's console log once, after the mark and with the event log row's own text, also
/// when it was written in a transaction that was then rolled back; a warning line is only in the event log. The
/// console log is the file the container prints, so on the Docker route these are the lines the reader sees.
Method TestErrorLineInConsoleLog()
{
	Do $$$AssertEquals($TLevel, 0, "the test starts outside a transaction")
	Quit:$TLevel
	Kill ^||Contrast.Request
	Set tag = "t" _ $Job _ "_" _ ($Piece($ZTimeStamp, ",", 2) \ 1) _ "_", file = $System.Util.ManagerDirectory() _ "messages.log"
	Set event("error") = tag _ "cerror", event("rolledback") = tag _ "crolledback", event("warn") = tag _ "cwarn"
	Do ##class(Contrast.Log).Write("error", event("error"), "an error line")
	TStart
	Do ##class(Contrast.Log).Write("error", event("rolledback"), "an error line before a rollback")
	TRollback 1
	Do ##class(Contrast.Log).Write("warn", event("warn"), "a warning line")
	// The console log is written at once; the wait only covers a slow disk.
	For i = 1:1:10 {
		Do ..ConsoleLines(file, tag, .found)
		Quit:($Get(found(event("error"))) && $Get(found(event("rolledback"))))
		Hang 0.5
	}
	Set mark = $Parameter("Contrast.Log", "CONSOLEMARK")
	For kind = "error", "rolledback" {
		Set e = event(kind)
		Do $$$AssertEquals(+$Get(found(e)), 1, "the " _ kind _ " line is in the console log once (" _ file _ " holds " _ +$Get(found(e)) _ ")")
		&sql(SELECT Text INTO :text FROM Ens_Util.Log WHERE SourceMethod = :e)
		Set text = $Select(SQLCODE = 0: text, 1: "no event log row")
		Set line = $Get(found(e, "line"))
		Do $$$AssertEquals($Piece(line, mark, 2, *), text, "the " _ kind _ " line's console text is the mark and the event log row's text (it reads: " _ $Extract(line, 1, 300) _ ")")
	}
	Do $$$AssertEquals(+$Get(found(event("warn"))), 0, "the warning line is not in the console log")
	Do $$$AssertEquals(..Count(event("warn")), 1, "the warning line is in the event log once")
	For kind = "error", "rolledback", "warn" {
		Do ..Remove(event(kind))
	}
}

/// Reads the console log <var>file</var> and counts, by event, our lines whose event starts with <var>tag</var>:
/// <var>found(event)</var> is the count and <var>found(event, "line")</var> the last such line as written.
ClassMethod ConsoleLines(file As %String, tag As %String, Output found)
{
	Kill found
	Set stream = ##class(%Stream.FileCharacter).%New()
	Quit:$$$ISERR(stream.LinkToFile(file))
	Set needle = """event"":""" _ tag
	While 'stream.AtEnd {
		Set line = stream.ReadLine(32000)
		Continue:'(line [ needle)
		Set e = $Piece($Piece(line, """event"":""", 2), """")
		Set found(e) = $Get(found(e)) + 1, found(e, "line") = line
	}
}

}
