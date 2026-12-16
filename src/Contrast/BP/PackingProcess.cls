/// The production item that owns one packing task: it sends the packer's task to the product's worklist, waits for its
/// answer and records when packing starts. One instance runs per packing task.
/// <p>Every write is made by a call into <class>Contrast.Release</class>: the process itself holds no lock and no
/// transaction of ours, and makes no call of the product's classes. A call that answers <code>retry</code> is made
/// again after a second, ten times at most, and then given up with one <code>error</code> line; a call given up is
/// never taken for a refusal, so what it would have recorded is recorded by the hand-off that follows it.</p>
/// <p>The task's message is one line: the release with its orders, baskets, units and lots, and the address of
/// Contrast's packing list for that release, where the whole list is read. The task never carries the list itself,
/// since the worklist keeps a message of at most 2,000 characters.</p>
Class Contrast.BP.PackingProcess Extends Ens.BusinessProcess
{

/// The workflow operation, and role, of packing tasks.
Parameter TARGET = "ContrastPacking";

/// The actions a packer, or Contrast, answers the task with.
Parameter ACTIONS = "Started,Withdrawn";

/// The completion key of the task's answer.
Parameter KEY = "packing";

/// The most calls of one callback that answers <code>retry</code>.
Parameter TRIES = 10;

/// The longest message the worklist keeps, in characters.
Parameter MAXMESSAGE = 2000;

/// 1 once the call that records the sent task answered <code>stop</code>, a refusal for a cancelled release or an
/// ended generation: the task's answer is then awaited, so a late task can still be withdrawn, and nothing is recorded
/// when it comes. A call given up after its tries leaves it 0: the packing task then stays <code>pending</code> until
/// the create hand-off's next pass opens it with the task's id, or a <code>Started</code> answer opens and starts it.
Property stopped As %Boolean [ InitialExpression = 0 ];

/// Starts the packing of one packing task. The first call, <code>BeginPacking</code>, answers <code>go</code> with the
/// task's subject and the stored manifest; any other answer ends the process with nothing sent. Then the task goes to
/// the packing role with the actions <code>Started</code> and <code>Withdrawn</code>, and <code>PackingTaskCreated</code>
/// records it. A disabled packing operation, or a send the product refuses, ends the process with an error status.
Method OnRequest(request As Contrast.BP.PackingRequest, Output response As %Library.Persistent) As %Status
{
	Set response = ""
	Quit:'$IsObject(request) $$$OK
	Quit:'request.%IsA("Contrast.BP.PackingRequest") $$$OK
	If ..Ask("BeginPacking", request, "", .subject, .manifest) '= "go" Quit $$$OK
	// A disabled operation would only queue the task until someone enables it, so the process ends in error instead:
	// the create hand-off then counts a failed attempt and tries again later.
	If '..Reachable() {
		Do ##class(Contrast.Log).Write("error", "packing_task_not_sent", "the packing task of "_request.packingTaskId_" was not sent: "_..#TARGET_" is disabled", request.correlationId, request.workspaceId, request.generation)
		Quit $$$ERROR($$$GeneralError, "the packing role's operation "_..#TARGET_" is disabled, so the packing task was not created")
	}
	Set task = ##class(EnsLib.Workflow.TaskRequest).%New()
	Set task.%Subject = ##class(Contrast.Product.Workflow).Subject(..Sentence(request, manifest), subject), task.%Message = ..Summary(request, manifest), task.%Actions = ..#ACTIONS
	Set sc = ..SendRequestAsync(..#TARGET, task, 1, ..#KEY)
	If $$$ISERR(sc) {
		Do ##class(Contrast.Log).Write("error", "packing_task_not_sent", "the packing task of "_request.packingTaskId_" was not sent to "_..#TARGET, request.correlationId, request.workspaceId, request.generation)
		Quit sc
	}
	Do ##class(Contrast.Log).Write("info", "packing_task_sent", "the packing task of "_request.packingTaskId_" was sent to "_..#TARGET, request.correlationId, request.workspaceId, request.generation)
	Set ..stopped = (..Ask("PackingTaskCreated", request) = "stop")
	Quit $$$OK
}

/// The task's answer. <code>Started</code> is recorded by <code>PackingStarted</code>, with the task's id, unless the
/// call that recorded the task answered <code>stop</code>; <code>Withdrawn</code>, or a task ended with no action,
/// ends the process with nothing recorded.
Method OnResponse(request As Contrast.BP.PackingRequest, ByRef response As %Library.Persistent, callrequest As %Library.Persistent, callresponse As %Library.Persistent, pCompletionKey As %String) As %Status
{
	Quit:pCompletionKey'=..#KEY $$$OK
	Set action = "", taskId = ""
	If $IsObject(callresponse) && callresponse.%IsA("EnsLib.Workflow.TaskResponse") {
		Set action = callresponse.%Action, taskId = callresponse.%Id()
	}
	Do ##class(Contrast.Log).Write("info", "packing_task_answered", "the packing task of "_request.packingTaskId_" was answered "_$Select(action '= "": action, 1: "with no action"), request.correlationId, request.workspaceId, request.generation)
	If (action = "Started") && '..stopped Do ..Ask("PackingStarted", request, taskId)
	Quit $$$OK
}

/// Calls <code>Contrast.Release.</code><var>callback</var> for the request's packing task and answers what it
/// answers: <code>go</code> or <code>stop</code>. A <code>retry</code> is called again after a second, ten calls at
/// most; after the last, one <code>error</code> line (event <code>callback_gave_up</code>) and <code>retry</code>, so
/// a call given up is told apart from a refusal. It keeps nothing of the process, so it is a class method.
/// <code>BeginPacking</code> gives <var>subject</var> and <var>manifest</var>; <code>PackingStarted</code> takes
/// <var>workflowTaskId</var>.
ClassMethod Ask(callback As %String, request As Contrast.BP.PackingRequest, workflowTaskId As %String = "", Output subject As %String, Output manifest As %String) As %String
{
	Set subject = "", manifest = "", answer = "retry"
	Set ws = request.workspaceId, generation = request.generation, taskId = request.packingTaskId
	For try = 1:1:..#TRIES {
		Try {
			If callback = "BeginPacking" {
				Set answer = ##class(Contrast.Release).BeginPacking(ws, generation, taskId, .subject, .manifest)
			} ElseIf callback = "PackingStarted" {
				Set answer = ##class(Contrast.Release).PackingStarted(ws, generation, taskId, workflowTaskId)
			} Else {
				Set answer = $ClassMethod("Contrast.Release", callback, ws, generation, taskId)
			}
		} Catch ex {
			Set answer = "retry"
		}
		Quit:answer'="retry"
		Hang:try<..#TRIES 1
	}
	If answer = "retry" {
		Do ##class(Contrast.Log).Write("error", "callback_gave_up", callback_" for packing task "_taskId_" answered retry "_..#TRIES_" times", request.correlationId, ws, generation)
	}
	Quit answer
}

/// 1 when the packing role's operation is an enabled item of the running production.
ClassMethod Reachable() As %Boolean
{
	Set enabled = 0
	Try {
		Set rs = ##class(%SQL.Statement).%ExecDirect(, "SELECT Enabled FROM Ens_Config.Item WHERE Name = ? AND Production = ?", ..#TARGET, ##class(Ens.Director).GetActiveProductionName())
		If rs.%Next() Set enabled = +rs.Enabled
	} Catch ex {
		Set enabled = 0
	}
	Quit enabled
}

/// What the packing task asks, as the product's worklist shows it before the task's key:
/// <code>Pack release rel-1-1: 94 orders, 116 baskets</code>, from the stored manifest's totals;
/// <code>Pack release rel-1-1</code> when the manifest gives none.
ClassMethod Sentence(request As Contrast.BP.PackingRequest, manifest As %String) As %String
{
	Set task = ##class(Contrast.Data.PackingTask).KeyIdxOpen(request.workspaceId, request.packingTaskId, 0)
	Set sentence = "Pack release "_$Select($IsObject(task): task.releaseId, 1: "")
	Try {
		Set parsed = ##class(%DynamicObject).%FromJSON(manifest)
		If $IsObject(parsed.totals) && (parsed.totals.orders '= "") {
			Set sentence = sentence_": "_..Counted(parsed.totals.orders, "order")_", "_..Counted(parsed.totals.baskets, "basket")
		}
	} Catch ex {
	}
	Quit sentence
}

/// The task's message: one line naming the release with its orders, baskets, units and lots, read from the stored
/// manifest's totals, and the address of the release's packing list in Contrast; then the request's correlation id,
/// <code>cid &lt;id&gt;</code>, as the last line (<method>Message</method>).
ClassMethod Summary(request As Contrast.BP.PackingRequest, manifest As %String) As %String
{
	Set totals = {}
	Try {
		Set parsed = ##class(%DynamicObject).%FromJSON(manifest)
		If $IsObject(parsed.totals) Set totals = parsed.totals
	} Catch ex {
		Set totals = {}
	}
	Set task = ##class(Contrast.Data.PackingTask).KeyIdxOpen(request.workspaceId, request.packingTaskId, 0)
	Set releaseId = $Select($IsObject(task): task.releaseId, 1: "")
	Set line = "Release "_releaseId_": "_..Counted(totals.orders, "order")_", "_..Counted(totals.baskets, "basket")_", "_..Counted(totals.units, "unit")_", "_..Counted(totals.lots, "lot")_". Packing list: "_..TaskAddress(releaseId)
	Quit ..Message(line, request.correlationId)
}

/// A task's message within <parameter>MAXMESSAGE</parameter> characters: <var>summary</var> for the person, then
/// <code>cid &lt;correlationId&gt;</code> as its last line, for a search of the logs. The summary is cut to leave the
/// line room, so the line is never cut; with no correlation id the message is the summary alone.
ClassMethod Message(summary As %String, correlationId As %String) As %String
{
	If correlationId = "" Quit $Extract(summary, 1, ..#MAXMESSAGE)
	Set cid = "cid "_$Extract(correlationId, 1, 64)
	Quit $Extract(summary, 1, ..#MAXMESSAGE - $Length(cid) - 1)_$Char(10)_cid
}

/// The address of the packing list of release <var>releaseId</var> on the page, in the form the install's own closing
/// lines give the page's address, never a host of its own. On the Docker route the page is published by the web
/// gateway at <code>CONTRAST_BIND_ADDRESS</code> and <code>CONTRAST_WEB_PORT</code>:
/// <code>http://localhost:&lt;port&gt;/contrast/#/releases/&lt;releaseId&gt;/packing</code> while the bind address is a
/// loopback or every address, else that address in place of <code>localhost</code> (an IPv6 address in brackets,
/// given with or without them). A port setting that is not a port
/// number falls back to 8080 with a warning line, once per message built. On the package manager's route the page is
/// served by the instance's own web server, whose host and port only the reader knows, so the address is given as
/// the wait command gives it: <code>/contrast/index.html#/releases/&lt;releaseId&gt;/packing at this instance's
/// Management Portal address</code>.
ClassMethod ListAddress(releaseId As %String) As %String
{
	Set list = "#/releases/"_releaseId_"/packing"
	If $Get(^Contrast.Config("route")) '= "docker" Quit "/contrast/index.html"_list_" at this instance's Management Portal address"
	Set port = "", bind = ""
	Try {
		Set port = ##class(Contrast.Setup).Setting("CONTRAST_WEB_PORT")
		Set bind = ##class(Contrast.Setup).Setting("CONTRAST_BIND_ADDRESS")
	} Catch ex {
	}
	If port '? 1.5N {
		// A port setting that is not a port number would give a broken link: the page's own default is used, and said.
		Do ##class(Contrast.Log).Write("warn", "packing_list_port_default", "CONTRAST_WEB_PORT reads """_$Extract(port, 1, 20)_""", not a port number, so the packing list's address uses 8080")
		Set port = 8080
	}
	Set host = $ZStrip(bind, "<>W")
	// An IPv6 address may be given in brackets, as in an address; the rule reads it without them.
	If ($Extract(host) = "[") && ($Extract(host, *) = "]") Set host = $Extract(host, 2, *-1)
	If (host = "") || (host = "0.0.0.0") || (host = "::") || (host = "::1") || (host = "localhost") || ($Piece(host, ".") = "127") {
		Set host = "localhost"
	} ElseIf host [ ":" {
		Set host = "["_host_"]"
	}
	Quit "http://"_host_":"_port_"/contrast/"_list
}

/// The address of release <var>releaseId</var>'s packing list as the packing task's message gives it. On the public
/// demo (<code>CONTRAST_DEMO</code> 1) the instance is published at an address inside the demo's host, so the message
/// gives the page's path, <code>/contrast/#/releases/&lt;releaseId&gt;/packing</code>; otherwise <method>ListAddress</method>.
ClassMethod TaskAddress(releaseId As %String) As %String
{
	Set demo = 0
	Try {
		Set demo = (##class(Contrast.Setup).Setting("CONTRAST_DEMO") = "1")
	} Catch ex {
	}
	If demo Quit "/contrast/#/releases/"_releaseId_"/packing"
	Quit ..ListAddress(releaseId)
}

/// <var>count</var> followed by <var>noun</var>, with an s unless the count is one.
ClassMethod Counted(count As %String, noun As %String) As %String [ Private ]
{
	Set count = +count
	Quit count_" "_noun_$Select(count = 1: "", 1: "s")
}

}
