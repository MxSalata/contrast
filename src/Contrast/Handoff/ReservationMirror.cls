/// The handler of hand-off kind <code>reservation_mirror</code>: it makes the product's reserved quantity of one supplied
/// lot follow Contrast's own reservations.
/// <p>The row's object is the lot's uid. The quantity it writes is worked out when the row runs, not when it was queued:
/// the sum of the lot's active reservations in the base workspace's current generation. So a row that runs late, or
/// after a cancel, writes what the reservations are now, and several releases on one lot need only the last row.</p>
/// <p>Contrast's reservations are the record. The product's <code>quantityReserved</code> only mirrors them, so the
/// product's own stock views show what is spoken for. Only the base workspace writes it, and never on an installation
/// whose lots held reservations of their own when Contrast was installed.</p>
/// <p>The target is read under the workspace lock, which every writer of reservations holds until its transaction
/// ends, so an approval or a cancel still in flight is never counted, and one that rolls back leaves nothing behind.
/// The lock is let go before the product is called: the handler holds no lock and no transaction while it calls the
/// product.</p>
Class Contrast.Handoff.ReservationMirror [ Abstract ]
{

/// Runs one <code>reservation_mirror</code> row. Answers <code>done</code> with <var>productRef</var> the lot uid when
/// the lot reads the target, already or after the write; <code>failed</code> with <var>message</var> saying why;
/// <code>not_yet</code> when the workspace lock is not granted, before any product call; and <code>cancelled</code>
/// when the row's work is no longer wanted.
ClassMethod Run(handoff As Contrast.Data.Handoff, Output productRef As %String, Output message As %String) As %String
{
	Set productRef = "", message = ""
	If '##class(Contrast.BS.HandoffWorker).Live(handoff) Quit "cancelled"
	If handoff.workspaceId '= "base" {
		Set message = "reservation mirror rows are for the base workspace only"
		Quit "failed"
	}
	If $Get(^Contrast.Config("reservationMirrorOff")) = "1" {
		Set message = "reservation mirror is off for this installation"
		Quit "failed"
	}
	Set lot = handoff.objectId, cid = handoff.correlationId
	If '..LockedTarget(handoff, .target) {
		Set message = "the workspace is busy, so the reserved quantity is read again on the next attempt"
		Quit "not_yet"
	}
	Set sc = ##class(Contrast.Product.Inventory).Read(lot, cid, .httpStatus, .message, .record)
	If $$$ISERR(sc) || '$IsObject(record) {
		Set:message="" message = ..Text(sc)
		Quit "failed"
	}
	If ..Holds(record, target) {
		Set productRef = lot, message = ""
		Quit "done"
	}
	If '##class(Contrast.BS.HandoffWorker).Live(handoff) Quit "cancelled"
	Set sc = ##class(Contrast.Product.Inventory).SetReserved(lot, target, record, cid, .httpStatus, .message, .readBack)
	If $$$ISERR(sc) {
		Set:message="" message = ..Text(sc)
		Quit "failed"
	}
	If (httpStatus < 200) || (httpStatus > 299) || '$IsObject(readBack) {
		Set:message="" message = httpStatus _ " the product answered with no lot record"
		Quit "failed"
	}
	If ..Holds(readBack, target) {
		Set productRef = lot, message = ""
		Quit "done"
	}
	Set message = "lot " _ lot _ " reads " _ ..Reads(readBack) _ ", wanted " _ target
	Quit "failed"
}

/// Reads the row's <method>Target</method> under the workspace lock and lets the lock go: 1 with <var>target</var> set,
/// or 0 when the lock is not granted.
ClassMethod LockedTarget(handoff As Contrast.Data.Handoff, Output target As %Integer) As %Boolean [ Internal ]
{
	Set target = ""
	If '##class(Contrast.Workspace).Lock(handoff.workspaceId) Quit 0
	Try {
		Set target = ..Target(handoff.workspaceId, handoff.generation, handoff.objectId)
	} Catch ex {
		Do ##class(Contrast.Workspace).Unlock(handoff.workspaceId)
		Throw ex
	}
	Do ##class(Contrast.Workspace).Unlock(handoff.workspaceId)
	Quit 1
}

/// The quantity the lot should show as reserved: the sum of <code>quantity</code> over the lot's <code>active</code>
/// reservations in the workspace's generation, 0 when there are none. Read fresh; only a caller that holds the
/// workspace lock reads committed reservations alone (<method>LockedTarget</method>).
ClassMethod Target(workspaceId As %String, generation As %Integer, lotId As %String) As %Integer [ Internal ]
{
	Set rs = ##class(%SQL.Statement).%ExecDirect(, "SELECT SUM(quantity) AS total FROM Contrast_Data.Reservation WHERE workspaceId = ? AND generation = ? AND lotId = ? AND state = 'active'", workspaceId, generation, lotId)
	If rs.%SQLCODE < 0 Throw ##class(%Exception.SQL).CreateFromSQLCODE(rs.%SQLCODE, rs.%Message)
	Quit:'rs.%Next() 0
	Quit +rs.total
}

/// 1 when the lot record shows <var>target</var> as reserved. A lot with no reserved quantity at all does not show 0:
/// once the mirror has written a lot, it holds a number.
ClassMethod Holds(record As %DynamicObject, target As %Integer) As %Boolean [ Private ]
{
	Quit:'record.%IsDefined("quantityReserved") 0
	Quit:record.%GetTypeOf("quantityReserved")'="number" 0
	Quit record.quantityReserved = target
}

/// The reserved quantity a lot record shows, in words for a message.
ClassMethod Reads(record As %DynamicObject) As %String [ Private ]
{
	Quit:'record.%IsDefined("quantityReserved") "nothing reserved"
	Quit:record.%GetTypeOf("quantityReserved")="null" "nothing reserved"
	Quit record.quantityReserved
}

/// The text of a status without its error number.
ClassMethod Text(sc As %Status) As %String [ Private ]
{
	Set text = $System.Status.GetErrorText(sc)
	Set:text?1"ERROR #"1.N1": ".E text = $Piece(text, ": ", 2, *)
	Quit $Extract(text, 1, 500)
}

}
