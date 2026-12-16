/// One open order in one plan.
/// <p>This class holds the columns only.</p>
Class Contrast.Data.PlanLine Extends %Persistent
{

/// The workspace the row belongs to.
Property workspaceId As %String(MAXLEN = 32) [ Required ];

/// The workspace generation the row was written in.
Property generation As %Integer [ Required ];

Property planId As %String(MAXLEN = 32) [ Required ];

/// The sales order uid.
Property orderId As %String(MAXLEN = 36) [ Required ];

/// The queue position.
Property position As %Integer [ Required ];

Property state As %String(MAXLEN = 16, VALUELIST = ",ready,short,no_lasting_stock,released") [ Required ];

Property dueGroup As %String(MAXLEN = 12, VALUELIST = ",overdue,today,next_7_days,later") [ Required ];

Property committedShipDate As %Date [ Required ];

Property placedDate As %Date [ Required ];

Property shipDateForPlanning As %Date [ Required ];

Property boundaryDate As %Date [ Required ];

Property customerId As %String(MAXLEN = 16) [ Required ];

Property remainingBaskets As %Integer [ Required ];

/// 0 once released.
Property remainingDemandBaskets As %Integer [ Required ];

/// Empty when ready or released.
Property primaryBlockerPartId As %String(MAXLEN = 16);

/// JSON array of {partId, lotId, quantity}, sorted by part, then lot.
Property picks As %String(MAXLEN = 16000) [ Required ];

/// JSON array of {partId, needed, availableAtTurn, shortfall, cause}, sorted by part.
Property blockers As %String(MAXLEN = 16000) [ Required ];

/// The release covering the order, once released.
Property releaseId As %String(MAXLEN = 32);

Index KeyIdx On (workspaceId, planId, orderId) [ Unique ];

Index WsPlanIdPositionIdx On (workspaceId, planId, position) [ Unique ];

Index WsPlanIdStateDueGroupIdx On (workspaceId, planId, state, dueGroup);

Storage Default
{
<Data name="PlanLineDefaultData">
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
<Value>planId</Value>
</Value>
<Value name="5">
<Value>orderId</Value>
</Value>
<Value name="6">
<Value>position</Value>
</Value>
<Value name="7">
<Value>state</Value>
</Value>
<Value name="8">
<Value>dueGroup</Value>
</Value>
<Value name="9">
<Value>committedShipDate</Value>
</Value>
<Value name="10">
<Value>placedDate</Value>
</Value>
<Value name="11">
<Value>shipDateForPlanning</Value>
</Value>
<Value name="12">
<Value>boundaryDate</Value>
</Value>
<Value name="13">
<Value>customerId</Value>
</Value>
<Value name="14">
<Value>remainingBaskets</Value>
</Value>
<Value name="15">
<Value>remainingDemandBaskets</Value>
</Value>
<Value name="16">
<Value>primaryBlockerPartId</Value>
</Value>
<Value name="17">
<Value>picks</Value>
</Value>
<Value name="18">
<Value>blockers</Value>
</Value>
<Value name="19">
<Value>releaseId</Value>
</Value>
</Data>
<DataLocation>^Contrast.Data.PlanLineD</DataLocation>
<DefaultData>PlanLineDefaultData</DefaultData>
<IdLocation>^Contrast.Data.PlanLineD</IdLocation>
<IndexLocation>^Contrast.Data.PlanLineI</IndexLocation>
<StreamLocation>^Contrast.Data.PlanLineS</StreamLocation>
<Type>%Storage.Persistent</Type>
}

}
