/// Tests of the lot Contrast adds to the product's inventory for a receipt recorded in the base workspace
/// (<class>Contrast.Handoff.ReceiptMirror</class>): the lot written whole with the receipt's figures, a second run that
/// writes nothing, the reserved quantity of Contrast's reservations on it, a reset that takes it out again (once or
/// twice before the worker runs), nothing written while the mirror is off or for a practice workspace, and the plan,
/// the data check and the readiness that never count it.
/// <p>They need the base workspace with the mirror on, test mode 1 and the product's lots as the supplied files load
/// them, on an instance of their own. Each test starts with a reset of the base workspace, so the 117 packs of candy
/// canes are on their way, and the last one leaves it reset with no lot of ours in the product. The worker's
/// production item is held while they run, so the rows are run by the test pass alone.</p>
Class Contrast.Test.ReceiptMirror Extends %UnitTest.TestCase
{

Parameter CID = "c-receipt-mirror-test-000000001";

/// The 117 packs of candy canes the guide records at step 7.
Parameter SHIPMENT = "a91f55ee-528e-43a5-9dfc-97b445ea05e6";

Parameter PART = "PART001";

Parameter QUANTITY = 117;

Parameter EXPIRY = "2028-12-31";

/// 1 when <method>OnBeforeAllTests</method> disabled the worker's production item.
Property WorkerHeld As %Boolean [ InitialExpression = 0 ];

/// The plan digest of the base workspace's generation as a reset leaves it: the supplied Friday.
Property Fresh As %String;

Method OnBeforeAllTests() As %Status
{
	Set ..WorkerHeld = ##class(Contrast.Test.Release).HoldWorker()
	Set sc = ..Reset()
	Quit:$$$ISERR(sc) sc
	Do ..Passes()
	Set ..Fresh = ..Digest(.sc)
	Quit sc
}

Method OnAfterAllTests() As %Status
{
	Do ..Reset(), ..Passes()
	Do ##class(Contrast.Test.Release).ReleaseWorker(..WorkerHeld)
	Set ..WorkerHeld = 0
	Quit $$$OK
}

/// A lot whose uid starts <code>contrast-</code> is left out of the plan, the data check and readiness: with one in
/// the product, the plan of the supplied Friday is the same plan, the product's lots still count as the 120 of the
/// file, and stage data is still ready. A lot whose uid starts the same in capitals is the product's own and counted.
Method TestPlanIgnoresOurLots()
{
	Set uid = "contrast-t-receipt-mirror-"_$Job
	Try {
		If '$$$AssertStatusOK(..Reset(), "setup: a fresh generation") Quit
		Set before = ..Digest()
		Do $$$AssertEquals(before, ..Fresh, "setup: the plan of the supplied Friday")
		Set lot = {"uid": (uid), "productId": (..#PART), "siteLocationId": (##class(Contrast.Setup).Setting("CONTRAST_LOCATION_ID")), "quantity": 117, "expirationDate": "2028-12-31T00:00:00Z"}
		Set sc = ##class(Contrast.Product.Inventory).Create(lot, ..#CID, .httpStatus, .message, .created)
		If '$$$AssertTrue($$$ISOK(sc) && (httpStatus >= 200) && (httpStatus <= 299), "the product takes a lot of ours ("_httpStatus_" "_message_")") Quit
		Do $$$AssertEquals(..Count("SELECT COUNT(*) FROM SC_Data.ProductInventory WHERE %EXACT(uid) = ?", uid), 1, "the product's table holds it")
		Do $$$AssertEquals(..Digest(), before, "the plan with it is the plan without it")
		Do $$$AssertTrue(##class(Contrast.Stage.Data).Ready(.detail), "stage data is still ready ("_$Get(detail)_")")
		Do $$$AssertStatusOK(##class(Contrast.Stage.Data).Counts(.counts), "the tables are counted")
		Set files = ##class(Contrast.Import.Check).Files().%GetIterator(), rows = ""
		While files.%GetNext(, .file) { Set:file.table="ProductInventory" rows = file.rows }
		Do $$$AssertEquals(counts.ProductInventory, rows, "the product's lots count as the file's rows")
		Do $$$AssertEquals(##class(Contrast.Handoff.ReceiptMirror).NotOurs("i"), "NOT (%EXACT(i.uid) %STARTSWITH 'contrast-')", "the one condition, case kept")
		Do $$$AssertEquals(..Count("SELECT COUNT(*) FROM SC_Data.ProductInventory WHERE %EXACT(uid) = ? AND "_##class(Contrast.Handoff.ReceiptMirror).NotOurs(), $ZConvert(uid, "U")), 0, "a lot in capitals is not ours by the condition's case alone")
	} Catch ex {
		Do $$$AssertStatusOK(ex.AsStatus(), "the test ran to its end")
	}
	Do ##class(Contrast.Product.Inventory).Delete(uid, ..#CID, .httpStatus, .message)
}

/// A receipt recorded in the base workspace queues one <code>receipt_mirror</code> row for its lot, and the worker's
/// pass makes the product hold the lot: the receipt's ingredient, quantity and expiry, the shipment's destination as
/// its location, Contrast's lot id as its lot number and nothing reserved. The plan made with the lot in the product
/// is the plan the receipt published.
Method TestWritesTheLot()
{
	Try {
		Set uid = ..Received()
		Quit:uid=""
		Set row = ..Newest(uid)
		Do $$$AssertEquals($ListGet(row, 2), "queued", "the receipt queued its lot's row")
		Do ..Passes()
		Do $$$AssertEquals(..State(uid), "delivered", "the row is delivered ("_..Column(uid, "lastError")_")")
		Set sc = ##class(Contrast.Product.Inventory).Read(uid, ..#CID, .httpStatus, .message, .record)
		If '$$$AssertTrue($$$ISOK(sc) && (httpStatus = 200) && $IsObject(record), "the product holds the lot ("_httpStatus_" "_message_")") Quit
		Do $$$AssertEquals(record.uid, uid, "under the uid sent, case kept")
		Do $$$AssertEquals(record.productId, ..#PART, "the receipt's ingredient")
		Do $$$AssertEquals(+record.quantity, ..#QUANTITY, "the receipt's quantity")
		Do $$$AssertEquals($Extract(record.expirationDate, 1, 10), ..#EXPIRY, "the expiry entered")
		Do $$$AssertEquals(record.siteLocationId, ..Count("SELECT destinationLocationId FROM SC_Data.SupplyShipment WHERE uid = ?", ..#SHIPMENT), "the shipment's destination")
		Do $$$AssertEquals(record.lotNumber, ..LotId(uid), "Contrast's lot id as its lot number")
		Do $$$AssertEquals(+record.%Get("quantityReserved"), 0, "nothing reserved on it")
		Do $$$AssertEquals(..Digest(), ..Published(), "the plan with the lot in the product is the plan the receipt published")
	} Catch ex {
		Do $$$AssertStatusOK(ex.AsStatus(), "the test ran to its end")
	}
}

/// A second row for a lot the product already holds as wanted is done after one read, with no write.
Method TestSecondRunWritesNothing()
{
	Try {
		Set uid = ..Received()
		Quit:uid=""
		Do ..Passes()
		If '$$$AssertEquals(..State(uid), "delivered", "setup: the lot is written") Quit
		Set id = ..Queue(uid), log = ..LastLogId()
		Do ..Passes()
		Do $$$AssertEquals(..Row(id, "state"), "delivered", "the second row is delivered")
		Do $$$AssertEquals(..Calls(log, uid), "GET 200", "with one read and no write")
	} Catch ex {
		Do $$$AssertStatusOK(ex.AsStatus(), "the test ran to its end")
	}
}

/// Reservations on the received lot are written as its reserved quantity, the sum of the active ones read from
/// Contrast's own reservations, by the same kind of row a release queues for a received lot.
Method TestReservedOnTheReceivedLot()
{
	Try {
		Set uid = ..Received()
		Quit:uid=""
		Do ..Passes()
		Set lotId = ..LotId(uid), generation = ..Generation(), now = $ZDateTime($ZTimeStamp, 3, 1, 0)
		For q = 3, 5 {
			Set one = ##class(Contrast.Data.Reservation).%New()
			Set one.workspaceId = "base", one.generation = generation, one.releaseId = "rel-t-receipt-mirror"
			Set one.orderId = "t-receipt-mirror-"_q, one.lotId = lotId, one.partId = ..#PART
			Set one.quantity = q, one.state = "active", one.createdAt = now
			$$$ThrowOnError(one.%Save())
		}
		Set want = ..Count("SELECT SUM(quantity) FROM Contrast_Data.Reservation WHERE workspaceId = 'base' AND generation = ? AND lotId = ? AND state = 'active'", generation, lotId)
		Do ..Queue(uid), ..Passes()
		Do $$$AssertEquals(..State(uid), "delivered", "the row is delivered ("_..Column(uid, "lastError")_")")
		Set sc = ##class(Contrast.Product.Inventory).Read(uid, ..#CID, .httpStatus, .message, .record)
		If '$$$AssertTrue($$$ISOK(sc) && $IsObject(record), "the lot reads") Quit
		Do $$$AssertEquals(+record.quantityReserved, +want, "its reserved quantity is Contrast's active reservations on it")
		Do $$$AssertEquals(+record.quantity, ..#QUANTITY, "and its quantity is still the receipt's")
		// Contrast's own reservations on lots the product holds now count the received lot by its product uid.
		Set held = ##class(Contrast.API.ProductHeld).Group("lots", ##class(Contrast.Workspace).Context("base"), ..#CID)
		Do $$$AssertEquals(held.lots.contrast.units >= want, 1, "the lots group counts the reservations on the received lot")
	} Catch ex {
		Do $$$AssertStatusOK(ex.AsStatus(), "the test ran to its end")
	}
	Do ##class(%SQL.Statement).%ExecDirect(, "DELETE FROM Contrast_Data.Reservation WHERE workspaceId = 'base' AND releaseId = 'rel-t-receipt-mirror'")
}

/// A reset takes the receipt out of the plan at once, before the worker runs: the new generation's plan is the plan
/// of the supplied Friday with the lot still in the product. The reset queues the lot's removal, and the worker's
/// pass deletes it from the product.
Method TestResetRemovesTheLot()
{
	Try {
		Set uid = ..Received()
		Quit:uid=""
		Do ..Passes()
		If '$$$AssertEquals(..State(uid), "delivered", "setup: the lot is written") Quit
		If '$$$AssertStatusOK(..Reset(), "the reset") Quit
		Do $$$AssertEquals(..Count("SELECT COUNT(*) FROM SC_Data.ProductInventory WHERE %EXACT(uid) = ?", uid), 1, "the product still holds the lot before the worker runs")
		Do $$$AssertEquals(..Digest(), ..Fresh, "and the plan is the supplied Friday's")
		Do $$$AssertEquals($ListGet(..Newest(uid), 2), "queued", "the reset queued the lot's removal")
		Do ..Passes()
		Do $$$AssertEquals(..State(uid), "delivered", "the removal is delivered")
		Set sc = ##class(Contrast.Product.Inventory).Read(uid, ..#CID, .httpStatus, .message, .record)
		Do $$$AssertEquals(httpStatus, 404, "the product no longer holds the lot")
		Do $$$AssertEquals(..Count("SELECT COUNT(*) FROM SC_Data.ProductInventory WHERE %EXACT(uid) %STARTSWITH 'contrast-'"), 0, "nor any lot of ours")
		Do $$$AssertTrue(##class(Contrast.Stage.Data).Ready(.detail), "stage data is ready ("_$Get(detail)_")")
	} Catch ex {
		Do $$$AssertStatusOK(ex.AsStatus(), "the test ran to its end")
	}
}

/// Two resets before the worker runs remove the lot with one delete and no error: the first reset's removal is
/// cancelled by the second, which queues it again.
Method TestResetTwiceRemovesTheLot()
{
	Try {
		Set uid = ..Received()
		Quit:uid=""
		Do ..Passes()
		If '$$$AssertEquals(..State(uid), "delivered", "setup: the lot is written") Quit
		If '$$$AssertStatusOK(..Reset(), "the first reset") Quit
		If '$$$AssertStatusOK(..Reset(), "the second reset") Quit
		Do $$$AssertEquals(..Count("SELECT COUNT(*) FROM Contrast_Data.Handoff WHERE workspaceId = 'base' AND kind = 'receipt_mirror' AND objectId = ? AND state = 'queued'", uid), 1, "one removal is queued")
		Set log = ..LastLogId()
		Do ..Passes()
		Do $$$AssertEquals(..State(uid), "delivered", "it is delivered ("_..Column(uid, "lastError")_")")
		Set calls = ..Calls(log, uid)
		Do $$$AssertEquals($Length(calls, "DELETE"), 2, "with one delete ("_calls_")")
		Set sc = ##class(Contrast.Product.Inventory).Read(uid, ..#CID, .httpStatus, .message, .record)
		Do $$$AssertEquals(httpStatus, 404, "the product no longer holds the lot")
		Do $$$AssertEquals(..Count("SELECT COUNT(*) FROM Contrast_Data.Handoff WHERE workspaceId = 'base' AND kind = 'receipt_mirror' AND objectId = ? AND state = 'failed'", uid), 0, "no row failed")
	} Catch ex {
		Do $$$AssertStatusOK(ex.AsStatus(), "the test ran to its end")
	}
}

/// With the mirror off for this installation a receipt queues no row and the product holds no lot of it; the
/// receipt's answer says so, and a row of another workspace is refused before any product call.
Method TestMirrorOffWritesNothing()
{
	Set node = $Name(^Contrast.Config("reservationMirrorOff")), had = $Data(@node, kept) # 2
	Try {
		If '$$$AssertStatusOK(..Reset(), "setup: a fresh generation") Quit
		Set @node = 1
		Do $$$AssertEquals(##class(Contrast.Release).ProductWrite("base").%ToJSON(), "{""writes"":false,""why"":""off""}", "the answer says off")
		Set sc = ##class(Contrast.Release).TestReceipt("base", ..#SHIPMENT, [{"partId": (..#PART), "quantity": (..#QUANTITY), "expiryDate": (..#EXPIRY)}])
		If '$$$AssertStatusOK(sc, "the receipt is recorded") Quit
		Do $$$AssertEquals(..Count("SELECT COUNT(*) FROM Contrast_Data.Handoff WHERE workspaceId = 'base' AND kind = 'receipt_mirror' AND generation = ?", ..Generation()), 0, "no row is queued")
		Do ..Passes()
		Do $$$AssertEquals(..Count("SELECT COUNT(*) FROM SC_Data.ProductInventory WHERE %EXACT(uid) %STARTSWITH 'contrast-'"), 0, "the product holds no lot of ours")
		If had { Set @node = kept } Else { Kill @node }
		Do $$$AssertEquals(##class(Contrast.Release).ProductWrite("base").%ToJSON(), "{""writes"":true,""why"":null}", "with it on, the base workspace writes")
		Do $$$AssertEquals(##class(Contrast.Release).ProductWrite("visitor").%ToJSON(), "{""writes"":false,""why"":""practice""}", "a practice workspace never does")
	} Catch ex {
		Do $$$AssertStatusOK(ex.AsStatus(), "the test ran to its end")
	}
	If had { Set @node = kept } Else { Kill @node }
}

/// A row of a practice workspace is refused before any product call, and adds no lot.
Method TestVisitorWritesNothing()
{
	Try {
		Set row = ##class(Contrast.Data.Handoff).%New()
		Set row.workspaceId = "v-t-receipt-mirror", row.generation = 1, row.targetGeneration = 1, row.id = "ho-t-receipt-mirror"
		Set row.kind = "receipt_mirror", row.state = "running", row.objectType = "product_lot", row.objectId = "contrast-rc-1-1-PART001"
		Set row.payload = "{}", row.attempts = 1, row.correlationId = ..#CID
		Set log = ..LastLogId()
		Set result = ##class(Contrast.Handoff.ReceiptMirror).Run(row, .ref, .message)
		Do $$$AssertTrue((result = "cancelled") || (result = "failed"), "the row is not done ("_result_": "_message_")")
		Do $$$AssertEquals(..Calls(log, "contrast-rc-1-1-PART001"), "", "and no product call was made")
	} Catch ex {
		Do $$$AssertStatusOK(ex.AsStatus(), "the test ran to its end")
	}
}

/// A receipt recorded in a visitor's practice workspace queues no <code>receipt_mirror</code> row, and after the
/// worker's passes the product holds no lot of ours.
Method TestVisitorReceiptQueuesNothing()
{
	Try {
		If '$$$AssertStatusOK(..Reset(), "setup: a fresh generation") Quit
		Quit:'$$$AssertStatusOK(##class(Contrast.Workspace).IssueVisitor("198.51.100.82", ..#CID, .visitor, .token, .planId), "a visitor is admitted")
		Quit:'$$$AssertStatusOK(##class(Contrast.Workspace).VisitorWorkspace(visitor, "friday", ..#CID, .ws), "its Friday workspace is made")
		Set sc = ##class(Contrast.Release).TestReceipt(ws, ..#SHIPMENT, [{"partId": (..#PART), "quantity": (..#QUANTITY), "expiryDate": (..#EXPIRY)}])
		If '$$$AssertStatusOK(sc, "the visitor's receipt is recorded in "_ws) Quit
		Do $$$AssertEquals(..Count("SELECT COUNT(*) FROM Contrast_Data.Handoff WHERE workspaceId = ? AND kind = 'receipt_mirror'", ws), 0, "no row is queued")
		Do ..Passes()
		Do $$$AssertEquals(..Count("SELECT COUNT(*) FROM SC_Data.ProductInventory WHERE %EXACT(uid) %STARTSWITH 'contrast-'"), 0, "the product holds no lot of ours")
	} Catch ex {
		Do $$$AssertStatusOK(ex.AsStatus(), "the test ran to its end")
	}
}

/// The group <code>receipts</code> of <code>GET /product-held/{group}</code> follows the lot: being added before the
/// worker runs, in the product's inventory after it, being removed after a reset, and gone; practice in another
/// workspace and off while the mirror is off, with nothing read.
Method TestReceiptsGroup()
{
	Set node = $Name(^Contrast.Config("reservationMirrorOff")), had = $Data(@node, kept) # 2
	Try {
		Set uid = ..Received()
		Quit:uid=""
		Set item = ..Item(uid, .group)
		Do $$$AssertEquals(group.mirrored_" "_item.state_" "_item.quantity_" "_item.expiryDate, "1 adding 117 "_..#EXPIRY, "being added, with the receipt's figures")
		Do $$$AssertEquals(group.lots_" "_group.units, "0 0", "while the product holds none of it")
		Do ..Passes()
		Set item = ..Item(uid, .group)
		Do $$$AssertEquals(item.state_" "_item.productId_" "_item.reserved, "written "_..#PART_" 0", "in the product's inventory once written")
		Do $$$AssertEquals(group.lots_" "_group.units, "1 "_..#QUANTITY, "one lot of 117 units")
		If '$$$AssertStatusOK(..Reset(), "the reset") Quit
		Set item = ..Item(uid, .group)
		Do $$$AssertEquals(item.state, "removing", "being removed after a reset")
		Do ..Passes()
		Set item = ..Item(uid, .group)
		Do $$$AssertEquals(group.items.%Size()_" "_group.lots, "0 0", "and gone once removed")
		Set answer = ##class(Contrast.API.ProductHeld).Group("receipts", {"workspaceId": "v-t-receipt-mirror", "generation": 1}, ..#CID)
		Do $$$AssertEquals(answer.receipts.mirrored_" "_answer.receipts.why, "0 practice", "practice in another workspace")
		Set @node = 1
		Set answer = ##class(Contrast.API.ProductHeld).Group("receipts", ##class(Contrast.Workspace).Context("base"), ..#CID)
		Do $$$AssertEquals(answer.receipts.mirrored_" "_answer.receipts.why, "0 off", "off while the mirror is off")
		Do $$$AssertEquals(answer.readFrom.%ToJSON(), "[""SC_Data.ProductInventory""]", "read from the product's table")
	} Catch ex {
		Do $$$AssertStatusOK(ex.AsStatus(), "the test ran to its end")
	}
	If had { Set @node = kept } Else { Kill @node }
}

/// The receipts group's item for the lot now, with the group in <var>group</var>; an empty object when it lists none.
ClassMethod Item(uid As %String, Output group As %DynamicObject) As %DynamicObject
{
	Set group = ##class(Contrast.API.ProductHeld).Group("receipts", ##class(Contrast.Workspace).Context("base"), ..#CID).receipts
	Set iter = group.items.%GetIterator()
	While iter.%GetNext(, .item) { Quit:item.uid=uid }
	Quit $Select($IsObject($Get(item)) && (item.uid = uid): item, 1: {})
}

/// Records the guide's receipt in the base workspace's generation and returns its lot's product uid, or "" with a
/// failure.
Method Received() As %String
{
	If '$$$AssertStatusOK(..Reset(), "setup: a fresh generation") Quit ""
	Set sc = ##class(Contrast.Release).TestReceipt("base", ..#SHIPMENT, [{"partId": (..#PART), "quantity": (..#QUANTITY), "expiryDate": (..#EXPIRY)}])
	If '$$$AssertStatusOK(sc, "setup: the receipt is recorded") Quit ""
	Set lotId = ..Count("SELECT %EXACT(lotId) FROM Contrast_Data.ReceiptLine WHERE workspaceId = 'base' AND generation = ? AND partId = ?", ..Generation(), ..#PART)
	If '$$$AssertTrue(lotId '= "", "setup: its line") Quit ""
	Quit ##class(Contrast.Handoff.ReceiptMirror).ProductUid(lotId)
}

/// Resets the base workspace as <code>POST /workspace/reset</code> does, with no key.
ClassMethod Reset() As %Status
{
	Set generation = ..Generation()
	Kill ^||Contrast.Request
	Set ^||Contrast.Request("cid") = ..#CID, ^||Contrast.Request("workspaceId") = "base"
	Set ^||Contrast.Request("generation") = generation, ^||Contrast.Request("carried") = generation
	Set w = {"workspaceId": "base", "kind": "base", "scenario": "friday", "state": "active", "revision": 0, "readOnly": false}
	Do w.%Set("generation", generation, "number")
	Set sc = ##class(Contrast.Workspace).Reset(w, {}, .answer, .answered)
	Kill ^||Contrast.Request
	Quit sc
}

/// Passes of the worker's test hook, until no hand-off of the base workspace is queued and due, at most 40.
ClassMethod Passes()
{
	For i = 1:1:40 {
		Quit:..Count("SELECT COUNT(*) FROM Contrast_Data.Handoff WHERE workspaceId = 'base' AND state = 'queued' AND nextAttemptAt <= ?", $ZDateTime($ZTimeStamp, 3, 1, 0))=0
		Do ##class(Contrast.BS.HandoffWorker).TestRun()
	}
}

/// The plan the engine makes now for the base workspace's generation: its digest.
ClassMethod Digest(Output sc As %Status) As %String
{
	Set sc = ##class(Contrast.Engine).Plan("base", ..Generation(), ..#CID, .plan, .durationMs, .input)
	Quit $Select($$$ISOK(sc) && $IsObject(plan): plan.planDigest, 1: "")
}

/// The digest of the plan the base workspace holds as current.
ClassMethod Published() As %String
{
	Quit ..Count("SELECT r.planDigest FROM Contrast_Data.PlanRun r, Contrast_Data.Workspace w WHERE w.id = 'base' AND r.workspaceId = 'base' AND r.id = w.currentPlanId")
}

/// Queues one <code>receipt_mirror</code> row for the lot, as a release on it does, and returns its id.
ClassMethod Queue(uid As %String) As %String
{
	TStart
	Set id = ##class(Contrast.Handoff).Enqueue("base", ..Generation(), "receipt_mirror", "product_lot", uid, {}, ..#CID)
	TCommit
	Quit id
}

/// The id and the state of the newest <code>receipt_mirror</code> row of the lot, as a list.
ClassMethod Newest(uid As %String) As %List
{
	Set rs = ##class(%SQL.Statement).%ExecDirect(, "SELECT TOP 1 id, state FROM Contrast_Data.Handoff WHERE workspaceId = 'base' AND kind = 'receipt_mirror' AND objectId = ? ORDER BY createdAt DESC, ID DESC", uid)
	Quit $Select(rs.%Next(): $ListBuild(rs.id, rs.state), 1: "")
}

/// The state of the newest row of the lot.
ClassMethod State(uid As %String) As %String
{
	Quit $ListGet(..Newest(uid), 2)
}

/// A column of the newest row of the lot.
ClassMethod Column(uid As %String, column As %String) As %String
{
	Quit ..Row($ListGet(..Newest(uid)), column)
}

/// A column of a base workspace hand-off row.
ClassMethod Row(id As %String, column As %String) As %String
{
	Quit ..Count("SELECT "_column_" FROM Contrast_Data.Handoff WHERE workspaceId = 'base' AND id = ?", id)
}

/// Contrast's lot id of a product uid of ours, from the current generation's receipt lines.
ClassMethod LotId(uid As %String) As %String
{
	Set rs = ##class(%SQL.Statement).%ExecDirect(, "SELECT %EXACT(lotId) AS lotId FROM Contrast_Data.ReceiptLine WHERE workspaceId = 'base' AND generation = ?", ..Generation())
	Set found = ""
	While (found = "") && rs.%Next() {
		Set:##class(Contrast.Handoff.ReceiptMirror).ProductUid(rs.lotId)=uid found = rs.lotId
	}
	Quit found
}

/// The base workspace's current generation.
ClassMethod Generation() As %Integer
{
	Quit ..Count("SELECT generation FROM Contrast_Data.Workspace WHERE id = 'base'")
}

/// The first column of the first row of <var>sql</var>, or "".
ClassMethod Count(sql As %String, args...) As %String
{
	Set rs = ##class(%SQL.Statement).%ExecDirect(, sql, args...)
	If rs.%SQLCODE < 0 Throw ##class(%Exception.SQL).CreateFromSQLCODE(rs.%SQLCODE, rs.%Message)
	Quit $Select(rs.%Next(): rs.%GetData(1), 1: "")
}

/// The newest event log id.
ClassMethod LastLogId() As %Integer
{
	Quit +..Count("SELECT MAX(ID) FROM Ens_Util.Log")
}

/// The product calls on the lot logged after event log id <var>after</var>, in order: the method and the HTTP status
/// of each, joined by commas.
ClassMethod Calls(after As %Integer, uid As %String) As %String
{
	Set out = ""
	Set rs = ##class(%SQL.Statement).%ExecDirect(, "SELECT Text FROM Ens_Util.Log WHERE ID > ? AND SourceMethod = 'product_call' ORDER BY ID", after)
	While rs.%Next() {
		Set detail = {}.%FromJSON(rs.Text).detail
		Continue:detail'[("/productinventories/"_uid_" ")
		Set out = out_$Select(out = "": "", 1: ",")_$Piece(detail, " ", 1)_" "_$Piece(detail, " ", 3)
	}
	Quit out
}

}
