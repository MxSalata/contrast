/// The production item that takes one scan of a packing list, or the undo of one pick, and sends it to
/// <class>Contrast.BO.PickRecorder</class>, waiting for its answer.
/// <p>It has no adapter and polls nothing, so no job of it runs: the release routes make an instance of it in the
/// request's own process and send through it. Each scan is therefore a session of the product's message trace, from
/// this service to the operation and back.</p>
Class Contrast.BS.PickScanner Extends Ens.BusinessService
{

/// No adapter: the service is called, never polled.
Parameter ADAPTER;

/// The operation every scan goes to.
Parameter TARGET = "Contrast.BO.PickRecorder";

/// How long the route waits for the operation's answer, in seconds.
Parameter WAIT = 30;

/// Sends <var>request</var> to the operation through an instance of this item made in this process and waits for its
/// <var>response</var>. An error status when the item cannot be made (disabled), the operation does not answer in
/// <parameter>WAIT</parameter> seconds, or the send fails.
ClassMethod Ask(request As Contrast.BO.PickRequest, Output response As Contrast.BO.PickResponse) As %Status
{
	Set response = "", service = ""
	Try {
		Set sc = ##class(Ens.Director).CreateBusinessService("Contrast.BS.PickScanner", .service)
		If $$$ISOK(sc) Set sc = service.SendRequestSync(..#TARGET, request, .response, ..#WAIT)
		If $$$ISOK(sc) && '$IsObject(response) Set sc = $$$ERROR($$$GeneralError, "the pick recorder gave no answer within "_..#WAIT_" seconds")
	} Catch ex {
		Set sc = ex.AsStatus()
	}
	Kill service
	Quit sc
}

}
