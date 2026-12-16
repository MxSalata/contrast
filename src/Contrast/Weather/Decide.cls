/// Sam's choice on the humidity decision: the checks a choice must pass and the choice itself.
/// <p>Both run under the caller's workspace lock; <method>Choose</method> also inside the caller's transaction, so the
/// checks and the write see the same row. The decide route calls <method>Choose</method>; the analysis process's
/// callback calls <method>Check</method> before it records a choice made in the product's worklist. Neither calls the
/// product.</p>
Class Contrast.Weather.Decide [ Abstract ]
{

/// Whether the humidity decision issue <var>decisionIssueId</var> of <var>workspaceId</var> can take a choice now,
/// in the workspace's current generation <var>generation</var> (read under the lock). When it cannot, returns 0 with
/// <var>code</var> and <var>details</var> (an object, or ""):
/// <code>not_found</code> (no humidity decision issue of that id in the base workspace), <code>generation_ended</code>
/// (one of an earlier generation, details <code>{currentGeneration}</code>), <code>already_decided</code> (a choice
/// is recorded: <code>deciding</code> or <code>decided</code>) or <code>invalid_state</code> (any state but
/// <code>awaiting_decision</code>, details <code>{state}</code>). Called outside the lock it returns 0 with
/// <code>server_error</code> and one error log line. It writes nothing.
ClassMethod Check(workspaceId As %String, generation As %Integer, decisionIssueId As %String, Output code As %String, Output details As %DynamicObject) As %Boolean
{
	Set code = "", details = ""
	If $Get(^||Contrast.Request("locked")) '= workspaceId {
		Do ##class(Contrast.Log).Write("error", "server_error", "the humidity decision was checked outside the workspace lock")
		Set code = "server_error"
		Quit 0
	}
	// Only the base workspace raises a humidity decision; every other workspace shows it read only.
	Set row = $Select(workspaceId = "base": ##class(Contrast.Data.DecisionIssue).KeyIdxOpen(workspaceId, decisionIssueId), 1: "")
	If '$IsObject(row) || (row.subjectKind '= "humidity") {
		Set code = "not_found"
		Quit 0
	}
	If row.generation '= generation {
		Set code = "generation_ended", details = {}
		Do details.%Set("currentGeneration", +generation, "number")
		Quit 0
	}
	If (row.state = "deciding") || (row.state = "decided") {
		Set code = "already_decided"
		Quit 0
	}
	If row.state '= "awaiting_decision" {
		Set code = "invalid_state", details = {"state": (row.state)}
		Quit 0
	}
	Quit 1
}

/// The decide route's work: <method>Check</method>, then the choice recorded by
/// <class>Contrast.Weather.Callbacks</class> <code>RecordChoice</code> with actor <code>local</code> and choice
/// source <code>panel</code>, which gives <var>operation</var>, the decision's operation. A refusal returns $$$OK with
/// <var>code</var> and <var>details</var> set and nothing written. An error status only for a fault of ours, or when
/// it is called outside the caller's lock or transaction.
ClassMethod Choose(workspaceId As %String, generation As %Integer, decisionIssueId As %String, optionId As %String, comment As %String, correlationId As %String, Output operation As %DynamicObject, Output code As %String, Output details As %DynamicObject) As %Status
{
	Set operation = "", code = "", details = ""
	If $Get(^||Contrast.Request("locked")) '= workspaceId Quit ##class(Contrast.Engine).Error("server_error", , "the humidity choice runs only under the workspace lock")
	If $TLevel = 0 Quit ##class(Contrast.Engine).Error("server_error", , "the humidity choice runs only inside the caller's transaction")
	If '..Check(workspaceId, generation, decisionIssueId, .code, .details) Quit $$$OK
	Set sc = $$$OK
	Try {
		Set sc = ##class(Contrast.Weather.Callbacks).RecordChoice(workspaceId, generation, decisionIssueId, optionId, comment, "local", "panel", correlationId, .operation)
		If $$$ISOK(sc) && '$IsObject(operation) Set sc = ##class(Contrast.Engine).Error("server_error", , "the humidity choice was recorded without an operation")
	} Catch ex {
		Set sc = ex.AsStatus()
	}
	If $$$ISERR(sc) Set operation = ""
	Quit sc
}

}
