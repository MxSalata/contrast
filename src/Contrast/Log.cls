/// Our log lines. Every line is one JSON object with the fields <code>at</code>, <code>level</code>, <code>cid</code>
/// (the correlation id), <code>ws</code> (the workspace), <code>gen</code> (its generation), <code>event</code> and
/// <code>detail</code>, formed in <method>Line</method> only and written by <method>Write</method> only.
/// <p>A caller passes only text it composed itself: never a header, a cookie, a request or response body, a setting's
/// value or the product's error text. The one exception is stage data's event <code>stage_data_load</code>, which keeps
/// what the product's loader printed and its %SQL_Diag rows for a load that left tables short. This class adds nothing
/// of its own to a line and filters nothing out of it.</p>
/// <p>Every line is in the Interoperability event log; an error line is also in the instance's console log.
/// <method>WhereToLook</method> names the place a person reads them.</p>
Class Contrast.Log [ Abstract ]
{

/// The longest <code>detail</code> a line carries, in characters.
Parameter MAXDETAIL = 500;

/// Writes one line when <var>level</var> is at or above the lowest level in force (the setting
/// <code>CONTRAST_LOG_LEVEL</code>). An empty <var>cid</var>, <var>ws</var> or <var>gen</var> is taken from the request
/// being answered, when there is one, and is otherwise written empty. It never fails its caller.
ClassMethod Write(level As %String, event As %String, detail As %String = "", cid As %String = "", ws As %String = "", gen As %String = "")
{
	Try {
		If $Data(^||Contrast.LogHeld) {
			Try {
				Do ..Settle()
			} Catch {
			}
		}
		If '..Admits(level, ..Lowest()) Quit
		Do ..Sink(level, event, ..Compose(level, event, detail, cid, ws, gen))
	} Catch {
	}
}

/// The line <method>Write</method> writes for these arguments: an empty <var>cid</var>, <var>ws</var> or <var>gen</var>
/// is taken from the request being answered, when there is one, and the line is then formed by <method>Line</method>.
ClassMethod Compose(level As %String, event As %String, detail As %String = "", cid As %String = "", ws As %String = "", gen As %String = "") As %String
{
	If cid = "" Set cid = $Get(^||Contrast.Request("cid"))
	If ws = "" Set ws = $Get(^||Contrast.Request("workspaceId"))
	If gen = "" Set gen = $Get(^||Contrast.Request("generation"))
	Quit ..Line(level, event, detail, cid, ws, gen)
}

/// Returns the JSON line <method>Write</method> writes, with <var>detail</var> cut to its first 500 characters.
/// Every value is a JSON string, and the keys are in the order of the class description. It reads only the clock.
ClassMethod Line(level As %String, event As %String, detail As %String, cid As %String, ws As %String, gen As %String) As %String
{
	Set line = {}
	Do line.%Set("at", $Translate($ZDateTime($ZTimeStamp, 3, 1, 0), " ", "T")_"Z", "string")
	Do line.%Set("level", level, "string")
	Do line.%Set("cid", cid, "string")
	Do line.%Set("ws", ws, "string")
	Do line.%Set("gen", gen, "string")
	Do line.%Set("event", event, "string")
	Do line.%Set("detail", $Extract(detail, 1, ..#MAXDETAIL), "string")
	Quit line.%ToJSON()
}

/// Whether a line of <var>level</var> is written while <var>lowest</var> is the lowest level in force.
/// The levels, lowest first, are <code>debug</code>, <code>info</code>, <code>warn</code> and <code>error</code>. A
/// level that is none of the four ranks as <code>error</code>, so a line with a mistaken level is still written.
ClassMethod Admits(level As %String, lowest As %String) As %Boolean
{
	Quit ..Rank(level) >= ..Rank(lowest)
}

/// The rank of a level: 1 for debug up to 4 for error, and 4 for any other text.
ClassMethod Rank(level As %String) As %Integer
{
	Quit $Case(level, "debug": 1, "info": 2, "warn": 3, "error": 4, : 4)
}

/// The lowest level in force. When the setting cannot be read, only warnings and errors are written.
ClassMethod Lowest() As %String
{
	Try {
		Set lowest = ##class(Contrast.Setup).Setting("CONTRAST_LOG_LEVEL")
	} Catch {
		Set lowest = "warn"
	}
	Quit lowest
}

/// Where a person reads Contrast's error lines, in the words of the way Contrast was installed: the end of every
/// failure sentence a person is shown. Every error line is in the instance's console log, which the container prints,
/// so on the Docker route (<code>^Contrast.Config("route")</code> is <code>docker</code>) the place is
/// <code>docker compose logs contrast</code>. On the package manager's route (no route recorded) nothing prints the
/// console log for the reader, and the place is the Interoperability event log, named with its menu path.
ClassMethod WhereToLook() As %String
{
	If $Get(^Contrast.Config("route")) = "docker" Quit "docker compose logs contrast"
	Quit ..#EVENTLOG
}

/// The event log in a person's words: the namespace that holds it and the Management Portal's menu path to it.
Parameter EVENTLOG = "the Interoperability event log of namespace SC (Interoperability > View > Event Log)";

/// The text before the JSON line in the console log, so a person can pick our lines out of the instance's own.
Parameter CONSOLEMARK = "Contrast: ";

/// Where a line goes: the Interoperability event log, with the JSON line as its text. Lines written while a request is
/// answered carry the source Contrast.API, all others Contrast.Setup, and the event as the source method.
/// An error line also goes to the instance's console log (<method>Console</method>), written once here whatever the
/// transaction does, since no rollback touches that file.
/// This is the one place that decides where lines go.
/// <p>Inside a transaction the line is written by a worker of the system's work queue (<method>Apart</method>), outside
/// every transaction, so it is in the event log once whether the caller then commits or rolls back, at any level. That
/// costs about half a millisecond a line, against a tenth outside a transaction. When the work queue cannot take the
/// line, it is written in the caller's transaction and kept in this process (<method>Hold</method>), and the next line
/// this process writes writes it again if a rollback has removed it (<method>Settle</method>).</p>
ClassMethod Sink(level As %String, event As %String, line As %String) [ Private ]
{
	Set source = $Select($Get(^||Contrast.Request("cid")) '= "": "Contrast.API", 1: "Contrast.Setup")
	If ..Rank(level) = 4 Do ..Console(line)
	Do ..Deliver(level, source, event, line)
}

/// Writes one line to the instance's console log (<code>messages.log</code>), as a warning, so the instance's own
/// alerts stay its own. It never fails its caller: a line the console log cannot take is still in the event log.
ClassMethod Console(line As %String) [ Private ]
{
	Try {
		Do ##class(%SYS.System).WriteToConsoleLog(..#CONSOLEMARK _ line, 0, 1)
	} Catch {
	}
}

/// Writes a formed line: at once outside a transaction, through the work queue inside one, and by
/// <method>Hold</method> when the work queue cannot take it.
ClassMethod Deliver(level As %String, source As %String, event As %String, line As %String) [ Private ]
{
	If '$TLevel {
		Do ..Put(level, source, event, line)
		Quit
	}
	If ..Apart(level, source, event, line) Quit
	Do ..Hold(level, source, event, line)
}

/// Hands a line to the work queue and waits until its worker has written it, so lines stay in the order they were
/// written. The worker runs in this namespace as this process's user and roles, at transaction level 0. Returns 0 when
/// the line is not in the event log afterwards; a worker that wrote it and then failed counts as written, so the
/// line is never written twice.
ClassMethod Apart(level As %String, source As %String, event As %String, line As %String) As %Boolean [ Private ]
{
	Try {
		Set queue = $System.WorkMgr.%New()
		If '$IsObject(queue) {
			Set sc = $$$ERROR($$$GeneralError, "no work queue")
		} Else {
			Set sc = queue.Queue("##class(Contrast.Log).WriteApart", level, source, event, line)
			If $$$ISOK(sc) Set sc = queue.WaitForComplete()
		}
	} Catch ex {
		Set sc = ex.AsStatus()
	}
	Quit:$$$ISOK(sc) 1
	Quit ..Find(event, line) '= ""
}

/// The work item <method>Apart</method> queues: writes the line. It refuses to run anywhere but in a work queue
/// worker, so it never writes a line past <method>Write</method>'s level in a process of its own.
ClassMethod WriteApart(level As %String, source As %String, event As %String, line As %String) As %Status [ Internal ]
{
	Quit:'$System.WorkMgr.IsWorkerJob() $$$ERROR($$$GeneralError, "a line is written apart only by a work queue worker")
	Try {
		Do ..Put(level, source, event, line)
		Set sc = $$$OK
	} Catch ex {
		Set sc = ex.AsStatus()
	}
	Quit sc
}

/// The path a line inside a transaction takes when the work queue cannot take it: writes it in the caller's
/// transaction and keeps its row id and the line in <code>^||Contrast.LogHeld</code>, which no rollback touches, for
/// <method>Settle</method>. Called by <method>Deliver</method>, and by this class's test to drive that path.
ClassMethod Hold(level As %String, source As %String, event As %String, line As %String) [ Internal ]
{
	Set floor = +$Order(^Ens.Util.LogD(""), -1)
	Do ..Put(level, source, event, line)
	Set id = ..Find(event, line, floor)
	If id '= "" Set ^||Contrast.LogHeld($Order(^||Contrast.LogHeld(""), -1) + 1) = $ListBuild(id, level, source, event, line)
}

/// Settles the lines <method>Hold</method> kept. A line whose row a rollback removed is written again, once, with its
/// own text and time; a line whose row is there is forgotten once no transaction is open, since it was committed.
/// <method>Write</method> calls it before every line, so a kept line is settled by this process's next line.
ClassMethod Settle() [ Private ]
{
	Set n = ""
	For {
		Set n = $Order(^||Contrast.LogHeld(n), 1, held)
		Quit:(n = "")
		If ##class(Ens.Util.Log).%ExistsId($ListGet(held, 1)) {
			Kill:'$TLevel ^||Contrast.LogHeld(n)
			Continue
		}
		Kill ^||Contrast.LogHeld(n)
		Do ..Deliver($ListGet(held, 2), $ListGet(held, 3), $ListGet(held, 4), $ListGet(held, 5))
	}
}

/// The most rows <method>Find</method> looks at.
Parameter FINDROWS = 1000;

/// The id of the newest event-log row above <var>floor</var> with this source method and text, looking at the newest
/// rows only; empty when there is none.
ClassMethod Find(event As %String, line As %String, floor As %Integer = 0) As %String [ Private ]
{
	Set id = "", seen = 0
	For {
		Set id = $Order(^Ens.Util.LogD(id), -1)
		Quit:(id = "")
		Set seen = seen + 1
		If (id <= floor) || (seen > ..#FINDROWS) {
			Set id = ""
			Quit
		}
		Set row = ##class(Ens.Util.Log).%OpenId(id, 0)
		If $IsObject(row), row.SourceMethod = event, row.Text = line Quit
	}
	Quit id
}

/// Writes one line to the event log: <code>LogWarning</code> for warn, <code>LogError</code> for error and any level
/// that ranks as it, <code>LogInfo</code> for the rest.
ClassMethod Put(level As %String, source As %String, event As %String, line As %String) [ Private ]
{
	If level = "warn" {
		Do ##class(Ens.Util.Log).LogWarning(source, event, line)
	} ElseIf ..Rank(level) = 4 {
		Do ##class(Ens.Util.Log).LogError(source, event, line)
	} Else {
		Do ##class(Ens.Util.Log).LogInfo(source, event, line)
	}
}

}
