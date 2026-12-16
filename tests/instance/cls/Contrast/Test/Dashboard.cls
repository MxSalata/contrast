/// Instance tests of the warehouse dashboard and check <code>bi</code>: our three cubes give the reference's stock
/// figures and hold one fact per row of their tables; the dashboard and its five pivots exist, the two supplier pivots
/// count the delivered shipments the reference counts, and no pivot carries orders past their committed ship date; a
/// spell's start day is its day in the installation's time zone; and <class>Contrast.BI.Dashboard</class>
/// <method>Ready</method> passes with its sentence and both figures, also through the gateway's readiness route, and
/// fails naming the part with a cube unbuilt, the KPI list unreadable, a KPI missing, a pivot or the dashboard missing,
/// the cube marker set for more than 60 seconds and a marker that holds no time; its KPI count follows the two route
/// switches, and a KPI the switches leave out may be missing; our pivots keep one column per band or measure when rows
/// of different times are shown, each row under its own head.
/// <p>Every reference figure is read by key from the copied <code>extras.json</code> and <code>board.json</code>.
/// The five cubes are built first, as stage <code>product_loop</code> builds them, and the product's shipment cube too
/// when it holds no fact yet; a full build leaves nothing to synchronise, so the cube marker is then cleared. The
/// hand-off worker's production item is held for the whole class, so it does not clear a marker a test sets. KPIs the
/// instance lacks are posted from their files; an issue KPI posted here is removed at the end. Each test puts back
/// what it changed: a cube rebuilt, a KPI posted again, the dashboard's class compiled again, a setting and the marker
/// as they were.</p>
Class Contrast.Test.Dashboard Extends %UnitTest.TestCase
{

Parameter CID = "c-dashboard-test-00000000000001";

/// The cube the failure tests leave unbuilt for a moment.
Parameter UNBUILT = "ContrastExposure";

/// The value KPI the failure tests remove for a moment.
Parameter REMOVED = "ContrastDampHours";

/// The pivot the failure tests remove for a moment.
Parameter MISSING = "Contrast/DampSpells.pivot";

/// 1 when <method>OnBeforeAllTests</method> disabled the worker's production item.
Property WorkerHeld As %Boolean [ InitialExpression = 0 ];

/// The cube marker as the class found it, and whether it was set.
Property Marker As %String;

Property MarkerSet As %Boolean [ InitialExpression = 0 ];

/// The issue KPIs this class posted, removed again at the end.
Property PostedHere As %List;

Method OnBeforeAllTests() As %Status
{
	Set ..MarkerSet = ($Data(^Contrast.CubeDirty) # 2), ..Marker = $Get(^Contrast.CubeDirty)
	Set ..WorkerHeld = ##class(Contrast.Test.Worker).HoldWorker()
	Set sc = ..BuildCubes()
	Kill:$$$ISOK(sc) ^Contrast.CubeDirty
	Quit sc
}

Method OnAfterAllTests() As %Status
{
	For i = 1:1:$ListLength(..PostedHere) {
		Do ##class(Contrast.Product.Kpi).DeleteDefinition($List(..PostedHere, i), ..#CID, .httpStatus, .message)
	}
	If ..MarkerSet {
		Set ^Contrast.CubeDirty = ..Marker
	} Else {
		Kill ^Contrast.CubeDirty
	}
	Do ##class(Contrast.Test.Worker).ReleaseWorker(..WorkerHeld)
	Set ..WorkerHeld = 0
	Quit $$$OK
}

/// Our three cubes: each built, one fact per row of its table; the stock cube's units by band equal the reference's
/// stock summary and its lots inside the window the strip's lot count; the parts short count and the newest damp
/// spell's hours equal what SQL reads from the tables.
Method TestCubes()
{
	Set board = ##class(Contrast.Test.Kpi).Reference("board.json"), extras = ##class(Contrast.Test.Kpi).Reference("extras.json")
	If '$$$AssertTrue($IsObject(board) && $IsObject(extras), "the reference files are copied to the instance") Quit
	For pair = "ContrastShortage:Contrast_Data.ShortageState", "ContrastLotEligibility:Contrast_Data.LotEligibility", "ContrastExposure:Contrast_Data.ExposureEpisode" {
		Set cube = $Piece(pair, ":"), table = $Piece(pair, ":", 2)
		Do $$$AssertTrue(##class(Contrast.BI.Dashboard).CubeBuilt(cube, table), "cube " _ cube _ " is built")
		Do $$$AssertEquals(##class(%DeepSee.Utils).%GetCubeFactCount(cube), ..Count("SELECT COUNT(*) FROM " _ table), "cube " _ cube _ " holds one fact per row of " _ table)
		Do $$$AssertTrue(##class(%DeepSee.Utils).%GetCubeListings(cube, .listings) && $Data(listings), "cube " _ cube _ " has a listing")
		Kill listings
	}
	Set stock = board.summary.stock
	Do $$$AssertEquals(..Mdx("SELECT [Measures].[units] ON 0 FROM [ContrastLotEligibility] WHERE [band].[H1].[band].&[inside_window]"), stock.insideWindow, "units inside the window")
	Do $$$AssertEquals(..Mdx("SELECT [Measures].[units] ON 0 FROM [ContrastLotEligibility] WHERE [band].[H1].[band].&[expired]"), stock.expired, "units expired")
	Do $$$AssertEquals(..Mdx("SELECT [Measures].[units] ON 0 FROM [ContrastLotEligibility] WHERE [band].[H1].[band].&[eligible]"), stock.eligible, "units eligible")
	Do $$$AssertEquals(..Mdx("SELECT [Measures].[lots] ON 0 FROM [ContrastLotEligibility] WHERE [band].[H1].[band].&[inside_window]"), extras.fridayStrip."stock_inside_window".lots, "lots inside the window")
	Set short = ..Count("SELECT COUNT(*) FROM Contrast_Data.ShortageState WHERE workspaceId = 'base' AND isCurrent = 1 AND state <> 'resolved'")
	Do $$$AssertEquals(..Mdx("SELECT [Measures].[%COUNT] ON 0 FROM [ContrastShortage] WHERE ([workspace].[H1].[id].&[base],[current].[H1].[value].&[1],[isOpen].[H1].[value].&[1])"), short, "parts short in the base workspace's current generation (" _ short _ ")")
	Set hours = ..Count("SELECT SUM(hours) FROM Contrast_Data.ExposureEpisode WHERE isNewest = 1")
	Do $$$AssertEquals(..Mdx("SELECT [Measures].[hours] ON 0 FROM [ContrastExposure] WHERE [isNewest].[H1].[value].&[1]"), hours, "the newest damp spell's hours (" _ hours _ ")")
}

/// A spell's start day is the calendar day of its first hour in <code>CONTRAST_TIME_ZONE</code>: 03:00 UTC on
/// 11 December is 10 December in New York and 11 December in London; "" gives "".
Method TestStartDay()
{
	Set name = "CONTRAST_TIME_ZONE", had = $Data(^Contrast.Config("setting", name), was) # 2
	Try {
		Do $$$AssertEquals(##class(Contrast.Cube.Exposure).StartDay(""), "", "no first hour gives no day")
		Set ^Contrast.Config("setting", name) = "America/New_York"
		Do $$$AssertEquals(##class(Contrast.Cube.Exposure).StartDay("2026-12-11 03:00:00"), "2026-12-10", "in New York")
		Set ^Contrast.Config("setting", name) = "Europe/London"
		Do $$$AssertEquals(##class(Contrast.Cube.Exposure).StartDay("2026-12-11 03:00:00"), "2026-12-11", "in London")
	} Catch ex {
		Do $$$AssertStatusOK(ex.AsStatus(), "the start day test ran to its end")
	}
	If had {
		Set ^Contrast.Config("setting", name) = was
	} Else {
		Kill ^Contrast.Config("setting", name)
	}
}

/// The words that head our pivots' rows, and the stock pivot's calculation head on this instance: the time the base
/// plan was published. An earlier plan's head stays a member of the cube with no fact, as the pivot
/// shows only heads with facts.
Method TestAsOf()
{
	Set day = $ZDateH("2026-12-11", 3)
	Do $$$AssertEquals(##class(Contrast.BI.Dashboard).AsOf(day, "2026-12-11 09:14:33"), "Planning date 2026-12-11, calculated 2026-12-11 09:14 UTC", "both parts")
	Do $$$AssertEquals(##class(Contrast.BI.Dashboard).AsOf("", "2026-12-11 09:14:33"), "Calculated 2026-12-11 09:14 UTC", "no planning date")
	Do $$$AssertEquals(##class(Contrast.BI.Dashboard).AsOf(day, ""), "Planning date 2026-12-11", "no time")
	Do $$$AssertEquals(##class(Contrast.BI.Dashboard).Minute("2026-12-11 07:00:00"), "2026-12-11 07:00 UTC", "a time to the minute")
	Do $$$AssertEquals(##class(Contrast.BI.Dashboard).Minute(""), "", "no time")
	Set rs = ##class(%SQL.Statement).%ExecDirect(, "SELECT planningDate, currentPlanId FROM Contrast_Data.Workspace WHERE id = 'base'")
	If '$$$AssertTrue(rs.%Next(), "the base workspace exists") Quit
	Set want = ##class(Contrast.BI.Dashboard).Minute(##class(Contrast.BI.Dashboard).PlanTime("base", rs.currentPlanId))
	Do $$$AssertTrue(want ? 4N1"-"2N1"-"2N1" "2N1":"2N1" UTC", "the base plan has its publication time (" _ want _ ")")
	Do $$$AssertEquals(..Heads("SELECT NON EMPTY [calculated].[H1].[asOf].Members ON 0 FROM [ContrastLotEligibility]"), want, "the stock pivot's head names the base plan")
}

/// The dashboard with its five widgets, one per pivot; the folder holds the five pivots and nothing else, so none
/// carries orders past their committed ship date; each pivot's query answers; the supplier pivots count the
/// reference's delivered shipments, with Early and OnTime adding up to the shipments on time against each date.
Method TestPivots()
{
	Set pivots = $ListFromString(##class(Contrast.BI.Dashboard).#PIVOTS)
	Set dash = ##class(%DeepSee.UserLibrary.Utils).%OpenFolderItem(##class(Contrast.BI.Dashboard).#DASHBOARD, .sc)
	If '$$$AssertTrue($IsObject(dash), "the dashboard opens") Quit
	Do $$$AssertEquals(dash.title, "Contrast warehouse", "its title")
	Set sources = ""
	For i = 1:1:dash.widgets.Count() { Set sources = sources _ $ListBuild(dash.widgets.GetAt(i).dataSource) }
	Do $$$AssertEquals($ListToString(sources), "Contrast/SupplierOnTimeCommitted.pivot," _ $ListToString(pivots), "six widgets: the chart over the promised-date pivot, then one per pivot, in order")
	Set items = ""
	Set rs = ##class(%SQL.Statement).%ExecDirect(, "SELECT name FROM %DeepSee_UserLibrary.FolderItem WHERE folder->name = 'Contrast' ORDER BY name")
	While rs.%Next() { Set items = items _ $ListBuild(rs.name) }
	Do $$$AssertEquals($ListToString(items), "DampSpells,PartsShort,StockByBand,SupplierOnTimeCommitted,SupplierOnTimeRequested,Warehouse", "the folder holds the five pivots and the dashboard only")
	For i = 1:1:$ListLength(pivots) {
		Set mdx = ##class(%DeepSee.Utils).%GetMDXFromPivot($List(pivots, i), .sc, 0)
		Do $$$AssertTrue($$$ISOK(sc) && (mdx '= ""), $List(pivots, i) _ " gives its query")
		Do $$$AssertNotTrue($ZConvert(mdx, "U") [ "COMMITTEDSHIP", "and it reads no committed ship date")
		Do $$$AssertTrue(..Totals(mdx, .totals), $List(pivots, i) _ "'s query answers")
		Set all(i) = $Get(totals("Early")) + $Get(totals("OnTime")), delivered(i) = $Get(totals("Early")) + $Get(totals("OnTime")) + $Get(totals("Late"))
		Kill totals
	}
	Set ref = ""
	Set board = ##class(Contrast.Test.Kpi).Reference("board.json")
	If '$$$AssertTrue($IsObject(board), "board.json is copied to the instance") Quit
	Set iter = board.suppliers.%GetIterator()
	While iter.%GetNext(, .one) { Set:one.supplierId="ALL" ref = one }
	If '$$$AssertTrue($IsObject(ref), "the reference counts all suppliers") Quit
	Do $$$AssertEquals(all(1), ref.onTimeVsRequested, "Early and OnTime against the date we asked for")
	Do $$$AssertEquals(all(2), ref.onTimeVsCommitted, "Early and OnTime against the promised date")
	Do $$$AssertEquals(delivered(1) _ " " _ delivered(2), ref.delivered _ " " _ ref.delivered, "both count the delivered shipments only")
}

/// Check <code>bi</code> passes within 5 seconds with its sentence and both figures, called alone, through
/// <class>Contrast.Health</class>'s call line, and through the gateway's readiness route.
Method TestReady()
{
	Do ..PostExpected()
	Set board = ##class(Contrast.Test.Kpi).Reference("board.json"), delivered = ""
	Set iter = board.suppliers.%GetIterator()
	While iter.%GetNext(, .one) { Set:one.supplierId="ALL" delivered = one.delivered }
	Set want = "{""deliveredShipments"":" _ delivered _ ",""kpis"":" _ $ListLength(##class(Contrast.Product.Kpi).Expected()) _ "}"
	Set started = $ZHorolog
	Set passed = ##class(Contrast.BI.Dashboard).Ready(.detail, .figures)
	Set seconds = $ZHorolog - started
	Do $$$AssertEquals(passed _ " " _ detail, "1 Cubes, KPIs and dashboard present.", "check bi passes")
	Do $$$AssertEquals(figures.%ToJSON(), want, "with both figures")
	Do $$$AssertTrue(seconds < 5, "within 5 s (" _ $Justify(seconds, 0, 3) _ " s)")
	Do $$$AssertEquals(figures.%GetTypeOf("deliveredShipments") _ " " _ figures.%GetTypeOf("kpis"), "number number", "both figures are numbers")
	Set passed = ##class(Contrast.Health).Call("bi", .detail, .figures, .mode)
	Do $$$AssertEquals(passed _ " " _ detail _ " " _ figures.%ToJSON(), "1 Cubes, KPIs and dashboard present. " _ want, "the readiness call line carries the figures")
	Set check = ..RouteCheck("bi")
	If $$$AssertTrue($IsObject(check), "the readiness route through the gateway answers with check bi") {
		Do $$$AssertEquals(check.state _ " " _ check.detail, "pass Cubes, KPIs and dashboard present.", "the route's check bi passes")
		Do $$$AssertEquals(check.figures.%ToJSON(), want, "and carries the same figures")
	}
}

/// Check <code>bi</code> fails naming the first part that fails: a cube unbuilt, the product's shipment cube counting
/// no delivered shipment while its table holds some, the KPI list unreadable, a KPI not
/// posted, a pivot missing, the dashboard missing, the cube marker set for more than 60 seconds, and a marker that
/// holds no time stamp, or nothing at all; a marker set for less than 60 seconds still passes. Each part is put back before the next.
Method TestReadyFails()
{
	Do ..PostExpected()
	Set name = "CONTRAST_PRODUCT_API_BASE", had = $Data(^Contrast.Config("setting", name), was) # 2
	Try {
		Do $$$AssertStatusOK(##class(%DeepSee.Utils).%KillCube(..#UNBUILT), "cube " _ ..#UNBUILT _ " is emptied")
		Do ..Fails("Cube " _ ..#UNBUILT _ " is not built.", 0)
		Do $$$AssertStatusOK(##class(%DeepSee.Utils).%BuildCube(..#UNBUILT, 0, 0), "and built again")

		Do $$$AssertStatusOK(##class(%DeepSee.Utils).%KillCube("SupplyShipmentCube"), "the product's shipment cube is emptied")
		Do ..Fails("Cube SupplyShipmentCube is not built.", 1)
		Do $$$AssertStatusOK(##class(%DeepSee.Utils).%BuildCube("SUPPLYSHIPMENTCUBE", 0, 0), "and built again")

		Set ^Contrast.Config("setting", name) = "http://127.0.0.1:1/api/SC"
		Do ..Fails("The KPI definitions could not be read from Supply Chain Orchestrator.", 1)
		If had { Set ^Contrast.Config("setting", name) = was } Else { Kill ^Contrast.Config("setting", name) }

		Do ##class(Contrast.Product.Kpi).DeleteDefinition(..#REMOVED, ..#CID, .httpStatus, .message)
		Do $$$AssertEquals(httpStatus, 200, "KPI " _ ..#REMOVED _ " is removed")
		Do ..Fails("KPI " _ ..#REMOVED _ " is not posted.", 1)
		Do ##class(Contrast.Product.Kpi).PostFile(..#REMOVED, ..#CID, .outcome, .detail)
		Do $$$AssertEquals(outcome, "posted", "and posted again")

		Do $$$AssertStatusOK(##class(%DeepSee.UserLibrary.Utils).%DeleteFolderItem(..#MISSING), ..#MISSING _ " is removed")
		Do ..Fails("Pivot " _ ..#MISSING _ " is missing.", 1)
		Do $$$AssertStatusOK(##class(%DeepSee.UserLibrary.Utils).%DeleteFolderItem(##class(Contrast.BI.Dashboard).#DASHBOARD), "the dashboard is removed")
		Do ..Fails("The dashboard Contrast/Warehouse.dashboard is missing.", 1)
		Do $$$AssertStatusOK($System.OBJ.Compile("Contrast.BI.Dashboard", "ck-d"), "the dashboard's class compiles again")
		Do $$$AssertTrue(##class(%DeepSee.UserLibrary.Utils).%FolderItemExists(..#MISSING), "and the pivot is back")

		Set ^Contrast.CubeDirty = ..Utc(-61)
		Set passed = ##class(Contrast.BI.Dashboard).Ready(.detail, .figures)
		Do $$$AssertNotTrue(passed, "a marker set 61 s ago fails the check")
		Do $$$AssertTrue((detail?1"Cube changes have waited "2.3N1" s to be synchronised.") && (+$Piece(detail, "waited ", 2) >= 61), "naming the wait (" _ detail _ ")")
		Set ^Contrast.CubeDirty = ..Utc(-30)
		Do $$$AssertTrue(##class(Contrast.BI.Dashboard).Ready(.detail, .figures), "a marker set 30 s ago does not (" _ detail _ ")")
		Set ^Contrast.CubeDirty = "not a time"
		Do ..Fails("Cube changes are marked with a time that cannot be read.", 1)
		Set ^Contrast.CubeDirty = ""
		Do ..Fails("Cube changes are marked with a time that cannot be read.", 1)
		Kill ^Contrast.CubeDirty
	} Catch ex {
		Do $$$AssertStatusOK(ex.AsStatus(), "the failure test ran to its end")
	}
	If had { Set ^Contrast.Config("setting", name) = was } Else { Kill ^Contrast.Config("setting", name) }
	Kill ^Contrast.CubeDirty
	Do:'##class(Contrast.BI.Dashboard).CubeBuilt(..#UNBUILT, "Contrast_Data.ExposureEpisode") ##class(%DeepSee.Utils).%BuildCube(..#UNBUILT, 0, 0)
	Do:##class(%DeepSee.Utils).%GetCubeFactCount("SupplyShipmentCube")=0 ##class(%DeepSee.Utils).%BuildCube("SUPPLYSHIPMENTCUBE", 0, 0)
	Do:'##class(Contrast.Product.Kpi).IsPosted(..#REMOVED) ##class(Contrast.Product.Kpi).PostFile(..#REMOVED, ..#CID, .outcome, .detail)
	Do:'##class(%DeepSee.UserLibrary.Utils).%FolderItemExists(..#MISSING) $System.OBJ.Compile("Contrast.BI.Dashboard", "ck-d")
	Do $$$AssertTrue(##class(Contrast.BI.Dashboard).Ready(.detail, .figures), "check bi passes again after the test (" _ detail _ ")")
}

/// The KPI count follows the two route switches: seven with both at their defaults, five with the issue route
/// <code>api</code>, six with only the humidity route <code>api</code>; the check passes in each case, and in each
/// <code>api</code> case it still passes once the KPIs the switches leave out are removed from the product. Those are
/// posted again before the next case.
Method TestKpiCount()
{
	Do ..PostExpected()
	Set saved = ##class(Contrast.Test.Kpi).Settings(), out = ""
	Try {
		For case = "::7:", "api::5:ContrastDecisionRequired,ContrastDampSpell", ":api:6:ContrastDampSpell", "api:api:5:ContrastDecisionRequired,ContrastDampSpell" {
			Set issue = $Piece(case, ":"), humidity = $Piece(case, ":", 2), count = $Piece(case, ":", 3), out = $Piece(case, ":", 4)
			Set label = "issue route " _ $Select(issue = "": "default", 1: issue) _ ", humidity route " _ $Select(humidity = "": "default", 1: humidity)
			Kill ^Contrast.Config("setting", "CONTRAST_ISSUE_ROUTE"), ^Contrast.Config("setting", "CONTRAST_HUMIDITY_ROUTE")
			Set:issue'="" ^Contrast.Config("setting", "CONTRAST_ISSUE_ROUTE") = issue
			Set:humidity'="" ^Contrast.Config("setting", "CONTRAST_HUMIDITY_ROUTE") = humidity
			Set passed = ##class(Contrast.BI.Dashboard).Ready(.detail, .figures)
			Do $$$AssertEquals(passed _ " " _ figures.kpis, "1 " _ count, label _ ": kpis " _ count _ " (" _ detail _ ")")
			Continue:out=""
			For i = 1:1:$Length(out, ",") {
				Do ##class(Contrast.Product.Kpi).DeleteDefinition($Piece(out, ",", i), ..#CID, .httpStatus, .message)
				Do $$$AssertEquals(httpStatus, 200, label _ ": KPI " _ $Piece(out, ",", i) _ " is removed")
			}
			Set passed = ##class(Contrast.BI.Dashboard).Ready(.detail, .figures)
			Do $$$AssertEquals(passed _ " " _ detail, "1 Cubes, KPIs and dashboard present.", label _ ": the check passes without " _ out)
			Do ..PostAgain(out)
			Set out = ""
		}
	} Catch ex {
		Do $$$AssertStatusOK(ex.AsStatus(), "the count test ran to its end")
	}
	Do:out'="" ..PostAgain(out)
	Do ##class(Contrast.Test.Kpi).Restore(saved)
}

/// The delivered count of part 2: the product's shipment cube's delivered shipments, as the reference counts them;
/// a query that does not answer gives no count and the part fails.
Method TestDeliveredCount()
{
	Set board = ##class(Contrast.Test.Kpi).Reference("board.json"), delivered = ""
	If '$$$AssertTrue($IsObject(board), "board.json is copied to the instance") Quit
	Set iter = board.suppliers.%GetIterator()
	While iter.%GetNext(, .one) { Set:one.supplierId="ALL" delivered = one.delivered }
	Do $$$AssertTrue(##class(Contrast.BI.Dashboard).DeliveredShipments(.count), "the delivered count answers")
	Do $$$AssertEquals(count, delivered, "with the reference's delivered shipments")
	Do $$$AssertNotTrue(##class(Contrast.BI.Dashboard).DeliveredShipments(.count, "SELECT [Measures].[%COUNT] ON 0 FROM [ContrastNoSuchCube]"), "a query that does not answer fails the part")
	Do $$$AssertEquals(count, "", "and gives no count")
}

/// The damp spells pivot follows the weather source in use: after a start it shows the source in use; set to
/// <code>live</code>, its filter and its own query name that source; set back, it is as the class ships it, and a
/// second call leaves the saved pivot as it is.
Method TestFollowSource()
{
	Set inUse = ##class(Contrast.Weather.Status).SourceInUse()
	Do $$$AssertEquals(##class(Contrast.BI.Dashboard).SourceShown(), inUse, "the damp spells show the source in use after a start (" _ inUse _ ")")
	Try {
		Do $$$AssertStatusOK(##class(Contrast.BI.Dashboard).FollowSource("live"), "the damp spells are set to the live source")
		Do $$$AssertEquals(##class(Contrast.BI.Dashboard).SourceShown(), "live", "and the filter names it")
		Set mdx = ##class(%DeepSee.Utils).%GetMDXFromPivot("Contrast/DampSpells.pivot", .sc, 0)
		Do $$$AssertTrue($$$ISOK(sc) && (mdx [ "&[live]") && '(mdx [ "&[fixture]"), "and so does the pivot's own query (" _ $Extract(mdx, 1, 300) _ ")")
		Do $$$AssertStatusOK(##class(Contrast.BI.Dashboard).FollowSource("fixture"), "the damp spells are set back to the fixture")
		Do $$$AssertEquals(##class(Contrast.BI.Dashboard).SourceShown(), "fixture", "and the filter names it")
		Set saved = ..PivotSaved()
		Do $$$AssertStatusOK(##class(Contrast.BI.Dashboard).FollowSource("fixture"), "a second call for the same source passes")
		Do $$$AssertEquals(..PivotSaved(), saved, "and saves nothing (the pivot's time stamp is unchanged)")
	} Catch ex {
		Do $$$AssertStatusOK(ex.AsStatus(), "the source test ran to its end")
	}
	Do ##class(Contrast.BI.Dashboard).FollowSource(inUse)
}

/// The last stage's check finds the damp spells on another source than the one in use, as after a start with another
/// CONTRAST_WEATHER_SOURCE that skips the done stage, and sets them to the source in use: the check passes and the
/// pivot shows that source; with the pivot already right it passes and saves nothing.
Method TestVerifyFollowsSource()
{
	Set inUse = ##class(Contrast.Weather.Status).SourceInUse(), other = $Select(inUse = "fixture": "live", 1: "fixture")
	Try {
		Do $$$AssertStatusOK(##class(Contrast.BI.Dashboard).FollowSource(other), "the damp spells are set to the "_other_" source, not the "_inUse_" in use")
		Set sc = ##class(Contrast.Stage.ProductLoop).VerifySource(.detail)
		Do $$$AssertStatusOK(sc, "the stage's check of the source passes ("_$Get(detail)_")")
		Do $$$AssertEquals(##class(Contrast.BI.Dashboard).SourceShown(), inUse, "and the damp spells show the source in use again")
		Set saved = ..PivotSaved()
		Do $$$AssertStatusOK(##class(Contrast.Stage.ProductLoop).VerifySource(.detail), "a second check passes")
		Do $$$AssertEquals(..PivotSaved(), saved, "and saves nothing")
	} Catch ex {
		Do $$$AssertStatusOK(ex.AsStatus(), "the check ran to its end")
	}
	Do ##class(Contrast.BI.Dashboard).FollowSource(inUse)
}

/// The time the damp spells pivot was last saved.
ClassMethod PivotSaved() As %String [ Private ]
{
	Set pivot = ##class(%DeepSee.UserLibrary.Utils).%OpenFolderItem("Contrast/DampSpells.pivot", .sc)
	Quit $Select($IsObject(pivot): pivot.timeModified, 1: "")
}

/// Our three pivots keep one head per row, not per column: with a second row in each of our three tables written at
/// another time (a lot of another plan, a shortage written later, a second damp spell), the stock pivot's columns are
/// still the bands, the parts short pivot's the five measures and the damp spells pivot's its two measures; each row
/// sits under its own head, with every measure filled where the row has facts. The rows are removed and the cubes
/// synchronised again at the end.
Method TestOneHeadPerPivot()
{
	Set ws = "t-dash-"_$Job, episode = "t-dash-ep-"_$Job, lot = "t-dash-lot-"_$Job, today = +$Horolog, now = ..Utc(0)
	Try {
		&sql(INSERT INTO Contrast_Data.LotEligibility (workspaceId, generation, lotId, partId, planId, planningDate, windowDate, band, quantity, freeQuantity)
			VALUES (:ws, 1, :lot, 'PART001', 'pl-t-1', :today, :today, 'inside_window', 5, 5))
		Set inserted = SQLCODE
		&sql(INSERT INTO Contrast_Data.ShortageState (workspaceId, generation, episodeId, partId, planId, planRevision, planningDate, state, decisionRequired,
				ordersOverdue, ordersToday, ordersNext7Days, ordersLater, ordersBlocked, ordersOnlyBlocker, unitsShort, eligibleUnits, evidenceRevision, isCurrent, updatedAt)
			VALUES ('base', 999999, :episode, 'PART001', 'pl-t-1', 1, :today, 'decision_required', 1, 1, 1, 1, 1, 1, 1, 5, 0, 1, 1, :now))
		Set inserted = inserted + SQLCODE
		&sql(INSERT INTO Contrast_Data.ExposureEpisode (id, source, state, firstHourAt, lastHourAt, hours, peakPct, thresholdPct, minHours, isNewest, openedAt, endedAt)
			VALUES (:episode, 'fixture', 'ended', '2026-12-20 01:00:00', '2026-12-20 06:00:00', 6, 90, 85, 6, 0, :now, :now))
		Set inserted = inserted + SQLCODE
		If '$$$AssertEquals(inserted, 0, "a second row in each of the three tables") Quit
		Set ^Contrast.CubeDirty = now
		Do $$$AssertStatusOK(##class(Contrast.BS.HandoffWorker).SyncCubes(), "and the cubes synchronised")

		Do ..Grid("Contrast/StockByBand.pivot", .cols, .rows, .full)
		Do $$$AssertTrue(..OnlyOf(cols, "Expired/Units,Too close to expiry to ship/Units,Far enough from expiry to ship/Units,No expiry date/Units"), "the stock pivot's columns are the bands only, in plain words (" _ $ListToString(cols) _ ")")
		Do $$$AssertTrue((rows [ ("|" _ ..BaseHead() _ "|")) && (rows [ ("|" _ $ZDate(today, 3) _ "|")), "its rows sit under each plan's heads (" _ $Extract(rows, 1, 300) _ ")")

		Do ..Grid("Contrast/PartsShort.pivot", .cols, .rows, .full)
		Do $$$AssertEquals($ListLength(cols), 5, "the parts short pivot has its five measures as columns (" _ $ListToString(cols) _ ")")
		Do $$$AssertTrue(..OnlyOf(cols, "Units short,Orders overdue,Orders today,Orders in the next 7 days,Orders later,unitsShort,ordersOverdue,ordersToday,ordersNext7Days,ordersLater"), "and nothing else")
		Do $$$AssertEquals(full, 1, "every row has all five filled")
		Do $$$AssertTrue($Length(rows, "|Planning date ") > 2, "the two rows sit under their own heads (" _ rows _ ")")

		Do ..Grid("Contrast/DampSpells.pivot", .cols, .rows, .full)
		Do $$$AssertEquals($ListLength(cols), 2, "the damp spells pivot has its two measures as columns (" _ $ListToString(cols) _ ")")
		Do $$$AssertEquals(full, 1, "every spell has both filled")
		Do $$$AssertTrue(rows [ "|2026-12-20 06:00 UTC|", "the second spell sits under its last damp hour (" _ rows _ ")")
		Do $$$AssertTrue($Length(rows, " UTC|") > 2, "and the first under its own")
	} Catch ex {
		Do $$$AssertStatusOK(ex.AsStatus(), "the head test ran to its end")
	}
	&sql(DELETE FROM Contrast_Data.LotEligibility WHERE workspaceId = :ws)
	&sql(DELETE FROM Contrast_Data.ShortageState WHERE workspaceId = 'base' AND episodeId = :episode)
	&sql(DELETE FROM Contrast_Data.ExposureEpisode WHERE id = :episode)
	Set ^Contrast.CubeDirty = ..Utc(0)
	Do $$$AssertStatusOK(##class(Contrast.BS.HandoffWorker).SyncCubes(), "the rows removed and the cubes synchronised again")
	Kill ^Contrast.CubeDirty
	Do ..Grid("Contrast/StockByBand.pivot", .cols, .rows, .full)
	Do $$$AssertNotTrue(rows [ ("|" _ $ZDate(today, 3) _ "|"), "and the stock pivot shows one head again")
}

/// The dashboard reads in plain words: the stock pivot heads its columns with what the shelf life rule says of a lot,
/// what can ship first, and names each part as the product does; the parts short pivot names its parts the same way;
/// no title speaks of a workspace or a band. The band's and the part's keys stay the stored values, which the KPIs
/// read.
Method TestPlainWords()
{
	Do $$$AssertEquals(..Heads("SELECT [band].[H1].[band].Members ON 0 FROM [ContrastLotEligibility] WHERE [Measures].[units]"), "Far enough from expiry to ship,Too close to expiry to ship,Expired", "the bands in plain words, what can ship first")
	Do $$$AssertEquals(##class(Contrast.BI.Dashboard).BandName("eligible") _ "|" _ ##class(Contrast.BI.Dashboard).BandName("inside_window") _ "|" _ ##class(Contrast.BI.Dashboard).BandName("expired") _ "|" _ ##class(Contrast.BI.Dashboard).BandName("no_expiry") _ "|" _ ##class(Contrast.BI.Dashboard).BandName("other"), "Far enough from expiry to ship|Too close to expiry to ship|Expired|No expiry date|other", "each band's words, and a band with none as it is stored")
	Set board = ##class(Contrast.Test.Kpi).Reference("board.json")
	If $$$AssertTrue($IsObject(board), "board.json is copied to the instance") {
		Do $$$AssertEquals(..Mdx("SELECT [Measures].[units] ON 0 FROM [ContrastLotEligibility] WHERE [band].[H1].[band].&[inside_window]"), board.summary.stock.insideWindow, "the band is still read by its stored key")
	}
	Set rs = ##class(%DeepSee.ResultSet).%New()
	Set sc = rs.%PrepareMDX("SELECT [Measures].[units] ON 0, [part].[H1].[id].Members ON 1 FROM [ContrastLotEligibility]")
	Set:$$$ISOK(sc) sc = rs.%Execute()
	If '$$$AssertStatusOK(sc, "the stock cube lists its parts") Quit
	Set shown = "", parts = rs.%GetAxisSize(2)
	For r = 1:1:parts {
		Kill names
		Do rs.%GetOrdinalLabel(.names, 2, r)
		Set shown = shown _ $ListBuild($Get(names(1)))
	}
	Set held = "", ids = 0
	Set names = ##class(%SQL.Statement).%ExecDirect(, "SELECT name FROM SC_Data.Product WHERE uid IN (SELECT DISTINCT partId FROM Contrast_Data.LotEligibility) ORDER BY name")
	While names.%Next() { Set held = held _ $ListBuild(names.name) }
	For r = 1:1:parts { Set:($List(shown, r) ? 1"PART"3N) ids = ids + 1 }
	Do $$$AssertTrue(parts > 0, "the stock cube holds parts (" _ parts _ ")")
	Do $$$AssertEquals(ids, 0, "no part is shown by its id (" _ $ListToString(shown) _ ")")
	Do $$$AssertEquals($ListToString(shown, "|"), $ListToString(held, "|"), "each part reads as the product names it, in the order of the names")
	Do $$$AssertEquals(##class(Contrast.BI.Dashboard).PartName("PART001") _ "|" _ ##class(Contrast.BI.Dashboard).PartName("PART-none") _ "|" _ ##class(Contrast.BI.Dashboard).PartName(""), "Candy Canes (12 ct)|PART-none|", "a part's name as the product holds it, its id when the product holds none")
	Do $$$AssertEquals(..Mdx("SELECT [Measures].[units] ON 0 FROM [ContrastLotEligibility] WHERE [part].[H1].[id].&[PART001]"), ..Count("SELECT SUM(quantity) FROM Contrast_Data.LotEligibility WHERE partId = 'PART001'"), "a part is still read by its id")
	Do ..Grid("Contrast/PartsShort.pivot", .cols, .rows, .full)
	Do $$$AssertTrue((rows [ "|Candy Canes (12 ct)|") && '(rows [ "|PART001|"), "the parts short pivot names the part short (" _ rows _ ")")
	Set dash = ##class(%DeepSee.UserLibrary.Utils).%OpenFolderItem(##class(Contrast.BI.Dashboard).#DASHBOARD, .sc)
	If '$$$AssertTrue($IsObject(dash), "the dashboard opens") Quit
	Set titles = ""
	For i = 1:1:dash.widgets.Count() { Set titles = titles _ $ListBuild(dash.widgets.GetAt(i).title) }
	Do $$$AssertEquals($ListToString(titles, "|"), "Late deliveries by supplier, against the promised date|On time against the date we asked for|On time against the promised date|Stock by shelf life, in units|Parts short now, and the orders waiting for them|Damp spells by the day they started", "the six titles, with no word of a workspace or a band")
}

/// The dashboard's first widget is a chart: bars of the deliveries later than promised, one for each supplier, drawn
/// from the promised-date pivot through a filter of its own that keeps the late ones, so the bars are the Late column
/// of the table beside them. The widgets lie on a grid no larger than the viewer lays out, and none overlaps another.
Method TestChart()
{
	Set dash = ##class(%DeepSee.UserLibrary.Utils).%OpenFolderItem(##class(Contrast.BI.Dashboard).#DASHBOARD, .sc)
	If '$$$AssertTrue($IsObject(dash), "the dashboard opens") Quit
	Set chart = dash.widgets.GetAt(1), charts = 0
	For i = 1:1:dash.widgets.Count() { Set:(dash.widgets.GetAt(i).subtype '= "pivot") charts = charts + 1 }
	Do $$$AssertEquals(chart.type _ " " _ chart.subtype _ " " _ charts, "pivot barChart 1", "the first widget is the one chart, in bars")
	Do $$$AssertEquals(chart.dataSource, "Contrast/SupplierOnTimeCommitted.pivot", "over the promised-date pivot")
	Do $$$AssertEquals(chart.controls.Count(), 1, "with one control")
	If chart.controls.Count() = 1 {
		Set control = chart.controls.GetAt(1)
		Do $$$AssertEquals(control.type _ " " _ control.action _ " " _ control.targetProperty _ " " _ control.value, "hidden applyFilter [actualVsCommittedDelivery].[H1].[status] &[Late]", "a filter nobody sees that keeps the late deliveries")
	}
	Set mdx = ##class(%DeepSee.Utils).%GetMDXFromPivot("Contrast/SupplierOnTimeCommitted.pivot", .sc, 0)
	Do $$$AssertTrue(..Totals(mdx, .totals), "the pivot's query answers")
	Set late = ..Mdx("SELECT [Measures].[%COUNT] ON 0 FROM [SupplyShipmentCube] WHERE ([status].[H1].[status].&[Delivered],[actualVsCommittedDelivery].[H1].[status].&[Late])")
	Do $$$AssertTrue((late > 0) && (late = $Get(totals("Late"))), "the bars sum to the table's Late column (" _ late _ ", " _ $Get(totals("Late")) _ ")")
	Do $$$AssertTrue((dash.gridRows <= 30) && (dash.gridCols <= 30), "the grid is one the viewer lays out (" _ dash.gridRows _ " by " _ dash.gridCols _ ")")
	Set clash = "", outside = ""
	For i = 1:1:dash.widgets.Count() {
		Set w = dash.widgets.GetAt(i)
		If ((w.homeRowL + w.rowSpanL) > dash.gridRows) || ((w.homeColL + w.colSpanL) > dash.gridCols) Set outside = outside _ " " _ w.name
		For r = w.homeRowL:1:(w.homeRowL + w.rowSpanL - 1) {
			For c = w.homeColL:1:(w.homeColL + w.colSpanL - 1) {
				Set:$Data(cell(r, c)) clash = clash _ " " _ w.name _ "/" _ cell(r, c)
				Set cell(r, c) = w.name
			}
		}
	}
	Do $$$AssertEquals(outside, "", "no widget reaches outside the grid")
	Do $$$AssertEquals($Extract(clash, 1, 80), "", "no widget lies over another")
	Set free = 0
	For r = 0:1:(dash.gridRows - 1) { For c = 0:1:(dash.gridCols - 1) { Set:'$Data(cell(r, c)) free = free + 1 } }
	Do $$$AssertEquals(free, 0, "and the widgets fill the grid")
}

/// The stock pivot's calculation head for the base workspace's current plan.
ClassMethod BaseHead() As %String
{
	Set rs = ##class(%SQL.Statement).%ExecDirect(, "SELECT currentPlanId FROM Contrast_Data.Workspace WHERE id = 'base'")
	Quit:'rs.%Next() ""
	Quit ##class(Contrast.BI.Dashboard).Minute(##class(Contrast.BI.Dashboard).PlanTime("base", rs.currentPlanId))
}

/// Runs pivot <var>pivot</var>'s query: <var>cols</var> lists its column heads, each as its labels from the outermost
/// in, joined by "/"; <var>rows</var> joins every label of every row, outer heads too, as <code>|label|label|</code>;
/// and <var>full</var> is 1 when every cell of every row holds a value.
ClassMethod Grid(pivot As %String, Output cols As %List, Output rows As %String, Output full As %Boolean)
{
	Set cols = "", rows = "|", full = 0
	Set mdx = ##class(%DeepSee.Utils).%GetMDXFromPivot(pivot, .sc, 0)
	Quit:$$$ISERR(sc)
	Set rs = ##class(%DeepSee.ResultSet).%New()
	Set sc = rs.%PrepareMDX(mdx)
	Set:$$$ISOK(sc) sc = rs.%Execute()
	Quit:$$$ISERR(sc)
	For c = 1:1:rs.%GetAxisSize(1) {
		Kill names
		Set n = rs.%GetOrdinalLabel(.names, 1, c), head = ""
		For k = n:-1:1 { Set head = head _ $Select(head = "": "", 1: "/") _ $Get(names(k)) }
		Set cols = cols _ $ListBuild(head)
	}
	Set full = 1
	For r = 1:1:rs.%GetAxisSize(2) {
		Kill names
		Set n = rs.%GetOrdinalLabel(.names, 2, r)
		For k = 1:1:n { Set rows = rows _ $Get(names(k)) _ "|" }
		For c = 1:1:rs.%GetAxisSize(1) { Set:(rs.%GetOrdinalValue(c, r) = "") full = 0 }
	}
}

/// 1 when <var>list</var> holds at least one item and every item is one of the comma-separated <var>allowed</var>.
ClassMethod OnlyOf(list As %List, allowed As %String) As %Boolean
{
	Set allowed = $ListFromString(allowed), only = ($ListLength(list) > 0)
	For i = 1:1:$ListLength(list) { Set:'$ListFind(allowed, $List(list, i)) only = 0 }
	Quit only
}

/// Posts again from its file each KPI of the comma-separated <var>names</var> that the product no longer holds.
ClassMethod PostAgain(names As %String)
{
	For i = 1:1:$Length(names, ",") {
		Set kpi = $Piece(names, ",", i)
		Do:'##class(Contrast.Product.Kpi).IsPosted(kpi) ##class(Contrast.Product.Kpi).PostFile(kpi, ..#CID, .outcome, .detail)
	}
}

/// Asserts that check <code>bi</code> fails with <var>want</var>, carries <code>kpis</code>, and carries
/// <code>deliveredShipments</code> exactly when <var>read</var> says the count was read before the failing part.
Method Fails(want As %String, read As %Boolean)
{
	Set passed = ##class(Contrast.BI.Dashboard).Ready(.detail, .figures)
	Do $$$AssertEquals(passed _ " " _ detail, "0 " _ want, "check bi fails: " _ want)
	Do $$$AssertEquals(figures.%IsDefined("kpis") _ " " _ figures.%IsDefined("deliveredShipments"), "1 " _ read, "kpis always, deliveredShipments " _ $Select(read: "once read", 1: "not read yet"))
}

/// Builds our five cubes as stage <code>product_loop</code> does, and the product's shipment cube when it holds no
/// fact yet.
ClassMethod BuildCubes() As %Status
{
	If ##class(%DeepSee.Utils).%GetCubeFactCount("SupplyShipmentCube") = 0 {
		Set sc = ##class(%DeepSee.Utils).%BuildCube("SUPPLYSHIPMENTCUBE", 0, 0)
		Quit:$$$ISERR(sc) sc
	}
	Set cubes = ##class(Contrast.BI.Dashboard).#CUBES, sc = $$$OK
	For i = 1:1:$Length(cubes, ",") {
		Set sc = ##class(%DeepSee.Utils).%BuildCube($Piece($Piece(cubes, ",", i), ":"), 0, 0)
		Quit:$$$ISERR(sc)
	}
	Quit sc
}

/// Posts from its file each KPI the product does not hold yet; an issue KPI posted here is noted, to be removed at
/// the end.
Method PostExpected()
{
	Set all = ##class(Contrast.Product.Kpi).All()
	For i = 1:1:$ListLength(all) {
		Set kpi = $List(all, i)
		Continue:##class(Contrast.Product.Kpi).IsPosted(kpi)
		Do ##class(Contrast.Product.Kpi).PostFile(kpi, ..#CID, .outcome, .detail)
		Do $$$AssertEquals(outcome, "posted", "KPI " _ kpi _ " posted from its file")
		Set:(kpi="ContrastDecisionRequired")||(kpi="ContrastDampSpell") ..PostedHere = ..PostedHere _ $ListBuild(kpi)
	}
}

/// The one cell of an MDX query; "" when it does not answer.
ClassMethod Mdx(mdx As %String) As %String
{
	Set rs = ##class(%DeepSee.ResultSet).%New()
	Set sc = rs.%PrepareMDX(mdx)
	Set:$$$ISOK(sc) sc = rs.%Execute()
	Quit:$$$ISERR(sc) ""
	Quit rs.%GetOrdinalValue(1)
}

/// The column heads of an MDX query's first axis, joined by commas.
ClassMethod Heads(mdx As %String) As %String
{
	Set rs = ##class(%DeepSee.ResultSet).%New(), heads = ""
	Set sc = rs.%PrepareMDX(mdx)
	Set:$$$ISOK(sc) sc = rs.%Execute()
	Quit:$$$ISERR(sc) ""
	For c = 1:1:rs.%GetAxisSize(1) {
		Kill names
		Do rs.%GetOrdinalLabel(.names, 1, c)
		Set heads = heads _ $Select(heads = "": "", 1: ",") _ $Get(names(1))
	}
	Quit heads
}

/// Runs <var>mdx</var> and sums each column over the rows into <var>totals</var>, by the column's innermost head.
ClassMethod Totals(mdx As %String, Output totals) As %Boolean
{
	Kill totals
	Set rs = ##class(%DeepSee.ResultSet).%New()
	Set sc = rs.%PrepareMDX(mdx)
	Set:$$$ISOK(sc) sc = rs.%Execute()
	Quit:$$$ISERR(sc) 0
	Set rows = rs.%GetAxisSize(2)
	For c = 1:1:rs.%GetAxisSize(1) {
		Kill names
		Set n = rs.%GetOrdinalLabel(.names, 1, c), head = $Get(names(1))
		For r = 1:1:$Select(rows < 1: 1, 1: rows) {
			Set totals(head) = $Get(totals(head)) + rs.%GetOrdinalValue(c, r)
		}
	}
	Quit 1
}

/// The check <var>id</var> of the readiness route, called through the gateway as CI calls it; "" when the route
/// does not answer. The stored answer is cleared first, so the route runs every check again.
ClassMethod RouteCheck(id As %String) As %DynamicObject
{
	Kill ^Contrast.Health("ready")
	Set request = ##class(%Net.HttpRequest).%New(), request.Server = "gateway", request.Port = 80, request.Timeout = 20
	Set sc = request.Get("/contrast/api/v1/health/ready")
	Quit:$$$ISERR(sc) ""
	Try {
		Set answer = ##class(%DynamicObject).%FromJSON(request.HttpResponse.Data)
	} Catch {
		Set answer = ""
	}
	Quit:'$IsObject(answer) ""
	Set found = "", iter = answer.checks.%GetIterator()
	While iter.%GetNext(, .check) { Set:check.id=id found = check }
	Quit found
}

/// The single number an SQL count or sum gives.
ClassMethod Count(sql As %String) As %Integer
{
	Set rs = ##class(%SQL.Statement).%ExecDirect(, sql)
	Quit:'rs.%Next() ""
	Quit +rs.%GetData(1)
}

/// UTC now plus <var>seconds</var>, as the cube marker holds it.
ClassMethod Utc(seconds As %Integer) As %String
{
	Set ts = $ZTimeStamp, total = (+ts * 86400) + ($Piece(ts, ",", 2) \ 1) + seconds
	Quit $ZDateTime((total \ 86400) _ "," _ (total # 86400), 3, 1, 0)
}

}
