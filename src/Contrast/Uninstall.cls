/// <p><b>In short.</b> Removes Contrast from an instance in ten steps, each safe to repeat. <code>zpm "uninstall
/// contrast"</code> enters by <method>Run</method>, which runs the steps through <method>RunSteps</method>. It never
/// removes what is not Contrast's, never deletes a product issue and never completes a decision or packing task with an
/// action.</p>
/// Removes Contrast from an instance: what <code>zpm "uninstall contrast"</code> runs before the package manager
/// removes the module's classes. Ten steps, in order, each safe to repeat: a step that finds nothing to do says so and
/// the next one runs, so a second uninstall, or one run again after a stop, finds the work done and goes on.
/// <p>Only what is Contrast's is removed. A production item, web application, IRIS role or IRIS user is ours when its
/// own free-text field (<code>Comment</code> or <code>Description</code>) starts with the marker <code>Contrast:</code>;
/// the workflow roles, the credential, the client SSL configuration and the KPIs whose names start
/// <code>Contrast</code> are ours by name; a workflow user is ours when the IRIS user of the same name carries the
/// marker. No product issue is deleted and no decision or packing task is completed with an action: open issues are
/// closed with the note <code>Contrast: uninstalled</code>, which also ends their decision tasks, and open packing and
/// inspection tasks are withdrawn from the worklist (an inspection task whose process still waits is answered
/// <code>Withdrawn</code>, which ends that process).</p>
/// <p>Every step prints one line, <code>contrast uninstall step &lt;n&gt; of 10 done: ...</code> or <code>skipped:
/// ...</code>. A step that cannot do its work prints one line saying what failed and what to do, and the uninstall
/// stops there with that sentence as its error, before anything later is removed: the package manager then keeps the
/// module, and the same command runs the uninstall again once that is put right. The last line lists what is left.</p>
Class Contrast.Uninstall [ Abstract ]
{

/// The text at the start of a comment or description that marks an object as Contrast's.
Parameter MARKER = "Contrast:";

/// The note every product issue is closed with.
Parameter NOTE = "Contrast: uninstalled";

/// The product's production, which holds our items.
Parameter PRODUCTION = "SC.Core.BP.SCDefaultProduction";

/// The product's analysis queue, whose interval the install changed.
Parameter QUEUEITEM = "Queue Issue Analysis";

/// Our web applications.
Parameter WEBAPPS = "/contrast,/contrast/api/v1,/contrast/bi";

/// Our IRIS roles: the install's, then the report account's, which exists only while its password is set.
Parameter ROLES = "Contrast_ServiceRole,Contrast_ViewerRole,Contrast_WorklistRole,Contrast_ReportRole";

/// Our IRIS users: the install's, then the report account's.
Parameter USERS = "contrast_service,contrast_sam,contrast_packer,contrast_viewer,contrast_worklist,contrast_report";

/// Our workflow roles.
Parameter WORKFLOWROLES = "ContrastDecisions,ContrastPacking,ContrastInspection,ContrastInspectors";

/// The workflow users our roles hold. Each is removed only when the IRIS user of the same name carries the marker, so
/// <code>SuperUser</code>, a member of the inspection tasks' role, keeps its workflow user and loses only that
/// membership, with the role.
Parameter WORKFLOWUSERS = "contrast_sam,contrast_packer,SuperUser";

/// The production credential our server signs in to the product with.
Parameter CREDENTIAL = "ContrastProductAPI";

/// The client SSL configuration every request to an outside address uses.
Parameter SSLCONFIG = "Contrast.Client.SSL";

/// Our five cubes, by their logical names.
Parameter CUBES = "ContrastDecisionProduct,ContrastHumidityLocation,ContrastShortage,ContrastLotEligibility,ContrastExposure";

/// The folder of our dashboard and its pivots.
Parameter FOLDER = "Contrast";

/// The two issue KPIs, whose open issues the product keeps when their definitions go.
Parameter ISSUEKPIS = "ContrastDecisionRequired,ContrastDampSpell";

/// The workflow role of packing tasks, and the roles an inspection task may be in: its own, and the damp-spell
/// decisions' role, where an earlier version sent it.
Parameter PACKINGROLE = "ContrastPacking";

Parameter INSPECTIONROLE = "ContrastInspectors,ContrastInspection";

/// What the uninstall always leaves, and why: the product has no call that removes a custom attribute, the issues
/// Contrast raised stay in the product's history, closed, and the product's own records are the product's, the
/// snapshot Contrast loaded into them included, and so are the snapshots of Contrast's runs of Scenario Analysis, which
/// the product keeps with their tables once a run is resolved.
Parameter KEPT = "the custom attributes contrastDecisionRequired and contrastHumidityAlert (false now), the closed issues Contrast raised and the product's business data, the loaded snapshot included, the runs' snapshots";

/// The ten steps, in order, each a class method of this class.
Parameter STEPS = "StopItems,CloseIssues,WithdrawTasks,ClearMarks,RemoveKpis,RemoveScenario,RemoveItems,RemoveDashboard,RemoveSecurity,RemovePackage";

/// The longest line a stopped uninstall prints, in characters.
Parameter MAXLINE = 200;

/// What the reader does after a stop.
Parameter AGAIN = "put that right and run zpm ""uninstall contrast"" again";

/// What the reader does after a stop because the product did not answer.
Parameter NOANSWER = "once the product answers, run zpm ""uninstall contrast"" again";

/// What the reader does after a stop because the product was still analysing an issue.
Parameter ANALYSING = "run zpm ""uninstall contrast"" again once that analysis ends";

/// The seconds a read or close of an issue waits, at most, while the product answers that it is still analysing it.
Parameter WAITANALYSIS = 120;

/// The module's <code>Unconfigure</code> entry: runs the ten steps in order and prints one line for each, then the
/// line of what is left. Stops at the first step that fails, with that step's sentence as the error.
ClassMethod Run() As %Status
{
	Quit ..RunSteps($ClassName(), $ListFromString(..#STEPS))
}

/// Runs each step of <var>steps</var>, a class method of <var>class</var> taking the steps' four arguments, in order,
/// and writes its line; then the line of what is left. At the first step that fails it writes the stop line and
/// returns it as the error, and runs nothing after it. <var>lines</var> holds every line written, in order.
ClassMethod RunSteps(class As %String, steps As %List, Output lines) As %Status
{
	Set cid = ..Cid(), total = $ListLength(steps), stop = ""
	Kill left, lines
	Set lines = 0
	// The package manager prints the phase's name with no line end; our lines start on a line of their own.
	Write:$X>0 !
	For n = 1:1:total {
		Set result = "", detail = ""
		Try {
			Set sc = $ClassMethod(class, $List(steps, n), cid, .result, .detail, .left)
		} Catch ex {
			Set sc = ex.AsStatus()
			Set:detail="" detail = ..Fit("it met an error it did not expect", ..Text(sc), ..#AGAIN)
		}
		If $$$ISERR(sc) {
			Set:detail="" detail = ..Fit("it failed", ..Text(sc), ..#AGAIN)
			Set stop = ..StopLine(n, total, detail)
			Set lines($Increment(lines)) = stop
			Write stop, !
			Quit
		}
		Set lines($Increment(lines)) = "contrast uninstall step " _ n _ " of " _ total _ " " _ result _ ": " _ detail
		Write lines(lines), !
	}
	Quit:stop'="" $$$ERROR($$$GeneralError, stop)
	Set lines($Increment(lines)) = ..LastLine(.left)
	Write lines(lines), !
	Quit $$$OK
}

/// The line of a stop at step <var>n</var> of <var>total</var>: what failed, then the one thing to do, within
/// <parameter>MAXLINE</parameter> characters. A product that did not answer, or one still analysing an issue, is told
/// apart, so the reader waits for it.
ClassMethod StopLine(n As %Integer, total As %Integer, detail As %String) As %String
{
	Set prefix = "contrast uninstall stopped at step " _ n _ " of " _ total _ ": "
	Set remedy = "; " _ $Select(detail [ "(no answer: ": ..#NOANSWER, detail [ " is still analysing issue ": ..#ANALYSING, 1: ..#AGAIN)
	Set room = ..#MAXLINE - $Length(prefix) - $Length(remedy)
	Set:$Length(detail)>room detail = $Extract(detail, 1, room - 3) _ "..."
	Quit prefix _ detail _ remedy
}

/// <var>what</var> with <var>why</var> in brackets after it, <var>why</var> cut so that a stop line ending with
/// <var>remedy</var> stays within <parameter>MAXLINE</parameter> characters.
ClassMethod Fit(what As %String, why As %String, remedy As %String) As %String
{
	// The stop line's own words: its start, the brackets, and "; " before the remedy.
	Set room = ..#MAXLINE - $Length("contrast uninstall stopped at step 10 of 10: ") - $Length(what) - 3 - 2 - $Length(remedy)
	Set:room<20 room = 20
	Set:$Length(why)>room why = $Extract(why, 1, room - 3) _ "..."
	Quit what _ " (" _ why _ ")"
}

/// The last line: what is left, the fixed part first, then each thing a step had to leave.
ClassMethod LastLine(ByRef left) As %String
{
	Set line = "contrast uninstalled; left: " _ ..#KEPT, n = ""
	For {
		Set n = $Order(left(n), 1, what)
		Quit:n=""
		Set line = line _ "; " _ what
	}
	Quit line
}

/// Step 1: our production's services, which start Contrast's work, are disabled, and the running production takes the
/// change, so no new work of ours starts while the later steps run. Our processes and operations keep running until
/// step 7 removes them: the product's analysis of an issue runs in our process, and while that process is stopped the
/// product can neither read nor close the issue, so step 2 could never close it; running, the process ends when step 2
/// closes the issue, its decision task answered <code>Cancelled</code>.
ClassMethod StopItems(cid As %String, Output result As %String, Output detail As %String, ByRef left) As %Status
{
	Set result = "skipped", detail = "no production service of Contrast's is enabled or running"
	Set production = ..Production()
	Quit:'$IsObject(production) $$$OK
	Set services = ..Services(production)
	Quit:services="" $$$OK
	Set sc = ..StopMarked(production, services, .stopped, .why)
	If $$$ISERR(sc) Set detail = why Quit sc
	Quit:'stopped $$$OK
	Set result = "done", detail = stopped _ " production service" _ ..Plural(stopped) _ " of Contrast's stopped"
	Quit $$$OK
}

/// The names of the items of <var>production</var> that carry the marker and are business services.
ClassMethod Services(production As Ens.Config.Production) As %List
{
	Set names = ""
	For i = 1:1:production.Items.Count() {
		Set item = production.Items.GetAt(i)
		Continue:'..Marked(item.Comment)
		Continue:'##class(%Dictionary.CompiledClass).%ExistsId(item.ClassName)
		Set:$ClassMethod(item.ClassName, "%Extends", "Ens.BusinessService") names = names _ $ListBuild(item.Name)
	}
	Quit names
}

/// Disables each item of <var>production</var> that carries the marker (with <var>only</var>, a list of names, only
/// those of them). When one was enabled, or one still runs in the running production, the production is saved and
/// the running production takes the change, and then none of them may run any more. So an uninstall run again after
/// an update that failed, which finds the items already disabled but still running, applies the change again rather
/// than going on while they run. <var>count</var> is how many were enabled or running.
ClassMethod StopMarked(production As Ens.Config.Production, only As %List, Output count As %Integer, Output detail As %String) As %Status
{
	Set count = 0, detail = "", names = ""
	For i = 1:1:production.Items.Count() {
		Set item = production.Items.GetAt(i)
		Continue:'..Marked(item.Comment)
		Continue:(only '= "")&&'$ListFind(only, item.Name)
		Set names = names _ $ListBuild(item.Name)
		Continue:'(item.Enabled || ..Runs(item.Name))
		Set item.Enabled = 0, count = count + 1
	}
	Quit:'count $$$OK
	Set sc = ..Commit(production, .detail, "Contrast's production items could not be stopped")
	Quit:$$$ISERR(sc) sc
	Set still = "", p = 0
	While $ListNext(names, p, name) {
		Set:..Runs(name) still = still _ $ListBuild(name)
	}
	Quit:still="" $$$OK
	Quit ..Failed($$$ERROR($$$GeneralError, "still running after the production's update: " _ $ListToString(still, ", ")), "Contrast's production items could not be stopped", .detail)
}

/// Whether the item <var>name</var> runs in the product's production while that runs: the production's runtime record
/// of the item reads enabled. Saving the item disabled leaves that record as it was; only an update of the running
/// production changes it.
ClassMethod Runs(name As %String) As %Boolean
{
	Set status = ##class(Ens.Director).GetProductionStatus(.production, .state)
	Quit:$$$ISERR(status)||(production '= ..#PRODUCTION)||(state '= 1) 0
	Quit +$Get(^Ens.Runtime("ConfigItem", name, "IsEnabled"))
}

/// Step 2: every open product issue Contrast raised or linked is closed with the note, through
/// <class>Contrast.Product.Issues</class>, and the product cancels its decision task. The issues are those our
/// decision issue rows link and those our two issue KPIs raised. An issue that already reads closed while its decision
/// task is still open has that task ended, which answers <code>Cancelled</code> to the process waiting on it.
ClassMethod CloseIssues(cid As %String, Output result As %String, Output detail As %String, ByRef left) As %Status
{
	Set result = "skipped", detail = "no open product issue of Contrast's"
	Quit:..PastProduct(.result, .detail) $$$OK
	Quit:'..Compiled("Contrast.Product.Issues") $$$OK
	// uids(uid) is the decision task our row recorded for that issue, or "".
	Set sc = ..LinkedIssues(.uids)
	Quit:$$$ISERR(sc) ..Failed(sc, "Contrast's decision issues could not be read", .detail)
	For kpi = 1:1:$Length(..#ISSUEKPIS, ",") {
		Set name = $Piece(..#ISSUEKPIS, ",", kpi)
		Set sc = ##class(Contrast.Product.Issues).OpenForKpi(name, cid, .httpStatus, .message, .open)
		If $$$ISERR(sc) || (httpStatus '= 200) Quit
		Set p = 0
		While $ListNext(open, p, uid) {
			Set:'$Data(uids(uid)) uids(uid) = ""
		}
	}
	If $$$ISERR(sc) || (httpStatus '= 200) Quit ..ProductFailed("the issues of KPI " _ name _ " could not be listed", httpStatus, message, sc, .detail)
	Set (closed, ended) = 0, uid = ""
	For {
		Set uid = $Order(uids(uid), 1, taskId)
		Quit:uid=""
		Set sc = ..CloseOne(uid, taskId, cid, .didClose, .didEnd, .why)
		Quit:$$$ISERR(sc)
		Set closed = closed + didClose, ended = ended + didEnd
	}
	If $$$ISERR(sc) Set detail = why Quit sc
	Quit:'(closed + ended) $$$OK
	Set result = "done", detail = ..ClosedDetail(closed, ended)
	Quit $$$OK
}

/// Step 2's done detail: the issues closed and the decision tasks that ended with them, whether the product ended a
/// task as it closed its issue or the step did. "2 product issues closed, their 2 decision tasks ended" when every
/// closed issue had its task, and the two counts apart otherwise.
ClassMethod ClosedDetail(closed As %Integer, ended As %Integer) As %String
{
	Set issues = closed _ " product issue" _ ..Plural(closed) _ " closed"
	Quit:'ended issues
	Quit:(ended = closed)&&(closed = 1) issues _ ", its decision task ended"
	Quit:ended=closed issues _ ", their " _ ended _ " decision tasks ended"
	Quit $Select(closed: issues _ ", ", 1: "") _ ended _ " decision task" _ ..Plural(ended) _ $Select(closed: " ended", 1: " of closed issues ended")
}

/// Closes product issue <var>uid</var> when it is open, then ends its decision task when that is still open.
/// <var>taskId</var> is the task our row recorded, or "", when the issue's last analysis names it. While the product
/// is still analysing the issue, as it is for a while after an install that loaded the data, its read and its close
/// answer a 500 of its own <code>GetIssueById</code>: each is made again every 2 seconds for up to <var>wait</var>
/// seconds, and then the stop says the analysis still runs. <var>calls</var> is the class whose <code>Read</code> and
/// <code>Close</code> make the two calls, as <class>Contrast.Product.Issues</class>'s do.
/// <p><var>didEnd</var> is 1 when the issue's decision task was open before this and is not any more: the product
/// ended it when it closed the issue, or this method did, when the product left it open. <var>tasks</var> is the class
/// whose <code>TaskOpen</code> and <code>EndTask</code> read and end a task, as this class's do.</p>
ClassMethod CloseOne(uid As %String, taskId As %String, cid As %String, Output didClose As %Boolean, Output didEnd As %Boolean, Output detail As %String, calls As %String = "Contrast.Product.Issues", wait As %Integer = {..#WAITANALYSIS}, tasks As %String = "Contrast.Uninstall") As %Status
{
	Set (didClose, didEnd) = 0, detail = ""
	Set t0 = $ZHorolog, told = 0
	For {
		Set sc = $ClassMethod(calls, "Read", uid, cid, .httpStatus, .message, .issue)
		Do ..TellWait(uid, wait, httpStatus, message, .told)
		Quit:'..Analysing(httpStatus, message, t0, wait)
	}
	Quit:(httpStatus = 404) $$$OK
	If ..AnalysisRuns(httpStatus, message) Quit ..StillAnalysing(uid, wait, .detail)
	If $$$ISERR(sc) || (httpStatus '= 200) || '$IsObject(issue) Quit ..ProductFailed("issue " _ uid _ " could not be read", httpStatus, message, sc, .detail)
	If (taskId = "") && $IsObject(issue.%Get("latestAnalysis")) Set taskId = issue.%Get("latestAnalysis").%Get("workflowId")
	Set:$IsObject(taskId) taskId = ""
	Set wasOpen = $ClassMethod(tasks, "TaskOpen", taskId)
	If issue.%Get("status") '= "closed" {
		For {
			Set sc = $ClassMethod(calls, "Close", uid, ..#NOTE, cid, .httpStatus, .message)
			Do ..TellWait(uid, wait, httpStatus, message, .told)
			Quit:'..Analysing(httpStatus, message, t0, wait)
		}
		If ..AnalysisRuns(httpStatus, message) Quit ..StillAnalysing(uid, wait, .detail)
		If $$$ISERR(sc) || (httpStatus < 200) || (httpStatus > 299) Quit ..ProductFailed("issue " _ uid _ " could not be closed", httpStatus, message, sc, .detail)
		Set didClose = 1
	}
	If $ClassMethod(tasks, "TaskOpen", taskId) {
		Set sc = $ClassMethod(tasks, "EndTask", taskId)
		If $$$ISERR(sc) Quit ..Failed(sc, "the decision task " _ taskId _ " of a closed issue could not be ended", .detail)
	}
	Set didEnd = wasOpen && '$ClassMethod(tasks, "TaskOpen", taskId)
	Quit $$$OK
}

/// Ends open decision task <var>taskId</var> as the product's workflow ends one; nothing when the class that makes that
/// call is gone.
ClassMethod EndTask(taskId As %String) As %Status
{
	Quit:'..Compiled("Contrast.Product.Workflow") $$$OK
	Quit ##class(Contrast.Product.Workflow).EndTask(taskId)
}

/// 1 when the product answered a call on an issue with its 500 of an analysis that still runs, which names its
/// <code>GetIssueById</code>, as <class>Contrast.Product.Issues</class> passes the answer's first error on. Only that
/// form: any other 500 is a failure at once.
ClassMethod AnalysisRuns(httpStatus As %Integer, message As %String) As %Boolean
{
	Quit (+$Get(httpStatus) = 500) && ($Get(message) [ "GetIssueById")
}

/// The first time an answer on issue <var>uid</var> says its analysis still runs, writes <method>WaitLine</method>, so
/// the person who typed the uninstall knows why it prints nothing for a while; <var>told</var> is then 1.
ClassMethod TellWait(uid As %String, wait As %Integer, httpStatus As %Integer, message As %String, ByRef told As %Boolean)
{
	Quit:$Get(told)||'..AnalysisRuns(httpStatus, message)
	Write:$X>0 !
	Write ..WaitLine(uid, wait), !
	Set told = 1
}

/// The line written while step 2 waits for the product to finish analysing issue <var>uid</var>.
ClassMethod WaitLine(uid As %String, wait As %Integer) As %String
{
	Quit "contrast uninstall step 2 waits: the product is still analysing issue " _ uid _ ", and it can be closed only after that; waiting up to " _ wait _ " s"
}

/// 1, after a pause of 2 seconds, when the answer says the analysis still runs and fewer than <var>wait</var> seconds
/// have passed since <var>t0</var>, a <code>$ZHorolog</code>: the caller then makes its call again.
ClassMethod Analysing(httpStatus As %Integer, message As %String, t0 As %Numeric, wait As %Integer) As %Boolean
{
	Quit:'..AnalysisRuns(httpStatus, message) 0
	Quit:(($ZHorolog - t0) >= wait) 0
	Hang 2
	Quit 1
}

/// The stop when the product was still analysing issue <var>uid</var> after <var>wait</var> seconds.
ClassMethod StillAnalysing(uid As %String, wait As %Integer, Output detail As %String) As %Status
{
	Set detail = ..Fit("the product is still analysing issue " _ uid, "after " _ wait _ " s", ..#ANALYSING)
	Quit $$$ERROR($$$GeneralError, detail)
}

/// Step 3: every open packing task, and every open inspection task, of our workflow roles is withdrawn from the
/// worklist through <class>Contrast.Product.Workflow</class>. Only an inspection task whose process still waits is
/// completed, with <code>Withdrawn</code>, so that process ends.
ClassMethod WithdrawTasks(cid As %String, Output result As %String, Output detail As %String, ByRef left) As %Status
{
	Set result = "skipped", detail = "no open packing or inspection task"
	Set sc = ..Withdraw(..#PACKINGROLE, ..#INSPECTIONROLE, $ListFromString(..#WORKFLOWROLES), .withdrawn, .still, .why)
	If $$$ISERR(sc) Set detail = why Quit sc
	Set:still left($Increment(left)) = still _ " open decision task" _ ..Plural(still) _ " of Contrast's workflow roles, whose issues the product did not close"
	Quit:'withdrawn $$$OK
	Set result = "done", detail = withdrawn _ " packing or inspection task" _ ..Plural(withdrawn) _ " withdrawn"
	Quit $$$OK
}

/// Withdraws every open task of the workflow roles <var>roles</var> that <method>Withdrawable</method> takes as a
/// packing task of <var>packingRole</var> or an inspection task of one of the roles <var>inspectionRole</var> lists. <var>withdrawn</var>
/// counts them; <var>still</var> counts the open tasks of <var>roles</var> left afterwards, which are decision tasks.
ClassMethod Withdraw(packingRole As %String, inspectionRole As %String, roles As %List, Output withdrawn As %Integer, Output still As %Integer, Output detail As %String) As %Status
{
	Set (withdrawn, still) = 0, detail = ""
	Set sc = ..OpenTasks(roles, .tasks)
	Quit:$$$ISERR(sc) ..Failed(sc, "the open workflow tasks could not be read", .detail)
	Set id = ""
	For {
		Set id = $Order(tasks(id), 1, task)
		Quit:id=""
		Continue:'..Withdrawable($List(task, 1), $List(task, 2), packingRole, inspectionRole)
		Set sc = $Select(..Compiled("Contrast.Product.Workflow"): ##class(Contrast.Product.Workflow).Cancel(id), 1: ..CancelTask(id))
		If $$$ISERR(sc) Quit
		Set withdrawn = withdrawn + 1
	}
	Quit:$$$ISERR(sc) ..Failed(sc, "the workflow task " _ id _ " could not be withdrawn", .detail)
	Set sc = ..OpenTasks(roles, .tasks)
	Quit:$$$ISERR(sc) ..Failed(sc, "the open workflow tasks could not be read", .detail)
	Set id = ""
	For {
		Set id = $Order(tasks(id))
		Quit:id=""
		Set still = still + 1
	}
	Quit $$$OK
}

/// Whether an open task of workflow role <var>role</var> offering <var>actions</var> is withdrawn: every task of
/// <var>packingRole</var>, and a task of a role <var>inspectionRole</var> lists (comma separated) only when it is an
/// inspection task, since a damp spell's decision task is in one of those roles too.
ClassMethod Withdrawable(role As %String, actions As %String, packingRole As %String, inspectionRole As %String) As %Boolean
{
	Quit (role = packingRole) || ($ListFind($ListFromString(inspectionRole), role) && ..IsInspection(actions))
}

/// Step 4: the base workspace's marks on the product's records are put back: every product whose
/// <code>contrastDecisionRequired</code> and every location whose <code>contrastHumidityAlert</code> reads true is
/// written false, every lot whose reserved quantity Contrast wrote that still shows one is written 0, and every lot
/// Contrast added for a recorded receipt is deleted. A lot Contrast never wrote keeps its reserved quantity.
ClassMethod ClearMarks(cid As %String, Output result As %String, Output detail As %String, ByRef left) As %Status
{
	Set result = "skipped", detail = "no flag or reserved quantity of Contrast's to put back"
	Quit:..PastProduct(.result, .detail) $$$OK
	Set sc = ..FlagsOff("", cid, .flags, .why)
	If $$$ISERR(sc) Set detail = why Quit sc
	Set sc = ..ReservedOff("", cid, .lots, .why)
	If $$$ISERR(sc) Set detail = why Quit sc
	Set sc = ..ReceivedOff(cid, .received, .why)
	If $$$ISERR(sc) Set detail = why Quit sc
	Quit:'(flags + lots + received) $$$OK
	Set result = "done", detail = flags _ " flag" _ ..Plural(flags) _ " set to false, " _ lots _ " lot" _ ..Plural(lots) _ " given a reserved quantity of 0"
	Set:received detail = detail _ ", " _ received _ " received lot" _ ..Plural(received) _ " deleted"
	Quit $$$OK
}

/// Writes false on each record whose flag reads true: products for <code>contrastDecisionRequired</code>, locations
/// for <code>contrastHumidityAlert</code>. With <var>only</var>, a list of uids, only those records are looked at.
/// <var>count</var> is how many were written.
ClassMethod FlagsOff(only As %List, cid As %String, Output count As %Integer, Output detail As %String) As %Status
{
	Set count = 0, detail = ""
	Quit:'..Compiled("Contrast.Product.Attributes") $$$OK
	Set sc = $$$OK
	For kind = $ListBuild("products", "Product", "contrastDecisionRequired"), $ListBuild("locations", "Location", "contrastHumidityAlert") {
		Set collection = $List(kind, 1), attribute = $List(kind, 3)
		Set rs = ##class(%SQL.Statement).%ExecDirect(, "SELECT uid FROM SC_Data." _ $List(kind, 2) _ " WHERE " _ attribute _ " = 1")
		// A product without the attribute has no such column, and so no flag to put back.
		Continue:(rs.%SQLCODE = -29)||(rs.%SQLCODE = -30)
		If rs.%SQLCODE < 0 {
			Set sc = ..Failed($$$ERROR($$$SQLError, rs.%SQLCODE, rs.%Message), "the flags on the product's records could not be read", .detail)
			Quit
		}
		While rs.%Next() {
			Set uid = rs.%Get("uid")
			Continue:(only '= "")&&'$ListFind(only, uid)
			Set sc = ##class(Contrast.Product.Attributes).SetFlag(collection, uid, attribute, 0, cid, .httpStatus, .message)
			If $$$ISERR(sc) || (message '= "") {
				Set sc = ..ProductFailed(attribute _ " on " _ uid _ " could not be set to false", httpStatus, message, sc, .detail)
				Quit
			}
			Set count = count + 1
		}
		Quit:$$$ISERR(sc)
	}
	Quit sc
}

/// Writes 0 as the reserved quantity of each product lot whose reserved quantity Contrast wrote and which is not 0 now.
/// A lot counts as written when a reservation mirror hand-off of the base workspace was delivered on it. When the
/// mirror was switched off for this installation, because the product held reservations of its own at the install,
/// nothing is written at all: those reservations are not ours. With <var>only</var>, a list of uids, only those lots
/// are looked at. <var>count</var> is how many were written.
ClassMethod ReservedOff(only As %List, cid As %String, Output count As %Integer, Output detail As %String) As %Status
{
	Set count = 0, detail = "", sc = $$$OK
	Quit:'..Compiled("Contrast.Product.Inventory") $$$OK
	Quit:$Get(^Contrast.Config("reservationMirrorOff"))=1 $$$OK
	Set rs = ##class(%SQL.Statement).%ExecDirect(, "SELECT uid FROM SC_Data.ProductInventory WHERE quantityReserved <> 0 AND uid IN (SELECT objectId FROM Contrast_Data.Handoff WHERE workspaceId = 'base' AND kind = 'reservation_mirror' AND state = 'delivered') AND "_##class(Contrast.Handoff.ReceiptMirror).NotOurs())
	Quit:(rs.%SQLCODE = -30) $$$OK
	If rs.%SQLCODE < 0 Quit ..Failed($$$ERROR($$$SQLError, rs.%SQLCODE, rs.%Message), "the lots Contrast reserved could not be read", .detail)
	While rs.%Next() {
		Set lot = rs.%Get("uid")
		Continue:(only '= "")&&'$ListFind(only, lot)
		Set sc = ##class(Contrast.Product.Inventory).Read(lot, cid, .httpStatus, .message, .record)
		If $$$ISERR(sc) || (httpStatus '= 200) || '$IsObject(record) {
			Set sc = ..ProductFailed("the lot " _ lot _ " could not be read", httpStatus, message, sc, .detail)
			Quit
		}
		Continue:+record.%Get("quantityReserved")=0
		Set sc = ##class(Contrast.Product.Inventory).SetReserved(lot, 0, record, cid, .httpStatus, .message, .readBack)
		If $$$ISERR(sc) || (httpStatus < 200) || (httpStatus > 299) || '$IsObject(readBack) || (+readBack.%Get("quantityReserved") '= 0) {
			Set sc = ..ProductFailed("the reserved quantity of lot " _ lot _ " could not be set to 0", httpStatus, message, sc, .detail)
			Quit
		}
		Set count = count + 1
	}
	Quit sc
}

/// Deletes each lot Contrast added to the product for a recorded receipt: a lot whose uid starts <code>contrast-</code>
/// and on which a <code>receipt_mirror</code> hand-off of the base workspace was delivered. A lot the product no longer
/// holds (404) is not counted. <var>count</var> is how many were deleted.
ClassMethod ReceivedOff(cid As %String, Output count As %Integer, Output detail As %String) As %Status
{
	Set count = 0, detail = "", sc = $$$OK
	Quit:'..Compiled("Contrast.Product.Inventory") $$$OK
	Quit:'..Compiled("Contrast.Handoff.ReceiptMirror") $$$OK
	Set rs = ##class(%SQL.Statement).%ExecDirect(, "SELECT %EXACT(uid) AS uid FROM SC_Data.ProductInventory WHERE NOT ("_##class(Contrast.Handoff.ReceiptMirror).NotOurs()_") AND uid IN (SELECT objectId FROM Contrast_Data.Handoff WHERE workspaceId = 'base' AND kind = 'receipt_mirror' AND state = 'delivered')")
	Quit:(rs.%SQLCODE = -30) $$$OK
	If rs.%SQLCODE < 0 Quit ..Failed($$$ERROR($$$SQLError, rs.%SQLCODE, rs.%Message), "the lots Contrast added for receipts could not be read", .detail)
	While rs.%Next() {
		Set lot = rs.%Get("uid")
		Set sc = ##class(Contrast.Product.Inventory).Delete(lot, cid, .httpStatus, .message)
		If $$$ISERR(sc) || ((httpStatus '= 404) && ((httpStatus < 200) || (httpStatus > 299))) {
			Set sc = ..ProductFailed("the received lot " _ lot _ " could not be deleted", httpStatus, message, sc, .detail)
			Quit
		}
		Set:httpStatus'=404 count = count + 1
	}
	Quit sc
}

/// Step 5: every KPI definition whose name starts <code>Contrast</code> is removed, each issue KPI's open issues
/// closed first, since the product keeps them open when the definition goes. The removal is read back. A removal the
/// product refuses leaves that KPI, and the last line names it.
ClassMethod RemoveKpis(cid As %String, Output result As %String, Output detail As %String, ByRef left) As %Status
{
	Set result = "skipped", detail = "no KPI definition of Contrast's"
	Quit:..PastProduct(.result, .detail) $$$OK
	Quit:'..Compiled("Contrast.Product.Kpi") $$$OK
	Set sc = ##class(Contrast.Product.Kpi).PostedNames(cid, .httpStatus, .message, .names)
	// With no definition at all the product may answer that it found none instead of an empty list.
	If $$$ISERR(sc) || ((httpStatus '= 200) && (httpStatus '= 404)) Quit ..ProductFailed("the product's KPI definitions could not be listed", httpStatus, message, sc, .detail)
	Set ours = ..OurKpis(names)
	Set sc = ..RemoveNamed(ours, cid, .removed, .refused, .why)
	If $$$ISERR(sc) Set detail = why Quit sc
	Set p = 0
	While $ListNext(refused, p, what) {
		Set left($Increment(left)) = what
	}
	Quit:'($ListLength(ours)) $$$OK
	Set result = "done", detail = removed _ " KPI definition" _ ..Plural(removed) _ " removed"
	Set:$ListLength(refused) detail = detail _ ", " _ $ListLength(refused) _ " still held by the product (named on the last line)"
	Quit $$$OK
}

/// The names of <var>names</var> that are ours: those that start <code>Contrast</code>.
ClassMethod OurKpis(names As %List) As %List
{
	Set ours = ""
	For i = 1:1:$ListLength(names) {
		Set:$Extract($List(names, i), 1, 8)="Contrast" ours = ours _ $ListBuild($List(names, i))
	}
	Quit ours
}

/// Removes each KPI of <var>names</var>, closing the open issues it raised first, then reads it back by name, and
/// takes the outcome from <method>Contrast.Product.Kpi.Outcome</method>. <var>removed</var> counts those the read finds
/// gone; <var>refused</var> lists a sentence for each the product still holds, because it refused the removal or
/// because the definition still reads after it. When the read afterwards fails, nothing is known: the step stops with
/// a sentence saying the removal could not be confirmed, and the uninstall run again removes and reads it once more.
/// <var>calls</var> is the class whose <code>DeleteDefinition</code> and <code>ReadDefinition</code> make the two
/// calls, as <class>Contrast.Product.Kpi</class>'s do.
ClassMethod RemoveNamed(names As %List, cid As %String, Output removed As %Integer, Output refused As %List, Output detail As %String, calls As %String = "Contrast.Product.Kpi") As %Status
{
	Set removed = 0, refused = "", detail = "", sc = $$$OK
	For i = 1:1:$ListLength(names) {
		Set name = $List(names, i)
		Set sc = ..CloseKpiIssues(name, cid, .detail)
		Quit:$$$ISERR(sc)
		Set (deleteStatus, readStatus) = 0, (message, readMessage) = ""
		Set sc = $ClassMethod(calls, "DeleteDefinition", name, cid, .deleteStatus, .message)
		If $$$ISERR(sc) {
			Set sc = ..ProductFailed("KPI " _ name _ " could not be removed", deleteStatus, message, sc, .detail)
			Quit
		}
		Set outcome = ##class(Contrast.Product.Kpi).Outcome(deleteStatus, "")
		If outcome '= "refused" {
			Set sc = $ClassMethod(calls, "ReadDefinition", name, cid, .readStatus, .readMessage, .definition)
			If $$$ISERR(sc) {
				Set sc = ..ProductFailed(..Unconfirmed(name), readStatus, readMessage, sc, .detail)
				Quit
			}
			Set outcome = ##class(Contrast.Product.Kpi).Outcome(deleteStatus, readStatus)
		}
		If outcome = "removed" {
			Set removed = removed + 1
		} ElseIf outcome = "unread" {
			Set sc = ..ProductFailed(..Unconfirmed(name), readStatus, readMessage, sc, .detail)
			Quit
		} ElseIf outcome = "kept" {
			Set refused = refused _ $ListBuild(..Kept(name))
		} Else {
			Set refused = refused _ $ListBuild(..Refused(name, message))
		}
	}
	Quit sc
}

/// The words the last line gives KPI <var>name</var> when the product refused its removal, with the product's
/// <var>message</var> cut to 60 characters.
ClassMethod Refused(name As %String, message As %String) As %String
{
	Quit "KPI " _ name _ ", whose removal the product refused (" _ $Extract(message, 1, 60) _ "): remove it in the product's KPI settings"
}

/// The words the last line gives KPI <var>name</var> when the product accepted its removal but still holds it.
ClassMethod Kept(name As %String) As %String
{
	Quit "KPI " _ name _ ", which the product still holds after accepting its removal: remove it in the product's KPI settings"
}

/// What a stop says of KPI <var>name</var> when the read after its removal failed.
ClassMethod Unconfirmed(name As %String) As %String
{
	Quit "the removal of KPI " _ name _ " could not be confirmed, as the product's read of it afterwards failed"
}

/// Closes, with the note, each open issue KPI <var>name</var> raised.
ClassMethod CloseKpiIssues(name As %String, cid As %String, Output detail As %String) As %Status
{
	Set detail = ""
	Quit:'..Compiled("Contrast.Product.Issues") $$$OK
	Set sc = ##class(Contrast.Product.Issues).OpenForKpi(name, cid, .httpStatus, .message, .open)
	If $$$ISERR(sc) || (httpStatus '= 200) Quit ..ProductFailed("the issues of KPI " _ name _ " could not be listed", httpStatus, message, sc, .detail)
	Set p = 0, sc = $$$OK
	While $ListNext(open, p, uid) {
		Set sc = ..CloseOne(uid, "", cid, .didClose, .didEnd, .detail)
		Quit:$$$ISERR(sc)
	}
	Quit sc
}

/// Step 6: Contrast's Scenario Analysis template is removed with its parts, after every run Contrast started is
/// cleaned up, and so is the task that deletes the product's old snapshots
/// (<method>Contrast.Stage.Scenario.Remove</method>). What the product refuses is named on the last line, and the
/// uninstall goes on.
ClassMethod RemoveScenario(cid As %String, Output result As %String, Output detail As %String, ByRef left) As %Status
{
	Set result = "skipped", detail = "no Scenario Analysis template of Contrast's"
	Quit:..PastProduct(.result, .detail) $$$OK
	Quit:'..Compiled("Contrast.Stage.Scenario") $$$OK
	Quit ##class(Contrast.Stage.Scenario).Remove(cid, .result, .detail, .left)
}

/// Step 7: our production items are removed, and the analysis queue's interval and the Scenario Analysis items' pool
/// and interval are put back to the ones they had before the install changed them. The running production takes the
/// change, and then none of our items may run any more. An uninstall run again after an update that failed finds
/// none of our items left in the saved production while some still run: it has the running production take the
/// change again rather than going on while they run.
ClassMethod RemoveItems(cid As %String, Output result As %String, Output detail As %String, ByRef left) As %Status
{
	Set result = "skipped", detail = "no production item of Contrast's, and the queue's interval is as it was"
	Set production = ..Production()
	Quit:'$IsObject(production) $$$OK
	Set restored = ..PutIntervalBack(production, .interval)
	Set scenario = ##class(Contrast.Stage.ProductLoop).PutScenarioItemsBack(production)
	Set sc = ..RemoveMarked(production, "", restored || scenario, .removed, .stopped, .why)
	If $$$ISERR(sc) Set detail = why Quit sc
	Quit:'(removed + restored + stopped + scenario) $$$OK
	Set result = "done", detail = removed _ " production item" _ ..Plural(removed) _ " removed"
	Set:'removed&&stopped detail = stopped _ " production item" _ ..Plural(stopped) _ " of Contrast's, removed by an earlier run, stopped"
	Set:restored detail = detail _ ", the analysis queue's interval put back to " _ interval _ " s"
	Set:scenario detail = detail _ ", the Scenario Analysis items' pool and interval put back"
	Quit $$$OK
}

/// Removes from <var>production</var> each item that carries the marker (with <var>only</var>, a list of names, only
/// those of them), keeping each name in <code>^Contrast.Install("uninstall", "items")</code> before it goes. When one
/// was removed, when <var>changed</var> says the caller changed the production too, or when an item of a kept name
/// still runs, the production is saved and the running production takes the change, and then no item of a kept name
/// may run any more. <var>removed</var> is how many were removed; <var>stopped</var> how many still ran when none was
/// left to remove, as after an earlier run whose update failed. Step 10 removes the names with the rest of
/// <code>^Contrast.Install</code>.
ClassMethod RemoveMarked(production As Ens.Config.Production, only As %List, changed As %Boolean, Output removed As %Integer, Output stopped As %Integer, Output detail As %String) As %Status
{
	Set (removed, stopped) = 0, detail = ""
	For i = 1:1:production.Items.Count() {
		Set item = production.Items.GetAt(i)
		Continue:'..Marked(item.Comment)
		Continue:(only '= "")&&'$ListFind(only, item.Name)
		Set ^Contrast.Install("uninstall", "items", item.Name) = ""
	}
	Set removed = ..DropItems(production, only)
	Set names = "", name = ""
	For {
		Set name = $Order(^Contrast.Install("uninstall", "items", name))
		Quit:name=""
		Continue:(only '= "")&&'$ListFind(only, name)
		Set names = names _ $ListBuild(name)
		Set:'removed&&..Runs(name) stopped = stopped + 1
	}
	Quit:'(removed + changed + stopped) $$$OK
	Set sc = ..Commit(production, .detail, "Contrast's production items could not be removed")
	Quit:$$$ISERR(sc) sc
	Set still = "", p = 0
	While $ListNext(names, p, name) {
		Set:..Runs(name) still = still _ $ListBuild(name)
	}
	Quit:still="" $$$OK
	Quit ..Failed($$$ERROR($$$GeneralError, "still running after the production's update: " _ $ListToString(still, ", ")), "Contrast's production items could not be removed", .detail)
}

/// Removes from <var>production</var>, unsaved, each item that carries the marker; with <var>only</var>, a list of
/// names, only those of them. Returns how many were removed.
ClassMethod DropItems(production As Ens.Config.Production, only As %List) As %Integer
{
	Set removed = 0
	For i = production.Items.Count():-1:1 {
		Set item = production.Items.GetAt(i)
		Continue:'..Marked(item.Comment)
		Continue:(only '= "")&&'$ListFind(only, item.Name)
		Do production.RemoveItem(item)
		Set removed = removed + 1
	}
	Quit removed
}

/// Sets, unsaved, the analysis queue's <code>CallInterval</code> in <var>production</var> back to the value the install
/// kept in <code>^Contrast.Install("changes")</code> before its first change. Returns 1 when it changed the item,
/// with <var>interval</var> the value put back.
ClassMethod PutIntervalBack(production As Ens.Config.Production, Output interval As %String) As %Boolean
{
	Set interval = $Get(^Contrast.Install("changes", ..#QUEUEITEM, "CallInterval"))
	Quit:interval="" 0
	For i = 1:1:production.Items.Count() {
		Set item = production.Items.GetAt(i)
		Continue:item.Name'=..#QUEUEITEM
		For j = 1:1:item.Settings.Count() {
			Set setting = item.Settings.GetAt(j)
			Continue:(setting.Name'="CallInterval")||(setting.Target'="Adapter")
			Quit:setting.Value=interval
			Set setting.Value = interval
			Return 1
		}
		Quit
	}
	Quit 0
}

/// Step 8: our dashboard and its pivots are removed from the folders, and the data of our five cubes is killed.
ClassMethod RemoveDashboard(cid As %String, Output result As %String, Output detail As %String, ByRef left) As %Status
{
	Set result = "skipped", detail = "no dashboard item or cube data of Contrast's"
	Set sc = ..FolderItems(.items)
	Quit:$$$ISERR(sc) ..Failed(sc, "the dashboard's folder items could not be read", .detail)
	Set removed = 0, name = ""
	For {
		Set name = $Order(items(name))
		Quit:name=""
		Set sc = ##class(%DeepSee.UserLibrary.Utils).%DeleteFolderItem(name)
		Quit:$$$ISERR(sc)
		Set removed = removed + 1
	}
	Quit:$$$ISERR(sc) ..Failed(sc, "the dashboard item " _ name _ " could not be removed", .detail)
	Set sc = ..RemoveFolder()
	Quit:$$$ISERR(sc) ..Failed(sc, "the dashboard folder " _ ..#FOLDER _ " could not be removed", .detail)
	Set killed = 0
	For i = 1:1:$Length(..#CUBES, ",") {
		Set cube = $Piece(..#CUBES, ",", i)
		Continue:'##class(%DeepSee.Utils).%CubeExists(cube)
		Set sc = ##class(%DeepSee.Utils).%KillCube(cube)
		Quit:$$$ISERR(sc)
		Set killed = killed + 1
	}
	Quit:$$$ISERR(sc) ..Failed(sc, "the data of cube " _ cube _ " could not be killed", .detail)
	Quit:'(removed + killed) $$$OK
	Set result = "done", detail = removed _ " dashboard item" _ ..Plural(removed) _ " removed, " _ killed _ " cube" _ ..Plural(killed) _ " emptied"
	Quit $$$OK
}

/// <var>items(fullName)</var> for each folder item in our folder, such as <code>Contrast/Warehouse.dashboard</code>.
ClassMethod FolderItems(Output items) As %Status
{
	Kill items
	Set rs = ##class(%SQL.Statement).%ExecDirect(, "SELECT ID FROM %DeepSee_UserLibrary.FolderItem")
	If rs.%SQLCODE < 0 Quit $$$ERROR($$$SQLError, rs.%SQLCODE, rs.%Message)
	While rs.%Next() {
		Set item = ##class(%DeepSee.UserLibrary.FolderItem).%OpenId(rs.%Get("ID"), 0)
		Continue:'$IsObject(item)
		Set name = item.fullName
		Set:$Piece(name, "/")=..#FOLDER items(name) = ""
	}
	Quit $$$OK
}

/// Removes our dashboard folder when it holds nothing any more.
ClassMethod RemoveFolder() As %Status
{
	Set rs = ##class(%SQL.Statement).%ExecDirect(, "SELECT ID FROM %DeepSee_UserLibrary.Folder WHERE name = ? AND folder IS NULL", ..#FOLDER)
	If rs.%SQLCODE < 0 Quit $$$ERROR($$$SQLError, rs.%SQLCODE, rs.%Message)
	Quit:'rs.%Next() $$$OK
	Set id = rs.%Get("ID")
	Set inside = ##class(%SQL.Statement).%ExecDirect(, "SELECT COUNT(*) AS n FROM %DeepSee_UserLibrary.FolderItem WHERE folder = ?", id)
	If inside.%SQLCODE < 0 Quit $$$ERROR($$$SQLError, inside.%SQLCODE, inside.%Message)
	Quit:inside.%Next()&&(inside.%Get("n")>0) $$$OK
	Quit ##class(%DeepSee.UserLibrary.Folder).%DeleteId(id)
}

/// Whether an earlier run of the uninstall reached step 9, which removes the user and the credential Contrast signs
/// in to the product with: then the steps that call the product were done in that run, and a step calling this
/// returns 1 with its <var>result</var> and <var>detail</var> saying so, and makes no call. Step 10 removes the record
/// with the rest of <code>^Contrast.Install</code>, and an install removes it too.
ClassMethod PastProduct(Output result As %String, Output detail As %String) As %Boolean
{
	Quit:'$Data(^Contrast.Install("uninstall", "security")) 0
	Set result = "skipped", detail = "done by an earlier run, before Contrast's sign-in to the product was removed"
	Quit 1
}

/// Step 9: our web applications, IRIS roles and users, workflow roles and users, the credential, the client SSL
/// configuration and the file of our generated passwords are removed (<method>RemoveSecurityOf</method>, given our
/// names and the manager's folder).
ClassMethod RemoveSecurity(cid As %String, Output result As %String, Output detail As %String, ByRef left) As %Status
{
	// From here Contrast can no longer sign in to the product. Steps 2, 4 and 5, which call it, are done by now, and
	// an uninstall run again after a stop below goes past them (PastProduct) instead of failing to sign in.
	Set ^Contrast.Install("uninstall", "security") = $ZDateTime($ZTimeStamp, 3, 1)
	Quit ..RemoveSecurityOf($ListFromString(..#WORKFLOWROLES), $ListFromString(..#WORKFLOWUSERS), $ListFromString(..#WEBAPPS), $ListFromString(..#ROLES), $ListFromString(..#USERS), ..#CREDENTIAL, ..#SSLCONFIG, ..PasswordsFolder(), .result, .detail, .left)
}

/// Step 9's removals, of the names given: the workflow roles and users, the web applications, the IRIS roles and
/// users (each only when it carries the marker), the credential <var>credential</var>, the SSL configuration
/// <var>ssl</var>, and the file of generated passwords in <var>folder</var>. A failure stops at once with
/// <var>detail</var> saying what could not be removed; for the passwords file it names the file whole, so the stop
/// line says which file to put right. A workflow user of <var>flowUserNames</var> that is not ours and was in one of
/// our workflow roles, such as <code>SuperUser</code>, keeps its workflow user: <var>left</var> gains a line that
/// names it (<method>KeptUser</method>), for the uninstall's last line.
ClassMethod RemoveSecurityOf(flowRoleNames As %List, flowUserNames As %List, appNames As %List, roleNames As %List, userNames As %List, credential As %String, ssl As %String, folder As %String, Output result As %String, Output detail As %String, ByRef left) As %Status
{
	Set result = "skipped", detail = "no web application, role, user or credential of Contrast's"
	Set sc = ..RemoveWorkflow(flowRoleNames, flowUserNames, .workflow, .flowUsers, .keptUsers)
	Quit:$$$ISERR(sc) ..Failed(sc, "Contrast's workflow roles and users could not be removed", .detail)
	Set sc = ..RemoveApps(appNames, .apps)
	Quit:$$$ISERR(sc) ..Failed(sc, "Contrast's web applications could not be removed", .detail)
	Set sc = ..RemoveRoles(roleNames, .roles)
	Quit:$$$ISERR(sc) ..Failed(sc, "Contrast's IRIS roles could not be removed", .detail)
	Set sc = ..RemoveUsers(userNames, .users, .irisUsers)
	Quit:$$$ISERR(sc) ..Failed(sc, "Contrast's IRIS users could not be removed", .detail)
	Set sc = ..RemoveCredential(credential, .credentials)
	Quit:$$$ISERR(sc) ..Failed(sc, "the credential " _ credential _ " could not be removed", .detail)
	Set sc = ..RemoveSSL(ssl, .ssls)
	Quit:$$$ISERR(sc) ..Failed(sc, "the SSL configuration " _ ssl _ " could not be removed", .detail)
	Set sc = ..RemovePasswords(.files, folder)
	If $$$ISERR(sc) {
		Set detail = ..Text(sc)
		Quit sc
	}
	Set p = 0
	While $ListNext(keptUsers, p, name) { Set left($Increment(left)) = ..KeptUser(name) }
	Quit:'(apps + roles + users + workflow + credentials + ssls + files) $$$OK
	// A workflow user is the IRIS user of the same name, so a person removed from both counts once.
	Set people = irisUsers, p = 0
	While $ListNext(flowUsers, p, name) { Set:'$ListFind(people, name) people = people _ $ListBuild(name) }
	Set flowRoles = workflow - $ListLength(flowUsers)
	Set result = "done", detail = ..SecurityDetail(apps, roles + flowRoles, $ListLength(people), credentials, ssls, files)
	Quit $$$OK
}

/// What the last line says of workflow user <var>name</var>, which is not ours and was in one of our workflow roles.
ClassMethod KeptUser(name As %String) As %String
{
	Quit "the workflow user " _ name _ ", kept without its place in Contrast's roles"
}

/// Step 9's done detail, within 80 characters: each kind removed with its count, IRIS and workflow roles together,
/// a person who was an IRIS user and a workflow user once; then the credential and the SSL configuration when they
/// went. The file of generated passwords is named only when nothing else went with it.
ClassMethod SecurityDetail(apps As %Integer, roles As %Integer, users As %Integer, credentials As %Integer, ssl As %Integer, files As %Integer) As %String
{
	Set parts = ""
	Set:apps parts = parts _ $ListBuild(apps _ " web app" _ ..Plural(apps))
	Set:roles parts = parts _ $ListBuild(roles _ " role" _ ..Plural(roles))
	Set:users parts = parts _ $ListBuild(users _ " user" _ ..Plural(users))
	Set:credentials parts = parts _ $ListBuild("the credential")
	Set:ssl parts = parts _ $ListBuild("the SSL configuration")
	Set:(parts = "")&&files parts = $ListBuild("the file of generated passwords")
	Quit:parts="" ""
	Set n = $ListLength(parts), text = $List(parts, 1)
	For i = 2:1:n { Set text = text _ $Select(i = n: " and ", 1: ", ") _ $List(parts, i) }
	Quit text _ " removed"
}

/// Removes each web application of <var>names</var> whose <code>Description</code> carries the marker.
/// <var>count</var> is how many.
ClassMethod RemoveApps(names As %List, Output count As %Integer) As %Status
{
	New $Namespace
	Set $Namespace = "%SYS", count = 0, sc = $$$OK
	For i = 1:1:$ListLength(names) {
		Set name = $List(names, i)
		Continue:'##class(Security.Applications).Exists(name)
		Kill props
		Set sc = ##class(Security.Applications).Get(name, .props)
		Quit:$$$ISERR(sc)
		Continue:'..Marked($Get(props("Description")))
		Set sc = ##class(Security.Applications).Delete(name)
		Quit:$$$ISERR(sc)
		Set count = count + 1
	}
	Quit sc
}

/// Removes each IRIS role of <var>names</var> whose <code>Description</code> carries the marker. <var>count</var> is
/// how many.
ClassMethod RemoveRoles(names As %List, Output count As %Integer) As %Status
{
	New $Namespace
	Set $Namespace = "%SYS", count = 0, sc = $$$OK
	For i = 1:1:$ListLength(names) {
		Set name = $List(names, i)
		Continue:'##class(Security.Roles).Exists(name)
		Kill props
		Set sc = ##class(Security.Roles).Get(name, .props)
		Quit:$$$ISERR(sc)
		Continue:'..Marked($Get(props("Description")))
		Set sc = ##class(Security.Roles).Delete(name)
		Quit:$$$ISERR(sc)
		Set count = count + 1
	}
	Quit sc
}

/// Removes each IRIS user of <var>names</var> whose <code>Comment</code> carries the marker. <var>count</var> is how
/// many, and <var>removed</var> lists their names.
ClassMethod RemoveUsers(names As %List, Output count As %Integer, Output removed As %List) As %Status
{
	New $Namespace
	Set $Namespace = "%SYS", count = 0, removed = "", sc = $$$OK
	For i = 1:1:$ListLength(names) {
		Set name = $List(names, i)
		Continue:'..UserMarked(name)
		Set sc = ##class(Security.Users).Delete(name)
		Quit:$$$ISERR(sc)
		Set count = count + 1, removed = removed _ $ListBuild(name)
	}
	Quit sc
}

/// Whether IRIS user <var>name</var> exists and its <code>Comment</code> carries the marker.
ClassMethod UserMarked(name As %String) As %Boolean
{
	New $Namespace
	Set $Namespace = "%SYS"
	Quit:'##class(Security.Users).Exists(name) 0
	Set sc = ##class(Security.Users).Get(name, .props)
	Quit $$$ISOK(sc) && ..Marked($Get(props("Comment")))
}

/// Removes the workflow users of <var>users</var> whose IRIS users carry the marker, with their memberships, then the
/// workflow roles of <var>roles</var> with every membership left in them. <var>count</var> is how many roles and users;
/// <var>removedUsers</var> lists the users' names. <var>keptUsers</var> lists the workflow users of <var>users</var>
/// that are not ours and were in one of <var>roles</var>: each keeps its workflow user and loses only that place.
ClassMethod RemoveWorkflow(roles As %List, users As %List, Output count As %Integer, Output removedUsers As %List, Output keptUsers As %List) As %Status
{
	Set count = 0, removedUsers = "", keptUsers = "", sc = $$$OK
	For i = 1:1:$ListLength(users) {
		Set user = $List(users, i)
		Continue:'##class(EnsLib.Workflow.UserDefinition).%ExistsId(user)
		If '..UserMarked(user) {
			Set member = 0
			For r = 1:1:$ListLength(roles) { Set:##class(EnsLib.Workflow.RoleMembership).%ExistsId($List(roles, r) _ "||" _ user) member = 1 }
			Set:member keptUsers = keptUsers _ $ListBuild(user)
			Continue
		}
		Set sc = ..DropMemberships("UserName", user)
		Quit:$$$ISERR(sc)
		Set sc = ##class(EnsLib.Workflow.UserDefinition).%DeleteId(user)
		Quit:$$$ISERR(sc)
		Set count = count + 1, removedUsers = removedUsers _ $ListBuild(user)
	}
	Quit:$$$ISERR(sc) sc
	For i = 1:1:$ListLength(roles) {
		Set role = $List(roles, i)
		Continue:'##class(EnsLib.Workflow.RoleDefinition).%ExistsId(role)
		Set sc = ..DropMemberships("RoleName", role)
		Quit:$$$ISERR(sc)
		Set sc = ##class(EnsLib.Workflow.RoleDefinition).%DeleteId(role)
		Quit:$$$ISERR(sc)
		Set count = count + 1
	}
	Quit sc
}

/// Deletes every workflow membership whose <var>column</var> (<code>RoleName</code> or <code>UserName</code>) is
/// <var>name</var>.
ClassMethod DropMemberships(column As %String, name As %String) As %Status
{
	Set rs = ##class(%SQL.Statement).%ExecDirect(, "SELECT ID FROM EnsLib_Workflow.RoleMembership WHERE " _ column _ " = ?", name)
	If rs.%SQLCODE < 0 Quit $$$ERROR($$$SQLError, rs.%SQLCODE, rs.%Message)
	Set sc = $$$OK
	While rs.%Next() {
		Set sc = ##class(EnsLib.Workflow.RoleMembership).%DeleteId(rs.%Get("ID"))
		Quit:$$$ISERR(sc)
	}
	Quit sc
}

/// Removes production credential <var>name</var>. <var>count</var> is 1 when it existed.
ClassMethod RemoveCredential(name As %String, Output count As %Integer) As %Status
{
	Set count = 0
	Quit:'##class(Ens.Config.Credentials).%ExistsId(name) $$$OK
	Set sc = ##class(Ens.Config.Credentials).%DeleteId(name)
	Set:$$$ISOK(sc) count = 1
	Quit sc
}

/// Removes client SSL configuration <var>name</var>. <var>count</var> is 1 when it existed.
ClassMethod RemoveSSL(name As %String, Output count As %Integer) As %Status
{
	New $Namespace
	Set $Namespace = "%SYS", count = 0
	Quit:'##class(Security.SSLConfigs).Exists(name) $$$OK
	Set sc = ##class(Security.SSLConfigs).Delete(name)
	Set:$$$ISOK(sc) count = 1
	Quit sc
}

/// What a stop at step 9 says when the file of our generated passwords, <var>file</var>, could not be deleted: the
/// file's path whole when the stop line holds it within <parameter>MAXLINE</parameter> characters. A longer path in
/// the manager's folder <var>manager</var> is named from that folder instead, so the line is never cut inside it.
ClassMethod PasswordsKept(file As %String, manager As %String = {$SYSTEM.Util.ManagerDirectory()}) As %String
{
	Set whole = "Contrast's passwords file " _ file _ " could not be deleted"
	// The stop line cuts a detail that does not fit; one it holds whole is kept as it is.
	Quit:..StopLine(9, 10, whole)[whole whole
	Quit:((manager = "") || ($Extract(file, 1, $Length(manager)) '= manager)) whole
	Quit "Contrast's passwords file " _ $Extract(file, $Length(manager) + 1, *) _ " in this instance's manager folder could not be deleted"
}

/// The folder of the file of our generated passwords: <code>contrast</code> in the manager's folder.
ClassMethod PasswordsFolder() As %String
{
	Quit ##class(%File).NormalizeDirectory("contrast", $SYSTEM.Util.ManagerDirectory())
}

/// Removes the file of our generated passwords, <code>users.txt</code> in <var>folder</var> (by default
/// <method>PasswordsFolder</method>), and the folder when nothing else is in it. <var>count</var> is 1 when the file
/// existed.
ClassMethod RemovePasswords(Output count As %Integer, folder As %String = "") As %Status
{
	Set count = 0
	Set:folder="" folder = ..PasswordsFolder()
	Set file = folder _ "users.txt"
	If ##class(%File).Exists(file) {
		Quit:'##class(%File).Delete(file) $$$ERROR($$$GeneralError, ..PasswordsKept(file))
		Set count = 1
	}
	Do:##class(%File).DirectoryExists(folder) ##class(%File).RemoveDirectory(folder)
	Quit $$$OK
}

/// Step 10: every class of the package <code>Contrast</code> but this one, which the package manager removes with the
/// module, then every global whose name starts <code>^Contrast.</code>, which holds the data of every table of ours,
/// and <code>^Contrast.Install</code> last. Run by hand, outside the package manager, this class is left and the last
/// line says how to remove it.
ClassMethod RemovePackage(cid As %String, Output result As %String, Output detail As %String, ByRef left) As %Status
{
	Set result = "skipped", detail = "no class or global of Contrast's"
	Set classes = ..Classes(), count = 0, sc = $$$OK
	Set p = 0
	While $ListNext(classes, p, class) {
		// A class a cube or a process generated goes with the class that generated it.
		Continue:'##class(%Dictionary.ClassDefinition).%ExistsId(class)
		Set sc = $System.OBJ.Delete(class, "-d")
		If $$$ISERR(sc), ##class(%Dictionary.ClassDefinition).%ExistsId(class) Quit
		Set sc = $$$OK, count = count + 1
	}
	If $$$ISERR(sc) Quit ..Failed(sc, "the class " _ class _ " could not be deleted", .detail)
	Set n = ..DropGlobals(..Globals(), "^Contrast.Install")
	If '..Registered() {
		Set left($Increment(left)) = "the class " _ $ClassName() _ ": delete it with do $system.OBJ.Delete(""" _ $ClassName() _ """)"
	}
	Quit:'(count + n) $$$OK
	Set result = "done", detail = count _ " class" _ $Select(count = 1: "", 1: "es") _ " and " _ n _ " global" _ ..Plural(n) _ " removed, the data of Contrast's tables with them"
	Quit $$$OK
}

/// Kills each global of <var>globals</var>, and <var>last</var> after every other, whether or not the list holds it.
/// <var>order</var> lists the globals in the order they were killed. Returns how many of <var>globals</var> there were.
ClassMethod DropGlobals(globals As %List, last As %String, Output order As %List) As %Integer
{
	Set order = "", p = 0
	While $ListNext(globals, p, global) {
		Continue:global=last
		Kill @global
		Set order = order _ $ListBuild(global)
	}
	Kill @last
	Set order = order _ $ListBuild(last)
	Quit $ListLength(globals)
}

/// Every class of the package <code>Contrast</code> in this namespace but this one.
ClassMethod Classes() As %List
{
	Set classes = ""
	Set rs = ##class(%SQL.Statement).%ExecDirect(, "SELECT Name FROM %Dictionary.ClassDefinition WHERE Name %STARTSWITH 'Contrast.'")
	While rs.%Next() {
		Set name = rs.%Get("Name")
		Continue:name=$ClassName()
		Set classes = classes _ $ListBuild(name)
	}
	Quit classes
}

/// Every global of this namespace whose name starts <code>^Contrast.</code>.
ClassMethod Globals() As %List
{
	// A name ending in a dot is not a global's name, so the walk starts at the name just before ours.
	Set globals = "", global = "^Contrast"
	For {
		Set global = $Order(^$GLOBAL(global))
		Quit:global=""
		Quit:$Extract(global, 1, 10)'="^Contrast."
		Set globals = globals _ $ListBuild(global)
	}
	Quit globals
}

/// Whether the package manager lists module <code>contrast</code>: then it removes this class with the module.
ClassMethod Registered() As %Boolean
{
	Try {
		Set registered = ##class(%Dictionary.CompiledClass).%ExistsId("%IPM.Storage.Module") && ##class(%IPM.Storage.Module).NameExists("contrast")
	} Catch {
		Set registered = 0
	}
	Quit registered
}

/// The open tasks of the workflow roles <var>roles</var>: <var>tasks(id)</var> is <code>$ListBuild(role,
/// actions)</code>.
ClassMethod OpenTasks(roles As %List, Output tasks) As %Status
{
	Kill tasks
	Quit:'##class(%Dictionary.CompiledClass).%ExistsId("EnsLib.Workflow.TaskResponse") $$$OK
	Set rs = ##class(%SQL.Statement).%ExecDirect(, "SELECT ID, %RoleName AS TaskRole, %Actions AS TaskActions FROM EnsLib_Workflow.TaskResponse WHERE TaskStatus_IsComplete = 0")
	If rs.%SQLCODE < 0 Quit $$$ERROR($$$SQLError, rs.%SQLCODE, rs.%Message)
	While rs.%Next() {
		Set role = rs.%Get("TaskRole")
		Continue:'$ListFind(roles, role)
		Set tasks(rs.%Get("ID")) = $ListBuild(role, rs.%Get("TaskActions"))
	}
	Quit $$$OK
}

/// Whether a task offering <var>actions</var> is an inspection task: it offers exactly <code>Done</code> and
/// <code>Withdrawn</code>, which no packing or decision task offers.
ClassMethod IsInspection(actions As %String) As %Boolean
{
	Set list = $ListFromString(actions)
	Quit ($ListLength(list) = 2) && ($ListFind(list, "Done") > 0) && ($ListFind(list, "Withdrawn") > 0)
}

/// Whether workflow task <var>taskId</var> exists and is still open.
ClassMethod TaskOpen(taskId As %String) As %Boolean
{
	Quit:taskId="" 0
	Set task = ##class(EnsLib.Workflow.TaskResponse).%OpenId(taskId, 0)
	Quit $IsObject(task) && 'task.%TaskStatus.IsComplete
}

/// Withdraws open task <var>taskId</var> from the worklist, for when the class of our workflow calls is gone.
ClassMethod CancelTask(taskId As %String) As %Status
{
	Set task = ##class(EnsLib.Workflow.TaskResponse).%OpenId(taskId, 4)
	Quit:'$IsObject(task) $$$OK
	Quit:task.%TaskStatus.IsComplete $$$OK
	Quit ##class(EnsLib.Workflow.Engine).%CancelRequest(task.%TaskStatus.Request)
}

/// <var>uids(uid)</var> for each product issue our decision issue rows link, with the decision task the row recorded.
ClassMethod LinkedIssues(Output uids) As %Status
{
	Kill uids
	Set rs = ##class(%SQL.Statement).%ExecDirect(, "SELECT productIssueUid, workflowTaskId FROM Contrast_Data.DecisionIssue WHERE productIssueUid IS NOT NULL AND simulated = 0")
	Quit:rs.%SQLCODE=-30 $$$OK
	If rs.%SQLCODE < 0 Quit $$$ERROR($$$SQLError, rs.%SQLCODE, rs.%Message)
	While rs.%Next() {
		Set uid = rs.%Get("productIssueUid"), task = rs.%Get("workflowTaskId")
		Continue:uid=""
		Set:($Get(uids(uid))="") uids(uid) = task
	}
	Quit $$$OK
}

/// The product's production, or "" when the instance has none.
ClassMethod Production() As Ens.Config.Production
{
	Quit ##class(Ens.Config.Production).%OpenId(..#PRODUCTION)
}

/// Saves <var>production</var> and, while it runs, has it take the change. On a failure <var>detail</var> is
/// <var>what</var> and the reason.
ClassMethod Commit(production As Ens.Config.Production, Output detail As %String, what As %String) As %Status
{
	Set sc = production.%Save()
	If $$$ISOK(sc) {
		Set status = ##class(Ens.Director).GetProductionStatus(.name, .state)
		If $$$ISOK(status) && (name = ..#PRODUCTION) && (state = 1) Set sc = ##class(Ens.Director).UpdateProduction(60)
	}
	Quit:$$$ISERR(sc) ..Failed(sc, what, .detail)
	Quit $$$OK
}

/// Whether class <var>class</var> is compiled here.
ClassMethod Compiled(class As %String) As %Boolean
{
	Quit ##class(%Dictionary.CompiledClass).%ExistsId(class)
}

/// Whether <var>text</var> starts with the marker.
ClassMethod Marked(text As %String) As %Boolean
{
	Quit $Extract(text, 1, $Length(..#MARKER)) = ..#MARKER
}

/// A failure of a product call as a step's error: <var>detail</var> is <var>what</var> and why, from the answer's
/// status and message or, when no answer came, from the status.
/// When the product did not answer, the reason in brackets starts <code>no answer: </code>, and the stop line then
/// tells the reader to run the uninstall again once the product answers.
ClassMethod ProductFailed(what As %String, httpStatus As %Integer, message As %String, sc As %Status, Output detail As %String) As %Status
{
	Set message = $Get(message)
	If +$Get(httpStatus) = 0 {
		// The product calls word a missing answer "0 the product did not answer: <reason>".
		Set why = $Select(message?1"0 ".E: $Extract(message, 3, *), message '= "": message, $$$ISERR(sc): ..Text(sc), 1: "")
		// The status of the same call words it "The product did not answer <method> <path>: <reason>.".
		If $ZConvert(why, "L")?1"the product did not answer".E {
			Set reason = $Select(why [ ": ": $Piece(why, ": ", $Length(why, ": ")), 1: "")
			Set:$Extract(reason, *)="." reason = $Extract(reason, 1, *-1)
			Set:reason?1"no answer within ".E reason = "none" _ $Extract(reason, 10, *)
			Set why = "no answer: " _ $Select(reason '= "": reason, 1: "none came")
		} ElseIf why = "" {
			Set why = "no answer: none came"
		}
		Set detail = ..Fit(what, why, $Select(why?1"no answer: ".E: ..#NOANSWER, 1: ..#AGAIN))
	} Else {
		Set detail = ..Fit(what, "HTTP " _ $Select(message '= "": message, 1: httpStatus), ..#AGAIN)
	}
	Quit $$$ERROR($$$GeneralError, detail)
}

/// A failure as a step's error: <var>detail</var> is <var>what</var> and the status's text.
ClassMethod Failed(sc As %Status, what As %String, Output detail As %String) As %Status
{
	Set detail = ..Fit(what, ..Text(sc), ..#AGAIN)
	Quit $$$ERROR($$$GeneralError, detail)
}

/// "s" unless <var>n</var> is 1.
ClassMethod Plural(n As %Integer) As %String
{
	Quit $Select(n = 1: "", 1: "s")
}

/// The text of a status, on one line, without its error number.
ClassMethod Text(sc As %Status) As %String
{
	Set text = $Translate($System.Status.GetErrorText(sc), $Char(13, 10), "  ")
	Set:text?1"ERROR #"1.N1": ".E text = $Piece(text, ": ", 2, *)
	Quit text
}

/// The correlation id of this uninstall's product calls: <code>c-</code> and 24 random lower-case hex characters.
ClassMethod Cid() As %String
{
	Quit "c-" _ $ZConvert(##class(%xsd.hexBinary).LogicalToXSD($System.Encryption.GenCryptRand(12)), "L")
}

}
