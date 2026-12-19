/// <p><b>In short.</b> Proves the first start: the stages and their records, readiness against those records, a load
/// that died and the install's own pieces. <code>scripts/checks/run.sh</code> runs each test method on the fixture its
/// row of the id table names. It never holds a fixed list of failing checks, and a test that changes the instance puts
/// it back.</p>
/// Instance tests of the first start: the stages and their records, readiness against those records, a load that died,
/// and the install's own pieces (the checks before install, stage code's steps, the cubes, the dashboard).
/// <p><method>TestStages</method> and <method>TestReadiness</method> run on a fresh first start;
/// <method>TestDiedLoad</method> and then <method>TestReadiness</method> on a second fresh start that
/// <method>PrepareDiedLoad</method> has left as a load that died. They assert what the records say and hold no fixed
/// list of failing checks, so they keep passing as later stages arrive. The other test methods change the instance
/// and put it back, and run on an instance of their own.</p>
Class Contrast.Test.Setup Extends %UnitTest.TestCase
{

/// The uid of the row <method>PrepareDiedLoad</method> leaves in one of the product's tables.
Parameter DIEDLOADUID = "CONTRAST-DIED-LOAD";

/// The file in which fixture F8-load0 keeps a checksum of every <code>SC_Data</code> table, taken before the install
/// (<method>Sums</method> gives the same lines).
Parameter SUMSFILE = "/durable/fixture/sc-data-sums.txt";

/// The first-start stages in their order.
ClassMethod Stages() As %List
{
	Quit $ListBuild("instance", "ipm", "code", "data", "workspace", "product_loop")
}

/// The stage each readiness check waits on.
ClassMethod CheckStage(check As %String) As %String
{
	Quit $Case(check, "data": "data", "python": "code", "plan": "workspace", "bi": "product_loop", "production": "product_loop", "handoffs": "code", "mode": "code", : "")
}

/// The package manager's install with no data (no <code>-Dload</code>, load mode 0) on an instance whose 16 tables
/// the product's loader filled from the supplied files and whose BOM is empty (fixture F8-load0): Contrast is
/// installed, on the package manager's route, its page answers, from the class that serves its folder on this route
/// (<method>PageByItsClass</method>), and nothing of the product's data changed (the 17
/// tables hold the loader's counts and an empty BOM, and every <code>SC_Data</code> table's row count and checksum
/// are those the fixture kept before the install). Stage data has checked the tables as it found them and failed on
/// IC-26 alone, since a basket on an open order has no row in the bill of materials; the two stages after it have not
/// run. An install run again would leave the failed stage waiting without its old line. The wait the install ends
/// with prints the line of each stage up to data, data's own line, and the line that
/// says to do what that line says; readiness answers 503, and its check <code>data</code> names what loads the BOM,
/// read once no answer kept from before the stages ended can be served. It changes nothing, so it runs first on that
/// fixture.
Method TestIpmNoData()
{
	Do $$$AssertNotEquals($Get(^Contrast.Config("route")), "docker", "the package manager's route")
	Do $$$AssertTrue(##class(%IPM.Storage.Module).NameExists("contrast"), "the package manager lists the module")
	Do $$$AssertEquals(##class(Contrast.Setup).Setting("CONTRAST_LOAD_DATA"), "0", "installed with no load parameter: load mode 0")
	Do $$$AssertEquals(..PageStatus("/contrast/index.html"), 200, "the page answers")
	Do ..PageByItsClass()

	Do ##class(Contrast.Test.Import).Counted(.counts)
	Set want = $Replace(##class(Contrast.Test.Import).Listed(), "BOM "_##class(Contrast.Test.Import).Count("BOM"), "BOM 0")
	Do $$$AssertEquals(##class(Contrast.Test.Import).Listed(.counts), want, "the 16 tables hold the loader's rows and the BOM is empty, as before the install")
	Set kept = ..SumsKept(.before, .columns)
	If $$$AssertTrue(kept >= 17, "the fixture kept a checksum of each SC_Data table before the install: "_kept_" tables") {
		Do ..Sums(.after, .columns)
		Set differ = ..SumsDiffer(.before, .after)
		Do $$$AssertEquals(differ, "", "every SC_Data table has the rows, and in its columns the checksum, it had before the install"_$Select(differ = "": "", 1: ": "_$Extract(differ, 1, 900)))
	}

	For stage = "instance", "ipm", "code", "data", "workspace", "product_loop" {
		Set row = ##class(Contrast.Data.InstallStage).KeyIdxOpen(stage)
		Set state(stage) = $Select($IsObject(row): row.state, 1: ""), detail(stage) = ""
		If $IsObject(row) && $IsObject(row.detail) {
			Do row.detail.Rewind()
			While 'row.detail.AtEnd { Set detail(stage) = detail(stage)_row.detail.Read(32000) }
		}
	}
	Do $$$AssertEquals(state("instance")_" "_detail("instance"), "done existing instance: the install checks passed", "stage instance")
	Do $$$AssertTrue((state("ipm") = "done") && (detail("ipm") ? 1"package manager "1.E1" already installed"), "stage ipm: "_state("ipm")_" "_detail("ipm"))
	Do $$$AssertEquals(state("code")_" "_detail("code"), "done application loaded", "stage code")
	Do $$$AssertEquals(state("data"), "failed", "stage data failed")
	Do $$$AssertEquals(state("workspace")_"|"_state("product_loop"), "|", "and the stages after it did not run")
	Set report = ##class(Contrast.Test.Import).StageReport()
	If $$$AssertTrue($IsObject(report), "stage data's detail is the check report") {
		Do $$$AssertEquals(report.mode_" "_report.errors, "existing 1", "the tables checked as they were found, one error check failed")
		Do $$$AssertEquals(##class(Contrast.Test.Import).Check(report, "IC-26").result, "failed", "IC-26 is the one")
	}

	// An install run again over this one makes the failed stage wait again, without its old line: the wait then prints
	// the stages before it and no line of the earlier attempt. Tried inside a transaction that is rolled back.
	TStart
	Do ##class(Contrast.Setup).WaitAgain()
	Set row = ##class(Contrast.Data.InstallStage).KeyIdxOpen("data"), again = row.state_"|"_row.detail.Size
	Kill row
	Do ##class(Contrast.Health).StageStates(.states)
	Set check = ##class(Contrast.Health).Check("data", .states)
	TRollback 1
	Do $$$AssertEquals(again, "pending|0", "an install run again leaves the failed stage waiting, without the earlier attempt's line")
	Do $$$AssertEquals(states("data")_" "_check.detail, "pending stage data not done", "and readiness says it is not done, no more")
	Do $$$AssertEquals(##class(Contrast.Data.InstallStage).KeyIdxOpen("data").state, "failed", "the row is as the install left it again")

	Set sc = ..Waited(.lines)
	Do $$$AssertStatusNotOK(sc, "the wait ends stopped")
	Set want = $ListBuild(
		"contrast stage instance done Ns existing instance: the install checks passed",
		"contrast stage ipm done Ns "_detail("ipm"),
		"contrast stage code done Ns application loaded",
		"contrast stage data failed Ns "_##class(Contrast.Setup).Brief("data", detail("data")),
		"contrast stopped at stage data: do what the line above says, then run the install again")
	Do $$$AssertEquals($ListToString(lines, "|"), $ListToString(want, "|"), "the wait's lines: "_$ListToString(lines, "|"))
	Do $$$AssertTrue($ListGet(lines, 4) [ "(IC-26)", "data's line names the check that failed")

	// Readiness keeps an answer for a few seconds, and the one kept now may be the install's own, computed while stage
	// data still ran. Wait until no answer computed before this point is kept, so the one read is of the stage as it
	// ended.
	Do $$$AssertTrue(..ReadinessFresh(), "the readiness answer kept is one computed after the install's stages ended")
	Set answer = ##class(Contrast.Health).Answer()
	Do $$$AssertNotEquals(answer.state, "ok", "readiness is not ok: "_answer.state)
	Set data = "", iter = answer.checks.%GetIterator()
	While iter.%GetNext(, .check) { Set:check.id="data" data = check }
	If $$$AssertTrue($IsObject(data), "readiness has a check data") {
		Do $$$AssertNotEquals(data.state, "pass", "check data fails")
		Do $$$AssertTrue(data.detail [ ##class(Contrast.Stage.Data).BomInstruction(), "and names what loads the BOM: "_data.detail)
		Do $$$AssertTrue(data.detail [ "-Dload=bom", "the package manager's load parameter")
	}
	Set sc = ##class(Contrast.Test.API).Http("GET", "/health/ready", "c-test-ipm-no-data", .status, .headers, .text)
	Do $$$AssertEquals(status, 503, "the readiness route answers 503")
}

/// Waits until the readiness answer <class>Contrast.Health</class> would serve is not one computed before this call:
/// the answer kept began to be computed at or after it (an answer begun before it and stored after it still read the
/// instance as it was before), or it was stored long enough ago not to be served again (its
/// <parameter>INTERVAL</parameter> seconds). Each look is made holding the store's lock, which readiness holds while it
/// computes an answer to store, so no answer begun before this call can be stored after a look that says so. That takes
/// at most those seconds and the 10 seconds readiness waits for the lock, since nothing else ends the older answer's
/// time. An answer stored without the time it began is judged by the time it was stored. Returns 1 when it is so, 0 when
/// it is not by the end of that time and a little more.
ClassMethod ReadinessFresh() As %Boolean
{
	Set from = ..UtcSeconds(), interval = ##class(Contrast.Health).#INTERVAL, fresh = 0
	For step = 0:1:(interval + 11) * 20 {
		Lock +^Contrast.Health("ready"):0
		If $Test {
			Set stored = $Get(^Contrast.Health("ready")), kept = $ListGet(stored, 1, from), began = $ListGet(stored, 3, kept)
			Set fresh = (began '< from) || ((..UtcSeconds() - kept) '< interval)
			Lock -^Contrast.Health("ready")
		}
		Quit:fresh
		Hang 0.05
	}
	Quit fresh
}

/// The seconds since the start of $ZTimeStamp's count, as readiness stores the time of the answer it keeps.
ClassMethod UtcSeconds() As %Numeric
{
	Set now = $ZTimeStamp
	Quit ($Piece(now, ",", 1) * 86400) + $Piece(now, ",", 2)
}

/// A checksum of each table of schema <code>SC_Data</code>, in <var>sums</var> by table name: its row count, a space,
/// and a SHA-256 in Base64 chained over its rows in ID order, each row the list of its ID and its columns as SQL returns
/// them; <code>error</code> for a table that cannot be read. The columns are those named in <var>columns</var> for the
/// table (comma separated), so a column added since does not count; every column when it names none. Fixture
/// F8-load0 takes the same before the install, with every column, and keeps it in <parameter>SUMSFILE</parameter>.
ClassMethod Sums(Output sums, ByRef columns)
{
	Kill sums
	Set rs = ##class(%SQL.Statement).%ExecDirect(, "SELECT TABLE_NAME FROM INFORMATION_SCHEMA.TABLES WHERE TABLE_SCHEMA = 'SC_Data' AND TABLE_TYPE = 'BASE TABLE' ORDER BY TABLE_NAME")
	While rs.%Next() {
		Set table = rs.%Get("TABLE_NAME"), hash = "", n = 0, list = "*"
		If $Get(columns(table)) '= "" {
			Set list = "", names = $ListFromString(columns(table)), p = 0
			While $ListNext(names, p, name) { Set list = list_$Select(list = "": "", 1: ", ")_""""_name_"""" }
		}
		Set rows = ##class(%SQL.Statement).%ExecDirect(, "SELECT %ID, "_list_" FROM SC_Data."_table_" ORDER BY %ID")
		If rows.%SQLCODE < 0 {
			Set sums(table) = "error"
			Continue
		}
		Set count = rows.%GetMetadata().columnCount
		While rows.%Next() {
			Set row = ""
			For i = 1:1:count { Set row = row_$ListBuild(rows.%GetData(i)) }
			Set hash = $System.Encryption.SHAHash(256, hash_row), n = n + 1
		}
		Set sums(table) = n_" "_$System.Encryption.Base64Encode(hash, 1)
	}
}

/// The checksums fixture F8-load0 kept in <parameter>SUMSFILE</parameter>, one line per table (name, count,
/// checksum and its columns comma separated, apart by spaces), in <var>sums</var> as <method>Sums</method> gives
/// them and the columns in <var>columns</var>; returns how many tables.
ClassMethod SumsKept(Output sums, Output columns) As %Integer
{
	Kill sums, columns
	Set n = 0
	Quit:'##class(%File).Exists(..#SUMSFILE) 0
	Set stream = ##class(%Stream.FileCharacter).%New()
	Quit:$$$ISERR(stream.LinkToFile(..#SUMSFILE)) 0
	While 'stream.AtEnd {
		Set line = stream.ReadLine()
		Continue:line=""
		Set table = $Piece(line, " "), sums(table) = $Piece(line, " ", 2, 3), columns(table) = $Piece(line, " ", 4), n = n + 1
	}
	Quit n
}

/// The tables whose entry differs between <var>a</var> and <var>b</var>, or is in only one, each with both entries;
/// "" when none.
ClassMethod SumsDiffer(ByRef a, ByRef b) As %String
{
	Set out = "", table = ""
	For {
		Set table = $Order(a(table), 1, value)
		Quit:table=""
		Set:$Get(b(table), "absent")'=value out = out_"; "_table_" "_value_" then "_$Get(b(table), "absent")
	}
	For {
		Set table = $Order(b(table), 1, value)
		Quit:table=""
		Set:'$Data(a(table)) out = out_"; "_table_" absent then "_value
	}
	Quit $Extract(out, 3, *)
}

/// The lines <method>Contrast.Setup.Wait</method> prints, each stage's seconds written <code>Ns</code>; returns its
/// status.
ClassMethod Waited(Output lines As %List) As %Status
{
	Set lines = "", io = $IO, file = ##class(%File).TempFilename("txt")
	Open file:"WNS":5
	If '$Test Quit $$$ERROR($$$GeneralError, "the file for the wait's lines could not be opened")
	Try {
		Use file
		Set sc = ##class(Contrast.Setup).Wait(60)
	} Catch ex {
		Set sc = ex.AsStatus()
	}
	Use io
	Close file
	Set stream = ##class(%Stream.FileCharacter).%New()
	Do stream.LinkToFile(file)
	While 'stream.AtEnd {
		Set line = stream.ReadLine()
		Continue:line=""
		If line ? 1"contrast stage "1.(1L,1"_")1" "1.L1" "1.N1"s ".E {
			Set $Piece(line, " ", 5) = "Ns"
		}
		Set lines = lines_$ListBuild(line)
	}
	Do ##class(%File).Delete(file)
	Quit sc
}

/// The lines <method>Contrast.Setup.Verify</method> prints; returns its status.
ClassMethod Verified(Output lines As %List) As %Status
{
	Set lines = "", io = $IO, file = ##class(%File).TempFilename("txt")
	Open file:"WNS":5
	If '$Test Quit $$$ERROR($$$GeneralError, "the file for the verification's lines could not be opened")
	Try {
		Use file
		Set sc = ##class(Contrast.Setup).Verify()
	} Catch ex {
		Set sc = ex.AsStatus()
	}
	Use io
	Close file
	Set stream = ##class(%Stream.FileCharacter).%New()
	Do stream.LinkToFile(file)
	While 'stream.AtEnd {
		Set line = stream.ReadLine()
		Set:line'="" lines = lines_$ListBuild(line)
	}
	Do ##class(%File).Delete(file)
	Quit sc
}

/// The status the page at <var>path</var> answers through the gateway, or 0 when there is no answer.
ClassMethod PageStatus(path As %String) As %Integer
{
	Set request = ##class(%Net.HttpRequest).%New()
	Set request.Server = $Piece($Piece(##class(Contrast.Test.Health).Base(), "/", 3), ":"), request.Timeout = 30
	If $$$ISERR(request.Get(path)) Quit 0
	Quit request.HttpResponse.StatusCode
}

/// The 17 tables the data load fills: 16 by the product's loader and the BOM by ours.
ClassMethod DataTables() As %List
{
	Quit $ListBuild("Location", "Carrier", "Product", "Customer", "Supplier", "InventoryThreshold", "ProductInventory", "SalesOrder", "SalesOrderLine", "SalesShipment", "SalesShipmentLine", "PurchaseOrder", "PurchaseOrderLine", "SupplyShipment", "SupplyShipmentLine", "DemandPlan", "BOM")
}

/// Leaves the instance as a start whose data load died part way: one row in one of the 17 tables, and stage
/// <code>data</code>'s record <code>running</code>. Run between the two starts of the died load, after a first start
/// that loaded nothing. It notes how many <code>%SQL_Diag</code> results there are, so the test can tell that the next
/// start ran no load.
ClassMethod PrepareDiedLoad() As %Status
{
	Set sc = $$$OK
	Try {
		Set rs = ##class(%SQL.Statement).%ExecDirect(, "INSERT INTO SC_Data.Carrier (uid, name) VALUES (?, ?)", ..#DIEDLOADUID, "Left by a load that died")
		If rs.%SQLCODE < 0 {
			Set sc = $$$ERROR($$$GeneralError, "inserting the row into SC_Data.Carrier: SQLCODE " _ rs.%SQLCODE _ " " _ rs.%Message)
			Quit
		}
		Set rs = ##class(%SQL.Statement).%ExecDirect(, "UPDATE Contrast_Data.InstallStage SET state = 'running' WHERE stage = 'data'")
		If (rs.%SQLCODE < 0) || (rs.%ROWCOUNT '= 1) {
			Set sc = $$$ERROR($$$GeneralError, "setting stage data's record to running: SQLCODE " _ rs.%SQLCODE _ ", " _ rs.%ROWCOUNT _ " rows")
			Quit
		}
		Set ^Contrast.Test("diedLoad", "sqlDiag") = ..DiagCount()
	} Catch ex {
		Set sc = ex.AsStatus()
	}
	Quit sc
}

/// Stages instance, ipm, code and data are done, in that order; stage code recorded the engine's version and its
/// checks pass; and no enabled user keeps an expired password or the image's default password.
Method TestStages()
{
	Set last = ""
	For i = 1:1:4 {
		Set stage = $List(..Stages(), i)
		Do ..Record(stage, .state, .startedAt, .endedAt, .detail)
		Do $$$AssertEquals(state, "done", "stage " _ stage _ " is done: " _ $Extract(detail, 1, 300))
		Do $$$AssertTrue((last = "") || (endedAt ] last) || (endedAt = last), "stage " _ stage _ " ended after the stage before it (" _ endedAt _ ", " _ last _ ")")
		Set last = endedAt
	}
	Do $$$AssertEquals($Get(^Contrast.Config("engineVersion")), "1.0.0", "stage code recorded engine version 1.0.0")
	Set sc = ##class(Contrast.Stage.Code).Verify(.detail)
	Do $$$AssertStatusOK(sc, "stage code's checks pass: " _ detail)
	Do ..UsersChecked()
}

/// Which stage lines the wait holds back while an install's last stages wait or run, and
/// the details a person reads on the progress lines of a first start at the default settings, word for word, for each
/// stage that is done: each at most 80 characters, with no internal word. Stage data's line is the one its report
/// gives through <method>Brief</method> of <class>Contrast.Setup</class>; stage workspace's carries its plan's figures.
Method TestStageLines()
{
	// While an install's last stages wait or run, the line of a later stage that an earlier install left done waits
	// until this install has checked it; a row this install wrote, a failed row and the first three stages do not wait,
	// and with no install under way nothing waits.
	Set began = "2026-12-11 10:00:00"
	For case = "data|done|2026-12-11 09:59:59|1", "workspace|done|2026-12-10 23:00:00|1", "product_loop|done|2026-12-11 09:00:00|1", "data|done|2026-12-11 10:00:00|0", "data|done|2026-12-11 10:00:07|0", "data|failed|2026-12-11 09:59:59|0", "code|done|2026-12-11 09:59:59|0", "instance|done|2026-12-11 09:00:00|0" {
		Do $$$AssertEquals(##class(Contrast.Setup).Unchecked($Piece(case, "|", 1), $Piece(case, "|", 2), $Piece(case, "|", 3), began), +$Piece(case, "|", 4), "an install begun at "_began_": the line of "_$Piece(case, "|", 1)_", "_$Piece(case, "|", 2)_" at "_$Piece(case, "|", 3)_", waits: "_$Piece(case, "|", 4))
	}
	Do $$$AssertEquals(##class(Contrast.Setup).Unchecked("data", "done", "2026-12-11 09:59:59", ""), 0, "with no install under way no line waits")
	Set want("instance") = $Select($System.Util.GetEnviron("CONTRAST_ADMIN_PASSWORD") '= "": "admin password set from CONTRAST_ADMIN_PASSWORD", 1: "admin password generated")
	Set want("ipm") = "package manager 0.10.10 installed from vendor/ipm"
	Set want("code") = "application loaded"
	Set want("product_loop") = "Contrast's items running in Supply Chain Orchestrator's production"
	For i = 1:1:$ListLength(..Stages()) {
		Set stage = $List(..Stages(), i)
		Do ..Record(stage, .state, , , .detail)
		If state '= "done" {
			Do $$$LogMessage("stage " _ stage _ " is " _ $Select(state = "": "not recorded", 1: state) _ "; its line is judged once it is done")
			Continue
		}
		If stage = "data" {
			Set report = {}.%FromJSON(detail)
			Set want("data") = $Select(report.mode = "existing": "data present", 1: "contest data loaded") _ ": 31 of 31 checks passed"
			Set detail = ##class(Contrast.Setup).Brief("data", detail)
		} ElseIf stage = "workspace" {
			Set rs = ##class(%SQL.Statement).%ExecDirect(, "SELECT p.openOrders, p.readyOrders, p.shortOrders, p.noLastingStockOrders, p.releasedOrders FROM Contrast_Data.Workspace w JOIN Contrast_Data.PlanRun p ON p.workspaceId = w.id AND p.id = w.currentPlanId WHERE w.id = 'base'")
			If rs.%Next() {
				Set want("workspace") = rs.%Get("openOrders") _ " open orders: " _ rs.%Get("readyOrders") _ " ready, " _ rs.%Get("shortOrders") _ " short, " _ rs.%Get("noLastingStockOrders") _ " whose stock expires too soon" _ $Select(+rs.%Get("releasedOrders"): ", " _ rs.%Get("releasedOrders") _ " released", 1: "")
			} Else {
				Set want("workspace") = "base workspace ready (its plan could not be read)"
			}
		}
		Do $$$AssertEquals(detail, want(stage), "stage " _ stage _ "'s line")
		Do $$$AssertTrue($Length(detail) <= 80, "stage " _ stage _ "'s line is at most 80 characters (" _ $Length(detail) _ ")")
		Set internal = ""
		For word = "mode", "check report", "Contrast.", "Run", "Verify" {
			If detail [ word Set internal = internal _ $Select(internal = "": "", 1: ", ") _ word
		}
		Do $$$AssertEquals(internal, "", "stage " _ stage _ "'s line holds no internal word")
	}
}

/// The verification run after an install: on a ready instance every line but the last starts
/// <code>contrast verify: </code>, nothing is reported missing, the classes line counts every class compiled, the data
/// files match their checksums, the rows are the snapshot's, and the last line gives the base plan's figures. With one
/// readiness check failing in the answer it reads, the first part named is that check, in its plain name, and the last
/// line says not ready. A data file missing is put right in the route's own words: on Docker the container made again
/// from its image, on the package manager's route the install again while stage data has not loaded the data and a
/// fresh instance once it has, unless stage data failed and says itself what to do, when the last line is that
/// stage's own line, whole; one file is named, and of several the count and
/// the first, in a last line that is never cut. The stages line says what the stages' rows say, even when a readiness
/// answer stored before a stage ended is still fresh. The data's line says how many of the data's checks passed.
/// The page is checked as it is now, its entry file included (<method>PageChecked</method>).
Method TestVerifyLines()
{
	// An answer kept from before this test (a test before it may have changed a setting for its own time) is not read.
	Do $$$AssertTrue(..ReadinessFresh(), "the readiness answer read is one computed for this test")
	Set answer = ##class(Contrast.Health).Answer()
	If answer.state '= "ok" {
		Do $$$AssertEquals(answer.state, "ok", "the instance is ready before its verification is read")
		Quit
	}
	Set lines = ##class(Contrast.Setup).VerifyLines(answer, .failed)
	Do $$$AssertEquals(failed, "", "nothing is missing on a ready instance")
	For i = 1:1:$ListLength(lines) - 1 {
		Do $$$AssertTrue($Extract($List(lines, i), 1, 17) = "contrast verify: ", "line " _ i _ " starts with contrast verify: (" _ $List(lines, i) _ ")")
	}
	Set text = $ListToString(lines, $Char(10))
	Do $$$AssertTrue(text [ "contrast verify: classes: ", "a line counts the classes")
	// The classes' line says how many are the package's own, as the uninstall counts them, and how many are generated.
	Set line = ""
	For i = 1:1:$ListLength(lines) { Set:$Extract($List(lines, i), 1, 26)="contrast verify: classes: " line = $List(lines, i) }
	If $$$AssertTrue(line ? 1"contrast verify: classes: "1.N1" of "1.N1" compiled: "1.N1" of the package and "1.N1" generated from them", "the classes' line: "_line) {
		Set all = +$Piece(line, " of ", 2), own = +$Piece(line, "compiled: ", 2), made = +$Piece(line, " and ", 2)
		Do $$$AssertEquals(own + made, all, "the two kinds add up to the classes compiled")
		// The uninstall removes every class of the package's own but the one that runs it.
		Set removes = 0, p = 0, classes = ##class(Contrast.Uninstall).Classes()
		While $ListNext(classes, p, class) {
			Continue:$Extract(class, 1, 14)="Contrast.Test."
			Set rs = ##class(%SQL.Statement).%ExecDirect(, "SELECT GeneratedBy FROM %Dictionary.ClassDefinition WHERE Name = ?", class)
			If rs.%Next() && (rs.%Get("GeneratedBy") = "") Set removes = removes + 1
		}
		Do $$$AssertEquals(own, removes + 1, "the package's own count is the uninstall's, and the class that runs the uninstall")
	}
	// The file that keeps the generated passwords is named by its whole path, and no password is.
	Set users = ##class(Contrast.Stage.Code).UsersFile()
	Do $$$AssertTrue(text [ ("contrast verify: passwords: contrast_viewer's, for the dashboard, and those of Contrast's other users are in "_users), "a line names the passwords' file: "_users)
	Set password = ##class(Contrast.Stage.Code).ViewerPassword()
	Do $$$AssertTrue((password '= "") && (text '[ password), "and gives no password")
	// The data files' line counts the files that are in the folder; with one moved away it says so.
	Set folder = ##class(Contrast.Stage.Data).Folder(), total = ##class(Contrast.Import.Check).Files().%Size()
	Do $$$AssertTrue(text [ ("contrast verify: data files: "_total_" of "_total_" present in "_folder), "the data files' line says every file is in the folder")
	If $$$AssertTrue(##class(%File).Rename(folder_"BOM.csv", folder_"BOM.csv.away"), "one data file moved away") {
		Set without = $ListToString(##class(Contrast.Setup).VerifyLines(answer), $Char(10))
		Do $$$AssertTrue(##class(%File).Rename(folder_"BOM.csv.away", folder_"BOM.csv"), "and put back")
		Do $$$AssertTrue(without [ ("contrast verify: data files: "_(total - 1)_" of "_total_" present in "_folder), "with one file away the line counts one fewer")
	}
	// A stage data that failed says itself why the files are not there and what to do: with a file away and the data
	// check carrying that stage's line, the last line gives the line whole, never the install that has just failed.
	Set stoppedAnswer = {}.%FromJSON(answer.%ToJSON()), sentence = ##class(Contrast.Stage.Data).Unwritable("/tmp/contrast/data/dataset/")
	Set iter = stoppedAnswer.checks.%GetIterator()
	While iter.%GetNext(, .check) { If check.id = "data" Set check.state = "fail", check.detail = "stage data not done: "_sentence }
	If $$$AssertTrue(##class(%File).Rename(folder_"BOM.csv", folder_"BOM.csv.away"), "one data file moved away again") {
		Set stoppedLines = ##class(Contrast.Setup).VerifyLines(stoppedAnswer, .stoppedFailed)
		Do $$$AssertTrue(##class(%File).Rename(folder_"BOM.csv.away", folder_"BOM.csv"), "and put back")
		Do $$$AssertEquals(stoppedFailed, sentence, "the first part named is the failed stage's own line")
		Do $$$AssertEquals($List(stoppedLines, *), ##class(Contrast.Setup).#UNVERIFIED_sentence, "and the last line gives it whole")
		Do $$$AssertTrue(($List(stoppedLines, *) '[ "-Dload") && ($List(stoppedLines, *) '[ "..."), "with no option of the install that was just run, and nothing cut")
	}
	// One line per data file, each matching its checksum with its table at the snapshot's rows.
	Set files = 0
	For i = 1:1:$ListLength(lines) {
		Set line = $List(lines, i)
		Continue:$Extract(line, 1, 22)'="contrast verify: file "
		Set files = files + 1
		Do $$$AssertTrue((line [ ": matches SHA256SUMS; SC_Data.") && ($Extract(line, *-15, *) = ", the snapshot's"), "the file's line: " _ line)
		Do $$$AssertTrue($Length(line) '> ##class(Contrast.Setup).#LINEMAX, "the file's line keeps to one line's length")
	}
	Do $$$AssertEquals(files, ##class(Contrast.Import.Check).Files().%Size(), "one line per data file")
	Do $$$AssertTrue(text '[ ": not ready: ", "no check is said to be not ready")
	// The data's line also carries how many of the data's checks passed, as stage data's own line says it.
	Set line = ""
	For i = 1:1:$ListLength(lines) { Set:$Extract($List(lines, i), 1, 42)="contrast verify: the contest data: ready: " line = $List(lines, i) }
	Do $$$AssertTrue(line ? 1"contrast verify: the contest data: ready: "1.E1"; "1.E1": "1.N1" of "1.N1" checks passed", "the data's line says how many of its checks passed (" _ line _ ")")
	Set rs = ##class(%SQL.Statement).%ExecDirect(, "SELECT p.id, p.openOrders, p.readyOrders FROM Contrast_Data.Workspace w JOIN Contrast_Data.PlanRun p ON p.workspaceId = w.id AND p.id = w.currentPlanId WHERE w.id = 'base'")
	Do $$$AssertTrue(rs.%Next(), "the base plan can be read")
	Set last = $List(lines, *)
	Set want = ##class(Contrast.Setup).#VERIFIED _ rs.%Get("openOrders") _ " open orders, " _ rs.%Get("readyOrders") _ " ready to pack and " _ (rs.%Get("openOrders") - rs.%Get("readyOrders")) _ " not ready on "
	Do $$$AssertEquals($Extract(last, 1, $Length(want)), want, "the last line gives the plan's figures")
	Do $$$AssertTrue(last [ ("(plan " _ rs.%Get("id") _ "); open "), "the last line names the plan and the page")
	// One check failing: the answer is changed in memory only.
	Set broken = {}.%FromJSON(answer.%ToJSON())
	// The second check, in the answer's order data, python, plan: the allocation engine.
	Set check = broken.checks.%Get(1)
	Set check.state = "fail", check.detail = "the engine did not answer: start it again"
	Set lines = ##class(Contrast.Setup).VerifyLines(broken, .failed)
	Do $$$AssertEquals(failed, "the allocation engine: the engine did not answer: start it again", "the failing check is the first part named")
	Do $$$AssertTrue($List(lines, *) = (##class(Contrast.Setup).#UNVERIFIED _ failed), "the last line says not ready and why (" _ $List(lines, *) _ ")")
	// A data file missing: what to do is the route's own. The route is set for each case and put back.
	Set route = $Get(^Contrast.Config("route")), named = ##class(Contrast.Import.Check).Files(), total = named.%Size()
	Try {
		// On the package manager's route, an install again while stage data has not loaded the data, else a fresh instance.
		For case = "docker:0", "docker:1", "ipm:0", "ipm:1" {
			Set ^Contrast.Config("route") = $Piece(case, ":"), loaded = $Piece(case, ":", 2)
			Set fix = $Select($Piece(case, ":") = "docker": "run docker compose up -d --force-recreate --wait", loaded: "install on a fresh instance with -Dload=1", 1: "run the install again with -Dload=1")
			Do $$$AssertEquals(##class(Contrast.Setup).FilesFailed("salesOrders.csv", total, loaded), "the contest's data files are missing or differ from SHA256SUMS (salesOrders.csv): "_fix, case_": one file is named, with the route's remedy")
			// Every file missing, each in turn named first: the count and the first, and the last line is never cut.
			For i = 0:1:total - 1 {
				Set first = named.%Get(i).file, differ = first
				For j = 0:1:total - 1 { Set:j'=i differ = differ_", "_named.%Get(j).file }
				Set failed = ##class(Contrast.Setup).FilesFailed(differ, total, loaded), last = ##class(Contrast.Setup).Fit(##class(Contrast.Setup).#UNVERIFIED, failed)
				Do $$$AssertEquals(last, ##class(Contrast.Setup).#UNVERIFIED_"the contest's data files are missing or differ from SHA256SUMS ("_total_" of "_total_" files, first "_first_"): "_fix, case_": every file missing, "_first_" first, in a last line not cut ("_$Length(last)_" characters)")
			}
		}
	} Catch ex {
		Do $$$AssertStatusOK(ex.AsStatus(), "the data files' remedies were read without an error")
	}
	If route = "" { Kill ^Contrast.Config("route") } Else { Set ^Contrast.Config("route") = route }
	// A readiness answer stored before a stage's row ended is not what the verification reads: here one that still has
	// stage data pending, stored as a request would store it, while its row says done.
	Set stale = {}.%FromJSON(answer.%ToJSON()), now = $ZTimeStamp
	Do stale.%Set("state", "not_ready")
	Do stale.stages.%Get(3).%Set("state", "pending")
	Set ^Contrast.Health("ready") = $ListBuild(($Piece(now, ",", 1) * 86400) + $Piece(now, ",", 2), stale.%ToJSON())
	Set sc = ..Verified(.printed), line = ""
	For i = 1:1:$ListLength(printed) { Set:$Extract($List(printed, i), 1, 25)="contrast verify: stages: " line = $List(printed, i) }
	Do $$$AssertEquals(line, "contrast verify: stages: instance done, ipm done, code done, data done, workspace done, product_loop done", "the stages line says what each stage's row says, not a stored answer from before")
	Do $$$AssertStatusOK(sc, "the verification passes on a ready instance")
	Do ..PageChecked()
}

/// What the start says after its ready line, and the check after its last line: the four contest tasks, one line each
/// with its figure, read from the calls the page uses. On the snapshot the supplier line carries 673 of 1,667
/// deliveries late against the promised date, 40.4%; the lot line names the part of the page's own example of the lot
/// API, the lot the engine gives for one unit and the day it expires; the humidity line says the damp spell of the
/// source in use and its hours; the dashboard line counts the KPIs of the readiness answer and gives the dashboard's
/// address. A line whose figure is not there is left out: with the dashboard's check failing, three lines are given.
Method TestTaskLines()
{
	Do $$$AssertTrue(..ReadinessFresh(), "the readiness answer read is one computed for this test")
	Set answer = ##class(Contrast.Health).Answer()
	If answer.state '= "ok" {
		Do $$$AssertEquals(answer.state, "ok", "the instance is ready before its task lines are read")
		Quit
	}
	Set lines = ##class(Contrast.Setup).TaskLines(answer)
	Set demo = (##class(Contrast.Setup).Setting("CONTRAST_DEMO") = "1")
	For i = 1:1:$ListLength(lines) {
		Set line = $List(lines, i)
		Do $$$AssertTrue($Extract(line, 1, 14) = "contrast task ", "line " _ i _ " starts with contrast task (" _ line _ ")")
		Do $$$AssertTrue($Length(line) '> ##class(Contrast.Setup).#LINEMAX, "line " _ i _ " is no longer than a line may be (" _ $Length(line) _ ")")
		Do $$$AssertTrue(line '[ "...", "line " _ i _ " is whole")
		Set said(+$Piece($Piece(line, "contrast task ", 2), ",", 1)) = line
	}

	// 1. Late deliveries by supplier: the share and its two counts, as the supplier list's foot has them, then the
	// supplier most often late against the date it promised, with its share against both dates. Every figure and the
	// name are worked out from the reference's own supplier rows, in whole numbers.
	Set expected = ..SupplierLine(.most)
	Do $$$AssertTrue(expected '= "", "the reference holds the supplier rows")
	Do $$$AssertEquals($Get(said(1)), expected, "the supplier line carries the snapshot's share with its two counts, and the supplier most often late against both dates")
	Do $$$AssertTrue($Get(said(1)) [ ("most often late: "_most_", "), "the line names the supplier most often late (" _ most _ ")")

	// 2. The next lot to use: what the engine answers for one unit of the page's example part.
	Set ws = ##class(Contrast.Stage.Workspace).#WORKSPACE
	Set context = ##class(Contrast.Workspace).Context(ws)
	Set part = $Piece($Piece(##class(Contrast.API.Workspace).#LOTAPIEXAMPLE, "part=", 2), "&", 1)
	Do $$$AssertEquals(part, "PART004", "the part is the one of the page's example of the lot API")
	Set next = ##class(Contrast.API.Board).NextLot(context, ##class(Contrast.Engine).NextLots(ws, context.generation, part, 1, ""))
	If next.%GetTypeOf("lot") = "object" {
		Set opening = "contrast task 2, next lot to use: for " _ next.partName _ ", lot " _ $Extract(next.lot.lotId, 1, 8) _ ", which expires "
		Do $$$AssertEquals($Extract($Get(said(2)), 1, $Length(opening)), opening, "the lot line names the part and the lot the engine gives")
		Set day = $Extract($Get(said(2)), $Length(opening) + 1, *)
		Do $$$AssertTrue(day ? 1.2N1" "1U2L1" "4N, "the lot line ends with the day the lot expires (" _ day _ ")")
		Do $$$AssertEquals(+$Piece(day, " ", 1) _ " " _ $Piece(day, " ", 3), +$Extract(next.lot.expiry, 9, 10) _ " " _ $Extract(next.lot.expiry, 1, 4), "that day is the lot's own expiry (" _ next.lot.expiry _ ")")
		Do $$$AssertTrue(next.partName '= part, "the part is named by its name, not its id (" _ next.partName _ ")")
	} Else {
		Do $$$AssertEquals($Get(said(2)), "", "with no lot free for the part, no lot line is given")
	}

	// 3. Humidity alerts: the damp spell of the source in use, as the page's chip says it.
	Do $$$AssertStatusOK(##class(Contrast.Weather.Status).Read(ws, .status), "the weather status is read")
	If (status.source = "fixture") && (status.%GetTypeOf("episode") = "object") {
		Set hours = status.episode.hours
		Do $$$AssertEquals($Get(said(3)), "contrast task 3, humidity alerts: damp spell, " _ hours _ " hour" _ $Select(hours = 1: "", 1: "s") _ " (replay)", "the humidity line says the replay's damp spell and its hours")
	} ElseIf (status.source = "off") || (status.%GetTypeOf("episode") '= "object") {
		Do $$$AssertEquals($Get(said(3)), "", "with no damp spell to show, no humidity line is given")
	}

	// 4. The dashboard: the KPIs the readiness answer counts and the dashboard's address.
	Set kpis = "", iter = answer.checks.%GetIterator()
	While iter.%GetNext(, .check) { Set:check.id="bi" kpis = check.figures.kpis }
	If demo {
		Do $$$AssertEquals($Get(said(4)), "", "the demo, which opens no dashboard, gives no dashboard line")
	} Else {
		Set opening = "contrast task 4, dashboard: " _ kpis _ " KPIs, "
		Do $$$AssertTrue(kpis > 0, "the readiness answer counts the dashboard's KPIs (" _ kpis _ ")")
		Do $$$AssertEquals($Extract($Get(said(4)), 1, $Length(opening)), opening, "the dashboard line counts the KPIs of the readiness answer")
		Set address = $Extract($Get(said(4)), $Length(opening) + 1, *)
		Set path = "/contrast/bi/_DeepSee.UserPortal.DashboardViewer.zen?DASHBOARD=Contrast/Warehouse.dashboard"
		If $Get(^Contrast.Config("route")) = "docker" {
			Do $$$AssertTrue(address ? 1"http://"1.E1":"1.5N1"/contrast/bi/"1.E, "on a Docker start the address has its host and port (" _ address _ ")")
			Do $$$AssertEquals($Extract(address, * - $Length(path) + 1, *), path, "and ends with the dashboard's own page")
		} Else {
			Do $$$AssertEquals(address, path _ " at this instance's Management Portal address", "after an install with the package manager the address is said as the closing line says the page's")
		}
		Do $$$AssertEquals($ListLength(lines), 4, "a ready instance on the snapshot gives the four lines (" _ $ListToString(lines, " | ") _ ")")
	}

	// A figure that is not there yet is left out, never guessed: the dashboard's check failing takes its line away
	// and leaves the others as they were.
	Set without = ##class(%DynamicObject).%FromJSON(answer.%ToJSON())
	Set iter = without.checks.%GetIterator()
	While iter.%GetNext(, .check) { Set:check.id="bi" check.state = "fail" }
	Set fewer = ##class(Contrast.Setup).TaskLines(without)
	Do $$$AssertTrue($ListToString(fewer, $Char(10)) '[ "contrast task 4", "no dashboard line while the dashboard's check fails")
	Do $$$AssertEquals($ListLength(fewer), $ListLength(lines) - 'demo, "the other lines are given as before")
	For i = 1:1:$ListLength(fewer) {
		Do $$$AssertEquals($List(fewer, i), $List(lines, i), "line " _ i _ " is the same without the dashboard")
	}
	// No answer given: the stored one is read, and on a ready instance the lines are the same.
	Do $$$AssertEquals($ListToString(##class(Contrast.Setup).TaskLines(), $Char(10)), $ListToString(lines, $Char(10)), "with no answer given, the stored readiness answer gives the same lines")
}

/// Where fixture F8-after-AC-55 keeps what <code>zpm "uninstall contrast"</code> printed.
Parameter UNINSTALLFILE = "/durable/fixture/uninstall.txt";

/// The smoke test of the uninstall, on fixture F8-after-AC-55 (an install by the package manager on the product's data,
/// then <code>zpm "uninstall contrast"</code>): the command ended without an error, each of its nine steps wrote its
/// line and the last line says what is left; the package manager no longer lists the module and
/// <code>/contrast/</code> no longer answers; the product's production runs, and every SC_Data table has the rows, and
/// in its columns the checksum, it had before the install.
Method TestUninstallSmoke()
{
	Set out = ..Uninstalled()
	If '$$$AssertTrue(out '= "", "the fixture kept what the uninstall printed") Quit
	Do $$$AssertNotTrue((out [ "ERROR") || (out [ "stopped at step"), "the uninstall ended without an error")
	For n = 1:1:9 {
		Do $$$AssertTrue((out [ ("contrast uninstall step " _ n _ " of 9 done: ")) || (out [ ("contrast uninstall step " _ n _ " of 9 skipped: ")), "step " _ n _ " wrote its line")
	}
	Do $$$AssertTrue(out [ "contrast uninstalled; left: ", "the last line says what is left")
	Do $$$AssertNotTrue(##class(%IPM.Storage.Module).NameExists("contrast"), "the package manager no longer lists the module")
	Set status = ..PageStatus("/contrast/")
	Do $$$AssertTrue((status '= 200) && (status '= 0), "/contrast/ no longer answers with the page (" _ status _ ")")
	Set sc = ##class(Ens.Director).GetProductionStatus(.production, .state)
	Do $$$AssertEquals(production _ " " _ state, "SC.Core.BP.SCDefaultProduction 1", "the product's production runs")
	Set kept = ..SumsKept(.before, .columns)
	If $$$AssertTrue(kept >= 17, "the fixture kept a checksum of each SC_Data table before the install: " _ kept _ " tables") {
		Do ..Sums(.after, .columns)
		Set differ = ..SumsDiffer(.before, .after)
		Do $$$AssertEquals(differ, "", "every SC_Data table has the rows, and in its columns the checksum, it had before the install" _ $Select(differ = "": "", 1: ": " _ $Extract(differ, 1, 900)))
	}
}

/// The residue list of the uninstall, on fixture F8-after-AC-55: no class of Contrast's (these tests aside), no global
/// of Contrast's, no cube, production item, IRIS role, IRIS user or web application of Contrast's; no workflow role of
/// Contrast's; the workflow user SuperUser, which the install made for the inspection tasks, kept and named on the last
/// line.
Method TestUninstall()
{
	Set out = ..Uninstalled()
	Set rs = ##class(%SQL.Statement).%ExecDirect(, "SELECT COUNT(*) AS n FROM %Dictionary.ClassDefinition WHERE Name %STARTSWITH 'Contrast.' AND NOT Name %STARTSWITH 'Contrast.Test.'")
	Do $$$AssertEquals($Select(rs.%Next(): rs.n, 1: "error"), 0, "no class of Contrast's")
	Set found = "", name = "^Contras"
	For { Set name = $Order(^$GLOBAL(name)) Quit:(name = "")||($Extract(name, 1, 9) '= "^Contrast")  Set found = found _ $ListBuild(name) }
	Do $$$AssertEquals($ListToString(found), "", "no global of Contrast's")
	Set cubes = ""
	For cube = "ContrastDecisionProduct", "ContrastHumidityLocation", "ContrastShortage", "ContrastLotEligibility", "ContrastExposure" {
		Set:##class(%DeepSee.Utils).%CubeExists(cube) cubes = cubes _ $ListBuild(cube)
	}
	Do $$$AssertEquals($ListToString(cubes), "", "no cube of Contrast's")
	Set items = "", production = ##class(Ens.Config.Production).%OpenId("SC.Core.BP.SCDefaultProduction")
	If $IsObject(production) {
		For i = 1:1:production.Items.Count() {
			Set item = production.Items.GetAt(i)
			Set:$Extract(item.Comment, 1, 9)="Contrast:" items = items _ $ListBuild(item.Name)
		}
	}
	Do $$$AssertEquals($ListToString(items), "", "no production item of Contrast's")
	Set roles = ""
	For role = "ContrastDecisions", "ContrastPacking", "ContrastInspection", "ContrastInspectors" {
		Set:##class(EnsLib.Workflow.RoleDefinition).%ExistsId(role) roles = roles _ $ListBuild(role)
	}
	Do $$$AssertEquals($ListToString(roles), "", "no workflow role of Contrast's")
	If ##class(EnsLib.Workflow.UserDefinition).%ExistsId("SuperUser") {
		Do $$$AssertTrue(out [ "; the workflow user SuperUser, kept without its place in Contrast's roles", "SuperUser's workflow user is kept, and the last line names it")
	}
	New $Namespace
	Set $Namespace = "%SYS", left = ""
	For app = "/contrast", "/contrast/api/v1", "/contrast/bi" { Set:##class(Security.Applications).Exists(app) left = left _ $ListBuild(app) }
	For role = "Contrast_ServiceRole", "Contrast_ViewerRole", "Contrast_ReportRole" { Set:##class(Security.Roles).Exists(role) left = left _ $ListBuild(role) }
	For user = "contrast_service", "contrast_sam", "contrast_packer", "contrast_viewer", "contrast_report" { Set:##class(Security.Users).Exists(user) left = left _ $ListBuild(user) }
	Do $$$AssertEquals($ListToString(left), "", "no web application, IRIS role or IRIS user of Contrast's")
}

/// What fixture F8-after-AC-55's uninstall printed, kept at <parameter>UNINSTALLFILE</parameter>; "" when it is not there.
ClassMethod Uninstalled() As %String
{
	Quit:'##class(%File).Exists(..#UNINSTALLFILE) ""
	Set out = "", stream = ##class(%Stream.FileCharacter).%New()
	Do stream.LinkToFile(..#UNINSTALLFILE)
	While 'stream.AtEnd { Set out = out _ stream.Read(32000) }
	Quit out
}

/// Task line 1 as the reference's supplier rows (<code>tests/reference/board.json</code>, <code>suppliers</code>) give
/// it: all suppliers' share late against the promised date with its two counts, then the supplier late most often
/// against the promised date (ties to the earlier id), with its shares against both dates, each share rounded to a
/// tenth in whole numbers as the engine rounds it. The headline's words when the line fits within the start's line
/// width, else the tile's shorter ones. <var>most</var> is that supplier's name. "" when the reference is not there.
ClassMethod SupplierLine(Output most As %String) As %String
{
	Set most = "", board = ##class(Contrast.Test.Board).Reference("board.json")
	Quit:'$IsObject(board) ""
	Quit:board.%GetTypeOf("suppliers")'="array" ""
	Set all = "", best = "", iter = board.suppliers.%GetIterator()
	While iter.%GetNext(, .row) {
		If row.supplierId = "ALL" Set all = row Continue
		Continue:+row.delivered=0
		If '$IsObject(best) Set best = row Continue
		// Late more often: compared crosswise, never as rounded shares.
		Set ahead = ((row.delivered - row.onTimeVsCommitted) * best.delivered) - ((best.delivered - best.onTimeVsCommitted) * row.delivered)
		If (ahead > 0) || ((ahead = 0) && (best.supplierId ] row.supplierId)) Set best = row
	}
	Quit:'$IsObject(all)||'$IsObject(best) ""
	Set most = best.supplier
	Set late = all.delivered - all.onTimeVsCommitted
	Set line = "contrast task 1, late deliveries by supplier: " _ ..Tenths(late, all.delivered) _ " late against the promised date (" _ $FNumber(late, ",") _ " of " _ $FNumber(all.delivered, ",") _ " deliveries); "
	Set promised = ..Tenths(best.delivered - best.onTimeVsCommitted, best.delivered), asked = ..Tenths(best.delivered - best.onTimeVsRequested, best.delivered)
	Set long = line _ "most often late: " _ most _ ", " _ promised _ " after the date it promised, " _ asked _ " after the date we asked for"
	Quit:$Length(long)'>##class(Contrast.Setup).#LINEMAX long
	Quit line _ "most often late: " _ most _ ", " _ promised _ " after its promise, " _ asked _ " after our date"
}

/// <var>some</var> of <var>all</var> as a share rounded to a tenth of a percent, half up, written as the page writes it.
ClassMethod Tenths(some As %Integer, all As %Integer) As %String
{
	Set tenths = (2000 * some + all) \ (2 * all)
	Quit (tenths \ 10) _ "." _ (tenths # 10) _ "%"
}

/// The supplier half of task line 1 takes the board headline's words when they fit in the room left on the line, the
/// tile's shorter words when only those fit, and nothing when neither fits or a figure is missing; the name and the
/// figures are never cut.
Method TestMostOftenLate()
{
	Set row = {"supplierName": "North Pole Confections", "lateCommitted": {"tenths": 444}, "lateRequested": {"tenths": 56}}
	Set long = "most often late: North Pole Confections, 44.4% after the date it promised, 5.6% after the date we asked for"
	Set short = "most often late: North Pole Confections, 44.4% after its promise, 5.6% after our date"
	Do $$$AssertEquals(##class(Contrast.Setup).MostOftenLate(row, 200), long, "with room, the headline's words")
	Do $$$AssertEquals(##class(Contrast.Setup).MostOftenLate(row, $Length(long)), long, "exactly in the room, the headline's words")
	Do $$$AssertEquals(##class(Contrast.Setup).MostOftenLate(row, $Length(long) - 1), short, "one character short of them, the tile's words")
	Do $$$AssertEquals(##class(Contrast.Setup).MostOftenLate(row, $Length(short)), short, "exactly in the room, the tile's words")
	Do $$$AssertEquals(##class(Contrast.Setup).MostOftenLate(row, $Length(short) - 1), "", "with less room, nothing rather than a cut name or figure")
	Set row.lateCommitted.tenths = 0
	Do $$$AssertEquals(##class(Contrast.Setup).MostOftenLate(row, 200), "most often late: North Pole Confections, 0.0% after the date it promised, 5.6% after the date we asked for", "a share of nothing is said, as 0.0%")
	Do row.%Remove("lateRequested")
	Do $$$AssertEquals(##class(Contrast.Setup).MostOftenLate(row, 200), "", "with a figure missing, nothing")
	Do $$$AssertEquals(##class(Contrast.Setup).MostOftenLate("", 200), "", "with no row, nothing")
}

/// The page as it is now, for <method>TestVerifyLines</method>: <code>/contrast</code> pointed at a folder of the form
/// its path takes but without the page's entry file <code>index.html</code>. The install's check of the web
/// applications names the missing file and what to do in the route's words (on Docker the container made again in a
/// tree that has the page, on the package manager's route an install from a copy that has it), and the verification,
/// which runs that check each time rather than reading stage code's stored state, fails with its last line saying
/// not ready and naming <code>index.html</code>, and its page line saying the same with the folder whole and leaving
/// what to do to the last line. With the file put in the folder,
/// both pass again. For each route the application is given that route's own settings first. The application's path
/// and settings, the route and the folder are put back.
Method PageChecked() [ Private ]
{
	Set app = ##class(Contrast.Stage.Code).#WEBAPP, path = ..AppPath(app), route = $Get(^Contrast.Config("route"))
	Set top = ##class(%File).NormalizeDirectory(##class(%File).GetDirectory(##class(%File).TempFilename("txt"))_"contrast-page-"_$Job)
	Set folder = ##class(%File).NormalizeDirectory(top_"web/dist")
	Try {
		If '$$$AssertTrue((top '= "") && ($Extract(folder, *-8, *) = "web/dist/") && ##class(%File).CreateDirectoryChain(folder) && ##class(%File).DirectoryExists(folder), "an empty folder "_folder_" is made") Quit
		Do ..SetAppPath(app, folder)
		If '$$$AssertEquals(..AppPath(app), folder, "the page's application is pointed at it") Quit
		Set want = "the page's file index.html is not in "_folder_": "
		For case = "docker", "ipm" {
			// Each route's own settings of the application, as an install on that route leaves them.
			Set ^Contrast.Config("route") = case
			Do ..SetAppRoute(app, case)
			Set fix = $Select(case = "docker": "run docker compose up -d --force-recreate --wait in a tree whose web/dist/ holds it", 1: "install again from a copy of Contrast whose web/dist/ holds it")
			Do $$$AssertEquals(##class(Contrast.Stage.Code).WebAppsHold(), want_fix, case_": the install's check names the missing file and the route's remedy")
		}
		If route = "" { Kill ^Contrast.Config("route") } Else { Set ^Contrast.Config("route") = route }
		Do ..SetAppRoute(app, $Select(route = "docker": "docker", 1: "ipm"))
		Set sc = ..Verified(.printed), last = $ListGet(printed, $ListLength(printed)), line = ""
		For i = 1:1:$ListLength(printed) { Set:$Extract($List(printed, i), 1, 23)="contrast verify: page: " line = $List(printed, i) }
		Do $$$AssertStatusNotOK(sc, "the verification fails without the page's entry file")
		Do $$$AssertTrue(($Extract(last, 1, $Length(##class(Contrast.Setup).#UNVERIFIED)) = ##class(Contrast.Setup).#UNVERIFIED) && (last [ "index.html"), "its last line says not ready and names index.html ("_last_")")
		Do $$$AssertTrue((line [ ": not ready: ") && (line [ "index.html"), "its page line says the page is not ready and why ("_line_")")
		Do $$$AssertEquals($Extract(line, $Length(line) - $Length(want) + 3, *), $Extract(want, 1, *-2), "and ends with the folder whole, what to do being the last line's")
		Do $$$AssertTrue($Length(last) '> ##class(Contrast.Setup).#LINEMAX, "the last line keeps to one line's length")

		// The entry file put there: both pass.
		Set file = ##class(%File).%New(##class(%File).NormalizeFilename("index.html", folder))
		Do file.Open("WSN")
		Do file.WriteLine("<!doctype html><title>Contrast</title>")
		Do file.Close()
		Do $$$AssertEquals(##class(Contrast.Stage.Code).WebAppsHold(), "", "with index.html in the folder the install's check passes")
		Set sc = ..Verified(.printed)
		Do $$$AssertStatusOK(sc, "and the verification passes again")
	} Catch ex {
		Do $$$AssertStatusOK(ex.AsStatus(), "the page's check ran without an error")
	}
	Do ..SetAppPath(app, path)
	If route = "" { Kill ^Contrast.Config("route") } Else { Set ^Contrast.Config("route") = route }
	Do ..SetAppRoute(app, $Select(route = "docker": "docker", 1: "ipm"))
	If (top '= "") && (top [ ("contrast-page-"_$Job)) Do ##class(%File).RemoveDirectoryTree(top)
	Do $$$AssertEquals(..AppPath(app), path, "the page's application serves "_path_" again")
}

/// Gives the web application <var>app</var> the settings that differ by route as an install on <var>route</var>
/// (<code>docker</code> or <code>ipm</code>) sets them: whether it names the class that serves the page's folder, the
/// role that class runs under, and whether it runs classes.
ClassMethod SetAppRoute(app As %String, route As %String) [ Private ]
{
	Do ##class(Contrast.Stage.Code).AppProperties(app, ##class(Contrast.Stage.Code).#ROOT, .all, route)
	For key = "DispatchClass", "MatchRoles", "CSPZENEnabled" { Set props(key) = all(key) }
	New $Namespace
	Set $Namespace = "%SYS"
	Do ##class(Security.Applications).Modify(app, .props)
}

/// The line of a stage already done whose check passed is one form for every stage, word for word, and no other
/// result gives it.
Method TestSkippedLine()
{
	For i = 1:1:$ListLength(..Stages()) {
		Set stage = $List(..Stages(), i)
		Do $$$AssertEquals(##class(Contrast.Setup).Shown(stage, "skipped", "a check's own detail"), "already done, checked", "stage " _ stage _ "'s skipped line")
	}
	Do $$$AssertEquals(##class(Contrast.Setup).Shown("code", "done", "application loaded"), "application loaded", "a done stage keeps its own detail")
	Do $$$AssertEquals(##class(Contrast.Setup).Shown("code", "failed", "the reason"), "the reason", "a failed stage keeps its own detail")
}

/// The health routes against the stage records: liveness answers 200, and readiness answers 503 while a stage is not
/// done or a check fails, listing each stage as recorded; a check whose stage is not done fails with
/// <code>stage &lt;name&gt; not done</code>, and a check whose stage has failed, with those words and the stage's own
/// line; with stage code done, check python passes with the engine's version; with
/// stage data done, check data passes, which needs the web request to sign in to the product's API; with stage
/// workspace done, check plan passes with its figure; with stage product_loop done, check production passes with its
/// figures.
Method TestReadiness()
{
	Set code = ..Get("/health/live", .body)
	Do $$$AssertEquals(code, 200, "GET /health/live answers 200")
	Set code = ..Get("/health/ready", .body)
	Try {
		Set answer = {}.%FromJSON(body)
	} Catch {
		Set answer = {}
	}
	Do $$$AssertTrue($IsObject(answer.checks) && $IsObject(answer.stages), "GET /health/ready answers JSON with stages and checks")
	Quit:'$IsObject(answer.checks)
	Set allDone = 1, iterator = answer.stages.%GetIterator()
	While iterator.%GetNext(, .row) {
		Do ..Record(row.stage, .state, , , .line)
		Do $$$AssertEquals(row.state, $Select(state = "": "pending", 1: state), "stage " _ row.stage _ " as recorded")
		Set done(row.stage) = (state = "done"), allDone = allDone && done(row.stage)
		// The line a failed stage data kept, as a person's sentence: its check gives it after the words that name the stage.
		If (row.stage = "data") && (state = "failed") Set failedLine = ##class(Contrast.Setup).Said("data", line)
		// Any other failed stage's line: the checks that wait on it give it after the same words.
		If (row.stage '= "data") && (state = "failed") Set failedOf(row.stage) = ##class(Contrast.Setup).Said(row.stage, line)
	}
	Set allPass = 1, iterator = answer.checks.%GetIterator()
	While iterator.%GetNext(, .check) {
		Set stage = ..CheckStage(check.id), allPass = allPass && (check.state = "pass"), seen(check.id) = 1
		Do $$$AssertTrue((check.state = "pass") || (check.state = "fail"), "check " _ check.id _ " is pass or fail")
		Do $$$AssertTrue(check.detail '= "", "check " _ check.id _ " has a detail")
		If stage = "" {
			Do $$$AssertTrue(0, "check " _ check.id _ " is a check of the readiness answer")
		} ElseIf '$Get(done(stage)) {
			Do $$$AssertEquals(check.state, "fail", "check " _ check.id _ " fails while stage " _ stage _ " is not done")
			If (check.id = "data") && ($Get(failedLine) '= "") {
				Set own = "stage data not done: " _ failedLine
				Do $$$AssertTrue((check.detail = own) || (check.detail = ("stage data not done: a basket on an open order has no row in the bill of materials: " _ ##class(Contrast.Stage.Data).BomInstruction())), "check data's detail names its stage and gives the failed stage's own line: " _ check.detail)
			} ElseIf (check.id '= "data") && ($Get(failedOf(stage)) '= "") {
				Do $$$AssertEquals(check.detail, "stage " _ stage _ " not done: " _ failedOf(stage), "check " _ check.id _ "'s detail names its stage and gives the failed stage's own line")
			} Else {
				Do $$$AssertEquals(check.detail, "stage " _ stage _ " not done", "check " _ check.id _ "'s detail names its stage")
			}
		} ElseIf check.id = "python" {
			Do $$$AssertEquals(check.state, "pass", "check python passes once stage code is done")
			Do $$$AssertEquals($Extract(check.detail, 1, 12), "Engine 1.0.0", "check python reads Engine 1.0.0")
		} ElseIf check.id = "data" {
			Do $$$AssertEquals(check.state, "pass", "check data passes once stage data is done: " _ $Extract(check.detail, 1, 200))
		} ElseIf check.id = "plan" {
			Do ..AssertPlanCheck(check)
		} ElseIf check.id = "production" {
			Do ..AssertProductionCheck(check)
		}
	}
	// A check whose stage is done must be in the answer, or its assertions above never ran.
	For id = "plan", "production" {
		Set stage = ..CheckStage(id)
		If $Get(done(stage)) Do $$$AssertTrue($Get(seen(id)), "check " _ id _ " is in the answer once stage " _ stage _ " is done")
	}
	If allDone && allPass {
		Do $$$AssertEquals(code, 200, "GET /health/ready answers 200 when every stage is done and every check passes")
		Do $$$AssertEquals(answer.state, "ok", "the answer's state is ok")
	} Else {
		Do $$$AssertEquals(code, 503, "GET /health/ready answers 503 while a stage is not done or a check fails")
		Do $$$AssertEquals(answer.state, "not_ready", "the answer's state is not_ready")
	}
}

/// Check plan once stage workspace is done: it passes naming the base workspace's current plan, and its figure
/// <code>openOrders</code> is that plan's own count of open orders.
Method AssertPlanCheck(check As %DynamicObject) [ Private ]
{
	Set rs = ##class(%SQL.Statement).%ExecDirect(, "SELECT w.currentPlanId, p.openOrders FROM Contrast_Data.Workspace w JOIN Contrast_Data.PlanRun p ON p.workspaceId = w.id AND p.id = w.currentPlanId WHERE w.id = 'base'")
	Set (planId, open) = ""
	If rs.%Next() Set planId = rs.%Get("currentPlanId"), open = rs.%Get("openOrders")
	Do $$$AssertEquals(check.state, "pass", "check plan passes once stage workspace is done (it reads: " _ check.detail _ ")")
	Do $$$AssertEquals(check.detail, "Base plan " _ planId _ " is current.", "check plan names the base workspace's current plan")
	Set figures = check.figures, shown = $Select($IsObject(figures): figures.%ToJSON(), 1: "none")
	Do $$$AssertTrue((open '= "") && $IsObject(figures) && (figures.%GetTypeOf("openOrders") = "number") && (figures.openOrders = open), "check plan's figure openOrders is the current plan's " _ open _ " (they read " _ shown _ ")")
}

/// Check production once stage product_loop is done: it passes with its sentence, and its figures say the production
/// runs, with our fourteen items, at the configured analysis interval.
Method AssertProductionCheck(check As %DynamicObject) [ Private ]
{
	Set want = ##class(Contrast.Setup).Setting("CONTRAST_ANALYSIS_INTERVAL_SECONDS")
	Do $$$AssertEquals(check.state, "pass", "check production passes once stage product_loop is done (it reads: " _ check.detail _ ")")
	Do $$$AssertEquals(check.detail, "Production and our fourteen items running.", "check production's sentence")
	Set figures = check.figures, shown = $Select($IsObject(figures): figures.%ToJSON(), 1: "none")
	Do $$$AssertTrue($IsObject(figures) && (figures.%GetTypeOf("running") = "boolean") && (figures.running = 1), "check production's figure running is JSON true (they read " _ shown _ ")")
	Do $$$AssertTrue($IsObject(figures) && (figures.itemsRunning = 14) && (figures.analysisIntervalSeconds = want), "check production's figures give fourteen items running at " _ want _ " seconds (they read " _ shown _ ")")
}

/// A stage's detail is fitted to that stage's own prefix: the refusal of a load on tables that already hold data,
/// on either route, shows whole on stage data's line within 200 characters; a detail too long for any line is cut
/// to the room its own stage's line leaves, keeping what to do.
Method TestRefusalFits()
{
	For refusal = "the product's tables already hold data, so nothing was loaded: set CONTRAST_LOAD_DATA=0 in .env to use it, or run docker compose down -v, which removes the data", "the product's tables already hold data, so nothing was loaded: install with -Dload=0 to use it, or install on a fresh instance" {
		Set brief = ##class(Contrast.Setup).Brief("data", refusal)
		Do $$$AssertEquals(brief, refusal, "the refusal shows whole: " _ brief)
		Do $$$AssertTrue($Length("contrast stage data skipped 999s " _ brief) <= 200, "within the line (" _ ($Length(brief) + 33) _ ")")
	}
	Set long = "", fix = "run docker compose down -v, which removes the data"
	For i = 1:1:40 { Set long = long _ "word" _ i _ " " }
	For stage = "data", "product_loop" {
		Set brief = ##class(Contrast.Setup).Brief(stage, long _ ": " _ fix)
		Set prefix = "contrast stage " _ stage _ " skipped 999s "
		Do $$$AssertTrue(($Length(prefix _ brief) <= 200) && ($Length(prefix _ brief) > 190), stage _ ": a long detail fills its own line (" _ $Length(prefix _ brief) _ ")")
		Do $$$AssertEquals($Extract(brief, * - $Length(fix) + 1, *), fix, stage _ ": and keeps what to do")
	}
}

/// The stored readiness answer is dropped only under the store's lock. While another process holds that lock, the
/// start's readiness keeps the stored answer and gives the one line saying another check still runs, after its wait,
/// and the resume's drop keeps it too; once the lock is free the drop removes it, and the start's readiness works out
/// a fresh answer, stores it in place of the old one and gives its lines. The stored answer is put back as it was.
Method TestReadyLock()
{
	Set node = $Name(^Contrast.Health("ready")), had = $Data(@node, kept) # 2
	Set stand = $ListBuild(1, "{""state"":""stand-in""}")
	Kill ^ContrastTest("readyLock")
	Try {
		Set @node = stand
		Job ##class(Contrast.Test.Setup).HoldReady(30)
		Set t0 = $ZHorolog
		While '$Get(^ContrastTest("readyLock", "held")) && (($ZHorolog - t0) < 10) { Hang 0.1 }
		If '$$$AssertTrue($Get(^ContrastTest("readyLock", "held")), "another process holds the store's lock") Quit
		Set t0 = $ZHorolog, lines = ##class(Contrast.Setup).StartReadiness(2), took = $ZHorolog - t0
		Do $$$AssertEquals($ListToString(lines, "|"), "contrast not ready: another readiness check was still running after 2 seconds: give the instance a minute", "the start's readiness says so")
		Do $$$AssertTrue(took >= 1.9, "after its wait (" _ $FNumber(took, "", 1) _ " s)")
		Do $$$AssertEquals($Get(@node), stand, "and keeps the stored answer")
		Do $$$AssertNotTrue(##class(Contrast.Setup).DropReady(1), "the resume's drop does not get the lock")
		Do $$$AssertEquals($Get(@node), stand, "and keeps it too")
		Set ^ContrastTest("readyLock", "release") = 1
		Do $$$AssertTrue(##class(Contrast.Setup).DropReady(10), "once the lock is free the drop gets it")
		Do $$$AssertNotTrue($Data(@node), "and the stored answer is gone")
		Set @node = stand
		Set lines = ##class(Contrast.Setup).StartReadiness(10)
		Do $$$AssertTrue($ListLength(lines) > 0, "the start's readiness gives its lines (" _ $ListToString(lines, "|") _ ")")
		Do $$$AssertTrue(($List(lines, 1) = "ok") || ($List(lines, 1) ? 1"contrast not ready: ".E), "each an answer of the checks")
		Do $$$AssertTrue($Data(@node) && ($Get(@node) '= stand), "a fresh answer is stored in place of the old one")
		Lock +^Contrast.Health("ready"):0
		Set free = $Test
		Lock:free -^Contrast.Health("ready")
		Do $$$AssertTrue(free, "and the store's lock is free again")
	} Catch ex {
		Do $$$AssertStatusOK(ex.AsStatus(), "the lock test ran to its end")
	}
	Set ^ContrastTest("readyLock", "release") = 1
	Set t0 = $ZHorolog
	While $Get(^ContrastTest("readyLock", "held")) && (($ZHorolog - t0) < 10) { Hang 0.1 }
	Kill ^ContrastTest("readyLock")
	If had { Set @node = kept } Else { Kill @node }
}

/// Holds the readiness store's lock until <code>^ContrastTest("readyLock", "release")</code> is set, or for
/// <var>seconds</var> at most, for <method>TestReadyLock</method>.
ClassMethod HoldReady(seconds As %Integer)
{
	Lock +^Contrast.Health("ready"):5
	Quit:'$Test
	Set ^ContrastTest("readyLock", "held") = 1
	Set t0 = $ZHorolog
	While '$Get(^ContrastTest("readyLock", "release")) && (($ZHorolog - t0) < seconds) { Hang 0.1 }
	Lock -^Contrast.Health("ready")
	Kill ^ContrastTest("readyLock", "held")
}

/// An install that passes its refusals forgets what an earlier uninstall recorded, so the next uninstall runs every
/// step; an install refused before it changes anything (a load that is not a load mode, or one that loads nothing
/// while its folder lacks the data files, <method>AdmitWithoutFiles</method>) keeps the record. The record is put
/// back as it was.
Method TestAdmitForgetsUninstall()
{
	Set node = $Name(^Contrast.Install("uninstall")), had = $Data(@node)
	Merge kept = @node
	Try {
		Kill @node
		Set @node@("security") = "2026-11-30 12:00:00", @node@("items", "ContrastTestSetupItem") = ""
		Set sc = ##class(Contrast.Setup).Admit(0, "x")
		Do $$$AssertStatusNotOK(sc, "-Dload=x is refused")
		Do $$$AssertTrue($Data(@node@("security")), "and the record is kept")
		Do $$$AssertStatusOK(##class(Contrast.Setup).Admit(0, "0"), "an install with -Dload=0 is admitted")
		Do $$$AssertNotTrue($Data(@node), "and the record is gone")
		Set @node@("security") = "2026-11-30 12:00:00"
		Do $$$AssertStatusOK(##class(Contrast.Setup).Admit(1, ""), "the stage runner's install is admitted")
		Do $$$AssertNotTrue($Data(@node), "and the record is gone too")
		Do ..AdmitWithoutFiles(node)
	} Catch ex {
		Do $$$AssertStatusOK(ex.AsStatus(), "the admit test ran to its end")
	}
	Kill @node
	Merge:had @node = kept
}

/// For <method>TestAdmitForgetsUninstall</method>: an install on the package manager's route that loads nothing and
/// whose folder lacks the data files, while stage data has not ended done. It is refused before it changes anything,
/// with the folder first and the install that downloads the files, in a sentence that says Contrast stays as it was
/// when an earlier install left its records, and the uninstall's record at <var>node</var> is kept; with
/// <code>-Dload=1</code>, which downloads them, with the files in the folder, once stage data is done, and on the
/// Docker route it is admitted. With <code>-Dload=1</code> or <code>bom</code> and a folder the instance's user cannot
/// write to, it is refused too, with the folder, that user and what to do. The stage's row and the route are changed inside a transaction rolled back here, and
/// the folder is removed.
Method AdmitWithoutFiles(node As %String) [ Private ]
{
	Set dir = ##class(%File).NormalizeDirectory("contrast-admit-"_$Job, ##class(%SYS.System).TempDirectory()), data = dir_"data/dataset/"
	Set source = ##class(Contrast.Stage.Data).Folder(), level = $TLevel
	// The way on is the one for the product's tables as they are: empty, or holding data.
	Do ##class(Contrast.Test.Import).Counted(.counts)
	Set empty = 1, table = ""
	For { Set table = $Order(counts(table), 1, n) Quit:table=""  Set:(table'="BOM")&&(n'=0) empty = 0 }
	Set todo = $Select(empty: "install again with -Dload=1, which downloads and loads them", 1: "in a copy of the repository run python3 -I python/contrast_dataset/fetch.py data/dataset --route hand and install from that copy again")
	Set refusal = "ERROR #5001: This install changed nothing and Contrast stays installed as it was: "_data_" lacks the contest's data files and -Dload=0 downloads none; "_todo
	Try {
		If '$$$AssertTrue(##class(%File).CreateDirectoryChain(data) && ##class(%File).CopyFile(source_"SHA256SUMS", data_"SHA256SUMS"), "a module folder of its own with only SHA256SUMS: "_dir) Quit
		TStart
		Set ^Contrast.Config("route") = "ipm"
		Set row = ##class(Contrast.Data.InstallStage).KeyIdxOpen("data")
		Set row.state = "failed"
		$$$ThrowOnError(row.%Save())
		Kill row
		Set @node@("security") = "2026-11-30 12:00:00"
		// No option is load mode 0 on this route, unless the instance's environment sets one.
		For load = "0", "" {
			Continue:(load="")&&($SYSTEM.Util.GetEnviron("CONTRAST_LOAD_DATA")'="")
			Set sc = ##class(Contrast.Setup).Admit(0, load, dir)
			Do $$$AssertStatusNotOK(sc, "an install with -Dload=["_load_"] whose folder lacks the data files is refused")
			Do $$$AssertEquals($SYSTEM.Status.GetErrorText(sc), refusal, "with the folder first and the way on")
			Do $$$AssertTrue($Data(@node@("security")), "and the uninstall's record is kept")
		}
		Do $$$AssertStatusOK(##class(Contrast.Setup).Admit(0, "1", dir), "with -Dload=1, which downloads them, it is admitted")
		// A folder the instance's user cannot write to, as a copy another user made: the download could not be saved, so
		// the install that would download is refused at once, with the folder, the user and the two ways on. The
		// install admitted just above forgot the uninstall's record, so it is written again first.
		Set @node@("security") = "2026-11-30 12:00:00"
		Do ##class(%File).SetAttributes(data, 365)
		For load = "1", "bom" {
			Set sc = ##class(Contrast.Setup).Admit(0, load, dir)
			Do $$$AssertStatusNotOK(sc, "an install with -Dload="_load_" whose folder cannot be written is refused")
			Do ##class(Contrast.Stage.Data).Unwritable(data, .wrong, .way)
			Do $$$AssertEquals($SYSTEM.Status.GetErrorText(sc), "ERROR #5001: This install changed nothing and Contrast stays installed as it was: "_wrong_"; "_way, "with what is wrong and what to do, as stage data would say them")
			Do $$$AssertEquals(wrong, data_" cannot be written by "_##class(Contrast.Stage.Data).OsUser(), "what is wrong names the folder and the instance's user")
			Do $$$AssertTrue((way ? 1"give the copy to that user, ".E1"then run the install again") && (way '[ "-Dload"), "and what to do is to give the copy to that user, then the install: "_way)
			Do $$$AssertTrue($Data(@node@("security")), "and the uninstall's record is kept")
		}
		Do ##class(%File).SetAttributes(data, 493)
		Do $$$AssertStatusOK(##class(Contrast.Setup).Admit(0, "1", dir), "and admitted again once the folder can be written")
		Set @node@("security") = "2026-11-30 12:00:00"
		Set ^Contrast.Config("route") = "docker"
		Do $$$AssertStatusOK(##class(Contrast.Setup).Admit(0, "0", dir), "on the Docker route, whose image holds the files, it is admitted")
		Set ^Contrast.Config("route") = "ipm"
		Set row = ##class(Contrast.Data.InstallStage).KeyIdxOpen("data")
		Set row.state = "done"
		$$$ThrowOnError(row.%Save())
		Kill row
		Do $$$AssertStatusOK(##class(Contrast.Setup).Admit(0, "0", dir), "once stage data is done it reads no file, and the install is admitted")
		Set row = ##class(Contrast.Data.InstallStage).KeyIdxOpen("data")
		Set row.state = "failed"
		$$$ThrowOnError(row.%Save())
		Kill row
		Set placed = 0, iter = ##class(Contrast.Import.Check).Files().%GetIterator()
		While iter.%GetNext(, .file) { Set placed = placed + ##class(%File).CopyFile(source_file.file, data_file.file) }
		Do $$$AssertEquals(placed, ##class(Contrast.Import.Check).Files().%Size(), "the data files placed in the folder")
		Do $$$AssertStatusOK(##class(Contrast.Setup).Admit(0, "0", dir), "with the files in its folder the install is admitted")
		// The line the install ends with: one line of the start's length that names the command and the page.
		Set line = ##class(Contrast.Setup).#INSTALLED
		Do $$$AssertTrue(($Length(line) '> ##class(Contrast.Setup).#LINEMAX) && (line [ "do ##class(Contrast.Setup).Verify()") && (line [ "/contrast/index.html"), "the install's own last line fits one line and names the command to run and the page ("_$Length(line)_")")
	} Catch ex {
		Do $$$AssertStatusOK(ex.AsStatus(), "the refusal was read without an error")
	}
	While $TLevel > level { TRollback 1 }
	Do ##class(%File).RemoveDirectoryTree(dir)
}

/// After a start that met a load that died: stage data failed with the refusal, nothing was loaded a second time, and
/// readiness check data fails.
Method TestDiedLoad()
{
	Do ..Record("data", .state, , , .detail)
	Do $$$AssertEquals(state, "failed", "stage data is failed")
	Do $$$AssertTrue(detail [ "the product's tables already hold data, so nothing was loaded", "stage data's detail refuses to load")
	Do $$$AssertTrue(detail [ "run docker compose down -v, which removes the data", "stage data's detail says how to start again")
	Set line = "contrast stage data failed 999s " _ ##class(Contrast.Setup).Brief("data", detail)
	Do $$$AssertNotTrue(line [ "...", "the line is not cut: " _ line)
	Do $$$AssertTrue($Length(line) <= 200, "and keeps to 200 characters (" _ $Length(line) _ ")")
	Set tables = ..DataTables()
	For i = 1:1:$ListLength(tables) {
		Set table = $List(tables, i), want = $Select(table = "Carrier": 1, 1: 0)
		Do $$$AssertEquals(..Count("SC_Data." _ table), want, "SC_Data." _ table _ " still holds " _ want _ " rows: nothing was loaded")
	}
	Do $$$AssertEquals(..DiagCount(), $Get(^Contrast.Test("diedLoad", "sqlDiag"), "unset"), "no load wrote a new %SQL_Diag result")
	Set code = ..Get("/health/ready", .body)
	Try {
		Set answer = {}.%FromJSON(body)
	} Catch {
		Set answer = {}
	}
	Do $$$AssertEquals(code, 503, "GET /health/ready answers 503")
	Do $$$AssertEquals(answer.state, "not_ready", "the answer's state is not_ready")
	Set found = 0
	If $IsObject(answer.checks) {
		Set iterator = answer.checks.%GetIterator()
		While iterator.%GetNext(, .check) {
			Continue:check.id'="data"
			Set found = 1
			Do $$$AssertEquals(check.state, "fail", "check data fails")
		}
	}
	Do $$$AssertTrue(found, "the answer has check data")
}

/// AC-54.2, on F7 once its first start has stopped: stage workspace is done after stage data and its own check passes,
/// it created the base workspace alone, on scenario friday, and the routes that read a workspace answer for friday and
/// refuse monday, which the first build does not list.
Method TestWorkspaceStage()
{
	For stage = "instance", "ipm", "code", "data", "workspace" {
		Do ..Record(stage, .state, .startedAt, .endedAt, .detail)
		Set started(stage) = startedAt, ended(stage) = endedAt
		Do $$$AssertEquals(state, "done", "stage " _ stage _ " is done (its record reads " _ $Select(state = "": "no row", 1: state _ ": " _ $Extract(detail, 1, 300)) _ ")")
	}
	Do $$$AssertTrue((started("workspace") '= "") && (ended("data") '= "") && '(ended("data") ] started("workspace")), "stage workspace started no earlier than stage data ended (workspace started " _ started("workspace") _ ", data ended " _ ended("data") _ ")")

	Set detail = ""
	If ##class(%Dictionary.CompiledMethod).%ExistsId("Contrast.Stage.Workspace||Verify") {
		Set sc = ##class(Contrast.Stage.Workspace).Verify(.detail)
		Do $$$AssertStatusOK(sc, "stage workspace's own check passes: base exists, its current plan exists and is of its generation, and that plan's engine version is the running module's (it read: " _ detail _ ")")
	} Else {
		Do $$$AssertTrue(0, "stage workspace's own check passes (Contrast.Stage.Workspace has no compiled Verify)")
	}

	Set rs = ##class(%SQL.Statement).%ExecDirect(, "SELECT id, kind, scenario FROM Contrast_Data.Workspace")
	Set rows = 0, seen = $Select(rs.%SQLCODE < 0: "SQLCODE " _ rs.%SQLCODE _ " " _ rs.%Message, 1: "")
	While (rs.%SQLCODE >= 0) && rs.%Next() {
		Set rows = rows + 1, seen = seen _ $Select(seen = "": "", 1: "; ") _ rs.%Get("id") _ " " _ rs.%Get("kind") _ " " _ rs.%Get("scenario")
	}
	Do $$$AssertEquals(seen, "base base friday", "Contrast_Data.Workspace holds one row, base of kind base on scenario friday (it holds " _ rows _ ": " _ seen _ ")")

	// The routes, called from inside the instance at the address every instance test uses. Each body is read as JSON;
	// a body that is not JSON is read as an empty object, so the assertion that needs a field fails and names it.
	Set base = ##class(Contrast.Test.Health).Base()
	Set paths = $ListBuild("/import/report", "/import/report?scenario=monday", "/workspace", "/board", "/board?scenario=monday")
	For i = 1:1:$ListLength(paths) {
		Set path(i) = $List(paths, i), code(i) = "no answer", body(i) = {}
		Set request = ##class(%Net.HttpRequest).%New(), request.Timeout = 30
		Continue:$$$ISERR(request.Get(base _ path(i)))
		Set code(i) = request.HttpResponse.StatusCode, data = request.HttpResponse.Data
		Try {
			Set body(i) = {}.%FromJSON(data)
		} Catch {
		}
	}
	// A route answers 200 first, so its 404 for monday comes from the scenario check and not from a missing handler,
	// which answers 404 too.
	For pair = $ListBuild(1, 2, " with a report"), $ListBuild(4, 5, "") {
		Set ok = $List(pair, 1), monday = $List(pair, 2)
		Set answered = (code(ok) = 200) && $Select(ok = 1: $IsObject(body(ok).report), 1: 1)
		Do $$$AssertTrue(answered, "GET " _ path(ok) _ " answers 200" _ $List(pair, 3) _ " (it answered " _ code(ok) _ " " _ body(ok).code _ ")")
		If answered {
			Do $$$AssertTrue((code(monday) = 404) && (body(monday).code = "not_found"), "GET " _ path(monday) _ " answers 404 not_found (it answered " _ code(monday) _ " " _ body(monday).code _ ")")
		} Else {
			Do $$$LogMessage("GET " _ path(monday) _ " not judged: it is judged only once GET " _ path(ok) _ " answers 200")
		}
	}
	Set scenarios = $Select($IsObject(body(3).scenarios): body(3).scenarios.%ToJSON(), 1: "none")
	Do $$$AssertTrue((code(3) = 200) && (scenarios = "[""friday""]"), "GET /workspace answers 200 listing the scenario friday only (it answered " _ code(3) _ " " _ body(3).code _ ", scenarios " _ scenarios _ ")")
}

/// Notes how many <code>%SQL_Diag</code> results there are, so <method>TestStoppedStart</method> can tell that the
/// install that completed a stopped start loaded nothing, and the state of each stage's record at the stop, so it can
/// tell what the second install changed. Run in <code>SC</code> between the two installs of the stopped start, after
/// the first has stopped at its fail point. Changes nothing else.
ClassMethod MarkStoppedStart() As %Status
{
	Set sc = $$$OK
	Try {
		Set count = ..DiagCount()
		If count '= +count {
			Set sc = $$$ERROR($$$GeneralError, "counting the data load diagnostics: " _ count)
			Quit
		}
		Kill ^Contrast.Test("stoppedStart")
		Set ^Contrast.Test("stoppedStart", "sqlDiag") = count
		For i = 1:1:$ListLength(..Stages()) {
			Set stage = $List(..Stages(), i)
			Do ..Record(stage, .state)
			Set ^Contrast.Test("stoppedStart", "stage", stage) = $Select(state = "": "none", 1: state)
		}
	} Catch ex {
		Set sc = ex.AsStatus()
	}
	Quit sc
}

/// AC-54.3, after a first install that stopped at the fail point before stage workspace and a second install that
/// completed it: the point is cleared, stages data, workspace and product_loop are done, and stage workspace was not
/// done at the stop, so the second install changed it, as it changed every other stage it completed; the 17 tables
/// hold the snapshot's counts, the second install loaded nothing since <method>MarkStoppedStart</method>, and stage
/// product_loop's own check passes.
Method TestStoppedStart()
{
	Do $$$AssertNotTrue($Data(^Contrast.TestFailAt("stage_workspace")), "the fail point before stage workspace is cleared (it reads " _ $Get(^Contrast.TestFailAt("stage_workspace"), "unset") _ ")")
	For stage = "data", "workspace", "product_loop" {
		Do ..Record(stage, .state, , , .detail)
		Do $$$AssertEquals(state, "done", "stage " _ stage _ " is done (its record reads " _ $Select(state = "": "no row", 1: state _ ": " _ $Extract(detail, 1, 300)) _ ")")
	}
	// The stage states noted at the stop, against the states now.
	Set atStop = $Get(^Contrast.Test("stoppedStart", "stage", "workspace"))
	Do $$$AssertTrue((atStop '= "") && (atStop '= "done"), "stage workspace was not done at the stop (its record read " _ ..Shown(atStop) _ ")")
	Set changed = ""
	For i = 1:1:$ListLength(..Stages()) {
		Set stage = $List(..Stages(), i), then = $Get(^Contrast.Test("stoppedStart", "stage", stage))
		Do ..Record(stage, .state)
		Continue:((then = "") || (then = "done"))
		Set changed = changed _ $Select(changed = "": "", 1: ", ") _ stage _ " " _ then _ " to " _ $Select(state = "": "none", 1: state)
		Do $$$AssertEquals(state, "done", "stage " _ stage _ ", " _ then _ " at the stop, is done now (it reads " _ ..Shown(state) _ ")")
	}
	Do $$$LogMessage("the stages the second install changed: " _ $Select(changed = "": "none", 1: changed))
	// The snapshot's row counts are the ones the import tests hold.
	Set counts = $Parameter("Contrast.Test.Import", "COUNTS")
	Do $$$AssertEquals($Length(counts, ","), 17, "the snapshot's row counts name 17 tables (read: " _ counts _ ")")
	For i = 1:1:$Length(counts, ",") {
		Set table = $Piece($Piece(counts, ",", i), ":"), want = $Piece($Piece(counts, ",", i), ":", 2)
		Continue:table=""
		Set rows = ..Count("SC_Data." _ table)
		Do $$$AssertEquals(rows, want, "SC_Data." _ table _ " holds the snapshot's " _ want _ " rows (it holds " _ rows _ ")")
	}
	Set mark = $Get(^Contrast.Test("stoppedStart", "sqlDiag")), now = ..DiagCount()
	Do $$$AssertTrue(mark '= "", "the count of data load diagnostics was noted between the two installs (it reads " _ ..Shown(mark) _ ")")
	Do $$$AssertEquals(now, mark, "no data load ran during the second install (load diagnostics: " _ now _ " now, " _ $Select(mark = "": "none noted", 1: mark) _ " before it)")
	Set detail = ""
	If ##class(%Dictionary.CompiledMethod).%ExistsId("Contrast.Stage.ProductLoop||Verify") {
		Set sc = ##class(Contrast.Stage.ProductLoop).Verify(.detail)
		Do $$$AssertStatusOK(sc, "stage product_loop's own check passes (it read: " _ detail _ ")")
	} Else {
		Do $$$AssertTrue(0, "stage product_loop's own check passes (Contrast.Stage.ProductLoop has no compiled Verify)")
	}
}

/// AC-54.3's clause on F7-monday, a first start whose scenarios leave friday out: readiness check mode fails, with a
/// sentence of its own rather than one readiness gives a check it could not judge.
Method TestScenarioWithoutFriday()
{
	Set scenarios = "," _ ##class(Contrast.Setup).Setting("CONTRAST_SCENARIOS") _ ","
	Do $$$AssertTrue((scenarios [ ",monday,") && '(scenarios [ ",friday,"), "the instance lists monday and not friday (CONTRAST_SCENARIOS reads " _ $Extract(scenarios, 2, *-1) _ ")")
	Set code = ..Get("/health/ready", .body)
	Try {
		Set answer = {}.%FromJSON(body)
	} Catch {
		Set answer = {}
	}
	Set (state, detail) = "", found = 0
	If $IsObject(answer.checks) {
		Set iterator = answer.checks.%GetIterator()
		While iterator.%GetNext(, .check) {
			Continue:check.id'="mode"
			Set found = 1, state = check.state, detail = check.detail
		}
	}
	Do $$$AssertTrue(found, "GET /health/ready answers with check mode (it answered " _ code _ ")")
	Do $$$AssertEquals(state, "fail", "check mode fails (it reads " _ state _ ": " _ detail _ ")")
	// The sentences readiness gives any check that could not judge: its stage not done, its method missing, too slow, or
	// stopped by an error. A fail with one of them says nothing about the scenarios.
	Set judged = (detail '= "") && '$ListFind($ListBuild("stage code not done", "not built", "timed out", "The check stopped with an error."), detail)
	Do $$$AssertTrue(judged, "check mode fails with a sentence of its own, not one readiness gives a check it could not judge (it reads " _ detail _ ")")
}

/// Stage product_loop's steps for the analysis queue and the triggers, called one by one: the queue's own interval
/// is kept once and never overwritten, the queue runs at the configured interval, and the triggers are on. These steps
/// need none of the production's other classes.
Method TestProductLoopSteps()
{
	Quit:'..Built("StepInterval")
	Set queue = $Parameter("Contrast.Stage.ProductLoop", "QUEUEITEM"), want = ##class(Contrast.Setup).Setting("CONTRAST_ANALYSIS_INTERVAL_SECONDS")
	For pass = "first", "second" {
		Set detail = "", sc = ##class(Contrast.Stage.ProductLoop).StepInterval(.detail)
		Do $$$AssertStatusOK(sc, "the analysis queue's step runs, the " _ pass _ " time (it read: " _ detail _ ")")
		// 30 seconds is the interval the product ships for its analysis queue.
		Set kept = $Get(^Contrast.Install("changes", queue, "CallInterval")), runs = ..ItemSetting(queue, "Adapter", "CallInterval")
		Do $$$AssertEquals(kept, 30, "the product's interval for " _ queue _ ", 30, is kept after the " _ pass _ " call (it reads " _ ..Shown(kept) _ ")")
		Do $$$AssertEquals(runs, want, queue _ " runs every " _ want _ " seconds, as configured, after the " _ pass _ " call (it reads " _ ..Shown(runs) _ ")")
	}
	Set detail = "", sc = ##class(Contrast.Stage.ProductLoop).StepTriggers(.detail)
	Do $$$AssertStatusOK(sc, "the triggers' step runs (it read: " _ detail _ ")")
	Set on = $Get(^Contrast.Config("triggers"))
	Do $$$AssertEquals(on, 1, "the triggers are on (it reads " _ ..Shown(on) _ ")")
}

/// Stage product_loop on an instance whose first start stopped after stage data: run directly, it registers the
/// fourteen items as the stage's table gives them, enabled and marked as ours, sets the analysis queue and the triggers,
/// and reports what it did in one short line; run a second time it changes nothing, and its own check passes.
Method TestProductLoopRun()
{
	Quit:'..Built("Run")
	Set queue = $Parameter("Contrast.Stage.ProductLoop", "QUEUEITEM"), marker = $Parameter("Contrast.Stage.ProductLoop", "MARKER")
	Set want = ##class(Contrast.Setup).Setting("CONTRAST_ANALYSIS_INTERVAL_SECONDS")
	Set detail = "", sc = ##class(Contrast.Stage.ProductLoop).Run("", .detail)
	Do $$$AssertStatusOK(sc, "stage product_loop runs (it read: " _ detail _ ")")
	// The instance's production runs, as a first start leaves it, so the line is the one a completed start prints.
	Do $$$AssertTrue(##class(Contrast.Stage.ProductLoop).ProductionRunning(), "the product's production runs")
	Do $$$AssertEquals(detail, "Contrast's items running in Supply Chain Orchestrator's production", "the stage's line says what now exists (it reads: " _ detail _ ")")
	Do $$$AssertTrue($Length(detail) <= 80, "the stage's line is at most 80 characters (" _ $Length(detail) _ ")")
	Do ##class(Contrast.Stage.ProductLoop).ItemTable(.items)
	Do $$$AssertEquals($Get(items), 14, "the stage's table names fourteen items (it names " _ ..Shown($Get(items)) _ ")")
	For n = 1:1:$Get(items) {
		Set name = $List(items(n), 1), item = ..LoopItem(name)
		If '$$$AssertTrue($IsObject(item), "production item " _ name _ " is registered") {
			Continue
		}
		Do $$$AssertEquals(item.ClassName, $List(items(n), 2), "production item " _ name _ " runs class " _ $List(items(n), 2) _ " (it runs " _ item.ClassName _ ")")
		Do $$$AssertEquals(item.PoolSize, $List(items(n), 3), "production item " _ name _ " has pool " _ $List(items(n), 3) _ " (it has " _ item.PoolSize _ ")")
		Do $$$AssertEquals(item.Enabled, 1, "production item " _ name _ " is enabled (it reads " _ ..Shown(item.Enabled) _ ")")
		Do $$$AssertTrue(($Extract(item.Comment, 1, $Length(marker)) = marker) && (item.Comment = $List(items(n), 4)), "production item " _ name _ " carries the marker and its line (it reads: " _ item.Comment _ ")")
		Set settings = $ListGet(items(n), 5)
		For s = 1:1:$ListLength(settings) {
			Set setting = $List(settings, s), value = ..ItemSetting(name, $List(setting, 1), $List(setting, 2))
			Do $$$AssertEquals(value, $List(setting, 3), "production item " _ name _ " has " _ $List(setting, 2) _ " " _ $List(setting, 3) _ " (it has " _ ..Shown(value) _ ")")
		}
	}
	Set kept = $Get(^Contrast.Install("changes", queue, "CallInterval")), runs = ..ItemSetting(queue, "Adapter", "CallInterval"), on = $Get(^Contrast.Config("triggers"))
	Do $$$AssertEquals(kept, 30, "the product's interval for " _ queue _ ", 30, is kept (it reads " _ ..Shown(kept) _ ")")
	Do $$$AssertEquals(runs, want, queue _ " runs every " _ want _ " seconds (it reads " _ ..Shown(runs) _ ")")
	Do $$$AssertEquals(on, 1, "the triggers are on (it reads " _ ..Shown(on) _ ")")
	Set before = ..LoopFingerprint()
	Set detail = "", sc = ##class(Contrast.Stage.ProductLoop).Run("", .detail)
	Do $$$AssertStatusOK(sc, "stage product_loop runs a second time (it read: " _ detail _ ")")
	Set after = ..LoopFingerprint(), kept = $Get(^Contrast.Install("changes", queue, "CallInterval"))
	Do $$$AssertEquals(after, before, "the second run changed no item, setting or install value (" _ ..Difference(before, after) _ ")")
	Do $$$AssertEquals(kept, 30, "the product's interval, 30, is still kept after the second run (it reads " _ ..Shown(kept) _ ")")
	Set detail = "", sc = ##class(Contrast.Stage.ProductLoop).Verify(.detail)
	Do $$$AssertStatusOK(sc, "stage product_loop's own check passes (it read: " _ detail _ ")")
	Do $$$AssertEquals(detail, "our fourteen production items present; analysis queue, triggers, cubes and KPIs set", "the own check's detail (it read: " _ detail _ ")")
}

/// Stage product_loop's own check passes after a restart of the instance, with its detail. Run after
/// <method>TestProductLoopRun</method> and a restart.
Method TestProductLoopVerify()
{
	Quit:'..Built("Verify")
	Set detail = "", sc = ##class(Contrast.Stage.ProductLoop).Verify(.detail)
	Do $$$AssertStatusOK(sc, "stage product_loop's own check passes (it read: " _ detail _ ")")
	Do $$$AssertEquals(detail, "our fourteen production items present; analysis queue, triggers, cubes and KPIs set", "the own check's detail (it read: " _ detail _ ")")
}

/// Check production, called in the instance: it passes with its sentence and figures within 5 seconds, and fails
/// naming the part when the analysis queue's interval is changed by hand or one of our items is disabled. Each change
/// is put back, the interval by the stage's own step, and the check passes again.
Method TestProductLoopReady()
{
	Quit:'..Built("Ready")
	Set queue = $Parameter("Contrast.Stage.ProductLoop", "QUEUEITEM"), want = ##class(Contrast.Setup).Setting("CONTRAST_ANALYSIS_INTERVAL_SECONDS")
	Set started = $ZHorolog, passed = ##class(Contrast.Stage.ProductLoop).Ready(.detail, .figures), seconds = $ZHorolog - started
	// A call that spans midnight reads a negative difference.
	If seconds < 0 Set seconds = seconds + 86400
	Do $$$AssertTrue(passed, "check production passes (it read: " _ $Get(detail) _ ")")
	Do $$$AssertEquals($Get(detail), "Production and our fourteen items running.", "check production's sentence (it read: " _ $Get(detail) _ ")")
	Do $$$AssertTrue((seconds >= 0) && (seconds <= 5), "check production answers within 5 seconds (" _ seconds _ " s)")
	Set figures = $Get(figures)
	Set shown = $Select($IsObject(figures): figures.%ToJSON(), 1: "none")
	Do $$$AssertTrue($IsObject(figures) && (figures.%GetTypeOf("running") = "boolean") && (figures.running = 1), "check production's figure running is JSON true (they read " _ shown _ ")")
	Do $$$AssertTrue($IsObject(figures) && (figures.itemsRunning = 14) && (figures.analysisIntervalSeconds = want), "check production's figures say fourteen items run at the configured interval (they read " _ shown _ ")")

	Do $$$AssertStatusOK(..SetItemSetting(queue, "Adapter", "CallInterval", want + 1), "the analysis queue's interval is changed by hand")
	Set passed = ##class(Contrast.Stage.ProductLoop).Ready(.detail)
	Do $$$AssertNotTrue(passed, "check production fails while the interval differs")
	Set again = $Select($Get(^Contrast.Config("route")) = "docker": "start Contrast again, which sets it from that setting", 1: "run the install again, which sets it from that setting")
	Do $$$AssertEquals($Get(detail), "the product's analysis queue runs every " _ (want + 1) _ " s, not the CONTRAST_ANALYSIS_INTERVAL_SECONDS=" _ want _ " in force: " _ again _ ".", "check production names the interval, the setting and what sets it back (it read: " _ $Get(detail) _ ")")
	Do $$$AssertStatusOK(##class(Contrast.Stage.ProductLoop).StepInterval(.stepDetail), "the stage's own step sets the interval back (it read: " _ $Get(stepDetail) _ ")")
	Set kept = $Get(^Contrast.Install("changes", queue, "CallInterval"))
	Do $$$AssertEquals(kept, 30, "the product's interval, 30, is still kept, not the one set by hand (it reads " _ ..Shown(kept) _ ")")

	Do ##class(Contrast.Stage.ProductLoop).ItemTable(.items)
	Set name = $ListGet($Get(items(+$Get(items))))
	Do $$$AssertStatusOK(##class(Ens.Director).EnableConfigItem(name, 0, 1), "production item " _ name _ " is disabled by hand")
	Set passed = ##class(Contrast.Stage.ProductLoop).Ready(.detail)
	Do $$$AssertStatusOK(##class(Ens.Director).EnableConfigItem(name, 1, 1), "production item " _ name _ " is enabled again")
	Do $$$AssertNotTrue(passed, "check production fails while an item is disabled")
	Do $$$AssertEquals($Get(detail), "the production item " _ name _ " is disabled: " _ ..EnablesAgain() _ ".", "check production names the disabled item and what enables it (it read: " _ $Get(detail) _ ")")

	Set passed = ##class(Contrast.Stage.ProductLoop).Ready(.detail)
	Do $$$AssertTrue(passed, "check production passes again once both are put back (it read: " _ $Get(detail) _ ")")
}

/// Stage product_loop's IRIS BI steps on a completed first start: our five cubes and the product's shipment cube are
/// built, the shipment cube holds one fact per supply shipment loaded and that was checked, every KPI expected under
/// the switches in force is posted, and the dashboard's own check passes. The KPI step run again posts nothing and
/// leaves every stored definition as it was; the cube step run again leaves the check passing.
Method TestProductLoopBi()
{
	Quit:'..Built("StepKpis")
	Set cubes = $Parameter("Contrast.BI.Dashboard", "CUBES") _ ",SupplyShipmentCube:SC_Data.SupplyShipment"
	For i = 1:1:$Length(cubes, ",") {
		Set cube = $Piece($Piece(cubes, ",", i), ":")
		Do $$$AssertTrue(##class(Contrast.BI.Dashboard).CubeBuilt(cube, $Piece($Piece(cubes, ",", i), ":", 2)), "cube " _ cube _ " is built")
	}
	Set facts = $Get(^Contrast.Install("shipmentFacts"))
	Do $$$AssertEquals(facts, "{""facts"":1777,""checked"":1,""shipments"":1777}", "the shipment cube's 1,777 facts were checked against the shipments loaded (it reads " _ ..Shown(facts) _ ")")
	Set names = ##class(Contrast.Product.Kpi).Expected()
	For i = 1:1:$ListLength(names) {
		Set sc = ##class(Contrast.Product.Kpi).ReadDefinition($List(names, i), "", .httpStatus, , .definition)
		Do $$$AssertEquals(httpStatus, 200, "KPI " _ $List(names, i) _ " is posted (HTTP " _ httpStatus _ ")")
		Set before($List(names, i)) = $Select($IsObject(definition): definition.%ToJSON(), 1: "")
	}
	Do $$$AssertTrue(##class(Contrast.BI.Dashboard).Ready(.why), "the dashboard's own check passes (it read: " _ $Get(why) _ ")")

	Set detail = "", sc = ##class(Contrast.Stage.ProductLoop).StepKpis(.detail)
	Do $$$AssertStatusOK(sc, "the KPI step runs again (it read: " _ detail _ ")")
	Do $$$AssertEquals(detail, "0 KPIs posted, " _ $ListLength(names) _ " already there", "and posts nothing (it read: " _ detail _ ")")
	For i = 1:1:$ListLength(names) {
		Do ##class(Contrast.Product.Kpi).ReadDefinition($List(names, i), "", .httpStatus, , .definition)
		Set after = $Select($IsObject(definition): definition.%ToJSON(), 1: "")
		Do $$$AssertEquals(after, before($List(names, i)), "KPI " _ $List(names, i) _ "'s stored definition is unchanged")
	}
	Set detail = "", sc = ##class(Contrast.Stage.ProductLoop).StepCubes(.detail)
	Do $$$AssertStatusOK(sc, "the cube step runs again (it read: " _ detail _ ")")
	Do $$$AssertTrue(##class(Contrast.Stage.ProductLoop).DashboardReady(.why), "and the dashboard's own check still passes (it read: " _ $Get(why) _ ")")
}

/// The KPI step posts an issue KPI only while the item it sends its issues to runs: with the shortage analysis
/// disabled by hand it stops, naming the item and what enables it; enabled again, the step passes.
Method TestKpiStepNamesItem()
{
	Quit:'..Built("StepKpis")
	Set issueRoute = ##class(Contrast.Setup).Setting("CONTRAST_ISSUE_ROUTE")
	If '$$$AssertNotEquals(issueRoute, "api", "the decision KPI is posted on this instance (CONTRAST_ISSUE_ROUTE " _ ..Shown(issueRoute) _ ")") Quit
	Set name = "Contrast.BP.ShortageAnalysis"
	Do $$$AssertStatusOK(##class(Ens.Director).EnableConfigItem(name, 0, 1), "production item " _ name _ " is disabled by hand")
	Set detail = "", sc = ##class(Contrast.Stage.ProductLoop).StepKpis(.detail)
	Do $$$AssertStatusOK(##class(Ens.Director).EnableConfigItem(name, 1, 1), "production item " _ name _ " is enabled again")
	Do $$$AssertStatusNotOK(sc, "the KPI step stops while the item is disabled")
	Do $$$AssertEquals(detail, "the production item " _ name _ " is disabled: " _ ..EnablesAgain(), "it names the item and what enables it (it read: " _ detail _ ")")
	Set detail = "", sc = ##class(Contrast.Stage.ProductLoop).StepKpis(.detail)
	Do $$$AssertStatusOK(sc, "the KPI step passes once the item runs again (it read: " _ detail _ ")")
}

/// The stage's own check reads our KPIs and cubes back: with a KPI definition removed from the product it fails
/// naming the KPI, and the KPI step posts it again; with one of our cubes emptied it fails naming the cube, and the
/// cube step builds it again. The check passes after each.
Method TestProductLoopVerifyBi()
{
	Quit:'..Built("StepKpis")
	Set kpi = "ContrastPartsShort", again = $Select($Get(^Contrast.Config("route")) = "docker": "start Contrast again, and the stage ", 1: "run the install again, which ")
	Do ##class(Contrast.Product.Kpi).DeleteDefinition(kpi, "", .httpStatus)
	Do $$$AssertEquals(httpStatus, 200, "KPI " _ kpi _ " is removed from the product by hand (HTTP " _ httpStatus _ ")")
	Set detail = "", sc = ##class(Contrast.Stage.ProductLoop).Verify(.detail)
	Do $$$AssertStatusNotOK(sc, "the stage's own check fails while the KPI is missing")
	Do $$$AssertEquals(detail, "KPI " _ kpi _ " is not posted in Supply Chain Orchestrator: " _ again _ "posts it again", "it names the KPI and what posts it (it read: " _ detail _ ")")
	Set detail = "", sc = ##class(Contrast.Stage.ProductLoop).StepKpis(.detail)
	Do $$$AssertStatusOK(sc, "the KPI step runs (it read: " _ detail _ ")")
	Do $$$AssertEquals(detail, "1 KPI posted, " _ ($ListLength(##class(Contrast.Product.Kpi).Expected()) - 1) _ " already there", "and posts the one missing (it read: " _ detail _ ")")
	Set detail = "", sc = ##class(Contrast.Stage.ProductLoop).Verify(.detail)
	Do $$$AssertStatusOK(sc, "the stage's own check passes again (it read: " _ detail _ ")")

	Set cube = "ContrastExposure"
	Do $$$AssertStatusOK(##class(%DeepSee.Utils).%KillCube(cube), "cube " _ cube _ " is emptied by hand")
	Set detail = "", sc = ##class(Contrast.Stage.ProductLoop).Verify(.detail)
	Do $$$AssertStatusNotOK(sc, "the stage's own check fails while the cube is empty")
	Do $$$AssertEquals(detail, "the cube " _ cube _ " is not built: " _ again _ "builds it again", "it names the cube and what builds it (it read: " _ detail _ ")")
	Set detail = "", sc = ##class(Contrast.Stage.ProductLoop).StepCubes(.detail)
	Do $$$AssertStatusOK(sc, "the cube step builds it again (it read: " _ detail _ ")")
	Set detail = "", sc = ##class(Contrast.Stage.ProductLoop).Verify(.detail)
	Do $$$AssertStatusOK(sc, "the stage's own check passes again (it read: " _ detail _ ")")
}

/// The stage waits for the cube sync's mark: with changed rows marked two minutes ago, the dashboard's own check
/// fails at once, and the stage's wait passes once the running hand-off worker has synchronised the cubes, well within
/// its bound.
Method TestDashboardWait()
{
	Quit:'..Built("DashboardReady")
	Set ^Contrast.CubeDirty = $System.SQL.Functions.DATEADD("ss", -120, $ZDateTime($ZTimeStamp, 3, 1, 0))
	Do $$$AssertNotTrue(##class(Contrast.BI.Dashboard).Ready(.why), "the dashboard's own check fails with changes marked two minutes ago (it read: " _ $Get(why) _ ")")
	Set started = $ZHorolog, passed = ##class(Contrast.Stage.ProductLoop).DashboardReady(.why), seconds = $ZHorolog - started
	Do $$$AssertTrue(passed, "the stage's wait passes once the worker has synchronised the cubes (it read: " _ $Get(why) _ ")")
	Do $$$AssertTrue(seconds < $Parameter("Contrast.Stage.ProductLoop", "BISECONDS"), "within its bound (" _ $FNumber(seconds, "", 1) _ " s)")
	Do $$$AssertNotTrue($Data(^Contrast.CubeDirty), "and the mark is cleared")
}

/// Step (g) on a first start with the weather source fixture: its match is recorded, matched and checked, with the
/// two humidity settings in force; the stage's own check of (g) passes; and step (g) run again passes and records the
/// same match.
Method TestProductLoop()
{
	Quit:'..Built("StepWeather")
	Set source = ##class(Contrast.Weather.Status).SourceInUse()
	If '$$$AssertEquals(source, "fixture", "the weather source is the fixture on this instance (it is " _ ..Shown(source) _ ")") Quit
	For pass = "first start", "second run" {
		If pass = "second run" {
			Set detail = "", sc = ##class(Contrast.Stage.ProductLoop).StepWeather(.detail)
			Do $$$AssertStatusOK(sc, "step (g) runs again (it read: " _ detail _ ")")
			Do $$$AssertEquals(detail, "weather fixture matched", "and matches (it read: " _ detail _ ")")
		}
		Set text = $Get(^Contrast.Install("weatherMatch")), record = ""
		Try {
			Set record = {}.%FromJSON(text)
		} Catch {
		}
		If '$$$AssertTrue($IsObject(record), "the match is recorded after the " _ pass _ " (it reads " _ ..Shown(text) _ ")") Continue
		Do $$$AssertTrue((record.matched = 1) && (record.checked = 1) && (record.field = ""), "matched and checked, with no field differing (" _ text _ ")")
		Do $$$AssertTrue($IsObject(record.with) && (record.with."CONTRAST_HUMIDITY_THRESHOLD_PCT" = ##class(Contrast.Setup).Setting("CONTRAST_HUMIDITY_THRESHOLD_PCT")) && (record.with."CONTRAST_HUMIDITY_MIN_HOURS" = ##class(Contrast.Setup).Setting("CONTRAST_HUMIDITY_MIN_HOURS")), "with the two humidity settings in force")
		Do $$$AssertTrue(record.at ? 4N1"-"2N1"-"2N1"T"2N1":"2N1":"2N1"Z", "and its time in UTC (" _ record.at _ ")")
	}
	Set detail = "", sc = ##class(Contrast.Stage.ProductLoop).VerifyWeather(.detail)
	Do $$$AssertStatusOK(sc, "the stage's own check of (g) passes (it read: " _ detail _ ")")
}

/// The base workspace's stored humidity figure after a first start is the episode the humidity status reads: on F1,
/// 11 hours from the fixture, replayed. Stage workspace publishes the plan before any weather pass; step (g) writes
/// the row after its pass.
Method TestHumidityRow()
{
	Set workspace = ##class(Contrast.Data.Workspace).KeyIdxOpen("base", 0)
	If '$$$AssertTrue($IsObject(workspace), "the base workspace exists") Quit
	Set plan = workspace.currentPlanId
	&sql(SELECT value, source, freshness INTO :value, :source, :freshness FROM Contrast_Data.BoardFigure WHERE workspaceId = 'base' AND figureId = 'humidity' AND planId = :plan)
	If '$$$AssertEquals(SQLCODE, 0, "the humidity row of " _ plan _ " exists (SQLCODE " _ SQLCODE _ ")") Quit
	Do $$$AssertStatusOK(##class(Contrast.Weather.Status).Read("base", .status), "the humidity status reads")
	Set hours = $Select($IsObject(status.episode): status.episode.hours, 1: "")
	Do $$$AssertEquals(value, hours, "the stored figure is the live episode's hours (" _ ..Shown(value) _ " and " _ ..Shown(hours) _ ")")
	Do $$$AssertEquals(source, status.source, "and its source (" _ ..Shown(source) _ ")")
	Do $$$AssertEquals(freshness, status.freshness, "and its freshness (" _ ..Shown(freshness) _ ")")
	Do $$$AssertTrue((value = 11) && (source = "fixture") && (freshness = "replay"), "on F1: 11 hours, fixture, replay (it reads " _ ..Shown(value) _ ", " _ ..Shown(source) _ ", " _ ..Shown(freshness) _ ")")
}

/// The dashboard step queues the cube rebuilds that the flag syncs left marked while check bi did not pass: with a
/// part marked for the decision cube and a location for the humidity cube, it removes both marks and queues one
/// decision flag sync and one humidity flag sync for them; run again, it queues nothing. The subjects are ones this
/// instance has already synchronised, so the syncs the worker then sends change nothing.
Method TestReadyQueuesRebuild()
{
	Quit:'..Built("StepReady")
	Set decision = $Parameter("Contrast.Handoff.DecisionFlagSync", "CUBE"), humidity = $Parameter("Contrast.Handoff.HumidityFlagSync", "CUBE")
	&sql(SELECT TOP 1 objectId INTO :part FROM Contrast_Data.Handoff WHERE workspaceId = 'base' AND kind = 'decision_flag_sync')
	If '$$$AssertEquals(SQLCODE, 0, "a part has had a decision flag sync on this instance (SQLCODE " _ SQLCODE _ ")") Quit
	&sql(SELECT TOP 1 objectId INTO :location FROM Contrast_Data.Handoff WHERE workspaceId = 'base' AND kind = 'humidity_flag_sync')
	If '$$$AssertEquals(SQLCODE, 0, "a location has had a humidity flag sync on this instance (SQLCODE " _ SQLCODE _ ")") Quit
	Try {
		Do ..NewSyncs("decision_flag_sync", part, .decisionIds), ..NewSyncs("humidity_flag_sync", location, .humidityIds)
		Set now = $ZDateTime($ZTimeStamp, 3, 1, 0)
		Set ^Contrast.CubeRebuild(decision, part) = now, ^Contrast.CubeRebuild(humidity, location) = now
		Set detail = "", sc = ##class(Contrast.Stage.ProductLoop).StepReady(.detail)
		Do $$$AssertStatusOK(sc, "the dashboard step passes with rebuilds marked (it read: " _ detail _ ")")
		Do $$$AssertNotTrue($Data(^Contrast.CubeRebuild(decision, part)), "the mark of " _ part _ " on " _ decision _ " is removed")
		Do $$$AssertNotTrue($Data(^Contrast.CubeRebuild(humidity, location)), "the mark of " _ location _ " on " _ humidity _ " is removed")
		Set queued = ..NewSyncs("decision_flag_sync", part, .decisionIds)
		Do $$$AssertEquals(queued, 1, "one decision flag sync is queued for " _ part _ " (" _ queued _ ")")
		Set queued = ..NewSyncs("humidity_flag_sync", location, .humidityIds)
		Do $$$AssertEquals(queued, 1, "one humidity flag sync is queued for " _ location _ " (" _ queued _ ")")
		Set detail = "", sc = ##class(Contrast.Stage.ProductLoop).StepReady(.detail)
		Do $$$AssertStatusOK(sc, "the dashboard step runs again (it read: " _ detail _ ")")
		Set queued = ..NewSyncs("decision_flag_sync", part, .decisionIds) + ..NewSyncs("humidity_flag_sync", location, .humidityIds)
		Do $$$AssertEquals(queued, 0, "and queues nothing (" _ queued _ ")")
		// The worker sends the two syncs within seconds; the test ends once it has, so no later test meets them.
		For i = 1:1:60 {
			Set open = ..SyncsOpen(.decisionIds) + ..SyncsOpen(.humidityIds)
			Quit:open=0
			Hang 1
		}
		Do $$$AssertEquals(open, 0, "the worker has sent both syncs within 60 s (" _ open _ " not yet)")
	} Catch ex {
		Do $$$AssertStatusOK(ex.AsStatus(), "the rebuild test ran to its end")
	}
	Kill ^Contrast.CubeRebuild(decision, part), ^Contrast.CubeRebuild(humidity, location)
}

/// The count of hand-offs of <var>kind</var> for <var>subject</var> in the base workspace that are not in
/// <var>ids</var>, whatever their state; each is added to <var>ids</var>, marked as new once <var>ids</var> already
/// held a first reading.
ClassMethod NewSyncs(kind As %String, subject As %String, ByRef ids) As %Integer [ Private ]
{
	Set rs = ##class(%SQL.Statement).%ExecDirect(, "SELECT id FROM Contrast_Data.Handoff WHERE workspaceId = 'base' AND kind = ? AND objectId = ?", kind, subject)
	If rs.%SQLCODE < 0 $$$ThrowStatus($$$ERROR($$$SQLError, rs.%SQLCODE, rs.%Message))
	Set new = 0, first = '$Data(ids)
	While rs.%Next() {
		Continue:$Data(ids(rs.id))
		Set ids(rs.id) = 'first, new = new + 1
	}
	// An empty first reading still counts as one.
	Set ids = 1
	Quit new
}

/// The count of the hand-offs marked new in <var>ids</var> that are still queued or running.
ClassMethod SyncsOpen(ByRef ids) As %Integer [ Private ]
{
	Set open = 0, id = ""
	For {
		Set id = $Order(ids(id))
		Quit:id=""
		Continue:'ids(id)
		&sql(SELECT state INTO :state FROM Contrast_Data.Handoff WHERE workspaceId = 'base' AND id = :id)
		If (SQLCODE = 0) && ((state = "queued") || (state = "running")) Set open = open + 1
	}
	Quit open
}

/// The stage's own check of the weather pass compares the stored episodes with the fixture: with the first episode's
/// hours changed by hand it fails, naming the field and what reads the fixture again; with only the humidity
/// decision's options changed, which the planner's decision and a reset of the base workspace may do, it still passes,
/// although the fixture's comparison sees the difference. Each change is put back, and the check passes after.
Method TestVerifyWeather()
{
	Quit:'..Built("VerifyWeather")
	Set source = ##class(Contrast.Weather.Status).SourceInUse()
	If '$$$AssertEquals(source, "fixture", "the weather source is the fixture on this instance (it is " _ ..Shown(source) _ ")") Quit
	Set threshold = +##class(Contrast.Setup).Setting("CONTRAST_HUMIDITY_THRESHOLD_PCT"), minHours = +##class(Contrast.Setup).Setting("CONTRAST_HUMIDITY_MIN_HOURS")
	&sql(SELECT TOP 1 id, hours INTO :episode, :hours FROM Contrast_Data.ExposureEpisode WHERE source = 'fixture' AND thresholdPct = :threshold AND minHours = :minHours ORDER BY firstHourAt)
	If '$$$AssertEquals(SQLCODE, 0, "the fixture's first episode is stored (SQLCODE " _ SQLCODE _ ")") Quit
	Set again = $Select($Get(^Contrast.Config("route")) = "docker": "start Contrast again, and the stage ", 1: "run the install again, which ")
	Try {
		Set changed = hours + 1
		&sql(UPDATE Contrast_Data.ExposureEpisode SET hours = :changed WHERE id = :episode)
		If $$$AssertEquals(SQLCODE, 0, "episode " _ episode _ "'s hours are changed by hand (SQLCODE " _ SQLCODE _ ")") {
			Set detail = "", sc = ##class(Contrast.Stage.ProductLoop).Verify(.detail)
			Do $$$AssertStatusNotOK(sc, "the stage's own check fails while the episode differs")
			Do $$$AssertEquals(detail, "the humidity figures differ from what the weather fixture expects at exposureEpisodes[0].hours: " _ again _ "reads the fixture again", "it names the field and what reads the fixture (it read: " _ detail _ ")")
		}
	} Catch ex {
		Do $$$AssertStatusOK(ex.AsStatus(), "the episode test ran to its end")
	}
	&sql(UPDATE Contrast_Data.ExposureEpisode SET hours = :hours WHERE id = :episode)
	Do $$$AssertEquals(SQLCODE, 0, "the episode's hours are put back (SQLCODE " _ SQLCODE _ ")")

	&sql(SELECT TOP 1 id, legalOptions INTO :issue, :options FROM Contrast_Data.DecisionIssue WHERE workspaceId = 'base' AND subjectKind = 'humidity' AND episodeId = :episode)
	If $$$AssertEquals(SQLCODE, 0, "the episode's humidity decision issue is stored (SQLCODE " _ SQLCODE _ ")") {
		Try {
			Set changed = $Select(options = "A": "B", 1: "A")
			&sql(UPDATE Contrast_Data.DecisionIssue SET legalOptions = :changed WHERE workspaceId = 'base' AND id = :issue)
			If $$$AssertEquals(SQLCODE, 0, "the decision's options are changed by hand (SQLCODE " _ SQLCODE _ ")") {
				Do ##class(Contrast.Weather.Fixture).Match(.field)
				Do $$$AssertEquals(field, "decision.options", "the fixture's comparison sees the decision differ (it read " _ ..Shown(field) _ ")")
				Set detail = "", sc = ##class(Contrast.Stage.ProductLoop).VerifyWeather(.detail)
				Do $$$AssertStatusOK(sc, "the stage's own check of the weather pass still passes (it read: " _ detail _ ")")
			}
		} Catch ex {
			Do $$$AssertStatusOK(ex.AsStatus(), "the decision test ran to its end")
		}
		&sql(UPDATE Contrast_Data.DecisionIssue SET legalOptions = :options WHERE workspaceId = 'base' AND id = :issue)
		Do $$$AssertEquals(SQLCODE, 0, "the decision's options are put back (SQLCODE " _ SQLCODE _ ")")
	}
	Set detail = "", sc = ##class(Contrast.Stage.ProductLoop).VerifyWeather(.detail)
	Do $$$AssertStatusOK(sc, "the check passes once both are put back (it read: " _ detail _ ")")
}

/// The cube step sets the dashboard's damp spells to the weather source in use: with CONTRAST_WEATHER_SOURCE stored
/// as live, the damp spells show live, and with fixture again they show fixture. Our services do nothing meanwhile, so
/// no weather pass reads the live source. The setting and the services are put back.
Method TestCubeStepFollowsSource()
{
	Quit:'..Built("StepCubes")
	Set name = "CONTRAST_WEATHER_SOURCE", had = $Data(^Contrast.Config("setting", name), stored) # 2, triggers = $Get(^Contrast.Config("triggers"))
	Try {
		Set ^Contrast.Config("triggers") = 0
		For source = "live", "fixture" {
			Set ^Contrast.Config("setting", name) = source
			Set detail = "", sc = ##class(Contrast.Stage.ProductLoop).StepCubes(.detail)
			Do $$$AssertStatusOK(sc, "the cube step runs with the source " _ source _ " (it read: " _ detail _ ")")
			Do $$$AssertEquals(##class(Contrast.BI.Dashboard).SourceShown(), source, "and the damp spells show " _ source)
		}
	} Catch ex {
		Do $$$AssertStatusOK(ex.AsStatus(), "the source test ran to its end")
	}
	If had {
		Set ^Contrast.Config("setting", name) = stored
	} Else {
		Kill ^Contrast.Config("setting", name)
	}
	Set ^Contrast.Config("triggers") = triggers
	Do ##class(Contrast.BI.Dashboard).FollowSource(##class(Contrast.Weather.Status).SourceInUse())
}

/// The interval step's failure sentence, as a reader sees it on the stage's line and the closing line: with
/// CONTRAST_ANALYSIS_INTERVAL_SECONDS not a number, a decimal, 0 and one too large, the step refuses, its detail is the
/// sentence word for word, naming the setting and its value and what to change, one error line of the stage holds that sentence, and the
/// production's interval is not changed. The setting is put back after.
Method TestIntervalSentence()
{
	Set name = "CONTRAST_ANALYSIS_INTERVAL_SECONDS", queue = $Parameter("Contrast.Stage.ProductLoop", "QUEUEITEM")
	Set had = $Data(^Contrast.Config("setting", name), stored) # 2
	Set before = ..ItemSetting(queue, "Adapter", "CallInterval")
	Try {
		For value = "x", "100000", "2.5", "0" {
			Set want = name _ "=" _ value _ " is not 1 to 99999 whole seconds: " _ ##class(Contrast.Setup).SettingFix(name, "2")
			Set ^Contrast.Config("setting", name) = value, last = ..LastLog(), detail = ""
			Set sc = ##class(Contrast.Stage.ProductLoop).StepInterval(.detail)
			Do $$$AssertStatusNotOK(sc, "the interval step refuses " _ value)
			Do $$$AssertEquals(detail, want, "the interval step's sentence for " _ value _ " (it read: " _ detail _ ")")
			Do $$$AssertEquals($System.Status.GetErrorText(sc), "ERROR #5001: " _ want, "the step's status carries the same sentence")
			Set n = ..ErrorLines(last, $Parameter("Contrast.Stage.ProductLoop", "EVENT"), want)
			Do $$$AssertEquals(n, 1, "one error line of stage product_loop holds the sentence for " _ value _ " (" _ n _ " found)")
			Set now = ..ItemSetting(queue, "Adapter", "CallInterval")
			Do $$$AssertEquals(now, before, "the analysis queue's interval is not changed (it reads " _ ..Shown(now) _ ")")
		}
	} Catch ex {
		Do $$$AssertTrue(0, "the interval test ran to its end: " _ ex.DisplayString())
	}
	If had { Set ^Contrast.Config("setting", name) = stored } Else { Kill ^Contrast.Config("setting", name) }
	Do $$$AssertStatusOK(##class(Contrast.Stage.ProductLoop).StepInterval(.stepDetail), "the interval step passes again once the setting is put back (it read: " _ $Get(stepDetail) _ ")")
}

/// A sentence of stage workspace for an error nobody composed one for, as the stage's line shows it: it names what was
/// not done and ends with the place to look, and one error line of the stage holds the error's own text there.
Method TestWorkspaceSentence()
{
	Set last = ..LastLog(), text = "a failure made by the test at " _ $ZDateTime($ZTimeStamp, 3, 1, 3)
	Set sentence = ##class(Contrast.Stage.Workspace).Why($$$ERROR($$$GeneralError, text), "row")
	Do $$$AssertEquals(sentence, "the base workspace could not be saved: read why in " _ ##class(Contrast.Log).WhereToLook(), "stage workspace's sentence for a row not saved (it read: " _ sentence _ ")")
	Do $$$AssertNotTrue(sentence [ text, "the sentence holds no error text of the instance")
	Set n = ..ErrorLines(last, "stage_workspace_error", "ERROR #5001: " _ text)
	Do $$$AssertEquals(n, 1, "one error line of stage workspace holds the error's own text (" _ n _ " found)")
}

/// What check production gives as the one thing to do for a disabled item: the stage's own words for it.
ClassMethod EnablesAgain() As %String [ Private ]
{
	If $Get(^Contrast.Config("route")) = "docker" Quit "start Contrast again, and the stage enables it again"
	Quit "run the install again, which enables it again"
}

/// Stage data refuses a rule setting the plan cannot use before it loads anything, since its checks read the planning
/// date and the shelf life, with the sentence of stage workspace: <code>CONTRAST_SHELF_LIFE_DAYS=abc</code> names the
/// setting, its value and what to change, and the load mode kept is not changed.
Method TestDataRefusesRule()
{
	Set name = "CONTRAST_SHELF_LIFE_DAYS", had = $Data(^Contrast.Config("setting", name), was) # 2, before = $Get(^Contrast.Import("loadMode"))
	Set ^Contrast.Config("setting", name) = "abc"
	Try {
		Set sc = ##class(Contrast.Stage.Data).Run("1", .detail)
		Do $$$AssertStatusNotOK(sc, "stage data refuses CONTRAST_SHELF_LIFE_DAYS=abc")
		Do $$$AssertEquals(detail, "CONTRAST_SHELF_LIFE_DAYS=abc is not a whole number of days from 0 to 365: "_##class(Contrast.Setup).SettingFix(name, "a number such as 21"), "with the sentence that names it")
		Do $$$AssertEquals($Get(^Contrast.Import("loadMode")), before, "and the load mode kept is not changed")
	} Catch ex {
		Do $$$AssertStatusOK(ex.AsStatus(), "the refusal ran without an error")
	}
	If had { Set ^Contrast.Config("setting", name) = was } Else { Kill ^Contrast.Config("setting", name) }
}

/// Stage data's sentence for a load mode it does not know, word for word as a reader sees it on the stage's line:
/// the setting with its value, then what to change and where, on this instance's route. Nothing is loaded or changed,
/// since the stage refuses before it reads a table.
Method TestLoadModeSentence()
{
	Set before = $Get(^Contrast.Import("loadMode"))
	Set sc = ##class(Contrast.Stage.Data).Run("2", .detail)
	Do $$$AssertStatusNotOK(sc, "stage data refuses load mode 2")
	If $Get(^Contrast.Config("route")) = "docker" {
		Set want = "CONTRAST_LOAD_DATA=2 is not a load mode: remove that line from .env, or set it to 1, 0 or bom"
	} Else {
		Set want = "CONTRAST_LOAD_DATA=2 is not a load mode: remove CONTRAST_LOAD_DATA from the instance's environment, or set it there to 1, 0 or bom"
	}
	Do $$$AssertEquals($Get(detail), want, "stage data's sentence for load mode 2 (it read: " _ $Get(detail) _ ")")
	Do $$$AssertEquals($System.Status.GetErrorText(sc), "ERROR #5001: " _ want, "the stage's status carries the same sentence")
	Do $$$AssertEquals($Get(^Contrast.Import("loadMode")), before, "the kept load mode is not changed")
}

/// The remedies that depend on what the instance holds, on both routes: stage data's short form of a failed report
/// (after a load on Docker a start from clean, on the package manager's route the data files deleted, which the load
/// downloads again, and a fresh instance; with nothing loaded, a start from clean with load mode 1
/// on Docker; the BOM's load when IC-26 is the one failed check, else the records put right, also for one other check
/// failing alone; a check that only differs
/// is not counted), a custom attribute of another type (a fresh instance), the empty product with load mode 0 and the BOM's load (each in the route's own command),
/// and a changed data file, which neither the repository nor the release holds (on Docker the image's checked copy, on
/// the package manager's route the file deleted so the load downloads it), while SHA256SUMS is still put back from them.
/// The route and the kept load mode are set for each case and put back.
Method TestFailureRemedies()
{
	Set route = $Get(^Contrast.Config("route")), mode = $Get(^Contrast.Import("loadMode")), root = $Get(^||Contrast.Install("root"))
	Try {
		Set report = {"mode": "loaded", "errors": 1, "checks": [
			{"id": "IC-01", "severity": "error", "result": "passed"},
			{"id": "IC-02", "severity": "error", "result": "differs"},
			{"id": "IC-09", "severity": "warning", "result": "failed"},
			{"id": "IC-26", "severity": "error", "result": "failed"}]}
		Set clean = "run docker compose down -v, which removes the data"
		Set ^||Contrast.Install("root") = "/home/irisowner/contrast/"
		Set fresh = "install Contrast on a fresh Supply Chain Orchestrator 1.7.3 instance"

		Set ^Contrast.Config("route") = "docker", ^Contrast.Import("loadMode") = "1"
		Do $$$AssertEquals(##class(Contrast.Setup).Brief("data", report.%ToJSON()), "data/dataset fails 1 of 4 checks (IC-26): run docker compose down -v, which removes the data, then docker compose up -d --wait", "Docker, loaded: a start from clean, the image's checked files loaded again")
		Set report.mode = "existing"
		Do $$$AssertEquals(##class(Contrast.Setup).Brief("data", report.%ToJSON()), "the product's tables held rows, so nothing was loaded, and they fail 1 of 4 checks (IC-26): run docker compose down -v, which removes the data", "Docker, load mode 1, nothing loaded: a start from clean")
		Set ^Contrast.Import("loadMode") = "0"
		Do $$$AssertEquals(##class(Contrast.Setup).Brief("data", report.%ToJSON()), "the bill of materials lacks rows for open orders, so 1 of 4 checks fails (IC-26): set CONTRAST_LOAD_DATA=bom in .env, and the next start loads it", "Docker, load mode 0, IC-26 alone: the BOM's load")
		Set two = {}.%FromJSON(report.%ToJSON())
		Do two.checks.%Push({"id": "IC-05", "severity": "error", "result": "failed"})
		Set brief = ##class(Contrast.Setup).Brief("data", two.%ToJSON())
		Do $$$AssertEquals($Piece(brief, "; ", 1), "the product's tables fail 2 of 5 checks (IC-26, IC-05): put those records right", "Docker, load mode 0, another check failing too: the records put right ("_brief_")")
		// One failed check that is not IC-26 is no missing BOM row, so the line keeps the records put right.
		Set other = {}.%FromJSON(two.%ToJSON())
		Do other.checks.%Get(3).%Set("result", "passed")
		Set brief = ##class(Contrast.Setup).Brief("data", other.%ToJSON())
		Do $$$AssertEquals($Piece(brief, "; ", 1), "the product's tables fail 1 of 5 checks (IC-05): put those records right", "Docker, load mode 0, another check failing alone: the records put right ("_brief_")")
		Do $$$AssertEquals(##class(Contrast.Stage.Code).AttributesSentence("contrastHumidityAlert on Location exists with dataType String, not Boolean; an attribute cannot be changed or removed, so start from a fresh instance", 1), "contrastHumidityAlert on Location exists with dataType String, not Boolean: "_clean, "Docker: an attribute of another type, a start from clean")
		Do $$$AssertEquals(##class(Contrast.Stage.Data).EmptySentence(), "CONTRAST_LOAD_DATA=0 loads nothing and the product's tables are empty, so the board will be too: remove that line from .env, then "_clean, "Docker: the empty product")
		Do $$$AssertEquals(##class(Contrast.Stage.Data).BomInstruction(), "set CONTRAST_LOAD_DATA=bom in .env, and the next start loads it", "Docker: what loads the BOM")
		Set image = "run docker compose up -d --wait --force-recreate, which puts back the image's copy"
		Set line = "contrast stage data failed 99s data/dataset/SHA256SUMS does not match salesOrders.csv, so nothing was loaded: "_##class(Contrast.Setup).Refetch("salesOrders.csv")
		Do $$$AssertTrue($Length(line) <= 200, "Docker: a changed data file's line keeps within 200 characters, so it is not cut ("_$Length(line)_")")
		Do $$$AssertEquals(##class(Contrast.Setup).Refetch("salesOrders.csv"), image, "Docker: a data file changed, the image's checked copy put back by a new container")
		Do $$$AssertEquals(##class(Contrast.Setup).PutBack("data/dataset/BOM.csv"), image, "Docker: a data file is never put back from the repository, which does not hold it")
		Do $$$AssertEquals(##class(Contrast.Setup).PutBack("data/dataset"), image, "Docker: nor the folder of data files")
		Do $$$AssertEquals(##class(Contrast.Setup).PutBack("data/dataset/SHA256SUMS", 1), "put it back as the repository has it, then run docker compose build", "Docker: SHA256SUMS is in the repository and is put back from it")

		Set ^Contrast.Config("route") = "ipm", ^Contrast.Import("loadMode") = "1"
		Set brief = ##class(Contrast.Setup).Brief("data", report.%ToJSON())
		Do $$$AssertEquals(brief, "the bill of materials lacks rows for open orders, so 1 of 4 checks fails (IC-26): load it with zpm ""load /home/irisowner/contrast/ -Dload=bom""", "IPM, nothing loaded, IC-26 alone: the BOM's load ("_brief_")")
		Do $$$AssertTrue($Length("contrast stage data skipped 999s "_brief) <= 200, "within the line")
		Set brief = ##class(Contrast.Setup).Brief("data", two.%ToJSON())
		// The count stays whole on stage data's own line, and the place is named without its menu path to make room.
		Do $$$AssertEquals(brief, "the product's tables fail 2 of 5 checks (IC-26, IC-05): put those records right; each check's finding is in "_$Piece(##class(Contrast.Log).WhereToLook(), " ("), "IPM, nothing loaded, another check failing too: the records put right ("_brief_")")
		Do $$$AssertTrue($Length("contrast stage data skipped 999s "_brief) <= 200, "within the line")
		Set brief = ##class(Contrast.Setup).Brief("data", other.%ToJSON()), want = "the product's tables fail 1 of 5 checks (IC-05): put those records right; each check's finding is in "_$Piece(##class(Contrast.Log).WhereToLook(), " (")
		Do $$$AssertEquals($Extract(brief, 1, $Length(want)), want, "IPM, nothing loaded, another check failing alone: the records put right ("_brief_")")
		Do $$$AssertTrue($Length("contrast stage data skipped 999s "_brief) <= 200, "within the line")
		Set report.mode = "loaded"
		Set folder = ##class(Contrast.Stage.Data).Folder()
		Set brief = ##class(Contrast.Setup).Brief("data", report.%ToJSON())
		Do $$$AssertEquals(brief, "data/dataset fails 1 of 4 checks (IC-26): delete the .csv files in "_folder_", then install on a fresh instance with -Dload=1", "IPM, loaded: the files deleted, which the load downloads again, and a fresh instance ("_brief_")")
		Do $$$AssertTrue($Length("contrast stage data skipped 999s "_brief) <= 200, "within the line")
		Do $$$AssertEquals(##class(Contrast.Stage.Code).AttributesSentence("contrastHumidityAlert on Location exists with dataType String, not Boolean; an attribute cannot be changed or removed, so start from a fresh instance", 1), "contrastHumidityAlert on Location exists with dataType String, not Boolean, and the product cannot change or remove an attribute: "_fresh, "IPM: an attribute of another type, a fresh instance")
		Do $$$AssertEquals(##class(Contrast.Stage.Data).EmptySentence(), "this install loaded no data and the product's tables are empty, so the board will be too: "_fresh_" with zpm ""load /home/irisowner/contrast/ -Dload=1""", "IPM: the empty product, a fresh instance with -Dload=1")
		Do $$$AssertEquals(##class(Contrast.Stage.Data).BomInstruction(), "load it with zpm ""load /home/irisowner/contrast/ -Dload=bom""", "IPM: what loads the BOM")
		Set folder = ##class(Contrast.Stage.Data).Folder()
		Do $$$AssertEquals(##class(Contrast.Setup).Refetch("salesOrders.csv"), "delete "_folder_"salesOrders.csv, then install on a fresh instance with -Dload=1", "IPM: one data file changed, deleted so the load downloads it again")
		Do $$$AssertEquals(##class(Contrast.Setup).Refetch("salesOrders.csv,BOM.csv"), "delete salesOrders.csv, BOM.csv from "_folder_", then install on a fresh instance with -Dload=1", "IPM: two data files changed")
		Do $$$AssertEquals(##class(Contrast.Setup).PutBack("data/dataset/BOM.csv"), "delete "_folder_"BOM.csv, then install on a fresh instance with -Dload=1", "IPM: a data file is never put back from the release, which does not hold it")
		Do $$$AssertEquals(##class(Contrast.Setup).PutBack("data/dataset/SHA256SUMS", 1), "put it back as the release has it", "IPM: SHA256SUMS is in the release and is put back from it")
	} Catch ex {
		Do $$$AssertStatusOK(ex.AsStatus(), "the remedies were read without an error")
	}
	Set ^Contrast.Config("route") = route, ^Contrast.Import("loadMode") = mode
	Kill:route="" ^Contrast.Config("route")
	Kill:mode="" ^Contrast.Import("loadMode")
	If root = "" { Kill ^||Contrast.Install("root") } Else { Set ^||Contrast.Install("root") = root }
}

/// The id of the event log's last line, so a test reads only the lines written after it.
ClassMethod LastLog() As %Integer [ Private ]
{
	Set rs = ##class(%SQL.Statement).%ExecDirect(, "SELECT MAX(ID) AS n FROM Ens_Util.Log")
	Quit $Select(rs.%Next(): +rs.%Get("n"), 1: 0)
}

/// How many error lines of our log after line <var>last</var>, of <var>event</var>, have <var>detail</var> as their
/// whole detail; -1 when the event log cannot be read.
ClassMethod ErrorLines(last As %Integer, event As %String, detail As %String) As %Integer [ Private ]
{
	Set n = 0
	Set rs = ##class(%SQL.Statement).%ExecDirect(, "SELECT Text FROM Ens_Util.Log WHERE ID > ? AND SourceMethod = ? ORDER BY ID", last, event)
	Quit:rs.%SQLCODE<0 -1
	While rs.%Next() {
		Try {
			Set line = {}.%FromJSON(rs.%Get("Text"))
			If (line.level = "error") && (line.event = event) && (line.detail = detail) Set n = n + 1
		} Catch {
		}
	}
	Quit n
}

/// Check production fails while the product's production is stopped, with the sentence that names it; the production
/// is started again after.
Method TestProductLoopStopped()
{
	Quit:'..Built("Ready")
	Do $$$AssertStatusOK(##class(Ens.Director).StopProduction(60), "the production stops")
	Set passed = ##class(Contrast.Stage.ProductLoop).Ready(.detail)
	Do $$$AssertStatusOK(##class(Ens.Director).StartProduction($Parameter("Contrast.Stage.ProductLoop", "PRODUCTION")), "the production starts again")
	Do $$$AssertNotTrue(passed, "check production fails while the production is stopped (it read: " _ $Get(detail) _ ")")
	Set start = $Select($Get(^Contrast.Config("route")) = "docker": "start Contrast again, and the instance starts it", 1: "start it in the Management Portal (Interoperability > Configure > Production, namespace SC)")
	Do $$$AssertEquals($Get(detail), "Supply Chain Orchestrator's production " _ $Parameter("Contrast.Stage.ProductLoop", "PRODUCTION") _ " is not running: " _ start _ ".", "check production names the stopped production and what starts it (it read: " _ $Get(detail) _ ")")
}

/// The stage's last step fails while the product's production is stopped, with check production's sentence, so the
/// stage is not recorded done over a production that does not run; with the production running it passes. A step
/// before it that failed while the production is stopped is reported with the same sentence instead of its own, and
/// keeps its own once the production runs. The production is started again after.
Method TestProductLoopEndsStopped()
{
	Quit:'..Built("StepRunning")
	Quit:'..Built("StepFailed")
	Set symptom = "the dashboard is not ready (cube ContrastExposure is not built): start Contrast again, and the stage builds it"
	Do $$$AssertStatusOK(##class(Ens.Director).StopProduction(60), "the production stops")
	Set sc = ##class(Contrast.Stage.ProductLoop).StepRunning(.detail)
	Set stepDetail = symptom, stepSc = ##class(Contrast.Stage.ProductLoop).StepFailed($$$ERROR($$$GeneralError, symptom), .stepDetail)
	Do $$$AssertStatusOK(##class(Ens.Director).StartProduction($Parameter("Contrast.Stage.ProductLoop", "PRODUCTION")), "the production starts again")
	Do $$$AssertTrue($$$ISERR(sc), "the stage's last step fails while the production is stopped")
	Set start = $Select($Get(^Contrast.Config("route")) = "docker": "start Contrast again, and the instance starts it", 1: "start it in the Management Portal (Interoperability > Configure > Production, namespace SC)")
	Set want = "Supply Chain Orchestrator's production " _ $Parameter("Contrast.Stage.ProductLoop", "PRODUCTION") _ " is not running: " _ start
	Do $$$AssertEquals($Get(detail), want, "the step names the stopped production and what starts it (it read: " _ $Get(detail) _ ")")
	Do $$$AssertTrue($$$ISERR(stepSc), "an earlier step's failure still fails the stage while the production is stopped")
	Do $$$AssertEquals(stepDetail, want, "and names the stopped production, not the step's symptom (it read: " _ stepDetail _ ")")
	Do $$$AssertEquals($System.Status.GetErrorText(stepSc), "ERROR #5001: " _ want, "the status carries the same sentence")
	Set stepDetail = symptom, stepSc = ##class(Contrast.Stage.ProductLoop).StepFailed($$$ERROR($$$GeneralError, symptom), .stepDetail)
	Do $$$AssertEquals(stepDetail, symptom, "with the production running, a step's failure keeps its own sentence")
	Do $$$AssertEquals($System.Status.GetErrorText(stepSc), "ERROR #5001: " _ symptom, "and its own status")
	Set sc = ##class(Contrast.Stage.ProductLoop).StepRunning(.detail)
	Do $$$AssertStatusOK(sc, "the step passes once the production runs")
	Do $$$AssertEquals($Get(detail), "Contrast's items running in Supply Chain Orchestrator's production", "the step's done detail is the stage's done line")
}

/// Our item for a production name that is not ours: the step that registers the items refuses it, names it and
/// changes nothing, not even an earlier item that differs from the stage's table. Both items are put back.
Method TestProductLoopNotOurs()
{
	Quit:'..Built("StepItems")
	Do ##class(Contrast.Stage.ProductLoop).ItemTable(.items)
	Set first = $ListGet($Get(items(1))), name = $ListGet($Get(items(+$Get(items)))), item = ..LoopItem(name)
	If '$$$AssertTrue($IsObject(item) && $IsObject(..LoopItem(first)), "production items " _ first _ " and " _ name _ " are registered") {
		Quit
	}
	// The first item is made to differ from the table before the last one loses its marker: a step that corrected the
	// items one by one, and saved them, before it read the last marker would leave this item corrected.
	Set before = item.Comment, pool = $List(items(1), 3), handPool = pool + 2
	Do $$$AssertStatusOK(..SetItemProperty(first, "PoolSize", handPool), "production item " _ first _ "'s pool is set to " _ handPool _ " by hand")
	Do $$$AssertStatusOK(..SetItemProperty(name, "Comment", "An item of someone else's"), "production item " _ name _ " loses the marker")
	Set fingerprint = ..LoopFingerprint()
	Set detail = "", sc = ##class(Contrast.Stage.ProductLoop).StepItems(.detail)
	Set after = ..LoopFingerprint(), firstItem = ..LoopItem(first), afterPool = $Select($IsObject(firstItem): firstItem.PoolSize, 1: "no item")
	Do $$$AssertStatusOK(..SetItemProperty(name, "Comment", before), "production item " _ name _ "'s line is put back")
	Do $$$AssertStatusOK(..SetItemProperty(first, "PoolSize", pool), "production item " _ first _ "'s pool is put back to " _ pool)
	Do $$$AssertStatusNotOK(sc, "the step that registers the items refuses " _ name _ " without the marker")
	Do $$$AssertEquals(detail, "the production item " _ name _ " exists and is not Contrast's: rename or remove it in the Management Portal (Interoperability > Configure > Production)", "the refusal names the item (it read: " _ detail _ ")")
	Do $$$AssertEquals(afterPool, handPool, "the refusal left production item " _ first _ "'s pool as set by hand, " _ handPool _ " (it reads " _ ..Shown(afterPool) _ ")")
	Do $$$AssertEquals(after, fingerprint, "the refusal changed nothing (" _ ..Difference(fingerprint, after) _ ")")
}

/// The last step sends the queued hand-offs through the worker's one pass method: the stage's code calls that method,
/// and the step fails with its own line where the pass refuses to run, inside a transaction. With nothing queued it
/// runs.
Method TestProductLoopHandoffs()
{
	Quit:'..Built("StepHandoffs")
	// The call may sit in a method the step calls, so the whole class's code is read.
	Set definition = ##class(%Dictionary.ClassDefinition).%OpenId("Contrast.Stage.ProductLoop"), code = ""
	For i = 1:1:$Select($IsObject(definition): definition.Methods.Count(), 1: 0) {
		Set code = code _ definition.Methods.GetAt(i).Implementation.Read(32000)
	}
	Do $$$AssertTrue(code [ "##class(Contrast.BS.HandoffWorker).Pass(", "stage product_loop calls the worker's pass method")
	Do $$$AssertTrue(##class(%Dictionary.CompiledMethod).%ExistsId("Contrast.BS.HandoffWorker||Pass"), "the worker's pass method is compiled")
	Set detail = "", sc = ##class(Contrast.Stage.ProductLoop).StepHandoffs(.detail)
	Do $$$AssertStatusOK(sc, "the step runs with nothing queued (it read: " _ detail _ ")")
	TSTART
	Set detail = "", sc = ##class(Contrast.Stage.ProductLoop).StepHandoffs(.detail)
	TROLLBACK
	Do $$$AssertStatusNotOK(sc, "the step fails inside a transaction, where the pass refuses to run")
	Do $$$AssertEquals(detail, "the hand-offs the earlier stages queued could not be sent: read why in " _ ##class(Contrast.Log).WhereToLook(), "the step's line says the hand-offs were not sent and where to read why (it read: " _ detail _ ")")
}

/// The packing sender, a service with no adapter: it is registered enabled with pool 0, no job of it runs, and it
/// still counts as running, so check production passes with it; an instance of it is made in this process and is
/// refused while the item is disabled, when it reads <code>disabled</code> and check production names it.
Method TestPackingSender()
{
	Quit:'..Built("ItemState")
	Set name = "Contrast.BS.PackingSender", item = ..LoopItem(name)
	If '$$$AssertTrue($IsObject(item), "production item " _ name _ " is registered") Quit
	Do $$$AssertEquals(item.Enabled, 1, "production item " _ name _ " is enabled")
	Do $$$AssertEquals(item.PoolSize, 0, "production item " _ name _ " has pool 0 (it has " _ ..Shown(item.PoolSize) _ ")")
	Do $$$AssertEquals($Parameter(name, "ADAPTER"), "", name _ " has no adapter")
	Set key = "", alive = 0
	For {
		Set key = $Order(^IRIS.Temp.EnsHostMonitor($Namespace, name, "%Job", key))
		Quit:key=""
		Set job = $Piece(key, ":", 2)
		If (job '= "") && ($Data(^$JOB(job)) # 2) Set alive = 1
	}
	Do $$$AssertNotTrue(alive, "no job of " _ name _ " runs")
	Set state = ##class(Contrast.Stage.ProductLoop).ItemState(name)
	Do $$$AssertEquals(state, "running", "production item " _ name _ " counts as running (it reads " _ ..Shown(state) _ ")")
	Do $$$AssertTrue(##class(Contrast.Stage.ProductLoop).Ready(.detail), "check production passes with it (it read: " _ $Get(detail) _ ")")
	Set sc = ##class(Ens.Director).CreateBusinessService(name, .service)
	Do $$$AssertStatusOK(sc, "an instance of " _ name _ " is made in this process")
	Kill service
	Do $$$AssertStatusOK(##class(Ens.Director).EnableConfigItem(name, 0, 1), "production item " _ name _ " is disabled by hand")
	Set state = ##class(Contrast.Stage.ProductLoop).ItemState(name)
	Set passed = ##class(Contrast.Stage.ProductLoop).Ready(.detail)
	Set sc = ##class(Ens.Director).CreateBusinessService(name, .service)
	Kill service
	Do $$$AssertStatusOK(##class(Ens.Director).EnableConfigItem(name, 1, 1), "production item " _ name _ " is enabled again")
	Do $$$AssertEquals(state, "disabled", "the disabled item reads disabled (it reads " _ ..Shown(state) _ ")")
	Do $$$AssertNotTrue(passed, "check production fails while it is disabled")
	Do $$$AssertEquals($Get(detail), "the production item " _ name _ " is disabled: " _ ..EnablesAgain() _ ".", "check production names it (it read: " _ $Get(detail) _ ")")
	Do $$$AssertStatusNotOK(sc, "no instance of the disabled item is made")
	Set state = ##class(Contrast.Stage.ProductLoop).ItemState(name)
	Do $$$AssertEquals(state, "running", "enabled again, it counts as running (it reads " _ ..Shown(state) _ ")")
}

/// The weather service and the humidity process: both are compiled and run in the production; one pass of the weather
/// service, made by a call, answers OK, and one request to the humidity process with no analysis record, which it
/// ends at once, then changes no row of ours and no global of ours. The hand-off worker's item is held meanwhile, since
/// the pass may queue the humidity hand-offs, which the worker would run. It is held before the weather service is made in this process: while that
/// service lives here, a change to the production made from this process fails.
/// <p>The product's own analysis queue is held with it, since an issue of the product's KPI for a short part, analysed
/// by our shortage process, writes rows and globals of ours whenever the queue starts it, as it may in the window
/// between the two reads. Once both are held the test waits until two reads of our globals three seconds apart agree
/// (a minute at most), so an analysis the queue started before the hold has ended before the first read. Every global
/// of ours is still judged. Whatever is thrown while they are held, both are released.</p>
Method TestIdleItems()
{
	Set service = "Contrast.BS.WeatherService", process = "Contrast.BP.HumidityAnalysis"
	For class = service, process {
		Do $$$AssertTrue(##class(%Dictionary.CompiledClass).%ExistsId(class), class _ " is compiled")
	}
	Quit:'..Built("ItemState")
	For class = service, process {
		Set state = ##class(Contrast.Stage.ProductLoop).ItemState(class)
		Do $$$AssertEquals(state, "running", "production item " _ class _ " runs (it reads " _ ..Shown(state) _ ")")
	}
	Set held = 0, queue = $Parameter("Contrast.Stage.ProductLoop", "QUEUEITEM"), queueHeld = 0, thrown = 0
	// From the first hold on, everything is in one protected block: whatever is thrown there is a
	// failure with its text, and after it the service made here is let go and both holds are released in every path.
	Try {
		Set held = ##class(Contrast.Test.Worker).HoldWorker()
		Set rs = ##class(%SQL.Statement).%ExecDirect(, "SELECT Enabled FROM Ens_Config.Item WHERE Name = ? AND Production = ?", queue, $Parameter("Contrast.Stage.ProductLoop", "PRODUCTION"))
		If rs.%Next(), rs.Enabled Set queueHeld = $$$ISOK(##class(Ens.Director).EnableConfigItem(queue, 0, 1))
		Do ..OurGlobals(.settled)
		For tries = 1:1:20 {
			Hang 3
			Do ..OurGlobals(.now)
			Set same = 1, name = ""
			For {
				Set name = $Order(settled(name))
				Quit:name=""
				If $Get(now(name)) '= settled(name) Set same = 0 Quit
			}
			Set name = ""
			For {
				Set name = $Order(now(name))
				Quit:(name="")||'same
				If '$Data(settled(name)) Set same = 0
			}
			Quit:same
			Kill settled Merge settled = now Kill now
		}
		Set sc = ##class(Ens.Director).CreateBusinessService(service, .instance)
		If $$$AssertStatusOK(sc, "the weather service can be called in this process") {
			// The weather service now makes a pass, which Contrast.Test.Weather tests; here only its answer is checked,
			// and the humidity process must still change nothing.
			Do $$$AssertStatusOK(instance.ProcessInput(##class(Ens.StringContainer).%New(), .output), "one pass of the weather service returns OK")
			Do ..OurGlobals(.before)
			Set request = ##class(SC.Core.BP.Message.IssueAnalysisRequest).%New()
			Do $$$AssertStatusOK(instance.SendRequestSync(process, request, .response, 30), "the humidity process answers one request")
			Kill instance
		}
		Do ..OurGlobals(.after)
	} Catch ex {
		Set thrown = 1
		Do $$$AssertFailure("TestIdleItems raised "_ex.DisplayString())
	}
	// The service must be gone from this process before the production is changed from it again.
	Kill instance
	If queueHeld Do $$$AssertStatusOK(##class(Ens.Director).EnableConfigItem(queue, 1, 1), "the product's analysis queue is enabled again")
	Do ##class(Contrast.Test.Worker).ReleaseWorker(held)
	Quit:thrown
	Set name = ""
	For {
		Set name = $Order(before(name))
		Quit:name=""
		Do $$$AssertEquals($Get(after(name)), before(name), name _ " is unchanged (its digest was " _ before(name) _ " and reads " _ ..Shown($Get(after(name))) _ ")")
	}
	Set name = ""
	For {
		Set name = $Order(after(name))
		Quit:name=""
		Do:'$Data(before(name)) $$$AssertTrue(0, name _ " did not exist before and was written")
	}
}

/// Fails, naming it, when stage product_loop's method <var>method</var> is not compiled, so a test of a stage not
/// built yet ends at once with one failure.
Method Built(method As %String) As %Boolean [ Private ]
{
	Quit $$$AssertTrue(##class(%Dictionary.CompiledMethod).%ExistsId("Contrast.Stage.ProductLoop||" _ method), "Contrast.Stage.ProductLoop." _ method _ " is built")
}

/// Our production item <var>name</var>, or "" when the production has no such item.
ClassMethod LoopItem(name As %String) As Ens.Config.Item [ Private ]
{
	Set production = ##class(Ens.Config.Production).%OpenId($Parameter("Contrast.Stage.ProductLoop", "PRODUCTION"))
	Quit:'$IsObject(production) ""
	For i = 1:1:production.Items.Count() {
		Set item = production.Items.GetAt(i)
		Quit:item.Name=name
		Set item = ""
	}
	Quit $Get(item)
}

/// The value item <var>name</var> holds for <var>setting</var> of <var>target</var> (Host or Adapter), "" when none.
ClassMethod ItemSetting(name As %String, target As %String, setting As %String) As %String [ Private ]
{
	Set item = ..LoopItem(name), value = ""
	Quit:'$IsObject(item) ""
	For i = 1:1:item.Settings.Count() {
		Set one = item.Settings.GetAt(i)
		Set:(one.Name=setting)&&(one.Target=target) value = one.Value
	}
	Quit value
}

/// Sets item <var>name</var>'s <var>setting</var> of <var>target</var> and updates the running production, as a
/// change made by hand would.
ClassMethod SetItemSetting(name As %String, target As %String, setting As %String, value As %String) As %Status [ Private ]
{
	Set production = ##class(Ens.Config.Production).%OpenId($Parameter("Contrast.Stage.ProductLoop", "PRODUCTION")), found = 0
	Quit:'$IsObject(production) $$$ERROR($$$GeneralError, "the production does not open")
	For i = 1:1:production.Items.Count() {
		Set item = production.Items.GetAt(i)
		Continue:item.Name'=name
		For j = 1:1:item.Settings.Count() {
			Set one = item.Settings.GetAt(j)
			If (one.Name = setting) && (one.Target = target) {
				Set one.Value = value, found = 1
			}
		}
		If 'found {
			Set one = ##class(Ens.Config.Setting).%New(), one.Name = setting, one.Target = target, one.Value = value, found = 1
			Do item.Settings.Insert(one)
		}
	}
	Quit:'found $$$ERROR($$$GeneralError, "no item " _ name)
	Quit ..SaveProduction(production)
}

/// Sets property <var>property</var> of item <var>name</var> (its own line, Comment, or its PoolSize) and updates the
/// running production, as a change made by hand would.
ClassMethod SetItemProperty(name As %String, property As %String, value As %String) As %Status [ Private ]
{
	Set production = ##class(Ens.Config.Production).%OpenId($Parameter("Contrast.Stage.ProductLoop", "PRODUCTION")), found = 0
	Quit:'$IsObject(production) $$$ERROR($$$GeneralError, "the production does not open")
	For i = 1:1:production.Items.Count() {
		Set item = production.Items.GetAt(i)
		If item.Name = name {
			Set $Property(item, property) = value, found = 1
		}
	}
	Quit:'found $$$ERROR($$$GeneralError, "no item " _ name)
	Quit ..SaveProduction(production)
}

ClassMethod SaveProduction(production As Ens.Config.Production) As %Status [ Private ]
{
	Set sc = production.%Save()
	Set:$$$ISOK(sc) sc = production.SaveToClass()
	Set:$$$ISOK(sc) sc = ##class(Ens.Director).UpdateProduction()
	Quit sc
}

/// A digest of what stage product_loop sets: each of our items and the analysis queue as configured, the kept
/// interval and the triggers.
ClassMethod LoopFingerprint() As %String [ Private ]
{
	Do ##class(Contrast.Stage.ProductLoop).ItemTable(.items)
	Set queue = $Parameter("Contrast.Stage.ProductLoop", "QUEUEITEM"), names = $ListBuild(queue), out = ""
	For n = 1:1:$Get(items) {
		Set names = names _ $ListBuild($List(items(n), 1))
	}
	For n = 1:1:$ListLength(names) {
		Set item = ..LoopItem($List(names, n))
		Set out = out _ "|" _ $List(names, n)
		Continue:'$IsObject(item)
		Set out = out _ "=" _ item.ClassName _ "," _ item.PoolSize _ "," _ item.Enabled _ "," _ item.Comment
		For i = 1:1:item.Settings.Count() {
			Set one = item.Settings.GetAt(i), out = out _ "," _ one.Target _ ":" _ one.Name _ "=" _ one.Value
		}
	}
	Set out = out _ "|changes=" _ $Get(^Contrast.Install("changes", queue, "CallInterval")) _ "|triggers=" _ $Get(^Contrast.Config("triggers"))
	Quit out
}

/// The first part where two digests of <method>LoopFingerprint</method> differ, as what it was and what it became, or
/// "no difference".
ClassMethod Difference(before As %String, after As %String) As %String [ Private ]
{
	Set parts = $Length(before, "|"), out = "no difference"
	If $Length(after, "|") > parts Set parts = $Length(after, "|")
	For i = 1:1:parts {
		Set was = $Piece(before, "|", i), now = $Piece(after, "|", i)
		If was '= now {
			Set out = "first difference: " _ ..Shown($Extract(was, 1, 200)) _ " became " _ ..Shown($Extract(now, 1, 200))
			Quit
		}
	}
	Quit out
}

/// <var>value</var> as a failure message shows it: "nothing" when it is empty.
ClassMethod Shown(value As %String) As %String [ Private ]
{
	Quit $Select(value = "": "nothing", 1: value)
}

/// A digest of each of our globals in <var>digest(name)</var>, but the stored readiness answer, which the container's
/// health check renews, and the tests' own notes.
ClassMethod OurGlobals(Output digest) [ Private ]
{
	Kill digest
	Set name = "^Contrast"
	For {
		Set name = $Order(^$GLOBAL(name))
		Quit:$Extract(name, 1, 10)'="^Contrast."
		Continue:(name="^Contrast.Health")||(name="^Contrast.Test")
		Set node = name, out = $Get(@name)
		For {
			Set node = $Query(@node, 1, value)
			Quit:node=""
			Set out = $ZCRC(out _ node _ "=" _ value, 7)
		}
		Set digest(name) = out
	}
}

/// The checks before install pass on the installed instance.
Method TestPreflightPasses()
{
	Do $$$AssertStatusOK(##class(Contrast.Preflight).Check(), "Contrast.Preflight.Check passes where Contrast is installed")
}

/// The checks before install refuse another namespace: the class is loaded into USER, called there, and deleted.
Method TestPreflightNamespace()
{
	Set file = ##class(%File).TempFilename("xml")
	Do $$$AssertStatusOK($SYSTEM.OBJ.Export("Contrast.Preflight.CLS", file, "-d"), "Contrast.Preflight exported")
	Do ..CheckInUser(file, .loaded, .sc, .deleted)
	Do ##class(%File).Delete(file)
	Do $$$AssertStatusOK(loaded, "Contrast.Preflight loaded into USER")
	Do $$$AssertStatusNotOK(sc, "Contrast.Preflight.Check refuses namespace USER")
	Do $$$AssertTrue($SYSTEM.Status.GetErrorText(sc) [ "runs in namespace USER, not SC: run zn ""SC"", then the install again", "the refusal names both namespaces and what to run: " _ $SYSTEM.Status.GetErrorText(sc))
	Do $$$AssertStatusOK(deleted, "Contrast.Preflight deleted from USER")
	Do $$$AssertTrue(##class(%Dictionary.CompiledClass).%ExistsId("Contrast.Preflight"), "Contrast.Preflight is still in SC")
}

/// Loads the exported class into USER, runs its check there and deletes it again.
ClassMethod CheckInUser(file As %String, Output loaded As %Status, Output sc As %Status, Output deleted As %Status) [ Private ]
{
	New $Namespace
	Set $Namespace = "USER"
	Set loaded = $SYSTEM.OBJ.Load(file, "ck-d"), sc = $$$OK, deleted = $$$OK
	Quit:$$$ISERR(loaded)
	Set sc = ##class(Contrast.Preflight).Check()
	Set deleted = $SYSTEM.OBJ.Delete("Contrast.Preflight", "-d")
}

/// The checks before install refuse a web application of ours without the marker, naming it; the marker is put back.
Method TestPreflightMarker()
{
	Set app = ##class(Contrast.Stage.Code).#WEBAPP
	Set before = ..AppDescription(app)
	Do $$$AssertTrue(##class(Contrast.Stage.Code).Marked(before), app _ " carries the marker")
	Do ..SetAppDescription(app, "A web application of someone else's")
	Set sc = ##class(Contrast.Preflight).Check()
	Do ..SetAppDescription(app, before)
	Do $$$AssertStatusNotOK(sc, "Contrast.Preflight.Check refuses " _ app _ " without the marker")
	Do $$$AssertTrue($SYSTEM.Status.GetErrorText(sc) [ ("the web application " _ app _ " exists and is not Contrast's"), "the refusal names " _ app)
	Do $$$AssertEquals(..AppDescription(app), before, "the marker is back")
	Do $$$AssertStatusOK(##class(Contrast.Preflight).Check(), "Contrast.Preflight.Check passes again")
}

/// The checks before install know each of the fourteen items the stage registers: each in turn loses its marker, the check
/// refuses it by name, and its line is put back.
Method TestPreflightItems()
{
	Do ##class(Contrast.Stage.ProductLoop).ItemTable(.items)
	Do $$$AssertEquals($Get(items), 14, "the stage's table names fourteen items (it names " _ ..Shown($Get(items)) _ ")")
	For n = 1:1:$Get(items) {
		Set name = $List(items(n), 1), item = ..LoopItem(name)
		If '$$$AssertTrue($IsObject(item), "production item " _ name _ " is registered") {
			Continue
		}
		Set before = item.Comment
		Do $$$AssertStatusOK(..SetItemProperty(name, "Comment", "An item of someone else's"), "production item " _ name _ " loses the marker")
		Set sc = ##class(Contrast.Preflight).Check()
		Do $$$AssertStatusOK(..SetItemProperty(name, "Comment", before), "production item " _ name _ "'s line is put back")
		Do $$$AssertStatusNotOK(sc, "Contrast.Preflight.Check refuses production item " _ name _ " without the marker")
		Do $$$AssertTrue($SYSTEM.Status.GetErrorText(sc) [ ("the production item " _ name _ " exists and is not Contrast's"), "the refusal names " _ name _ " (it read: " _ $SYSTEM.Status.GetErrorText(sc) _ ")")
	}
	Do $$$AssertStatusOK(##class(Contrast.Preflight).Check(), "Contrast.Preflight.Check passes again")
}

/// Stage code's checks pass, and running the seven steps again changes nothing: the install values, the passwords'
/// file and the credential stay as they were.
Method TestStepsRepeat()
{
	Do $$$AssertStatusOK(##class(Contrast.Stage.Code).Verify(.detail), "stage code's checks pass: " _ detail)
	Set before = ..Fingerprint()
	Do $$$AssertStatusOK(##class(Contrast.Stage.Code).Run("", .detail), "the seven steps run again: " _ detail)
	Do $$$AssertEquals(..Fingerprint(), before, "the install values, the passwords' file and the credential are unchanged")
	Do $$$AssertStatusOK(##class(Contrast.Stage.Code).Verify(.detail), "stage code's checks pass again: " _ detail)
}

/// Step 1 refuses a role with one of our names and no marker before it creates or changes anything; the marker is put
/// back.
Method TestRoleNotOurs()
{
	Set role = ##class(Contrast.Stage.Code).#VIEWERROLE
	Set before = ..RoleDescription(role), users = ..Fingerprint()
	Do ..SetRoleDescription(role, "A role of someone else's")
	Set sc = ##class(Contrast.Stage.Code).Step1Roles(##class(Contrast.Stage.Code).#ROOT)
	Set after = ..RoleDescription(role)
	Do ..SetRoleDescription(role, before)
	Do $$$AssertStatusNotOK(sc, "Step1Roles refuses " _ role _ " without the marker")
	Do $$$AssertEquals($SYSTEM.Status.GetErrorText(sc), "ERROR #5001: the role " _ role _ " exists and is not Contrast's: rename or delete it in the Management Portal (System Administration > Security > Roles)", "the detail names the role")
	Do $$$AssertEquals(after, "A role of someone else's", "the role was not changed")
	Do $$$AssertEquals(..Fingerprint(), users, "nothing else changed")
}

/// The passwords' file holds one line per user, readable by the instance's owner alone.
Method TestPasswordsFile()
{
	Set file = ##class(Contrast.Stage.Code).UsersFile()
	Do $$$AssertTrue(##class(%File).Exists(file), file _ " exists")
	Set stream = ##class(%Stream.FileCharacter).%New()
	Do stream.LinkToFile(file)
	While 'stream.AtEnd {
		Set line = stream.ReadLine()
		Continue:line=""
		Set names($Piece(line, " ")) = ($Piece(line, " ", 2) ? 24AN)
	}
	For user = "contrast_service", "contrast_sam", "contrast_packer", "contrast_viewer" {
		Do $$$AssertTrue($Get(names(user)), user _ " has a password of 24 letters and digits")
	}
	Do $$$AssertEquals(..Mode(file), "600", file _ " is readable by its owner alone")
}

/// A line for the reader keeps within 200 characters with its prefix and ends with what to do: a short one is left as
/// it is; a long one has what is wrong cut, marked with "...", and its remedy whole; a remedy of two sentences that
/// leaves no room keeps its first; one whose remedy leaves no room is cut at 200. A long setting value is shown by its
/// start.
Method TestFailingLines()
{
	Set short = ##class(Contrast.Setup).Fit("contrast stage data failed 3s ", "something is wrong: do this")
	Do $$$AssertEquals(short, "contrast stage data failed 3s something is wrong: do this", "a short line is left as it is")
	Set fix = "remove that line from .env, or set it to 1, 0 or bom"
	Set long = ##class(Contrast.Setup).Fit("contrast stage data failed 3s ", "the stage found "_$Translate($Justify("", 250), " ", "x")_": "_fix)
	Do $$$AssertEquals($Length(long), 200, "a long line is cut to 200 characters ("_$Length(long)_")")
	Do $$$AssertEquals($Extract(long, * - $Length(fix) - 4, *), "...: "_fix, "what is wrong is cut, and the line ends with what to do")
	Set fix = "run docker compose down -v, which removes the data"
	Set inner = ##class(Contrast.Setup).Fit("contrast stage instance failed 12s ", "the client configuration could not be made (Certificate file /etc/ssl/certs/ca.crt: file not found; the system said: "_$Translate($Justify("", 60), " ", "x")_"): "_fix)
	Do $$$AssertEquals($Length(inner), 200, "a long line whose wrong part quotes an error with its own "": "" is cut to 200 characters ("_$Length(inner)_")")
	Do $$$AssertEquals($Extract(inner, * - $Length(fix) - 4, *), "...: "_fix, "and still ends with what to do ("_inner_")")
	Set fix = "check this machine's internet connection or proxy, then install again with -Dload=1."
	Set fetched = ##class(Contrast.Setup).Fit("contrast stage data failed 2s ", "raw.githubusercontent.com could not be reached (the name did not resolve), so the contest's data files were not downloaded: "_fix_" Or download the 17 files yourself from https://github.com/isc-chlangle/sc-developer-contest-setup/tree/90f15b90705043aab2cd79092db925acc3604a62/dataset into /home/irisowner/contrast/data/dataset/, then install again with -Dload=1.")
	Do $$$AssertTrue($Length(fetched) '> 200, "a remedy of two sentences too long for the line keeps within 200 characters ("_$Length(fetched)_")")
	Do $$$AssertEquals($Extract(fetched, * - $Length(fix) - 4, *), "...: "_fix, "and ends with its first sentence whole ("_fetched_")")
	Set none = ##class(Contrast.Setup).Fit("p ", $Translate($Justify("", 300), " ", "y"))
	Do $$$AssertEquals($Length(none)_" "_$Extract(none, *-2, *), "200 ...", "a line with no room for its remedy is cut at 200")
	Set bad = ##class(Contrast.Setup).BadSetting("CONTRAST_LOAD_DATA", $Translate($Justify("", 80), " ", "z"), "is not a load mode", "1, 0 or bom")
	Do $$$AssertTrue(bad ? 1"CONTRAST_LOAD_DATA="21"z"1"... is not a load mode: ".E, "a long value is shown by its first 21 characters ("_bad_")")
}

/// Check bi's own sentences become not-ready lines with the check's plain name and one remedy, each within 200
/// characters, and the closing line follows them.
Method TestNotReadyLines()
{
	Set route = $Get(^Contrast.Config("route")), ^Contrast.Config("route") = "docker"
	Try {
		Set cases = $ListBuild(
			$ListBuild("Cube ContrastHumidityLocation is not built.", "the analytics dashboards: cube ContrastHumidityLocation is not built: start Contrast again, and its last stage builds it"),
			$ListBuild("Cube SupplyShipmentCube is not built.", "the analytics dashboards: cube SupplyShipmentCube is not built: start Contrast again, and its last stage builds it"),
			$ListBuild("KPI ContrastDampSpell is not posted.", "the analytics dashboards: KPI ContrastDampSpell is not posted: start Contrast again, and its last stage posts it"),
			$ListBuild("The KPI definitions could not be read from Supply Chain Orchestrator.", "the analytics dashboards: the KPI definitions could not be read from Supply Chain Orchestrator: give the instance a minute"),
			$ListBuild("Pivot Contrast/DampSpells.pivot is missing.", "the analytics dashboards: pivot Contrast/DampSpells.pivot is missing: put src/Contrast/BI/Dashboard.cls back as the repository has it, then run docker compose build"),
			$ListBuild("Cube changes have waited 75 s to be synchronised.", "the analytics dashboards: cube changes have waited 75 s to be synchronised: give the instance a minute"))
		Set p = 0
		While $ListNext(cases, p, case) {
			Set answer = {"state": "failed", "checks": [{"id": "data", "state": "pass", "detail": "Snapshot loaded and counted."}, {"id": "bi", "state": "fail", "detail": ($List(case, 1))}]}
			Set lines = ##class(Contrast.Setup).NotReady(answer)
			Do $$$AssertEquals($ListLength(lines), 2, "one not-ready line and the closing line for "_$List(case, 1))
			Set line = $ListGet(lines, 1)
			Do $$$AssertEquals(line, "contrast not ready: "_$List(case, 2), "check bi's sentence with its plain name and one remedy")
			Do $$$AssertTrue($Length(line) <= 200, "within 200 characters ("_$Length(line)_")")
			Do $$$AssertEquals($ListGet(lines, 2), $Parameter("Contrast.Setup", "STOPPED"), "the closing line follows")
		}
	} Catch ex {
		Do $$$AssertStatusOK(ex.AsStatus(), "the lines were made without an error")
	}
	If route = "" { Kill ^Contrast.Config("route") } Else { Set ^Contrast.Config("route") = route }
}

/// Creating the custom attributes waits for a product that does not answer, as reading them does: with a wait of 5 s
/// and an address where nothing listens, it fails only after about that long, saying it did not answer in 5 s at that
/// address, which the code stage words as the gateway's port to free; with no wait it fails at once, naming the call.
Method TestAttributesWait()
{
	Set name = "CONTRAST_PRODUCT_API_BASE", had = $Data(^Contrast.Config("setting", name), was) # 2
	Set ^Contrast.Config("setting", name) = "http://127.0.0.1:1/api/SC"
	Try {
		Set t0 = $ZHorolog
		Set sc = ##class(Contrast.Product.Attributes).Create(.detail, 5)
		Set took = $ZHorolog - t0
		Do $$$AssertStatusNotOK(sc, "with a wait, creating fails when nothing answers")
		Do $$$AssertEquals($Get(detail), "product API did not answer in 5 s at http://127.0.0.1:1/api/SC", "and says it waited")
		Do $$$AssertTrue((took >= 3) && (took < 30), "after about the wait ("_$Justify(took, 0, 1)_" s)")
		Do $$$AssertTrue(##class(Contrast.Stage.Code).AttributesSentence(detail, 1) ? 1"the product's API did not answer in 5 s at http://127.0.0.1:1/api/SC: ".E, "the code stage's sentence names the address ("_##class(Contrast.Stage.Code).AttributesSentence(detail, 1)_")")
		Set t0 = $ZHorolog
		Set sc = ##class(Contrast.Product.Attributes).Create(.detail)
		Set took = $ZHorolog - t0
		Do $$$AssertStatusNotOK(sc, "without a wait, creating fails at once")
		Do $$$AssertEquals($Get(detail), "GET scmodel/v1/objects/Product could not connect to http://127.0.0.1:1/api/SC", "naming the call")
		Do $$$AssertTrue(took < 4, "within the call's own 2 s ("_$Justify(took, 0, 1)_" s)")
	} Catch ex {
		Do $$$AssertStatusOK(ex.AsStatus(), "the waits ran without an error")
	}
	If had { Set ^Contrast.Config("setting", name) = was } Else { Kill ^Contrast.Config("setting", name) }
}

/// Creating the custom attributes waits for a product whose reads answer while its writes do not yet, as a product
/// that has just started may: against a stand-in that answers every read and refuses every POST with 503 for its first
/// 5 s, a create with a wait of 30 s tries each POST again until it goes through and both attributes exist; against
/// one that refuses every POST, a create with a wait of 6 s fails after about that long, saying it did not answer in
/// 6 s at that address.
Method TestAttributesPostWait()
{
	Set name = "CONTRAST_PRODUCT_API_BASE", had = $Data(^Contrast.Config("setting", name), was) # 2
	Try {
		For case = "late", "never" {
			Set refuse = $Select(case = "late": 5, 1: 600), wait = $Select(case = "late": 30, 1: 6)
			If '..StandIn(case, refuse, .port) {
				Do $$$AssertTrue(0, "the stand-in (" _ case _ ") listens (" _ $Get(^IRIS.Temp.ContrastTestStandIn(case, "error")) _ ")")
				Continue
			}
			Set base = "http://127.0.0.1:" _ port _ "/api/SC", ^Contrast.Config("setting", name) = base
			Set t0 = $ZHorolog
			Set sc = ##class(Contrast.Product.Attributes).Create(.detail, wait)
			Set took = $ZHorolog - t0
			Do ..StandInEnded(case, .seen)
			If case = "late" {
				Do $$$AssertStatusOK(sc, "with writes refused for 5 s, creating succeeds within its wait (it read: " _ $Get(detail) _ ")")
				Do $$$AssertTrue(seen("refused") >= 2, "after POSTs were refused and tried again (" _ seen("refused") _ " refused)")
				Do $$$AssertEquals(seen("created"), "contrastDecisionRequired,contrastHumidityAlert", "both attributes were created, once each")
				Do $$$AssertTrue((took >= 4) && (took < 30), "after about the 5 s of refusals (" _ $Justify(took, 0, 1) _ " s)")
			} Else {
				Do $$$AssertStatusNotOK(sc, "with writes always refused, creating fails")
				Do $$$AssertEquals($Get(detail), "product API did not answer in 6 s at " _ base, "and says it waited (it read: " _ $Get(detail) _ ")")
				Do $$$AssertTrue(seen("refused") >= 2, "after the POST was tried again (" _ seen("refused") _ " refused)")
				Do $$$AssertEquals(seen("created"), "", "nothing was created")
				Do $$$AssertTrue((took >= 4) && (took < 20), "after about the wait (" _ $Justify(took, 0, 1) _ " s)")
			}
		}
	} Catch ex {
		Do $$$AssertStatusOK(ex.AsStatus(), "the waits ran without an error")
	}
	If had { Set ^Contrast.Config("setting", name) = was } Else { Kill ^Contrast.Config("setting", name) }
}

/// Starts the stand-in <var>case</var> of the product's attribute API in a job and waits until it listens; it refuses
/// every POST for <var>refuse</var> seconds after the first. <var>port</var> is its port.
ClassMethod StandIn(case As %String, refuse As %Integer, Output port As %Integer) As %Boolean [ Private ]
{
	Kill ^IRIS.Temp.ContrastTestStandIn(case)
	Set port = ""
	Job ##class(Contrast.Test.Setup).StandInServe(case, refuse)::10
	If '$Test Quit 0
	For i = 1:1:100 {
		Set port = $Get(^IRIS.Temp.ContrastTestStandIn(case, "port"))
		Quit:port'=""
		Quit:$Data(^IRIS.Temp.ContrastTestStandIn(case, "ended"))
		Hang 0.2
	}
	Quit port '= ""
}

/// Stops the stand-in <var>case</var> and waits for it to end: <var>seen</var> holds the POSTs it refused and the
/// names of the attributes it created, in order.
ClassMethod StandInEnded(case As %String, Output seen) [ Private ]
{
	Kill seen
	Set ^IRIS.Temp.ContrastTestStandIn(case, "stop") = 1
	For i = 1:1:100 {
		Quit:$Data(^IRIS.Temp.ContrastTestStandIn(case, "ended"))
		Hang 0.2
	}
	Set seen("refused") = $Get(^IRIS.Temp.ContrastTestStandIn(case, "refused"), -1)
	Set seen("created") = $Get(^IRIS.Temp.ContrastTestStandIn(case, "created"))
	Kill ^IRIS.Temp.ContrastTestStandIn(case)
}

/// Runs in a job: a stand-in for the product's attribute API on the loopback, on a port the system picks. A read of
/// <code>scmodel/v1/objects/&lt;Object&gt;</code> answers 200 with the attributes created on that object so far; a
/// POST to <code>scmodel/v1/attributes/&lt;Object&gt;</code> answers 503 until <var>refuse</var> seconds after the
/// first POST, then 201, and creates the attribute its body names. It serves until it is told to stop, or for two
/// minutes, and keeps what it counted under <var>case</var>.
ClassMethod StandInServe(case As %String, refuse As %Integer) [ Language = python ]
{
	import http.server, json, time, iris
	box = iris.gref("^IRIS.Temp.ContrastTestStandIn")
	made = {}
	created = []
	counts = {"refused": 0, "first": None}

	class Handler(http.server.BaseHTTPRequestHandler):
		def log_message(self, *args):
			pass

		def answer(self, code, body):
			data = json.dumps(body).encode()
			self.send_response(code)
			self.send_header("Content-Type", "application/json")
			self.send_header("Content-Length", str(len(data)))
			self.send_header("Connection", "close")
			self.end_headers()
			self.wfile.write(data)
			self.close_connection = True

		def do_GET(self):
			target = self.path.rstrip("/").split("/")[-1]
			self.answer(200, {"name": target, "attributes": [{"name": n, "dataType": "Boolean"} for n in made.get(target, [])]})

		def do_POST(self):
			length = int(self.headers.get("Content-Length") or 0)
			raw = self.rfile.read(length) if length else b""
			now = time.time()
			if counts["first"] is None:
				counts["first"] = now
			if now - counts["first"] < float(refuse):
				counts["refused"] += 1
				box.set([case, "refused"], counts["refused"])
				self.answer(503, {"Message": "starting"})
				return
			try:
				attribute = json.loads(raw.decode() or "{}").get("name", "")
			except ValueError:
				attribute = ""
			target = self.path.rstrip("/").split("/")[-1]
			made.setdefault(target, []).append(attribute)
			created.append(attribute)
			box.set([case, "created"], ",".join(created))
			self.answer(201, {"name": attribute})

	try:
		server = http.server.HTTPServer(("127.0.0.1", 0), Handler)
		server.timeout = 0.2
		box.set([case, "refused"], 0)
		box.set([case, "port"], server.server_address[1])
	except Exception as error:
		box.set([case, "error"], str(error)[:300])
		box.set([case, "ended"], 1)
		return
	ends = time.time() + 120
	while box.data([case, "stop"]) == 0 and time.time() < ends:
		server.handle_request()
	server.server_close()
	box.set([case, "ended"], 1)
}

/// The two late cubes are compiled, and the last stage has built them: one fact per row of the product table each reads.
Method TestLateCubes()
{
	For cube = "Contrast.Cube.DecisionProduct:Product", "Contrast.Cube.HumidityLocation:Location" {
		Set class = $Piece(cube, ":"), table = "SC_Data." _ $Piece(cube, ":", 2)
		Do $$$AssertTrue(##class(%Dictionary.CompiledClass).%ExistsId(class), class _ " is compiled")
		Set facts = ..Count($Translate(class, ".", "_") _ ".Fact"), rows = ..Count(table)
		Do $$$AssertTrue((rows > 0) && (facts = rows), class _ " was built by the last stage, one fact per row of " _ table _ " (" _ facts _ " facts, " _ rows _ " rows)")
	}
}

/// The dashboard exists after compile, and its class holds the dashboard's own check.
Method TestDashboardItem()
{
	Do $$$AssertTrue(##class(%DeepSee.UserLibrary.Utils).%FolderItemExists("Contrast/Warehouse.dashboard"), "Contrast/Warehouse.dashboard exists")
	Do $$$AssertTrue(##class(%Dictionary.CompiledMethod).%ExistsId("Contrast.BI.Dashboard||Ready"), "Contrast.BI.Dashboard holds its Ready method")
}

/// The shortage step runs only as a plan's publication calls it, inside the publication's transaction and under the
/// workspace lock. Called without them it refuses and writes nothing. Called as the publication calls it, on the base
/// workspace's current plan with a plan document in which no part is short, it returns OK and resolves every open
/// shortage episode; the transaction is then rolled back, as a failed publication's is, and nothing of ours is left
/// changed.
Method TestShortageStep()
{
	Do $$$AssertEquals($TLevel, 0, "the test starts outside a transaction")
	Quit:$TLevel
	Set rs = ##class(%SQL.Statement).%ExecDirect(, "SELECT generation, currentPlanId FROM Contrast_Data.Workspace WHERE id = 'base'")
	If '$$$AssertTrue(rs.%Next() && (rs.%Get("currentPlanId") '= ""), "the base workspace has a current plan") {
		Quit
	}
	Set generation = rs.%Get("generation"), planId = rs.%Get("currentPlanId"), plan = {"parts": [], "orders": []}
	Set before = ..OurData(), open = ..OpenEpisodes(generation)

	Set sc = ##class(Contrast.Shortage).Step("base", generation, planId, plan)
	Do $$$AssertStatusNotOK(sc, "outside a publication the step refuses")
	Do $$$AssertEquals(..OurData(), before, "the refused step wrote nothing")

	// As the publication calls it: the workspace lock, then the transaction.
	If '$$$AssertTrue(##class(Contrast.Workspace).Lock("base"), "the base workspace's lock is granted") {
		Quit
	}
	Try {
		TStart
		Set sc = ##class(Contrast.Shortage).Step("base", generation, planId, plan, .trigger)
		Set inside = ..OpenEpisodes(generation)
	} Catch ex {
		Set sc = ex.AsStatus(), inside = "the step stopped"
	}
	TRollback:$TLevel
	Do ##class(Contrast.Workspace).Unlock("base")
	Do $$$AssertStatusOK(sc, "under the lock and inside the transaction the step returns OK")
	Do $$$AssertEquals(inside, 0, "a plan with no part short resolves every open shortage episode (" _ open _ " were open before)")
	Do $$$AssertEquals($Get(trigger), "", "such a plan records no re-review trigger")
	Do $$$AssertEquals(..OurData(), before, "after the rollback nothing of ours is changed")
	Do $$$AssertEquals(..OpenEpisodes(generation), open, "after the rollback the open episodes are as they were (" _ open _ ")")
}

/// The base workspace's shortage episodes of <var>generation</var> that are not resolved.
ClassMethod OpenEpisodes(generation As %Integer) As %Integer [ Private ]
{
	Set rs = ##class(%SQL.Statement).%ExecDirect(, "SELECT COUNT(*) FROM Contrast_Data.ShortageEpisode WHERE workspaceId = 'base' AND generation = ? AND state <> 'resolved'", generation)
	Quit $Select(rs.%Next(): rs.%GetData(1), 1: -1)
}

/// The service role reads the database where the production keeps each credential's password, so a web request can
/// sign in to the product's API with the credential. The database is found as namespace SC maps the global.
Method TestServiceRoleCredential()
{
	Set role = $Parameter("Contrast.Stage.Code", "SERVICEROLE"), granted = ""
	Set dir = $Piece(##class(%SYS.Namespace).GetGlobalDest("SC", "^Ens.SecondaryData.Password"), "^", 2)
	New $Namespace
	Set $Namespace = "%SYS"
	Set db = ##class(SYS.Database).%OpenId(dir)
	Do $$$AssertTrue($IsObject(db), "the database of the credentials' passwords opens: " _ dir)
	Quit:'$IsObject(db)
	Do $$$AssertStatusOK(##class(Security.Roles).Get(role, .props), "role " _ role _ " exists")
	Set resources = $Get(props("Resources"))
	For i = 1:1:$Length(resources, ",") {
		Set pair = $Piece(resources, ",", i)
		If $Piece(pair, ":") = db.ResourceName {
			Set granted = $Piece(pair, ":", 2)
		}
	}
	Do $$$AssertTrue(granted [ "R", "role " _ role _ " reads " _ db.ResourceName _ " (it holds " _ resources _ ")")
}

/// The service role's resources are the product database read and written and its secondary database read, and its
/// SQL reads of the product's tables are the 17 tables the supplied files fill, each granted by name: no other table of
/// SC_Data is readable through the role.
Method TestServiceRoleGrants()
{
	Set role = $Parameter("Contrast.Stage.Code", "SERVICEROLE")
	New $Namespace
	Set $Namespace = "%SYS"
	Do $$$AssertStatusOK(##class(Security.Roles).Get(role, .props), "role " _ role _ " exists")
	Do $$$AssertEquals(..Sorted($Get(props("Resources"))), "%DB_SC:RW,%DB_SCSECONDARY:R", "role " _ role _ "'s resources")
	// The SQL privileges are kept in %SYS: an object is "1,<schema>.<table>" for a table and "5,<SCHEMA>" for a schema.
	Set rs = ##class(%SQL.Statement).%ExecDirect(, "SELECT SQLObject, Privilege FROM Security.SQLPrivileges WHERE Grantee = ? AND Namespace = 'SC'", role)
	If '$$$AssertTrue(rs.%SQLCODE >= 0, "the role's SQL privileges are read: SQLCODE " _ rs.%SQLCODE) Quit
	Set read = "", schema = ""
	While rs.%Next() {
		Set object = rs.%Get("SQLObject")
		If ($ZConvert(object, "U") = "5,SC_DATA") Set schema = schema _ $ListBuild(rs.%Get("Privilege"))
		If ($Extract(object, 1, 10) = "1,SC_Data.") && (rs.%Get("Privilege") = "s") Set read = read _ $ListBuild($Extract(object, 11, *))
	}
	Set $Namespace = "SC"
	Set want = "", iter = ##class(Contrast.Import.Check).Files().%GetIterator()
	While iter.%GetNext(, .file) { Set want = want _ $ListBuild(file.table) }
	Do $$$AssertEquals(..Sorted($ListToString(read)), ..Sorted($ListToString(want)), "role " _ role _ " reads exactly the 17 tables of SC_Data, by name")
	Do $$$AssertEquals($ListToString(schema), "", "role " _ role _ " holds no privilege on the whole schema SC_Data")
}

/// The dashboard's role reads the dashboard and opens its pivots in the Analyzer, and holds nothing that edits or saves
/// a pivot: its resources are the portal's and the Analyzer's use, and the namespace's data.
Method TestViewerRoleGrants()
{
	Set role = $Parameter("Contrast.Stage.Code", "VIEWERROLE")
	New $Namespace
	Set $Namespace = "%SYS"
	Do $$$AssertStatusOK(##class(Security.Roles).Get(role, .props), "role " _ role _ " exists")
	Do $$$AssertEquals(..Sorted($Get(props("Resources"))), "%DB_SC:RW,%DeepSee_Analyzer:U,%DeepSee_Portal:U", "role " _ role _ "'s resources")
	Do $$$AssertNotTrue($Get(props("Resources")) [ "%DeepSee_AnalyzerEdit", "role " _ role _ " does not hold %DeepSee_AnalyzerEdit, which saving a pivot asks for")
}

/// <var>list</var>, a comma-separated list, sorted.
ClassMethod Sorted(list As %String) As %String [ Private ]
{
	Kill sort
	For i = 1:1:$Length(list, ",") { Set one = $Piece(list, ",", i) Set:one'="" sort(one) = "" }
	Set out = "", one = ""
	For { Set one = $Order(sort(one)) Quit:one=""  Set out = out _ $ListBuild(one) }
	Quit $ListToString(out)
}

/// The planning board's files answer through the gateway, by name and at the bare folder. The application's settings
/// are the route's: on the Docker route it serves its files by itself, on an install into an existing instance it
/// names the class that answers the bare address, which names only files of the page's folder.
Method TestWebFiles()
{
	Set code = ..Get("/contrast/index.html", .body, 1)
	Do $$$AssertEquals(code, 200, "GET /contrast/index.html answers 200")
	Do $$$AssertTrue(body [ "<title>Contrast</title>", "the page is Contrast's")
	// The address a person opens is the bare folder, which the web gateway sends on to the page.
	Set code = ..Get("/contrast/", .body, 1, 1)
	Do $$$AssertEquals(code, 200, "GET /contrast/ answers 200 once its redirect is followed")
	Do $$$AssertTrue(body [ "<title>Contrast</title>", "the page at /contrast/ is Contrast's")
	// With no gateway of ours in front, on an install into an existing instance, the application names the class that
	// sends the bare address to the page and serves the same folder; on the Docker route it names none.
	Set root = ##class(Contrast.Stage.Code).#ROOT, app = ##class(Contrast.Stage.Code).#WEBAPP
	Do ##class(Contrast.Stage.Code).AppProperties(app, root, .docker, "docker")
	Do ##class(Contrast.Stage.Code).AppProperties(app, root, .ipm, "ipm")
	Do $$$AssertEquals(docker("DispatchClass")_"|"_docker("MatchRoles")_"|"_docker("CSPZENEnabled")_"|"_docker("ServeFiles"), "||0|1", "on the Docker route /contrast serves its files by itself and runs no class")
	Do $$$AssertEquals(ipm("DispatchClass")_"|"_ipm("MatchRoles")_"|"_ipm("CSPZENEnabled"), "Contrast.Stage.PageFiles|:"_##class(Contrast.Stage.Code).#SERVICEROLE_"|1", "on an existing instance it names the class that answers the bare address, under the service role")
	Do $$$AssertEquals(ipm("Path")_"|"_ipm("AutheEnabled"), docker("Path")_"|"_docker("AutheEnabled"), "over the same folder, with no sign-in")
	// That class names only files of the page's folder, of the types a page holds.
	Set folder = ##class(Contrast.Stage.Code).WebFolder(root)
	Do $$$AssertEquals(##class(Contrast.Stage.PageFiles).PageFile("", "index.html"), folder_"index.html", "the page's entry file")
	Do $$$AssertEquals(##class(Contrast.Stage.PageFiles).PageFile("assets", "a-1.js"), folder_"assets/a-1.js", "a file of a folder")
	Do $$$AssertEquals(##class(Contrast.Stage.PageFiles).PageFile("api-docs/assets", "a.css"), folder_"api-docs/assets/a.css", "a file two folders deep")
	For case = "|..", "..|module.xml", "assets/..|index.html", "a/b/c|x.js", "|.hidden.js", "|index.php", "|noextension", "assets|../index.html", "/etc|passwd.txt" {
		Do $$$AssertEquals(##class(Contrast.Stage.PageFiles).PageFile($Piece(case, "|", 1), $Piece(case, "|", 2)), "", "no file for folder ["_$Piece(case, "|", 1)_"] and name ["_$Piece(case, "|", 2)_"]")
	}
	Do $$$AssertEquals(##class(Contrast.Stage.PageFiles).ContentType("note.jpg")_"|"_##class(Contrast.Stage.PageFiles).ContentType("index.html"), "image/jpeg|text/html; charset=utf-8", "a picture and the page are sent by their types")
}

/// The page on an install into an existing instance, where the application names the class that serves the page's
/// folder: the application's settings say so; the page's entry file comes from that class (it is asked for again at
/// each load, with an entity tag) and is Contrast's page; the script the page names is sent whole, byte for byte; a
/// file that is not there answers 404 in a sentence that names the page; and the bare address's own handler, which the
/// route map gives the address <code>/</code>, answers 302 to <code>index.html</code>. The fixture's gateway sends
/// the bare address on by itself, as the Docker start's does, so that handler is called here as a request calls it.
Method PageByItsClass() [ Private ]
{
	Set app = ##class(Contrast.Stage.Code).#WEBAPP
	Do $$$AssertEquals(..AppSetting(app, "DispatchClass")_"|"_$ZStrip(..AppSetting(app, "MatchRoles"), "<", ":"), "Contrast.Stage.PageFiles|"_##class(Contrast.Stage.Code).#SERVICEROLE, "on this route /contrast names the class that serves the page's folder, under the service role")
	Set answer = ..Asked("/contrast/index.html")
	If '$$$AssertTrue($IsObject(answer) && (answer.StatusCode = 200), "GET /contrast/index.html answers 200") Quit
	Set body = answer.Data.Read(32000)
	Do $$$AssertTrue(body [ "<title>Contrast</title>", "with Contrast's page")
	Do $$$AssertTrue((answer.GetHeader("CACHE-CONTROL") = "no-cache") && (answer.GetHeader("ETAG") ? 1""""16(1N,1L)1""""), "sent by the class: asked for again at each load, with an entity tag ("_answer.GetHeader("CACHE-CONTROL")_", "_answer.GetHeader("ETAG")_")")
	// The first script the page names in its assets folder.
	Set script = ""
	For i = 2:1:$Length(body, "assets/") {
		Set name = $Piece($Piece(body, "assets/", i), """", 1)
		If name ? 1.E1".js" Set script = "assets/"_name Quit
	}
	Set folder = ##class(Contrast.Stage.Code).WebFolder(##class(Contrast.Stage.PageFiles).Root())
	If $$$AssertTrue((script '= "") && ##class(%File).Exists(folder_script), "the page names a script of its folder: "_script) {
		// Read as bytes, with no character set translation, to set them beside the file's.
		Set answer = ..Asked("/contrast/"_script, 1)
		Set file = ##class(%Stream.FileBinary).%New()
		Do file.LinkToFile(folder_script)
		If $$$AssertTrue($IsObject(answer) && (answer.StatusCode = 200), "the script answers 200") {
			Do $$$AssertEquals(answer.Data.Size, file.Size, "and is sent whole")
			Do answer.Data.Rewind()
			Do $$$AssertEquals($SYSTEM.Encryption.SHAHashStream(256, answer.Data), $SYSTEM.Encryption.SHAHashStream(256, file), "byte for byte")
			Do $$$AssertTrue(answer.ContentType [ "javascript", "as a script: "_answer.ContentType)
		}
	}
	Set answer = ..Asked("/contrast/not-there.txt")
	If $$$AssertTrue($IsObject(answer) && (answer.StatusCode = 404), "a file that is not there answers 404") {
		Do $$$AssertEquals(answer.Data.Read(32000), "Contrast's page has no such file. The page is at /contrast/index.html", "in a sentence that names the page")
	}
	// The bare address: the route map gives it to the handler, and the handler sends the reader to the page.
	Set map = ##class(%Dictionary.XDataDefinition).%OpenId("Contrast.Stage.PageFiles||UrlMap")
	Do $$$AssertTrue($IsObject(map) && (map.Data.Read(32000) [ "<Route Url=""/"" Method=""GET"" Call=""getHome""/>"), "the route map gives the bare address to its handler")
	New %request, %response
	Set %request = ##class(%CSP.Request).%New(), %response = ##class(%CSP.Response).%New()
	Set %request.URL = "/contrast/", %request.Method = "GET"
	Do $$$AssertStatusOK(##class(Contrast.Stage.PageFiles).getHome(), "the bare address's handler answers")
	Do $$$AssertEquals(%response.Status_" "_%response.GetHeader("Location"), "302 Found /contrast/index.html", "with 302 to the page")
}

/// The answer to <code>GET</code> <var>path</var> through the fixture's gateway, with no redirect followed; "" when
/// nothing answers. With <var>raw</var> the body is read as the bytes sent.
ClassMethod Asked(path As %String, raw As %Boolean = 0) As %Net.HttpResponse [ Private ]
{
	Set request = ##class(%Net.HttpRequest).%New()
	Set request.Server = $Piece($Piece(##class(Contrast.Test.Health).Base(), "/", 3), ":"), request.Timeout = 30, request.FollowRedirect = 0
	Set request.ReadRawMode = raw
	If $$$ISERR(request.Get(path)) Quit ""
	Quit request.HttpResponse
}

/// The setting <var>name</var> of the web application <var>app</var>, read in %SYS.
ClassMethod AppSetting(app As %String, name As %String) As %String [ Private ]
{
	New $Namespace
	Set $Namespace = "%SYS"
	Do ##class(Security.Applications).Get(app, .props)
	Quit $Get(props(name))
}

/// The user checks of stage instance: no enabled user keeps the image's expired password, and none, the web gateway's
/// own account included, accepts the image's public default password. A user is opened by its row id, the lower-case
/// form of its name, and a user that cannot be opened fails the check rather than passing it unchecked.
Method UsersChecked() [ Private ]
{
	New $Namespace
	Set $Namespace = "%SYS"
	Set rs = ##class(%SQL.Statement).%ExecDirect(, "SELECT ID, Name, ChangePassword FROM Security.Users WHERE Enabled = 1")
	Set checked = 0
	While rs.%Next() {
		Set name = rs.%Get("Name")
		Do $$$AssertEquals(rs.%Get("ChangePassword"), 0, "user " _ name _ " has no expired password")
		Set user = ##class(Security.Users).%OpenId(rs.%Get("ID"))
		If '$$$AssertTrue($IsObject(user), "user " _ name _ " opens, so its password can be checked") {
			Continue
		}
		Do $$$AssertNotTrue(##class(Security.Users).CheckPassword(user, "SYS"), "user " _ name _ " does not accept the image's default password")
		Set checked = checked + 1
	}
	Do $$$AssertTrue(checked > 0, "the password of at least one enabled user was checked (" _ checked _ ")")
}

/// A stage's record, or "" in each output when it has none.
ClassMethod Record(stage As %String, Output state As %String, Output startedAt As %String, Output endedAt As %String, Output detail As %String) [ Private ]
{
	Set (state, startedAt, endedAt, detail) = ""
	Set row = ##class(Contrast.Data.InstallStage).KeyIdxOpen(stage)
	Quit:'$IsObject(row)
	Set state = row.state, startedAt = row.startedAt, endedAt = row.endedAt
	If $IsObject(row.detail) {
		Do row.detail.Rewind()
		Set detail = row.detail.Read(3000000)
	}
}

/// GETs <var>path</var> under the routes' base address, or under the gateway's root with <var>root</var> 1, following
/// redirects with <var>follow</var> 1, and returns the HTTP status ("" when the call could not connect).
ClassMethod Get(path As %String, Output body As %String, root As %Boolean = 0, follow As %Boolean = 0) As %String [ Private ]
{
	Set body = "", base = ##class(Contrast.Test.Health).Base()
	Set rest = $Piece(base, "://", 2), host = $Piece(rest, "/"), prefix = $Select(root: "", 1: "/" _ $Piece(rest, "/", 2, *))
	Set request = ##class(%Net.HttpRequest).%New()
	Set request.Server = $Piece(host, ":"), request.Port = $Select($Piece(host, ":", 2) '= "": $Piece(host, ":", 2), 1: 80)
	Set request.Timeout = 30, request.FollowRedirect = follow
	Quit:$$$ISERR(request.Get(prefix _ path)) ""
	Set data = request.HttpResponse.Data
	Set body = $Select($IsObject(data): data.Read(3000000), 1: data)
	Quit request.HttpResponse.StatusCode
}

/// The number of rows in a table.
ClassMethod Count(table As %String) As %Integer [ Private ]
{
	Set rs = ##class(%SQL.Statement).%ExecDirect(, "SELECT COUNT(*) AS n FROM " _ table)
	Quit:rs.%SQLCODE<0 "SQLCODE " _ rs.%SQLCODE
	Do rs.%Next()
	Quit rs.%Get("n")
}

/// The number of %SQL_Diag results, which every LOAD DATA adds to.
ClassMethod DiagCount() As %Integer [ Private ]
{
	Quit ..Count("%SQL_Diag.Result")
}

/// A digest of what stage code's steps keep: the install values, the passwords' file, the credential, our roles and
/// users, and our web applications.
ClassMethod Fingerprint() As %String [ Private ]
{
	Set out = "", key = ""
	For {
		Set key = $Order(^Contrast.Config(key), 1, value)
		Quit:key=""
		Set out = out _ "|" _ key _ "=" _ $Get(value)
	}
	Set credential = ##class(Ens.Config.Credentials).%OpenId(##class(Contrast.Stage.Code).#CREDENTIAL)
	Set:$IsObject(credential) out = out _ "|credential=" _ credential.Username _ ":" _ credential.Password
	Set stream = ##class(%Stream.FileCharacter).%New()
	If $$$ISOK(stream.LinkToFile(##class(Contrast.Stage.Code).UsersFile())) {
		Set out = out _ "|users=" _ stream.Read(100000)
	}
	Do ##class(Contrast.Stage.Code).RoleTable(.roles, .users)
	New $Namespace
	Set $Namespace = "%SYS"
	Set name = ""
	For {
		Set name = $Order(roles(name))
		Quit:name=""
		Kill props
		Do ##class(Security.Roles).Get(name, .props)
		Set out = out _ "|role " _ name _ "=" _ $Get(props("Resources")) _ $Get(props("Description"))
	}
	For {
		Set name = $Order(users(name))
		Quit:name=""
		Kill props
		Do ##class(Security.Users).Get(name, .props)
		Set out = out _ "|user " _ name _ "=" _ $Get(props("Roles")) _ $Get(props("Comment")) _ $Get(props("Enabled")) _ $Get(props("ChangePassword"))
	}
	Quit $ZConvert(##class(%xsd.hexBinary).LogicalToXSD($SYSTEM.Encryption.SHAHash(256, out)), "L")
}

/// A digest of every global of our tables, so a test can tell that nothing was written.
ClassMethod OurData() As %String [ Private ]
{
	Set out = "", name = "^Contrast.Data"
	For {
		Set name = $Order(^$GLOBAL(name))
		Quit:$Extract(name, 1, 14)'="^Contrast.Data"
		Set node = name
		For {
			Set node = $Query(@node, 1, value)
			Quit:node=""
			Set out = $ZCRC(out _ node _ "=" _ value, 7)
		}
	}
	Quit out
}

/// The permission bits of a file, as three octal digits.
ClassMethod Mode(file As %String) As %String [ Private ]
{
	Set out = ##class(%File).TempFilename("txt")
	Do $ZF(-100, "/STDOUT=""" _ out _ """", "stat", "-c", "%a", file)
	Set stream = ##class(%Stream.FileCharacter).%New()
	Do stream.LinkToFile(out)
	Set mode = $ZStrip(stream.ReadLine(), "<>W")
	Kill stream
	Do ##class(%File).Delete(out)
	Quit mode
}

/// The folder web application <var>app</var> serves.
ClassMethod AppPath(app As %String) As %String [ Private ]
{
	New $Namespace
	Set $Namespace = "%SYS"
	Kill props
	Do ##class(Security.Applications).Get(app, .props)
	Quit $Get(props("Path"))
}

/// Makes web application <var>app</var> serve <var>folder</var>.
ClassMethod SetAppPath(app As %String, folder As %String) [ Private ]
{
	New $Namespace
	Set $Namespace = "%SYS"
	Kill props
	Set props("Path") = folder
	$$$ThrowOnError(##class(Security.Applications).Modify(app, .props))
}

ClassMethod AppDescription(app As %String) As %String [ Private ]
{
	New $Namespace
	Set $Namespace = "%SYS"
	Kill props
	Do ##class(Security.Applications).Get(app, .props)
	Quit $Get(props("Description"))
}

ClassMethod SetAppDescription(app As %String, text As %String) [ Private ]
{
	New $Namespace
	Set $Namespace = "%SYS"
	Kill props
	Set props("Description") = text
	Do ##class(Security.Applications).Modify(app, .props)
}

ClassMethod RoleDescription(role As %String) As %String [ Private ]
{
	New $Namespace
	Set $Namespace = "%SYS"
	Kill props
	Do ##class(Security.Roles).Get(role, .props)
	Quit $Get(props("Description"))
}

ClassMethod SetRoleDescription(role As %String, text As %String) [ Private ]
{
	New $Namespace
	Set $Namespace = "%SYS"
	Kill props
	Set props("Description") = text
	Do ##class(Security.Roles).Modify(role, .props)
}

/// The pick scanner, the service a scan of a packing list enters by: registered enabled with pool 0 and no adapter, no
/// job of it runs, it counts as running, and an instance of it is made in this process.
Method TestPickScanner()
{
	Quit:'..Built("ItemState")
	Set name = "Contrast.BS.PickScanner", item = ..LoopItem(name)
	If '$$$AssertTrue($IsObject(item), "production item " _ name _ " is registered") Quit
	Do $$$AssertEquals(item.Enabled, 1, "production item " _ name _ " is enabled")
	Do $$$AssertEquals(item.PoolSize, 0, "production item " _ name _ " has pool 0 (it has " _ ..Shown(item.PoolSize) _ ")")
	Do $$$AssertEquals($Parameter(name, "ADAPTER"), "", name _ " has no adapter")
	Do $$$AssertTrue($Extract(item.Comment, 1, 9) = "Contrast:", name _ " carries our marker")
	Set state = ##class(Contrast.Stage.ProductLoop).ItemState(name)
	Do $$$AssertEquals(state, "running", "production item " _ name _ " counts as running (it reads " _ ..Shown(state) _ ")")
	Set sc = ##class(Ens.Director).CreateBusinessService(name, .service)
	Do $$$AssertStatusOK(sc, "an instance of " _ name _ " is made in this process")
	Kill service
}

/// The pick recorder, the operation that writes the picks: registered enabled with pool 1 and no adapter, a job of it
/// runs, and it counts as running.
Method TestPickRecorder()
{
	Quit:'..Built("ItemState")
	Set name = "Contrast.BO.PickRecorder", item = ..LoopItem(name)
	If '$$$AssertTrue($IsObject(item), "production item " _ name _ " is registered") Quit
	Do $$$AssertEquals(item.Enabled, 1, "production item " _ name _ " is enabled")
	Do $$$AssertEquals(item.PoolSize, 1, "production item " _ name _ " has pool 1 (it has " _ ..Shown(item.PoolSize) _ ")")
	Do $$$AssertEquals($Parameter(name, "ADAPTER"), "", name _ " has no adapter")
	Do $$$AssertTrue($ClassMethod(name, "%Extends", "Ens.BusinessOperation"), name _ " is a business operation")
	Do $$$AssertTrue($Extract(item.Comment, 1, 9) = "Contrast:", name _ " carries our marker")
	Set state = ##class(Contrast.Stage.ProductLoop).ItemState(name)
	Do $$$AssertEquals(state, "running", "production item " _ name _ " runs (it reads " _ ..Shown(state) _ ")")
}

}
