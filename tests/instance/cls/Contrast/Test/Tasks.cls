/// <p><b>In short.</b> Proves the contest's four tasks on an instance: the next lot of an ingredient, the supplier KPIs
/// and the late deliveries by supplier, the humidity alert, and the dashboard's figures and pivots.
/// <code>scripts/checks/run.sh</code> runs each test method on the fixture its row of the id table names. It never
/// types a reference figure in: each is read by key from the copied <code>extras.json</code> and
/// <code>board.json</code>.</p>
/// Instance tests of the contest's tasks. Task 2, the next lot of a part: the answers of
/// <class>Contrast.Engine</class>'s <method>NextLots</method> and of <code>GET /lots/next</code> through the gateway
/// on the base workspace, held to the reference's lot examples. Tasks 1 and 4 start with what stage
/// <code>product_loop</code> leaves after a start: our cubes and the product's shipment cube built, our KPI
/// definitions posted, the product's issue check forced once, and a second start that posts nothing. Then task 1's
/// supplier KPIs and late deliveries by supplier, and task 4's figures, dashboard and pivots. Task 3, the humidity alert:
/// what the start's weather pass raised, the routes that show it, and its decision made on our page or answered in the
/// product's worklist.
/// <p>They run on an instance in the state a first start leaves (F1): the base workspace on the Friday scenario, in
/// generation 1 with a current plan, planning on 11 December 2026, with no release and no reservation;
/// <method>TestNextLotAfterRelease</method> and <method>TestNextLotOnTheBoardAfterRelease</method> run on F2, after the release of the orders due now, and
/// <method>TestDashboard</method> on either; <method>TestHumidity</method> with test mode on, and
/// <method>TestHumidityDecide</method> and <method>TestHumidityWorklist</method> each on an F1 of its own, as each makes
/// the one first answer the start's humidity decision takes. They read, except that a test of task 1 or 4 posts from
/// its file a KPI the instance lacks and builds one of our cubes that is not built, and puts both back after it; that
/// the humidity tests write what task 3's steps write, and put back the setting and the replay they change; and that
/// a test of task 1 or 4 builds the product's shipment cube when that holds no fact yet, and leaves it built, as the
/// product's own task builds it every minute anyway. Every figure of the reference is read by key from the copied
/// <code>extras.json</code> (<parameter>REFERENCE</parameter>) and <code>board.json</code>
/// (<parameter>BOARD</parameter>). What the stage did is read from its row and from the event log lines of the
/// product calls it made while it ran.</p>
Class Contrast.Test.Tasks Extends %UnitTest.TestCase
{

/// Where the instance holds the copy of <code>tests/reference/extras.json</code>.
Parameter REFERENCE = "/tmp/contrast-reference/extras.json";

/// The product's own shipment cube, which stage <code>product_loop</code> builds after ours.
Parameter SHIPMENTCUBE = "SupplyShipmentCube";

/// Where the instance holds the copy of <code>tests/reference/board.json</code>.
Parameter BOARD = "/tmp/contrast-reference/board.json";

/// The correlation id of the product calls and route calls these tests make.
Parameter CID = "c-tasks-test-0000000000000000001";

/// The warehouse dashboard and its five pivots, the two supplier pivots first, against the requested date and
/// then the promised one.
Parameter DASHBOARD = "Contrast/Warehouse.dashboard";

Parameter PIVOTS = "Contrast/SupplierOnTimeRequested.pivot,Contrast/SupplierOnTimeCommitted.pivot,Contrast/StockByBand.pivot,Contrast/PartsShort.pivot,Contrast/DampSpells.pivot";

/// The planning date of the Friday scenario, which the calls below are written for.
Parameter PLANNINGDATE = "2026-12-11";

/// The keys of a lot example that the engine answers, compared by key: every key of the example but the planning
/// date, which the answer leaves out, and the requested ship date, which it does not repeat.
Parameter LOTKEYS = "partId,quantity,shipDateForPlanning,boundary,result,shortfall,freeEligibleUnits,lot,picks,candidates,skipped";

/// The six keys the answer adds to the engine's: the ship date used, whether it was raised to the planning date, the
/// shelf life in days, the part's name, the reading of the shelf life's last day and the other reading's lots.
Parameter ADDEDKEYS = "shipDate,shipDateRaised,shelfLifeDays,partName,shelfLifeLastDay,otherReading";

/// Calls 1 to 7 of task 2, each entry: the call's number, the part, the quantity, the ship date asked for, the
/// requested ship date of its lot example (empty where the example has none, as for a ship date on the planning
/// date) and the result the call is about.
Parameter LOTCALLS = "1|PART004|1|2026-12-11||covered,2|PART004|100|2026-12-11||covered,3|PART004|1|2026-12-12|2026-12-12|covered,4|PART004|1|2026-12-01|2026-12-01|covered,5|PART016|1|2026-12-11||covered,6|PART001|71|2026-12-11||not_enough,7|PART002|1|2027-01-20|2027-01-20|none_free";

/// Calls 8 and 9 of task 2, after the release of the orders due now, in the form of <parameter>LOTCALLS</parameter>.
Parameter AFTERCALLS = "8|PART001|4|2026-12-11||none_free,9|PART004|100|2026-12-11||covered";

/// The fields of a whole weather status, as the description requires them.
Parameter WEATHERSTATUS = "source,freshness,threshold,minHours,latestReading,episode,humidityIssue,humidityDecision,expected,fixtureWindow,label,readings,episodesInWindow,location,sourceFacts,fetchFailure";

/// A humidity decision id of the right form that no decision has.
Parameter NOHUMIDITY = "dh-1-ex-fixture-2000010100";

/// Seconds a test waits for the start's humidity decision to await a choice: its raise, then the product's analysis,
/// which begins at the product's next full minute.
Parameter HUMIDITYWAIT = 300;

/// Seconds a test waits for a choice or a worklist answer to be settled.
Parameter DECISIONWAIT = 120;

/// Seconds a test waits for a new analysis after "Try again" to bring a new decision task.
Parameter ANALYSISWAIT = 240;

/// The KPIs a test posted from their files because the instance lacked them, removed again after that test.
Property PostedHere As %List;

/// Our cubes a test built because the instance had not, emptied again after that test.
Property BuiltHere As %List;

/// Puts back what the test changed: a KPI it posted is removed and a cube it built is emptied, so the tests of what
/// a start leaves read the start's work and not a test's.
Method OnAfterOneTest(testname As %String) As %Status
{
	For i = 1:1:$ListLength(..PostedHere) {
		Do ##class(Contrast.Product.Kpi).DeleteDefinition($List(..PostedHere, i), ..#CID, .httpStatus, .message)
	}
	For i = 1:1:$ListLength(..BuiltHere) {
		Do ##class(%DeepSee.Utils).%KillCube($List(..BuiltHere, i))
	}
	Set ..PostedHere = "", ..BuiltHere = ""
	Quit $$$OK
}

/// Calls 1 to 7 of task 2 on the base workspace. Each answer of <method>NextLots</method> holds exactly the engine's
/// keys and the four the route adds; its engine fields equal its lot example by key; it carries the ship date asked
/// for, raised to the planning date for call 4 only (the one ship date before it), the shelf life setting and the
/// part's name in the product's catalogue; and it names no lot as taken by earlier orders. When the last day of the
/// shelf life counts, a later ship date than the planning date picks another lot of PART004 (call 3 against call 1);
/// under the default reading both pick the same lot.
Method TestNextLotFromEngine()
{
	If '..OnF1() Quit
	Set extras = ..Extras(), shelfLife = ##class(Contrast.Setup).Setting("CONTRAST_SHELF_LIFE_DAYS")
	Set keys = ..SortedKeys(..#LOTKEYS_","_..#ADDEDKEYS)
	For i = 1:1:$Length(..#LOTCALLS, ",") {
		Set call = $Piece(..#LOTCALLS, ",", i)
		Set n = $Piece(call, "|"), part = $Piece(call, "|", 2), quantity = $Piece(call, "|", 3)
		Set shipDate = $Piece(call, "|", 4), exampleDate = $Piece(call, "|", 5), about = $Piece(call, "|", 6)
		Set label = "call "_n_" ("_part_", "_quantity_", "_shipDate_")"
		Set example = ..LotExample(extras, "friday", part, quantity, exampleDate, .found)
		If '$$$AssertEquals(found, 1, label_": the reference has one lot example for it") Continue
		If '$$$AssertEquals(example.result, about, label_": the lot example's result is "_about) Continue
		Set got = ""
		Try {
			Set got = ##class(Contrast.Engine).NextLots("base", 1, part, quantity, shipDate)
		} Catch ex {
			Do $$$AssertFailure(label_": NextLots threw "_ex.DisplayString())
		}
		If '$IsObject(got) Continue
		Set lot(n) = $Select($IsObject(got.lot): got.lot.lotId, 1: "")
		Do $$$AssertEquals(..SortedKeys(..Keys(got)), keys, label_": the answer's keys")
		Set same = 1
		For k = 1:1:$Length(..#LOTKEYS, ",") {
			Set key = $Piece(..#LOTKEYS, ",", k)
			Set mine = ..Canonical(got, key), theirs = ..Canonical(example, key)
			If mine '= theirs {
				Set same = 0
				Do $$$LogMessage(label_" "_key_": "_$Extract(mine, 1, 400)_" against "_$Extract(theirs, 1, 400))
			}
		}
		Do $$$AssertTrue(same, label_": the engine's fields equal the lot example by key")
		Do $$$AssertEquals(got.shipDate, shipDate, label_": the ship date asked for")
		Do $$$AssertEquals(got.%GetTypeOf("shipDateRaised"), "boolean", label_": shipDateRaised is a boolean")
		Do $$$AssertEquals(got.shipDateRaised, (n = 4), label_": the ship date is raised for call 4 only")
		Do $$$AssertEquals(got.shelfLifeDays, shelfLife, label_": the shelf life setting, "_shelfLife_" days")
		Set name = ..PartName(part)
		Do $$$AssertTrue(name '= "", label_": the catalogue names "_part)
		Do $$$AssertEquals(got.partName, name, label_": the part's name")
		Do $$$AssertNotTrue(got.%ToJSON() [ "taken_by_earlier_orders", label_": no lot is said to be taken by earlier orders")
	}
	// When the last day counts, call 3's later ship date passes over call 1's lot; under the default reading (too soon)
	// both calls name the same lot, as the reference's lot examples do.
	If $Data(lot(1)) && $Data(lot(3)) {
		If ##class(Contrast.Setup).Setting("CONTRAST_SHELF_LIFE_LAST_DAY") = "counts" {
			Do $$$AssertTrue((lot(1) '= "") && (lot(3) '= "") && (lot(1) '= lot(3)), "call 3's later ship date picks another lot than call 1: "_lot(1)_", "_lot(3))
		} Else {
			Do $$$AssertTrue((lot(1) '= "") && (lot(1) = lot(3)), "under the default reading call 3's later ship date picks call 1's lot: "_lot(1)_", "_lot(3))
		}
	}
}

/// Task 2 through the gateway on F1: <code>GET /lots/next</code> with the README's call as typed (the part only,
/// call 0), then calls 1 to 7. Each answer holds exactly the answer's fields; its engine fields equal its lot example
/// by key, written in the answer's forms; it carries the ship date asked for (the planning date for call 0), raised to
/// the planning date for call 4 only, the shelf life setting and the part's name; and it names no lot as taken by
/// earlier orders.
Method TestNextLot()
{
	If '..OnF1() Quit
	Set extras = ..Extras()
	Set lot(0) = ..AssertRouteLot(extras, "friday", 0, "PART004", "", "", "", "covered")
	For i = 1:1:$Length(..#LOTCALLS, ",") {
		Set call = $Piece(..#LOTCALLS, ",", i), n = $Piece(call, "|")
		Set lot(n) = ..AssertRouteLot(extras, "friday", n, $Piece(call, "|", 2), $Piece(call, "|", 3), $Piece(call, "|", 4), $Piece(call, "|", 5), $Piece(call, "|", 6))
	}
	Do $$$AssertEquals(lot(0), lot(1), "the README's call answers with the lot of call 1")
}

/// Task 2 through the gateway on F2, after the release of the orders due now: calls 8 and 9, held to the lot
/// examples after that release as <method>TestNextLot</method> holds calls 1 to 7. They only read.
Method TestNextLotAfterRelease()
{
	If '..OnF2() Quit
	Set extras = ..Extras()
	For i = 1:1:$Length(..#AFTERCALLS, ",") {
		Set call = $Piece(..#AFTERCALLS, ",", i)
		Do ..AssertRouteLot(extras, "afterReleaseOfDueNow", $Piece(call, "|"), $Piece(call, "|", 2), $Piece(call, "|", 3), $Piece(call, "|", 4), $Piece(call, "|", 5), $Piece(call, "|", 6))
	}
}

/// After a start, stage <code>product_loop</code> is done and our five cubes are built, each with one fact for each
/// row of its source table. The product's shipment cube is built too; when the 17 tables of the snapshot hold
/// exactly the rows the load expects, it holds one fact for each supplier shipment (1,777), and otherwise its count
/// is only recorded.
Method TestStartBuiltCubes()
{
	If '..StageWindow(.from, .to) Quit
	Set cubes = ##class(Contrast.BI.Dashboard).#CUBES
	For i = 1:1:$Length(cubes, ",") {
		Set cube = $Piece($Piece(cubes, ",", i), ":"), table = $Piece($Piece(cubes, ",", i), ":", 2)
		If '$$$AssertTrue(##class(Contrast.BI.Dashboard).CubeBuilt(cube, table), "cube "_cube_" is built") Continue
		Do $$$AssertEquals(##class(%DeepSee.Utils).%GetCubeFactCount(cube), ..Count("SELECT COUNT(*) FROM "_table), "cube "_cube_" holds one fact for each row of "_table)
	}
	Set facts = ##class(%DeepSee.Utils).%GetCubeFactCount(..#SHIPMENTCUBE)
	Do $$$AssertTrue(facts > 0, "the product's cube "_..#SHIPMENTCUBE_" is built ("_facts_" facts)")
	// The product's own task and the flag syncs build some of these cubes too, so what the stage built is read from
	// what only its cube step writes: its line in our log while it ran, and its record of the product's cube.
	Set line = ..StageLine(from, to, "cubes built ")
	Do $$$AssertEquals(+$Piece(line, " ", 3), $Length(cubes, ",") + 1, "while the stage ran it wrote that it built our cubes and the product's ("_line_")")
	Set record = $Get(^Contrast.Install("shipmentFacts"))
	If '$$$AssertTrue(record '= "", "the stage recorded the facts of the product's cube") Set record = "{}"
	Set record = ##class(%DynamicObject).%FromJSON(record)
	If '$$$AssertStatusOK(##class(Contrast.Stage.Data).Counts(.counts), "the 17 tables are counted") Quit
	Set same = 1, shipments = ""
	Set iter = ##class(Contrast.Import.Check).Files().%GetIterator()
	While iter.%GetNext(, .file) {
		Set:counts.%Get(file.table)'=file.rows same = 0
		Set:file.table="SupplyShipment" shipments = file.rows
	}
	If same {
		Do $$$AssertEquals(facts, shipments, "with the snapshot's rows loaded, the product's cube holds one fact for each supplier shipment")
		Do $$$AssertEquals(record.checked_" "_record.facts_" "_record.shipments, "1 "_shipments_" "_shipments, "the stage checked the product's cube against the supplier shipments loaded, and found one fact for each")
	} Else {
		Do $$$LogMessage("the tables do not hold the snapshot's rows, so the product's cube's "_facts_" facts are recorded, not checked")
		Do $$$AssertEquals(+record.checked, 0, "the stage recorded the product's cube's facts without checking them ("_record.facts_")")
	}
}

/// After a start, every KPI of our files that the two route switches leave in is posted, and the product's stored
/// definition equals our file on every field the file holds; a KPI the switches leave out is not posted. While the
/// stage ran it read each KPI it posts by its name, every value KPI before the first issue KPI.
Method TestStartPostedKpis()
{
	If '..StageWindow(.from, .to) Quit
	Do ..ProductCalls(from, to, .calls)
	Set expected = ##class(Contrast.Product.Kpi).Expected(), all = ##class(Contrast.Product.Kpi).All()
	Set lastValue = 0, firstIssue = ""
	For i = 1:1:$ListLength(all) {
		Set kpi = $List(all, i)
		If '$ListFind(expected, kpi) {
			Do $$$AssertNotTrue(##class(Contrast.Product.Kpi).IsPosted(kpi), kpi_" is left out by the switches and not posted")
			Continue
		}
		If '$$$AssertStatusOK(##class(Contrast.Product.Kpi).FileDefinition(kpi, .ours), kpi_": our file is read") Continue
		Do ##class(Contrast.Product.Kpi).ReadDefinition(kpi, "", .httpStatus, .message, .stored)
		If '$$$AssertEquals(httpStatus, 200, kpi_" is posted ("_message_")") Continue
		Do $$$AssertTrue(##class(Contrast.Product.Kpi).Same(stored, ours, .field), kpi_": the stored definition equals our file"_$Select(field = "": "", 1: " (differs at "_field_")"))
		Set read = ..FirstCall(.calls, "GET", "/scbi/v1/kpi/definitions/"_kpi)
		If '$$$AssertTrue(read > 0, kpi_" was read by its name while the stage ran") Continue
		If ours.issueKpi {
			Set:(firstIssue = "")||(read < firstIssue) firstIssue = read
		} Else {
			Set:read>lastValue lastValue = read
		}
	}
	If firstIssue '= "" Do $$$AssertTrue(lastValue < firstIssue, "every value KPI was read before the first issue KPI")
}

/// While stage <code>product_loop</code> ran, it forced the product's issue check exactly once when the decision KPI
/// is posted under the switches in force, and never when the switches leave it out. A check that a hand-off made
/// during the stage's hand-off pass is that hand-off's, not the stage's, and is not counted.
Method TestStartForcedCheck()
{
	If '..StageWindow(.from, .to) Quit
	Do ..ProductCalls(from, to, .calls)
	Set want = ''$ListFind(##class(Contrast.Product.Kpi).Expected(), "ContrastDecisionRequired"), forced = 0, handoffs = 0
	For n = 1:1:$Get(calls) {
		If ($List(calls(n), 3) '= "POST") || ($Piece($List(calls(n), 4), "?") '[ "/scbi/v1/kpiissues") Continue
		If ..FromHandoff($List(calls(n), 2)) Set handoffs = handoffs + 1 Continue
		Set forced = forced + 1
		Do $$$LogMessage("the stage's forced check answered "_$List(calls(n), 5)_" at "_$List(calls(n), 1))
	}
	If handoffs Do $$$LogMessage(handoffs_" forced check(s) of hand-offs in the same time, not counted")
	Do $$$AssertEquals(forced, want, $Select(want: "the issue check was forced once", 1: "no issue check was forced: the switches leave the decision KPI out"))
}

/// A second start on an unchanged build verifies stage <code>product_loop</code> and runs nothing else of it: the
/// verify passes, sends no product call that posts, replaces or removes a KPI definition or forces an issue check,
/// and leaves every stored definition and every cube's facts as they were. It needs what a first start leaves:
/// every expected KPI posted and our five cubes built.
/// <p>It stands in for the stage's part of a second start, which for a stage already done runs its verify and
/// nothing else, by calling that verify itself; it does not start the instance again. A product call that another
/// process makes in that time, other than a hand-off's, is counted as sent while verifying.</p>
Method TestSecondStartPostsNothing()
{
	If '..StageWindow(.from, .to) Quit
	Set expected = ##class(Contrast.Product.Kpi).Expected(), ready = 1
	For i = 1:1:$ListLength(expected) {
		Set kpi = $List(expected, i)
		Do ##class(Contrast.Product.Kpi).ReadDefinition(kpi, "", .httpStatus, .message, .stored)
		If '$$$AssertEquals(httpStatus, 200, kpi_" is posted after the first start") Set ready = 0 Continue
		Set before(kpi) = stored.%ToJSON()
	}
	Set cubes = ##class(Contrast.BI.Dashboard).#CUBES
	For i = 1:1:$Length(cubes, ",") {
		Set cube = $Piece($Piece(cubes, ",", i), ":")
		If '$$$AssertTrue(##class(Contrast.BI.Dashboard).CubeBuilt(cube, $Piece($Piece(cubes, ",", i), ":", 2)), "cube "_cube_" is built after the first start") Set ready = 0 Continue
		Set facts(cube) = ##class(%DeepSee.Utils).%GetCubeFactCount(cube)
	}
	Quit:'ready
	Set mark = ..NewestLogId()
	Set sc = ##class(Contrast.Stage.ProductLoop).Verify(.detail)
	Do $$$AssertStatusOK(sc, "the stage's verify passes, so the second start stops nowhere ("_detail_")")
	Do ..ProductCalls("", "", .calls, mark)
	Set sent = 0
	For n = 1:1:$Get(calls) {
		Set method = $List(calls(n), 3), path = $Piece($List(calls(n), 4), "?")
		If ..FromHandoff($List(calls(n), 2)) Continue
		Set writes = ((method = "POST") || (method = "PUT") || (method = "DELETE")) && (path [ "/scbi/v1/kpi/definitions")
		Set writes = writes || ((method = "POST") && (path [ "/scbi/v1/kpiissues"))
		If writes Set sent = sent + 1 Do $$$LogMessage("sent while verifying: "_method_" "_path)
	}
	Do $$$AssertEquals(sent, 0, "no definition posted, replaced or removed and no issue check forced")
	Set kpi = ""
	For {
		Set kpi = $Order(before(kpi)) Quit:kpi=""
		Do ##class(Contrast.Product.Kpi).ReadDefinition(kpi, "", .httpStatus, .message, .stored)
		Do $$$AssertEquals($Select($IsObject(stored): stored.%ToJSON(), 1: httpStatus), before(kpi), kpi_"'s stored definition is unchanged")
	}
	Set cube = ""
	For {
		Set cube = $Order(facts(cube)) Quit:cube=""
		Do $$$AssertEquals(##class(%DeepSee.Utils).%GetCubeFactCount(cube), facts(cube), "cube "_cube_" holds the same facts")
	}
}

/// Task 1: both supplier KPIs, as the product holds them, are in the set form on the delivered shipments with the
/// supplier as their dimension. Their values equal the reference's suppliers: for all suppliers, and for each
/// supplier when expanded by supplier, the on-time shipments are the raw value and the delivered shipments the base.
Method TestSupplierOnTime()
{
	Set board = ..Board()
	If '$$$AssertTrue($IsObject(board), "board.json is at "_..#BOARD) Quit
	Set iter = board.suppliers.%GetIterator()
	While iter.%GetNext(, .row) { Set want(row.supplierId) = row }
	If '$$$AssertTrue($Data(want("ALL")), "the reference counts all suppliers") Quit
	Set suppliers = 0, id = ""
	For { Set id = $Order(want(id)) Quit:id=""  Set:id'="ALL" suppliers = suppliers + 1 }
	If '..ShipmentsBuilt() Quit
	For clock = "Requested", "Committed" {
		Set kpi = "ContrastSupplierOnTime"_clock, field = "onTimeVs"_clock, dimension = "[actualVs"_clock_"Delivery].[H1].[status]"
		If '..Posted(kpi) Continue
		Do ##class(Contrast.Product.Kpi).ReadDefinition(kpi, ..#CID, .httpStatus, .message, .stored)
		If '$$$AssertEquals(httpStatus, 200, kpi_" is read by its name ("_message_")") Continue
		Set spec = stored.deepseeKpiSpec
		Do $$$AssertEquals(spec.cube, ..#SHIPMENTCUBE, kpi_" counts the product's shipment cube")
		Do $$$AssertEquals(..Joined(spec.baseConditions), "[status].[H1].[status].&[Delivered]", kpi_": its population is the delivered shipments")
		Do $$$AssertEquals(..Joined(spec.kpiConditions), "[status].[H1].[status].&[Delivered]|{"_dimension_".&[Early],"_dimension_".&[OnTime]}", kpi_": delivered, and early or on time against the "_$ZConvert(clock, "L")_" date, as one set")
		Do $$$AssertEquals(..Joined(spec.kpiDimensions, "name")_" "_..Joined(spec.kpiDimensions, "cubeDimension"), "supplier [supplier].[H1].[name]", kpi_": one dimension, the supplier")

		Do $$$AssertStatusOK(##class(Contrast.Product.Kpi).Values(kpi, 0, ..#CID, .httpStatus, .message, .values), kpi_": its values are read")
		If '$$$AssertEquals(httpStatus, 200, kpi_": its values answer 200 ("_message_")") Continue
		If $$$AssertEquals($Select($IsObject(values): values.%Size(), 1: 0), 1, kpi_": one value for all suppliers") {
			Set whole = values.%Get(0)
			Do $$$AssertEquals(whole.details.rawValue_" of "_whole.details.baseValue, want("ALL").%Get(field)_" of "_want("ALL").delivered, kpi_": all suppliers, raw and base")
		}

		Do $$$AssertStatusOK(##class(Contrast.Product.Kpi).Values(kpi, 1, ..#CID, .httpStatus, .message, .rows), kpi_": its values by supplier are read")
		If '$$$AssertEquals(httpStatus, 200, kpi_": its values by supplier answer 200 ("_message_")") Continue
		If '$$$AssertTrue($IsObject(rows), kpi_": a value for each supplier") Continue
		Do $$$AssertEquals(rows.%Size(), suppliers, kpi_": one value for each supplier of the reference")
		Kill seen
		Set rowIter = rows.%GetIterator()
		While rowIter.%GetNext(, .got) {
			Set id = ##class(Contrast.Test.Kpi).SupplierId(got.label)
			If '$$$AssertTrue((id '= "") && (id '= "ALL") && $Data(want(id)), kpi_": "_got.label_" is a supplier of the reference") Continue
			Set seen(id) = ""
			Do $$$AssertEquals(got.details.rawValue_" of "_got.details.baseValue, want(id).%Get(field)_" of "_want(id).delivered, kpi_": "_id_", raw and base")
			Do:id="SUP-0003" $$$LogMessage(kpi_" for SUP-0003: "_got.details.rawValue_" of "_got.details.baseValue)
		}
		Set id = ""
		For {
			Set id = $Order(want(id)) Quit:id=""
			Do:id'="ALL" $$$AssertTrue($Data(seen(id)), kpi_": a value for "_id)
		}
	}
}

/// Task 4 on F1, and again on F2: the four figures as stored for the base workspace's current plan, each with its
/// formula id and the time it was calculated, equal the reference's strip; the dashboard and its five pivots exist,
/// and no pivot carries orders past their committed ship date; the cubes give the reference's stock by band, the
/// on-time shipments of both pivots, the parts short, and the damp spells of the weather's fixture once the weather
/// has stored them.
/// <p>On F2 the figures are those of the plan the release made, calculated after its approval. A release changes
/// none of the strip's sources: the shipments, the lots' units and expiry dates, and the orders past their committed
/// ship date, which count released ones. So the strip and the stock by band are the Friday ones on both; the parts
/// short are those of the reference's state after the release.</p>
Method TestDashboard()
{
	Set released = ..Count("SELECT COUNT(*) FROM Contrast_Data.Release WHERE workspaceId = 'base' AND generation = 1")
	If $Select(released: '..OnF2(), 1: '..OnF1()) Quit
	Set extras = ..Extras(), board = ..Board(), strip = extras.fridayStrip
	If '$$$AssertTrue($IsObject(board), "board.json is at "_..#BOARD) Quit
	Set rs = ##class(%SQL.Statement).%ExecDirect(, "SELECT currentPlanId FROM Contrast_Data.Workspace WHERE id = 'base'")
	Set plan = $Select(rs.%Next(): rs.currentPlanId, 1: "")
	Set approved = ""
	If released {
		Set rs = ##class(%SQL.Statement).%ExecDirect(, "SELECT approvedAt FROM Contrast_Data.Release WHERE workspaceId = 'base' AND generation = 1")
		Set:rs.%Next() approved = rs.approvedAt
	}

	// The four figures, as the publication stored them.
	Set rs = ##class(%SQL.Statement).%ExecDirect(, "SELECT figureId, formulaId, planId, planningDate, numerator, secondNumerator, denominator, value, lotCount, calculatedAt, source FROM Contrast_Data.BoardFigure WHERE workspaceId = 'base'")
	Set rows = 0
	While rs.%Next() {
		Set rows = rows + 1, figure(rs.figureId) = $ListBuild(rs.formulaId, rs.planId, $ZDate(rs.planningDate, 3), rs.calculatedAt, rs.numerator, rs.secondNumerator, rs.denominator, rs.value, rs.lotCount, rs.source)
	}
	Do $$$AssertEquals(rows, 4, "four figures are stored for the base workspace")
	For id = "supplier_on_time", "stock_inside_window", "orders_past_committed", "humidity" {
		If '$$$AssertTrue($Data(figure(id)), "the figure "_id_" is stored") Set figure(id) = $ListBuild("", "", "", "", "", "", "", "", "", "") Continue
		Do $$$AssertEquals($List(figure(id), 1), id_"_v1", id_": its formula id")
		Do $$$AssertEquals($List(figure(id), 2), plan, id_": the base workspace's current plan")
		Do $$$AssertEquals($List(figure(id), 3), strip.planningDate, id_": the reference's planning date")
		Do $$$AssertTrue($List(figure(id), 4) ? 4N1"-"2N1"-"2N1" "2N1":"2N1":"2N.E, id_": the time it was calculated ("_$List(figure(id), 4)_")")
		If released Do $$$AssertNotTrue(approved ] $List(figure(id), 4), id_": calculated after the release was approved ("_approved_")")
	}
	Set sot = strip.%Get("supplier_on_time"), stock = strip.%Get("stock_inside_window")
	Do $$$AssertEquals($ListToString($List(figure("supplier_on_time"), 5, 7), " ", 1), sot.numerator_" "_sot.secondNumerator_" "_sot.denominator, "suppliers on time: against the requested date, against the promised date, of the delivered")
	Do $$$AssertEquals($ListToString($List(figure("stock_inside_window"), 8, 9), " ", 1), stock.value_" "_stock.lots, "stock inside the shelf-life window: its units and lots")
	Do $$$AssertEquals($List(figure("orders_past_committed"), 8), strip.%Get("orders_past_committed").value, "orders past their committed ship date")
	Do $$$LogMessage("humidity as stored: "_$ListToString($List(figure("humidity"), 8, 10), " ", 1))

	// The dashboard, its five pivots, and nothing else in its folder.
	Do $$$AssertTrue(##class(%DeepSee.UserLibrary.Utils).%FolderItemExists(..#DASHBOARD), "the dashboard "_..#DASHBOARD_" exists")
	For i = 1:1:$Length(..#PIVOTS, ",") {
		Set pivot = $Piece(..#PIVOTS, ",", i)
		If '$$$AssertTrue(##class(%DeepSee.UserLibrary.Utils).%FolderItemExists(pivot), "the pivot "_pivot_" exists") Continue
		Set mdx(i) = ##class(%DeepSee.Utils).%GetMDXFromPivot(pivot, .sc, 0)
		Do $$$AssertNotTrue($ZConvert(mdx(i), "U") [ "COMMITTEDSHIP", pivot_" reads no committed ship date")
	}
	Set items = ""
	Set rs = ##class(%SQL.Statement).%ExecDirect(, "SELECT name FROM %DeepSee_UserLibrary.FolderItem WHERE folder->name = 'Contrast' ORDER BY name")
	While rs.%Next() { Set items = items_$ListBuild(rs.name) }
	Do $$$AssertEquals($ListToString(items), "DampSpells,PartsShort,StockByBand,SupplierOnTimeCommitted,SupplierOnTimeRequested,Warehouse", "the folder holds the five pivots and the dashboard only, so no pivot of orders past their committed ship date")

	// What the cubes give.
	For pair = "ContrastLotEligibility:Contrast_Data.LotEligibility", "ContrastShortage:Contrast_Data.ShortageState", "ContrastExposure:Contrast_Data.ExposureEpisode" {
		Do ..Built($Piece(pair, ":"), $Piece(pair, ":", 2))
	}
	Set units = board.summary.stock
	For band = "inside_window:insideWindow", "expired:expired", "eligible:eligible" {
		Do $$$AssertEquals(..Mdx("SELECT [Measures].[units] ON 0 FROM [ContrastLotEligibility] WHERE [band].[H1].[band].&["_$Piece(band, ":")_"]"), units.%Get($Piece(band, ":", 2)), "units "_$Piece(band, ":")_", by the stock cube")
	}
	Do $$$AssertEquals(..Mdx("SELECT [Measures].[lots] ON 0 FROM [ContrastLotEligibility] WHERE [band].[H1].[band].&[inside_window]"), stock.lots, "lots inside the window, by the stock cube")
	If ..ShipmentsBuilt() {
		Set iter = board.suppliers.%GetIterator()
		While iter.%GetNext(, .one) { Set:one.supplierId="ALL" all = one }
		For i = 1, 2 {
			Continue:'$Data(mdx(i))
			Set field = $Piece("onTimeVsRequested,onTimeVsCommitted", ",", i)
			If '$$$AssertTrue(##class(Contrast.Test.Dashboard).Totals(mdx(i), .totals), $Piece(..#PIVOTS, ",", i)_"'s query answers") Continue
			Do $$$AssertEquals(($Get(totals("Early")) + $Get(totals("OnTime")))_" of "_($Get(totals("Early")) + $Get(totals("OnTime")) + $Get(totals("Late"))), all.%Get(field)_" of "_all.delivered, $Piece(..#PIVOTS, ",", i)_": early and on time, of the delivered")
			Kill totals
		}
	}
	Do $$$AssertEquals(..Mdx("SELECT [Measures].[%COUNT] ON 0 FROM [ContrastShortage] WHERE ([workspace].[H1].[id].&[base],[current].[H1].[value].&[1],[isOpen].[H1].[value].&[1])"), $Select(released: extras.afterReleaseOfDueNow.shortParts, 1: extras.shortageFriday).%Size(), "parts short, by the shortage cube")

	// The damp spells of the weather's fixture, once the weather has stored them.
	If '$$$AssertStatusOK(##class(Contrast.Weather.Fixture).Read(.file), "the weather's fixture is read") Quit
	Set spells = file.expected.exposureEpisodes, hours = 0
	For i = 0:1:spells.%Size() - 1 { Set hours = hours + spells.%Get(i).hours }
	If ..Count("SELECT COUNT(*) FROM Contrast_Data.ExposureEpisode WHERE source = 'fixture'") = 0 {
		Do $$$AssertFailure("the damp spells part waits until the weather has stored the fixture's damp spells: none is stored on this instance yet")
		Quit
	}
	Do $$$AssertEquals(..Mdx("SELECT [Measures].[%COUNT] ON 0 FROM [ContrastExposure] WHERE [source].[H1].[source].&[fixture]"), spells.%Size(), "damp spells, by the exposure cube")
	Do $$$AssertEquals(..Mdx("SELECT [Measures].[hours] ON 0 FROM [ContrastExposure] WHERE [source].[H1].[source].&[fixture]"), hours, "of "_hours_" hours")
}

/// Task 1 on F1: the late deliveries by supplier, as the board sends them and as stored, rank the reference's
/// suppliers by the share delivered after the date the supplier promised, most often late first and ties by
/// supplier id, each with its delivered shipments and both late counts and shares, then all suppliers with how many
/// in ten were late. Each supplier's delivered shipments are the base value of both supplier KPIs expanded by
/// supplier, and each late count is the delivered minus that KPI's raw value; the same holds for all suppliers.
Method TestSuppliersLate()
{
	If '..OnF1() Quit
	Set board = ..Board()
	If '$$$AssertTrue($IsObject(board), "board.json is at "_..#BOARD) Quit
	Set sc = ##class(Contrast.Test.API).Http("GET", "/board?limit=1", ..#CID, .status, .headers, .text)
	If '$$$AssertStatusOK(sc, "GET /board") Quit
	If '$$$AssertEquals(status, 200, "GET /board answers 200") Quit
	Set answer = ##class(%DynamicObject).%FromJSON(text), list = ""
	Set iter = answer.figures.%GetIterator()
	While iter.%GetNext(, .figure) { Set:figure.id="supplier_on_time" list = figure.bySupplier }
	If '$$$AssertTrue($IsObject(list), "the board's supplier figure carries its late deliveries by supplier") Quit
	Set rs = ##class(%SQL.Statement).%ExecDirect(, "SELECT bySupplier FROM Contrast_Data.BoardFigure WHERE workspaceId = 'base' AND figureId = 'supplier_on_time'")
	If $$$AssertTrue(rs.%Next(), "the supplier figure is stored") {
		Do $$$AssertEquals(..Canonical({"v": (list)}, "v"), ..Canonical({"v": (##class(%DynamicObject).%FromJSON(rs.bySupplier))}, "v"), "the board sends the stored list unchanged")
	}

	// The reference's rows, ranked by the exact share late against the promised date, ties by supplier id.
	Set n = 0, iter = board.suppliers.%GetIterator()
	While iter.%GetNext(, .one) {
		If one.supplierId = "ALL" Set all = one Continue
		Set n = n + 1, ref(n) = one
		For k = n:-1:2 {
			Set a = ref(k), b = ref(k - 1)
			Set ahead = ((a.delivered - a.onTimeVsCommitted) * b.delivered) - ((b.delivered - b.onTimeVsCommitted) * a.delivered)
			Quit:(ahead < 0)||((ahead = 0) && (a.supplierId ] b.supplierId))
			Set ref(k) = b, ref(k - 1) = a
		}
	}
	Do $$$AssertEquals(list.rows.%Size(), n, "one row for each supplier of the reference")
	For k = 1:1:n {
		Set one = ref(k), got = list.rows.%Get(k - 1)
		Set wanted = k_"|"_one.supplierId_"|"_one.supplier_"|"_one.delivered_"|"_..Share(one.delivered - one.onTimeVsCommitted, one.delivered)_"|"_..Share(one.delivered - one.onTimeVsRequested, one.delivered)
		Do $$$AssertEquals(..RowText(got), wanted, "row "_k_" is "_one.supplierId)
	}
	Set late = all.delivered - all.onTimeVsCommitted
	Do $$$AssertEquals(..RowText(list.all), "||"_all.supplier_"|"_all.delivered_"|"_..Share(late, all.delivered)_"|"_..Share(all.delivered - all.onTimeVsRequested, all.delivered), "all suppliers")
	Do $$$AssertEquals(list.all.%GetTypeOf("rank")_" "_list.all.%GetTypeOf("supplierId"), "null null", "all suppliers have no rank and no supplier id")
	Do $$$AssertEquals(list.allLateInTen, (20 * late + all.delivered) \ (2 * all.delivered), "how many in ten were late against the promised date")
	Do $$$AssertEquals(list.dateRange.%ToJSON(), board.suppliersDateRange.%ToJSON(), "the period of the deliveries")
	Do $$$AssertEquals(list.ranking_" "_list.rule, "late_committed_share same_day_on_time", "ranked by the share late against the promised date; a delivery on the day is on time")

	// Each row against both KPIs, expanded by supplier.
	If '..ShipmentsBuilt() Quit
	For clock = "Requested", "Committed" {
		Set kpi = "ContrastSupplierOnTime"_clock
		If '..Posted(kpi) Continue
		Do ##class(Contrast.Product.Kpi).Values(kpi, 1, ..#CID, .httpStatus, .message, .rows)
		If '$$$AssertEquals(httpStatus, 200, kpi_": its values by supplier answer 200 ("_message_")") Continue
		Kill value
		Set iter = rows.%GetIterator()
		While iter.%GetNext(, .got) { Set value(##class(Contrast.Test.Kpi).SupplierId(got.label)) = got.details }
		Do ##class(Contrast.Product.Kpi).Values(kpi, 0, ..#CID, .httpStatus, .message, .whole)
		If $$$AssertEquals(httpStatus, 200, kpi_": its value for all suppliers answers 200 ("_message_")") && $IsObject(whole) && whole.%Size() Set value("ALL") = whole.%Get(0).details
		Set key = "late"_clock
		For k = -1:1:list.rows.%Size() - 1 {
			Set row = $Select(k < 0: list.all, 1: list.rows.%Get(k)), id = $Select(k < 0: "ALL", 1: row.supplierId)
			If '$$$AssertTrue($Data(value(id)), kpi_" has a value for "_id) Continue
			Do $$$AssertEquals(row.delivered, value(id).baseValue, id_"'s delivered shipments are "_kpi_"'s base value")
			Do $$$AssertEquals(row.%Get(key).numerator, value(id).baseValue - value(id).rawValue, id_"'s "_key_" count is the base value minus "_kpi_"'s raw value")
		}
	}
}

/// Task 3, the humidity alert, on F1 with test mode on. What the start's weather pass left is the replay's first pass:
/// the file's 48 readings stored by one replay, exactly the episode its <code>expected</code> block gives, active, with
/// one <code>exposure_opened</code>, and exactly one humidity decision, in the base workspace, raised for it. That
/// decision reaches the product: on the KPI route by the damp-spell KPI on the warehouse location, with the location's
/// flag set; on the issue API's route by our own issue, with no flag. Its decision task is in the worklist of
/// <code>ContrastInspection</code> with no actions of its own (the choice A or B is made on our page), and its text ends
/// with the correlation id. A second pass adds no reading, episode, decision or product issue. The weather status
/// (<code>GET /weather/status</code>) answers what the read model gives, the file's <code>expected</code> block, and the
/// decision with its task's number, the open decision task's in the worklist; the workspace's <code>humidity</code>
/// (<code>GET /workspace</code>) is a whole weather status, the same. Then the source is switched, never by the start's
/// reset: a live feed whose newest reading is four hours old shows <code>stale</code> with that reading's time, and a
/// live feed whose every fetch fails shows no readings (<code>none</code>) and nothing of the replay. The settings and
/// the replay are put back, the plan's digest is the same as before, and no workspace but base holds a humidity
/// decision; a visitor's workspace shows the decision read only. That a visitor's page cannot answer it is a route test
/// on the demo.
Method TestHumidity()
{
	If '$$$AssertEquals(##class(Contrast.Setup).Setting("CONTRAST_TEST_MODE"), "1", "this test runs with CONTRAST_TEST_MODE 1") Quit
	If '..HumidityFresh(.file, .row) Quit
	Set want = file.expected.exposureEpisodes.%Get(0), id = row.id, plan = ..PlanDigest(), kpi = ##class(Contrast.Test.HumidityLoop).KpiInForce()
	Set saved = ##class(Contrast.Test.API).SaveSettings("CONTRAST_WEATHER_SOURCE")
	Try {
		// What the start's pass left.
		Do $$$AssertEquals(##class(Contrast.Weather.Status).SourceInUse(), "fixture", "the source in use is the replay, the default")
		Do $$$AssertEquals(..Count("SELECT COUNT(*) FROM Contrast_Data.WeatherObservation WHERE source = 'fixture'"), file.readings.%Size(), "the start's pass stored one row per reading of the file ("_file.readings.%Size()_")")
		Do $$$AssertEquals(..Count("SELECT COUNT(DISTINCT fetchedAt) FROM Contrast_Data.WeatherObservation WHERE source = 'fixture'"), 1, "written by one replay")
		Do $$$AssertEquals(..Count("SELECT COUNT(*) FROM Contrast_Data.ExposureEpisode WHERE source = 'fixture'"), file.expected.exposureEpisodes.%Size(), "exactly the episodes the file expects")
		Set episode = ##class(Contrast.Data.ExposureEpisode).KeyIdxOpen(want.id)
		If $$$AssertTrue($IsObject(episode), "the episode "_want.id_" exists") {
			Set got = ##class(Contrast.Weather.Readings).Instant(episode.firstHourAt)_" "_episode.hours_" "_episode.peakPct_" "_episode.state
			Do $$$AssertEquals(got, want.firstHourAt_" "_want.hours_" "_want.peakPct_" "_want.state, "with the file's first hour, hours, peak and state")
		}
		Do $$$AssertEquals(..Count("SELECT COUNT(*) FROM Contrast_Data.AuditEvent WHERE workspaceId = 'base' AND type = 'exposure_opened' AND objectId = ?", want.id), 1, "one exposure_opened for it")
		Do $$$AssertEquals(..Count("SELECT COUNT(*) FROM Contrast_Data.DecisionIssue WHERE subjectKind = 'humidity'"), 1, "one humidity decision in all, the base workspace's")
		Do $$$AssertEquals(id_" "_row.episodeId_" "_row.legalOptions, "dh-1-"_want.id_" "_want.id_" A,B", "raised for the episode, with the two options")

		// The product's issue and the decision task.
		Do $$$AssertEquals(##class(Contrast.Setup).Setting("CONTRAST_LOCATION_ID"), "LOC-WARE-001", "the warehouse location")
		Set issue = ..Count("SELECT COUNT(*) FROM SC_Data.Issue WHERE uid = ?", row.productIssueUid)
		Set trigger = ##class(Contrast.Test.Release).Value("SELECT triggerType||' '||LOWER(triggerObjectId)||' '||impactedObjectType||' '||impactedObjectId FROM SC_Data.Issue WHERE uid = ?", row.productIssueUid)
		Set syncs = ..Count("SELECT COUNT(*) FROM Contrast_Data.Handoff WHERE workspaceId = 'base' AND kind = 'humidity_flag_sync'")
		If kpi {
			Do $$$AssertEquals(row.route_" "_issue, "kpi 1", "on the KPI route the product holds the issue")
			Do $$$AssertEquals(trigger, "KPI contrastdampspell Location LOC-WARE-001", "raised by the damp-spell KPI on the warehouse location")
			Do $$$AssertTrue(syncs > 0, "after the location's flag was set ("_syncs_" flag syncs)")
		} Else {
			Set uid = "CONTRAST-H-"_$Get(^Contrast.Config("installationId"))_"-1-"_want.id
			Do $$$AssertEquals(row.route_" "_row.productIssueUid_" "_issue, "api "_uid_" 1", "on the issue API's route the product holds our own issue")
			Do $$$AssertEquals($Piece(trigger, " ", 1)_" "_$Piece(trigger, " ", 3, 4), "externalEvent Location LOC-WARE-001", "raised by our code on the warehouse location")
			Do $$$AssertEquals(syncs, 0, "with no flag sync")
		}
		Set subject = "base/"_id, taskId = ##class(Contrast.Product.Workflow).FindOpenTask(subject, "decision")
		Set task = ##class(EnsLib.Workflow.TaskResponse).%OpenId(taskId)
		If $$$AssertTrue($IsObject(task), "the decision task on "_subject_" is open in the worklist") {
			Do $$$AssertEquals(task.%RoleName_" ["_task.%Actions_"]", "ContrastInspection []", "for role ContrastInspection, with no actions of its own")
			Do $$$AssertTrue(task.%Message [ "Decide on Contrast's page", "its text says the decision is made on Contrast's page")
			Do $$$AssertEquals($Piece(task.%Message, $Char(10), *), "cid "_row.correlationId, "and ends with the correlation id")
		}
		Do $$$AssertEquals(row.workflowTaskId, taskId, "the decision records its task's number")

		// A second pass adds nothing.
		Set digest = ##class(Contrast.Test.Weather).Digest(), counts = ..HumidityCounts()
		Do $$$AssertStatusOK(##class(Contrast.BS.WeatherService).TestRun(), "a second pass runs")
		Do $$$AssertEquals(##class(Contrast.Test.Weather).Digest(), digest, "the second pass wrote no reading, episode or exposure audit")
		Do $$$AssertEquals(..HumidityCounts(), counts, "and raised no decision and no product issue")

		// The routes.
		Set status = ..Http("GET", "/weather/status", , , , .answer)
		If $$$AssertEquals(status, 200, "the weather status answers") {
			$$$ThrowOnError(##class(Contrast.Weather.Status).Read("base", .read))
			Do $$$AssertEquals(..Unlike(answer, read), "", "with what the read model gives")
			Do $$$AssertEquals(answer.source_" "_answer.freshness, "fixture replay", "the replay")
			Do $$$AssertEquals(answer.expected.%ToJSON(), file.expected.%ToJSON(), "and the file's expected block")
			Do ..AssertHumidityDecision(answer, id, "awaiting_decision", taskId, "the weather status")
		}
		Set status = ..Http("GET", "/workspace", , , , .workspace)
		If $$$AssertEquals(status, 200, "the workspace answers") && $$$AssertEquals(workspace.%GetTypeOf("humidity"), "object", "with its humidity") {
			Set missing = ""
			For i = 1:1:$Length(..#WEATHERSTATUS, ",") {
				Set key = $Piece(..#WEATHERSTATUS, ",", i)
				If 'workspace.humidity.%IsDefined(key) Set missing = missing_" "_key
			}
			Do $$$AssertEquals(missing, "", "a whole weather status")
			$$$ThrowOnError(##class(Contrast.Weather.Status).Read("base", .read))
			Do $$$AssertEquals(..Unlike(workspace.humidity, read), "", "the same as the read model's")
			Do ..AssertHumidityDecision(workspace.humidity, id, "awaiting_decision", taskId, "the workspace's humidity")
		}

		// Visitors.
		Do $$$AssertEquals(..Count("SELECT COUNT(*) FROM Contrast_Data.DecisionIssue WHERE subjectKind = 'humidity' AND workspaceId <> 'base'"), 0, "no workspace but base holds a humidity decision")
		$$$ThrowOnError(##class(Contrast.Weather.Status).Read("v-0000000000000000-friday", .visitor))
		Do $$$AssertEquals(visitor.humidityDecision.decisionIssueId_" "_visitor.humidityDecision.readOnly, id_" 1", "a visitor's workspace shows the decision read only")

		// The source switched: a stale live feed, then a failing one.
		Set fixture = ##class(Contrast.Test.Weather).Digest("fixture")
		Set limit = +##class(Contrast.Setup).Setting("CONTRAST_WEATHER_STALE_MINUTES")
		Do $$$AssertTrue(limit < 240, "four hours is past the stale limit of "_limit_" minutes")
		Do ##class(Contrast.Test.API).PutSetting("CONTRAST_WEATHER_SOURCE", "live")
		Do $$$AssertStatusOK(##class(Contrast.Weather.Stub).Set("dry", 240), "the live feed's newest reading is four hours old")
		Set newest = ##class(Contrast.Weather.Stub).NewestHour()
		Do $$$AssertStatusOK(##class(Contrast.BS.WeatherService).TestRun(), "a pass of the live feed runs")
		Set status = ..Http("GET", "/weather/status", , , , .answer)
		If $$$AssertEquals(status, 200, "the weather status answers on the stale feed") {
			Do $$$AssertEquals(answer.source_" "_answer.freshness, "live stale", "stale")
			Do $$$AssertEquals(answer.latestReading.observedAt, ##class(Contrast.Weather.Readings).Instant(##class(Contrast.Weather.Readings).Stamp(newest)), "with the time of its newest reading")
		}
		Do $$$AssertStatusOK(##class(Contrast.Weather.Stub).Clear(), "the stale feed's rows are cleared")
		Do $$$AssertStatusOK(##class(Contrast.Weather.Stub).Set("fail", 0), "every fetch of the live feed fails")
		Set sc = ##class(Contrast.BS.WeatherService).TestRun()
		Do $$$LogMessage("the pass of the failing feed: "_$Select($$$ISOK(sc): "ok", 1: $System.Status.GetErrorText(sc)))
		Set status = ..Http("GET", "/weather/status", , , , .answer)
		If $$$AssertEquals(status, 200, "the weather status answers on the failing feed") {
			Do $$$AssertEquals(answer.source_" "_answer.freshness, "live none", "no readings")
			Do $$$AssertEquals(answer.readings.%Size()_" "_answer.%GetTypeOf("latestReading")_" "_answer.%GetTypeOf("episode"), "0 null null", "no reading and no episode is shown")
			Do $$$AssertEquals(answer.%GetTypeOf("expected")_" "_answer.%GetTypeOf("fixtureWindow")_" "_answer.%GetTypeOf("label")_" "_answer.%GetTypeOf("humidityDecision"), "null null null null", "and nothing of the replay")
		}
	} Catch ex {
		Do $$$AssertFailure("the test threw: "_ex.DisplayString())
	}
	Do ##class(Contrast.Test.API).RestoreSettings(saved)
	Do $$$AssertStatusOK(##class(Contrast.Weather.Stub).Clear(), "the live feed's rows and its control are cleared, after the source is put back")
	Do $$$AssertEquals(##class(Contrast.Weather.Status).SourceInUse(), "fixture", "the replay is the source in use again")
	Do $$$AssertEquals(..Count("SELECT isNewest FROM Contrast_Data.ExposureEpisode WHERE id = ?", want.id)_" "_..Count("SELECT COUNT(*) FROM Contrast_Data.ExposureEpisode WHERE isNewest = 1"), "1 1", "its episode is the newest again, and the only one")
	If $Data(fixture) Do $$$AssertEquals(##class(Contrast.Test.Weather).Digest("fixture"), fixture, "the replay's readings and episode are as they were")
	Do $$$AssertStatusOK(##class(Contrast.Test.Weather).BaseFigure(), "the board's humidity figure is written again from the replay")
	Do $$$AssertEquals(..PlanDigest(), plan, "the plan's digest is the same as before")
}

/// Task 3, the decision on our page, on F1. The choice <code>inspect</code> with a comment and a new key is accepted
/// (202, an operation of kind <code>decision</code>) and recorded as made on the panel; the same request again is
/// replayed with the first answer, and another key answers 409 <code>already_decided</code>. Each decide route refuses
/// an id of the other kind (400 <code>bad_request</code>) and the humidity route a <code>dh-</code> id no decision has
/// (404 <code>not_found</code>). A callback of the analysis that comes once the choice is made is refused and audited
/// as late work, naming the decision's task. The hand-off worker is held until then, so the decision is seen
/// <code>deciding</code>; let go, the hand-off that completes the decision is delivered and the decision is
/// <code>decided</code>. The worklist then holds one open inspection task on the decision's subject with the actions
/// <code>Done,Withdrawn</code>, its text ending with the correlation id, which nothing of ours completes; on the KPI
/// route the location's flag is cleared. The weather status shows the decision decided with the choice and its task's
/// number. It needs the base workspace's humidity decision not yet chosen: an F1 of its own.
Method TestHumidityDecide()
{
	If '..HumidityFresh(.file, .row) Quit
	Set id = row.id, subject = "base/"_id, taskId = ##class(Contrast.Product.Workflow).FindOpenTask(subject, "decision")
	Set kpi = ##class(Contrast.Test.HumidityLoop).KpiInForce(), path = "/weather/decisions/"_id_"/decide"
	Set comment = "Dock team checks the damp pallets first.", held = ##class(Contrast.Test.Release).HoldWorker(), chosen = 0
	Try {
		Set key = ..NewKey()
		Set status = ..Http("POST", path, {"optionId": "inspect", "comment": (comment)}, key, , .answer, .headers, .text)
		If '$$$AssertEquals(status, 202, "the choice inspect is accepted: "_text) Quit
		Set chosen = 1
		Set operation = answer.operation
		Do $$$AssertEquals(operation.kind_" "_operation.subject.id, "decision "_id, "with an operation of kind decision on the decision")
		Do $$$AssertEquals(..HumidityField(id, "state")_" "_..HumidityField(id, "selectedOption")_" "_..HumidityField(id, "choiceSource")_" "_..HumidityField(id, "comment"), "deciding inspect panel "_comment, "the decision is deciding, inspect chosen on the panel, with its comment")
		Set status = ..Http("POST", path, {"optionId": "inspect", "comment": (comment)}, key, , .again, .headers, .replayed)
		Do $$$AssertEquals(status_" "_$Get(headers("IDEMPOTENCY-REPLAYED")), "202 true", "the same request again is replayed")
		Do $$$AssertEquals(replayed, text, "with the first answer")
		Set status = ..Http("POST", path, {"optionId": "dismiss"}, ..NewKey(), , .answer)
		Do $$$AssertEquals(status_" "_..Code(answer), "409 already_decided", "another key: already decided")
		Set shortage = ##class(Contrast.Test.Release).Value("SELECT TOP 1 id FROM Contrast_Data.DecisionIssue WHERE workspaceId = 'base' AND subjectKind = 'shortage'")
		If shortage = "" Set shortage = "di-1-PART001-1-r1"
		Set status = ..Http("POST", "/weather/decisions/"_shortage_"/decide", {"optionId": "inspect"}, ..NewKey(), , .answer)
		Do $$$AssertEquals(status_" "_..Code(answer), "400 bad_request", "the humidity route refuses a shortage decision's id")
		Do $$$AssertTrue(..NamesIssue(answer), "and names decisionIssueId ("_..Said(answer)_")")
		Set status = ..Http("POST", "/shortages/se-1-PART001-1/decide", {"decisionIssueId": (id), "evidenceRevision": 1, "optionId": "ask_dock"}, ..NewKey(), , .answer)
		Do $$$AssertEquals(status_" "_..Code(answer), "400 bad_request", "the shortage route refuses a humidity decision's id")
		Do $$$AssertTrue(..NamesIssue(answer), "and names decisionIssueId ("_..Said(answer)_")")
		Set status = ..Http("POST", "/weather/decisions/"_..#NOHUMIDITY_"/decide", {"optionId": "inspect"}, ..NewKey(), , .answer)
		Do $$$AssertEquals(status_" "_..Code(answer), "404 not_found", "a dh- id no decision has: not found")
		Do $$$AssertEquals(..Count("SELECT COUNT(*) FROM Contrast_Data.AuditEvent WHERE workspaceId = 'base' AND type = 'decision_recorded' AND objectId = ?", id), 1, "one decision recorded")

		Set mark = ..Count("SELECT COUNT(*) FROM Contrast_Data.AuditEvent WHERE workspaceId = 'base' AND type = 'late_work_refused' AND objectId = ?", id)
		Set late = ##class(Contrast.Weather.Callbacks).TaskCreated(row.productIssueUid)
		Do $$$AssertEquals(..Count("SELECT COUNT(*) FROM Contrast_Data.AuditEvent WHERE workspaceId = 'base' AND type = 'late_work_refused' AND objectId = ?", id), mark + 1, "a callback that comes once the choice is made is audited as late work ("_late_")")
		Set detail = ##class(%DynamicObject).%FromJSON(##class(Contrast.Test.Release).Value("SELECT TOP 1 detail FROM Contrast_Data.AuditEvent WHERE workspaceId = 'base' AND type = 'late_work_refused' AND objectId = ? ORDER BY seq DESC", id))
		Do $$$AssertEquals(detail.kind_" "_detail.state_" "_detail.workflowTaskId, "task_created deciding "_taskId, "naming the callback, the decision's state and its task")
	} Catch ex {
		Do $$$AssertFailure("the test threw: "_ex.DisplayString())
	}
	Do ##class(Contrast.Test.Release).ReleaseWorker(held)
	If 'chosen Quit
	If '..HumidityAwait(id, "decided", ..#DECISIONWAIT, "failed,cancelled,superseded") Quit
	Do $$$AssertEquals(..HumidityField(id, "selectedOption")_" "_..HumidityField(id, "choiceSource"), "inspect panel", "decided inspect, from the panel")
	// The product's process confirms the decision while the worker is still in the hand-off's call, so the hand-off
	// reads delivered a moment after the decision reads decided.
	Do $$$AssertEquals(..HandoffState(id, "decision_complete", "delivered", ..#DECISIONWAIT), "delivered", "the hand-off that completes the decision is delivered")
	Set inspection = ##class(Contrast.Product.Workflow).FindOpenTask(subject, "inspection")
	Set task = ##class(EnsLib.Workflow.TaskResponse).%OpenId(inspection)
	If $$$AssertTrue($IsObject(task), "one inspection task is open on "_subject) {
		Do $$$AssertEquals(task.%RoleName_" "_task.%Actions, "ContrastInspectors Done,Withdrawn", "for its own role, ContrastInspectors, with the actions Done,Withdrawn")
		Do $$$AssertEquals($Piece(task.%Message, $Char(10), *), "cid "_row.correlationId, "its text ends with the correlation id")
		Do $$$AssertEquals(..Count("SELECT COUNT(*) FROM EnsLib_Workflow.TaskResponse WHERE %Subject [ ? AND TaskStatus_IsComplete = 0 AND %Actions = 'Done,Withdrawn'", " ["_subject_"]"), 1, "and it is the one open inspection task, never completed by us")
	}
	Do $$$AssertEquals(##class(Contrast.Product.Workflow).FindOpenTask(subject, "decision"), "", "the decision task is no longer open")
	If kpi {
		Do $$$AssertEquals(..HumidityFlag(..#DECISIONWAIT), "false", "on the KPI route the location's flag is cleared")
	} Else {
		Do $$$AssertEquals(..Count("SELECT COUNT(*) FROM Contrast_Data.Handoff WHERE workspaceId = 'base' AND kind = 'humidity_flag_sync'"), 0, "on the issue API's route no flag is set or cleared")
	}
	Set status = ..Http("GET", "/weather/status", , , , .answer)
	If $$$AssertEquals(status, 200, "the weather status answers") {
		Do ..AssertHumidityDecision(answer, id, "decided", taskId, "the weather status")
		Do $$$AssertEquals(answer.humidityDecision.chosen.optionId_" "_answer.humidityDecision.chosen.choiceSource_" "_answer.humidityDecision.chosen.comment, "inspect panel "_comment, "with the choice made on the panel")
	}
}

/// Task 3, the decision task answered in the product's worklist instead, on an F1 of its own. The task has no actions
/// of its own, so the worklist answer is not a choice: answered B (dismiss) through the workflow engine, as a person
/// answers it in the worklist, the decision fails with the worklist named as its cause, no choice stored, no hand-off
/// and no inspection task; the weather status shows it failed with that cause and the task's number. "Try again" on
/// the page (<code>POST /weather/decisions/{id}/retry</code>) recovers it: within the analysis's wait the decision
/// awaits a choice again, with a new decision task in the worklist, whose number the weather status shows.
Method TestHumidityWorklist()
{
	If '..HumidityFresh(.file, .row) Quit
	Set id = row.id, subject = "base/"_id, taskId = ##class(Contrast.Product.Workflow).FindOpenTask(subject, "decision")
	Set task = ##class(EnsLib.Workflow.TaskResponse).%OpenId(taskId)
	If '$$$AssertTrue($IsObject(task), "the decision task on "_subject_" is open in the worklist") Quit
	If '$$$AssertStatusOK(##class(EnsLib.Workflow.Engine).CompleteTask(task, "B"), "the task is answered B in the worklist") Quit
	If '..HumidityAwait(id, "failed", ..#DECISIONWAIT, "deciding,decided,cancelled,superseded") Quit
	Do $$$AssertEquals(..HumidityField(id, "selectedOption")_"|"_..HumidityField(id, "choiceSource"), "|", "no choice is stored")
	Do $$$AssertEquals(..Count("SELECT COUNT(*) FROM Contrast_Data.Handoff WHERE workspaceId = 'base' AND kind = 'decision_complete' AND objectId = ?", id), 0, "no hand-off follows")
	Do $$$AssertEquals(##class(Contrast.Product.Workflow).FindOpenTask(subject, "inspection"), "", "and no inspection task is sent")
	Set status = ..Http("GET", "/weather/status", , , , .answer)
	If $$$AssertEquals(status, 200, "the weather status answers") {
		Do ..AssertHumidityDecision(answer, id, "failed", taskId, "the weather status")
		Do $$$AssertEquals(answer.humidityDecision.failureCause_" "_answer.humidityDecision.%GetTypeOf("chosen"), "worklist null", "failed by the worklist's answer, with no choice")
	}
	Set status = ..Http("POST", "/weather/decisions/"_id_"/retry", {"decisionIssueId": (id), "evidenceRevision": 1}, ..NewKey(), , .answer, , .text)
	If '$$$AssertEquals(status, 202, "Try again is accepted: "_text) Quit
	If '..HumidityAwait(id, "awaiting_decision", ..#ANALYSISWAIT) Quit
	Set again = ##class(Contrast.Product.Workflow).FindOpenTask(subject, "decision")
	Do $$$AssertTrue((again '= "") && (again '= taskId), "a new decision task is open in the worklist ("_taskId_" then "_again_")")
	Set status = ..Http("GET", "/weather/status", , , , .answer)
	If $$$AssertEquals(status, 200, "the weather status answers") {
		Do ..AssertHumidityDecision(answer, id, "awaiting_decision", again, "the weather status")
		Do $$$AssertEquals(answer.humidityDecision.%GetTypeOf("failureCause"), "null", "with no failure")
	}
}

/// Whether the instance is in the state these tests read: the base workspace on the Friday scenario, in generation 1
/// with a current plan, planning on <parameter>PLANNINGDATE</parameter>, with no release and no active reservation,
/// and the reference copied in. Fails the test, and returns 0, where it is not.
Method OnF1() As %Boolean
{
	Set rs = ##class(%SQL.Statement).%ExecDirect(, "SELECT generation, currentPlanId, scenario, planningDate FROM Contrast_Data.Workspace WHERE id = 'base'")
	If 'rs.%Next() {
		Do $$$AssertFailure("no base workspace on this instance; these tests run on an instance after its first start")
		Quit 0
	}
	If (rs.generation '= 1) || (rs.currentPlanId = "") || (rs.scenario '= "friday") {
		Do $$$AssertFailure("base is not the Friday scenario in generation 1 with a current plan")
		Quit 0
	}
	If '$$$AssertEquals($ZDate(rs.planningDate, 3), ..#PLANNINGDATE, "base plans on "_..#PLANNINGDATE) Quit 0
	If '$$$AssertEquals(..Count("SELECT COUNT(*) FROM Contrast_Data.Release WHERE workspaceId = 'base' AND generation = 1"), 0, "base holds no release") Quit 0
	If '$$$AssertEquals(..Count("SELECT COUNT(*) FROM Contrast_Data.Reservation WHERE workspaceId = 'base' AND generation = 1 AND state = 'active'"), 0, "base holds no active reservation") Quit 0
	If '$$$AssertTrue($IsObject(..Extras()), "extras.json is at "_..#REFERENCE) Quit 0
	Quit 1
}

/// Whether the instance is in the state F2 leaves: the base workspace on the Friday scenario, in generation 1 with a
/// current plan, planning on <parameter>PLANNINGDATE</parameter>, holding the one release of the orders due now with
/// the reference's count of orders, and the reference copied in. Fails the test, and returns 0, where it is not.
Method OnF2() As %Boolean
{
	Set extras = ..Extras()
	If '$$$AssertTrue($IsObject(extras), "extras.json is at "_..#REFERENCE) Quit 0
	Set rs = ##class(%SQL.Statement).%ExecDirect(, "SELECT generation, currentPlanId, scenario, planningDate FROM Contrast_Data.Workspace WHERE id = 'base'")
	If 'rs.%Next() {
		Do $$$AssertFailure("no base workspace on this instance; this test runs on F2, after the release of the orders due now")
		Quit 0
	}
	If (rs.generation '= 1) || (rs.currentPlanId = "") || (rs.scenario '= "friday") || ($ZDate(rs.planningDate, 3) '= ..#PLANNINGDATE) {
		Do $$$AssertFailure("base is not the Friday scenario in generation 1 with a current plan, planning on "_..#PLANNINGDATE)
		Quit 0
	}
	Set orders = extras.afterReleaseOfDueNow.releasedOrders
	Set released = ..Count("SELECT COUNT(*) FROM Contrast_Data.Release WHERE workspaceId = 'base' AND generation = 1 AND state = 'released'")
	Set due = ..Count("SELECT COUNT(*) FROM Contrast_Data.Release WHERE workspaceId = 'base' AND generation = 1 AND state = 'released' AND orderCount = ?", orders)
	If (released '= 1) || (due '= 1) {
		Do $$$AssertFailure("this test runs on F2: base holds "_released_" release(s), and it must hold one, of the "_orders_" orders due now")
		Quit 0
	}
	Quit 1
}

/// Asserts call <var>n</var> of task 2 through the gateway against its lot example of <var>label</var>, as
/// <method>TestNextLot</method> describes, and returns the id of the lot it answers ("" for none). An empty
/// <var>quantity</var> or <var>shipDate</var> is left out of the request; the example is then the one for one unit,
/// and the ship date the planning date.
Method AssertRouteLot(extras As %DynamicObject, label As %String, n As %Integer, part As %String, quantity As %String, shipDate As %String, exampleDate As %String, about As %String) As %String
{
	Set path = "/lots/next?part="_part_$Select(quantity '= "": "&quantity="_quantity, 1: "")_$Select(shipDate '= "": "&shipDate="_shipDate, 1: "")
	Set name = "call "_n_" ("_path_")"
	Set example = ..LotExample(extras, label, part, $Select(quantity = "": 1, 1: quantity), exampleDate, .found)
	If '$$$AssertEquals(found, 1, name_": the reference has one lot example of "_label_" for it") Quit ""
	If '$$$AssertEquals(example.result, about, name_": the lot example's result is "_about) Quit ""
	Set sc = ##class(Contrast.Test.API).Http("GET", path, ..#CID, .status, .headers, .text)
	If '$$$AssertStatusOK(sc, name_" is answered") Quit ""
	If '$$$AssertEquals(status, 200, name_" answers 200") Do $$$LogMessage($Extract(text, 1, 300)) Quit ""
	Set got = ##class(%DynamicObject).%FromJSON(text)
	Do $$$AssertEquals(..SortedKeys(..Keys(got)), ..SortedKeys("context,"_..#LOTKEYS_","_..#ADDEDKEYS), name_": the answer's keys")
	Do $$$AssertEquals(got.context.workspaceId, "base", name_": the base workspace's answer")
	Set form = ..ApiForm(example), same = 1
	For k = 1:1:$Length(..#LOTKEYS, ",") {
		Set key = $Piece(..#LOTKEYS, ",", k)
		Set mine = ..Canonical(got, key), theirs = ..Canonical(form, key)
		If mine '= theirs {
			Set same = 0
			Do $$$LogMessage(name_" "_key_": "_$Extract(mine, 1, 400)_" against "_$Extract(theirs, 1, 400))
		}
	}
	Do $$$AssertTrue(same, name_": the engine's fields equal the lot example by key, in the answer's forms")
	Do $$$AssertEquals(got.shipDate, $Select(shipDate = "": ..#PLANNINGDATE, 1: shipDate), name_": the ship date asked for")
	Do $$$AssertEquals(got.%GetTypeOf("shipDateRaised"), "boolean", name_": shipDateRaised is a boolean")
	Do $$$AssertEquals(got.shipDateRaised, (n = 4), name_": the ship date is raised for call 4 only")
	Do $$$AssertEquals(got.shelfLifeDays, ##class(Contrast.Setup).Setting("CONTRAST_SHELF_LIFE_DAYS"), name_": the shelf life setting")
	Do $$$AssertEquals(got.partName, ..PartName(part), name_": the part's name in the catalogue")
	Do $$$AssertNotTrue(text [ "taken_by_earlier_orders", name_": no lot is said to be taken by earlier orders")
	Quit $Select($IsObject(got.lot): got.lot.lotId, 1: "")
}

/// A lot example of the reference written in the answer's forms: its dates without a time, and each lot's and
/// pick's expiry written <code>YYYY-MM-DDThh:mm:ss</code>.
ClassMethod ApiForm(example As %DynamicObject) As %DynamicObject
{
	Set form = ##class(%DynamicObject).%FromJSON(example.%ToJSON())
	For key = "shipDateForPlanning", "boundary" {
		Do:form.%GetTypeOf(key)="string" form.%Set(key, $Extract(form.%Get(key), 1, 10), "string")
	}
	If $IsObject(form.lot) Do ..ExpiryForm(form.lot)
	For key = "picks", "candidates", "skipped" {
		Set iter = form.%Get(key).%GetIterator()
		While iter.%GetNext(, .item) { Do ..ExpiryForm(item) }
	}
	Quit form
}

/// Writes the expiry of one lot or pick <var>item</var> with a "T" between its date and its time; a null stays null.
ClassMethod ExpiryForm(item As %DynamicObject)
{
	If item.%GetTypeOf("expiry") '= "string" Quit
	Do item.%Set("expiry", $Translate($Extract(item.expiry, 1, 19), " ", "T"), "string")
}

/// The one lot example of <var>extras</var> with this label, part, quantity and requested ship date (an empty
/// <var>shipDate</var> stands for none), and in <var>found</var> how many examples match.
ClassMethod LotExample(extras As %DynamicObject, label As %String, partId As %String, quantity As %Integer, shipDate As %String, Output found As %Integer) As %DynamicObject
{
	Set found = 0, match = ""
	Set iter = extras.lotExamples.%GetIterator()
	While iter.%GetNext(.key, .entry) {
		Set example = entry.example
		If (entry.label '= label) || (example.partId '= partId) || (example.quantity '= quantity) Continue
		Set none = (example.%GetTypeOf("requestedShipDate") = "null")
		If $Select(shipDate = "": 'none, 1: none || (example.requestedShipDate '= shipDate)) Continue
		Set found = found + 1, match = example
	}
	Quit match
}

/// The names of <var>object</var>'s keys, comma-separated.
ClassMethod Keys(object As %DynamicObject) As %String
{
	Set list = "", iter = object.%GetIterator()
	While iter.%GetNext(.key) { Set list = list_$Select(list = "": "", 1: ",")_key }
	Quit list
}

/// The comma-separated <var>names</var> in sorted order.
ClassMethod SortedKeys(names As %String) As %String
{
	For i = 1:1:$Length(names, ",") { Set seen($Piece(names, ",", i)) = "" }
	Set list = "", name = ""
	For { Set name = $Order(seen(name)) Quit:name=""  Set list = list_$Select(list = "": "", 1: ",")_name }
	Quit list
}

/// The canonical JSON of <var>object</var>'s <var>field</var>, so two values compare by content and not by the order
/// of their keys.
ClassMethod Canonical(object As %DynamicObject, field As %String) As %String
{
	Set type = object.%GetTypeOf(field)
	If type = "unassigned" Quit "<missing>"
	Set holder = {}
	If (type = "object") || (type = "array") {
		Do holder.%Set("v", object.%Get(field))
	} Else {
		Do holder.%Set("v", object.%Get(field), type)
	}
	Quit ##class(Contrast.Engine).Module().canonical."canonical_json"(holder.%ToJSON())
}

/// The name of part <var>partId</var> in the product's catalogue, or "" where it has none.
ClassMethod PartName(partId As %String) As %String
{
	Set rs = ##class(%SQL.Statement).%ExecDirect(, "SELECT name FROM SC_Data.Product WHERE uid = ?", partId)
	Quit $Select(rs.%Next(): rs.name, 1: "")
}

/// The copied <code>extras.json</code>, or "" when it is not there.
ClassMethod Extras() As %DynamicObject
{
	If '##class(%File).Exists(..#REFERENCE) Quit ""
	Set stream = ##class(%Stream.FileCharacter).%New()
	Set stream.TranslateTable = "UTF8"
	Do stream.LinkToFile(..#REFERENCE)
	Quit ##class(%DynamicObject).%FromJSON(stream)
}

/// The first column of the first row of <var>sql</var>, a count, as a number; -1 when the query fails.
ClassMethod Count(sql As %String, args...) As %Integer
{
	Set rs = ##class(%SQL.Statement).%ExecDirect(, sql, args...)
	If rs.%SQLCODE < 0 Quit -1
	Quit $Select(rs.%Next(): +rs.%GetData(1), 1: 0)
}

/// The time stage <code>product_loop</code> last ran its body, from its row: <var>from</var> its start and
/// <var>to</var> its end, both in the UTC form of a log line's time (<code>2026-12-11T09:14:33Z</code>). Fails the
/// test, and returns 0, when the stage is not done.
Method StageWindow(Output from As %String, Output to As %String) As %Boolean
{
	Set from = "", to = ""
	Set rs = ##class(%SQL.Statement).%ExecDirect(, "SELECT state, startedAt, endedAt FROM Contrast_Data.InstallStage WHERE stage = 'product_loop'")
	If '$$$AssertTrue(rs.%Next(), "stage product_loop has a row; these tests run on an instance after its first start") Quit 0
	If '$$$AssertEquals(rs.state, "done", "stage product_loop is done") Quit 0
	If '$$$AssertTrue((rs.startedAt '= "") && (rs.endedAt '= ""), "its row holds when its body ran") Quit 0
	Set from = $Translate($Extract(rs.startedAt, 1, 19), " ", "T")_"Z", to = $Translate($Extract(rs.endedAt, 1, 19), " ", "T")_"Z"
	Quit 1
}

/// The product calls of the event log, oldest first: those from <var>from</var> to <var>to</var> (log line times,
/// both included), or every one after the line <var>afterId</var> when it is given. <var>calls</var> holds their
/// count and, for each, <code>$ListBuild(time, correlation id, method, path, HTTP status)</code>.
ClassMethod ProductCalls(from As %String, to As %String, Output calls, afterId As %Integer = "")
{
	Kill calls
	Set calls = 0
	Set rs = ##class(%SQL.Statement).%ExecDirect(, "SELECT ID, Text FROM Ens_Util.Log WHERE SourceMethod = 'product_call' AND ID > ? ORDER BY ID", +afterId)
	While rs.%Next() {
		Try {
			Set line = ##class(%DynamicObject).%FromJSON(rs.Text)
		} Catch {
			Set line = ""
		}
		If '$IsObject(line) Continue
		Set at = line.at
		If (afterId = "") && ((from ] at) || (at ] to)) Continue
		Set detail = line.detail
		Set calls = calls + 1, calls(calls) = $ListBuild(at, line.cid, $Piece(detail, " "), $Piece(detail, " ", 2), $Piece(detail, " ", 3))
	}
}

/// The number of the first of <var>calls</var> with this method whose path, without its query, ends with
/// <var>ending</var>; 0 when there is none.
ClassMethod FirstCall(ByRef calls, method As %String, ending As %String) As %Integer
{
	Set found = 0
	For n = 1:1:$Get(calls) {
		Set path = $Piece($List(calls(n), 4), "?")
		If ($List(calls(n), 3) = method) && ($Extract(path, * - $Length(ending) + 1, *) = ending) Set found = n Quit
	}
	Quit found
}

/// Whether <var>cid</var> is the correlation id of a hand-off, so that a product call carrying it was the hand-off's.
ClassMethod FromHandoff(cid As %String) As %Boolean
{
	If cid = "" Quit 0
	Quit ..Count("SELECT COUNT(*) FROM Contrast_Data.Handoff WHERE correlationId = ?", cid) > 0
}

/// The id of the newest line of the event log, 0 when it holds none.
ClassMethod NewestLogId() As %Integer
{
	Set rs = ##class(%SQL.Statement).%ExecDirect(, "SELECT MAX(ID) FROM Ens_Util.Log")
	Quit $Select(rs.%Next(): +rs.%GetData(1), 1: 0)
}

/// The text of the newest line stage <code>product_loop</code> wrote to our log from <var>from</var> to <var>to</var>
/// (log line times, both included) that starts with <var>start</var>; "" when there is none.
ClassMethod StageLine(from As %String, to As %String, start As %String) As %String
{
	Set found = ""
	Set rs = ##class(%SQL.Statement).%ExecDirect(, "SELECT Text FROM Ens_Util.Log WHERE SourceMethod = 'product_loop' ORDER BY ID")
	While rs.%Next() {
		Try {
			Set line = ##class(%DynamicObject).%FromJSON(rs.Text)
		} Catch {
			Set line = ""
		}
		If '$IsObject(line) Continue
		If (from ] line.at) || (line.at ] to) Continue
		Set:$Extract(line.detail, 1, $Length(start))=start found = line.detail
	}
	Quit found
}

/// The copied <code>board.json</code>, or "" when it is not there.
ClassMethod Board() As %DynamicObject
{
	If '##class(%File).Exists(..#BOARD) Quit ""
	Set stream = ##class(%Stream.FileCharacter).%New()
	Set stream.TranslateTable = "UTF8"
	Do stream.LinkToFile(..#BOARD)
	Quit ##class(%DynamicObject).%FromJSON(stream)
}

/// Whether KPI <var>kpi</var> is posted. Where it is not, the test posts it from its file, says so, and has it removed
/// after the test. Fails the test when it cannot be posted.
Method Posted(kpi As %String) As %Boolean
{
	If ##class(Contrast.Product.Kpi).IsPosted(kpi) Quit 1
	Do ##class(Contrast.Product.Kpi).PostFile(kpi, ..#CID, .outcome, .detail)
	If '$$$AssertEquals(outcome, "posted", kpi_" was not posted on this instance, so the test posts it from its file ("_detail_")") Quit 0
	Set ..PostedHere = ..PostedHere_$ListBuild(kpi)
	Quit 1
}

/// Builds our cube <var>cube</var> over <var>table</var> where it is not built, says so, and has it emptied after the
/// test.
Method Built(cube As %String, table As %String)
{
	If ##class(Contrast.BI.Dashboard).CubeBuilt(cube, table) Quit
	If $$$AssertStatusOK(##class(%DeepSee.Utils).%BuildCube(cube, 0, 0), "cube "_cube_" was not built on this instance, so the test builds it") {
		Set ..BuiltHere = ..BuiltHere_$ListBuild(cube)
	}
}

/// Whether the product's shipment cube holds facts, building it first when it holds none: the product's own task
/// builds it about a minute after a start, and a KPI on a cube with no facts answers an error. Fails the test when it
/// cannot be built.
Method ShipmentsBuilt() As %Boolean
{
	If ##class(%DeepSee.Utils).%GetCubeFactCount(..#SHIPMENTCUBE) > 0 Quit 1
	Do $$$LogMessage(..#SHIPMENTCUBE_" holds no fact yet, so the test builds it")
	Do $$$AssertStatusOK(##class(%DeepSee.Utils).%BuildCube(..#SHIPMENTCUBE, 0, 0), ..#SHIPMENTCUBE_" builds")
	Quit $$$AssertTrue(##class(%DeepSee.Utils).%GetCubeFactCount(..#SHIPMENTCUBE) > 0, ..#SHIPMENTCUBE_" holds facts")
}

/// The items of the JSON array <var>array</var> joined by "|", or the field <var>field</var> of each item when it is
/// given; "" when <var>array</var> is not an array.
ClassMethod Joined(array As %DynamicArray, field As %String = "") As %String
{
	If '$IsObject(array) Quit ""
	Set out = "", iter = array.%GetIterator()
	While iter.%GetNext(, .item) {
		Set out = out_$Select(out = "": "", 1: "|")_$Select(field = "": item, $IsObject(item): item.%Get(field), 1: "")
	}
	Quit out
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

/// A share of the late deliveries as the list writes it: the count, the delivered and the share in tenths of a per
/// cent, rounded half up, each after a "/".
ClassMethod Share(late As %Integer, delivered As %Integer) As %String
{
	Quit late_"/"_delivered_"/"_((2000 * late + delivered) \ (2 * delivered))
}

/// One row of the late deliveries by supplier as text: its rank, the supplier's id and name, the delivered and both
/// shares late, against the promised date and against the requested one, in the form of <method>Share</method>.
ClassMethod RowText(row As %DynamicObject) As %String
{
	If '$IsObject(row) Quit ""
	Set shares = ""
	For key = "lateCommitted", "lateRequested" {
		Set share = row.%Get(key)
		Set shares = shares_"|"_$Select($IsObject(share): share.numerator_"/"_share.denominator_"/"_share.tenths, 1: "")
	}
	Quit row.rank_"|"_row.supplierId_"|"_row.supplierName_"|"_row.delivered_shares
}


// ---- Task 3 ----

/// Whether the base workspace's humidity decision of the replay's damp spell waits for its first choice, as a first
/// start leaves it (F1): the base workspace in generation 1, the decision raised, nothing chosen and not failed, and
/// once it awaits a choice (<parameter>HUMIDITYWAIT</parameter> seconds at most) <var>row</var> holds it. Fails the
/// test, and returns 0, where it is not; <var>file</var> is the fixture file.
Method HumidityFresh(Output file As %DynamicObject, Output row As Contrast.Data.DecisionIssue) As %Boolean
{
	Set row = "", file = ""
	If '$$$AssertStatusOK(##class(Contrast.Weather.Fixture).Read(.file), "the fixture file is read from "_##class(Contrast.Weather.Fixture).Path()) Quit 0
	If '$$$AssertEquals(..Count("SELECT generation FROM Contrast_Data.Workspace WHERE id = 'base'"), 1, "the base workspace is in generation 1, as a first start leaves it") Quit 0
	Set id = "dh-1-"_file.expected.exposureEpisodes.%Get(0).id
	Set row = ##class(Contrast.Data.DecisionIssue).KeyIdxOpen("base", id)
	If '$$$AssertTrue($IsObject(row), "the start raised the humidity decision "_id) Quit 0
	If (row.selectedOption '= "") || '(",raising,analysing,awaiting_decision," [ (","_row.state_",")) {
		Do $$$AssertFailure("this test runs on an F1 of its own: the humidity decision "_id_" is "_row.state_$Select(row.selectedOption '= "": " with "_row.selectedOption_" chosen", 1: "")_", not waiting for its first choice")
		Quit 0
	}
	If '..HumidityAwait(id, "awaiting_decision", ..#HUMIDITYWAIT) Quit 0
	$$$ThrowOnError(row.%Reload())
	Quit 1
}

/// Waits, a second at a time and <var>seconds</var> at most, for the base workspace's humidity decision <var>id</var>
/// to be in <var>state</var>; a state of <var>stopAt</var> (a comma list) ends the wait at once. Asserts the state.
Method HumidityAwait(id As %String, state As %String, seconds As %Integer, stopAt As %String = "decided,cancelled,superseded") As %Boolean
{
	Set deadline = $ZHorolog + seconds, now = ""
	While $ZHorolog < deadline {
		Set now = ..HumidityField(id, "state")
		Quit:(now = state)
		Quit:((","_stopAt_",") [ (","_now_","))
		Hang 1
	}
	Quit $$$AssertEquals(now, state, "the humidity decision "_id_" is "_state_" within "_seconds_" s")
}

/// The state of the base workspace's hand-off of <var>kind</var> on decision <var>id</var>, once it is
/// <var>state</var> or after <var>seconds</var>, a second at a time.
ClassMethod HandoffState(id As %String, kind As %String, state As %String, seconds As %Integer) As %String
{
	Set deadline = $ZHorolog + seconds, now = ""
	While $ZHorolog < deadline {
		Set now = ##class(Contrast.Test.Release).Value("SELECT TOP 1 state FROM Contrast_Data.Handoff WHERE workspaceId = 'base' AND kind = ? AND objectId = ? ORDER BY ID DESC", kind, id)
		Quit:(now = state)
		Hang 1
	}
	Quit now
}

/// A column of the base workspace's humidity decision <var>id</var>.
ClassMethod HumidityField(id As %String, column As %String) As %String
{
	Quit ##class(Contrast.Test.Release).Value("SELECT "_column_" FROM Contrast_Data.DecisionIssue WHERE workspaceId = 'base' AND id = ?", id)
}

/// The humidity decisions of every workspace and the product's issues on the warehouse location, as "decisions issues".
ClassMethod HumidityCounts() As %String
{
	Set location = ##class(Contrast.Setup).Setting("CONTRAST_LOCATION_ID")
	Quit ..Count("SELECT COUNT(*) FROM Contrast_Data.DecisionIssue WHERE subjectKind = 'humidity'")_" "_..Count("SELECT COUNT(*) FROM SC_Data.Issue WHERE impactedObjectType = 'Location' AND impactedObjectId = ?", location)
}

/// The digest of the base workspace's current plan.
ClassMethod PlanDigest() As %String
{
	Quit ##class(Contrast.Test.Release).Value("SELECT p.planDigest FROM Contrast_Data.PlanRun p, Contrast_Data.Workspace w WHERE w.id = 'base' AND p.workspaceId = w.id AND p.id = w.currentPlanId")
}

/// The keys of <var>b</var> whose values <var>a</var> does not hold the same, comma-delimited; "" when it holds all.
ClassMethod Unlike(a As %DynamicObject, b As %DynamicObject) As %String
{
	Set out = "", it = b.%GetIterator()
	While it.%GetNext(.key, .value) {
		Set same = (a.%GetTypeOf(key) = b.%GetTypeOf(key))
		If same {
			Set other = a.%Get(key)
			Set same = $Select($IsObject(value): $IsObject(other) && (value.%ToJSON() = other.%ToJSON()), 1: value = other)
		}
		If 'same Set out = out_$Select(out = "": "", 1: ",")_key
	}
	Quit out
}

/// Asserts that the weather status <var>status</var>, as <var>what</var> answers it, shows humidity decision
/// <var>id</var> in <var>state</var> with <code>workflowTaskId</code> the decision task's number <var>taskId</var>.
Method AssertHumidityDecision(status As %DynamicObject, id As %String, state As %String, taskId As %String, what As %String)
{
	Set decision = $Select(status.%GetTypeOf("humidityDecision") = "object": status.humidityDecision, 1: "")
	If '$$$AssertTrue($IsObject(decision), what_" shows the humidity decision") Quit
	Do $$$AssertEquals(decision.decisionIssueId_" "_decision.state, id_" "_state, what_": the decision, "_state)
	Do $$$AssertEquals(decision.%GetTypeOf("workflowTaskId")_" "_decision.workflowTaskId, "string "_taskId, what_": its task's number, the decision task's in the product's worklist ("_taskId_")")
}

/// The warehouse location's humidity flag as the product's record holds it, once it reads "false" or after
/// <var>seconds</var>, a second at a time.
ClassMethod HumidityFlag(seconds As %Integer) As %String
{
	Set deadline = $ZHorolog + seconds, flag = ""
	While $ZHorolog < deadline {
		Set flag = ##class(Contrast.Test.HumidityHandoffs).Flag()
		Quit:(flag = "false")
		Hang 1
	}
	Quit flag
}

/// A request through the gateway, as <class>Contrast.Test.Release</class> sends it.
ClassMethod Http(method As %String, path As %String, body = "", key As %String = "", ByRef extra, Output answer As %DynamicObject, Output headers, Output text As %String) As %Integer
{
	Quit ##class(Contrast.Test.Release).Http(method, path, body, key, .extra, .answer, .headers, .text)
}

ClassMethod NewKey() As %String
{
	Quit ##class(Contrast.Test.Release).NewKey()
}

ClassMethod Code(answer) As %String
{
	Quit ##class(Contrast.Test.Release).Code(answer)
}

/// 1 when an error answer names the field <code>decisionIssueId</code>, as its details' field or in its sentence.
ClassMethod NamesIssue(answer) As %Boolean
{
	If '$IsObject(answer) Quit 0
	If $IsObject(answer.details) && (answer.details.field = "decisionIssueId") Quit 1
	Quit answer.message [ "decisionIssueId"
}

/// An error answer's details and sentence, for a message.
ClassMethod Said(answer) As %String
{
	If '$IsObject(answer) Quit "no answer"
	Quit $Select($IsObject(answer.details): answer.details.%ToJSON(), 1: "no details")_" "_answer.message
}

/// Task 2 on the board, on F1: <code>GET /board?tab=due_now</code> gives <code>nextLot</code> with exactly its four
/// fields, and its ingredient, name, lot and expiry are those of <code>GET /lots/next</code> for one unit of the
/// workspace's example ingredient (<code>links.lotApiExample</code>) on the planning date; the start's task 2 line
/// names the same first eight characters of the lot. It only reads.
Method TestNextLotOnTheBoard()
{
	If '..OnF1() Quit
	Set lot = ..AssertBoardNextLot("on F1")
	If lot = "" Quit
	Set lines = ##class(Contrast.Setup).TaskLines(), line = ""
	For i = 1:1:$ListLength(lines) { If $List(lines, i) [ "task 2," Set line = $List(lines, i) }
	Do $$$AssertTrue(line [ (", lot "_$Extract(lot, 1, 8)_", "), "the start's task 2 line names lot "_$Extract(lot, 1, 8)_": "_line)
}

/// Task 2 on the board, on F2, after the release of the orders due now: the board's <code>nextLot</code> is still the
/// lot <code>GET /lots/next</code> names for the plan after that release. It only reads.
Method TestNextLotOnTheBoardAfterRelease()
{
	If '..OnF2() Quit
	Do ..AssertBoardNextLot("on F2, after the release of the orders due now")
}

/// Asserts the board's <code>nextLot</code> against <code>GET /lots/next</code> for one unit of the workspace's example
/// ingredient, <var>when</var> naming the state for the messages, and returns the lot's id ("" when a check failed).
Method AssertBoardNextLot(when As %String) As %String
{
	Set part = $Piece($Piece(##class(Contrast.API.Workspace).#LOTAPIEXAMPLE, "part=", 2), "&", 1)
	If '$$$AssertTrue(part '= "", "the workspace's example names an ingredient") Quit ""
	Set sc = ##class(Contrast.Test.API).Http("GET", "/board?tab=due_now", ..#CID, .status, .headers, .text)
	If '$$$AssertStatusOK(sc, "GET /board is answered "_when) Quit ""
	If '$$$AssertEquals(status, 200, "GET /board answers 200 "_when) Do $$$LogMessage($Extract(text, 1, 300)) Quit ""
	Set board = ##class(%DynamicObject).%FromJSON(text)
	If '$$$AssertEquals(board.%GetTypeOf("nextLot"), "object", "the board gives nextLot "_when) Quit ""
	Set next = board.nextLot
	Do $$$AssertEquals(..Keys(next), "partId,partName,lotId,expiry", "nextLot holds exactly its four fields "_when)
	Set sc = ##class(Contrast.Test.API).Http("GET", "/lots/next?part="_part_"&quantity=1", ..#CID, .status, .headers, .text)
	If '$$$AssertStatusOK(sc, "GET /lots/next is answered "_when) Quit ""
	If '$$$AssertEquals(status, 200, "GET /lots/next answers 200 "_when) Do $$$LogMessage($Extract(text, 1, 300)) Quit ""
	Set call = ##class(%DynamicObject).%FromJSON(text)
	Do $$$AssertEquals(next.partId, part, "nextLot's ingredient is the example's "_when)
	Do $$$AssertEquals(next.partName, call.partName, "nextLot's name is the call's "_when)
	If '$$$AssertEquals(call.%GetTypeOf("lot"), "object", "GET /lots/next names a lot "_when) Quit ""
	Do $$$AssertEquals(next.lotId, call.lot.lotId, "nextLot's lot is the call's "_when)
	Do $$$AssertEquals(next.expiry, call.lot.expiry, "nextLot's expiry is the call's "_when)
	Quit $Select(next.lotId = call.lot.lotId: next.lotId, 1: "")
}

}
