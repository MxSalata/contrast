/// One row per lot for the base workspace's current plan; the source of the lot eligibility cube.
/// <p>This class holds the columns only.</p>
Class Contrast.Data.LotEligibility Extends %Persistent
{

/// The cube over this table is kept current from the changes recorded here.
Parameter DSTIME = "AUTO";

/// The workspace the row belongs to.
Property workspaceId As %String(MAXLEN = 32) [ Required ];

/// The workspace generation the row was written in.
Property generation As %Integer [ Required ];

/// A supplied lot uid or a receipt lot.
Property lotId As %String(MAXLEN = 48) [ Required ];

Property partId As %String(MAXLEN = 16) [ Required ];

Property planId As %String(MAXLEN = 32) [ Required ];

Property planningDate As %Date [ Required ];

/// The planning date plus the shelf life days.
Property windowDate As %Date [ Required ];

/// The supplied value, unchanged; empty for a lot with no expiry.
Property expiry As %String(MAXLEN = 19);

Property band As %String(MAXLEN = 14, VALUELIST = ",expired,inside_window,eligible,no_expiry") [ Required ];

/// Units.
Property quantity As %Integer [ Required ];

/// Units free in the base workspace.
Property freeQuantity As %Integer [ Required ];

Index KeyIdx On (workspaceId, lotId) [ Unique ];

Storage Default
{
<Data name="LotEligibilityDefaultData">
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
<Value>lotId</Value>
</Value>
<Value name="5">
<Value>partId</Value>
</Value>
<Value name="6">
<Value>planId</Value>
</Value>
<Value name="7">
<Value>planningDate</Value>
</Value>
<Value name="8">
<Value>windowDate</Value>
</Value>
<Value name="9">
<Value>expiry</Value>
</Value>
<Value name="10">
<Value>band</Value>
</Value>
<Value name="11">
<Value>quantity</Value>
</Value>
<Value name="12">
<Value>freeQuantity</Value>
</Value>
</Data>
<DataLocation>^Contrast.Data.LotEligibilityD</DataLocation>
<DefaultData>LotEligibilityDefaultData</DefaultData>
<IdLocation>^Contrast.Data.LotEligibilityD</IdLocation>
<IndexLocation>^Contrast.Data.LotEligibilityI</IndexLocation>
<StreamLocation>^Contrast.Data.LotEligibilityS</StreamLocation>
<Type>%Storage.Persistent</Type>
}

}
