/// <p><b>In short.</b> The reader of one Scenario Analysis snapshot of Supply Chain Orchestrator: each name of
/// <class>Contrast.Reader.Base</class> is read through the snapshot's own <code>Query</code>, so a lot received in the
/// snapshot is read and live data is not, and the rows are kept in a <class>Contrast.Reader.RowSet</class>.</p>
/// <p>The snapshot parses every statement before it runs it, refuses any <code>%</code> function or operator and
/// <code>TOP</code> by throwing, and accepts subqueries. So each name runs the statement of
/// <class>Contrast.Reader.Live</class>, which gives the rows in the same order, except the lots: their live condition
/// on Contrast's own lots holds % functions, so all lots are read and Contrast's are left out here. An untouched
/// snapshot therefore gives the live document, byte for byte.</p>
/// <p>Names can be asked in any order: each statement is whole in itself (the open orders' lines and their shipment
/// lines select the open orders in a subquery), so no name depends on rows another name read before.</p>
Class Contrast.Reader.Snapshot Extends Contrast.Reader.Base
{

/// The snapshot: an object whose <code>Query(sql, params)</code> takes a <class>%DynamicArray</class> of parameters
/// and returns a <class>%SQL.StatementResult</class> (in the product, an
/// <code>SC.Core.Analytics.SAM.Data.Internal.Snapshot</code>).
Property snapshot As %RegisteredObject;

/// Keeps <var>snapshot</var>, the snapshot this reader reads.
Method %OnNew(snapshot As %RegisteredObject) As %Status
{
	Set ..snapshot = snapshot
	Quit $$$OK
}

/// The rows of <var>name</var> in the snapshot, kept in a <class>Contrast.Reader.RowSet</class>. Throws a
/// <code>server_error</code> status when the name is unknown or the snapshot refuses or fails a statement.
Method Rows(name As %String, args...) As %RegisteredObject
{
	Set out = ##class(Contrast.Reader.RowSet).%New()
	If (name = "lots") || (name = "lotsOfPart") {
		If name = "lots" {
			Set rs = ..Query("SELECT uid, productId, quantity, expirationDate FROM SC_Data.ProductInventory")
		} Else {
			Set rs = ..Query("SELECT uid, productId, quantity, expirationDate FROM SC_Data.ProductInventory WHERE productId = ?", $Get(args(1)))
		}
		// The lots Contrast added for its own receipts are left out, as the live statement's condition does: the plan
		// counts each receipt from Contrast's own tables. A lot with no uid fails that condition too.
		Set prefix = ##class(Contrast.Handoff.ReceiptMirror).#PREFIX
		While rs.%Next() {
			Set uid = rs.%GetData(1)
			If (uid = "") || ($Extract(uid, 1, $Length(prefix)) = prefix) Continue
			Do out.Add(uid, rs.%GetData(2), rs.%GetData(3), rs.%GetData(4))
		}
	} Else {
		// Every other name's live statement holds no % and no TOP, so the snapshot runs that very statement: the same
		// text on the same tables gives the rows in the same order.
		Set columns = ..Columns(name)
		Set rs = ..Query(##class(Contrast.Reader.Live).Statement(name), args...)
		While rs.%Next() {
			Kill values
			For column = 1:1:columns {
				Set values(column) = rs.%GetData(column)
			}
			Set values = columns
			Do out.Add(values...)
		}
	}
	Do ..Ended(rs)
	Quit out
}

/// One statement through the snapshot's <code>Query</code>, with <var>args</var> as its parameters. The snapshot
/// throws on a statement it refuses; that, no result, or an SQLCODE below 0 becomes a <code>server_error</code>
/// status, and the log gets what the snapshot said, cut short, and the start of our statement, which holds no value.
Method Query(sql As %String, args...) As %SQL.StatementResult [ Private ]
{
	Set params = []
	For i = 1:1:$Get(args) {
		Do params.%Push($Get(args(i)))
	}
	Set rs = "", said = ""
	Try {
		Set rs = ..snapshot.Query(sql, params)
	} Catch ex {
		Set said = $Translate(ex.DisplayString(), $Char(13, 10), "  ")
	}
	If said = "" {
		If '$IsObject(rs) {
			Set said = "no result"
		} ElseIf rs.%SQLCODE < 0 {
			Set said = "SQLCODE "_rs.%SQLCODE
		}
	}
	If said '= "" {
		Do ##class(Contrast.Log).Write("error", "engine_input_failed", "a snapshot statement failed: "_$Extract(said, 1, 200)_" in "_$Extract(sql, 1, 120))
		$$$ThrowStatus(##class(Contrast.Engine).Error("server_error", , "a snapshot statement failed"))
	}
	Quit rs
}

/// Throws a <code>server_error</code> status when the fetch loop over <var>rs</var> ended on an error.
ClassMethod Ended(rs As %SQL.StatementResult) [ Private ]
{
	If rs.%SQLCODE < 0 {
		Do ##class(Contrast.Log).Write("error", "engine_input_failed", "a snapshot fetch failed: SQLCODE "_rs.%SQLCODE)
		$$$ThrowStatus(##class(Contrast.Engine).Error("server_error", , "a snapshot fetch failed"))
	}
}

}
