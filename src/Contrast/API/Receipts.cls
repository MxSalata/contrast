/// The receipt routes of <code>/contrast/api/v1</code>: <code>POST /receipts/preview</code>, what recording a dock
/// receipt would change, and <code>POST /receipts</code>, the record itself.
/// <p>Both resolve the workspace and then check the body with <method>ReceiptBody</method>, so a page fault is answered
/// before anything is waited for. The record then gives back the stored answer of a request key sent again. Both check
/// readiness, and <class>Contrast.Release</class> does the work under the workspace lock. The preview takes no key and
/// stores nothing. Every error goes through <class>Contrast.Release</class>'s <method>Send</method>, which answers a
/// refusal of that class with its own plain sentence.</p>
Class Contrast.API.Receipts [ Abstract ]
{

/// The readiness checks a receipt needs.
Parameter CHECKS = "data,python,plan";

/// The most lines one receipt holds.
Parameter MAXLINES = 20;

/// <code>POST /receipts/preview</code>: <code>200</code> with what recording the receipt would change, or the refusal.
/// While a plan refresh or another preview of the same workspace is being worked out it waits for it at most
/// <parameter>Contrast.Workspace.PREVIEWWAIT</parameter> seconds, then is refused with <code>503 workspace_busy</code> and a sentence that says so (<method>Contrast.Workspace.Computing</method>).
ClassMethod previewReceipt() As %Status
{
	If '##class(Contrast.Workspace).Resolve(0, .ws, .body, 0) Quit $$$OK
	Set sc = ..ReceiptBody(body)
	If $$$ISERR(sc) Quit ##class(Contrast.Release).Send(sc)
	If '##class(Contrast.Workspace).Guard(..#CHECKS, ws) Quit $$$OK
	If '##class(Contrast.Workspace).Computing(ws.workspaceId, ##class(Contrast.Workspace).#PREVIEWWAIT) Quit ##class(Contrast.Workspace).SendComputing()
	Try {
		Set sc = ##class(Contrast.Release).PreviewReceipt(ws, body, .answer)
	} Catch ex {
		Do ##class(Contrast.Workspace).Computed(ws.workspaceId)
		Throw ex
	}
	Do ##class(Contrast.Workspace).Computed(ws.workspaceId)
	If $$$ISERR(sc) Quit ##class(Contrast.Release).Send(sc)
	Set %response.Status = "200 OK"
	Write answer.%ToJSON()
	Quit $$$OK
}

/// <code>POST /receipts</code>: <code>201</code> with the receipt, the plan made with it and what it changed, the
/// stored answer again for a repeated key, or the refusal. No <code>Location</code>: no route reads one receipt.
ClassMethod recordReceipt() As %Status
{
	If '##class(Contrast.Workspace).Resolve(1, .ws, .body, 0) Quit $$$OK
	Set sc = ..ReceiptBody(body)
	If $$$ISERR(sc) Quit ##class(Contrast.Release).Send(sc)
	If '##class(Contrast.Workspace).Replay() Quit $$$OK
	If '##class(Contrast.Workspace).Guard(..#CHECKS, ws) Quit $$$OK
	Set sc = ##class(Contrast.Release).Receive(ws, body, .answer, .answered)
	If $$$ISERR(sc) Quit ##class(Contrast.Release).Send(sc)
	If answered Quit $$$OK
	Set %response.Status = "201 Created"
	Write answer.%ToJSON()
	Quit $$$OK
}

/// The form of a receipt's body, the same for the preview and the record, checked before any lock: exactly
/// <code>shipmentId</code> (a lower-case uuid), <code>lines</code> (1 to <parameter>MAXLINES</parameter> objects, each
/// exactly <code>partId</code> <code>PART</code> and three digits, <code>quantity</code> a whole JSON number (else
/// <code>malformed</code>) of 1 or more (else <code>out_of_range</code>), and <code>expiryDate</code> written
/// <code>YYYY-MM-DD</code>) and, when given, <code>basedOnPlanId</code> (<code>pl-</code>, the generation, a hyphen
/// and the plan revision). Returns $$$OK, or the first fault as
/// <code>bad_request</code> with <code>details.field</code> naming the field (<code>lines.0.quantity</code> for a line's)
/// and <code>details.reason</code>: <code>unknown</code> for a field the body does not take, <code>missing</code>,
/// <code>malformed</code> or <code>out_of_range</code>. A date written in that form but not on the calendar, and every
/// check against the shipment, are left to the checks under the lock.
ClassMethod ReceiptBody(body As %DynamicObject) As %Status
{
	If '$IsObject(body) || (body.%Size() = 0) Quit ..BadField("body", "missing")
	Set iter = body.%GetIterator(), unknown = ""
	While iter.%GetNext(.key) {
		If (key '= "shipmentId") && (key '= "basedOnPlanId") && (key '= "lines") Set unknown = key Quit
	}
	If unknown '= "" Quit ..BadField(unknown, "unknown")

	If 'body.%IsDefined("shipmentId") || (body.%GetTypeOf("shipmentId") = "null") Quit ..BadField("shipmentId", "missing")
	If (body.%GetTypeOf("shipmentId") '= "string") || '$Match(body.shipmentId, "[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}") {
		Quit ..BadField("shipmentId", "malformed")
	}
	If body.%IsDefined("basedOnPlanId") {
		If (body.%GetTypeOf("basedOnPlanId") '= "string") || '$Match(body.basedOnPlanId, "pl-[0-9]+-[0-9]+") Quit ..BadField("basedOnPlanId", "malformed")
	}

	If 'body.%IsDefined("lines") || (body.%GetTypeOf("lines") = "null") Quit ..BadField("lines", "missing")
	If body.%GetTypeOf("lines") '= "array" Quit ..BadField("lines", "malformed")
	Set lines = body.lines
	If lines.%Size() = 0 Quit ..BadField("lines", "missing")
	If lines.%Size() > ..#MAXLINES Quit ..BadField("lines", "out_of_range")
	Set sc = $$$OK
	For index = 0:1:lines.%Size() - 1 {
		Set at = "lines."_index
		If lines.%GetTypeOf(index) '= "object" Set sc = ..BadField(at, "malformed") Quit
		Set line = lines.%Get(index)
		Set iter = line.%GetIterator(), unknown = ""
		While iter.%GetNext(.key) {
			If (key '= "partId") && (key '= "quantity") && (key '= "expiryDate") Set unknown = key Quit
		}
		If unknown '= "" Set sc = ..BadField(at_"."_unknown, "unknown") Quit
		For name = "partId", "quantity", "expiryDate" {
			If 'line.%IsDefined(name) || (line.%GetTypeOf(name) = "null") Set sc = ..BadField(at_"."_name, "missing") Quit
		}
		If $$$ISERR(sc) Quit
		If (line.%GetTypeOf("partId") '= "string") || '$Match(line.partId, "PART[0-9]{3}") Set sc = ..BadField(at_".partId", "malformed") Quit
		If line.%GetTypeOf("quantity") '= "number" Set sc = ..BadField(at_".quantity", "malformed") Quit
		If line.quantity '= (line.quantity \ 1) Set sc = ..BadField(at_".quantity", "malformed") Quit
		If line.quantity < 1 Set sc = ..BadField(at_".quantity", "out_of_range") Quit
		If (line.%GetTypeOf("expiryDate") '= "string") || '$Match(line.expiryDate, "\d{4}-\d{2}-\d{2}") Set sc = ..BadField(at_".expiryDate", "malformed") Quit
	}
	Quit sc
}

/// A refused body field: <code>bad_request</code> with the field and the reason.
ClassMethod BadField(field As %String, reason As %String) As %Status [ Private ]
{
	Quit ##class(Contrast.Engine).Error("bad_request", {"field": (field), "reason": (reason)})
}

}
