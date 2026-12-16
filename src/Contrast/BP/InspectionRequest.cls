/// The request that starts the inspection process of one humidity decision decided with <code>inspect</code>: the
/// analysis process sends it once the choice is made, with the inspection task's words as Contrast gave them.
Class Contrast.BP.InspectionRequest Extends Ens.Request
{

/// The product issue's uid of the humidity decision, by which the answer is recorded.
Property issueUid As %String(MAXLEN = 200);

/// The decision's workspace.
Property workspaceId As %String(MAXLEN = 32);

/// The decision's generation.
Property generation As %Integer;

/// The humidity decision issue, <code>dh-&lt;generation&gt;-&lt;episode&gt;</code>.
Property decisionIssueId As %String(MAXLEN = 100);

/// The task's subject: what to inspect, then the decision's key in square brackets.
Property subject As %String(MAXLEN = 255);

/// The task's message: what to inspect and why, then <code>cid &lt;correlationId&gt;</code> as its last line.
Property message As %String(MAXLEN = 2000);

}
