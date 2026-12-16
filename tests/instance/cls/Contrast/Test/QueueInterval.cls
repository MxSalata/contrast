/// Instance tests of the last stage's interval step when the job of the product's analysis queue does not stop in the
/// 10 s the product gives it: the step asks the running production again and passes once the job has let go; when
/// the job never stops, the step fails with one sentence that says what to do, and its next run has the running
/// production take the interval that was saved.
/// <p>The queue's job is held with the system's stop signal and let go with its continue signal, which stands for a job
/// that is inside a call when it is asked to stop. (The instance's own suspend does not hold it: the product's update
/// still stops a suspended job at once.) Each method starts from the interval the product gives its queue on a
/// first start and ends with the interval in force, so the methods run in any order on one ready instance.</p>
Class Contrast.Test.QueueInterval Extends %UnitTest.TestCase
{

/// The stage whose interval step is tested.
Parameter LOOP = "Contrast.Stage.ProductLoop";

/// The interval of the product's analysis queue on a first start, before the stage sets ours.
Parameter FIRST = 30;

/// Seconds the queue's job is held in the test of a second request: longer than the product's 10 s for one request
/// and the step's wait before the next, shorter than two requests.
Parameter HELD = 13;

/// The line the step writes each time it asks again.
Parameter ASKED = "a job of the production did not stop in time for an update; asked again";

/// The queue's job is held for 13 s while the step runs. The first request fails after the product's 10 s, the step
/// asks again, and it passes: its line is the usual one, it took more than 10 s and less than two requests, the
/// running queue and the item hold the interval in force, the queue runs in a new job, and the event log holds one
/// line saying the step asked again.
Method TestAsksAgain()
{
	Set queue = $Parameter(..#LOOP, "QUEUEITEM"), want = +##class(Contrast.Setup).Setting("CONTRAST_ANALYSIS_INTERVAL_SECONDS")
	If '$$$AssertStatusOK(..First(), "the running production takes interval " _ ..#FIRST _ " on its analysis queue, as on a first start") Quit
	Set job = ..QueueJob()
	If '$$$AssertTrue(job '= "", "the analysis queue runs in a job (" _ job _ ")") Quit
	Set mark = ..LastLog()
	Try {
		If '$$$AssertTrue(..Hold(job), "the queue's job is held") Quit
		Job ..LetGoAfter(job, ..#HELD)
		Set started = $ZHorolog, detail = "", sc = $ClassMethod(..#LOOP, "StepInterval", .detail), took = $ZHorolog - started
		Do $$$AssertStatusOK(sc, "the interval step passes though the queue's job did not stop for the first request (it read: " _ detail _ ")")
		Do $$$AssertEquals(detail, "analysis queue interval set", "the step's line")
		Do $$$AssertTrue((took > 10) && (took < 21), "the step took " _ $FNumber(took, "", 1) _ " s: the product's 10 s for the first request, then a second request that the job answered")
		Do $$$AssertEquals(..RunningInterval(), want, "the running queue holds the interval in force")
		Do $$$AssertEquals(..ItemInterval(), want, "the item holds the interval in force")
		Set now = ..QueueJob(20, job)
		Do $$$AssertTrue((now '= "") && (now '= job), "the queue runs in a new job (" _ now _ ")")
		If ##class(Contrast.Log).Admits("info", ##class(Contrast.Log).Lowest()) {
			Do $$$AssertEquals(..Lines(mark, "info", ..#ASKED), 1, "one line of the stage says it asked again")
		} Else {
			Do $$$LogMessage("the line that says the step asked again is not read: info lines are not written at log level " _ ##class(Contrast.Log).Lowest())
		}
		Do $$$AssertEquals(..Lines(mark, "error", ""), 0, "the stage wrote no error line")
	} Catch ex {
		Do $$$AssertTrue(0, "the test ran to its end: " _ ex.DisplayString())
	}
	Do ..LetGo(job)
	Do $$$AssertStatusOK($ClassMethod(..#LOOP, "StepInterval", .after), "the interval step passes at the end (it read: " _ $Get(after) _ ")")
}

/// The queue's job is held for as long as the step asks. The step asks three times and fails: its detail is the
/// sentence word for word, the status carries it, one error line of the stage holds it and one holds the product's
/// own error, the item holds the interval in force and the running queue still the first one. Once the job is let
/// go, the step's next run has the running production take the interval, and the queue runs in a new job.
Method TestNotStopped()
{
	Set queue = $Parameter(..#LOOP, "QUEUEITEM"), want = +##class(Contrast.Setup).Setting("CONTRAST_ANALYSIS_INTERVAL_SECONDS")
	Set tries = $Parameter(..#LOOP, "UPDATETRIES")
	Set again = $Select($Get(^Contrast.Config("route")) = "docker": "start Contrast again, and the stage sets it again", 1: "run the install again, which sets it again")
	Set sentence = "the product's analysis queue was busy and did not take its new interval in time: " _ again
	If '$$$AssertStatusOK(..First(), "the running production takes interval " _ ..#FIRST _ " on its analysis queue, as on a first start") Quit
	Set job = ..QueueJob()
	If '$$$AssertTrue(job '= "", "the analysis queue runs in a job (" _ job _ ")") Quit
	Set mark = ..LastLog()
	Try {
		If '$$$AssertTrue(..Hold(job), "the queue's job is held") Quit
		Set started = $ZHorolog, detail = "", sc = $ClassMethod(..#LOOP, "StepInterval", .detail), took = $ZHorolog - started
		Do $$$AssertStatusNotOK(sc, "the interval step fails while the queue's job never stops")
		Do $$$AssertEquals(detail, sentence, "the step's sentence (it read: " _ detail _ ")")
		Do $$$AssertEquals($System.Status.GetErrorText(sc), "ERROR #5001: " _ sentence, "the step's status carries the same sentence")
		Do $$$AssertTrue(took > (10 * tries), "the step took " _ $FNumber(took, "", 1) _ " s: " _ tries _ " requests of 10 s")
		Do $$$AssertEquals(..Lines(mark, "error", sentence), 1, "one error line of the stage holds the sentence")
		Do $$$AssertEquals(..Lines(mark, "error", "ERROR <Ens>ErrJobNotStopped: Job '" _ job _ "' failed to stop within 10 seconds"), 1, "one error line of the stage holds the product's own error")
		If ##class(Contrast.Log).Admits("info", ##class(Contrast.Log).Lowest()) {
			Do $$$AssertEquals(..Lines(mark, "info", ..#ASKED), tries - 1, "the stage says each time it asked again")
		}
		Do $$$AssertEquals(..ItemInterval(), want, "the item holds the interval in force: it was saved")
		Do $$$AssertEquals(..RunningInterval(), ..#FIRST, "the running queue still holds its first interval")
		Do $$$AssertEquals(..QueueJob(), job, "the queue still runs in the same job")
		Do ..LetGo(job)
		Set detail = "", sc = $ClassMethod(..#LOOP, "StepInterval", .detail)
		Do $$$AssertStatusOK(sc, "the step's next run passes once the job is let go (it read: " _ detail _ ")")
		Do $$$AssertEquals(..RunningInterval(), want, "the running queue now holds the interval in force")
		Set now = ..QueueJob(20, job)
		Do $$$AssertTrue((now '= "") && (now '= job), "the queue runs in a new job (" _ now _ ")")
	} Catch ex {
		Do $$$AssertTrue(0, "the test ran to its end: " _ ex.DisplayString())
	}
	Do ..LetGo(job)
	Do $$$AssertStatusOK($ClassMethod(..#LOOP, "StepInterval", .after), "the interval step passes at the end (it read: " _ $Get(after) _ ")")
}

/// The state of a first start: the queue's item holds the product's first interval and the running production has
/// taken it. When the job that ran before does not stop in the product's 10 s, the product is asked to stop it by
/// force, so that each method starts from the same state.
ClassMethod First() As %Status [ Private ]
{
	Set production = ##class(Ens.Config.Production).%OpenId($Parameter(..#LOOP, "PRODUCTION"))
	Quit:'$IsObject(production) $$$ERROR($$$GeneralError, "the product's production could not be opened")
	Set queue = $Parameter(..#LOOP, "QUEUEITEM"), found = 0
	For i = 1:1:production.Items.Count() {
		Set item = production.Items.GetAt(i)
		Continue:item.Name'=queue
		For j = 1:1:item.Settings.Count() {
			Set one = item.Settings.GetAt(j)
			If (one.Name = "CallInterval") && (one.Target = "Adapter") Set one.Value = ..#FIRST, found = 1
		}
	}
	Quit:'found $$$ERROR($$$GeneralError, "item " _ queue _ " holds no interval")
	Set sc = production.%Save()
	Quit:$$$ISERR(sc) sc
	Set sc = ##class(Ens.Director).UpdateProduction(10)
	Quit:$$$ISOK(sc)||'($System.Status.GetErrorCodes(sc)["ErrJobNotStopped") sc
	Quit ##class(Ens.Director).UpdateProduction(10, 1)
}

/// The job the analysis queue runs in, or empty when it runs in none. With <var>seconds</var>, waits that long for a
/// job other than <var>not</var>: a changed item's job is started again by the production's update.
ClassMethod QueueJob(seconds As %Integer = 0, not As %String = "") As %String [ Private ]
{
	Set queue = $Parameter(..#LOOP, "QUEUEITEM"), found = ""
	For try = 0:1:seconds {
		Set key = "", found = ""
		For {
			Set key = $Order(^IRIS.Temp.EnsHostMonitor($Namespace, queue, "%Job", key))
			Quit:key=""
			Set job = $Piece(key, ":", 2)
			If (job '= "") && ($Data(^$JOB(job)) # 2) Set found = job
		}
		Quit:(found'="")&&(found'=not)
		Hang:try<seconds 1
	}
	Quit found
}

/// The interval the running production holds for the analysis queue.
ClassMethod RunningInterval() As %String [ Private ]
{
	Quit $Get(^Ens.Runtime("ConfigItem", $Parameter(..#LOOP, "QUEUEITEM"), "Setting", "Adapter", "CallInterval"))
}

/// The interval the queue's item holds in the production's definition, read afresh.
ClassMethod ItemInterval() As %String [ Private ]
{
	Set production = ##class(Ens.Config.Production).%OpenId($Parameter(..#LOOP, "PRODUCTION"), 0), value = ""
	Quit:'$IsObject(production) ""
	For i = 1:1:production.Items.Count() {
		Set item = production.Items.GetAt(i)
		Continue:item.Name'=$Parameter(..#LOOP, "QUEUEITEM")
		For j = 1:1:item.Settings.Count() {
			Set one = item.Settings.GetAt(j)
			Set:(one.Name="CallInterval")&&(one.Target="Adapter") value = one.Value
		}
	}
	Quit value
}

/// Holds process <var>job</var> with the system's stop signal; 1 when it is held. A process of the instance is a
/// process of the system with the same number.
ClassMethod Hold(job As %String) As %Boolean [ Private ]
{
	Quit:(job="")||(job'?1.N) 0
	Quit $ZF(-100, "/SHELL", "kill", "-STOP", job) = 0
}

/// Lets process <var>job</var> go again with the continue signal; nothing when it has ended.
ClassMethod LetGo(job As %String)
{
	Quit:(job="")||(job'?1.N)
	Try {
		Do $ZF(-100, "/SHELL", "kill", "-CONT", job)
	} Catch {
	}
}

/// Run as a job of its own: lets process <var>job</var> go after <var>seconds</var>.
ClassMethod LetGoAfter(job As %String, seconds As %Integer)
{
	Hang seconds
	Do ..LetGo(job)
}

/// The newest id of the event log.
ClassMethod LastLog() As %Integer [ Private ]
{
	Set rs = ##class(%SQL.Statement).%ExecDirect(, "SELECT MAX(ID) AS n FROM Ens_Util.Log")
	Quit $Select(rs.%Next(): +rs.%Get("n"), 1: 0)
}

/// How many lines of the stage at <var>level</var>, written after event-log line <var>last</var>, have
/// <var>detail</var> as their whole detail; with an empty <var>detail</var>, how many lines at that level.
ClassMethod Lines(last As %Integer, level As %String, detail As %String) As %Integer [ Private ]
{
	Set n = 0, event = $Parameter(..#LOOP, "EVENT")
	Set rs = ##class(%SQL.Statement).%ExecDirect(, "SELECT Text FROM Ens_Util.Log WHERE ID > ? AND SourceMethod = ? ORDER BY ID", last, event)
	Quit:rs.%SQLCODE<0 -1
	While rs.%Next() {
		Try {
			Set line = {}.%FromJSON(rs.%Get("Text"))
			If (line.level = level) && (line.event = event) && ((detail = "") || (line.detail = detail)) Set n = n + 1
		} Catch {
		}
	}
	Quit n
}

}
