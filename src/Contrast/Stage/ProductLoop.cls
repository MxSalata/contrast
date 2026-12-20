/// <p><b>In short.</b> Runs the last first-start stage, <code>product_loop</code>: puts Contrast's items into the
/// product's production, builds the cubes, posts the KPI definitions and switches the services on. The stage runner
/// enters by <method>Run</method> and <method>Verify</method>; <method>Ready</method> is the readiness check
/// <code>production</code>. It never changes an item that does not carry the marker <code>Contrast:</code>, and what it
/// returns never carries a setting's value or the product's own error text.</p>
/// Stage <code>product_loop</code>, the last first-start stage, and readiness check <code>production</code>.
/// <p>The stage puts our fifteen items into the product's own production, sets the speed of the product's analysis queue,
/// sets how many Scenario Analysis runs the product runs at once and how often it starts queued ones, builds the
/// dashboard's cubes and the product's shipment cube, posts our KPI definitions, switches our services on,
/// sends the hand-offs that earlier stages queued once and has the product check the decision KPI for issues. Each step
/// is a method of its own, safe to repeat: it reads before it changes anything, corrects what is ours and leaves the
/// rest alone, so a second run changes nothing. The stage ends only once the dashboard's own check passes, so a start
/// never says it is ready while the dashboard is not.</p>
/// <p>An item is ours when its <code>Comment</code> starts with the marker <code>Contrast:</code>. An item with one of
/// our names and no marker is somebody else's: the stage stops and names it, before it changes anything.</p>
/// <p>A detail or a status this class returns is text it composed itself: it never carries a setting's value or the
/// product's own error text, since the runner prints it and the readiness route returns it.</p>
Class Contrast.Stage.ProductLoop [ Abstract ]
{

/// The product's production, which our items join. We ship no production of our own.
Parameter PRODUCTION = "SC.Core.BP.SCDefaultProduction";

/// The product's item that starts one issue analysis per call interval.
Parameter QUEUEITEM = "Queue Issue Analysis";

/// The text at the start of an item's comment that marks it as Contrast's.
Parameter MARKER = "Contrast:";

/// The event code of this stage's log lines.
Parameter EVENT = "product_loop";

/// The service whose pass sends the queued hand-offs.
Parameter WORKER = "Contrast.BS.HandoffWorker";

/// The product's shipment cube, which the two on-time KPIs read. The product fills it from its own task every minute,
/// so right after the data is loaded it may still be short; the stage builds it itself.
Parameter SHIPMENTCUBE = "SupplyShipmentCube";

/// The shipment cube's source table, for the check that it was built.
Parameter SHIPMENTTABLE = "SC_Data.SupplyShipment";

/// The issue KPI whose issues the stage has the product look for once the hand-offs are sent.
Parameter DECISIONKPI = "ContrastDecisionRequired";

/// Seconds the KPI step waits for the item an issue KPI sends its issues to, while it is enabled but not running yet.
Parameter ITEMSECONDS = 30;

/// Seconds the stage waits, while changed rows are still marked for the cubes, for the dashboard's check to pass. The
/// hand-off worker synchronises the cubes every 2 s and right after the stage sends the hand-offs, so a pass that
/// needs longer means the worker is not running.
Parameter BISECONDS = 30;

/// Times the check of our KPIs reads the product's list before it stops, 2 s apart, while the product's API does not
/// answer yet.
Parameter APITRIES = 10;

/// The weather container's address on Contrast's own network, the Docker route's default of
/// <code>CONTRAST_WEATHER_REPLAY_URL</code>.
Parameter REPLAYDEFAULT = "http://weather/fixture.json";

/// Times step (g) reads the humidity replay before it stops, while each read fails.
Parameter WEATHERTRIES = 3;

/// Seconds step (g) waits between two reads of the humidity replay.
Parameter WEATHERWAIT = 5;

/// Seconds after step (g)'s first read of the humidity replay past which it starts no other: a read that gets no answer
/// takes about 6 s (5 s for the request, then a 1 s try that tells a stalled feed from a refused one), so three reads
/// and the two waits between them end within this time.
Parameter WEATHERSECONDS = 30;

/// Times a cube build is tried before the step stops. The product's own task may be building its shipment cube at
/// the same moment.
Parameter BUILDTRIES = 3;

/// Times the running production is asked to take a change before a step stops, while a job of it does not stop in
/// the 10 s the product gives it.
Parameter UPDATETRIES = 3;

/// Seconds between two such requests.
Parameter UPDATEWAIT = 1;

/// The product's item that starts the queued Scenario Analysis runs, once per call interval. At the product's own
/// interval of 30 s a run waits up to 30 s before it starts.
Parameter SCOQUEUEITEM = "Queue Scenario Analysis";

/// The product's item whose pool of jobs runs the Scenario Analysis runs, one run per job.
Parameter SCORUNITEM = "Run Scenario Analysis";

/// The product's item that runs the issue analyses. The stage never changes it: it stays at its pool of one.
Parameter ISSUERUNITEM = "Run Issue Analysis";

/// The stage's body: the steps in order, stopping at the first error. <var>mode</var> is not used.
/// <p>On success <var>detail</var> says what now exists, for the progress line a person reads.</p>
ClassMethod Run(mode As %String = "", Output detail As %String) As %Status
{
	Set detail = ""
	Set sc = ..StepItems(.detail) Quit:$$$ISERR(sc) sc
	Set sc = ..StepInterval(.detail) Quit:$$$ISERR(sc) sc
	Set sc = ..StepScenarioItems(.detail) Quit:$$$ISERR(sc) sc
	Set sc = ..StepCubes(.detail)
	Set:$$$ISOK(sc) sc = ..StepKpis(.detail)
	Set:$$$ISOK(sc) sc = ##class(Contrast.Stage.Scenario).Run(.scoDetail)
	Set:$$$ISOK(sc) sc = ..StepTriggers(.detail)
	Set:$$$ISOK(sc) sc = ..StepHandoffs(.detail, .handled)
	Set:$$$ISOK(sc) sc = ..StepWeather(.detail)
	Set:$$$ISOK(sc) sc = ..StepReady(.detail)
	Quit:$$$ISERR(sc) ..StepFailed(sc, .detail)
	Set sc = ..StepRunning(.detail) Quit:$$$ISERR(sc) sc
	Quit $$$OK
}

/// A step after the interval failed with <var>sc</var>. Those steps wait on items that run only in the product's
/// production (the hand-off worker, which synchronises the cubes, and the item our KPIs send their issues to), so
/// while the production is not running that is the cause the reader is told, with the sentence of
/// <method>StepRunning</method>, and not the step's own symptom. Otherwise <var>sc</var> and <var>detail</var> stand.
ClassMethod StepFailed(sc As %Status, ByRef detail As %String) As %Status
{
	Quit:$$$ISOK(sc)||..ProductionRunning() sc
	Set detail = ..NotRunning()
	Quit ..Failed(detail)
}

/// The last step: the product's production runs. A production that is not running fails the stage, so the next start
/// runs it again instead of skipping it, with the sentence check <code>production</code> gives.
ClassMethod StepRunning(Output detail As %String) As %Status
{
	If '..ProductionRunning() {
		Set detail = ..NotRunning()
		Quit ..Failed(detail)
	}
	Set detail = "Contrast's items running in Supply Chain Orchestrator's production"
	Quit $$$OK
}

/// The sentence for the product's production when it is not running, the same as check <code>production</code>'s.
ClassMethod NotRunning() As %String [ Private ]
{
	Quit "Supply Chain Orchestrator's production " _ ..#PRODUCTION _ " is not running: " _ ..StartAgain("it")
}

/// The stage's verify: what the steps configure, read back, each failing with its own detail. It reads configuration,
/// our cubes and the product's shipment cube once the cube sync's mark is clear (<method>MarkCleared</method>), and the
/// KPI definitions the product holds (one list of their names); then the dashboard's own check, waited for as
/// <method>DashboardReady</method> says, and step (g)'s comparison. The product's two Scenario Analysis items are read
/// as the production's definition holds them (<method>ScenarioItemsDiffer</method>). It never reads what is
/// running: the analysis interval and the items' running state are check <code>production</code>'s. A failure here
/// on a later start stops that start, and the start after it runs the stage again, which puts back what was missing.
/// <p>When everything answers it takes a few seconds. Its waits are bounded: 30 s at most for the cube sync's mark,
/// about 170 s for the list of KPI definitions (10 reads of at most 15 s, 2 s apart), and about 85 s for the
/// dashboard's own check, so it ends within about 5 minutes whatever the product does.</p>
ClassMethod Verify(Output detail As %String) As %Status
{
	Set detail = ""
	Try {
		Do ..ItemTable(.items)
		Set class = ..MissingClass(.items)
		If class '= "" {
			Set detail = ##class(Contrast.Setup).Missing(class)
			Quit
		}
		Set production = ..Production()
		If '$IsObject(production) {
			Set detail = ..NoProduction()
			Quit
		}
		Do ..Index(production, .have)
		For n = 1:1:items {
			Set name = $List(items(n), 1)
			If '$Data(have(name), index) {
				Set detail = "the production item " _ name _ " is missing: " _ ..Again("adds it")
				Quit
			}
			Set item = production.Items.GetAt(index)
			If 'item.Enabled {
				Set detail = "the production item " _ name _ " is disabled: " _ ..Again("enables it")
				Quit
			}
			If '..Ours(item) || ..Differs(item, items(n)) {
				Set detail = "the production item " _ name _ " differs from what the install sets: " _ ..Again("sets it")
				Quit
			}
		}
		Quit:detail'=""
		If '$Data(^Contrast.Install("changes", ..#QUEUEITEM, "CallInterval")) {
			Set detail = "the first interval of the product's analysis queue was not kept: " _ ..Again("keeps it")
			Quit
		}
		Set detail = ..ScenarioItemsDiffer(production, .have)
		Quit:detail'=""
		If $Get(^Contrast.Config("triggers")) '= 1 {
			Set detail = "Contrast's services are not switched on: " _ ..Again("switches them on")
			Quit
		}
		If '..PassBuilt() {
			Set detail = ##class(Contrast.Setup).Missing(..#WORKER)
			Quit
		}
		Do ..MarkCleared()
		Set detail = ..CubesBuilt()
		Quit:detail'=""
		Set detail = ..KpisPosted()
		Quit:detail'=""
		Do ##class(Contrast.Stage.Scenario).Verify(.scoDetail)
		If '..DashboardReady(.why) {
			Set detail = ..NotReady(why)
			Quit
		}
		Set sc = ..VerifyWeather(.detail)
		Quit:detail'=""
		Set sc = ..VerifySource(.detail)
	} Catch ex {
		Do ##class(Contrast.Setup).LogFault(..#EVENT, ex.AsStatus())
		Set detail = ##class(Contrast.Setup).ReadWhy("Contrast's production items could not be checked")
	}
	If detail '= "" Quit ..Failed(detail)
	Set detail = "our fifteen production items present; analysis queue, triggers, cubes and KPIs set"
	Quit $$$OK
}

/// Readiness check <code>production</code>: the product's production runs; our fifteen items are enabled and running
/// and none is in error; the analysis queue's interval is the one the setting gives; and the four workflow roles
/// exist. <var>detail</var> is one plain sentence naming the first part that fails and the one thing to do, in the
/// words of the stage's own lines. It reads only, and never the stage's own record.
/// <p><var>figures</var>: <code>running</code> (the production runs; the readiness guard of the routes that need the
/// production reads it), <code>itemsRunning</code> (0 to 15) and <code>analysisIntervalSeconds</code> (empty when it
/// cannot be read).</p>
ClassMethod Ready(Output detail As %String, Output figures As %DynamicObject) As %Boolean
{
	Set detail = "", figures = {}
	Do figures.%Set("running", 0, "boolean")
	Do figures.%Set("itemsRunning", 0, "number")
	Do figures.%Set("analysisIntervalSeconds", "", "null")
	Try {
		Set running = ..ProductionRunning()
		Do figures.%Set("running", running, "boolean")
		Set interval = ..QueueInterval()
		Do:interval'="" figures.%Set("analysisIntervalSeconds", +interval, "number")
		Do ..ItemTable(.items)
		Set count = 0, failing = ""
		For n = 1:1:items {
			Set name = $List(items(n), 1), state = ..ItemState(name)
			If state = "running" {
				Set count = count + 1
			} ElseIf failing = "" {
				Set failing = "the production item " _ name _ " is " _ $Case(state, "missing": "missing: " _ ..Again("adds it"), "disabled": "disabled: " _ ..Again("enables it"), "error": "in error: read why in " _ ##class(Contrast.Log).#EVENTLOG, : "not running: " _ ..StartAgain("it"))
			}
		}
		Do figures.%Set("itemsRunning", count, "number")
		If 'running {
			Set detail = ..NotRunning()
			Quit
		}
		If failing '= "" {
			Set detail = failing
			Quit
		}
		Set want = ##class(Contrast.Setup).Setting("CONTRAST_ANALYSIS_INTERVAL_SECONDS")
		If interval = "" {
			Set detail = "the interval of the product's analysis queue " _ ..#QUEUEITEM _ " could not be read: " _ ..IntervalAgain()
			Quit
		}
		If +interval '= +want {
			Set detail = "the product's analysis queue runs every " _ (+interval) _ " s, not the CONTRAST_ANALYSIS_INTERVAL_SECONDS=" _ want _ " in force: " _ ..IntervalAgain()
			Quit
		}
		Do ##class(Contrast.Stage.Code).WorkflowTable(.members)
		Set role = ""
		For {
			Set role = $Order(members(role))
			Quit:role=""
			If '##class(EnsLib.Workflow.RoleDefinition).%ExistsId(role) {
				Set detail = "the workflow role " _ role _ " is missing: add it again in the Management Portal (Interoperability > Manage > Workflow > Workflow Roles, namespace SC), or " _ ##class(Contrast.Setup).FromClean()
				Quit
			}
		}
		Quit:detail'=""
		Set detail = "Production and our fifteen items running."
	} Catch ex {
		Do ##class(Contrast.Setup).LogFault(..#EVENT, ex.AsStatus())
		Set detail = ##class(Contrast.Setup).ReadWhy("the state of Supply Chain Orchestrator's production could not be read")
	}
	If detail = "Production and our fifteen items running." Quit 1
	// A readiness detail is one sentence with its full stop.
	Set detail = detail_"."
	Quit 0
}

/// Step (a): our fifteen items in the product's production. All fifteen names and their markers are read before anything
/// changes, so a clash found late leaves nothing half done. A missing item is added; one of ours is corrected to
/// what <method>ItemTable</method> gives, and a setting an earlier version set on it and the table no longer lists
/// (<method>Retired</method>) is removed. The production is saved and updated only when something changed.
ClassMethod StepItems(Output detail As %String) As %Status
{
	Set detail = ""
	Try {
		Do ..ItemTable(.items)
		Set class = ..MissingClass(.items)
		If class '= "" {
			Set detail = ##class(Contrast.Setup).Missing(class)
			Quit
		}
		Set production = ..Production()
		If '$IsObject(production) {
			Set detail = ..NoProduction()
			Quit
		}
		Do ..Index(production, .have)
		For n = 1:1:items {
			Set name = $List(items(n), 1)
			If $Data(have(name), index), '..Ours(production.Items.GetAt(index)) {
				Set detail = "the production item " _ name _ " exists and is not Contrast's: rename or remove it in the Management Portal (Interoperability > Configure > Production)"
				Quit
			}
		}
		Quit:detail'=""
		Set (added, corrected) = 0, gone = ""
		For n = 1:1:items {
			Set name = $List(items(n), 1)
			If $Data(have(name), index) {
				Set item = production.Items.GetAt(index)
				If ..Differs(item, items(n)) || 'item.Enabled {
					Do ..Apply(item, items(n), .removed)
					Set corrected = corrected + 1, p = 0
					While $ListNext(removed, p, one) {
						Set gone = gone _ $ListBuild(name _ " " _ one)
					}
				}
			} Else {
				Set item = ##class(Ens.Config.Item).%New()
				Set item.Name = name
				Do ..Apply(item, items(n))
				Do production.Items.Insert(item)
				Set added = added + 1
			}
		}
		If added + corrected {
			Set detail = ..Commit(production, "Contrast's items could not be saved in the product's production", "Contrast's items are saved, but the running production did not take them")
			Quit:detail'=""
			Do ##class(Contrast.Log).Write("info", ..#EVENT, "items added " _ added _ ", corrected " _ corrected _ $Select(gone = "": "", 1: "; removed settings no longer used: " _ $ListToString(gone, ", ")))
		}
	} Catch ex {
		Do ##class(Contrast.Setup).LogFault(..#EVENT, ex.AsStatus())
		Set detail = ##class(Contrast.Setup).ReadWhy("Contrast's items could not be added to the product's production")
	}
	If detail '= "" Quit ..Failed(detail)
	Set detail = "our fifteen production items present"
	Quit $$$OK
}

/// Step (b): the product's analysis queue runs every <code>CONTRAST_ANALYSIS_INTERVAL_SECONDS</code> seconds. The
/// interval it had before our first change is kept once, in <code>^Contrast.Install("changes")</code>, and never
/// overwritten afterwards, so an uninstall can put it back. When neither the item nor the running production holds
/// an interval, the one kept is the default of the item's adapter; when that cannot be read either, the step stops
/// before it changes anything, so an empty interval is never kept. Nothing else of the item changes.
/// <code>AtStart</code> calls this step at every start, so an interval changed by hand is set back.
/// <p>The running production takes the interval through <method>Update</method>, which asks again when the queue's
/// job did not stop in time. It is asked when the step changed the item, and also when the item already holds the
/// interval while the running queue still holds another, which is what an update the job did not stop for leaves
/// behind: the step's next run then puts it right.</p>
/// <p>A failure's detail is one sentence a person reads both on the stage's line and on the closing line of a later
/// start: what could not be done, why in plain words, and where the error line is (<method>IntervalFailed</method>).</p>
ClassMethod StepInterval(Output detail As %String) As %Status
{
	Set detail = "", why = ""
	Try {
		Set seconds = ##class(Contrast.Setup).Setting("CONTRAST_ANALYSIS_INTERVAL_SECONDS")
		If (seconds '? 1.5N) || (+seconds < 1) {
			Set why = ##class(Contrast.Setup).BadSetting("CONTRAST_ANALYSIS_INTERVAL_SECONDS", seconds, "is not 1 to 99999 whole seconds", "2")
			Quit
		}
		Set production = ..Production()
		If '$IsObject(production) {
			Set why = ..NoProduction()
			Quit
		}
		Do ..Index(production, .have)
		If '$Data(have(..#QUEUEITEM), index) {
			Set why = "the product's analysis queue, item " _ ..#QUEUEITEM _ ", is missing from " _ ..#PRODUCTION _ ": " _ ##class(Contrast.Setup).FromClean()
			Quit
		}
		Set item = production.Items.GetAt(index)
		Set current = ..SettingOf(item, "Adapter", "CallInterval", .found)
		If 'found || (current = "") Set current = $Get(^Ens.Runtime("ConfigItem", ..#QUEUEITEM, "Setting", "Adapter", "CallInterval"))
		If current = "" Set current = ..AdapterDefault(item.ClassName, "CallInterval")
		If '$Data(^Contrast.Install("changes", ..#QUEUEITEM, "CallInterval")) {
			If current = "" {
				Set why = "the interval of the product's analysis queue could not be read, so nothing was changed: " _ ##class(Contrast.Setup).FromClean()
				Quit
			}
			Set ^Contrast.Install("changes", ..#QUEUEITEM, "CallInterval") = current
		}
		Set changed = (current = "") || (+current '= +seconds), sc = $$$OK, notStopped = 0
		If changed {
			Do ..SetSetting(item, "Adapter", "CallInterval", +seconds)
			Set sc = production.%Save()
		}
		Set running = $Get(^Ens.Runtime("ConfigItem", ..#QUEUEITEM, "Setting", "Adapter", "CallInterval"))
		If $$$ISOK(sc) && (changed || ((running '= "") && (+running '= +seconds))) && ..ProductionRunning() {
			Set sc = ..Update(.notStopped)
			Set:$$$ISOK(sc) changed = 1
		}
		If $$$ISERR(sc) {
			Do ##class(Contrast.Setup).LogFault(..#EVENT, sc)
			Set why = $Select(notStopped: ..QueueNotStopped(), 1: ##class(Contrast.Setup).ReadWhy("the product's production did not take the analysis interval"))
			Quit
		}
		Do:changed ##class(Contrast.Log).Write("info", ..#EVENT, "analysis interval set")
	} Catch ex {
		Do ##class(Contrast.Setup).LogFault(..#EVENT, ex.AsStatus())
		Set why = ##class(Contrast.Setup).ReadWhy("the product's production did not take the analysis interval")
	}
	If why '= "" Quit ..IntervalFailed(why, .detail)
	Set detail = "analysis queue interval set"
	Quit $$$OK
}

/// The sentence of <method>StepInterval</method> when the queue's job did not stop for any of the requests. The
/// interval is saved by then, and the step's next run has the running production take it: the next start on the
/// Docker route, the next run of the install on the package manager's route. Nothing the person set is wrong.
ClassMethod QueueNotStopped() As %String [ Private ]
{
	Quit "the product's analysis queue was busy and did not take its new interval in time: " _ ..Again("sets it")
}

/// Has the running production take what its definition holds now, with the product's own update, which stops the job
/// of each changed item and starts it again. The product waits 10 s for a job to stop; a job that is inside a call
/// when it is asked may not answer in that time, and the product then withdraws the request, leaves the job running
/// with its old settings and fails the update. So the update is asked again after <parameter>UPDATEWAIT</parameter>
/// s, <parameter>UPDATETRIES</parameter> times in all, each new request written as one info line. Any other failure
/// is returned at once. <var>notStopped</var> is 1 when the status returned is a job that did not stop.
ClassMethod Update(Output notStopped As %Boolean) As %Status [ Private ]
{
	Set notStopped = 0, sc = $$$OK
	For try = 1:1:..#UPDATETRIES {
		Set sc = ##class(Ens.Director).UpdateProduction()
		Set notStopped = $$$ISERR(sc) && ($System.Status.GetErrorCodes(sc) [ "ErrJobNotStopped")
		Quit:'notStopped||(try=..#UPDATETRIES)
		Do ##class(Contrast.Log).Write("info", ..#EVENT, "a job of the production did not stop in time for an update; asked again")
		Hang ..#UPDATEWAIT
	}
	Quit sc
}

/// The failure of <method>StepInterval</method>: <var>detail</var> becomes <var>why</var>, the sentence that says what
/// is wrong and what to change, written as one error line, and the error status carries it.
ClassMethod IntervalFailed(why As %String, Output detail As %String) As %Status [ Private ]
{
	Set detail = why
	Quit ..Failed(detail)
}

/// The sentence for a product's production that cannot be opened: the product itself is not whole.
ClassMethod NoProduction() As %String [ Private ]
{
	Quit "the product's production " _ ..#PRODUCTION _ " could not be opened: " _ ##class(Contrast.Setup).FromClean()
}

/// What puts right a part of the stage that a later check finds missing or changed: the stage runs again, and
/// <var>does</var> says what it does to it.
ClassMethod Again(does As %String) As %String [ Private ]
{
	If $Get(^Contrast.Config("route")) = "docker" Quit "start Contrast again, and the stage " _ does _ " again"
	Quit "run the install again, which " _ does _ " again"
}

/// What starts the product's production, or an item of it, again: on the Docker route a new start of Contrast, since
/// the instance starts the production whenever it starts; on the package manager's route the Management Portal's page
/// of the production. <var>what</var> is the word for it in the sentence.
ClassMethod StartAgain(what As %String) As %String [ Private ]
{
	If $Get(^Contrast.Config("route")) = "docker" Quit "start Contrast again, and the instance starts " _ what
	Quit "start " _ what _ " in the Management Portal (Interoperability > Configure > Production, namespace SC)"
}

/// What sets the analysis queue's interval from the setting again: the step after the stages, which every start runs
/// on the Docker route and every install runs on the package manager's route.
ClassMethod IntervalAgain() As %String [ Private ]
{
	If $Get(^Contrast.Config("route")) = "docker" Quit "start Contrast again, which sets it from that setting"
	Quit "run the install again, which sets it from that setting"
}

/// Step (b), continued: the product runs the Scenario Analysis runs Contrast starts side by side and starts them
/// soon. Its item <parameter>SCORUNITEM</parameter> gets a pool of <code>CONTRAST_SCO_POOL</code> jobs, so that many
/// runs go at once, and its item <parameter>SCOQUEUEITEM</parameter> the call interval
/// <code>CONTRAST_SCO_POLL_SECONDS</code>, so a queued run waits at most that long before it starts (the product's
/// own interval is 30 s). <parameter>ISSUERUNITEM</parameter> is never touched.
/// <p>The pool and the interval each item had before our first change are kept once, in
/// <code>^Contrast.Install("changes", item, "PoolSize")</code> and <code>^Contrast.Install("changes", item,
/// "CallInterval")</code>, and never overwritten afterwards, so the uninstall puts them back
/// (<method>PutScenarioItemsBack</method>). When a first value cannot be read the step stops before it changes
/// anything. The production is saved when an item changed, and the running production takes it through
/// <method>Update</method>, as <method>StepInterval</method> does; it is also asked when the item holds the interval
/// while the running queue still holds another. Nothing else of either item changes.</p>
ClassMethod StepScenarioItems(Output detail As %String) As %Status
{
	Set detail = "", why = ""
	Try {
		Set pool = ##class(Contrast.Setup).Setting("CONTRAST_SCO_POOL")
		If (pool '? 1.2N) || (+pool < 1) || (+pool > 16) {
			Set why = ##class(Contrast.Setup).BadSetting("CONTRAST_SCO_POOL", pool, "is not 1 to 16 jobs", "4")
			Quit
		}
		Set poll = ##class(Contrast.Setup).Setting("CONTRAST_SCO_POLL_SECONDS")
		If (poll '? 1.5N) || (+poll < 1) {
			Set why = ##class(Contrast.Setup).BadSetting("CONTRAST_SCO_POLL_SECONDS", poll, "is not 1 to 99999 whole seconds", "2")
			Quit
		}
		Set production = ..Production()
		If '$IsObject(production) {
			Set why = ..NoProduction()
			Quit
		}
		Do ..Index(production, .have)
		Set why = ..ScenarioItemMissing(.have)
		Quit:why'=""
		Set run = production.Items.GetAt(have(..#SCORUNITEM)), queue = production.Items.GetAt(have(..#SCOQUEUEITEM))
		Set firstPool = run.PoolSize
		Set firstPoll = ..SettingOf(queue, "Adapter", "CallInterval", .found)
		If 'found || (firstPoll = "") Set firstPoll = $Get(^Ens.Runtime("ConfigItem", ..#SCOQUEUEITEM, "Setting", "Adapter", "CallInterval"))
		If firstPoll = "" Set firstPoll = ..AdapterDefault(queue.ClassName, "CallInterval")
		Set keptPool = $Data(^Contrast.Install("changes", ..#SCORUNITEM, "PoolSize")), keptPoll = $Data(^Contrast.Install("changes", ..#SCOQUEUEITEM, "CallInterval"))
		If ('keptPool && (firstPool '? 1.N)) || ('keptPoll && (firstPoll '? 1.N)) {
			Set why = "the first settings of the product's Scenario Analysis items could not be read, so nothing was changed: " _ ##class(Contrast.Setup).FromClean()
			Quit
		}
		Set:'keptPool ^Contrast.Install("changes", ..#SCORUNITEM, "PoolSize") = firstPool
		Set:'keptPoll ^Contrast.Install("changes", ..#SCOQUEUEITEM, "CallInterval") = firstPoll
		Set changed = 0, sc = $$$OK, notStopped = 0
		If +run.PoolSize '= +pool {
			Set run.PoolSize = +pool, changed = 1
		}
		Set held = ..SettingOf(queue, "Adapter", "CallInterval", .found)
		If 'found || (+held '= +poll) {
			Do ..SetSetting(queue, "Adapter", "CallInterval", +poll)
			Set changed = 1
		}
		Set:changed sc = production.%Save()
		Set running = $Get(^Ens.Runtime("ConfigItem", ..#SCOQUEUEITEM, "Setting", "Adapter", "CallInterval"))
		If $$$ISOK(sc) && (changed || ((running '= "") && (+running '= +poll))) && ..ProductionRunning() {
			Set sc = ..Update(.notStopped)
			Set:$$$ISOK(sc) changed = 1
		}
		If $$$ISERR(sc) {
			Do ##class(Contrast.Setup).LogFault(..#EVENT, sc)
			Set why = $Select(notStopped: "the product's Scenario Analysis items were busy and did not take their new settings in time: " _ ..Again("sets them"), 1: ##class(Contrast.Setup).ReadWhy("the product's production did not take the Scenario Analysis settings"))
			Quit
		}
		Do:changed ##class(Contrast.Log).Write("info", ..#EVENT, "scenario analysis pool and queue interval set")
	} Catch ex {
		Do ##class(Contrast.Setup).LogFault(..#EVENT, ex.AsStatus())
		Set why = ##class(Contrast.Setup).ReadWhy("the product's production did not take the Scenario Analysis settings")
	}
	If why '= "" Quit ..IntervalFailed(why, .detail)
	Set detail = "scenario analysis pool and queue interval set"
	Quit $$$OK
}

/// The sentence for the first of the product's two Scenario Analysis items that <var>have</var> (as
/// <method>Index</method> fills it) does not hold, or "" when both are there.
ClassMethod ScenarioItemMissing(ByRef have) As %String [ Private ]
{
	For name = ..#SCORUNITEM, ..#SCOQUEUEITEM {
		Return:'$Data(have(name)) "the product's Scenario Analysis item " _ name _ " is missing from " _ ..#PRODUCTION _ ": " _ ##class(Contrast.Setup).FromClean()
	}
	Quit ""
}

/// For the stage's verify: the first pool and interval of the product's two Scenario Analysis items were kept, and
/// the items in <var>production</var> hold the pool and interval the settings give. Returns the first that fails, as a
/// sentence with what to do, or "" when all hold. It reads the production's definition, never the running jobs.
ClassMethod ScenarioItemsDiffer(production As Ens.Config.Production, ByRef have) As %String [ Private ]
{
	Set out = ..ScenarioItemMissing(.have)
	Quit:out'="" out
	If '$Data(^Contrast.Install("changes", ..#SCORUNITEM, "PoolSize")) || '$Data(^Contrast.Install("changes", ..#SCOQUEUEITEM, "CallInterval")) {
		Quit "the first settings of the product's Scenario Analysis items were not kept: " _ ..Again("keeps them")
	}
	Set pool = ##class(Contrast.Setup).Setting("CONTRAST_SCO_POOL"), poll = ##class(Contrast.Setup).Setting("CONTRAST_SCO_POLL_SECONDS")
	If +production.Items.GetAt(have(..#SCORUNITEM)).PoolSize '= +pool {
		Quit "the product's Scenario Analysis item " _ ..#SCORUNITEM _ " differs from what the install sets: " _ ..Again("sets it")
	}
	Set value = ..SettingOf(production.Items.GetAt(have(..#SCOQUEUEITEM)), "Adapter", "CallInterval", .found)
	If 'found || (+value '= +poll) {
		Quit "the product's Scenario Analysis item " _ ..#SCOQUEUEITEM _ " differs from what the install sets: " _ ..Again("sets it")
	}
	Quit ""
}

/// For the uninstall: sets, unsaved, the pool of <parameter>SCORUNITEM</parameter> and the call interval of
/// <parameter>SCOQUEUEITEM</parameter> in <var>production</var> back to the values
/// <method>StepScenarioItems</method> kept before its first change. An item with no value kept is left as it is.
/// Returns 1 when it changed either item; the caller saves the production and has the running production take it.
ClassMethod PutScenarioItemsBack(production As Ens.Config.Production) As %Boolean
{
	Set changed = 0
	Quit:'$IsObject(production) changed
	Do ..Index(production, .have)
	Set pool = $Get(^Contrast.Install("changes", ..#SCORUNITEM, "PoolSize"))
	If (pool '= "") && $Data(have(..#SCORUNITEM), index) {
		Set item = production.Items.GetAt(index)
		If item.PoolSize '= pool {
			Set item.PoolSize = pool, changed = 1
		}
	}
	Set poll = $Get(^Contrast.Install("changes", ..#SCOQUEUEITEM, "CallInterval"))
	If (poll '= "") && $Data(have(..#SCOQUEUEITEM), index) {
		Set item = production.Items.GetAt(index)
		Set value = ..SettingOf(item, "Adapter", "CallInterval", .found)
		If 'found || (value '= poll) {
			Do ..SetSetting(item, "Adapter", "CallInterval", poll)
			Set changed = 1
		}
	}
	Quit changed
}

/// Step (c): the dashboard's five cubes (<class>Contrast.BI.Dashboard</class> <code>CUBES</code>, the two over the
/// product's records first), then the product's shipment cube. Each is built whole, outside any transaction, so it
/// holds every row its table holds now; a build that fails is tried again, <parameter>BUILDTRIES</parameter> times in
/// all. Then the shipment cube's facts are counted: when the 17 tables hold exactly the rows of the contest data, the
/// cube must hold one fact per supply shipment; otherwise the count is only recorded. The count and whether it was
/// checked are kept in <code>^Contrast.Install("shipmentFacts")</code> as JSON, and written as one line of our log.
/// Last, the dashboard's damp spells are set to the weather source in use, since a compile of the dashboard's class
/// sets them back to the fixture.
ClassMethod StepCubes(Output detail As %String) As %Status
{
	Set detail = ""
	Try {
		Set cubes = ##class(Contrast.BI.Dashboard).#CUBES, built = 0
		For i = 1:1:$Length(cubes, ",") {
			Set cube = $Piece($Piece(cubes, ",", i), ":")
			Set detail = ..Build(cube, "the cube " _ cube _ " could not be built")
			Quit:detail'=""
			Set built = built + 1
		}
		Quit:detail'=""
		Set detail = ..Build(..#SHIPMENTCUBE, "Supply Chain Orchestrator's cube " _ ..#SHIPMENTCUBE _ " could not be built")
		Quit:detail'=""
		Set facts = +##class(%DeepSee.Utils).%GetCubeFactCount(..#SHIPMENTCUBE)
		Set checked = ..ContestCounts(.shipments)
		Set ^Contrast.Install("shipmentFacts") = {"facts": (facts), "checked": (checked), "shipments": (shipments)}.%ToJSON()
		Do ##class(Contrast.Log).Write("info", ..#EVENT, "cubes built " _ (built + 1) _ "; " _ ..#SHIPMENTCUBE _ " holds " _ facts _ " facts, " _ $Select(checked: "checked", 1: "recorded"))
		If checked && (facts '= shipments) {
			Set detail = "Supply Chain Orchestrator's cube " _ ..#SHIPMENTCUBE _ " holds " _ facts _ " shipments, not the " _ shipments _ " loaded: " _ ..Again("builds it")
			Quit
		}
		Set sc = ##class(Contrast.BI.Dashboard).FollowSource(##class(Contrast.Weather.Status).SourceInUse())
		If $$$ISERR(sc) {
			Do ##class(Contrast.Setup).LogFault(..#EVENT, sc)
			Set detail = ##class(Contrast.Setup).ReadWhy("the dashboard's damp spells could not be set to the weather source in use")
		}
	} Catch ex {
		Do ##class(Contrast.Setup).LogFault(..#EVENT, ex.AsStatus())
		Set detail = ##class(Contrast.Setup).ReadWhy("the dashboard's cubes could not be built")
	}
	If detail '= "" Quit ..Failed(detail)
	Set detail = "cubes built"
	Quit $$$OK
}

/// Builds cube <var>cube</var> whole, trying again after 2 s when a build fails, <parameter>BUILDTRIES</parameter>
/// times in all. Returns "" once it is built; otherwise logs the last error and returns <var>failed</var> with where to
/// read why.
ClassMethod Build(cube As %String, failed As %String) As %String [ Private ]
{
	For try = 1:1:..#BUILDTRIES {
		Try {
			Set sc = ##class(%DeepSee.Utils).%BuildCube(cube, 0, 0)
		} Catch ex {
			Set sc = ex.AsStatus()
		}
		Quit:$$$ISOK(sc)
		Hang:try<..#BUILDTRIES 2
	}
	Quit:$$$ISOK(sc) ""
	Do ##class(Contrast.Setup).LogFault(..#EVENT, sc)
	Quit ##class(Contrast.Setup).ReadWhy(failed)
}

/// 1 when the 17 tables the contest data loads hold exactly its rows, so the shipment cube's facts can be checked;
/// <var>shipments</var> is then the count of supply shipments it loads, else the count the table holds.
ClassMethod ContestCounts(Output shipments As %Integer) As %Boolean [ Private ]
{
	Set shipments = "", same = 1
	$$$ThrowOnError(##class(Contrast.Stage.Data).Counts(.counts))
	Set iter = ##class(Contrast.Import.Check).Files().%GetIterator()
	While iter.%GetNext(, .file) {
		If file.table = "SupplyShipment" Set shipments = file.rows
		If counts.%Get(file.table) '= file.rows Set same = 0
	}
	If 'same Set shipments = +counts.%Get("SupplyShipment")
	Quit same
}

/// Step (d): our KPI definitions, each from its file in <code>config/kpi/</code>, in the order
/// <class>Contrast.Product.Kpi</class> <code>Expected</code> gives: the value KPIs first, then the issue KPIs, with the
/// decision KPI left out under <code>CONTRAST_ISSUE_ROUTE=api</code> and the damp spell KPI when the humidity route in
/// force is <code>api</code>. Before an issue KPI, the production item its <code>analysisService</code> names must be
/// enabled and running (it is waited for, <parameter>ITEMSECONDS</parameter> s at most, while it is starting): an
/// issue KPI that names no running item leaves its issues with no analysis. Each definition is read by name first:
/// absent, it is posted; equal on every field our file holds, nothing is sent; different, the step stops with the
/// refusal of an install over changed KPIs, which only a file of ours changed on a kept volume can meet. So a second
/// run posts nothing and changes nothing.
ClassMethod StepKpis(Output detail As %String) As %Status
{
	Set detail = "", (posted, equal) = 0
	Try {
		Set names = ##class(Contrast.Product.Kpi).Expected()
		For i = 1:1:$ListLength(names) {
			Set name = $List(names, i)
			Set sc = ##class(Contrast.Product.Kpi).FileDefinition(name, .file)
			If $$$ISERR(sc) {
				Set detail = "config/kpi/" _ name _ ".json is missing or incomplete in this build: " _ ##class(Contrast.Setup).PutBack("config/kpi/" _ name _ ".json", 1)
				Quit
			}
			If file.%Get("issueKpi") {
				Set item = file.%Get("analysisService"), state = ..WaitItem(item)
				If state '= "running" {
					Set detail = ..ItemSentence(item, state)
					Quit
				}
			}
			Set sc = ##class(Contrast.Product.Kpi).PostFile(name, ##class(Contrast.API.Errors).NewCid(), .outcome, .why)
			If outcome = "posted" {
				Set posted = posted + 1
			} ElseIf outcome = "equal" {
				Set equal = equal + 1
			} ElseIf outcome = "differs" {
				Do ##class(Contrast.Log).Write("error", ..#EVENT, why)
				Set detail = "KPI " _ name _ " in Supply Chain Orchestrator differs from its file: remove the instance's Contrast KPIs by hand, or " _ ..FreshStart()
				Quit
			} Else {
				Do ##class(Contrast.Setup).LogFault(..#EVENT, sc)
				Set detail = ##class(Contrast.Setup).ReadWhy("Supply Chain Orchestrator did not take KPI " _ name)
				Quit
			}
		}
		Quit:detail'=""
		Do:posted ##class(Contrast.Log).Write("info", ..#EVENT, "KPIs posted " _ posted _ ", already there " _ equal)
	} Catch ex {
		Do ##class(Contrast.Setup).LogFault(..#EVENT, ex.AsStatus())
		Set detail = ##class(Contrast.Setup).ReadWhy("Contrast's KPIs could not be posted to Supply Chain Orchestrator")
	}
	If detail '= "" Quit ..Failed(detail)
	Set detail = posted _ " KPI" _ $Select(posted = 1: "", 1: "s") _ " posted, " _ equal _ " already there"
	Quit $$$OK
}

/// The state of production item <var>name</var>, as <method>ItemState</method> gives it, once it is running or after
/// <parameter>ITEMSECONDS</parameter> s while it is enabled and starting. A missing, disabled or failing item is not
/// waited for.
ClassMethod WaitItem(name As %String) As %String [ Private ]
{
	Set state = ..ItemState(name)
	For i = 1:1:..#ITEMSECONDS {
		Quit:state'="stopped"
		Hang 1
		Set state = ..ItemState(name)
	}
	Quit state
}

/// The sentence for production item <var>name</var> in state <var>state</var>, which is not <code>running</code>:
/// what is wrong with it and the one thing that puts it right, in the words of check <code>production</code>.
ClassMethod ItemSentence(name As %String, state As %String) As %String [ Private ]
{
	Quit "the production item " _ name _ " is " _ $Case(state, "missing": "missing: " _ ..Again("adds it"), "disabled": "disabled: " _ ..Again("enables it"), "error": "in error: read why in " _ ##class(Contrast.Log).#EVENTLOG, : "not running: " _ ..StartAgain("it"))
}

/// The remedy when the instance holds something of ours that the stage may not overwrite: a fresh container on the
/// Docker route, a fresh instance on the package manager's.
ClassMethod FreshStart() As %String [ Private ]
{
	If $Get(^Contrast.Config("route")) = "docker" Quit "start a fresh container with docker compose down -v"
	Quit ##class(Contrast.Setup).FreshInstance()
}

/// The dashboard's own check, the last step, after the weather pass has added the damp spells: it must pass before
/// the stage ends, waited for as <method>DashboardReady</method> says. Once it passes, the cube rebuilds that the flag
/// syncs skipped while it did not are queued as flag syncs, which rebuild the cubes and have the product check its
/// issue KPIs again.
ClassMethod StepReady(Output detail As %String) As %Status
{
	Set detail = ""
	Try {
		If '..DashboardReady(.why) {
			Set detail = ..NotReady(why)
			Quit
		}
		Set sc = ##class(Contrast.Handoff.DecisionFlagSync).QueueRebuild(1)
		If $$$ISOK(sc) Set sc = ##class(Contrast.Handoff.HumidityFlagSync).QueueRebuild(1)
		If $$$ISERR(sc) {
			Do ##class(Contrast.Setup).LogFault(..#EVENT, sc)
			Set detail = ##class(Contrast.Setup).ReadWhy("the cube rebuilds that waited for the dashboard could not be queued")
		}
	} Catch ex {
		Do ##class(Contrast.Setup).LogFault(..#EVENT, ex.AsStatus())
		Set detail = ##class(Contrast.Setup).ReadWhy("the dashboard could not be checked")
	}
	If detail '= "" Quit ..Failed(detail)
	Set detail = "dashboard ready"
	Quit $$$OK
}

/// 1 when the dashboard's own check (<class>Contrast.BI.Dashboard</class> <code>Ready</code>) passes. While it fails
/// and changed rows are still marked for the cubes (<code>^Contrast.CubeDirty</code> set), it is asked again every
/// second for <parameter>BISECONDS</parameter> s at most, since the hand-off worker clears the mark within seconds.
/// While it fails because the product's list of KPIs did not answer, it is asked again every 2 s,
/// <parameter>APITRIES</parameter> times in all, as <method>KpisPosted</method> does. Each check waits 3 s at most for
/// that list, so the wait ends within about 85 s. When it fails because a cube reads as not built (under load a cube
/// built a moment before can still count no facts), that cube is built once more with <method>Build</method> and the
/// check asked again, once in all. <var>why</var> is the check's own sentence when it fails.
ClassMethod DashboardReady(Output why As %String) As %Boolean
{
	Set why = "", passed = ##class(Contrast.BI.Dashboard).Ready(.why)
	Set started = $ZHorolog, tries = 1, unread = ##class(Contrast.BI.Dashboard).#UNREADKPIS, rebuilt = 0
	For {
		Quit:passed
		Set seconds = $ZHorolog - started
		// A wait that spans midnight reads a negative difference.
		If seconds < 0 Set seconds = seconds + 86400
		If $Data(^Contrast.CubeDirty) && (seconds < ..#BISECONDS) {
			Hang 1
		} ElseIf (why = unread) && (tries < ..#APITRIES) {
			Set tries = tries + 1
			Hang 2
		} ElseIf 'rebuilt && (why ? 1"Cube "1.E1" is not built.") {
			// The cube the check names is built again, once; a build that fails leaves the check to say so.
			Set rebuilt = 1, cube = $Piece($Extract(why, 6, *), " is not built.")
			Do ..Build(cube, "the cube " _ cube _ " could not be built")
		} Else {
			Quit
		}
		Set passed = ##class(Contrast.BI.Dashboard).Ready(.why)
	}
	Quit passed
}

/// Waits while changed rows are marked for the cubes (<code>^Contrast.CubeDirty</code> set), checking every second,
/// <parameter>BISECONDS</parameter> s at most; the hand-off worker synchronises the cubes and clears the mark within
/// seconds. 1 when the mark is clear.
ClassMethod MarkCleared() As %Boolean
{
	For i = 1:1:..#BISECONDS {
		Quit:'$Data(^Contrast.CubeDirty)
		Hang 1
	}
	Quit '$Data(^Contrast.CubeDirty)
}

/// The stage's sentence when the dashboard's check fails with <var>why</var>: what is wrong, then what puts it right,
/// which is the stage posting a missing KPI, checking again what could not be read, or building the cubes.
ClassMethod NotReady(why As %String) As %String [ Private ]
{
	Set why = $ZStrip(why, ">", ".")
	// Only a first word in sentence case loses its capital, so "KPI" stays as it is.
	If $Extract(why, 2) ? 1L Set why = $ZConvert($Extract(why), "L") _ $Extract(why, 2, *)
	Set does = $Select(why ? 1"KPI ".E1" is not posted": "posts it", why [ "could not be read": "checks it", 1: "builds it")
	Quit "the dashboard is not ready (" _ why _ "): " _ ..Again(does)
}

/// Step (g): with the weather source <code>fixture</code>, first the package's recording against its checksum file
/// (<class>Contrast.Weather.Fixture</class> <code>Unchanged</code>), which stops the step with
/// <method>RecordingChanged</method>'s sentence when they differ; then one weather pass (the one the weather service makes,
/// waiting for a pass already running), which reads the humidity replay from its feed. A read that fails is tried
/// again <parameter>WEATHERWAIT</parameter> seconds later, <parameter>WEATHERTRIES</parameter> times in all, and no try
/// starts once <parameter>WEATHERSECONDS</parameter> seconds have passed since the first; then the step stops with a
/// sentence naming the address and what to do for that kind of failure (<method>ReplayNotRead</method>). Then the
/// stored episodes and the base workspace's humidity decision are compared with the <code>expected</code> block of the
/// package's own copy (<class>Contrast.Weather.Fixture</class> <code>Match</code>). With
/// humidity settings other than <code>expected.with</code> the comparison is recorded, not checked. The result is kept
/// in <code>^Contrast.Install("weatherMatch")</code> at every run, as JSON: <code>matched</code>, <code>checked</code>,
/// <code>field</code> (the first that differs, or ""), <code>at</code> (UTC) and <code>with</code> (the two settings in
/// force). A difference stops the step, naming the field. Then the base workspace's humidity figure is written from
/// the readings now stored (<method>HumidityRow</method>). With another source nothing runs.
ClassMethod StepWeather(Output detail As %String) As %Status
{
	Set detail = ""
	Quit:##class(Contrast.Weather.Status).SourceInUse()'="fixture" $$$OK
	If '##class(Contrast.Weather.Fixture).Unchanged(.why) {
		Set detail = ..RecordingChanged(why)
		Quit ..Failed(detail)
	}
	Try {
		Set first = $ZHorolog, tries = 0, cid = ##class(Contrast.API.Errors).NewCid()
		For {
			Set tries = tries + 1
			Set sc = ##class(Contrast.Weather.Service).Pass(##class(Contrast.Weather.Service).#WAITSECONDS, cid, .pass)
			Quit:$$$ISERR(sc)
			Quit:'$IsObject(pass)||(pass.fetch'="failed")
			Quit:tries>=..#WEATHERTRIES
			Quit:(($ZHorolog - first) + ..#WEATHERWAIT)>=..#WEATHERSECONDS
			Hang ..#WEATHERWAIT
		}
		If $$$ISERR(sc) {
			Do ##class(Contrast.Setup).LogFault(..#EVENT, sc)
			Set detail = ##class(Contrast.Setup).ReadWhy("the humidity readings of the fixture could not be read")
			Quit
		}
		If pass.fetch = "failed" {
			Set detail = ..ReplayNotRead(pass.message, pass.kind)
			Quit
		}
		Set matched = ##class(Contrast.Weather.Fixture).Match(.field, .checked)
		Set with = {}
		Do with.%Set("CONTRAST_HUMIDITY_THRESHOLD_PCT", +##class(Contrast.Setup).Setting("CONTRAST_HUMIDITY_THRESHOLD_PCT"), "number")
		Do with.%Set("CONTRAST_HUMIDITY_MIN_HOURS", +##class(Contrast.Setup).Setting("CONTRAST_HUMIDITY_MIN_HOURS"), "number")
		Set record = {"matched": (+matched), "checked": (+checked), "field": (field), "at": ($Translate($ZDateTime($ZTimeStamp, 3, 1, 0), " ", "T") _ "Z"), "with": (with)}
		Set ^Contrast.Install("weatherMatch") = record.%ToJSON()
		If 'matched {
			Set detail = ..WeatherDiffers(field)
			Quit
		}
		Do ##class(Contrast.Log).Write("info", ..#EVENT, "weather fixture " _ $Select(checked: "matched", 1: "recorded, not checked"))
		Set detail = ..HumidityRow()
	} Catch ex {
		Do ##class(Contrast.Setup).LogFault(..#EVENT, ex.AsStatus())
		Set detail = ##class(Contrast.Setup).ReadWhy("the humidity readings of the fixture could not be compared")
	}
	If detail '= "" Quit ..Failed(detail)
	Set detail = "weather fixture " _ $Select(checked: "matched", 1: "recorded")
	Quit $$$OK
}

/// Step (g)'s sentence for a humidity replay that was not read: <var>message</var> says what failed, naming the
/// address, then what to do after the last ": ", so a start line that must be shortened keeps the address and the
/// remedy. On the Docker route, the weather container's own address that did not answer (<code>connection</code>,
/// <code>timeout</code>) means the container is not running, and the start's closing line, which recreates the
/// containers, puts it right; an address that answered wrongly (<code>http</code>, <code>content</code>), or another
/// address, is a wrong setting.
ClassMethod ReplayNotRead(message As %String, kind As %String) As %String
{
	If message [ "does not match data/weather/" Quit message _ ": " _ ##class(Contrast.Setup).PutBack("data/weather/fixture.json")
	Set address = ##class(Contrast.Setup).Setting("CONTRAST_WEATHER_REPLAY_URL")
	Set answered = (kind = "http") || (kind = "content")
	If $Get(^Contrast.Config("route")) = "docker" {
		If 'answered && (address = ..#REPLAYDEFAULT) Quit message _ ": check that the weather container runs (docker compose ps)"
		Quit message _ ": check CONTRAST_WEATHER_REPLAY_URL in .env, or remove that line to use the weather container"
	}
	If address = "" Quit message _ ": " _ ..Again("reads it")
	If answered Quit message _ ": check CONTRAST_WEATHER_REPLAY_URL, or leave it empty to read the package's own copy"
	Quit message _ ": check that the address in CONTRAST_WEATHER_REPLAY_URL is served and that the instance can reach it"
}

/// The sentence for a package's recording that does not match its checksum file (<var>why</var>, from
/// <class>Contrast.Weather.Fixture</class> <code>Unchanged</code>): what is wrong, then to put the file back.
ClassMethod RecordingChanged(why As %String) As %String
{
	Quit why _ ": " _ ##class(Contrast.Setup).PutBack("data/weather/fixture.json", 1)
}

/// The humidity figure of the base workspace's current plan, written after step (g)'s pass. Stage
/// <code>workspace</code> publishes the first plan before any weather pass has run, so its humidity row is the empty
/// one until the next publication; this writes it from the readings now stored, under the base workspace's lock and in
/// a transaction of its own, as a publication does (<class>Contrast.Weather.Status</class> <code>WriteFigure</code>).
/// Returns "" when it is written, else the step's sentence.
ClassMethod HumidityRow() As %String [ Private ]
{
	If '##class(Contrast.Workspace).Lock("base", .generation) Quit "the base workspace was busy, so its humidity figure was not written: " _ ..Again("writes it")
	Set why = ""
	Try {
		Set workspace = ##class(Contrast.Data.Workspace).KeyIdxOpen("base", 0)
		If '$IsObject(workspace) {
			Set why = "the base workspace is missing, so its humidity figure was not written: " _ ##class(Contrast.Setup).FromClean()
			Quit
		}
		TStart
		$$$ThrowOnError(##class(Contrast.Weather.Status).WriteFigure("base", workspace.currentPlanId))
		TCommit
	} Catch ex {
		While $TLevel > 0 { TRollback 1 }
		Do ##class(Contrast.Setup).LogFault(..#EVENT, ex.AsStatus())
		Set why = ##class(Contrast.Setup).ReadWhy("the base workspace's humidity figure was not written")
	}
	Do ##class(Contrast.Workspace).Unlock("base")
	Quit why
}

/// Step (g)'s part of the stage's own check: with the weather source <code>fixture</code>, the package's recording
/// against its checksum file, as step (g) checks it, then the stored episodes
/// compared with the fixture's <code>expected</code> block, with no pass. An instance that has not run step (g) holds
/// no episodes of the fixture, so it fails, and the next start runs the stage again. The humidity decision is compared
/// by step (g) itself, not here: once the stage is done the planner's decision and a reset of the base workspace change
/// those rows, and a later start must not stop for that. With another source it passes.
ClassMethod VerifyWeather(Output detail As %String) As %Status
{
	Set detail = ""
	Quit:##class(Contrast.Weather.Status).SourceInUse()'="fixture" $$$OK
	If '##class(Contrast.Weather.Fixture).Unchanged(.why) {
		Set detail = ..RecordingChanged(why)
		Quit $$$ERROR($$$GeneralError, detail)
	}
	Set matched = ##class(Contrast.Weather.Fixture).Match(.field, .checked)
	If 'matched && ($Extract(field, 1, 9) '= "decision.") Set detail = ..WeatherDiffers(field)
	Quit $Select(detail = "": $$$OK, 1: $$$ERROR($$$GeneralError, detail))
}

/// Step (c)'s last part in the stage's own check: the dashboard's damp spells show the weather source in use. A later
/// start with another <code>CONTRAST_WEATHER_SOURCE</code> skips the done stage, so a pivot left on the earlier source
/// is set again here, as step (c) sets it, and read back; only a pivot that still shows another source fails, and the
/// start after it runs the stage again.
ClassMethod VerifySource(Output detail As %String) As %Status
{
	Set detail = "", inUse = ##class(Contrast.Weather.Status).SourceInUse()
	Quit:##class(Contrast.BI.Dashboard).SourceShown()=inUse $$$OK
	Set sc = ##class(Contrast.BI.Dashboard).FollowSource(inUse)
	If $$$ISERR(sc) Do ##class(Contrast.Setup).LogFault(..#EVENT, sc)
	Set shown = ##class(Contrast.BI.Dashboard).SourceShown()
	Quit:shown=inUse $$$OK
	Set detail = "the dashboard's damp spells show the weather source "_$Select(shown = "": "of no filter", 1: shown)_", not "_inUse_": "_..Again("sets it")
	Quit $$$ERROR($$$GeneralError, detail)
}

/// The sentence for stored humidity figures that differ from the fixture's <code>expected</code> block at
/// <var>field</var>: what differs, then what puts it right.
ClassMethod WeatherDiffers(field As %String) As %String [ Private ]
{
	Quit "the humidity figures differ from what the weather fixture expects at " _ field _ ": " _ ..Again("reads the fixture")
}

/// The first of our five cubes and the product's shipment cube that is not built, as a sentence with what puts it
/// right; "" when all are built.
ClassMethod CubesBuilt() As %String [ Private ]
{
	Set cubes = ##class(Contrast.BI.Dashboard).#CUBES _ "," _ ..#SHIPMENTCUBE _ ":" _ ..#SHIPMENTTABLE
	For i = 1:1:$Length(cubes, ",") {
		Set cube = $Piece($Piece(cubes, ",", i), ":"), table = $Piece($Piece(cubes, ",", i), ":", 2)
		If '##class(Contrast.BI.Dashboard).CubeBuilt(cube, table) Return "the cube " _ cube _ " is not built: " _ ..Again("builds it")
	}
	Quit ""
}

/// The first KPI expected under the switches in force that the product does not hold, as a sentence with what puts
/// it right; "" when all are posted. One read of the names the product holds; while the product's API does not answer
/// yet, as for a moment after the instance and its gateway start together, the read is tried again every 2 s,
/// <parameter>APITRIES</parameter> times in all.
ClassMethod KpisPosted() As %String [ Private ]
{
	For try = 1:1:..#APITRIES {
		Set sc = ##class(Contrast.Product.Kpi).PostedNames(##class(Contrast.API.Errors).NewCid(), .httpStatus, .message, .names)
		Quit:$$$ISOK(sc)&&(httpStatus'=0)&&(httpStatus'=502)&&(httpStatus'=503)
		Hang:try<..#APITRIES 2
	}
	If $$$ISERR(sc) || (httpStatus '= 200) {
		Do ##class(Contrast.Log).Write("error", ..#EVENT, "the list of KPI definitions answered HTTP " _ +$Get(httpStatus))
		Quit ##class(Contrast.Setup).ReadWhy("Contrast's KPIs could not be read from Supply Chain Orchestrator")
	}
	Set expected = ##class(Contrast.Product.Kpi).Expected()
	For i = 1:1:$ListLength(expected) {
		Set name = $List(expected, i)
		If '$ListFind(names, name) Return "KPI " _ name _ " is not posted in Supply Chain Orchestrator: " _ ..Again("posts it")
	}
	Quit ""
}

/// Step (e): our services start working. Until this install value is 1 they do nothing when called.
ClassMethod StepTriggers(Output detail As %String) As %Status
{
	If $Get(^Contrast.Config("triggers")) '= 1 {
		Set ^Contrast.Config("triggers") = 1
		Do ##class(Contrast.Log).Write("info", ..#EVENT, "triggers on")
	}
	Set detail = "triggers on"
	Quit $$$OK
}

/// Step (f): one pass of the hand-off worker, so the hand-offs earlier stages queued are sent now rather than at the
/// worker's next call. It is OK whatever each hand-off's result: a hand-off's result is its own row's, which check
/// <code>handoffs</code> reports. The pass and the running worker share one claim, so no row is sent twice, and the
/// pass refuses to run inside a transaction. <var>handled</var> is the count of rows the pass handled.
/// <p>Then, when the decision KPI is expected and posted, the product is asked once to check it for issues now rather
/// than at its own next check. The flag that check counts may not be written yet: the hand-off worker writes it in a
/// flag sync of its own, which asks for the check again once the flag is in the cube. So the step goes on whatever
/// the answer, and the answer, or that there was none, is one line of our log.</p>
ClassMethod StepHandoffs(Output detail As %String, Output handled As %Integer) As %Status
{
	Set detail = "", handled = 0
	If '##class(%Dictionary.CompiledMethod).%ExistsId(..#WORKER _ "||Pass") {
		Set detail = ##class(Contrast.Setup).Missing(..#WORKER)
		Quit ..Failed(detail)
	}
	Try {
		Set sc = ##class(Contrast.BS.HandoffWorker).Pass(50, .handled)
	} Catch ex {
		Set sc = ex.AsStatus()
	}
	If $$$ISERR(sc) {
		Do ##class(Contrast.Setup).LogFault(..#EVENT, sc)
		Set detail = ##class(Contrast.Setup).ReadWhy("the hand-offs the earlier stages queued could not be sent")
		Quit ..Failed(detail)
	}
	Set handled = +$Get(handled)
	Do:handled ##class(Contrast.Log).Write("info", ..#EVENT, "hand-offs sent " _ handled)
	Try {
		If $ListFind(##class(Contrast.Product.Kpi).Expected(), ..#DECISIONKPI) && ##class(Contrast.Product.Kpi).IsPosted(..#DECISIONKPI) {
			Set answer = ""
			Do ##class(Contrast.Product.Kpi).ForceIssueCheck(..#DECISIONKPI, ##class(Contrast.API.Errors).NewCid(), .httpStatus, .message, .answer)
			If $IsObject(answer) {
				Do ##class(Contrast.Log).Write("info", ..#EVENT, "issue check " _ ..#DECISIONKPI _ ": " _ answer.%ToJSON())
			} Else {
				Do ##class(Contrast.Log).Write("warn", ..#EVENT, "the issue check of " _ ..#DECISIONKPI _ " answered HTTP " _ +$Get(httpStatus) _ "; the decision flag sync asks for it again")
			}
		}
	} Catch ex {
		// The check is asked again by the flag sync, so a fault here is logged and the step goes on.
		Do ##class(Contrast.Setup).LogFault(..#EVENT, ex.AsStatus())
	}
	Set detail = handled _ " hand-offs sent"
	Quit $$$OK
}

/// The item table: <var>items</var> is the count and <var>items(n)</var> is
/// <code>$ListBuild(name, class, pool, comment, settings)</code>, <var>settings</var> a list of
/// <code>$ListBuild(target, name, value)</code>. The order is the order of adding: the processes, the workflow
/// operations, then the services, the hand-off worker first among them. Each workflow operation's name is its
/// workflow role. The shortage analysis runs in a pool of five, so analyses of several workspaces at once, each of
/// which may wait up to <code>CONTRAST_AI_TIMEOUT_SECONDS</code> on the language model, wait side by side rather
/// than one behind another; each of its steps takes the workspace's lock and is safe to run again. The call action of
/// the Scenario Analysis runs Contrast starts is one of the processes: the product sends it a request when a run is
/// resolved, and it answers that nothing was done and changes nothing.
ClassMethod ItemTable(Output items)
{
	Kill items
	Set items($Increment(items)) = $ListBuild("Contrast.BP.ShortageAnalysis", "Contrast.BP.ShortageAnalysis", 5, "Contrast: analyses an ingredient shortage and asks the planner to decide", "")
	Set items($Increment(items)) = $ListBuild("Contrast.BP.HumidityAnalysis", "Contrast.BP.HumidityAnalysis", 1, "Contrast: analyses a damp spell at a location and asks the planner to decide", "")
	Set items($Increment(items)) = $ListBuild("Contrast.BP.PackingProcess", "Contrast.BP.PackingProcess", 1, "Contrast: sends the packing task of a released order and records its start", "")
	Set items($Increment(items)) = $ListBuild("Contrast.BP.InspectionProcess", "Contrast.BP.InspectionProcess", 1, "Contrast: sends the inspection task after a damp spell and records its answer", "")
	Set items($Increment(items)) = $ListBuild("Contrast.SAM.NoAction", "Contrast.SAM.NoAction", 1, "Contrast: the call action of Contrast's Scenario Analysis runs, which does nothing", "")
	Set items($Increment(items)) = $ListBuild("ContrastDecisions", "EnsLib.Workflow.Operation", 1, "Contrast: the planner's shortage decisions", "")
	Set items($Increment(items)) = $ListBuild("ContrastPacking", "EnsLib.Workflow.Operation", 1, "Contrast: the packer's packing tasks", "")
	Set items($Increment(items)) = $ListBuild("ContrastInspection", "EnsLib.Workflow.Operation", 1, "Contrast: the planner's damp-spell decisions", "")
	Set items($Increment(items)) = $ListBuild("ContrastInspectors", "EnsLib.Workflow.Operation", 1, "Contrast: the inspection tasks that follow a damp spell", "")
	Set items($Increment(items)) = $ListBuild("Contrast.BS.PackingSender", "Contrast.BS.PackingSender", 0, "Contrast: sends the packing process its request when a packing task is created", "")
	Set items($Increment(items)) = $ListBuild("Contrast.BS.PickScanner", "Contrast.BS.PickScanner", 0, "Contrast: takes a scan of a packing list and sends it to the pick recorder", "")
	Set items($Increment(items)) = $ListBuild("Contrast.BO.PickRecorder", "Contrast.BO.PickRecorder", 1, "Contrast: records a pick scanned from a packing list, or why it is refused", "")
	Set items($Increment(items)) = $ListBuild("Contrast.BS.HandoffWorker", "Contrast.BS.HandoffWorker", 1, "Contrast: sends queued changes to the product, one object at a time, in order", $ListBuild($ListBuild("Adapter", "CallInterval", 2)))
	Set items($Increment(items)) = $ListBuild("Contrast.BS.WeatherService", "Contrast.BS.WeatherService", 1, "Contrast: reads the warehouse's humidity readings", $ListBuild($ListBuild("Adapter", "CallInterval", 60)))
	Set items($Increment(items)) = $ListBuild("Contrast.BS.Housekeeping", "Contrast.BS.Housekeeping", 1, "Contrast: tidies expired visitor workspaces and old rows", $ListBuild($ListBuild("Adapter", "CallInterval", 300)))
}

/// The state of production item <var>name</var>: <code>missing</code> (not in the production),
/// <code>disabled</code>, <code>error</code> (the product's monitor shows it in error), <code>running</code> (a job
/// of the item is alive) or <code>stopped</code> (enabled, but no job of it runs, as when the production is stopped).
/// <p>A business service with no adapter is called, never polled, so no job of it runs by design: enabled, not in
/// error and with the production running, it is <code>running</code>.</p>
ClassMethod ItemState(name As %String) As %String
{
	Set production = ..Production()
	Quit:'$IsObject(production) "missing"
	Do ..Index(production, .have)
	Quit:'$Data(have(name), index) "missing"
	Set item = production.Items.GetAt(index)
	Quit:'item.Enabled "disabled"
	Quit:'..ProductionRunning() "stopped"
	Quit:($Get(^IRIS.Temp.EnsHostMonitor($Namespace, name, "%Status")) = "Error") "error"
	Quit:..Called(item.ClassName) "running"
	Set key = "", alive = 0
	For {
		Set key = $Order(^IRIS.Temp.EnsHostMonitor($Namespace, name, "%Job", key))
		Quit:key=""
		Set job = $Piece(key, ":", 2)
		If (job '= "") && ($Data(^$JOB(job)) # 2) {
			Set alive = 1
			Quit
		}
	}
	Quit $Select(alive: "running", 1: "stopped")
}

/// 1 when <var>class</var> is a business service with no adapter, which runs only when it is called.
ClassMethod Called(class As %String) As %Boolean
{
	Set called = 0
	Try {
		Set called = (class '= "") && $ClassMethod(class, "%Extends", "Ens.BusinessService") && ($Parameter(class, "ADAPTER") = "")
	} Catch ex {
		Set called = 0
	}
	Quit called
}

/// 1 when the product's production is the one running in this namespace.
ClassMethod ProductionRunning() As %Boolean
{
	Set sc = ##class(Ens.Director).GetProductionStatus(.name, .state)
	Quit $$$ISOK(sc) && (name = ..#PRODUCTION) && (state = 1)
}

/// The interval the analysis queue is configured with, or empty when it cannot be read.
ClassMethod QueueInterval() As %String [ Private ]
{
	Set production = ..Production()
	Quit:'$IsObject(production) ""
	Do ..Index(production, .have)
	Quit:'$Data(have(..#QUEUEITEM), index) ""
	Set value = ..SettingOf(production.Items.GetAt(index), "Adapter", "CallInterval", .found)
	Quit $Select(found: value, 1: $Get(^Ens.Runtime("ConfigItem", ..#QUEUEITEM, "Setting", "Adapter", "CallInterval")))
}

/// The initial value of property <var>name</var> of the adapter that business host class <var>class</var> uses, or
/// empty when there is none or it is not a whole number.
ClassMethod AdapterDefault(class As %String, name As %String) As %String [ Private ]
{
	Set value = ""
	Try {
		Set adapter = $Parameter(class, "ADAPTER")
		Quit:adapter=""
		Set property = ##class(%Dictionary.CompiledProperty).%OpenId(adapter _ "||" _ name, 0)
		Quit:'$IsObject(property)
		Set value = $Translate(property.InitialExpression, """")
	} Catch ex {
		Set value = ""
	}
	Quit $Select(value ? 1.5N: value, 1: "")
}

/// 1 when the hand-off worker's pass method is compiled.
ClassMethod PassBuilt() As %Boolean [ Private ]
{
	Quit ##class(%Dictionary.CompiledMethod).%ExistsId(..#WORKER _ "||Pass")
}

/// The first class of the item table that is not compiled, or empty when all are.
ClassMethod MissingClass(ByRef items) As %String [ Private ]
{
	Set missing = ""
	For n = 1:1:items {
		Set class = $List(items(n), 2)
		If '##class(%Dictionary.CompiledClass).%ExistsId(class) {
			Set missing = class
			Quit
		}
	}
	Quit missing
}

/// The product's production, opened afresh, or empty when it cannot be opened.
ClassMethod Production() As Ens.Config.Production [ Private ]
{
	Quit ##class(Ens.Config.Production).%OpenId(..#PRODUCTION, 0)
}

/// <var>have(name)</var> is the position of the first item of each name in <var>production</var>.
ClassMethod Index(production As Ens.Config.Production, Output have) [ Private ]
{
	Kill have
	For i = 1:1:production.Items.Count() {
		Set name = production.Items.GetAt(i).Name
		Set:'$Data(have(name)) have(name) = i
	}
}

/// 1 when <var>item</var>'s comment starts with the marker.
ClassMethod Ours(item As Ens.Config.Item) As %Boolean [ Private ]
{
	Quit $Extract(item.Comment, 1, $Length(..#MARKER)) = ..#MARKER
}

/// 1 when <var>item</var> differs from its row <var>spec</var> of the item table in class, pool, comment or a setting,
/// or still holds a setting an earlier version set and the table no longer lists (<method>Retired</method>).
ClassMethod Differs(item As Ens.Config.Item, spec As %List) As %Boolean [ Private ]
{
	If item.ClassName '= $List(spec, 2) Quit 1
	If item.PoolSize '= $List(spec, 3) Quit 1
	If item.Comment '= $List(spec, 4) Quit 1
	Set settings = $List(spec, 5), p = 0, differs = 0
	While $ListNext(settings, p, setting) {
		Set value = ..SettingOf(item, $List(setting, 1), $List(setting, 2), .found)
		If 'found || (value '= $List(setting, 3)) {
			Set differs = 1
			Quit
		}
	}
	Quit differs || (..RetiredHeld(item) '= "")
}

/// Sets <var>item</var> to its row <var>spec</var> of the item table, enabled, and removes the settings an earlier
/// version set on it that the table no longer lists (<method>Retired</method>). <var>removed</var> lists those it
/// removed, each written <code>target:name</code>. Any other setting the item holds is left as it is: the production
/// itself writes some of its defaults into an item's settings, which change nothing.
ClassMethod Apply(item As Ens.Config.Item, spec As %List, Output removed As %List) [ Private ]
{
	Set item.ClassName = $List(spec, 2), item.PoolSize = $List(spec, 3), item.Comment = $List(spec, 4), item.Enabled = 1
	Set settings = $List(spec, 5), p = 0
	While $ListNext(settings, p, setting) {
		Do ..SetSetting(item, $List(setting, 1), $List(setting, 2), $List(setting, 3))
	}
	Set removed = "", retired = ..Retired($List(spec, 1))
	For i = item.Settings.Count():-1:1 {
		Set setting = item.Settings.GetAt(i)
		Continue:'$ListFind(retired, setting.Target _ ":" _ setting.Name)
		Set removed = $ListBuild(setting.Target _ ":" _ setting.Name) _ removed
		Do item.Settings.RemoveAt(i)
	}
}

/// The first setting <var>item</var> still holds that an earlier version set on it and the table no longer lists,
/// written <code>target:name</code>, or "" when it holds none.
ClassMethod RetiredHeld(item As Ens.Config.Item) As %String [ Private ]
{
	Set retired = ..Retired(item.Name)
	For i = 1:1:item.Settings.Count() {
		Set setting = item.Settings.GetAt(i)
		Return:$ListFind(retired, setting.Target _ ":" _ setting.Name) setting.Target _ ":" _ setting.Name
	}
	Quit ""
}

/// The settings an earlier version set on our item <var>name</var> that the item table no longer lists, each written
/// <code>target:name</code>: the weather service's SSL configuration, which every request now takes from the client
/// configuration the install makes, never from the item.
ClassMethod Retired(name As %String) As %List
{
	Quit $Case(name, "Contrast.BS.WeatherService": $ListBuild("Host:SSLConfiguration"), : "")
}

/// The value of setting <var>name</var> for <var>target</var> (<code>Host</code> or <code>Adapter</code>) as the item
/// holds it; <var>found</var> is 0 when the item holds no such setting.
ClassMethod SettingOf(item As Ens.Config.Item, target As %String, name As %String, Output found As %Boolean) As %String [ Private ]
{
	Set found = 0, value = ""
	For i = 1:1:item.Settings.Count() {
		Set setting = item.Settings.GetAt(i)
		If (setting.Name = name) && (setting.Target = target) {
			Set found = 1, value = setting.Value
			Quit
		}
	}
	Quit value
}

/// Sets setting <var>name</var> for <var>target</var> on <var>item</var>, adding it when the item holds none.
ClassMethod SetSetting(item As Ens.Config.Item, target As %String, name As %String, value As %String) [ Private ]
{
	Set found = 0
	For i = 1:1:item.Settings.Count() {
		Set setting = item.Settings.GetAt(i)
		If (setting.Name = name) && (setting.Target = target) {
			Set setting.Value = value, found = 1
			Quit
		}
	}
	Quit:found
	Set setting = ##class(Ens.Config.Setting).%New()
	Set setting.Name = name, setting.Target = target, setting.Value = value
	Do item.Settings.Insert(setting)
}

/// Saves <var>production</var> and, while it runs, has the running production take the change
/// (<method>Update</method>). Returns empty on
/// success, else the detail for the step: <var>saveFailed</var> or <var>updateFailed</var> and where to look.
/// A stopped production takes the saved items when it next starts; check <code>production</code> reports it meanwhile.
ClassMethod Commit(production As Ens.Config.Production, saveFailed As %String, updateFailed As %String) As %String [ Private ]
{
	Set sc = production.%Save()
	If $$$ISERR(sc) {
		Do ##class(Contrast.Setup).LogFault(..#EVENT, sc)
		Quit ##class(Contrast.Setup).ReadWhy(saveFailed)
	}
	If ..ProductionRunning() {
		Set sc = ..Update()
		If $$$ISERR(sc) {
			Do ##class(Contrast.Setup).LogFault(..#EVENT, sc)
			Quit ##class(Contrast.Setup).ReadWhy(updateFailed)
		}
	}
	Quit ""
}

/// Writes <var>detail</var> as one error line and returns it as an error status.
ClassMethod Failed(detail As %String) As %Status [ Private ]
{
	Do ##class(Contrast.Log).Write("error", ..#EVENT, detail)
	Quit $$$ERROR($$$GeneralError, detail)
}

}
