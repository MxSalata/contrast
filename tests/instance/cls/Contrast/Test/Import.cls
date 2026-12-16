/// <p><b>In short.</b> Proves stage <code>data</code> on an instance: the load and its row counts, the checksums, the
/// check report, no second load after a restart, the refusal of tables that hold rows and the files fetched on the
/// package manager's route. <code>scripts/checks/run.sh</code> runs each test method on the fixture its row of the id
/// table names. It never asserts a figure that is not the snapshot's, as the acceptance checks give it.</p>
/// Instance tests of stage <code>data</code>: the load and its row counts, the checksums, the check report, no second
/// load after a restart, the refusal of tables that already hold rows, the load made again when the first leaves a
/// table short, and the data files fetched on the package manager's route. Each method runs on the fixture its
/// acceptance check names; the figures below are the snapshot's, written here as the acceptance checks give them.
Class Contrast.Test.Import Extends %UnitTest.TestCase
{

/// The 17 target tables of <code>SC_Data</code> with their row counts after the load, in the files' order.
Parameter COUNTS = "Location:17,Carrier:3,Product:24,Customer:10,Supplier:6,InventoryThreshold:24,ProductInventory:120,SalesOrder:3620,SalesOrderLine:7161,SalesShipment:4204,SalesShipmentLine:6625,PurchaseOrder:1510,PurchaseOrderLine:2974,SupplyShipment:1777,SupplyShipmentLine:2786,DemandPlan:38,BOM:39";

/// The 17 files, in the same order as <parameter>COUNTS</parameter>.
Parameter FILES = "locations.csv,carriers.csv,products.csv,customers.csv,suppliers.csv,inventoryThresholds.csv,productInventory.csv,salesOrders.csv,salesOrderLines.csv,salesShipments.csv,salesShipmentLines.csv,purchaseOrders.csv,purchaseOrderLines.csv,supplyShipments.csv,supplyShipmentLines.csv,demandPlan.csv,BOM.csv";

/// The sentence that refuses tables already holding rows starts with this, and ends with the way out of the route in
/// use: <parameter>REFUSALEND</parameter> on the package manager's route, <parameter>REFUSALENDDOCKER</parameter> on
/// the Docker route.
Parameter REFUSALSTART = "the product's tables already hold data, so nothing was loaded: ";

Parameter REFUSALEND = "install with -Dload=0 to use it, or install on a fresh instance";

Parameter REFUSALENDDOCKER = "set CONTRAST_LOAD_DATA=0 in .env to use it, or run docker compose down -v, which removes the data";

/// AC-1.1: stage <code>data</code> is done, and every one of the 17 tables holds the snapshot's rows: 16 loaded by the
/// product's loader, the BOM's 39 by ours.
Method TestRowCounts()
{
	Set row = ##class(Contrast.Data.InstallStage).KeyIdxOpen("data")
	If '$$$AssertTrue($IsObject(row), "stage data has a record") Quit
	Do $$$AssertEquals(row.state, "done", "stage data is done")
	Do ..Counted(.counts)
	For i = 1:1:$Length(..#COUNTS, ",") {
		Set pair = $Piece(..#COUNTS, ",", i), table = $Piece(pair, ":", 1)
		Do $$$AssertEquals($Get(counts(table)), $Piece(pair, ":", 2), "SC_Data."_table_" holds "_$Piece(pair, ":", 2)_" rows")
	}
}

/// AC-2: on a clean start every SHA-256 matches <code>SHA256SUMS</code> and readiness check <code>data</code>, called
/// directly, passes with the 17 counts. On the copy with one byte of <code>salesOrders.csv</code> changed: stage
/// <code>data</code> failed naming that file, no row loaded in any of the 17 tables, check <code>data</code> failing, and
/// <code>/health/ready</code> answering 503 <code>not_ready</code> with check <code>data</code> failing.
Method TestChecksums()
{
	Set folder = ##class(Contrast.Stage.Data).Folder()
	Set sc = ..Sums(folder, .expected)
	If '$$$AssertStatusOK(sc, "SHA256SUMS is read from the dataset folder") Quit
	Set differ = "", matched = 0
	For i = 1:1:$Length(..#FILES, ",") {
		Set file = $Piece(..#FILES, ",", i)
		Set sha = ..Sha(folder_file)
		If '$$$AssertTrue($Get(expected(file)) ? 64(1N,1"a",1"b",1"c",1"d",1"e",1"f"), "SHA256SUMS has a line for "_file) Continue
		If sha = expected(file) { Set matched = matched + 1 } Else { Set differ = differ_$ListBuild(file) }
	}
	Set ok = ##class(Contrast.Stage.Data).Ready(.detail, .figures)
	Do ..Counted(.counts)
	If differ = "" {
		Do $$$AssertEquals(matched, 17, "every SHA-256 in the dataset folder matches: "_matched_" of 17")
		Do $$$AssertTrue(ok, "check data passes when called directly: "_detail)
		For i = 1:1:$Length(..#COUNTS, ",") {
			Set pair = $Piece(..#COUNTS, ",", i), table = $Piece(pair, ":", 1)
			Do $$$AssertEquals($Select($IsObject(figures): figures.%Get(table), 1: ""), $Piece(pair, ":", 2), "figures name "_table_" with its count")
		}
		Quit
	}
	Do $$$AssertEquals($ListToString(differ), "salesOrders.csv", "the changed copy differs in salesOrders.csv only")
	Set row = ##class(Contrast.Data.InstallStage).KeyIdxOpen("data")
	If $$$AssertTrue($IsObject(row), "stage data has a record") {
		Do $$$AssertEquals(row.state, "failed", "stage data failed")
		Set text = $Select($IsObject(row.detail): row.detail.Read(2000), 1: "")
		Do $$$AssertTrue(text [ "salesOrders.csv", "the stage's detail names salesOrders.csv: "_text)
	}
	For i = 1:1:$Length(..#COUNTS, ",") {
		Set table = $Piece($Piece(..#COUNTS, ",", i), ":", 1)
		Do $$$AssertEquals($Get(counts(table)), 0, "no row loaded in SC_Data."_table)
	}
	Do $$$AssertNotTrue(ok, "check data fails: "_detail)
	Set sc = ..Get("/health/ready", .status, .body)
	If $$$AssertStatusOK(sc, "GET /health/ready answers") {
		Do $$$AssertEquals(status, 503, "GET /health/ready answers 503")
		Do $$$AssertEquals(body.state, "not_ready", "its state is not_ready")
		Do $$$AssertEquals(..CheckState(body, "data"), "fail", "its check data fails")
	}
}

/// AC-3.1: the check report read from stage <code>data</code>'s detail holds every check with its severity, expected
/// value and actual value as the snapshot gives them, the named examples, no failed error check, and the snapshot
/// matched; its shape is the report of the import report route, field for field.
Method TestCheckReport()
{
	Set row = ##class(Contrast.Data.InstallStage).KeyIdxOpen("data")
	If '$$$AssertTrue($IsObject(row) && $IsObject(row.detail) && (row.detail.Size > 0), "stage data has a detail") Quit
	Do row.detail.Rewind()
	Set report = {}.%FromJSON(row.detail)
	Set sc = ##class(Contrast.Stage.Data).Report(.routed)
	Do $$$AssertStatusOK(sc, "the report is readable for the import report route")
	Do $$$AssertEquals($Select($IsObject($Get(routed)): routed.%ToJSON(), 1: ""), report.%ToJSON(), "the route's report is the stored detail")

	// The shape, by hand: no field the report does not define, every field it defines, each of its type.
	Do $$$AssertEquals(..Keys(report), "checks,errors,files,loadedAt,mode,snapshotId,snapshotMatch", "the report has exactly its seven fields")
	Do $$$AssertEquals(report.snapshotId, "crunchco-2026-12-11", "snapshotId")
	Do $$$AssertEquals(report.mode, "loaded", "mode is loaded on a clean install")
	Do $$$AssertTrue(report.loadedAt ? 4N1"-"2N1"-"2N1"T"2N1":"2N1":"2N1"Z", "loadedAt is a UTC instant: "_report.loadedAt)
	Do $$$AssertEquals(report.%GetTypeOf("errors"), "number", "errors is a number")
	Do $$$AssertEquals(report.errors, 0, "no error check failed")
	Do $$$AssertEquals(report.%GetTypeOf("snapshotMatch"), "boolean", "snapshotMatch is a boolean")
	Do $$$AssertEquals(report.snapshotMatch, 1, "snapshotMatch is true")
	Do $$$AssertEquals(report.files.%Size(), 17, "17 files")
	For i = 1:1:17 {
		Set file = report.files.%Get(i - 1), name = $Piece(..#FILES, ",", i), rows = $Piece($Piece(..#COUNTS, ",", i), ":", 2)
		Do $$$AssertEquals(..Keys(file), "dataRows,expectedSha256,file,sha256,tableRows", name_" has exactly its five fields")
		Do $$$AssertEquals(file.file, name, "file "_i_" is "_name)
		Do $$$AssertTrue((file.sha256 ? 64(1N,1"a",1"b",1"c",1"d",1"e",1"f")) && (file.sha256 = file.expectedSha256), name_": sha256 is the expected one")
		Do $$$AssertEquals(file.dataRows_"/"_file.tableRows, rows_"/"_rows, name_": data rows and table rows")
	}

	Set expected = ..Expected()
	Do $$$AssertEquals(report.checks.%Size(), 31, "31 checks")
	For i = 1:1:31 {
		Set check = report.checks.%Get(i - 1), id = "IC-"_$Translate($Justify(i, 2), " ", "0"), want = expected.%Get(id)
		If '$$$AssertEquals($Select($IsObject(check): check.id, 1: ""), id, "check "_i_" is "_id) Continue
		Do $$$AssertEquals(..Keys(check), "actual,examples,expected,id,result,severity", id_" has exactly its six fields")
		Do $$$AssertEquals(check.severity, want.severity, id_" severity "_want.severity)
		Do $$$AssertEquals(..Figure(check.expected), ..Figure(want.figure), id_" expected "_..Figure(want.figure))
		Do $$$AssertEquals(..Figure(check.actual), ..Figure(want.figure), id_" actual "_..Figure(check.actual))
		Do $$$AssertEquals(check.result, "passed", id_" passed")
		Do $$$AssertTrue(check.examples.%Size() <= 3, id_" has at most three examples")
		Set iter = check.examples.%GetIterator()
		While iter.%GetNext(, .example) {
			Do $$$AssertEquals(..Keys(example), "id,reason", id_": an example is {id, reason}")
			Set reason = example.reason, type = example.%GetTypeOf("reason")
			Do $$$AssertTrue((type = "null") || ((type = "string") && ((reason = "empty") || (reason = "zero") || (reason = "missing"))), id_": reason is empty, zero, missing or null")
			Do $$$AssertTrue($Length(example.id) > 8, id_": an example's id is a full id")
		}
		If want.%IsDefined("examples") {
			Set iter = want.examples.%GetIterator()
			While iter.%GetNext(, .named) {
				Do $$$AssertTrue(..Lists(check, $Piece(named, ":", 1), $Piece(named, ":", 2)), id_" lists "_named)
			}
		}
	}
}

/// AC-4, the restart: after a restart of a finished install, stage <code>data</code> is still done from its one attempt,
/// check <code>data</code> passes, and readiness returns: every check passes but <code>bi</code>, which may still be
/// waiting for IRIS BI, as its detail says (a cube not built yet or a KPI not posted yet, <method>BiWaiting</method>).
/// That no second load ran is shown by the restart's own record of every row count before and after.
Method TestNoSecondLoad()
{
	Set row = ##class(Contrast.Data.InstallStage).KeyIdxOpen("data")
	If '$$$AssertTrue($IsObject(row), "stage data has a record") Quit
	Do $$$AssertEquals(row.state, "done", "stage data stays done")
	Do $$$AssertEquals(row.attempt, 1, "stage data ran once")
	Do $$$AssertTrue(##class(Contrast.Stage.Data).Ready(.detail), "check data passes: "_detail)
	Set sc = ..Get("/health/ready", .status, .body)
	If '$$$AssertStatusOK(sc, "GET /health/ready answers") Quit
	Set iter = body.checks.%GetIterator(), seen = 0, bi = ""
	While iter.%GetNext(, .check) {
		Set seen = seen + 1
		If check.id = "bi" {
			Set bi = check.state
			Do $$$AssertTrue((check.state = "pass") || ..BiWaiting(check.detail), "check bi passes or waits for IRIS BI: "_check.detail)
		} Else {
			Do $$$AssertEquals(check.state, "pass", "check "_check.id_" passes: "_check.detail)
		}
	}
	Do $$$AssertEquals(seen, 7, "readiness reports seven checks")
	Do $$$AssertEquals(status_" "_body.state, $Select(bi = "pass": "200 ok", 1: "503 not_ready"), "readiness answers as its checks say")
}

/// 1 when a failing check <code>bi</code>'s detail says it waits for IRIS BI on a name the check really waits for:
/// one of the cubes Contrast builds (<code>Cube NAME is not built.</code>, NAME in the <code>CUBES</code> parameter of
/// <class>Contrast.BI.Dashboard</class>) or one of the KPIs expected under the switches in force
/// (<code>KPI NAME is not posted.</code>, NAME in <class>Contrast.Product.Kpi</class> <code>Expected</code>). Any
/// other detail, an unknown name among them, is a failure of its own: a name that is never built or posted would
/// otherwise keep the restart looking as if it were only waiting.
ClassMethod BiWaiting(detail As %String) As %Boolean
{
	If detail ? 1"Cube "1.E1" is not built." {
		Set name = $Extract(detail, 6, * - 14), cubes = ##class(Contrast.BI.Dashboard).#CUBES, known = 0
		For i = 1:1:$Length(cubes, ",") {
			If $Piece($Piece(cubes, ",", i), ":") = name Set known = 1 Quit
		}
		Quit known
	}
	If detail ? 1"KPI "1.E1" is not posted." {
		Set name = $Extract(detail, 5, * - 15)
		Quit (name '= "") && ''$ListFind(##class(Contrast.Product.Kpi).Expected(), name)
	}
	Quit 0
}

/// AC-4, the refusal: an instance whose tables the product's loader already filled, installed with the load on. Stage
/// <code>data</code> failed with the refusal, and every table holds what it held: the 16 loaded, the BOM empty.
Method TestRefuseNonEmpty()
{
	Set row = ##class(Contrast.Data.InstallStage).KeyIdxOpen("data")
	If '$$$AssertTrue($IsObject(row), "stage data has a record") Quit
	Do $$$AssertEquals(row.state, "failed", "stage data failed")
	Set text = $Select($IsObject(row.detail): row.detail.Read(2000), 1: "")
	Do $$$AssertEquals($Extract(text, 1, $Length(..#REFUSALSTART)), ..#REFUSALSTART, "the detail starts with the refusal: "_text)
	Set end = $Select($Get(^Contrast.Config("route")) = "docker": ..#REFUSALENDDOCKER, 1: ..#REFUSALEND)
	Do $$$AssertEquals($Extract(text, * - $Length(end) + 1, *), end, "the detail ends with the way out of the route in use")
	Do ..Counted(.counts)
	For i = 1:1:$Length(..#COUNTS, ",") {
		Set pair = $Piece(..#COUNTS, ",", i), table = $Piece(pair, ":", 1)
		Set rows = $Select(table = "BOM": 0, 1: $Piece(pair, ":", 2))
		Do $$$AssertEquals($Get(counts(table)), rows, "SC_Data."_table_" still holds "_rows_" rows")
	}
}

/// Load modes <code>0</code> and <code>bom</code> on an instance whose 16 tables the product's loader filled from the
/// supplied files, with the BOM empty and Contrast installed: stage <code>data</code> run with mode <code>0</code>, as
/// an install with <code>-Dload=0</code> runs it, loads nothing and fails on IC-26 alone, the snapshot checks it does not
/// meet reported as differing, and check <code>data</code> names the instruction that loads the BOM. Then the same
/// instance in mode <code>bom</code>: the stage is done with the 39 BOM rows and no failed error check, and check
/// <code>data</code> fails again once a BOM row is missing (inside a transaction rolled back here). The setting the
/// install would store is put back at the end.
Method TestLoadModes()
{
	Do ..Counted(.counts)
	Set want = $Replace(..Listed(), "BOM "_..Count("BOM"), "BOM 0")
	If '$$$AssertEquals(..Listed(.counts), want, "before: the 16 tables hold the supplied files and the BOM is empty") Quit
	Set level = $TLevel
	Set expected = ..Expected(), baskets = expected.%Get("IC-24").figure.baskets
	Set saved = ##class(Contrast.Test.API).SaveSettings("CONTRAST_LOAD_DATA")
	Try {
		// Mode 0: nothing loaded, IC-26 fails for each basket on an open order, so the stage fails.
		Do ##class(Contrast.Test.API).PutSetting("CONTRAST_LOAD_DATA", "0")
		Do ##class(Contrast.Setup).RunStage("data")
		Set report = ..StageReport(.state)
		Do $$$AssertEquals(state, "failed", "mode 0: stage data failed")
		If $$$AssertTrue($IsObject(report), "mode 0: stage data's detail is the check report") {
			Do $$$AssertEquals(report.mode, "existing", "mode 0: the report's mode is existing")
			Do $$$AssertEquals(report.errors, 1, "mode 0: one error check failed")
			Set check = ..Check(report, "IC-26")
			Do $$$AssertEquals(check.result_" "_check.actual, "failed "_baskets, "mode 0: IC-26 failed with actual "_baskets)
			Do $$$AssertEquals(..Check(report, "IC-02").result, "differs", "mode 0: IC-02 differs, not failed")
			Do $$$AssertEquals(..Check(report, "IC-24").result, "differs", "mode 0: IC-24 differs, not failed")
		}
		Set ok = ##class(Contrast.Stage.Data).Ready(.detail)
		Do $$$AssertNotTrue(ok, "mode 0: check data fails: "_detail)
		Do $$$AssertTrue(detail [ ##class(Contrast.Stage.Data).BomInstruction(), "mode 0: check data names what loads the BOM: "_##class(Contrast.Stage.Data).BomInstruction())
		Do ..Counted(.after)
		Do $$$AssertEquals(..Listed(.after), ..Listed(.counts), "mode 0: no row changed in the 17 tables")

		// Mode bom on the same instance: the 39 BOM rows go in, and nothing fails.
		Do ##class(Contrast.Test.API).PutSetting("CONTRAST_LOAD_DATA", "bom")
		Do ##class(Contrast.Setup).RunStage("data")
		Set report = ..StageReport(.state)
		Do $$$AssertEquals(state, "done", "mode bom: stage data is done")
		Do ..Counted(.after)
		Do $$$AssertEquals(..Listed(.after), ..Listed(), "mode bom: the 17 tables hold the snapshot's rows, BOM "_..Count("BOM"))
		If $$$AssertTrue($IsObject(report), "mode bom: stage data's detail is the check report") {
			Do $$$AssertEquals(report.errors, 0, "mode bom: no error check failed")
		}
		Do $$$AssertTrue(##class(Contrast.Stage.Data).Ready(.detail), "mode bom: check data passes: "_detail)

		// Mode bom needs every BOM row: one missing fails check data.
		TStart
		Do ..RemoveOne("BOM")
		Set ok = ##class(Contrast.Stage.Data).Ready(.detail)
		TRollback 1
		Set want = "SC_Data.BOM holds "_(..Count("BOM") - 1)_" rows, not the "_..Count("BOM")_" of data/dataset/BOM.csv"
		Do $$$AssertNotTrue(ok, "mode bom, one BOM row missing: check data fails")
		Do $$$AssertTrue(detail [ want, "mode bom, one BOM row missing: check data says "_want_": "_detail)
		Do $$$AssertEquals(##class(Contrast.Import.Bom).Held(), ..Count("BOM"), "the removed row is back")
	} Catch ex {
		Do $$$AssertStatusOK(ex.AsStatus(), "the load modes ran without an error")
	}
	While $TLevel > level { TRollback 1 }
	Do ##class(Contrast.Test.API).RestoreSettings(saved)
}

/// A done stage <code>data</code> whose tables no longer hold the snapshot: with one BOM row removed,
/// <code>Verify</code> returns an error naming <code>SC_Data.BOM holds 38 rows, not 39</code> and check <code>data</code>
/// fails with the same words; with one carrier added, both fail naming <code>SC_Data.Carrier holds 4 rows, not 3</code>;
/// with the stage's row
/// not done, check <code>data</code> fails as not done, and with the row failed it gives the stage's own line whole,
/// as the readiness answer then carries it. Each change is made inside a transaction rolled back here.
Method TestVerifyFails()
{
	Set row = ##class(Contrast.Data.InstallStage).KeyIdxOpen("data")
	If '$$$AssertTrue($IsObject(row) && (row.state = "done"), "stage data is done") Quit
	Kill row
	Do ..Counted(.before)
	Set level = $TLevel
	Try {
		For table = "BOM", "Carrier" {
			Set n = ..Count(table), want = "SC_Data."_table_" holds "_$Select(table = "BOM": n - 1, 1: n + 1)_" rows, not "_n
			TStart
			If table = "BOM" { Do ..RemoveOne(table) } Else { Do ..AddOne(table) }
			Set sc = ##class(Contrast.Stage.Data).Verify(.verified)
			Set ok = ##class(Contrast.Stage.Data).Ready(.detail)
			TRollback 1
			Do $$$AssertStatusNotOK(sc, "Verify fails on "_want)
			Do $$$AssertTrue($System.Status.GetErrorText(sc) [ want, "Verify's error names "_want_": "_$System.Status.GetErrorText(sc))
			Do $$$AssertTrue(verified [ want, "Verify's detail names "_want)
			Do $$$AssertNotTrue(ok, "check data fails on "_want)
			Do $$$AssertTrue(detail [ want, "check data names "_want_": "_detail)
		}
		TStart
		Set row = ##class(Contrast.Data.InstallStage).KeyIdxOpen("data")
		Set row.state = "running"
		$$$ThrowOnError(row.%Save())
		Kill row
		Set ok = ##class(Contrast.Stage.Data).Ready(.detail)
		TRollback 1
		Do $$$AssertNotTrue(ok, "check data fails while stage data runs")
		Do $$$AssertEquals(detail, "stage data not done", "check data says the stage is not done")
		// A failed stage: the check gives the stage's own line whole, which the page shows in place of "starting".
		Set long = "the product's loader stopped on an error, so its tables may hold part of the files, and this sentence runs on well past the two hundred characters a progress line of the start keeps, so that a cut would show: begin again from clean"
		TStart
		Set row = ##class(Contrast.Data.InstallStage).KeyIdxOpen("data")
		Set row.state = "failed"
		Do row.detail.Clear()
		Do row.detail.Write(long)
		$$$ThrowOnError(row.%Save())
		Kill row
		Set ok = ##class(Contrast.Stage.Data).Ready(.detail)
		Do ##class(Contrast.Health).StageStates(.states)
		Set check = ##class(Contrast.Health).Check("data", .states)
		TRollback 1
		Do $$$AssertNotTrue(ok, "check data fails once stage data has failed")
		Do $$$AssertTrue($Length(long) > 200, "the failed stage's line is longer than a progress line")
		Do $$$AssertEquals(detail, "stage data not done: "_long, "check data gives the failed stage's own line, whole")
		Do $$$AssertEquals(check.state_" "_check.detail, "fail stage data not done: "_long, "and the readiness answer carries it")
	} Catch ex {
		Do $$$AssertStatusOK(ex.AsStatus(), "the changed tables were checked without an error")
	}
	While $TLevel > level { TRollback 1 }
	Do ..Counted(.after)
	Do $$$AssertEquals(..Listed(.after), ..Listed(.before), "every change was rolled back")
	Set row = ##class(Contrast.Data.InstallStage).KeyIdxOpen("data")
	Do $$$AssertEquals($Select($IsObject(row): row.state, 1: ""), "done", "stage data is done again")
	Kill row
	Do $$$AssertTrue(##class(Contrast.Stage.Data).Ready(.detail), "check data passes again: "_detail)
}

/// The BOM loader's refusals, on changed copies of <code>BOM.csv</code> written to a folder of this test:
/// <code>Parse</code> refuses a header that differs only in case, an <code>Is Alternate</code> of <code>MAYBE</code>, a
/// ninth field and a quoted field, each with its sentence, and reads an LF copy as the CRLF original. <code>Load</code>
/// refuses a table that holds one row, and a quantity the table refuses at row 29 leaves no row and the transaction
/// level as it was. The table is emptied inside a transaction rolled back here.
Method TestBomRefusals()
{
	Set source = ##class(Contrast.Stage.Data).Folder()_"BOM.csv"
	Set dir = ##class(%File).NormalizeDirectory("contrast-bom-"_$Job, ##class(%SYS.System).TempDirectory())
	Set level = $TLevel
	Try {
		If '$$$AssertTrue(##class(%File).CreateDirectoryChain(dir), "a folder for the changed copies: "_dir) Quit
		If '$$$AssertStatusOK(..BomLines(source, .lines), "BOM.csv is read") Quit
		Set rows = lines - 1
		Do $$$AssertEquals(rows, ..Count("BOM"), "BOM.csv holds "_..Count("BOM")_" data rows")
		Set sc = ##class(Contrast.Import.Bom).Parse(source, .parsed)
		Do $$$AssertEquals($System.Status.IsOK(sc)_" "_parsed.%Size(), "1 "_rows, "the file as shipped is parsed: "_rows_" rows")
		Set sc = ##class(Contrast.Import.Bom).Parse(..BomCopy(dir, "lf", .lines, , , $Char(10)), .parsed)
		Do $$$AssertEquals($System.Status.IsOK(sc)_" "_parsed.%Size(), "1 "_rows, "an LF copy is parsed as the CRLF file: "_rows_" rows")

		Set header = lines(1)
		Do ..Refused(..BomCopy(dir, "case", .lines, 1, $Piece(header, ",", 1)_","_$ZConvert($Piece(header, ",", 2), "L")_","_$Piece(header, ",", 3, *)), "BOM.csv header field 2 is 'productid', expected 'ProductId': refusing to load it", "a header that differs only in case")
		Set line = lines(3)
		Do ..Refused(..BomCopy(dir, "maybe", .lines, 3, $Piece(line, ",", 1, 6)_",MAYBE,"_$Piece(line, ",", 8)), "BOM.csv data row 2 has Is Alternate 'MAYBE', not NO or YES: refusing to load it", "Is Alternate MAYBE")
		Do ..Refused(..BomCopy(dir, "ninth", .lines, 3, line_","), "BOM.csv data row 2 has 9 fields, not 8: refusing to load it", "a ninth field")
		Do ..Refused(..BomCopy(dir, "quoted", .lines, 3, """"_$Piece(line, ",", 1)_""","_$Piece(line, ",", 2, *)), "BOM.csv data row 2 holds a quoted field: refusing to load it", "a quoted field")

		TStart
		Do ..Exec("DELETE FROM SC_Data.BOM WHERE uid <> ?", $Piece(lines(2), ",", 1))
		Set sc = ##class(Contrast.Import.Bom).Load(source, .loaded)
		Set held = ##class(Contrast.Import.Bom).Held()
		TRollback 1
		Do $$$AssertEquals(..Said(sc), "SC_Data.BOM already holds 1 rows: refusing to load BOM.csv", "Load refuses a table that holds one row")
		Do $$$AssertEquals(loaded_" "_held, "0 1", "and inserts nothing")

		Set line = lines(30)
		Set bad = ..BomCopy(dir, "quantity", .lines, 30, $Piece(line, ",", 1, 4)_",x,"_$Piece(line, ",", 6, *))
		TStart
		Do ..Exec("DELETE FROM SC_Data.BOM")
		Set inner = $TLevel
		Set sc = ##class(Contrast.Import.Bom).Load(bad, .loaded)
		Set held = ##class(Contrast.Import.Bom).Held(), after = $TLevel
		TRollback 1
		Do $$$AssertStatusNotOK(sc, "Load refuses a quantity of x at row 29")
		Do $$$AssertTrue(..Said(sc) [ "BOM.csv data row 29 ("_$Piece(line, ",", 1)_") was refused by SC_Data.BOM", "its sentence names row 29: "_..Said(sc))
		Do $$$AssertEquals(loaded_" "_held, "0 0", "no row is left in SC_Data.BOM")
		Do $$$AssertEquals(after, inner, "the transaction level is the one Load was called at")
	} Catch ex {
		Do $$$AssertStatusOK(ex.AsStatus(), "the changed copies were checked without an error")
	}
	While $TLevel > level { TRollback 1 }
	Do $$$AssertEquals(##class(Contrast.Import.Bom).Held(), ..Count("BOM"), "SC_Data.BOM holds its rows again")
	Do ##class(%File).RemoveDirectoryTree(dir)
}

/// AC-1.1: on the package manager's route, whose package does not carry the contest's data files, stage data puts them
/// in place before it reads them. In a folder of its own holding only <code>SHA256SUMS</code>: on the Docker route
/// nothing is done (the image's build placed and checked them); with load mode 0 nothing is downloaded and the stage
/// refuses with the folder, named first so that the stage's line never loses it, and the way to place them (an install
/// with -Dload=1 when the product's tables are empty, whose progress line keeps it whole), while the 17 files placed
/// there are accepted; a folder that cannot be written is named with the instance's user and what to do, whole on the
/// stage's line and on the check's last line;
/// gets the refusal before the fetcher runs; the fetcher's own failure line becomes the stage's detail; an exit 0 is
/// accepted when the files then match, and refused when they are still missing; a fetcher that runs past its time is
/// ended and the real fetcher's line for that is given; a fetcher that exits with no line gets the refusal. Stand-in fetchers are written for the cases the real one only meets on a network.
/// The route is set for each case and put back.
Method TestDatasetFetch()
{
	Set route = $Get(^Contrast.Config("route"))
	Set source = ##class(Contrast.Stage.Data).Folder()
	Set real = $Extract(source, 1, $Length(source) - $Length("data/dataset/"))_"python/contrast_dataset/fetch.py"
	Set dir = ##class(%File).NormalizeDirectory("contrast-fetch-"_$Job, ##class(%SYS.System).TempDirectory())
	Set plain = $Extract(dir, 1, * - 1)
	Set tree = "https://github.com/isc-chlangle/sc-developer-contest-setup/tree/90f15b90705043aab2cd79092db925acc3604a62/dataset"
	Set copy = "in a copy of the repository run python3 -I python/contrast_dataset/fetch.py data/dataset --route hand and install from that copy again"
	Set refusal = "Contrast cannot load the contest's data: the package does not carry the contest's data files and "_dir_" does not hold them: "_copy
	Try {
		If '$$$AssertTrue(##class(%File).CreateDirectoryChain(dir), "a folder of its own: "_dir) Quit
		If '$$$AssertTrue(##class(%File).CopyFile(source_"SHA256SUMS", dir_"SHA256SUMS"), "SHA256SUMS copied into it") Quit
		Do $$$AssertTrue(##class(%File).Exists(real), "the module's fetcher is at "_real)

		Set ^Contrast.Config("route") = "docker"
		Set sc = ##class(Contrast.Stage.Data).Present(dir, "1", .detail)
		Do $$$AssertEquals($System.Status.IsOK(sc)_" "_detail, "1 ", "Docker: nothing is fetched in the instance, the image holds the files")

		Set ^Contrast.Config("route") = "ipm"
		Set started = $ZHorolog
		Set sc = ##class(Contrast.Stage.Data).Present(dir, "0", .detail)
		Do $$$AssertStatusNotOK(sc, "load mode 0 with the files missing: the stage stops")
		Do $$$AssertEquals(detail, dir_" lacks the contest's data files and -Dload=0 downloads none: "_copy, "and names the folder first, then how to place them")
		Do $$$AssertEquals(..Said(sc), detail, "its status carries the same sentence")
		Do $$$AssertTrue($ZHorolog - started < 5, "at once, with no download")
		Set sc = ##class(Contrast.Stage.Data).Present(dir, "0", .detail, 1)
		Do $$$AssertStatusNotOK(sc, "load mode 0 with the files missing and the product's tables empty: the stage stops")
		Do $$$AssertEquals(detail, dir_" lacks the contest's data files and -Dload=0 downloads none: install again with -Dload=1, which downloads and loads them", "and names the install that downloads them")
		Set fitted = ##class(Contrast.Setup).Fit("contrast stage data failed 1s ", detail)
		Do $$$AssertTrue(($Length(fitted) '> 200) && ($Extract(fitted, * - 60, *) = ": install again with -Dload=1, which downloads and loads them"), "its progress line keeps the whole remedy ("_fitted_")")
		// The folder is whole on the stage's own line, for the folder a copy in a container has and for longer ones, up
		// to the room the line has beside the remedy.
		For folder = "/home/irisowner/contrast-main/data/dataset/", "/usr/irissys/mgr/.modules/SC/contrast/0.1.0/data/dataset/", "/opt/a/longer/folder/than/the/usual/ones/and/still/short/of/the/line/contrast/data/dataset/" {
			Set said = folder_" lacks the contest's data files and -Dload=0 downloads none: install again with -Dload=1, which downloads and loads them"
			Set brief = ##class(Contrast.Setup).Brief("data", said)
			Do $$$AssertTrue($Extract(brief, 1, $Length(folder)) = folder, "the stage's line names the folder whole: "_brief)
			Do $$$AssertTrue((brief = said) || ($Length(folder) > 47), "and is whole for a folder of up to 47 characters: "_brief)
			Do $$$AssertEquals($Extract(brief, * - 60, *), ": install again with -Dload=1, which downloads and loads them", "and always ends with the whole remedy")
		}

		Set placed = 0
		For i = 1:1:$Length(..#FILES, ",") {
			Set file = $Piece(..#FILES, ",", i)
			Set placed = placed + ##class(%File).CopyFile(source_file, dir_file)
		}
		If $$$AssertEquals(placed, 17, "the 17 files placed in the folder by hand") {
			Set sc = ##class(Contrast.Stage.Data).Present(dir, "0", .detail)
			Do $$$AssertEquals($System.Status.IsOK(sc)_" "_detail, "1 ", "load mode 0 with the files placed: accepted")
			Set sc = ##class(Contrast.Stage.Data).Present(dir, "1", .detail)
			Do $$$AssertEquals($System.Status.IsOK(sc)_" "_detail, "1 ", "load mode 1 with the files placed: accepted, nothing fetched")
			For i = 1:1:$Length(..#FILES, ",") { Do ##class(%File).Delete(dir_$Piece(..#FILES, ",", i)) }
		}

		Do ##class(%File).SetAttributes(dir, 365)
		Set sc = ##class(Contrast.Stage.Data).Fetch(dir, "1", .detail, real)
		Do ##class(%File).SetAttributes(dir, 493)
		// A folder the instance's user cannot write to, as a copy made by another user is: the stage names the folder, the
		// user and the two ways on, never the install alone, which was just run, and its lines give the sentence whole.
		Set user = ##class(Contrast.Stage.Data).OsUser()
		Do $$$AssertTrue((user '= "") && (user '[ " "), "the instance's user is known by name: "_user)
		Do $$$AssertEquals(detail, ##class(Contrast.Stage.Data).Unwritable(dir), "a folder that cannot be written: the stage says so, before any download")
		Set opens = dir_" cannot be written by "_user_": give the copy to that user"
		Do $$$AssertEquals($Extract(detail, 1, $Length(opens)), opens, "it names the folder, the user and what to do: "_detail)
		Do $$$AssertStatusNotOK(sc, "and the stage stops")
		Do $$$AssertEquals(##class(Contrast.Stage.Data).Unwritable("/tmp/contrast/data/dataset/"), "/tmp/contrast/data/dataset/ cannot be written by "_user_": give the copy to that user, or unpack it in a folder that user owns, then run the install again", "for a copy in /tmp/contrast/, both ways on")
		For folder = "/tmp/contrast/data/dataset/", "/home/irisowner/contrast-main/data/dataset/", "/opt/a/longer/folder/than/the/usual/ones/contrast/data/dataset/", dir {
			Set said = ##class(Contrast.Stage.Data).Unwritable(folder)
			Do $$$AssertEquals($Extract(said, 1, $Length(folder_" cannot be written by "_user_": ")), folder_" cannot be written by "_user_": ", "the folder whole and the user: "_said)
			Do $$$AssertEquals($Extract(said, * - 27, *), ", then run the install again", "the install comes after what makes it work")
			Do $$$AssertTrue((said '[ "-Dload") && (said '[ "docker") && (said '[ "..."), "no option of the install that was just run, no command of the Docker route, nothing cut")
			Do $$$AssertEquals(##class(Contrast.Setup).Brief("data", said), said, "the stage's line gives it whole")
			Do $$$AssertEquals(##class(Contrast.Setup).Fit(##class(Contrast.Setup).#UNVERIFIED, said), ##class(Contrast.Setup).#UNVERIFIED_said, "and so does the last line of the check")
		}

		Set line = "127.0.0.1 answered HTTP 503 for dataset/BOM.csv: wait a few minutes, then install again with -Dload=bom."
		Set fails = ..StandIn(dir, "fails", "print('contrast dataset: carriers.csv downloaded, 1 bytes, SHA-256 matches')", "print('contrast dataset failed: "_line_"')", "sys.exit(3)")
		Set sc = ##class(Contrast.Stage.Data).Fetch(dir, "bom", .detail, fails)
		Do $$$AssertEquals(detail, line, "the fetcher's failure line, without its prefix, is the stage's detail (it read: "_detail_")")
		Do $$$AssertStatusNotOK(sc, "and the stage stops")

		// The stand-in that works places the 17 files as the real fetcher does; an exit 0 is believed only when they match.
		Set works = ..StandIn(dir, "works", "import shutil", "for name in '"_..#FILES_"'.split(','): shutil.copyfile('"_source_"' + name, sys.argv[1] + name)", "print('contrast dataset: the contest\'s 17 data files are in place')")
		Set sc = ##class(Contrast.Stage.Data).Fetch(dir, "1", .detail, works)
		Do $$$AssertEquals($System.Status.IsOK(sc)_" "_detail, "1 ", "an exit 0 with the files in place is accepted")
		Do $$$AssertEquals(##class(Contrast.Import.Check).Mismatched(dir), "", "and they match SHA256SUMS")
		For i = 1:1:$Length(..#FILES, ",") { Do ##class(%File).Delete(dir_$Piece(..#FILES, ",", i)) }
		Set quiet = ..StandIn(dir, "quiet", "print('contrast dataset: nothing to say')")
		Set sc = ##class(Contrast.Stage.Data).Fetch(dir, "1", .detail, quiet)
		Do $$$AssertEquals(detail, refusal, "an exit 0 that leaves the files missing: the refusal (it read: "_detail_")")
		Do $$$AssertStatusNotOK(sc, "and the stage stops")

		Set started = $ZHorolog
		Set slow = ..StandIn(dir, "slow", "if '--stopped-after' in sys.argv:", "    sys.path.insert(0, '"_##class(%File).GetDirectory(real)_"'); import fetch; sys.exit(fetch.main(sys.argv[1:]))", "time.sleep(60)")
		Set sc = ##class(Contrast.Stage.Data).Fetch(dir, "1", .detail, slow, 2)
		Do $$$AssertTrue($ZHorolog - started < 30, "a fetcher past its time is ended: "_($ZHorolog - started)_" s")
		Do $$$AssertEquals(detail, "the download of the contest's data files was stopped after 2 s: install again with -Dload=1. Or download the 17 files yourself from "_tree_" into "_plain_"/, then install again with -Dload=1.", "and the real fetcher's line for a stopped run is the detail")

		Set silent = ..StandIn(dir, "silent", "sys.exit(1)")
		Set sc = ##class(Contrast.Stage.Data).Fetch(dir, "1", .detail, silent)
		Do $$$AssertEquals(detail, refusal, "a fetcher that exits 1 with no line: the refusal (it read: "_detail_")")
		Do $$$AssertStatusNotOK(sc, "and the stage stops")
	} Catch ex {
		Do $$$AssertStatusOK(ex.AsStatus(), "the fetch was checked without an error")
	}
	Set ^Contrast.Config("route") = route
	Do ##class(%File).SetAttributes(dir, 493)
	Do ##class(%File).RemoveDirectoryTree(dir)
}

/// AC-4, the load made again: on an instance of its own in test mode, with the 17 tables emptied as a first start
/// finds them. With the fail point <code>data_load</code> at 1 the first load leaves the product's 16 tables empty, as
/// the rare first start does, after the product's loader ran: stage <code>data</code>'s body then keeps that load in
/// our log (the short tables, what the loader said, and one line for each of its 16 <code>%SQL_Diag</code> results
/// with its file), empties the tables, loads once more and is done, every table holds the snapshot's rows, and the
/// stage's line says that it loaded again and what the first load gave. With the point at 2 both loads leave the tables empty: the body fails after the second,
/// never trying a third, and the line names what each load filled and the one thing to do on each route, whole. Then
/// the tables are emptied and loaded a last time with no fail point: one load, and the line as every start prints it.
Method TestSecondLoad()
{
	Set route = $Get(^Contrast.Config("route")), mode = $Get(^Contrast.Import("loadMode"))
	Set plain = "contest data loaded: 31 of 31 checks passed"
	If '$$$AssertEquals(##class(Contrast.Setup).Setting("CONTRAST_TEST_MODE"), "1", "the instance is in test mode, where the fail points are read") Quit
	Try {
		// The first load left empty, the second real.
		Do ..EmptyTables()
		Set ^Contrast.TestFailAt("data_load") = 1
		Set mark = ..LastLogId(), results = ..Results()
		Set sc = ##class(Contrast.Stage.Data).Run("1", .detail)
		Do $$$AssertStatusOK(sc, "the stage's body is done after its second load")
		Do $$$AssertEquals($Data(^Contrast.TestFailAt("data_load")), 0, "the fail point was used once and is gone")
		Do ..Counted(.counts)
		Do $$$AssertEquals(..Listed(.counts), ..Listed(), "every table holds the snapshot's rows")
		Do $$$AssertTrue(##class(Contrast.Stage.Data).Loads(.first, .second, .tables), "the stage keeps that it loaded twice")
		Do $$$AssertEquals(first_" "_second_" "_tables, "1 17 17", "the first load filled the BOM's table alone, the second all 17")
		Do $$$AssertEquals(##class(Contrast.Setup).Said("data", detail), plain_", after a second load (the first filled only 1 of 17 tables)", "the stage's line starts as every start's does and says that it loaded again")
		Set brief = ##class(Contrast.Setup).Brief("data", detail)
		Do $$$AssertEquals(brief, plain_", after a second load (the first filled only 1 of 17 tables)", "and the progress line gives it whole")
		Do ..LoadLines(mark, .lines)
		Do $$$AssertTrue($Get(lines(1)) ? 1"first load: 1 of 17 tables hold the rows of their file; short: Location 0 of 17, Carrier 0 of 3, ".E, "our log keeps the tables the first load left short: "_$Get(lines(1)))
		Do $$$AssertTrue($Get(lines(1)) '[ "BOM ", "and does not name the table that was filled")
		Do $$$AssertTrue($Get(lines(2)) ? 1"first load: the product's loader said ".E, "then what the product's loader said: "_$Get(lines(2)))
		Do ..Sorted(.lines, "first load: ", .said, .diag, .other)
		Do $$$AssertTrue(said >= 1, "what the loader said is kept in "_said_" lines")
		Do $$$AssertEquals(diag, 16, "one line for each %SQL_Diag result of the load, 16 in all")
		Do $$$AssertEquals(diag("files"), 16, "each names its status, its counts and its file: "_$Get(diag("first")))
		Do $$$AssertTrue($Get(diag("first")) [ "/locations.csv' INTO SC_DATA . LOCATION", "the first is the first file's, with its table: "_$Get(diag("first")))
		Do $$$AssertTrue($Get(diag("first")) [ ", 17 input records, 0 errors, ", "and its 17 input records")
		Do $$$AssertEquals(other, 0, "and no other line of the first load"_$Select(other: ": "_$Get(other("first")), 1: ""))
		Set last = $Order(lines(""), -1)
		Do $$$AssertEquals($Get(lines(last)), "the first load filled 1 of 17 tables, so the tables were emptied and the files loaded again: the second load filled 17 of 17", "then one line says that the files were loaded again and what that gave")
		Do $$$AssertEquals(last, 1 + said + diag + 1, "and that is all: the second load, which filled every table, keeps nothing")
		Do $$$AssertEquals(..Results(), results + 32, "each of the two loads ran the product's loader: 16 %SQL_Diag results each")

		// Both loads left empty: the stage fails after the second.
		Do ..EmptyTables()
		Set ^Contrast.TestFailAt("data_load") = 2
		Set mark = ..LastLogId(), results = ..Results()
		Set sc = ##class(Contrast.Stage.Data).Run("1", .detail)
		Do $$$AssertStatusNotOK(sc, "two loads that each leave tables short: the stage's body fails")
		Do $$$AssertEquals($Data(^Contrast.TestFailAt("data_load")), 0, "the fail point was used twice and is gone")
		Do $$$AssertEquals(..Results(), results + 32, "two loads and no third: the product's loader wrote 16 %SQL_Diag results twice")
		Do $$$AssertTrue(##class(Contrast.Stage.Data).Loads(.first, .second, .tables), "the stage keeps both loads")
		Do $$$AssertEquals(first_" "_second_" "_tables, "1 1 17", "each filled the BOM's table alone")
		Set wrong = "the product's loader filled 1 of 17 tables, then 1 of 17 at a second load: "
		Set ^Contrast.Config("route") = "docker"
		Set said = ##class(Contrast.Setup).Said("data", detail)
		Do $$$AssertEquals(said, wrong_"run docker compose down -v, which removes the data, then docker compose up -d --wait", "Docker: the line says what each load filled and gives the start from clean")
		Do $$$AssertEquals(##class(Contrast.Setup).Brief("data", detail), said, "and the progress line gives it whole, nothing cut")
		Set ^Contrast.Config("route") = "ipm"
		Set said = ##class(Contrast.Setup).Said("data", detail)
		Do $$$AssertEquals(said, wrong_"install Contrast on a fresh Supply Chain Orchestrator 1.7.3 instance with -Dload=1", "the package manager's route: the fresh instance, since nothing of ours empties the product's tables")
		Do $$$AssertEquals(##class(Contrast.Setup).Brief("data", detail), said, "and the progress line gives it whole, nothing cut")
		Do ..LoadLines(mark, .lines)
		Do $$$AssertTrue($Get(lines(1)) ? 1"first load: 1 of 17 tables hold the rows of their file; short: ".E, "our log keeps the first load: "_$Get(lines(1)))
		Do ..Sorted(.lines, "first load: ", .said, .diag, .other)
		Do $$$AssertEquals(diag_" "_other, "16 0", "with its 16 %SQL_Diag results")
		Set second = 1 + said + diag + 1
		Do $$$AssertTrue($Get(lines(second)) ? 1"second load: 1 of 17 tables hold the rows of their file; short: ".E, "and the second: "_$Get(lines(second)))
		Do ..Sorted(.lines, "second load: ", .said, .diag, .other)
		Do $$$AssertEquals(diag_" "_other, "16 0", "with its own 16 %SQL_Diag results")
		Set last = $Order(lines(""), -1)
		Do $$$AssertEquals($Get(lines(last)), "the first load filled 1 of 17 tables, so the tables were emptied and the files loaded again: the second load filled 1 of 17", "then the line that says what both gave")
	} Catch ex {
		Do $$$AssertStatusOK(ex.AsStatus(), "the made failure was checked without an error")
	}
	// The instance is left as a start leaves it: one load into empty tables, and the line of every start.
	Kill ^Contrast.TestFailAt("data_load")
	Set ^Contrast.Config("route") = route
	Try {
		Do ..EmptyTables()
		Set sc = ##class(Contrast.Stage.Data).Run("1", .detail)
		Do $$$AssertStatusOK(sc, "with no fail point the files load once")
		Do $$$AssertNotTrue(##class(Contrast.Stage.Data).Loads(), "and the stage keeps no second load")
		Do $$$AssertEquals(##class(Contrast.Setup).Said("data", detail), plain, "so its line is the one every start prints, word for word")
		Do ..Counted(.counts)
		Do $$$AssertEquals(..Listed(.counts), ..Listed(), "every table holds the snapshot's rows again")
	} Catch ex {
		Do $$$AssertStatusOK(ex.AsStatus(), "the tables were loaded again without an error")
	}
	Set:mode'="" ^Contrast.Import("loadMode") = mode
}

/// Empties the 17 tables, the last file's first, as a first start finds them; throws when one cannot be emptied.
ClassMethod EmptyTables()
{
	For i = $Length(..#COUNTS, ","):-1:1 {
		Do ..Exec("DELETE %NOCHECK FROM SC_Data."_$Piece($Piece(..#COUNTS, ",", i), ":", 1))
	}
}

/// The id of the newest line of the Interoperability event log, 0 when it is empty.
ClassMethod LastLogId() As %Integer
{
	Set rs = ##class(%SQL.Statement).%ExecDirect(, "SELECT MAX(ID) AS newest FROM Ens_Util.Log")
	Quit $Select((rs.%SQLCODE >= 0) && rs.%Next(): +rs.%Get("newest"), 1: 0)
}

/// The number of %SQL_Diag results, which every statement of the product's loader adds to.
ClassMethod Results() As %Integer
{
	Set rs = ##class(%SQL.Statement).%ExecDirect(, "SELECT COUNT(*) AS n FROM %SQL_Diag.Result")
	Quit $Select((rs.%SQLCODE >= 0) && rs.%Next(): +rs.%Get("n"), 1: -1)
}

/// The details of our log's lines about a load (event <code>stage_data_load</code>) written after the line
/// <var>mark</var>, in order, as <var>lines(n)</var>.
ClassMethod LoadLines(mark As %Integer, Output lines)
{
	Kill lines
	Set rs = ##class(%SQL.Statement).%ExecDirect(, "SELECT Text FROM Ens_Util.Log WHERE ID > ? AND SourceMethod = 'stage_data_load' ORDER BY ID", mark)
	While (rs.%SQLCODE >= 0) && rs.%Next() {
		Set lines($Increment(lines)) = {}.%FromJSON(rs.%Get("Text")).detail
	}
}

/// Sorts the kept lines of one load, those of <var>lines</var> that start with <var>which</var> ("first load: " or
/// "second load: "), but for the line of the short tables: <var>said</var> counts the lines of what the product's
/// loader said, <var>diag</var> the lines of a <code>%SQL_Diag</code> result (<var>diag("files")</var> those that give
/// a status, an SQLCODE, the two counts and a file of the dataset; <var>diag("first")</var> the first), and
/// <var>other</var> every other line (<var>other("first")</var> the first).
ClassMethod Sorted(ByRef lines, which As %String, Output said As %Integer, Output diag, Output other)
{
	Kill diag, other
	Set (said, diag, other) = 0, diag("files") = 0
	Set i = ""
	For {
		Set i = $Order(lines(i), 1, line)
		Quit:i=""
		Continue:$Extract(line, 1, $Length(which))'=which
		Set rest = $Extract(line, $Length(which) + 1, *)
		Continue:rest?1.N1" of 17 tables hold the rows of their file; short: ".E
		If rest ? 1"the product's loader said".E {
			Set said = said + 1
		} ElseIf rest ? 1"%SQL_Diag result "1.N1": ".E {
			Set diag = diag + 1
			Set:diag=1 diag("first") = rest
			Set:rest?1"%SQL_Diag result "1.N1": status "1.A1", SQLCODE "1.N1", "1.N1" input records, "1.N1" errors, LOAD DATA FROM FILE '".E1".csv' INTO SC_DATA . "1.A1"; "1.N1" messages".E diag("files") = diag("files") + 1
		} Else {
			Set other = other + 1
			Set:other=1 other("first") = rest
		}
	}
}

/// Writes a stand-in fetcher named after <var>name</var> in <var>dir</var> whose body is the lines given, after the
/// imports it uses; returns its path.
ClassMethod StandIn(dir As %String, name As %String, lines...) As %String
{
	Set path = dir_"stand-in-"_name_".py"
	Set stream = ##class(%Stream.FileCharacter).%New()
	$$$ThrowOnError(stream.LinkToFile(path))
	Do stream.WriteLine("import sys, time")
	For i = 1:1:$Get(lines) { Do stream.WriteLine(lines(i)) }
	$$$ThrowOnError(stream.%Save())
	Quit path
}

/// Asserts that <code>Bom.Parse</code> refuses <var>file</var> with exactly <var>sentence</var>, and parses no row.
Method Refused(file As %String, sentence As %String, what As %String)
{
	Set sc = ##class(Contrast.Import.Bom).Parse(file, .parsed)
	Do $$$AssertEquals(..Said(sc), sentence, what_" is refused: "_sentence)
	Do $$$AssertEquals(parsed.%Size(), 0, what_": no row parsed")
}

/// The sentence of an error status without the code in front of it; "" for an OK status.
ClassMethod Said(sc As %Status) As %String
{
	If $System.Status.IsOK(sc) Quit ""
	Set text = $System.Status.GetErrorText(sc)
	If $Extract(text, 1, 7) = "ERROR #" Set text = $Piece(text, ": ", 2, *)
	Quit text
}

/// The lines of <var>file</var> without their line ends: <var>lines</var> is their number, <var>lines(n)</var> each.
ClassMethod BomLines(file As %String, Output lines) As %Status
{
	Kill lines
	Set lines = 0
	Set stream = ##class(%Stream.FileCharacter).%New()
	Set stream.TranslateTable = "UTF8", stream.LineTerminator = $Char(10)
	Set sc = stream.LinkToFile(file)
	If $$$ISERR(sc) Quit sc
	While 'stream.AtEnd {
		Set line = stream.ReadLine()
		If $Extract(line, *) = $Char(13) Set line = $Extract(line, 1, * - 1)
		If line '= "" Set lines = lines + 1, lines(lines) = line
	}
	Quit $$$OK
}

/// Writes a copy of the lines in <var>dir</var> named after <var>name</var>, with line <var>n</var> replaced by
/// <var>text</var> when <var>n</var> is given, and each line ended by <var>end</var>. Returns its path.
ClassMethod BomCopy(dir As %String, name As %String, ByRef lines, n As %Integer = 0, text As %String = "", end As %String = {$Char(13, 10)}) As %String
{
	Set path = dir_"BOM-"_name_".csv"
	Set stream = ##class(%Stream.FileCharacter).%New()
	Set stream.TranslateTable = "UTF8"
	$$$ThrowOnError(stream.LinkToFile(path))
	For i = 1:1:lines { Do stream.Write($Select(i = n: text, 1: lines(i))_end) }
	$$$ThrowOnError(stream.%Save())
	Quit path
}

/// The snapshot's row count of <var>table</var>, from <parameter>COUNTS</parameter>.
ClassMethod Count(table As %String) As %Integer
{
	For i = 1:1:$Length(..#COUNTS, ",") {
		Set pair = $Piece(..#COUNTS, ",", i)
		If $Piece(pair, ":", 1) = table Quit
	}
	Quit +$Piece(pair, ":", 2)
}

/// The 17 counts as "table count" pairs in the files' order: those of <var>counts</var>, or the snapshot's when none
/// are given.
ClassMethod Listed(ByRef counts) As %String
{
	Set text = ""
	For i = 1:1:$Length(..#COUNTS, ",") {
		Set pair = $Piece(..#COUNTS, ",", i), table = $Piece(pair, ":", 1)
		Set n = $Select($Data(counts): $Get(counts(table)), 1: $Piece(pair, ":", 2))
		Set text = text_$Select(text = "": "", 1: ", ")_table_" "_n
	}
	Quit text
}

/// Stage <code>data</code>'s row: its state in <var>state</var>, and its detail parsed as the check report, or "" when
/// the detail is not one.
ClassMethod StageReport(Output state As %String) As %DynamicObject
{
	Set state = "", report = ""
	Set row = ##class(Contrast.Data.InstallStage).KeyIdxOpen("data")
	If '$IsObject(row) Quit ""
	Set state = row.state
	Try {
		If $IsObject(row.detail) && (row.detail.Size > 0) {
			Do row.detail.Rewind()
			Set report = {}.%FromJSON(row.detail)
		}
	} Catch {
		Set report = ""
	}
	Quit report
}

/// The check <var>id</var> of a report, or an empty object.
ClassMethod Check(report As %DynamicObject, id As %String) As %DynamicObject
{
	Set iter = report.checks.%GetIterator(), found = {}
	While iter.%GetNext(, .check) { If check.id = id Set found = check }
	Quit found
}

/// Deletes one row of <code>SC_Data.</code><var>table</var>; the caller has started a transaction.
ClassMethod RemoveOne(table As %String)
{
	Set rs = ##class(%SQL.Statement).%ExecDirect(, "SELECT TOP 1 %ID FROM SC_Data."_table)
	If 'rs.%Next() $$$ThrowStatus($$$ERROR($$$GeneralError, "SC_Data."_table_" holds no row"))
	Do ..Exec("DELETE FROM SC_Data."_table_" WHERE %ID = ?", rs.%GetData(1))
}

/// Inserts a copy of one row of <code>SC_Data.</code><var>table</var> under a new <code>uid</code>; the caller has
/// started a transaction.
ClassMethod AddOne(table As %String)
{
	Set rs = ##class(%SQL.Statement).%ExecDirect(, "SELECT TOP 1 %ID FROM SC_Data."_table)
	If 'rs.%Next() $$$ThrowStatus($$$ERROR($$$GeneralError, "SC_Data."_table_" holds no row"))
	Set copy = $ClassMethod("SC.Data."_table, "%OpenId", rs.%GetData(1)).%ConstructClone(0)
	Set copy.uid = "contrast-test-"_$Job
	$$$ThrowOnError(copy.%Save())
}

/// Runs one SQL statement that changes rows, and throws when it fails.
ClassMethod Exec(sql As %String, args...)
{
	Set rs = ##class(%SQL.Statement).%ExecDirect(, sql, args...)
	If rs.%SQLCODE < 0 $$$ThrowStatus($$$ERROR($$$SQLError, rs.%SQLCODE, rs.%Message))
}

/// AC-1.2: the import is recorded once, by stage <code>workspace</code>, in the base workspace: one
/// <code>import_completed</code> audit row of generation 1, after <code>workspace_created</code> by <code>seq</code> and
/// with the same correlation id, actor <code>system</code>, the planning date of the reference, no object, and the
/// detail <code>{"stage": "data"}</code>, which points at stage <code>data</code>'s record and carries no report id.
Method TestImportAudit()
{
	Set extras = ##class(Contrast.Test.StageWorkspace).Extras()
	If '$$$AssertTrue($IsObject(extras), "the reference extras.json is readable in the instance") Quit
	Set planningDate = extras.fridayStrip.planningDate
	Set rs = ##class(%SQL.Statement).%ExecDirect(, "SELECT type, generation, seq, actor, correlationId, detail, planningDate, CASE WHEN objectType IS NULL THEN 1 ELSE 0 END AS noType, CASE WHEN objectId IS NULL THEN 1 ELSE 0 END AS noId FROM Contrast_Data.AuditEvent WHERE workspaceId = 'base' AND type IN ('import_completed', 'workspace_created') ORDER BY seq")
	If '$$$AssertEquals(rs.%SQLCODE, 0, "the base workspace's audit rows are read") Quit
	Set imports = 0, created = 0, createdSeq = "", createdCid = ""
	While rs.%Next() {
		If rs.%Get("type") = "workspace_created" {
			Set created = created + 1, createdSeq = rs.%Get("seq"), createdCid = rs.%Get("correlationId")
			Continue
		}
		Set imports = imports + 1
		Do $$$AssertEquals(rs.%Get("generation"), 1, "import_completed is of generation 1")
		Do $$$AssertTrue((createdSeq '= "") && (rs.%Get("seq") > createdSeq), "import_completed comes after workspace_created by seq")
		Do $$$AssertEquals(rs.%Get("correlationId"), createdCid, "import_completed carries the correlation id of the creation")
		Do $$$AssertEquals(rs.%Get("actor"), "system", "import_completed's actor is system")
		Do $$$AssertEquals($ZDate(rs.%Get("planningDate"), 3), planningDate, "import_completed's planning date is the reference's")
		Do $$$AssertEquals(rs.%Get("noType"), 1, "import_completed names no object type")
		Do $$$AssertEquals(rs.%Get("noId"), 1, "import_completed names no object id, so no report id")
		Set detail = {}.%FromJSON(rs.%Get("detail"))
		Do $$$AssertEquals(..Keys(detail), "stage", "import_completed's detail holds only the stage")
		Do $$$AssertEquals(detail.stage, "data", "import_completed points at stage data")
	}
	Do $$$AssertEquals(created, 1, "the base workspace was created once")
	Do $$$AssertEquals(imports, 1, "the import is recorded once")
	Set stage = ##class(Contrast.Data.InstallStage).KeyIdxOpen("data")
	Do $$$AssertTrue($IsObject(stage) && (stage.state = "done"), "stage data, which the audit row points at, is done")
}

/// AC-3.2: <code>GET /import/report</code> answers 200 through the gateway with the base workspace's context and, as
/// <code>report</code>, stage <code>data</code>'s detail exactly, holding AC-3's figures. The context is that of the
/// first start: <code>base</code>, generation 1, revision 0, plan <code>pl-1-1</code> at plan revision 1, the planning
/// date of the reference, the plan's rules digest, the snapshot <code>crunchco-2026-12-11</code>, not read-only, no
/// expiry.
Method TestCheckReportRoute()
{
	Set extras = ##class(Contrast.Test.StageWorkspace).Extras()
	If '$$$AssertTrue($IsObject(extras), "the reference extras.json is readable in the instance") Quit
	Set sc = ..Get("/import/report", .status, .body)
	If '$$$AssertStatusOK(sc, "GET /import/report answers") Quit
	If '$$$AssertEquals(status, 200, "GET /import/report answers 200") Quit
	Set context = body.context
	If '$$$AssertTrue($IsObject(context), "the answer carries context") Quit
	Set rs = ##class(%SQL.Statement).%ExecDirect(, "SELECT rulesHash FROM Contrast_Data.PlanRun WHERE workspaceId = 'base' AND id = 'pl-1-1'")
	Set rulesHash = $Select(rs.%Next(): rs.%Get("rulesHash"), 1: "")
	Do $$$AssertEquals(context.workspaceId, "base", "context: workspace base")
	Do $$$AssertEquals(context.kind, "base", "context: kind base")
	Do $$$AssertEquals(context.scenario, "friday", "context: scenario friday")
	Do $$$AssertEquals(context.state, "active", "context: state active")
	Do $$$AssertEquals(context.%GetTypeOf("generation") _ " " _ context.generation, "number 1", "context: generation 1")
	Do $$$AssertEquals(context.%GetTypeOf("revision") _ " " _ context.revision, "number 0", "context: revision 0")
	Do $$$AssertEquals(context.planId, "pl-1-1", "context: plan pl-1-1")
	Do $$$AssertEquals(context.%GetTypeOf("planRevision") _ " " _ context.planRevision, "number 1", "context: plan revision 1")
	Do $$$AssertEquals(context.planningDate, extras.fridayStrip.planningDate, "context: the reference's planning date")
	Do $$$AssertTrue((rulesHash '= "") && (context.rulesHash = rulesHash), "context: the plan's rules digest")
	Do $$$AssertEquals(context.snapshotId, "crunchco-2026-12-11", "context: the snapshot")
	Do $$$AssertEquals(context.%GetTypeOf("readOnly") _ " " _ context.readOnly, "boolean 0", "context: not read-only")
	Do $$$AssertEquals(context.%GetTypeOf("expiresAt"), "null", "context: no expiry")
	Set sc = ##class(Contrast.Stage.Data).Report(.stored)
	If '$$$AssertStatusOK(sc, "stage data's report is read") Quit
	Set report = body.report
	If '$$$AssertTrue($IsObject(report), "the answer carries report") Quit
	Do $$$AssertEquals(report.%ToJSON(), stored.%ToJSON(), "report is stage data's detail exactly")
	Do $$$AssertEquals(report.errors, 0, "report: no error check failed")
	Do $$$AssertEquals(report.%GetTypeOf("snapshotMatch") _ " " _ report.snapshotMatch, "boolean 1", "report: the snapshot matches")
	Set expected = ..Expected(), iter = report.checks.%GetIterator()
	While iter.%GetNext(, .check) {
		Set want = expected.%Get(check.id)
		If '$IsObject(want) Continue
		Do $$$AssertEquals(..Figure(check.actual), ..Figure(want.figure), check.id_": the snapshot's figure")
	}
}

/// Every check's severity and figure on the snapshot, and every example the snapshot's description cites for it, as
/// "id prefix:reason", each of which the check must list.
ClassMethod Expected() As %DynamicObject
{
	Set expected = {
		"IC-01": {"severity": "error", "figure": {"matched": 17, "files": 17}},
		"IC-02": {"severity": "error", "figure": {"locations.csv": 17, "carriers.csv": 3, "products.csv": 24, "customers.csv": 10, "suppliers.csv": 6, "inventoryThresholds.csv": 24, "productInventory.csv": 120, "salesOrders.csv": 3620, "salesOrderLines.csv": 7161, "salesShipments.csv": 4204, "salesShipmentLines.csv": 6625, "purchaseOrders.csv": 1510, "purchaseOrderLines.csv": 2974, "supplyShipments.csv": 1777, "supplyShipmentLines.csv": 2786, "demandPlan.csv": 38, "BOM.csv": 39}},
		"IC-03": {"severity": "error", "figure": 0},
		"IC-04": {"severity": "error", "figure": 0},
		"IC-05": {"severity": "error", "figure": 0},
		"IC-06": {"severity": "error", "figure": 0},
		"IC-07": {"severity": "error", "figure": 0},
		"IC-08": {"severity": "info", "figure": {"decimal": 91, "whole": 29}, "examples": ["aa0ef143:"]},
		"IC-09": {"severity": "info", "figure": 1, "examples": ["3a96c0df:empty"]},
		"IC-10": {"severity": "error", "figure": {"lots": 120, "units": 122783, "parts": 16, "locations": 1}},
		"IC-11": {"severity": "error", "figure": {"expiredLots": 8, "expiredUnits": 5091, "windowLots": 54, "windowUnits": 64569, "eligibleLots": 58, "eligibleUnits": 53123}, "examples": ["e8df585d:"]},
		"IC-12": {"severity": "error", "figure": {"withExpiry": 120, "lots": 120}},
		"IC-13": {"severity": "error", "figure": {"closed": 2950, "open": 400, "fullShip": 150, "partialShip": 120}},
		"IC-14": {"severity": "error", "figure": {"total": 504, "open": 400, "partialShip": 104}},
		"IC-15": {"severity": "warning", "figure": 16, "examples": ["7d40f396:"]},
		"IC-16": {"severity": "warning", "figure": 34, "examples": ["12879be1:", "074e7c7b:"]},
		"IC-17": {"severity": "error", "figure": 916},
		"IC-18": {"severity": "info", "figure": {"total": 380, "onClosed": 346, "onPartialShip": 34}, "examples": ["a3251b8f:zero"]},
		"IC-19": {"severity": "info", "figure": 0},
		"IC-20": {"severity": "error", "figure": {"shipped": 270, "delivered": 3934}},
		"IC-21": {"severity": "error", "figure": {"shipped": 110, "delivered": 1667}},
		"IC-22": {"severity": "info", "figure": {"pastEta": 48, "pastCommitted": 22}, "examples": ["b92202a7:"]},
		"IC-23": {"severity": "error", "figure": {"onTimeRequested": 1381, "onTimeCommitted": 994, "delivered": 1667}},
		"IC-24": {"severity": "error", "figure": {"rows": 39, "baskets": 8, "parts": 16}},
		"IC-25": {"severity": "error", "figure": 0},
		"IC-26": {"severity": "error", "figure": 0},
		"IC-27": {"severity": "info", "figure": {"product": 8, "part": 16}},
		"IC-28": {"severity": "info", "figure": 17563},
		"IC-29": {"severity": "warning", "figure": {"nullOrZero": 120, "lots": 120}},
		"IC-30": {"severity": "error", "figure": 2},
		"IC-31": {"severity": "info", "figure": {"row4": 5, "row5": 8, "row9": 1, "row10": 67, "row11": 999, "row12": 48, "row13": 126, "row16": 24}, "examples": ["94ea57b8:", "a5557b72:", "c535e132:"]}
	}
	// IC-11's bands follow the reading of the shelf life's last day: with counts, the lots expiring on the last day are
	// eligible rather than inside the window.
	If ##class(Contrast.Setup).Setting("CONTRAST_SHELF_LIFE_LAST_DAY") = "counts" {
		Set expected."IC-11".figure = {"expiredLots": 8, "expiredUnits": 5091, "windowLots": 51, "windowUnits": 61189, "eligibleLots": 61, "eligibleUnits": 56503}
	}
	Quit expected
}

/// A figure as comparable text: a number as it is, an object of named integers as "name=value" pairs sorted by name.
ClassMethod Figure(figure) As %String
{
	If '$IsObject(figure) Quit figure
	Set iter = figure.%GetIterator()
	While iter.%GetNext(.name, .value) { Set sorted(name) = value }
	Set text = "", name = ""
	For { Set name = $Order(sorted(name)) Quit:name=""  Set text = text_$Select(text = "": "", 1: ",")_name_"="_sorted(name) }
	Quit "{"_text_"}"
}

/// The field names of <var>object</var>, sorted and comma separated.
ClassMethod Keys(object As %DynamicObject) As %String
{
	If '$IsObject(object) Quit ""
	Set iter = object.%GetIterator()
	While iter.%GetNext(.name) { Set sorted(name) = "" }
	Set text = "", name = ""
	For { Set name = $Order(sorted(name)) Quit:name=""  Set text = text_$Select(text = "": "", 1: ",")_name }
	Quit text
}

/// Whether <var>check</var>'s examples list an id starting with <var>prefix</var>, with <var>reason</var> (empty for
/// null).
ClassMethod Lists(check As %DynamicObject, prefix As %String, reason As %String) As %Boolean
{
	Set iter = check.examples.%GetIterator(), found = 0
	While iter.%GetNext(, .example) {
		If ($Extract(example.id, 1, $Length(prefix)) = prefix) && ($Select(example.%GetTypeOf("reason") = "null": "", 1: example.reason) = reason) Set found = 1
	}
	Quit found
}

/// The row count of each of the 17 tables, by table name.
ClassMethod Counted(Output counts)
{
	Kill counts
	For i = 1:1:$Length(..#COUNTS, ",") {
		Set table = $Piece($Piece(..#COUNTS, ",", i), ":", 1)
		Set rs = ##class(%SQL.Statement).%ExecDirect(, "SELECT COUNT(*) FROM SC_Data."_table)
		If rs.%Next() Set counts(table) = +rs.%GetData(1)
	}
}

/// The lines of <code>SHA256SUMS</code> in <var>folder</var>, by file name.
ClassMethod Sums(folder As %String, Output sums) As %Status
{
	Kill sums
	Set stream = ##class(%Stream.FileCharacter).%New()
	Set sc = stream.LinkToFile(folder_"SHA256SUMS")
	If $$$ISERR(sc) Quit sc
	If 'stream.Size Quit $$$ERROR($$$GeneralError, "no SHA256SUMS in "_folder)
	While 'stream.AtEnd {
		Set line = $ZStrip(stream.ReadLine(), "<>W", $Char(13))
		If line '= "" Set sums($Piece(line, " ", *)) = $Piece(line, " ", 1)
	}
	Quit $$$OK
}

/// The SHA-256 of a file's bytes, in lower-case hex.
ClassMethod Sha(path As %String) As %String
{
	Set stream = ##class(%Stream.FileBinary).%New()
	If $$$ISERR(stream.LinkToFile(path)) Quit ""
	Set hash = $System.Encryption.SHAHashStream(256, stream, .sc)
	If $$$ISERR(sc) Quit ""
	Set hex = ""
	For i = 1:1:$Length(hash) { Set hex = hex_$ZConvert($Translate($Justify($ZHex($Ascii(hash, i)), 2), " ", "0"), "L") }
	Quit hex
}

/// The state of check <var>id</var> in a readiness answer.
ClassMethod CheckState(body As %DynamicObject, id As %String) As %String
{
	Set state = ""
	If '$IsObject(body) || '$IsObject(body.checks) Quit ""
	Set iter = body.checks.%GetIterator()
	While iter.%GetNext(, .check) { If check.id = id Set state = check.state }
	Quit state
}

/// A GET of one of our routes, at the address instance tests call them. <var>body</var> is the parsed answer.
ClassMethod Get(path As %String, Output status As %Integer, Output body As %DynamicObject) As %Status
{
	Set status = "", body = ""
	Try {
		Set url = ##class(Contrast.Test.Health).Base()_path
		Set rest = $Piece(url, "://", 2), host = $Piece(rest, "/", 1)
		Set request = ##class(%Net.HttpRequest).%New()
		Set request.Server = $Piece(host, ":", 1), request.Timeout = 10
		If $Piece(host, ":", 2) '= "" Set request.Port = $Piece(host, ":", 2)
		Set sc = request.Get("/"_$Piece(rest, "/", 2, *))
		If $$$ISERR(sc) Quit
		Set status = request.HttpResponse.StatusCode
		Set body = {}.%FromJSON(request.HttpResponse.Data)
	} Catch ex {
		Set sc = ex.AsStatus()
	}
	Quit sc
}

}
