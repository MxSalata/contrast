/// Instance tests of our items in the product's production: the last stage's items step removes a setting an earlier
/// version set on one of our items and the item table no longer lists, says so in its event-log line, and leaves every
/// other setting and an item that is not ours as they are; the weather service no longer has an SSL setting of its own;
/// the stage's check sets the damp spells to the weather source in use; and the hand-off worker's window for other
/// kinds' "not yet" is the packing task's wait for its task id.
/// <p>Each method that changes the production puts it back, so the methods run in any order on one ready instance.</p>
Class Contrast.Test.ProductItems Extends %UnitTest.TestCase
{

/// The weather service's item, which an earlier version registered with an SSL setting.
Parameter WEATHER = "Contrast.BS.WeatherService";

/// The SSL configuration an earlier version set on the weather item.
Parameter OLDSSL = "ISC.FeatureTracker.SSL.Config";

/// Seconds a test waits for an item to run again after the production took a change.
Parameter RUNWAIT = 20;

/// The weather item still holds the SSL setting an earlier version saved, and beside it a host setting set by hand
/// that the table does not list. The production takes both and the item runs. The stage's own check then fails naming
/// the weather item; the items step corrects that item, removes its SSL setting and no other setting, names what it
/// removed in its event-log line, the item runs, the product's own analysis queue is unchanged, and the stage's check
/// passes with the setting set by hand still there.
/// The items step runs once first, as a start's would, so the test starts from our items as the table gives them.
Method TestRetiredSettingRemoved()
{
	Set loop = "Contrast.Stage.ProductLoop", weather = ..#WEATHER
	Do $$$AssertEquals($ListToString($ClassMethod(loop, "Retired", weather)), "Host:SSLConfiguration", "the weather item's SSL setting is one the table no longer lists")
	Set detail = "", sc = $ClassMethod(loop, "StepItems", .detail)
	If '$$$AssertStatusOK(sc, "the items step runs first (it read: " _ detail _ ")") Quit
	Set queue = $Parameter(loop, "QUEUEITEM"), queueBefore = ..Settings(queue), weatherBefore = ..Settings(weather)
	If '$$$AssertTrue(weatherBefore '= "", "production item " _ weather _ " is registered with its settings") Quit
	Do $$$AssertEquals(..Holds(weather, "Host", "SSLConfiguration"), "(none)", weather _ " holds no SSL setting after the step")
	Set sc = ..Plant(weather, "Host", "SSLConfiguration", ..#OLDSSL)
	Set:$$$ISOK(sc) sc = ..Plant(weather, "Host", "AlertGracePeriod", 7)
	Do $$$AssertStatusOK(sc, "the production takes the two settings planted on the weather item")
	Try {
		Do $$$AssertEquals(..Holds(weather, "Host", "SSLConfiguration"), ..#OLDSSL, weather _ " holds the SSL setting of an earlier version")
		Do $$$AssertEquals(..Holds(weather, "Host", "AlertGracePeriod"), 7, weather _ " holds the setting set by hand")
		Do $$$AssertEquals(..Running(weather), "running", weather _ " runs while it holds the SSL setting of an earlier version")
		Set detail = "", sc = $ClassMethod(loop, "Verify", .detail)
		Do $$$AssertStatusNotOK(sc, "the stage's check fails while the weather item holds the SSL setting")
		Set want = "the production item " _ weather _ " differs from what the install sets: "
		Do $$$AssertEquals($Extract(detail, 1, $Length(want)), want, "the check names the weather item (it read: " _ detail _ ")")
		Set mark = ..NewestLogId()
		Set detail = "", sc = $ClassMethod(loop, "StepItems", .detail)
		Do $$$AssertStatusOK(sc, "the items step runs (it read: " _ detail _ ")")
		Do $$$AssertEquals(detail, "our fourteen production items present", "the items step's line")
		Do $$$AssertEquals(..Holds(weather, "Host", "SSLConfiguration"), "(none)", "the weather item's SSL setting is removed")
		Do $$$AssertEquals(..Holds(weather, "Host", "AlertGracePeriod"), 7, "the weather item's setting set by hand is left as it is")
		Do $$$AssertEquals(..Settings(weather), weatherBefore _ ",Host:AlertGracePeriod=7", weather _ "'s other settings are as they were")
		If ##class(Contrast.Log).Admits("info", ##class(Contrast.Log).Lowest()) {
			Do $$$AssertEquals(..StepLines(mark), "items added 0, corrected 1; removed settings no longer used: " _ weather _ " Host:SSLConfiguration", "the step's event-log line names the setting it removed")
		} Else {
			Do $$$LogMessage("the step's event-log line is not read: info lines are not written at log level " _ ##class(Contrast.Log).Lowest())
		}
		Do $$$AssertEquals(..Settings(queue), queueBefore, "the product's own item " _ queue _ " is unchanged")
		Do $$$AssertEquals(..Running(weather), "running", weather _ " runs after the step")
		Set detail = "", sc = $ClassMethod(loop, "Verify", .detail)
		Do $$$AssertStatusOK(sc, "the stage's check holds after the step (it read: " _ detail _ ")")
	} Catch ex {
		Do $$$AssertStatusOK(ex.AsStatus(), "the test ran to its end")
	}
	Do $$$AssertStatusOK(..Unplant(weather, "Host", "SSLConfiguration"), "nothing of the weather item's planted SSL setting is left")
	Do $$$AssertStatusOK(..Unplant(weather, "Host", "AlertGracePeriod"), "the weather item's setting set by hand is taken off")
	Do $$$AssertEquals(..Settings(weather), weatherBefore, weather _ "'s settings are as they were before the test")
}

/// An item with one of our names but without our marker is not ours: the items step refuses it before it changes
/// anything, and the SSL setting it holds stays.
Method TestNotOursKeepsItsSettings()
{
	Set loop = "Contrast.Stage.ProductLoop", weather = ..#WEATHER
	// The item is read and let go at once: a production object kept open across the saves below would be saved again
	// with the defaults the production's update writes into it.
	Set item = ..Item(weather)
	If '$$$AssertTrue($IsObject(item), "production item " _ weather _ " is registered") Quit
	Set comment = item.Comment, item = ""
	Set sc = ..Plant(weather, "Host", "SSLConfiguration", ..#OLDSSL)
	Set:$$$ISOK(sc) sc = ..SetComment(weather, "An item of someone else's")
	Do $$$AssertStatusOK(sc, "the weather item loses the marker and holds the SSL setting")
	Set detail = "", sc = $ClassMethod(loop, "StepItems", .detail), kept = ..Holds(weather, "Host", "SSLConfiguration")
	Do $$$AssertStatusOK(..SetComment(weather, comment), "the weather item's line is put back")
	Do $$$AssertStatusOK(..Unplant(weather, "Host", "SSLConfiguration"), "the planted setting is taken off by hand")
	Do $$$AssertStatusNotOK(sc, "the items step refuses the item without the marker")
	Do $$$AssertEquals(detail, "the production item " _ weather _ " exists and is not Contrast's: rename or remove it in the Management Portal (Interoperability > Configure > Production)", "the refusal names the item (it read: " _ detail _ ")")
	Do $$$AssertEquals(kept, ..#OLDSSL, "the setting of the item that is not ours was left as it was")
}

/// The weather service has no SSL setting of its own: no such property is compiled, the item table lists none for it,
/// and the registered item holds none, so every request uses the install's one client configuration.
Method TestWeatherHasNoSslSetting()
{
	Set weather = ..#WEATHER
	Do $$$AssertTrue(##class(%Dictionary.CompiledClass).%ExistsId(weather), weather _ " is compiled")
	Do $$$AssertNotTrue(##class(%Dictionary.CompiledProperty).%ExistsId(weather _ "||SSLConfiguration"), weather _ " has no property SSLConfiguration")
	Do ##class(Contrast.Stage.ProductLoop).ItemTable(.items)
	Set row = ""
	For n = 1:1:$Get(items) {
		Set:$List(items(n), 1)=weather row = items(n)
	}
	If '$$$AssertTrue(row '= "", "the item table has a row for " _ weather) Quit
	Set settings = $List(row, 5), p = 0, names = ""
	While $ListNext(settings, p, setting) {
		Set names = names _ $ListBuild($List(setting, 1) _ ":" _ $List(setting, 2))
	}
	Do $$$AssertEquals($ListToString(names), "Adapter:CallInterval", "the table sets only the weather item's call interval")
	Do $$$AssertEquals(..Holds(weather, "Host", "SSLConfiguration"), "(none)", "the registered weather item holds no SSL setting")
}

/// A start that skips the done stage runs its check, <code>Verify</code>: with the damp spells left on another weather
/// source than the one in use, as after a start with another CONTRAST_WEATHER_SOURCE on the same volume, the check
/// passes and the damp spells show the source in use again, so no start leaves them filtering the earlier source.
Method TestStageCheckFollowsSource()
{
	Set inUse = ##class(Contrast.Weather.Status).SourceInUse(), other = $Select(inUse = "fixture": "live", 1: "fixture")
	Try {
		Do $$$AssertStatusOK(##class(Contrast.BI.Dashboard).FollowSource(other), "the damp spells are set to the " _ other _ " source, not the " _ inUse _ " in use")
		Do $$$AssertEquals(##class(Contrast.BI.Dashboard).SourceShown(), other, "the damp spells show the " _ other _ " source")
		Set detail = "", sc = ##class(Contrast.Stage.ProductLoop).Verify(.detail)
		Do $$$AssertStatusOK(sc, "the stage's check passes (it read: " _ detail _ ")")
		Do $$$AssertEquals(##class(Contrast.BI.Dashboard).SourceShown(), inUse, "the stage's check set the damp spells to the " _ inUse _ " source in use")
	} Catch ex {
		Do $$$AssertStatusOK(ex.AsStatus(), "the test ran to its end")
	}
	Do ##class(Contrast.BI.Dashboard).FollowSource(inUse)
}

/// The worker leaves other kinds' "not yet" answers uncounted for exactly as long as the packing task's create row
/// waits for its task id.
Method TestNotYetWindow()
{
	Set window = ##class(Contrast.BS.HandoffWorker).NotYetWindow("packing_task_create")
	Do $$$AssertEquals(window, ##class(Contrast.Handoff.PackingTaskCreate).#IDSECONDS, "the worker's window for the packing task's create row is the packing task's wait for its task id (" _ window _ " s)")
}

/// The id of the newest row in the event log, or 0 when it is empty.
ClassMethod NewestLogId() As %Integer [ Private ]
{
	Set rs = ##class(%SQL.Statement).%ExecDirect(, "SELECT MAX(ID) AS newest FROM Ens_Util.Log")
	Quit $Select(rs.%Next(): +rs.%Get("newest"), 1: 0)
}

/// The details of the last stage's lines written to the event log after row <var>mark</var>, joined by " | ".
ClassMethod StepLines(mark As %Integer) As %String [ Private ]
{
	Set out = "", rs = ##class(%SQL.Statement).%ExecDirect(, "SELECT Text FROM Ens_Util.Log WHERE ID > ? AND SourceMethod = ? ORDER BY ID", mark, $Parameter("Contrast.Stage.ProductLoop", "EVENT"))
	While rs.%Next() {
		Set line = {}.%FromJSON(rs.%Get("Text"))
		Set out = out _ $Select(out = "": "", 1: " | ") _ line.detail
	}
	Quit out
}

/// Our production item <var>name</var>, opened afresh, or "" when the production has no such item.
ClassMethod Item(name As %String) As Ens.Config.Item [ Private ]
{
	Set production = ##class(Ens.Config.Production).%OpenId($Parameter("Contrast.Stage.ProductLoop", "PRODUCTION"), 0)
	Quit:'$IsObject(production) ""
	Set found = ""
	For i = 1:1:production.Items.Count() {
		If production.Items.GetAt(i).Name = name {
			Set found = production.Items.GetAt(i)
			Quit
		}
	}
	Quit found
}

/// The settings item <var>name</var> holds, each <code>target:name=value</code>, joined by commas in their order.
ClassMethod Settings(name As %String) As %String [ Private ]
{
	Set item = ..Item(name), out = ""
	Quit:'$IsObject(item) ""
	For i = 1:1:item.Settings.Count() {
		Set one = item.Settings.GetAt(i), out = out _ $Select(out = "": "", 1: ",") _ one.Target _ ":" _ one.Name _ "=" _ one.Value
	}
	Quit out
}

/// The value item <var>name</var> holds for <var>setting</var> of <var>target</var>, or "(none)" when it holds none.
ClassMethod Holds(name As %String, target As %String, setting As %String) As %String [ Private ]
{
	Set item = ..Item(name), value = "(none)"
	Quit:'$IsObject(item) value
	For i = 1:1:item.Settings.Count() {
		Set one = item.Settings.GetAt(i)
		Set:(one.Name=setting)&&(one.Target=target) value = one.Value
	}
	Quit value
}

/// The state of item <var>name</var> as the stage reads it, once it reads <code>running</code> or after
/// <parameter>RUNWAIT</parameter> seconds: a changed item's job is started again by the production's update.
ClassMethod Running(name As %String) As %String [ Private ]
{
	For try = 1:1:..#RUNWAIT {
		Set state = ##class(Contrast.Stage.ProductLoop).ItemState(name)
		Quit:state="running"
		Hang 1
	}
	Quit state
}

/// Adds setting <var>setting</var> of <var>target</var> with <var>value</var> to item <var>name</var>, as a change
/// saved by hand or by an earlier version would be, and has the running production take it.
ClassMethod Plant(name As %String, target As %String, setting As %String, value As %String) As %Status [ Private ]
{
	Set production = ..Production(.item, name)
	Quit:'$IsObject(item) $$$ERROR($$$GeneralError, "no item " _ name)
	Set one = ##class(Ens.Config.Setting).%New(), one.Name = setting, one.Target = target, one.Value = value
	Do item.Settings.Insert(one)
	Quit ..Save(production)
}

/// Removes every setting <var>setting</var> of <var>target</var> from item <var>name</var>, by hand; OK when there
/// is none.
ClassMethod Unplant(name As %String, target As %String, setting As %String) As %Status [ Private ]
{
	Set production = ..Production(.item, name), removed = 0
	Quit:'$IsObject(item) $$$ERROR($$$GeneralError, "no item " _ name)
	For i = item.Settings.Count():-1:1 {
		Set one = item.Settings.GetAt(i)
		If (one.Name = setting) && (one.Target = target) {
			Do item.Settings.RemoveAt(i)
			Set removed = 1
		}
	}
	Quit:'removed $$$OK
	Quit ..Save(production)
}

/// Sets item <var>name</var>'s own line, its <code>Comment</code>, by hand.
ClassMethod SetComment(name As %String, comment As %String) As %Status [ Private ]
{
	Set production = ..Production(.item, name)
	Quit:'$IsObject(item) $$$ERROR($$$GeneralError, "no item " _ name)
	Set item.Comment = comment
	Quit ..Save(production)
}

/// The product's production, opened afresh, and its item <var>name</var> in <var>item</var> ("" when it has none).
ClassMethod Production(Output item As Ens.Config.Item, name As %String) As Ens.Config.Production [ Private ]
{
	Set item = "", production = ##class(Ens.Config.Production).%OpenId($Parameter("Contrast.Stage.ProductLoop", "PRODUCTION"), 0)
	Quit:'$IsObject(production) ""
	For i = 1:1:production.Items.Count() {
		If production.Items.GetAt(i).Name = name {
			Set item = production.Items.GetAt(i)
			Quit
		}
	}
	Quit production
}

/// Saves <var>production</var> and has the running production take the change, as a change made by hand would.
ClassMethod Save(production As Ens.Config.Production) As %Status [ Private ]
{
	Set sc = production.%Save()
	Set:$$$ISOK(sc) sc = production.SaveToClass()
	Set:$$$ISOK(sc) sc = ##class(Ens.Director).UpdateProduction()
	Quit sc
}

}
