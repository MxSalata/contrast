/// One published plan.
/// <p>This class holds the columns only.</p>
Class Contrast.Data.PlanRun Extends %Persistent
{

/// The workspace the row belongs to.
Property workspaceId As %String(MAXLEN = 32) [ Required ];

/// The workspace generation the row was written in.
Property generation As %Integer [ Required ];

Property id As %String(MAXLEN = 32) [ Required ];

Property planRevision As %Integer [ Required ];

/// The revision the plan was calculated at.
Property workspaceRevision As %Integer [ Required ];

Property cause As %String(MAXLEN = 10, VALUELIST = ",create,reset,refresh,release,cancel,receipt,settings") [ Required ];

Property planningDate As %Date [ Required ];

Property rulesHash As %String(MAXLEN = 64) [ Required ];

Property planDigest As %String(MAXLEN = 64) [ Required ];

Property inputsHash As %String(MAXLEN = 64) [ Required ];

Property engineVersion As %String(MAXLEN = 32) [ Required ];

/// The correlation id of the request that caused the row, or one minted for a service.
Property correlationId As %String(MAXLEN = 64) [ Required ];

Property openOrders As %Integer [ Required ];

Property readyOrders As %Integer [ Required ];

Property shortOrders As %Integer [ Required ];

Property noLastingStockOrders As %Integer [ Required ];

Property releasedOrders As %Integer [ Required ];

Property remainingBaskets As %Integer [ Required ];

Property readyBaskets As %Integer [ Required ];

/// Orders and baskets per due group and state, as JSON.
Property summary As %String(MAXLEN = 16000) [ Required ];

/// Engine time.
Property durationMs As %Integer [ Required ];

Property createdAt As %TimeStamp [ Required ];

/// Where each short part's usable stock runs out in the queue, as the engine's figures give it for this plan: a JSON
/// array of <code>{partId, runOutPosition, runOutOrderId, usableUnits}</code>, one item per short part by part id,
/// <code>[]</code> when no part is short.
Property runOut As %String(MAXLEN = "");

/// The lot each part's next-lot answer names first for one unit on the planning date, as the engine's figures give it
/// for this plan: a JSON object with one key per part id, each <code>{lotId, expiry}</code>, or null where no lot of
/// the part may ship. "" for a plan stored before it was kept.
Property nextLots As %String(MAXLEN = "");

Index KeyIdx On (workspaceId, id) [ Unique ];

Index WsGenPlanRevisionIdx On (workspaceId, generation, planRevision) [ Unique ];

Storage Default
{
<Data name="PlanRunDefaultData">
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
<Value>planRevision</Value>
</Value>
<Value name="6">
<Value>workspaceRevision</Value>
</Value>
<Value name="7">
<Value>cause</Value>
</Value>
<Value name="8">
<Value>planningDate</Value>
</Value>
<Value name="9">
<Value>rulesHash</Value>
</Value>
<Value name="10">
<Value>planDigest</Value>
</Value>
<Value name="11">
<Value>inputsHash</Value>
</Value>
<Value name="12">
<Value>engineVersion</Value>
</Value>
<Value name="13">
<Value>correlationId</Value>
</Value>
<Value name="14">
<Value>openOrders</Value>
</Value>
<Value name="15">
<Value>readyOrders</Value>
</Value>
<Value name="16">
<Value>shortOrders</Value>
</Value>
<Value name="17">
<Value>noLastingStockOrders</Value>
</Value>
<Value name="18">
<Value>releasedOrders</Value>
</Value>
<Value name="19">
<Value>remainingBaskets</Value>
</Value>
<Value name="20">
<Value>readyBaskets</Value>
</Value>
<Value name="21">
<Value>summary</Value>
</Value>
<Value name="22">
<Value>durationMs</Value>
</Value>
<Value name="23">
<Value>createdAt</Value>
</Value>
<Value name="24">
<Value>runOut</Value>
</Value>
<Value name="25">
<Value>nextLots</Value>
</Value>
</Data>
<DataLocation>^Contrast.Data.PlanRunD</DataLocation>
<DefaultData>PlanRunDefaultData</DefaultData>
<IdLocation>^Contrast.Data.PlanRunD</IdLocation>
<IndexLocation>^Contrast.Data.PlanRunI</IndexLocation>
<StreamLocation>^Contrast.Data.PlanRunS</StreamLocation>
<Type>%Storage.Persistent</Type>
}

}
