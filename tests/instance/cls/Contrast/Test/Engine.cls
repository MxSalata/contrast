/// <p><b>In short.</b> Proves the engine wrapper <class>Contrast.Engine</class> on an instance: the readiness check
/// <code>python</code> and its self-test, the error status, the input document, the plan, its publication, the decision
/// bundle and the audit method. <code>scripts/checks/run.sh</code> runs each test method on the fixture its row of the
/// id table names. It never runs on an instance that already holds a <code>base</code> workspace, and it never leaves
/// the <code>base</code> row it makes.</p>
/// Instance tests of the engine wrapper <class>Contrast.Engine</class>: the readiness check <code>python</code> and its
/// self-test, the error status, the input document, the plan, its publication, the decision bundle and the audit
/// method.
/// <p>They run on an instance whose stages up to <code>data</code> are done and which has no <code>base</code>
/// workspace yet. The tests that need one make their own <code>base</code> row at the default settings and remove it,
/// with everything a publication writes for it, after every test, whatever the outcome. Where an instance already
/// holds a <code>base</code> workspace they refuse to run and say so.</p>
/// <p>Every figure of the reference is read by key from the copied <code>extras.json</code>
/// (<parameter>REFERENCE</parameter>). The three digests below are the engine's own answers for the snapshot's
/// files at the default settings, as the engine's file loader builds the input; the input built from the instance's
/// tables must give the same.</p>
Class Contrast.Test.Engine Extends %UnitTest.TestCase
{

/// Where the instance holds the copy of <code>tests/reference/extras.json</code>.
Parameter REFERENCE = "/tmp/contrast-reference/extras.json";

/// Where the instance holds the copy of <code>tests/reference/board.json</code>, beside <parameter>REFERENCE</parameter>.
Parameter BOARD = "/tmp/contrast-reference/board.json";

/// The <code>inputsHash</code> of the snapshot's input at the default settings, Friday 11 December 2026.
Parameter SNAPSHOTINPUTSHASH = "1d80c6100ded8e95531a2375f02e37bba5b1f72e36823b83a0c483348f4502cd";

/// The <code>planDigest</code> of the snapshot's plan at the default settings.
Parameter SNAPSHOTPLANDIGEST = "cdc160ccd5533e5cd39a7792ad1d84935a6ff36853c9a5fef3dd6f2794e022d1";

/// pytest's <code>planDigest</code> of <code>plan_json</code> on its Friday input at the default settings, which the
/// first plan of <code>base</code> must equal.
Parameter F3PLANDIGEST = "cdc160ccd5533e5cd39a7792ad1d84935a6ff36853c9a5fef3dd6f2794e022d1";

/// The overdue candy-cane shipment: the first of the part's effects.
Parameter CANESHIPMENT = "d9882c88-e199-4d8b-a7c6-42243814230c";

/// The order the board's evidence panel opens on.
Parameter DEMONSTRATIONORDER = "ee05a91c-f442-4a86-847b-0d0cd7c277d9";

/// The fields of an effect fact that are compared with its <code>extras.json</code> entry, by key.
Parameter EFFECTKEYS = "hypotheticalLots,gainedByDueGroup,lostByDueGroup,ordersGained,basketsGained,ordersLost,basketsLost,netOrders,netBaskets,stateChangedOther";

/// The <code>rulesHash</code> of the default settings with engine 1.0.0.
Parameter SNAPSHOTRULESHASH = "1bcba1a1592577472425a05e4242ec85c0d7fd3e99d62fb7273ef6cb4292d16f";

/// The class a test compiles for a moment to change one member of the wrapper.
Parameter VARIANT = "Contrast.Test.EngineVariant";

/// Whether a <code>base</code> workspace existed before these tests ran.
Property BaseExisted As %Boolean [ InitialExpression = 0 ];

/// <code>^Contrast.CubeDirty</code> as it was before the test, and whether it was set.
Property CubeDirty As %String;

Property CubeDirtySet As %Boolean [ InitialExpression = 0 ];

Method OnBeforeAllTests() As %Status
{
	Set ..BaseExisted = ..BaseRowExists()
	Quit $$$OK
}

Method OnBeforeOneTest(testname As %String) As %Status
{
	Set ..CubeDirtySet = ($Data(^Contrast.CubeDirty) # 2), ..CubeDirty = $Get(^Contrast.CubeDirty)
	Quit $$$OK
}

Method OnAfterOneTest(testname As %String) As %Status
{
	Do ..RemoveVariant()
	While $TLevel > 0 {
		TRollback 1
	}
	Do ##class(Contrast.Workspace).Unlock("base")
	If '..BaseExisted Do ..RemoveBase()
	If ..CubeDirtySet {
		Set ^Contrast.CubeDirty = ..CubeDirty
	} Else {
		Kill ^Contrast.CubeDirty
	}
	Quit $$$OK
}

/// Check <code>python</code> passes with the self-test: the detail the README's start command waits on, the engine's
/// version, the self-test's time in milliseconds and the digest its plan gave, and what ran it, read inside this IRIS
/// process: the embedded Python's version (the one <code>sys</code> reports here) and the file the engine was imported
/// from (the package's own file, under the recorded Python path). The call with one output still works.
Method TestReadyPassesWithTheSelfTest()
{
	Set version = ##class(Contrast.Engine).Module().version()
	Set ok = ##class(Contrast.Engine).Ready(.detail, .figures)
	Do $$$AssertTrue(ok, "check python passes: "_detail)
	Do $$$AssertEquals(detail, "Engine "_version_" self-test passed.", "its detail")
	Do $$$AssertEquals($Extract(detail, 1, 12), "Engine 1.0.0", "the detail starts with the engine's version")
	Do $$$AssertEquals(figures.engineVersion, version, "figures carry the engine's version")
	Do $$$AssertEquals(figures.%GetTypeOf("selfTestMs"), "number", "figures carry the self-test's time")
	Do $$$AssertTrue(figures.selfTestMs < 2000, "the self-test took "_figures.selfTestMs_" ms, under 2 s")
	Do $$$LogMessage("self-test time: "_figures.selfTestMs_" ms")
	Do $$$AssertEquals(figures.selfTestDigest, ##class(Contrast.Engine).#SELFTESTDIGEST, "figures carry the digest the self-test's plan gave")
	Set sys = ##class(%SYS.Python).Import("sys")
	Do $$$AssertEquals(figures.pythonVersion, $Piece(sys.version, " "), "figures carry the embedded Python's version")
	Do $$$AssertEquals(figures.pythonVersion, sys."version_info".major_"."_sys."version_info".minor_"."_sys."version_info".micro, "as major.minor.micro")
	Do $$$AssertEquals(figures.engineFile, ##class(Contrast.Engine).Module()."__file__", "figures carry the file the engine was imported from")
	Do $$$AssertEquals($Piece(figures.engineFile, "/", *-1, *), "contrast_engine/__init__.py", "the engine's package file")
	Set path = $Get(^Contrast.Config("pythonPath"))
	If path '= "" Do $$$AssertEquals($Extract(figures.engineFile, 1, $Length(path)), path, "under the recorded Python path")
	Do $$$LogMessage("Python "_figures.pythonVersion_", engine "_figures.engineFile)
	Set answer = ##class(Contrast.Engine).Call("plan_json", ##class(Contrast.Engine).SelfTestInput())
	Do $$$AssertEquals(answer.result.planDigest, ##class(Contrast.Engine).#SELFTESTDIGEST, "the stored digest is plan_json's on the fixed input")
	Set ok = ##class(Contrast.Engine).Ready(.detail)
	Do $$$AssertTrue(ok, "the call with one output passes too")
}

/// Check <code>python</code> fails, with a plain sentence, when the recorded engine version differs or is missing.
Method TestReadyFailsOnAChangedEngineVersion()
{
	Set had = $Data(^Contrast.Config("engineVersion")) # 2, recorded = $Get(^Contrast.Config("engineVersion"))
	Try {
		Set ^Contrast.Config("engineVersion") = "0.0.0"
		Set ok = ##class(Contrast.Engine).Ready(.detail, .figures)
		Do $$$AssertNotTrue(ok, "check python fails on another recorded version")
		Do $$$AssertTrue(detail [ "recorded engine version is 0.0.0", "the detail names the recorded version: "_detail)
		Do $$$AssertTrue(..Plain(detail), "the detail is a plain sentence: "_detail)
		Kill ^Contrast.Config("engineVersion")
		Set ok = ##class(Contrast.Engine).Ready(.detail, .figures)
		Do $$$AssertNotTrue(ok, "check python fails with no recorded version")
		Do $$$AssertTrue(detail [ "no engine version recorded", "the detail says none is recorded: "_detail)
	} Catch ex {
		Do $$$AssertFailure("the test threw: "_ex.DisplayString())
	}
	If had Set ^Contrast.Config("engineVersion") = recorded
	Set ok = ##class(Contrast.Engine).Ready(.detail)
	Do $$$AssertTrue(ok, "check python passes again once the version is put back: "_detail)
}

/// Check <code>python</code> fails when the stored self-test digest is not the engine's answer.
Method TestReadyFailsOnAChangedStoredDigest()
{
	Set sc = ..MakeVariant("digest")
	If '$$$AssertStatusOK(sc, "a wrapper with another stored digest compiles") Quit
	Set ok = $ClassMethod(..#VARIANT, "Ready", .detail, .figures)
	Do $$$AssertNotTrue(ok, "check python fails on another stored digest")
	Do $$$AssertTrue(detail [ "self-test digest differs", "the detail says the digest differs: "_detail)
	Do $$$AssertTrue(..Plain(detail), "the detail is a plain sentence: "_detail)
	Do $$$AssertEquals(figures.%GetTypeOf("selfTestMs"), "number", "it still reports the self-test's time")
}

/// Check <code>python</code> fails when the self-test takes longer than its limit, and still reports its time.
Method TestReadyFailsWhenTheSelfTestIsTooSlow()
{
	Set sc = ..MakeVariant("limit")
	If '$$$AssertStatusOK(sc, "a wrapper with a limit below any time compiles") Quit
	Set ok = $ClassMethod(..#VARIANT, "Ready", .detail, .figures)
	Do $$$AssertNotTrue(ok, "check python fails over the limit")
	Do $$$AssertTrue((detail [ "self-test took ") && (detail [ " ms, over 2 s."), "the detail gives the time and the limit: "_detail)
	Do $$$AssertTrue(..Plain(detail), "the detail is a plain sentence: "_detail)
	Do $$$AssertEquals(figures.%GetTypeOf("selfTestMs"), "number", "figures carry the self-test's time")
	Do $$$AssertTrue(detail [ (" "_figures.selfTestMs_" ms"), "the detail's time is the figures' time")
}

/// Check <code>python</code> fails when the self-test's call answers <code>ok</code> false: the engine's code and
/// message go to the event log, and the detail says where they are.
Method TestReadyLogsASelfTestTheEngineRefuses()
{
	Set sc = ..MakeVariant("input")
	If '$$$AssertStatusOK(sc, "a wrapper whose self-test input is not JSON compiles") Quit
	Set before = ..Logged("engine_self_test_failed")
	Set ok = $ClassMethod(..#VARIANT, "Ready", .detail, .figures)
	Do $$$AssertNotTrue(ok, "check python fails")
	Do $$$AssertTrue(detail [ "self-test answered server_error", "the detail names the engine's code: "_detail)
	Do $$$AssertTrue(detail [ ("is in "_##class(Contrast.Log).WhereToLook()_";"), "and where the log is: "_detail)
	Do $$$AssertTrue(..Plain(detail), "the detail is a plain sentence: "_detail)
	Do $$$AssertEquals(..Logged("engine_self_test_failed"), before + 1, "one line is in the event log")
}

/// A Python failure: an engine that does not import fails check <code>python</code> with a sentence that names the
/// Python class of the failure (its message and trace go to the log only), and a call of it is a
/// <code>server_error</code> envelope.
Method TestAPythonFailureIsAServerErrorAndAPlainSentence()
{
	Set sc = ..MakeVariant("module")
	If '$$$AssertStatusOK(sc, "a wrapper whose engine does not import compiles") Quit
	Set ok = $ClassMethod(..#VARIANT, "Ready", .detail, .figures)
	Do $$$AssertNotTrue(ok, "check python fails when the engine does not import")
	Do $$$AssertEquals($Piece(detail, ".", 1), "Engine import failed: ModuleNotFoundError", "the detail names the failure and its Python class: "_detail)
	Do $$$AssertTrue(detail [ ("is in "_##class(Contrast.Log).WhereToLook()_";"), "it says where the Python error is: "_detail)
	Do $$$AssertTrue(..Plain($Piece(detail, ": ", 1)_$Piece(detail, "ModuleNotFoundError", 2)), "no Python message, trace or product text in the detail: "_detail)
	Set want = "{}"
	Do $$$AssertEquals(figures.%ToJSON(), want, "figures are empty")
	Set answer = $ClassMethod(..#VARIANT, "Call", "plan_json", "{}")
	Do $$$AssertEquals(answer.ok, 0, "the call answers ok false")
	Do $$$AssertEquals(answer.error.code, "server_error", "with server_error")
	Do $$$AssertEquals(answer.error.message, "PythonException", "and the message PythonException")
}

/// <method>Call</method> never throws: an unknown entry and an input that is not JSON are envelopes.
Method TestCallAnswersAnEnvelopeForAnythingItIsGiven()
{
	Set answer = ##class(Contrast.Engine).Call("no_such_json", "{}")
	Do $$$AssertEquals(answer.ok_" "_answer.error.code_" "_answer.error.message, "0 server_error unknown entry", "an unknown entry")
	Set answer = ##class(Contrast.Engine).Call("plan_json", "not json")
	Do $$$AssertEquals(answer.ok_" "_answer.error.code, "0 server_error", "an input that is not JSON")
	Do $$$AssertTrue($Extract(answer.error.message, 1, 12) = "InputNotJSON", "the engine's message names it: "_answer.error.message)
}

/// The error status: a code and its details survive the throw, <code>AsStatus</code> and
/// <code>AppendStatus</code> unchanged, with a <code>details</code> of 1,000 data errors; a status we did not make
/// reads as <code>server_error</code>; <code>data_error</code> is answered with 422.
Method TestTheErrorStatusCarriesItsCodeAndDetails()
{
	Set errors = []
	For i = 1:1:1000 {
		Do errors.%Push({"code": "invalid_quantity", "table": "lots", "id": ("LOT-"_i), "field": "quantity", "value": "12.5"})
	}
	Set details = {"errors": (errors)}, expected = details.%ToJSON()
	Set sc = ##class(Contrast.Engine).Error("data_error", details, "The input breaks 1000 rule(s) of the data.")
	Do $$$AssertEquals(##class(Contrast.Engine).ErrorCode(sc, .got, .message), "data_error", "the code reads back")
	Do $$$AssertEquals($Select($IsObject(got): got.%ToJSON(), 1: ""), expected, "the 1,000 errors read back byte for byte")
	Do $$$AssertEquals(message, "The input breaks 1000 rule(s) of the data.", "the message reads back")
	Try {
		$$$ThrowStatus(sc)
	} Catch ex {
		Set thrown = ex.AsStatus()
	}
	Do $$$AssertEquals(##class(Contrast.Engine).ErrorCode(thrown, .got), "data_error", "the code survives the throw")
	Do $$$AssertEquals($Select($IsObject(got): got.%ToJSON(), 1: ""), expected, "the details survive the throw")
	Set other = $$$ERROR($$$GeneralError, "another error")
	Set appended = $SYSTEM.Status.AppendStatus(other, sc)
	Do $$$AssertEquals(##class(Contrast.Engine).ErrorCode(appended, .got), "data_error", "the code survives AppendStatus after another error")
	Do $$$AssertEquals($Select($IsObject(got): got.%ToJSON(), 1: ""), expected, "and so do the details")
	Set appended = $SYSTEM.Status.AppendStatus(sc, other)
	Do $$$AssertEquals(##class(Contrast.Engine).ErrorCode(appended, .got), "data_error", "the code survives AppendStatus before another error")
	Set sc = ##class(Contrast.Engine).Error("generation_ended", {"currentGeneration": 2})
	Do $$$AssertEquals(##class(Contrast.Engine).ErrorCode(sc, .got), "generation_ended", "generation_ended reads back")
	Do $$$AssertEquals($Select($IsObject(got): got.currentGeneration, 1: ""), 2, "with the current generation")
	Do $$$AssertEquals(##class(Contrast.Engine).ErrorCode(##class(Contrast.Engine).Error("workspace_busy"), .got), "workspace_busy", "a code with no details")
	Do $$$AssertEquals(got, "", "carries none")
	Do $$$AssertEquals(##class(Contrast.Engine).ErrorCode(other, .got, .message), "server_error", "a status we did not make is server_error")
	Do $$$AssertEquals(got_message, "", "with no details and no message")
	Do $$$AssertEquals(##class(Contrast.Engine).ErrorCode($$$OK), "", "an OK status has no code")
	Do $$$AssertEquals(##class(Contrast.API.Errors).Status("data_error"), 422, "data_error is answered with 422")
	// A message that escapes long is cut until the status holds it, with or without details.
	Set controls = $Translate($Justify("", 1000), " ", $Char(1)), quotes = $Translate($Justify("", 1000), " ", """")
	Set sc = ##class(Contrast.Engine).Error("server_error", , controls)
	Do $$$AssertEquals(##class(Contrast.Engine).ErrorCode(sc, .got, .message), "server_error", "a message of control characters still reads back")
	Do $$$AssertTrue(($Length(message) > 0) && ($Length(message) < 1000) && ($Translate(message, $Char(1)) = ""), "cut, not lost: "_$Length(message)_" characters")
	Set sc = ##class(Contrast.Engine).Error("data_error", details, quotes)
	Do $$$AssertEquals(##class(Contrast.Engine).ErrorCode(sc, .got, .message), "data_error", "long details and a message of quotes read back")
	Do $$$AssertEquals($Select($IsObject(got): got.%ToJSON(), 1: ""), expected, "with every detail")
	Do $$$AssertTrue(($Length(message) > 0) && ($Translate(message, """") = ""), "and the message cut: "_$Length(message)_" characters")
	// Details kept in the process and gone are logged when read.
	Set sc = ##class(Contrast.Engine).Error("data_error", details, "The input breaks 1000 rule(s) of the data.")
	Kill ^||Contrast.ErrorDetails
	Set before = ..Logged("error_details_lost")
	Do $$$AssertEquals(##class(Contrast.Engine).ErrorCode(sc, .got), "data_error", "the code reads back without its kept details")
	Do $$$AssertEquals(got, "", "the details read as none")
	Do $$$AssertEquals(..Logged("error_details_lost"), before + 1, "and the loss is logged")
}

/// <method>Unwrap</method>: <code>ok</code> true gives the result; <code>ok</code> false the code, with every data
/// error copied for <code>data_error</code> and no details for another code.
Method TestUnwrapTurnsAnEnvelopeIntoAStatus()
{
	Set sc = ##class(Contrast.Engine).Unwrap({"ok": true, "result": {"planDigest": "x"}}, .result)
	Do $$$AssertStatusOK(sc, "ok true is OK")
	Do $$$AssertEquals(result.planDigest, "x", "with the result")
	Set errors = [{"code": "invalid_quantity", "table": "lots", "id": "LOT-1", "field": "quantity"}, {"code": "duplicate_id", "table": "orders", "id": "O1", "field": "orderId"}]
	Set sc = ##class(Contrast.Engine).Unwrap({"ok": false, "error": {"code": "data_error", "message": "m", "errors": (errors)}}, .result)
	Do $$$AssertEquals(##class(Contrast.Engine).ErrorCode(sc, .details, .message), "data_error", "a data error")
	Do $$$AssertEquals($Select($IsObject(details): details.errors.%ToJSON(), 1: ""), errors.%ToJSON(), "its errors copied")
	Do $$$AssertEquals(message, "m", "its message kept")
	Set sc = ##class(Contrast.Engine).Unwrap({"ok": false, "error": {"code": "not_found", "message": "PART999"}}, .result)
	Do $$$AssertEquals(##class(Contrast.Engine).ErrorCode(sc, .details), "not_found", "another code")
	Do $$$AssertEquals(details, "", "with no details")
	Do $$$AssertEquals(result, "", "and no result")
}

/// <method>RulesHash</method> is the engine's: the default settings give the snapshot's <code>rulesHash</code>, and
/// a shelf life passed as text gives another, which is why callers pass a number.
Method TestRulesHashIsTheEnginesOwn()
{
	Set settings = ..DefaultSettings()
	Do $$$AssertEquals(##class(Contrast.Engine).RulesHash(settings), ..#SNAPSHOTRULESHASH, "the default settings' rules hash")
	Do settings.%Set("shelfLifeDays", settings.shelfLifeDays, "string")
	Do $$$AssertNotEquals(##class(Contrast.Engine).RulesHash(settings), ..#SNAPSHOTRULESHASH, "a shelf life as text gives another")
}

/// The input document of the instance's tables passes the engine's reading and gives the snapshot's
/// <code>inputsHash</code>, with no NULL written as "" and a catalogue of names; its length is reported against the
/// long string limit.
Method TestBuildInputGivesTheSnapshotsDocument()
{
	If '..MakeBase() Quit
	Set started = $ZHorolog
	Set input = ##class(Contrast.Engine).BuildInput("base", 1, "full")
	Set ms = ##class(Contrast.Engine).Milliseconds(started)
	Set limit = $SYSTEM.SYS.MaxLocalLength()
	Do $$$LogMessage("input: "_$Length(input)_" characters of the long string limit "_limit_"; built in "_ms_" ms")
	Do $$$AssertTrue($Length(input) < limit, "the input fits a string")
	Set answer = ##class(Contrast.Engine).Call("plan_json", input)
	Do $$$AssertEquals(answer.ok, 1, "the engine reads it: "_$Select(answer.ok: "", 1: answer.error.%ToJSON()))
	If 'answer.ok Quit
	Do $$$AssertEquals(answer.result.inputsHash, ..#SNAPSHOTINPUTSHASH, "the snapshot's inputsHash")
	Do $$$AssertEquals(answer.result.rulesHash, ..#SNAPSHOTRULESHASH, "the snapshot's rulesHash")
	Do $$$AssertTrue((input '[ ":"""",") && (input '[ ":""""}"), "no value is an empty string")
	Set document = ##class(%DynamicObject).%FromJSON(input)
	Do $$$AssertEquals(document.catalogue.customers.%Size(), ..Count("SELECT COUNT(*) FROM SC_Data.Customer WHERE name IS NOT NULL"), "a name for every customer")
	Do $$$AssertEquals(document.catalogue.suppliers.%Size(), ..Count("SELECT COUNT(*) FROM SC_Data.Supplier WHERE name IS NOT NULL"), "a name for every supplier")
	Do $$$AssertEquals(document.catalogue.baskets.%Size() + document.catalogue.parts.%Size(), ..Count("SELECT COUNT(*) FROM SC_Data.Product WHERE name IS NOT NULL AND type IN ('Product', 'Part')"), "a name for every basket and part")
	Do $$$AssertTrue(document.catalogue.parts.%IsDefined(..Part()), "the shortage's part is named")
	Do $$$AssertEquals(document.orders.%Size(), ..Count("SELECT COUNT(*) FROM SC_Data.SalesOrder WHERE orderStatus IN ('Open', 'PartialShip')"), "every open order")
	Do $$$AssertEquals(document.lots.%Size(), ..Count("SELECT COUNT(*) FROM SC_Data.ProductInventory"), "every lot")
	Do $$$AssertEquals(document.inbound.%Size() + document.deliveries.%Size(), ..Count("SELECT COUNT(*) FROM SC_Data.SupplyShipment"), "every supply shipment")
}

/// The input of one part holds no order and only that part's lots and inbound lines.
Method TestThePartScopeGivesThatPartsLots()
{
	If '..MakeBase() Quit
	Set part = ..Part()
	Set document = ##class(%DynamicObject).%FromJSON(##class(Contrast.Engine).BuildInput("base", 1, part))
	Do $$$AssertEquals(document.orders.%Size() + document.orderLines.%Size() + document.shipmentLines.%Size(), 0, "no order, line or shipment line")
	Do $$$AssertEquals(document.lots.%Size(), ..Count("SELECT COUNT(*) FROM SC_Data.ProductInventory WHERE productId = ?", part), "every lot of "_part)
	Set others = 0, iter = document.lots.%GetIterator()
	While iter.%GetNext(.key, .lot) {
		If lot.partId '= part Set others = others + 1
	}
	Do $$$AssertEquals(others, 0, "and no lot of another part")
	Set others = 0, empty = 0, iter = document.inbound.%GetIterator()
	While iter.%GetNext(.key, .shipment) {
		If shipment.lines.%Size() = 0 Set empty = empty + 1
		Set lines = shipment.lines.%GetIterator()
		While lines.%GetNext(.k, .line) {
			If line.partId '= part Set others = others + 1
		}
	}
	Do $$$AssertTrue(document.inbound.%Size() > 0, "the part has inbound shipments")
	Do $$$AssertEquals(others + empty, 0, "each inbound shipment holds lines of the part only")
}

/// <method>Plan</method> gives the snapshot's plan, the engine's time and the input it built; the whole of
/// <method>Plan</method> is timed against its 3.0 s budget.
Method TestPlanGivesTheSnapshotsPlan()
{
	If '..MakeBase() Quit
	Set started = $ZHorolog
	Set sc = ##class(Contrast.Engine).Plan("base", 1, ##class(Contrast.API.Errors).NewCid(), .plan, .durationMs, .input)
	Set ms = ##class(Contrast.Engine).Milliseconds(started)
	If '$$$AssertStatusOK(sc, "Plan succeeds") Quit
	Do $$$AssertEquals(plan.planDigest, ..#SNAPSHOTPLANDIGEST, "the snapshot's planDigest")
	Do $$$AssertEquals(plan.inputsHash, ..#SNAPSHOTINPUTSHASH, "from the snapshot's input")
	Do $$$AssertTrue((durationMs = (durationMs \ 1)) && (durationMs >= 0) && (durationMs <= ms), "durationMs is the engine call's whole milliseconds: "_durationMs)
	Do $$$AssertTrue($Length(input) > 0, "Plan gives the input it built")
	Do $$$LogMessage("Plan: "_ms_" ms in all, of which the engine call "_durationMs_" ms")
}

/// <method>Publish</method> writes the plan: one <code>PlanRun</code> with its counts, a <code>PlanLine</code> per
/// open order, the four <code>BoardFigure</code> rows, the base workspace's <code>LotEligibility</code> rows, the
/// workspace's new plan, one <code>plan_published</code> audit row and the cube marker; its figures and its plan come
/// from one input document. The running worker's cube pass may synchronise the cubes and remove the marker at any
/// moment after the publication, so the test asserts what holds either way: the publication marked the cubes, and
/// the marker is still set or the stock cube already holds every lot row.
Method TestPublishWritesThePlanAndItsFigures()
{
	If '..MakeBase() Quit
	Set extras = ..Extras()
	If '$$$AssertTrue($IsObject(extras), "extras.json is at "_..#REFERENCE) Quit
	Set cid = ##class(Contrast.API.Errors).NewCid()
	Set marks = +$Get(^Contrast.CubeDirtyCount)
	Set started = $ZHorolog
	Set sc = ..PublishOnce(cid, .plan, .planId, .input, .planMs, .publishMs)
	Set allMs = ##class(Contrast.Engine).Milliseconds(started)
	If '$$$AssertStatusOK(sc, "the plan is published") Quit
	Set figures = ##class(Contrast.Engine).Call("figures_json", input).result
	Do $$$LogMessage("Plan and Publish "_allMs_" ms in all (budget 3,000 ms): the engine call "_planMs_" ms, Publish "_publishMs_" ms")
	Do $$$AssertEquals(planId, "pl-1-1", "the first plan's id")

	// PlanRun, with the counts by state of the reference.
	Set all = extras.fridayStatesByDueGroup.all, open = 0, baskets = 0
	For state = "ready", "short", "no_lasting_stock", "released" {
		Set orders(state) = 0, baskets(state) = 0
		If $IsObject(all.%Get(state)) Set orders(state) = all.%Get(state).orders, baskets(state) = all.%Get(state).baskets
		Set open = open + orders(state), baskets = baskets + baskets(state)
	}
	Do $$$AssertEquals(..Count("SELECT COUNT(*) FROM Contrast_Data.PlanRun WHERE workspaceId = 'base'"), 1, "one PlanRun")
	Set rs = ##class(%SQL.Statement).%ExecDirect(, "SELECT openOrders, readyOrders, shortOrders, noLastingStockOrders, releasedOrders, remainingBaskets, readyBaskets, cause, planRevision, workspaceRevision, inputsHash, planDigest, rulesHash, engineVersion, correlationId, durationMs FROM Contrast_Data.PlanRun WHERE workspaceId = 'base'")
	If $$$AssertTrue(rs.%Next(), "the PlanRun reads back") {
		Do $$$AssertEquals(rs.openOrders_" "_rs.readyOrders_" "_rs.shortOrders_" "_rs.noLastingStockOrders_" "_rs.releasedOrders, open_" "_orders("ready")_" "_orders("short")_" "_orders("no_lasting_stock")_" "_orders("released"), "the orders by state")
		Do $$$AssertEquals(rs.remainingBaskets_" "_rs.readyBaskets, baskets_" "_baskets("ready"), "the baskets")
		Do $$$AssertEquals(rs.cause_" "_rs.planRevision_" "_rs.workspaceRevision, "create 1 0", "cause, plan revision and workspace revision")
		Do $$$AssertEquals(rs.inputsHash_" "_rs.planDigest_" "_rs.rulesHash, ..#SNAPSHOTINPUTSHASH_" "_..#SNAPSHOTPLANDIGEST_" "_..#SNAPSHOTRULESHASH, "the snapshot's hashes")
		Do $$$AssertEquals(rs.engineVersion, ##class(Contrast.Engine).Module().version(), "the engine's version")
		Do $$$AssertEquals(rs.correlationId, cid, "the correlation id")
		Do $$$AssertEquals(rs.durationMs, planMs, "the engine's time")
		// Figures and plan from one input: the inputsHash of the figures of that very input text.
		Do $$$AssertEquals(figures.inputsHash, rs.inputsHash, "the figures' input is the plan's")
	}

	// PlanLine: one per order, each as the plan has it; the demonstration order as the reference has it.
	Do $$$AssertEquals(..Count("SELECT COUNT(*) FROM Contrast_Data.PlanLine WHERE workspaceId = 'base' AND planId = 'pl-1-1'"), open, "a PlanLine per open order")
	Set rs = ##class(%SQL.Statement).%ExecDirect(, "SELECT orderId, position, state, dueGroup, remainingBaskets, remainingDemandBaskets, picks, blockers, primaryBlockerPartId, customerId, %ODBCOUT(committedShipDate) AS committed, %ODBCOUT(placedDate) AS placed, %ODBCOUT(shipDateForPlanning) AS planned, %ODBCOUT(boundaryDate) AS boundary, releaseId FROM Contrast_Data.PlanLine WHERE workspaceId = 'base' AND planId = 'pl-1-1'")
	While rs.%Next() {
		Set line(" "_rs.orderId) = $ListBuild(rs.position, rs.state, rs.dueGroup, rs.remainingBaskets, rs.remainingDemandBaskets, rs.picks, rs.blockers, rs.primaryBlockerPartId, rs.customerId, rs.committed, rs.placed, rs.planned, rs.boundary, rs.releaseId)
	}
	For part = "missing", "fields", "picks", "blockers", "dates", "release", "customer" Set differ(part) = 0
	Set iter = plan.orders.%GetIterator()
	While iter.%GetNext(.key, .order) {
		Set row = $Get(line(" "_order.orderId))
		If row = "" Set differ("missing") = differ("missing") + 1 Continue
		Set want = $ListBuild(order.position, order.state, order.dueGroup, order.remainingBaskets, $Select(order.state = "released": 0, 1: order.remainingBaskets))
		If ($List(row, 1, 5) '= want) || ($List(row, 8) '= order.primaryBlocker) Set differ("fields") = differ("fields") + 1
		If $List(row, 6) '= ..Picks(order.picks) Set differ("picks") = differ("picks") + 1
		If $List(row, 7) '= ..Blockers(order.blockers, "partId") Set differ("blockers") = differ("blockers") + 1
		Set want = $ListBuild($Extract(order.committedShipDate, 1, 10), $Extract(order.placedDate, 1, 10), $Extract(order.shipDateForPlanning, 1, 10), $Extract(order.boundary, 1, 10))
		If $List(row, 10, 13) '= want Set differ("dates") = differ("dates") + 1
		If $List(row, 14) '= order.releaseId Set differ("release") = differ("release") + 1
		If $List(row, 9) = "" Set differ("customer") = differ("customer") + 1
	}
	Do $$$AssertEquals(differ("missing"), 0, "every order of the plan has its PlanLine")
	Do $$$AssertEquals(differ("fields"), 0, "each line's position, state, due group, baskets, remaining demand and primary blocker are its order's")
	Do $$$AssertEquals(differ("picks"), 0, "each line's picks are its order's, sorted by part then lot")
	Do $$$AssertEquals(differ("blockers"), 0, "each line's blockers are its order's, sorted by part")
	Do $$$AssertEquals(differ("dates"), 0, "each line's committed, placed, planning and boundary dates are its order's")
	Do $$$AssertEquals(differ("release"), 0, "each line's release is its order's")
	Do $$$AssertEquals(differ("customer"), 0, "each line has its customer")
	Set rs = ##class(%SQL.Statement).%ExecDirect(, "SELECT orderId, position, state, picks FROM Contrast_Data.PlanLine WHERE workspaceId = 'base' AND planId = 'pl-1-1' AND orderId %STARTSWITH '60ac70d4'")
	If $$$AssertTrue(rs.%Next(), "the order 60ac70d4 has a line") {
		Do $$$AssertEquals(rs.position_" "_rs.state, "77 ready", "at position 77, ready")
		Do $$$AssertTrue(##class(%DynamicArray).%FromJSON(rs.picks).%Size() > 0, "with its picks")
		Do $$$AssertNotTrue(rs.%Next(), "and only one order starts so")
	}
	Set demo = extras.demonstrationOrder, row = $Get(line(" "_demo.orderId))
	If $$$AssertTrue(row '= "", "the demonstration order has a line") {
		Do $$$AssertEquals($List(row, 1)_" "_$List(row, 2)_" "_$List(row, 3), demo.position_" "_demo.state_" "_demo.dueGroup, "its position, state and due group")
		Do $$$AssertEquals($List(row, 8), demo.primaryBlocker, "its primary blocker")
		Do $$$AssertEquals($List(row, 9), demo.customerId, "its customer")
		Do $$$AssertEquals($List(row, 4), demo.remainingBaskets, "its remaining baskets")
		Do $$$AssertEquals($List(row, 7), ..Blockers(demo.blockers), "its blockers, sorted by part")
		Do $$$AssertEquals($List(row, 6), "[]", "and no picks")
	}

	// The four board figures.
	Set strip = extras.fridayStrip
	Do $$$AssertEquals(..Count("SELECT COUNT(*) FROM Contrast_Data.BoardFigure WHERE workspaceId = 'base' AND planId = 'pl-1-1'"), 4, "four BoardFigure rows")
	Set rs = ##class(%SQL.Statement).%ExecDirect(, "SELECT figureId, formulaId, numerator, secondNumerator, denominator, value, bySupplier, source, freshness FROM Contrast_Data.BoardFigure WHERE workspaceId = 'base'")
	While rs.%Next() {
		Set figure(rs.figureId) = $ListBuild(rs.formulaId, rs.numerator, rs.secondNumerator, rs.denominator, rs.value, rs.bySupplier, rs.source, rs.freshness)
	}
	Set sot = strip.%Get("supplier_on_time"), supplier = $Get(figure("supplier_on_time"))
	Do $$$AssertEquals($ListToString($List(supplier, 1, 5)_$List(supplier, 7, 8), " ", 1), "supplier_on_time_v1 "_sot.numerator_" "_sot.secondNumerator_" "_sot.denominator_"   ", "supplier_on_time")
	Do ..AssertSupplierList($ListGet(supplier, 6))
	// The stock figure's units, and the same units over every unit on hand, so the tile can say what they are part of.
	Set window = strip.%Get("stock_inside_window").value
	Do $$$AssertEquals($ListToString($Get(figure("stock_inside_window")), " ", 1), "stock_inside_window_v1 "_window_"  "_plan.summary.stock.onHand_" "_window_"   ", "stock_inside_window")
	Do $$$AssertEquals($ListToString($Get(figure("orders_past_committed")), " ", 1), "orders_past_committed_v1    "_strip.%Get("orders_past_committed").value_"   ", "orders_past_committed")
	// Humidity is the weather's own figure, written in the same publication: the hours of the newest damp spell of
	// the source in use (11 once the fixture's replay has run), the source and how fresh its readings are.
	Set source = ##class(Contrast.Weather.Status).SourceInUse(), episodeId = ##class(Contrast.Weather.Episodes).Newest(source)
	Set hours = $Select(episodeId = "": "", 1: ##class(Contrast.Data.ExposureEpisode).KeyIdxOpen(episodeId).hours)
	Set freshness = ##class(Contrast.Weather.Status).Freshness(source, ##class(Contrast.Weather.Readings).Newest(source))
	Do $$$AssertEquals(source, "fixture", "the weather source in use is the fixture, the default")
	Do $$$AssertEquals($ListToString($Get(figure("humidity")), " ", 1), "humidity_v1    "_hours_"  "_source_" "_freshness, "humidity: the newest damp spell's hours, the source and how fresh its readings are")
	Do $$$LogMessage("humidity as stored: "_$Select(hours = "": "no damp spell", 1: hours_" hours")_", "_source_", "_freshness)

	// LotEligibility, rewritten for base from the figures of the same input.
	Set stock = plan.summary.stock
	Do $$$AssertEquals(..Count("SELECT COUNT(*) FROM Contrast_Data.LotEligibility WHERE workspaceId = 'base' AND planId = 'pl-1-1'"), stock.lots, "a LotEligibility row per lot")
	Do $$$AssertEquals(..Count("SELECT COUNT(*) FROM Contrast_Data.LotEligibility WHERE workspaceId = 'base' AND band = 'inside_window'"), strip.%Get("stock_inside_window").lots, "the lots inside the window")
	// The snapshot holds 8 expired lots and one lot of quantity 0.
	Do $$$AssertEquals(..Count("SELECT COUNT(*) FROM Contrast_Data.LotEligibility WHERE workspaceId = 'base' AND band = 'expired'"), 8, "the expired lots")
	Do $$$AssertEquals(..Count("SELECT COUNT(*) FROM Contrast_Data.LotEligibility WHERE workspaceId = 'base' AND quantity = 0"), 1, "one lot of quantity 0")
	Do $$$AssertEquals(..Count("SELECT COUNT(*) FROM Contrast_Data.LotEligibility WHERE workspaceId = 'base' AND band NOT IN ('expired', 'inside_window', 'eligible')"), 0, "every other lot eligible")
	For band = "expired", "inside_window", "eligible" {
		Set units(band) = ..Count("SELECT SUM(quantity) FROM Contrast_Data.LotEligibility WHERE workspaceId = 'base' AND band = ?", band)
	}
	Do $$$AssertEquals(units("expired")_" "_units("inside_window")_" "_units("eligible"), stock.expired_" "_stock.insideWindow_" "_stock.eligible, "the units per band are the plan's stock")
	Do $$$AssertEquals(units("inside_window"), strip.%Get("stock_inside_window").value, "the units inside the window are the reference's")
	Do $$$AssertEquals(units("expired") + units("inside_window") + units("eligible"), stock.onHand, "the units on hand are every band's units, the stock figure's whole")
	Do $$$AssertEquals(..Count("SELECT COUNT(*) FROM Contrast_Data.LotEligibility WHERE workspaceId = 'base' AND %ODBCOUT(windowDate) = ?", stock.boundaryDate), stock.lots, "the window date is the boundary date")
	// Each row is its lot of the figures; on Friday's base no unit of a lot is held, so all of it is free.
	Set iter = figures.lots.%GetIterator()
	While iter.%GetNext(.key, .lot) {
		Set want(" "_lot.lotId) = lot.partId_"|"_lot.band_"|"_lot.quantity_"|"_lot.freeQuantity_"|"_lot.expiry
	}
	Set missing = 0, other = 0, held = 0, rows = 0
	Set rs = ##class(%SQL.Statement).%ExecDirect(, "SELECT lotId, partId, band, quantity, freeQuantity, expiry FROM Contrast_Data.LotEligibility WHERE workspaceId = 'base'")
	While rs.%Next() {
		Set rows = rows + 1, lot = $Get(want(" "_rs.lotId))
		If lot = "" Set missing = missing + 1 Continue
		If (rs.partId_"|"_rs.band_"|"_rs.quantity_"|"_rs.freeQuantity_"|"_rs.expiry) '= lot Set other = other + 1
		If rs.freeQuantity '= rs.quantity Set held = held + 1
	}
	Do $$$AssertEquals(rows_" "_missing, figures.lots.%Size()_" 0", "a row for every lot of the figures, and no other")
	Do $$$AssertEquals(other, 0, "each row's part, band, quantity, free quantity and expiry are its lot's")
	Do $$$AssertEquals(held, 0, "every lot's free quantity is its quantity")
	Set rs = ##class(%SQL.Statement).%ExecDirect(, "SELECT lotId FROM Contrast_Data.LotEligibility WHERE workspaceId = 'base' AND quantity = 0")
	Do $$$AssertTrue(rs.%Next() && ($ZConvert($Extract(rs.lotId, 1, 8), "L") = "3a96c0df"), "the lot of quantity 0 is 3a96c0df")

	// The workspace, the audit row and the cube marker.
	Set rs = ##class(%SQL.Statement).%ExecDirect(, "SELECT planRevision, currentPlanId FROM Contrast_Data.Workspace WHERE id = 'base'")
	Do rs.%Next()
	Do $$$AssertEquals(rs.planRevision_" "_rs.currentPlanId, "1 pl-1-1", "the workspace's plan revision and current plan")
	Set rs = ##class(%SQL.Statement).%ExecDirect(, "SELECT id, seq, actor, objectType, objectId, detail, correlationId FROM Contrast_Data.AuditEvent WHERE workspaceId = 'base' AND type = 'plan_published'")
	If $$$AssertTrue(rs.%Next(), "a plan_published audit row") {
		Do $$$AssertEquals(rs.id, "au-1-"_rs.seq, "its id from its seq")
		Do $$$AssertEquals(rs.actor_" "_rs.objectType_" "_rs.objectId_" "_rs.correlationId, "system plan pl-1-1 "_cid, "actor, object and correlation id")
		Set want = "{""cause"":""create"",""planDigest"":"""_..#SNAPSHOTPLANDIGEST_""",""planRevision"":1}"
		Do $$$AssertEquals(rs.detail, want, "its detail, as canonical JSON")
		Do $$$AssertNotTrue(rs.%Next(), "only one")
	}
	Set mark = $Get(^Contrast.CubeDirty)
	Do $$$AssertTrue(+$Get(^Contrast.CubeDirtyCount) > marks, "the publication marked the cubes")
	If mark '= "" {
		Do $$$AssertTrue(+$Piece(mark, " ", *) > marks, "the cube marker is set, by the publication or a later change")
	} Else {
		Do $$$AssertEquals(##class(%DeepSee.Utils).%GetCubeFactCount("ContrastLotEligibility"), ..Count("SELECT COUNT(*) FROM Contrast_Data.LotEligibility"), "the cube pass removed the marker, and the stock cube holds every lot row")
	}
}

/// A refresh whose plan is equal writes nothing and gives no plan id; a publication that is not a refresh of an
/// equal plan writes the next plan and rewrites the figures and the lot rows.
Method TestAnEqualRefreshWritesNothing()
{
	If '..MakeBase() Quit
	Set sc = ..PublishOnce(##class(Contrast.API.Errors).NewCid(), .plan, .planId)
	If '$$$AssertStatusOK(sc, "the first plan is published") Quit
	Set sc = ..PublishOnce(##class(Contrast.API.Errors).NewCid(), .plan, .planId, , , , 1, "refresh")
	Do $$$AssertStatusOK(sc, "an equal refresh succeeds")
	Do $$$AssertEquals(planId, "", "with no plan id")
	Do $$$AssertEquals(..Count("SELECT COUNT(*) FROM Contrast_Data.PlanRun WHERE workspaceId = 'base'"), 1, "and no second PlanRun")
	Do $$$AssertEquals(..Count("SELECT COUNT(*) FROM Contrast_Data.AuditEvent WHERE workspaceId = 'base' AND type = 'plan_published'"), 1, "and no second audit row")
	Set sc = ..PublishOnce(##class(Contrast.API.Errors).NewCid(), .plan, .planId, , , , 0, "refresh")
	Do $$$AssertStatusOK(sc, "an equal plan published without skipEqual")
	Do $$$AssertEquals(planId, "pl-1-2", "is the next plan")
	Do $$$AssertEquals(..Count("SELECT COUNT(*) FROM Contrast_Data.PlanRun WHERE workspaceId = 'base'"), 2, "two PlanRun rows")
	Do $$$AssertEquals(..Count("SELECT COUNT(*) FROM Contrast_Data.BoardFigure WHERE workspaceId = 'base' AND planId = 'pl-1-2'"), 4, "the four figures rewritten for it")
	Do $$$AssertEquals(..Count("SELECT COUNT(*) FROM Contrast_Data.LotEligibility WHERE workspaceId = 'base' AND planId <> 'pl-1-2'"), 0, "the lot rows rewritten whole")
}

/// A publication given an input text other than the one its plan came from is refused with
/// <code>server_error</code> and writes nothing.
Method TestPublishRefusesFiguresFromAnotherInput()
{
	If '..MakeBase() Quit
	If '$$$AssertTrue(##class(Contrast.Workspace).Lock("base"), "the lock is granted") Quit
	TStart
	Set cid = ##class(Contrast.API.Errors).NewCid()
	Set sc = ##class(Contrast.Engine).Plan("base", 1, cid, .plan, .durationMs, .input)
	If '$$$AssertStatusOK(sc, "the plan is made") Quit
	Set document = ##class(%DynamicObject).%FromJSON(input)
	Do document.lots.%Remove(0)
	Set sc = ##class(Contrast.Engine).Publish(plan, "base", 1, cid, 0, .planId, durationMs, document.%ToJSON(), "create")
	Do $$$AssertEquals(##class(Contrast.Engine).ErrorCode(sc), "server_error", "another input is refused with server_error")
	Do $$$AssertEquals(planId, "", "no plan id")
	Do $$$AssertEquals($TLevel, 1, "the caller's transaction is left as it was")
	Do $$$AssertEquals(..Written(), 0, "nothing written")
}

/// A plan whose rules hash is not the workspace's is refused with <code>server_error</code> and writes nothing,
/// whether the plan or the workspace row is the one that changed.
Method TestPublishRefusesAPlanOfOtherRules()
{
	If '..MakeBase() Quit
	If '$$$AssertTrue(##class(Contrast.Workspace).Lock("base"), "the lock is granted") Quit
	TStart
	Set cid = ##class(Contrast.API.Errors).NewCid()
	Set sc = ##class(Contrast.Engine).Plan("base", 1, cid, .plan, .durationMs, .input)
	If '$$$AssertStatusOK(sc, "the plan is made") Quit
	Set rulesHash = plan.rulesHash
	Set plan.rulesHash = $Translate($Justify("", 64), " ", "0")
	Set sc = ##class(Contrast.Engine).Publish(plan, "base", 1, cid, 0, .planId, durationMs, input, "create")
	Do $$$AssertEquals(##class(Contrast.Engine).ErrorCode(sc, , .message), "server_error", "a plan of other rules is refused with server_error")
	Do $$$AssertTrue(message [ "rules hash", "for its rules hash: "_message)
	Do $$$AssertEquals(planId_" "_$TLevel, " 1", "no plan id, and the caller's transaction is left as it was")
	Do $$$AssertEquals(..Written(), 0, "nothing written")
	Set plan.rulesHash = rulesHash
	&sql(UPDATE Contrast_Data.Workspace SET rulesHash = 'contrast-test-other-rules' WHERE id = 'base')
	If '$$$AssertEquals(SQLCODE, 0, "the workspace row's rules hash is changed for the test") Quit
	Set sc = ##class(Contrast.Engine).Publish(plan, "base", 1, cid, 0, .planId, durationMs, input, "create")
	Do $$$AssertEquals(##class(Contrast.Engine).ErrorCode(sc, , .message), "server_error", "the plan is refused when the row's rules hash changed")
	Do $$$AssertTrue(message [ "rules hash", "for its rules hash: "_message)
	Do $$$AssertEquals(planId_" "_$TLevel, " 1", "no plan id, and the caller's transaction is left as it was")
	Do $$$AssertEquals(..Written(), 0, "nothing written")
}

/// A released order's line keeps its remaining baskets and has no remaining demand; the other lines' remaining
/// demand is their remaining baskets.
Method TestAReleasedLineHasNoRemainingDemand()
{
	If '..MakeBase() Quit
	If '$$$AssertTrue(##class(Contrast.Workspace).Lock("base"), "the lock is granted") Quit
	TStart
	Set cid = ##class(Contrast.API.Errors).NewCid()
	Set sc = ##class(Contrast.Engine).Plan("base", 1, cid, .plan, .durationMs, .input)
	If '$$$AssertStatusOK(sc, "the plan is made") Quit
	Set chosen = "", iter = plan.orders.%GetIterator()
	While iter.%GetNext(.key, .order) {
		If (order.state = "ready") && (order.remainingBaskets > 0) Set chosen = order Quit
	}
	If '$$$AssertTrue($IsObject(chosen), "the plan has a ready order with baskets to ship") Quit
	Set chosen.state = "released"
	Set sc = ##class(Contrast.Engine).Publish(plan, "base", 1, cid, 0, .planId, durationMs, input, "create")
	If '$$$AssertStatusOK(sc, "the plan with one released order is published") Quit
	Set rs = ##class(%SQL.Statement).%ExecDirect(, "SELECT state, remainingBaskets, remainingDemandBaskets FROM Contrast_Data.PlanLine WHERE workspaceId = 'base' AND planId = ? AND orderId = ?", planId, chosen.orderId)
	If $$$AssertTrue(rs.%Next(), "the released order has a line") {
		Do $$$AssertEquals(rs.state_" "_rs.remainingBaskets_" "_rs.remainingDemandBaskets, "released "_chosen.remainingBaskets_" 0", "released, its baskets kept, no remaining demand")
	}
	Do $$$AssertEquals(..Count("SELECT COUNT(*) FROM Contrast_Data.PlanLine WHERE workspaceId = 'base' AND planId = ? AND state <> 'released' AND remainingDemandBaskets <> remainingBaskets", planId), 0, "every other line's remaining demand is its baskets")
}

/// No error leaves a row: a failure after rows were written rolls back to the caller's level, and the refusals
/// outside a transaction or the lock write nothing.
Method TestNoErrorLeavesARow()
{
	If '..MakeBase() Quit
	Set cid = ##class(Contrast.API.Errors).NewCid()
	Set sc = ##class(Contrast.Engine).Plan("base", 1, cid, .plan, .durationMs, .input)
	If '$$$AssertStatusOK(sc, "the plan is made") Quit
	Set sc = ##class(Contrast.Engine).Publish(plan, "base", 1, cid, 0, .planId, durationMs, input, "create")
	Do $$$AssertEquals(##class(Contrast.Engine).ErrorCode(sc), "server_error", "refused outside a transaction")
	TStart
	Set sc = ##class(Contrast.Engine).Publish(plan, "base", 1, cid, 0, .planId, durationMs, input, "create")
	Do $$$AssertEquals(##class(Contrast.Engine).ErrorCode(sc), "server_error", "refused without the workspace lock")
	If '$$$AssertTrue(##class(Contrast.Workspace).Lock("base"), "the lock is granted") Quit
	// The last order of the plan names an order the product does not hold, so its line has no customer and is
	// refused after every earlier row of the publication was written.
	Set last = plan.orders.%Get(plan.orders.%Size() - 1)
	Set last.orderId = "CONTRAST-TEST-NO-SUCH-ORDER"
	Set sc = ##class(Contrast.Engine).Publish(plan, "base", 1, cid, 0, .planId, durationMs, input, "create")
	Do $$$AssertNotTrue($$$ISOK(sc), "a line that cannot be written fails the publication")
	Do $$$AssertEquals($TLevel, 1, "back at the caller's level")
	Do $$$AssertEquals(..Written(), 0, "and nothing of it is left")
	Set sc = ##class(Contrast.Engine).Plan("base", 1, cid, .plan, .durationMs, .input)
	Set sc = ##class(Contrast.Engine).Publish(plan, "base", 1, cid, 0, .planId, durationMs, input, "no_cause")
	Do $$$AssertNotTrue($$$ISOK(sc), "an unknown cause fails the publication")
	Do $$$AssertEquals(..Written(), 0, "and nothing of it is left")
	Set sc = ##class(Contrast.Engine).Publish(plan, "base", 2, cid, 0, .planId, durationMs, input, "create")
	Do $$$AssertEquals(##class(Contrast.Engine).ErrorCode(sc, .details), "generation_ended", "another generation is generation_ended")
	Do $$$AssertEquals($Select($IsObject(details): details.currentGeneration, 1: ""), 1, "with the current generation")
}

/// A lot of quantity 12.5 makes <method>Plan</method> a <code>data_error</code> whose details carry every error
/// the engine gave, answered with 422.
Method TestADecimalQuantityIsADataError()
{
	If '..MakeBase() Quit
	TStart
	&sql(INSERT INTO SC_Data.ProductInventory (uid, productId, quantity, expirationDate, siteLocationId, quantityUom) SELECT TOP 1 'CONTRAST-TEST-DECIMAL-LOT', productId, 12.5, expirationDate, siteLocationId, quantityUom FROM SC_Data.ProductInventory)
	If '$$$AssertEquals(SQLCODE, 0, "a lot of quantity 12.5 is added for the test") Quit
	Set sc = ##class(Contrast.Engine).Plan("base", 1, ##class(Contrast.API.Errors).NewCid(), .plan, .durationMs, .input)
	Do $$$AssertEquals(##class(Contrast.Engine).ErrorCode(sc, .details), "data_error", "Plan gives data_error")
	Set answer = ##class(Contrast.Engine).Call("plan_json", input)
	Do $$$AssertEquals($Select($IsObject(details): details.errors.%ToJSON(), 1: ""), answer.error.errors.%ToJSON(), "with every error of the engine copied")
	Set found = 0, iter = answer.error.errors.%GetIterator()
	While iter.%GetNext(.key, .item) {
		If item.id = "CONTRAST-TEST-DECIMAL-LOT" Set found = 1
	}
	Do $$$AssertTrue(found, "one of them names the lot")
	Do $$$AssertEquals(plan, "", "and no plan")
	Do $$$AssertEquals(##class(Contrast.API.Errors).Status("data_error"), 422, "answered with 422")
	TRollback
	Do $$$AssertEquals(..Count("SELECT COUNT(*) FROM SC_Data.ProductInventory WHERE uid = 'CONTRAST-TEST-DECIMAL-LOT'"), 0, "the test's lot is gone")
}

/// A base lot with no expiry is published as a <code>LotEligibility</code> row of band <code>no_expiry</code> with an
/// empty expiry.
Method TestABaseLotWithNoExpiryIsPublished()
{
	If '..MakeBase() Quit
	If '$$$AssertTrue(##class(Contrast.Workspace).Lock("base"), "the lock is granted") Quit
	TStart
	&sql(INSERT INTO SC_Data.ProductInventory (uid, productId, quantity, expirationDate, siteLocationId, quantityUom) SELECT TOP 1 'CONTRAST-TEST-NO-EXPIRY-LOT', productId, 5, NULL, siteLocationId, quantityUom FROM SC_Data.ProductInventory)
	If '$$$AssertEquals(SQLCODE, 0, "a lot with no expiry is added for the test") { Do ..Undo() Quit }
	Set cid = ##class(Contrast.API.Errors).NewCid()
	Set sc = ##class(Contrast.Engine).Plan("base", 1, cid, .plan, .durationMs, .input)
	If '$$$AssertStatusOK(sc, "the plan is made") { Do ..Undo() Quit }
	Set sc = ##class(Contrast.Engine).Publish(plan, "base", 1, cid, 0, .planId, durationMs, input, "create")
	If '$$$AssertStatusOK(sc, "the publication takes a lot with no expiry") { Do ..Undo() Quit }
	Do $$$AssertEquals(planId, "pl-1-1", "the first plan's id")
	Set rs = ##class(%SQL.Statement).%ExecDirect(, "SELECT band, expiry, quantity, freeQuantity, planId FROM Contrast_Data.LotEligibility WHERE workspaceId = 'base' AND lotId = 'CONTRAST-TEST-NO-EXPIRY-LOT'")
	If $$$AssertTrue(rs.%Next(), "the lot has its LotEligibility row") {
		Do $$$AssertEquals(rs.band, "no_expiry", "in band no_expiry")
		Do $$$AssertEquals(rs.expiry, "", "with no expiry")
		Do $$$AssertEquals(rs.quantity_" "_rs.freeQuantity_" "_rs.planId, "5 5 pl-1-1", "its quantity, free quantity and plan")
		Do $$$AssertNotTrue(rs.%Next(), "only one")
	}
}

/// <method>Publish</method> stores the figures' <code>runOut</code> whole on the plan's <code>PlanRun</code> row, in its
/// transaction: the candy canes run out where the reference says, by key.
Method TestPublishStoresTheRunOut()
{
	If '..MakeBase() Quit
	Set extras = ..Extras()
	If '$$$AssertTrue($IsObject(extras), "extras.json is at "_..#REFERENCE) Quit
	Set sc = ..PublishOnce(##class(Contrast.API.Errors).NewCid(), .plan, .planId, .input)
	If '$$$AssertStatusOK(sc, "the plan is published") Quit
	Set figures = ##class(Contrast.Engine).Call("figures_json", input).result
	Set rs = ##class(%SQL.Statement).%ExecDirect(, "SELECT runOut FROM Contrast_Data.PlanRun WHERE workspaceId = 'base' AND id = ?", planId)
	If '$$$AssertTrue(rs.%Next(), "the plan run row") Quit
	Set stored = rs.runOut
	Do $$$AssertEquals(stored, figures.runOut.%ToJSON(), "runOut is stored whole, as the figures of the same input give it")
	Set want = extras.caneRunOut, found = 0
	Set iter = ##class(%DynamicArray).%FromJSON(stored).%GetIterator()
	While iter.%GetNext(.key, .part) {
		Do $$$AssertEquals(part.%Size(), 4, part.partId_" has the four stored fields")
		If part.partId '= want.partId Continue
		Set found = 1
		For field = "runOutPosition", "runOutOrderId", "usableUnits" {
			Do $$$AssertEquals(part.%Get(field), want.%Get(field), want.partId_" "_field_" is the reference's")
		}
	}
	Do $$$AssertTrue(found, want.partId_" is among the stored run-out positions")
	Set sc = ..PublishOnce(##class(Contrast.API.Errors).NewCid(), , .second, , , , 0, "refresh")
	If '$$$AssertStatusOK(sc, "a second publication") Quit
	Set rs = ##class(%SQL.Statement).%ExecDirect(, "SELECT COUNT(*) FROM Contrast_Data.PlanRun WHERE workspaceId = 'base' AND runOut = ?", stored)
	Do $$$AssertEquals($Select(rs.%Next(): rs.%GetData(1), 1: 0), 2, "and each plan run row holds its own")
}

/// On an instance in F1's state, the supplier figure of <code>base</code>'s current plan holds the strip's figures and
/// stores the snapshot's list "Late deliveries by supplier" (<method>AssertSupplierList</method>).
Method TestTheSupplierListIsStoredOnF1()
{
	If '..OnF1(.planId) Quit
	Set rs = ##class(%SQL.Statement).%ExecDirect(, "SELECT planId, numerator, secondNumerator, denominator, bySupplier FROM Contrast_Data.BoardFigure WHERE workspaceId = 'base' AND figureId = 'supplier_on_time'")
	If '$$$AssertTrue(rs.%Next(), "base has its supplier figure") Quit
	Set sot = ..Extras().fridayStrip.%Get("supplier_on_time")
	Do $$$AssertEquals(rs.planId_" "_rs.numerator_" "_rs.secondNumerator_" "_rs.denominator, planId_" "_sot.numerator_" "_sot.secondNumerator_" "_sot.denominator, "of the current plan, with the strip's figures")
	Do ..AssertSupplierList(rs.bySupplier)
}

/// On an instance in F1's state, a publication of <code>base</code> made after the weather's fixture replay stores
/// the humidity figure as the weather gives it: 11 hours, <code>fixture</code>, <code>replay</code>; and the supplier
/// list as the current plan stores it. The first plan of F1 is published before the weather's first pass, so when
/// none has run yet the test makes that pass itself, the same replay the production item makes (a pass never runs
/// inside a transaction); the publication is made in a transaction that it rolls back, so the instance keeps its
/// current plan and figures.
Method TestHumidityIsTheWeathersOnF1()
{
	If '..OnF1(.planId) Quit
	Set rs = ##class(%SQL.Statement).%ExecDirect(, "SELECT bySupplier FROM Contrast_Data.BoardFigure WHERE workspaceId = 'base' AND figureId = 'supplier_on_time'")
	Set list = $Select(rs.%Next(): rs.bySupplier, 1: "")
	Set cid = ##class(Contrast.API.Errors).NewCid()
	If ##class(Contrast.Weather.Episodes).Newest("fixture") = "" {
		If '$$$AssertStatusOK(##class(Contrast.Weather.Service).Pass(##class(Contrast.Weather.Service).#WAITSECONDS, cid, .detail), "the fixture's replay") Quit
	}
	If '$$$AssertTrue(##class(Contrast.Workspace).Lock("base"), "the lock is granted") Quit
	TStart
	Set sc = ##class(Contrast.Engine).Plan("base", 1, cid, .plan, .durationMs, .input)
	If '$$$AssertStatusOK(sc, "the plan is made") { Do ..Undo() Quit }
	Set sc = ##class(Contrast.Engine).Publish(plan, "base", 1, cid, 0, .newId, durationMs, input, "refresh")
	If '$$$AssertStatusOK(sc, "the plan is published again") { Do ..Undo() Quit }
	Set rs = ##class(%SQL.Statement).%ExecDirect(, "SELECT figureId, planId, value, source, freshness, bySupplier FROM Contrast_Data.BoardFigure WHERE workspaceId = 'base'")
	While rs.%Next() {
		Set figure(rs.figureId) = $ListBuild(rs.planId, rs.value, rs.source, rs.freshness, rs.bySupplier)
	}
	Do $$$AssertEquals($ListToString($List($Get(figure("humidity")), 1, 4), " ", 1), newId_" 11 fixture replay", "humidity: the damp spell's 11 hours, from the fixture's replay")
	Do $$$AssertEquals($ListGet($Get(figure("supplier_on_time")), 5), list, "the supplier list as the current plan stores it")
	Do ..Undo()
	Set rs = ##class(%SQL.Statement).%ExecDirect(, "SELECT planId FROM Contrast_Data.BoardFigure WHERE workspaceId = 'base' AND figureId = 'humidity'")
	Do $$$AssertEquals($Select(rs.%Next(): rs.planId, 1: ""), planId, "and the instance is left with its current plan's figures")
}

/// A list of 40 suppliers, each id as long as the engine accepts and each name as long as the product allows, is
/// stored whole with the publication: ranked by the exact share late against the promised date, equal shares by
/// supplier id, whatever order the figures give the suppliers in, and with no row for a supplier with no delivered
/// shipment. The figures' supplier records are <method>FortySuppliers</method> (<method>MakeVariant</method>
/// <code>suppliers</code>); the names are in the catalogue of the input the publication is given, which the inputs
/// hash leaves out.
Method TestFortySuppliersFit()
{
	If '..MakeBase() Quit
	If '$$$AssertStatusOK(..MakeVariant("suppliers"), "a wrapper whose figures hold forty suppliers compiles") Quit
	If '$$$AssertTrue(##class(Contrast.Workspace).Lock("base"), "the lock is granted") Quit
	TStart
	Set cid = ##class(Contrast.API.Errors).NewCid()
	Set sc = ##class(Contrast.Engine).Plan("base", 1, cid, .plan, .durationMs, .input)
	If '$$$AssertStatusOK(sc, "the plan is made") { Do ..Undo() Quit }
	Set document = ##class(%DynamicObject).%FromJSON(input), names = document.catalogue.suppliers
	Set records = ..FortySuppliers()
	Set iter = records.suppliers.%GetIterator()
	While iter.%GetNext(.key, .record) {
		Do names.%Set(record.supplierId, ..LongName(record.supplierId), "string")
	}
	Set sc = $ClassMethod(..#VARIANT, "Publish", plan, "base", 1, cid, 0, .planId, durationMs, document.%ToJSON(), "create")
	If '$$$AssertStatusOK(sc, "the publication with forty suppliers") { Do ..Undo() Quit }
	Set rs = ##class(%SQL.Statement).%ExecDirect(, "SELECT bySupplier FROM Contrast_Data.BoardFigure WHERE workspaceId = 'base' AND figureId = 'supplier_on_time' AND planId = ?", planId)
	If '$$$AssertTrue(rs.%Next(), "the supplier figure is written") { Do ..Undo() Quit }
	Set stored = rs.bySupplier, list = ##class(%DynamicObject).%FromJSON(stored)
	Do $$$AssertTrue($Length(stored) > 4000, "the list is stored whole: "_$Length(stored)_" characters")
	Do $$$AssertEquals(list.rows.%Size(), 40, "a row for each of the forty suppliers with a delivered shipment, none for the one with none")
	// The expected order, by a key of the share scaled to whole numbers, independent of the ranking's own method:
	// equal fractions give equal keys and different ones different keys at these denominators.
	Set iter = records.suppliers.%GetIterator()
	While iter.%GetNext(.key, .record) {
		If record.delivered = 0 Continue
		Set order(-((record.delivered - record.onTimeCommitted) * 1000000000000 \ record.delivered), record.supplierId) = record
	}
	Set rank = 0, share = "", wrong = 0
	For {
		Set share = $Order(order(share))
		Quit:share=""
		Set id = ""
		For {
			Set id = $Order(order(share, id), 1, record)
			Quit:id=""
			Set row = list.rows.%Get(rank), rank = rank + 1
			If '$IsObject(row) Set wrong = wrong + 1 Continue
			Set late = record.delivered - record.onTimeCommitted, lateAsked = record.delivered - record.onTimeRequested
			Set want = rank_" "_id_" "_..LongName(id)_" "_record.delivered_" "_late_" "_((2000 * late + record.delivered) \ (2 * record.delivered))_" "_lateAsked_" 0"
			Set got = row.rank_" "_row.supplierId_" "_row.supplierName_" "_row.delivered_" "_row.lateCommitted.numerator_" "_row.lateCommitted.tenths_" "_row.lateRequested.numerator_" "_row.inTransit
			If got '= want Set wrong = wrong + 1 Do $$$LogMessage("rank "_rank_": "_$Extract(got, 1, 60)_" against "_$Extract(want, 1, 60))
		}
	}
	Do $$$AssertEquals(wrong, 0, "every row in its place, with its full id and name, delivered and late counts")
	// The suppliers late 2 of 3 times and 1 of 16 times, in rank order: their tenths are rounded half up, not cut.
	Set up = ""
	For i = 0:1:list.rows.%Size() - 1 {
		Set row = list.rows.%Get(i), k = +$Extract(row.supplierId, 6, 7)
		If ((k - 1) # 10 + 1 = 3) || ((k - 1) # 10 + 1 = 10) Set up = up_" "_row.lateCommitted.tenths
	}
	Do $$$AssertEquals($Extract(up, 2, *), "667 667 667 667 63 63 63 63", "2 of 3 late is 667 tenths and 1 of 16 is 63")
	Set all = records.all, late = all.delivered - all.onTimeCommitted
	Do $$$AssertEquals(list.all.delivered_" "_list.all.lateCommitted.numerator_" "_list.allLateInTen, all.delivered_" "_late_" "_((20 * late + all.delivered) \ (2 * all.delivered)), "all suppliers and its N in 10")
	Do ..Undo()
}

/// Figures with no <code>runOut</code> list stop the publication with <code>server_error</code>, rather than a board
/// with no run-out line: no plan id, and nothing written.
Method TestPublishRefusesFiguresWithNoRunOut()
{
	If '..MakeBase() Quit
	If '$$$AssertStatusOK(..MakeVariant("figures"), "a wrapper whose figures carry no runOut compiles") Quit
	If '$$$AssertTrue(##class(Contrast.Workspace).Lock("base"), "the lock is granted") Quit
	TStart
	Set cid = ##class(Contrast.API.Errors).NewCid()
	Set sc = ##class(Contrast.Engine).Plan("base", 1, cid, .plan, .durationMs, .input)
	If '$$$AssertStatusOK(sc, "the plan is made") { Do ..Undo() Quit }
	Set sc = $ClassMethod(..#VARIANT, "Publish", plan, "base", 1, cid, 0, .planId, durationMs, input, "create")
	Do $$$AssertEquals(##class(Contrast.Engine).ErrorCode(sc, , .message), "server_error", "figures with no runOut are refused with server_error")
	Do $$$AssertEquals(message, "the figures carry no run-out positions", "in one plain sentence")
	Do $$$AssertEquals(planId, "", "no plan id")
	Do $$$AssertEquals($TLevel, 1, "the caller's transaction is left as it was")
	Do $$$AssertEquals(..Written(), 0, "nothing written")
	Do ..Undo()
}

/// <method>Publish</method> gives back the re-review trigger the shortage step records, and writes it into the detail
/// of its <code>plan_published</code> row and of the event that caused the plan, which shares its correlation id:
/// <code>settings_changed</code> for cause <code>settings</code>, <code>receipt_recorded</code> for cause
/// <code>receipt</code>. A publication with no trigger leaves both details as they were. When no event of the cause
/// shares the correlation id, the trigger is on <code>plan_published</code> only and one warning line says so.
Method TestPublishPassesTheTrigger()
{
	If '..MakeBase() Quit
	Set part = ..Part()
	Set sc = ..PublishOnce(##class(Contrast.API.Errors).NewCid())
	If '$$$AssertStatusOK(sc, "the first plan is published") Quit

	// Round 1 settings with a trigger, 2 settings with none, 3 receipt with a trigger, 4 receipt with a trigger and
	// the receipt's event under another correlation id.
	For round = 1:1:4 {
		If round '= 2 {
			// The part's episode as a recorded decision leaves it, with evidence that has changed since.
			&sql(UPDATE Contrast_Data.ShortageEpisode SET state = 'action_outstanding', decisionDigest = '0000000000000000000000000000000000000000000000000000000000000000' WHERE workspaceId = 'base' AND partId = :part)
			If '$$$AssertEquals(SQLCODE_" "_%ROWCOUNT, "0 1", "round "_round_": the episode of "_part_" waits for its action") Quit
		}
		Set cause = $Select(round < 3: "settings", 1: "receipt"), type = $Select(round < 3: "settings_changed", 1: "receipt_recorded")
		Set written = $Select(round < 3: {"before": {}, "after": {}}, 1: {"receiptId": ("rc-test-"_round)})
		If '$$$AssertTrue(##class(Contrast.Workspace).Lock("base"), "the lock is granted") Quit
		TStart
		Set cid = ##class(Contrast.API.Errors).NewCid(), auditCid = $Select(round = 4: ##class(Contrast.API.Errors).NewCid(), 1: cid)
		Set sc = ##class(Contrast.Engine).Audit("base", 1, type, "local", auditCid, $Select(round < 3: "workspace", 1: "receipt"), $Select(round < 3: "base", 1: "rc-test-"_round), written, .causeId)
		If '$$$AssertStatusOK(sc, "round "_round_": the cause's audit row") { Do ..Undo() Quit }
		Set sc = ##class(Contrast.Engine).Plan("base", 1, cid, .plan, .durationMs, .input)
		If '$$$AssertStatusOK(sc, "round "_round_": the plan is made") { Do ..Undo() Quit }
		Set warned = ..Logged("trigger_not_recorded")
		Set sc = ##class(Contrast.Engine).Publish(plan, "base", 1, cid, 0, .planId, durationMs, input, cause, .trigger)
		If '$$$AssertStatusOK(sc, "round "_round_": the plan is published") { Do ..Undo() Quit }
		TCommit
		Do ##class(Contrast.Workspace).Unlock("base")
		Set want = $Select(round = 2: "", 1: "evidence_changed")
		Do $$$AssertEquals(trigger, want, "round "_round_": the trigger Publish gives back")
		Set rs = ##class(%SQL.Statement).%ExecDirect(, "SELECT detail FROM Contrast_Data.AuditEvent WHERE workspaceId = 'base' AND type = 'plan_published' AND objectId = ?", planId)
		Set published = $Select(rs.%Next(): ##class(%DynamicObject).%FromJSON(rs.detail), 1: {})
		Set rs = ##class(%SQL.Statement).%ExecDirect(, "SELECT detail FROM Contrast_Data.AuditEvent WHERE workspaceId = 'base' AND id = ?", causeId)
		Set found = $Select(rs.%Next(): ##class(%DynamicObject).%FromJSON(rs.detail), 1: {})
		If round = 2 {
			Do $$$AssertNotTrue(published.%IsDefined("trigger"), "with no trigger, plan_published has none")
			Do $$$AssertEquals(found.%ToJSON(), "{""after"":{},""before"":{}}", "and settings_changed is as written")
			Continue
		}
		Do $$$AssertEquals(published.trigger, want, "round "_round_": plan_published carries it")
		Do $$$AssertEquals(published.cause_" "_published.planRevision, cause_" "_(round + 1), "round "_round_": beside its cause and revision")
		If round = 4 {
			Do $$$AssertEquals(found.%ToJSON(), "{""receiptId"":""rc-test-4""}", "a receipt event under another correlation id is as written")
			Do $$$AssertEquals(..Logged("trigger_not_recorded") - warned, 1, "and one warning line says the trigger is on plan_published only")
		} Else {
			Do $$$AssertEquals(found.trigger, want, "round "_round_": and so does "_type)
			Set wantJSON = $Select(round = 1: "{""after"":{},""before"":{},""trigger"":""evidence_changed""}", 1: "{""receiptId"":""rc-test-3"",""trigger"":""evidence_changed""}")
			Do $$$AssertEquals(found.%ToJSON(), wantJSON, "round "_round_": still canonical JSON")
			Do $$$AssertEquals(..Logged("trigger_not_recorded") - warned, 0, "round "_round_": with no warning line")
		}
	}
}

/// <method>Bundle</method> for the shortage's part equals the engine's own bundle on the same input text; it stores
/// the effects it computed under the plan, and a second call answers the same bundle from them. Its refusals are
/// the API's error codes.
Method TestBundleIsTheEnginesBundleForTheSameInput()
{
	If '..MakeBase() Quit
	Set sc = ..PublishOnce(##class(Contrast.API.Errors).NewCid(), .plan, .planId)
	If '$$$AssertStatusOK(sc, "the plan is published") Quit
	Set part = ..Part(), context = {"episodeId": ("se-1-"_part_"-1"), "episodeState": "decision_required"}
	Set started = $ZHorolog
	Set bundle = ##class(Contrast.Engine).Bundle("base", 1, "shortage_decision", part, context)
	Set first = ##class(Contrast.Engine).Milliseconds(started)
	Set request = {"kind": "shortage_decision", "subjectId": (part), "context": (context), "effects": []}
	Set answer = ##class(Contrast.Engine).Call("bundle_json", ##class(Contrast.Engine).BuildInput("base", 1, "full"), request.%ToJSON())
	If '$$$AssertEquals(answer.ok, 1, "the engine answers the bundle") Quit
	Do $$$AssertEquals(bundle.%ToJSON(), answer.result.bundle.%ToJSON(), "Bundle is the engine's bundle")
	Set computed = answer.result.computedEffects.%Size(), stored = 0, id = ""
	For {
		Set id = $Order(^Contrast.Effect("base", 1, "pl-1-1", id))
		Quit:id=""
		// The plan's packs, which the instance works out by itself beside the effects, are not an effect.
		If id '= ##class(Contrast.Engine).%GetParameter("PACKSNODE") Set stored = stored + 1
	}
	Do $$$AssertTrue(computed > 0, computed_" effects were computed")
	Do $$$AssertEquals(stored, computed, "each is stored under the plan")
	Set found = ##class(Contrast.Engine).CachedEffects("base", 1, "pl-1-1", ##class(Contrast.Engine).PartShipments(part)).%Size()
	Do $$$AssertEquals(found, computed, "and found again among the part's shipments, so the next call computes none")
	Set started = $ZHorolog
	Set again = ##class(Contrast.Engine).Bundle("base", 1, "shortage_decision", part, context)
	Set second = ##class(Contrast.Engine).Milliseconds(started)
	Do $$$AssertEquals(again.%ToJSON(), bundle.%ToJSON(), "the bundle from the cache is the same")
	Do $$$LogMessage("Bundle: "_first_" ms with "_computed_" effects computed (budget "_(1000 + (1000 * computed))_" ms), "_second_" ms with every effect cached (budget 1,000 ms)")
	Do $$$AssertEquals(..Thrown("base", 2, "shortage_decision", part, context, .details), "generation_ended", "another generation is generation_ended")
	Do $$$AssertEquals($Select($IsObject(details): details.currentGeneration, 1: ""), 1, "with the current generation")
	Do $$$AssertEquals(..Thrown("contrast-test-none", 1, "shortage_decision", part, context), "not_found", "a workspace with no row is not_found")
	Set unnamed = {"episodeId": null, "episodeState": null}
	Do $$$AssertEquals(..Thrown("base", 1, "shortage_decision", part, unnamed), "server_error", "a request the engine refuses is our fault: server_error")
	Do $$$AssertEquals(..Thrown("base", 1, "shortage_decision", "CONTRAST-TEST-NO-PART", context), "not_found", "a part that is not short is not_found")
}

/// The audit method writes one row with the next <code>seq</code> and canonical detail, and refuses outside a
/// transaction or the lock, without a correlation id, or with a type, actor or object type off its list.
Method TestTheAuditMethodWritesOneRowOrRefuses()
{
	If '..MakeBase() Quit
	Set cid = ##class(Contrast.API.Errors).NewCid()
	Do $$$AssertNotTrue($$$ISOK(##class(Contrast.Engine).Audit("base", 1, "plan_published", "system", cid)), "refused outside a transaction")
	TStart
	Do $$$AssertNotTrue($$$ISOK(##class(Contrast.Engine).Audit("base", 1, "plan_published", "system", cid)), "refused without the lock")
	If '$$$AssertTrue(##class(Contrast.Workspace).Lock("base"), "the lock is granted") Quit
	Do $$$AssertNotTrue($$$ISOK(##class(Contrast.Engine).Audit("base", 1, "plan_published", "system", "")), "refused with no correlation id")
	Do $$$AssertNotTrue($$$ISOK(##class(Contrast.Engine).Audit("base", 1, "no_such_type", "system", cid)), "refused with an unknown type")
	Do $$$AssertNotTrue($$$ISOK(##class(Contrast.Engine).Audit("base", 1, "plan_published", "nobody", cid)), "refused with an unknown actor")
	Do $$$AssertNotTrue($$$ISOK(##class(Contrast.Engine).Audit("base", 1, "plan_published", "system", cid, "no_such_object")), "refused with an unknown object type")
	Do $$$AssertEquals(..Count("SELECT COUNT(*) FROM Contrast_Data.AuditEvent WHERE workspaceId = 'base'"), 0, "no row written by a refusal")
	Set sc = ##class(Contrast.Engine).Audit("base", 1, "import_completed", "system", cid, "", "", {"stage": "data", "a": 1}, .first)
	Do $$$AssertStatusOK(sc, "an audit row is written")
	Set sc = ##class(Contrast.Engine).Audit("base", 1, "workspace_created", "system", cid, "workspace", "base", , .second)
	Do $$$AssertStatusOK(sc, "and a second")
	Set n = +$Piece(first, "-", 3)
	Do $$$AssertEquals($Piece(first, "-", 1, 2)_" "_second, "au-1 au-1-"_(n + 1), "the ids follow the sequence")
	Set rs = ##class(%SQL.Statement).%ExecDirect(, "SELECT seq, detail, objectType, objectId, actor, %ODBCOUT(planningDate) AS planningDate, workspaceRevision FROM Contrast_Data.AuditEvent WHERE workspaceId = 'base' ORDER BY seq")
	Do rs.%Next()
	Set want = n_" {""a"":1,""stage"":""data""}  "
	Do $$$AssertEquals(rs.seq_" "_rs.detail_" "_rs.objectType_" "_rs.objectId, want, "the first row: its seq, canonical detail, no object")
	Do $$$AssertEquals(rs.planningDate_" "_rs.workspaceRevision, ..DefaultSettings().planningDate_" 0", "with the workspace's planning date and revision")
	Do rs.%Next()
	Set want = "{} workspace base"
	Do $$$AssertEquals(rs.detail_" "_rs.objectType_" "_rs.objectId, want, "the second: an empty detail is an empty object")
}

/// AC-15 on an instance in F1's state: the first plan of <code>base</code> is pytest's, and the shortage decision
/// bundle of the candy canes' episode carries the ten effects of the part's undelivered shipments, all computed, in
/// the set's order (the one past its committed date first, then by committed date, then by id), each equal to its
/// <code>extras.json</code> entry by key. The start has already filled the effect cache under the plan, so the test
/// empties it first: the first call computes the ten and stores them, and a second call reads them from the cache and
/// gives the same JSON. The reads run under the workspace lock in a transaction the test rolls back, so the instance,
/// its cache included, is left as it was.
Method TestMatchesPytest()
{
	If '..OnF1(.planId) Quit
	Set extras = ..Extras(), part = ..Part()
	Set rs = ##class(%SQL.Statement).%ExecDirect(, "SELECT planRevision, planDigest FROM Contrast_Data.PlanRun WHERE workspaceId = 'base' AND id = ?", planId)
	If '$$$AssertTrue(rs.%Next(), "the current plan's row") Quit
	Do $$$AssertEquals(rs.planRevision, 1, "base is at plan revision 1")
	Do $$$AssertEquals(rs.planDigest, ..#F3PLANDIGEST, "its planDigest is pytest's")
	Set rs = ##class(%SQL.Statement).%ExecDirect(, "SELECT id, state FROM Contrast_Data.ShortageEpisode WHERE workspaceId = 'base' AND generation = 1 AND partId = ? AND state <> 'resolved'", part)
	If '$$$AssertTrue(rs.%Next(), "the open episode of "_part) Quit
	Set context = {"episodeId": (rs.id), "episodeState": (rs.state)}
	Do $$$AssertEquals(context.episodeId, "se-1-"_part_"-1", "is se-1-"_part_"-1")

	// The part's undelivered shipments in the reference, in the set's order.
	Set iter = extras.effects.%GetIterator()
	While iter.%GetNext(.key, .effect) {
		Set lots = effect.hypotheticalLots.%GetIterator(), takes = 0
		While lots.%GetNext(.k, .lot) { If lot.partId = part Set takes = 1 }
		If takes Set want($Select(effect.pastCommitted: 0, 1: 1), effect.committed, effect.shipmentId) = effect
	}
	Set order = [], wanted = {}
	Set a = "" For { Set a = $Order(want(a)) Quit:a=""
		Set b = "" For { Set b = $Order(want(a, b)) Quit:b=""
			Set c = "" For { Set c = $Order(want(a, b, c), 1, effect) Quit:c=""
				Do order.%Push(c), wanted.%Set(c, effect)
			}
		}
	}
	Do $$$AssertEquals(order.%Size(), 10, "the reference has ten undelivered shipments with a line of "_part)

	If '$$$AssertTrue(##class(Contrast.Workspace).Lock("base"), "the lock is granted") Quit
	TStart
	Set shipments = ##class(Contrast.Engine).PartShipments(part)
	Kill ^Contrast.Effect("base", 1, planId)
	Do $$$AssertEquals(##class(Contrast.Engine).CachedEffects("base", 1, planId, shipments).%Size(), 0, "the cache under the plan is empty for the test")
	Set bundle = ##class(Contrast.Engine).Bundle("base", 1, "shortage_decision", part, context)
	Do $$$AssertEquals(##class(Contrast.Engine).CachedEffects("base", 1, planId, shipments).%Size(), 10, "the first call stores the ten effects it computed under the plan")
	Set facts = {}, iter = bundle.facts.%GetIterator()
	While iter.%GetNext(.key, .fact) {
		If fact.type = "effect" Do facts.%Set(fact.shipmentId, fact)
	}
	Set inSection = [], iter = bundle.sections.effects.%GetIterator()
	While iter.%GetNext(.key, .factId) { Do inSection.%Push($Piece(factId, ":", 2, 9)) }
	Do $$$AssertEquals(inSection.%ToJSON(), order.%ToJSON(), "the bundle lists the ten effects in the set's order")
	Set computed = 0, equal = 0, iter = order.%GetIterator()
	While iter.%GetNext(.key, .shipmentId) {
		Set fact = facts.%Get(shipmentId), effect = wanted.%Get(shipmentId)
		If '$$$AssertTrue($IsObject(fact), "an effect fact for "_shipmentId) Continue
		If fact.computed = 1 Set computed = computed + 1
		Set same = 1
		For i = 1:1:$Length(..#EFFECTKEYS, ",") {
			Set field = $Piece(..#EFFECTKEYS, ",", i)
			If ..Canonical(fact, field) '= ..Canonical(effect, field) {
				Set same = 0
				Do $$$LogMessage(shipmentId_" "_field_": "_..Canonical(fact, field)_" against "_..Canonical(effect, field))
			}
		}
		Set equal = equal + same
	}
	Do $$$AssertEquals(computed, 10, "all ten are computed")
	Do $$$AssertEquals(equal, 10, "each equals its extras.json entry by key")
	Set again = ##class(Contrast.Engine).Bundle("base", 1, "shortage_decision", part, context)
	Do $$$AssertEquals(again.%ToJSON(), bundle.%ToJSON(), "a second call, from the cache, gives the same JSON")
	TRollback 1
	Do ##class(Contrast.Workspace).Unlock("base")
}

/// The time of a whole <code>Plan</code> on an instance in F1's state: the input read, the engine's call and the
/// publication, under the workspace lock in a transaction the test rolls back, so the instance is left as it was.
/// One line <code>engine timing plan &lt;seconds&gt;</code> goes through <class>Contrast.Log</class> after the rollback,
/// for the harness to record with the hardware it ran on. It asserts no limit: the limit counts only on the CI runner.
Method TestTiming()
{
	If '..OnF1() Quit
	If '$$$AssertTrue(##class(Contrast.Workspace).Lock("base"), "the lock is granted") Quit
	TStart
	Set cid = ##class(Contrast.API.Errors).NewCid(), started = $ZHorolog
	Set sc = ##class(Contrast.Engine).Plan("base", 1, cid, .plan, .durationMs, .input)
	If $$$ISOK(sc) Set sc = ##class(Contrast.Engine).Publish(plan, "base", 1, cid, 0, .planId, durationMs, input, "refresh")
	Set ms = ##class(Contrast.Engine).Milliseconds(started)
	TRollback 1
	Do ##class(Contrast.Workspace).Unlock("base")
	If '$$$AssertStatusOK(sc, "the plan is read, calculated and published") Quit
	Set line = "engine timing plan "_$FNumber(ms / 1000, "", 3)
	Do ##class(Contrast.Log).Write("info", "engine_timing", line, cid, "base", 1)
	Do $$$LogMessage(line_" (the engine call "_durationMs_" ms)")
	Do $$$AssertEquals(..Count("SELECT planRevision FROM Contrast_Data.Workspace WHERE id = 'base'"), 1, "base is still at plan revision 1")
}

/// <method>NextLots</method> is <code>next_lots_json</code> on the input of the part, with the planning date dropped,
/// the reading of the shelf life's last day and the other reading's lots (<code>next_lots_json</code> on the same input
/// under the other reading; each of these calls of PART004 takes another lot under it) and the four fields of the
/// route added: for the README's call with no ship date, for a ship date on the planning date, and for one before it,
/// which the engine raises.
Method TestNextLotsMatchesEngine()
{
	If '..OnF1() Quit
	Set input = ##class(Contrast.Engine).BuildInput("base", 1, "PART004")
	Set document = ##class(%DynamicObject).%FromJSON(input), planningDate = document.settings.planningDate
	Set rs = ##class(%SQL.Statement).%ExecDirect(, "SELECT name FROM SC_Data.Product WHERE uid = 'PART004'")
	Set name = $Select(rs.%Next(): rs.name, 1: "")
	Do $$$AssertTrue(name '= "", "the catalogue names PART004: "_name)
	For call = "0||", "1|2026-12-11|", "4|2026-12-01|1" {
		Set label = "call "_$Piece(call, "|"), shipDate = $Piece(call, "|", 2), raised = +$Piece(call, "|", 3)
		Set got = ##class(Contrast.Engine).NextLots("base", 1, "PART004", 1, shipDate)
		Set request = {"partId": "PART004", "quantity": 1}
		If shipDate = "" { Do request.%Set("shipDate", "", "null") } Else { Do request.%Set("shipDate", shipDate) }
		Set answer = ##class(Contrast.Engine).Call("next_lots_json", input, request.%ToJSON())
		If '$$$AssertEquals(answer.ok, 1, label_": the engine answers") Continue
		Set want = answer.result
		Do $$$AssertEquals(want.planningDate, planningDate, label_": the engine works on the planning date")
		Do want.%Remove("planningDate")
		Set inForce = $Select(document.settings.shelfLifeLastDay = "too_soon": "too_soon", 1: "counts"), other = $Select(inForce = "too_soon": "counts", 1: "too_soon")
		Set second = ##class(Contrast.Engine).Call("next_lots_json", ##class(Contrast.Engine).WithLastDay(input, other), request.%ToJSON())
		If '$$$AssertEquals(second.ok, 1, label_": the engine answers under "_other) Continue
		Do want.%Set("shelfLifeLastDay", inForce)
		Set view = {"shelfLifeLastDay": (other), "result": (second.result.result)}
		Do view.%Set("shortfall", second.result.shortfall, "number"), view.%Set("freeEligibleUnits", second.result.freeEligibleUnits, "number")
		Do view.%Set("lot", second.result.lot), view.%Set("picks", second.result.picks)
		Do want.%Set("otherReading", view)
		Do want.%Set("shipDate", $Select(shipDate = "": planningDate, 1: shipDate), "string")
		Do want.%Set("shipDateRaised", raised, "boolean")
		Do want.%Set("shelfLifeDays", document.settings.shelfLifeDays, "number")
		Do want.%Set("partName", name, "string")
		Do $$$AssertEquals(got.%ToJSON(), want.%ToJSON(), label_": NextLots is the engine's answer with the route's fields")
		Do $$$AssertEquals(got.shipDate_" "_got.%Get("shipDateRaised")_" "_got.shelfLifeDays, $Select(shipDate = "": planningDate, 1: shipDate)_" "_raised_" "_##class(Contrast.Setup).Setting("CONTRAST_SHELF_LIFE_DAYS"), label_": shipDate, shipDateRaised and shelfLifeDays")
		Do $$$AssertNotTrue(got.%IsDefined("planningDate"), label_": no planningDate")
	}
}

/// AC-14 in the instance: the conditional effects of three undelivered shipments, computed by <method>Effect</method> on
/// F1's first plan, each equal by key to its <code>extras.json</code> <code>effects</code> entry: the six figures of
/// the glossary, <code>gainedByDueGroup</code>, <code>lostByDueGroup</code>, <code>stateChangedOther</code> and the
/// rest of <parameter>EFFECTKEYS</parameter>. The three are one that only gains (<code>a91f55ee</code>), one that gains
/// and loses (<code>d9882c88</code>) and one that changes nothing (<code>10596417</code>), as the reference's own
/// figures show them. The effects are computed under the workspace lock in a transaction the test rolls back, so the
/// effect cache is left as it was.
Method TestThreeEffects()
{
	If '..OnF1(.planId) Quit
	Set extras = ..Extras(), wanted = {}, iter = extras.effects.%GetIterator()
	While iter.%GetNext(.key, .entry) { Do wanted.%Set(entry.shipmentId, entry) }
	If '$$$AssertTrue(##class(Contrast.Workspace).Lock("base"), "the lock is granted") Quit
	TStart
	Try {
		Set kinds = $ListBuild("gain", "mixed", "none")
		For i = 1:1:$Length(..#THREEEFFECTS, ",") {
			Set shipment = $Piece(..#THREEEFFECTS, ",", i), entry = wanted.%Get(shipment), label = $Extract(shipment, 1, 8)
			If '$$$AssertTrue($IsObject(entry), label_" has an effects entry in extras.json") Continue
			Set kind = $Select((entry.ordersGained > 0) && (entry.ordersLost = 0): "gain", (entry.ordersGained > 0) && (entry.ordersLost > 0): "mixed", (entry.ordersGained + entry.ordersLost + entry.stateChangedOther) = 0: "none", 1: "other")
			Do $$$AssertEquals(kind, $List(kinds, i), label_" is, by the reference, the shipment that "_$Case($List(kinds, i), "gain": "only gains", "mixed": "gains and loses", : "changes nothing"))
			Kill ^Contrast.Effect("base", 1, planId, shipment)
			Set effect = ##class(Contrast.Engine).Effect("base", 1, shipment)
			If '$$$AssertTrue($IsObject(effect) && (effect.computed = 1), label_": the instance computes its effect") Continue
			Set six = "", want = ""
			For field = "ordersGained", "basketsGained", "ordersLost", "basketsLost", "netOrders", "netBaskets" {
				Set six = six_" "_effect.%Get(field), want = want_" "_entry.%Get(field)
			}
			Do $$$AssertEquals(six, want, label_": the six figures")
			For f = 1:1:$Length(..#EFFECTKEYS, ",") {
				Set field = $Piece(..#EFFECTKEYS, ",", f)
				Do $$$AssertEquals(..Canonical(effect, field), ..Canonical(entry, field), label_": "_field_" equals its extras.json entry")
			}
		}
	} Catch ex {
		Do $$$AssertFailure("TestThreeEffects raised "_ex.DisplayString())
	}
	TRollback 1
	Do ##class(Contrast.Workspace).Unlock("base")
}

/// The three shipments of AC-14's instance case: one that only gains, one that gains and loses, one that changes nothing.
Parameter THREEEFFECTS = "a91f55ee-528e-43a5-9dfc-97b445ea05e6,d9882c88-e199-4d8b-a7c6-42243814230c,10596417-dd97-4670-b28b-33cf6ec09863";

/// <method>Effect</method> computes a shipment's effect once and stores it as one cache node under the current plan;
/// a later call answers from that node, not the engine (a node changed by the test comes back exactly as changed), and
/// with the node as stored gives the same JSON, equal to <code>effect_json</code> on the same input. It takes the
/// workspace lock for its reads and leaves it released. The cache node is removed and restored by a transaction the
/// test rolls back.
Method TestEffectStoredOnce()
{
	If '..OnF1(.planId) Quit
	Set shipment = ..#CANESHIPMENT
	TStart
	Kill ^Contrast.Effect("base", 1, planId, shipment)
	Set first = ##class(Contrast.Engine).Effect("base", 1, shipment)
	Do $$$AssertEquals($Get(^||Contrast.Request("locked")), "", "the lock it took is released")
	Do $$$AssertTrue($Data(^Contrast.Effect("base", 1, planId, shipment)) # 2, "the effect is stored under the plan")
	Set nodes = 0, id = ""
	For { Set id = $Order(^Contrast.Effect("base", 1, planId, id)) Quit:id=""  If id = shipment Set nodes = nodes + 1 }
	Do $$$AssertEquals(nodes, 1, "as one node")
	Set text = ^Contrast.Effect("base", 1, planId, shipment)
	// A valid effect with a count the engine never gives for it tells a read of the cache from a new computation.
	Set planted = ##class(%DynamicObject).%FromJSON(text)
	Do planted.%Set("netOrders", planted.netOrders + 1000, "number")
	Set ^Contrast.Effect("base", 1, planId, shipment) = planted.%ToJSON()
	Set hit = ##class(Contrast.Engine).Effect("base", 1, shipment)
	Do $$$AssertEquals(hit.%ToJSON(), planted.%ToJSON(), "a cached effect answers without the engine")
	Set ^Contrast.Effect("base", 1, planId, shipment) = text
	Set second = ##class(Contrast.Engine).Effect("base", 1, shipment)
	Do $$$AssertEquals(^Contrast.Effect("base", 1, planId, shipment), text, "the second call writes nothing")
	Do $$$AssertEquals(second.%ToJSON(), first.%ToJSON(), "and gives the same JSON")
	Set answer = ##class(Contrast.Engine).Call("effect_json", ##class(Contrast.Engine).BuildInput("base", 1, "full"), {"shipmentId": (shipment)}.%ToJSON())
	Do $$$AssertEquals(first.%ToJSON(), answer.result.%ToJSON(), "which is effect_json's result, gained and lost included")
	Do $$$AssertTrue(first.%IsDefined("gained") && first.%IsDefined("lost") && (first.computed = 1), "computed, with the orders gained and lost")
	TRollback 1
}

/// The effect cache is kept by plan and by shipment: a new plan revision starts with no node, and each shipment's
/// effect gets a node of its own under it while the old plan's nodes, every one of them, stay as they were. The new
/// plan is published in a transaction the test rolls back. The old plan's packs, which the instance works out by itself
/// after the plan is published and keeps beside the effects, are waited for first, so nothing is added under it while
/// the test runs.
Method TestEffectCacheByPlanAndShipment()
{
	If '..OnF1(.oldPlan) Quit
	Set a = ..#CANESHIPMENT, b = "a4d7b9fc-95b6-4c94-b1f9-dbc8a34f44d0"
	If '$$$AssertTrue(##class(Contrast.Test.Packs).AheadEnded(), "the old plan's packs were worked out before the test") Quit
	Merge before = ^Contrast.Effect("base", 1, oldPlan)
	If '$$$AssertTrue(##class(Contrast.Workspace).Lock("base"), "the lock is granted") Quit
	TStart
	Set cid = ##class(Contrast.API.Errors).NewCid()
	Set sc = ##class(Contrast.Engine).Plan("base", 1, cid, .plan, .durationMs, .input)
	If $$$ISOK(sc) Set sc = ##class(Contrast.Engine).Publish(plan, "base", 1, cid, 0, .newPlan, durationMs, input, "refresh")
	If '$$$AssertStatusOK(sc, "a new plan revision is published") { Do ..Undo() Quit }
	Do $$$AssertTrue(newPlan '= oldPlan, "with a new plan id: "_newPlan)
	Do $$$AssertEquals($Data(^Contrast.Effect("base", 1, newPlan)), 0, "it starts with no cached effect")
	Set effectA = ##class(Contrast.Engine).Effect("base", 1, a)
	Set effectB = ##class(Contrast.Engine).Effect("base", 1, b)
	Set nodes = "", id = ""
	For { Set id = $Order(^Contrast.Effect("base", 1, newPlan, id)) Quit:id=""  Set nodes = nodes_$Select(nodes = "": "", 1: ",")_id }
	Do $$$AssertEquals(nodes, $Select(a ] b: b_","_a, 1: a_","_b), "each shipment has a node of its own under the new plan")
	Do $$$AssertTrue(^Contrast.Effect("base", 1, newPlan, a) '= ^Contrast.Effect("base", 1, newPlan, b), "and the two nodes differ")
	Do $$$AssertEquals(effectA.shipmentId_" "_effectB.shipmentId, a_" "_b, "each node is its own shipment's effect")
	Merge after = ^Contrast.Effect("base", 1, oldPlan)
	// Every node at every level, the packs' under their own subscript included, each with its value.
	Set same = 1, n = "before"
	For { Set n = $Query(@n) Quit:n=""  Set m = "after"_$Extract(n, 7, *)  If '$Data(@m) || ($Get(@m) '= $Get(@n)) Set same = 0 }
	Set n = "after"
	For { Set n = $Query(@n) Quit:n=""  If '$Data(@("before"_$Extract(n, 6, *))) Set same = 0 }
	Do $$$AssertTrue(same, "the old plan's nodes are as they were")
	TRollback 1
	Do ##class(Contrast.Workspace).Unlock("base")
}

/// <method>Bundle</method> of kind <code>order</code> for the demonstration order equals <code>bundle_json</code>'s
/// bundle on the same input, and stores the effects it computed under the plan, so a second call reads the effects
/// of the shipments of the order's blocking parts from the cache and gives the same bundle. The test empties the
/// cache under the plan first, since the start has filled it. An order with no blockers takes no cached effect. In a
/// transaction the test rolls back.
Method TestOrderBundleMatchesEngine()
{
	If '..OnF1(.planId) Quit
	Set orderId = ..#DEMONSTRATIONORDER, context = {"episodeId": null, "episodeState": null}
	If '$$$AssertTrue(##class(Contrast.Workspace).Lock("base"), "the lock is granted") Quit
	TStart
	Set shipments = ##class(Contrast.Engine).BundleShipments("base", planId, "order", orderId)
	Do $$$AssertEquals(shipments.%ToJSON(), ##class(Contrast.Engine).PartShipments(..Part()).%ToJSON(), "the order's cached effects are its one blocking part's shipments")
	Kill ^Contrast.Effect("base", 1, planId)
	Do $$$AssertEquals(##class(Contrast.Engine).CachedEffects("base", 1, planId, shipments).%Size(), 0, "the cache under the plan is empty for the test")
	Set bundle = ##class(Contrast.Engine).Bundle("base", 1, "order", orderId, context)
	Set request = {"kind": "order", "subjectId": (orderId), "context": (context), "effects": []}
	Set answer = ##class(Contrast.Engine).Call("bundle_json", ##class(Contrast.Engine).BuildInput("base", 1, "full"), request.%ToJSON())
	If '$$$AssertEquals(answer.ok, 1, "the engine answers the order bundle") { Do ..Undo() Quit }
	Do $$$AssertEquals(bundle.%ToJSON(), answer.result.bundle.%ToJSON(), "Bundle is the engine's bundle")
	Set computed = answer.result.computedEffects.%Size()
	Do $$$AssertTrue(computed > 0, computed_" effects were computed")
	Do $$$AssertEquals(##class(Contrast.Engine).CachedEffects("base", 1, planId, shipments).%Size(), computed, "and stored by the first call, so the next call computes none")
	Set again = ##class(Contrast.Engine).Bundle("base", 1, "order", orderId, context)
	Do $$$AssertEquals(again.%ToJSON(), bundle.%ToJSON(), "the bundle from the cache is the same")
	Set rs = ##class(%SQL.Statement).%ExecDirect(, "SELECT TOP 1 orderId FROM Contrast_Data.PlanLine WHERE workspaceId = 'base' AND planId = ? AND state = 'ready'", planId)
	If $$$AssertTrue(rs.%Next(), "a ready order") {
		Do $$$AssertEquals(##class(Contrast.Engine).BundleShipments("base", planId, "order", rs.orderId).%Size(), 0, "takes no cached effect")
		Set ready = ##class(Contrast.Engine).Bundle("base", 1, "order", rs.orderId, context)
		Do $$$AssertEquals(ready.kind_" "_ready.subjectId, "order "_rs.orderId, "and still gets its bundle")
	}
	Set part = ##class(Contrast.Engine).Bundle("base", 1, "part", ..Part(), context)
	Do $$$AssertEquals(part.kind_" "_part.subjectId, "part "_..Part(), "the part bundle of the same part")
	TRollback 1
	Do ##class(Contrast.Workspace).Unlock("base")
}

/// The options of a shortage read from the input alone, as a receipt's shortage step reads them, are the option facts
/// of the shortage's bundle on the same input, field for field, but for one thing the input alone cannot say: the
/// bundle holds what each receipt would change, so it asks the dock about the shipment whose receipt would make
/// orders due now ready and no ready order short, when there is one. That shipment is worked out here from the
/// bundle's own shipment and effect facts (<method>Harmless</method>); with it put into the records read from the
/// input, the two agree field for field and give the same legal options, rules' pick and shipment named. Reading the
/// options computes no effect, so the effect cache is left as it was. An input that does not read cleanly is a
/// <code>server_error</code>. Every short part with an open episode on F1 is checked twice: on the input as it is
/// (an overdue shipment: from the input alone the dock is asked about it), and on the same input with every
/// shipment's committed delivery and arrival a year later, so none is overdue (from the input alone the supplier is
/// chased about the earliest committed shipment, and the dock is asked only by a bundle that finds a receipt that
/// harms no order). On the supplied data the candy canes have such a shipment, the 117 packs expected on the planning
/// date, and the input alone names the 440 packs past their promised date.
Method TestShortageOptionsAreTheBundles()
{
	If '..OnF1(.planId) Quit
	If '$$$AssertTrue(##class(Contrast.Test.Packs).AheadEnded(), "the packs of the current plan were worked out before the test") Quit
	If '$$$AssertTrue(##class(Contrast.Workspace).Lock("base"), "the lock is granted") Quit
	Try {
		Set given = ##class(Contrast.Engine).BuildInput("base", 1, "full"), checked = 0
		For shape = "as given", "none overdue" {
			Set input = $Select(shape = "as given": given, 1: ..NoneOverdue(given))
			Set rs = ##class(%SQL.Statement).%ExecDirect(, "SELECT id, partId, state FROM Contrast_Data.ShortageEpisode WHERE workspaceId = 'base' AND generation = 1 AND state <> 'resolved' ORDER BY partId")
			While rs.%Next() {
				Set partId = rs.partId, nodes = ..EffectNodes(planId)
				Set records = ##class(Contrast.Engine).ShortageOptions(input, partId)
				Do $$$AssertEquals(..EffectNodes(planId), nodes, partId_" "_shape_": reading the options computed no effect")
				Set request = {"kind": "shortage_decision", "subjectId": (partId), "context": {"episodeId": (rs.id), "episodeState": (rs.state)}, "effects": []}
				Set answer = ##class(Contrast.Engine).Call("bundle_json", input, request.%ToJSON())
				If '$$$AssertEquals(answer.ok, 1, partId_" "_shape_": the engine answers the shortage bundle") Continue
				Set facts = [], iter = answer.result.bundle.facts.%GetIterator()
				While iter.%GetNext(, .fact) {
					If fact.type '= "option" Continue
					Set copy = ##class(%DynamicObject).%FromJSON(fact.%ToJSON())
					Do copy.%Remove("factId"), copy.%Remove("type")
					Do facts.%Push(copy)
				}
				// From the input alone: the dock is asked about an overdue shipment, or is not an option.
				Do $$$AssertStatusOK(##class(Contrast.Evidence).OptionsOf(records, .legal, .pick, .shipmentId), partId_" "_shape_": the options read")
				Do $$$AssertEquals(legal_" "_pick_" "_(shipmentId '= ""), $Select(shape = "as given": "A,B,C ask_dock 1", 1: "B,C chase_supplier 1"), partId_" "_shape_": from the input alone, the legal options, the rules' pick and a shipment named")
				// The bundle's effects may name a shipment whose receipt harms no order: the dock is asked about it.
				Set harmless = ..Harmless(answer.result.bundle)
				If harmless '= "" {
					Set checked("harmless") = $Get(checked("harmless")) + 1
					Do $$$AssertNotEquals(harmless, shipmentId, partId_" "_shape_": the shipment whose receipt harms no order is not the one the input alone names")
					Set iter = records.%GetIterator()
					While iter.%GetNext(, .record) {
						If record.optionId = "ask_dock" Do record.%Set("legal", 1, "boolean"), record.%Set("shipmentId", harmless), record.%Set("rulesPick", 1, "boolean")
						If record.optionId '= "ask_dock" Do record.%Set("rulesPick", 0, "boolean")
					}
				}
				Do $$$AssertEquals(..Canonical({"o": (records)}, "o"), ..Canonical({"o": (facts)}, "o"), partId_" "_shape_": the options are the bundle's option facts"_$Select(harmless '= "": ", with the dock asked about the shipment whose receipt harms no order", 1: ""))
				Do $$$AssertStatusOK(##class(Contrast.Evidence).OptionsOf(records, .legal, .pick, .shipmentId), partId_" "_shape_": the options read again")
				Do $$$AssertStatusOK(##class(Contrast.Evidence).Options(answer.result.bundle, .legalB, .pickB, .shipmentIdB), partId_" "_shape_": the bundle's options read")
				Do $$$AssertEquals(legal_" "_pick_" "_shipmentId, legalB_" "_pickB_" "_shipmentIdB, partId_" "_shape_": the same legal options, pick and shipment ("_legal_" "_pick_" "_shipmentId_")")
				Do $$$AssertEquals(pickB_" "_(shipmentIdB '= ""), $Select((shape = "as given") || (harmless '= ""): "ask_dock 1", 1: "chase_supplier 1"), partId_" "_shape_": the bundle's rules' pick and a shipment named")
				If shape = "none overdue" Do $$$AssertEquals(legalB, $Select(harmless '= "": "A,B,C", 1: "B,C"), partId_" "_shape_": asking the dock is legal only about a shipment whose receipt harms no order")
				If partId = "PART001" Do $$$AssertEquals(harmless_" "_shipmentIdB, "a91f55ee-528e-43a5-9dfc-97b445ea05e6 a91f55ee-528e-43a5-9dfc-97b445ea05e6", partId_" "_shape_": the candy canes' bundle asks the dock about the 117 packs expected on the planning date")
				Set checked(shape) = $Get(checked(shape)) + 1, checked = checked + 1
			}
		}
		Do $$$AssertTrue($Get(checked("as given")) > 0, $Get(checked("as given"))_" short parts checked as given")
		Do $$$AssertEquals($Get(checked("none overdue")), $Get(checked("as given")), "the same parts checked with none overdue")
		Do $$$AssertTrue($Get(checked("harmless")) > 0, $Get(checked("harmless"))_" checks met a shipment whose receipt harms no order")
		Set refused = ""
		Try {
			Do ##class(Contrast.Engine).ShortageOptions("{}", ..Part())
		} Catch ex {
			Set refused = ##class(Contrast.Engine).ErrorCode(ex.AsStatus())
		}
		Do $$$AssertEquals(refused, "server_error", "an input that does not read is a server_error")
	} Catch ex {
		Do $$$AssertFailure("the test failed: "_$System.Status.GetOneErrorText(ex.AsStatus()))
	}
	Do ##class(Contrast.Workspace).Unlock("base")
}

/// The shipment the dock is asked about first by the facts of a shortage <var>bundle</var>, worked out here and not by
/// the engine: of its shipments whose effect is computed, makes at least one order due now (overdue or due today)
/// ready and makes no ready order short, the one that makes the most such orders ready, then the one expected on the
/// earliest day (one with no expected date after every other), then the lowest id. "" when there is none.
ClassMethod Harmless(bundle As %DynamicObject) As %String
{
	Set iter = bundle.facts.%GetIterator()
	While iter.%GetNext(, .fact) {
		If fact.type = "effect" Set effect(fact.shipmentId) = fact
		If fact.type = "shipment" Set shipment(fact.shipmentId) = fact
	}
	Set shipmentId = ""
	For {
		Set shipmentId = $Order(shipment(shipmentId))
		Quit:shipmentId=""
		Set fact = $Get(effect(shipmentId))
		If '$IsObject(fact) || 'fact.computed || (fact.ordersLost '= 0) Continue
		Set gained = fact.gainedByDueGroup.overdue + fact.gainedByDueGroup.today
		If gained < 1 Continue
		Set eta = $Extract(shipment(shipmentId).eta, 1, 10)
		Set found(-gained, $Select(eta = "": "9999-99-99", 1: eta), shipmentId) = ""
	}
	Set most = $Order(found(""))
	If most = "" Quit ""
	Set eta = $Order(found(most, ""))
	Quit $Order(found(most, eta, ""))
}

/// The engine input <var>input</var> with every inbound shipment's committed delivery and arrival a year later, so no
/// shipment is overdue on its planning date.
ClassMethod NoneOverdue(input As %String) As %String
{
	Set document = ##class(%DynamicObject).%FromJSON(input), iter = document.inbound.%GetIterator()
	While iter.%GetNext(, .shipment) {
		For field = "committedDelivery", "eta" {
			Set value = shipment.%Get(field)
			If value '= "" Do shipment.%Set(field, ($Extract(value, 1, 4) + 1)_$Extract(value, 5, *))
		}
	}
	Quit document.%ToJSON()
}

/// The number of effects the base workspace's cache holds under the plan <var>planId</var> of generation 1.
ClassMethod EffectNodes(planId As %String) As %Integer
{
	Set n = 0, id = ""
	For {
		Set id = $Order(^Contrast.Effect("base", 1, planId, id))
		Quit:id=""
		Set n = n + 1
	}
	Quit n
}

/// The refusals of <method>NextLots</method>, <method>Effect</method> and <method>Bundle</method> of the new kinds:
/// <code>not_found</code> for a workspace with no row, a part or a shipment the input lacks, or an order with no plan
/// line; <code>generation_ended</code> with the current generation; <code>workspace_busy</code> for
/// <method>Effect</method> while another process holds the lock; <code>bad_request</code> with <code>field</code>
/// <code>shipmentId</code> for a delivered shipment; and <code>server_error</code>, with one log line, when the engine
/// refuses a next-lot request.
Method TestErrorPaths()
{
	If '..OnF1() Quit
	Set none = {"episodeId": null, "episodeState": null}
	Do $$$AssertEquals(..Refused("NextLots", "contrast-test-none", 1, "PART004"), "not_found", "NextLots: no workspace")
	Do $$$AssertEquals(..Refused("NextLots", "base", 2, "PART004", .details), "generation_ended", "NextLots: another generation")
	Do $$$AssertEquals($Select($IsObject(details): details.currentGeneration, 1: ""), 1, "with the current generation")
	Do $$$AssertEquals(..Refused("NextLots", "base", 1, "CONTRAST-TEST-NO-PART"), "not_found", "NextLots: a part the input lacks")
	Set before = ..Logged("next_lots_request_refused")
	Do $$$AssertEquals(..Refused("NextLots", "base", 1, "PART004", , 0), "server_error", "NextLots: the engine refusing the request is our fault")
	Do $$$AssertEquals(..Logged("next_lots_request_refused") - before, 1, "and says so in one log line")

	Do $$$AssertEquals(..Refused("Effect", "contrast-test-none", 1, ..#CANESHIPMENT), "not_found", "Effect: no workspace")
	Do $$$AssertEquals(..Refused("Effect", "base", 2, ..#CANESHIPMENT, .details), "generation_ended", "Effect: another generation")
	Do $$$AssertEquals($Select($IsObject(details): details.currentGeneration, 1: ""), 1, "with the current generation")
	Do $$$AssertEquals(..Refused("Effect", "base", 1, "00000000-0000-4000-8000-000000000000"), "not_found", "Effect: a shipment the input lacks")
	Set document = ##class(%DynamicObject).%FromJSON(##class(Contrast.Engine).BuildInput("base", 1, "full"))
	Set delivered = document.deliveries.%Get(0).shipmentId
	Do $$$AssertEquals(..Refused("Effect", "base", 1, delivered, .details, , .message), "bad_request", "Effect: a delivered shipment")
	Do $$$AssertEquals($Select($IsObject(details): details.field, 1: ""), "shipmentId", "with field shipmentId")
	Do $$$AssertTrue($IsObject(details) && (details.reason [ "delivered") && (details.reason = message), "and the engine's reason: "_message)

	Do $$$AssertEquals(..Refused("Bundle", "contrast-test-none", 1, ..#DEMONSTRATIONORDER, , , , "order", none), "not_found", "Bundle order: no workspace")
	Do $$$AssertEquals(..Refused("Bundle", "base", 2, ..#DEMONSTRATIONORDER, , , , "order", none), "generation_ended", "Bundle order: another generation")
	Do $$$AssertEquals(..Refused("Bundle", "base", 1, "00000000-0000-4000-8000-000000000000", , , , "order", none), "not_found", "Bundle order: an order with no plan line")
	Do $$$AssertEquals(..Refused("Bundle", "base", 1, "CONTRAST-TEST-NO-PART", , , , "part", none), "not_found", "Bundle part: a part the input lacks")

	// Another process holds the lock: Effect waits the setting's seconds, then answers workspace_busy.
	Do $SYSTEM.Event.Clear($Job)
	Job ##class(Contrast.Test.Engine).HoldLock("base", 30, $Job)::10
	If '$$$AssertTrue($Test, "a process to hold the lock starts") Quit
	Set holder = $ZChild, signal = $SYSTEM.Event.WaitMsg("", 20)
	If '$$$AssertEquals($ListGet(signal, 2), "held", "and holds it") { Do $SYSTEM.Event.Signal(holder, "done") Quit }
	Do $$$AssertEquals(..Refused("Effect", "base", 1, ..#CANESHIPMENT), "workspace_busy", "Effect: workspace_busy")
	Do $$$AssertEquals($Get(^||Contrast.Request("locked")), "", "and holds no lock")
	Do $SYSTEM.Event.Signal(holder, "done")
}

/// Rolls back every transaction the test left open and releases the lock of <code>base</code>, for a test that stops
/// on a failed assertion, so the methods after it start clean.
ClassMethod Undo()
{
	While $TLevel > 0 {
		TRollback 1
	}
	Do ##class(Contrast.Workspace).Unlock("base")
}

/// Holds the lock of <var>workspaceId</var> in a process of its own: signals <code>held</code> to the process
/// <var>caller</var> (<code>busy</code> when the lock is not granted within 5 seconds), then keeps the lock until
/// this process is signalled or <var>seconds</var> pass.
ClassMethod HoldLock(workspaceId As %String, seconds As %Integer, caller As %Integer)
{
	Do $SYSTEM.Event.Clear($Job)
	Lock +^Contrast.Lock(workspaceId):5
	If '$Test {
		Do $SYSTEM.Event.Signal(caller, "busy")
		Quit
	}
	Do $SYSTEM.Event.Signal(caller, "held")
	Do $SYSTEM.Event.WaitMsg("", seconds)
	Lock -^Contrast.Lock(workspaceId)
}

/// The code of the error <var>method</var> of the wrapper throws, with its details and message; "" when it throws
/// none. <var>subject</var> is the part, the shipment or the bundle's subject; <var>quantity</var> is the next-lot
/// request's.
ClassMethod Refused(method As %String, workspaceId As %String, generation As %Integer, subject As %String, Output details As %DynamicObject, quantity As %Integer = 1, Output message As %String, kind As %String = "", context As %DynamicObject = "") As %String
{
	Set details = "", message = "", code = ""
	Try {
		If method = "NextLots" {
			Do ##class(Contrast.Engine).NextLots(workspaceId, generation, subject, quantity, "")
		} ElseIf method = "Effect" {
			Do ##class(Contrast.Engine).Effect(workspaceId, generation, subject)
		} Else {
			Do ##class(Contrast.Engine).Bundle(workspaceId, generation, kind, subject, context)
		}
	} Catch ex {
		Set code = ##class(Contrast.Engine).ErrorCode(ex.AsStatus(), .details, .message)
	}
	Quit code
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

/// Whether the instance is in F1's state for these tests: a <code>base</code> workspace in generation 1 with a
/// current plan, which <var>planId</var> names. Fails the test, and returns 0, where there is none.
Method OnF1(Output planId As %String) As %Boolean
{
	Set planId = ""
	If '..BaseExisted {
		Do $$$AssertFailure("no base workspace on this instance; these tests run on an instance in F1's state")
		Quit 0
	}
	Set rs = ##class(%SQL.Statement).%ExecDirect(, "SELECT generation, currentPlanId FROM Contrast_Data.Workspace WHERE id = 'base'")
	If 'rs.%Next() || (rs.generation '= 1) || (rs.currentPlanId = "") {
		Do $$$AssertFailure("base is not in generation 1 with a current plan")
		Quit 0
	}
	Set planId = rs.currentPlanId
	If '$$$AssertTrue($IsObject(..Extras()), "extras.json is at "_..#REFERENCE) Quit 0
	Quit 1
}

/// The six rule settings at their defaults, as the settings reader gives them; the reading of the shelf life's last
/// day as a workspace row holds it.
ClassMethod DefaultSettings() As %DynamicObject
{
	Set settings = {}
	Do settings.%Set("planningDate", ##class(Contrast.Setup).Setting("CONTRAST_PLANNING_DATE"), "string")
	Do settings.%Set("shelfLifeDays", +##class(Contrast.Setup).Setting("CONTRAST_SHELF_LIFE_DAYS"), "number")
	Do settings.%Set("shelfLifeLastDay", ##class(Contrast.Stage.Workspace).LastDay(##class(Contrast.Setup).Setting("CONTRAST_SHELF_LIFE_LAST_DAY")), "string")
	Do settings.%Set("priorityRule", ##class(Contrast.Setup).Setting("CONTRAST_PRIORITY_RULE"), "string")
	Do settings.%Set("overdueBasis", ##class(Contrast.Setup).Setting("CONTRAST_OVERDUE_BASIS"), "string")
	Do settings.%Set("timeZone", ##class(Contrast.Setup).Setting("CONTRAST_TIME_ZONE"), "string")
	Quit settings
}

/// Makes the test's own <code>base</code> row at the default settings, every Required column filled, generation 1
/// and plan revision 0. Fails the test, and returns 0, where a <code>base</code> workspace already existed.
Method MakeBase() As %Boolean
{
	If ..BaseExisted {
		Do $$$AssertFailure("a base workspace exists on this instance; these tests run only where none does")
		Quit 0
	}
	Set settings = ..DefaultSettings(), now = $ZDateTime($ZTimeStamp, 3, 1, 0)
	Set row = ##class(Contrast.Data.Workspace).%New()
	Set row.id = "base", row.kind = "base", row.scenario = "friday", row.generation = 1, row.revision = 0
	Set row.planRevision = 0, row.currentPlanId = "pl-1-1", row.state = "active", row.snapshotId = "crunchco-2026-12-11"
	Set row.planningDate = $ZDateH(settings.planningDate, 3), row.shelfLifeDays = settings.shelfLifeDays
	Set row.shelfLifeLastDay = settings.shelfLifeLastDay
	Set row.priorityRule = settings.priorityRule, row.overdueBasis = settings.overdueBasis, row.timeZone = settings.timeZone
	Set row.aiPreference = "rules", row.rulesHash = ##class(Contrast.Engine).RulesHash(settings)
	Set row.issuesRaised = 0, row.analysesRun = 0, row.resetTimes = "[]", row.releasesTotal = 0, row.decisionsTotal = 0
	Set row.resetsTotal = 0, row.createdAt = now, row.generationStartedAt = now
	Quit $$$AssertStatusOK(row.%Save(), "the test's base workspace is made")
}

/// Plans and publishes <code>base</code> under its lock, in a transaction of its own that it commits.
Method PublishOnce(cid As %String, Output plan As %DynamicObject, Output planId As %String, Output input As %String, Output planMs As %Integer, Output publishMs As %Integer, skipEqual As %Boolean = 0, cause As %String = "create") As %Status
{
	Set planId = "", planMs = 0, publishMs = 0
	If '##class(Contrast.Workspace).Lock("base") Quit $$$ERROR($$$GeneralError, "the lock of base was not granted")
	TStart
	Set sc = ##class(Contrast.Engine).Plan("base", 1, cid, .plan, .planMs, .input)
	If $$$ISOK(sc) {
		Set started = $ZHorolog
		Set sc = ##class(Contrast.Engine).Publish(plan, "base", 1, cid, skipEqual, .planId, planMs, input, cause)
		Set publishMs = ##class(Contrast.Engine).Milliseconds(started)
	}
	If $$$ISOK(sc) {
		TCommit
	} Else {
		TRollback 1
	}
	Do ##class(Contrast.Workspace).Unlock("base")
	Quit sc
}

/// The rows a publication of <code>base</code> writes, counted, and whether its plan revision moved.
ClassMethod Written() As %Integer
{
	Set n = 0
	For table = "PlanRun", "PlanLine", "BoardFigure", "LotEligibility", "AuditEvent" {
		Set n = n + ..Count("SELECT COUNT(*) FROM Contrast_Data."_table_" WHERE workspaceId = 'base'")
	}
	Quit n + ..Count("SELECT planRevision FROM Contrast_Data.Workspace WHERE id = 'base'")
}

/// The code of the error <method>Bundle</method> throws for these arguments, with its details; "" when it throws none.
ClassMethod Thrown(workspaceId As %String, generation As %Integer, kind As %String, subjectId As %String, context As %DynamicObject, Output details As %DynamicObject) As %String
{
	Set details = "", code = ""
	Try {
		Do ##class(Contrast.Engine).Bundle(workspaceId, generation, kind, subjectId, context)
	} Catch ex {
		Set code = ##class(Contrast.Engine).ErrorCode(ex.AsStatus(), .details)
	}
	Quit code
}

/// Blockers as a <code>PlanLine</code> stores them: sorted by part, keys in order. <var>partKey</var> names the part's
/// key: <code>part</code> in the reference, <code>partId</code> in the plan.
ClassMethod Blockers(blockers As %DynamicArray, partKey As %String = "part") As %String
{
	Set iter = blockers.%GetIterator()
	While iter.%GetNext(.key, .blocker) {
		Set sorted(" "_blocker.%Get(partKey)) = blocker
	}
	Set out = [], p = ""
	For {
		Set p = $Order(sorted(p), 1, blocker)
		Quit:p=""
		Set item = {}
		Do item.%Set("availableAtTurn", blocker.availableAtTurn, "number"), item.%Set("cause", blocker.cause, "string")
		Do item.%Set("needed", blocker.needed, "number"), item.%Set("partId", blocker.%Get(partKey), "string")
		Do item.%Set("shortfall", blocker.shortfall, "number")
		Do out.%Push(item)
	}
	Quit out.%ToJSON()
}

/// A plan order's picks as a <code>PlanLine</code> stores them: <code>{lotId, partId, quantity}</code>, sorted by part,
/// then lot.
ClassMethod Picks(picks As %DynamicArray) As %String
{
	Set iter = picks.%GetIterator()
	While iter.%GetNext(.key, .pick) {
		Set sorted(" "_pick.partId, " "_pick.lotId) = pick
	}
	Set out = [], p = "", l = ""
	For {
		Set p = $Order(sorted(p))
		Quit:p=""
		For {
			Set l = $Order(sorted(p, l), 1, pick)
			Quit:l=""
			Set item = {}
			Do item.%Set("lotId", pick.lotId, "string"), item.%Set("partId", pick.partId, "string"), item.%Set("quantity", pick.quantity, "number")
			Do out.%Push(item)
		}
	}
	Quit out.%ToJSON()
}

/// How many lines of the event log carry <var>event</var> as their source method.
ClassMethod Logged(event As %String) As %Integer
{
	Quit ..Count("SELECT COUNT(*) FROM Ens_Util.Log WHERE SourceMethod = ?", event)
}

/// The part of the reference's shortage: the demonstration order's primary blocker.
ClassMethod Part() As %String
{
	Set extras = ..Extras()
	Quit $Select($IsObject(extras): extras.demonstrationOrder.primaryBlocker, 1: "")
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

/// The copied <code>board.json</code> (<parameter>BOARD</parameter>), or "" when it is not there.
ClassMethod Board() As %DynamicObject
{
	If '##class(%File).Exists(..#BOARD) Quit ""
	Set stream = ##class(%Stream.FileCharacter).%New()
	Set stream.TranslateTable = "UTF8"
	Do stream.LinkToFile(..#BOARD)
	Quit ##class(%DynamicObject).%FromJSON(stream)
}

/// Asserts that <var>stored</var>, the supplier figure's stored list, is the snapshot's list "Late deliveries by
/// supplier": canonical JSON; the six suppliers in the order of their share late against the promised date, each
/// with its name, delivered count and both late counts from <code>board.json</code>'s supplier records and the
/// tenths of the list's table; its first row exactly as the list's example; the row of all suppliers with 673 (40.4%)
/// and 286 (17.2%) of 1,667 and "4 in 10"; the date range; each count of shipments still on the way equal to the
/// product's own shipments in status Shipped, 110 in all; and each count of those past their promised date on the
/// planning date equal to <code>board.json</code>'s, 22 in all, 8 of them Cocoa Ridge Chocolatiers', never more than
/// the supplier's shipments still on the way.
Method AssertSupplierList(stored As %String)
{
	Set board = ..Board()
	If '$$$AssertTrue($IsObject(board), "board.json is at "_..#BOARD) Quit
	If '$$$AssertTrue(stored '= "", "the supplier figure stores its list") Quit
	Set list = ##class(%DynamicObject).%FromJSON(stored), canonical = ##class(Contrast.Engine).Module().canonical
	Do $$$AssertEquals(canonical."canonical_json"(stored), stored, "the list is stored as canonical JSON")
	Do $$$AssertEquals(list.ranking_" "_list.rule, "late_committed_share same_day_on_time", "ranked by the share late against the promised date, a delivery on the day itself on time")
	Do $$$AssertEquals(list.dateRange.%ToJSON(), board.suppliersDateRange.%ToJSON(), "the delivered shipments' first and last day")
	Set shipped = 0
	Set rs = ##class(%SQL.Statement).%ExecDirect(, "SELECT supplierId, COUNT(*) FROM SC_Data.SupplyShipment WHERE status = 'Shipped' GROUP BY supplierId")
	While rs.%Next() {
		Set shipped(" "_rs.%GetData(1)) = rs.%GetData(2), shipped = shipped + rs.%GetData(2)
	}
	Do $$$AssertEquals(shipped, 110, "the snapshot's 110 shipments still on the way")
	Do $$$AssertEquals(list.inTransit_" "_list.all.inTransit, shipped_" "_shipped, "the list and its row of all suppliers count every shipment still on the way")
	Set iter = board.suppliers.%GetIterator()
	While iter.%GetNext(.key, .record) {
		Set want(record.supplierId) = record
	}
	Set overdue = 0, iter = board.inbound.%GetIterator()
	While iter.%GetNext(.key, .shipment) {
		If shipment.pastCommitted Set overdue = overdue + 1, overdue(" "_shipment.supplierId) = $Get(overdue(" "_shipment.supplierId)) + 1
	}
	Do $$$AssertEquals(overdue, 22, "the snapshot's 22 shipments still on the way past their promised date")
	Do $$$AssertEquals(list.all.overdueShipments, overdue, "the row of all suppliers counts every shipment still on the way past its promised date")
	// The list's table: each supplier in rank order, with its tenths late against the promised date and against
	// the date we asked for.
	Set table = "SUP-0001 444 56,SUP-0002 435 363,SUP-0005 427 404,SUP-0006 398 26,SUP-0004 382 73,SUP-0003 330 105"
	Do $$$AssertEquals(list.rows.%Size(), 6, "a row for each of the six suppliers with a delivered shipment")
	For rank = 1:1:6 {
		Set row = list.rows.%Get(rank - 1), line = $Piece(table, ",", rank), id = $Piece(line, " ")
		If '$$$AssertTrue($IsObject(row), "a row at rank "_rank) Continue
		Do $$$AssertEquals(row.rank_" "_row.supplierId, rank_" "_id, "rank "_rank_" is "_id)
		Set record = $Get(want(id))
		If '$$$AssertTrue($IsObject(record), id_" is in board.json") Continue
		Do $$$AssertEquals(row.supplierName, record.supplier, id_": its name")
		Set got = row.delivered_" "_row.lateCommitted.numerator_"/"_row.lateCommitted.denominator_" "_row.lateCommitted.tenths_" "_row.lateRequested.numerator_"/"_row.lateRequested.denominator_" "_row.lateRequested.tenths
		Set expect = record.delivered_" "_(record.delivered - record.onTimeVsCommitted)_"/"_record.delivered_" "_$Piece(line, " ", 2)_" "_(record.delivered - record.onTimeVsRequested)_"/"_record.delivered_" "_$Piece(line, " ", 3)
		Do $$$AssertEquals(got, expect, id_": delivered, then late against each date over delivered, with its tenths")
		Do $$$AssertEquals(row.inTransit, +$Get(shipped(" "_id)), id_": its shipments still on the way")
		Do $$$AssertEquals(row.overdueShipments, +$Get(overdue(" "_id)), id_": those of them past their promised date")
		Do $$$AssertTrue((row.overdueShipments >= 0) && (row.overdueShipments '> row.inTransit), id_": no more past their promised date than still on the way")
		Set counts = $Get(counts)_$Select($Get(counts) = "": "", 1: ",")_id_" "_row.overdueShipments
	}
	Do $$$AssertEquals($Get(counts), "SUP-0001 3,SUP-0002 3,SUP-0005 3,SUP-0006 1,SUP-0004 4,SUP-0003 8", "past their promised date, in rank order: Cocoa Ridge Chocolatiers, ranked last, has the most")
	Set first = list.rows.%Get(0)
	If $IsObject(first) {
		Set copy = ##class(%DynamicObject).%FromJSON(first.%ToJSON())
		Do copy.%Remove("inTransit"), copy.%Remove("overdueShipments")
		Do $$$AssertEquals(canonical."canonical_json"(copy.%ToJSON()), "{""delivered"":304,""lateCommitted"":{""denominator"":304,""numerator"":135,""tenths"":444},""lateRequested"":{""denominator"":304,""numerator"":17,""tenths"":56},""rank"":1,""supplierId"":""SUP-0001"",""supplierName"":""North Pole Confections""}", "the first row as the list's example gives it")
	}
	Set all = list.all, record = $Get(want("ALL"))
	Do $$$AssertEquals(all.%GetTypeOf("rank")_" "_all.%GetTypeOf("supplierId")_" "_all.supplierName, "null null All suppliers", "the last row is all suppliers, with no rank and no supplier id")
	Do $$$AssertEquals(all.delivered_" "_all.lateCommitted.numerator_" "_all.lateCommitted.tenths_" "_all.lateRequested.numerator_" "_all.lateRequested.tenths, "1667 673 404 286 172", "all suppliers: 1,667 delivered, 673 (40.4%) late against the promised date, 286 (17.2%) against the date asked for")
	If $IsObject(record) Do $$$AssertEquals((all.delivered - all.lateCommitted.numerator)_" "_(all.delivered - all.lateRequested.numerator), record.onTimeVsCommitted_" "_record.onTimeVsRequested, "on time as board.json's record of all suppliers")
	Do $$$AssertEquals(list.allLateInTen, 4, "4 in 10 late against the promised date")
}

/// The supplier records a figures answer gives in <method>TestFortySuppliersFit</method>: 41 suppliers, the last of
/// them with no delivered shipment; ten pairs of late and delivered counts, repeated four times, among them equal
/// shares over different counts (1 of 2, 2 of 4; 1 of 3, 10 of 30), shares one tenth of a percent apart that round
/// alike (333 of 1,000 and 334 of 1,003), shares whose tenths round up (2 of 3, 666.67 to 667; 1 of 16, 62.5 to 63)
/// and none or all late. They are given in descending id order. Each id is 200 characters.
ClassMethod FortySuppliers() As %DynamicObject
{
	Set pairs = "1/2,2/4,2/3,333/1000,334/1003,0/5,7/7,10/30,1/3,1/16"
	Set out = [], delivered = 0, committed = 0, requested = 0
	For k = 41:-1:1 {
		Set id = $Extract("SUP-W"_$Translate($Justify(k, 2), " ", "0")_"-"_$Translate($Justify("", 200), " ", "x"), 1, 200)
		Set pair = $Piece(pairs, ",", (k - 1) # 10 + 1), late = $Piece(pair, "/"), count = $Piece(pair, "/", 2)
		If k = 41 Set late = 0, count = 0
		Set record = {"supplierId": (id), "firstDelivery": "2026-11-20", "lastDelivery": "2026-12-11"}
		Do record.%Set("delivered", count, "number"), record.%Set("onTimeCommitted", count - late, "number")
		Do record.%Set("onTimeRequested", count - (late \ 2), "number")
		If k = 41 Do record.%Set("firstDelivery", "", "null"), record.%Set("lastDelivery", "", "null")
		Do out.%Push(record)
		Set delivered = delivered + count, committed = committed + count - late, requested = requested + count - (late \ 2)
	}
	Set all = {"supplierId": null, "firstDelivery": "2026-11-20", "lastDelivery": "2026-12-11"}
	Do all.%Set("delivered", delivered, "number"), all.%Set("onTimeCommitted", committed, "number"), all.%Set("onTimeRequested", requested, "number")
	Quit {"all": (all), "suppliers": (out)}
}

/// A name of 256 characters, as long as the product allows, that starts with the first eight characters of
/// <var>id</var>.
ClassMethod LongName(id As %String) As %String
{
	Quit $Extract("Supplier "_$Extract(id, 1, 8)_" "_$Translate($Justify("", 256), " ", "n"), 1, 256)
}

/// The first column of the first row of <var>sql</var>, a count or a sum, as a number.
ClassMethod Count(sql As %String, args...) As %Integer
{
	Set rs = ##class(%SQL.Statement).%ExecDirect(, sql, args...)
	If rs.%SQLCODE < 0 Quit -1
	Quit $Select(rs.%Next(): +rs.%GetData(1), 1: 0)
}

/// Whether a <code>base</code> workspace row exists.
ClassMethod BaseRowExists() As %Boolean
{
	Quit ..Count("SELECT COUNT(*) FROM Contrast_Data.Workspace WHERE id = 'base'") > 0
}

/// Removes the test's <code>base</code> workspace and everything a publication, its shortage step or the audit
/// method wrote for it.
ClassMethod RemoveBase()
{
	For table = "PlanRun", "PlanLine", "BoardFigure", "LotEligibility", "AuditEvent", "ShortageEpisode", "ShortageState", "DecisionIssue", "Operation", "Handoff" {
		Do ##class(%SQL.Statement).%ExecDirect(, "DELETE FROM Contrast_Data."_table_" WHERE workspaceId = 'base'")
	}
	Do ##class(%SQL.Statement).%ExecDirect(, "DELETE FROM Contrast_Data.Workspace WHERE id = 'base'")
	Kill ^Contrast.Effect("base"), ^Contrast.Seq("base")
}

/// Whether a detail is a plain sentence: no class name, trace, error macro or product status text.
ClassMethod Plain(detail As %String) As %Boolean
{
	For word = "<", "Exception", "Error #", "Traceback", "%SYS", "ModuleNotFound", "contrast_engine_absent" {
		If detail [ word Return 0
	}
	Quit $Length(detail) <= 200
}

/// Compiles <parameter>VARIANT</parameter>, the wrapper with one member changed: <code>digest</code> another stored
/// self-test digest, <code>limit</code> a self-test limit below any time, <code>input</code> a self-test input that is
/// not JSON, <code>figures</code> a figures answer with no <code>runOut</code>, <code>suppliers</code> a figures answer
/// whose supplier records are <method>FortySuppliers</method>, <code>module</code> an engine that does not import.
ClassMethod MakeVariant(member As %String) As %Status
{
	Do ..RemoveVariant()
	Set def = ##class(%Dictionary.ClassDefinition).%New(..#VARIANT)
	Set def.Super = "Contrast.Engine", def.ProcedureBlock = 1
	If member = "digest" {
		Set parameter = ##class(%Dictionary.ParameterDefinition).%New()
		Set parameter.Name = "SELFTESTDIGEST", parameter.Default = $Translate($Justify("", 64), " ", "0")
		Do def.Parameters.Insert(parameter)
	} ElseIf member = "limit" {
		Set parameter = ##class(%Dictionary.ParameterDefinition).%New()
		Set parameter.Name = "SELFTESTLIMITMS", parameter.Default = -1
		Do def.Parameters.Insert(parameter)
	} ElseIf member = "input" {
		Set method = ##class(%Dictionary.MethodDefinition).%New()
		Set method.Name = "SelfTestInput", method.ClassMethod = 1, method.ReturnType = "%String"
		Do method.Implementation.WriteLine("	Quit ""not json""")
		Do def.Methods.Insert(method)
	} ElseIf member = "suppliers" {
		Set method = ##class(%Dictionary.MethodDefinition).%New()
		Set method.Name = "Call", method.ClassMethod = 1, method.ReturnType = "%DynamicObject"
		Set method.FormalSpec = "entry:%String,input:%String,request:%String="""""
		Do method.Implementation.WriteLine("	Set answer = ##super(entry, input, request)")
		Do method.Implementation.WriteLine("	If (entry = ""figures_json"") && answer.ok Do answer.result.%Set(""suppliers"", ##class(Contrast.Test.Engine).FortySuppliers())")
		Do method.Implementation.WriteLine("	Quit answer")
		Do def.Methods.Insert(method)
	} ElseIf member = "figures" {
		Set method = ##class(%Dictionary.MethodDefinition).%New()
		Set method.Name = "Call", method.ClassMethod = 1, method.ReturnType = "%DynamicObject"
		Set method.FormalSpec = "entry:%String,input:%String,request:%String="""""
		Do method.Implementation.WriteLine("	Set answer = ##super(entry, input, request)")
		Do method.Implementation.WriteLine("	If (entry = ""figures_json"") && answer.ok Do answer.result.%Remove(""runOut"")")
		Do method.Implementation.WriteLine("	Quit answer")
		Do def.Methods.Insert(method)
	} Else {
		Set method = ##class(%Dictionary.MethodDefinition).%New()
		Set method.Name = "Module", method.ClassMethod = 1, method.ReturnType = "%SYS.Python"
		Do method.Implementation.WriteLine("	Quit ##class(%SYS.Python).Import(""contrast_engine_absent"")")
		Do def.Methods.Insert(method)
	}
	Set sc = def.%Save()
	If $$$ISERR(sc) Quit sc
	Quit $SYSTEM.OBJ.Compile(..#VARIANT, "-d")
}

/// Removes <parameter>VARIANT</parameter> when it exists.
ClassMethod RemoveVariant()
{
	If ##class(%Dictionary.ClassDefinition).%ExistsId(..#VARIANT) Do $SYSTEM.OBJ.Delete(..#VARIANT, "-d")
}

}
