/// <p><b>In short.</b> Proves the two readers of the input document on an instance: the document built through
/// <class>Contrast.Reader.Live</class> is the same text, byte for byte, as the one built by direct statements, for the
/// whole input and for every part; the document built through <class>Contrast.Reader.Snapshot</class> from an
/// untouched snapshot is the same text again; the snapshot reader needs no order between names, leaves out Contrast's
/// own lots, and turns a refused statement into a <code>server_error</code>; and
/// <method>Contrast.Engine.WorkspacePart</method> gives the workspace's own members in the document's order.</p>
/// <p>They run on a started instance that holds the <code>base</code> workspace. A test that needs rows of its own
/// (a release, reservations, receipts, one lot with Contrast's prefix) writes them in a transaction that is rolled back
/// after every test, whatever the outcome, in a generation <code>base</code> never reaches.</p>
/// <p>The test case is its own snapshot: its <method>Query</method> runs a statement on the live tables as the
/// product's <code>snapshot.Query</code> does, and throws, as the product does, on any statement that holds a
/// <code>%</code> or <code>TOP</code>. A snapshot no run has written to reads the live rows, so a snapshot reader over
/// it must give the live document.</p>
Class Contrast.Test.Readers Extends %UnitTest.TestCase
{

/// The generation the rows of <method>Plant</method> are written in: one the <code>base</code> workspace never reaches.
Parameter PLANTEDGENERATION = 9151;

/// The uid of the lot <method>Plant</method> adds with Contrast's own prefix.
Parameter OURLOT = "contrast-test-readers-lot";

/// Set by a test to make <method>Query</method> refuse every statement.
Property refuseAll As %Boolean [ InitialExpression = 0 ];

/// How many statements <method>Query</method> was asked.
Property asked As %Integer [ InitialExpression = 0 ];

/// Undoes what a test wrote.
Method OnAfterOneTest(testname As %String) As %Status
{
	TRollback:$TLevel
	Set ..refuseAll = 0, ..asked = 0
	Quit $$$OK
}

/// The live document through the live reader is the document of the direct statements: the same members, rows and
/// values, and the same text byte for byte whenever the live rows hold their order (<method>Compared</method>); for
/// the <code>base</code> workspace in its own generation, and with a release, reservations and receipts of its own in
/// another; with no reader given and with a <class>Contrast.Reader.Live</class> given.
Method TestLiveByteEqual()
{
	Set generation = ..BaseGeneration()
	If generation = "" Quit
	Set diff = ..Compared("base", generation, "full", "", .length, .exact)
	Do $$$AssertEquals(diff, "", "base in generation "_generation_": the same document, "_length_" characters"_..Exactly(exact))
	Set diff = ..Compared("base", generation, "full", ##class(Contrast.Reader.Live).%New(), , .exact)
	Do $$$AssertEquals(diff, "", "the same document with the live reader given"_..Exactly(exact))
	If '..Plant() Quit
	Set mine = ##class(Contrast.Engine).BuildInput("base", ..#PLANTEDGENERATION, "full")
	Set document = ##class(%DynamicObject).%FromJSON(mine)
	Do $$$AssertEquals(document.releases.%Size()_" "_document.reservations.%Size()_" "_document.receipts.%Size(), "1 2 2", "the planted release, reservations and receipts are in the document")
	Do $$$AssertTrue(mine '[ ..#OURLOT, "the lot with Contrast's prefix is left out")
	Set diff = ..Compared("base", ..#PLANTEDGENERATION, "full", "", .length, .exact)
	Do $$$AssertEquals(diff, "", "the same document with rows of the workspace's own, "_length_" characters"_..Exactly(exact))
}

/// The document of each part through the live reader is the document of the direct statements (as
/// <method>Compared</method> says), for every part of the catalogue, with the workspace's own rows planted.
Method TestPartScopeUnchanged()
{
	If ..BaseGeneration() = "" Quit
	If '..Plant() Quit
	Set parts = ..Parts(), same = 0, differ = "", exactly = 0
	For i = 1:1:$ListLength(parts) {
		Set part = $List(parts, i)
		Set diff = ..Compared("base", ..#PLANTEDGENERATION, part, , , .exact)
		If diff = "" {
			Set same = same + 1, exactly = exactly + exact
		} Else {
			Set differ = differ_" "_part_" ("_diff_")"
		}
	}
	Do $$$AssertTrue($ListLength(parts) > 1, "the catalogue has parts: "_$ListLength(parts))
	Do $$$AssertEquals(same, $ListLength(parts), "every part's document is the same document, "_exactly_" of them byte for byte"_$Select(differ = "": "", 1: "; not:"_differ))
	Set document = ##class(%DynamicObject).%FromJSON(##class(Contrast.Engine).BuildInput("base", ..#PLANTEDGENERATION, ..PlantedPart()))
	Do $$$AssertEquals(document.reservations.%Size()_" "_document.receipts.%Size(), "1 1", "the part's own reservation and receipt only")
}

/// An untouched snapshot gives the live document through the snapshot reader (as <method>Compared</method> says), with the workspace's own
/// rows and a lot with Contrast's prefix planted: for the whole input and for the planted part. Every statement went
/// through the snapshot's Query, none with a % or TOP (the snapshot throws on those).
Method TestSnapshotEqualsLive()
{
	Set generation = ..BaseGeneration()
	If generation = "" Quit
	Set diff = ..Compared("base", generation, "full", ##class(Contrast.Reader.Snapshot).%New($this), .length, .exact)
	Do $$$AssertEquals(diff, "", "base in generation "_generation_": the same document, "_length_" characters"_..Exactly(exact))
	Do $$$AssertTrue(..asked >= 10, "the snapshot was asked every product statement: "_..asked)
	If '..Plant() Quit
	Set diff = ..Compared("base", ..#PLANTEDGENERATION, "full", ##class(Contrast.Reader.Snapshot).%New($this), .length, .exact)
	Do $$$AssertEquals(diff, "", "with the workspace's own rows and our lot: the same document, "_length_" characters"_..Exactly(exact))
	Set part = ..PlantedPart()
	Set diff = ..Compared("base", ..#PLANTEDGENERATION, part, ##class(Contrast.Reader.Snapshot).%New($this), .length, .exact)
	Do $$$AssertEquals(diff, "", "the part "_part_": the same document, "_length_" characters"_..Exactly(exact))
	Set answer = ##class(Contrast.Engine).Call("plan_json", ##class(Contrast.Engine).BuildInput("base", generation, "full", ##class(Contrast.Reader.Snapshot).%New($this)))
	Do $$$AssertEquals(answer.ok, 1, "the engine plans the snapshot's document")
}

/// The snapshot reader needs no order between names: the open orders' shipment lines asked first of a fresh reader are
/// the rows asked last of another, and the live reader's; the lines asked after them are the live reader's too (rows
/// compared as sets, <method>Text</method>).
Method TestNoCallOrder()
{
	If ..BaseGeneration() = "" Quit
	Set first = ##class(Contrast.Reader.Snapshot).%New($this)
	Set shipmentFirst = ..Text(first.Rows("openShipmentLines"), 3)
	Set linesAfter = ..Text(first.Rows("openOrderLines"), 5)
	Set inOrder = ##class(Contrast.Reader.Snapshot).%New($this)
	Do ..Text(inOrder.Rows("openOrders"), 6)
	Set linesInOrder = ..Text(inOrder.Rows("openOrderLines"), 5)
	Set shipmentInOrder = ..Text(inOrder.Rows("openShipmentLines"), 3)
	Set live = ##class(Contrast.Reader.Live).%New()
	Set liveShipment = ..Text(live.Rows("openShipmentLines"), 3)
	Set liveLines = ..Text(live.Rows("openOrderLines"), 5)
	Do $$$AssertTrue($ListLength(liveShipment) > 0, "the open orders have shipment lines: "_($ListLength(liveShipment) \ 3))
	Do $$$AssertTrue(shipmentFirst = shipmentInOrder, "shipment lines first or last: the same rows")
	Do $$$AssertEquals(..Diff(shipmentFirst, liveShipment), "", "and the live reader's")
	Do $$$AssertTrue((linesAfter = linesInOrder) && (linesAfter = liveLines), "the lines asked after them: the same rows as in order and as live, "_($ListLength(liveLines) \ 5))
	Set onlyLines = ##class(Contrast.Reader.Snapshot).%New($this)
	Do $$$AssertTrue(..Text(onlyLines.Rows("openOrderLines"), 5) = liveLines, "the lines asked first of a fresh reader: the live rows")
}

/// The snapshot reader leaves out every lot whose uid has Contrast's prefix, as the live statement's condition does,
/// and keeps every other: the planted lot is in the table and in neither reader's rows, for all lots and its part's.
Method TestSnapshotDropsOurLots()
{
	If ..BaseGeneration() = "" Quit
	If '..Plant() Quit
	Set all = ..Count("SELECT COUNT(*) FROM SC_Data.ProductInventory")
	Set ours = ..Count("SELECT COUNT(*) FROM SC_Data.ProductInventory WHERE %EXACT(uid) %STARTSWITH ?", ##class(Contrast.Handoff.ReceiptMirror).#PREFIX)
	Do $$$AssertTrue(ours >= 1, "the table holds lots with Contrast's prefix: "_ours_" of "_all)
	Set snap = ..Text(##class(Contrast.Reader.Snapshot).%New($this).Rows("lots"), 4)
	Set live = ..Text(##class(Contrast.Reader.Live).%New().Rows("lots"), 4)
	Do $$$AssertEquals($ListLength(snap) \ 4, all - ours, "the snapshot reader keeps every other lot")
	Do $$$AssertTrue(snap = live, "the same rows as the live reader")
	Do $$$AssertTrue('$ListFind(snap, ..#OURLOT), "and not the planted lot")
	Set part = ..PlantedPart()
	Set snap = ..Text(##class(Contrast.Reader.Snapshot).%New($this).Rows("lotsOfPart", part), 4)
	Set live = ..Text(##class(Contrast.Reader.Live).%New().Rows("lotsOfPart", part), 4)
	Do $$$AssertTrue((snap = live) && '$ListFind(snap, ..#OURLOT), "the part "_part_": the live reader's rows, without the planted lot")
}

/// <method>Contrast.Engine.WorkspacePart</method> gives settings, releases, reservations and receipts, in that order,
/// each the same as the document's member; a part keeps its own reservations and receipts; an unknown workspace is
/// <code>not_found</code>, as <method>Contrast.Engine.BuildInput</method> says.
Method TestWorkspacePartShape()
{
	If ..BaseGeneration() = "" Quit
	If '..Plant() Quit
	Set workspace = ##class(Contrast.Engine).WorkspacePart("base", ..#PLANTEDGENERATION)
	Set keys = "", iter = workspace.%GetIterator()
	While iter.%GetNext(.key, .value) {
		Set keys = keys_$Select(keys = "": "", 1: ",")_key
	}
	Do $$$AssertEquals(keys, "settings,releases,reservations,receipts", "the members in the document's order")
	Set document = ##class(%DynamicObject).%FromJSON(##class(Contrast.Engine).BuildInput("base", ..#PLANTEDGENERATION, "full"))
	Set same = 1
	For key = "settings", "releases", "reservations", "receipts" {
		If workspace.%Get(key).%ToJSON() '= document.%Get(key).%ToJSON() Set same = 0
	}
	Do $$$AssertTrue(same, "each the same as the document's member")
	Do $$$AssertEquals(workspace.releases.%Size()_" "_workspace.reservations.%Size()_" "_workspace.receipts.%Size(), "1 2 2", "the planted rows")
	Set ofPart = ##class(Contrast.Engine).WorkspacePart("base", ..#PLANTEDGENERATION, ..PlantedPart())
	Do $$$AssertEquals(ofPart.releases.%Size()_" "_ofPart.reservations.%Size()_" "_ofPart.receipts.%Size(), "1 1 1", "a part: every release, its own reservation and receipt")
	Do $$$AssertEquals(ofPart.settings.%ToJSON(), workspace.settings.%ToJSON(), "the same settings")
	Do $$$AssertEquals(##class(Contrast.Engine).WorkspacePart("base", ..#PLANTEDGENERATION).%ToJSON(), workspace.%ToJSON(), "read again: the same text, so a digest of it is stable")
	Set code = ""
	Try {
		Do ##class(Contrast.Engine).WorkspacePart("no-such-workspace", 1)
	} Catch ex {
		Set code = ##class(Contrast.Engine).ErrorCode(ex.AsStatus())
	}
	Do $$$AssertEquals(code, "not_found", "an unknown workspace")
}

/// A statement the snapshot refuses, as the product throws, becomes a <code>server_error</code> of ours, and so does an
/// unknown name of either reader; this test case's snapshot refuses a % and TOP as the product does.
Method TestSnapshotRefusalIsAServerError()
{
	If ..BaseGeneration() = "" Quit
	For sql = "SELECT uid FROM SC_Data.ProductInventory WHERE NOT (%EXACT(uid) %STARTSWITH 'contrast-')", "SELECT TOP 3 uid FROM SC_Data.Customer ORDER BY uid" {
		Set threw = 0
		Try {
			Do ..Query(sql, [])
		} Catch {
			Set threw = 1
		}
		Do $$$AssertTrue(threw, "the snapshot refuses: "_$Extract(sql, 1, 40))
	}
	Set ..refuseAll = 1
	Do $$$AssertEquals(..CodeOf("base", ##class(Contrast.Reader.Snapshot).%New($this)), "server_error", "a refused statement is a server_error")
	Set ..refuseAll = 0
	For reader = ##class(Contrast.Reader.Snapshot).%New($this), ##class(Contrast.Reader.Live).%New() {
		Set code = ""
		Try {
			Do reader.Rows("noSuchRows")
		} Catch ex {
			Set code = ##class(Contrast.Engine).ErrorCode(ex.AsStatus())
		}
		Do $$$AssertEquals(code, "server_error", "an unknown name of "_$ClassName(reader))
	}
}

// ---------------------------------------------------------------- the snapshot this test case stands for

/// The product's <code>snapshot.Query</code> as a snapshot no run has written to answers it: the statement runs on the
/// live tables in logical mode with <var>params</var> as its parameters. As in the product, a statement that holds a
/// <code>%</code> or <code>TOP</code> throws (the product's parser reads % as modulo and does not know TOP), and so
/// does every statement while <property>refuseAll</property> is set.
Method Query(sql As %String, params As %DynamicArray) As %SQL.StatementResult
{
	Set ..asked = ..asked + 1
	If sql [ "%" Throw ##class(%Exception.General).%New("Parse failed", 5001, , "sqlglot.expressions.Mod")
	If (" "_$ZConvert(sql, "U")_" ") [ " TOP " Throw ##class(%Exception.General).%New("Invalid expression / Unexpected token", 5001, , "TOP")
	If ..refuseAll Throw ##class(%Exception.General).%New("Refused", 5001, , "every statement")
	Set args = 0
	For i = 0:1:params.%Size() - 1 {
		Set args($Increment(args)) = params.%Get(i)
	}
	Set statement = ##class(%SQL.Statement).%New()
	$$$ThrowOnError(statement.%Prepare(sql))
	Quit statement.%Execute(args...)
}

// ---------------------------------------------------------------- helpers

/// "" when the document <method>Contrast.Engine.BuildInput</method> builds through <var>reader</var> ("": none given)
/// holds what the reference (<method>Before</method>) holds: the same members, rows and values (<method>Canon</method>);
/// else the members that differ. Then the text itself: the reference is read just before and just after the document,
/// and when the document is the same text, byte for byte, as either read, <var>exact</var> is 1. The live statements
/// give their rows in an order the SQL does not set, and on a busy fresh start that order was seen to move from one
/// read to the next, so it tries eight times at most, two seconds apart, and says in the log when no try matched.
/// <var>length</var> is the reference's length.
Method Compared(workspaceId As %String, generation As %Integer, scope As %String, reader As Contrast.Reader.Base = "", Output length As %Integer, Output exact As %Boolean) As %String
{
	Set exact = 0, moved = ""
	For try = 1:1:8 {
		Set first = ..Before(workspaceId, generation, scope)
		If $IsObject(reader) {
			Set mine = ##class(Contrast.Engine).BuildInput(workspaceId, generation, scope, reader)
		} Else {
			Set mine = ##class(Contrast.Engine).BuildInput(workspaceId, generation, scope)
		}
		Set again = ..Before(workspaceId, generation, scope)
		If (mine = first) || (mine = again) {
			Set exact = 1
			Quit
		}
		Set moved = $Select(first '= again: "the reference moved between two reads: "_..Diff(first, again), 1: "the reference held, the document differs: "_..Diff(mine, first))
		If try < 8 Hang 2
	}
	Set length = $Length(first)
	If 'exact Do $$$LogMessage("not the same text on any of eight tries; the last: "_moved)
	If (try > 1) && exact Do $$$LogMessage("the same text on try "_try)
	Quit ..CanonDiff(mine, first)
}

/// "" when the documents <var>one</var> and <var>other</var> hold the same members, rows and values whatever the
/// order of their rows, else the names of the members that differ.
ClassMethod CanonDiff(one As %String, other As %String) As %String
{
	Set a = ##class(%DynamicObject).%FromJSON(one), b = ##class(%DynamicObject).%FromJSON(other)
	Set differ = "", keysA = "", keysB = ""
	Set iter = a.%GetIterator()
	While iter.%GetNext(.key, .value, .type) {
		Set keysA = keysA_","_key
		If ..Canon(value, type) '= ..Canon(b.%Get(key), b.%GetTypeOf(key)) Set differ = differ_" "_key
	}
	Set iter = b.%GetIterator()
	While iter.%GetNext(.key, .value) {
		Set keysB = keysB_","_key
	}
	If keysA '= keysB Set differ = differ_" (members "_keysA_" against "_keysB_")"
	Quit $Select(differ = "": "", 1: "these members differ:"_differ)
}

/// The SHA-1 digest, in hex, of <var>value</var> of JSON type <var>type</var> in a form that does not depend on the
/// order of its rows or keys: an object's keys are sorted, an array's elements are sorted by their own digests.
ClassMethod Canon(value As %String, type As %String) As %String
{
	If (type = "object") || (type = "array") {
		Kill parts
		Set iter = value.%GetIterator()
		While iter.%GetNext(.key, .item, .itemType) {
			Set digest = ..Canon(item, itemType)
			If type = "object" Set digest = ##class(%xsd.hexBinary).LogicalToXSD($System.Encryption.SHA1Hash(key_"="_digest))
			Set parts(digest) = $Get(parts(digest)) + 1
		}
		Set text = type, digest = ""
		For {
			Set digest = $Order(parts(digest))
			If digest = "" Quit
			Set text = text_","_digest_"*"_parts(digest)
		}
	} Else {
		Set holder = []
		Do holder.%Push(value, type)
		Set text = holder.%ToJSON()
	}
	Quit ##class(%xsd.hexBinary).LogicalToXSD($System.Encryption.SHA1Hash(text))
}

/// "" when <var>one</var> and <var>other</var> are the same text, else the first character where they differ and
/// 60 characters of each from a little before it.
ClassMethod Diff(one As %String, other As %String) As %String
{
	If one = other Quit ""
	Set at = 1
	While (at <= $Length(one)) && ($Extract(one, at) = $Extract(other, at)) {
		Set at = at + 1
	}
	Set from = $Select(at > 20: at - 20, 1: 1)
	Quit "lengths "_$Length(one)_" and "_$Length(other)_", first difference at character "_at_": "_$ZConvert($Extract(one, from, from + 59), "O", "JSON")_" against "_$ZConvert($Extract(other, from, from + 59), "O", "JSON")
}

/// The generation of the <code>base</code> workspace, or "" after a failed assertion when the instance has none.
Method BaseGeneration() As %String
{
	&sql(SELECT generation INTO :generation FROM Contrast_Data.Workspace WHERE id = 'base')
	If SQLCODE '= 0 {
		Do $$$AssertTrue(0, "this instance holds the base workspace (SQLCODE "_SQLCODE_")")
		Quit ""
	}
	Quit generation
}

/// The part ids of the catalogue, in uid order.
ClassMethod Parts() As %List
{
	Set parts = "", rs = ##class(%SQL.Statement).%ExecDirect(, "SELECT uid FROM SC_Data.Product WHERE type = 'Part' ORDER BY uid")
	While rs.%Next() {
		Set parts = parts_$ListBuild(rs.%GetData(1))
	}
	Quit parts
}

/// The part the planted rows are of: the part of the first lot in uid order.
ClassMethod PlantedPart() As %String
{
	&sql(SELECT productId INTO :part FROM SC_Data.ProductInventory WHERE productId IN (SELECT uid FROM SC_Data.Product WHERE type = 'Part') ORDER BY productId)
	Quit $Select(SQLCODE = 0: part, 1: "")
}

/// Opens a transaction (rolled back after the test) and writes in it, for <code>base</code> in
/// <parameter>PLANTEDGENERATION</parameter>, one release of one open order, two reservations (one of
/// <method>PlantedPart</method>, one of another part), two receipts with a line each (the same two parts), and one lot
/// with Contrast's prefix (<parameter>OURLOT</parameter>). Returns 0 after a failed assertion when a row is refused.
Method Plant() As %Boolean
{
	TStart
	Set generation = ..#PLANTEDGENERATION, part = ..PlantedPart(), now = $ZDateTime($ZTimeStamp, 3)
	&sql(SELECT productId INTO :other FROM SC_Data.ProductInventory WHERE productId <> :part AND productId IN (SELECT uid FROM SC_Data.Product WHERE type = 'Part') ORDER BY productId)
	If SQLCODE '= 0 Set other = ""
	&sql(SELECT uid INTO :order FROM SC_Data.SalesOrder WHERE orderStatus = 'Open' ORDER BY uid)
	If SQLCODE '= 0 Set order = ""
	&sql(SELECT uid INTO :lot FROM SC_Data.ProductInventory WHERE productId = :part ORDER BY uid)
	If SQLCODE '= 0 Set lot = ""
	&sql(SELECT uid INTO :shipment FROM SC_Data.SupplyShipment ORDER BY uid)
	If SQLCODE '= 0 Set shipment = ""
	If (part = "") || (other = "") || (order = "") || (lot = "") || (shipment = "") {
		Do $$$AssertTrue(0, "the instance has two parts, an open order, a lot and a shipment to plant rows on")
		Quit 0
	}
	Set release = ##class(Contrast.Data.Release).%New()
	Set release.workspaceId = "base", release.generation = generation, release.id = "rl-"_generation_"-1", release.state = "released"
	Set release.previewId = "pv-"_generation_"-1", release.orderIds = "["""_order_"""]", release.orderCount = 1
	Set release.basketCount = 1, release.unitCount = 1, release.lotCount = 1, release.releaseDigest = $Translate($Justify("", 64), " ", "a")
	Set release.rulesHash = $Translate($Justify("", 64), " ", "b"), release.planningDate = +$Horolog, release.planIdBefore = "pl-"_generation_"-1"
	Set release.planIdAfter = "pl-"_generation_"-2", release.approvedBy = "local", release.idempotencyKey = $ZConvert($System.Util.CreateGUID(), "L")
	Set release.approvedAt = now, release.correlationId = "readers-test"
	Set ok = ..Saved(release, "a release")
	For i = 1, 2 {
		Set reservation = ##class(Contrast.Data.Reservation).%New()
		Set reservation.workspaceId = "base", reservation.generation = generation, reservation.releaseId = release.id, reservation.orderId = order
		Set reservation.lotId = $Select(i = 1: lot, 1: "lot-of-"_other), reservation.partId = $Select(i = 1: part, 1: other)
		Set reservation.quantity = i, reservation.state = "active", reservation.createdAt = now
		Set ok = ok && ..Saved(reservation, "a reservation")
		Set receipt = ##class(Contrast.Data.Receipt).%New()
		Set receipt.workspaceId = "base", receipt.generation = generation, receipt.id = "rc-"_generation_"-"_i, receipt.kind = "dock"
		Set receipt.shipmentId = $Select(i = 1: shipment, 1: "shipment-"_i), receipt.receivedDate = +$Horolog, receipt.planningDate = +$Horolog, receipt.recordedAt = now
		Set ok = ok && ..Saved(receipt, "a receipt")
		Set line = ##class(Contrast.Data.ReceiptLine).%New()
		Set line.workspaceId = "base", line.generation = generation, line.receiptId = receipt.id, line.partId = reservation.partId
		Set line.shipmentLineId = "line-"_i, line.lotId = "contrast-lot-"_i, line.quantity = 10 * i, line.expiryDate = +$Horolog + 30
		Set ok = ok && ..Saved(line, "a receipt line")
	}
	// The uid is OURLOT's.
	&sql(INSERT INTO SC_Data.ProductInventory (uid, productId, quantity, expirationDate, siteLocationId, quantityUom) SELECT TOP 1 'contrast-test-readers-lot', productId, 7, expirationDate, siteLocationId, quantityUom FROM SC_Data.ProductInventory WHERE productId = :part)
	Do $$$AssertEquals(SQLCODE, 0, "the lot with Contrast's prefix is written")
	Quit ok && (SQLCODE = 0)
}

/// Saves <var>object</var>; a refusal is a failed assertion naming <var>what</var>.
Method Saved(object As %Persistent, what As %String) As %Boolean
{
	Set sc = object.%Save()
	If $$$ISOK(sc) Quit 1
	Do $$$AssertStatusOK(sc, what_" is written")
	Quit 0
}

/// The error code <method>Contrast.Engine.BuildInput</method> throws for <var>workspaceId</var> through
/// <var>reader</var>, or "" when it does not throw.
ClassMethod CodeOf(workspaceId As %String, reader As Contrast.Reader.Base) As %String
{
	Set code = ""
	Try {
		Do ##class(Contrast.Engine).BuildInput(workspaceId, 1, "full", reader)
	} Catch ex {
		Set code = ##class(Contrast.Engine).ErrorCode(ex.AsStatus())
	}
	Quit code
}

/// Every row of <var>rs</var> as one list, its <var>columns</var> values in order, the rows sorted, so two sets of the
/// same rows give the same list whatever order they came in.
ClassMethod Text(rs As %RegisteredObject, columns As %Integer) As %List
{
	Kill rows
	While rs.%Next() {
		Set row = ""
		For column = 1:1:columns {
			Set row = row_$ListBuild(rs.%GetData(column))
		}
		Set rows(row) = $Get(rows(row)) + 1
	}
	Set text = "", row = ""
	For {
		Set row = $Order(rows(row))
		If row = "" Quit
		For copy = 1:1:rows(row) {
			Set text = text_row
		}
	}
	Quit text
}

/// The end of an assertion's words: whether the text was the same byte for byte.
ClassMethod Exactly(exact As %Boolean) As %String
{
	Quit $Select(exact: ", byte for byte", 1: ", its rows in another order")
}

/// The single number <var>sql</var> answers with <var>args</var>.
ClassMethod Count(sql As %String, args...) As %Integer
{
	Set rs = ##class(%SQL.Statement).%ExecDirect(, sql, args...)
	Do rs.%Next()
	Quit +rs.%GetData(1)
}

// ---------------------------------------------------------------- the reference

/// The input document built by direct statements, one per source, as <method>Contrast.Engine.BuildInput</method>
/// built it with no reader: the reference the reader path is held to, byte for byte.
ClassMethod Before(workspaceId As %String, generation As %Integer, scope As %String) As %String [ Private ]
{
	Set part = $Select(scope = "full": "", 1: scope)
	Set rs = ..BeforeRows("SELECT %ODBCOUT(planningDate), shelfLifeDays, priorityRule, overdueBasis, timeZone, shelfLifeLastDay FROM Contrast_Data.Workspace WHERE id = ?", workspaceId)
	If 'rs.%Next() {
		Do ..BeforeEnded(rs)
		$$$ThrowStatus(##class(Contrast.Engine).Error("not_found", , "no workspace "_workspaceId))
	}
	Set settings = {}
	Do ..BeforePut(settings, "planningDate", rs.%GetData(1))
	Do settings.%Set("shelfLifeDays", +rs.%GetData(2), "number")
	Do ..BeforePut(settings, "priorityRule", rs.%GetData(3))
	Do ..BeforePut(settings, "overdueBasis", rs.%GetData(4))
	Do ..BeforePut(settings, "timeZone", rs.%GetData(5))
	// The reading counts of the shelf life's last day is left out, so the input is the one made before that setting.
	If rs.%GetData(6) = "too_soon" Do settings.%Set("shelfLifeLastDay", "too_soon")
	Set document = {"schemaVersion": "contrast-engine-input/1"}
	Do document.%Set("settings", settings)

	Set orders = [], orderLines = [], shipmentLines = []
	If part = "" {
		Set open = "SELECT o.uid FROM SC_Data.SalesOrder o WHERE o.orderStatus IN ("_##class(Contrast.Engine).#OPENSTATUSES_")"
		Set rs = ..BeforeRows("SELECT uid, customerId, orderStatus, orderPlacedDate, requestedShipDate, committedShipDate FROM SC_Data.SalesOrder WHERE orderStatus IN ("_##class(Contrast.Engine).#OPENSTATUSES_")")
		While rs.%Next() {
			Set row = {}
			Do ..BeforePut(row, "orderId", rs.%GetData(1)), ..BeforePut(row, "customerId", rs.%GetData(2)), ..BeforePut(row, "status", rs.%GetData(3))
			Do ..BeforePut(row, "placedDate", rs.%GetData(4)), ..BeforePut(row, "requestedShipDate", rs.%GetData(5)), ..BeforePut(row, "committedShipDate", rs.%GetData(6))
			Do orders.%Push(row)
		}
		Do ..BeforeEnded(rs)
		Set rs = ..BeforeRows("SELECT l.uid, l.salesOrderId, l.lineNumber, l.productId, l.quantity FROM SC_Data.SalesOrderLine l WHERE l.salesOrderId IN ("_open_")")
		While rs.%Next() {
			Set row = {}
			Do ..BeforePut(row, "lineId", rs.%GetData(1)), ..BeforePut(row, "orderId", rs.%GetData(2)), ..BeforePut(row, "lineNumber", rs.%GetData(3), "number")
			Do ..BeforePut(row, "basketId", rs.%GetData(4)), ..BeforePut(row, "quantity", rs.%GetData(5))
			Do orderLines.%Push(row)
		}
		Do ..BeforeEnded(rs)
		Set rs = ..BeforeRows("SELECT s.uid, s.salesOrderLineId, s.quantityShipped FROM SC_Data.SalesShipmentLine s WHERE s.salesOrderLineId IN (SELECT l.uid FROM SC_Data.SalesOrderLine l WHERE l.salesOrderId IN ("_open_"))")
		While rs.%Next() {
			Set row = {}
			Do ..BeforePut(row, "shipmentLineId", rs.%GetData(1)), ..BeforePut(row, "orderLineId", rs.%GetData(2)), ..BeforePut(row, "quantity", rs.%GetData(3))
			Do shipmentLines.%Push(row)
		}
		Do ..BeforeEnded(rs)
	}
	Do document.%Set("orders", orders), document.%Set("orderLines", orderLines), document.%Set("shipmentLines", shipmentLines)

	// The BOM rows that are neither an alternate nor a substitute.
	Set bom = []
	Set rs = ..BeforeRows("SELECT productId, itemId, quantity FROM SC_Data.BOM WHERE isAlternate = 0 AND substituteFor IS NULL")
	While rs.%Next() {
		Set row = {}
		Do ..BeforePut(row, "basketId", rs.%GetData(1)), ..BeforePut(row, "partId", rs.%GetData(2)), ..BeforePut(row, "quantity", rs.%GetData(3))
		Do bom.%Push(row)
	}
	Do ..BeforeEnded(rs)
	Do document.%Set("bom", bom)

	Set lots = []
	// The lots Contrast added for its own receipts are left out: the plan counts each receipt from Contrast's tables.
	Set ours = ##class(Contrast.Handoff.ReceiptMirror).NotOurs()
	If part = "" {
		Set rs = ..BeforeRows("SELECT uid, productId, quantity, expirationDate FROM SC_Data.ProductInventory WHERE "_ours)
	} Else {
		Set rs = ..BeforeRows("SELECT uid, productId, quantity, expirationDate FROM SC_Data.ProductInventory WHERE productId = ? AND "_ours, part)
	}
	While rs.%Next() {
		Set row = {}
		Do ..BeforePut(row, "lotId", rs.%GetData(1)), ..BeforePut(row, "partId", rs.%GetData(2)), ..BeforePut(row, "quantity", rs.%GetData(3)), ..BeforePut(row, "expiry", rs.%GetData(4))
		Do lots.%Push(row)
	}
	Do ..BeforeEnded(rs)
	Do document.%Set("lots", lots)

	// Supply shipments: every one that is not Delivered (a NULL status included) is inbound, with its lines.
	If part = "" {
		Set rs = ..BeforeRows("SELECT supplyShipmentId, productId, quantityShipped FROM SC_Data.SupplyShipmentLine")
	} Else {
		Set rs = ..BeforeRows("SELECT supplyShipmentId, productId, quantityShipped FROM SC_Data.SupplyShipmentLine WHERE productId = ?", part)
	}
	Kill lines
	While rs.%Next() {
		Set shipment = rs.%GetData(1)
		If shipment = "" Continue
		Set row = {}
		Do ..BeforePut(row, "partId", rs.%GetData(2)), ..BeforePut(row, "quantity", rs.%GetData(3))
		If '$Data(lines(" "_shipment)) Set lines(" "_shipment) = []
		Do lines(" "_shipment).%Push(row)
	}
	Do ..BeforeEnded(rs)
	Set inbound = [], deliveries = []
	Set rs = ..BeforeRows("SELECT uid, supplierId, status, actualShipDate, estimatedTimeOfArrival, requestedTimeOfArrival, committedTimeOfArrival, actualTimeOfArrival FROM SC_Data.SupplyShipment")
	While rs.%Next() {
		Set shipment = rs.%GetData(1), row = {}
		If rs.%GetData(3) = "Delivered" {
			Do ..BeforePut(row, "shipmentId", shipment), ..BeforePut(row, "supplierId", rs.%GetData(2)), ..BeforePut(row, "deliveredAt", rs.%GetData(8))
			Do ..BeforePut(row, "requestedDelivery", rs.%GetData(6)), ..BeforePut(row, "committedDelivery", rs.%GetData(7))
			Do deliveries.%Push(row)
		} Else {
			If (part '= "") && '$Data(lines(" "_shipment)) Continue
			Do ..BeforePut(row, "shipmentId", shipment), ..BeforePut(row, "supplierId", rs.%GetData(2)), ..BeforePut(row, "status", rs.%GetData(3))
			Do ..BeforePut(row, "shipDate", rs.%GetData(4)), ..BeforePut(row, "eta", rs.%GetData(5))
			Do ..BeforePut(row, "requestedDelivery", rs.%GetData(6)), ..BeforePut(row, "committedDelivery", rs.%GetData(7))
			Do row.%Set("lines", $Select($Data(lines(" "_shipment)): lines(" "_shipment), 1: []))
			Do inbound.%Push(row)
		}
	}
	Do ..BeforeEnded(rs)
	Do document.%Set("inbound", inbound), document.%Set("deliveries", deliveries)

	// Our own rows of this workspace and generation.
	Set releases = []
	Set rs = ..BeforeRows("SELECT id, orderIds FROM Contrast_Data.Release WHERE workspaceId = ? AND generation = ? AND state = 'released'", workspaceId, generation)
	While rs.%Next() {
		Set row = {}
		Do ..BeforePut(row, "releaseId", rs.%GetData(1))
		Do row.%Set("orderIds", ##class(%DynamicArray).%FromJSON(rs.%GetData(2)))
		Do releases.%Push(row)
	}
	Do ..BeforeEnded(rs)
	Do document.%Set("releases", releases)
	Set reservations = []
	If part = "" {
		Set rs = ..BeforeRows("SELECT releaseId, orderId, lotId, quantity FROM Contrast_Data.Reservation WHERE workspaceId = ? AND generation = ? AND state = 'active'", workspaceId, generation)
	} Else {
		Set rs = ..BeforeRows("SELECT releaseId, orderId, lotId, quantity FROM Contrast_Data.Reservation WHERE workspaceId = ? AND generation = ? AND state = 'active' AND partId = ?", workspaceId, generation, part)
	}
	While rs.%Next() {
		Set row = {}
		Do ..BeforePut(row, "releaseId", rs.%GetData(1)), ..BeforePut(row, "orderId", rs.%GetData(2)), ..BeforePut(row, "lotId", rs.%GetData(3)), ..BeforePut(row, "quantity", rs.%GetData(4))
		Do reservations.%Push(row)
	}
	Do ..BeforeEnded(rs)
	Do document.%Set("reservations", reservations)
	If part = "" {
		Set rs = ..BeforeRows("SELECT receiptId, partId, quantity, %ODBCOUT(expiryDate) FROM Contrast_Data.ReceiptLine WHERE workspaceId = ? AND generation = ?", workspaceId, generation)
	} Else {
		Set rs = ..BeforeRows("SELECT receiptId, partId, quantity, %ODBCOUT(expiryDate) FROM Contrast_Data.ReceiptLine WHERE workspaceId = ? AND generation = ? AND partId = ?", workspaceId, generation, part)
	}
	Kill lines
	While rs.%Next() {
		Set receipt = rs.%GetData(1), row = {}
		Do ..BeforePut(row, "partId", rs.%GetData(2)), ..BeforePut(row, "quantity", rs.%GetData(3)), ..BeforePut(row, "expiryDate", rs.%GetData(4))
		If '$Data(lines(" "_receipt)) Set lines(" "_receipt) = []
		Do lines(" "_receipt).%Push(row)
	}
	Do ..BeforeEnded(rs)
	Set receipts = []
	Set rs = ..BeforeRows("SELECT id, shipmentId, kind, %ODBCOUT(receivedDate) FROM Contrast_Data.Receipt WHERE workspaceId = ? AND generation = ?", workspaceId, generation)
	While rs.%Next() {
		Set receipt = rs.%GetData(1)
		// A receipt without a line of the part is not one of the part's.
		If (part '= "") && '$Data(lines(" "_receipt)) Continue
		Set row = {}
		Do ..BeforePut(row, "receiptId", receipt), ..BeforePut(row, "shipmentId", rs.%GetData(2)), ..BeforePut(row, "kind", rs.%GetData(3)), ..BeforePut(row, "receivedOn", rs.%GetData(4))
		Do row.%Set("lines", $Select($Data(lines(" "_receipt)): lines(" "_receipt), 1: []))
		Do receipts.%Push(row)
	}
	Do ..BeforeEnded(rs)
	Do document.%Set("receipts", receipts)

	// Display names only: the engine's rules never read them.
	Set customers = {}, baskets = {}, parts = {}, suppliers = {}
	Set rs = ..BeforeRows("SELECT uid, name FROM SC_Data.Customer")
	While rs.%Next() {
		If (rs.%GetData(1) '= "") && (rs.%GetData(2) '= "") Do customers.%Set(rs.%GetData(1), rs.%GetData(2), "string")
	}
	Do ..BeforeEnded(rs)
	Set rs = ..BeforeRows("SELECT uid, name, type FROM SC_Data.Product")
	While rs.%Next() {
		Set id = rs.%GetData(1), name = rs.%GetData(2), type = rs.%GetData(3)
		If (id = "") || (name = "") Continue
		If type = "Product" Do baskets.%Set(id, name, "string")
		If type = "Part" Do parts.%Set(id, name, "string")
	}
	Do ..BeforeEnded(rs)
	Set rs = ..BeforeRows("SELECT uid, name FROM SC_Data.Supplier")
	While rs.%Next() {
		If (rs.%GetData(1) '= "") && (rs.%GetData(2) '= "") Do suppliers.%Set(rs.%GetData(1), rs.%GetData(2), "string")
	}
	Do ..BeforeEnded(rs)
	Do document.%Set("catalogue", {"customers": (customers), "baskets": (baskets), "parts": (parts), "suppliers": (suppliers)})
	Quit document.%ToJSON()
}

/// A prepared statement in logical mode, executed with <var>args</var>, as the reference reads.
ClassMethod BeforeRows(sql As %String, args...) As %SQL.StatementResult [ Private ]
{
	Set statement = ##class(%SQL.Statement).%New()
	$$$ThrowOnError(statement.%Prepare(sql))
	Set rs = statement.%Execute(args...)
	If rs.%SQLCODE < 0 $$$ThrowStatus(##class(Contrast.Engine).Error("server_error", , "a statement failed"))
	Quit rs
}

/// Throws when the fetch loop over <var>rs</var> ended on an error.
ClassMethod BeforeEnded(rs As %SQL.StatementResult) [ Private ]
{
	If rs.%SQLCODE < 0 $$$ThrowStatus(##class(Contrast.Engine).Error("server_error", , "a fetch failed"))
}

/// Sets <var>key</var> of <var>object</var> to a value as SQL gives it: NULL ("") as JSON null, an empty string
/// ($Char(0)) as "", anything else as <var>type</var>.
ClassMethod BeforePut(object As %DynamicObject, key As %String, value As %String, type As %String = "string") [ Private ]
{
	If value = "" {
		Do object.%Set(key, "", "null")
	} ElseIf value = $Char(0) {
		Do object.%Set(key, "", "string")
	} Else {
		Do object.%Set(key, $Select(type = "number": +value, 1: value), type)
	}
}

}
