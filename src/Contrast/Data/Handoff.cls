/// Work on a product object after a commit, written only through Contrast.Handoff.Enqueue.
/// <p>This class holds the columns only.</p>
Class Contrast.Data.Handoff Extends %Persistent
{

/// The workspace the row belongs to.
Property workspaceId As %String(MAXLEN = 32) [ Required ];

/// The workspace generation the row was written in.
Property generation As %Integer [ Required ];

Property id As %String(MAXLEN = 32) [ Required ];

Property kind As %String(MAXLEN = 24, VALUELIST = ",packing_task_create,packing_task_start,packing_task_cancel,reservation_mirror,decision_flag_sync,decision_issue_raise,decision_complete,decision_task_cancel,humidity_flag_sync,humidity_issue_raise,receipt_mirror") [ Required ];

Property state As %String(MAXLEN = 10, VALUELIST = ",queued,running,delivered,failed,cancelled") [ Required ];

/// The generation whose objects it acts on.
Property targetGeneration As %Integer [ Required ];

Property objectType As %String(MAXLEN = 24, VALUELIST = ",workspace,plan,release,packing_task,shortage,decision_issue,receipt,handoff,exposure_episode,product_part,product_lot,product_location,product_issue") [ Required ];

Property objectId As %String(MAXLEN = 64) [ Required ];

/// What the worker needs, as JSON; never a secret.
Property payload As %String(MAXLEN = 16000) [ Required ];

Property attempts As %Integer [ Required ];

Property nextAttemptAt As %TimeStamp [ Required ];

Property claimedAt As %TimeStamp;

Property deliveredAt As %TimeStamp;

/// When the worker first claimed the row; set once.
Property firstAttemptAt As %TimeStamp;

/// The product id it got.
Property productRef As %String(MAXLEN = 64);

/// The product status and message; never a header or a secret.
Property lastError As %String(MAXLEN = 500);

/// Set when a later hand-off for the same object cancelled it.
Property replacedById As %String(MAXLEN = 32);

/// When the row was written; never changed.
Property createdAt As %TimeStamp [ Required ];

/// The correlation id of the request that caused the row, or one minted for a service.
Property correlationId As %String(MAXLEN = 64) [ Required ];

/// When the worker first heard "not yet" for the row; cleared with firstAttemptAt by an operator's retry.
Property firstNotYetAt As %TimeStamp;

Index KeyIdx On (workspaceId, id) [ Unique ];

Index StateNextAttemptAtIdx On (state, nextAttemptAt);

Index WsKindObjectIdStateIdx On (workspaceId, kind, objectId, state);

Storage Default
{
<Data name="HandoffDefaultData">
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
<Value>targetGeneration</Value>
</Value>
<Value name="8">
<Value>objectType</Value>
</Value>
<Value name="9">
<Value>objectId</Value>
</Value>
<Value name="10">
<Value>payload</Value>
</Value>
<Value name="11">
<Value>attempts</Value>
</Value>
<Value name="12">
<Value>nextAttemptAt</Value>
</Value>
<Value name="13">
<Value>claimedAt</Value>
</Value>
<Value name="14">
<Value>deliveredAt</Value>
</Value>
<Value name="15">
<Value>firstAttemptAt</Value>
</Value>
<Value name="16">
<Value>productRef</Value>
</Value>
<Value name="17">
<Value>lastError</Value>
</Value>
<Value name="18">
<Value>replacedById</Value>
</Value>
<Value name="19">
<Value>createdAt</Value>
</Value>
<Value name="20">
<Value>correlationId</Value>
</Value>
<Value name="21">
<Value>firstNotYetAt</Value>
</Value>
</Data>
<DataLocation>^Contrast.Data.HandoffD</DataLocation>
<DefaultData>HandoffDefaultData</DefaultData>
<IdLocation>^Contrast.Data.HandoffD</IdLocation>
<IndexLocation>^Contrast.Data.HandoffI</IndexLocation>
<StreamLocation>^Contrast.Data.HandoffS</StreamLocation>
<Type>%Storage.Persistent</Type>
}

}
