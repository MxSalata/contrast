/// One scan of a packing list, or the undo of one pick, as <class>Contrast.BS.PickScanner</class> sends it to
/// <class>Contrast.BO.PickRecorder</class>.
Class Contrast.BO.PickRequest Extends Ens.Request
{

/// <code>scan</code> or <code>undo</code>.
Property action As %String(MAXLEN = 8, VALUELIST = ",scan,undo");

/// The release whose list was scanned.
Property releaseId As %String(MAXLEN = 32);

/// What was scanned or typed, for a scan.
Property code As %String(MAXLEN = 200);

/// The pick to undo, for an undo.
Property pickId As %String(MAXLEN = 24);

/// <code>page</code> for the packing list's scan bar, <code>api</code> for any other caller.
Property source As %String(MAXLEN = 8);

/// The workspace and its generation, read under the workspace lock by the route.
Property workspaceId As %String(MAXLEN = 32);

Property generation As %Integer;

/// The request's correlation id.
Property correlationId As %String(MAXLEN = 64);

}
