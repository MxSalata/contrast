/// A stored release preview.
/// <p>This class holds the columns only.</p>
Class Contrast.Data.Preview Extends %Persistent
{

/// The workspace the row belongs to.
Property workspaceId As %String(MAXLEN = 32) [ Required ];

/// The workspace generation the row was written in.
Property generation As %Integer [ Required ];

/// The preview token.
Property id As %String(MAXLEN = 35) [ Required ];

Property state As %String(MAXLEN = 8, VALUELIST = ",valid,used,expired") [ Required ];

/// Empty when the request named its orders.
Property selection As %String(MAXLEN = 16, VALUELIST = ",due_now");

/// The orders in the release, sorted, as JSON.
Property orderIds As %String(MAXLEN = 16000) [ Required ];

/// Orders of the selection left out, as JSON.
Property excluded As %Stream.GlobalCharacter [ Required ];

/// JSON array of {orderId, partId, lotId, quantity}.
Property picks As %Stream.GlobalCharacter [ Required ];

Property releaseDigest As %String(MAXLEN = 64) [ Required ];

Property rulesHash As %String(MAXLEN = 64) [ Required ];

/// The plan it was taken from.
Property planId As %String(MAXLEN = 32) [ Required ];

Property workspaceRevision As %Integer [ Required ];

Property orderCount As %Integer [ Required ];

Property basketCount As %Integer [ Required ];

Property unitCount As %Integer [ Required ];

Property lotCount As %Integer [ Required ];

Property usedByReleaseId As %String(MAXLEN = 32);

Property createdAt As %TimeStamp [ Required ];

Property expiresAt As %TimeStamp [ Required ];

Index KeyIdx On (workspaceId, id) [ Unique ];

Index WsGenStateIdx On (workspaceId, generation, state);

Storage Default
{
<Data name="PreviewDefaultData">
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
<Value>selection</Value>
</Value>
<Value name="7">
<Value>orderIds</Value>
</Value>
<Value name="8">
<Value>excluded</Value>
</Value>
<Value name="9">
<Value>picks</Value>
</Value>
<Value name="10">
<Value>releaseDigest</Value>
</Value>
<Value name="11">
<Value>rulesHash</Value>
</Value>
<Value name="12">
<Value>planId</Value>
</Value>
<Value name="13">
<Value>workspaceRevision</Value>
</Value>
<Value name="14">
<Value>orderCount</Value>
</Value>
<Value name="15">
<Value>basketCount</Value>
</Value>
<Value name="16">
<Value>unitCount</Value>
</Value>
<Value name="17">
<Value>lotCount</Value>
</Value>
<Value name="18">
<Value>usedByReleaseId</Value>
</Value>
<Value name="19">
<Value>createdAt</Value>
</Value>
<Value name="20">
<Value>expiresAt</Value>
</Value>
</Data>
<DataLocation>^Contrast.Data.PreviewD</DataLocation>
<DefaultData>PreviewDefaultData</DefaultData>
<IdLocation>^Contrast.Data.PreviewD</IdLocation>
<IndexLocation>^Contrast.Data.PreviewI</IndexLocation>
<StreamLocation>^Contrast.Data.PreviewS</StreamLocation>
<Type>%Storage.Persistent</Type>
}

}
