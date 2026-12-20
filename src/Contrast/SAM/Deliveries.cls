/// The rules of Contrast's Scenario Analysis template <code>ContrastDeliveries</code> in Supply Chain Orchestrator,
/// and the template itself (<method>Template</method>). A run makes one snapshot per delivery named and one with
/// neither: the preprocessor <method>Shipments</method> gives one <code>ContrastReceive</code> option per shipment,
/// <code>ContrastHold</code> receives nothing; the validation <method>ReceiptInSnapshot</method> keeps an option only
/// when the lots its transformation noted are rows of its snapshot; the impacts <method>OrdersMadeReady</method> and
/// <method>ReadyOrdersMadeShort</method> run Contrast's allocation on the snapshot's data without and with the received
/// lots; the recommendation rule <class>Contrast.SAM.DeliveriesRule</class> compares two options with
/// <method>DeliveriesBetter</method>.
/// <p>The product's run job calls each rule as <code>##class(Contrast.SAM.Deliveries).Method(...)</code> with the
/// template's parameters in their order (the preprocessor's value at its index), then the run's context object, then
/// the snapshot; a preprocessor gets no snapshot. A context the run does not supply arrives as "".</p>
/// <p>What the rules read and write: <code>SC_Data</code> only through <method>Q</method>, which goes through the
/// snapshot, so live stock is never touched; Contrast's own workspace rows live (inside
/// <method>Contrast.Engine.BuildInput</method>) and the workspace's generation; no global but the process-private
/// <code>^||Contrast.SAM</code>. Every value the rules note on the snapshot holds at most 128 characters, the most a
/// context value of the product holds, so each lot and each order id is a note of its own.</p>
Class Contrast.SAM.Deliveries Extends Ens.Rule.FunctionSet
{

/// The prefix of the lot uid a receipt writes in the snapshot, never Contrast's own receipt prefix.
Parameter LOTPREFIX = "sam-";

/// The template's name in the product.
Parameter TEMPLATENAME = "ContrastDeliveries";

/// The transformation rule that receives one delivery, as the snapshot names it.
Parameter RECEIVERULE = "ContrastReceive";

/// The longest value the product keeps in one context note.
Parameter MAXNOTE = 128;

// ---------------------------------------------------------------- the preprocessor

/// One option per shipment id in the comma list <var>shipmentIds</var>, in its order; when <var>together</var> is 1
/// and there are several, one more option that receives all of them in one snapshot (their ids joined by "+"). The
/// page never asks for that option.
ClassMethod Shipments(shipmentIds As %String, together As %String, samRunContext As %DynamicObject) As %ListOfDataTypes
{
	Set list = ##class(%ListOfDataTypes).%New(), all = ""
	For i = 1:1:$Length(shipmentIds, ",") {
		Set id = $ZStrip($Piece(shipmentIds, ",", i), "<>W")
		If id '= "" Do list.Insert(id) Set all = all _ $Select(all = "": "", 1: "+") _ id
	}
	If (together = 1) && (all [ "+") Do list.Insert(all)
	Quit list
}

// ---------------------------------------------------------------- the transformations

/// Receives shipment <var>shipmentId</var> in this snapshot only: one new <code>ProductInventory</code> row per part
/// of the shipment (the shipment's lines of one part summed; part <var>partId</var> at <var>quantity</var> units when
/// quantity is a whole number, every other part in full), each with an expiry one day after the latest lot of that
/// part in the snapshot (a year from today when there is none) and the site of a lot of that part; then the
/// shipment's status set to <code>Delivered</code>. Then it notes each lot (<code>received1..n</code>, each
/// <code>uid|part|units|expiry</code>), <code>receivedShipment</code> and <code>received</code> = n.
/// <p>With <var>singlePart</var> 1 a shipment of more than one part is refused with the error <code>multi_part</code>
/// before anything is written. On any failure the status is an error and nothing is noted, so the validation leaves
/// the option out of the report: the product logs a failed transformation as a success, and the missing note is what
/// keeps an unchanged snapshot from showing figures.</p>
ClassMethod Receive(shipmentId As %String, quantity As %String, partId As %String, singlePart As %String, samRunContext As %DynamicObject, snapshot As SC.Core.Analytics.SAM.Data.Internal.Snapshot) As %Status
{
	Set sc = $$$OK, made = ""
	Try {
		// Several shipments joined by "+" are received in turn in this one snapshot.
		Set count = $Length(shipmentId, "+")
		For k = 1:1:count {
			Set sid = $ZStrip($Piece(shipmentId, "+", k), "<>W")
			Set rs = ..Q(snapshot, "SELECT productId, quantityShipped FROM SC_Data.SupplyShipmentLine WHERE supplyShipmentId = ?", sid)
			Kill units
			Set parts = 0
			While rs.%Next() {
				Set p = rs.%GetData(1)
				Continue:p=""
				Set:'$Data(units(p)) parts = parts + 1
				Set units(p) = $Get(units(p)) + rs.%GetData(2)
			}
			If rs.%SQLCODE < 0 $$$ThrowStatus($$$ERROR($$$GeneralError, "the shipment's lines could not be read (SQLCODE " _ rs.%SQLCODE _ ")"))
			If parts = 0 $$$ThrowStatus($$$ERROR($$$GeneralError, "shipment " _ sid _ " has no lines in the snapshot"))
			If (singlePart = 1) && (parts > 1) $$$ThrowStatus($$$ERROR($$$GeneralError, "multi_part: shipment " _ sid _ " carries " _ parts _ " parts"))
			Set rs = ..Q(snapshot, "SELECT status FROM SC_Data.SupplyShipment WHERE uid = ?", sid)
			If 'rs.%Next() $$$ThrowStatus($$$ERROR($$$GeneralError, "shipment " _ sid _ " is not in the snapshot"))
			If rs.%GetData(1) = "Delivered" $$$ThrowStatus($$$ERROR($$$GeneralError, "shipment " _ sid _ " is already delivered"))
			If (partId '= "") && (quantity '= "") && (quantity '= "all") && (count = 1) {
				If '$Data(units(partId)) $$$ThrowStatus($$$ERROR($$$GeneralError, "part " _ partId _ " is not on the shipment"))
				If (quantity '= +quantity) || (quantity '= (quantity \ 1)) || (quantity < 0) || (quantity > units(partId)) $$$ThrowStatus($$$ERROR($$$GeneralError, "quantity " _ quantity _ " is not a whole number from 0 to " _ units(partId)))
				Set units(partId) = +quantity
			}
			Set p = ""
			For {
				Set p = $Order(units(p))
				Quit:p=""
				Continue:units(p)<=0
				Set rs = ..Q(snapshot, "SELECT MAX(expirationDate) FROM SC_Data.ProductInventory WHERE productId = ?", p)
				Set latest = $Select(rs.%Next(): rs.%GetData(1), 1: "")
				If latest = "" {
					Set expiry = $ZDateTime(($Horolog + 365) _ "," _ $Piece($Horolog, ",", 2), 3, 1)
				} Else {
					Set h = $ZDateTimeH(latest, 3)
					Set expiry = $ZDateTime(($Piece(h, ",") + 1) _ "," _ $Piece(h, ",", 2), 3, 1)
				}
				Set site = ""
				Set rs = ..Q(snapshot, "SELECT siteLocationId FROM SC_Data.ProductInventory WHERE productId = ?", p)
				Set:rs.%Next() site = rs.%GetData(1)
				Set uid = ..#LOTPREFIX _ $ZConvert($System.Util.CreateGUID(), "L")
				Set rs = ..Q(snapshot, "INSERT INTO SC_Data.ProductInventory (uid, productId, quantity, quantityUom, expirationDate, siteLocationId) VALUES (?, ?, ?, ?, ?, ?)", uid, p, units(p), "Each", expiry, site)
				If rs.%ROWCOUNT '= 1 $$$ThrowStatus($$$ERROR($$$GeneralError, "the lot of part " _ p _ " was not written"))
				Set made = made _ $ListBuild(uid _ "|" _ p _ "|" _ units(p) _ "|" _ expiry)
			}
			Set rs = ..Q(snapshot, "UPDATE SC_Data.SupplyShipment SET status = 'Delivered' WHERE uid = ?", sid)
			If rs.%ROWCOUNT '= 1 $$$ThrowStatus($$$ERROR($$$GeneralError, "the shipment's status changed " _ rs.%ROWCOUNT _ " rows"))
		}
		For i = 1:1:$ListLength(made) {
			$$$ThrowOnError(snapshot.AddContext("", "", "received" _ i, $List(made, i)))
		}
		$$$ThrowOnError(snapshot.AddContext("", "", "receivedShipment", $Extract(shipmentId, 1, ..#MAXNOTE)))
		$$$ThrowOnError(snapshot.AddContext("", "", "received", $ListLength(made)))
	} Catch ex {
		Set sc = ex.AsStatus()
	}
	Quit sc
}

/// Receives nothing: the snapshot stays as the product made it.
ClassMethod Hold(samRunContext As %DynamicObject, snapshot As SC.Core.Analytics.SAM.Data.Internal.Snapshot) As %Status
{
	Quit $$$OK
}

/// The lots a receipt noted on <var>snapshot</var>, one <code>uid|part|units|expiry</code> per element of the list
/// (empty when none).
ClassMethod Received(snapshot As SC.Core.Analytics.SAM.Data.Internal.Snapshot) As %List [ Private ]
{
	Set n = +snapshot.GetContextByName("received"), made = ""
	For i = 1:1:n {
		Set made = made _ $ListBuild(snapshot.GetContextByName("received" _ i))
	}
	Quit made
}

// ---------------------------------------------------------------- the validation

/// 1 when the snapshot holds what its transformation says: after a receipt, every lot it noted is a row of the
/// snapshot (and it noted at least one); after the hold, nothing was received. 0 otherwise, and the product leaves the
/// option out of its report.
ClassMethod ReceiptInSnapshot(samRunContext As %DynamicObject, snapshot As SC.Core.Analytics.SAM.Data.Internal.Snapshot) As %Boolean
{
	Set ok = 0
	Try {
		Set made = ..Received(snapshot)
		If snapshot.transformRuleName '= ..#RECEIVERULE {
			Set ok = (made = "")
		} ElseIf made '= "" {
			Set ok = 1
			For i = 1:1:$ListLength(made) {
				Set rs = ..Q(snapshot, "SELECT quantity FROM SC_Data.ProductInventory WHERE uid = ?", $Piece($List(made, i), "|"))
				Set:'rs.%Next() ok = 0
			}
		}
	} Catch {
		Set ok = 0
	}
	Quit ok
}

// ---------------------------------------------------------------- the impacts

/// The number of orders the received lots make ready: Contrast's allocation on the snapshot's data without them and
/// with them. "-1" when it could not be worked out.
ClassMethod OrdersMadeReady(workspaceId As %String, generation As %String, samRunContext As %DynamicObject, snapshot As SC.Core.Analytics.SAM.Data.Internal.Snapshot) As %String
{
	Quit ..Figure(snapshot, samRunContext, workspaceId, generation, "gained")
}

/// The number of ready orders the received lots make short, from the same two allocations. It is the template's last
/// impact, so it ends the snapshot's cached comparison. "-1" when it could not be worked out.
ClassMethod ReadyOrdersMadeShort(workspaceId As %String, generation As %String, samRunContext As %DynamicObject, snapshot As SC.Core.Analytics.SAM.Data.Internal.Snapshot) As %String
{
	Set figure = ..Figure(snapshot, samRunContext, workspaceId, generation, "lost")
	Kill ^||Contrast.SAM(..RunKey(samRunContext), snapshot.uid)
	Quit figure
}

/// The key of the run in the cache: the run's context id, else its uid, else "run".
ClassMethod RunKey(samRunContext As %DynamicObject) As %String [ Private ]
{
	Set key = ""
	If $IsObject(samRunContext) {
		Set key = samRunContext.%Get("contextId")
		Set:key="" key = samRunContext.%Get("uid")
	}
	Quit $Select(key '= "": key, 1: "run")
}

/// One figure of the snapshot's comparison (<var>which</var> <code>gained</code> or <code>lost</code>), worked out
/// once per run and snapshot and kept in <code>^||Contrast.SAM</code> for the other impact. On the first call it checks
/// that the workspace is still at <var>generation</var>, builds the engine's input from the snapshot and the
/// workspace's own rows, compares the allocation without and with the received lots, and notes each changed order on
/// the snapshot (<code>madeReady1..N</code>, <code>madeReady</code> = N, <code>madeShort1..M</code>,
/// <code>madeShort</code> = M). A note the product refuses makes the comparison not ok. Returns the count, or "-1"
/// when it is not ok.
ClassMethod Figure(snapshot As SC.Core.Analytics.SAM.Data.Internal.Snapshot, samRunContext As %DynamicObject, workspaceId As %String, generation As %String, which As %String) As %String [ Private ]
{
	Set key = ..RunKey(samRunContext)
	If '$Data(^||Contrast.SAM(key, snapshot.uid)) {
		Try {
			Set live = ""
			Set rs = ##class(%SQL.Statement).%ExecDirect(, "SELECT generation FROM Contrast_Data.Workspace WHERE id = ?", workspaceId)
			Set:rs.%Next() live = rs.%GetData(1)
			If (live = "") || (live '= generation) {
				Set answer = {"ok": 0, "error": "reset"}
			} Else {
				Set input = ##class(Contrast.Engine).BuildInput(workspaceId, +generation, "full", ##class(Contrast.Reader.Snapshot).%New(snapshot))
				Set made = ..Received(snapshot), uids = ""
				For i = 1:1:$ListLength(made) {
					Set u = $Piece($List(made, i), "|")
					Set:u'="" uids = uids _ $ListBuild(u)
				}
				Set answer = ##class(%DynamicObject).%FromJSON(..Compare(input, $ListToString(uids, ",")))
				If answer.ok && (snapshot.GetContextByName("madeShort") = "") {
					Set sc = ..Note(snapshot, "madeReady", answer.gainedIds)
					Set:$$$ISOK(sc) sc = ..Note(snapshot, "madeShort", answer.lostIds)
					If $$$ISERR(sc) Set answer = {"ok": 0, "error": "note_refused"}
				}
			}
		} Catch ex {
			Set answer = {"ok": 0, "error": "failed"}
		}
		Set ^||Contrast.SAM(key, snapshot.uid) = answer.%ToJSON()
	}
	Set answer = ##class(%DynamicObject).%FromJSON(^||Contrast.SAM(key, snapshot.uid))
	Quit:'answer.ok "-1"
	Quit answer.%Get(which)
}

/// Notes each id of the comma list <var>ids</var> on <var>snapshot</var> as <var>name</var>1..n, then <var>name</var> =
/// n. Returns the first error the product gives.
ClassMethod Note(snapshot As SC.Core.Analytics.SAM.Data.Internal.Snapshot, name As %String, ids As %String) As %Status [ Private ]
{
	Set n = 0, sc = $$$OK
	For i = 1:1:$Length(ids, ",") {
		Set id = $Piece(ids, ",", i)
		Continue:id=""
		Set n = n + 1, sc = snapshot.AddContext("", "", name _ n, id)
		Quit:$$$ISERR(sc)
	}
	Quit:$$$ISERR(sc) sc
	Quit snapshot.AddContext("", "", name, n)
}

/// Contrast's allocation on <var>input</var> without and with the lots whose ids are in the comma list
/// <var>receivedUids</var>, compared order by order by the engine's own comparison. Returns JSON
/// <code>{"ok", "gained", "lost", "gainedIds", "lostIds", "lotsRemoved"}</code>, or <code>{"ok": false, "error":
/// "data_error", "errors"}</code> when the engine cannot read the input.
ClassMethod Compare(input As %String, receivedUids As %String) As %String [ Language = python ]
{
	import json, iris
	iris.cls("Contrast.Engine").Module()
	from contrast_engine import model, allocate, effects
	ids = [u for u in receivedUids.split(",") if u]
	doc = json.loads(input)
	base_doc = dict(doc)
	base_doc["lots"] = [lot for lot in doc["lots"] if lot["lotId"] not in ids]
	removed = len(doc["lots"]) - len(base_doc["lots"])
	after = model.read(input)
	base = model.read(json.dumps(base_doc))
	if after.errors or base.errors:
		return json.dumps({"ok": False, "error": "data_error", "errors": [str(e) for e in (after.errors or base.errors)][:5]})
	cmp = effects.compare(allocate.allocation(base), allocate.allocation(after))
	gained = [b["orderId"] for b, _ in cmp.gained]
	lost = [b["orderId"] for b, _ in cmp.lost]
	return json.dumps({"ok": True, "gained": len(gained), "lost": len(lost), "gainedIds": ",".join(gained),
		"lostIds": ",".join(lost), "lotsRemoved": removed})
}

// ---------------------------------------------------------------- the recommendation

/// Which of two options is better: fewer ready orders made short wins, then more orders made ready. Returns
/// <code>"A"</code>, <code>"B"</code> or <code>"equal"</code>, as the product's comparator expects. <var>a</var> and
/// <var>b</var> hold each option's impacts by name. An option whose figure is -1 (not worked out) never wins over one
/// whose figures are known.
ClassMethod DeliveriesBetter(a As %DynamicObject, b As %DynamicObject) As %String
{
	Set aShort = ..Value(a, "ContrastReadyOrdersMadeShort"), bShort = ..Value(b, "ContrastReadyOrdersMadeShort")
	Set aReady = ..Value(a, "ContrastOrdersMadeReady"), bReady = ..Value(b, "ContrastOrdersMadeReady")
	Set aUnknown = (aShort < 0) || (aReady < 0), bUnknown = (bShort < 0) || (bReady < 0)
	If aUnknown || bUnknown Quit $Select(aUnknown && bUnknown: "equal", aUnknown: "B", 1: "A")
	If aShort '= bShort Quit $Select(aShort < bShort: "A", 1: "B")
	If aReady '= bReady Quit $Select(aReady > bReady: "A", 1: "B")
	Quit "equal"
}

/// The figure <var>name</var> of <var>option</var> as a number; -1 when the option or the figure is missing.
ClassMethod Value(option As %DynamicObject, name As %String) As %Numeric [ Private ]
{
	Quit:'$IsObject(option) -1
	Set value = option.%Get(name)
	Quit:value="" -1
	Quit +value
}

// ---------------------------------------------------------------- reading the snapshot

/// One statement through the snapshot (<var>args</var> its parameters). The product parses every statement before it
/// runs it and throws on what it refuses (any <code>%</code> function, <code>TOP</code>); this throws too when the
/// snapshot gives no result or the statement fails with a negative <code>%SQLCODE</code>.
ClassMethod Q(snapshot, sql As %String, args...) As %SQL.StatementResult
{
	Set params = []
	For i = 1:1:$Get(args) {
		Do params.%Push($Get(args(i)))
	}
	Set rs = snapshot.Query(sql, params)
	If '$IsObject(rs) $$$ThrowStatus($$$ERROR($$$GeneralError, "the snapshot gave no result for " _ $Extract(sql, 1, 120)))
	If rs.%SQLCODE < 0 $$$ThrowStatus($$$ERROR($$$GeneralError, "SQLCODE " _ rs.%SQLCODE _ " " _ rs.%Message _ " in " _ $Extract(sql, 1, 160)))
	Quit rs
}

// ---------------------------------------------------------------- the template

/// The template as the install posts it.
ClassMethod Template() As %DynamicObject
{
	Set xdata = ##class(%Dictionary.CompiledXData).%OpenId($ClassName() _ "||Template")
	Quit ##class(%DynamicObject).%FromJSON(xdata.Data)
}

/// The template <code>ContrastDeliveries</code>: the two transformation rules (one receipt per shipment, made by the
/// preprocessor, and the hold), the validation, the two impacts, the recommendation rule, and which validation each
/// transformation is checked by.
XData Template [ MimeType = application/json ]
{
{"name": "ContrastDeliveries",
 "transformation": {"name": "ContrastDeliveriesReceive", "rules": [
   {"name": "ContrastReceive", "description": "Receive one expected delivery in this snapshot and nowhere else", "type": "ObjectScript",
    "expression": "##class(Contrast.SAM.Deliveries).Receive()", "parameters": ["quantity", "partId", "singlePart"],
    "preprocessor": {"type": "ObjectScript", "expression": "##class(Contrast.SAM.Deliveries).Shipments()",
      "parameters": ["shipmentIds", "together"], "transformationParameterIdx": 1, "transformationParameter": "shipmentId"},
    "callAction": "Contrast.SAM.NoAction"},
   {"name": "ContrastHold", "description": "Receive nothing", "type": "ObjectScript",
    "expression": "##class(Contrast.SAM.Deliveries).Hold()", "parameters": [], "callAction": "Contrast.SAM.NoAction"}]},
 "validation": {"name": "ContrastDeliveriesValid", "rules": [
   {"name": "ContrastReceiptInSnapshot", "description": "The snapshot holds what its transformation received",
    "type": "ObjectScript", "expression": "##class(Contrast.SAM.Deliveries).ReceiptInSnapshot()", "parameters": []}]},
 "impact": {"name": "ContrastDeliveriesEffect", "rules": [
   {"name": "ContrastOrdersMadeReady", "description": "Orders the received lots make ready (Contrast's allocation with and without them)",
    "type": "ObjectScript", "expression": "##class(Contrast.SAM.Deliveries).OrdersMadeReady()", "parameters": ["workspaceId", "generation"]},
   {"name": "ContrastReadyOrdersMadeShort", "description": "Ready orders the received lots make short",
    "type": "ObjectScript", "expression": "##class(Contrast.SAM.Deliveries).ReadyOrdersMadeShort()", "parameters": ["workspaceId", "generation"]}]},
 "recommendation": "Contrast.SAM.DeliveriesRule",
 "transformationValidationRulesMapping": [
   {"transformationRuleName": "ContrastReceive", "validationRuleNames": ["ContrastReceiptInSnapshot"]},
   {"transformationRuleName": "ContrastHold", "validationRuleNames": ["ContrastReceiptInSnapshot"]}]}
}

}
