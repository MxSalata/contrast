/// The production item that records the scans of packing lists: each request from
/// <class>Contrast.BS.PickScanner</class> is handed to <class>Contrast.Pick</class>, which writes a pick or refuses
/// the scan with its reason. It has no adapter: it calls nothing outside the instance.
Class Contrast.BO.PickRecorder Extends Ens.BusinessOperation
{

/// No adapter: the operation works on Contrast's own tables.
Parameter ADAPTER;

/// One scan or undo: <var>response</var> holds the outcome and the answer, or the error of ours the request met. A
/// fault of the code itself is answered as an error status, which the route reports as a server error.
Method OnMessage(request As Contrast.BO.PickRequest, Output response As Contrast.BO.PickResponse) As %Status
{
	Set response = ##class(Contrast.BO.PickResponse).%New()
	Try {
		If request.action = "undo" {
			Set answer = ##class(Contrast.Pick).Undo(request.workspaceId, request.generation, request.releaseId, request.pickId, request.correlationId)
		} Else {
			Set answer = ##class(Contrast.Pick).Scan(request.workspaceId, request.generation, request.releaseId, request.code, request.source, request.correlationId)
		}
		Set response.result = answer.result, response.reason = answer.reason, response.message = $Extract(answer.message, 1, 500)
		If $IsObject(answer.pick) {
			Set pick = answer.pick
			Set response.pickId = pick.pickId, response.orderId = pick.orderId, response.position = pick.position
			Set response.lotId = pick.lotId, response.partId = pick.partId, response.quantity = pick.quantity
		}
		// The answer names the session of the message trace that carried it, so a pick can be found in the production.
		Do answer.%Set("trace", ##class(Contrast.Pick).Trace(..%SessionId))
		Do response.answer.Write(answer.%ToJSON())
		Set sc = $$$OK
	} Catch ex {
		Set sc = ex.AsStatus()
		Set code = ##class(Contrast.Engine).ErrorCode(sc, .details, .message)
		If (code '= "") && (code '= "server_error") {
			Set response.error = code, response.message = $Extract(message, 1, 500)
			If $IsObject($Get(details)) Set response.details = details.%ToJSON()
			Set sc = $$$OK
		}
	}
	If $$$ISERR(sc) Do ##class(Contrast.Setup).LogFault("pick_failed", sc)
	Quit sc
}

}
