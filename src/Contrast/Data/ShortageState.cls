/// The current figures of one shortage episode, updated in place by each plan publication; the source of the shortage cube.
/// <p>This class holds the columns only.</p>
Class Contrast.Data.ShortageState Extends %Persistent
{

/// The cube over this table is kept current from the changes recorded here.
Parameter DSTIME = "AUTO";

/// The workspace the row belongs to.
Property workspaceId As %String(MAXLEN = 32) [ Required ];

/// The workspace generation the row was written in.
Property generation As %Integer [ Required ];

Property episodeId As %String(MAXLEN = 48) [ Required ];

Property partId As %String(MAXLEN = 16) [ Required ];

/// The plan the figures come from.
Property planId As %String(MAXLEN = 32) [ Required ];

Property planRevision As %Integer [ Required ];

/// Stored so the cube never reads the clock.
Property planningDate As %Date [ Required ];

/// A copy of the episode state.
Property state As %String(MAXLEN = 20, VALUELIST = ",decision_required,action_outstanding,resolved") [ Required ];

/// 1 exactly when the state is decision_required.
Property decisionRequired As %Boolean [ Required ];

Property ordersOverdue As %Integer [ Required ];

Property ordersToday As %Integer [ Required ];

Property ordersNext7Days As %Integer [ Required ];

Property ordersLater As %Integer [ Required ];

/// The sum of the four counts by due group.
Property ordersBlocked As %Integer [ Required ];

/// Blocked orders with no other blocker.
Property ordersOnlyBlocker As %Integer [ Required ];

Property unitsShort As %Integer [ Required ];

Property eligibleUnits As %Integer [ Required ];

Property evidenceRevision As %Integer [ Required ];

/// 1 for a row of its workspace's current generation, else 0.
Property isCurrent As %Boolean [ Required ];

Property updatedAt As %TimeStamp [ Required ];

Index KeyIdx On (workspaceId, episodeId) [ Unique ];

Index WsGenPartIdIdx On (workspaceId, generation, partId);

Index WsIsCurrentIdx On (workspaceId, isCurrent);

Storage Default
{
<Data name="ShortageStateDefaultData">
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
<Value>episodeId</Value>
</Value>
<Value name="5">
<Value>partId</Value>
</Value>
<Value name="6">
<Value>planId</Value>
</Value>
<Value name="7">
<Value>planRevision</Value>
</Value>
<Value name="8">
<Value>planningDate</Value>
</Value>
<Value name="9">
<Value>state</Value>
</Value>
<Value name="10">
<Value>decisionRequired</Value>
</Value>
<Value name="11">
<Value>ordersOverdue</Value>
</Value>
<Value name="12">
<Value>ordersToday</Value>
</Value>
<Value name="13">
<Value>ordersNext7Days</Value>
</Value>
<Value name="14">
<Value>ordersLater</Value>
</Value>
<Value name="15">
<Value>ordersBlocked</Value>
</Value>
<Value name="16">
<Value>ordersOnlyBlocker</Value>
</Value>
<Value name="17">
<Value>unitsShort</Value>
</Value>
<Value name="18">
<Value>eligibleUnits</Value>
</Value>
<Value name="19">
<Value>evidenceRevision</Value>
</Value>
<Value name="20">
<Value>isCurrent</Value>
</Value>
<Value name="21">
<Value>updatedAt</Value>
</Value>
</Data>
<DataLocation>^Contrast.Data.ShortageStateD</DataLocation>
<DefaultData>ShortageStateDefaultData</DefaultData>
<IdLocation>^Contrast.Data.ShortageStateD</IdLocation>
<IndexLocation>^Contrast.Data.ShortageStateI</IndexLocation>
<StreamLocation>^Contrast.Data.ShortageStateS</StreamLocation>
<Type>%Storage.Persistent</Type>
}

}
