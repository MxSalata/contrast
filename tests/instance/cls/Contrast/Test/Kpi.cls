/// <p><b>In short.</b> Proves <class>Contrast.Product.Kpi</class> against the product's own KPI API: the definitions
/// post, read back the same and are not posted twice, and the on-time KPIs give the reference's figures.
/// <code>scripts/checks/run.sh</code> runs each test method on the fixture its row of the id table names. It never
/// types a reference figure in and never leaves an issue KPI the instance did not hold before.</p>
/// Instance tests of <class>Contrast.Product.Kpi</class> against the product's own KPI API: the seven files of
/// <code>config/kpi/</code> hold the definitions written out in XData <code>Definitions</code>, post, read back the
/// same and are not posted twice; both on-time KPIs give the reference's figures as a whole and for each supplier; a
/// value KPI sums a measure; a forced issue check counts what it raised, found and closed; the comparison tells what
/// the product adds from what differs; the names expected follow the two route switches; a removal is read back as
/// gone; and a refused call's message is composed as the issue calls compose theirs.
/// <p>Every reference figure is read by key from the copied <code>extras.json</code> and <code>board.json</code>,
/// never typed in. The methods need an instance in F1's state. The five value KPIs stay posted afterwards, as a start
/// leaves them. An issue KPI the instance did not hold before is removed again at the end of the method that posted
/// it, so the product's own minute task does not go on raising issues no start of this tree would raise yet.</p>
/// <p><method>TestSumMeasure</method> and <method>TestForceCounts</method> work on a KPI and a cube of their own, over
/// <code>SC.Data.ProductInventory</code> and <code>SC.Data.Product</code>, marking rows in a temporary global, so no
/// record changes. The product reads an issue KPI's records through its cube's listing table as the signed-in user,
/// so <method>TestForceCounts</method> grants that user <code>SELECT</code> on its cube's listing table, as every
/// issue KPI cube of ours needs. Each removes its KPI, its cube and, for the issue KPI, the issues the product raised
/// for it: a closed issue left on a part could keep the product from raising another issue for that part later.</p>
Class Contrast.Test.Kpi Extends %UnitTest.TestCase
{

/// Where the instance holds the copies of <code>tests/reference/</code>.
Parameter REFERENCE = "/tmp/contrast-reference/";

Parameter CID = "c-kpi-definitions-test-00000000001";

/// The issue KPI the forced check test posts, and the logical name of its cube.
Parameter FORCEKPI = "ContrastTestForcedCheck";

/// The class of that cube.
Parameter FORCECUBECLASS = "Contrast.Test.KpiForcedCheckCube";

/// The value KPI the summed measure test posts, and the logical name of its cube.
Parameter SUMKPI = "ContrastTestSummedUnits";

/// The class of that cube.
Parameter SUMCUBECLASS = "Contrast.Test.KpiSummedUnitsCube";

/// The value KPI the removal test posts and removes.
Parameter REMOVEKPI = "ContrastTestRemoved";

/// The correlation id of the removal test's calls, so its lines are told from every other test's.
Parameter REMOVECID = "c-kpi-removal-test-000000000000001";

/// How many lots the summed measure test marks as inside the window.
Parameter SUMLOTS = 40;

/// The image's application folder, where the files are under Docker.
Parameter IMAGEFOLDER = "/opt/contrast/app/config/kpi/";

/// The seven files: the folder is the module's or the image's, beside the dataset's; each file holds exactly the
/// definition written out in XData <code>Definitions</code>; each posts, or is found posted and equal; read back by
/// name it is the same; the issue KPIs are the last two and name their analysis process; a second post of every
/// unchanged file sends nothing, and the product then lists each name once. An issue KPI the test posted itself is
/// removed at the end, with any issue the product raised for it meanwhile.
Method TestFiles()
{
	Set folder = ##class(Contrast.Product.Kpi).Folder(), dataset = ##class(Contrast.Stage.Data).Folder()
	Do $$$AssertEquals($Extract(folder, *-10, *), "config/kpi/", "the folder ends config/kpi/ (" _ folder _ ")")
	Do $$$AssertEquals($Piece(folder, "config/kpi/"), $Piece(dataset, "data/dataset/"), "it is beside the dataset's folder (" _ dataset _ ")")
	If ##class(%File).DirectoryExists(..#IMAGEFOLDER) {
		Do $$$AssertEquals(folder, ..#IMAGEFOLDER, "in Contrast's image it is the image's folder")
	}
	Do $$$AssertStatusNotOK(##class(Contrast.Product.Kpi).FileDefinition("ContrastNoSuchKpi", .none), "a KPI with no file is an error")

	Set names = ##class(Contrast.Product.Kpi).All(), expected = ..Definitions()
	Do $$$AssertEquals($ListLength(names), 7, "seven KPIs")
	Do $$$AssertEquals($ListToString(names), ..Names(expected), "posted in the order written out, value KPIs first")
	Do $$$AssertEquals($List(names, 6) _ " " _ $List(names, 7), "ContrastDecisionRequired ContrastDampSpell", "the two issue KPIs are posted last")
	For i = 1:1:$ListLength(names) {
		Set name = $List(names, i), want = expected.%Get(i - 1)
		Set held(name) = ##class(Contrast.Product.Kpi).IsPosted(name), issues(name) = ..IssueIds(name)
		Do $$$AssertTrue(##class(%File).Exists(folder _ name _ ".json"), name _ ".json is in the folder")
		If '$$$AssertStatusOK(##class(Contrast.Product.Kpi).FileDefinition(name, .file), name _ ".json reads as its KPI's definition") Continue
		Do $$$AssertTrue(##class(Contrast.Product.Kpi).Same(file, want, .field), name _ ".json holds every field written out" _ ..At(field))
		Do $$$AssertTrue(##class(Contrast.Product.Kpi).Same(want, file, .field), name _ ".json holds no other field" _ ..At(field))

		Set sc = ##class(Contrast.Product.Kpi).PostFile(name, ..#CID, .outcome, .detail)
		If '$$$AssertStatusOK(sc, name _ ": " _ detail) Continue
		Do $$$LogMessage(name _ ": " _ outcome)
		Do $$$AssertTrue((outcome = "posted") || (outcome = "equal"), name _ " posted, or posted and equal (" _ outcome _ ")")
		Do $$$AssertTrue(##class(Contrast.Product.Kpi).IsPosted(name), name _ " is posted")
		Do $$$AssertStatusOK(##class(Contrast.Product.Kpi).ReadDefinition(name, ..#CID, .httpStatus, .message, .stored), name _ " read by name")
		If '$$$AssertEquals(httpStatus, 200, name _ " read by name answers 200") Continue
		Do $$$AssertTrue(##class(Contrast.Product.Kpi).Same(stored, file, .field), name _ " as stored is the same as its file" _ ..At(field))
		Do $$$AssertEquals(stored.issueKpi, $Case(name, "ContrastDecisionRequired": 1, "ContrastDampSpell": 1, : 0), name _ "'s issueKpi")
		Do $$$AssertEquals(stored.analysisService, $Case(name, "ContrastDecisionRequired": "Contrast.BP.ShortageAnalysis", "ContrastDampSpell": "Contrast.BP.HumidityAnalysis", : ""), name _ "'s analysis process")
	}

	If $$$AssertStatusOK(##class(Contrast.Product.Kpi).PostedNames(..#CID, .httpStatus, .message, .before, 5), "the names posted, read with a 5 s limit") {
		Do $$$AssertEquals(httpStatus, 200, "the list answers 200")
		For i = 1:1:$ListLength(names) {
			Do $$$AssertStatusOK(##class(Contrast.Product.Kpi).PostFile($List(names, i), ..#CID, .outcome, .detail), $List(names, i) _ " posted again")
			Do $$$AssertEquals(outcome, "equal", $List(names, i) _ ": the second post finds it equal and sends nothing")
		}
		Do ##class(Contrast.Product.Kpi).PostedNames(..#CID, .httpStatus, .message, .after)
		Do $$$AssertEquals(..Sorted(after), ..Sorted(before), "the product holds the same definitions after the second post")
		For i = 1:1:$ListLength(names) {
			Do $$$AssertEquals(..Count(after, $List(names, i)), 1, $List(names, i) _ " is held once")
		}
	}

	For name = "ContrastDecisionRequired", "ContrastDampSpell" {
		Continue:$Get(held(name))
		Do ##class(Contrast.Product.Kpi).DeleteDefinition(name, ..#CID, .httpStatus, .message)
		Do $$$AssertEquals(httpStatus, 200, name _ ", posted by this test, is removed again")
		Do ..RemoveNewIssues(name, issues(name))
	}
}

/// The comparison: what the product adds to a stored definition is no difference; a value of ours left out, changed
/// or of another JSON type is, named at its field; and a stored array longer than ours is a difference too.
Method TestSame()
{
	Do ##class(Contrast.Product.Kpi).FileDefinition("ContrastSupplierOnTimeRequested", .ours)
	If '$$$AssertTrue($IsObject(ours), "the file of ContrastSupplierOnTimeRequested") Quit
	Set stored = {}.%FromJSON(ours.%ToJSON())
	Do $$$AssertTrue(##class(Contrast.Product.Kpi).Same(stored, ours, .field), "a copy is the same")
	Do $$$AssertEquals(field, "", "and names no field")
	Set stored.id = "7", stored.deepseeKpiSpec.extra = "added by the product"
	Do $$$AssertTrue(##class(Contrast.Product.Kpi).Same(stored, ours, .field), "fields only the stored definition holds are no difference")
	Set stored.deepseeKpiSpec.kpiConditions = ["[status].[H1].[status].&[Delivered]"]
	Do $$$AssertNotTrue(##class(Contrast.Product.Kpi).Same(stored, ours, .field), "a condition left out is a difference")
	Do $$$AssertEquals(field, "deepseeKpiSpec.kpiConditions", "named at the conditions")
	Set stored = {}.%FromJSON(ours.%ToJSON())
	Do stored.deepseeKpiSpec.baseConditions.%Push("[status].[H1].[status].&[Late]")
	Do $$$AssertNotTrue(##class(Contrast.Product.Kpi).Same(stored, ours, .field), "a stored condition more than ours is a difference")
	Do $$$AssertEquals(field, "deepseeKpiSpec.baseConditions", "named at the base conditions")
	Set stored = {}.%FromJSON(ours.%ToJSON()), stored.issueKpi = 0
	Do $$$AssertNotTrue(##class(Contrast.Product.Kpi).Same(stored, ours, .field), "the number 0 is not the boolean false")
	Do $$$AssertEquals(field, "issueKpi", "named at issueKpi")
	Set stored = {}.%FromJSON(ours.%ToJSON()), dimension = stored.deepseeKpiSpec.kpiDimensions.%Get(0)
	Set dimension.cubeDimension = "[supplier].[H1].[country]"
	Do $$$AssertNotTrue(##class(Contrast.Product.Kpi).Same(stored, ours, .field), "a dimension that differs is a difference")
	Do $$$AssertEquals(field, "deepseeKpiSpec.kpiDimensions[0].cubeDimension", "named at the dimension")
	Set stored = {}.%FromJSON(ours.%ToJSON())
	Do stored.%Remove("baseObject")
	Do $$$AssertNotTrue(##class(Contrast.Product.Kpi).Same(stored, ours, .field), "a field of ours missing from the stored one is a difference")
	Do $$$AssertEquals(field, "baseObject", "named at baseObject")
}

/// The names expected under each of the four settings of the two route switches, and the KPI count each gives.
Method TestExpected()
{
	Set saved = ..Settings()
	Try {
		For case = $ListBuild("kpi", "kpi", ""), $ListBuild("kpi", "api", "ContrastDampSpell"),
			$ListBuild("api", "kpi", "ContrastDecisionRequired,ContrastDampSpell"), $ListBuild("api", "api", "ContrastDecisionRequired,ContrastDampSpell") {
			Set ^Contrast.Config("setting", "CONTRAST_ISSUE_ROUTE") = $List(case, 1)
			Set ^Contrast.Config("setting", "CONTRAST_HUMIDITY_ROUTE") = $List(case, 2)
			Set want = "", all = ##class(Contrast.Product.Kpi).All()
			For i = 1:1:$ListLength(all) {
				Set:(","_$List(case, 3)_",")'[(","_$List(all, i)_",") want = want _ $ListBuild($List(all, i))
			}
			Set got = ##class(Contrast.Product.Kpi).Expected()
			Do $$$AssertEquals($ListToString(got), $ListToString(want), "issue route " _ $List(case, 1) _ ", humidity route " _ $List(case, 2) _ ": " _ $ListLength(got) _ " KPIs expected")
		}
	} Catch ex {
		Do $$$AssertStatusOK(ex.AsStatus(), "the switches test ran to its end")
	}
	Do ..Restore(saved)
	Do $$$AssertEquals($ListLength(##class(Contrast.Product.Kpi).Expected()), $Case(..Setting("CONTRAST_ISSUE_ROUTE") _ ..Setting("CONTRAST_HUMIDITY_ROUTE"), "kpikpi": 7, "kpiapi": 6, : 5), "the switches in force are back")
}

/// AC-40's product half: both on-time KPIs give the reference's raw values over delivered shipments, as a whole and
/// for each of the six suppliers, each row's supplier name mapped to its id.
Method TestOnTime()
{
	Set board = ..Reference("board.json")
	If '$$$AssertTrue($IsObject(board), "board.json is at " _ ..#REFERENCE) Quit
	Set iter = board.suppliers.%GetIterator()
	While iter.%GetNext(, .row) { Set want(row.supplierId) = row }
	If '$$$AssertTrue($Data(want("ALL")), "board.json holds suppliers[ALL]") Quit
	// The product answers 500 for a KPI whose cube has no facts. The product's own task builds this cube about half a
	// minute after a start, so a test run straight after the start builds it first.
	Set facts = ##class(%DeepSee.Utils).%GetCubeFactCount("SupplyShipmentCube")
	If facts = 0 {
		Do $$$LogMessage("SupplyShipmentCube has no facts yet: the test builds it")
		Do $$$AssertStatusOK(##class(%DeepSee.Utils).%BuildCube("SupplyShipmentCube", 0, 0), "SupplyShipmentCube builds")
		Set facts = ##class(%DeepSee.Utils).%GetCubeFactCount("SupplyShipmentCube")
	}
	If '$$$AssertTrue(facts > 0, "SupplyShipmentCube has facts (" _ facts _ ")") Quit
	For clock = "Requested", "Committed" {
		Set name = "ContrastSupplierOnTime" _ clock, field = "onTimeVs" _ clock
		Do ##class(Contrast.Product.Kpi).PostFile(name, ..#CID, .outcome, .detail)
		Do $$$AssertStatusOK(##class(Contrast.Product.Kpi).Values(name, 0, ..#CID, .httpStatus, .message, .values), name _ " values")
		If '$$$AssertEquals(httpStatus, 200, name _ " values answer 200 (" _ message _ ")") Continue
		If '$$$AssertTrue($IsObject(values), name _ ": the values array") Continue
		Do $$$AssertEquals(values.%Size(), 1, name _ ": one row with no parameter")
		Set whole = values.%Get(0)
		Do $$$AssertEquals(whole.label, "kpi", name _ ": the row is labelled kpi")
		Do $$$AssertEquals(whole.details.rawValue, want("ALL").%Get(field), name _ " raw equals suppliers[ALL]." _ field)
		Do $$$AssertEquals(whole.details.baseValue, want("ALL").delivered, name _ " base equals suppliers[ALL].delivered")

		Do $$$AssertStatusOK(##class(Contrast.Product.Kpi).Values(name, 1, ..#CID, .httpStatus, .message, .rows, 5), name _ " values by supplier, with a 5 s limit")
		If '$$$AssertEquals(httpStatus, 200, name _ " values by supplier answer 200 (" _ message _ ")") Continue
		If '$$$AssertTrue($IsObject(rows), name _ ": rows by supplier") Continue
		Do $$$AssertEquals(rows.%Size(), 6, name _ ": six rows")
		Kill seen
		Set raw = 0, base = 0, rowIter = rows.%GetIterator()
		While rowIter.%GetNext(, .got) {
			Set id = ..SupplierId(got.label)
			If '$$$AssertTrue((id '= "") && $Data(want(id)), name _ ": the row " _ got.label _ " is a supplier of board.json (" _ id _ ")") Continue
			Set seen(id) = ""
			Do $$$AssertEquals(got.label, want(id).supplier, name _ " " _ id _ "'s name")
			Do $$$AssertEquals(got.details.rawValue, want(id).%Get(field), name _ " " _ id _ " raw equals suppliers[" _ id _ "]." _ field)
			Do $$$AssertEquals(got.details.baseValue, want(id).delivered, name _ " " _ id _ " base equals suppliers[" _ id _ "].delivered")
			Set raw = raw + got.details.rawValue, base = base + got.details.baseValue
		}
		For i = 1:1:6 {
			Set id = "SUP-000" _ i
			Do $$$AssertTrue($Data(seen(id)), name _ ": a row for " _ id)
		}
		Do $$$AssertEquals(raw _ " of " _ base, whole.details.rawValue _ " of " _ whole.details.baseValue, name _ ": the rows add up to the whole")
	}
	Do ##class(Contrast.Product.Kpi).Values("ContrastNoSuchKpi", 0, ..#CID, .httpStatus, .message, .values)
	Do $$$AssertEquals(httpStatus, 404, "a KPI that is not defined has no values (404)")
	Do $$$AssertEquals(values, "", "and gives no array")
}

/// A value KPI on a SUM measure, in the shape of our file for stock inside the window: the definition is that file's
/// with its own name and cube, a cube of the test's over the product's lots with the measure <code>units</code>
/// summing each lot's quantity and the level <code>band</code> marking some lots <code>inside_window</code>. Its value
/// is a whole number equal to SQL's sum over the same lots, with no count in its place; after the definition is
/// replaced with the other band it is SQL's sum over the rest. Then it is removed, and a second removal answers 404.
/// Last, our own file's KPI over our stock cube, built first, gives the strip's units inside the window; it is posted
/// when the product lacks it and stays posted, as a start leaves it.
Method TestSumMeasure()
{
	Set kpi = ..#SUMKPI
	Try {
		If '$$$AssertStatusOK(##class(Contrast.Product.Kpi).FileDefinition("ContrastStockInsideWindow", .file), "the file of ContrastStockInsideWindow") Quit
		Do $$$AssertEquals(file.deepseeKpiSpec.kpiMeasure, "units", "the file sums the measure units")
		Do $$$AssertEquals(file.deepseeKpiSpec.valueType, "raw", "and gives it raw")
		Do $$$AssertEquals(file.deepseeKpiSpec.kpiConditions.%ToJSON(), "[""[band].[H1].[band].&[inside_window]""]", "on the band inside_window")
		If '$$$AssertStatusOK(..SumCube(), "the test's cube compiles") Quit
		Kill ^IRIS.Temp.ContrastKpiTest
		Set result = ##class(%SQL.Statement).%ExecDirect(, "SELECT TOP " _ ..#SUMLOTS _ " uid FROM SC_Data.ProductInventory ORDER BY uid")
		Set last = "", marked = 0
		While result.%Next() { Set last = result.%Get("uid"), ^IRIS.Temp.ContrastKpiTest("inside", last) = "", marked = marked + 1 }
		If '$$$AssertEquals(marked, ..#SUMLOTS, ..#SUMLOTS _ " lots marked inside the window") Quit
		Set inside = ..Sum("uid <= ?", last), outside = ..Sum("uid > ?", last)
		Do $$$LogMessage("SQL: " _ inside _ " units inside, " _ outside _ " outside")
		If '$$$AssertTrue((inside > marked) && (outside > 0), "the sums are more than a count of lots (" _ inside _ ", " _ outside _ ")") Quit
		If '$$$AssertStatusOK(##class(%DeepSee.Utils).%BuildCube(kpi, 0, 0), "the cube builds") Quit

		Set definition = {}.%FromJSON(file.%ToJSON()), definition.name = kpi, definition.deepseeKpiSpec.cube = kpi
		If ##class(Contrast.Product.Kpi).IsPosted(kpi) Do ##class(Contrast.Product.Kpi).DeleteDefinition(kpi, ..#CID, .httpStatus, .message)
		Do $$$AssertStatusOK(##class(Contrast.Product.Kpi).PostDefinition(definition, ..#CID, .httpStatus, .message), "the test's KPI posts")
		If '$$$AssertEquals(httpStatus, 200, "the post answers 200 (" _ message _ ")") Quit
		Do ##class(Contrast.Product.Kpi).PostDefinition(definition, ..#CID, .httpStatus, .message)
		Do $$$AssertEquals(httpStatus, 400, "a second post of the same name is refused")
		Do ..Summed(kpi, inside, "inside the window")

		Set definition.deepseeKpiSpec.kpiConditions = ["[band].[H1].[band].&[other]"]
		Do $$$AssertStatusOK(##class(Contrast.Product.Kpi).ReplaceDefinition(definition, ..#CID, .httpStatus, .message), "the test's KPI is replaced")
		Do $$$AssertEquals(httpStatus, 200, "the replace answers 200 (" _ message _ ")")
		Do ##class(Contrast.Product.Kpi).ReadDefinition(kpi, ..#CID, .httpStatus, .message, .stored)
		Do $$$AssertTrue(##class(Contrast.Product.Kpi).Same(stored, definition, .field), "read back, it is the replacement" _ ..At(field))
		Do ..Summed(kpi, outside, "outside the window")
	} Catch ex {
		Do $$$AssertStatusOK(ex.AsStatus(), "the summed measure test ran to its end")
	}
	If ##class(Contrast.Product.Kpi).IsPosted(kpi) {
		Do ##class(Contrast.Product.Kpi).DeleteDefinition(kpi, ..#CID, .httpStatus, .message)
		Do $$$AssertEquals(httpStatus, 200, "the test's KPI is removed")
	}
	Do ##class(Contrast.Product.Kpi).DeleteDefinition(kpi, ..#CID, .httpStatus, .message)
	Do $$$AssertEquals(httpStatus, 404, "a second removal answers 404")
	Do $$$AssertNotTrue(##class(Contrast.Product.Kpi).IsPosted(kpi), "not posted after the test removes it")
	Kill ^IRIS.Temp.ContrastKpiTest
	If ##class(%Dictionary.ClassDefinition).%ExistsId(..#SUMCUBECLASS) {
		Do ##class(%DeepSee.Utils).%KillCube(kpi)
		Do $System.OBJ.Delete(..#SUMCUBECLASS, "-d")
	}
	Do ..StockSum()
}

/// Our KPI <code>ContrastStockInsideWindow</code> over our cube <code>ContrastLotEligibility</code>: once the cube is
/// built, its value is the strip's <code>stock_inside_window</code> units, a whole number.
Method StockSum()
{
	Set kpi = "ContrastStockInsideWindow", extras = ..Reference("extras.json")
	If '$$$AssertTrue($IsObject(extras), "extras.json is copied to the instance") Quit
	If '$$$AssertStatusOK(##class(%DeepSee.Utils).%BuildCube("ContrastLotEligibility", 0, 0), "the stock cube builds") Quit
	If '##class(Contrast.Product.Kpi).IsPosted(kpi) {
		Do ##class(Contrast.Product.Kpi).PostFile(kpi, ..#CID, .outcome, .detail)
		Do $$$AssertEquals(outcome, "posted", kpi _ " is posted from its file")
	}
	Do ..Summed(kpi, extras.fridayStrip."stock_inside_window".value, "of our stock cube inside the window")
}

/// Reads the value of value KPI <var>kpi</var> and asserts it is the whole number <var>want</var>.
Method Summed(kpi As %String, want As %Integer, what As %String)
{
	Do $$$AssertStatusOK(##class(Contrast.Product.Kpi).Values(kpi, 0, ..#CID, .httpStatus, .message, .values), "the values " _ what)
	If '$$$AssertEquals(httpStatus, 200, "the values " _ what _ " answer 200 (" _ message _ ")") Quit
	If '$$$AssertTrue($IsObject(values) && (values.%Size() = 1), "one row " _ what) Quit
	Do $$$AssertEquals(values.%Get(0).value, want, "the value " _ what _ " equals SQL's sum of the quantities")
	Do $$$AssertEquals(values.%Get(0).%GetTypeOf("value"), "number", "the value " _ what _ " is a number")
	Do $$$AssertTrue(values.%Get(0).value?1.N, "the value " _ what _ " is a whole number")
}

/// SQL's sum of the quantity of the product's lots whose uid meets <var>where</var>, with <var>uid</var> as its one
/// argument.
ClassMethod Sum(where As %String, uid As %String) As %Integer
{
	Set result = ##class(%SQL.Statement).%ExecDirect(, "SELECT SUM(quantity) AS total FROM SC_Data.ProductInventory WHERE " _ where, uid)
	Quit:'result.%Next() ""
	Quit result.%Get("total")
}

/// Compiles the summed measure test's cube: one fact per lot of the product's, the measure <code>units</code> the sum
/// of its quantity, and the level <code>band</code> <code>inside_window</code> for a lot marked in
/// <code>^IRIS.Temp.ContrastKpiTest("inside")</code>, otherwise <code>other</code>.
ClassMethod SumCube() As %Status
{
	Quit ..Cube(..#SUMCUBECLASS, "SC.Data.ProductInventory", $ListBuild(
		"<cube xmlns=""http://www.intersystems.com/deepsee"" name=""" _ ..#SUMKPI _ """ sourceClass=""SC.Data.ProductInventory"" countMeasureName=""%COUNT"">",
		"  <dimension name=""band"" hasAll=""false"">",
		"    <hierarchy name=""H1"">",
		"      <level name=""band"" sourceExpression=""$Select($Data(^IRIS.Temp.ContrastKpiTest(&quot;inside&quot;,%source.uid))#2:&quot;inside_window&quot;,1:&quot;other&quot;)""/>",
		"    </hierarchy>",
		"  </dimension>",
		"  <measure name=""units"" sourceProperty=""quantity"" aggregate=""SUM"" type=""integer""/>",
		"</cube>"))
}

/// The forced issue check on an issue KPI of the test's own: not posted, then posted; two parts marked give two new
/// issues; a second force finds both; one part cleared closes its issue; then the KPI is removed and is not posted.
/// Before that, the two cases a caller tells apart from "not posted": inside a transaction nothing is sent, and a
/// product that does not answer gives status 0, both with an error and no counts.
Method TestForceCounts()
{
	Set kpi = ..#FORCEKPI
	Do ..NoCall(kpi)
	Try {
		If '$$$AssertStatusOK(..ForceCube(), "the test's cube compiles") Quit
		Do $$$AssertNotTrue(##class(Contrast.Product.Kpi).IsPosted(kpi), "not posted before the test posts it")
		Set parts = ..TwoParts()
		If '$$$AssertEquals($ListLength(parts), 2, "two parts to mark") Quit
		Kill ^IRIS.Temp.ContrastKpiTest
		Set ^IRIS.Temp.ContrastKpiTest("flag", $List(parts, 1)) = "", ^IRIS.Temp.ContrastKpiTest("flag", $List(parts, 2)) = ""
		If '$$$AssertStatusOK(##class(%DeepSee.Utils).%BuildCube(kpi, 0, 0), "the cube builds with two parts marked") Quit
		Set definition = {"name": (kpi), "type": "DeepSee", "baseObject": "Product", "status": "Active", "issueKpi": true,
			"deepseeKpiSpec": {"namespace": "SC", "cube": (kpi), "kpiMeasure": "%COUNT", "valueType": "raw",
				"kpiConditions": ["[flag].[H1].[value].&[1]"]}}
		Do ##class(Contrast.Product.Kpi).PostDefinition(definition, ..#CID, .httpStatus, .message)
		If '$$$AssertEquals(httpStatus, 200, "the test's KPI posts (" _ message _ ")") Quit
		Do $$$AssertTrue(##class(Contrast.Product.Kpi).IsPosted(kpi), "posted after the test posts it")

		Do ..Forced(kpi, "after a set", "2 2 0 0")
		Do ..Forced(kpi, "after a second force", "2 0 2 0")
		Kill ^IRIS.Temp.ContrastKpiTest("flag", $List(parts, 1))
		If '$$$AssertStatusOK(##class(%DeepSee.Utils).%BuildCube(kpi, 0, 0), "the cube builds with one part cleared") Quit
		Do ..Forced(kpi, "after a clear", "1 0 1 1")

		Do $$$AssertStatusOK(##class(Contrast.Product.Kpi).ForceIssueCheck("ContrastNoSuchKpi", ..#CID, .httpStatus, .message, .answer), "a KPI that is not defined still answers")
		Do $$$AssertEquals(httpStatus, 400, "a KPI that is not defined answers 400")
		Do $$$AssertEquals(answer, "", "and gives no counts")
		Do $$$AssertEquals($Extract(message, 1, 4), "400 ", "its message starts with the status")
	} Catch ex {
		Do $$$AssertStatusOK(ex.AsStatus(), "the forced check test ran to its end")
	}
	Do ..RemoveForced()
	Do $$$AssertNotTrue(##class(Contrast.Product.Kpi).IsPosted(kpi), "not posted after the test removes it")
}

/// Inside a transaction, and then with the product's base set to a port where nothing listens: the forced check gives
/// an error status, status 0, its message and no counts, and the KPI reads as not posted. The values are taken first
/// and asserted after the rollback, so the test's own records are not rolled back with them.
Method NoCall(kpi As %String)
{
	TStart
	Set sc = ##class(Contrast.Product.Kpi).ForceIssueCheck(kpi, ..#CID, .httpStatus, .message, .answer)
	Set posted = ##class(Contrast.Product.Kpi).IsPosted(kpi)
	TRollback
	Do $$$AssertStatusNotOK(sc, "inside a transaction the forced check is an error")
	Do $$$AssertEquals(httpStatus, 0, "inside a transaction nothing is sent: status 0")
	Do $$$AssertEquals(message, "0 no call made: a product call never runs inside a transaction", "and the message says so")
	Do $$$AssertEquals(answer, "", "and gives no counts")
	Do $$$AssertNotTrue(posted, "inside a transaction the KPI reads as not posted")

	Set name = "CONTRAST_PRODUCT_API_BASE", had = $Data(^Contrast.Config("setting", name), was) # 2
	Set ^Contrast.Config("setting", name) = "http://127.0.0.1:1/api/SC"
	Try {
		Set sc = ##class(Contrast.Product.Kpi).ForceIssueCheck(kpi, ..#CID, .httpStatus, .message, .answer)
		Set posted = ##class(Contrast.Product.Kpi).IsPosted(kpi)
		Set readSc = ##class(Contrast.Product.Kpi).ReadDefinition(kpi, ..#CID, .readStatus, .readMessage, .definition)
	} Catch ex {
		Set sc = ex.AsStatus(), readSc = sc
	}
	If had { Set ^Contrast.Config("setting", name) = was } Else { Kill ^Contrast.Config("setting", name) }
	Do $$$AssertStatusNotOK(sc, "with no product answering the forced check is an error")
	Do $$$AssertEquals(httpStatus, 0, "with no product answering: status 0")
	Do $$$AssertEquals(message, "0 the product did not answer: could not connect", "and the message says it could not connect")
	Do $$$AssertEquals(answer, "", "and gives no counts")
	Do $$$AssertNotTrue(posted, "with no product answering the KPI reads as not posted")
	Do $$$AssertStatusNotOK(readSc, "with no product answering the read of a definition is an error")
	Do $$$AssertEquals($Get(readStatus), 0, "with status 0")
}

/// The forced check on the real decision KPI and its late cube, through the credential, with no grant made by the
/// test: the install lets the product's API user read both late cubes' listings, and stage code's check holds. Any
/// issue the check raises, and the KPI when the test posted it, are removed again.
Method TestForceRealCube()
{
	Set kpi = "ContrastDecisionRequired", cube = "ContrastDecisionProduct"
	Set tables = ##class(Contrast.Stage.Code).ListingTables()
	For i = 1:1:$ListLength(tables) {
		Do $$$AssertTrue($SYSTEM.SQL.Security.CheckPrivilege("contrast_service", 1, $List(tables, i), "s", "SC"), "the install lets contrast_service read " _ $List(tables, i))
	}
	Do $$$AssertStatusOK(##class(Contrast.Stage.Code).Verify(.detail), "stage code verifies (" _ detail _ ")")
	Set held = ##class(Contrast.Product.Kpi).IsPosted(kpi), before = ..IssueIds(kpi)
	Try {
		If 'held {
			Do $$$AssertStatusOK(##class(Contrast.Product.Kpi).PostFile(kpi, ..#CID, .outcome, .postDetail), kpi _ " posts from its file (" _ $Get(postDetail) _ ")")
		}
		If ##class(%DeepSee.Utils).%GetCubeFactCount(cube) = 0 {
			Do $$$LogMessage(cube _ " has no facts yet: the test builds it")
			Do $$$AssertStatusOK(##class(%DeepSee.Utils).%BuildCube(cube, 0, 0), cube _ " builds")
		}
		Do $$$AssertStatusOK(##class(Contrast.Product.Kpi).ForceIssueCheck(kpi, ..#CID, .httpStatus, .message, .answer), "the forced check on " _ kpi)
		Do $$$AssertTrue((httpStatus >= 200) && (httpStatus < 300), "the forced check on the real cube answers 2xx (" _ httpStatus _ " " _ message _ ")")
		If $$$AssertTrue($IsObject(answer), "and gives its counts") {
			Do $$$LogMessage("counts: " _ answer.%ToJSON())
		}
	} Catch ex {
		Do $$$AssertStatusOK(ex.AsStatus(), "the forced check on the real cube ran to its end")
	}
	Do ..RemoveNewIssues(kpi, before)
	If 'held {
		Do ##class(Contrast.Product.Kpi).DeleteDefinition(kpi, ..#CID, .httpStatus, .message)
		Do $$$AssertEquals(httpStatus, 200, kpi _ ", posted by this test, is removed again")
	}
}

/// The two issue KPIs are named once, by the parameters <code>DECISIONKPI</code> and <code>DAMPKPI</code>, and
/// <method>All</method> lists them last, in that order.
Method TestIssueKpiNames()
{
	Set all = ##class(Contrast.Product.Kpi).All()
	Do $$$AssertEquals(##class(Contrast.Product.Kpi).#DECISIONKPI, "ContrastDecisionRequired", "the decision KPI's name")
	Do $$$AssertEquals(##class(Contrast.Product.Kpi).#DAMPKPI, "ContrastDampSpell", "the damp spell KPI's name")
	Do $$$AssertEquals($List(all, $ListLength(all) - 1), ##class(Contrast.Product.Kpi).#DECISIONKPI, "the decision KPI is the last but one")
	Do $$$AssertEquals($List(all, $ListLength(all)), ##class(Contrast.Product.Kpi).#DAMPKPI, "the damp spell KPI is the last")
}

/// The removal on the product: a value KPI of the test's own, posted from a copy of one of our files under another
/// name, is removed, and the read by name after the removal no longer finds it; a second removal finds nothing and
/// still reads it as removed; a removal of a name the product never held is the same. The removal's answer for a name
/// the product does not hold, as the product words it, is the message. Each call's line carries the test's
/// correlation id, the read of <method>IsPosted</method> too.
Method TestRemove()
{
	Set kpi = ..#REMOVEKPI, cid = ..#REMOVECID
	Set mark = ..LogMark()
	Try {
		If '$$$AssertStatusOK(##class(Contrast.Product.Kpi).FileDefinition("ContrastSupplierOnTimeRequested", .definition), "a file of ours to copy") Quit
		Do definition.%Set("name", kpi)
		Do ##class(Contrast.Product.Kpi).PostDefinition(definition, cid, .httpStatus, .message)
		If '$$$AssertEquals(httpStatus, 200, "the test's KPI posts (" _ message _ ")") Quit
		Do $$$AssertTrue(##class(Contrast.Product.Kpi).IsPosted(kpi, cid), "posted before its removal")

		Do $$$AssertStatusOK(##class(Contrast.Product.Kpi).Remove(kpi, cid, .httpStatus, .message, .removed), "the removal answers")
		Do $$$AssertTrue(removed, "the KPI is removed")
		Do $$$AssertEquals(httpStatus, 404, "the read after the removal answers 404")
		Do $$$AssertEquals(message, "", "and no message")
		Do $$$AssertNotTrue(##class(Contrast.Product.Kpi).IsPosted(kpi, cid), "not posted after its removal")
		Do ##class(Contrast.Product.Kpi).PostedNames(cid, .httpStatus, .message, .names)
		Do $$$AssertNotTrue($ListFind(names, kpi), "the product's list no longer holds it")

		Do $$$AssertStatusOK(##class(Contrast.Product.Kpi).Remove(kpi, cid, .httpStatus, .message, .removed), "a second removal answers")
		Do $$$AssertTrue(removed, "and reads it as removed")
		Do $$$AssertStatusOK(##class(Contrast.Product.Kpi).Remove("ContrastNoSuchKpi", cid, .httpStatus, .message, .removed), "the removal of a name never held answers")
		Do $$$AssertTrue(removed, "and reads it as removed")

		Do ##class(Contrast.Product.Kpi).DeleteDefinition("ContrastNoSuchKpi", cid, .httpStatus, .message)
		Do $$$AssertEquals(httpStatus, 404, "the removal of a name never held answers 404")
		Do $$$AssertEquals(message, "404 No Kpi with given name", "its message is the status and the product's words")
	} Catch ex {
		Do $$$AssertStatusOK(ex.AsStatus(), "the removal test ran to its end")
	}
	Do:##class(Contrast.Product.Kpi).IsPosted(kpi) ##class(Contrast.Product.Kpi).DeleteDefinition(kpi, ..#CID, .httpStatus, .message)
	Set lines = ..CallLines(mark, cid)
	Do $$$AssertTrue($ListLength(lines) >= 10, "every call of the test wrote its line with the test's correlation id (" _ $ListLength(lines) _ ")")
	Set reads = 0
	For i = 1:1:$ListLength(lines) {
		Set:$List(lines, i)?1"GET "1.E1"/scbi/v1/kpi/definitions/"1.E reads = reads + 1
	}
	Do $$$AssertTrue(reads >= 4, "the reads by name, those of IsPosted among them, carry it (" _ reads _ ")")
}

/// What a removal came to, for each pair of answers: removed only when the read after it answers 404, whatever the
/// removal answered among a 2xx and a 404; a definition that still reads is kept, not removed; a removal answered with
/// anything else is refused, before any read; a read that answers anything else leaves it unknown.
Method TestOutcome()
{
	Set k = "Contrast.Product.Kpi"
	Do $$$AssertEquals($ClassMethod(k, "Outcome", 200, 404), "removed", "200 then a read of 404 is removed")
	Do $$$AssertEquals($ClassMethod(k, "Outcome", 204, 404), "removed", "204 then 404 is removed")
	Do $$$AssertEquals($ClassMethod(k, "Outcome", 404, 404), "removed", "404 then 404 is removed: the product held no such name")
	Do $$$AssertEquals($ClassMethod(k, "Outcome", 200, 200), "kept", "200 then a read of 200 is kept: it still reads")
	Do $$$AssertEquals($ClassMethod(k, "Outcome", 404, 200), "kept", "404 then 200 is kept")
	Do $$$AssertEquals($ClassMethod(k, "Outcome", 200, 500), "unread", "200 then a read of 500 is not known")
	Do $$$AssertEquals($ClassMethod(k, "Outcome", 200, ""), "unread", "200 with no read made is not known")
	For status = 400, 403, 409, 500, 503 {
		Do $$$AssertEquals($ClassMethod(k, "Outcome", status, 404), "refused", "a removal answered " _ status _ " is refused")
		Do $$$AssertEquals($ClassMethod(k, "Outcome", status, ""), "refused", "before any read")
	}
}

/// The message of an answer that is not 2xx is composed as <method>Contrast.Product.Issues.Message</method> composes
/// it: the answer's <code>Message</code>, or, when that is empty, its first error. The forced check of a KPI that is
/// not defined is the product's own answer of that kind: the KPI call's message equals the issue calls' composition
/// of the same answer, sent again by the test itself, and the KPI calls compose no message of their own.
Method TestMessage()
{
	Do ##class(Contrast.Product.Kpi).ForceIssueCheck("ContrastNoSuchKpi", ..#CID, .httpStatus, .message, .answer)
	Do $$$AssertEquals(httpStatus, 400, "the forced check of a KPI that is not defined answers 400")
	Do $$$AssertTrue($Length(message) > 4, "its message holds the product's words: " _ message)
	Set status = ..Product("POST", "scbi/v1/kpiissues", {"kpi": "ContrastNoSuchKpi"}, .raw)
	Do $$$AssertEquals(status, 400, "the test's own call gets the same answer")
	Do $$$AssertEquals(message, ##class(Contrast.Product.Issues).Message(status, raw), "the KPI call's message is the issue calls' composition of that answer")
	Set code = ##class(%Dictionary.MethodDefinition).%OpenId("Contrast.Product.Kpi||Call").Implementation
	Set text = ""
	Do code.Rewind()
	While 'code.AtEnd { Set text = text _ code.ReadLine() _ $Char(10) }
	Do $$$AssertTrue(text [ "##class(Contrast.Product.Issues).Message(httpStatus, answer)", "the KPI calls compose every refused answer's message through the issue calls")
	Do $$$AssertNotTrue(text [ "%Get(""Message"")", "and read no Message of their own")
	Do $$$AssertEquals(##class(Contrast.Product.Issues).Message(400, {"Message": "", "errors": [{"error": "first"}, {"error": "second"}]}), "400 first", "an empty Message gives the first error")
	Do $$$AssertEquals(##class(Contrast.Product.Issues).Message(404, {"Message": "No Kpi with given name"}), "404 No Kpi with given name", "a Message is taken as it is")
}

/// The id of the newest line of the event log, so a test reads only the lines written after it.
ClassMethod LogMark() As %Integer
{
	Set rs = ##class(%SQL.Statement).%ExecDirect(, "SELECT MAX(ID) AS m FROM Ens_Util.Log")
	Quit:'rs.%Next() 0
	Quit +rs.%Get("m")
}

/// The details of the <code>product_call</code> lines written after <var>mark</var> with correlation id <var>cid</var>.
ClassMethod CallLines(mark As %Integer, cid As %String) As %List
{
	Set out = ""
	Set rs = ##class(%SQL.Statement).%ExecDirect(, "SELECT Text FROM Ens_Util.Log WHERE ID > ? ORDER BY ID", mark)
	While rs.%Next() {
		Try {
			Set line = {}.%FromJSON(rs.%GetData(1))
		} Catch {
			Set line = ""
		}
		Continue:'$IsObject(line)
		If (line.cid = cid) && (line.event = "product_call") Set out = out _ $ListBuild(line.detail)
	}
	Quit out
}

/// The uids of the product's issues raised by KPI <var>kpi</var>.
ClassMethod IssueIds(kpi As %String) As %List
{
	Set ids = ""
	Set status = ..Product("GET", "scdata/v1/issues?triggerObjectId=" _ kpi, "", .issues)
	If (status = 200) && $IsObject(issues) && issues.%IsA("%DynamicArray") {
		Set iter = issues.%GetIterator()
		While iter.%GetNext(, .issue) { Set ids = ids _ $ListBuild(issue.uid) }
	}
	Quit ids
}

/// Removes the product's issues raised by KPI <var>kpi</var> that are not in <var>before</var>, and asserts that the
/// issues left are those of <var>before</var>.
Method RemoveNewIssues(kpi As %String, before As %List)
{
	Set ids = ..IssueIds(kpi)
	For i = 1:1:$ListLength(ids) {
		Set uid = $List(ids, i)
		Continue:$ListFind(before, uid)
		Do $$$AssertEquals(..Product("DELETE", "scdata/v1/issues/" _ $ZConvert(uid, "O", "URL"), ""), 200, "the issue " _ uid _ " raised while the test held " _ kpi _ " is removed")
	}
	Do $$$AssertEquals(..Sorted(..IssueIds(kpi)), ..Sorted(before), "the issues of " _ kpi _ " are those before the test")
}

/// Forces the check for <var>kpi</var> and asserts its four counts, given as
/// "<code>total new exist closed</code>".
Method Forced(kpi As %String, when As %String, want As %String)
{
	Do $$$AssertStatusOK(##class(Contrast.Product.Kpi).ForceIssueCheck(kpi, ..#CID, .httpStatus, .message, .answer), "the forced check " _ when)
	If '$$$AssertTrue((httpStatus >= 200) && (httpStatus < 300), "the forced check " _ when _ " answers 2xx (" _ httpStatus _ ")") Quit
	If '$$$AssertTrue($IsObject(answer), "the forced check " _ when _ " gives its counts") Quit
	Set got = answer.totalImpactedRecords _ " " _ answer.newIssue _ " " _ answer.existIssue _ " " _ answer.closedIssue
	Do $$$AssertEquals(got, want, "total, new, existing and closed " _ when)
	Do $$$AssertEquals(..Keys(answer), "totalImpactedRecords,newIssue,existIssue,closedIssue", "the answer holds the four counts only")
}

/// Compiles the forced check test's cube: one fact per product, its level <code>flag</code> 1 for a part marked in
/// <code>^IRIS.Temp.ContrastKpiTest("flag")</code>, with the listing every issue KPI's cube needs, and grants the
/// signed-in user <code>SELECT</code> on that listing's table, as the install does for the two late cubes only: this
/// cube is the test's own. <method>TestForceRealCube</method> grants nothing.
ClassMethod ForceCube() As %Status
{
	Set sc = ..Cube(..#FORCECUBECLASS, "SC.Data.Product", $ListBuild(
		"<cube xmlns=""http://www.intersystems.com/deepsee"" name=""" _ ..#FORCEKPI _ """ sourceClass=""SC.Data.Product"" countMeasureName=""%COUNT"" defaultListing=""Default"">",
		"  <dimension name=""flag"" hasAll=""false"">",
		"    <hierarchy name=""H1"">",
		"      <level name=""value"" sourceExpression=""$Data(^IRIS.Temp.ContrastKpiTest(&quot;flag&quot;,%source.uid))#2""/>",
		"    </hierarchy>",
		"  </dimension>",
		"  <listing name=""Default"" fieldList=""uid,name""/>",
		"</cube>"))
	Quit:$$$ISERR(sc) sc
	Set credential = ##class(Ens.Config.Credentials).%OpenId("ContrastProductAPI")
	Quit:'$IsObject(credential) $$$ERROR($$$GeneralError, "The credential ContrastProductAPI is missing.")
	Set table = $Translate(..#FORCECUBECLASS, ".", "_") _ ".Listing"
	Set result = ##class(%SQL.Statement).%ExecDirect(, "GRANT SELECT ON " _ table _ " TO " _ credential.Username)
	Quit:result.%SQLCODE<0 $$$ERROR($$$GeneralError, "GRANT SELECT ON " _ table _ " failed: SQLCODE " _ result.%SQLCODE)
	Quit $$$OK
}

/// Compiles cube class <var>class</var> over <var>source</var> from the XML lines of <var>lines</var>.
ClassMethod Cube(class As %String, source As %String, lines As %List) As %Status
{
	If ##class(%Dictionary.ClassDefinition).%ExistsId(class) Do $System.OBJ.Delete(class, "-d")
	Set def = ##class(%Dictionary.ClassDefinition).%New(class)
	Set def.Super = "%DeepSee.CubeDefinition", def.ProcedureBlock = 1, def.DependsOn = source
	Set def.Description = "A cube compiled by Contrast.Test.Kpi for one of its tests."
	Set xdata = ##class(%Dictionary.XDataDefinition).%New()
	Set xdata.Name = "Cube", xdata.XMLNamespace = "http://www.intersystems.com/deepsee"
	For i = 1:1:$ListLength(lines) {
		Do xdata.Data.WriteLine($List(lines, i))
	}
	Do def.XDatas.Insert(xdata)
	Set sc = def.%Save()
	Quit:$$$ISERR(sc) sc
	Quit $System.OBJ.Compile(class, "ck-d")
}

/// Two part uids, the last two by uid.
ClassMethod TwoParts() As %List
{
	Set parts = ""
	Set result = ##class(%SQL.Statement).%ExecDirect(, "SELECT TOP 2 uid FROM SC_Data.Product ORDER BY uid DESC")
	While result.%Next() { Set parts = parts _ $ListBuild(result.%Get("uid")) }
	Quit parts
}

/// Removes what the forced check test made: the product's issues for its KPI, the KPI, the cube and the marks.
Method RemoveForced()
{
	Set kpi = ..#FORCEKPI
	Kill ^IRIS.Temp.ContrastKpiTest
	If ##class(%Dictionary.CompiledClass).%ExistsId(..#FORCECUBECLASS) {
		Do ##class(%DeepSee.Utils).%BuildCube(kpi, 0, 0)
		Do:##class(Contrast.Product.Kpi).IsPosted(kpi) ##class(Contrast.Product.Kpi).ForceIssueCheck(kpi, ..#CID, .httpStatus, .message, .answer)
	}
	Set status = ..Product("GET", "scdata/v1/issues?triggerObjectId=" _ kpi, "", .issues)
	If (status = 200) && $IsObject(issues) && issues.%IsA("%DynamicArray") {
		Set iter = issues.%GetIterator()
		While iter.%GetNext(, .issue) {
			Do $$$AssertEquals(..Product("DELETE", "scdata/v1/issues/" _ $ZConvert(issue.uid, "O", "URL"), ""), 200, "the test's issue " _ issue.uid _ " is removed")
		}
	}
	Do:##class(Contrast.Product.Kpi).IsPosted(kpi) ##class(Contrast.Product.Kpi).DeleteDefinition(kpi, ..#CID, .httpStatus, .message)
	If ##class(%Dictionary.ClassDefinition).%ExistsId(..#FORCECUBECLASS) {
		Do ##class(%DeepSee.Utils).%KillCube(kpi)
		Do $System.OBJ.Delete(..#FORCECUBECLASS, "-d")
	}
}

/// The seven definitions written out in XData <code>Definitions</code>, in posting order.
ClassMethod Definitions() As %DynamicArray
{
	Set xdata = ##class(%Dictionary.CompiledXData).%OpenId($classname() _ "||Definitions")
	Do xdata.Data.Rewind()
	Quit ##class(%DynamicArray).%FromJSON(xdata.Data)
}

/// The names of <var>definitions</var>, in order, joined by commas.
ClassMethod Names(definitions As %DynamicArray) As %String
{
	Set names = "", iter = definitions.%GetIterator()
	While iter.%GetNext(, .one) { Set names = names _ $Select(names = "": "", 1: ",") _ one.name }
	Quit names
}

/// The <code>uid</code> of the one supplier named <var>name</var>, or "" when none or more than one is.
ClassMethod SupplierId(name As %String) As %String
{
	Set result = ##class(%SQL.Statement).%ExecDirect(, "SELECT uid FROM SC_Data.Supplier WHERE name = ?", name)
	Set id = "", found = 0
	While result.%Next() { Set id = result.%Get("uid"), found = found + 1 }
	Quit $Select(found = 1: id, 1: "")
}

/// " (at <var>field</var>)", or "" when <var>field</var> is empty.
ClassMethod At(field As %String) As %String
{
	Quit $Select(field = "": "", 1: " (at " _ field _ ")")
}

/// The names of <var>list</var>, sorted, each followed by a comma.
ClassMethod Sorted(list As %List) As %String
{
	For i = 1:1:$ListLength(list) { Set sorted($List(list, i)) = $Get(sorted($List(list, i))) + 1 }
	Set names = "", name = ""
	For {
		Set name = $Order(sorted(name))
		Quit:name=""
		For i = 1:1:sorted(name) { Set names = names _ name _ "," }
	}
	Quit names
}

/// How many times <var>name</var> is in <var>list</var>.
ClassMethod Count(list As %List, name As %String) As %Integer
{
	Set n = 0
	For i = 1:1:$ListLength(list) { Set:$List(list, i)=name n = n + 1 }
	Quit n
}

/// The two route switches as stored now: for each, whether it is stored and its value.
ClassMethod Settings() As %List
{
	Set out = ""
	For name = "CONTRAST_ISSUE_ROUTE", "CONTRAST_HUMIDITY_ROUTE" {
		Set out = out _ $ListBuild($ListBuild(name, $Data(^Contrast.Config("setting", name)) # 2, $Get(^Contrast.Config("setting", name))))
	}
	Quit out
}

/// Puts the two route switches back as <method>Settings</method> read them.
ClassMethod Restore(saved As %List)
{
	For i = 1:1:$ListLength(saved) {
		Set entry = $List(saved, i), name = $List(entry, 1)
		If $List(entry, 2) {
			Set ^Contrast.Config("setting", name) = $List(entry, 3)
		} Else {
			Kill ^Contrast.Config("setting", name)
		}
	}
}

/// The value in force of setting <var>name</var>.
ClassMethod Setting(name As %String) As %String
{
	Quit ##class(Contrast.Setup).Setting(name)
}

/// The keys of <var>object</var>, in order, joined by commas.
ClassMethod Keys(object As %DynamicObject) As %String
{
	Set keys = "", iter = object.%GetIterator()
	While iter.%GetNext(.key) { Set keys = keys _ $Select(keys = "": "", 1: ",") _ key }
	Quit keys
}

/// One call of the test's own to the product's issue API, with the same base and credential as the application's
/// calls; returns the HTTP status (0 when no answer came) and the JSON answer in <var>answer</var>.
ClassMethod Product(method As %String, path As %String, payload As %DynamicObject, Output answer) As %Integer
{
	Set answer = ""
	Set base = ##class(Contrast.Setup).Setting("CONTRAST_PRODUCT_API_BASE")
	Set rest = $Piece(base, "://", 2, *), hostPort = $Piece(rest, "/"), basePath = "/" _ $Piece(rest, "/", 2, *)
	Set:$Extract(basePath, *)="/" basePath = $Extract(basePath, 1, *-1)
	Set credential = ##class(Ens.Config.Credentials).%OpenId("ContrastProductAPI")
	Quit:'$IsObject(credential) 0
	Set request = ##class(%Net.HttpRequest).%New()
	Set request.Server = $Piece(hostPort, ":"), request.Port = $Select($Piece(hostPort, ":", 2) '= "": $Piece(hostPort, ":", 2), 1: 80)
	Set request.Username = credential.Username, request.Password = credential.Password, request.Timeout = 15
	Do request.SetHeader("Accept", "application/json")
	If $IsObject(payload) {
		Set request.ContentType = "application/json"
		Do request.EntityBody.Write(payload.%ToJSON())
	}
	Quit:$$$ISERR(request.Send(method, basePath _ "/" _ path)) 0
	Try {
		Set data = request.HttpResponse.Data
		If $IsObject(data) && (data.Size > 0) { Do data.Rewind() Set answer = {}.%FromJSON(data) }
	} Catch {
		Set answer = ""
	}
	Quit request.HttpResponse.StatusCode
}

ClassMethod Reference(name As %String) As %DynamicObject
{
	If '##class(%File).Exists(..#REFERENCE_name) Quit ""
	Set stream = ##class(%Stream.FileCharacter).%New()
	Set stream.TranslateTable = "UTF8"
	Do stream.LinkToFile(..#REFERENCE_name)
	Quit ##class(%DynamicObject).%FromJSON(stream)
}

/// The seven KPI definitions as the install's KPI table gives them, in posting order: what each file in
/// <code>config/kpi/</code> must hold, field for field, written out here apart from the files so a changed file is
/// found.
XData Definitions [ MimeType = application/json ]
{
[
  {"name": "ContrastSupplierOnTimeRequested", "type": "DeepSee", "baseObject": "SupplyShipment", "status": "Active", "issueKpi": false,
   "deepseeKpiSpec": {"namespace": "SC", "cube": "SupplyShipmentCube", "kpiMeasure": "%COUNT", "valueType": "percentage",
    "kpiConditions": ["[status].[H1].[status].&[Delivered]",
     "{[actualVsRequestedDelivery].[H1].[status].&[Early],[actualVsRequestedDelivery].[H1].[status].&[OnTime]}"],
    "baseConditions": ["[status].[H1].[status].&[Delivered]"],
    "kpiDimensions": [{"name": "supplier", "label": "Supplier", "cubeDimension": "[supplier].[H1].[name]"}]}},
  {"name": "ContrastSupplierOnTimeCommitted", "type": "DeepSee", "baseObject": "SupplyShipment", "status": "Active", "issueKpi": false,
   "deepseeKpiSpec": {"namespace": "SC", "cube": "SupplyShipmentCube", "kpiMeasure": "%COUNT", "valueType": "percentage",
    "kpiConditions": ["[status].[H1].[status].&[Delivered]",
     "{[actualVsCommittedDelivery].[H1].[status].&[Early],[actualVsCommittedDelivery].[H1].[status].&[OnTime]}"],
    "baseConditions": ["[status].[H1].[status].&[Delivered]"],
    "kpiDimensions": [{"name": "supplier", "label": "Supplier", "cubeDimension": "[supplier].[H1].[name]"}]}},
  {"name": "ContrastPartsShort", "type": "DeepSee", "baseObject": "Product", "status": "Active", "issueKpi": false,
   "deepseeKpiSpec": {"namespace": "SC", "cube": "ContrastShortage", "kpiMeasure": "%COUNT", "valueType": "raw",
    "kpiConditions": ["[workspace].[H1].[id].&[base]", "[current].[H1].[value].&[1]", "[isOpen].[H1].[value].&[1]"]}},
  {"name": "ContrastStockInsideWindow", "type": "DeepSee", "baseObject": "ProductInventory", "status": "Active", "issueKpi": false,
   "deepseeKpiSpec": {"namespace": "SC", "cube": "ContrastLotEligibility", "kpiMeasure": "units", "valueType": "raw",
    "kpiConditions": ["[band].[H1].[band].&[inside_window]"]}},
  {"name": "ContrastDampHours", "type": "DeepSee", "baseObject": "Location", "status": "Active", "issueKpi": false,
   "deepseeKpiSpec": {"namespace": "SC", "cube": "ContrastExposure", "kpiMeasure": "hours", "valueType": "raw",
    "kpiConditions": ["[isNewest].[H1].[value].&[1]"]}},
  {"name": "ContrastDecisionRequired", "type": "DeepSee", "baseObject": "Product", "status": "Active", "issueKpi": true,
   "analysisService": "Contrast.BP.ShortageAnalysis",
   "deepseeKpiSpec": {"namespace": "SC", "cube": "ContrastDecisionProduct", "kpiMeasure": "%COUNT", "valueType": "raw",
    "kpiConditions": ["[contrastDecisionRequired].[H1].[value].&[1]"]}},
  {"name": "ContrastDampSpell", "type": "DeepSee", "baseObject": "Location", "status": "Active", "issueKpi": true,
   "analysisService": "Contrast.BP.HumidityAnalysis",
   "deepseeKpiSpec": {"namespace": "SC", "cube": "ContrastHumidityLocation", "kpiMeasure": "%COUNT", "valueType": "raw",
    "kpiConditions": ["[contrastHumidityAlert].[H1].[value].&[1]"]}}
]
}

}
