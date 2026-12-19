/// Hand-offs: work on a product object that runs after the commit that asked for it.
/// <p><method>Enqueue</method> is the one way to write a hand-off row. It never calls the product: the worker does
/// that later.</p>
Class Contrast.Handoff [ Abstract ]
{

/// Writes one <code>queued</code> hand-off row, inside the caller's open transaction, and returns its id
/// <code>ho-&lt;generation&gt;-&lt;n&gt;</code>.
/// <p>A later <code>reservation_mirror</code>, <code>receipt_mirror</code>, <code>decision_flag_sync</code> or <code>humidity_flag_sync</code>
/// cancels a queued earlier row of the same kind and object, and <code>packing_task_cancel</code> cancels a queued
/// <code>packing_task_create</code> or <code>packing_task_start</code> of the same packing task; the cancelled row
/// names the new one in <code>replacedById</code>. No other kind replaces a row.</p>
/// <p>No row is written, and "" is returned, for a <code>packing_task_*</code> kind while
/// <code>CONTRAST_PACKING_ROUTE</code> is <code>table</code>, or for <code>reservation_mirror</code> and <code>receipt_mirror</code> while
/// <code>CONTRAST_RESERVATION_MIRROR</code> is 0 or while <code>^Contrast.Config("reservationMirrorOff")</code> is 1
/// (stage <code>workspace</code> found reservations we did not make); the caller does the rest of that route itself.</p>
/// <p><var>payload</var> is stored as canonical JSON ("" stores <code>{}</code>); <var>targetGeneration</var> ""
/// means <var>generation</var>. Called outside a transaction, or when the row cannot be written, it throws, so the
/// caller's transaction rolls back.</p>
ClassMethod Enqueue(workspaceId As %String, generation As %Integer, kind As %String, objectType As %String, objectId As %String, payload As %DynamicObject, correlationId As %String, targetGeneration As %Integer = "") As %String
{
	If $TLevel = 0 {
		$$$ThrowStatus($$$ERROR($$$GeneralError, "a hand-off is written only inside the transaction of the work that asks for it"))
	}
	$$$ThrowOnError(##class(Contrast.Data.Handoff).kindIsValid(kind))
	If ($Extract(kind, 1, 13) = "packing_task_") && (##class(Contrast.Setup).Setting("CONTRAST_PACKING_ROUTE") = "table") Quit ""
	If ((kind = "reservation_mirror") || (kind = "receipt_mirror")) && (##class(Contrast.Setup).Setting("CONTRAST_RESERVATION_MIRROR") = "0") Quit ""
	If ((kind = "reservation_mirror") || (kind = "receipt_mirror")) && ($Get(^Contrast.Config("reservationMirrorOff")) = "1") Quit ""

	Set text = $Select($IsObject(payload): payload.%ToJSON(), 1: "{}")
	Set canonical = ##class(Contrast.Engine).Module().canonical."canonical_json"(text)
	Set now = $ZDateTime($ZTimeStamp, 3, 1, 0)
	Set id = "ho-"_generation_"-"_$Increment(^Contrast.Seq(workspaceId, generation, "ho"))

	Set replaces = $Case(kind, "reservation_mirror": $ListBuild(kind), "receipt_mirror": $ListBuild(kind), "decision_flag_sync": $ListBuild(kind),
		"humidity_flag_sync": $ListBuild(kind), "packing_task_cancel": $ListBuild("packing_task_create", "packing_task_start"), : "")
	For i = 1:1:$ListLength(replaces) {
		Set rs = ##class(%SQL.Statement).%ExecDirect(, "UPDATE Contrast_Data.Handoff SET state = 'cancelled', replacedById = ? WHERE workspaceId = ? AND kind = ? AND objectType = ? AND objectId = ? AND state = 'queued'", id, workspaceId, $List(replaces, i), objectType, objectId)
		If rs.%SQLCODE < 0 $$$ThrowStatus($$$ERROR($$$SQLError, rs.%SQLCODE, rs.%Message))
	}

	Set row = ##class(Contrast.Data.Handoff).%New()
	Set row.workspaceId = workspaceId, row.generation = generation, row.id = id, row.kind = kind, row.state = "queued"
	Set row.targetGeneration = $Select(targetGeneration '= "": targetGeneration, 1: generation)
	Set row.objectType = objectType, row.objectId = objectId, row.payload = canonical, row.attempts = 0
	Set row.nextAttemptAt = now, row.createdAt = now, row.correlationId = correlationId
	$$$ThrowOnError(row.%Save())
	Quit id
}

}
