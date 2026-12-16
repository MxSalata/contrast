/// One row of the reservation ledger.
/// <p>This class holds the columns only.</p>
Class Contrast.Data.Reservation Extends %Persistent
{

/// The workspace the row belongs to.
Property workspaceId As %String(MAXLEN = 32) [ Required ];

/// The workspace generation the row was written in.
Property generation As %Integer [ Required ];

Property releaseId As %String(MAXLEN = 32) [ Required ];

Property orderId As %String(MAXLEN = 36) [ Required ];

/// A lot uid, or a receipt lot.
Property lotId As %String(MAXLEN = 48) [ Required ];

Property partId As %String(MAXLEN = 16) [ Required ];

/// Units, 1 or more.
Property quantity As %Integer [ Required ];

Property state As %String(MAXLEN = 8, VALUELIST = ",active,released") [ Required ];

Property createdAt As %TimeStamp [ Required ];

Property releasedAt As %TimeStamp;

Index KeyIdx On (workspaceId, releaseId, orderId, lotId) [ Unique ];

Index WsGenLotIdStateIdx On (workspaceId, generation, lotId, state);

Index WsReleaseIdIdx On (workspaceId, releaseId);

Storage Default
{
<Data name="ReservationDefaultData">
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
<Value>createdAt</Value>
</Value>
<Value name="11">
<Value>releasedAt</Value>
</Value>
</Data>
<DataLocation>^Contrast.Data.ReservationD</DataLocation>
<DefaultData>ReservationDefaultData</DefaultData>
<IdLocation>^Contrast.Data.ReservationD</IdLocation>
<IndexLocation>^Contrast.Data.ReservationI</IndexLocation>
<StreamLocation>^Contrast.Data.ReservationS</StreamLocation>
<Type>%Storage.Persistent</Type>
}

}
