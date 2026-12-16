/// An approved release. Only its state columns change after the commit.
/// <p>This class holds the columns only.</p>
Class Contrast.Data.Release Extends %Persistent
{

/// The workspace the row belongs to.
Property workspaceId As %String(MAXLEN = 32) [ Required ];

/// The workspace generation the row was written in.
Property generation As %Integer [ Required ];

Property id As %String(MAXLEN = 32) [ Required ];

Property state As %String(MAXLEN = 10, VALUELIST = ",released,cancelled") [ Required ];

Property previewId As %String(MAXLEN = 35) [ Required ];

/// Sorted, as JSON.
Property orderIds As %String(MAXLEN = 16000) [ Required ];

Property orderCount As %Integer [ Required ];

Property basketCount As %Integer [ Required ];

Property unitCount As %Integer [ Required ];

Property lotCount As %Integer [ Required ];

Property releaseDigest As %String(MAXLEN = 64) [ Required ];

Property rulesHash As %String(MAXLEN = 64) [ Required ];

/// In force at approval.
Property planningDate As %Date [ Required ];

/// The plan recomputed under the lock.
Property planIdBefore As %String(MAXLEN = 32) [ Required ];

/// The plan this release published.
Property planIdAfter As %String(MAXLEN = 32) [ Required ];

Property approvedBy As %String(MAXLEN = 8, VALUELIST = ",local,visitor") [ Required ];

Property idempotencyKey As %String(MAXLEN = 36) [ Required ];

Property approvedAt As %TimeStamp [ Required ];

Property cancelledAt As %TimeStamp;

Property cancelledBy As %String(MAXLEN = 8, VALUELIST = ",local,visitor,system,product");

/// The correlation id of the request that caused the row, or one minted for a service.
Property correlationId As %String(MAXLEN = 64) [ Required ];

Index KeyIdx On (workspaceId, id) [ Unique ];

Index WsGenStateIdx On (workspaceId, generation, state);

Storage Default
{
<Data name="ReleaseDefaultData">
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
<Value>state</Value>
</Value>
<Value name="6">
<Value>previewId</Value>
</Value>
<Value name="7">
<Value>orderIds</Value>
</Value>
<Value name="8">
<Value>orderCount</Value>
</Value>
<Value name="9">
<Value>basketCount</Value>
</Value>
<Value name="10">
<Value>unitCount</Value>
</Value>
<Value name="11">
<Value>lotCount</Value>
</Value>
<Value name="12">
<Value>releaseDigest</Value>
</Value>
<Value name="13">
<Value>rulesHash</Value>
</Value>
<Value name="14">
<Value>planningDate</Value>
</Value>
<Value name="15">
<Value>planIdBefore</Value>
</Value>
<Value name="16">
<Value>planIdAfter</Value>
</Value>
<Value name="17">
<Value>approvedBy</Value>
</Value>
<Value name="18">
<Value>idempotencyKey</Value>
</Value>
<Value name="19">
<Value>approvedAt</Value>
</Value>
<Value name="20">
<Value>cancelledAt</Value>
</Value>
<Value name="21">
<Value>cancelledBy</Value>
</Value>
<Value name="22">
<Value>correlationId</Value>
</Value>
</Data>
<DataLocation>^Contrast.Data.ReleaseD</DataLocation>
<DefaultData>ReleaseDefaultData</DefaultData>
<IdLocation>^Contrast.Data.ReleaseD</IdLocation>
<IndexLocation>^Contrast.Data.ReleaseI</IndexLocation>
<StreamLocation>^Contrast.Data.ReleaseS</StreamLocation>
<Type>%Storage.Persistent</Type>
}

}
