/// A recorded receipt.
/// <p>This class holds the columns only.</p>
Class Contrast.Data.Receipt Extends %Persistent
{

/// The workspace the row belongs to.
Property workspaceId As %String(MAXLEN = 32) [ Required ];

/// The workspace generation the row was written in.
Property generation As %Integer [ Required ];

Property id As %String(MAXLEN = 32) [ Required ];

Property kind As %String(MAXLEN = 10, VALUELIST = ",dock,simulated") [ Required ];

/// The supply shipment uid.
Property shipmentId As %String(MAXLEN = 36) [ Required ];

Property receivedDate As %Date [ Required ];

Property label As %String(MAXLEN = 40);

/// In force when recorded.
Property planningDate As %Date [ Required ];

Property recordedAt As %TimeStamp [ Required ];

Index KeyIdx On (workspaceId, id) [ Unique ];

Index WsGenShipmentIdIdx On (workspaceId, generation, shipmentId) [ Unique ];

Storage Default
{
<Data name="ReceiptDefaultData">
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
<Value>shipmentId</Value>
</Value>
<Value name="7">
<Value>receivedDate</Value>
</Value>
<Value name="8">
<Value>label</Value>
</Value>
<Value name="9">
<Value>planningDate</Value>
</Value>
<Value name="10">
<Value>recordedAt</Value>
</Value>
</Data>
<DataLocation>^Contrast.Data.ReceiptD</DataLocation>
<DefaultData>ReceiptDefaultData</DefaultData>
<IdLocation>^Contrast.Data.ReceiptD</IdLocation>
<IndexLocation>^Contrast.Data.ReceiptI</IndexLocation>
<StreamLocation>^Contrast.Data.ReceiptS</StreamLocation>
<Type>%Storage.Persistent</Type>
}

}
