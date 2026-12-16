/// The lasting record that one part is short.
/// <p>This class holds the columns only.</p>
Class Contrast.Data.ShortageEpisode Extends %Persistent
{

/// The workspace the row belongs to.
Property workspaceId As %String(MAXLEN = 32) [ Required ];

/// The workspace generation the row was written in.
Property generation As %Integer [ Required ];

Property id As %String(MAXLEN = 48) [ Required ];

Property partId As %String(MAXLEN = 16) [ Required ];

Property state As %String(MAXLEN = 20, VALUELIST = ",decision_required,action_outstanding,resolved") [ Required ];

/// The part id while the episode is open, its own id once resolved, so a part has one open episode.
Property openSlot As %String(MAXLEN = 48) [ Required ];

Property evidenceRevision As %Integer [ Required ];

Property decisionDigest As %String(MAXLEN = 64) [ Required ];

/// The last re-review trigger.
Property lastTrigger As %String(MAXLEN = 20, VALUELIST = ",receipt,next_day_review,evidence_changed");

Property lastDecisionIssueId As %String(MAXLEN = 48);

/// The option of the last decision.
Property lastOption As %String(MAXLEN = 16, VALUELIST = ",ask_dock,chase_supplier,hold_review");

/// The shipment that option named, if any.
Property lastShipmentId As %String(MAXLEN = 36);

Property openedPlanId As %String(MAXLEN = 32) [ Required ];

Property resolvedPlanId As %String(MAXLEN = 32);

Property openedPlanningDate As %Date [ Required ];

Property openedAt As %TimeStamp [ Required ];

Property decidedAt As %TimeStamp;

Property resolvedAt As %TimeStamp;

Index KeyIdx On (workspaceId, id) [ Unique ];

Index WsGenOpenSlotIdx On (workspaceId, generation, openSlot) [ Unique ];

Index WsGenStateIdx On (workspaceId, generation, state);

Storage Default
{
<Data name="ShortageEpisodeDefaultData">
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
<Value>partId</Value>
</Value>
<Value name="6">
<Value>state</Value>
</Value>
<Value name="7">
<Value>openSlot</Value>
</Value>
<Value name="8">
<Value>evidenceRevision</Value>
</Value>
<Value name="9">
<Value>decisionDigest</Value>
</Value>
<Value name="10">
<Value>lastTrigger</Value>
</Value>
<Value name="11">
<Value>lastDecisionIssueId</Value>
</Value>
<Value name="12">
<Value>lastOption</Value>
</Value>
<Value name="13">
<Value>lastShipmentId</Value>
</Value>
<Value name="14">
<Value>openedPlanId</Value>
</Value>
<Value name="15">
<Value>resolvedPlanId</Value>
</Value>
<Value name="16">
<Value>openedPlanningDate</Value>
</Value>
<Value name="17">
<Value>openedAt</Value>
</Value>
<Value name="18">
<Value>decidedAt</Value>
</Value>
<Value name="19">
<Value>resolvedAt</Value>
</Value>
</Data>
<DataLocation>^Contrast.Data.ShortageEpisodeD</DataLocation>
<DefaultData>ShortageEpisodeDefaultData</DefaultData>
<IdLocation>^Contrast.Data.ShortageEpisodeD</IdLocation>
<IndexLocation>^Contrast.Data.ShortageEpisodeI</IndexLocation>
<StreamLocation>^Contrast.Data.ShortageEpisodeS</StreamLocation>
<Type>%Storage.Persistent</Type>
}

}
