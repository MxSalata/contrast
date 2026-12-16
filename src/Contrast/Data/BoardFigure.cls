/// The four figures of the strip, each with its formula and calculation time.
/// <p>This class holds the columns only.</p>
Class Contrast.Data.BoardFigure Extends %Persistent
{

/// The workspace the row belongs to.
Property workspaceId As %String(MAXLEN = 32) [ Required ];

/// The workspace generation the row was written in.
Property generation As %Integer [ Required ];

Property figureId As %String(MAXLEN = 24, VALUELIST = ",supplier_on_time,stock_inside_window,orders_past_committed,humidity") [ Required ];

Property formulaId As %String(MAXLEN = 40, VALUELIST = ",supplier_on_time_v1,stock_inside_window_v1,orders_past_committed_v1,humidity_v1") [ Required ];

Property planId As %String(MAXLEN = 32) [ Required ];

Property planningDate As %Date [ Required ];

Property numerator As %Integer;

Property denominator As %Integer;

/// For supplier_on_time, against the committed dates.
Property secondNumerator As %Integer;

/// For supplier_on_time only: the late deliveries by supplier, as canonical JSON. Wide enough for a list of 40
/// suppliers whose ids are as long as the engine accepts (200 characters) and whose names are as long as the product
/// allows (256), with room to spare.
Property bySupplier As %String(MAXLEN = 64000);

/// For counts.
Property value As %Integer;

/// For humidity.
Property source As %String(MAXLEN = 8, VALUELIST = ",live,fixture,off");

/// For humidity.
Property freshness As %String(MAXLEN = 8, VALUELIST = ",fresh,stale,replay,none");

Property calculatedAt As %TimeStamp [ Required ];

/// For stock_inside_window only: the lots expiring inside the window; null on the other three.
Property lotCount As %Integer(MINVAL = 0);

/// For stock_inside_window only: the last day inside the window, the date those lots expire by; null on the other three.
Property lotsExpireBy As %Date;

Index KeyIdx On (workspaceId, figureId) [ Unique ];

Storage Default
{
<Data name="BoardFigureDefaultData">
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
<Value>figureId</Value>
</Value>
<Value name="5">
<Value>formulaId</Value>
</Value>
<Value name="6">
<Value>planId</Value>
</Value>
<Value name="7">
<Value>planningDate</Value>
</Value>
<Value name="8">
<Value>numerator</Value>
</Value>
<Value name="9">
<Value>denominator</Value>
</Value>
<Value name="10">
<Value>secondNumerator</Value>
</Value>
<Value name="11">
<Value>bySupplier</Value>
</Value>
<Value name="12">
<Value>value</Value>
</Value>
<Value name="13">
<Value>source</Value>
</Value>
<Value name="14">
<Value>freshness</Value>
</Value>
<Value name="15">
<Value>calculatedAt</Value>
</Value>
<Value name="16">
<Value>lotCount</Value>
</Value>
<Value name="17">
<Value>lotsExpireBy</Value>
</Value>
</Data>
<DataLocation>^Contrast.Data.BoardFigureD</DataLocation>
<DefaultData>BoardFigureDefaultData</DefaultData>
<IdLocation>^Contrast.Data.BoardFigureD</IdLocation>
<IndexLocation>^Contrast.Data.BoardFigureI</IndexLocation>
<StreamLocation>^Contrast.Data.BoardFigureS</StreamLocation>
<Type>%Storage.Persistent</Type>
}

}
