/// One row per demo visitor.
/// <p>This class holds the columns only.</p>
Class Contrast.Data.Visitor Extends %Persistent
{

/// 16 random lower-case hex characters; not a secret.
Property visitorId As %String(MAXLEN = 16) [ Required ];

/// The SHA-256 of the visitor token; the token itself is never stored.
Property tokenHash As %String(MAXLEN = 64) [ Required ];

Property state As %String(MAXLEN = 8, VALUELIST = ",active,expired,purged") [ Required ];

/// The salted hash of the client address; cleared at purge.
Property sourceHash As %String(MAXLEN = 16);

Property createdAt As %TimeStamp [ Required ];

Property lastSeenAt As %TimeStamp [ Required ];

Property expiresAt As %TimeStamp [ Required ];

Index KeyIdx On visitorId [ Unique ];

Index TokenHashIdx On tokenHash [ Unique ];

Index StateExpiresAtIdx On (state, expiresAt);

Index SourceHashCreatedAtIdx On (sourceHash, createdAt);

Index CreatedAtIdx On createdAt;

Storage Default
{
<Data name="VisitorDefaultData">
<Value name="1">
<Value>%%CLASSNAME</Value>
</Value>
<Value name="2">
<Value>visitorId</Value>
</Value>
<Value name="3">
<Value>tokenHash</Value>
</Value>
<Value name="4">
<Value>state</Value>
</Value>
<Value name="5">
<Value>sourceHash</Value>
</Value>
<Value name="6">
<Value>createdAt</Value>
</Value>
<Value name="7">
<Value>lastSeenAt</Value>
</Value>
<Value name="8">
<Value>expiresAt</Value>
</Value>
</Data>
<DataLocation>^Contrast.Data.VisitorD</DataLocation>
<DefaultData>VisitorDefaultData</DefaultData>
<IdLocation>^Contrast.Data.VisitorD</IdLocation>
<IndexLocation>^Contrast.Data.VisitorI</IndexLocation>
<StreamLocation>^Contrast.Data.VisitorS</StreamLocation>
<Type>%Storage.Persistent</Type>
}

}
