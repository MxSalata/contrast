/// The handler of hand-off kind <code>receipt_mirror</code>: it makes the product's inventory hold one lot for each
/// line of a receipt recorded in the base workspace, and no lot once a reset has taken that receipt out of the plan.
/// <p>The row's object is the lot's uid in the product, <method>ProductUid</method> of Contrast's own lot id:
/// <code>contrast-</code> and the lot id with its dot made a hyphen (<code>rc-1-1.PART001</code> gives
/// <code>contrast-rc-1-1-PART001</code>). No lot id of Contrast's starts <code>contrast-</code>, so no read that joins
/// Contrast's lot ids to the product's uids can meet one of these lots, and no dot reaches a REST path.</p>
/// <p>What the lot should hold is worked out when the row runs, not when it was queued: the line of the base
/// workspace's current generation whose product uid is the row's object, with its ingredient, quantity and expiry, the
/// shipment's destination as its location, and the sum of its active reservations as its reserved quantity
/// (<method>Contrast.Handoff.ReservationMirror.Target</method>). With no such line, the lot must not exist. This one
/// kind writes the whole record, the reserved quantity included, so a later write never wipes a reservation: a release
/// or a cancel on a received lot queues this kind, never <code>reservation_mirror</code>.</p>
/// <p>The plan counts the receipt itself, from Contrast's own tables. So every read of the product's lots for the plan,
/// its figures and its checks leaves these lots out, with the one condition <method>NotOurs</method>.</p>
/// <p>Only the base workspace writes, behind the same switches as the reservation mirror
/// (<code>CONTRAST_RESERVATION_MIRROR</code> and <code>^Contrast.Config("reservationMirrorOff")</code>). The target is
/// read under the workspace lock, and the lock is let go before the product is called.</p>
Class Contrast.Handoff.ReceiptMirror [ Abstract ]
{

/// What every uid of a lot this handler writes starts with, in this case.
Parameter PREFIX = "contrast-";

/// The product uid of Contrast's lot <var>lotId</var>.
ClassMethod ProductUid(lotId As %String) As %String
{
	Quit ..#PREFIX_$Translate(lotId, ".", "-")
}

/// The SQL condition that leaves out of a read of <code>SC_Data.ProductInventory</code> the lots this handler wrote:
/// their uid starts <code>contrast-</code> in this case exactly. <var>alias</var> is the table's alias in the query, or
/// "". A lot whose uid starts with the same letters in another case is the product's own and stays.
ClassMethod NotOurs(alias As %String = "") As %String
{
	Quit "NOT (%EXACT("_$Select(alias '= "": alias_".", 1: "")_"uid) %STARTSWITH '"_..#PREFIX_"')"
}

/// The SQL expression of the product uid of a Contrast lot id held in column <var>column</var>.
ClassMethod UidOf(column As %String) As %String
{
	Quit "('"_..#PREFIX_"' || REPLACE(%EXACT("_column_"), '.', '-'))"
}

/// 1 when the lots of receipts are written to the product: the switch <code>CONTRAST_RESERVATION_MIRROR</code> is on
/// and stage <code>workspace</code> did not turn the mirror off for this installation.
ClassMethod On() As %Boolean
{
	If ##class(Contrast.Setup).Setting("CONTRAST_RESERVATION_MIRROR") = "0" Quit 0
	Quit $Get(^Contrast.Config("reservationMirrorOff")) '= "1"
}

/// Runs one <code>receipt_mirror</code> row. Answers <code>done</code> with <var>productRef</var> the lot uid when the
/// product holds the lot as wanted, already or after the write, or holds no lot when none is wanted; <code>failed</code>
/// with <var>message</var> saying why; <code>not_yet</code> when the workspace lock is not granted, before any product
/// call; and <code>cancelled</code> when the row's work is no longer wanted.
ClassMethod Run(handoff As Contrast.Data.Handoff, Output productRef As %String, Output message As %String) As %String
{
	Set productRef = "", message = ""
	If '##class(Contrast.BS.HandoffWorker).Live(handoff) Quit "cancelled"
	If handoff.workspaceId '= "base" {
		Set message = "receipt mirror rows are for the base workspace only"
		Quit "failed"
	}
	If '..On() {
		Set message = "receipt mirror is off for this installation"
		Quit "failed"
	}
	Set uid = handoff.objectId, cid = handoff.correlationId
	If '..LockedWant(handoff, .want) {
		Set message = "the workspace is busy, so the lot is read again on the next attempt"
		Quit "not_yet"
	}
	Set sc = ##class(Contrast.Product.Inventory).Read(uid, cid, .httpStatus, .message, .record)
	If $$$ISERR(sc) {
		Set:message="" message = ..Text(sc)
		Quit "failed"
	}
	If httpStatus = 404 {
		Set record = "", message = ""
	} ElseIf '$IsObject(record) {
		Set:message="" message = httpStatus_" the product answered with no lot record"
		Quit "failed"
	}

	// No line wants the lot: it must not exist. A lot that is gone already, or goes between the read and the delete,
	// counts as deleted.
	If '$IsObject(want) {
		If '$IsObject(record) {
			Set productRef = uid
			Quit "done"
		}
		If '##class(Contrast.BS.HandoffWorker).Live(handoff) Quit "cancelled"
		Set sc = ##class(Contrast.Product.Inventory).Delete(uid, cid, .httpStatus, .message)
		If $$$ISERR(sc) {
			Set:message="" message = ..Text(sc)
			Quit "failed"
		}
		If (httpStatus = 404) || ((httpStatus >= 200) && (httpStatus <= 299)) {
			Set productRef = uid, message = ""
			Quit "done"
		}
		Quit "failed"
	}

	If $IsObject(record) && (..Differs(want, record) = "") {
		Set productRef = uid, message = ""
		Quit "done"
	}
	If '##class(Contrast.BS.HandoffWorker).Live(handoff) Quit "cancelled"
	If '$IsObject(record) {
		Set sc = ##class(Contrast.Product.Inventory).Create(want, cid, .httpStatus, .message, .created)
		If $$$ISERR(sc) {
			Set:message="" message = ..Text(sc)
			Quit "failed"
		}
		If (httpStatus < 200) || (httpStatus > 299) {
			// The product refuses a uid it holds already with 400: the next attempt reads the lot and writes it whole.
			Quit "failed"
		}
	} Else {
		// The product's PUT replaces the whole record, so the lot as read is sent back with what is wanted written over it.
		Set whole = {}.%FromJSON(record.%ToJSON())
		Set iter = want.%GetIterator()
		While iter.%GetNext(.key, .value) {
			Do whole.%Set(key, value, want.%GetTypeOf(key))
		}
		Set sc = ##class(Contrast.Product.Inventory).Write(uid, whole, cid, .httpStatus, .message)
		If $$$ISERR(sc) {
			Set:message="" message = ..Text(sc)
			Quit "failed"
		}
		If (httpStatus < 200) || (httpStatus > 299) Quit "failed"
	}
	Set sc = ##class(Contrast.Product.Inventory).Read(uid, cid, .httpStatus, .message, .readBack)
	If $$$ISERR(sc) || '$IsObject(readBack) {
		Set:message="" message = $Select($$$ISERR(sc): ..Text(sc), 1: httpStatus_" the product answered with no lot record")
		Quit "failed"
	}
	Set field = ..Differs(want, readBack)
	If field '= "" {
		Set message = "lot "_uid_" reads "_field_" as "_..Shown(readBack, field)_", wanted "_..Shown(want, field)
		Quit "failed"
	}
	Set productRef = uid, message = ""
	Quit "done"
}

/// Reads the row's <method>Want</method> under the workspace lock and lets the lock go: 1 with <var>want</var> set ("" when
/// no line wants the lot), or 0 when the lock is not granted.
ClassMethod LockedWant(handoff As Contrast.Data.Handoff, Output want As %DynamicObject) As %Boolean [ Internal ]
{
	Set want = ""
	If '##class(Contrast.Workspace).Lock(handoff.workspaceId) Quit 0
	Try {
		Set want = ..Want(handoff.workspaceId, handoff.generation, handoff.objectId)
	} Catch ex {
		Do ##class(Contrast.Workspace).Unlock(handoff.workspaceId)
		Throw ex
	}
	Do ##class(Contrast.Workspace).Unlock(handoff.workspaceId)
	Quit 1
}

/// The record the product should hold as lot <var>uid</var>, from the dock receipt's line of the workspace's generation
/// whose product uid is <var>uid</var>: <code>{uid, productId, siteLocationId, quantity, quantityUom, expirationDate,
/// storageDate, lotNumber, quantityReserved}</code>; "" when no line of that generation is that lot. The location is the
/// shipment's destination (the setting <code>CONTRAST_LOCATION_ID</code> when the shipment names none), the unit is the
/// one the product's own lots of the ingredient are counted in, the storage date is the day the receipt was received, the lot
/// number is Contrast's lot id, and the reserved quantity is the sum of the lot's active reservations.
ClassMethod Want(workspaceId As %String, generation As %Integer, uid As %String) As %DynamicObject
{
	Set rs = ##class(%SQL.Statement).%ExecDirect(, "SELECT %EXACT(l.lotId) AS lotId, l.partId, l.quantity, %ODBCOUT(l.expiryDate) AS expiry, r.shipmentId, %ODBCOUT(r.receivedDate) AS received FROM Contrast_Data.ReceiptLine l, Contrast_Data.Receipt r WHERE r.workspaceId = l.workspaceId AND r.id = l.receiptId AND r.kind = 'dock' AND l.workspaceId = ? AND l.generation = ?", workspaceId, generation)
	If rs.%SQLCODE < 0 Throw ##class(%Exception.SQL).CreateFromSQLCODE(rs.%SQLCODE, rs.%Message)
	Set want = ""
	While rs.%Next() {
		Continue:..ProductUid(rs.lotId)'=uid
		Set want = {"uid": (uid), "productId": (rs.partId)}
		Do want.%Set("siteLocationId", ..Destination(rs.shipmentId))
		Do want.%Set("quantity", +rs.quantity, "number")
		Set unit = ..Unit(rs.partId)
		Do:unit'="" want.%Set("quantityUom", unit)
		Do want.%Set("expirationDate", rs.expiry_"T00:00:00Z")
		Do want.%Set("storageDate", rs.received_"T00:00:00Z")
		Do want.%Set("lotNumber", rs.lotId)
		Do want.%Set("quantityReserved", ##class(Contrast.Handoff.ReservationMirror).Target(workspaceId, generation, rs.lotId), "number")
		Quit
	}
	Quit want
}

/// The location a shipment is delivered to, as the product holds it; the setting <code>CONTRAST_LOCATION_ID</code> when
/// it names none.
ClassMethod Destination(shipmentId As %String) As %String [ Private ]
{
	Set rs = ##class(%SQL.Statement).%ExecDirect(, "SELECT destinationLocationId FROM SC_Data.SupplyShipment WHERE uid = ?", shipmentId)
	If rs.%SQLCODE < 0 Throw ##class(%Exception.SQL).CreateFromSQLCODE(rs.%SQLCODE, rs.%Message)
	Set where = $Select(rs.%Next(): rs.%GetData(1), 1: "")
	Quit $Select(where '= "": where, 1: ##class(Contrast.Setup).Setting("CONTRAST_LOCATION_ID"))
}

/// The unit the product's own lots of ingredient <var>partId</var> are counted in, or "" when it holds none with a unit.
ClassMethod Unit(partId As %String) As %String [ Private ]
{
	Set rs = ##class(%SQL.Statement).%ExecDirect(, "SELECT TOP 1 quantityUom FROM SC_Data.ProductInventory WHERE productId = ? AND quantityUom IS NOT NULL AND "_..NotOurs()_" ORDER BY ID", partId)
	If rs.%SQLCODE < 0 Throw ##class(%Exception.SQL).CreateFromSQLCODE(rs.%SQLCODE, rs.%Message)
	Quit $Select(rs.%Next(): rs.%GetData(1), 1: "")
}

/// The first field of <var>want</var>, in name order, that <var>record</var> does not hold with the same value; "" when
/// it holds every one. Fields the record has beyond them are not compared.
ClassMethod Differs(want As %DynamicObject, record As %DynamicObject) As %String
{
	Set held = {}
	Set iter = want.%GetIterator()
	While iter.%GetNext(.key) {
		Continue:'record.%IsDefined(key)
		Set type = record.%GetTypeOf(key)
		If ",null,boolean,number,string," [ (","_type_",") {
			Do held.%Set(key, record.%Get(key), type)
		} Else {
			Do held.%Set(key, record.%Get(key))
		}
	}
	Quit ##class(Contrast.Product.Inventory).Difference(want, held, ",")
}

/// A field's value as a message shows it.
ClassMethod Shown(record As %DynamicObject, key As %String) As %String [ Private ]
{
	Quit:'record.%IsDefined(key) "nothing"
	Quit:record.%GetTypeOf(key)="null" "nothing"
	Quit record.%Get(key)
}

/// The text of a status without its error number.
ClassMethod Text(sc As %Status) As %String [ Private ]
{
	Set text = $System.Status.GetErrorText(sc)
	Set:text?1"ERROR #"1.N1": ".E text = $Piece(text, ": ", 2, *)
	Quit $Extract(text, 1, 500)
}

}
