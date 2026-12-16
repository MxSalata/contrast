/// One line of a recorded receipt.
/// <p>This class holds the columns only.</p>
Class Contrast.Data.ReceiptLine Extends %Persistent
{

/// The workspace the row belongs to.
Property workspaceId As %String(MAXLEN = 32) [ Required ];

/// The workspace generation the row was written in.
Property generation As %Integer [ Required ];

Property receiptId As %String(MAXLEN = 32) [ Required ];

Property partId As %String(MAXLEN = 16) [ Required ];

/// The supply shipment line uid.
Property shipmentLineId As %String(MAXLEN = 40) [ Required ];

/// <receiptId>.<partId>
Property lotId As %String(MAXLEN = 48) [ Required ];

Property quantity As %Integer [ Required ];

Property expiryDate As %Date [ Required ];

Index KeyIdx On (workspaceId, receiptId, partId) [ Unique ];

Storage Default
{
<Data name="ReceiptLineDefaultData">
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
<Value>receiptId</Value>
</Value>
<Value name="5">
<Value>partId</Value>
</Value>
<Value name="6">
<Value>shipmentLineId</Value>
</Value>
<Value name="7">
<Value>lotId</Value>
</Value>
<Value name="8">
<Value>quantity</Value>
</Value>
<Value name="9">
<Value>expiryDate</Value>
</Value>
</Data>
<DataLocation>^Contrast.Data.ReceiptLineD</DataLocation>
<DefaultData>ReceiptLineDefaultData</DefaultData>
<IdLocation>^Contrast.Data.ReceiptLineD</IdLocation>
<IndexLocation>^Contrast.Data.ReceiptLineI</IndexLocation>
<StreamLocation>^Contrast.Data.ReceiptLineS</StreamLocation>
<Type>%Storage.Persistent</Type>
}

}
