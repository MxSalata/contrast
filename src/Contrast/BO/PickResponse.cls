/// The answer of <class>Contrast.BO.PickRecorder</class> to one scan or undo: the outcome in plain properties, so the
/// message trace shows it, and the answer of the route as JSON.
Class Contrast.BO.PickResponse Extends Ens.Response
{

/// <code>picked</code>, <code>undone</code> or <code>refused</code>; empty when the request was refused as an error
/// (<property>error</property>).
Property result As %String(MAXLEN = 8);

/// Why a scan was refused, as the answer's <code>reason</code>.
Property reason As %String(MAXLEN = 32);

/// The sentence of the answer, or of the error.
Property message As %String(MAXLEN = 500);

Property pickId As %String(MAXLEN = 24);

Property orderId As %String(MAXLEN = 36);

/// The order's place in the queue.
Property position As %Integer;

Property lotId As %String(MAXLEN = 48);

Property partId As %String(MAXLEN = 16);

Property quantity As %Integer;

/// The error code of ours when the request was refused as an error, such as <code>not_found</code>.
Property error As %String(MAXLEN = 32);

/// The error's details, as JSON.
Property details As %String(MAXLEN = 2000);

/// The route's answer, as JSON.
Property answer As %Stream.GlobalCharacter;

}
