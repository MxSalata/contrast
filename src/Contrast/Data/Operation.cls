/// Slow work a caller polls.
/// <p>This class holds the columns only.</p>
Class Contrast.Data.Operation Extends %Persistent
{

/// The workspace the row belongs to.
Property workspaceId As %String(MAXLEN = 32) [ Required ];

/// The workspace generation the row was written in.
Property generation As %Integer [ Required ];

Property id As %String(MAXLEN = 32) [ Required ];

Property kind As %String(MAXLEN = 16, VALUELIST = ",plan_refresh,analysis,decision,handoff,reset") [ Required ];

Property state As %String(MAXLEN = 10, VALUELIST = ",pending,running,succeeded,failed") [ Required ];

Property objectType As %String(MAXLEN = 24, VALUELIST = ",shortage,decision_issue,release,packing_task,workspace") [ Required ];

Property objectId As %String(MAXLEN = 64) [ Required ];

Property result As %String(MAXLEN = 16000);

Property errorCode As %String(MAXLEN = 32, VALUELIST = ",bad_request,idempotency_key_required,visitor_required,csrf,read_only,not_found,method_not_allowed,idempotency_conflict,stale_preview,preview_expired,already_released,stale_evidence,already_decided,option_not_legal,cancel_refused,invalid_state,generation_ended,plan_changed,workspace_expired,too_large,data_error,rate_limited,quota_exceeded,server_error,product_call_failed,workspace_busy,not_ready,production_stopped");

Property createdAt As %TimeStamp [ Required ];

Property startedAt As %TimeStamp;

Property endedAt As %TimeStamp;

/// The correlation id of the request that caused the row, or one minted for a service.
Property correlationId As %String(MAXLEN = 64) [ Required ];

Index KeyIdx On (workspaceId, id) [ Unique ];

Storage Default
{
<Data name="OperationDefaultData">
<Value name="1">
<Value>%%CLASSNAME</Value>
</Value>
<Value name="2">
<Value>workspaceId</Value>
</Value>
<Value name="3">
<Value>generation</Value>
</Value>
<Value name="4">
<Value>id</Value>
</Value>
<Value name="5">
<Value>kind</Value>
</Value>
<Value name="6">
<Value>state</Value>
</Value>
<Value name="7">
<Value>objectType</Value>
</Value>
<Value name="8">
<Value>objectId</Value>
</Value>
<Value name="9">
<Value>result</Value>
</Value>
<Value name="10">
<Value>errorCode</Value>
</Value>
<Value name="11">
<Value>createdAt</Value>
</Value>
<Value name="12">
<Value>startedAt</Value>
</Value>
<Value name="13">
<Value>endedAt</Value>
</Value>
<Value name="14">
<Value>correlationId</Value>
</Value>
</Data>
<DataLocation>^Contrast.Data.OperationD</DataLocation>
<DefaultData>OperationDefaultData</DefaultData>
<IdLocation>^Contrast.Data.OperationD</IdLocation>
<IndexLocation>^Contrast.Data.OperationI</IndexLocation>
<StreamLocation>^Contrast.Data.OperationS</StreamLocation>
<Type>%Storage.Persistent</Type>
}

}
