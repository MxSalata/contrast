/// One line of a release's packing list scanned as picked: the units of one lot for one order.
/// <p>This class holds the columns only. A pick changes no stock, reservation or plan: it is a record of the scan. A
/// pick undone keeps its row with the state <code>undone</code>; scanned again, the same row reads <code>picked</code>
/// again.</p>
Class Contrast.Data.Pick Extends %Persistent
{

/// The workspace the row belongs to.
Property workspaceId As %String(MAXLEN = 32) [ Required ];

/// The workspace generation the row was written in.
Property generation As %Integer [ Required ];

Property releaseId As %String(MAXLEN = 32) [ Required ];

Property orderId As %String(MAXLEN = 36) [ Required ];

/// A lot uid, or a receipt lot, as the release's reservation names it.
Property lotId As %String(MAXLEN = 48) [ Required ];

Property partId As %String(MAXLEN = 16) [ Required ];

/// The units of the line, as the release reserved them.
Property quantity As %Integer [ Required ];

Property state As %String(MAXLEN = 8, VALUELIST = ",picked,undone") [ Required ];

/// Where the scan came from: <code>page</code>, the packing list's scan bar, or <code>api</code>, any other caller.
Property source As %String(MAXLEN = 8, VALUELIST = ",page,api") [ Required ];

Property pickedAt As %TimeStamp [ Required ];

Property undoneAt As %TimeStamp;

/// The correlation id of the request that last changed the row.
Property correlationId As %String(MAXLEN = 64);

Index KeyIdx On (workspaceId, generation, releaseId, orderId, lotId) [ Unique ];

Index WsReleaseIdx On (workspaceId, releaseId);

Storage Default
{
<Data name="PickDefaultData">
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
<Value>releaseId</Value>
</Value>
<Value name="5">
<Value>orderId</Value>
</Value>
<Value name="6">
<Value>lotId</Value>
</Value>
<Value name="7">
<Value>partId</Value>
</Value>
<Value name="8">
<Value>quantity</Value>
</Value>
<Value name="9">
<Value>state</Value>
</Value>
<Value name="10">
<Value>source</Value>
</Value>
<Value name="11">
<Value>pickedAt</Value>
</Value>
<Value name="12">
<Value>undoneAt</Value>
</Value>
<Value name="13">
<Value>correlationId</Value>
</Value>
</Data>
<DataLocation>^Contrast.Data.PickD</DataLocation>
<DefaultData>PickDefaultData</DefaultData>
<IdLocation>^Contrast.Data.PickD</IdLocation>
<IndexLocation>^Contrast.Data.PickI</IndexLocation>
<StreamLocation>^Contrast.Data.PickS</StreamLocation>
<Type>%Storage.Persistent</Type>
}

}
