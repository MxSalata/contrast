/// The manifest of one release and its workflow task.
/// <p>This class holds the columns only.</p>
Class Contrast.Data.PackingTask Extends %Persistent
{

/// The workspace the row belongs to.
Property workspaceId As %String(MAXLEN = 32) [ Required ];

/// The workspace generation the row was written in.
Property generation As %Integer [ Required ];

Property id As %String(MAXLEN = 32) [ Required ];

Property releaseId As %String(MAXLEN = 32) [ Required ];

Property state As %String(MAXLEN = 10, VALUELIST = ",pending,open,started,cancelled") [ Required ];

/// The workflow task subject; it contains <workspaceId>/<id>.
Property subject As %String(MAXLEN = 200) [ Required ];

/// Orders by position with their picks, and per-part totals, as JSON.
Property manifest As %Stream.GlobalCharacter [ Required ];

Property workflowTaskId As %String(MAXLEN = 16);

Property openedAt As %TimeStamp;

Property startedAt As %TimeStamp;

Property cancelledAt As %TimeStamp;

Index KeyIdx On (workspaceId, id) [ Unique ];

Index WsReleaseIdIdx On (workspaceId, releaseId) [ Unique ];

Index WorkflowTaskIdIdx On workflowTaskId;

Storage Default
{
<Data name="PackingTaskDefaultData">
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
<Value>releaseId</Value>
</Value>
<Value name="6">
<Value>state</Value>
</Value>
<Value name="7">
<Value>subject</Value>
</Value>
<Value name="8">
<Value>manifest</Value>
</Value>
<Value name="9">
<Value>workflowTaskId</Value>
</Value>
<Value name="10">
<Value>openedAt</Value>
</Value>
<Value name="11">
<Value>startedAt</Value>
</Value>
<Value name="12">
<Value>cancelledAt</Value>
</Value>
</Data>
<DataLocation>^Contrast.Data.PackingTaskD</DataLocation>
<DefaultData>PackingTaskDefaultData</DefaultData>
<IdLocation>^Contrast.Data.PackingTaskD</IdLocation>
<IndexLocation>^Contrast.Data.PackingTaskI</IndexLocation>
<StreamLocation>^Contrast.Data.PackingTaskS</StreamLocation>
<Type>%Storage.Persistent</Type>
}

}
