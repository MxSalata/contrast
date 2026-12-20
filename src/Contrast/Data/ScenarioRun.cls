/// One run of the shown deliveries in Supply Chain Orchestrator's Scenario Analysis, as Contrast asked for it and read
/// it back: the workspace, generation and shortage it belongs to, the shipments sent, the product's run uid, and what
/// the product's run record and its notes held once the run was complete.
/// <p>This class holds the columns; every write goes through <class>Contrast.SAM.Runs</class>.</p>
Class Contrast.Data.ScenarioRun Extends %Persistent
{

/// <code>"sr-"</code>, the generation, <code>"-"</code> and 12 lower-case hexadecimal characters.
Property id As %String(MAXLEN = 40) [ Required ];

/// The workspace the run belongs to; <code>base</code> for the run made at start.
Property workspaceId As %String(MAXLEN = 32) [ Required ];

/// The workspace generation the run was asked in.
Property generation As %Integer [ Required ];

/// The shortage episode whose deliveries were sent.
Property episodeId As %String(MAXLEN = 64) [ Required ];

/// The part of the shortage.
Property partId As %String(MAXLEN = 64) [ Required ];

/// <code>own</code> for a run a person asked for, <code>base</code> for the run made at start.
Property kind As %String(MAXLEN = 4, VALUELIST = ",own,base") [ Required ];

/// The workspace's current plan when the run was asked for.
Property planId As %String(MAXLEN = 32) [ Required ];

/// The SHA-256, in hexadecimal, of the workspace's own rows the run reads (releases, reservations, receipts and
/// settings) when the run was asked for.
Property inputDigest As %String(MAXLEN = 64) [ Required ];

/// The shipment ids sent, in the table's order, joined by commas.
Property shipmentIds As %String(MAXLEN = 128) [ Required ];

/// The run's uid in the product: the product's own, from its answer to the start; until then the uid Contrast sends
/// with the request, <code>"CONTRAST-R-"</code> and 24 upper-case hexadecimal characters.
Property productRunUid As %String(MAXLEN = 40) [ Required ];

/// The run's context id, from the product's run record.
Property contextId As %String(MAXLEN = 64);

Property state As %String(MAXLEN = 10, VALUELIST = ",requested,queued,running,complete,failed,retired") [ Required ];

/// The product's own word for the run's status, as last read.
Property productStatus As %String(MAXLEN = 40);

Property failureCode As %String(MAXLEN = 20, VALUELIST = ",start_refused,product_failed,timeout,no_option,multi_part,result_unreadable,reset,expired");

/// Why the run failed, in our own words, never the product's.
Property failureText As %String(MAXLEN = 500);

/// A JSON array, one element per option of the run's report, read from the record and its notes.
Property result As %Stream.GlobalCharacter;

/// The snapshot of the run's option that receives nothing, which the clean-up resolves the run with.
Property holdSnapshotId As %String(MAXLEN = 64);

/// When the run was asked for (UTC).
Property requestedAt As %TimeStamp [ Required ];

/// When the product started the run (UTC), from its record.
Property startedAt As %TimeStamp;

/// When the product ended the run (UTC), from its record.
Property endedAt As %TimeStamp;

/// When the product's record of the run was last read (UTC).
Property lastReadAt As %TimeStamp;

/// When the run's snapshots were handed back to the product (UTC).
Property cleanedAt As %TimeStamp;

Property correlationId As %String(MAXLEN = 40);

Index KeyIdx On id [ Unique ];

Index UidIdx On productRunUid [ Unique ];

Index WsEpisodeIdx On (workspaceId, episodeId, requestedAt);

Index WsGenStateIdx On (workspaceId, generation, state);

Index StateIdx On (state, requestedAt);

Storage Default
{
<Data name="ScenarioRunDefaultData">
<Value name="1">
<Value>%%CLASSNAME</Value>
</Value>
<Value name="2">
<Value>id</Value>
</Value>
<Value name="3">
<Value>workspaceId</Value>
</Value>
<Value name="4">
<Value>generation</Value>
</Value>
<Value name="5">
<Value>episodeId</Value>
</Value>
<Value name="6">
<Value>partId</Value>
</Value>
<Value name="7">
<Value>kind</Value>
</Value>
<Value name="8">
<Value>planId</Value>
</Value>
<Value name="9">
<Value>inputDigest</Value>
</Value>
<Value name="10">
<Value>shipmentIds</Value>
</Value>
<Value name="11">
<Value>productRunUid</Value>
</Value>
<Value name="12">
<Value>contextId</Value>
</Value>
<Value name="13">
<Value>state</Value>
</Value>
<Value name="14">
<Value>productStatus</Value>
</Value>
<Value name="15">
<Value>failureCode</Value>
</Value>
<Value name="16">
<Value>failureText</Value>
</Value>
<Value name="17">
<Value>result</Value>
</Value>
<Value name="18">
<Value>holdSnapshotId</Value>
</Value>
<Value name="19">
<Value>requestedAt</Value>
</Value>
<Value name="20">
<Value>startedAt</Value>
</Value>
<Value name="21">
<Value>endedAt</Value>
</Value>
<Value name="22">
<Value>lastReadAt</Value>
</Value>
<Value name="23">
<Value>cleanedAt</Value>
</Value>
<Value name="24">
<Value>correlationId</Value>
</Value>
</Data>
<DataLocation>^Contrast.Data.ScenarioRunD</DataLocation>
<DefaultData>ScenarioRunDefaultData</DefaultData>
<IdLocation>^Contrast.Data.ScenarioRunD</IdLocation>
<IndexLocation>^Contrast.Data.ScenarioRunI</IndexLocation>
<StreamLocation>^Contrast.Data.ScenarioRunS</StreamLocation>
<Type>%Storage.Persistent</Type>
}

}
