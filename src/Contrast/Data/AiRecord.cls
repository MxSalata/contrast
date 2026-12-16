/// What the model or the rules were given and returned, once per evidence revision.
/// <p>This class holds the columns only.</p>
Class Contrast.Data.AiRecord Extends %Persistent
{

/// The workspace the row belongs to.
Property workspaceId As %String(MAXLEN = 32) [ Required ];

/// The workspace generation the row was written in.
Property generation As %Integer [ Required ];

Property id As %String(MAXLEN = 32) [ Required ];

Property decisionIssueId As %String(MAXLEN = 64) [ Required ];

Property episodeId As %String(MAXLEN = 48) [ Required ];

Property evidenceRevision As %Integer [ Required ];

Property mode As %String(MAXLEN = 5, VALUELIST = ",rules,live") [ Required ];

Property source As %String(MAXLEN = 5, VALUELIST = ",model,rules") [ Required ];

Property fallbackReason As %String(MAXLEN = 16, VALUELIST = ",no_key,switched_off,budget_spent,timeout,provider_error,output_refused,model_not_priced");

/// Never the key.
Property provider As %String(MAXLEN = 64);

Property model As %String(MAXLEN = 64);

Property promptVersion As %String(MAXLEN = 64);

Property bundleHash As %String(MAXLEN = 64) [ Required ];

/// The evidence bundle, as JSON.
Property bundle As %Stream.GlobalCharacter [ Required ];

/// The model's answer, its first 16 KB.
Property outputRaw As %Stream.GlobalCharacter;

/// The checked proposal, as JSON.
Property output As %String(MAXLEN = 16000) [ Required ];

/// Passed, or why it was refused, as JSON.
Property validation As %String(MAXLEN = 16000) [ Required ];

Property inputTokens As %Integer;

Property outputTokens As %Integer;

/// Whole micro-dollars.
Property costMicroUsd As %Integer;

Property durationMs As %Integer;

Property startedAt As %TimeStamp [ Required ];

Property endedAt As %TimeStamp;

/// The correlation id of the request that caused the row, or one minted for a service.
Property correlationId As %String(MAXLEN = 64) [ Required ];

Index KeyIdx On (workspaceId, id) [ Unique ];

Index WsEpisodeIdEvidenceRevisionIdx On (workspaceId, episodeId, evidenceRevision) [ Unique ];

Index StartedAtIdx On startedAt;

Storage Default
{
<Data name="AiRecordDefaultData">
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
<Value>decisionIssueId</Value>
</Value>
<Value name="6">
<Value>episodeId</Value>
</Value>
<Value name="7">
<Value>evidenceRevision</Value>
</Value>
<Value name="8">
<Value>mode</Value>
</Value>
<Value name="9">
<Value>source</Value>
</Value>
<Value name="10">
<Value>fallbackReason</Value>
</Value>
<Value name="11">
<Value>provider</Value>
</Value>
<Value name="12">
<Value>model</Value>
</Value>
<Value name="13">
<Value>promptVersion</Value>
</Value>
<Value name="14">
<Value>bundleHash</Value>
</Value>
<Value name="15">
<Value>bundle</Value>
</Value>
<Value name="16">
<Value>outputRaw</Value>
</Value>
<Value name="17">
<Value>output</Value>
</Value>
<Value name="18">
<Value>validation</Value>
</Value>
<Value name="19">
<Value>inputTokens</Value>
</Value>
<Value name="20">
<Value>outputTokens</Value>
</Value>
<Value name="21">
<Value>costMicroUsd</Value>
</Value>
<Value name="22">
<Value>durationMs</Value>
</Value>
<Value name="23">
<Value>startedAt</Value>
</Value>
<Value name="24">
<Value>endedAt</Value>
</Value>
<Value name="25">
<Value>correlationId</Value>
</Value>
</Data>
<DataLocation>^Contrast.Data.AiRecordD</DataLocation>
<DefaultData>AiRecordDefaultData</DefaultData>
<IdLocation>^Contrast.Data.AiRecordD</IdLocation>
<IndexLocation>^Contrast.Data.AiRecordI</IndexLocation>
<StreamLocation>^Contrast.Data.AiRecordS</StreamLocation>
<Type>%Storage.Persistent</Type>
}

}
