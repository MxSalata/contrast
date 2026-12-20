/// Instance tests of the settings of the Scenario Analysis runs and of what the last stage sets for them in the
/// product's production: the pool of Run Scenario Analysis and the call interval of Queue Scenario Analysis, each
/// first value kept once for the uninstall and checked by the stage's verify; Run Issue Analysis left at one job; the
/// call action item of the runs among our items; and the eight settings' defaults.
/// <p>Each method that changes the production or a stored setting puts it back, so the methods run in any order on one
/// ready instance.</p>
Class Contrast.Test.ScoSettings Extends %UnitTest.TestCase
{

/// The stage whose steps are tested.
Parameter LOOP = "Contrast.Stage.ProductLoop";

/// The pool the product gives Run Scenario Analysis on a first start, before the stage sets ours.
Parameter FIRSTPOOL = 1;

/// The call interval the product gives Queue Scenario Analysis on a first start.
Parameter FIRSTPOLL = 30;

/// Seconds a test waits for the running production to show the jobs of a changed item.
Parameter RUNWAIT = 20;

/// The step's line on success.
Parameter STEPLINE = "scenario analysis pool and queue interval set";

/// The stage's items step and its Scenario Analysis step pass, and the product's production holds what the settings
/// give: Run Scenario Analysis with a pool of <code>CONTRAST_SCO_POOL</code> (4 by default) and as many live jobs,
/// Queue Scenario Analysis with the call interval <code>CONTRAST_SCO_POLL_SECONDS</code> (2 by default) in its
/// definition and in the running production, both running.
Method TestItemsSet()
{
	Set run = $Parameter(..#LOOP, "SCORUNITEM"), queue = $Parameter(..#LOOP, "SCOQUEUEITEM")
	Set pool = ##class(Contrast.Setup).Setting("CONTRAST_SCO_POOL"), poll = ##class(Contrast.Setup).Setting("CONTRAST_SCO_POLL_SECONDS")
	Do $$$AssertEquals(pool _ " " _ poll, "4 2", "the settings in force are the defaults, pool 4 and interval 2 (they read " _ pool _ " and " _ poll _ ")")
	Set detail = "", sc = $ClassMethod(..#LOOP, "StepScenarioItems", .detail)
	Do $$$AssertStatusOK(sc, "the Scenario Analysis step passes (it read: " _ detail _ ")")
	Do $$$AssertEquals(detail, ..#STEPLINE, "the step's line")
	Do $$$AssertEquals(..Pool(run), +pool, run _ " has a pool of " _ pool _ " in the production's definition")
	Do $$$AssertEquals(..Interval(queue), +poll, queue _ " has the call interval " _ poll _ " in the production's definition")
	Set running = ..RunningInterval(queue, +poll)
	Do $$$AssertEquals(running, +poll, "the running production holds the call interval " _ poll _ " for " _ queue _ " (it reads " _ running _ ")")
	Do $$$AssertEquals(..Jobs(run, +pool), +pool, run _ " runs in " _ pool _ " live jobs")
	Do $$$AssertEquals(..State(queue), "running", queue _ " runs")
	Do $$$AssertEquals(..State(run), "running", run _ " runs")
}

/// Run Issue Analysis, the product's item for the issue analyses Contrast's KPIs raise, keeps its pool of one and its
/// one job after the Scenario Analysis step.
Method TestIssueAnalysisAtOne()
{
	Set issue = $Parameter(..#LOOP, "ISSUERUNITEM")
	Set detail = "", sc = $ClassMethod(..#LOOP, "StepScenarioItems", .detail)
	Do $$$AssertStatusOK(sc, "the Scenario Analysis step passes (it read: " _ detail _ ")")
	Do $$$AssertEquals(..Pool(issue), 1, issue _ " keeps a pool of one")
	Do $$$AssertEquals(..Jobs(issue, 1), 1, issue _ " runs in one live job")
}

/// The call action of the runs is one of our items: the item table names it with its class, a pool of one and its
/// line, after the four processes, and the table names fifteen items; in the production it is registered as the table
/// gives it, enabled, marked as ours, and it runs.
Method TestNoActionItem()
{
	Set name = "Contrast.SAM.NoAction", want = $ListBuild(name, name, 1, "Contrast: the call action of Contrast's Scenario Analysis runs, which does nothing", "")
	Do $ClassMethod(..#LOOP, "ItemTable", .items)
	Do $$$AssertEquals($Get(items), 15, "the item table names fifteen items (it names " _ $Get(items) _ ")")
	Set at = 0
	For n = 1:1:$Get(items) {
		If $List(items(n), 1) = name Set at = n
	}
	If '$$$AssertTrue(at, "the item table names " _ name) Quit
	Do $$$AssertTrue($ListSame(items(at), want), "its row is the class, a pool of one and its line (it reads " _ $ListToString(items(at), "|") _ ")")
	Do $$$AssertEquals(at, 5, "it follows the four processes")
	Set item = ..Item(name)
	If '$$$AssertTrue($IsObject(item), "production item " _ name _ " is registered") Quit
	Do $$$AssertEquals(item.ClassName, name, "it runs class " _ name)
	Do $$$AssertEquals(item.PoolSize, 1, "it has a pool of one")
	Do $$$AssertEquals(item.Enabled, 1, "it is enabled")
	Do $$$AssertEquals(item.Comment, $List(want, 4), "it carries the marker and its line")
	Do $$$AssertEquals(..State(name), "running", "it runs")
}

/// The first pool and interval are kept once: they are the product's own (1 and 30 on a first start). After a pool and
/// an interval set by hand, the step sets the items back to the settings and the kept values stay the product's own.
Method TestFirstValuesKeptOnce()
{
	Set run = $Parameter(..#LOOP, "SCORUNITEM"), queue = $Parameter(..#LOOP, "SCOQUEUEITEM")
	Set pool = +##class(Contrast.Setup).Setting("CONTRAST_SCO_POOL"), poll = +##class(Contrast.Setup).Setting("CONTRAST_SCO_POLL_SECONDS")
	Do $$$AssertEquals($Get(^Contrast.Install("changes", run, "PoolSize")), ..#FIRSTPOOL, "the product's first pool of " _ run _ ", " _ ..#FIRSTPOOL _ ", is kept")
	Do $$$AssertEquals($Get(^Contrast.Install("changes", queue, "CallInterval")), ..#FIRSTPOLL, "the product's first interval of " _ queue _ ", " _ ..#FIRSTPOLL _ ", is kept")
	Try {
		Do $$$AssertStatusOK(..SetPool(run, 3), "the pool of " _ run _ " is set to 3 by hand")
		Do $$$AssertStatusOK(..SetInterval(queue, 7), "the interval of " _ queue _ " is set to 7 by hand")
		Set detail = "", sc = $ClassMethod(..#LOOP, "StepScenarioItems", .detail)
		Do $$$AssertStatusOK(sc, "the Scenario Analysis step passes (it read: " _ detail _ ")")
		Do $$$AssertEquals(..Pool(run), pool, run _ " has the pool of the setting again")
		Do $$$AssertEquals(..Interval(queue), poll, queue _ " has the interval of the setting again")
		Set running = ..RunningInterval(queue, poll)
		Do $$$AssertEquals(running, poll, "the running production holds the interval of the setting again (it reads " _ running _ ")")
		Do $$$AssertEquals($Get(^Contrast.Install("changes", run, "PoolSize")), ..#FIRSTPOOL, "the kept pool is still the product's own, not the one set by hand")
		Do $$$AssertEquals($Get(^Contrast.Install("changes", queue, "CallInterval")), ..#FIRSTPOLL, "the kept interval is still the product's own, not the one set by hand")
	} Catch ex {
		Do $$$AssertStatusOK(ex.AsStatus(), "the test ran to its end")
	}
	Do $$$AssertStatusOK($ClassMethod(..#LOOP, "StepScenarioItems", .after), "the Scenario Analysis step passes at the end (it read: " _ $Get(after) _ ")")
}

/// The stage's verify fails, naming the item, while the pool of Run Scenario Analysis or the interval of Queue Scenario
/// Analysis differs from its setting; after the Scenario Analysis step it passes with its line.
Method TestVerifyFailsOnHandChange()
{
	Set run = $Parameter(..#LOOP, "SCORUNITEM"), queue = $Parameter(..#LOOP, "SCOQUEUEITEM")
	Set again = $Select($Get(^Contrast.Config("route")) = "docker": "start Contrast again, and the stage sets it again", 1: "run the install again, which sets it again")
	Try {
		Do $$$AssertStatusOK(..SetPool(run, 2), "the pool of " _ run _ " is set to 2 by hand")
		Set detail = "", sc = $ClassMethod(..#LOOP, "Verify", .detail)
		Do $$$AssertStatusNotOK(sc, "the stage's verify fails while the pool differs")
		Do $$$AssertEquals(detail, "the product's Scenario Analysis item " _ run _ " differs from what the install sets: " _ again, "the verify names " _ run _ " and what sets it back (it read: " _ detail _ ")")
		Do $$$AssertStatusOK($ClassMethod(..#LOOP, "StepScenarioItems", .stepDetail), "the Scenario Analysis step sets it back (it read: " _ $Get(stepDetail) _ ")")
		Do $$$AssertStatusOK(..SetInterval(queue, 9), "the interval of " _ queue _ " is set to 9 by hand")
		Set detail = "", sc = $ClassMethod(..#LOOP, "Verify", .detail)
		Do $$$AssertStatusNotOK(sc, "the stage's verify fails while the interval differs")
		Do $$$AssertEquals(detail, "the product's Scenario Analysis item " _ queue _ " differs from what the install sets: " _ again, "the verify names " _ queue _ " and what sets it back (it read: " _ detail _ ")")
		Do $$$AssertStatusOK($ClassMethod(..#LOOP, "StepScenarioItems", .stepDetail), "the Scenario Analysis step sets it back (it read: " _ $Get(stepDetail) _ ")")
		Set detail = "", sc = $ClassMethod(..#LOOP, "Verify", .detail)
		Do $$$AssertStatusOK(sc, "the stage's verify passes once both are set back (it read: " _ detail _ ")")
		Do $$$AssertEquals(detail, "our fifteen production items present; analysis queue, triggers, cubes and KPIs set", "the verify's line")
	} Catch ex {
		Do $$$AssertStatusOK(ex.AsStatus(), "the test ran to its end")
	}
	Do $$$AssertStatusOK($ClassMethod(..#LOOP, "StepScenarioItems", .after), "the Scenario Analysis step passes at the end (it read: " _ $Get(after) _ ")")
}

/// For the uninstall, the kept pool and interval go back into the production object it holds, unsaved: once (1), and
/// a second time nothing changes (0); the saved production still holds the settings' values. With no value kept,
/// nothing changes.
Method TestUninstallPutsBack()
{
	Set run = $Parameter(..#LOOP, "SCORUNITEM"), queue = $Parameter(..#LOOP, "SCOQUEUEITEM")
	Set pool = +##class(Contrast.Setup).Setting("CONTRAST_SCO_POOL"), poll = +##class(Contrast.Setup).Setting("CONTRAST_SCO_POLL_SECONDS")
	Set production = ##class(Ens.Config.Production).%OpenId($Parameter(..#LOOP, "PRODUCTION"), 0)
	If '$$$AssertTrue($IsObject(production), "the product's production opens") Quit
	Do $$$AssertEquals($ClassMethod(..#LOOP, "PutScenarioItemsBack", production), 1, "the kept values go back into the production object")
	Do $$$AssertEquals(..PoolIn(production, run), ..#FIRSTPOOL, run _ "'s pool in that object is the product's own")
	Do $$$AssertEquals(..IntervalIn(production, queue), ..#FIRSTPOLL, queue _ "'s interval in that object is the product's own")
	Do $$$AssertEquals($ClassMethod(..#LOOP, "PutScenarioItemsBack", production), 0, "a second time nothing changes")
	Set production = ""
	Do $$$AssertEquals(..Pool(run), pool, "the saved production still holds the pool of the setting")
	Do $$$AssertEquals(..Interval(queue), poll, "the saved production still holds the interval of the setting")
	Merge kept = ^Contrast.Install("changes")
	Try {
		Kill ^Contrast.Install("changes", run, "PoolSize"), ^Contrast.Install("changes", queue, "CallInterval")
		Set production = ##class(Ens.Config.Production).%OpenId($Parameter(..#LOOP, "PRODUCTION"), 0)
		Do $$$AssertEquals($ClassMethod(..#LOOP, "PutScenarioItemsBack", production), 0, "with no value kept, nothing changes")
		Do $$$AssertEquals(..PoolIn(production, run) _ " " _ ..IntervalIn(production, queue), pool _ " " _ poll, "and both items keep the settings' values")
	} Catch ex {
		Do $$$AssertStatusOK(ex.AsStatus(), "the test ran to its end")
	}
	Kill ^Contrast.Install("changes")
	Merge ^Contrast.Install("changes") = kept
	Do $$$AssertEquals($Get(^Contrast.Install("changes", run, "PoolSize")) _ " " _ $Get(^Contrast.Install("changes", queue, "CallInterval")), ..#FIRSTPOOL _ " " _ ..#FIRSTPOLL, "the kept values are back")
}

/// The eight settings of the runs, each read with no stored value and none in the environment, give their defaults:
/// <code>auto</code>, 5, 4, 60, 4, 2, 0 and 0.
Method TestDefaults()
{
	Set rows = $ListBuild($ListBuild("CONTRAST_SCO_RUNS", "auto"), $ListBuild("CONTRAST_MAX_SCO_RUNS_PER_GENERATION", "5"), $ListBuild("CONTRAST_MAX_ACTIVE_SCO_RUNS", "4"), $ListBuild("CONTRAST_SCO_RUN_TIMEOUT_SECONDS", "60"), $ListBuild("CONTRAST_SCO_POOL", "4"), $ListBuild("CONTRAST_SCO_POLL_SECONDS", "2"), $ListBuild("CONTRAST_SCO_BASE_RUN", "0"), $ListBuild("CONTRAST_SCO_SINGLE_PART", "0"))
	Set p = 0
	While $ListNext(rows, p, row) {
		Set name = $List(row, 1), want = $List(row, 2)
		If $SYSTEM.Util.GetEnviron(name) '= "" {
			Do $$$AssertTrue(0, name _ " is set in this instance's environment, so its default cannot be read here")
			Continue
		}
		Set had = $Data(^Contrast.Config("setting", name), stored) # 2
		Try {
			Kill ^Contrast.Config("setting", name)
			Do $$$AssertEquals(##class(Contrast.Setup).Setting(name), want, name _ " defaults to " _ want)
		} Catch ex {
			Do $$$AssertStatusOK(ex.AsStatus(), name _ " is a setting")
		}
		Set:had ^Contrast.Config("setting", name) = stored
		Do:had $$$AssertEquals(##class(Contrast.Setup).Setting(name), stored, name _ "'s stored value is back")
	}
}

/// <code>CONTRAST_SCO_RUNS=0</code> is read as 0 and switches the runs off (when the class of the runs is compiled, its
/// <code>Enabled()</code> answers 0); the Scenario Analysis step still passes and leaves the items as the settings give
/// them, so the start does not depend on the switch.
Method TestOffSetting()
{
	Set name = "CONTRAST_SCO_RUNS", run = $Parameter(..#LOOP, "SCORUNITEM")
	Set had = $Data(^Contrast.Config("setting", name), stored) # 2
	Try {
		Set ^Contrast.Config("setting", name) = "0"
		Do $$$AssertEquals(##class(Contrast.Setup).Setting(name), "0", name _ " reads 0")
		If ##class(%Dictionary.CompiledMethod).%ExistsId("Contrast.SAM.Runs||Enabled") {
			Do $$$AssertEquals(+$ClassMethod("Contrast.SAM.Runs", "Enabled"), 0, "the runs are switched off")
		} Else {
			Do $$$LogMessage("Contrast.SAM.Runs.Enabled is not compiled on this instance: the switch is read through the setting")
		}
		Set detail = "", sc = $ClassMethod(..#LOOP, "StepScenarioItems", .detail)
		Do $$$AssertStatusOK(sc, "the Scenario Analysis step passes with the runs off (it read: " _ detail _ ")")
		Do $$$AssertEquals(..Pool(run), +##class(Contrast.Setup).Setting("CONTRAST_SCO_POOL"), run _ " keeps the pool of the setting")
	} Catch ex {
		Do $$$AssertStatusOK(ex.AsStatus(), "the test ran to its end")
	}
	If had {
		Set ^Contrast.Config("setting", name) = stored
	} Else {
		Kill ^Contrast.Config("setting", name)
	}
	Do $$$AssertEquals(##class(Contrast.Setup).Setting(name), $Select(had: stored, 1: "auto"), name _ " is back")
}

/// A pool setting that is no whole number of 1 to 16 stops the step before it changes anything, with one sentence
/// that names the setting and what to change; with the setting put back the step passes.
Method TestBadPoolChangesNothing()
{
	Set name = "CONTRAST_SCO_POOL", run = $Parameter(..#LOOP, "SCORUNITEM"), queue = $Parameter(..#LOOP, "SCOQUEUEITEM")
	Set before = ..Pool(run) _ " " _ ..Interval(queue)
	Set remedy = $Select($Get(^Contrast.Config("route")) = "docker": "remove that line from .env, or set it to 4", 1: "remove " _ name _ " from the instance's environment, or set it there to 4")
	Set had = $Data(^Contrast.Config("setting", name), stored) # 2
	Try {
		Set ^Contrast.Config("setting", name) = "0"
		Set detail = "", sc = $ClassMethod(..#LOOP, "StepScenarioItems", .detail)
		Do $$$AssertStatusNotOK(sc, "the step fails with a pool of 0")
		Do $$$AssertEquals(detail, name _ "=0 is not 1 to 16 jobs: " _ remedy, "its sentence names the setting and what to change (it read: " _ detail _ ")")
		Do $$$AssertEquals(..Pool(run) _ " " _ ..Interval(queue), before, "nothing of either item changed")
	} Catch ex {
		Do $$$AssertStatusOK(ex.AsStatus(), "the test ran to its end")
	}
	If had {
		Set ^Contrast.Config("setting", name) = stored
	} Else {
		Kill ^Contrast.Config("setting", name)
	}
	Do $$$AssertStatusOK($ClassMethod(..#LOOP, "StepScenarioItems", .after), "the step passes with the setting put back (it read: " _ $Get(after) _ ")")
}

/// The pool item <var>name</var> holds in the production's definition, read afresh.
ClassMethod Pool(name As %String) As %String [ Private ]
{
	Set item = ..Item(name)
	Quit $Select($IsObject(item): item.PoolSize, 1: "")
}

/// The call interval item <var>name</var> holds in the production's definition, read afresh.
ClassMethod Interval(name As %String) As %String [ Private ]
{
	Set production = ##class(Ens.Config.Production).%OpenId($Parameter(..#LOOP, "PRODUCTION"), 0)
	Quit:'$IsObject(production) ""
	Quit ..IntervalIn(production, name)
}

/// The pool of item <var>name</var> in the production object <var>production</var>.
ClassMethod PoolIn(production As Ens.Config.Production, name As %String) As %String [ Private ]
{
	For i = 1:1:production.Items.Count() {
		Return:production.Items.GetAt(i).Name=name production.Items.GetAt(i).PoolSize
	}
	Quit ""
}

/// The <code>Adapter:CallInterval</code> setting of item <var>name</var> in the production object
/// <var>production</var>, or "" when it holds none.
ClassMethod IntervalIn(production As Ens.Config.Production, name As %String) As %String [ Private ]
{
	Set value = ""
	For i = 1:1:production.Items.Count() {
		Set item = production.Items.GetAt(i)
		Continue:item.Name'=name
		For j = 1:1:item.Settings.Count() {
			Set one = item.Settings.GetAt(j)
			Set:(one.Name="CallInterval")&&(one.Target="Adapter") value = one.Value
		}
		Quit
	}
	Quit value
}

/// The call interval the running production holds for item <var>name</var>, waited for up to
/// <parameter>RUNWAIT</parameter> seconds to be <var>want</var>: the production's update starts the item's job again
/// with the new interval.
ClassMethod RunningInterval(name As %String, want As %Integer) As %String [ Private ]
{
	For try = 1:1:..#RUNWAIT {
		Set value = $Get(^Ens.Runtime("ConfigItem", name, "Setting", "Adapter", "CallInterval"))
		Quit:value=want
		Hang 1
	}
	Quit value
}

/// The number of live jobs of item <var>name</var>, waited for up to <parameter>RUNWAIT</parameter> seconds to reach
/// <var>want</var>: a changed item's jobs are started again by the production's update.
ClassMethod Jobs(name As %String, want As %Integer) As %Integer [ Private ]
{
	For try = 1:1:..#RUNWAIT {
		Set key = "", count = 0
		For {
			Set key = $Order(^IRIS.Temp.EnsHostMonitor($Namespace, name, "%Job", key))
			Quit:key=""
			Set job = $Piece(key, ":", 2)
			Set:(job'="")&&($Data(^$JOB(job))#2) count = count + 1
		}
		Quit:count=want
		Hang 1
	}
	Quit count
}

/// The state of item <var>name</var> as the stage reads it, waited for up to <parameter>RUNWAIT</parameter> seconds to
/// be <code>running</code>.
ClassMethod State(name As %String) As %String [ Private ]
{
	For try = 1:1:..#RUNWAIT {
		Set state = $ClassMethod(..#LOOP, "ItemState", name)
		Quit:state="running"
		Hang 1
	}
	Quit state
}

/// Item <var>name</var> of the product's production, opened afresh, or "" when it has none.
ClassMethod Item(name As %String) As Ens.Config.Item [ Private ]
{
	Set production = ##class(Ens.Config.Production).%OpenId($Parameter(..#LOOP, "PRODUCTION"), 0)
	Quit:'$IsObject(production) ""
	For i = 1:1:production.Items.Count() {
		Return:production.Items.GetAt(i).Name=name production.Items.GetAt(i)
	}
	Quit ""
}

/// Sets item <var>name</var>'s pool by hand and has the running production take it.
ClassMethod SetPool(name As %String, pool As %Integer) As %Status [ Private ]
{
	Set production = ##class(Ens.Config.Production).%OpenId($Parameter(..#LOOP, "PRODUCTION"), 0)
	Quit:'$IsObject(production) $$$ERROR($$$GeneralError, "the product's production could not be opened")
	Set found = 0
	For i = 1:1:production.Items.Count() {
		Set item = production.Items.GetAt(i)
		Continue:item.Name'=name
		Set item.PoolSize = pool, found = 1
		Quit
	}
	Quit:'found $$$ERROR($$$GeneralError, "no item " _ name)
	Quit ..Save(production)
}

/// Sets item <var>name</var>'s <code>Adapter:CallInterval</code> by hand and has the running production take it.
ClassMethod SetInterval(name As %String, seconds As %Integer) As %Status [ Private ]
{
	Set production = ##class(Ens.Config.Production).%OpenId($Parameter(..#LOOP, "PRODUCTION"), 0)
	Quit:'$IsObject(production) $$$ERROR($$$GeneralError, "the product's production could not be opened")
	Set found = 0
	For i = 1:1:production.Items.Count() {
		Set item = production.Items.GetAt(i)
		Continue:item.Name'=name
		For j = 1:1:item.Settings.Count() {
			Set one = item.Settings.GetAt(j)
			If (one.Name = "CallInterval") && (one.Target = "Adapter") Set one.Value = seconds, found = 1
		}
	}
	Quit:'found $$$ERROR($$$GeneralError, "item " _ name _ " holds no interval")
	Quit ..Save(production)
}

/// Saves <var>production</var> and has the running production take the change, as a change made by hand would.
ClassMethod Save(production As Ens.Config.Production) As %Status [ Private ]
{
	Set sc = production.%Save()
	Set:$$$ISOK(sc) sc = ##class(Ens.Director).UpdateProduction()
	Quit sc
}

}
