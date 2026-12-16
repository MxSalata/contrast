/// Every change, in order.
/// <p>This class holds the columns only.</p>
Class Contrast.Data.AuditEvent Extends %Persistent
{

/// The workspace the row belongs to.
Property workspaceId As %String(MAXLEN = 32) [ Required ];

/// The workspace generation the row was written in.
Property generation As %Integer [ Required ];

Property id As %String(MAXLEN = 32) [ Required ];

/// The number of the id, for ordering.
Property seq As %Integer [ Required ];

Property type As %String(MAXLEN = 24, VALUELIST = ",import_completed,workspace_created,workspace_reset,workspace_expired,settings_changed,plan_published,release_approved,release_cancelled,packing_started,handoff_delivered,handoff_failed,shortage_opened,shortage_resolved,decision_issue_raised,analysis_completed,decision_recorded,decision_superseded,receipt_recorded,exposure_opened,exposure_ended,ai_called,ai_fallback,late_work_refused,inspection_answered") [ Required ];

Property at As %TimeStamp [ Required ];

Property planningDate As %Date [ Required ];

/// After the change.
Property workspaceRevision As %Integer [ Required ];

Property actor As %String(MAXLEN = 8, VALUELIST = ",local,visitor,system,product") [ Required ];

Property objectType As %String(MAXLEN = 24, VALUELIST = ",workspace,plan,release,packing_task,shortage,decision_issue,receipt,handoff,exposure_episode,product_part,product_lot,product_location,product_issue");

Property objectId As %String(MAXLEN = 64);

/// Small facts of the change, as JSON; never a token, key, password or address.
Property detail As %String(MAXLEN = 16000) [ Required ];

/// The correlation id of the request that caused the row, or one minted for a service.
Property correlationId As %String(MAXLEN = 64) [ Required ];

Index KeyIdx On (workspaceId, id) [ Unique ];

Index WsGenSeqIdx On (workspaceId, generation, seq) [ Unique ];

Index WsTypeAtIdx On (workspaceId, type, at);

Storage Default
{
<Data name="AuditEventDefaultData">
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
<Value>seq</Value>
</Value>
<Value name="6">
<Value>type</Value>
</Value>
<Value name="7">
<Value>at</Value>
</Value>
<Value name="8">
<Value>planningDate</Value>
</Value>
<Value name="9">
<Value>workspaceRevision</Value>
</Value>
<Value name="10">
<Value>actor</Value>
</Value>
<Value name="11">
<Value>objectType</Value>
</Value>
<Value name="12">
<Value>objectId</Value>
</Value>
<Value name="13">
<Value>detail</Value>
</Value>
<Value name="14">
<Value>correlationId</Value>
</Value>
</Data>
<DataLocation>^Contrast.Data.AuditEventD</DataLocation>
<DefaultData>AuditEventDefaultData</DefaultData>
<IdLocation>^Contrast.Data.AuditEventD</IdLocation>
<IndexLocation>^Contrast.Data.AuditEventI</IndexLocation>
<StreamLocation>^Contrast.Data.AuditEventS</StreamLocation>
<Type>%Storage.Persistent</Type>
}

}
