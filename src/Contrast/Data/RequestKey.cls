/// The first answer to a change sent with an idempotency key, kept for the generation.
/// <p>This class holds the columns only.</p>
Class Contrast.Data.RequestKey Extends %Persistent
{

/// The workspace the row belongs to.
Property workspaceId As %String(MAXLEN = 32) [ Required ];

/// The workspace generation the row was written in.
Property generation As %Integer [ Required ];

/// The generation the request carried: its <code>X-Contrast-Generation</code>, or the workspace's generation when it
/// sent none. It equals <property>generation</property> for every answer but a reset's, which is written in the new
/// generation and names the one the request ended. A row stored before this column existed holds "" here and is read
/// as carrying its own <property>generation</property>.
Property requestGeneration As %Integer;

/// The Idempotency-Key.
Property key As %String(MAXLEN = 36) [ Required ];

Property requestHash As %String(MAXLEN = 64) [ Required ];

Property method As %String(MAXLEN = 8) [ Required ];

Property path As %String(MAXLEN = 200) [ Required ];

Property httpStatus As %Integer [ Required ];

/// The first answer's body, at most its first 131,072 characters.
Property responseBody As %Stream.GlobalCharacter [ Required ];

/// 1 when the answer was longer and was cut, else 0.
Property truncated As %Boolean [ Required ];

Property createdAt As %TimeStamp [ Required ];

Index KeyIdx On (workspaceId, generation, key) [ Unique ];

Storage Default
{
<Data name="RequestKeyDefaultData">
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
<Value>key</Value>
</Value>
<Value name="5">
<Value>requestHash</Value>
</Value>
<Value name="6">
<Value>method</Value>
</Value>
<Value name="7">
<Value>path</Value>
</Value>
<Value name="8">
<Value>httpStatus</Value>
</Value>
<Value name="9">
<Value>responseBody</Value>
</Value>
<Value name="10">
<Value>truncated</Value>
</Value>
<Value name="11">
<Value>createdAt</Value>
</Value>
<Value name="12">
<Value>requestGeneration</Value>
</Value>
</Data>
<DataLocation>^Contrast.Data.RequestKeyD</DataLocation>
<DefaultData>RequestKeyDefaultData</DefaultData>
<IdLocation>^Contrast.Data.RequestKeyD</IdLocation>
<IndexLocation>^Contrast.Data.RequestKeyI</IndexLocation>
<StreamLocation>^Contrast.Data.RequestKeyS</StreamLocation>
<Type>%Storage.Persistent</Type>
}

}
