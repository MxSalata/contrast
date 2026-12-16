/// Tests of the reserved quantity Contrast mirrors to the product's inventory lots: the lot calls of
/// <class>Contrast.Product.Inventory</class> against the product's own REST API, and the handler
/// <class>Contrast.Handoff.ReservationMirror</class> run by the hand-off worker's test pass.
/// <p>They need the base workspace as a first start leaves it, with the mirror on, test mode 1 and no release made, on
/// an instance of their own. Each test reserves on one lot in the base workspace's ledger itself, and afterwards
/// removes those reservations and writes the lot back as it was found, so the lot again holds no reserved quantity.
/// The hand-off rows the tests queue stay, delivered, with their audit rows. One test holds an approval open in a
/// process of its own. The worker's production item is held
/// while they run, so the rows are run by the test pass alone.</p>
Class Contrast.Test.Inventory Extends %UnitTest.TestCase
{

Parameter CID = "c-inventory-test-00000000000001";

/// The release id of the tests' own reservations.
Parameter RELEASE = "rel-t-inventory";

/// The id of the live visitor workspace <method>TestRefusals</method> makes for a row of another workspace.
Parameter OTHERWORKSPACE = "v-t-inventory";

/// 1 when <method>OnBeforeAllTests</method> disabled the worker's production item, so it is enabled again afterwards.
Property WorkerHeld As %Boolean [ InitialExpression = 0 ];

/// The lot the tests reserve on.
Property Lot As %String;

/// The lot as the product held it before the tests, written back after each one.
Property First As %DynamicObject;

Method OnBeforeAllTests() As %Status
{
	Set ..WorkerHeld = ..HoldWorker()
	Set ..Lot = ..PickLot()
	If ..Lot = "" Quit $$$ERROR($$$GeneralError, "no lot of the base workspace is free of reservations")
	Set sc = ##class(Contrast.Product.Inventory).Read(..Lot, ..#CID, .httpStatus, .message, .record)
	Quit:$$$ISERR(sc) sc
	If '$IsObject(record) Quit $$$ERROR($$$GeneralError, "lot "_..Lot_" could not be read: "_message)
	Set ..First = record
	Quit $$$OK
}

Method OnAfterOneTest() As %Status
{
	Do ..Unreserve()
	If $IsObject(..First) Do ##class(Contrast.Product.Inventory).Write(..Lot, ..First, ..#CID, .httpStatus, .message)
	Quit $$$OK
}

Method OnAfterAllTests() As %Status
{
	Do ..ReleaseWorker(..WorkerHeld)
	Set ..WorkerHeld = 0
	Quit $$$OK
}

/// One row run by the test pass writes the sum of the lot's active reservations, and only that: the lot reads it back,
/// every other field is as the product held it, and the calls were a read, the whole write and the second read, none
/// inside a transaction.
Method TestReadAndWriteOneLot()
{
	Try {
		Set lot = ..Lot, inventory = "Contrast.Product.Inventory"
		Set sc = $ClassMethod(inventory, "Read", lot, ..#CID, .httpStatus, .message, .record)
		Do $$$AssertStatusOK(sc, "the lot is read")
		Do $$$AssertEquals(httpStatus_" "_message, "200 ", "the read answers 200 with no message")
		Quit:'$$$AssertTrue($IsObject(record), "the read gives the lot record")
		Do $$$AssertEquals(record.uid, lot, "the record is the lot asked for")
		Do $$$AssertTrue('record.%IsDefined("issues"), "the record holds no issues")
		Do $$$AssertEquals(..Reserved(record), "", "the lot holds no reserved quantity before the tests reserve on it")

		Do ..Reserve(record.productId, $ListBuild(3, "active"), $ListBuild(2, "active"), $ListBuild(4, "released"))
		Do $$$AssertEquals(##class(Contrast.Handoff.ReservationMirror).Target("base", ..Generation(), lot), 5, "the target is the sum of the active reservations only")

		Set id = ..Queue(lot)
		Quit:'$$$AssertTrue(id '= "", "a reservation_mirror row is queued for the lot")
		Set log = ..LastLogId()
		Do $$$AssertStatusOK(##class(Contrast.BS.HandoffWorker).TestRun(), "the test pass runs")
		Do $$$AssertEquals(..Row(id, "state")_" "_..Row(id, "productRef")_" ["_..Row(id, "lastError")_"]", "delivered "_lot_" []", "the row is delivered with the lot uid as its product reference")
		Set calls = ..Calls(log, lot)
		Do $$$AssertEquals(calls, "GET 200 tlevel=0,PUT 200 tlevel=0,GET 200 tlevel=0", "a read, the whole write and the second read, each logged once, none inside a transaction (logged: "_calls_")")

		Set sc = $ClassMethod(inventory, "Read", lot, ..#CID, .httpStatus, .message, .after)
		Quit:'$$$AssertTrue($$$ISOK(sc) && $IsObject(after), "the lot is read back")
		Do $$$AssertEquals(..Reserved(after), 5, "the lot reads the target")
		Do $$$AssertEquals(after.%GetTypeOf("quantityReserved"), "number", "the reserved quantity is a number")
		Do $$$AssertEquals(##class(Contrast.Product.Inventory).Difference(record, after, ",recordCreatedTime,lastUpdatedTime,quantityReserved,"), "", "every other field is as the product held it")
		Do $$$AssertEquals(..Column(lot, "quantityReserved"), 5, "the product's own table holds it")

		// The product refuses issues on a write, so a record that holds them is sent without them.
		Set withIssues = {}.%FromJSON(after.%ToJSON())
		Do withIssues.%Set("issues", [])
		Set sc = $ClassMethod(inventory, "Write", lot, withIssues, ..#CID, .httpStatus, .message)
		Do $$$AssertStatusOK(sc, "a record that holds issues is written")
		Do $$$AssertEquals(httpStatus_" "_message, "200 ", "the product takes it with 200, since issues is left out of the body")
		Do $$$AssertTrue(withIssues.%IsDefined("issues"), "the caller's record keeps its issues")
	} Catch ex {
		Do $$$AssertFailure("TestReadAndWriteOneLot raised "_ex.DisplayString())
	}
}

/// A second row for a lot that already reads its target is done after one read, with no write; a later row writes
/// what the reservations are when it runs, not when it was queued.
Method TestSecondRunWritesNothing()
{
	Try {
		Set lot = ..Lot
		Set sc = ##class(Contrast.Product.Inventory).Read(lot, ..#CID, .httpStatus, .message, .record)
		Quit:'$$$AssertTrue($$$ISOK(sc) && $IsObject(record), "the lot is read")
		Set ids = ..Reserve(record.productId, $ListBuild(3, "active"), $ListBuild(2, "active"))
		Set first = ..Queue(lot)
		Do $$$AssertStatusOK(##class(Contrast.BS.HandoffWorker).TestRun(), "the first pass runs")
		Do $$$AssertEquals(..Row(first, "state"), "delivered", "the first row is delivered")
		Set sc = ##class(Contrast.Product.Inventory).Read(lot, ..#CID, .httpStatus, .message, .written)
		Quit:'$$$AssertEquals(..Reserved(written), 5, "the lot reads the target after the first row")

		Set second = ..Queue(lot)
		Set log = ..LastLogId()
		Do $$$AssertStatusOK(##class(Contrast.BS.HandoffWorker).TestRun(), "the second pass runs")
		Do $$$AssertEquals(..Row(second, "state")_" "_..Row(second, "productRef"), "delivered "_lot, "the second row is done, with the lot uid")
		Set calls = ..Calls(log, lot)
		Do $$$AssertEquals(calls, "GET 200 tlevel=0", "the second row reads the lot once and writes nothing (logged: "_calls_")")
		Set sc = ##class(Contrast.Product.Inventory).Read(lot, ..#CID, .httpStatus, .message, .again)
		Do $$$AssertEquals(again.lastUpdatedTime, written.lastUpdatedTime, "the product's record was not written again")

		// The second reservation is released after its row was queued: the row writes what is active when it runs.
		Set third = ..Queue(lot)
		Do ##class(%SQL.Statement).%ExecDirect(, "UPDATE Contrast_Data.Reservation SET state = 'released', releasedAt = ? WHERE %ID = ?", $ZDateTime($ZTimeStamp, 3, 1, 0), $List(ids, 2))
		Set log = ..LastLogId()
		Do $$$AssertStatusOK(##class(Contrast.BS.HandoffWorker).TestRun(), "the third pass runs")
		Do $$$AssertEquals(..Row(third, "state"), "delivered", "the third row is delivered")
		Set calls = ..Calls(log, lot)
		Do $$$AssertEquals(calls, "GET 200 tlevel=0,PUT 200 tlevel=0,GET 200 tlevel=0", "the third row writes (logged: "_calls_")")
		Set sc = ##class(Contrast.Product.Inventory).Read(lot, ..#CID, .httpStatus, .message, .last)
		Do $$$AssertEquals(..Reserved(last), 3, "the lot reads the reservations active when the row ran")
	} Catch ex {
		Do $$$AssertFailure("TestSecondRunWritesNothing raised "_ex.DisplayString())
	}
}

/// The pinned product takes the reserved quantity on its own: a write of it leaves <code>quantityReservedUom</code> as
/// the lot held it, and the check after the write passes, which is what the class parameter records. The check finds a
/// changed field, and no call is made inside a transaction.
Method TestReservedUomBehaviour()
{
	Try {
		Set lot = ..Lot, inventory = "Contrast.Product.Inventory"
		Do $$$AssertEquals($Parameter(inventory, "RESERVEDUOM"), 0, "the reserved quantity is written alone")
		Set sc = $ClassMethod(inventory, "Read", lot, ..#CID, .httpStatus, .message, .record)
		Quit:'$$$AssertTrue($$$ISOK(sc) && $IsObject(record), "the lot is read")
		Set uomBefore = ..Column(lot, "quantityReservedUom")
		Set sc = $ClassMethod(inventory, "SetReserved", lot, 7, record, ..#CID, .httpStatus, .message, .readBack)
		Do $$$AssertStatusOK(sc, "the write and the check after it pass")
		Do $$$AssertEquals(httpStatus_" "_message, "200 ", "the product takes the quantity alone with 200")
		Quit:'$$$AssertTrue($IsObject(readBack), "the second read is given back")
		Do $$$AssertEquals(..Reserved(readBack), 7, "the second read holds the quantity")
		Do $$$AssertEquals(readBack.%Get("quantityReservedUom")_"|"_..Column(lot, "quantityReservedUom"), record.%Get("quantityReservedUom")_"|"_uomBefore, "quantityReservedUom is left as the lot held it")
		Do $$$AssertEquals(..Column(lot, "quantityReserved"), 7, "the product's own table holds the quantity")

		Set changed = {}.%FromJSON(readBack.%ToJSON())
		Do changed.%Set("quantity", readBack.quantity + 1, "number")
		Do $$$AssertEquals(##class(Contrast.Product.Inventory).Difference(readBack, changed, ",recordCreatedTime,lastUpdatedTime,quantityReserved,"), "quantity", "the check names a field that changed")
		Do changed.%Remove("quantity")
		Do $$$AssertEquals(##class(Contrast.Product.Inventory).Difference(readBack, changed, ",recordCreatedTime,lastUpdatedTime,quantityReserved,"), "quantity", "and a field that is gone")

		// The product stores a date-time in its own form: written with milliseconds, it reads back without them, so
		// the second read differs from the record the write started from, and the write reports the field.
		Set expires = readBack.%Get("expirationDate")
		Quit:'$$$AssertTrue(expires?4N1"-"2N1"-"2N1"T"2N1":"2N1":"2N1"Z", "the lot's expiry date reads in whole seconds (read: "_expires_")")
		Set longForm = {}.%FromJSON(readBack.%ToJSON())
		Set longForm.expirationDate = $Extract(expires, 1, *-1)_".000Z"
		Set sc = $ClassMethod(inventory, "SetReserved", lot, 6, longForm, ..#CID, .httpStatus, .message, .normalised)
		Do $$$AssertTrue($$$ISERR(sc) && ($System.Status.GetErrorText(sc) [ """code"":""server_error"""), "a field the product changed on the write is a server_error")
		Do $$$AssertEquals(httpStatus_" "_message, "200 lot "_lot_" field expirationDate changed on write", "the write itself answered 200, and the message names the field")
		Do $$$AssertEquals($Select($IsObject(normalised): normalised.%Get("expirationDate"), 1: "<no record>"), expires, "the second read holds the product's own form")

		Set log = ..LastLogId()
		TStart
		Set sc = $ClassMethod(inventory, "Read", lot, ..#CID, .httpStatus, .message, .inside)
		TRollback 1
		Do $$$AssertTrue($$$ISERR(sc), "a read inside a transaction is refused")
		Do $$$AssertEquals(httpStatus_" "_message, "0 0 no call made: a product call never runs inside a transaction", "nothing is sent, and the message says why")
		Set calls = ..Calls(log, lot)
		Do $$$AssertEquals(calls, "GET 0 tlevel=1", "the refused call is logged with its transaction level (logged: "_calls_")")
	} Catch ex {
		While $TLevel > 0 { TRollback 1 }
		Do $$$AssertFailure("TestReservedUomBehaviour raised "_ex.DisplayString())
	}
}

/// The handler's answers that need no write: cancelled for a row of an earlier generation and failed for a row of
/// another workspace, both before any product call; failed with a plain message while the mirror is off for the
/// installation; and failed for a lot the product does not hold.
Method TestRefusals()
{
	Set had = $Data(^Contrast.Config("reservationMirrorOff"), off) # 10
	Try {
		Set handler = "Contrast.Handoff.ReservationMirror", generation = ..Generation()
		Set row = ..Unsaved(..Lot, generation)
		Set row.generation = generation - 1
		Set log = ..LastLogId()
		Do $$$AssertEquals($ClassMethod(handler, "Run", row, .ref, .message), "cancelled", "a row of an earlier generation is cancelled")
		Do $$$AssertEquals(..Calls(log, ..Lot), "", "and the product is not called")

		// A live workspace other than base: its row is refused before the product is called.
		Set other = ..OtherWorkspace()
		Quit:'$$$AssertTrue(other '= "", "a live workspace other than base is made for the test")
		Set row.workspaceId = other, row.generation = 1
		Set log = ..LastLogId()
		Set answer = $ClassMethod(handler, "Run", row, .ref, .message)
		Do $$$AssertEquals(answer_": "_message, "failed: reservation mirror rows are for the base workspace only", "a row of another workspace fails, and says why")
		Do $$$AssertEquals(..Calls(log, ..Lot), "", "and the product is not called")
		Do ..ForgetWorkspace()

		Set row.workspaceId = "base", row.generation = generation
		Set ^Contrast.Config("reservationMirrorOff") = 1
		Set log = ..LastLogId()
		Set answer = $ClassMethod(handler, "Run", row, .ref, .message)
		Do ..PutBackMirrorOff(had, off)
		Do $$$AssertEquals(answer_": "_message, "failed: reservation mirror is off for this installation", "a row while the mirror is off fails, and says why")
		Do $$$AssertEquals(..Calls(log, ..Lot), "", "and the product is not called")

		Set row.objectId = "no-such-lot-"_$Job
		Set answer = $ClassMethod(handler, "Run", row, .ref, .message)
		Do $$$AssertEquals(answer_" "_$Piece(message, " "), "failed 404", "a lot the product does not hold fails with the product's status")
		Do $$$AssertEquals(ref, "", "and no product reference")
	} Catch ex {
		Do ..PutBackMirrorOff(had, off)
		Do $$$AssertFailure("TestRefusals raised "_ex.DisplayString())
	}
	Do ..ForgetWorkspace()
}

/// An approval still in flight is not counted. While another process holds the workspace lock, as an approval does
/// until its commit, with an active reservation on the lot written in a transaction it has not committed, the handler
/// answers not_yet before any product call. Once that transaction rolls back, the row writes the committed
/// reservations alone.
Method TestUncommittedNotCounted()
{
	Set saved = ##class(Contrast.Test.API).SaveSettings("CONTRAST_LOCK_WAIT_SECONDS")
	Set child = ""
	Try {
		Set lot = ..Lot, generation = ..Generation(), handler = "Contrast.Handoff.ReservationMirror"
		Set sc = ##class(Contrast.Product.Inventory).Read(lot, ..#CID, .httpStatus, .message, .record)
		Quit:'$$$AssertTrue($$$ISOK(sc) && $IsObject(record), "the lot is read")
		Do ..Reserve(record.productId, $ListBuild(3, "active"))
		Do ##class(Contrast.Test.API).PutSetting("CONTRAST_LOCK_WAIT_SECONDS", "1")
		Kill ^IRIS.Temp.ContrastInventoryTest
		Do $System.Event.Clear($Job)
		Job ##class(Contrast.Test.Inventory).Uncommitted(lot, record.productId, generation, 4, $Job)
		Set child = $ZChild
		Do $$$AssertEquals($System.Event.Wait("", 20), 1, "the other process is ready")
		Quit:'$$$AssertEquals($Get(^IRIS.Temp.ContrastInventoryTest("held")), 1, "it holds the workspace lock and an uncommitted reservation of 4 on the lot")
		Do $$$LogMessage("read with no lock now, the target would be "_$ClassMethod(handler, "Target", "base", generation, lot))

		Set row = ..Unsaved(lot, generation)
		Set log = ..LastLogId()
		Set answer = $ClassMethod(handler, "Run", row, .ref, .message)
		Do $$$AssertEquals(answer_": "_message, "not_yet: the workspace is busy, so the reserved quantity is read again on the next attempt", "while the approval is in flight the handler answers not yet")
		Do $$$AssertEquals(..Calls(log, lot)_"|"_ref, "|", "before any product call, with no product reference")

		Do $System.Event.Signal(child)
		Do $$$AssertEquals($System.Event.Wait("", 20), 1, "the other process rolled its approval back and let the lock go")
		Set child = ""
		Set answer = $ClassMethod(handler, "Run", row, .ref, .message)
		Do $$$AssertEquals(answer_" "_ref_" ["_message_"]", "done "_lot_" []", "the next attempt is done")
		Set sc = ##class(Contrast.Product.Inventory).Read(lot, ..#CID, .httpStatus, .message, .after)
		Do $$$AssertEquals(..Reserved(after), 3, "the lot reads the committed reservations alone")
	} Catch ex {
		Do $$$AssertFailure("TestUncommittedNotCounted raised "_ex.DisplayString())
	}
	If child '= "" Do $System.Event.Signal(child), $System.Event.Wait("", 20)
	Kill ^IRIS.Temp.ContrastInventoryTest
	Do ##class(Contrast.Test.API).RestoreSettings(saved)
}

/// Run as a job by <method>TestUncommittedNotCounted</method>, as an approval in flight: takes the base workspace
/// lock, writes one active reservation of <var>quantity</var> on the lot in a transaction, notes whether both held,
/// signals <var>parent</var>, waits for its signal (30 seconds at most), rolls the transaction back, lets the lock go
/// and signals again.
ClassMethod Uncommitted(lot As %String, partId As %String, generation As %Integer, quantity As %Integer, parent As %Integer)
{
	Set held = 0
	If ##class(Contrast.Workspace).Lock("base") {
		TStart
		Set one = ##class(Contrast.Data.Reservation).%New()
		Set one.workspaceId = "base", one.generation = generation, one.releaseId = ..#RELEASE, one.orderId = "t-inventory-in-flight"
		Set one.lotId = lot, one.partId = partId, one.quantity = quantity, one.state = "active", one.createdAt = $ZDateTime($ZTimeStamp, 3, 1, 0)
		Set held = $$$ISOK(one.%Save())
	}
	Set ^IRIS.Temp.ContrastInventoryTest("held") = held
	Do $System.Event.Signal(parent)
	Do $System.Event.Wait("", 30)
	While $TLevel > 0 { TRollback 1 }
	Do ##class(Contrast.Workspace).Unlock("base")
	Do $System.Event.Signal(parent)
}

/// Sets the installation's switch-off entry back as it was: its value when it had one, otherwise no entry.
ClassMethod PutBackMirrorOff(had As %Boolean, value As %String)
{
	If had {
		Set ^Contrast.Config("reservationMirrorOff") = value
	} Else {
		Kill ^Contrast.Config("reservationMirrorOff")
	}
}

/// The id of the tests' own visitor workspace, made as a copy of the base workspace's row at generation 1, active;
/// "" when it could not be saved. It holds no plan, audit or reservation, and is removed by
/// <method>ForgetWorkspace</method>.
ClassMethod OtherWorkspace() As %String
{
	Do ..ForgetWorkspace()
	Set base = ##class(Contrast.Data.Workspace).KeyIdxOpen("base")
	Quit:'$IsObject(base) ""
	Set ws = base.%ConstructClone()
	Set ws.id = ..#OTHERWORKSPACE, ws.kind = "visitor", ws.visitorId = "t-inventory", ws.generation = 1, ws.state = "active"
	Quit $Select($$$ISOK(ws.%Save()): ws.id, 1: "")
}

/// Removes the tests' visitor workspace row, if there is one.
ClassMethod ForgetWorkspace()
{
	Do ##class(%SQL.Statement).%ExecDirect(, "DELETE FROM Contrast_Data.Workspace WHERE id = ?", ..#OTHERWORKSPACE)
}

/// A lot of the 120 with no reservation in the base workspace, and no reserved quantity in the product: the first by uid.
ClassMethod PickLot() As %String
{
	Set rs = ##class(%SQL.Statement).%ExecDirect(, "SELECT uid FROM SC_Data.ProductInventory WHERE quantityReserved IS NULL ORDER BY uid")
	If rs.%SQLCODE < 0 Throw ##class(%Exception.SQL).CreateFromSQLCODE(rs.%SQLCODE, rs.%Message)
	Set found = ""
	While rs.%Next() {
		Set held = ##class(%SQL.Statement).%ExecDirect(, "SELECT COUNT(*) AS n FROM Contrast_Data.Reservation WHERE workspaceId = 'base' AND lotId = ?", rs.uid)
		If held.%Next(), held.n = 0 {
			Set found = rs.uid
			Quit
		}
	}
	Quit found
}

/// The base workspace's current generation.
ClassMethod Generation() As %Integer
{
	Set rs = ##class(%SQL.Statement).%ExecDirect(, "SELECT generation FROM Contrast_Data.Workspace WHERE id = 'base'")
	Quit $Select(rs.%Next(): rs.generation, 1: "")
}

/// Writes the tests' reservations on the lot in the base workspace's current generation, one per argument, each a list
/// of the quantity and the state, and returns their row ids as a list.
Method Reserve(partId As %String, items... As %List) As %List
{
	Set ids = "", generation = ..Generation(), now = $ZDateTime($ZTimeStamp, 3, 1, 0)
	For i = 1:1:$Get(items) {
		Set one = ##class(Contrast.Data.Reservation).%New()
		Set one.workspaceId = "base", one.generation = generation, one.releaseId = ..#RELEASE
		Set one.orderId = "t-inventory-order-"_i, one.lotId = ..Lot, one.partId = partId
		Set one.quantity = $List(items(i), 1), one.state = $List(items(i), 2), one.createdAt = now
		Set:one.state="released" one.releasedAt = now
		$$$ThrowOnError(one.%Save())
		Set ids = ids_$ListBuild(one.%Id())
	}
	Quit ids
}

/// Removes the tests' reservations.
ClassMethod Unreserve()
{
	Do ##class(%SQL.Statement).%ExecDirect(, "DELETE FROM Contrast_Data.Reservation WHERE workspaceId = 'base' AND releaseId = ?", ..#RELEASE)
}

/// Queues one reservation_mirror row for the lot in the base workspace, as a release does, and returns its id.
ClassMethod Queue(lot As %String) As %String
{
	TStart
	Set id = ##class(Contrast.Handoff).Enqueue("base", ..Generation(), "reservation_mirror", "product_lot", lot, {}, ..#CID)
	TCommit
	Quit id
}

/// A reservation_mirror row in memory, never saved, for the handler's answers that write nothing.
ClassMethod Unsaved(lot As %String, generation As %Integer) As Contrast.Data.Handoff
{
	Set row = ##class(Contrast.Data.Handoff).%New()
	Set row.workspaceId = "base", row.generation = generation, row.targetGeneration = generation, row.id = "ho-t-inventory"
	Set row.kind = "reservation_mirror", row.state = "running", row.objectType = "product_lot", row.objectId = lot
	Set row.payload = "{}", row.attempts = 1, row.correlationId = ..#CID
	Quit row
}

/// A column of a base workspace hand-off row, read by SQL.
ClassMethod Row(id As %String, column As %String) As %String
{
	Set rs = ##class(%SQL.Statement).%ExecDirect(, "SELECT "_column_" AS v FROM Contrast_Data.Handoff WHERE workspaceId = 'base' AND id = ?", id)
	Quit $Select(rs.%Next(): rs.v, 1: "<no row>")
}

/// A column of the lot in the product's own table.
ClassMethod Column(lot As %String, column As %String) As %String
{
	Set rs = ##class(%SQL.Statement).%ExecDirect(, "SELECT "_column_" AS v FROM SC_Data.ProductInventory WHERE uid = ?", lot)
	Quit $Select(rs.%Next(): rs.v, 1: "<no row>")
}

/// The reserved quantity a lot record shows, "" when it shows none.
ClassMethod Reserved(record As %DynamicObject) As %String
{
	Quit:'$IsObject(record) "<no record>"
	Quit record.%Get("quantityReserved")
}

/// The newest event log id.
ClassMethod LastLogId() As %Integer
{
	Set rs = ##class(%SQL.Statement).%ExecDirect(, "SELECT MAX(ID) AS newest FROM Ens_Util.Log")
	Quit $Select(rs.%Next(): +rs.newest, 1: 0)
}

/// The product calls on the lot logged after event log id <var>after</var>, in order: the method, the HTTP status and
/// the transaction level of each, joined by commas.
ClassMethod Calls(after As %Integer, lot As %String) As %String
{
	Set out = ""
	Set rs = ##class(%SQL.Statement).%ExecDirect(, "SELECT Text FROM Ens_Util.Log WHERE ID > ? AND SourceMethod = 'product_call' ORDER BY ID", after)
	While rs.%Next() {
		Set detail = {}.%FromJSON(rs.Text).detail
		Continue:detail'[("/productinventories/"_lot_" ")
		Set out = out_$Select(out = "": "", 1: ",")_$Piece(detail, " ", 1)_" "_$Piece(detail, " ", 3)_" "_$Piece(detail, " ", 5)
	}
	Quit out
}

/// Holds the hand-off worker by the release tests' hold, <method>Contrast.Test.Release.HoldWorker</method>:
/// it returns once the item's job has stopped, and says so in the test's output when it did not. Returns 1 when it
/// disabled the item, so that <method>ReleaseWorker</method> enables it again.
ClassMethod HoldWorker() As %Boolean
{
	Quit ##class(Contrast.Test.Release).HoldWorker()
}

/// Enables the worker's item again when <method>HoldWorker</method> disabled it.
ClassMethod ReleaseWorker(held As %Boolean)
{
	Do ##class(Contrast.Test.Release).ReleaseWorker(held)
}

}
